#!/usr/bin/env python3
"""Fail if a shipped data file lacks provenance or a unit on a numeric field.

Scans data/baked/**/*.json (nested per-leg bakes included), data/polar/*.json,
data/leg-*.json, data/routes-*.json (PICO-43 route catalogue) and the copies in
godot/data/**/*.json. Stdlib only. Exit 0
prints one PASS line per file. Exit 1 lists every problem as
"FAIL <file> <json-path>: <reason>".

Provenance (top-level, all required, all non-empty strings):
  source, licence, retrieved_at, mode, coverage
  retrieved_at must be ISO-8601 and UTC (Z or +00:00).

Units. A numeric value (bool and null are not numeric) is declared when:
  1. its leaf key ends with a unit suffix, or
  2. its leaf key is on the count allow-list below, or
  3. the file's `units` object has an entry for the longest dotted path suffix
     of the value (a value of "unitless" is an explicit dimensionless mark).

Unit suffixes (the "…" in the brief, kept explicit so nothing is implied):
  _kn _nm _deg _utc _hpa _km _mm _ft _kg _m _s

Count allow-list (not physical measurements; see docs/DATA_SOURCES.md):
  api_calls  HTTP call count incremented in tools/bake_weather.py
  h          hour index 0..n-1 from range(hours) in the climatology bake

Byte check: every data/baked/**/*.json, data/leg-*.json and data/routes-*.json must have a
godot/data/ copy at the same relative path (a flat bake stays
godot/data/<file name>; a per-leg bake stays godot/data/<leg-id>/<file name>)
with identical bytes. data/polar/*.json is scanned but is not copied into the
Godot tree (tools/sync_godot_data.sh does not copy it). An extra
godot/data/**/*.json with no source under data/ fails.
"""
from __future__ import annotations

import argparse, datetime as dt, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

REQUIRED = ("source", "licence", "retrieved_at", "mode", "coverage")

# Longer suffixes are listed first only for readability; matching is endswith.
UNIT_SUFFIXES = (
    "_kn", "_nm", "_deg", "_utc", "_hpa", "_km", "_mm", "_ft", "_kg", "_m", "_s",
)

# Documented allow-list: numeric keys that are counts or indices, not measurements.
COUNT_KEYS = frozenset({
    "api_calls",  # tools/bake_weather.py CALLS counter
    "h",          # climatology hour index (range(hours)), not a duration
})


def is_iso8601_utc(value: str) -> bool:
    if not isinstance(value, str) or not value:
        return False
    text = value[:-1] + "+00:00" if value.endswith("Z") else value
    try:
        parsed = dt.datetime.fromisoformat(text)
    except ValueError:
        return False
    if parsed.tzinfo is None or parsed.utcoffset() is None:
        return False
    return parsed.utcoffset() == dt.timedelta(0)


def _is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _units_declare(key_path: list[str], units) -> bool:
    if not isinstance(units, dict) or not key_path:
        return False
    best_len = -1
    best_ok = False
    for i in range(len(key_path)):
        suffix = ".".join(key_path[i:])
        if suffix not in units:
            continue
        declared = units[suffix]
        if isinstance(declared, str) and declared.strip() and len(suffix) > best_len:
            best_len = len(suffix)
            best_ok = True
    return best_ok


def unit_declared(key_path: list[str], units) -> bool:
    if not key_path:
        return False
    leaf = key_path[-1]
    if leaf in COUNT_KEYS:
        return True
    if any(leaf.endswith(suffix) for suffix in UNIT_SUFFIXES):
        return True
    return _units_declare(key_path, units)


def _walk(node, key_path: list[str], disp: str, issues: list[str], units, label: str) -> None:
    if isinstance(node, dict):
        for key, value in node.items():
            child = "$.%s" % key if disp == "$" else "%s.%s" % (disp, key)
            _walk(value, key_path + [str(key)], child, issues, units, label)
        return
    if isinstance(node, list):
        for index, value in enumerate(node):
            _walk(value, key_path, "%s[%d]" % (disp, index), issues, units, label)
        return
    if _is_number(node) and not unit_declared(key_path, units):
        issues.append("FAIL %s %s: numeric value has no declared unit" % (label, disp))


def check_document(doc, label: str) -> list[str]:
    issues: list[str] = []
    if not isinstance(doc, dict):
        return ["FAIL %s $: top-level JSON value must be an object" % label]
    for key in REQUIRED:
        if key not in doc:
            issues.append("FAIL %s $.%s: missing required key '%s'" % (label, key, key))
            continue
        value = doc[key]
        if not isinstance(value, str):
            issues.append("FAIL %s $.%s: required key '%s' must be a string" % (label, key, key))
        elif not value.strip():
            issues.append("FAIL %s $.%s: required key '%s' is empty" % (label, key, key))
        elif key == "retrieved_at" and not is_iso8601_utc(value):
            issues.append("FAIL %s $.retrieved_at: not ISO-8601 UTC" % label)
    _walk(doc, [], "$", issues, doc.get("units"), label)
    return issues


def check_text(text: str, label: str) -> list[str]:
    try:
        doc = json.loads(text)
    except json.JSONDecodeError as exc:
        return ["FAIL %s $: invalid JSON (%s)" % (label, exc.msg)]
    return check_document(doc, label)


def rel_path(root: Path, path: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def baked_json_files(root: Path) -> list[Path]:
    baked = root / "data" / "baked"
    if not baked.is_dir():
        return []
    return sorted(p for p in baked.rglob("*.json") if p.is_file())


def repo_json_files(root: Path) -> list[Path]:
    found: list[Path] = []
    polar = root / "data" / "polar"
    godot = root / "godot" / "data"
    found += baked_json_files(root)
    if polar.is_dir():
        found += sorted(polar.glob("*.json"))
    found += sorted((root / "data").glob("leg-*.json"))
    found += sorted((root / "data").glob("routes-*.json"))
    if godot.is_dir():
        found += sorted(p for p in godot.rglob("*.json") if p.is_file())
    seen: set[Path] = set()
    out: list[Path] = []
    for path in found:
        if not path.is_file():
            continue
        resolved = path.resolve()
        if resolved in seen:
            continue
        seen.add(resolved)
        out.append(path)
    return out


def find_source(root: Path, name: str) -> Path | None:
    for candidate in (
        root / "data" / "baked" / name,
        root / "data" / "polar" / name,
        root / "data" / name,
    ):
        if candidate.is_file():
            return candidate
    return None


def godot_copy_source(root: Path, rel: Path) -> Path | None:
    """Source file for a godot/data path. Nested files only match data/baked/<rel>."""
    baked_hit = root / "data" / "baked" / rel
    if baked_hit.is_file():
        return baked_hit
    if len(rel.parts) != 1:
        return None
    return find_source(root, rel.name)


def identity_issues(root: Path) -> list[str]:
    """godot/data copies of baked weather and leg files must match byte for byte."""
    issues: list[str] = []
    baked = root / "data" / "baked"
    godot = root / "godot" / "data"
    expected: list[tuple[Path, Path]] = []
    for src in baked_json_files(root):
        expected.append((src, godot / src.relative_to(baked)))
    for pattern in ("leg-*.json", "routes-*.json"):
        expected += [
            (src, godot / src.name)
            for src in sorted(p for p in (root / "data").glob(pattern) if p.is_file())
        ]
    for src, copy in expected:
        src_label = rel_path(root, src)
        copy_label = rel_path(root, copy)
        if not copy.is_file():
            issues.append("FAIL %s $: missing godot/data copy of %s" % (copy_label, src_label))
        elif copy.read_bytes() != src.read_bytes():
            issues.append("FAIL %s $: not byte-identical to %s" % (copy_label, src_label))
    if godot.is_dir():
        for copy in sorted(p for p in godot.rglob("*.json") if p.is_file()):
            if godot_copy_source(root, copy.relative_to(godot)) is None:
                issues.append(
                    "FAIL %s $: no source file under data/ for this copy" % rel_path(root, copy)
                )
    return issues


def _fail_target(message: str) -> str:
    parts = message.split(" ", 2)
    return parts[1] if len(parts) >= 2 else ""


def run(root: Path, files: list[Path], check_copies: bool) -> tuple[list[str], list[str]]:
    issues: list[str] = []
    bad: set[str] = set()
    if check_copies:
        for message in identity_issues(root):
            issues.append(message)
            bad.add(_fail_target(message))
    passes: list[str] = []
    for path in files:
        label = rel_path(root, path) if path.is_absolute() else path.as_posix()
        # Prefer a stable repo-relative label when the file lives under root.
        if root in path.resolve().parents or path.resolve() == root:
            label = rel_path(root, path)
        file_issues = check_text(path.read_text(encoding="utf-8"), label)
        if file_issues:
            issues.extend(file_issues)
        elif label not in bad:
            passes.append("PASS %s" % label)
    return issues, passes


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check provenance and units of shipped JSON.")
    parser.add_argument("--root", default=str(ROOT), help="repository root (default: repo of this script)")
    parser.add_argument(
        "--file",
        action="append",
        default=[],
        help="check this JSON file instead of the repository set (repeatable)",
    )
    args = parser.parse_args(argv)
    root = Path(args.root).resolve()
    if args.file:
        files = [Path(name).resolve() for name in args.file]
        missing = [str(path) for path in files if not path.is_file()]
        if missing:
            for name in missing:
                print("FAIL %s $: file not found" % name)
            print("data-guard FAIL (%d)" % len(missing))
            return 1
        issues, passes = run(root, files, check_copies=False)
    else:
        issues, passes = run(root, repo_json_files(root), check_copies=True)
    if issues:
        print("\n".join(issues))
        print("data-guard FAIL (%d)" % len(issues))
        return 1
    print("\n".join(passes))
    print("data-guard PASS (%d files)" % len(passes))
    return 0


if __name__ == "__main__":
    sys.exit(main())
