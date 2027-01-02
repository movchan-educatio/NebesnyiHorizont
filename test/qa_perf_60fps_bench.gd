extends Node

## Comprehensive reproducible 60 FPS performance benchmark & A/B diagnostic suite.
## Supports both Windows Forward+ (source or release PCK) and Mobile renderer.
## Records all required metrics: Avg FPS, 1% low, 0.1% low, p50/p95/p99,
## GPU ms, CPU render ms, Physics ms, Script/Process ms, Draw calls, Primitives,
## Active nodes, Static RAM, VRAM, Pipelines, frames >20/33.3/50 ms, real scale_3d,
## cold/repeat load time, and orphan nodes.

const DESKTOP_MENU := "res://tools/pc/desktop.tscn"
const MOBILE_MENU := "res://GUI/mobile/MobileMenu.tscn"
const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"

## Reproducible multi-waypoint FPV flight routes per map (low-level, fast turn, high-altitude).
const FLIGHT_ROUTES := {
	"lis_forest_freestyle": [
		Vector3(-176.0, 18.0, 205.0),
		Vector3(-140.0, 24.0, 115.0),
		Vector3(-42.0, 22.0, -35.0),
		Vector3(65.0, 48.0, -85.0),
		Vector3(165.0, 34.0, -110.0),
		Vector3(35.0, 20.0, 65.0),
	],
	"ruins": [
		Vector3(50.0, 12.0, 144.0),
		Vector3(-60.0, 18.0, 95.0),
		Vector3(-125.0, 24.0, -20.0),
		Vector3(30.0, 36.0, -110.0),
		Vector3(155.0, 20.0, 25.0),
		Vector3(55.0, 16.0, 120.0),
	],
	"airport": [
		Vector3(0.0, 14.0, -175.0),
		Vector3(-145.0, 22.0, -110.0),
		Vector3(25.0, 28.0, 65.0),
		Vector3(245.0, 35.0, -35.0),
		Vector3(310.0, 18.0, -185.0),
		Vector3(45.0, 24.0, -380.0),
	],
	"oilrig": [
		Vector3(0.0, 56.0, 0.0),
		Vector3(95.0, 44.0, -85.0),
		Vector3(175.0, 36.0, 120.0),
		Vector3(-65.0, 68.0, 165.0),
		Vector3(-155.0, 42.0, -110.0),
		Vector3(20.0, 52.0, -30.0),
	],
}

## Fixed deterministic comparison camera views (pos, target, fov=60).
const SHOT_VIEWS := {
	"lis_forest_freestyle": [Vector3(-135.0, 68.0, 172.0), Vector3(38.0, 14.0, -52.0)],
	"ruins": [Vector3(115.0, 60.0, 135.0), Vector3(0.0, 5.0, 0.0)],
	"airport": [Vector3(-100.0, 65.0, 140.0), Vector3(0.0, 5.0, 0.0)],
	"oilrig": [Vector3(-60.0, 178.0, 392.0), Vector3(-157.0, 84.0, 157.0)],
}

var _out_dir := ""
var _shots_dir := ""
var _mode := "all"
var _uncapped := false
var _reps := 3
var _flight_frames := 180
var _capture_shots := false
var _use_pc_entry := true
var _map_ids: Array[String] = ["lis_forest_freestyle", "ruins", "airport", "oilrig"]
var _vp_rid: RID = RID()
var _headless := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	_out_dir = OS.get_environment("BENCH_OUT_DIR").strip_edges()
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("res://qa_shots/perf_60fps/run")
	_shots_dir = _out_dir.path_join("shots")
	_mode = OS.get_environment("BENCH_MODE").strip_edges().to_lower()
	if _mode.is_empty():
		_mode = "all"
	_uncapped = OS.get_environment("BENCH_UNCAPPED").strip_edges() == "1"
	var reps_env := OS.get_environment("BENCH_REPS").strip_edges()
	if reps_env.is_valid_int():
		_reps = clampi(int(reps_env), 1, 10)
	var frames_env := OS.get_environment("BENCH_FRAMES").strip_edges()
	if frames_env.is_valid_int():
		_flight_frames = clampi(int(frames_env), 30, 1200)
	_capture_shots = OS.get_environment("BENCH_CAPTURE_SHOTS").strip_edges() == "1"
	_use_pc_entry = OS.get_environment("BENCH_USE_PC_ENTRY").strip_edges() != "0" \
			and not OS.has_environment("MOBILE_UI")
	var maps_env := OS.get_environment("BENCH_MAPS").strip_edges()
	if not maps_env.is_empty():
		_map_ids.clear()
		for part in maps_env.split(","):
			var p := part.strip_edges()
			if not p.is_empty():
				_map_ids.append(p)
	if not _headless:
		var vp := get_viewport()
		if vp != null:
			_vp_rid = vp.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	if get_parent() != tree.root:
		reparent(tree.root, true)
	if tree.current_scene == self:
		var anchor := Node.new()
		anchor.name = "_BenchAnchor"
		tree.root.add_child(anchor)
		tree.current_scene = anchor
	await tree.process_frame
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if _capture_shots:
		DirAccess.make_dir_recursive_absolute(_shots_dir)
	print("PROCESS ", OS.get_process_id())
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_UNLOCK_ALL", "1")
	var win := get_window()
	if win != null and not _headless:
		win.mode = Window.MODE_WINDOWED
		var res_env := OS.get_environment("BENCH_RES").strip_edges()
		if res_env.contains("x"):
			var parts := res_env.split("x")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				win.size = Vector2i(int(parts[0]), int(parts[1]))
		else:
			win.size = Vector2i(1280, 720)
	_apply_pacing()

	var report := {
		"meta": _collect_meta(),
		"errors": [],
	}
	match _mode:
		"menus":
			report["menus"] = await _run_menus_bench()
		"maps":
			report["maps"] = await _run_maps_bench()
		"lis_ab":
			report["lis_ab"] = await _run_lis_ab_bench()
		"soak":
			report["soak"] = await _run_memory_soak()
		"physics_hz":
			report["physics_hz"] = await _run_physics_hz_compare()
		"geometry":
			report["geometry"] = await _run_geometry_audit()
		_:
			report["menus"] = await _run_menus_bench()
			report["maps"] = await _run_maps_bench()

	var out_file := _out_dir.path_join("report_%s.json" % _mode)
	var f := FileAccess.open(out_file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("[BENCH60] COMPLETE mode=%s out=%s" % [_mode, out_file])
	tree.quit(0)


func _apply_pacing() -> void:
	if _headless:
		return
	if _uncapped:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		var refresh := DisplayServer.screen_get_refresh_rate()
		if refresh < 30.0:
			refresh = 60.0
		Engine.max_fps = 0 if absf(refresh - 60.0) <= 2.5 else 60


func _collect_meta() -> Dictionary:
	var vp := get_viewport()
	var win := get_window()
	var sz := Vector2i(vp.get_visible_rect().size) if vp != null else Vector2i.ZERO
	var wsz := win.size if win != null else sz
	return {
		"timestamp": Time.get_datetime_string_from_system(),
		"renderer": "headless" if _headless else RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"window_size": "%dx%d" % [wsz.x, wsz.y],
		"resolution": "%dx%d" % [wsz.x, wsz.y],
		"viewport_size": "%dx%d" % [sz.x, sz.y],
		"quality_level": QualityManager.get_active_level(),
		"quality_env": OS.get_environment("DRONE_QUALITY"),
		"eco_mode": Graphics.is_eco_mode(),
		"mobile_ui": OS.has_environment("MOBILE_UI"),
		"uncapped": _uncapped,
		"reps": _reps,
		"flight_frames": _flight_frames,
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"physics_hz_default": ProjectSettings.get_setting("physics/common/physics_ticks_per_second"),
		"force_scale": OS.get_environment("QA_FORCE_SCALE"),
		"pc_entry": _use_pc_entry,
	}


func _pipelines_total() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


func _wait_frames(n: int) -> void:
	for _i in range(maxi(n, 1)):
		await get_tree().process_frame


func _save_shot(name_id: String) -> void:
	if not _capture_shots or _headless:
		return
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if vp == null:
		return
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(_shots_dir.path_join(name_id + ".png"))


func _collect_active_viewport_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if _headless:
		return rids
	if _vp_rid.is_valid():
		rids.append(_vp_rid)
	var scene := get_tree().current_scene
	if scene != null and is_instance_valid(scene):
		for n in scene.find_children("*", "SubViewport", true, false):
			var svp := n as SubViewport
			if svp == null or svp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
				continue
			var par := svp.get_parent()
			if par is CanvasItem and not (par as CanvasItem).is_visible_in_tree():
				continue
			var rid := svp.get_viewport_rid()
			if rid.is_valid() and not rids.has(rid):
				RenderingServer.viewport_set_measure_render_time(rid, true)
				rids.append(rid)
	return rids


func _measure_window(tag: String, frames: int, step_cb: Callable = Callable(), warmup: int = 24) -> Dictionary:
	_apply_pacing()
	if not _headless and _vp_rid.is_valid():
		RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	var active_rids := _collect_active_viewport_rids()
	for w in range(warmup):
		if step_cb.is_valid():
			step_cb.call(w, true)
		await get_tree().process_frame
	active_rids = _collect_active_viewport_rids()

	var wall := PackedFloat64Array()
	var cpu_r := PackedFloat64Array()
	var gpu_r := PackedFloat64Array()
	var proc_ms := PackedFloat64Array()
	var phys_ms := PackedFloat64Array()
	var draws := PackedFloat64Array()
	var prims := PackedFloat64Array()
	var pipes_start := _pipelines_total()
	var last_us := Time.get_ticks_usec()

	for i in range(frames):
		if step_cb.is_valid():
			step_cb.call(i, false)
		await get_tree().process_frame
		var now_us := Time.get_ticks_usec()
		wall.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		if not _headless and not active_rids.is_empty():
			var c_sum := 0.0
			var g_sum := 0.0
			for rid in active_rids:
				c_sum += RenderingServer.viewport_get_measured_render_time_cpu(rid)
				g_sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			cpu_r.append(c_sum)
			gpu_r.append(g_sum)
		proc_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		phys_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))

	var res := _summarize_samples(wall, cpu_r, gpu_r, proc_ms, phys_ms, draws, prims, pipes_start)
	res["tag"] = tag
	print("SAMPLE ", JSON.stringify({
		"tag": tag,
		"fps": snappedf(float(res["avg_fps"]), 0.01),
		"low1": snappedf(float(res["low_1pct_fps"]), 0.01),
		"p95": snappedf(float(res["p95_ms"]), 0.01),
		"p99": snappedf(float(res["p99_ms"]), 0.01),
		"gpu_ms": snappedf(float(res["gpu_avg_ms"]), 0.01),
		"cpu_ms": snappedf(float(res["cpu_render_avg_ms"]), 0.01),
		"draws": int(round(float(res["draw_calls_avg"]))),
		"prims": int(round(float(res["primitives_avg"]))),
		"scale": snappedf(float(res["scale_3d"]), 0.01),
		"ram_mb": snappedf(float(res["static_ram_mb"]), 0.1),
		"vram_mb": snappedf(float(res["vram_mb"]), 0.1),
	}))
	return res


func _summarize_samples(wall: PackedFloat64Array, cpu_r: PackedFloat64Array,
		gpu_r: PackedFloat64Array, proc_ms: PackedFloat64Array, phys_ms: PackedFloat64Array,
		draws: PackedFloat64Array, prims: PackedFloat64Array, pipes_start: int) -> Dictionary:
	var n := wall.size()
	var sum_w := 0.0
	var over_20 := 0
	var over_33 := 0
	var over_50 := 0
	for v in wall:
		sum_w += v
		if v > 20.0:
			over_20 += 1
		if v > 33.333:
			over_33 += 1
		if v > 50.0:
			over_50 += 1
	var avg_w := sum_w / maxf(float(n), 1.0)
	var sorted := wall.duplicate()
	sorted.sort()
	var p50 := sorted[clampi(int(ceil(0.50 * n)) - 1, 0, n - 1)]
	var p95 := sorted[clampi(int(ceil(0.95 * n)) - 1, 0, n - 1)]
	var p99 := sorted[clampi(int(ceil(0.99 * n)) - 1, 0, n - 1)]
	var max_w := sorted[n - 1]

	# 1% low = 1000 / average of slowest 1% frames; 0.1% low = slowest 0.1% frames.
	var low1_cnt := maxi(1, int(ceil(float(n) * 0.01)))
	var low1_sum := 0.0
	for i in range(n - low1_cnt, n):
		low1_sum += sorted[i]
	var low1_fps := 1000.0 / maxf(low1_sum / float(low1_cnt), 0.001)

	var low01_cnt := maxi(1, int(ceil(float(n) * 0.001)))
	var low01_sum := 0.0
	for i in range(n - low01_cnt, n):
		low01_sum += sorted[i]
	var low01_fps := 1000.0 / maxf(low01_sum / float(low01_cnt), 0.001)

	var vp := get_viewport()
	return {
		"frames": n,
		"avg_fps": 1000.0 / maxf(avg_w, 0.001),
		"low_1pct_fps": low1_fps,
		"low_01pct_fps": low01_fps,
		"avg_ms": avg_w,
		"p50_ms": p50,
		"p95_ms": p95,
		"p99_ms": p99,
		"max_ms": max_w,
		"over_20ms": over_20,
		"over_33_3ms": over_33,
		"over_50ms": over_50,
		"cpu_render_avg_ms": _arr_avg(cpu_r),
		"cpu_render_p95_ms": _arr_pct(cpu_r, 0.95),
		"gpu_avg_ms": _arr_avg(gpu_r),
		"gpu_p95_ms": _arr_pct(gpu_r, 0.95),
		"script_avg_ms": _arr_avg(proc_ms),
		"physics_avg_ms": _arr_avg(phys_ms),
		"physics_p95_ms": _arr_pct(phys_ms, 0.95),
		"draw_calls_avg": _arr_avg(draws),
		"draw_calls_max": _arr_max(draws),
		"primitives_avg": _arr_avg(prims),
		"primitives_max": _arr_max(prims),
		"active_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"static_ram_mb": OS.get_static_memory_usage() / 1048576.0,
		"vram_mb": float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0,
		"tex_vram_mb": float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0,
		"buf_vram_mb": float(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / 1048576.0,
		"pipelines_delta": _pipelines_total() - pipes_start,
		"scale_3d": vp.scaling_3d_scale if vp != null else 1.0,
		"scaling_mode": int(vp.scaling_3d_mode) if vp != null else 0,
		"physics_hz": Engine.physics_ticks_per_second,
	}


func _arr_avg(a: PackedFloat64Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / float(a.size())


func _arr_max(a: PackedFloat64Array) -> float:
	var m := 0.0
	for v in a:
		if v > m:
			m = v
	return m


func _arr_pct(a: PackedFloat64Array, q: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(ceil(q * s.size())) - 1, 0, s.size() - 1)]


# ----------------------------------------------------------------- MENU / HANGAR / WORKSHOP
func _boot_menu() -> Dictionary:
	var scene_path := DESKTOP_MENU if _use_pc_entry else MOBILE_MENU
	var t0 := Time.get_ticks_usec()
	var ok := SceneLoader.start_menu_load(scene_path)
	if ok:
		await SceneLoader.load_finished
	var total_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	await _wait_frames(8)
	return {"menu": get_tree().current_scene, "load_ms": total_ms}


func _run_menus_bench() -> Dictionary:
	var out := {}
	var boot := await _boot_menu()
	var menu: Node = boot["menu"]
	out["menu_cold_load_ms"] = boot["load_ms"]
	await _wait_frames(15)
	_apply_pacing()

	var main_runs: Array = []
	for r in range(_reps):
		main_runs.append(await _measure_window("main_menu_r%d" % r, 120, Callable(), 20))
	out["main_menu"] = main_runs
	await _save_shot("menu_main")

	var t_hang := Time.get_ticks_usec()
	menu.call("open_tab", "drone")
	await _wait_frames(6)
	out["hangar_open_ms"] = float(Time.get_ticks_usec() - t_hang) / 1000.0
	var hangar_runs: Array = []
	for r in range(_reps):
		hangar_runs.append(await _measure_window("hangar_r%d" % r, 120, Callable(), 20))
	out["hangar"] = hangar_runs
	await _save_shot("menu_hangar")

	# Open Workshop
	var t_ws := Time.get_ticks_usec()
	menu.call("_open_drone_workshop", 11)
	await SceneLoader.load_finished
	await _wait_frames(6)
	out["workshop_open_ms"] = float(Time.get_ticks_usec() - t_ws) / 1000.0
	var studio := get_tree().current_scene
	if studio != null:
		var preview: Node = studio.get("_preview")
		var svp: SubViewport = preview.get("_sub_viewport") if preview != null else null
		if svp != null:
			out["workshop_viewport"] = {
				"size": [svp.size.x, svp.size.y],
				"scale_3d": svp.scaling_3d_scale,
				"msaa_3d": int(svp.msaa_3d),
			}
		var fac_runs: Array = []
		for r in range(_reps):
			fac_runs.append(await _measure_window("workshop_factory_r%d" % r, 120, Callable(), 20))
		out["workshop_factory"] = fac_runs
		await _save_shot("workshop_factory")

		var t_vs := Time.get_ticks_usec()
		studio.call("_on_category_selected", "presets")
		studio.call("_on_design_preset_selected", "violet_storm")
		studio.call("set_drawers_open", true, true)
		await _wait_frames(4)
		out["violet_storm_open_ms"] = float(Time.get_ticks_usec() - t_vs) / 1000.0
		var vs_runs: Array = []
		for r in range(_reps):
			vs_runs.append(await _measure_window("workshop_violet_storm_r%d" % r, 120, Callable(), 20))
		out["workshop_violet_storm"] = vs_runs
		await _save_shot("workshop_violet_storm")

		studio.call("set_exploded_view", true, true)
		await _wait_frames(10)
		var asm_runs: Array = []
		for r in range(_reps):
			asm_runs.append(await _measure_window("workshop_assembly_r%d" % r, 120, Callable(), 20))
		out["workshop_assembly"] = asm_runs
		await _save_shot("workshop_assembly")

		studio.call("_on_back_pressed")
		await _wait_frames(4)
		if SceneLoader.is_loading():
			await SceneLoader.load_finished
		await _wait_frames(6)
	return out


# ----------------------------------------------------------------- ACTIVE FLIGHT MAPS BENCH
func _load_map_clean(map_id: String, is_retry: bool) -> Dictionary:
	seed(1001)
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	Global.drone_preset = 11 # 5" Freestyle quad
	Global.difficulty = Global.Difficulty.OPERATOR
	Global.menu_settings["selected_map"] = map_id
	Global.menu_settings["operator_first_person_launch"] = false
	GameSettings.hud_config["weather"] = 0
	var t0 := Time.get_ticks_usec()
	var started := SceneLoader.start_level_load(
		MapRegistry.get_scene_path(map_id), map_id,
		Global.play_mode, 1, Global.get_difficulty_name(), is_retry)
	if not started:
		return {"ok": false}
	await SceneLoader.load_finished
	var total_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var level := get_tree().current_scene
	if level != null and level.has_method("force_close_operator_launch"):
		level.call("force_close_operator_launch")
	get_tree().paused = false
	await _wait_frames(10)
	return {
		"ok": level != null,
		"level": level,
		"load_ms": total_ms,
		"loader_metrics": SceneLoader.get_last_load_metrics(),
	}


func _prepare_flight_drone(level: Node) -> Drone:
	var drone := level.get_node_or_null("Drone") as Drone
	if drone == null:
		return null
	drone.freeze = true
	if level.has_method("_start_mission"):
		level.call("_start_mission")
	if drone.flight_controller != null:
		drone.flight_controller.state_armed = true
		drone.flight_controller.input = [0.55, 0.0, 0.0, 0.0]
	for m in drone.motors:
		if m != null:
			m.powered = true
			m.set_rpm(float(m.MAX_RPM) * 0.55)
	var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.make_current()
	return drone


func _interpolate_route(route: Array, t_norm: float) -> Array:
	var segs := route.size() - 1
	var u := clampf(t_norm, 0.0, 0.9999) * float(segs)
	var idx := mini(int(floor(u)), segs - 1)
	var frac := u - float(idx)
	var a: Vector3 = route[idx]
	var b: Vector3 = route[idx + 1]
	var pos := a.lerp(b, frac)
	var look_idx := mini(idx + 1, route.size() - 1)
	var dir := (b - a).normalized()
	if idx + 2 < route.size() and frac > 0.7:
		var next_dir := ((route[idx + 2] as Vector3) - b).normalized()
		dir = dir.lerp(next_dir, (frac - 0.7) / 0.3).normalized()
	dir.y = clampf(dir.y - 0.14, -0.45, 0.25)
	return [pos, pos + dir.normalized() * 40.0]


func _run_maps_bench() -> Dictionary:
	# Ensure DesktopUI is mounted when running with PC entry
	if _use_pc_entry and not get_tree().root.has_node("DesktopUI"):
		await _boot_menu()
	var results := {}
	for map_id in _map_ids:
		var entry := {"cold_load_ms": 0.0, "repeat_load_ms": 0.0, "flight_runs": [], "static_shot": {}}
		var cold := await _load_map_clean(map_id, false)
		if not cold.get("ok", false):
			results[map_id] = {"error": "cold load failed"}
			continue
		entry["cold_load_ms"] = cold["load_ms"]
		entry["cold_loader"] = cold["loader_metrics"]
		var level: Node = cold["level"]
		var drone := _prepare_flight_drone(level)
		var route: Array = FLIGHT_ROUTES.get(map_id, [Vector3(0, 20, 0), Vector3(100, 25, -100)])

		# Measure active flight across _reps repetitions (HUD ON, armed drone, smooth route)
		for rep in range(_reps):
			var step_cb := func(frame_i: int, is_warm: bool) -> void:
				if drone == null or not is_instance_valid(drone):
					return
				var t := 0.0 if is_warm else float(frame_i) / float(maxi(_flight_frames, 1))
				var pose := _interpolate_route(route, t)
				drone.global_position = pose[0]
				drone.look_at(pose[1], Vector3.UP)
				drone.reset_physics_interpolation()
				var fpv_c := drone.get_node_or_null("FPVCamera") as Node3D
				if fpv_c != null:
					fpv_c.reset_physics_interpolation()
			entry["flight_runs"].append(await _measure_window("%s_flight_r%d" % [map_id, rep], _flight_frames, step_cb, 30))

		# Fixed reference shot + fixed camera measurement
		if SHOT_VIEWS.has(map_id):
			var cam := Camera3D.new()
			cam.fov = 60.0
			cam.far = 4000.0
			level.add_child(cam)
			var view: Array = SHOT_VIEWS[map_id]
			cam.look_at_from_position(view[0], view[1], Vector3.UP)
			cam.make_current()
			await _wait_frames(10)
			entry["static_shot"] = await _measure_window("%s_refview" % map_id, 90, Callable(), 15)
			await _save_shot("map_" + map_id)
			cam.queue_free()
			await _wait_frames(2)

		# Repeat reload test (measures repeat load time)
		var rep_load := await _load_map_clean(map_id, true)
		entry["repeat_load_ms"] = rep_load.get("load_ms", 0.0)
		entry["repeat_loader"] = rep_load.get("loader_metrics", {})

		# Return to menu to verify clean unload & zero orphans
		var menu_path := DESKTOP_MENU if _use_pc_entry else MOBILE_MENU
		var t_ret := Time.get_ticks_usec()
		SceneLoader.start_menu_load(menu_path)
		await SceneLoader.load_finished
		await _wait_frames(6)
		entry["return_menu_ms"] = float(Time.get_ticks_usec() - t_ret) / 1000.0
		entry["post_return_orphans"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		entry["post_return_ram_mb"] = OS.get_static_memory_usage() / 1048576.0
		results[map_id] = entry
	return results


# ----------------------------------------------------------------- GEOMETRY AUDIT (ALL MAPS)
func _mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	var total := 0
	for s in range(m.get_surface_count()):
		var am := m as ArrayMesh
		if am != null:
			var ilen := am.surface_get_array_index_len(s)
			var cnt := ilen if ilen > 0 else am.surface_get_array_len(s)
			var pt := am.surface_get_primitive_type(s)
			if pt == Mesh.PRIMITIVE_TRIANGLES:
				total += cnt / 3
			elif pt == Mesh.PRIMITIVE_TRIANGLE_STRIP and cnt >= 3:
				total += cnt - 2
		else:
			total += m.get_faces().size() / 3
	return total


func _audit_scene_geometry(root: Node) -> Dictionary:
	var by_group: Dictionary = {}
	var total_tris := 0
	var total_draws := 0
	var shadow_tris := 0
	var shadow_draws := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is Node3D and not (n as Node3D).is_visible_in_tree():
			continue
		if n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var mm := mmi.multimesh
			var inst_cnt := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			if inst_cnt <= 0:
				continue
			var mtris := _mesh_tris(mm.mesh)
			var tris := mtris * inst_cnt
			var d := mm.mesh.get_surface_count()
			var key := _classify_geom_name(String(mmi.name), mmi.get_parent().name if mmi.get_parent() else "")
			_accum_group(by_group, key, d, tris, inst_cnt, mtris, mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, mmi.visibility_range_end)
			total_tris += tris
			total_draws += d
			if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow_tris += tris
				shadow_draws += d
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.get_parent() is SubViewport:
				continue
			var tris := _mesh_tris(mi.mesh)
			var d := mi.mesh.get_surface_count()
			var key := _classify_geom_name(String(mi.name), mi.get_parent().name if mi.get_parent() else "")
			_accum_group(by_group, key, d, tris, 1, tris, mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, mi.visibility_range_end)
			total_tris += tris
			total_draws += d
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow_tris += tris
				shadow_draws += d
	var rows: Array = []
	for k in by_group.keys():
		var g: Dictionary = by_group[k]
		g["group"] = k
		rows.append(g)
	rows.sort_custom(func(a, b): return int(a["tris"]) > int(b["tris"]))
	return {
		"total_tris": total_tris,
		"total_draws": total_draws,
		"shadow_tris": shadow_tris,
		"shadow_draws": shadow_draws,
		"top_by_tris": rows.slice(0, mini(rows.size(), 35)),
	}


func _classify_geom_name(nm: String, parent_nm: String) -> String:
	var low := nm.to_lower()
	if low.begins_with("mm_"):
		var parts := nm.split("_")
		if parts.size() >= 3:
			if parts[1] in ["ext", "rich", "pc"]:
				return "mm_%s_%s" % [parts[1], parts[2]]
			return "mm_%s" % parts[1]
	if low.begins_with("fs_") and low.ends_with("_geo"):
		return "FS_freestyle_geo"
	if low.begins_with("lisundergrowth_"):
		var parts := nm.split("_")
		if parts.size() >= 2:
			return "%s_%s" % [parts[0], parts[1]]
	if low.begins_with("liscc0_") or low.begins_with("ruinscc0_") or low.begins_with("oilrigdeck_"):
		return nm
	return "%s/%s" % [parent_nm, nm.substr(0, 28)]


func _accum_group(dict: Dictionary, key: String, draws: int, tris: int, instances: int, mesh_tris: int, casts_shadow: bool, vis_end: float) -> void:
	if not dict.has(key):
		dict[key] = {"nodes": 0, "draws": 0, "tris": 0, "instances": 0, "mesh_tris": mesh_tris, "shadow_nodes": 0, "max_vis": 0.0}
	var g: Dictionary = dict[key]
	g["nodes"] = int(g["nodes"]) + 1
	g["draws"] = int(g["draws"]) + draws
	g["tris"] = int(g["tris"]) + tris
	g["instances"] = int(g["instances"]) + instances
	if casts_shadow:
		g["shadow_nodes"] = int(g["shadow_nodes"]) + 1
	g["max_vis"] = maxf(float(g["max_vis"]), vis_end)


func _run_geometry_audit() -> Dictionary:
	if _use_pc_entry and not get_tree().root.has_node("DesktopUI"):
		await _boot_menu()
	var out := {}
	for map_id in _map_ids:
		var loaded := await _load_map_clean(map_id, false)
		if not loaded.get("ok", false):
			continue
		var level: Node = loaded["level"]
		out[map_id] = _audit_scene_geometry(level)
		var top: Array = out[map_id]["top_by_tris"]
		print("=== GEOM AUDIT %s: total_tris=%d draws=%d shadow_tris=%d ===" % [
			map_id, out[map_id]["total_tris"], out[map_id]["total_draws"], out[map_id]["shadow_tris"]])
		for r in top.slice(0, mini(15, top.size())):
			print("  %-32s tris=%8d inst=%5d mesh_tris=%6d draws=%3d sh=%2d vis=%.0f" % [
				r["group"], r["tris"], r["instances"], r["mesh_tris"], r["draws"], r["shadow_nodes"], r["max_vis"]])
		SceneLoader.start_menu_load(DESKTOP_MENU if _use_pc_entry else MOBILE_MENU)
		await SceneLoader.load_finished
		await _wait_frames(4)
	return out


# ----------------------------------------------------------------- LIS A/B DIAGNOSTIC
func _run_lis_ab_bench() -> Dictionary:
	_uncapped = true
	_apply_pacing()
	if _use_pc_entry and not get_tree().root.has_node("DesktopUI"):
		await _boot_menu()
	var loaded := await _load_map_clean("lis_forest_freestyle", false)
	if not loaded.get("ok", false):
		return {"error": "failed to load Lis"}
	var level: Node = loaded["level"]
	# Disable governor during controlled A/B so scale stays pinned
	for g in level.find_children("*Governor*", "", true, false):
		g.set_process(false)
		if "adaptive" in g:
			g.set("adaptive", false)
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.88

	var map := level.get_node_or_null("MapRoot/LisFreestyleMap") as Node3D
	var drone := _prepare_flight_drone(level)
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 4000.0
	level.add_child(cam)
	cam.look_at_from_position(SHOT_VIEWS["lis_forest_freestyle"][0], SHOT_VIEWS["lis_forest_freestyle"][1], Vector3.UP)
	cam.make_current()
	await _wait_frames(15)

	var out := {"geometry": _audit_scene_geometry(level), "trials": {}}
	var sun := level.get_node_or_null("Sun") as DirectionalLight3D
	var scatter := map.get_node_or_null("ScatterMultiMesh") as Node3D if map else null
	var fg := map.get_node_or_null("FreestyleGeometry") as Node3D if map else null
	var structs := map.get_node_or_null("Structures") as Node3D if map else null
	var terrain := map.get_node_or_null("Terrain") as Node3D if map else null
	var ext_ring := map.get_node_or_null("LisExpandedRing") as Node3D if map else null
	var aaa := map.get_node_or_null("LisAaaVisuals") as Node3D if map else null
	var camp := map.get_node_or_null("LisCC0Props") as Node3D if map else null
	var terr_sh := map.get_node_or_null("TerrainShadows") as Node3D if map else null
	var mill_sh := map.get_node_or_null("MillShadows") as Node3D if map else null

	# 1. Baseline (pinned 0.88 Bilinear)
	out["trials"]["baseline_088_bilin"] = await _measure_window("ab_baseline_088_bilin", 90, Callable(), 20)

	# 2. Upscaler A/B at 0.75: Bilinear vs FSR1 vs FSR2
	vp.scaling_3d_scale = 0.75
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	out["trials"]["upscale_075_bilinear"] = await _measure_window("ab_075_bilinear", 90, Callable(), 20)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	vp.fsr_sharpness = 0.25
	out["trials"]["upscale_075_fsr1"] = await _measure_window("ab_075_fsr1", 90, Callable(), 20)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	out["trials"]["upscale_075_fsr2"] = await _measure_window("ab_075_fsr2", 90, Callable(), 25)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.88

	# 3. No shadows
	var prev_sh := sun.shadow_enabled if sun else false
	if sun: sun.shadow_enabled = false
	out["trials"]["no_shadows"] = await _measure_window("ab_no_shadows", 90, Callable(), 15)
	if sun: sun.shadow_enabled = prev_sh

	# 4. No vegetation (ScatterMultiMesh + LisAaaVisuals undergrowth)
	if scatter: scatter.visible = false
	if aaa: aaa.visible = false
	out["trials"]["no_vegetation"] = await _measure_window("ab_no_vegetation", 90, Callable(), 15)
	if scatter: scatter.visible = true
	if aaa: aaa.visible = true

	# 5. No boulders/rocks
	var hidden_b: Array[Node3D] = []
	for n in map.find_children("*", "MultiMeshInstance3D", true, false):
		var ln := String(n.name).to_lower()
		if (ln.contains("boulder") or ln.contains("rock")) and (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden_b.append(n as Node3D)
	out["trials"]["no_boulders_rocks"] = await _measure_window("ab_no_boulders", 90, Callable(), 15)
	for h in hidden_b: h.visible = true

	# 6. No grass/ferns/shrubs/undergrowth
	var hidden_g: Array[Node3D] = []
	for n in map.find_children("*", "MultiMeshInstance3D", true, false):
		var ln := String(n.name).to_lower()
		if (ln.contains("grass") or ln.contains("fern") or ln.contains("shrub") or ln.contains("undergrowth")) and (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden_g.append(n as Node3D)
	out["trials"]["no_grass_undergrowth"] = await _measure_window("ab_no_grass", 90, Callable(), 15)
	for h in hidden_g: h.visible = true

	# 7. No FreestyleGeometry
	if fg: fg.visible = false
	out["trials"]["no_freestyle_geo"] = await _measure_window("ab_no_freestyle_geo", 90, Callable(), 15)
	if fg: fg.visible = true

	# 8. No Structures
	if structs: structs.visible = false
	out["trials"]["no_structures"] = await _measure_window("ab_no_structures", 90, Callable(), 15)
	if structs: structs.visible = true

	# 9. No Terrain + OuterTerrain
	var tp := terrain.find_child("terrain_playable", true, false) as Node3D if terrain else null
	var th := terrain.find_child("terrain_horizon", true, false) as Node3D if terrain else null
	var ot := ext_ring.find_child("OuterForestTerrain", true, false) as Node3D if ext_ring else null
	if tp: tp.visible = false
	if th: th.visible = false
	if ot: ot.visible = false
	out["trials"]["no_terrain"] = await _measure_window("ab_no_terrain", 90, Callable(), 15)
	if tp: tp.visible = true
	if th: th.visible = true
	if ot: ot.visible = true

	# 10. No water
	var rw := terrain.find_child("river_water", true, false) as Node3D if terrain else null
	if rw: rw.visible = false
	out["trials"]["no_water"] = await _measure_window("ab_no_water", 90, Callable(), 15)
	if rw: rw.visible = true

	# 11. No post-FX (GoProOptics + CinematicOverlay + FPVOverlay + Glow + Fog)
	var toggled_ci: Array = []
	for cname in ["GoProOpticsLayer", "FPVOverlay", "MotionBlur"]:
		var nd := level.find_child(cname, true, false)
		if nd != null and "visible" in nd and nd.visible:
			nd.visible = false
			toggled_ci.append(nd)
	for co in get_tree().get_nodes_in_group("cinematic_overlay"):
		if co is CanvasItem and (co as CanvasItem).visible:
			(co as CanvasItem).visible = false
			toggled_ci.append(co)
	var we := level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var prev_glow := we.environment.glow_enabled if (we and we.environment) else false
	var prev_ssao := we.environment.ssao_enabled if (we and we.environment) else false
	if we and we.environment:
		we.environment.glow_enabled = false
		we.environment.ssao_enabled = false
	out["trials"]["no_postfx"] = await _measure_window("ab_no_postfx", 90, Callable(), 15)
	for nd in toggled_ci: nd.visible = true
	if we and we.environment:
		we.environment.glow_enabled = prev_glow
		we.environment.ssao_enabled = prev_ssao

	# 12. Simple material on terrain
	if tp is MeshInstance3D:
		var old_mat := (tp as MeshInstance3D).material_override
		var flat := StandardMaterial3D.new()
		flat.albedo_color = Color(0.28, 0.36, 0.22)
		flat.roughness = 0.92
		(tp as MeshInstance3D).material_override = flat
		if ot is MeshInstance3D:
			(ot as MeshInstance3D).material_override = flat
		out["trials"]["simple_terrain_mat"] = await _measure_window("ab_simple_terrain_mat", 90, Callable(), 15)
		(tp as MeshInstance3D).material_override = old_mat
		if ot is MeshInstance3D:
			(ot as MeshInstance3D).material_override = null

	# 13. Scale sweep (0.67, 0.55)
	for sc in [0.67, 0.55]:
		vp.scaling_3d_scale = sc
		out["trials"]["scale_%d" % int(round(sc * 100))] = await _measure_window("ab_scale_%d" % int(round(sc * 100)), 90, Callable(), 15)

	# 14. Active FPV camera at low / high / fast speed (0.75 bilinear)
	vp.scaling_3d_scale = 0.75
	cam.queue_free()
	await _wait_frames(2)
	if drone != null:
		var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
		if fpv != null:
			fpv.make_current()
		var low_cb := func(i: int, _w: bool) -> void:
			var t := float(i) / 90.0
			drone.global_position = Vector3(-165, 13, 190).lerp(Vector3(-75, 14, 70), t)
			drone.look_at(drone.global_position + Vector3(0.6, -0.08, -0.8) * 30.0, Vector3.UP)
			drone.reset_physics_interpolation()
		out["trials"]["fpv_low_alt"] = await _measure_window("ab_fpv_low", 90, low_cb, 20)
		var high_cb := func(i: int, _w: bool) -> void:
			var t := float(i) / 90.0
			drone.global_position = Vector3(-160, 88, 180).lerp(Vector3(120, 92, -120), t)
			drone.look_at(Vector3(0, 12, 0), Vector3.UP)
			drone.reset_physics_interpolation()
		out["trials"]["fpv_high_alt"] = await _measure_window("ab_fpv_high", 90, high_cb, 20)

	return out


# ----------------------------------------------------------------- 10-CYCLE MEMORY SOAK
func _run_memory_soak() -> Dictionary:
	var cycles: Array = []
	var menu_path := DESKTOP_MENU if _use_pc_entry else MOBILE_MENU
	var total_cycles := clampi(int(OS.get_environment("BENCH_SOAK_CYCLES")) if OS.get_environment("BENCH_SOAK_CYCLES").is_valid_int() else 10, 1, 30)
	await _boot_menu()
	for c in range(total_cycles):
		var map_id: String = _map_ids[c % _map_ids.size()]
		var menu := get_tree().current_scene
		if menu != null and menu.has_method("open_tab"):
			menu.call("open_tab", "drone")
			await _wait_frames(8)
			menu.call("_open_drone_workshop", 11)
			await SceneLoader.load_finished
			await _wait_frames(10)
			var ws := get_tree().current_scene
			if ws != null and ws.has_method("_on_back_pressed"):
				ws.call("_on_back_pressed")
				await _wait_frames(4)
				if SceneLoader.is_loading():
					await SceneLoader.load_finished
				await _wait_frames(6)
		await _load_map_clean(map_id, false)
		await _wait_frames(15)
		await _load_map_clean(map_id, true)
		await _wait_frames(15)
		SceneLoader.start_menu_load(menu_path)
		await SceneLoader.load_finished
		await _wait_frames(12)
		var row := {
			"cycle": c + 1,
			"map": map_id,
			"static_ram_mb": OS.get_static_memory_usage() / 1048576.0,
			"vram_mb": float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0,
			"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
			"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		}
		cycles.append(row)
		print("SAMPLE ", JSON.stringify(row))
	return {"cycles": cycles}


# ----------------------------------------------------------------- 60 HZ vs 120 HZ PHYSICS COMPARE
func _run_physics_hz_compare() -> Dictionary:
	var out := {}
	var scene := load("res://drone/drones/Drone1.tscn") as PackedScene
	if scene == null:
		return {"error": "Drone1.tscn missing"}
	# Build a flat floor collision body for bounce/landing verification
	var stage := Node3D.new()
	stage.name = "PhysicsCompareStage"
	get_tree().root.add_child(stage)
	var floor_body := StaticBody3D.new()
	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(400.0, 2.0, 400.0)
	floor_cs.shape = floor_box
	floor_body.position = Vector3(0.0, -1.0, 0.0)
	floor_body.add_child(floor_cs)
	stage.add_child(floor_body)

	var saved_hz := Engine.physics_ticks_per_second
	for hz in [60, 120]:
		Engine.physics_ticks_per_second = hz
		var drone := scene.instantiate() as Drone
		stage.add_child(drone)
		DroneCatalog.apply_to_drone(drone, 11) # 5" Freestyle
		drone.global_position = Vector3(0.0, 2.0, 0.0)
		drone.global_rotation = Vector3.ZERO
		drone.linear_velocity = Vector3.ZERO
		drone.angular_velocity = Vector3.ZERO
		drone.freeze = false
		drone.flight_controller.select_flight_mode(FlightController.FlightMode.RATE)
		drone.flight_controller.request_arm(true)
		await get_tree().physics_frame

		var total_sim_s := 3.0
		var steps := int(round(total_sim_s * float(hz)))
		var phys_us := PackedFloat64Array()
		var max_speed := 0.0
		var max_y := 0.0
		var peak_pitch_rate := 0.0
		var peak_roll_rate := 0.0
		var trajectory: Array = []

		for s in range(steps):
			var t := float(s) / float(hz)
			# Deterministic multi-phase FPV maneuver: punch-out -> forward pitch -> roll flip -> recovery
			if t < 0.7:
				drone.flight_controller.input = [0.78, 0.0, 0.0, 0.0]
			elif t < 1.4:
				drone.flight_controller.input = [0.62, 0.0, 0.0, -0.45]
			elif t < 2.1:
				drone.flight_controller.input = [0.52, 0.25, 0.65, -0.15]
			else:
				drone.flight_controller.input = [0.56, 0.0, 0.0, 0.0]
			var t0 := Time.get_ticks_usec()
			await get_tree().physics_frame
			phys_us.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			max_speed = maxf(max_speed, drone.linear_velocity.length())
			max_y = maxf(max_y, drone.global_position.y)
			peak_pitch_rate = maxf(peak_pitch_rate, absf(drone.angular_velocity.x))
			peak_roll_rate = maxf(peak_roll_rate, absf(drone.angular_velocity.z))
			if s == int(round(0.7 * hz)) or s == int(round(1.4 * hz)) or s == int(round(2.1 * hz)) or s == steps - 1:
				trajectory.append({
					"t": snappedf(t, 0.01),
					"pos": [snappedf(drone.global_position.x, 0.01), snappedf(drone.global_position.y, 0.01), snappedf(drone.global_position.z, 0.01)],
					"vel": [snappedf(drone.linear_velocity.x, 0.01), snappedf(drone.linear_velocity.y, 0.01), snappedf(drone.linear_velocity.z, 0.01)],
				})

		out["hz_%d" % hz] = {
			"hz": hz,
			"steps": steps,
			"final_pos": [drone.global_position.x, drone.global_position.y, drone.global_position.z],
			"final_vel": [drone.linear_velocity.x, drone.linear_velocity.y, drone.linear_velocity.z],
			"max_speed_ms": max_speed,
			"max_y_m": max_y,
			"peak_pitch_rads": peak_pitch_rate,
			"peak_roll_rads": peak_roll_rate,
			"physics_step_avg_ms": float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0,
			"trajectory": trajectory,
		}
		drone.queue_free()
		await _wait_frames(3)
	Engine.physics_ticks_per_second = saved_hz
	stage.queue_free()

	# Also verify 60 Hz vs 120 Hz inside the actual Lis Forest map with live scenery colliders
	var map_runs := {}
	var loaded := await _load_map_clean("lis_forest_freestyle", false)
	if loaded.get("ok", false):
		var level: Node = loaded["level"]
		var md := level.get_node_or_null("Drone") as Drone
		if md != null:
			for hz in [60, 120]:
				Engine.physics_ticks_per_second = hz
				md.freeze = false
				md.global_position = Vector3(-135.0, 26.0, 160.0)
				md.global_rotation = Vector3.ZERO
				md.linear_velocity = Vector3.ZERO
				md.angular_velocity = Vector3.ZERO
				md.reset_physics_interpolation()
				if md.flight_controller != null:
					md.flight_controller.reset()
					md.flight_controller.select_flight_mode(FlightController.FlightMode.RATE)
					md.flight_controller.request_arm(true)
				await get_tree().physics_frame
				var steps_m := int(round(2.5 * float(hz)))
				var max_spd_m := 0.0
				var max_alt_m := 0.0
				var phys_sum := 0.0
				for s in range(steps_m):
					var t := float(s) / float(hz)
					if t < 0.8:
						md.flight_controller.input = [0.74, 0.0, 0.0, -0.30]
					elif t < 1.6:
						md.flight_controller.input = [0.58, 0.20, 0.50, -0.10]
					else:
						md.flight_controller.input = [0.55, 0.0, 0.0, 0.0]
					await get_tree().physics_frame
					phys_sum += float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
					max_spd_m = maxf(max_spd_m, md.linear_velocity.length())
					max_alt_m = maxf(max_alt_m, md.global_position.y)
				map_runs["hz_%d" % hz] = {
					"hz": hz,
					"final_pos": [snappedf(md.global_position.x, 0.01), snappedf(md.global_position.y, 0.01), snappedf(md.global_position.z, 0.01)],
					"max_speed_ms": snappedf(max_spd_m, 0.01),
					"max_y_m": snappedf(max_alt_m, 0.01),
					"physics_step_avg_ms": snappedf(phys_sum / maxf(float(steps_m), 1.0), 0.001),
				}
		Engine.physics_ticks_per_second = saved_hz
		SceneLoader.start_menu_load(DESKTOP_MENU if _use_pc_entry else MOBILE_MENU)
		await SceneLoader.load_finished
	out["lis_map_compare"] = map_runs
	return out
