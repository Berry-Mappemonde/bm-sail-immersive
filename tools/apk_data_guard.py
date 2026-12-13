#!/usr/bin/env python3
"""Fail if a godot/data runtime file is missing from an exported Android pack.

Godot's "export all resources" mode does not pack non-resource files. Files
the project reads at runtime from godot/data/ (extensions .txt, .json, .csv)
must appear in the debug APK, either as assets/data/<path> or as a path inside
a Godot PCK member. This includes data/routes-naviguide.json (PICO-43 route
and stop catalogue, read by route_stops.gd).

Stdlib only. A text listing (one pack path per line) can stand in for an APK.
"""
from __future__ import annotations

import argparse, struct, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RUNTIME_EXTS = {".txt", ".json", ".csv"}
PACK_REMOVAL = 1 << 1


def required_rels(root: Path) -> list[str]:
    data = root / "godot" / "data"
    if not data.is_dir():
        return []
    rels = []
    for path in sorted(data.rglob("*")):
        if path.is_file() and path.suffix.lower() in RUNTIME_EXTS:
            rels.append(path.relative_to(data).as_posix())
    return rels


def _norm(path: str) -> str:
    text = path.replace("\\", "/").strip()
    if text.startswith("res://"):
        text = text[len("res://") :]
    return text.lstrip("/")


def pck_paths(data: bytes) -> list[str]:
    """Return file paths from an unencrypted Godot PCK (format v2, v3, or v4)."""
    if len(data) < 32 or data[:4] != b"GDPC":
        raise ValueError("not a Godot PCK")
    version, _major, _minor, _patch, flags = struct.unpack_from("<5I", data, 4)
    pos = 32
    encrypted = bool(flags & 1)
    if version in (3, 4):
        if pos + 8 > len(data):
            raise ValueError("truncated PCK header")
        (dir_offset,) = struct.unpack_from("<Q", data, pos)
        pos += 8
        if flags & 4 and encrypted and version == 4:
            pos += 32
        if encrypted:
            raise ValueError("encrypted PCK directory is not read")
        pos = dir_offset
    elif version == 2:
        if encrypted:
            raise ValueError("encrypted PCK directory is not read")
        pos += 16 * 4
    else:
        raise ValueError("unsupported PCK version %s" % version)
    if pos < 0 or pos + 4 > len(data):
        raise ValueError("truncated PCK directory")
    (count,) = struct.unpack_from("<I", data, pos)
    pos += 4
    if count > 100000:
        raise ValueError("PCK file count is not plausible")
    paths: list[str] = []
    for _ in range(count):
        if pos + 4 > len(data):
            raise ValueError("truncated PCK entry")
        (slen,) = struct.unpack_from("<I", data, pos)
        pos += 4
        if slen > 4096 or pos + slen + 36 > len(data):
            raise ValueError("truncated PCK path")
        raw = data[pos : pos + slen]
        pos += slen
        entry_flags = struct.unpack_from("<I", data, pos + 32)[0]
        pos += 36
        if entry_flags & PACK_REMOVAL:
            continue
        # Directory strings are padded with NUL to a multiple of 4.
        # The CI APK sparse pack shows this (len 32 for a 29-byte path).
        paths.append(raw.split(b"\x00", 1)[0].decode("utf-8"))
    return paths


def paths_from_listing(text: str) -> set[str]:
    found = set()
    for line in text.splitlines():
        item = line.strip()
        if not item or item.startswith("#"):
            continue
        found.add(item)
    return found


def paths_from_apk(apk: Path) -> set[str]:
    found: set[str] = set()
    with zipfile.ZipFile(apk) as archive:
        for info in archive.infolist():
            name = info.filename
            if name.endswith("/"):
                continue
            found.add(name)
            if not name.lower().endswith(".pck"):
                continue
            payload = archive.read(info)
            if payload[:4] != b"GDPC":
                raise ValueError("%s is not a Godot PCK" % name)
            found.update(pck_paths(payload))
    return found


def is_packed(pack_paths: set[str], rel: str) -> bool:
    rel_n = rel.replace("\\", "/")
    wanted = {"data/%s" % rel_n, "assets/data/%s" % rel_n}
    for raw in pack_paths:
        if _norm(raw) in wanted:
            return True
    return False


def evaluate(root: Path, pack_paths: set[str]) -> tuple[list[str], list[str]]:
    present: list[str] = []
    missing: list[str] = []
    for rel in required_rels(root):
        label = "assets/data/%s" % rel
        if is_packed(pack_paths, rel):
            present.append(label)
        else:
            missing.append(label)
    return present, missing


def render(present: list[str], missing: list[str]) -> str:
    lines = []
    if missing:
        lines.append("apk-data-guard FAIL")
    else:
        lines.append("apk-data-guard PASS (%d files)" % len(present))
    for label in present:
        lines.append("present %s" % label)
    for label in missing:
        lines.append("missing %s" % label)
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check godot/data runtime files are in an exported pack")
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root (default: this repo)")
    parser.add_argument("--apk", type=Path, help="debug APK to read")
    parser.add_argument("--listing", type=Path, help="text file of pack paths, one per line")
    args = parser.parse_args(argv)
    if (args.apk is None) == (args.listing is None):
        print("apk-data-guard FAIL: pass exactly one of --apk or --listing", file=sys.stderr)
        return 2
    root = args.root.resolve()
    rels = required_rels(root)
    if not rels:
        print("apk-data-guard FAIL: no godot/data runtime files under %s" % root, file=sys.stderr)
        return 1
    try:
        if args.listing is not None:
            pack_paths = paths_from_listing(args.listing.read_text(encoding="utf-8"))
        else:
            if not args.apk.is_file():
                print("apk-data-guard FAIL: APK not found: %s" % args.apk, file=sys.stderr)
                return 1
            pack_paths = paths_from_apk(args.apk)
    except (OSError, zipfile.BadZipFile, ValueError, UnicodeError) as exc:
        print("apk-data-guard FAIL: %s" % exc, file=sys.stderr)
        return 1
    present, missing = evaluate(root, pack_paths)
    sys.stdout.write(render(present, missing))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
