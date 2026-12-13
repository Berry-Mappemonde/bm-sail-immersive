#!/usr/bin/env python3
"""tools/make_routes.py: deterministic catalogue, exact GeoJSON coordinates, maritime legs only."""
from __future__ import annotations

import json, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import make_routes  # noqa: E402
import data_guard  # noqa: E402
import apk_data_guard  # noqa: E402

SRC = ROOT / "data" / "source-route-naviguide-81369d7.geojson"
OUT = ROOT / "data" / "routes-naviguide.json"
GODOT_COPY = ROOT / "godot" / "data" / "routes-naviguide.json"


def _src() -> dict:
    return json.loads(SRC.read_text(encoding="utf-8"))


class MakeRoutesTest(unittest.TestCase):
    def test_deterministic_and_shipped_file_is_fresh(self):
        a = make_routes.render(make_routes.build(_src()))
        b = make_routes.render(make_routes.build(_src()))
        self.assertEqual(a, b)
        self.assertEqual(OUT.read_text(encoding="utf-8"), a)
        self.assertEqual(GODOT_COPY.read_bytes(), OUT.read_bytes())
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "r.json"
            for _ in range(2):
                subprocess.run([sys.executable, str(ROOT / "tools" / "make_routes.py"), "--out", str(out)],
                               check=True, capture_output=True, text=True)
                self.assertEqual(out.read_text(encoding="utf-8"), a)

    def test_waypoints_exact(self):
        doc = json.loads(OUT.read_text(encoding="utf-8"))
        points = [f for f in _src()["features"] if f["geometry"]["type"] == "Point"]
        self.assertEqual(len(doc["waypoints"]), len(points))
        self.assertEqual(doc["waypoint_count"], len(points))
        for wp, f in zip(doc["waypoints"], points):
            self.assertEqual(wp["name"], f["properties"]["name"])
            self.assertEqual(wp["point_type"], f["properties"]["point_type"])
            self.assertEqual(wp["coordinates"], f["geometry"]["coordinates"])
            self.assertEqual(float(wp["lon_text"]), f["geometry"]["coordinates"][0])
            self.assertEqual(float(wp["lat_text"]), f["geometry"]["coordinates"][1])

    def test_maritime_legs_only_exact_coordinates(self):
        doc = json.loads(OUT.read_text(encoding="utf-8"))
        lines = [f for f in _src()["features"] if f["geometry"]["type"] == "LineString"]
        maritime = [f for f in lines if f["properties"].get("type") == "maritime"]
        self.assertGreater(len(lines), len(maritime))  # the overland leg exists in the source
        self.assertEqual(len(doc["legs"]), len(maritime))
        self.assertEqual(doc["leg_count"], len(maritime))
        for leg, f in zip(doc["legs"], maritime):
            self.assertEqual(leg["from"], f["properties"]["from"])
            self.assertEqual(leg["to"], f["properties"]["to"])
            self.assertEqual(leg["coordinates"], f["geometry"]["coordinates"])
            self.assertAlmostEqual(leg["length_nm"], make_routes.line_nm(f["geometry"]["coordinates"]), delta=0.05)
        names = {l["from"] for l in doc["legs"]} | {l["to"] for l in doc["legs"]}
        self.assertNotIn("Saint-Maur (Berry, Indre)", names)

    def test_ports_are_cited_escales(self):
        doc = json.loads(OUT.read_text(encoding="utf-8"))
        escales = {(w["name"], tuple(w["coordinates"])) for w in doc["waypoints"] if w["point_type"] == "escale"}
        self.assertEqual(doc["port_count"], len(doc["ports"]))
        for p in doc["ports"]:
            self.assertIn((p["name"], tuple(p["coordinates"])), escales)
            self.assertEqual(doc["waypoints"][p["waypoint_index"]]["coordinates"], p["coordinates"])
        self.assertEqual(doc["ports"][0]["name"], "La Rochelle")
        self.assertEqual(doc["ports"][0]["coordinates"], [-1.167, 46.1541])
        self.assertEqual(doc["legs"][doc["ports"][0]["departing_leg_index"]]["from"], "La Rochelle")

    def test_haversine_known_value(self):
        # A quarter of a meridian is pi/2 * R.
        self.assertAlmostEqual(make_routes.hav_nm([0.0, 0.0], [0.0, 90.0]), 3440.065 * 3.141592653589793 / 2, places=6)

    def test_provenance_and_data_guard(self):
        doc = json.loads(OUT.read_text(encoding="utf-8"))
        self.assertEqual(doc["schema"], "bm-sail-routes/1")
        self.assertEqual(doc["mode"], "route")
        self.assertEqual(doc["licence"], "MIT/Apache-2.0")
        self.assertIn("@81369d7", doc["source"])
        self.assertEqual(doc["retrieved_at"], "2026-12-07T04:44:39Z")
        self.assertEqual(data_guard.check_document(doc, "routes"), [])
        files = [p.resolve() for p in data_guard.repo_json_files(ROOT)]
        self.assertIn(OUT.resolve(), files)
        self.assertIn(GODOT_COPY.resolve(), files)
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "data_guard.py")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("PASS data/routes-naviguide.json", r.stdout)
        self.assertIn("PASS godot/data/routes-naviguide.json", r.stdout)

    def test_data_guard_flags_stale_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "data").mkdir()
            (root / "godot" / "data").mkdir(parents=True)
            (root / "data" / "routes-naviguide.json").write_bytes(OUT.read_bytes())
            (root / "godot" / "data" / "routes-naviguide.json").write_text("{}\n", encoding="utf-8")
            issues = data_guard.identity_issues(root)
            self.assertTrue(any("routes-naviguide.json" in i and "byte-identical" in i for i in issues), issues)

    def test_apk_guard_requires_routes(self):
        rels = apk_data_guard.required_rels(ROOT)
        self.assertIn("routes-naviguide.json", rels)
        present, missing = apk_data_guard.evaluate(ROOT, {"assets/data/%s" % r for r in rels if r != "routes-naviguide.json"})
        self.assertEqual(missing, ["assets/data/routes-naviguide.json"])


if __name__ == "__main__":
    unittest.main()
