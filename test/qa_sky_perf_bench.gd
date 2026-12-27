extends Node

## P0 profiling & deterministic reference-capture harness for Godot 4.8.
## Works on both Mobile and Forward+ renderers. Run via:
##   godot --windowed --resolution 1280x720 --audio-driver Dummy \
##       --rendering-method mobile --path . res://test/qa_sky_perf_bench.tscn
## Environment variables:
##   PERF_OUT_DIR       - res:// or absolute output folder (default res://qa_shots/perf_opt/run)
##   PERF_SUITE         - menu | workshop | maps | fx | all (default all)
##   PERF_CAPTURE_SHOTS - "1" saves deterministic PNGs into <PERF_OUT_DIR>/shots/
##   PERF_MAP_ROUNDS    - map rounds, 1..30 (default 2: cold + warm)

const MENU_SCENE: String = "res://GUI/mobile/MobileMenu.tscn"
const WORKSHOP_SCENE: String = "res://workshop/scenes/drone_workshop.tscn"
const DEFAULT_OUT_DIR: String = "res://qa_shots/perf_opt/run"
const HANGAR_SWITCH_IDS: Array[int] = [10, 11, 12, 0, 6, 9]
const DESIGN_PRESET_SHOTS: Array = [
	["factory", "ws_f5_factory.png"],
	["galaxy", "ws_f5_galaxy.png"],
	["arctic", "ws_f5_arctic.png"],
]
const HERO_SHOTS: Array = [
	[11, "menu_hero_f5.png"],
	[0, "menu_hero_grim7.png"],
]
const MAPS: Array[Dictionary] = [
	{
		"id": "oilrig",
		"scene": "res://sceneries/OilRigLevel.tscn",
		"pos": Vector3(130.0, 115.0, -135.0),
		"target": Vector3(0.0, 28.0, 0.0),
	},
	{
		"id": "lis_forest_freestyle",
		"scene": "res://sceneries/LisLevel.tscn",
		"pos": Vector3(160.0, 58.0, -10.0),
		"target": Vector3(79.98, 6.75, -76.26),
	},
	{
		"id": "airport",
		"scene": "res://sceneries/AirportLevel.tscn",
		"pos": Vector3(-116.0, 52.65, -99.2),
		"target": Vector3(-31.8, 12.65, 24.6),
	},
	{
		"id": "ruins",
		"scene": "res://sceneries/RuinsLevel.tscn",
		"pos": Vector3(95.0, 52.0, 115.0),
		"target": Vector3(-15.0, 12.0, -15.0),
	},
]
const LivingWorldScript := preload("res://scripts/util/living_world.gd")
const WinterSnowScript := preload("res://scripts/util/winter_snow_system.gd")
const FreestyleGalleryScript := preload("res://workshop/scripts/freestyle_gallery.gd")
const FrontlineTerrainScript := preload("res://scripts/util/frontline_terrain.gd")

var _out_dir: String = DEFAULT_OUT_DIR
var _shots_dir: String = ""
var _suite: String = "all"
var _capture_shots: bool = false
var _map_rounds: int = 2
var _headless: bool = false
var _vp_rid: RID = RID()
var _fx_stage: Node3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	if not _headless:
		var vp := get_viewport()
		if vp != null:
			_vp_rid = vp.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	_read_env()
	call_deferred("_run")


func _detach_from_current_scene() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	if get_parent() != tree.root:
		reparent(tree.root, true)
	if tree.current_scene == self:
		var anchor := Node.new()
		anchor.name = "_PerfBenchSceneAnchor"
		tree.root.add_child(anchor)
		tree.current_scene = anchor


func _read_env() -> void:
	var out := OS.get_environment("PERF_OUT_DIR").strip_edges()
	if out.is_empty():
		out = DEFAULT_OUT_DIR
	elif not out.begins_with("res://") and not out.begins_with("user://") and not out.is_absolute_path():
		out = "res://" + out.trim_prefix("/")
	_out_dir = out.trim_suffix("/")
	_shots_dir = _out_dir.path_join("shots")
	var suite := OS.get_environment("PERF_SUITE").strip_edges().to_lower()
	_suite = suite if suite in ["menu", "workshop", "maps", "fx", "all"] else "all"
	_capture_shots = OS.get_environment("PERF_CAPTURE_SHOTS").strip_edges() == "1"
	var rounds_txt := OS.get_environment("PERF_MAP_ROUNDS").strip_edges()
	_map_rounds = clampi(int(rounds_txt), 1, 30) if rounds_txt.is_valid_int() else 2


func _run() -> void:
	_detach_from_current_scene()
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(_to_abs(_out_dir))
	if _capture_shots:
		DirAccess.make_dir_recursive_absolute(_to_abs(_shots_dir))
	var report: Dictionary = {}
	if _suite == "all" or _suite == "menu":
		report["menu"] = await _run_menu_suite()
	if _suite == "all" or _suite == "workshop":
		report["workshop"] = await _run_workshop_suite()
	if _suite == "all" or _suite == "maps":
		report["maps"] = await _run_maps_suite()
	if _suite == "all" or _suite == "fx":
		report["fx"] = await _run_fx_suite()
	_write_report(report)
	print("[PERF] DONE suite=", _suite, " out=", _out_dir, " alive=", is_inside_tree())
	get_tree().quit()


# --------------------------------------------------------------------- metrics
func _pipelines_total() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


func _render_cpu_ms() -> float:
	if _headless or not _vp_rid.is_valid():
		return 0.0
	return RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)


func _render_gpu_ms() -> float:
	if _headless or not _vp_rid.is_valid():
		return 0.0
	return RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)


func _sample_metrics() -> Dictionary:
	return {
		"static_bytes": OS.get_static_memory_usage(),
		"video_mem_bytes": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_mem_bytes": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"buffer_mem_bytes": int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"pipelines": _pipelines_total(),
		"cpu_render_ms": _render_cpu_ms(),
		"gpu_render_ms": _render_gpu_ms(),
		"fps": float(Performance.get_monitor(Performance.TIME_FPS)),
	}


func _measure_frames(count: int, step_cb: Callable = Callable()) -> Dictionary:
	var n: int = maxi(count, 1)
	var wall: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var process: Array[float] = []
	var physics: Array[float] = []
	var draw_calls: Array[float] = []
	var primitives: Array[float] = []
	var pipes_start: int = _pipelines_total()
	var last_us: int = Time.get_ticks_usec()
	for i in range(n):
		if step_cb.is_valid():
			step_cb.call(i)
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		wall.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		cpu.append(_render_cpu_ms())
		gpu.append(_render_gpu_ms())
		process.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		physics.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		draw_calls.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	var wall_avg: float = _avg(wall)
	return {
		"frames": n,
		"avg_fps": 1000.0 / maxf(wall_avg, 0.0001),
		"wall_avg_ms": wall_avg,
		"wall_p50_ms": _percentile(wall, 0.50),
		"wall_p95_ms": _percentile(wall, 0.95),
		"wall_p99_ms": _percentile(wall, 0.99),
		"wall_max_ms": _max(wall),
		"over_33ms": _count_over(wall, 33.0),
		"over_50ms": _count_over(wall, 50.0),
		"over_100ms": _count_over(wall, 100.0),
		"cpu_avg_ms": _avg(cpu),
		"cpu_p95_ms": _percentile(cpu, 0.95),
		"gpu_avg_ms": _avg(gpu),
		"gpu_p95_ms": _percentile(gpu, 0.95),
		"process_avg_ms": _avg(process),
		"physics_avg_ms": _avg(physics),
		"physics_p95_ms": _percentile(physics, 0.95),
		"draw_calls_avg": _avg(draw_calls),
		"primitives_avg": _avg(primitives),
		"pipelines_delta": _pipelines_total() - pipes_start,
	}


func _burst_frames(count: int) -> Dictionary:
	var wall: Array[float] = []
	var pipes_start: int = _pipelines_total()
	var last_us: int = Time.get_ticks_usec()
	for _i in range(maxi(count, 1)):
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		wall.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
	return {
		"frames": wall.size(),
		"max_frame_ms": _max(wall),
		"avg_frame_ms": _avg(wall),
		"pipelines_delta": _pipelines_total() - pipes_start,
	}


func _avg(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for v in values:
		total += v
	return total / float(values.size())


func _max(values: Array[float]) -> float:
	var best: float = 0.0
	for v in values:
		best = maxf(best, v)
	return best


func _percentile(values: Array[float], q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = []
	for v in values:
		sorted.append(v)
	sorted.sort()
	var idx: int = clampi(int(ceil(float(sorted.size()) * q)) - 1, 0, sorted.size() - 1)
	return sorted[idx]


func _count_over(values: Array[float], threshold_ms: float) -> int:
	var n: int = 0
	for v in values:
		if v > threshold_ms:
			n += 1
	return n


# --------------------------------------------------------------------- helpers
static func _to_abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func _as_object(v: Variant) -> Object:
	return v as Object


static func _as_node(v: Variant) -> Node:
	return v as Node


static func _as_node3d(v: Variant) -> Node3D:
	return v as Node3D


static func _as_subviewport(v: Variant) -> SubViewport:
	return v as SubViewport


static func _get_prop(obj: Object, prop: String) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return null
	if not (prop in obj):
		return null
	return obj.get(prop)


static func _has_method(obj: Object, method: String) -> bool:
	return obj != null and is_instance_valid(obj) and obj.has_method(method)


func _wait_frames(count: int) -> void:
	for _i in range(maxi(count, 1)):
		await get_tree().process_frame


func _await_post_draw() -> void:
	if not _headless:
		await RenderingServer.frame_post_draw



func _save_shot(filename: String) -> void:
	if not _capture_shots or _headless:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null:
		return
	var err: int = img.save_png(_to_abs(_shots_dir.path_join(filename)))
	print("[PERF] shot ", filename, " err=", err)


func _build_meta() -> Dictionary:
	var vp := get_viewport()
	var size: Vector2i = Vector2i(vp.get_visible_rect().size) if vp != null else Vector2i.ZERO
	var renderer_name: String = "headless" if _headless \
		else RenderingServer.get_current_rendering_method()
	var quality_level: int = QualityManager.get_active_level()
	var eco_mode: bool = Graphics != null and is_instance_valid(Graphics) and Graphics.is_eco_mode()
	var mobile_ui: bool = OS.has_environment("MOBILE_UI") or OS.has_environment("QA_SIMULATE_IOS")
	return {
		"renderer": renderer_name,
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": "%dx%d" % [size.x, size.y],
		"quality_level": quality_level,
		"eco_mode": eco_mode,
		"mobile_ui": mobile_ui,
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"map_rounds": _map_rounds,
		"capture_shots": _capture_shots,
	}


func _write_report(payload: Dictionary) -> void:
	var doc: Dictionary = {"meta": _build_meta()}
	for key in payload.keys():
		doc[str(key)] = payload[key]
	var text: String = JSON.stringify(doc, "\t")
	var f := FileAccess.open(_out_dir.path_join("report_%s.json" % _suite), FileAccess.WRITE)
	if f == null:
		print("[PERF] cannot write report in ", _out_dir)
		return
	f.store_string(text)
	f.close()
	print("[PERF] wrote ", _out_dir.path_join("report_%s.json" % _suite))


func _wait_hero(menu: Node, expected: int, timeout_s: float = 25.0) -> bool:
	var deadline: int = Time.get_ticks_usec() + int(timeout_s * 1_000_000.0)
	while Time.get_ticks_usec() < deadline:
		if not is_instance_valid(menu):
			return false
		if int(_get_prop(menu, "_hero_loaded_preset")) == expected:
			await _await_post_draw()
			return int(_get_prop(menu, "_hero_loaded_preset")) == expected
		await get_tree().process_frame
	return false


func _wait_hangar(menu: Node, expected: int, timeout_s: float = 25.0) -> bool:
	var deadline: int = Time.get_ticks_usec() + int(timeout_s * 1_000_000.0)
	while Time.get_ticks_usec() < deadline:
		if not is_instance_valid(menu):
			return false
		var holder := _as_node3d(_get_prop(menu, "_hangar_holder"))
		if int(_get_prop(menu, "_hangar_preview_idx")) == expected and holder != null:
			for ch in holder.get_children():
				if int(ch.get_meta("preset_idx", -1)) == expected:
					await _await_post_draw()
					return true
		await get_tree().process_frame
	return false


func _wait_thumbs(renderer: Object, timeout_s: float = 60.0) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var deadline: int = t0 + int(timeout_s * 1_000_000.0)
	var wall: Array[float] = []
	var last_us: int = t0
	var pipes_start: int = _pipelines_total()
	var busy: bool = true
	while busy and Time.get_ticks_usec() < deadline:
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		wall.append(float(now_us - last_us) / 1000.0)
		last_us = now_us
		busy = _has_method(renderer, "is_busy") and bool(renderer.call("is_busy"))
	return {
		"duration_ms": float(Time.get_ticks_usec() - t0) / 1000.0,
		"max_frame_ms": _max(wall),
		"avg_frame_ms": _avg(wall),
		"frames": wall.size(),
		"pipelines_delta": _pipelines_total() - pipes_start,
		"timed_out": busy,
	}


func _await_loader_finished(started: bool, timeout_s: float = 60.0) -> bool:
	if not started:
		return false
	var done: Array[bool] = [false]
	var cb := func(_map_id: String, _ok: bool) -> void:
		done[0] = true
	SceneLoader.load_finished.connect(cb, CONNECT_ONE_SHOT)
	var deadline: int = Time.get_ticks_usec() + int(timeout_s * 1_000_000.0)
	while not done[0] and Time.get_ticks_usec() < deadline:
		await get_tree().process_frame
	if SceneLoader.load_finished.is_connected(cb):
		SceneLoader.load_finished.disconnect(cb)
	return done[0]


func _free_current_scene() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var cur := tree.current_scene
	if cur != null and is_instance_valid(cur) and cur != self:
		cur.queue_free()
	tree.current_scene = null
	await _wait_frames(4)


# --------------------------------------------------------------------- MENU
func _run_menu_suite() -> Dictionary:
	var result: Dictionary = {"errors": []}
	var saved_unlocked: Dictionary = (Progress.unlocked as Dictionary).duplicate(true)
	for idx in DroneCatalog.menu_display_order():
		Progress.unlocked[Progress.drone_unlock_id(idx)] = true

	var menu: Node = null
	var launch_t0: int = Time.get_ticks_usec()
	var packed := load(MENU_SCENE) as PackedScene
	var load_ms: float = float(Time.get_ticks_usec() - launch_t0) / 1000.0
	if packed == null:
		(result["errors"] as Array).append("Cannot load " + MENU_SCENE)
		Progress.unlocked = saved_unlocked
		return result
	var inst_t0: int = Time.get_ticks_usec()
	menu = packed.instantiate()
	var instantiate_ms: float = float(Time.get_ticks_usec() - inst_t0) / 1000.0
	if menu == null:
		(result["errors"] as Array).append("Cannot instantiate " + MENU_SCENE)
		Progress.unlocked = saved_unlocked
		return result
	var prev_cur := get_tree().current_scene
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	if prev_cur != null and is_instance_valid(prev_cur) and prev_cur != self and prev_cur != menu:
		prev_cur.queue_free()
	print("[PERF] menu cold launch: instantiating hero")
	var mount_t0: int = Time.get_ticks_usec()
	var hero_ok: bool = await _wait_hero(menu, int(Global.drone_preset), 30.0)
	print("[PERF] menu cold launch hero_ok=", hero_ok)
	var mount_first_draw_ms: float = float(Time.get_ticks_usec() - mount_t0) / 1000.0
	result["cold_launch"] = {
		"load_ms": load_ms,
		"instantiate_ms": instantiate_ms,
		"mount_first_draw_ms": mount_first_draw_ms,
		"total_ms": float(Time.get_ticks_usec() - launch_t0) / 1000.0,
		"hero_loaded": hero_ok,
		"metrics": _sample_metrics(),
	}

	var order: Array[int] = DroneCatalog.menu_display_order()
	var passes: Array[Dictionary] = []
	print("[PERF] menu hero model passes start")
	for pass_idx in range(1, 3):
		var rows: Array[Dictionary] = []
		var max_switch_ms: float = 0.0
		for idx in order:
			Global.drone_preset = idx
			var t0: int = Time.get_ticks_usec()
			menu.call("_load_hero_model", idx)
			var ok: bool = await _wait_hero(menu, idx, 25.0)
			var switch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			max_switch_ms = maxf(max_switch_ms, switch_ms)
			rows.append({
				"preset": idx,
				"id": str(DroneCatalog.preset(idx).get("id", "")),
				"switch_ms": switch_ms,
				"loaded": ok,
			})
		passes.append({
			"pass": pass_idx,
			"cold": pass_idx == 1,
			"max_switch_ms": max_switch_ms,
			"models": rows,
			"metrics": _sample_metrics(),
		})
	result["hero_model_passes"] = passes

	var stages: Array[Dictionary] = []
	for idx in order:
		stages.append(await _profile_model_stages(idx))
	result["stage_breakdown"] = stages
	result["burst"] = await _run_menu_burst(menu)
	result["hero_idle_120"] = await _measure_frames(120)

	if _capture_shots:
		menu.set("_is_dragging_hero", true)
		for entry in HERO_SHOTS:
			var idx: int = int(entry[0])
			Global.drone_preset = idx
			menu.call("_load_hero_model", idx)
			await _wait_hero(menu, idx, 25.0)
			var holder := _as_node3d(_get_prop(menu, "_hero_holder"))
			if holder != null:
				holder.rotation.y = 0.6
			await _wait_frames(3)
			await _await_post_draw()
			_save_shot(str(entry[1]))

	menu.call("_show", "drone")
	await _wait_frames(3)
	var hangar_rows: Array[Dictionary] = []
	for idx in HANGAR_SWITCH_IDS:
		Global.drone_preset = idx
		menu.set("_hangar_preview_idx", idx)
		var t0: int = Time.get_ticks_usec()
		menu.call("_load_hangar_model", idx)
		var ok: bool = await _wait_hangar(menu, idx, 25.0)
		hangar_rows.append({
			"preset": idx,
			"switch_ms": float(Time.get_ticks_usec() - t0) / 1000.0,
			"loaded": ok,
		})
	result["hangar_switches"] = hangar_rows
	if _capture_shots:
		menu.set("_is_dragging_hangar", true)
		Global.drone_preset = 11
		menu.set("_hangar_preview_idx", 11)
		menu.call("_load_hangar_model", 11)
		await _wait_hangar(menu, 11, 25.0)
		var h_holder := _as_node3d(_get_prop(menu, "_hangar_holder"))
		if h_holder != null:
			h_holder.rotation.y = 0.6
		await _wait_frames(3)
		await _await_post_draw()
		_save_shot("menu_hangar_f5.png")

	print("[PERF] menu warm reload start")
	var warm_t0: int = Time.get_ticks_usec()
	var started: bool = SceneLoader.start_menu_load(MENU_SCENE)
	var finished: bool = await _await_loader_finished(started, 60.0)
	if finished:
		var new_menu := get_tree().current_scene
		if new_menu != null and is_instance_valid(new_menu):
			var expected_hero: int = int(_get_prop(new_menu, "_hero_loaded_preset"))
			var desired_hero: int = int(Global.drone_preset)
			if expected_hero < 0:
				expected_hero = desired_hero
			await _wait_hero(new_menu, expected_hero, 25.0)
		await _await_post_draw()
	result["warm_menu_reload"] = {
		"started": started,
		"finished": finished,
		"total_ms": float(Time.get_ticks_usec() - warm_t0) / 1000.0,
		"loader_metrics": SceneLoader.get_last_load_metrics(),
		"metrics": _sample_metrics(),
	}

	await _free_current_scene()
	if menu != null and is_instance_valid(menu):
		menu.queue_free()
		await _wait_frames(3)
	Progress.unlocked = saved_unlocked
	return result


func _profile_model_stages(idx: int) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "_PerfStageProbe"
	holder.visible = false
	get_tree().root.add_child(holder)
	var path: String = String(DroneCatalog.call("_model_path", idx))
	var t0: int = Time.get_ticks_usec()
	DroneCatalog.call("_scene_cached", path)
	var res_load_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var t1: int = Time.get_ticks_usec()
	var m: Node3D = DroneCatalog.attach_model(holder, idx, true)
	var attach_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	var fit_ms: float = 0.0
	if m != null and is_instance_valid(m):
		var t2: int = Time.get_ticks_usec()
		MenuUI.fit_preview_model(m, 0.52, -0.205)
		fit_ms = float(Time.get_ticks_usec() - t2) / 1000.0
		holder.remove_child(m)
		m.queue_free()
	holder.queue_free()
	await get_tree().process_frame
	return {
		"preset": idx,
		"res_load_ms": res_load_ms,
		"attach_ms": attach_ms,
		"fit_ms": fit_ms,
	}


func _run_menu_burst(menu: Node) -> Dictionary:
	var last_us: int = Time.get_ticks_usec()
	var max_frame_ms: float = 0.0
	var empty_podium_frames: int = 0
	for _i in range(8):
		menu.call("_select_next_drone")
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		max_frame_ms = maxf(max_frame_ms, float(now_us - last_us) / 1000.0)
		last_us = now_us
		var holder := _as_node3d(_get_prop(menu, "_hero_holder"))
		if holder == null or holder.get_child_count() == 0:
			empty_podium_frames += 1
	var final_idx: int = int(Global.drone_preset)
	var ok: bool = await _wait_hero(menu, final_idx, 25.0)
	var loaded_idx: int = int(_get_prop(menu, "_hero_loaded_preset"))
	return {
		"max_frame_ms": max_frame_ms,
		"empty_podium_frames": empty_podium_frames,
		"final_preset": final_idx,
		"hero_loaded_preset": loaded_idx,
		"verified": ok and loaded_idx == final_idx,
	}


# ------------------------------------------------------------------ WORKSHOP
func _run_workshop_suite() -> Dictionary:
	var result: Dictionary = {"errors": []}
	result["pre_metrics"] = _sample_metrics()
	var open_t0: int = Time.get_ticks_usec()
	var packed := load(WORKSHOP_SCENE) as PackedScene
	var load_ms: float = float(Time.get_ticks_usec() - open_t0) / 1000.0
	if packed == null:
		(result["errors"] as Array).append("Cannot load " + WORKSHOP_SCENE)
		return result
	var inst_t0: int = Time.get_ticks_usec()
	var ws: Node = packed.instantiate()
	var instantiate_ms: float = float(Time.get_ticks_usec() - inst_t0) / 1000.0
	if ws == null:
		(result["errors"] as Array).append("Cannot instantiate " + WORKSHOP_SCENE)
		return result
	var prev_cur := get_tree().current_scene
	get_tree().root.add_child(ws)
	get_tree().current_scene = ws
	if prev_cur != null and is_instance_valid(prev_cur) and prev_cur != self and prev_cur != ws:
		prev_cur.queue_free()
	await _wait_frames(2)
	await _await_post_draw()
	result["cold_open"] = {
		"load_ms": load_ms,
		"instantiate_ms": instantiate_ms,
		"mount_first_draw_ms": float(Time.get_ticks_usec() - open_t0) / 1000.0 - load_ms - instantiate_ms,
		"total_ms": float(Time.get_ticks_usec() - open_t0) / 1000.0,
		"metrics": _sample_metrics(),
	}

	var order: Array[int] = DroneCatalog.menu_display_order()
	var passes: Array[Dictionary] = []
	for pass_idx in range(1, 3):
		var rows: Array[Dictionary] = []
		var max_ui_frame_ms: float = 0.0
		for idx in order:
			var t0: int = Time.get_ticks_usec()
			ws.call("_load_preview_drone", idx, true)
			await _await_post_draw()
			var switch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			max_ui_frame_ms = maxf(max_ui_frame_ms, switch_ms)
			rows.append({"preset": idx, "switch_ms": switch_ms})
		passes.append({
			"pass": pass_idx,
			"cold": pass_idx == 1,
			"max_switch_ms": max_ui_frame_ms,
			"models": rows,
			"metrics": _sample_metrics(),
		})
	result["preview_switches"] = passes

	Global.drone_preset = 11
	ws.call("_load_preview_drone", 11, true)
	await _await_post_draw()
	var thumb: Object = _as_object(_get_prop(ws, "_thumb_renderer"))
	ws.call("_on_category_selected", "presets")
	var cold_thumbs: Dictionary = await _wait_thumbs(thumb, 60.0)
	result["thumbs_cold"] = cold_thumbs
	var thumb_vp := _as_subviewport(_get_prop(thumb, "_viewport")) if thumb != null else null
	result["thumbs_idle_viewport_disabled"] = thumb_vp == null \
		or thumb_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED

	ws.call("_on_category_selected", "paint")
	await _wait_frames(2)
	var warm_t0: int = Time.get_ticks_usec()
	var warm_pipes: int = _pipelines_total()
	ws.call("_on_category_selected", "presets")
	await _wait_frames(2)
	result["thumbs_warm_ram"] = {
		"duration_ms": float(Time.get_ticks_usec() - warm_t0) / 1000.0,
		"busy": thumb != null and bool(thumb.call("is_busy")),
		"pipelines_delta": _pipelines_total() - warm_pipes,
	}

	var preview := _as_node(_get_prop(ws, "_preview"))
	var applied: Array[Dictionary] = []
	for entry in DESIGN_PRESET_SHOTS:
		var pid: String = str(entry[0])
		var t0: int = Time.get_ticks_usec()
		ws.call("_on_design_preset_selected", pid)
		_freeze_preview_spin(preview)
		await _wait_frames(4)
		await _await_post_draw()
		applied.append({"preset_id": pid, "apply_ms": float(Time.get_ticks_usec() - t0) / 1000.0})
		_save_shot(str(entry[1]))
	result["design_presets"] = applied
	result["idle_90"] = await _measure_frames(90)
	result["gallery"] = await _run_gallery_test()

	var cycles: Array[Dictionary] = []
	var cur_ws: Node = ws
	for c in range(3):
		if cur_ws != null and is_instance_valid(cur_ws):
			cur_ws.queue_free()
		await _wait_frames(6)
		var exit_metrics: Dictionary = _sample_metrics()
		var reopen_t0: int = Time.get_ticks_usec()
		var re_packed := load(WORKSHOP_SCENE) as PackedScene
		var re_ws: Node = re_packed.instantiate() if re_packed != null else null
		if re_ws == null:
			(result["errors"] as Array).append("Workshop reopen failed at cycle %d" % c)
			break
		get_tree().root.add_child(re_ws)
		get_tree().current_scene = re_ws
		await _wait_frames(3)
		await _await_post_draw()
		var warm_open_ms: float = float(Time.get_ticks_usec() - reopen_t0) / 1000.0
		var re_thumb: Object = _as_object(_get_prop(re_ws, "_thumb_renderer"))
		re_ws.call("_on_category_selected", "presets")
		var disk_load: Dictionary = await _wait_thumbs(re_thumb, 60.0)
		cycles.append({
			"cycle": c + 1,
			"exit_metrics": exit_metrics,
			"warm_open_ms": warm_open_ms,
			"presets_disk_cache": disk_load,
			"ram_cache_size": WorkshopThumbnailRenderer._ram_cache.size(),
			"ram_cache_cap": WorkshopThumbnailRenderer.MAX_RAM_THUMBS,
			"ram_cache_within_cap": WorkshopThumbnailRenderer._ram_cache.size() <= WorkshopThumbnailRenderer.MAX_RAM_THUMBS,
		})
		cur_ws = re_ws
	result["exit_reopen_cycles"] = cycles

	if cur_ws != null and is_instance_valid(cur_ws):
		cur_ws.queue_free()
	await _wait_frames(6)
	result["final_cleanup"] = _sample_metrics()
	await _free_current_scene()
	return result


func _freeze_preview_spin(preview: Node) -> void:
	if preview == null or not is_instance_valid(preview):
		return
	var cam: Object = _as_object(preview.call("get_workshop_camera"))
	if cam != null and _has_method(cam, "set_auto_rotate"):
		cam.call("set_auto_rotate", false)
	if _has_method(preview, "set_spin_mode"):
		preview.call("set_spin_mode", 0)


func _run_gallery_test() -> Dictionary:
	var gallery: CanvasLayer = FreestyleGalleryScript.new()
	gallery.set("size_id", 5)
	gallery.set("current", 0)
	var t0: int = Time.get_ticks_usec()
	get_tree().root.add_child(gallery)
	await _wait_frames(4)
	await _await_post_draw()
	var open_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var finishes: Array[Dictionary] = []
	for f in range(5):
		var ft0: int = Time.get_ticks_usec()
		gallery.call("select_finish", f)
		await get_tree().process_frame
		await _await_post_draw()
		finishes.append({"finish": f, "switch_ms": float(Time.get_ticks_usec() - ft0) / 1000.0})
	var sizes: Array[Dictionary] = []
	for sz in [3, 7, 5]:
		var st0: int = Time.get_ticks_usec()
		gallery.call("load_exhibit", sz)
		await get_tree().process_frame
		await _await_post_draw()
		sizes.append({"size": sz, "switch_ms": float(Time.get_ticks_usec() - st0) / 1000.0})
	if _capture_shots:
		gallery.call("load_exhibit", 5)
		gallery.call("select_finish", 0)
		await _wait_frames(3)
		await _await_post_draw()
		_save_shot("gallery_f5_factory.png")
		gallery.call("select_finish", 1)
		await _wait_frames(3)
		await _await_post_draw()
		_save_shot("gallery_f5_galaxy.png")
	gallery.queue_free()
	await _wait_frames(4)
	return {
		"open_ms": open_ms,
		"finishes": finishes,
		"sizes": sizes,
		"metrics": _sample_metrics(),
	}


# ---------------------------------------------------------------------- MAPS
func _run_maps_suite() -> Dictionary:
	var result: Dictionary = {"errors": [], "rounds": []}
	var initial_menu_started: bool = SceneLoader.start_menu_load(MENU_SCENE)
	await _await_loader_finished(initial_menu_started, 60.0)
	await _wait_frames(3)
	for round_idx in range(1, _map_rounds + 1):
		var round_data: Dictionary = {"round": round_idx, "cold": round_idx == 1, "maps": []}
		for desc in MAPS:
			var map_id: String = str(desc["id"])
			var scene_path: String = str(desc["scene"])
			print("[PERF] maps round=%d loading=%s" % [round_idx, map_id])
			Global.play_mode = Global.PlayMode.TRAINING
			Global.combat_training = false
			Global.special_mission = 0
			Global.drone_preset = 11
			var t0: int = Time.get_ticks_usec()
			var started: bool = SceneLoader.start_level_load(scene_path, map_id,
					Global.PlayMode.TRAINING, 1, "RECRUIT", false)
			await _await_loader_finished(started, 60.0)
			await _wait_frames(1)
			await _await_post_draw()
			var first_visible_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			var level := get_tree().current_scene
			var map_row: Dictionary = {
				"map_id": map_id,
				"started": started,
				"first_visible_ms": first_visible_ms,
				"loader_metrics": SceneLoader.get_last_load_metrics(),
				"first_visible_sample": _sample_metrics(),
			}
			if round_idx <= 2 and level != null and is_instance_valid(level):
				var hidden_visuals: Array[Dictionary] = _hide_level_ui_and_drone(level)
				var cam: Camera3D = _create_overview_camera(
						desc["pos"] as Vector3, desc["target"] as Vector3, map_id)
				await _wait_frames(12)
				await _await_post_draw()
				if round_idx == 1:
					_save_shot("map_%s.png" % map_id)
				var step_cb := Callable(self, "_sweep_camera_yaw").bind(cam)
				map_row["steady_120"] = await _measure_frames(120, step_cb)
				map_row["overview_sample"] = _sample_metrics()
				cam.queue_free()
				_restore_level_ui(hidden_visuals)
				await _wait_frames(2)
			(round_data["maps"] as Array).append(map_row)
			var menu_t0: int = Time.get_ticks_usec()
			var menu_started: bool = SceneLoader.start_menu_load(MENU_SCENE)
			await _await_loader_finished(menu_started, 60.0)
			await _wait_frames(10)
			print("[PERF] maps round=%d returned_menu after=%s load_ms=%.1f" % [round_idx, map_id, first_visible_ms])
			(round_data["maps"] as Array).append({
				"map_id": "menu_return",
				"after": map_id,
				"menu_return_ms": float(Time.get_ticks_usec() - menu_t0) / 1000.0,
				"menu_return_metrics": SceneLoader.get_last_load_metrics(),
				"metrics": _sample_metrics(),
			})
		(result["rounds"] as Array).append(round_data)
	await _free_current_scene()
	return result


func _hide_level_ui_and_drone(level: Node) -> Array[Dictionary]:
	var saved: Array[Dictionary] = []
	var drone := _as_node3d(level.get_node_or_null("Drone"))
	if drone != null:
		saved.append({"node": drone, "visible": drone.visible,
			"process_mode": int(drone.process_mode), "restore_process": true})
		drone.process_mode = Node.PROCESS_MODE_DISABLED
		drone.visible = false
	for ch in level.find_children("*", "CanvasLayer", true, false):
		var layer := ch as CanvasLayer
		if layer == null or not is_instance_valid(layer):
			continue
		saved.append({"node": layer, "visible": layer.visible, "process_mode": 0, "restore_process": false})
		layer.visible = false
	for ch in level.find_children("*", "Control", true, false):
		var ctrl := ch as Control
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		saved.append({"node": ctrl, "visible": ctrl.visible, "process_mode": 0, "restore_process": false})
		ctrl.visible = false
	return saved


func _restore_level_ui(saved: Array[Dictionary]) -> void:
	for item in saved:
		var node := _as_node(item.get("node"))
		if node != null and is_instance_valid(node):
			node.set("visible", bool(item.get("visible", true)))
			if bool(item.get("restore_process", false)):
				node.process_mode = int(item.get("process_mode", Node.PROCESS_MODE_INHERIT)) as Node.ProcessMode


func _create_overview_camera(pos: Vector3, target: Vector3, map_id: String) -> Camera3D:
	var cam := Camera3D.new()
	cam.name = "_PerfOverviewCamera"
	cam.fov = 58.0
	cam.near = 0.25
	cam.far = 2800.0
	var gy: float = clampf(FrontlineTerrainScript.height_at(map_id, pos.x, pos.z), -16.0, 250.0)
	var safe_pos: Vector3 = Vector3(pos.x, maxf(pos.y, gy + 6.0), pos.z)
	get_tree().root.add_child(cam)
	cam.current = true
	cam.look_at_from_position(safe_pos, target, Vector3.UP)
	return cam


func _sweep_camera_yaw(frame_idx: int, cam: Camera3D) -> void:
	if cam != null and is_instance_valid(cam):
		cam.rotate_y(sin(float(frame_idx) * 0.08) * 0.002)


# ------------------------------------------------------------------------ FX
func _run_fx_suite() -> Dictionary:
	var result: Dictionary = {"effects": {}, "errors": []}
	_fx_stage = _build_fx_stage()
	var effects: Array[Dictionary] = []

	# 1. LivingWorld rotor downwash dust
	var lw_down: Node3D = LivingWorldScript.new()
	_fx_stage.add_child(lw_down)
	lw_down.call("_build_downwash")
	lw_down.set_process(false)
	var down_particles: Array[GPUParticles3D] = []
	var down_node := _as_node3d(_get_prop(lw_down, "_downwash"))
	if down_node is GPUParticles3D:
		down_node.position = Vector3(0.0, 0.25, 0.0)
		down_particles.append(down_node as GPUParticles3D)
	effects.append({"id": "living_world_downwash", "root": lw_down, "particles": down_particles,
		"meshes": [], "shot": ""})

	# 2. LivingWorld sunlit dust motes
	var lw_motes: Node3D = LivingWorldScript.new()
	_fx_stage.add_child(lw_motes)
	lw_motes.call("_build_dust_motes")
	lw_motes.set_process(false)
	var mote_particles: Array[GPUParticles3D] = []
	var motes_node := _as_node3d(_get_prop(lw_motes, "_dust_motes"))
	if motes_node is GPUParticles3D:
		motes_node.position = Vector3(0.0, 2.2, 0.0)
		mote_particles.append(motes_node as GPUParticles3D)
	effects.append({"id": "living_world_motes", "root": lw_motes, "particles": mote_particles,
		"meshes": [], "shot": ""})

	# 3. WinterSnowSystem snowfall
	var snow: Node3D = WinterSnowScript.new()
	_fx_stage.add_child(snow)
	snow.call("_setup_snow_particles", 1.0)
	snow.set_process(false)
	snow.position = Vector3(0.0, 7.0, 0.0)
	var snow_particles: Array[GPUParticles3D] = []
	for prop in ["_snow_particles", "_snow_far_particles"]:
		var p := _as_node3d(_get_prop(snow, str(prop)))
		if p is GPUParticles3D:
			snow_particles.append(p as GPUParticles3D)
	effects.append({"id": "winter_snow", "root": snow, "particles": snow_particles,
		"meshes": [], "shot": "fx_snow.png"})

	# 4. BigLevel-style weather rain & dust with GradientTexture2D
	var weather_root := Node3D.new()
	weather_root.name = "WeatherRainDust"
	_fx_stage.add_child(weather_root)
	var rain := _make_weather_particles(Color(0.80, 0.88, 0.98, 0.42),
			Vector3(0.08, -1.0, 0.03), 24.0, 1.0, Vector3(13.0, 7.0, 13.0), 420, true)
	var dust := _make_weather_particles(Color(0.72, 0.60, 0.40, 0.35),
			Vector3(1.0, 0.06, 0.2), 5.0, 3.0, Vector3(20.0, 8.0, 20.0), 160, false)
	weather_root.add_child(rain)
	weather_root.add_child(dust)
	rain.position = Vector3(0.0, 6.0, 0.0)
	dust.position = Vector3(0.0, 2.0, 0.0)
	effects.append({"id": "weather_rain_dust", "root": weather_root,
		"particles": [rain, dust], "meshes": [], "shot": ""})

	# 5. OilRig flare flame + Ruins ambient plume
	var plume_root := Node3D.new()
	plume_root.name = "AmbientPlumeFlame"
	_fx_stage.add_child(plume_root)
	var flame_meshes: Array[MeshInstance3D] = []
	for spec in [
		["res://maps/oil_rig/materials/flame_outer.tres", 0.60, 0.30, 12.5, -55.0, -74.0],
		["res://maps/oil_rig/materials/flame.tres", 0.28, 0.14, 10.0, -55.0, -74.0],
	]:
		var mat := load(str(spec[0])) as Material
		var mi := MeshInstance3D.new()
		mi.mesh = _shifted_cylinder(float(spec[1]), float(spec[2]), float(spec[3]),
				Vector3(-float(spec[4]), -float(spec[5]) - float(spec[3]) * 0.5, 0.0))
		mi.material_override = mat
		mi.position = Vector3(float(spec[4]), float(spec[5]) - 0.2, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume_root.add_child(mi)
		flame_meshes.append(mi)
	var plume_shader: Shader = load("res://shaders/ruins_plume_fx.gdshader") as Shader
	if plume_shader != null:
		var plume_mat := ShaderMaterial.new()
		plume_mat.shader = plume_shader
		plume_mat.set_shader_parameter("warm_base_glow", 0.85)
		var smoke := MeshInstance3D.new()
		smoke.mesh = _shifted_cylinder(1.1, 0.35, 7.0, Vector3(0.0, 3.5, 0.0))
		smoke.material_override = plume_mat
		smoke.position = Vector3(0.0, 1.6, -1.4)
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume_root.add_child(smoke)
		flame_meshes.append(smoke)
	effects.append({"id": "ambient_plume_flame", "root": plume_root,
		"particles": [], "meshes": flame_meshes, "shot": "fx_plume_flame.png"})

	for fx in effects:
		result["effects"][str(fx["id"])] = await _test_fx_entry(fx)

	_fx_stage.queue_free()
	_fx_stage = null
	await _wait_frames(4)
	result["cleanup_metrics"] = _sample_metrics()
	return result


func _build_fx_stage() -> Node3D:
	var stage := Node3D.new()
	stage.name = "_PerfFxStage"
	get_tree().root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.42, 0.72)
	sky_mat.sky_horizon_color = Color(0.72, 0.80, 0.88)
	sky_mat.ground_bottom_color = Color(0.24, 0.23, 0.21)
	sky_mat.ground_horizon_color = Color(0.56, 0.56, 0.54)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var world_env := WorldEnvironment.new()
	world_env.name = "FxWorldEnvironment"
	world_env.environment = env
	stage.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.name = "FxSun"
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	stage.add_child(sun)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.30, 0.29, 0.27)
	ground_mat.roughness = 0.95
	ground_mat.metallic = 0.0
	var ground := MeshInstance3D.new()
	ground.name = "FxGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	plane.material = ground_mat
	ground.mesh = plane
	stage.add_child(ground)
	var cam := Camera3D.new()
	cam.name = "FxFixedCamera"
	cam.fov = 55.0
	cam.near = 0.1
	cam.far = 600.0
	stage.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0.0, 6.0, 18.0), Vector3(0.0, 1.5, 0.0), Vector3.UP)
	return stage


func _shifted_cylinder(radius_top: float, radius_bottom: float, height: float,
		offset: Vector3) -> ArrayMesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius_top
	cyl.bottom_radius = radius_bottom
	cyl.height = height
	cyl.radial_segments = 16
	cyl.rings = 8
	var arrays: Array = cyl.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		verts[i] = verts[i] + offset
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_weather_tex(is_rain: bool) -> GradientTexture2D:
	var g := Gradient.new()
	if is_rain:
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.85, 1.0])
		g.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.85), Color(1.0, 1.0, 1.0, 0.45),
			Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.0),
		])
	else:
		g.offsets = PackedFloat32Array([0.0, 0.32, 0.68, 0.92, 1.0])
		g.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 0.85), Color(1.0, 1.0, 1.0, 0.48),
			Color(1.0, 1.0, 1.0, 0.14), Color(1.0, 1.0, 1.0, 0.0),
			Color(1.0, 1.0, 1.0, 0.0),
		])
	var t := GradientTexture2D.new()
	t.width = 16 if is_rain else 64
	t.height = 32 if is_rain else 64
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.95, 0.5)
	t.gradient = g
	return t


func _make_weather_particles(color: Color, direction: Vector3, speed: float,
		size: float, extents: Vector3, amount: int, is_rain: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = 0.85 if is_rain else 3.2
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-80.0, -80.0, -80.0), Vector3(160.0, 160.0, 160.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = direction
	process.spread = 4.0 if is_rain else 18.0
	process.initial_velocity_min = speed * 0.85
	process.initial_velocity_max = speed * 1.15
	process.gravity = Vector3(0.0, -9.8, 0.0) if is_rain else Vector3.ZERO
	process.scale_min = size * 0.85 if is_rain else 0.75
	process.scale_max = size * 1.25 if is_rain else 1.75
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.75, 1.0])
	ramp.colors = PackedColorArray([
		Color(color.r, color.g, color.b, 0.0),
		Color(color.r, color.g, color.b, color.a if is_rain else minf(color.a, 0.22)),
		Color(color.r, color.g, color.b, (color.a * 0.8) if is_rain else minf(color.a * 0.65, 0.16)),
		Color(color.r, color.g, color.b, 0.0),
	])
	var rtex := GradientTexture1D.new()
	rtex.gradient = ramp
	process.color_ramp = rtex
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.025, 0.72) if is_rain else Vector2(1.05, 1.05)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = _make_weather_tex(is_rain)
	material.albedo_color = Color.WHITE
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if is_rain \
		else BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.disable_receive_shadows = true
	quad.material = material
	particles.draw_pass_1 = quad
	particles.emitting = false
	return particles


func _set_fx_active(fx: Dictionary, active: bool) -> void:
	for raw_p in (fx["particles"] as Array):
		var p := raw_p as GPUParticles3D
		if p != null and is_instance_valid(p):
			p.emitting = active
			p.visible = active
	for raw_m in (fx["meshes"] as Array):
		var m := raw_m as MeshInstance3D
		if m != null and is_instance_valid(m):
			m.visible = active


func _test_fx_entry(fx: Dictionary) -> Dictionary:
	_set_fx_active(fx, false)
	await _wait_frames(2)
	var t0: int = Time.get_ticks_usec()
	_set_fx_active(fx, true)
	var first: Dictionary = await _burst_frames(12)
	first["activation_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	_set_fx_active(fx, false)
	await _wait_frames(1)
	var repeat_pipes: int = _pipelines_total()
	var t1: int = Time.get_ticks_usec()
	_set_fx_active(fx, true)
	var repeat: Dictionary = await _burst_frames(12)
	repeat["activation_ms"] = float(Time.get_ticks_usec() - t1) / 1000.0
	var steady: Dictionary = await _measure_frames(60)
	var shot_name: String = str(fx.get("shot", ""))
	if not shot_name.is_empty():
		await _wait_frames(4)
		await _await_post_draw()
		_save_shot(shot_name)
	_set_fx_active(fx, false)
	return {
		"first_activation": first,
		"first_pipelines_delta": first["pipelines_delta"],
		"repeat_playback": repeat,
		"repeat_pipelines_delta": _pipelines_total() - repeat_pipes,
		"steady_60": steady,
	}
