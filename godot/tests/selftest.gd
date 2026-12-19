extends SceneTree
## Headless self-test:  godot --headless --path godot --script tests/selftest.gd
var _ok := true

func _init() -> void:
	_ok = _brand_guard() and _ok
	var p := Polar.new()
	_ok = _ok and p.load_csv("res://data/cruising-cat-46-estimate.txt")
	var checks := {"beam 11.5": [90.0, 11.5, 7.8], "beam 14": [90.0, 14.0, 8.5], "55deg 22.5": [55.0, 22.5, 8.3], "120deg 22.5": [120.0, 22.5, 10.0]}
	for k in checks:
		var c: Array = checks[k]
		var v := p.speed(c[0], c[1])
		var good := absf(v - c[2]) < 0.35
		print("polar ", k, " -> ", "%.2f" % v, " expected ~", c[2], " ", "OK" if good else "FAIL")
		_ok = _ok and good
	_ok = _polar_table(p) and _ok
	_ok = _boat_physics(p) and _ok
	_ok = _helm_controls(p) and _ok
	for f in WeatherStore.list_baked():
		var s := WeatherStore.new()
		var loaded := s.load_file(f)
		if not loaded:
			print("FAIL load ", f.get_file())
		_ok = _ok and loaded
		_ok = _provenance_ok(s.data, f.get_file()) and _ok
		print(f.get_file(), " mode=", s.mode(), " forecast=", s.is_forecast(), " tws@mid=", s.at(30.0, 12.0, "wind_speed_10m"), " hs@mid=", s.at(30.0, 12.0, "wave_height"), " swell=", s.at(30.0, 12.0, "swell_wave_height"))
		_ok = _ok and not s.label("fr").is_empty() and not s.label("en").is_empty()
		_ok = _gusts_ok(s, f.get_file()) and _ok
	_ok = _provenance_ok(_read_json("res://data/leg-larochelle-60nm.json"), "leg-larochelle-60nm.json") and _ok
	_ok = _sea_state() and _ok
	_ok = _xr_fallback() and _ok
	_ok = _perf_probe() and _ok
	# SceneTree._init runs before the root is inside the tree, so a child
	# added here never gets _ready. The cockpit check waits until it is.
	call_deferred("_finish")

func _finish() -> void:
	_ok = _pico2_helm_under_10s() and _ok
	_ok = _cockpit() and _ok
	_ok = _sky_sun() and _ok
	_ok = _ocean_surface() and _ok
	_ok = _date_picker() and _ok
	_ok = _pico25_sail_wake() and _ok
	_ok = _pico42_hud_credits() and _ok
	_ok = _pico42_legibility() and _ok
	_ok = _pico42b_waves_credit() and _ok
	_ok = _pico42b_panel_in_view() and _ok
	_ok = _pico26_sound_maths() and _ok
	_ok = _pico26_creaks() and _ok
	_ok = _pico26_mute_frames() and _ok
	_ok = _pico26_scene() and _ok
	_ok = _pico26_strings_and_strip() and _ok
	_ok = _pico2_sonify() and _ok
	_ok = _pico2_mpa_provenance() and _ok
	_ok = _pico2_cues() and _ok
	_ok = _pico2_silent_fast_path() and _ok
	_ok = _pico43_catalogue() and _ok
	_ok = _pico43_hidden_while_sailing() and _ok
	_ok = _pico43_out_of_coverage() and _ok
	_ok = _pico43_strings_legibility() and _ok
	_ok = _pico45() and _ok
	print("SELFTEST ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)

## Empty table is NAN and does not index. A malformed file does not load.
## A stored grid point from the estimated polar is reproduced exactly.
func _polar_table(loaded: Polar) -> bool:
	var ok := true
	var empty := Polar.new()
	var empty_a := empty.speed(90.0, 14.0)
	var empty_b := empty.speed(0.0, 0.0)
	var empty_ok := is_nan(empty_a) and is_nan(empty_b) and empty.missing_log_count == 1
	empty_ok = empty_ok and empty.missing_log_line == "bmsail: polar not loaded (n/a)"
	print("polar empty -> nan ", "OK" if empty_ok else "FAIL")
	ok = ok and empty_ok
	var bad_path := "user://polar-malformed.txt"
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	if bad_file == null:
		print("FAIL polar malformed file not writable")
		return false
	bad_file.store_string("this is not a polar\n\nfoo;bar;baz\n1;2;x\n")
	bad_file.close()
	var bad := Polar.new()
	var bad_loaded := bad.load_csv(bad_path)
	var bad_speed := bad.speed(90.0, 14.0)
	var bad_again := bad.speed(10.0, 10.0)
	var bad_ok := (not bad_loaded) and is_nan(bad_speed) and is_nan(bad_again) and bad.missing_log_count == 1
	bad_ok = bad_ok and bad.missing_log_line == "bmsail: polar not loaded (%s)" % bad_path
	bad_ok = bad_ok and bad.twa.is_empty()
	print("polar malformed -> false ", "OK" if bad_ok else "FAIL")
	ok = ok and bad_ok
	var exact_14 := loaded.speed(90.0, 14.0)
	var exact_25 := loaded.speed(90.0, 25.0)
	var exact_0 := loaded.speed(180.0, 0.0)
	var exact_ok := exact_14 == 8.5 and exact_25 == 10.0 and exact_0 == 0.0
	exact_ok = exact_ok and loaded.missing_log_count == 0
	print("polar grid 90/14=", exact_14, " 90/25=", exact_25, " 180/0=", exact_0, " ", "OK" if exact_ok else "FAIL")
	ok = ok and exact_ok
	var once := Polar.new()
	var twice := Polar.new()
	var real := "res://data/cruising-cat-46-estimate.txt"
	if not once.load_csv(real) or not twice.load_csv(real) or not twice.load_csv(real):
		print("FAIL polar reload")
		return false
	var reset_ok := twice.twa.size() == once.twa.size() and twice.tws.size() == once.tws.size()
	reset_ok = reset_ok and twice.speed(90.0, 14.0) == 8.5
	print("polar reload size ", twice.twa.size(), "x", twice.tws.size(), " ", "OK" if reset_ok else "FAIL")
	ok = ok and reset_ok
	var raw := FileAccess.get_file_as_string(real)
	var dirty_path := "user://polar-with-blank.txt"
	var dirty_file := FileAccess.open(dirty_path, FileAccess.WRITE)
	if dirty_file == null:
		print("FAIL polar blank file not writable")
		return false
	dirty_file.store_string(raw.replace("\n90;", "\n\n90;") + "\nnot;a;row\n")
	dirty_file.close()
	var dirty := Polar.new()
	var dirty_ok := dirty.load_csv(dirty_path) and dirty.speed(90.0, 14.0) == 8.5 and dirty.missing_log_count == 0
	print("polar blank and malformed lines ignored ", "OK" if dirty_ok else "FAIL")
	ok = ok and dirty_ok
	return ok

func _sea_state() -> bool:
	var ok := true
	# (hs, per, dir) -> absent, rendered hs. The first three are incomplete.
	var cases := [
		[1.2, NAN, 290.0, true, 0.0],
		[1.2, 8.0, NAN, true, 0.0],
		[NAN, NAN, NAN, true, 0.0],
		[1.2, 8.0, 290.0, false, 1.2],
	]
	for c in cases:
		var hs := float(c[0])
		var per := float(c[1])
		var dir := float(c[2])
		var r := SeaState.resolve(hs, per, dir)
		var good := bool(r["absent"]) == bool(c[3]) and is_equal_approx(float(r["hs"]), float(c[4]))
		if not bool(c[3]):
			good = good and is_equal_approx(float(r["per"]), per) and is_equal_approx(float(r["dir"]), dir)
		good = good and _not_invented(float(r["per"]), per, 7.0)
		good = good and _not_invented(float(r["dir"]), dir, 270.0)
		print("sea (", hs, ", ", per, ", ", dir, ") absent=", r["absent"], " hs=", r["hs"], " ", "OK" if good else "FAIL")
		ok = ok and good
	# 7 s / 270° are legal only when the baked sample actually contains them.
	var from_data := SeaState.resolve(1.2, 7.0, 270.0)
	var data_ok := not bool(from_data["absent"]) and is_equal_approx(float(from_data["hs"]), 1.2) and is_equal_approx(float(from_data["per"]), 7.0) and is_equal_approx(float(from_data["dir"]), 270.0)
	print("sea data 7.0/270.0 passthrough ", "OK" if data_ok else "FAIL")
	ok = ok and data_ok
	var heights: Array[float] = [NAN, 0.0, 1.2, 3.5]
	var periods: Array[float] = [NAN, 0.0, 4.0, 7.0, 8.0, 12.5]
	var dirs: Array[float] = [NAN, 0.0, 90.0, 180.0, 270.0, 290.0]
	for h in heights:
		for p in periods:
			for d in dirs:
				var r2 := SeaState.resolve(h, p, d)
				# Period <= 0 is missing. Negative or non-finite height is missing.
				# A non-finite direction is missing. Zero height stays usable.
				var expect_absent := (not is_finite(h) or h < 0.0) or (not is_finite(p) or p <= 0.0) or (not is_finite(d))
				var grid_ok := bool(r2["absent"]) == expect_absent
				if expect_absent:
					grid_ok = grid_ok and is_equal_approx(float(r2["hs"]), 0.0)
				else:
					grid_ok = grid_ok and is_equal_approx(float(r2["hs"]), h) and is_equal_approx(float(r2["per"]), p) and is_equal_approx(float(r2["dir"]), d)
				if not is_nan(p):
					grid_ok = grid_ok and is_equal_approx(float(r2["per"]), p)
				grid_ok = grid_ok and _not_invented(float(r2["per"]), p, 7.0)
				grid_ok = grid_ok and _not_invented(float(r2["dir"]), d, 270.0)
				if not grid_ok:
					print("FAIL sea grid ", h, " ", p, " ", d, " -> ", r2)
					ok = false
	if ok:
		print("sea grid OK (no synthesized 7.0 s or 270.0 deg)")
	ok = _period_guard() and ok
	var hud := [
		["en", 1.2, NAN, 290.0, "Sea state: data absent"],
		["fr", 1.2, NAN, 290.0, "État de la mer : données absentes"],
		["en", 1.2, 8.0, NAN, "Sea state: data absent"],
		["fr", 1.2, 8.0, NAN, "État de la mer : données absentes"],
		["en", NAN, NAN, NAN, "Sea Hs n/a m, period n/a s, from n/a°"],
		["fr", NAN, NAN, NAN, "Mer Hs n/a m, période n/a s, de n/a°"],
		["en", 1.2, 8.0, 290.0, "Sea Hs 1.20 m, period 8.0 s, from 290°"],
		["fr", 1.2, 8.0, 290.0, "Mer Hs 1.20 m, période 8.0 s, de 290°"],
		["en", 1.2, 0.0, 290.0, "Sea state: data absent"],
		["fr", 1.2, 0.0, 290.0, "État de la mer : données absentes"],
		["en", 1.2, -1.0, 290.0, "Sea state: data absent"],
		["fr", 1.2, -1.0, 290.0, "État de la mer : données absentes"],
		["en", 1.2, INF, 290.0, "Sea state: data absent"],
		["fr", 1.2, INF, 290.0, "État de la mer : données absentes"],
		["en", 1.2, 0.5, 290.0, "Sea Hs 1.20 m, period 0.5 s, from 290°"],
		["fr", 1.2, 0.5, 290.0, "Mer Hs 1.20 m, période 0.5 s, de 290°"],
		["en", -1.0, 8.0, 290.0, "Sea state: data absent"],
		["fr", -1.0, 8.0, 290.0, "État de la mer : données absentes"],
		["en", INF, 8.0, 290.0, "Sea state: data absent"],
		["fr", INF, 8.0, 290.0, "État de la mer : données absentes"],
		["en", 0.0, 8.0, 290.0, "Sea Hs 0.00 m, period 8.0 s, from 290°"],
		["en", 1.2, 8.0, 370.0, "Sea Hs 1.20 m, period 8.0 s, from 10°"],
		["en", 1.2, 8.0, -10.0, "Sea Hs 1.20 m, period 8.0 s, from 350°"],
	]
	for row in hud:
		var got := SeaState.hud_line(str(row[0]), float(row[1]), float(row[2]), float(row[3]))
		var hud_ok := got == str(row[4])
		if not hud_ok:
			print("FAIL hud ", row[0], " got=[", got, "]")
		ok = ok and hud_ok
	if ok:
		print("sea HUD EN/FR OK")
	return ok

## Period <= 0, negative, or non-finite is absent and is not replaced by another period.
## A small positive period passes through. Finite directions wrap to [0, 360).
func _period_guard() -> bool:
	var ok := true
	# Input period, expected stored period. Finite inputs stay unchanged.
	# INF cannot be forwarded (it is not a period); the placeholder is 0, not a swell.
	var bad: Array = [
		[0.0, 0.0],
		[-1.0, -1.0],
		[INF, 0.0],
	]
	for row in bad:
		var per_in := float(row[0])
		var per_out := float(row[1])
		var r := SeaState.resolve(1.2, per_in, 290.0)
		var good := bool(r["absent"])
		good = good and is_equal_approx(float(r["hs"]), 0.0)
		good = good and is_equal_approx(float(r["per"]), per_out)
		good = good and is_equal_approx(float(r["dir"]), 290.0)
		good = good and not (is_finite(float(r["per"])) and float(r["per"]) > 0.0)
		print("sea bad period ", per_in, " -> absent=", r["absent"], " per=", r["per"], " ", "OK" if good else "FAIL")
		ok = ok and good
	var passed := SeaState.resolve(1.2, 0.5, 290.0)
	var pass_ok := not bool(passed["absent"])
	pass_ok = pass_ok and is_equal_approx(float(passed["hs"]), 1.2)
	pass_ok = pass_ok and is_equal_approx(float(passed["per"]), 0.5)
	pass_ok = pass_ok and is_equal_approx(float(passed["dir"]), 290.0)
	print("sea period 0.5 passthrough ", "OK" if pass_ok else "FAIL")
	ok = ok and pass_ok
	var neg_h := SeaState.resolve(-1.0, 8.0, 290.0)
	var neg_ok := bool(neg_h["absent"]) and is_equal_approx(float(neg_h["hs"]), 0.0) and is_equal_approx(float(neg_h["per"]), 8.0) and is_equal_approx(float(neg_h["dir"]), 290.0)
	print("sea negative height ", "OK" if neg_ok else "FAIL")
	ok = ok and neg_ok
	var inf_h := SeaState.resolve(INF, 8.0, 290.0)
	var inf_h_ok := bool(inf_h["absent"]) and is_equal_approx(float(inf_h["hs"]), 0.0) and is_equal_approx(float(inf_h["per"]), 8.0) and is_equal_approx(float(inf_h["dir"]), 290.0)
	print("sea infinite height ", "OK" if inf_h_ok else "FAIL")
	ok = ok and inf_h_ok
	var zero_h := SeaState.resolve(0.0, 8.0, 290.0)
	var zero_ok := not bool(zero_h["absent"]) and is_equal_approx(float(zero_h["hs"]), 0.0) and is_equal_approx(float(zero_h["per"]), 8.0) and is_equal_approx(float(zero_h["dir"]), 290.0)
	print("sea zero height kept ", "OK" if zero_ok else "FAIL")
	ok = ok and zero_ok
	var wraps: Array = [
		[370.0, 10.0],
		[-10.0, 350.0],
		[360.0, 0.0],
		[290.0, 290.0],
		[0.0, 0.0],
	]
	for w in wraps:
		var wrapped := SeaState.resolve(1.2, 8.0, float(w[0]))
		var w_ok := not bool(wrapped["absent"]) and is_equal_approx(float(wrapped["dir"]), float(w[1])) and is_equal_approx(float(wrapped["hs"]), 1.2) and is_equal_approx(float(wrapped["per"]), 8.0)
		if not w_ok:
			print("FAIL dir wrap ", w[0], " -> ", wrapped["dir"])
		ok = ok and w_ok
	var inf_d := SeaState.resolve(1.2, 8.0, INF)
	var inf_d_ok := bool(inf_d["absent"]) and is_equal_approx(float(inf_d["hs"]), 0.0) and is_equal_approx(float(inf_d["dir"]), 0.0) and is_equal_approx(float(inf_d["per"]), 8.0)
	if not inf_d_ok:
		print("FAIL non-finite direction ", inf_d)
	if ok and inf_d_ok:
		print("sea direction wrap OK")
	ok = ok and inf_d_ok
	return ok

## `forbidden` may appear in the result only when that same number was the input.
func _not_invented(out_v: float, in_v: float, forbidden: float) -> bool:
	if is_nan(out_v):
		return false
	if not is_equal_approx(out_v, forbidden):
		return true
	return (not is_nan(in_v)) and is_equal_approx(in_v, forbidden)

func _read_json(p: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(p))
	if typeof(parsed) != TYPE_DICTIONARY:
		print("FAIL json ", p)
		return {}
	return parsed

func _provenance_ok(doc: Dictionary, label: String) -> bool:
	var why := WeatherStore.provenance_error(doc)
	if why != "":
		print("FAIL provenance ", label, ": ", why)
		return false
	print("provenance OK ", label)
	return true

func _gusts_ok(store: WeatherStore, label: String) -> bool:
	var ok := true
	for sample in store.data.get("samples", []):
		for hour in sample.get("hours", []):
			if hour.get("wind_speed_10m") == null or hour.get("wind_gusts_10m") == null:
				continue
			var w := float(hour["wind_speed_10m"])
			var g := float(hour["wind_gusts_10m"])
			if g < w:
				print("FAIL gust < wind in ", label, " t=", hour.get("t", hour.get("h")), " wind=", w, " gust=", g)
				ok = false
	if ok:
		print("gusts OK in ", label)
	return ok

func _xr_fallback() -> bool:
	# No headset runtime: xr_boot.gd must take the desktop path and log the line.
	var boot = load("res://scripts/xr_boot.gd").new()
	root.add_child(boot)
	var started: bool = boot.start()
	var saw := false
	for line in boot.logged_lines:
		if line == "bmsail-xr: fallback desktop":
			saw = true
	var active := str(boot.xr_active_text())
	var hz := str(boot.refresh_hz_text())
	var good: bool = (not started) and bool(boot.fell_back) and saw and active == "no" and hz == "n/a"
	if good:
		print("xr fallback OK")
	else:
		print("FAIL xr fallback started=", started, " fell_back=", boot.fell_back, " active=", active, " hz=", hz, " lines=", boot.logged_lines)
	return good

## Short window. The printed line is a format check, not a device measurement.
func _perf_probe() -> bool:
	var probe = load("res://scripts/perf_probe.gd").new()
	probe.name = "PerfProbe"
	probe.window_s = 1000.0
	root.add_child(probe)
	var deltas: Array[float] = [0.020, 0.016, 0.018, 0.030, 0.017]
	for d in deltas:
		probe.note_frame(d)
	if probe.logged_lines.size() != 0:
		print("FAIL perf emitted before the window")
		return false
	probe.window_s = 0.0
	OS.delay_msec(20)
	probe.note_frame(0.016)
	probe.window_s = 1000.0
	if probe.logged_lines.size() != 1:
		print("FAIL perf line count ", probe.logged_lines.size())
		return false
	var line: String = probe.logged_lines[0]
	var fed: Array[float] = [0.020, 0.016, 0.018, 0.030, 0.017, 0.016]
	var good := _perf_line_ok(line, fed, probe.last_elapsed_s)
	if DisplayServer.get_name() != "headless":
		print("FAIL perf display server ", DisplayServer.get_name())
		good = false
	if Engine.get_frames_drawn() != 0:
		print("FAIL perf frames_drawn ", Engine.get_frames_drawn())
		good = false
	if probe.get_node_or_null("PerfOverlay") != null:
		print("FAIL perf overlay created without a camera")
		good = false
	if good:
		print("perf line OK")
	return good

func _perf_line_ok(line: String, deltas: Array[float], elapsed: float) -> bool:
	if not line.begins_with("bmsail-perf: "):
		print("FAIL perf prefix ", line)
		return false
	var got := {}
	for tok in line.substr("bmsail-perf: ".length()).split(" ", false):
		var eq := tok.find("=")
		if eq <= 0:
			print("FAIL perf token ", tok)
			return false
		got[tok.substr(0, eq)] = tok.substr(eq + 1)
	for key in ["window_s", "frames", "avg_fps", "avg_frame_ms", "p95_frame_ms", "max_frame_ms", "draw_calls", "primitives", "static_memory_bytes", "xr_active", "refresh_hz"]:
		if not got.has(key):
			print("FAIL perf missing ", key)
			return false
	if str(got["frames"]) != str(deltas.size()):
		print("FAIL perf frames ", got["frames"])
		return false
	var sum_ms := 0.0
	var peak_ms := -1.0
	var sorted := PackedFloat64Array()
	for d in deltas:
		var ms := float(d) * 1000.0
		sum_ms += ms
		if ms > peak_ms:
			peak_ms = ms
		sorted.append(float(d))
	sorted.sort()
	var n := sorted.size()
	var rank := int(ceil(0.95 * float(n)))
	rank = clampi(rank, 1, n)
	var expect_p95 := float(sorted[rank - 1]) * 1000.0
	var expect_avg := sum_ms / float(n)
	if not is_equal_approx(float(got["avg_frame_ms"]), expect_avg):
		print("FAIL perf avg_frame_ms ", got["avg_frame_ms"], " expected ", expect_avg)
		return false
	if not is_equal_approx(float(got["p95_frame_ms"]), expect_p95):
		print("FAIL perf p95 ", got["p95_frame_ms"], " expected ", expect_p95)
		return false
	if not is_equal_approx(float(got["max_frame_ms"]), peak_ms):
		print("FAIL perf max ", got["max_frame_ms"], " expected ", peak_ms)
		return false
	if elapsed <= 0.0 or not is_finite(elapsed):
		print("FAIL perf elapsed ", elapsed)
		return false
	if absf(float(got["avg_fps"]) - (float(n) / elapsed)) > 0.0005:
		print("FAIL perf avg_fps ", got["avg_fps"], " elapsed ", elapsed)
		return false
	if absf(float(got["window_s"]) - elapsed) > 0.0005:
		print("FAIL perf window_s ", got["window_s"], " elapsed ", elapsed)
		return false
	if str(got["draw_calls"]) != "n/a" or str(got["primitives"]) != "n/a":
		print("FAIL perf counters ", got["draw_calls"], " ", got["primitives"])
		return false
	if str(got["xr_active"]) != "n/a" or str(got["refresh_hz"]) != "n/a":
		print("FAIL perf xr ", got["xr_active"], " ", got["refresh_hz"])
		return false
	var mem := str(got["static_memory_bytes"])
	if mem == "0" or mem == "0.000":
		print("FAIL perf memory zero")
		return false
	if mem != "n/a" and int(mem) <= 0:
		print("FAIL perf memory ", mem)
		return false
	var src := FileAccess.get_file_as_string("res://scripts/perf_probe.gd")
	if src.contains("get_frames_per_second"):
		print("FAIL perf uses get_frames_per_second")
		return false
	return true

func _brand_guard() -> bool:
	# Canonical scan is tools/brand_guard.py (whole repo + optional APK).
	var root := ProjectSettings.globalize_path("res://").get_base_dir().get_base_dir()
	var script := root.path_join("tools/brand_guard.py")
	if not FileAccess.file_exists(script):
		print("FAIL brand-guard script missing: ", script)
		return false
	var out := []
	var code := OS.execute("python3", [script, "--root", root], out, true)
	for line in out:
		print(line)
	if code != 0:
		print("FAIL brand-guard exit ", code)
		return false
	return true

## Cockpit scene: load time, anchors, LOA/beam box, seated frustum, generic name.
func _cockpit() -> bool:
	var ok := true
	var t0 := Time.get_ticks_usec()
	var packed := load("res://scenes/cockpit.tscn") as PackedScene
	if packed == null:
		print("cockpit load time n/a")
		print("FAIL cockpit scene missing")
		return false
	var node := packed.instantiate()
	root.add_child(node)
	var dt := Time.get_ticks_usec() - t0
	if dt < 0:
		print("cockpit load time n/a")
	else:
		var sec := float(dt) / 1000000.0
		var time_ok := sec < 5.0
		print("cockpit load ", "%.4f" % sec, " s (limit 5 s) ", "OK" if time_ok else "FAIL")
		ok = ok and time_ok
	var layout := node as CockpitLayout
	if layout == null:
		print("FAIL cockpit script")
		return false
	if CockpitLayout.USE_STANDING_ORIGIN:
		print("FAIL standing origin is the default")
		ok = false
	var env := OS.get_environment("BMSAIL_STANDING_ORIGIN")
	var expect := "Origin_Standing" if (CockpitLayout.USE_STANDING_ORIGIN or env == "1") else "Origin_Seated"
	var got_name := layout.selected_origin_name()
	var name_ok := got_name == expect
	print("cockpit origin ", got_name, " env=", env if env != "" else "unset", " ", "OK" if name_ok else "FAIL")
	ok = ok and name_ok
	for anchor_name in CockpitLayout.ANCHOR_NAMES:
		var anchor := layout.get_node_or_null(str(anchor_name))
		var anchor_ok := anchor != null and anchor is Marker3D
		if not anchor_ok:
			print("FAIL cockpit anchor ", anchor_name)
		ok = ok and anchor_ok
	if ok:
		print("cockpit anchors OK")
	var seated := layout.get_node("Origin_Seated") as Node3D
	var seated_ok := seated.position.is_equal_approx(Vector3(0.0, CockpitLayout.SEATED_ORIGIN_Y_M, CockpitLayout.COCKPIT_STATION_Z_M))
	seated_ok = seated_ok and is_equal_approx(CockpitLayout.SEATED_ORIGIN_Y_M, 1.25)
	seated_ok = seated_ok and is_equal_approx(CockpitLayout.COCKPIT_STATION_Z_M, 3.6)
	print("cockpit seated ", seated.position, " ", "OK" if seated_ok else "FAIL")
	ok = ok and seated_ok
	var standing := layout.get_node("Origin_Standing") as Node3D
	var raise := standing.position.y - seated.position.y
	var stand_ok := is_equal_approx(raise, CockpitLayout.STANDING_ABOVE_SEATED_EYE_M)
	stand_ok = stand_ok and is_equal_approx(standing.position.x, seated.position.x)
	stand_ok = stand_ok and is_equal_approx(standing.position.z, seated.position.z)
	stand_ok = stand_ok and standing.position.y > seated.position.y
	print("cockpit standing raise ", raise, " ", "OK" if stand_ok else "FAIL")
	ok = ok and stand_ok
	var sums_ok := is_equal_approx(CockpitLayout.SEAT_HEIGHT_M + CockpitLayout.SEATED_EYE_ABOVE_SEAT_M, CockpitLayout.SEATED_EYE_ABOVE_SOLE_M)
	sums_ok = sums_ok and is_equal_approx(CockpitLayout.SEATED_EYE_ABOVE_SOLE_M + CockpitLayout.STANDING_ABOVE_SEATED_EYE_M, CockpitLayout.STANDING_EYE_ABOVE_SOLE_M)
	sums_ok = sums_ok and is_equal_approx(CockpitLayout.BRIDGEDECK_TOP_M + CockpitLayout.COCKPIT_PAD_THICKNESS_M, CockpitLayout.SOLE_TOP_M)
	print("cockpit estimate sums ", "OK" if sums_ok else "FAIL")
	ok = ok and sums_ok
	var port := layout.get_node("Hull_Port") as Node3D
	var stbd := layout.get_node("Hull_Starboard") as Node3D
	var span := absf(stbd.position.x - port.position.x) + CockpitLayout.HULL_WIDTH_M
	var hull_ok := port.position.x < 0.0 and stbd.position.x > 0.0
	hull_ok = hull_ok and absf(port.position.x + stbd.position.x) < 0.001
	hull_ok = hull_ok and absf(span - BoatSpec.BEAM_M) / BoatSpec.BEAM_M <= 0.02
	print("cockpit hull span ", span, " ", "OK" if hull_ok else "FAIL")
	ok = ok and hull_ok
	var box := layout.combined_mesh_aabb()
	var dx := absf(box.size.x - BoatSpec.BEAM_M) / BoatSpec.BEAM_M
	var dz := absf(box.size.z - BoatSpec.LOA_M) / BoatSpec.LOA_M
	var box_ok := dx <= 0.02 and dz <= 0.02 and box.size.x > 1.0 and box.size.z > 1.0
	print("cockpit bbox x=", box.size.x, " z=", box.size.z, " beam_err=", dx, " loa_err=", dz, " ", "OK" if box_ok else "FAIL")
	ok = ok and box_ok
	var ymin := box.position.y
	var draft_err := absf(ymin - (-BoatSpec.DRAFT_M)) / BoatSpec.DRAFT_M
	var draft_ok := draft_err <= 0.02
	print("cockpit draft ymin=", ymin, " err=", draft_err, " ", "OK" if draft_ok else "FAIL")
	ok = ok and draft_ok
	ok = _pico20_anchors(layout) and ok
	ok = _boat_budget(layout) and ok
	ok = _perf_budget_doc() and ok
	ok = _sail_in_frustum(layout) and ok
	ok = _cockpit_names(layout) and ok
	ok = _cockpit_doc() and ok
	ok = _pico22_props(layout) and ok
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var main_ok := main_src.find("Vector3(0, 1.6, 0)") >= 0
	main_ok = main_ok and main_src.find("selected_origin_name") >= 0
	main_ok = main_ok and main_src.find("Vector3(0, 1.25, 3.6)") < 0
	main_ok = main_ok and CockpitLayout.DESKTOP_EYE_LOCAL_M.is_equal_approx(Vector3(0.0, 1.6, 0.0))
	print("cockpit main origin hook ", "OK" if main_ok else "FAIL")
	ok = ok and main_ok
	return ok

func _sail_in_frustum(layout: CockpitLayout) -> bool:
	# Project window is 1280×720. Headless may report a smaller root viewport.
	# A child viewport of that size is the desktop aspect the fallback uses.
	var sub := SubViewport.new()
	sub.name = "CockpitFrustumViewport"
	sub.size = Vector2i(1280, 720)
	sub.own_world_3d = false
	root.add_child(sub)
	var seated := layout.get_node("Origin_Seated") as Node3D
	var rig := Node3D.new()
	rig.position = seated.global_position
	sub.add_child(rig)
	var cam := Camera3D.new()
	cam.position = CockpitLayout.DESKTOP_EYE_LOCAL_M
	cam.far = 3000.0
	rig.add_child(cam)
	rig.force_update_transform()
	cam.force_update_transform()
	cam.make_current()
	var target := (layout.get_node("Sail_View_Target") as Node3D).global_position
	var vp := cam.get_viewport().get_visible_rect().size
	var inside := cam.is_position_in_frustum(target)
	print("cockpit sail view target ", target, " camera ", cam.global_position, " viewport ", vp, " frustum ", "OK" if inside else "FAIL")
	return inside

func _cockpit_names(layout: CockpitLayout) -> bool:
	var allowed := {
		BoatSpec.NAME_EN: true,
		BoatSpec.NAME_FR: true,
		layout.boat_name_text(): true,
	}
	var saw := false
	var stack: Array[Node] = [layout]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Label3D:
			saw = true
			var text := (n as Label3D).text
			if not allowed.has(text):
				print("FAIL cockpit label [", text, "]")
				return false
	if not saw:
		print("FAIL cockpit has no name label")
		return false
	print("cockpit names OK (NAME_EN/NAME_FR only; tree scan is brand-guard)")
	return true

func _cockpit_doc() -> bool:
	var root_path := ProjectSettings.globalize_path("res://").get_base_dir().get_base_dir()
	var path := root_path.path_join("docs/COCKPIT-LAYOUT.md")
	if not FileAccess.file_exists(path):
		print("FAIL cockpit doc missing")
		return false
	var text := FileAccess.get_file_as_string(path)
	var needles := [
		"| Item | Value | Status | Source or basis |",
		"13.9",
		"7.35",
		"1.65",
		"0.415",
		"0.777",
		"1.192",
		"1.592",
		"0.40",
		"0.610",
		"1.24",
		"1.175",
		"0.95",
		"1.225",
		"3.6",
		"published",
		"estimate",
		"ESTIMATE (layout choice, no source)",
		BoatSpec.NAME_EN,
		BoatSpec.NAME_FR,
		"https://www.nasa.gov/wp-content/uploads/2023/12/ochmo-hb-004-rev-a-dec2023.pdf",
	]
	var ok := true
	for needle in needles:
		if text.find(str(needle)) < 0:
			print("FAIL cockpit doc missing ", needle)
			ok = false
	if ok:
		print("cockpit doc OK")
	return ok

## PICO-20 anchor positions, within 0.1 mm. Formulas stay in cockpit_layout.gd.
func _pico20_anchors(layout: CockpitLayout) -> bool:
	var helm := Vector3(0.0, 2.175, 2.99)
	var expect := {
		"Origin_Seated": Vector3(0.0, 1.25, 3.6),
		"Origin_Standing": Vector3(0.0, 1.65, 3.6),
		"Helm": helm,
		"Instruments_Panel": helm + Vector3(0.0, 0.28, 0.0),
		"Sail_View_Target": Vector3(0.0, 4.5, -1.4),
		"Hull_Port": Vector3(-3.055, -0.2375, 0.0),
		"Hull_Starboard": Vector3(3.055, -0.2375, 0.0),
		"Bridgedeck": Vector3(0.0, 1.05, 0.4),
	}
	var ok := true
	for anchor_name in expect:
		var got := (layout.get_node(str(anchor_name)) as Node3D).position
		var want: Vector3 = expect[anchor_name]
		var dist := got.distance_to(want)
		var good := dist <= 0.0001
		if not good:
			print("FAIL anchor ", anchor_name, " ", got, " vs ", want, " dist ", dist)
		ok = ok and good
	var boom := layout.get_node_or_null("Boom")
	var boom_ok := boom != null
	if not boom_ok:
		print("FAIL Boom node missing")
	ok = ok and boom_ok
	if ok:
		print("cockpit PICO-20 anchors within 1e-4 m")
	return ok

## Triangles from mesh arrays. Draw calls = surfaces × instances.
func _boat_budget(layout: Node) -> bool:
	var tris := 0
	var draws := 0
	var mats := {}
	var stack: Array[Node] = [layout]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mesh := mi.mesh
			if mesh == null:
				print("FAIL boat mesh missing on ", mi.name)
				return false
			var surfaces := mesh.get_surface_count()
			draws += surfaces
			for s in surfaces:
				tris += _surface_tris(mesh, s)
				var mat: Material = mi.get_surface_override_material(s)
				if mat == null:
					mat = mesh.surface_get_material(s)
				if mat == null:
					mat = mi.material_override
				if mat == null:
					print("FAIL boat surface without material ", mi.name)
					return false
				mats[mat.get_instance_id()] = mat
	var mat_ok := true
	for id in mats:
		var mat: Material = mats[id]
		if not (mat is StandardMaterial3D):
			print("FAIL boat material is not StandardMaterial3D")
			mat_ok = false
			continue
		var sm := mat as StandardMaterial3D
		if sm.albedo_texture != null or sm.normal_texture != null or sm.roughness_texture != null or sm.metallic_texture != null or sm.ao_texture != null:
			print("FAIL boat material has a texture")
			mat_ok = false
	var tri_ok := tris > 0 and tris <= 30000
	var draw_ok := draws > 0 and draws <= 12
	var count_ok := mats.size() > 0 and mats.size() <= 4
	print("boat triangles ", tris, " (limit 30000) ", "OK" if tri_ok else "FAIL")
	print("boat draw calls ", draws, " (limit 12) ", "OK" if draw_ok else "FAIL")
	print("boat materials ", mats.size(), " (limit 4) ", "OK" if count_ok and mat_ok else "FAIL")
	return tri_ok and draw_ok and count_ok and mat_ok

func _surface_tris(mesh: Mesh, surf: int) -> int:
	var arrays: Array = mesh.surface_get_arrays(surf)
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
		return (idx as PackedInt32Array).size() / 3
	var verts = arrays[Mesh.ARRAY_VERTEX]
	if verts is PackedVector3Array:
		return (verts as PackedVector3Array).size() / 3
	return 0

func _perf_budget_doc() -> bool:
	var root_path := ProjectSettings.globalize_path("res://").get_base_dir().get_base_dir()
	var path := root_path.path_join("docs/PERF-BUDGET.md")
	if not FileAccess.file_exists(path):
		print("FAIL PERF-BUDGET.md missing")
		return false
	var text := FileAccess.get_file_as_string(path)
	var needles := [
		"30 fps",
		"50 ms",
		"2 min",
		"ANR",
		"crash",
		"4 %",
		"30 000",
		"12",
		"provisional — to confirm with PICO-12 figures in PICO-11",
	]
	var ok := true
	for needle in needles:
		if text.find(needle) < 0:
			print("FAIL PERF-BUDGET missing ", needle)
			ok = false
	if ok:
		print("PERF-BUDGET doc OK")
	return ok

## NOAA solar position, baked time/position, and the CC0 sky file.
## Printed by https://gml.noaa.gov/grad/solcalc/ (page script main.js, read 2026-12-07).
## The page rounds with floor(x*100+0.5)/100. Tolerance here is 0.05 degrees.
## The acceptance limit is 0.5 degrees. Azimuth uses the shorter arc.
## 1. 2010-06-21 19:00:00 UTC, lat 40, lon -105 -> elevation 73.44, azimuth 178.53
## 2. 2026-12-10 12:00:00 UTC, lat 46.1541, lon -1.167 -> elevation 20.95, azimuth 180.63
## 3. 2026-01-15 18:00:00 UTC, lat -33.9, lon 18.4 -> elevation -0.38, azimuth 243.80
func _sky_sun() -> bool:
	var ok := true
	var cases := [
		[2010, 6, 21, 19, 0, 0, 40.0, -105.0, 73.44, 178.53],
		[2026, 12, 10, 12, 0, 0, 46.1541, -1.167, 20.95, 180.63],
		[2026, 1, 15, 18, 0, 0, -33.9, 18.4, -0.38, 243.80],
	]
	for c in cases:
		var utc := _sky_unix(int(c[0]), int(c[1]), int(c[2]), int(c[3]), int(c[4]), int(c[5]))
		var pos := SkySun.solar_position(utc, float(c[6]), float(c[7]))
		var el_ok := absf(pos.x - float(c[8])) <= 0.05
		var az_ok := _ang_delta(pos.y, float(c[9])) <= 0.05
		print("sun ", c[0], "-", c[1], "-", c[2], " ", c[3], ":00 UTC el ", pos.x, " az ", pos.y, " ", "OK" if el_ok and az_ok else "FAIL")
		ok = ok and el_ok and az_ok
	var nan_pos := SkySun.solar_position(NAN, 40.0, -105.0)
	var nan_ok := is_nan(nan_pos.x) and is_nan(nan_pos.y)
	print("sun non-finite ", "OK" if nan_ok else "FAIL")
	ok = ok and nan_ok

	var leg := _read_json("res://data/leg-larochelle-60nm.json")
	var forecast := _read_json("res://data/weather-forecast-2026-12-10.json")
	var at0 := SkySun.baked_sample(forecast, leg, 0.0, 0.0)
	var at0_ok := bool(at0["ok"]) and is_equal_approx(float(at0["lat_deg"]), 46.1541) and is_equal_approx(float(at0["lon_deg"]), -1.167)
	at0_ok = at0_ok and absf(float(at0["utc_unix"]) - _sky_unix(2026, 12, 10, 0, 0, 0)) < 0.5
	print("sun bake nm0 ", "OK" if at0_ok else "FAIL")
	ok = ok and at0_ok
	var mid := SkySun.baked_sample(forecast, leg, 1.11, 0.0)
	var mid_ok := bool(mid["ok"]) and absf(float(mid["lat_deg"]) - 46.145365) < 0.00002 and absf(float(mid["lon_deg"]) - (-1.19056)) < 0.00002
	print("sun bake midpoint ", mid["lat_deg"], " ", mid["lon_deg"], " ", "OK" if mid_ok else "FAIL")
	ok = ok and mid_ok
	var at60 := SkySun.baked_sample(forecast, leg, 60.0, 12.0 * 3600.0)
	var at60_ok := bool(at60["ok"]) and is_equal_approx(float(at60["lat_deg"]), 45.9327) and is_equal_approx(float(at60["lon_deg"]), -2.22468)
	at60_ok = at60_ok and absf(float(at60["utc_unix"]) - _sky_unix(2026, 12, 10, 12, 0, 0)) < 0.5
	print("sun bake nm60 ", at60["lon_deg"], " ", "OK" if at60_ok else "FAIL")
	ok = ok and at60_ok
	var clim := _read_json("res://data/weather-climatology-2027-05-15.json")
	var clim_s := SkySun.baked_sample(clim, leg, 0.0, 0.0)
	var clim_ok := not bool(clim_s["ok"])
	print("sun climatology n/a ", "OK" if clim_ok else "FAIL")
	ok = ok and clim_ok
	var hole := SkySun.baked_sample({}, {"points": [{"nm": 0.0, "lat": null, "lon": 1.0}]}, 0.0, 0.0)
	var hole_ok := not bool(hole["ok"])
	print("sun missing position ", "OK" if hole_ok else "FAIL")
	ok = ok and hole_ok

	var node := SkySun.new()
	root.add_child(node)
	var day_utc := _sky_unix(2026, 12, 10, 12, 0, 0)
	node.set_sample(day_utc, 46.1541, -1.167, true)
	var day_ok := not node.is_na and is_equal_approx(node.sun.light_energy, SkySun.DAY_SUN_ENERGY)
	day_ok = day_ok and is_equal_approx(node.sky_mat.energy_multiplier, SkySun.DAY_SKY_ENERGY)
	var night_utc := _sky_unix(2026, 1, 15, 18, 0, 0)
	node.set_sample(night_utc, -33.9, 18.4, true)
	var night_ok := not node.is_na and node.applied_elevation < 0.0
	night_ok = night_ok and is_equal_approx(node.sun.light_energy, SkySun.NIGHT_SUN_ENERGY)
	night_ok = night_ok and is_equal_approx(node.sky_mat.energy_multiplier, SkySun.NIGHT_SKY_ENERGY)
	night_ok = night_ok and node.sun.light_color == Color.WHITE
	var lights := 0
	for child in node.get_children():
		if child is DirectionalLight3D:
			lights += 1
		if str(child.name).to_lower().find("moon") >= 0:
			night_ok = false
	night_ok = night_ok and lights == 1
	var env := (node.get_node("WorldEnvironment") as WorldEnvironment).environment
	var tone_ok := env.tonemap_mode == Environment.TONE_MAPPER_FILMIC and is_equal_approx(env.tonemap_exposure, SkySun.EXPOSURE)
	tone_ok = tone_ok and env.sky_rotation == Vector3.ZERO and env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY
	print("sun day/night/filmic ", "OK" if day_ok and night_ok and tone_ok else "FAIL")
	ok = ok and day_ok and night_ok and tone_ok

	var guessed := SkySun.solar_position(day_utc, 40.0, -105.0)
	var lines_before := node.logged_lines.size()
	node.set_sample(day_utc, 40.0, -105.0, false)
	node.set_sample(NAN, NAN, NAN, false)
	var na_ok := node.is_na and node.logged_lines.size() == lines_before + 1
	na_ok = na_ok and node.logged_lines[node.logged_lines.size() - 1] == "bmsail: sun n/a"
	na_ok = na_ok and is_equal_approx(node.applied_elevation, SkySun.DEFAULT_ELEVATION_DEG)
	na_ok = na_ok and is_equal_approx(node.applied_azimuth, SkySun.DEFAULT_AZIMUTH_DEG)
	na_ok = na_ok and (absf(node.applied_elevation - guessed.x) > 1.0 or _ang_delta(node.applied_azimuth, guessed.y) > 1.0)
	na_ok = na_ok and is_equal_approx(node.sun.light_energy, SkySun.DAY_SUN_ENERGY)
	print("sun missing input n/a ", "OK" if na_ok else "FAIL")
	ok = ok and na_ok
	var credits_ok := SkySun.CREDIT_EN.find("CC0") >= 0 and SkySun.CREDIT_FR.find("CC0") >= 0 and SkySun.CREDIT_EN != SkySun.CREDIT_FR
	print("sun credits ", "OK" if credits_ok else "FAIL")
	ok = ok and credits_ok
	ok = _sky_file() and ok
	node.queue_free()
	return ok

func _sky_unix(year: int, month: int, day: int, hour: int, minute: int, second: int) -> float:
	return float(Time.get_unix_time_from_datetime_dict({
		"year": year, "month": month, "day": day, "hour": hour, "minute": minute, "second": second,
	}))

func _ang_delta(got: float, expected: float) -> float:
	return absf(fposmod(got - expected + 180.0, 360.0) - 180.0)

func _sky_file() -> bool:
	var path := "res://assets/sky/kloofendal_overcast_puresky_1k.hdr"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("FAIL sky file missing")
		return false
	var nbytes := f.get_length()
	var head := f.get_buffer(1024).get_string_from_utf8()
	f.close()
	var re := RegEx.new()
	re.compile("-Y\\s+(\\d+)\\s+\\+X\\s+(\\d+)")
	var found := re.search(head)
	if found == null:
		print("FAIL sky header")
		return false
	var height := int(found.get_string(1))
	var width := int(found.get_string(2))
	var size_ok := nbytes <= SkySun.HDRI_BYTE_CAP and width <= 2048 and height <= 2048 and width > 0 and height > 0
	print("sky file ", width, "x", height, " bytes ", nbytes, " ", "OK" if size_ok else "FAIL")
	var ok := size_ok
	var imported := ProjectSettings.globalize_path("res://.godot/imported")
	var dir := DirAccess.open(imported)
	if dir == null:
		print("FAIL sky import cache missing")
		return false
	var saw := false
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("kloofendal_overcast_puresky_1k.hdr") and name.ends_with(".ctex"):
			saw = true
			var packed := FileAccess.open(imported.path_join(name), FileAccess.READ)
			var packed_n := packed.get_length()
			packed.close()
			var packed_ok := packed_n <= SkySun.HDRI_BYTE_CAP
			print("sky import ", name, " bytes ", packed_n, " ", "OK" if packed_ok else "FAIL")
			ok = ok and packed_ok
		name = dir.get_next()
	dir.list_dir_end()
	if not saw:
		print("FAIL sky ctex missing")
		ok = false
	return ok

## Published polar anchors through BoatPhysics, NaN, lag, wave factor, wind identity.
## Tolerance on the four published points is 0.35 kn, the same band as the polar table check.

func _boat_physics(polar_table: Polar) -> bool:
	var ok := true
	ok = _physics_points(polar_table) and ok
	ok = _physics_nan(polar_table) and ok
	ok = _physics_steady(polar_table) and ok
	ok = _physics_wave(polar_table) and ok
	ok = _physics_wind(polar_table) and ok
	ok = _physics_hud() and ok
	ok = _physics_rejected_peak() and ok
	return ok

func _physics_points(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var points := {
		"TWA 90 TWS 11.5": [90.0, 11.5, 7.8, false],
		"TWA 90 TWS 14": [90.0, 14.0, 8.5, false],
		"TWA 55 TWS 22.5": [55.0, 22.5, 8.3, true],
		"TWA 120 TWS 22.5": [120.0, 22.5, 10.0, false],
	}
	var ok := true
	for name in points:
		var c: Array = points[name]
		var twa := float(c[0])
		var tws := float(c[1])
		var published := float(c[2])
		var lower_bound: bool = bool(c[3])
		var out := phys.step({}, twa, tws, 0.0, BoatPhysics.SUBSTEP_S)
		var got := float(out["speed_kn"])
		var table := polar_table.speed(twa, tws)
		var good := is_finite(got) and absf(got - table) < 0.0001
		good = good and absf(table - published) < 0.35
		good = good and got <= table + 0.0001
		if lower_bound:
			good = good and got >= 8.0
		print("physics ", name, " -> ", "%.2f" % got, " table ", "%.2f" % table, " published ~", published, " tol 0.35 ", "OK" if good else "FAIL")
		ok = ok and good
	return ok

func _physics_nan(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var ok := true
	var cases := [[NAN, 14.0], [90.0, NAN], [NAN, NAN]]
	for c in cases:
		var state := {"speed_kn": 4.0, "remain_s": 0.0}
		var out := phys.step(state, float(c[0]), float(c[1]), 1.0, BoatPhysics.SUBSTEP_S)
		var good := is_nan(float(out["speed_kn"])) and is_nan(float(out["heel_deg"])) and is_nan(float(out["leeway_deg"]))
		good = good and float(out["distance_nm"]) == 0.0
		good = good and is_nan(float(state["speed_kn"]))
		print("physics nan twa=", c[0], " tws=", c[1], " ", "OK" if good else "FAIL")
		ok = ok and good
	var neg := phys.step({}, 90.0, -3.0, 0.0, BoatPhysics.SUBSTEP_S)
	var neg_ok := is_nan(float(neg["speed_kn"])) and float(neg["distance_nm"]) == 0.0
	print("physics negative tws ", "OK" if neg_ok else "FAIL")
	ok = ok and neg_ok
	var bare := BoatPhysics.new()
	bare.polar = Polar.new()
	var empty := bare.step({}, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var empty_ok := is_nan(float(empty["speed_kn"])) and float(empty["distance_nm"]) == 0.0
	print("physics empty polar ", "OK" if empty_ok else "FAIL")
	ok = ok and empty_ok
	var scale_ok := BoatPhysics.SIM_TIME_SCALE == 1.0
	var known := phys.step({}, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var spd := float(known["speed_kn"])
	scale_ok = scale_ok and is_equal_approx(float(known["sim_dt_s"]), BoatPhysics.SUBSTEP_S)
	scale_ok = scale_ok and is_equal_approx(float(known["distance_nm"]), spd * BoatPhysics.SUBSTEP_S / 3600.0)
	print("physics sim_time_scale 1 ", "OK" if scale_ok else "FAIL")
	ok = ok and scale_ok
	return ok

func _physics_steady(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var state := {"speed_kn": 0.0, "remain_s": 0.0}
	var first := phys.step(state, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var polar_kn := float(first["polar_kn"])
	var lag_ok := float(first["speed_kn"]) > 0.0 and float(first["speed_kn"]) < polar_kn
	var over := float(first["speed_kn"]) > polar_kn + 0.000001
	for _i in 799:
		var step := phys.step(state, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
		if float(step["speed_kn"]) > float(step["polar_kn"]) + 0.000001:
			over = true
		first = step
	var steady := absf(float(first["speed_kn"]) - polar_kn * float(first["wave_factor"])) < 0.001
	steady = steady and is_equal_approx(float(first["wave_factor"]), 1.0)
	var high := {"speed_kn": 30.0, "remain_s": 0.0}
	var capped := phys.step(high, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var cap_ok := float(capped["speed_kn"]) <= polar_kn + 0.000001
	var good := lag_ok and steady and cap_ok and not over
	print("physics steady hs0 ", "%.3f" % float(first["speed_kn"]), " polar ", "%.3f" % polar_kn, " ", "OK" if good else "FAIL")
	return good

func _physics_wave(polar_table: Polar) -> bool:
	BoatPhysics.reset_wave_drag_notice()
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var calm := phys.step({}, 90.0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var calm_ok := BoatPhysics.wave_drag_na_count == 0 and is_equal_approx(float(calm["wave_factor"]), 1.0)
	var miss := phys.step({}, 90.0, 14.0, NAN, BoatPhysics.SUBSTEP_S)
	var again := phys.step({}, 90.0, 14.0, NAN, BoatPhysics.SUBSTEP_S)
	var miss_ok := is_equal_approx(float(miss["wave_factor"]), 1.0) and is_equal_approx(float(again["wave_factor"]), 1.0)
	miss_ok = miss_ok and BoatPhysics.wave_drag_na_count == 1
	miss_ok = miss_ok and BoatPhysics.wave_drag_na_line == "bmsail: wave drag n/a"
	var neg := phys.step({}, 90.0, 14.0, -1.0, BoatPhysics.SUBSTEP_S)
	miss_ok = miss_ok and is_equal_approx(float(neg["wave_factor"]), 1.0) and BoatPhysics.wave_drag_na_count == 1
	var hs := 2.0
	var ratio := hs / BoatSpec.LWL_M
	var expect := 1.0 / (1.0 + BoatPhysics.WAVE_DRAG_K * ratio * ratio)
	var state := {"speed_kn": 0.0, "remain_s": 0.0}
	var last := {}
	var over := false
	for _i in 800:
		last = phys.step(state, 90.0, 14.0, hs, BoatPhysics.SUBSTEP_S)
		if float(last["speed_kn"]) > float(last["polar_kn"]) + 0.000001:
			over = true
	var target := float(last["polar_kn"]) * expect
	var steady := absf(float(last["wave_factor"]) - expect) < 0.000001
	steady = steady and absf(float(last["speed_kn"]) - target) < 0.001
	steady = steady and float(last["speed_kn"]) <= float(last["polar_kn"]) + 0.000001
	var good := calm_ok and miss_ok and steady and not over
	print("physics wave steady ", "%.3f" % float(last["speed_kn"]), " target ", "%.3f" % target, " ", "OK" if good else "FAIL")
	return good

func _physics_wind(polar_table: Polar) -> bool:
	var files := WeatherStore.list_baked()
	if files.is_empty():
		print("FAIL physics wind: no baked file")
		return false
	var store := WeatherStore.new()
	if not store.load_file(files[0]):
		print("FAIL physics wind load")
		return false
	var doc := _read_json(files[0])
	var samples: Array = doc.get("samples", [])
	if samples.is_empty():
		print("FAIL physics wind samples")
		return false
	var sample: Dictionary = samples[0]
	var hours: Array = sample["hours"]
	var baked := NAN
	var hour_i := -1
	for i in hours.size():
		var hour: Dictionary = hours[i]
		if hour.get("wind_speed_10m") == null:
			continue
		baked = float(hour["wind_speed_10m"])
		hour_i = i
		break
	if hour_i < 0 or is_nan(baked):
		print("FAIL physics wind: no numeric TWS")
		return false
	var got := store.at(float(sample["nm"]), float(hour_i), "wind_speed_10m")
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var out := phys.step({}, 90.0, got, 0.0, BoatPhysics.SUBSTEP_S)
	var direct := polar_table.speed(90.0, baked)
	# Counterfactual only: the same baked wind plus five percent. Not used as an input.
	var boosted := polar_table.speed(90.0, baked * (1.0 + 0.05))
	var good := got == baked
	good = good and float(out["tws_kn"]) == baked
	good = good and float(out["tws_kn"]) == got
	good = good and float(out["polar_kn"]) == direct
	good = good and (boosted == direct or float(out["polar_kn"]) != boosted)
	print("physics wind baked=", baked, " store=", got, " polar=", out["polar_kn"], " boosted=", boosted, " ", "OK" if good else "FAIL")
	return good

func _physics_hud() -> bool:
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var en := BoatPhysics.hud_motion_line("en", NAN, NAN)
	var fr := BoatPhysics.hud_motion_line("fr", NAN, NAN)
	var shown := BoatPhysics.hud_motion_line("en", 2.0, -1.5)
	var frn := BoatPhysics.hud_motion_line("fr", 2.0, 1.0)
	# PICO-42 moved the speed wording into the table (ui_strings.gd), main.gd uses it.
	var ui_src := FileAccess.get_file_as_string("res://scripts/ui_strings.gd")
	var good := ui_src.find("Vitesse (polaire ESTIMÉE)") >= 0
	good = good and ui_src.find("Speed (ESTIMATED polar)") >= 0
	good = good and main_src.find("HudPanel.strip") >= 0
	good = good and main_src.find("hud_motion_line") >= 0
	good = good and en == "Heel (ESTIMATED) n/a°  ·  Leeway (ESTIMATED) n/a°"
	good = good and fr == "Gîte (ESTIMÉE) n/a°  ·  Dérive (ESTIMÉE) n/a°"
	good = good and shown.find("2.0") >= 0 and shown.find("-1.5") >= 0 and shown.find("ESTIMATED") >= 0
	good = good and frn.find("Gîte") >= 0 and frn.find("Dérive") >= 0 and frn.find("ESTIMÉE") >= 0
	print("physics HUD EN/FR ", "OK" if good else "FAIL")
	if not good:
		print("en=[", en, "] fr=[", fr, "]")
	return good

func _physics_rejected_peak() -> bool:
	var raw := FileAccess.get_file_as_string("res://data/cruising-cat-46-estimate.txt")
	var needle := "15." + "15"
	var good := raw.find(needle) < 0
	print("physics rejected peak absent ", "OK" if good else "FAIL")
	return good

## PICO-41: helm and sheet controls, 0 kn start, speed lag on sim time.
func _helm_controls(polar_table: Polar) -> bool:
	var ok := true
	ok = _helm_action_map() and ok
	ok = _helm_offset() and ok
	ok = _helm_autopilot() and ok
	ok = _helm_yaw_cap() and ok
	ok = _helm_trim() and ok
	ok = _helm_zero_start(polar_table) and ok
	ok = _helm_sim_lag(polar_table) and ok
	ok = _helm_twa(polar_table) and ok
	ok = _helm_nan_wind(polar_table) and ok
	return ok

func _helm_action_map() -> bool:
	var good := HelmInput.ACTIONS.size() == 6
	for a in HelmInput.ACTIONS:
		if not InputMap.has_action(a):
			print("FAIL helm action missing ", a)
			good = false
			continue
		var key := false
		var pad := false
		for ev in InputMap.action_get_events(a):
			if ev is InputEventKey:
				key = true
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				pad = true
		if not (key and pad):
			print("FAIL helm action ", a, " key=", key, " pad=", pad)
			good = false
	print("helm action map 6 actions keyboard+gamepad ", "OK" if good else "FAIL")
	return good

func _helm_offset() -> bool:
	var h := HelmInput.new()
	h.toggle_autopilot()
	var dt := 1.0 / 60.0
	h.update_helm(0.0, 0.0, dt)
	var smooth := true
	var prev := h.heading_deg
	for _i in 60 * 20:
		h.update_helm(0.0, 1.0, dt)
		if absf(angle_difference(deg_to_rad(prev), deg_to_rad(h.heading_deg))) > deg_to_rad(HelmInput.YAW_RATE_MAX_DEG_S * dt) + 0.000001:
			smooth = false
		prev = h.heading_deg
	var clamp_ok := is_equal_approx(h.offset_deg, HelmInput.HELM_MAX_OFFSET_DEG)
	for _i in 60 * 20:
		h.update_helm(0.0, -1.0, dt)
	clamp_ok = clamp_ok and is_equal_approx(h.offset_deg, -HelmInput.HELM_MAX_OFFSET_DEG)
	h.centre()
	var max_step := 0.0
	var before := h.offset_deg
	for _i in 60 * 15:
		h.update_helm(0.0, 0.0, dt)
		max_step = maxf(max_step, absf(h.offset_deg - before))
		before = h.offset_deg
	var centre_ok := h.offset_deg == 0.0 and not h.centring and not h.autopilot
	centre_ok = centre_ok and max_step <= HelmInput.CENTRE_RATE_DEG_S * dt + 0.000001
	for _i in 60 * 15:
		h.update_helm(0.0, 0.0, dt)
	centre_ok = centre_ok and (absf(h.heading_deg) < 0.001 or absf(h.heading_deg - 360.0) < 0.001)
	var good := clamp_ok and centre_ok and smooth
	print("helm offset clamp ", h.HELM_MAX_OFFSET_DEG, " return-to-centre smooth ", "OK" if good else "FAIL")
	return good

func _helm_autopilot() -> bool:
	var h := HelmInput.new()
	var dt := 1.0 / 60.0
	var start := h.update_helm(100.0, 0.0, dt)
	var good := h.autopilot and is_equal_approx(start, 100.0)
	for _i in 60 * 3:
		h.update_helm(100.0, 1.0, dt)
	good = good and not h.autopilot and h.offset_deg > 0.0
	var off := h.offset_deg
	for _i in 60:
		h.update_helm(100.0, 0.0, dt)
	good = good and is_equal_approx(h.offset_deg, off)
	h.toggle_autopilot()
	for _i in 60 * 20:
		h.update_helm(100.0, 0.0, dt)
	good = good and h.autopilot and h.offset_deg == 0.0 and absf(h.heading_deg - 100.0) < 0.001
	var en := h.helm_line("en")
	var fr := h.helm_line("fr")
	good = good and en.begins_with("Helm: autopilot") and fr.begins_with("Barre : pilote auto")
	h.toggle_autopilot()
	good = good and h.helm_line("en").begins_with("Helm: manual") and h.helm_line("fr").begins_with("Barre : manuelle")
	print("helm autopilot rejoin ", "OK" if good else "FAIL")
	return good

## Course jump at a leg point: no snap, yaw rate capped. No roll is set here.
func _helm_yaw_cap() -> bool:
	var h := HelmInput.new()
	var dt := 1.0 / 72.0
	h.update_helm(350.0, 0.0, dt)
	var prev := h.heading_deg
	var good := true
	for _i in 72 * 20:
		h.update_helm(80.0, 0.0, dt)
		var step := absf(fposmod(h.heading_deg - prev + 180.0, 360.0) - 180.0)
		if step > HelmInput.YAW_RATE_MAX_DEG_S * dt + 0.000001:
			good = false
		prev = h.heading_deg
	good = good and absf(h.heading_deg - 80.0) < 0.001
	var src := FileAccess.get_file_as_string("res://scripts/helm_input.gd")
	good = good and src.find("rotation") < 0
	print("helm yaw cap ", HelmInput.YAW_RATE_MAX_DEG_S, " deg/s no snap ", "OK" if good else "FAIL")
	return good

func _helm_trim() -> bool:
	var h := HelmInput.new()
	var target := Boat.trim_target_deg(70.0)
	var good := is_equal_approx(target, 38.5) and is_nan(Boat.trim_target_deg(NAN))
	good = good and h.trim_state(target) == HelmInput.TRIM_OK
	good = good and is_equal_approx(h.boom_deg(target), target)
	h.update_sheet(1.0, target, 1.0)
	good = good and is_equal_approx(h.sheet_deg, target - HelmInput.SHEET_RATE_DEG_S)
	good = good and h.trim_state(target) == HelmInput.TRIM_OVER
	h.sheet_deg = target + HelmInput.TRIM_TOLERANCE_DEG + 1.0
	good = good and h.trim_state(target) == HelmInput.TRIM_EASED
	h.sheet_deg = target + 1.0
	good = good and h.trim_state(target) == HelmInput.TRIM_OK
	h.update_sheet(-1.0, target, 100.0)
	good = good and h.sheet_deg == HelmInput.SHEET_MAX_DEG
	h.update_sheet(1.0, target, 100.0)
	good = good and h.sheet_deg == HelmInput.SHEET_MIN_DEG
	var lines := {
		"en over": [HelmInput.trim_line("en", HelmInput.TRIM_OVER), "Sheet: over-trimmed"],
		"en eased": [HelmInput.trim_line("en", HelmInput.TRIM_EASED), "Sheet: eased"],
		"en ok": [HelmInput.trim_line("en", HelmInput.TRIM_OK), "Sheet: trimmed"],
		"fr over": [HelmInput.trim_line("fr", HelmInput.TRIM_OVER), "Écoute : bordée"],
		"fr eased": [HelmInput.trim_line("fr", HelmInput.TRIM_EASED), "Écoute : choquée"],
		"fr ok": [HelmInput.trim_line("fr", HelmInput.TRIM_OK), "Écoute : réglée"],
		"en na": [HelmInput.trim_line("en", h.trim_state(NAN)), "Sheet: n/a"],
		"fr na": [HelmInput.trim_line("fr", h.trim_state(NAN)), "Écoute : n/a"],
	}
	for k in lines:
		var pair: Array = lines[k]
		if pair[0] != pair[1]:
			print("FAIL helm trim ", k, " [", pair[0], "]")
			good = false
	# No trim-loss coefficient: BoatPhysics has no sheet input.
	var phys_src := FileAccess.get_file_as_string("res://scripts/boat_physics.gd")
	good = good and phys_src.find("sheet") < 0 and phys_src.find("trim") < 0
	print("helm trim indicator EN/FR, speed unchanged ", "OK" if good else "FAIL")
	return good

func _helm_zero_start(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var state := BoatPhysics.start_state()
	var good := float(state["speed_kn"]) == 0.0
	var out := phys.step(state, 90.0, 14.0, 0.0, 1.0 / 60.0, 1.0)
	var polar_kn := float(out["polar_kn"])
	good = good and float(out["speed_kn"]) >= 0.0 and float(out["speed_kn"]) < 0.1 * polar_kn
	for _i in 60 * 30:
		out = phys.step(state, 90.0, 14.0, 0.0, 1.0 / 60.0, 1.0)
	good = good and absf(float(out["speed_kn"]) - polar_kn) < 0.01
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	good = good and main_src.find("phys_state = BoatPhysics.start_state()") >= 0
	good = good and main_src.find("phys_state = {}") < 0
	print("helm 0 kn start -> ", "%.3f" % float(out["speed_kn"]), " polar ", "%.3f" % polar_kn, " ", "OK" if good else "FAIL")
	return good

## 4 s of sim time gives the same speed at x1 (4 s real) and x120 (1/30 s real).
func _helm_sim_lag(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var results := {}
	var good := true
	for scale in [1.0, 120.0]:
		var state := BoatPhysics.start_state()
		var real_dt := 1.0 / 60.0
		var frames := int(round(BoatPhysics.SPEED_LAG_S / (real_dt * scale)))
		var sim := 0.0
		var nm := 0.0
		var out := {}
		if frames < 1:
			frames = 1
		for _i in frames:
			out = phys.step(state, 90.0, 14.0, 0.0, real_dt, scale)
			sim += float(out["sim_dt_s"])
			nm += float(out["distance_nm"])
		var polar_kn := float(out["polar_kn"])
		var expect := polar_kn * (1.0 - exp(-1.0))
		var spd := float(out["speed_kn"])
		# Tolerance: one 0.05 s sub-step of the lag (a frame remainder waits).
		var ok := absf(sim - BoatPhysics.SPEED_LAG_S) < 0.001 and absf(spd - expect) < 0.05
		ok = ok and nm > 0.0 and nm < polar_kn * sim / 3600.0
		print("helm lag on sim time x", scale, " frames ", frames, " sim ", "%.3f" % sim, " s speed ", "%.3f" % spd, " expect ", "%.3f" % expect, " ", "OK" if ok else "FAIL")
		results[scale] = spd
		good = good and ok
	good = good and absf(float(results[1.0]) - float(results[120.0])) < 0.05
	var paused := BoatPhysics.start_state()
	var p_out := phys.step(paused, 90.0, 14.0, 0.0, 0.0, 120.0)
	good = good and float(p_out["sim_dt_s"]) == 0.0 and float(paused["speed_kn"]) == 0.0
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	good = good and main_src.find("0.0 if paused else dt, time_scale)") >= 0
	good = good and main_src.find("* time_scale\n") < 0
	return good

func _helm_twa(polar_table: Polar) -> bool:
	var h := HelmInput.new()
	var dt := 1.0 / 60.0
	var heading := h.update_helm(180.0, 0.0, dt)
	var twa0 := HelmInput.twa_deg(270.0, heading)
	var good := is_equal_approx(twa0, 90.0)
	for _i in 60 * 30:
		heading = h.update_helm(180.0, -1.0, dt)
	var twa1 := HelmInput.twa_deg(270.0, heading)
	good = good and is_equal_approx(heading, 120.0) and is_equal_approx(twa1, 150.0)
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var a := phys.step({}, twa0, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	var b := phys.step({}, twa1, 14.0, 0.0, BoatPhysics.SUBSTEP_S)
	good = good and float(b["polar_kn"]) == polar_table.speed(150.0, 14.0)
	good = good and float(a["polar_kn"]) != float(b["polar_kn"])
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	good = good and main_src.find("HelmInput.twa_deg(wdir, _heading)") >= 0
	good = good and main_src.find("_heading = _course_at") < 0
	print("helm TWA from helmed heading ", "%.1f" % twa0, " -> ", "%.1f" % twa1, " ", "OK" if good else "FAIL")
	return good

func _helm_nan_wind(polar_table: Polar) -> bool:
	var phys := BoatPhysics.new()
	phys.polar = polar_table
	var twa := HelmInput.twa_deg(NAN, 90.0)
	var state := BoatPhysics.start_state()
	var out := phys.step(state, twa, NAN, 1.0, 1.0 / 60.0, 120.0)
	var h := HelmInput.new()
	var target := Boat.trim_target_deg(twa)
	h.update_sheet(1.0, target, 1.0)
	var good := is_nan(twa) and is_nan(float(out["speed_kn"])) and float(out["distance_nm"]) == 0.0
	good = good and is_nan(h.sheet_deg)
	good = good and HelmInput.trim_line("en", h.trim_state(target)) == "Sheet: n/a"
	good = good and BoatPhysics.hud_motion_line("fr", float(out["heel_deg"]), float(out["leeway_deg"])).find("n/a") >= 0
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	good = good and main_src.find('"n/a" if is_nan(v)') >= 0
	print("helm NaN wind -> n/a ", "OK" if good else "FAIL")
	return good

## PICO-23: ocean shader, absent sea, baked passthrough, finite uniforms, LOD cost.
func _ocean_surface() -> bool:
	var ok := true
	var sh = load(OceanSurface.SHADER_PATH)
	var code := (sh as Shader).code if sh is Shader else ""
	var shader_ok := sh is Shader and code.find("foam_enabled") >= 0 and code.find("fade_start_m") >= 0
	print("ocean shader loads ", "OK" if shader_ok else "FAIL")
	ok = ok and shader_ok
	# Absent sea: drawn hs 0 and foam off, no default period or direction.
	var absent_cases := [[NAN, NAN, NAN], [1.2, NAN, 290.0], [1.2, 8.0, NAN], [1.2, 0.0, 290.0], [-1.0, 8.0, 290.0], [INF, 8.0, 290.0]]
	for c in absent_cases:
		var u := OceanSurface.uniforms_for(SeaState.resolve(float(c[0]), float(c[1]), float(c[2])))
		var good := float(u["hs"]) == 0.0 and float(u["foam_enabled"]) == 0.0
		good = good and _not_invented(float(u["wave_period"]), float(c[1]), 7.0)
		good = good and _not_invented(float(u["wave_dir_deg"]), float(c[2]), 270.0)
		if not good:
			print("FAIL ocean absent ", c, " -> ", u)
		ok = ok and good
	# Finite baked Hs is passed through unchanged.
	var baked := OceanSurface.uniforms_for(SeaState.resolve(1.2, 8.0, 290.0))
	var pass_ok := float(baked["hs"]) == 1.2 and float(baked["wave_period"]) == 8.0 and float(baked["wave_dir_deg"]) == 290.0 and float(baked["foam_enabled"]) == 1.0
	print("ocean baked hs 1.2 passthrough ", "OK" if pass_ok else "FAIL")
	ok = ok and pass_ok
	# Uniforms stay finite for non-finite period or direction.
	var fin_ok := true
	for c in [[1.2, NAN, 290.0], [1.2, INF, 290.0], [1.2, 8.0, NAN], [1.2, 8.0, -INF], [NAN, NAN, NAN]]:
		var u2 := OceanSurface.uniforms_for(SeaState.resolve(float(c[0]), float(c[1]), float(c[2])))
		for key in u2:
			if not is_finite(float(u2[key])):
				print("FAIL ocean uniform not finite ", key, " for ", c)
				fin_ok = false
	print("ocean uniforms finite ", "OK" if fin_ok else "FAIL")
	ok = ok and fin_ok
	# Node: shader parameters on the material match the helper.
	var node := OceanSurface.new()
	node.apply_sea(SeaState.resolve(NAN, NAN, NAN), NAN)
	var node_ok := float(node.mat.get_shader_parameter("hs")) == 0.0 and float(node.mat.get_shader_parameter("foam_enabled")) == 0.0
	node_ok = node_ok and is_finite(float(node.mat.get_shader_parameter("travel_time")))
	node.apply_sea(SeaState.resolve(1.2, 8.0, 290.0), 3.0)
	node_ok = node_ok and float(node.mat.get_shader_parameter("hs")) == 1.2 and float(node.mat.get_shader_parameter("foam_enabled")) == 1.0
	node.follow(Vector3(3.7, 5.0, -1.2))
	node_ok = node_ok and node.position.is_equal_approx(Vector3(2.5, 0.0, 0.0))
	print("ocean node uniforms and follow ", "OK" if node_ok else "FAIL")
	ok = ok and node_ok
	# Cost: triangles logged before/after, draw calls within the +2 limit.
	var before := OceanSurface.triangle_count(OceanSurface.legacy_mesh())
	var after := OceanSurface.triangle_count(node.mesh)
	var draws := node.mesh.get_surface_count()
	var lines := OceanSurface.axis_lines()
	var cost_ok := after > 0 and after < before and draws >= 1 and draws <= 2
	cost_ok = cost_ok and is_equal_approx(lines[0], -OceanSurface.SIZE_M * 0.5) and is_equal_approx(lines[lines.size() - 1], OceanSurface.SIZE_M * 0.5)
	print("ocean triangles before ", before, " after ", after, " draw calls ", draws, " (limit 2) ", "OK" if cost_ok else "FAIL")
	ok = ok and cost_ok
	node.free()
	# Existing absent-sea EN/FR labels still appear.
	var lab_ok := SeaState.hud_line("en", 1.2, NAN, 290.0) == "Sea state: data absent"
	lab_ok = lab_ok and SeaState.hud_line("fr", 1.2, NAN, 290.0) == "État de la mer : données absentes"
	print("ocean absent labels EN/FR ", "OK" if lab_ok else "FAIL")
	ok = ok and lab_ok
	# main.gd delegates the ocean to OceanSurface only.
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var main_ok := main_src.find("OceanSurface.new()") >= 0 and main_src.find("ocean.apply_sea(sea") >= 0 and main_src.find("PlaneMesh") < 0
	print("ocean main.gd uses OceanSurface ", "OK" if main_ok else "FAIL")
	ok = ok and main_ok
	return ok


## PICO-31: date picker from baked metadata, fixed UTC clock, no invented values.
func _date_picker() -> bool:
	var ok := true
	var picker := SailDatePicker.new()
	picker.build()
	var dates: Array[String] = []
	for e in picker.entries:
		dates.append(str(e["departure_date_utc"]))
	var cat_ok := dates.has("2026-07-14") and dates.has("2026-12-03") and dates.has("2026-12-10") and dates.has("2027-05-15")
	cat_ok = cat_ok and picker.entries.size() == WeatherStore.list_baked().size()
	print("date catalogue baked departures ", dates, " ", "OK" if cat_ok else "FAIL")
	ok = ok and cat_ok

	var rea := picker.resolve("2026-07-14", "2026-12-08")
	var rea_store := WeatherStore.new()
	var rea_loaded := str(rea["path"]) != "" and rea_store.load_file(str(rea["path"]))
	var rea_ok := bool(rea["ok"]) and str(rea["mode"]) == "reanalysis" and rea_loaded
	rea_ok = rea_ok and str(rea["label_en"]) == rea_store.label("en") and str(rea["label_fr"]) == rea_store.label("fr")
	rea_ok = rea_ok and is_finite(rea_store.at(30.0, 0.0, "wind_speed_10m"))
	print("date 2026-07-14 reanalysis EN/FR ", "OK" if rea_ok else "FAIL")
	ok = ok and rea_ok

	var edge := ""
	var outside := ""
	for e in picker.entries:
		if str(e["departure_date_utc"]) == "2026-07-14":
			edge = str(e["coverage_end"])
			outside = SailDatePicker.add_days(edge, 1)
	var edge_r := picker.resolve(edge, "2026-12-08")
	var edge_ok := edge != "" and bool(edge_r["ok"]) and str(edge_r["mode"]) == "reanalysis"
	edge_ok = edge_ok and str(edge_r["label_en"]) == str(rea["label_en"]) and str(edge_r["label_fr"]) == str(rea["label_fr"])
	print("date reanalysis coverage edge ", edge, " ", "OK" if edge_ok else "FAIL")
	ok = ok and edge_ok

	var out_r := picker.resolve(outside, "2026-12-08")
	var out_ok := outside != "" and bool(out_r["no_data"]) and not bool(out_r["ok"])
	out_ok = out_ok and str(out_r["label_en"]) == "No data for this date" and str(out_r["label_fr"]) == "Pas de données pour cette date"
	out_ok = out_ok and str(out_r["path"]) == ""
	print("date one day outside coverage ", outside, " no-data n/a ", "OK" if out_ok else "FAIL")
	ok = ok and out_ok

	var fc := picker.resolve("2026-12-10", "2026-12-08")
	var fc_store := WeatherStore.new()
	var fc_loaded := str(fc["path"]) != "" and fc_store.load_file(str(fc["path"]))
	var fc_ok := bool(fc["ok"]) and not bool(fc["stale_forecast"]) and str(fc["mode"]) == "forecast" and fc_loaded
	fc_ok = fc_ok and str(fc["label_en"]) == fc_store.label("en") and str(fc["label_fr"]) == fc_store.label("fr")
	fc_ok = fc_ok and str(fc["label_en"]).findn("forecast") >= 0
	print("date 2026-12-10 clock 2026-12-08 forecast EN/FR ", "OK" if fc_ok else "FAIL")
	ok = ok and fc_ok

	var on_day := picker.resolve("2026-12-10", "2026-12-10")
	var after := picker.resolve("2026-12-10", "2026-12-11")
	var edge_fc_ok := bool(on_day["ok"]) and not bool(on_day["stale_forecast"])
	edge_fc_ok = edge_fc_ok and str(on_day["label_en"]) == fc_store.label("en")
	edge_fc_ok = edge_fc_ok and bool(after["stale_forecast"]) and str(after["label_en"]) != fc_store.label("en") and str(after["label_fr"]) != fc_store.label("fr")
	edge_fc_ok = edge_fc_ok and str(after["label_en"]) == SailDatePicker.STALE_EN and str(after["label_fr"]) == SailDatePicker.STALE_FR
	edge_fc_ok = edge_fc_ok and str(after["path"]) == str(fc["path"])
	print("date forecast edge clock on departure and day after ", "OK" if edge_fc_ok else "FAIL")
	ok = ok and edge_fc_ok

	var clim := picker.resolve("2027-05-15", "2026-12-08")
	var clim_store := WeatherStore.new()
	var clim_loaded := str(clim["path"]) != "" and clim_store.load_file(str(clim["path"]))
	var clim_ok := bool(clim["ok"]) and str(clim["mode"]) == "climatology" and clim_loaded
	clim_ok = clim_ok and str(clim["label_en"]) == clim_store.label("en") and str(clim["label_fr"]) == clim_store.label("fr")
	clim_ok = clim_ok and str(clim["label_en"]).findn("NOT a forecast") >= 0
	clim_ok = clim_ok and str(clim["label_fr"]).findn("PAS une prévision") >= 0
	print("date 2027-05-15 climatology EN/FR not a forecast ", "OK" if clim_ok else "FAIL")
	ok = ok and clim_ok

	# Fixed clocks D-7, D0, D+15 relative to the baked forecast departure.
	var dep := "2026-12-10"
	var d_m7 := SailDatePicker.add_days(dep, -7)
	var d_0 := dep
	var d_p15 := SailDatePicker.add_days(dep, 15)
	var c_m7 := picker.resolve(dep, d_m7)
	var c_0 := picker.resolve(dep, d_0)
	var c_p15 := picker.resolve(dep, d_p15)
	var clocks_ok := d_m7 == "2026-12-03" and d_p15 == "2026-12-25"
	clocks_ok = clocks_ok and not bool(c_m7["stale_forecast"]) and str(c_m7["label_en"]) == fc_store.label("en")
	clocks_ok = clocks_ok and not bool(c_0["stale_forecast"]) and str(c_0["mode"]) == "forecast"
	clocks_ok = clocks_ok and bool(c_p15["stale_forecast"]) and str(c_p15["label_en"]) == SailDatePicker.STALE_EN
	var miss_m7 := picker.resolve(outside, d_m7)
	var miss_0 := picker.resolve(outside, d_0)
	var miss_p15 := picker.resolve(outside, d_p15)
	clocks_ok = clocks_ok and bool(miss_m7["no_data"]) and bool(miss_0["no_data"]) and bool(miss_p15["no_data"])
	print("date clocks D-7 ", d_m7, " D0 ", d_0, " D+15 ", d_p15, " ", "OK" if clocks_ok else "FAIL")
	ok = ok and clocks_ok

	var a := picker.resolve("2026-07-14", "2026-12-08")
	var b := picker.resolve("2026-12-03", "2026-12-08")
	var sa := WeatherStore.new()
	var sb := WeatherStore.new()
	sa.load_file(str(a["path"]))
	sb.load_file(str(b["path"]))
	var wa := sa.at(30.0, 0.0, "wind_speed_10m")
	var wb := sb.at(30.0, 0.0, "wind_speed_10m")
	var change_ok := str(a["path"]) != str(b["path"]) and is_finite(wa) and is_finite(wb) and wa != wb
	change_ok = change_ok and str(b["mode"]) == "analysis"
	change_ok = change_ok and str(b["label_en"]) == sb.label("en") and str(b["label_fr"]) == sb.label("fr")
	var missing := sa.at(30.0, 0.0, "no_such_weather_key")
	change_ok = change_ok and is_nan(missing)
	print("date change loads other baked values, missing stays n/a ", "OK" if change_ok else "FAIL")
	ok = ok and change_ok

	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var wire_ok := main_src.find("SailDatePicker") >= 0 and main_src.find("KEY_COMMA") >= 0
	wire_ok = wire_ok and main_src.find("KEY_N: _load_index(file_idx + 1)") >= 0
	wire_ok = wire_ok and main_src.find("KEY_B: _load_index(file_idx - 1)") >= 0
	print("date main.gd keeps B/N and wires the list ", "OK" if wire_ok else "FAIL")
	ok = ok and wire_ok
	return ok

## PICO-22 props. Helm axis tolerance: 1 degree, and the pivot stays within 1 mm of the centreline.
func _pico22_props(layout: CockpitLayout) -> bool:
	var ok := true
	var required := {
		"Helm/HelmWheel": "Helm",
		"Helm/HelmWheel/HelmSpokes": "Helm",
		"Helm/Pedestal": "Helm",
		"Instruments_Panel/InstrumentPod": "Instruments_Panel",
		"Bridgedeck/CockpitHardware": "Bridgedeck",
		"Bridgedeck/Winches": "Bridgedeck",
		"Bridgedeck/Cleats": "Bridgedeck",
		"Bridgedeck/CockpitTable": "Bridgedeck",
		"Bridgedeck/CompanionwayStep": "Bridgedeck",
		"Hull_Port/BenchPort": "Hull_Port",
		"Hull_Starboard/BenchStarboard": "Hull_Starboard",
	}
	for path in required:
		var node := layout.get_node_or_null(str(path))
		var good := node != null
		if good:
			var anchor := str(required[path])
			good = node.get_parent() != null and (node.get_parent().name == anchor or (node.get_parent().get_parent() != null and node.get_parent().get_parent().name == anchor))
		if not good:
			print("FAIL prop missing or not under its anchor ", path)
		ok = ok and good
	if ok:
		print("cockpit props under anchors OK")
	var tris := 0
	var draws := 0
	for path in ["Helm/HelmWheel/HelmSpokes", "Instruments_Panel/InstrumentPod", "Bridgedeck/CockpitHardware", "Hull_Port/BenchPort", "Hull_Starboard/BenchStarboard"]:
		var mi := layout.get_node_or_null(str(path)) as MeshInstance3D
		if mi == null or mi.mesh == null:
			print("FAIL prop mesh ", path)
			ok = false
			continue
		draws += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			tris += _surface_tris(mi.mesh, s)
		var mat: Material = mi.material_override
		if mat == null or not (mat is StandardMaterial3D):
			print("FAIL prop material ", path)
			ok = false
		elif (mat as StandardMaterial3D).albedo_texture != null:
			print("FAIL prop texture ", path)
			ok = false
	var tri_ok := tris > 0 and tris <= 10000
	var draw_ok := draws > 0 and draws <= 5
	print("props triangles ", tris, " (limit 10000) ", "OK" if tri_ok else "FAIL")
	print("props draw calls ", draws, " (limit 5) ", "OK" if draw_ok else "FAIL")
	ok = ok and tri_ok and draw_ok
	var pivot := layout.get_node_or_null("Helm/HelmWheel") as Node3D
	var axis_ok := pivot != null
	if axis_ok:
		var axis := pivot.global_transform.basis.z.normalized()
		var ang := rad_to_deg(axis.angle_to(Vector3(0, 0, 1)))
		ang = minf(ang, 180.0 - ang)
		var centre := absf(pivot.global_position.x)
		axis_ok = ang <= 1.0 and centre <= 0.001
		print("helm pivot axis angle ", ang, " deg (limit 1), centreline x ", centre, " (limit 0.001) ", "OK" if axis_ok else "FAIL")
	else:
		print("FAIL helm pivot missing")
	ok = ok and axis_ok
	var pod := layout.get_node_or_null("Instruments_Panel/InstrumentPod") as MeshInstance3D
	var pod_ok := pod != null and pod.mesh != null
	if pod_ok:
		var box := pod.global_transform * pod.get_aabb()
		var pod_top := box.position.y + box.size.y
		var panel_top := (layout.get_node("Instruments_Panel") as Node3D).global_position.y + CockpitLayout.PANEL_HEIGHT_M * 0.5
		var eye := (layout.get_node("Origin_Seated") as Node3D).global_position.y
		pod_ok = pod_top <= panel_top + 0.001
		print("instrument pod top ", pod_top, " panel top ", panel_top, " Origin_Seated eye ", eye, " pod above seated eye ", pod_top - eye, " ", "OK" if pod_ok else "FAIL")
	else:
		print("FAIL instrument pod missing")
	ok = ok and pod_ok
	var tex_ok := true
	var dir := DirAccess.open("res://assets")
	if dir != null:
		tex_ok = _textures_within(dir, "res://assets") and tex_ok
	print("prop textures <= 1024 px ", "OK" if tex_ok else "FAIL")
	ok = ok and tex_ok
	var budget := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").get_base_dir().get_base_dir().path_join("docs/PERF-BUDGET.md"))
	var doc_ok := budget.find("10 000") >= 0 and budget.find("4 MB") >= 0
	print("props budget doc ", "OK" if doc_ok else "FAIL")
	ok = ok and doc_ok
	return ok

func _textures_within(dir: DirAccess, prefix: String) -> bool:
	var ok := true
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var path := prefix.path_join(name)
		if dir.current_is_dir():
			if name != "." and name != "..":
				var sub := DirAccess.open(path)
				if sub != null:
					ok = _textures_within(sub, path) and ok
		elif name.ends_with(".png") or name.ends_with(".jpg") or name.ends_with(".hdr") or name.ends_with(".webp"):
			var img := Image.new()
			if img.load(path) == OK and (img.get_width() > 1024 or img.get_height() > 1024):
				print("FAIL texture larger than 1024 px ", path)
				ok = false
		name = dir.get_next()
	dir.list_dir_end()
	return ok

## PICO-25 sail camber, bow wave, wake and rigging.
func _pico25_sail_wake() -> bool:
	var ok := true
	var boat := Boat.new()
	root.add_child(boat)
	var cockpit := load("res://scenes/cockpit.tscn").instantiate() as Node3D
	cockpit.name = "Cockpit"
	boat.add_child(cockpit)
	var helper: RefCounted = preload("res://scripts/sail_wake.gd").new()
	helper.attach(boat)
	var sea_on := {"absent": false, "hs": 1.2}
	var sea_off := {"absent": true, "hs": NAN}
	helper.apply(8.0, true, 6.0, sea_on, 0.0)
	var camber_in: float = helper.camber_m()
	helper.apply(88.0, true, 6.0, sea_on, 0.0)
	var camber_out: float = helper.camber_m()
	var shape_ok := is_finite(camber_in) and is_finite(camber_out) and absf(camber_out) > absf(camber_in) + 0.01
	print("sail camber in ", camber_in, " out ", camber_out, " ", "OK" if shape_ok else "FAIL")
	ok = ok and shape_ok
	helper.apply(40.0, true, 6.0, sea_on, 0.0)
	var port: float = helper.camber_m()
	helper.apply(40.0, false, 6.0, sea_on, 0.0)
	var stbd: float = helper.camber_m()
	var mirror_ok := is_finite(port) and is_finite(stbd) and port * stbd < 0.0 and absf(absf(port) - absf(stbd)) < 0.001
	print("sail camber tack port ", port, " starboard ", stbd, " ", "OK" if mirror_ok else "FAIL")
	ok = ok and mirror_ok
	var before: float = helper.camber_m()
	helper.apply(NAN, true, 6.0, sea_on, 0.0)
	var after: float = helper.camber_m()
	var nan_ok := is_equal_approx(before, after)
	print("non-finite boom leaves sail ", before, " -> ", after, " ", "OK" if nan_ok else "FAIL")
	ok = ok and nan_ok
	helper.apply(40.0, true, 0.0, sea_on, 0.0)
	var zero_ok: bool = not helper.wake_on and (helper.wake == null or not helper.wake.visible)
	print("wake off at 0 kn ", "OK" if zero_ok else "FAIL")
	ok = ok and zero_ok
	helper.apply(40.0, true, NAN, sea_on, 0.0)
	var nan_speed_ok: bool = not helper.wake_on
	print("wake off when speed is not finite ", "OK" if nan_speed_ok else "FAIL")
	ok = ok and nan_speed_ok
	helper.apply(40.0, true, 6.0, sea_off, 0.0)
	var absent_ok: bool = not helper.wake_on
	print("wake off when sea is absent ", "OK" if absent_ok else "FAIL")
	ok = ok and absent_ok
	helper.apply(40.0, true, 6.0, sea_on, 0.0)
	var on_ok: bool = helper.wake_on and helper.wake != null and helper.wake.visible and helper.wake.mesh != null
	print("wake on with speed and baked sea ", "OK" if on_ok else "FAIL")
	ok = ok and on_ok
	var added_tris: int = helper.added_tris
	var added_draws: int = helper.added_draws
	var add_ok := added_tris > 0 and added_tris <= 4000 and added_draws > 0 and added_draws <= 3
	print("sail wake rigging added triangles ", added_tris, " (limit 4000) draws ", added_draws, " (limit 3) ", "OK" if add_ok else "FAIL")
	ok = ok and add_ok
	var tris := 0
	var draws := 0
	var stack: Array[Node] = [boat]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			draws += mi.mesh.get_surface_count()
			for s in mi.mesh.get_surface_count():
				tris += _surface_tris(mi.mesh, s)
	var boat_ok := tris <= 30000 and draws <= 12
	print("boat with props sail wake rigging triangles ", tris, " (limit 30000) draws ", draws, " (limit 12) ", "OK" if boat_ok else "FAIL")
	ok = ok and boat_ok
	var sheet_ok := true
	for case in [[40.0, true], [40.0, false], [88.0, true], [8.0, false]]:
		var ang := float(case[0])
		var from_port := bool(case[1])
		boat.set_boom(ang, from_port)
		helper.apply(ang, from_port, 6.0, sea_on, 0.0)
		var sail_mi := boat.get_node("Cockpit/Boom/Sail") as MeshInstance3D
		var clew := sail_mi.to_global(Vector3(0.0, 0.0, float(CockpitLayout.SAIL_FOOT_M)))
		var rig := boat.get_node("Cockpit/RiggingLines") as MeshInstance3D
		var nearest := INF
		var nearest_p := Vector3.ZERO
		if rig.mesh != null:
			var arrays: Array = rig.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var gp := rig.to_global(v)
				var d := gp.distance_to(clew)
				if d < nearest:
					nearest = d
					nearest_p = gp
		var one := nearest < 0.08 and signf(nearest_p.x) == signf(clew.x) or (absf(clew.x) < 0.05 and nearest < 0.08)
		print("mainsheet boom ", ang, " port ", from_port, " clew ", clew, " nearest ", nearest_p, " dist ", nearest, " ", "OK" if one else "FAIL")
		sheet_ok = sheet_ok and one
	ok = ok and sheet_ok
	var rig_ok := boat.get_node_or_null("Cockpit/RiggingLines") != null
	print("rigging lines ", "OK" if rig_ok else "FAIL")
	ok = ok and rig_ok
	boat.queue_free()
	return ok

## PICO-42: EN/FR table, locale default, always-visible strip, Credits panel, date-list footer, sun n/a.
func _pico42_hud_credits() -> bool:
	var ok := true
	# 1. Every table key has a non-empty EN and FR string.
	var holes := 0
	for k in UiStrings.TABLE:
		for l in ["en", "fr"]:
			if UiStrings.s(str(k), l).strip_edges() == "":
				holes += 1
				print("FAIL ui string empty ", k, " ", l)
	var table_ok := holes == 0 and UiStrings.TABLE.size() >= 15
	table_ok = table_ok and UiStrings.s("no_data", "en") == SailDatePicker.NO_DATA_EN and UiStrings.s("no_data", "fr") == SailDatePicker.NO_DATA_FR
	table_ok = table_ok and UiStrings.s("stale", "en") == SailDatePicker.STALE_EN and UiStrings.s("stale", "fr") == SailDatePicker.STALE_FR
	table_ok = table_ok and UiStrings.sky_credit("en") == SkySun.CREDIT_EN and UiStrings.sky_credit("fr") == SkySun.CREDIT_FR
	table_ok = table_ok and UiStrings.s("hud_speed", "fr").contains("polaire ESTIMÉE") and UiStrings.s("hud_speed", "en").contains("ESTIMATED polar")
	print("pico42 ui table ", UiStrings.TABLE.size(), " keys, EN and FR non-empty ", "OK" if table_ok else "FAIL")
	ok = ok and table_ok
	# 2. Locale default (pure function).
	var loc_ok := true
	for l in ["fr", "fr_CA", "fr_FR", "FR-be"]:
		loc_ok = loc_ok and UiStrings.lang_for_locale(l) == "fr"
	for l in ["en", "en_US", "de_DE", "es", ""]:
		loc_ok = loc_ok and UiStrings.lang_for_locale(l) == "en"
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	loc_ok = loc_ok and main_src.contains("UiStrings.lang_for_locale(OS.get_locale())")
	print("pico42 locale fr -> ", UiStrings.lang_for_locale("fr"), " fr_CA -> ", UiStrings.lang_for_locale("fr_CA"), " en -> ", UiStrings.lang_for_locale("en"), " ", "OK" if loc_ok else "FAIL")
	ok = ok and loc_ok
	# 3. Strip: mode, source, date, wind, wave, speed, in both languages.
	var full := {
		"mode_label": "Mode label test", "date": "2026-12-10", "sim_s": 3720.0,
		"tws": 12.3, "gust": 15.4, "wdir": 270.0, "hs": 1.2, "wvper": 6.0, "wvdir": 250.0,
		"speed_kn": 7.5, "progress_nm": 4.0, "leg_nm": 60.0, "sun_na": false,
		"extra": PackedStringArray(),
	}
	var strip_ok := true
	for l in ["en", "fr"]:
		var st: Dictionary = HudPanel.strip(l, full)
		var text := str(st["full"])
		var has_mode := text.contains("Mode label test")
		var has_source := text.contains("Open-Meteo.com (CC BY 4.0)") and text.contains("NOAA GFS")
		var has_date := text.contains("2026-12-10")
		var has_wind := text.contains("12.3") and text.contains("15.4") and text.contains("270")
		var has_wave := text.contains(SeaState.hud_line(l, 1.2, 6.0, 250.0))
		var has_speed := text.contains("7.5") and text.contains("4.0 / 60 nm") or text.contains("7.5 kn")
		var line_ok := has_mode and has_source and has_date and has_wind and has_wave and has_speed
		print("pico42 strip ", l, " mode ", has_mode, " source ", has_source, " date ", has_date, " wind ", has_wind, " wave ", has_wave, " speed ", has_speed, " ", "OK" if line_ok else "FAIL")
		strip_ok = strip_ok and line_ok
		strip_ok = strip_ok and not text.contains("Sun: n/a") and not text.contains("Soleil : n/a")
	ok = ok and strip_ok
	var blank := {"mode_label": "", "date": "", "sim_s": 0.0, "tws": NAN, "gust": NAN, "wdir": NAN, "hs": NAN, "wvper": NAN, "wvdir": NAN, "speed_kn": NAN, "progress_nm": 0.0, "leg_nm": 60.0, "sun_na": false, "extra": PackedStringArray()}
	var na_ok := true
	for l in ["en", "fr"]:
		var nb := HudPanel.strip(l, blank)
		var nt := str(nb["full"])
		var wind_na := nt.contains("n/a kn (") if l == "en" else nt.contains("n/a kn (")
		var wind_line := (UiStrings.s("hud_wind", l) % ["n/a", "n/a", "n/a"])
		var speed_line := (UiStrings.s("hud_speed", l) % ["n/a", "0.0", "60"])
		var one := str(nb["mode"]) == "n/a" and nt.contains(wind_line) and nt.contains(speed_line) and nt.contains(SeaState.hud_line(l, NAN, NAN, NAN)) and nt.contains(": n/a") and wind_na
		print("pico42 missing values ", l, " mode ", nb["mode"], " wind ", wind_line, " | ", speed_line, " ", "OK" if one else "FAIL")
		na_ok = na_ok and one
	ok = ok and na_ok
	# 4. Credits: three data credits, sky, assets and engine, in both languages.
	var cred_ok := true
	for l in ["en", "fr"]:
		var ct := HudPanel.credits_text(l, false)
		var a := ct.contains("Open-Meteo") and ct.contains("CC BY 4.0")
		var b := ct.contains("Copernicus Climate Change Service (C3S)") and ct.contains("10.24381/cds.adbb2d47") and ct.contains("ERA5")
		var c := ct.contains("NOAA GFS —") and (ct.contains("no endorsement by NOAA implied") if l == "en" else ct.replace("\n", " ").contains("aucune approbation de la NOAA"))
		var d := ct.contains(UiStrings.sky_credit(l))
		var e := ct.contains("ASSETS.md") and ct.contains("Godot Engine") and ct.contains("MIT")
		var one := a and b and c and d and e
		print("pico42 credits ", l, " open-meteo ", a, " era5 ", b, " noaa ", c, " sky ", d, " assets+engine ", e, " ", "OK" if one else "FAIL")
		cred_ok = cred_ok and one
	ok = ok and cred_ok
	# 5. Date-list footer names the slash; comma and Enter stay.
	var picker := SailDatePicker.new()
	picker.build()
	var foot_en := picker.list_text("en", -1, 0, "2026-12-09").split("\n")[-1]
	var foot_fr := picker.list_text("fr", -1, 0, "2026-12-09").split("\n")[-1]
	var foot_ok := foot_en == "[,] list  ·  . next  ·  / previous  ·  Enter choose" and foot_fr == "[,] liste  ·  . suivant  ·  / précédent  ·  Entrée choisir"
	foot_ok = foot_ok and foot_en.contains("/") and foot_fr.contains("/") and not foot_en.contains("\n")
	print("pico42 footer EN: ", foot_en, " | FR: ", foot_fr, " ", "OK" if foot_ok else "FAIL")
	ok = ok and foot_ok
	# 6. Sun n/a: default light shows it, a usable sample does not.
	var sun := SkySun.new()
	sun.set_sample(NAN, NAN, NAN, false)
	var sun_default_na := sun.is_na
	sun.set_sample(1781100000.0, 46.1541, -1.167, true)
	var sun_usable := not sun.is_na
	var sun_ok := sun_default_na and sun_usable
	for l in ["en", "fr"]:
		var word := "Sun: n/a" if l == "en" else "Soleil : n/a"
		var with_na := str(HudPanel.strip(l, {"sun_na": true})["body"]).contains(word) and HudPanel.credits_text(l, true).contains(word)
		var without := not str(HudPanel.strip(l, {"sun_na": false})["body"]).contains(word) and not HudPanel.credits_text(l, false).contains(word)
		sun_ok = sun_ok and with_na and without
	sun.free()
	print("pico42 sun default n/a ", sun_default_na, " usable sample n/a ", not sun_usable, " ", "OK" if sun_ok else "FAIL")
	ok = ok and sun_ok
	# 7. Credits panel: world-locked on the boat, 1 interaction opens, 1 closes. K is not in the InputMap.
	var boat := Node3D.new()
	root.add_child(boat)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 1.6, 0.0)
	boat.add_child(cam)
	var panel := HudPanel.new()
	panel.attach(boat, cam)
	var closed_ok := not panel.is_open and not panel.root.visible and panel.root.get_parent() == boat
	panel.toggle()
	var opened_ok := panel.is_open and panel.root.visible and absf(panel.root.position.z + HudPanel.PANEL_DISTANCE_M) < 0.001 and absf(panel.root.position.y - 1.6) < 0.001
	panel.set_text(HudPanel.credits_text("en", true))
	panel.toggle()
	var shut_ok := not panel.is_open and not panel.root.visible
	var key_free := true
	for act in InputMap.get_actions():
		for ev in InputMap.action_get_events(act):
			if ev is InputEventKey:
				var kev := ev as InputEventKey
				if kev.keycode == KEY_K or kev.physical_keycode == KEY_K:
					key_free = false
	var wired := main_src.contains("KEY_K: _toggle_credits()") and main_src.contains("\"menu_button\"")
	var panel_ok := closed_ok and opened_ok and shut_ok and key_free and wired
	print("pico42 credits panel closed ", closed_ok, " opened ", opened_ok, " closed again ", shut_ok, " K free in InputMap ", key_free, " wired ", wired, " (1 interaction) ", "OK" if panel_ok else "FAIL")
	ok = ok and panel_ok
	boat.free()
	return ok


## PICO-42 legibility: every HUD / banner / secondary / Credits Label3D must be
## large enough for a >= 4.3 % cap height on a 1920x1080 capture.
##
## Derivation (docs/CONTROLS.md, PICO-42), calibrated on the captures:
##   cap height (screen px) = K * font_size * pixel_size / distance_m
##   K is fixed by one measurement: the strip at font_size 84, pixel_size 0.0016,
##   1.5 m in front of the camera had a capital-letter height of 45 px, so
##   K = 45 * 1.5 / (84 * 0.0016) = 502.
##   4.3 % of 1080 = 46.44 px, so the threshold on
##   font_size * pixel_size / distance_m is 46.44 / 502 = 0.0925 m.
##   Check on the new sizes: 88 * 0.0016 / 1.5 m -> 47.1 px predicted, 47-48 px
##   measured; banner 80 * 0.0018 / 1.5 m -> 48.2 px predicted, 47-49 px measured.
const PICO42_CAP_K := 502.0
const PICO42_MIN_CAP_PX := 46.44

func _pico42_predicted_cap_px(font_size: int, pixel_size: float, distance_m: float) -> float:
	return PICO42_CAP_K * float(font_size) * pixel_size / distance_m

func _pico42_legibility() -> bool:
	var ok := true
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	var labels := {
		"strip (hud)": m.get("hud") as Label3D,
		"mode banner": m.get("banner") as Label3D,
	}
	var panel: RefCounted = m.get("hud_panel")
	labels["secondary block (aux)"] = panel.get("aux") as Label3D
	labels["credits panel"] = panel.get("label") as Label3D
	for name in labels:
		var l: Label3D = labels[name]
		if l == null:
			print("FAIL pico42 legibility missing label ", name)
			ok = false
			continue
		var d := absf(l.position.z)
		if name == "credits panel":
			d = HudPanel.PANEL_DISTANCE_M
		var cap := _pico42_predicted_cap_px(l.font_size, l.pixel_size, d)
		var good := cap >= PICO42_MIN_CAP_PX and d > 0.5
		print("pico42 legibility ", name, " font_size ", l.font_size, " pixel_size ", l.pixel_size, " distance ", d, " m -> predicted cap ", "%.1f" % cap, " px = ", "%.2f" % (cap / 10.8), " % (min ", PICO42_MIN_CAP_PX, " px) ", "OK" if good else "FAIL")
		ok = ok and good
	# The banner wraps a long mode label instead of running off the view.
	var banner: Label3D = labels["mode banner"]
	var wrap_ok := banner != null and banner.autowrap_mode != TextServer.AUTOWRAP_OFF and banner.width > 0.0 and banner.width <= 2270.0
	print("pico42 banner wraps long mode labels (width ", banner.width if banner != null else -1.0, " font px) ", "OK" if wrap_ok else "FAIL")
	ok = ok and wrap_ok
	m.queue_free()
	return ok


## PICO-42b: the Credits panel lists the waves sources with the wording of the
## shipped files. The EN line must be byte for byte the "Waves: ..." sentence in
## the licence field of every godot/data/weather-*.json, read here at test time.
func _pico42b_waves_credit() -> bool:
	var ok := true
	var en := UiStrings.s("credits_waves", "en")
	var fr := UiStrings.s("credits_waves", "fr")
	var files: PackedStringArray = []
	var dir := DirAccess.open("res://data")
	if dir != null:
		for f in dir.get_files():
			if f.begins_with("weather-") and f.ends_with(".json"):
				files.append(f)
	files.sort()
	var files_ok := files.size() == 4
	for f in files:
		var doc := _read_json("res://data/" + f)
		var lic := str(doc.get("licence", ""))
		var start := lic.find("Waves: ")
		var stop := lic.find(" GFS: NOAA NCEP.", start) if start >= 0 else -1
		var sentence := lic.substr(start, stop - start) if (start >= 0 and stop > start) else ""
		var same := sentence != "" and sentence == en
		print("pico42b waves ", f, " licence has Waves sentence ", start >= 0, " equals credits_waves EN ", same, " ", "OK" if same else "FAIL")
		files_ok = files_ok and same
	print("pico42b waves files checked ", files.size(), " ", "OK" if files_ok else "FAIL")
	ok = ok and files_ok
	var ct_en := HudPanel.credits_text("en", false)
	var ct_fr := HudPanel.credits_text("fr", false)
	var en_in := ct_en.contains(en) and en.begins_with("Waves: ")
	var fr_words := ct_fr.contains(fr) and fr.begins_with("Vagues : ") and fr.contains("MFWAM") and fr.contains("Copernicus Marine") and fr.contains("GFS-Wave")
	var fr_same_tail := fr.substr("Vagues : ".length()) == en.substr("Waves: ".length())
	var order := ct_en.find("doi:10.24381/cds.adbb2d47") < ct_en.find(en) and ct_en.find(en) < ct_en.find("NOAA GFS —")
	var text_ok := en_in and fr_words and fr_same_tail and order
	print("pico42b credits EN has sentence ", en_in, " FR has Vagues/MFWAM/Copernicus Marine/GFS-Wave ", fr_words, " FR tail = EN tail ", fr_same_tail, " order ERA5 < waves < NOAA ", order, " ", "OK" if text_ok else "FAIL")
	ok = ok and text_ok
	# FR strip source line: EN text with a narrow no-break space (U+202F) before the colon
	# (PICO-26 typography), every source name kept.
	var src_ok := UiStrings.s("hud_source", "fr") == UiStrings.s("hud_source", "en").replace("Source:", "Source\u202f:")
	for name in ["Open-Meteo.com (CC BY 4.0)", "ERA5/C3S", "NOAA GFS"]:
		src_ok = src_ok and UiStrings.s("hud_source", "fr").contains(name)
	print("pico42b FR source line equals EN source line with U+202F before the colon ", src_ok, " ", "OK" if src_ok else "FAIL")
	ok = ok and src_ok
	return ok

## PICO-42b fix: "panel in view". The Credits backing must stay inside the
## 1920x1080 frame with a margin of at least VIEW_MARGIN_PX on every side, in EN
## and FR, with and without the "Sun: n/a" line.
##
## Derivation (desktop camera, default 75 deg vertical FOV, keep-height):
##   the backing quad is 0.01 m behind the text plane, at depth d = 1.51 m
##   visible height at depth d   = 2 * d * tan(fov / 2)
##   screen px per metre         = 1080 / visible height      (about 466 px/m)
##   screen px per font px       = PANEL_PIXEL_SIZE * screen px per metre
##   horizontal: same scale (square pixels).
## Rendered lines: TextParagraph with the same font (CREDITS_GLYPH_SPACING),
## font_size, width and word-smart breaks as the Credits Label3D, so wrapped
## lines are counted as drawn.
## Vertical extent of the Label3D mesh (measured on 1, 2, 3, 5 and 14 lines):
##   mesh height = n * (font height + line_spacing) = n * pitch
##   With line_spacing 0 this is n * font height. A negative line_spacing also
##   moves the mesh up by |line_spacing| / 2 (the top edge stays, the bottom edge
##   rises), so hud_panel.gd fit() moves the label down by that amount and the
##   backing is centred on the view. Top and bottom margins are then equal:
##   (1080 - backing height) / 2.
## The backing adds PANEL_PAD_M on each side.
## Horizontal extent: the Label3D mesh spans the drawn glyphs from the left edge
## of the label box (left-aligned text), which is centred on the view:
##   box left = 960 - PANEL_WIDTH_PX / 2 * (screen px per font px)
##   backing left  = box left - pad
##   backing right = box left + longest rendered line + pad
## With "Sun: n/a" the sun label is right-aligned on the right edge of the label
## box, so the backing right = box right + pad (symmetric to the left margin).
const VIEW_MARGIN_PX := 40.0
const VIEW_W_PX := 1920.0
const VIEW_H_PX := 1080.0
const VIEW_FOV_DEG := 75.0

func _pico42b_lines(text: String, font: Font) -> TextParagraph:
	var tp := TextParagraph.new()
	tp.width = HudPanel.PANEL_WIDTH_PX
	tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	tp.add_string(text, font, HudPanel.PANEL_FONT_SIZE)
	return tp

func _pico42b_panel_in_view() -> bool:
	var ok := true
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.spacing_glyph = HudPanel.CREDITS_GLYPH_SPACING
	# The backing quad sits 0.01 m behind the text plane (fit(): z = -0.01).
	var back_dist := HudPanel.PANEL_DISTANCE_M + 0.01
	var px_per_m := VIEW_H_PX / (2.0 * back_dist * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.PANEL_PIXEL_SIZE * px_per_m
	var font_h := ThemeDB.fallback_font.get_height(HudPanel.PANEL_FONT_SIZE)
	var pitch := font_h + HudPanel.CREDITS_LINE_SPACING_PX
	var pad_font := HudPanel.PANEL_PAD_M / HudPanel.PANEL_PIXEL_SIZE
	var box_left_px := VIEW_W_PX / 2.0 - 0.5 * HudPanel.PANEL_WIDTH_PX * s_px
	for lang in ["en", "fr"]:
		for sun in [false, true]:
			var full := HudPanel.credits_text(lang, sun)
			var body := full
			var sun_s := UiStrings.s("sun_na", lang)
			if sun:
				body = full.replace("\n" + sun_s + "\n", "\n")
			var tp := _pico42b_lines(body, fv)
			var n := tp.get_line_count()
			var mesh_font := float(n) * pitch
			var back_h := (mesh_font + 2.0 * pad_font) * s_px
			var max_w := 0.0
			for i in n:
				max_w = maxf(max_w, tp.get_line_width(i))
			if sun:
				max_w = HudPanel.PANEL_WIDTH_PX
			var back_w := (max_w + 2.0 * pad_font) * s_px
			var m_v := (VIEW_H_PX - back_h) / 2.0
			var m_left := box_left_px - pad_font * s_px
			var m_right := VIEW_W_PX - (box_left_px + (max_w + pad_font) * s_px)
			var good := m_v >= VIEW_MARGIN_PX and m_left >= VIEW_MARGIN_PX and m_right >= VIEW_MARGIN_PX
			print("pico42b panel in view ", lang, " sun_na=", sun, " rendered lines ", n, " pitch ", "%.0f" % pitch, " font px, mesh height ", "%.0f" % mesh_font, " font px -> backing ", "%.0f" % back_h, " x ", "%.0f" % back_w, " px, margin top/bottom ", "%.1f" % m_v, " px, left ", "%.1f" % m_left, " px, right ", "%.1f" % m_right, " px (min ", VIEW_MARGIN_PX, ") ", "OK" if good else "FAIL")
			ok = ok and good
	return ok


## ---------------------------------------------------------------- PICO-26 --
## Soundscape (sound_scape.gd). The constants are design values, see docs/AUDIO.md.

func _pico26_sound_maths() -> bool:
	var ok := true
	# Wind: monotonic non-decreasing in TWS, exactly 0 for missing values.
	var prev := -1.0
	var mono := true
	for i in 81:
		var g := SoundScape.wind_gain(float(i))
		mono = mono and g >= prev
		prev = g
	var wind_missing := true
	for v in [NAN, INF, -INF, -1.0]:
		wind_missing = wind_missing and SoundScape.wind_gain(v) == 0.0
	var wind_ok := mono and wind_missing and SoundScape.wind_gain(0.0) == 0.0 and SoundScape.wind_gain(10.0) > 0.0 and SoundScape.wind_gain(10.0) < SoundScape.wind_gain(25.0)
	print("pico26 wind gain monotonic ", mono, " exactly 0 for NaN/inf/negative ", wind_missing, " gain(10 kn) ", SoundScape.wind_gain(10.0), " gain(25 kn) ", SoundScape.wind_gain(25.0), " ", "OK" if wind_ok else "FAIL")
	ok = ok and wind_ok
	# Water: 0 gain at 0 kn and for missing speed; no Hs modulation when Hs is missing.
	var water_zero := SoundScape.water_gain(0.0) == 0.0 and SoundScape.water_gain(NAN) == 0.0 and SoundScape.water_gain(-2.0) == 0.0 and SoundScape.water_gain(6.0) > 0.0
	var wm := true
	var pw := -1.0
	for i in 25:
		var g := SoundScape.water_gain(float(i))
		wm = wm and g >= pw
		pw = g
	var hs_none := true
	for v in [NAN, INF, -0.5]:
		hs_none = hs_none and SoundScape.water_hs_factor(v) == 1.0 and SoundScape.water_cutoff(6.0, v) == SoundScape.water_cutoff(6.0, NAN)
	var hs_used := SoundScape.water_hs_factor(2.0) > 1.0 and SoundScape.water_cutoff(6.0, 2.0) > SoundScape.water_cutoff(6.0, NAN) and SoundScape.water_hs_factor(0.0) == 1.0
	var water_ok := water_zero and wm and hs_none and hs_used
	print("pico26 water gain 0 at 0 kn and NaN ", water_zero, " monotonic ", wm, " Hs factor 1.0 and cutoff unchanged when Hs missing ", hs_none, " Hs brightens when present ", hs_used, " ", "OK" if water_ok else "FAIL")
	ok = ok and water_ok
	# Rendered silence: missing inputs give exactly 0 samples after the slew; present inputs make sound.
	var ss := SoundScape.new()
	ss.set_targets(NAN, 0.0, NAN)
	var silent := true
	for blk in 3:
		var w := ss.render_wind(5512)
		var h := ss.render_water(5512)
		for i in w.size():
			if w[i] != Vector2.ZERO or h[i] != Vector2.ZERO:
				silent = false
	ss.set_targets(15.0, 6.0, 1.2)
	var loud := 0.0
	for blk in 3:
		for v in ss.render_wind(5512):
			loud = maxf(loud, absf(v.x))
	var water_loud := 0.0
	for blk in 3:
		for v in ss.render_water(5512):
			water_loud = maxf(water_loud, absf(v.x))
	var render_ok := silent and loud > 0.01 and water_loud > 0.01
	print("pico26 render: missing TWS/speed -> all samples 0 ", silent, " | 15 kn wind peak ", "%.3f" % loud, " | 6 kn water peak ", "%.3f" % water_loud, " ", "OK" if render_ok else "FAIL")
	ok = ok and render_ok
	ss.free()
	return ok

func _pico26_creaks() -> bool:
	var ok := true
	var sea := SeaState.resolve(1.5, 6.0, 250.0)
	var a := SoundScape.creak_schedule(26, sea, 0.0, 60.0)
	var b := SoundScape.creak_schedule(26, sea, 0.0, 60.0)
	var c := SoundScape.creak_schedule(27, sea, 0.0, 60.0)
	var same := a.size() > 0 and str(a) == str(b)
	var differs := str(a) != str(c)
	# One creak per wave period: 60 s / 6 s = 10, give or take the window edge.
	var count_ok := a.size() >= 9 and a.size() <= 10
	# The event times sit on the pitch peak of ph = TAU * t / per.
	var phase_ok := true
	for ev in a:
		var ph := TAU * float(ev["t"]) / 6.0
		phase_ok = phase_ok and absf(sin(ph) - 1.0) < 1e-6 and SoundScape.creak_cycle(ph + 0.01) == int(ev["cycle"])
	# Windows join without loss or duplication.
	var w1 := SoundScape.creak_schedule(26, sea, 0.0, 30.0)
	var w2 := SoundScape.creak_schedule(26, sea, 30.0, 60.0)
	var join_ok := w1.size() + w2.size() == a.size()
	var absent := SeaState.resolve(NAN, 6.0, 250.0)
	var absent2 := SeaState.resolve(1.5, NAN, 250.0)
	var absent3 := SeaState.resolve(1.5, 6.0, NAN)
	var empty_ok := SoundScape.creak_schedule(26, absent, 0.0, 60.0).is_empty() and SoundScape.creak_schedule(26, absent2, 0.0, 60.0).is_empty() and SoundScape.creak_schedule(26, absent3, 0.0, 60.0).is_empty()
	var flat_ok := SoundScape.creak_schedule(26, SeaState.resolve(0.0, 6.0, 250.0), 0.0, 60.0).is_empty()
	var bigger := float(SoundScape.creak_for_cycle(26, 3, 2.0)["amp"]) > float(SoundScape.creak_for_cycle(26, 3, 0.5)["amp"])
	var creaks_ok := same and differs and count_ok and phase_ok and join_ok and empty_ok and flat_ok and bigger
	print("pico26 creaks: seed 26 repeatable ", same, " (", a.size(), " in 60 s at 6 s period) seed 27 differs ", differs, " on the pitch peak ", phase_ok, " windows join ", join_ok, " absent sea -> empty ", empty_ok, " flat sea -> empty ", flat_ok, " amplitude follows Hs ", bigger, " ", "OK" if creaks_ok else "FAIL")
	ok = ok and creaks_ok
	# Runtime trigger: a phase that sweeps cycles starts creaks only with a usable sea.
	var ss := SoundScape.new()
	var started := 0
	var ph := 0.0
	for i in 600:
		ph += 0.1
		ss.feed_creaks(sea, ph, 1.5)
		if not ss._voice.is_empty():
			started += 1
			ss.render_creak(8000)
	var ss2 := SoundScape.new()
	var started_absent := 0
	ph = 0.0
	for i in 600:
		ph += 0.1
		ss2.feed_creaks(absent, NAN, NAN)
		ss2.feed_creaks(absent, ph, 1.5)
		if not ss2._voice.is_empty():
			started_absent += 1
	var rt_ok := started >= 8 and started_absent == 0
	print("pico26 runtime creak triggers over 60 rad of phase: usable sea ", started, " absent sea ", started_absent, " ", "OK" if rt_ok else "FAIL")
	ok = ok and rt_ok
	ss.free()
	ss2.free()
	return ok

func _pico26_mute_frames() -> bool:
	var ss := SoundScape.new()
	ss.set_targets(18.0, 7.0, 1.5)
	ss.start_creak(SoundScape.creak_for_cycle(26, 1, 1.5))
	# Let every layer reach its level first.
	var pre_peak := 0.0
	for blk in 2:
		for v in ss.render_wind(5512):
			pre_peak = maxf(pre_peak, absf(v.x))
		ss.render_water(5512)
	ss.start_creak(SoundScape.creak_for_cycle(26, 2, 1.5))
	ss.set_muted(true)
	var fade_n := int(0.2 * SoundScape.MIX_RATE)
	var all_zero := true
	var first_nonzero := false
	var layers := {"wind": ss.render_wind(5512), "water": ss.render_water(5512), "creak": ss.render_creak(5512)}
	for k in layers:
		var buf: PackedVector2Array = layers[k]
		if absf(buf[0].x) > 0.0 and k != "creak":
			first_nonzero = true
		for i in range(fade_n, buf.size()):
			if buf[i] != Vector2.ZERO:
				all_zero = false
	# Un-mute restores sound.
	ss.set_muted(false)
	ss.start_creak(SoundScape.creak_for_cycle(26, 3, 1.5))
	var back := 0.0
	for v in ss.render_wind(5512):
		back = maxf(back, absf(v.x))
	var back_c := 0.0
	for v in ss.render_creak(5512):
		back_c = maxf(back_c, absf(v.x))
	var ok := all_zero and pre_peak > 0.01 and first_nonzero and back > 0.01 and back_c > 0.0 and SoundScape.MUTE_FADE_S <= 0.2
	print("pico26 mute: fade ", SoundScape.MUTE_FADE_S, " s (<= 0.2), frames after ", fade_n, " all 0 on wind, water and creak ", all_zero, ", sound before ", "%.3f" % pre_peak, ", un-mute restores wind ", "%.3f" % back, " ", "OK" if ok else "FAIL")
	ss.free()
	return ok

func _pico26_scene() -> bool:
	var ok := true
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	var sound: SoundScape = m.get("sound") as SoundScape
	if sound == null:
		print("FAIL pico26 main has no SoundScape")
		m.queue_free()
		return false
	# Player budget: at most SoundScape.MAX_PLAYERS, mix rate <= 22 050 Hz, buffer <= 0.25 s, 3D on named anchors.
	var all_players: Array[Node] = []
	all_players.append_array(m.find_children("*", "AudioStreamPlayer", true, false))
	all_players.append_array(m.find_children("*", "AudioStreamPlayer3D", true, false))
	var budget_ok := all_players.size() == sound.player_count() and sound.player_count() <= SoundScape.MAX_PLAYERS
	for p in all_players:
		var stream: AudioStreamGenerator = p.get("stream") as AudioStreamGenerator
		var s_ok := stream != null and stream.mix_rate <= 22050.0 and stream.buffer_length <= 0.25
		budget_ok = budget_ok and s_ok
	var anchors_ok := sound.water_player.get_parent().name == "Bridgedeck" and sound.creak_player.get_parent().name == "Hull_Port"
	print("pico26 players ", all_players.size(), " (max ", SoundScape.MAX_PLAYERS, "), mix rate <= 22050 Hz, buffer <= 0.25 s: ", budget_ok, ", water on ", sound.water_player.get_parent().name, ", creaks on ", sound.creak_player.get_parent().name, " ", "OK" if (budget_ok and anchors_ok) else "FAIL")
	ok = ok and budget_ok and anchors_ok
	# No audio file is shipped.
	var audio_files := 0
	for ext in ["wav", "ogg", "mp3", "flac", "opus"]:
		audio_files += _pico26_count_ext("res://", ext)
	print("pico26 audio files in the project: ", audio_files, " ", "OK" if audio_files == 0 else "FAIL")
	ok = ok and audio_files == 0
	# toggle_mute: key M, a gamepad button no other action uses.
	var has_key := false
	var pad_button := -1
	var pad_shared := false
	if InputMap.has_action("toggle_mute"):
		for ev in InputMap.action_get_events("toggle_mute"):
			if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_M:
				has_key = true
			if ev is InputEventJoypadButton:
				pad_button = (ev as InputEventJoypadButton).button_index
	for act in InputMap.get_actions():
		if act == "toggle_mute":
			continue
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == pad_button:
				pad_shared = true
			# Godot's own ui_focus_mode is Ctrl+M; only an unmodified M conflicts.
			if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_M and not (ev as InputEventKey).is_command_or_control_pressed() and not (ev as InputEventKey).alt_pressed and not (ev as InputEventKey).shift_pressed:
				pad_shared = true
	var input_ok := has_key and pad_button >= 0 and not pad_shared
	print("pico26 toggle_mute action: key M ", has_key, ", gamepad button ", pad_button, " (Back/View), key M and button unused by other actions (Godot ui_* included) ", not pad_shared, " ", "OK" if input_ok else "FAIL")
	ok = ok and input_ok
	# Key (InputMap action), gamepad action and XR (right-hand select_button) all toggle; left select does not.
	var start := sound.muted
	var act_ev := InputEventAction.new()
	act_ev.action = "toggle_mute"
	act_ev.pressed = true
	m.call("_unhandled_input", act_ev)
	var after_key: bool = sound.muted
	m.call("_on_xr_button", "select_button", "left_hand")
	var after_left: bool = sound.muted
	m.call("_on_xr_button", "select_button", "right_hand")
	var after_xr: bool = sound.muted
	var toggle_ok := (not start) and after_key and after_left and not after_xr
	print("pico26 toggle: action -> muted ", after_key, ", left select leaves it ", after_left, ", right select toggles back ", after_xr, " ", "OK" if toggle_ok else "FAIL")
	ok = ok and toggle_ok
	# Mute persists across a date change and while Credits are open, and shows on the HUD in EN and FR.
	sound.set_muted(true)
	m.call("_load_index", 1)
	m.call("_toggle_credits")
	m.call("_process", 0.016)
	var persists: bool = sound.muted
	m.call("_toggle_credits")
	var hud_ok := true
	for l in ["en", "fr"]:
		m.set("lang", l)
		m.call("_process", 0.016)
		var aux: Label3D = (m.get("hud_panel") as RefCounted).get("aux") as Label3D
		var want := UiStrings.s("sound_off", l)
		hud_ok = hud_ok and want != "" and aux.text.contains(want)
	sound.set_muted(false)
	m.call("_process", 0.016)
	var aux2: Label3D = (m.get("hud_panel") as RefCounted).get("aux") as Label3D
	var gone := not aux2.text.contains(UiStrings.s("sound_off", "fr"))
	var persist_ok := persists and hud_ok and gone
	print("pico26 mute persists over a date change and Credits ", persists, ", HUD shows Sound off / Son coupé ", hud_ok, ", hidden when sound is on ", gone, " ", "OK" if persist_ok else "FAIL")
	ok = ok and persist_ok
	m.queue_free()
	return ok

func _pico26_count_ext(dir_path: String, ext: String) -> int:
	var n := 0
	var d := DirAccess.open(dir_path)
	if d == null:
		return 0
	for f in d.get_files():
		if f.get_extension().to_lower() == ext:
			n += 1
	for sub in d.get_directories():
		if sub == ".godot" or sub == "addons":
			continue
		n += _pico26_count_ext(dir_path.path_join(sub), ext)
	return n

const STRIP_MIN_MARGIN_PX := 8.0

func _pico26_strings_and_strip() -> bool:
	var ok := true
	var miss := 0
	for k in ["sound_off", "hud_hint_more", "hud_source"]:
		for l in ["en", "fr"]:
			if UiStrings.s(k, l).strip_edges() == "":
				miss += 1
	var es := UiStrings.s("sound_off", "en") == "Sound off" and UiStrings.s("sound_off", "fr") == "Son coupé"
	var keys_ok := UiStrings.s("hud_hint_more", "en").contains("M sound") and UiStrings.s("hud_hint_more", "fr").contains("M son")
	var src_fr := UiStrings.s("hud_source", "fr")
	var nnbsp := src_fr.begins_with("Source\u202f: ") and not src_fr.begins_with("Source :") and not src_fr.contains("\u00a0")
	var str_ok := miss == 0 and es and keys_ok and nnbsp
	print("pico26 strings EN/FR present ", miss == 0, " Sound off / Son coupé ", es, " help line names M ", keys_ok, " FR source line has U+202F before the colon ", nnbsp, " ", "OK" if str_ok else "FAIL")
	ok = ok and str_ok
	# Strip width: every HUD line (strip body, aux block) stays inside the 1920 px frame with the margin,
	# measured as in the PICO-42b check (desktop camera, 75 deg, HUD at 1.5 m). Includes the new help line
	# and the Sound off line.
	var px_per_m := VIEW_H_PX / (2.0 * 1.5 * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.STRIP_PIXEL_SIZE * px_per_m
	var font := ThemeDB.fallback_font
	var widest := 0.0
	var widest_line := ""
	for l in ["en", "fr"]:
		var lines: PackedStringArray = []
		var st: Dictionary = HudPanel.strip(l, {"mode_label": "x", "date": "2026-12-10", "sim_s": 0.0, "tws": 12.3, "gust": 15.4, "wdir": 270.0, "hs": 1.2, "wvper": 6.0, "wvdir": 250.0, "speed_kn": 7.5, "progress_nm": 4.0, "leg_nm": 60.0, "sun_na": true, "extra": PackedStringArray([UiStrings.s("sound_off", l)])})
		lines.append_array(str(st["body"]).split("\n"))
		lines.append_array(str(st["aux"]).split("\n"))
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * s_px
			if w > widest:
				widest = w
				widest_line = line
	var margin := (VIEW_W_PX - widest) / 2.0
	# The strip is one unwrapped line, so the check is that no HUD line leaves the frame. The source line
	# was already about 13 px from each edge in EN; U+202F costs the FR line about 4 px more per side.
	var width_ok := margin >= STRIP_MIN_MARGIN_PX
	print("pico26 strip width: widest HUD line ", "%.0f" % widest, " px of 1920, margin each side ", "%.1f" % margin, " px (min ", STRIP_MIN_MARGIN_PX, ") [", widest_line, "] ", "OK" if width_ok else "FAIL")
	ok = ok and width_ok
	return ok

## ---------------------------------------------------------------- PICO-43 --
## Route catalogue, stopped-at-port state and the port-only diagnostics panel
## (route_stops.gd, docs/ROUTES.md).

func _pico43_key(m: Node, code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	m.call("_unhandled_input", ev)

func _pico43_catalogue() -> bool:
	var ok := true
	var r := RouteStops.new()
	var loaded := r.load_file(RouteStops.CATALOGUE_PATH)
	var doc := _read_json(RouteStops.CATALOGUE_PATH)
	ok = _provenance_ok(doc, "routes-naviguide.json") and ok
	var counts_ok := loaded and r.legs.size() == int(doc.get("leg_count", -1)) and r.ports.size() == int(doc.get("port_count", -1)) and r.waypoints.size() == int(doc.get("waypoint_count", -1))
	counts_ok = counts_ok and r.legs.size() > 0 and r.ports.size() > 0 and str(doc.get("schema", "")) == "bm-sail-routes/1" and str(doc.get("mode", "")) == "route"
	counts_ok = counts_ok and str(doc.get("source", "")).contains("@81369d7") and str(doc.get("licence", "")) == "MIT/Apache-2.0"
	print("pico43 catalogue loaded ", loaded, " legs ", r.legs.size(), " ports ", r.ports.size(), " waypoints ", r.waypoints.size(), " schema bm-sail-routes/1, source @81369d7, MIT/Apache-2.0 ", "OK" if counts_ok else "FAIL")
	ok = ok and counts_ok
	# Every port is an escale waypoint with the same name and the same [lon, lat].
	var ports_ok := true
	for p in r.ports:
		var pd: Dictionary = p
		var wp: Dictionary = r.waypoints[int(pd["waypoint_index"])]
		var same := str(wp["name"]) == str(pd["name"]) and str(wp["point_type"]) == "escale"
		same = same and (wp["coordinates"] as Array) == (pd["coordinates"] as Array)
		same = same and float(str(pd["lat_text"])) == RouteStops.port_lat(pd) and float(str(pd["lon_text"])) == RouteStops.port_lon(pd)
		ports_ok = ports_ok and same
	var lr: Dictionary = r.ports[0]
	ports_ok = ports_ok and str(lr["name"]) == "La Rochelle" and str(lr["lat_text"]) == "46.1541" and str(lr["lon_text"]) == "-1.167"
	print("pico43 ports are cited escale waypoints (name, point_type, [lon, lat] identical; port 0 La Rochelle 46.1541, -1.167) ", "OK" if ports_ok else "FAIL")
	ok = ok and ports_ok
	# Great-circle lengths recomputed here from the stored coordinates.
	var worst := 0.0
	for l in r.legs:
		var ld: Dictionary = l
		var cs: Array = ld["coordinates"]
		var sum := 0.0
		for i in range(cs.size() - 1):
			var a: Array = cs[i]
			var b: Array = cs[i + 1]
			sum += RouteStops.hav_nm(float(a[0]), float(a[1]), float(b[0]), float(b[1]))
		worst = maxf(worst, absf(sum - float(ld["length_nm"])))
	var len_ok := worst <= 0.051
	print("pico43 leg lengths: haversine R 3440.065 nm recomputed for ", r.legs.size(), " legs, worst difference ", "%.3f" % worst, " nm (<= 0.05, file rounds to 0.1) ", "OK" if len_ok else "FAIL")
	ok = ok and len_ok
	return ok

func _pico43_hidden_while_sailing() -> bool:
	var ok := true
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	var route: RouteStops = m.get("route") as RouteStops
	var hud: Label3D = m.get("hud") as Label3D
	if route == null or route.root == null:
		print("FAIL pico43 main has no RouteStops panel")
		m.queue_free()
		return false
	m.call("_process", 0.016)
	var underway := not route.at_port and not route.root.visible
	_pico43_key(m, KEY_I)
	m.call("_process", 0.016)
	var after_key := route.root.visible
	route.request_panel(true)
	var after_request := route.root.visible or route.panel_visible()
	route.toggle_panel()
	var after_toggle1 := route.root.visible or route.panel_visible()
	route.toggle_panel()
	var after_toggle2 := route.root.visible or route.panel_visible()
	route.panel_open = true   # forced flag: the frame update must still hide it underway
	m.call("_process", 0.016)
	var after_forced := route.root.visible or route.panel_visible()
	var hidden_ok := underway and not after_key and not after_request and not after_toggle1 and not after_toggle2 and not after_forced and hud.visible
	print("pico43 hidden while sailing: at_port ", route.at_port, ", panel visible ", route.root.visible, "; I key underway -> visible ", after_key, ", request_panel(true) -> ", after_request, ", toggle_panel x2 -> ", after_toggle1, " / ", after_toggle2, ", forced panel_open + frame -> ", after_forced, ", HUD shown ", hud.visible, " ", "OK" if hidden_ok else "FAIL")
	ok = ok and hidden_ok
	# Stop at the port (O): panel visible, boat held, exact coordinates, source, baked values.
	var nm0 := float(m.get("progress_nm"))
	_pico43_key(m, KEY_O)
	for _i in 5:
		m.call("_process", 0.016)
	var nm1 := float(m.get("progress_nm"))
	var spd := float(m.get("_boat_speed_kn"))
	var sim_h := float(m.get("sim_s")) / 3600.0
	var txt := route.label.text
	var port := route.active_port()
	var leg := route.active_leg()
	var store: WeatherStore = m.get("store") as WeatherStore
	var lang := str(m.get("lang"))
	var w := RouteStops.weather_at_port(store, port, sim_h)
	var wind_line := UiStrings.s("port_wind", lang) % [int(sim_h), HudPanel.fmt(store.at(0.0, sim_h, "wind_speed_10m")), HudPanel.fmt(store.at(0.0, sim_h, "wind_gusts_10m")), HudPanel.fmt(store.at(0.0, sim_h, "wind_direction_10m"), 0)]
	var shown := route.at_port and route.root.visible and not hud.visible
	var held := nm1 == nm0 and spd == 0.0
	var content := txt.contains(str(port["name"])) and txt.contains("46.1541") and txt.contains("-1.167") and route.source_label().contains("@81369d7") and txt.contains("@81369d7 · MIT/Apache-2.0")
	content = content and txt.contains(RouteStops.leg_display(leg)) and txt.contains(HudPanel.fmt(float(leg["length_nm"]), 1))
	content = content and bool(w["covered"]) and float(w["sample_nm"]) == 0.0 and txt.contains(wind_line) and txt.contains(str(store.data.get("source", ""))) and txt.contains(store.departure_date())
	print("pico43 stopped at port: at_port ", route.at_port, ", panel visible ", route.root.visible, ", HUD hidden ", not hud.visible, "; boat held (nm ", "%.4f" % nm0, " -> ", "%.4f" % nm1, ", speed ", spd, " kn); text has ", port["name"], " 46.1541 / -1.167, route source, leg ", RouteStops.leg_display(leg), " ", HudPanel.fmt(float(leg["length_nm"]), 1), " nm, baked sample nm ", w["sample_nm"], " [", wind_line, "] ", "OK" if (shown and held and content) else "FAIL")
	ok = ok and shown and held and content
	# I hides and shows it again while stopped; the HUD then names the port.
	_pico43_key(m, KEY_I)
	m.call("_process", 0.016)
	var aux: Label3D = (m.get("hud_panel") as RefCounted).get("aux") as Label3D
	var hid := not route.root.visible and hud.visible and aux.text.contains(UiStrings.s("hud_at_port", lang))
	_pico43_key(m, KEY_I)
	m.call("_process", 0.016)
	var back := route.root.visible
	# Credits (K) at port: the port panel steps back behind it.
	m.call("_toggle_credits")
	m.call("_process", 0.016)
	var behind := not route.root.visible
	m.call("_toggle_credits")
	m.call("_process", 0.016)
	var after_credits := route.root.visible
	# Cast off (O): hidden, and I underway keeps it hidden.
	_pico43_key(m, KEY_O)
	m.call("_process", 0.016)
	var off := not route.at_port and not route.root.visible
	_pico43_key(m, KEY_I)
	m.call("_process", 0.016)
	var off2 := not route.root.visible and not route.panel_visible()
	var cycle_ok := hid and back and behind and after_credits and off and off2
	print("pico43 at port I hides ", hid, " (HUD shows \"", UiStrings.s("hud_at_port", lang), "\"), I shows ", back, ", behind Credits ", behind, ", back after Credits ", after_credits, "; O cast off -> hidden ", off, ", I underway after cast off -> hidden ", off2, " ", "OK" if cycle_ok else "FAIL")
	ok = ok and cycle_ok
	m.queue_free()
	return ok

func _pico43_out_of_coverage() -> bool:
	var ok := true
	var r := RouteStops.new()
	r.load_file(RouteStops.CATALOGUE_PATH)
	for f in WeatherStore.list_baked():
		var s := WeatherStore.new()
		s.load_file(f)
		var b := RouteStops.weather_bbox(s.data)
		var inside: PackedStringArray = []
		var file_ok := bool(b["ok"])
		for p in r.ports:
			var pd: Dictionary = p
			var w := RouteStops.weather_at_port(s, pd, 0.0)
			var lat := RouteStops.port_lat(pd)
			var lon := RouteStops.port_lon(pd)
			var in_box := lat >= float(b["lat_min"]) and lat <= float(b["lat_max"]) and lon >= float(b["lon_min"]) and lon <= float(b["lon_max"])
			if bool(w["covered"]):
				inside.append(str(pd["name"]))
			file_ok = file_ok and bool(w["covered"]) == in_box
			if not bool(w["covered"]):
				for k in ["tws", "gust", "wdir", "hs", "wvper", "wvdir"]:
					file_ok = file_ok and is_nan(float(w[k]))
		print("pico43 coverage ", f.get_file(), " box lat ", b["lat_min"], "..", b["lat_max"], " lon ", b["lon_min"], "..", b["lon_max"], " (from samples[].lat/lon) -> ports inside ", inside, " ", "OK" if file_ok else "FAIL")
		ok = ok and file_ok
	# In the scene: J to Ajaccio, stop, and the panel shows n/a, not La Rochelle's figures.
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	var route: RouteStops = m.get("route") as RouteStops
	var store: WeatherStore = m.get("store") as WeatherStore
	_pico43_key(m, KEY_O)
	m.call("_process", 0.016)
	var lr_text := route.label.text
	var lr_wind := ""
	for line in lr_text.split("\n"):
		if line.contains(" · Wind ") or line.contains(" · Vent "):
			lr_wind = line.substr(line.find(" · ") + 3)
	_pico43_key(m, KEY_J)
	m.call("_process", 0.016)
	var txt := route.label.text
	var lang := str(m.get("lang"))
	var name := str(route.active_port()["name"])
	var na_ok := name == "Ajaccio (Corse)" and txt.contains(name) and txt.contains(UiStrings.s("port_weather_na", lang)) and txt.contains(UiStrings.s("port_wind_na", lang))
	na_ok = na_ok and lr_wind != "" and not txt.contains(lr_wind) and not txt.contains(str(store.data.get("source", "")))
	na_ok = na_ok and txt.contains(str(route.active_port()["lat_text"])) and txt.contains(str(route.active_port()["lon_text"]))
	print("pico43 out of coverage: ", name, " shows \"", UiStrings.s("port_weather_na", lang), "\" and \"", UiStrings.s("port_wind_na", lang), "\", La Rochelle line [", lr_wind, "] absent, weather source absent ", "OK" if na_ok else "FAIL")
	ok = ok and na_ok
	m.queue_free()
	return ok

func _pico43_strings_legibility() -> bool:
	var ok := true
	var keys: PackedStringArray = ["port_title", "port_coords", "port_leg", "port_leg_na", "port_route_source", "port_weather", "port_wind", "port_weather_na", "port_waves", "port_wind_na", "port_weather_source", "port_hint", "hud_at_port"]
	var miss := 0
	var same := 0
	for k in keys:
		var en := UiStrings.s(k, "en")
		var fr := UiStrings.s(k, "fr")
		if en.strip_edges() == "" or fr.strip_edges() == "":
			miss += 1
		if en == fr:
			same += 1
	var hint_ok := UiStrings.s("hud_hint_keys", "en").contains("O port") and UiStrings.s("hud_hint_keys", "fr").contains("O port")
	hint_ok = hint_ok and UiStrings.s("port_hint", "en").contains("J next port") and UiStrings.s("port_hint", "fr").contains("J port suivant")
	var s_ok := miss == 0 and same == 0 and hint_ok
	print("pico43 strings ", keys.size(), " keys EN and FR present ", miss == 0, ", FR differs from EN ", same == 0, ", hints name O / I / J ", hint_ok, " ", "OK" if s_ok else "FAIL")
	ok = ok and s_ok
	# Legibility: same formula as PICO-42.
	var r := RouteStops.new()
	r.load_file(RouteStops.CATALOGUE_PATH)
	var cap := _pico42_predicted_cap_px(RouteStops.PANEL_FONT_SIZE, RouteStops.PANEL_PIXEL_SIZE, RouteStops.PANEL_DISTANCE_M)
	var leg_ok := cap >= PICO42_MIN_CAP_PX
	print("pico43 legibility port panel font_size ", RouteStops.PANEL_FONT_SIZE, " pixel_size ", RouteStops.PANEL_PIXEL_SIZE, " distance ", RouteStops.PANEL_DISTANCE_M, " m -> predicted cap ", "%.1f" % cap, " px = ", "%.2f" % (cap / 10.8), " % (min ", PICO42_MIN_CAP_PX, " px) ", "OK" if leg_ok else "FAIL")
	ok = ok and leg_ok
	# In frame: every port x every baked file x EN/FR, measured as in PICO-42b.
	var font := ThemeDB.fallback_font
	var back_dist := RouteStops.PANEL_DISTANCE_M + 0.01
	var px_per_m := VIEW_H_PX / (2.0 * back_dist * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := RouteStops.PANEL_PIXEL_SIZE * px_per_m
	var pitch := font.get_height(RouteStops.PANEL_FONT_SIZE) + RouteStops.LINE_SPACING_PX
	var pad_font := RouteStops.PANEL_PAD_M / RouteStops.PANEL_PIXEL_SIZE
	var box_left_px := VIEW_W_PX / 2.0 - 0.5 * RouteStops.PANEL_WIDTH_PX * s_px
	for lang in ["en", "fr"]:
		var worst_n := 0
		var worst_w := 0.0
		var worst_port := ""
		for f in WeatherStore.list_baked():
			var s := WeatherStore.new()
			s.load_file(f)
			for i in r.ports.size():
				r.select_port(i)
				var w := RouteStops.weather_at_port(s, r.active_port(), 47.0)
				var text := RouteStops.diag_text(lang, r.active_port(), r.active_leg(), r.source_label(), w, s.label(lang), 47.0)
				var tp := TextParagraph.new()
				tp.width = RouteStops.PANEL_WIDTH_PX
				tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
				tp.add_string(text, font, RouteStops.PANEL_FONT_SIZE)
				var n := tp.get_line_count()
				var mw := 0.0
				for j in n:
					mw = maxf(mw, tp.get_line_width(j))
				if n > worst_n:
					worst_n = n
					worst_port = str(r.active_port()["name"]) + " / " + f.get_file()
				worst_w = maxf(worst_w, mw)
		var back_h := (float(worst_n) * pitch + 2.0 * pad_font) * s_px
		var m_v := (VIEW_H_PX - back_h) / 2.0
		var m_left := box_left_px - pad_font * s_px
		var m_right := VIEW_W_PX - (box_left_px + (worst_w + pad_font) * s_px)
		var good := m_v >= VIEW_MARGIN_PX and m_left >= VIEW_MARGIN_PX and m_right >= VIEW_MARGIN_PX
		print("pico43 panel in view ", lang, " worst case ", r.ports.size(), " ports x 4 files: rendered lines ", worst_n, " (", worst_port, ") pitch ", "%.0f" % pitch, " font px -> backing height ", "%.0f" % back_h, " px, widest line ", "%.0f" % (worst_w * s_px), " px; margin top/bottom ", "%.1f" % m_v, " px, left ", "%.1f" % m_left, " px, right ", "%.1f" % m_right, " px (min ", VIEW_MARGIN_PX, ") ", "OK" if good else "FAIL")
		ok = ok and good
	# HUD lines at port (help line with O, "Stopped at port: <longest name>") stay inside the frame.
	var hud_px := VIEW_H_PX / (2.0 * 1.5 * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var hs_px := HudPanel.STRIP_PIXEL_SIZE * hud_px
	var widest := 0.0
	var widest_line := ""
	for lang in ["en", "fr"]:
		var lines: PackedStringArray = [UiStrings.s("hud_hint_keys", lang), UiStrings.s("hud_hint_more", lang)]
		lines.append(UiStrings.s("hud_at_port", lang))
		for line in lines:
			var wpx := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * hs_px
			if wpx > widest:
				widest = wpx
				widest_line = line
	var margin := (VIEW_W_PX - widest) / 2.0
	var hud_ok := margin >= STRIP_MIN_MARGIN_PX
	print("pico43 HUD port lines: widest ", "%.0f" % widest, " px of 1920, margin each side ", "%.1f" % margin, " px (min ", STRIP_MIN_MARGIN_PX, ") [", widest_line, "] ", "OK" if hud_ok else "FAIL")
	ok = ok and hud_ok
	return ok



## ---------------------------------------------------------------- PICO-45 --
## Game loop (docs/GAME-DESIGN.md section 8): leg progress credit, scenario run,
## ghosts, beacons, cockpit menu, scenarios, stage list, results and strings.

## Fixed test step: 1/60 s of real time per frame (the headless tests only; on a
## device the frame steps differ, docs/GAME-DESIGN.md 2.1 Determinism).
const PICO45_DT := 1.0 / 60.0
const PICO45_LEG := "res://data/leg-larochelle-60nm.json"
var _pico45_polar: Polar

func _pico45() -> bool:
	_pico45_polar = Polar.new()
	_pico45_polar.load_csv("res://data/cruising-cat-46-estimate.txt")
	var ok := true
	ok = _pico45_vmg_progress() and ok
	ok = _pico45_run_state_machine() and ok
	ok = _pico45_finish_interpolation() and ok
	ok = _pico45_rank_ties_dnf() and ok
	ok = _pico45_ghost_deterministic() and ok
	ok = _pico45_ghost_policy_vmg() and ok
	ok = _pico45_ghost_times() and ok
	ok = _pico45_beacon_budget() and ok
	ok = _pico45_gap_line() and ok
	ok = _pico45_menu_items_state() and ok
	ok = _pico45_menu_longpress() and ok
	ok = _pico45_menu_ray_hit() and ok
	ok = _pico45_menu_stick_step() and ok
	ok = _pico45_input_collisions() and ok
	ok = _pico45_menu_modal() and ok
	ok = _pico45_helm_frozen() and ok
	ok = _pico45_menu_panel_in_view() and ok
	ok = _pico45_scripted_regatta() and ok
	ok = _pico45_locks_in_run() and ok
	ok = _pico45_port_panel_rule() and ok
	ok = _pico45_no_data_locked() and ok
	ok = _pico45_free_sail_unchanged() and ok
	ok = _pico45_stage_list() and ok
	ok = _pico45_stage_page_in_view() and ok
	ok = _pico45_results_text() and ok
	ok = _pico45_results_in_view() and ok
	ok = _pico45_strings_en_fr() and ok
	return ok

func _pico45_vmg_progress() -> bool:
	var full := LegProgress.credit_nm(1.0, 0.0)
	var p60 := LegProgress.credit_nm(1.0, 60.0)
	var m60 := LegProgress.credit_nm(1.0, -60.0)
	var bounded := true
	for i in range(-600, 601):
		var f := LegProgress.factor(float(i) * 0.1)
		bounded = bounded and f >= 0.5 - 1e-9 and f <= 1.0
	var beyond := LegProgress.factor(90.0)
	var nan_ok := LegProgress.credit_nm(NAN, 0.0) == 0.0 and LegProgress.credit_nm(INF, 10.0) == 0.0 and LegProgress.credit_nm(-1.0, 0.0) == 0.0
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	var used := main_src.contains("progress_nm += LegProgress.credit_nm(d_nm, helm.offset_deg)") and main_src.contains("return LegProgress.course_at(leg, nm)")
	var good := full == 1.0 and absf(p60 - 0.5) < 1e-9 and absf(m60 - 0.5) < 1e-9 and bounded and absf(beyond - 0.5) < 1e-9 and nan_ok and used
	print("pico45_vmg_progress offset 0 -> ", full, ", +60 -> ", "%.6f" % p60, ", -60 -> ", "%.6f" % m60, ", factor in [0.5, 1] over ±60° ", bounded, ", clamp at 90° -> ", "%.3f" % beyond, ", NaN/inf/negative distance -> 0 ", nan_ok, ", used by main.gd ", used, " ", "OK" if good else "FAIL")
	return good

func _pico45_run_state_machine() -> bool:
	var r := ScenarioRun.new()
	r.prepare(ScenarioRun.MODE_FREE, 60.0)
	var a := r.state == ScenarioRun.ST_IDLE and not r.cast_off() and not r.is_scenario()
	r.prepare(ScenarioRun.MODE_REGATTA, 60.0)
	var b := r.state == ScenarioRun.ST_PRESTART and r.entries.size() == 3 and not r.locks_active() and not r.blocks_port()
	var c := r.cast_off() and r.state == ScenarioRun.ST_RUNNING and r.locks_active() and r.blocks_port() and not r.cast_off()
	r.run_s = 3600.0
	r.advance(ScenarioRun.ID_YOU, 59.0, 61.0, 2.0, 3000.0, 3600.0)
	r.update_state()
	var d := r.state == ScenarioRun.ST_FINISHED and is_equal_approx(float(r.entry(ScenarioRun.ID_YOU)["finish_s"]), 3300.0) and not r.locks_active() and r.blocks_port()
	r.prepare(ScenarioRun.MODE_STAGED, 60.0)
	r.cast_off()
	var lim := r.limit_s()
	r.run_s = lim
	r.advance(ScenarioRun.ID_YOU, 40.0, 41.0, 1.0, lim - 100.0, lim)
	r.update_state()
	var e := r.state == ScenarioRun.ST_DNF and bool(r.entry(ScenarioRun.ID_YOU)["dnf"]) and r.entries.size() == 1 and lim == 24.0 * 3600.0
	r.prepare(ScenarioRun.MODE_REGATTA, 60.0)
	r.cast_off()
	r.abandon()
	var f := r.state == ScenarioRun.ST_DNF and bool(r.entry(ScenarioRun.ID_YOU)["dnf"])
	var good := a and b and c and d and e and f
	print("pico45_run_state_machine free idle ", a, ", regatta prestart 3 entries ", b, ", cast off -> running (locks) ", c, ", finish -> finished at 3300 s ", d, ", 24 h limit -> dnf ", e, ", abandon -> dnf ", f, " ", "OK" if good else "FAIL")
	return good

## Same constant-speed boat, two frame steps: the interpolated finish time is the same.
func _pico45_finish_interpolation() -> bool:
	var times: Array[float] = []
	for step_s in [7.0, 13.0, 241.0]:
		var r := ScenarioRun.new()
		r.prepare(ScenarioRun.MODE_STAGED, 60.0)
		r.cast_off()
		var t := 0.0
		var p := 0.0
		while not r.is_done(r.entry(ScenarioRun.ID_YOU)):
			var t2 := t + float(step_s)
			var p2 := 6.0 * t2 / 3600.0
			r.advance(ScenarioRun.ID_YOU, p, p2, p2 - p, t, t2)
			t = t2
			p = p2
		times.append(float(r.entry(ScenarioRun.ID_YOU)["finish_s"]))
	var good := absf(times[0] - 36000.0) < 1.0 and absf(times[1] - 36000.0) < 1.0 and absf(times[2] - 36000.0) < 1.0
	print("pico45_finish_interpolation 60 nm at 6 kn with steps 7 / 13 / 241 s -> finish ", "%.3f" % times[0], " / ", "%.3f" % times[1], " / ", "%.3f" % times[2], " s (expected 36000 within 1 s) ", "OK" if good else "FAIL")
	return good

func _pico45_rank_ties_dnf() -> bool:
	var list: Array[Dictionary] = [
		{"id": "c", "progress_nm": 60.0, "distance_nm": 61.0, "finish_s": 3700.0, "dnf": false},
		{"id": "a", "progress_nm": 60.0, "distance_nm": 61.0, "finish_s": 3600.2, "dnf": false},
		{"id": "b", "progress_nm": 60.0, "distance_nm": 61.0, "finish_s": 3600.4, "dnf": false},
		{"id": "f", "progress_nm": 30.0, "distance_nm": 31.0, "finish_s": NAN, "dnf": true},
		{"id": "d", "progress_nm": 45.21, "distance_nm": 46.0, "finish_s": NAN, "dnf": true},
		{"id": "e", "progress_nm": 45.24, "distance_nm": 46.0, "finish_s": NAN, "dnf": true},
	]
	var r := ScenarioRun.ranking(list)
	var got: PackedStringArray = []
	for row in r:
		got.append(str(row["id"]) + ":" + ScenarioRun.rank_label(row))
	var want := "a:1=,b:1=,c:3,e:4=,d:4=,f:6"
	var good := ",".join(got) == want and not bool(r[3]["finished"]) and is_nan(float(r[3]["time_s"]))
	var t2 := ScenarioRun.ranking([{"id": "x", "progress_nm": 60.0, "distance_nm": 60.0, "finish_s": 100.0, "dnf": false}, {"id": "y", "progress_nm": 60.0, "distance_nm": 60.0, "finish_s": 101.2, "dnf": false}] as Array[Dictionary])
	good = good and ScenarioRun.rank_label(t2[0]) == "1" and ScenarioRun.rank_label(t2[1]) == "2"
	print("pico45_rank_ties_dnf ", ",".join(got), " (want ", want, "; 1 s ties share, next rank skipped, DNFs after finishers by progress, 0.1 nm ties share; 100.0 vs 101.2 s -> 1, 2) ", "OK" if good else "FAIL")
	return good

## Ghost alone over one baked file, fixed step. Returns {finish_s, progress_nm}.
func _pico45_sim_ghost(file: String, policy: String, dt: float, scale: float) -> Dictionary:
	var s := WeatherStore.new()
	s.load_file(file)
	var leg := _read_json(PICO45_LEG)
	var g := GhostAgent.new()
	g.setup(ScenarioRun.ID_GHOST_A, policy, _pico45_polar)
	var r := ScenarioRun.new()
	r.prepare(ScenarioRun.MODE_REGATTA, float(leg["length_nm"]))
	r.cast_off()
	var t := 0.0
	var e := r.entry(ScenarioRun.ID_GHOST_A)
	var guard := 0
	while not r.is_done(e) and guard < 2000000:
		guard += 1
		var gs := g.step(s, leg, t, dt, scale)
		var t2 := t + float(gs["sim_dt_s"])
		r.advance(ScenarioRun.ID_GHOST_A, float(gs["progress_prev_nm"]), g.progress_nm, float(gs["distance_nm"]), t, t2)
		t = t2
	return {"finish_s": float(e["finish_s"]), "progress_nm": float(e["progress_nm"]), "distance_nm": float(e["distance_nm"])}

func _pico45_ghost_deterministic() -> bool:
	var f := WeatherStore.list_baked()[0]
	var a := _pico45_sim_ghost(f, GhostAgent.POLICY_VMG, PICO45_DT, ScenarioRun.RUN_DEFAULT_SCALE)
	var b := _pico45_sim_ghost(f, GhostAgent.POLICY_VMG, PICO45_DT, ScenarioRun.RUN_DEFAULT_SCALE)
	var src := FileAccess.get_file_as_string("res://scripts/ghost_agent.gd")
	var no_rng := not src.contains("randf") and not src.contains("randi") and not src.contains("RandomNumberGenerator") and src.length() > 0
	var good := float(a["finish_s"]) == float(b["finish_s"]) and is_finite(float(a["finish_s"])) and no_rng
	print("pico45_ghost_deterministic ", f.get_file(), " vmg run 1 ", "%.6f" % float(a["finish_s"]), " s, run 2 ", "%.6f" % float(b["finish_s"]), " s (identical ", float(a["finish_s"]) == float(b["finish_s"]), "); ghost_agent.gd has no randf / randi / RandomNumberGenerator ", no_rng, " ", "OK" if good else "FAIL")
	return good

func _pico45_ghost_policy_vmg() -> bool:
	var ok := true
	var phys := BoatPhysics.new()
	phys.polar = _pico45_polar
	var leg := _read_json(PICO45_LEG)
	var checked := 0
	for f in WeatherStore.list_baked():
		var s := WeatherStore.new()
		s.load_file(f)
		for hour in [0.0, 11.0, 23.0, 47.0]:
			for nm in [0.0, 5.0, 15.0, 30.0, 59.0]:
				var tws := s.at(nm, hour, "wind_speed_10m")
				var wdir := s.at(nm, hour, "wind_direction_10m")
				var hs := s.at(nm, hour, "wave_height")
				var course := LegProgress.course_at(leg, nm)
				var pick := GhostAgent.best_offset(_pico45_polar, phys, tws, wdir, hs, course, 0.0)
				var best_o := 0.0
				var best_v := -INF
				for k in range(-12, 13):
					var o := float(k) * 5.0
					var twa := HelmInput.twa_deg(wdir, course + o)
					var v := _pico45_polar.speed(twa, tws) * phys._wave_factor(hs) * cos(deg_to_rad(o))
					if v > best_v or (v == best_v and (absf(o) < absf(best_o) or (absf(o) == absf(best_o) and o < best_o))):
						best_v = v
						best_o = o
				var good := bool(pick["ok"]) and float(pick["offset_deg"]) == best_o and float(pick["vmg"]) >= best_v
				if not good:
					print("FAIL pico45 vmg ", f.get_file(), " h", hour, " nm", nm, " pick ", pick, " brute ", best_o, " ", best_v)
				ok = ok and good
				checked += 1
	# Hysteresis: a change of side needs 5 % more VMG than the best on the current side.
	var hy := GhostAgent.best_offset(_pico45_polar, phys, 14.0, 0.0, 0.5, 0.0, 30.0)
	var same_side := float(hy["offset_deg"]) >= 0.0
	var tie_ok := GhostAgent._better(-5.0, 1.0, 5.0, 1.0) and GhostAgent._better(0.0, 1.0, -5.0, 1.0) and not GhostAgent._better(5.0, 1.0, -5.0, 1.0)
	ok = ok and same_side and tie_ok and GhostAgent.candidates().size() == 25
	print("pico45_ghost_policy_vmg ", checked, " baked points (4 files x 4 hours x 5 positions): chosen offset = brute-force best of the 25 candidates (-60..+60 by 5°, ties smaller |offset| then negative); dead upwind from +30° stays on its side ", same_side, " (best any side ", hy["best_any_deg"], "°, kept ", hy["offset_deg"], "°); tie rule ", tie_ok, " ", "OK" if ok else "FAIL")
	return ok

func _pico45_ghost_times() -> bool:
	var ok := true
	var lim := ScenarioRun.RUN_LIMIT_H * 3600.0
	var slowest := 0.0
	for f in WeatherStore.list_baked():
		var a := _pico45_sim_ghost(f, GhostAgent.POLICY_COURSE, PICO45_DT, ScenarioRun.RUN_DEFAULT_SCALE)
		var b := _pico45_sim_ghost(f, GhostAgent.POLICY_VMG, PICO45_DT, ScenarioRun.RUN_DEFAULT_SCALE)
		var ta := float(a["finish_s"])
		var tb := float(b["finish_s"])
		var good := is_finite(ta) and is_finite(tb) and ta <= lim and tb <= lim
		slowest = maxf(slowest, maxf(ta, tb))
		print("pico45_ghost_times ", f.get_file(), " at x", int(ScenarioRun.RUN_DEFAULT_SCALE), " step ", "%.4f" % PICO45_DT, " s: ghost A ", "%.2f" % (ta / 3600.0), " h (", ScenarioRun.fmt_time(ta), "), ghost B ", "%.2f" % (tb / 3600.0), " h (", ScenarioRun.fmt_time(tb), "); real min at x120 ", "%.1f" % (ta / 120.0 / 60.0), " / ", "%.1f" % (tb / 120.0 / 60.0), ", at x240 ", "%.1f" % (ta / 240.0 / 60.0), " / ", "%.1f" % (tb / 240.0 / 60.0), "; water distance A ", "%.1f" % float(a["distance_nm"]), " nm, B ", "%.1f" % float(b["distance_nm"]), " nm ", "OK" if good else "FAIL")
		ok = ok and good
	print("pico45_ghost_times slowest ghost ", "%.2f" % (slowest / 3600.0), " h within the ", ScenarioRun.RUN_LIMIT_H, " h run limit ", "OK" if ok else "FAIL")
	return ok

func _pico45_beacon_budget() -> bool:
	var tris := 0
	var draws := 0
	var flat := true
	var holder := Node3D.new()
	root.add_child(holder)
	for c in [Color(1, 0, 0), Color(0, 0, 1)]:
		var b := GhostBeacon.new()
		b.build(c)
		holder.add_child(b)
		for n in b.get_children():
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				draws += mi.mesh.get_surface_count()
				for s in mi.mesh.get_surface_count():
					tris += _surface_tris(mi.mesh, s)
					var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
					flat = flat and mat != null and mat.albedo_texture == null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			elif n is Label3D:
				draws += 1
	holder.queue_free()
	var good := tris > 0 and tris <= 2000 and draws <= 4 and flat
	print("pico45_beacon_budget 2 beacons: triangles ", tris, " (limit 2000), draw calls ", draws, " (limit 4; mesh surfaces + 1 per label), flat untextured material ", flat, " ", "OK" if good else "FAIL")
	return good

func _pico45_gap_line() -> bool:
	var ahead := HudPanel.gap_line("en", "Ghost A · fixed course", 0.42)
	var behind := HudPanel.gap_line("fr", "Fantôme B · meilleur VMG", -1.26)
	var na := HudPanel.gap_line("en", "Ghost A · fixed course", NAN)
	var good := ahead == "Ghost A · fixed course  +0.4 nm" and behind == "Fantôme B · meilleur VMG  -1.3 nm" and na == "Ghost A · fixed course  n/a nm"
	var main_src := FileAccess.get_file_as_string("res://scripts/main.gd")
	good = good and main_src.contains("float(run.entry(g.id).get(\"progress_nm\", NAN)) - minf(progress_nm, run.leg_nm)")
	# Run HUD lines (gap + legend, gap, run limit, prestart) stay inside the 1920 px frame (8 px rule of _pico26_strings_and_strip).
	var px_per_m := VIEW_H_PX / (2.0 * 1.5 * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.STRIP_PIXEL_SIZE * px_per_m
	var widest := 0.0
	var widest_line := ""
	for l in ["en", "fr"]:
		var limit := UiStrings.s("run_limit", l) % int(ScenarioRun.RUN_LIMIT_H)
		for line in [HudPanel.gap_line(l, UiStrings.s("run_ghost_a", l), -12.34) + "  ·  " + UiStrings.s("run_gap_legend", l), HudPanel.gap_line(l, UiStrings.s("run_ghost_b", l), -12.34), limit, UiStrings.s("run_prestart", l)]:
			var w := ThemeDB.fallback_font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * s_px
			if w > widest:
				widest = w
				widest_line = str(line)
	var width_ok := (VIEW_W_PX - widest) / 2.0 >= STRIP_MIN_MARGIN_PX
	print("pico45_gap_line run HUD lines: widest ", "%.0f" % widest, " px of 1920, margin ", "%.1f" % ((VIEW_W_PX - widest) / 2.0), " px (min ", STRIP_MIN_MARGIN_PX, ") [", widest_line, "] ", "OK" if width_ok else "FAIL")
	good = good and width_ok
	print("pico45_gap_line [", ahead, "] [", behind, "] [", na, "] (gap = ghost progress - your progress, + = ahead of you, n/a before cast off) ", "OK" if good else "FAIL")
	return good

func _pico45_menu_items_state() -> bool:
	var ok := true
	var expect := {
		XrMenu.CTX_FREE: "free+,regatta+,staged+,stop_port+,port_info-,next_port+,settings+,credits+,close+",
		XrMenu.CTX_PORT: "free+,regatta+,staged+,cast_off+,port_info+,next_port+,settings+,credits+,close+",
		XrMenu.CTX_PRESTART: "free+,regatta+,staged+,cast_off+,port_info+,next_port+,settings+,credits+,restart+,close+",
		XrMenu.CTX_RUN: "free-,regatta-,staged-,stop_port-,port_info-,next_port-,settings+,credits+,restart+,resume+",
		XrMenu.CTX_RESULTS: "free+,regatta+,staged+,port_info-,next_port+,settings+,credits+,restart+,close+",
	}
	var expect_set := {
		XrMenu.CTX_RUN: "language+,sound+,autopilot+,speed-,date-,legend+,back+",
	}
	for c in expect:
		for lang in ["en", "fr"]:
			var rows := XrMenu.main_rows({"ctx": c, "lang": lang, "has_data": true})
			var got: PackedStringArray = []
			var reasons_ok := true
			for r in rows:
				got.append(str(r["id"]) + ("+" if bool(r["enabled"]) else "-"))
				if not bool(r["enabled"]):
					var key: String = "menu_locked_run" if c == XrMenu.CTX_RUN else "menu_locked_sailing"
					reasons_ok = reasons_ok and str(r["text"]).ends_with(" · " + UiStrings.s(key, lang))
			var srows := XrMenu.settings_rows({"ctx": c, "lang": lang})
			var sgot: PackedStringArray = []
			for r in srows:
				sgot.append(str(r["id"]) + ("+" if bool(r["enabled"]) else "-"))
			var swant := str(expect_set.get(c, "language+,sound+,autopilot+,speed+,date+,legend+,back+"))
			var good := ",".join(got) == str(expect[c]) and ",".join(sgot) == swant and reasons_ok and rows.size() <= 10
			if lang == "en" or not good:
				print("pico45_menu_items_state ", c, " ", lang, ": ", ",".join(got), " | settings ", ",".join(sgot), " | locked rows show their reason ", reasons_ok, " ", "OK" if good else "FAIL")
			ok = ok and good
	return ok

func _pico45_menu_longpress() -> bool:
	var a := XrMenu.new()
	a.menu_press()
	var a_open := a.menu_update(0.59)
	var a_rel := a.menu_release()
	var b := XrMenu.new()
	b.menu_press()
	var b1 := b.menu_update(0.3)
	var b2 := b.menu_update(0.3)
	var b_rel := b.menu_release()
	var c := XrMenu.new()
	c.menu_press()
	c.menu_chord_press()
	var c_open := c.menu_update(1.0)
	var c_rel := c.menu_release()
	var pure := not a_open and a_rel == "short" and not b1 and b2 and b_rel == "" and not c_open and c_rel == "" and XrMenu.LONG_PRESS_S == 0.6
	# In the scene: the same gestures through main.gd's controller callbacks.
	var m := _pico45_scene()
	var menu: XrMenu = m.get("menu") as XrMenu
	var hp: HudPanel = m.get("hud_panel") as HudPanel
	m.call("_on_xr_button", "menu_button", "left_hand")
	m.call("_process", 0.59)
	m.call("_on_xr_button_released", "menu_button", "left_hand")
	var s1 := hp.is_open and not menu.is_open
	m.call("_toggle_credits")
	m.call("_on_xr_button", "menu_button", "left_hand")
	m.call("_process", 0.3)
	m.call("_process", 0.31)
	var opened := menu.is_open
	m.call("_on_xr_button_released", "menu_button", "left_hand")
	var s2 := opened and menu.is_open and not hp.is_open
	m.call("_on_xr_button", "menu_button", "left_hand")
	m.call("_on_xr_button_released", "menu_button", "left_hand")
	var s3 := not menu.is_open and not hp.is_open
	m.call("_on_xr_button", "menu_button", "left_hand")
	m.call("_on_xr_button", "select_button", "left_hand")
	m.call("_process", 1.0)
	m.call("_on_xr_button_released", "menu_button", "left_hand")
	var s4 := not menu.is_open and not hp.is_open
	m.queue_free()
	var good := pure and s1 and s2 and s3 and s4
	print("pico45_menu_longpress held 0.59 s then released -> Credits ", a_rel, " (menu ", a_open, "); held 0.6 s -> menu opens ", b2, ", release does nothing ", b_rel == "", "; menu+select chord -> neither ", not c_open and c_rel == "", "; scene: short press Credits ", s1, ", long press menu ", s2, ", short press closes the menu ", s3, ", chord neither ", s4, " ", "OK" if good else "FAIL")
	return good

func _pico45_scene() -> Node:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	m.call("_process", 0.016)
	return m

func _pico45_menu_ray_hit() -> bool:
	var ranges: Array[Vector2] = [Vector2(0.5, 0.3), Vector2(0.3, 0.1)]
	var t := Transform3D.IDENTITY
	var r0 := XrMenu.hit_row(t, Vector3(0, 0.4, 2), Vector3(0, 0, -1), ranges, 1.0)
	var r1 := XrMenu.hit_row(t, Vector3(0.5, 0.2, 2), Vector3(0, 0, -1), ranges, 1.0)
	var miss := XrMenu.hit_row(t, Vector3(5, 0.2, 2), Vector3(0, 0, -1), ranges, 1.0)
	var miss_y := XrMenu.hit_row(t, Vector3(0, 0.9, 2), Vector3(0, 0, -1), ranges, 1.0)
	var par := XrMenu.hit_row(t, Vector3(0, 0.2, 2), Vector3(1, 0, 0), ranges, 1.0)
	var behind := XrMenu.hit_row(t, Vector3(0, 0.2, -2), Vector3(0, 0, -1), ranges, 1.0)
	var rot := Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 1, -4))
	var o := rot * Vector3(0.2, 0.4, 1.5)
	var d := rot.basis * Vector3(0, 0, -1)
	var r_rot := XrMenu.hit_row(rot, o, d, ranges, 1.0)
	var pure := r0 == 0 and r1 == 1 and miss == -1 and miss_y == -1 and par == -1 and behind == -1 and r_rot == 0
	# On the drawn panel: a ray from the eye to the middle of each row hits that row.
	var m := _pico45_scene()
	m.call("_open_menu")
	var menu: XrMenu = m.get("menu") as XrMenu
	var cam: Camera3D = m.get("cam") as Camera3D
	var scene_ok := menu.row_ranges.size() == menu.rows.size() and menu.rows.size() > 0
	for k in menu.row_ranges.size():
		var rg := menu.row_ranges[k]
		var target := menu.root.global_transform * Vector3(0.3, 0.5 * (rg.x + rg.y), 0.0)
		var hit := menu.hit_from(cam.global_position, target - cam.global_position)
		scene_ok = scene_ok and hit == k
	m.queue_free()
	var good := pure and scene_ok
	print("pico45_menu_ray_hit synthetic rows 0/1 -> ", r0, "/", r1, ", miss side ", miss, ", miss above ", miss_y, ", parallel ", par, ", plane behind ", behind, ", rotated panel ", r_rot, "; scene eye ray to every row of the open menu hits it ", scene_ok, " ", "OK" if good else "FAIL")
	return good

func _pico45_menu_stick_step() -> bool:
	var m := XrMenu.new()
	var seq: Array[float] = [0.7, 0.9, 0.5, 0.2, -0.65, -0.65, 0.0, 0.59, 0.6]
	var got: PackedStringArray = []
	for y in seq:
		got.append(str(m.stick_update(y)))
	var want := "-1,0,0,0,1,0,0,0,-1"
	var good := ",".join(got) == want and XrMenu.STICK_STEP == 0.6 and XrMenu.STICK_REARM == 0.3
	print("pico45_menu_stick_step y ", seq, " -> ", ",".join(got), " (want ", want, ": one step per push at |y| >= 0.6, re-armed under 0.3) ", "OK" if good else "FAIL")
	return good

func _pico45_event_codes(action: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			out.append("key:%d" % (k.keycode if k.keycode != 0 else k.physical_keycode))
		elif ev is InputEventJoypadButton:
			out.append("btn:%d" % (ev as InputEventJoypadButton).button_index)
		elif ev is InputEventJoypadMotion:
			out.append("axis:%d" % (ev as InputEventJoypadMotion).axis)
	return out

func _pico45_input_collisions() -> bool:
	var new_actions: PackedStringArray = ["menu_toggle", "menu_up", "menu_down", "menu_accept"]
	var old_actions: PackedStringArray = ["helm_left", "helm_right", "sheet_in", "sheet_out", "helm_centre", "toggle_autopilot", "toggle_mute"]
	var taken := {}
	for a in old_actions:
		for c in _pico45_event_codes(a):
			taken[c] = a
	for k in [KEY_L, KEY_K, KEY_O, KEY_I, KEY_J, KEY_B, KEY_N, KEY_COMMA, KEY_PERIOD, KEY_SLASH, KEY_SPACE, KEY_BRACKETLEFT, KEY_BRACKETRIGHT]:
		taken["key:%d" % k] = "main.gd key"
	var ok := true
	var seen := {}
	var listing: PackedStringArray = []
	for a in new_actions:
		var codes := _pico45_event_codes(a)
		ok = ok and InputMap.has_action(a) and codes.size() >= 2
		for c in codes:
			if taken.has(c) or seen.has(c):
				print("FAIL pico45 input collision ", a, " ", c, " with ", taken.get(c, seen.get(c, "")))
				ok = false
			seen[c] = a
		listing.append(a + "=" + "/".join(codes))
	var tab_ok := _pico45_event_codes("menu_toggle").has("key:%d" % KEY_TAB) and _pico45_event_codes("menu_toggle").has("btn:6")
	ok = ok and tab_ok
	print("pico45_input_collisions ", ", ".join(listing), " share no event with the 7 existing actions or L K O I J B N , . / Space [ ] ", "OK" if ok else "FAIL")
	return ok

func _pico45_action(m: Node, action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	m.call("_unhandled_input", ev)

func _pico45_start_regatta(m: Node) -> void:
	m.call("_start_scenario", ScenarioRun.MODE_REGATTA)
	_pico43_key(m, KEY_O)
	for _i in 30:
		m.call("_process", PICO45_DT)

## While the voyage clock is held, helm offset, yaw and sheet do not move,
## even with the helm and sheet actions held. Cast off resets the player helm
## so it starts at offset 0 with the ghosts. An unknown heading may still be
## placed on the course once (HelmInput.update_helm); that is not a turn.
func _pico45_helm_frozen() -> bool:
	var m := _pico45_scene()
	m.call("_start_scenario", ScenarioRun.MODE_REGATTA)
	m.call("_process", PICO45_DT)
	var helm: HelmInput = m.get("helm") as HelmInput
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var route: RouteStops = m.get("route") as RouteStops
	var course := float(m.call("_course_at", 0.0))
	var prestart := run.state == ScenarioRun.ST_PRESTART and route.at_port
	helm.autopilot = false
	helm.offset_deg = 25.0
	helm.heading_deg = course
	helm.sheet_deg = 40.0
	m.set("_heading", course)
	Input.action_press("helm_right")
	Input.action_press("sheet_in")
	for _i in 12:
		m.call("_process", PICO45_DT)
	var pre_held := helm.offset_deg == 25.0 and helm.heading_deg == course and helm.sheet_deg == 40.0 and not helm.autopilot and float(m.get("_heading")) == course and float(m.get("sim_s")) == 0.0
	Input.action_release("helm_right")
	Input.action_release("sheet_in")
	m.call("_cast_off")
	var ghosts: Array = m.get("ghosts")
	var ga: GhostAgent = ghosts[0]
	var reset := run.state == ScenarioRun.ST_RUNNING and helm.offset_deg == 0.0 and helm.autopilot and is_nan(helm.heading_deg) and is_nan(helm.sheet_deg) and ga.helm.offset_deg == 0.0 and is_nan(ga.helm.heading_deg)
	m.call("_process", PICO45_DT)
	var placed := helm.offset_deg == 0.0 and is_equal_approx(helm.heading_deg, float(m.call("_course_at", float(m.get("progress_nm")))))
	helm.autopilot = false
	helm.offset_deg = 25.0
	helm.heading_deg = course
	helm.sheet_deg = 40.0
	m.set("_heading", course)
	m.set("paused", true)
	var sim_before := float(m.get("sim_s"))
	var g_before := ga.progress_nm
	Input.action_press("helm_right")
	Input.action_press("sheet_in")
	for _i in 12:
		m.call("_process", PICO45_DT)
	var pause_held := helm.offset_deg == 25.0 and helm.heading_deg == course and helm.sheet_deg == 40.0 and float(m.get("_heading")) == course and float(m.get("sim_s")) == sim_before and ga.progress_nm == g_before
	m.set("paused", false)
	m.call("_open_menu")
	for _i in 8:
		m.call("_process", PICO45_DT)
	var menu_held := (m.get("menu") as XrMenu).is_open and helm.offset_deg == 25.0 and helm.heading_deg == course and float(m.get("_heading")) == course
	m.call("_close_menu")
	run.state = ScenarioRun.ST_FINISHED
	for _i in 8:
		m.call("_process", PICO45_DT)
	var results_held := run.ended() and helm.offset_deg == 25.0 and helm.heading_deg == course and float(m.get("_heading")) == course
	run.state = ScenarioRun.ST_RUNNING
	m.call("_process", PICO45_DT)
	var moved := helm.offset_deg > 25.0 and not is_equal_approx(helm.heading_deg, course) and helm.sheet_deg < 40.0
	Input.action_release("helm_right")
	Input.action_release("sheet_in")
	m.queue_free()
	var good := prestart and pre_held and reset and placed and pause_held and menu_held and results_held and moved
	print("pico45_helm_frozen prestart at the line ", prestart, "; 12 frames of helm+sheet while held: offset, heading, sheet unchanged ", pre_held, "; cast off resets player and ghost A to offset 0, heading unknown ", reset, "; first running frame places the heading on the course ", placed, "; pause holds helm, yaw, sheet, clock and ghost A ", pause_held, "; menu holds them ", menu_held, "; results hold them ", results_held, "; the same input moves helm and yaw once the clock runs ", moved, " ", "OK" if good else "FAIL")
	return good

func _pico45_menu_modal() -> bool:
	var m := _pico45_scene()
	_pico45_start_regatta(m)
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var menu: XrMenu = m.get("menu") as XrMenu
	var helm: HelmInput = m.get("helm") as HelmInput
	var sound: SoundScape = m.get("sound") as SoundScape
	var ghosts: Array = m.get("ghosts")
	var running := run.running()
	_pico43_key(m, KEY_TAB)
	var opened := menu.is_open
	var before := [float(m.get("sim_s")), float(m.get("progress_nm")), (ghosts[0] as GhostAgent).progress_nm, (ghosts[1] as GhostAgent).progress_nm, helm.offset_deg, helm.autopilot, sound.is_muted(), int(m.get("file_idx")), helm.centring]
	Input.action_press("helm_right")
	Input.action_press("sheet_in")
	_pico45_action(m, "toggle_autopilot")
	_pico45_action(m, "toggle_mute")
	_pico45_action(m, "helm_centre")
	_pico43_key(m, KEY_N)
	m.call("_on_xr_button", "ax_button", "right_hand")
	m.call("_on_xr_button", "primary_click", "left_hand")
	m.call("_on_xr_button", "select_button", "right_hand")
	for _i in 20:
		m.call("_process", PICO45_DT)
	var after := [float(m.get("sim_s")), float(m.get("progress_nm")), (ghosts[0] as GhostAgent).progress_nm, (ghosts[1] as GhostAgent).progress_nm, helm.offset_deg, helm.autopilot, sound.is_muted(), int(m.get("file_idx")), helm.centring]
	Input.action_release("helm_right")
	Input.action_release("sheet_in")
	var frozen := before == after
	var hidden := not (m.get("hud") as Label3D).visible and not (m.get("hud_panel") as HudPanel).is_open
	_pico43_key(m, KEY_TAB)
	var closed := not menu.is_open
	var blocked := not menu.sheet_allowed(0.8, 0.0)
	var still := not menu.sheet_allowed(0.1, 0.5)
	var rearmed := menu.sheet_allowed(0.1, 0.19)
	var moving := false
	var p0 := float(m.get("progress_nm"))
	for _i in 5:
		m.call("_process", PICO45_DT)
	moving = float(m.get("progress_nm")) > p0
	m.queue_free()
	var good := running and opened and frozen and hidden and closed and blocked and still and rearmed and moving
	print("pico45_menu_modal running regatta, Tab opens ", opened, "; 20 frames with helm, sheet, autopilot, mute, centre, N, A/X, thumbstick click, right select -> clock, progress, both ghosts, helm, autopilot, mute, date unchanged ", frozen, ", HUD hidden ", hidden, "; Tab closes ", closed, "; sheet blocked while a trigger >= 0.2 ", blocked and still, ", re-armed under 0.2 ", rearmed, "; voyage moves again ", moving, " ", "OK" if good else "FAIL")
	return good

## Panel geometry shared by the PICO-45 in-view checks (same derivation as
## _pico42b_panel_in_view and _pico43_strings_legibility). lines: the panel's
## logical lines; full_width: the backing spans the whole label box (menu).
func _pico45_in_view(lines: PackedStringArray, full_width: bool) -> Dictionary:
	# Same font as the panels draw (XrMenu.panel_font: the Credits glyph spacing).
	var font: Font = XrMenu.panel_font()
	var back_dist := HudPanel.PANEL_DISTANCE_M + 0.01
	var px_per_m := VIEW_H_PX / (2.0 * back_dist * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.PANEL_PIXEL_SIZE * px_per_m
	var pitch := font.get_height(HudPanel.PANEL_FONT_SIZE) + HudPanel.CREDITS_LINE_SPACING_PX
	var pad_font := HudPanel.PANEL_PAD_M / HudPanel.PANEL_PIXEL_SIZE
	var box_left_px := VIEW_W_PX / 2.0 - 0.5 * HudPanel.PANEL_WIDTH_PX * s_px
	var n := XrMenu.total_rendered_lines(lines)
	var mw := 0.0
	for l in lines:
		mw = maxf(mw, XrMenu.widest_line_px(l))
	if full_width:
		mw = HudPanel.PANEL_WIDTH_PX
	var back_h := (float(n) * pitch + 2.0 * pad_font) * s_px
	var m_v := (VIEW_H_PX - back_h) / 2.0
	var m_left := box_left_px - pad_font * s_px
	var m_right := VIEW_W_PX - (box_left_px + (mw + pad_font) * s_px)
	var cap := _pico42_predicted_cap_px(HudPanel.PANEL_FONT_SIZE, HudPanel.PANEL_PIXEL_SIZE, HudPanel.PANEL_DISTANCE_M)
	var good := n <= XrMenu.MAX_LINES and m_v >= VIEW_MARGIN_PX and m_left >= VIEW_MARGIN_PX and m_right >= VIEW_MARGIN_PX and cap >= PICO42_MIN_CAP_PX
	return {"ok": good, "lines": n, "m_v": m_v, "m_left": m_left, "m_right": m_right, "cap": cap, "widest_px": mw * s_px}

func _pico45_view_str(v: Dictionary) -> String:
	return "rendered lines %d (max %d), margin top/bottom %.1f px, left %.1f px, right %.1f px (min %.0f), cap %.1f px = %.2f %%" % [int(v["lines"]), XrMenu.MAX_LINES, float(v["m_v"]), float(v["m_left"]), float(v["m_right"]), VIEW_MARGIN_PX, float(v["cap"]), float(v["cap"]) / 10.8]

func _pico45_menu_panel_in_view() -> bool:
	var ok := true
	var r := RouteStops.new()
	r.load_file(RouteStops.CATALOGUE_PATH)
	for lang in ["en", "fr"]:
		var worst := {}
		var worst_name := ""
		for c in [XrMenu.CTX_FREE, XrMenu.CTX_PORT, XrMenu.CTX_PRESTART, XrMenu.CTX_RUN, XrMenu.CTX_RESULTS]:
			for has_data in [true, false]:
				for lvl in [XrMenu.LEVEL_MAIN, XrMenu.LEVEL_SETTINGS, XrMenu.LEVEL_LEGEND]:
					var ctx := {"ctx": c, "lang": lang, "has_data": has_data, "muted": true, "autopilot": false, "scale": 480.0, "date": "2027-05-15", "legs": r.legs, "leg_nm": 60.0}
					var v := _pico45_in_view(XrMenu.lines_for(lvl, ctx), true)
					if not bool(v["ok"]):
						print("FAIL pico45 menu in view ", lang, " ", c, " ", lvl, " ", _pico45_view_str(v))
						ok = false
					if worst.is_empty() or int(v["lines"]) > int(worst["lines"]):
						worst = v
						worst_name = c + "/" + lvl
		print("pico45_menu_panel_in_view ", lang, " worst case ", worst_name, ": ", _pico45_view_str(worst), " ", "OK" if ok else "FAIL")
	return ok

func _pico45_stage_list() -> bool:
	var r := RouteStops.new()
	r.load_file(RouteStops.CATALOGUE_PATH)
	var ok := r.legs.size() == 35
	var seen := {}
	var pages := StageList.page_count(r.legs.size())
	for lang in ["en", "fr"]:
		for p in pages:
			for row in StageList.page_rows(r.legs, p, lang, 60.0, true):
				var i := int(row["leg_index"])
				var key: String = lang + str(i)
				ok = ok and not seen.has(key)
				seen[key] = true
				var t := str(row["text"])
				if i == 0:
					ok = ok and bool(row["enabled"]) and t.contains(UiStrings.s("stage_playable", lang) % "60") and t.contains("1727.1")
				else:
					ok = ok and not bool(row["enabled"]) and t.ends_with(UiStrings.s("menu_locked_no_data", lang))
					for w in [" kn", "Wind", "Vent", " h ", "Hs", "°"]:
						ok = ok and not t.contains(w)
				ok = ok and t.contains(RouteStops.leg_display(r.legs[i]))
	ok = ok and seen.size() == 70
	var no_data_first := StageList.page_rows(r.legs, 0, "en", 60.0, false)[0]
	ok = ok and not bool(no_data_first["enabled"])
	print("pico45_stage_list ", r.legs.size(), " rows from routes-naviguide.json on ", pages, " pages of ", StageList.PAGE_SIZE, ", every row on exactly one page (EN and FR) , only stage 1 playable (first 60 nm), 34 locked \"", UiStrings.s("menu_locked_no_data", "en"), "\" with no weather value; no baked file -> stage 1 locked too ", "OK" if ok else "FAIL")
	return ok

func _pico45_stage_page_in_view() -> bool:
	var r := RouteStops.new()
	r.load_file(RouteStops.CATALOGUE_PATH)
	# A9: the largest page size (at most 8) for which every page fits, in EN and FR.
	var largest := 0
	for size in range(1, 9):
		var fits := true
		var n_pages := int(ceil(float(r.legs.size()) / float(size)))
		for lang in ["en", "fr"]:
			for p in n_pages:
				var lines: PackedStringArray = [UiStrings.s("stage_title", lang) + "  ·  " + UiStrings.s("stage_page", lang) % [p + 1, n_pages]]
				for i in range(p * size, mini(p * size + size, r.legs.size())):
					lines.append(str(StageList.row(r.legs, i, lang, 60.0, true)["text"]))
				for k in ["menu_page_next", "menu_page_prev", "menu_back"]:
					lines.append(UiStrings.s(k, lang))
				fits = fits and bool(_pico45_in_view(lines, true)["ok"])
		if fits:
			largest = size
	var ok := largest >= 1 and StageList.PAGE_SIZE == largest
	for lang in ["en", "fr"]:
		var worst := {}
		var worst_p := 0
		for p in StageList.page_count(r.legs.size()):
			var ctx := {"lang": lang, "legs": r.legs, "leg_nm": 60.0, "has_data": true, "page": p}
			var v := _pico45_in_view(XrMenu.lines_for(XrMenu.LEVEL_STAGES, ctx), true)
			ok = ok and bool(v["ok"])
			if worst.is_empty() or int(v["lines"]) > int(worst["lines"]):
				worst = v
				worst_p = p
		print("pico45_stage_page_in_view ", lang, " page size ", StageList.PAGE_SIZE, " (largest that fits: ", largest, "), worst page ", worst_p + 1, ": ", _pico45_view_str(worst), " ", "OK" if ok else "FAIL")
	return ok

## Results data like main.gd builds it, for the text and in-view checks.
func _pico45_results_case(lang: String, label: String, you_finished: bool, ghosts_finished: bool, manual: bool) -> Dictionary:
	var entries: Array[Dictionary] = [
		{"id": ScenarioRun.ID_YOU, "progress_nm": 60.0 if you_finished else 41.37, "distance_nm": 63.42, "finish_s": 40213.4 if you_finished else NAN, "dnf": not you_finished},
		{"id": ScenarioRun.ID_GHOST_A, "progress_nm": 60.0 if ghosts_finished else 52.18, "distance_nm": 60.0, "finish_s": 40213.4 if ghosts_finished else NAN, "dnf": not ghosts_finished},
		{"id": ScenarioRun.ID_GHOST_B, "progress_nm": 60.0 if ghosts_finished else 49.9, "distance_nm": 66.1, "finish_s": 38001.9 if ghosts_finished else NAN, "dnf": not ghosts_finished},
	]
	var ranking := ScenarioRun.ranking(entries)
	var names := {ScenarioRun.ID_YOU: UiStrings.s("run_you", lang), ScenarioRun.ID_GHOST_A: UiStrings.s("run_ghost_a", lang), ScenarioRun.ID_GHOST_B: UiStrings.s("run_ghost_b", lang)}
	var you := {}
	for rr in ranking:
		if str(rr["id"]) == ScenarioRun.ID_YOU:
			you = rr
	return {"scenario_key": "menu_regatta", "mode_label": label, "date": "2027-05-15", "scale": 240.0, "ranking": ranking,
		"names": names, "you": you, "elapsed_s": 40213.4 if you_finished else 86400.0, "leg_nm": 60.0, "manual_helm": manual}

func _pico45_results_text() -> bool:
	var ok := true
	for lang in ["en", "fr"]:
		var fin := HudPanel.results_text(lang, _pico45_results_case(lang, "Recent replay · archived GFS runs", true, true, false))
		var need: PackedStringArray = [UiStrings.s("results_title", lang), "Recent replay · archived GFS runs", UiStrings.s("hud_source", lang), "2027-05-15", UiStrings.s("results_scale", lang) % 240,
			UiStrings.s("run_you", lang), UiStrings.s("run_ghost_a", lang), UiStrings.s("run_ghost_b", lang), "11:10:13", "10:33:22",
			UiStrings.s("results_time", lang) % "11:10:13", UiStrings.s("results_vmg", lang) % "5.4", UiStrings.s("results_helm_auto", lang), UiStrings.s("results_restart", lang)]
		var f_ok := true
		for s in need:
			if not fin.contains(s):
				print("FAIL pico45 results ", lang, " missing [", s, "]")
				f_ok = false
		f_ok = f_ok and fin.contains("1  ") and fin.contains("2=  ")
		var dnf := HudPanel.results_text(lang, _pico45_results_case(lang, "Recent replay · archived GFS runs", false, false, true))
		var d_ok := dnf.contains(UiStrings.s("results_dnf", lang)) and dnf.contains(UiStrings.s("results_reached", lang) % ["41.4", "60.0"]) and not dnf.contains(UiStrings.s("results_time", lang).split("%")[0]) and dnf.contains(UiStrings.s("results_helm_manual", lang))
		d_ok = d_ok and dnf.contains(UiStrings.s("results_reached", lang) % ["52.2", "60.0"])
		print("pico45_results_text ", lang, " finish: mode, source, date, voyage speed, 3 ranks with times (tie 2=), elapsed, mean VMG, helm tag, restart hint ", f_ok, "; DNF: \"", UiStrings.s("results_reached", lang) % ["41.4", "60.0"], "\", no elapsed time ", d_ok, " ", "OK" if f_ok and d_ok else "FAIL")
		ok = ok and f_ok and d_ok
	return ok

func _pico45_results_in_view() -> bool:
	var ok := true
	for lang in ["en", "fr"]:
		var worst := {}
		var worst_name := ""
		var dropped := 0
		for f in WeatherStore.list_baked():
			var s := WeatherStore.new()
			s.load_file(f)
			for yf in [true, false]:
				for gf in [true, false]:
					var lines := HudPanel.results_lines(lang, _pico45_results_case(lang, s.label(lang), yf, gf, true))
					var dist_shown := "\n".join(lines).contains(UiStrings.s("results_dist", lang).split("%")[0])
					if not dist_shown:
						dropped += 1
					var v := _pico45_in_view(lines, false)
					ok = ok and bool(v["ok"])
					if worst.is_empty() or int(v["lines"]) > int(worst["lines"]):
						worst = v
						worst_name = f.get_file() + (" finish" if yf else " dnf")
		print("pico45_results_in_view ", lang, " worst ", worst_name, ": ", _pico45_view_str(worst), "; cases with distance dropped ", dropped, "/16 ", "OK" if ok else "FAIL")
	return ok

func _pico45_strings_en_fr() -> bool:
	var re := RegEx.new()
	re.compile("%[-+0-9.]*[sdf]")
	var miss := 0
	var bad_ph: PackedStringArray = []
	for k in UiStrings.PICO45_KEYS:
		var en := UiStrings.s(k, "en")
		var fr := UiStrings.s(k, "fr")
		if en.strip_edges() == "" or fr.strip_edges() == "":
			miss += 1
		var pe: PackedStringArray = []
		var pf: PackedStringArray = []
		for mm in re.search_all(en):
			pe.append(mm.get_string())
		for mm in re.search_all(fr):
			pf.append(mm.get_string())
		if pe != pf:
			bad_ph.append(k)
	# The menu hint line is no wider than the widest existing HUD line (8 px margin rule of _pico26_strings_and_strip).
	var px_per_m := VIEW_H_PX / (2.0 * 1.5 * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.STRIP_PIXEL_SIZE * px_per_m
	var font := ThemeDB.fallback_font
	var widest_old := 0.0
	for l in ["en", "fr"]:
		for k in ["hud_source", "hud_hint_keys", "hud_hint_more"]:
			widest_old = maxf(widest_old, font.get_string_size(UiStrings.s(k, l), HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * s_px)
	var hint_w := 0.0
	for l in ["en", "fr"]:
		hint_w = maxf(hint_w, font.get_string_size(UiStrings.s("hud_hint_menu", l), HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * s_px)
	var strip_has := str(HudPanel.strip("en", {}).get("aux", "")).contains(UiStrings.s("hud_hint_menu", "en"))
	var hint_ok := hint_w <= widest_old and (VIEW_W_PX - hint_w) / 2.0 >= STRIP_MIN_MARGIN_PX and strip_has
	var good := miss == 0 and bad_ph.is_empty() and hint_ok and UiStrings.PICO45_KEYS.size() == 52
	print("pico45_strings_en_fr ", UiStrings.PICO45_KEYS.size(), " new keys, EN and FR non-empty ", miss == 0, ", same % placeholders ", bad_ph.is_empty(), " ", bad_ph, "; menu hint line ", "%.0f" % hint_w, " px <= widest existing HUD line ", "%.0f" % widest_old, " px, in the strip ", strip_has, " ", "OK" if good else "FAIL")
	return good

## End to end, headless, fixed step: menu -> Regatta -> Cast off -> run -> finish
## -> results -> Restart, with the keyboard path of the menu (Tab, ↓, Enter).
## The player does not touch the controls, so the run also checks that an idle
## boat ties ghost A (_pico45_ghost_a_equals_idle_player).
func _pico45_menu_pick(m: Node, id: String) -> bool:
	var menu: XrMenu = m.get("menu") as XrMenu
	if not menu.is_open:
		_pico43_key(m, KEY_TAB)
	var guard := 0
	while guard < 20 and str(menu.rows[menu.highlight]["id"]) != id:
		_pico43_key(m, KEY_DOWN)
		guard += 1
	if str(menu.rows[menu.highlight]["id"]) != id:
		return false
	_pico43_key(m, KEY_ENTER)
	return true

func _pico45_scripted_regatta() -> bool:
	var m := _pico45_scene()
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var route: RouteStops = m.get("route") as RouteStops
	var hp: HudPanel = m.get("hud_panel") as HudPanel
	var menu: XrMenu = m.get("menu") as XrMenu
	var steps: PackedStringArray = []
	var ok := run.mode == ScenarioRun.MODE_FREE
	ok = _pico45_menu_pick(m, XrMenu.R_REGATTA) and ok
	m.call("_process", PICO45_DT)
	var pre := run.mode == ScenarioRun.MODE_REGATTA and run.state == ScenarioRun.ST_PRESTART and route.at_port and str(route.active_port()["name"]) == "La Rochelle" and float(m.get("time_scale")) == ScenarioRun.RUN_DEFAULT_SCALE and not menu.is_open
	steps.append("regatta prestart at La Rochelle x240 " + str(pre))
	ok = _pico45_menu_pick(m, XrMenu.R_CAST_OFF) and ok
	var cast := run.state == ScenarioRun.ST_RUNNING and not route.at_port
	steps.append("cast off -> running " + str(cast))
	var frames := 0
	var gap_seen := false
	var aux: Label3D = hp.aux
	var t0 := Time.get_ticks_msec()
	while run.running() and frames < 40000:
		m.call("_process", PICO45_DT)
		frames += 1
		if frames == 600:
			gap_seen = aux.text.contains(UiStrings.s("run_gap_legend", str(m.get("lang"))))
	var ms := Time.get_ticks_msec() - t0
	m.call("_process", PICO45_DT)
	var you := run.entry(ScenarioRun.ID_YOU)
	var ga := run.entry(ScenarioRun.ID_GHOST_A)
	var gb := run.entry(ScenarioRun.ID_GHOST_B)
	var finished := run.state == ScenarioRun.ST_FINISHED and is_finite(float(you["finish_s"])) and run.is_done(ga) and run.is_done(gb)
	var results := hp.results_open and hp.results_root.visible and hp.results_label.text.contains(UiStrings.s("results_title", str(m.get("lang")))) and not (m.get("hud") as Label3D).visible
	steps.append("finish after %d frames (%d ms) -> results panel %s" % [frames, ms, str(results)])
	var ranking := ScenarioRun.ranking(run.entries)
	var tie := float(you["finish_s"]) == float(ga["finish_s"])
	var shared := false
	for r in ranking:
		if str(r["id"]) == ScenarioRun.ID_YOU:
			shared = bool(r["shared"]) or ranking.size() == 1
	var file := (m.get("store") as WeatherStore).path.get_file()
	print("pico45_ghost_a_equals_idle_player ", file, " x240 step ", "%.4f" % PICO45_DT, " s: you ", ScenarioRun.fmt_time(float(you["finish_s"])), " (", "%.6f" % float(you["finish_s"]), " s), ghost A ", ScenarioRun.fmt_time(float(ga["finish_s"])), " (", "%.6f" % float(ga["finish_s"]), " s), identical ", tie, ", shared rank ", shared, " ", "OK" if tie and shared else "FAIL")
	ok = ok and tie and shared
	var locked_port := not route.root.visible
	ok = _pico45_menu_pick(m, XrMenu.R_RESTART) and ok
	m.call("_process", PICO45_DT)
	var restarted := run.state == ScenarioRun.ST_PRESTART and not hp.results_open and float(m.get("progress_nm")) == 0.0 and float(m.get("sim_s")) == 0.0 and route.at_port
	steps.append("restart -> prestart, results closed " + str(restarted))
	m.queue_free()
	ok = ok and pre and cast and finished and results and gap_seen and locked_port and restarted
	print("pico45_scripted_regatta ", "; ".join(steps), "; ghost gap lines on the HUD ", gap_seen, "; ranking ", ranking.map(func(r: Dictionary) -> String: return str(r["id"]) + " " + ScenarioRun.rank_label(r) + " " + ScenarioRun.fmt_time(float(r["time_s"]))), " ", "OK" if ok else "FAIL")
	return ok

func _pico45_locks_in_run() -> bool:
	var m := _pico45_scene()
	_pico45_start_regatta(m)
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var route: RouteStops = m.get("route") as RouteStops
	var before := [int(m.get("file_idx")), float(m.get("time_scale")), route.at_port, route.port_idx, str(m.get("selected_date")), bool(m.get("date_list_open")), run.state]
	for k in [KEY_N, KEY_B, KEY_BRACKETRIGHT, KEY_BRACKETLEFT, KEY_O, KEY_J, KEY_COMMA]:
		_pico43_key(m, k)
	m.call("_on_xr_button", "ax_button", "right_hand")
	m.call("_on_xr_button", "by_button", "left_hand")
	m.call("_process", PICO45_DT)
	var after := [int(m.get("file_idx")), float(m.get("time_scale")), route.at_port, route.port_idx, str(m.get("selected_date")), bool(m.get("date_list_open")), run.state]
	var same := before == after and run.running() and float(m.get("progress_nm")) > 0.0
	# The menu rows are locked too, and a locked row does nothing.
	m.call("_open_menu")
	var menu: XrMenu = m.get("menu") as XrMenu
	var locked_rows := true
	for r in menu.rows:
		if str(r["id"]) in [XrMenu.R_FREE, XrMenu.R_REGATTA, XrMenu.R_STAGED, XrMenu.R_STOP_PORT, XrMenu.R_NEXT_PORT, XrMenu.R_PORT_INFO]:
			locked_rows = locked_rows and not bool(r["enabled"])
	menu.set_highlight(0)
	m.call("_menu_activate")
	var noop := run.running() and run.mode == ScenarioRun.MODE_REGATTA and menu.is_open
	m.queue_free()
	var good := same and locked_rows and noop
	print("pico45_locks_in_run N, B, ], [, O, J, comma, A/X, B/Y during a run -> date, voyage speed, port state, port, list unchanged and still running ", same, "; scenario, stop, port and next-port rows locked ", locked_rows, ", activating a locked row does nothing ", noop, " ", "OK" if good else "FAIL")
	return good

func _pico45_port_panel_rule() -> bool:
	var m := _pico45_scene()
	_pico45_start_regatta(m)
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var route: RouteStops = m.get("route") as RouteStops
	var shown: PackedStringArray = []
	var ok := true
	for st in [ScenarioRun.ST_RUNNING, ScenarioRun.ST_FINISHED, ScenarioRun.ST_DNF]:
		run.state = st
		route.at_port = true
		route.panel_open = true
		m.call("_process", PICO45_DT)
		_pico43_key(m, KEY_I)
		m.call("_toggle_port_panel")
		m.call("_process", PICO45_DT)
		var hidden := not route.root.visible and not route.panel_visible() and not route.at_port
		shown.append(st + " hidden " + str(hidden))
		ok = ok and hidden
	# In prestart (at the start line) the panel works as in PICO-43.
	m.call("_start_scenario", ScenarioRun.MODE_REGATTA)
	m.call("_process", PICO45_DT)
	var pre_ok := run.state == ScenarioRun.ST_PRESTART and route.root.visible
	m.queue_free()
	ok = ok and pre_ok
	print("pico45_port_panel_rule forced at_port + panel_open + I key: ", ", ".join(shown), "; prestart at the start line shows it ", pre_ok, " ", "OK" if ok else "FAIL")
	return ok

func _pico45_no_data_locked() -> bool:
	var rows := XrMenu.main_rows({"ctx": XrMenu.CTX_FREE, "lang": "en", "has_data": false})
	var ok := true
	for r in rows:
		if str(r["id"]) in [XrMenu.R_REGATTA, XrMenu.R_STAGED]:
			ok = ok and not bool(r["enabled"]) and str(r["text"]).ends_with(UiStrings.s("menu_locked_no_data", "en"))
	var m := _pico45_scene()
	m.set("no_data", true)
	(m.get("store") as WeatherStore).data = {}
	m.call("_start_scenario", ScenarioRun.MODE_REGATTA)
	m.call("_start_scenario", ScenarioRun.MODE_STAGED)
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var scene_ok := run.mode == ScenarioRun.MODE_FREE and run.state == ScenarioRun.ST_IDLE
	m.queue_free()
	ok = ok and scene_ok
	print("pico45_no_data_locked no baked file: Regatta and Staged rows \"", UiStrings.s("menu_locked_no_data", "en"), "\", starting them does nothing (still Free sail) ", scene_ok, " ", "OK" if ok else "FAIL")
	return ok

func _pico45_free_sail_unchanged() -> bool:
	var m := _pico45_scene()
	m.call("_process", PICO45_DT)
	var run: ScenarioRun = m.get("run") as ScenarioRun
	var route: RouteStops = m.get("route") as RouteStops
	var hp: HudPanel = m.get("hud_panel") as HudPanel
	var menu: XrMenu = m.get("menu") as XrMenu
	var helm: HelmInput = m.get("helm") as HelmInput
	var cam: Camera3D = m.get("cam") as Camera3D
	var beacons: Array = m.get("beacons")
	var cockpit := (m.get("boat") as Node3D).get_node("Cockpit")
	var in_cockpit := cockpit.is_ancestor_of(cam)
	var panels_hidden := not route.root.visible and not hp.root.visible and not hp.results_root.visible and not menu.root.visible and not (beacons[0] as Node3D).visible and not (beacons[1] as Node3D).visible
	var good := run.mode == ScenarioRun.MODE_FREE and run.state == ScenarioRun.ST_IDLE and helm.autopilot and helm.offset_deg == 0.0 and float(m.get("time_scale")) == 120.0
	good = good and not route.at_port and panels_hidden and (m.get("hud") as Label3D).visible and in_cockpit and float(m.get("progress_nm")) > 0.0
	m.queue_free()
	print("pico45_free_sail_unchanged opens in the cockpit ", in_cockpit, ", Free sail idle, autopilot on, offset 0, voyage x120, underway, no panel or beacon shown ", panels_hidden, ", HUD shown, boat moving ", "OK" if good else "FAIL")
	return good

## From launch (scene in the tree, free sail, autopilot on) a held helm is manual
## before 10 s of scene time and before 10 s of wall time. The voyage clock is
## not required: free sail is not stopped at a port.
func _pico2_helm_under_10s() -> bool:
	var t0 := Time.get_ticks_usec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	Input.action_press("helm_right")
	var helm: HelmInput = m.get("helm") as HelmInput
	var taken := -1.0
	var manual := false
	for _i in 600:
		m.call("_process", 1.0 / 60.0)
		if helm != null and not helm.autopilot and absf(helm.offset_deg) > 0.0:
			taken = float(m.get("scene_t"))
			manual = helm.helm_line("en").begins_with("Helm: manual") and helm.helm_line("fr").begins_with("Barre : manuelle")
			break
		if float(m.get("scene_t")) >= 10.0:
			break
	Input.action_release("helm_right")
	var wall := float(Time.get_ticks_usec() - t0) / 1000000.0
	var at_port: bool = (m.get("route") as RouteStops).at_port
	var good := taken >= 0.0 and taken < 10.0 and wall < 10.0 and manual and not at_port
	print("pico2 helm taken in ", "%.4f" % taken, " s of scene time (limit 10 s), wall ", "%.3f" % wall, " s from launch, manual label ", manual, ", not at a port ", not at_port, " ", "OK" if good else "FAIL")
	m.queue_free()
	return good

## Provenance used only inside the self-test (example.org is reserved for
## examples). No real protected-area polygon or publisher is implied.
const PICO2_TEST_SOURCE := {
	"source_url": "https://example.org/selftest-only",
	"publisher": "Self-test fixture",
	"licence": "test only",
	"retrieved_at": "2026-12-17",
}
const PICO2_TEST_RING := '"features":[{"type":"Feature","properties":{"site_id":"test-square","site_name":"Test square"},"geometry":{"type":"Polygon","coordinates":[[[0.0,0.0],[1.0,0.0],[1.0,1.0],[0.0,1.0],[0.0,0.0]]]}}]'

## Swell period from the baked analysis file is a 3D pulse. A file with a null
## swell stays silent. Ocean current is absent on the shipped bakes, so that
## layer is silent there and audible only when a finite velocity is supplied.
## MPA boundaries are audible for a GeoJSON ring (3D ping on a crossing, tone
## when the point is near the edge). The shipped catalogue is missing, so the
## running scene stays silent on that layer.
func _pico2_sonify() -> bool:
	var ok := true
	var analysis := WeatherStore.new()
	var reanalysis := WeatherStore.new()
	var a_ok := analysis.load_file("res://data/weather-analysis-2026-12-03.json")
	var r_ok := reanalysis.load_file("res://data/weather-reanalysis-2026-07-14.json")
	var per := analysis.at(0.0, 0.0, "swell_wave_period")
	var sh := analysis.at(0.0, 0.0, "swell_wave_height")
	var sd := analysis.at(0.0, 0.0, "swell_wave_direction")
	var era_per := reanalysis.at(0.0, 0.0, "swell_wave_period")
	var era_h := reanalysis.at(0.0, 0.0, "swell_wave_height")
	var cur := analysis.at(0.0, 0.0, "ocean_current_velocity")
	var cur_dir := analysis.at(0.0, 0.0, "ocean_current_direction")
	var gain := SoundScape.swell_gain(per, sh)
	var env_peak := SoundScape.swell_envelope(per * 0.25, per)
	var env_quiet := SoundScape.swell_envelope(per * 0.75, per)
	var env_next := SoundScape.swell_envelope(per * 1.25, per)
	var maths := a_ok and r_ok and is_finite(per) and per > 0.0 and is_finite(sh) and sh > 0.0 and is_finite(sd)
	maths = maths and gain > 0.0 and is_equal_approx(env_peak, 1.0) and env_quiet == 0.0 and is_equal_approx(env_next, 1.0)
	maths = maths and SoundScape.swell_gain(era_per, era_h) == 0.0 and is_nan(era_per)
	maths = maths and is_nan(cur) and is_nan(cur_dir) and SoundScape.current_gain(cur) == 0.0
	maths = maths and SoundScape.current_gain(1.5) > 0.0 and SoundScape.current_hz(1.5) > SoundScape.CURRENT_F_BASE_HZ
	var north := SoundScape.source_local_offset(0.0, 0.0, SoundScape.SOURCE_DISTANCE_M)
	var east := SoundScape.source_local_offset(90.0, 0.0, SoundScape.SOURCE_DISTANCE_M)
	var no_bearing := SoundScape.source_local_offset(NAN, 0.0, SoundScape.SOURCE_DISTANCE_M)
	maths = maths and is_equal_approx(north.z, -SoundScape.SOURCE_DISTANCE_M) and is_equal_approx(north.x, 0.0)
	maths = maths and is_equal_approx(east.x, SoundScape.SOURCE_DISTANCE_M) and is_equal_approx(east.z, 0.0)
	maths = maths and no_bearing == Vector3.ZERO
	print("pico2 swell maths: analysis period ", per, " s height ", sh, " m from ", sd, " deg, gain ", gain, ", reanalysis swell silent ", is_nan(era_per), ", shipped current n/a ", is_nan(cur), " ", "OK" if maths else "FAIL")
	ok = ok and maths

	var ss := SoundScape.new()
	ss.set_swell(per, sh, sd)
	var peak_buf := ss.render_swell(int(0.3 * SoundScape.MIX_RATE), per * 0.25)
	var peak := 0.0
	for i in range(peak_buf.size() - 200, peak_buf.size()):
		peak = maxf(peak, absf(peak_buf[i].x))
	var trough := ss.render_swell(int(0.05 * SoundScape.MIX_RATE), per * 0.75)
	var trough_zero := true
	for v in trough:
		if v != Vector2.ZERO:
			trough_zero = false
	var again := SoundScape.new()
	again.set_swell(per, sh, sd)
	var next_buf := again.render_swell(int(0.3 * SoundScape.MIX_RATE), per * 1.25)
	var next_peak := 0.0
	for i in range(next_buf.size() - 200, next_buf.size()):
		next_peak = maxf(next_peak, absf(next_buf[i].x))
	var era := SoundScape.new()
	era.set_swell(era_per, era_h, NAN)
	var era_buf := era.render_swell(int(0.2 * SoundScape.MIX_RATE), 1.0)
	var era_zero := true
	for v in era_buf:
		if v != Vector2.ZERO:
			era_zero = false
	var heard := peak > 0.05 and next_peak > 0.05 and trough_zero and era_zero
	print("pico2 swell audible: peak ", "%.3f" % peak, " one period later ", "%.3f" % next_peak, ", quiet half exact 0 ", trough_zero, ", reanalysis buffer exact 0 ", era_zero, " ", "OK" if heard else "FAIL")
	ok = ok and heard

	var cur_ss := SoundScape.new()
	cur_ss.set_current(1.5, 90.0)
	var cur_buf := cur_ss.render_current(int(0.3 * SoundScape.MIX_RATE))
	var cur_peak := 0.0
	for i in range(cur_buf.size() - 200, cur_buf.size()):
		cur_peak = maxf(cur_peak, absf(cur_buf[i].x))
	var cur_miss := SoundScape.new()
	cur_miss.set_current(cur, cur_dir)
	var miss_buf := cur_miss.render_current(int(0.1 * SoundScape.MIX_RATE))
	var miss_zero := true
	for v in miss_buf:
		if v != Vector2.ZERO:
			miss_zero = false
	var cur_ok := cur_peak > 0.05 and miss_zero and cur_ss._current_towards == 90.0 and is_nan(cur_miss._current_towards)
	print("pico2 current audible when velocity is finite (peak ", "%.3f" % cur_peak, "), shipped n/a buffer exact 0 ", miss_zero, " ", "OK" if cur_ok else "FAIL")
	ok = ok and cur_ok

	var square := '{"type":"FeatureCollection","features":[{"type":"Feature","properties":{"site_id":"test-square","site_name":""},"geometry":{"type":"Polygon","coordinates":[[[0.0,0.0],[1.0,0.0],[1.0,1.0],[0.0,1.0],[0.0,0.0]],[[0.4,0.4],[0.6,0.4],[0.6,0.6],[0.4,0.6],[0.4,0.4]]]}}]}'
	var areas := SoundScape.areas_from_text(square)
	var hole := not SoundScape.areas_contain(0.5, 0.5, areas)
	var inside := SoundScape.areas_contain(0.2, 0.2, areas)
	var outside := not SoundScape.areas_contain(2.0, 2.0, areas)
	var named := str(areas[0]["id"]) == "test-square" and str(areas[0]["name"]) == ""
	var near := SoundScape.nearest_boundary(0.5, -0.001, areas)
	var near_gain := SoundScape.mpa_gain(float(near["dist_m"]))
	var deep := SoundScape.mpa_gain(float(SoundScape.nearest_boundary(0.2, 0.2, areas)["dist_m"]))
	var geom_ok := areas.size() == 1 and hole and inside and outside and named and near_gain > 0.0 and deep == 0.0 and not bool(near["inside"])
	print("pico2 mpa geometry: inside the ring ", inside, ", hole is outside ", hole, ", near-edge gain ", "%.3f" % near_gain, " m ", near["dist_m"], ", deep interior tone 0 ", deep == 0.0, ", empty name kept ", named, " ", "OK" if geom_ok else "FAIL")
	ok = ok and geom_ok

	var edge := SoundScape.new()
	edge.set_areas(areas, PICO2_TEST_SOURCE)
	var first := edge.observe_position(-0.001, 0.5, 0.0)
	var tone := edge.render_mpa(int(0.3 * SoundScape.MIX_RATE))
	var tone_peak := 0.0
	for i in range(tone.size() - 200, tone.size()):
		tone_peak = maxf(tone_peak, absf(tone[i].x))
	var crossed := edge.observe_position(0.2, 0.2, 0.0)
	var ping := edge.render_mpa(int(0.2 * SoundScape.MIX_RATE))
	var ping_peak := 0.0
	for v in ping:
		ping_peak = maxf(ping_peak, absf(v.x))
	var placed := edge.mpa_player == null
	var boat := Node3D.new()
	for anchor_name in ["Bridgedeck", "Hull_Port", "Hull_Starboard"]:
		var marker := Marker3D.new()
		marker.name = anchor_name
		boat.add_child(marker)
	root.add_child(boat)
	var spatial := SoundScape.new()
	spatial.name = "SpatialScape"
	root.add_child(spatial)
	spatial.attach(boat)
	spatial.set_areas(areas, PICO2_TEST_SOURCE)
	spatial.set_swell(per, sh, 0.0)
	spatial.set_current(1.5, 90.0)
	spatial.observe_position(-0.001, 0.5, 0.0)
	spatial._place_player(spatial.swell_player, 0.0, 0.0)
	spatial._place_player(spatial.current_player, 90.0, 0.0)
	var players_3d := spatial.swell_player is AudioStreamPlayer3D and spatial.current_player is AudioStreamPlayer3D and spatial.mpa_player is AudioStreamPlayer3D
	var parents_ok := spatial.swell_player.get_parent().name == "Bridgedeck" and spatial.current_player.get_parent().name == "Bridgedeck" and spatial.mpa_player.get_parent().name == "Bridgedeck"
	var swell_at := is_equal_approx(spatial.swell_player.position.length(), SoundScape.SOURCE_DISTANCE_M)
	var current_at := is_equal_approx(spatial.current_player.position.x, SoundScape.SOURCE_DISTANCE_M)
	var mpa_off := spatial.mpa_player.position.length() > 1.0
	var spatial_ok := not first and tone_peak > 0.05 and crossed and ping_peak > 0.05 and placed and players_3d and parents_ok and swell_at and current_at and mpa_off and spatial.player_count() == 6
	print("pico2 mpa 3D: first sample is not a crossing ", not first, ", near tone ", "%.3f" % tone_peak, ", crossing ping ", "%.3f" % ping_peak, ", players on Bridgedeck ", parents_ok, ", swell offset ", spatial.swell_player.position, ", current offset ", spatial.current_player.position, ", boundary offset ", spatial.mpa_player.position, " ", "OK" if spatial_ok else "FAIL")
	ok = ok and spatial_ok
	spatial.queue_free()
	boat.queue_free()

	var mute_ss := SoundScape.new()
	mute_ss.set_swell(per, sh, sd)
	mute_ss.set_current(1.5, 90.0)
	mute_ss.set_areas(areas, PICO2_TEST_SOURCE)
	mute_ss.observe_position(-0.001, 0.5, 0.0)
	mute_ss.render_swell(int(0.2 * SoundScape.MIX_RATE), per * 0.25)
	mute_ss.render_current(int(0.2 * SoundScape.MIX_RATE))
	mute_ss.render_mpa(int(0.2 * SoundScape.MIX_RATE))
	mute_ss.start_boundary_ping()
	mute_ss.set_muted(true)
	var fade_n := int(0.2 * SoundScape.MIX_RATE)
	var muted_zero := true
	var muted_layers := {
		"swell": mute_ss.render_swell(int(0.3 * SoundScape.MIX_RATE), per * 0.25),
		"current": mute_ss.render_current(int(0.3 * SoundScape.MIX_RATE)),
		"mpa": mute_ss.render_mpa(int(0.3 * SoundScape.MIX_RATE)),
	}
	for k in muted_layers:
		var buf: PackedVector2Array = muted_layers[k]
		for i in range(fade_n, buf.size()):
			if buf[i] != Vector2.ZERO:
				muted_zero = false
	print("pico2 new layers mute to exact 0 after ", SoundScape.MUTE_FADE_S, " s ", muted_zero, " ", "OK" if muted_zero else "FAIL")
	ok = ok and muted_zero
	ss.free()
	again.free()
	era.free()
	cur_ss.free()
	cur_miss.free()
	edge.free()
	mute_ss.free()

	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	m.call("_process", 1.0 / 60.0)
	var sound: SoundScape = m.get("sound") as SoundScape
	var store: WeatherStore = m.get("store") as WeatherStore
	var opened := str(store.path)
	var scene_per := store.at(0.0, 0.0, "swell_wave_period")
	var scene_h := store.at(0.0, 0.0, "swell_wave_height")
	var scene_cur := store.at(0.0, 0.0, "ocean_current_velocity")
	var launch_ok := opened.ends_with("weather-analysis-2026-12-03.json")
	launch_ok = launch_ok and is_equal_approx(sound._swell_target, SoundScape.swell_gain(scene_per, scene_h)) and sound._swell_target > 0.0
	launch_ok = launch_ok and sound._current_target == 0.0 and is_nan(scene_cur) and sound.boundary_count() == 0
	launch_ok = launch_ok and sound.swell_player is AudioStreamPlayer3D and sound.swell_player.get_parent().name == "Bridgedeck"
	launch_ok = launch_ok and is_equal_approx(sound.swell_player.position.length(), SoundScape.SOURCE_DISTANCE_M)
	launch_ok = launch_ok and sound.current_player.position == Vector3.ZERO and sound.mpa_player.position == Vector3.ZERO
	var mpa_silent := true
	for v in sound.render_mpa(64):
		if v != Vector2.ZERO:
			mpa_silent = false
	launch_ok = launch_ok and mpa_silent and sound.player_count() <= SoundScape.MAX_PLAYERS
	print("pico2 launch file ", opened.get_file(), " swell target ", sound._swell_target, " (3D ", sound.swell_player.position, "), current target ", sound._current_target, ", mpa areas ", sound.boundary_count(), " ", "OK" if launch_ok else "FAIL")
	ok = ok and launch_ok
	m.queue_free()
	return ok

## Review fix on PR #31: the MPA layer fails closed. A catalogue without
## source_url, publisher, licence and retrieved_at (or with a non-https URL or
## no ISO date) loads nothing, stays silent and says why. set_areas without a
## cited source is empty too. A catalogue with all four keys loads.
func _pico2_mpa_provenance() -> bool:
	var ok := true
	var src_json := JSON.stringify(PICO2_TEST_SOURCE)
	var full := src_json.substr(0, src_json.length() - 1) + "," + PICO2_TEST_RING + "}"
	var bare := "{\"type\":\"FeatureCollection\"," + PICO2_TEST_RING + "}"
	var good_cat := SoundScape.catalogue_from_text(full)
	var bare_cat := SoundScape.catalogue_from_text(bare)
	var accepted := bool(good_cat["ok"]) and (good_cat["areas"] as Array).size() == 1 and str((good_cat["source"] as Dictionary).get("publisher", "")) == "Self-test fixture"
	var bare_refused := not bool(bare_cat["ok"]) and (bare_cat["areas"] as Array).is_empty() and str(bare_cat["reason"]) == "missing source_url, publisher, licence, retrieved_at"
	# One key missing or empty at a time: refused, and the reason names that key.
	var each_refused := true
	for k in SoundScape.MPA_REQUIRED_KEYS:
		for blank in [true, false]:
			var d: Dictionary = (JSON.parse_string(full) as Dictionary)
			if blank:
				d[k] = "  "
			else:
				d.erase(k)
			var c := SoundScape.catalogue_from_text(JSON.stringify(d))
			if bool(c["ok"]) or not (c["areas"] as Array).is_empty() or str(c["reason"]) != "missing " + k:
				each_refused = false
	var d_http: Dictionary = JSON.parse_string(full)
	d_http["source_url"] = "http://example.org/selftest-only"
	var d_date: Dictionary = JSON.parse_string(full)
	d_date["retrieved_at"] = "last week"
	var d_num: Dictionary = JSON.parse_string(full)
	d_num["licence"] = 4
	var http_refused := not bool(SoundScape.catalogue_from_text(JSON.stringify(d_http))["ok"])
	var date_refused := not bool(SoundScape.catalogue_from_text(JSON.stringify(d_date))["ok"])
	var num_refused := not bool(SoundScape.catalogue_from_text(JSON.stringify(d_num))["ok"])
	var junk_refused := not bool(SoundScape.catalogue_from_text("[1, 2]")["ok"]) and not bool(SoundScape.catalogue_from_text("")["ok"])
	# Malformed values that pass a prefix check: refused, no areas, reason names the field.
	var bad_values := [
		["source_url", "https://"],
		["source_url", "https:///x"],
		["source_url", "https://?q=1"],
		["source_url", "https://#top"],
		["source_url", "https://user@/x"],
		["source_url", "https://example"],
		["source_url", "https://example.org:abc/x"],
		["retrieved_at", "2026-02-31"],
		["retrieved_at", "2026-02-31junk"],
		["retrieved_at", "2026-02-28junk"],
		["retrieved_at", "2026/02/28"],
		["retrieved_at", "2026-13-01"],
		["retrieved_at", "2026-00-10"],
		["retrieved_at", "2025-02-29"],
		["retrieved_at", "2026-02-28T25:00:00Z"],
		["retrieved_at", "2026-02-28T10:00:00+02:00"],
	]
	var malformed_refused := true
	var malformed_failures: PackedStringArray = []
	for pair in bad_values:
		var dm: Dictionary = JSON.parse_string(full)
		dm[pair[0]] = pair[1]
		var cm := SoundScape.catalogue_from_text(JSON.stringify(dm))
		if bool(cm["ok"]) or not (cm["areas"] as Array).is_empty() or not str(cm["reason"]).begins_with(str(pair[0])):
			malformed_refused = false
			malformed_failures.append("%s=%s" % [pair[0], pair[1]])
	# Real values still load.
	var good_values := [
		["source_url", "https://data.example.org:8443/mpa?v=1#x"],
		["retrieved_at", "2028-02-29"],
		["retrieved_at", "2026-12-07T04:44:39Z"],
		["retrieved_at", "2026-12-07T04:44:39.5+00:00"],
	]
	var real_accepted := true
	for pair in good_values:
		var dg: Dictionary = JSON.parse_string(full)
		dg[pair[0]] = pair[1]
		var cg := SoundScape.catalogue_from_text(JSON.stringify(dg))
		if not bool(cg["ok"]) or (cg["areas"] as Array).size() != 1:
			real_accepted = false
			malformed_failures.append("rejected %s=%s" % [pair[0], pair[1]])
	var parse_ok := accepted and bare_refused and each_refused and http_refused and date_refused and num_refused and junk_refused and malformed_refused and real_accepted
	print("pico2 mpa provenance: full catalogue loads ", accepted, ", no source refused ", bare_refused, ", each key missing or blank refused ", each_refused, ", http URL refused ", http_refused, ", no ISO date refused ", date_refused, ", non-string licence refused ", num_refused, ", not an object refused ", junk_refused, ", empty host or impossible date refused ", malformed_refused, ", real host and dates load ", real_accepted, " ", malformed_failures, " ", "OK" if parse_ok else "FAIL")
	ok = ok and parse_ok

	# Runtime: the same ring, near its edge. Without a source: no tone, no ping.
	var areas := SoundScape.areas_from_text(bare)
	var no_src := SoundScape.new()
	no_src.set_areas(areas)
	no_src.observe_position(-0.001, 0.5, 0.0)
	var crossed := no_src.observe_position(0.2, 0.2, 0.0)
	var silent := true
	for v in no_src.render_mpa(int(0.3 * SoundScape.MIX_RATE)):
		if v != Vector2.ZERO:
			silent = false
	var set_ok := no_src.boundary_count() == 0 and not crossed and silent and no_src.boundary_source().is_empty()
	no_src.free()

	# load_boundaries on a file without a source: refused, 0 areas, message names the file.
	var bad_path := "user://mpa-boundaries-no-source.json"
	var good_path := "user://mpa-boundaries-with-source.json"
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string(bare)
	f.close()
	f = FileAccess.open(good_path, FileAccess.WRITE)
	f.store_string(full)
	f.close()
	var loader := SoundScape.new()
	var n_bad := loader.load_boundaries(bad_path)
	var msg := loader.mpa_refusal
	loader.observe_position(-0.001, 0.5, 0.0)
	var bad_silent := true
	for v in loader.render_mpa(int(0.3 * SoundScape.MIX_RATE)):
		if v != Vector2.ZERO:
			bad_silent = false
	var refused_ok := n_bad == 0 and loader.boundary_count() == 0 and bad_silent and msg.begins_with("bmsail: MPA boundaries refused (mpa-boundaries-no-source.json: missing source_url, publisher, licence, retrieved_at)") and msg.contains("(n/a)")
	var n_good := loader.load_boundaries(good_path)
	var good_ok := n_good == 1 and loader.mpa_refusal == "" and str(loader.boundary_source().get("licence", "")) == "test only"
	var n_missing := loader.load_boundaries("user://mpa-boundaries-absent.json")
	var missing_ok := n_missing == 0 and loader.mpa_refusal == ""
	loader.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(good_path))
	var run_ok := set_ok and refused_ok and good_ok and missing_ok
	print("pico2 mpa fail closed: set_areas without a source plays nothing ", set_ok, ", file without a source refused and silent ", refused_ok, " [", msg, "], file with a source loads ", good_ok, ", absent file silent with no refusal ", missing_ok, " ", "OK" if run_ok else "FAIL")
	ok = ok and run_ok
	return ok

## Review fix on PR #31: every new sound has an on-screen equivalent and a
## legend. The cue lines name the swell period, the current and the protected
## area (name, "approximate boundary, not an official limit", publisher and
## date); they stay on screen when the sound is muted; they fit the frame; the
## legend is reachable from Menu → Settings and fits the panel.
func _pico2_cues() -> bool:
	var ok := true
	var re := RegEx.new()
	re.compile("%[-+0-9.]*[sdf]")
	var miss := 0
	var bad_ph: PackedStringArray = []
	for k in UiStrings.PICO2_CUE_KEYS:
		var en := UiStrings.s(k, "en")
		var fr := UiStrings.s(k, "fr")
		if en.strip_edges() == "" or fr.strip_edges() == "":
			miss += 1
		var pe: PackedStringArray = []
		var pf: PackedStringArray = []
		for mm in re.search_all(en):
			pe.append(mm.get_string())
		for mm in re.search_all(fr):
			pf.append(mm.get_string())
		if pe != pf:
			bad_ph.append(k)
	var str_ok := miss == 0 and bad_ph.is_empty()
	print("pico2 cue strings EN/FR present ", miss == 0, ", same placeholders ", bad_ph.is_empty(), " ", bad_ph, " ", "OK" if str_ok else "FAIL")
	ok = ok and str_ok

	# Pure lines: nothing active -> nothing written. Swell only -> one line with the baked values.
	var none := SoundScape.cue_lines("en", {})
	var swell_en := SoundScape.cue_lines("en", {"swell_on": true, "swell_period_s": 11.8, "swell_height_m": 0.82, "swell_from_deg": 255.0})
	var swell_fr := SoundScape.cue_lines("fr", {"swell_on": true, "swell_period_s": 11.8, "swell_height_m": 0.82, "swell_from_deg": 255.0})
	var cur_en := SoundScape.cue_lines("en", {"current_on": true, "current_kn": 1.5, "current_towards_deg": 90.0})
	var long_name := "Parc naturel marin de l'estuaire de la Gironde et de la mer des Pertuis"
	var long_pub := "Office francais de la biodiversite, Direction des aires marines"
	var mpa_d := {"mpa_on": true, "mpa_inside": false, "mpa_name": long_name, "mpa_publisher": long_pub, "mpa_retrieved_at": "2026-12-17T10:00:00Z"}
	var mpa_en := SoundScape.cue_lines("en", mpa_d)
	var mpa_fr := SoundScape.cue_lines("fr", mpa_d)
	var unnamed := SoundScape.cue_lines("en", {"mpa_on": true, "mpa_name": "", "mpa_publisher": "Self-test fixture", "mpa_retrieved_at": "2026-12-17"})
	var pure_ok := none.is_empty() and swell_en.size() == 1 and swell_en[0] == "Swell pulse: every 11.8 s, 0.82 m, from 255°"
	pure_ok = pure_ok and swell_fr[0] == "Houle (pulsation) : toutes les 11.8 s, 0.82 m, de 255°"
	pure_ok = pure_ok and cur_en.size() == 1 and cur_en[0] == "Current tone: 1.5 kn towards 90°"
	pure_ok = pure_ok and mpa_en.size() == 3 and mpa_en[0].begins_with("Protected area near: Parc naturel marin") and mpa_en[0].ends_with("…")
	pure_ok = pure_ok and mpa_en[1] == "Approximate boundary, not an official limit" and mpa_en[2].begins_with("Source: Office francais") and mpa_en[2].ends_with(", 2026-12-17")
	pure_ok = pure_ok and mpa_fr[1] == "Limite approximative, pas une limite officielle" and unnamed[0] == "Protected area near: n/a"
	print("pico2 cue lines: none when silent ", none.is_empty(), ", swell [", swell_en[0], "], current [", cur_en[0], "], boundary [", " | ".join(mpa_en), "], unnamed area n/a ", unnamed[0] == "Protected area near: n/a", " ", "OK" if pure_ok else "FAIL")
	ok = ok and pure_ok

	# Width: the longest cue lines stay inside the 1920 px frame (same rule as _pico26_strings_and_strip).
	var px_per_m := VIEW_H_PX / (2.0 * 1.5 * tan(deg_to_rad(VIEW_FOV_DEG / 2.0)))
	var s_px := HudPanel.STRIP_PIXEL_SIZE * px_per_m
	var font := ThemeDB.fallback_font
	var widest := 0.0
	var widest_line := ""
	for l in ["en", "fr"]:
		var lines := SoundScape.cue_lines(l, {"swell_on": true, "swell_period_s": 18.8, "swell_height_m": 10.88, "swell_from_deg": 358.0, "current_on": true, "current_kn": 18.8, "current_towards_deg": 358.0, "mpa_on": true, "mpa_inside": true, "mpa_name": long_name, "mpa_publisher": long_pub, "mpa_retrieved_at": "2026-12-17"})
		for line in lines:
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HudPanel.STRIP_FONT_SIZE).x * s_px
			if w > widest:
				widest = w
				widest_line = line
	var margin := (VIEW_W_PX - widest) / 2.0
	var width_ok := margin >= STRIP_MIN_MARGIN_PX
	print("pico2 cue width: widest ", "%.0f" % widest, " px of 1920, margin ", "%.1f" % margin, " px (min ", STRIP_MIN_MARGIN_PX, ") [", widest_line, "] ", "OK" if width_ok else "FAIL")
	ok = ok and width_ok

	# Runtime: a boundary near the boat writes the area name, muted or not.
	var src_json := JSON.stringify(PICO2_TEST_SOURCE)
	var full := src_json.substr(0, src_json.length() - 1) + "," + PICO2_TEST_RING + "}"
	var cat := SoundScape.catalogue_from_text(full)
	var ss := SoundScape.new()
	ss.set_areas(cat["areas"], cat["source"])
	var far := ss.cue_lines_now("en")
	ss.observe_position(-0.001, 0.5, 0.0)
	var near := ss.cue_lines_now("en")
	ss.set_muted(true)
	var near_muted := ss.cue_lines_now("fr")
	ss.observe_position(0.2, 0.2, 0.0)
	var crossing := ss.cue_lines_now("en")
	ss.free()
	var rt_ok := far.is_empty() and near.size() == 3 and near[0] == "Protected area near: Test square" and near[2] == "Source: Self-test fixture, 2026-12-17"
	rt_ok = rt_ok and near_muted.size() == 3 and near_muted[0] == "Aire protégée proche : Test square"
	rt_ok = rt_ok and crossing.size() == 3 and crossing[0] == "In protected area: Test square"
	print("pico2 cue runtime: nothing before a position ", far.is_empty(), ", near edge [", " | ".join(near), "], still written when muted ", near_muted.size() == 3, ", crossing ping writes [", crossing[0] if crossing.size() > 0 else "", "] ", "OK" if rt_ok else "FAIL")
	ok = ok and rt_ok

	# Scene: the launch file has a swell, so the HUD writes the swell cue; it stays when muted.
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	root.add_child(m)
	m.call("_process", 1.0 / 60.0)
	var panel: HudPanel = m.get("hud_panel") as HudPanel
	var lang := str(m.get("lang"))
	var aux_on := panel.aux.text
	m.call("_toggle_mute")
	m.call("_process", 1.0 / 60.0)
	var aux_muted := panel.aux.text
	m.call("_toggle_mute")
	# A boundary near the boat (self-test catalogue, edge about 40 m east): the area
	# name is written, and the hint and heel lines give way so the block does not grow
	# by more than one line over the plain HUD.
	var leg: Dictionary = m.get("leg")
	var here := SkySun.track_lat_lon(leg.get("points", []), float(m.get("progress_nm")))
	var ring := [[here.y + 0.0005, here.x - 0.05], [here.y + 0.1, here.x - 0.05], [here.y + 0.1, here.x + 0.05], [here.y + 0.0005, here.x + 0.05], [here.y + 0.0005, here.x - 0.05]]
	var near_areas := SoundScape.areas_from_doc({"features": [{"type": "Feature", "properties": {"site_name": "Test square"}, "geometry": {"type": "Polygon", "coordinates": [ring]}}]})
	var snd: SoundScape = m.get("sound") as SoundScape
	snd.set_areas(near_areas, PICO2_TEST_SOURCE)
	m.call("_process", 1.0 / 60.0)
	var aux_mpa := panel.aux.text
	snd.set_areas([])
	m.call("_process", 1.0 / 60.0)
	var mpa_scene := aux_mpa.contains(": Test square") and aux_mpa.contains(UiStrings.s("cue_mpa_note", lang)) and not aux_mpa.contains(UiStrings.s("hud_hint_menu", lang))
	mpa_scene = mpa_scene and aux_mpa.split("\n").size() <= aux_on.split("\n").size() + 1
	print("pico2 cue scene boundary: area name and note written ", mpa_scene, ", aux lines ", aux_mpa.split("\n").size(), " vs plain ", aux_on.split("\n").size(), " ", "OK" if mpa_scene else "FAIL")
	ok = ok and mpa_scene
	var swell_key := UiStrings.s("cue_swell", lang).split(":")[0].split(" (")[0]
	var scene_ok := aux_on.contains(swell_key) and aux_muted.contains(swell_key) and aux_muted.contains(UiStrings.s("sound_off", lang))
	# Legend: Settings has the row; the legend level lists every legend line, then Back.
	var menu: XrMenu = m.get("menu") as XrMenu
	m.call("_open_menu")
	menu.set_level(XrMenu.LEVEL_SETTINGS, m.call("_menu_ctx"))
	var legend_i := -1
	for i in menu.rows.size():
		if str(menu.rows[i]["id"]) == XrMenu.R_LEGEND:
			legend_i = i
	menu.highlight = legend_i
	m.call("_menu_activate")
	var at_legend := menu.level == XrMenu.LEVEL_LEGEND and menu.rows.size() == UiStrings.LEGEND_KEYS.size() + 1
	var on_back := at_legend and str(menu.rows[menu.highlight]["id"]) == XrMenu.R_BACK
	m.call("_menu_activate")
	var back_to_settings := menu.level == XrMenu.LEVEL_SETTINGS
	m.call("_close_menu")
	m.queue_free()
	var legend_ok := legend_i >= 0 and at_legend and on_back and back_to_settings
	print("pico2 cue scene: HUD writes the swell cue ", aux_on.contains(swell_key), ", still when muted ", aux_muted.contains(swell_key), "; Settings -> Sound legend opens ", at_legend, ", Back highlighted ", on_back, ", Back returns to Settings ", back_to_settings, " ", "OK" if scene_ok and legend_ok else "FAIL")
	ok = ok and scene_ok and legend_ok
	return ok

## Review fix on PR #31: a silent new layer writes exact zeros through the
## fast path, the mute master still fades, and a layer that gets a target
## afterwards slews in as before (no click: the first sample is under 0.001).
func _pico2_silent_fast_path() -> bool:
	var ss := SoundScape.new()
	var n := int(0.2 * SoundScape.MIX_RATE)
	var zero := true
	for buf in [ss.render_swell(n, 0.0), ss.render_current(n), ss.render_mpa(n)]:
		if (buf as PackedVector2Array).size() != n:
			zero = false
		for v in buf:
			if v != Vector2.ZERO:
				zero = false
	ss.set_muted(true)
	ss.render_swell(n, 0.0)
	ss.render_current(n)
	ss.render_mpa(n)
	var faded := ss._master[SoundScape.Layer.SWELL] == 0.0 and ss._master[SoundScape.Layer.CURRENT] == 0.0 and ss._master[SoundScape.Layer.MPA] == 0.0
	ss.set_muted(false)
	ss.set_current(1.5, 90.0)
	var cur := ss.render_current(int(0.3 * SoundScape.MIX_RATE))
	var first_zero := absf(cur[0].x) < 0.001
	var peak := 0.0
	for i in range(cur.size() - 200, cur.size()):
		peak = maxf(peak, absf(cur[i].x))
	ss.free()
	var good := zero and faded and first_zero and peak > 0.05
	print("pico2 silent fast path: zero buffers of the right size ", zero, ", mute master still fades to 0 ", faded, ", current slews in after (first sample under 0.001 ", first_zero, ", peak ", "%.3f" % peak, ") ", "OK" if good else "FAIL")
	return good
