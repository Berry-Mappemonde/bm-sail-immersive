#!/usr/bin/env python3
"""Build the offline route and stop catalogue from the NAVIGUIDE route GeoJSON.

Input : data/source-route-naviguide-81369d7.geojson (copy of NAVIGUIDE
        naviguide-simulator/public/route.geojson, MIT/Apache-2.0, commit 81369d7).
Output: data/routes-naviguide.json (stdlib only, no network, deterministic).

Nothing is added to the source: every name, point_type and [lon, lat] pair is
copied as read. The only computed numbers are the great-circle leg lengths
(haversine, mean Earth radius 3440.065 nm, the same formula as tools/make_leg.py)
and plain counts. See docs/ROUTES.md.
"""
from __future__ import annotations

import argparse, json, math, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "data" / "source-route-naviguide-81369d7.geojson"
OUT = ROOT / "data" / "routes-naviguide.json"
R_NM = 3440.065

SOURCE = "NAVIGUIDE naviguide-simulator/public/route.geojson @81369d7 (own work, MIT/Apache-2.0)"
LICENCE = "MIT/Apache-2.0"
# The NAVIGUIDE copy records no retrieval date of its own. This is the commit
# date (UTC) of the GeoJSON in this repository, commit 83a5adae ("spike:
# verified skeleton + go logged", 2026-12-06T23:44:39-05:00), the same value
# that data/leg-larochelle-60nm.json carries (docs/DATA_SOURCES.md). It is a
# fixed constant so the output is deterministic.
RETRIEVED_AT = "2026-12-07T04:44:39Z"
RETRIEVED_AT_BASIS = (
    "commit date (UTC) of data/source-route-naviguide-81369d7.geojson in this repository "
    "(commit 83a5adae); the NAVIGUIDE copy records no retrieval date"
)


def hav_nm(a, b) -> float:
    la1, lo1, la2, lo2 = map(math.radians, (a[1], a[0], b[1], b[0]))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 2 * R_NM * math.asin(math.sqrt(min(1.0, h)))


def line_nm(coords) -> float:
    return sum(hav_nm(coords[i], coords[i + 1]) for i in range(len(coords) - 1))


def build(src: dict) -> dict:
    feats = src.get("features", [])
    waypoints = []
    for f in feats:
        geom = f.get("geometry") or {}
        if geom.get("type") != "Point":
            continue
        props = f.get("properties") or {}
        lon, lat = geom["coordinates"][0], geom["coordinates"][1]
        waypoints.append({
            "index": len(waypoints),
            "name": props.get("name"),
            "point_type": props.get("point_type"),
            "coordinates": [lon, lat],
            "lon_text": repr(lon),
            "lat_text": repr(lat),
        })
    legs = []
    for f in feats:
        geom = f.get("geometry") or {}
        props = f.get("properties") or {}
        if geom.get("type") != "LineString" or props.get("type") != "maritime":
            continue
        coords = [[c[0], c[1]] for c in geom["coordinates"]]
        name = "%s → %s" % (props.get("from"), props.get("to"))
        leg = {
            "index": len(legs),
            "name": name,
            "from": props.get("from"),
            "to": props.get("to"),
            "length_nm": round(line_nm(coords), 1),
            "coordinates": coords,
        }
        if "antimeridian_part" in props:
            leg["antimeridian_part"] = props["antimeridian_part"]
            leg["name"] = "%s (part %s)" % (name, props["antimeridian_part"])
        legs.append(leg)
    ends = set()
    for leg in legs:
        ends.add(leg["from"]); ends.add(leg["to"])
    ports = []
    seen = set()
    for wp in waypoints:
        if wp["point_type"] != "escale" or wp["name"] not in ends:
            continue
        key = (wp["name"], wp["coordinates"][0], wp["coordinates"][1])
        if key in seen:
            continue
        seen.add(key)
        dep = next((l["index"] for l in legs if l["from"] == wp["name"]), None)
        arr = next((l["index"] for l in legs if l["to"] == wp["name"]), None)
        ports.append({
            "index": len(ports),
            "name": wp["name"],
            "waypoint_index": wp["index"],
            "coordinates": list(wp["coordinates"]),
            "lon_text": wp["lon_text"],
            "lat_text": wp["lat_text"],
            "departing_leg_index": dep,
            "arriving_leg_index": arr,
        })
    lats = [w["coordinates"][1] for w in waypoints] + [c[1] for l in legs for c in l["coordinates"]]
    lons = [w["coordinates"][0] for w in waypoints] + [c[0] for l in legs for c in l["coordinates"]]
    coverage = "maritime legs %d; waypoints %d; ports %d; lat %s..%s; lon %s..%s" % (
        len(legs), len(waypoints), len(ports),
        json.dumps(min(lats)), json.dumps(max(lats)), json.dumps(min(lons)), json.dumps(max(lons)))
    return {
        "schema": "bm-sail-routes/1",
        "name": str(src.get("name", "")),
        "source": SOURCE,
        "licence": LICENCE,
        "retrieved_at": RETRIEVED_AT,
        "retrieved_at_basis": RETRIEVED_AT_BASIS,
        "mode": "route",
        "coverage": coverage,
        "length_formula": "haversine great circle on a sphere of radius 3440.065 nm, summed over consecutive [lon, lat] pairs of the LineString, rounded to 0.1 nm",
        "port_rule": "a port is a Point with point_type escale that is the from or to of at least one maritime leg (identical name and coordinates counted once)",
        "units": {
            "coordinates": "deg ([lon, lat], WGS 84, as in the source GeoJSON)",
            "index": "unitless (0-based position in this file)",
            "waypoint_index": "unitless (0-based index into waypoints)",
            "departing_leg_index": "unitless (0-based index into legs, null when none)",
            "arriving_leg_index": "unitless (0-based index into legs, null when none)",
            "antimeridian_part": "unitless (part number from the source GeoJSON)",
            "leg_count": "unitless (count)",
            "waypoint_count": "unitless (count)",
            "port_count": "unitless (count)",
            "length_nm": "nm",
        },
        "leg_count": len(legs),
        "waypoint_count": len(waypoints),
        "port_count": len(ports),
        "legs": legs,
        "waypoints": waypoints,
        "ports": ports,
    }


def render(doc: dict) -> str:
    return json.dumps(doc, indent=1, ensure_ascii=False) + "\n"


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--src", type=Path, default=SRC)
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--check", action="store_true", help="fail if --out differs from a fresh build")
    args = ap.parse_args(argv)
    text = render(build(json.loads(args.src.read_text(encoding="utf-8"))))
    if args.check:
        same = args.out.is_file() and args.out.read_text(encoding="utf-8") == text
        print("make-routes check %s" % ("PASS" if same else "FAIL (regenerate with tools/make_routes.py)"))
        return 0 if same else 1
    args.out.write_text(text, encoding="utf-8")
    doc = json.loads(text)
    print("routes: legs %d, waypoints %d, ports %d -> %s" % (doc["leg_count"], doc["waypoint_count"], doc["port_count"], args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
