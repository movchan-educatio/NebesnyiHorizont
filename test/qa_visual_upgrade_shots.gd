extends Node
## Visual + Performance capture suite for all 5 upgraded maps at exact 1280x590 on Mobile Renderer.

const OUT_DIR := "qa_shots/visual_upgrade_rc"
const TARGET_SIZE := Vector2i(1280, 590)

var _cam: Camera3D = null
var _metrics: Dictionary = {"views": {}, "summary": {}}


func _ready() -> void:
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("DRONE_QUALITY", "medium")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("QA_FPS_HUD", "1")
	OS.set_environment("QA_NO_TERRAIN_CACHE", "0")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))
	DisplayServer.window_set_size(TARGET_SIZE)
	get_window().size = TARGET_SIZE
	get_viewport().scaling_3d_scale = 1.0

	var qm := get_node_or_null("/root/QualityManager")
	if qm != null and qm.has_method("apply_preset"):
		qm.call("apply_preset", 1)

	await get_tree().process_frame
	await get_tree().process_frame

	await _capture_promzona()
	await _capture_airport()
	await _capture_ruins()
	await _capture_lis()
	await _capture_oilrig()

	var max_dc := 0
	var max_vram := 0.0
	var min_fps := 9999.0
	for k in _metrics["views"].keys():
		var v: Dictionary = _metrics["views"][k]
		max_dc = maxi(max_dc, int(v.get("draw_calls", 0)))
		max_vram = maxf(max_vram, float(v.get("vram_mb", 0.0)))
		min_fps = minf(min_fps, float(v.get("measured_fps", 999.0)))
	_metrics["summary"] = {
		"resolution": "1280x590",
		"shot_count": _metrics["views"].size(),
		"max_draw_calls": max_dc,
		"max_vram_mb": snappedf(max_vram, 0.1),
		"min_measured_fps": snappedf(min_fps, 0.1),
	}

	var summary_path := ProjectSettings.globalize_path("res://" + OUT_DIR + "/metrics.json")
	var f := FileAccess.open(summary_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_metrics, "  "))
		f.close()
	print("[VUP-SHOTS] SUMMARY=", JSON.stringify(_metrics["summary"]))
	get_tree().quit(0)


func _load_map_level(scene_path: String, map_id: String, play_mode: int = 0) -> Node3D:
	MemoryManager.prepare_for_map_switch(map_id, true)
	Global.menu_settings["selected_map"] = map_id
	Global.play_mode = play_mode
	Global.combat_training = false
	Global.special_mission = 0
	Global.difficulty = Global.Difficulty.OPERATOR
	DroneCatalog.apply(0)

	var packed := load(scene_path) as PackedScene
	if packed == null:
		printerr("[VUP-SHOTS] failed to load ", scene_path)
		return null
	var level := packed.instantiate() as Node3D
	add_child(level)
	for _i in range(30):
		await get_tree().physics_frame
		await get_tree().process_frame
	DisplayServer.window_set_size(TARGET_SIZE)
	get_window().size = TARGET_SIZE
	get_viewport().scaling_3d_scale = 1.0
	return level


func _cleanup_level(level: Node3D) -> void:
	_clear_cam()
	if level != null and is_instance_valid(level):
		level.queue_free()
	for _i in range(6):
		await get_tree().process_frame


func _hide_all_hud(level: Node3D) -> void:
	_hide_touch_only()
	if level != null:
		if level.has_method("_hide_mobile_gameplay_hud"):
			level.call("_hide_mobile_gameplay_hud")
		_hide_layers_recursive(level)


func _hide_layers_recursive(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is CanvasLayer:
		(node as CanvasLayer).visible = false
	for ch in node.get_children():
		_hide_layers_recursive(ch)


func _ensure_hud_visible(level: Node3D) -> void:
	_hide_touch_only()
	if level == null or not is_instance_valid(level):
		return
	for ch in level.get_children():
		if ch is CanvasLayer and not String(ch.name).contains("Pause") and not String(ch.name).contains("Results"):
			(ch as CanvasLayer).visible = true
	var h = level.get("_hud")
	if h is CanvasItem:
		(h as CanvasItem).visible = true
	var fo := level.get_node_or_null("FPVOverlay")
	if fo is CanvasLayer or fo is CanvasItem:
		fo.set("visible", true)


func _hide_touch_only() -> void:
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("set_enabled"):
		tc.call("set_enabled", false)
	if tc is CanvasLayer:
		(tc as CanvasLayer).visible = false


func _set_cam(parent: Node, at: Vector3, look: Vector3, fov: float = 64.0) -> void:
	if _cam == null or not is_instance_valid(_cam):
		_cam = Camera3D.new()
		_cam.near = 0.20
		_cam.far = 3600.0
		parent.add_child(_cam)
	_cam.fov = fov
	_cam.global_position = at
	if at.distance_squared_to(look) > 0.01:
		var up := Vector3.UP
		if absf((look - at).normalized().dot(Vector3.UP)) > 0.99:
			up = Vector3.FORWARD
		_cam.look_at(look, up)
	_cam.current = true
	_cam.make_current()


func _clear_cam() -> void:
	if _cam != null and is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null


func _pick_unobstructed(level: Node3D, target: Vector3, offsets: Array[Vector3]) -> Vector3:
	var space := level.get_world_3d().direct_space_state if level.get_world_3d() != null else null
	if space == null:
		return target + offsets[0]
	for off in offsets:
		var cand := target + off
		var q := PhysicsRayQueryParameters3D.create(cand, target)
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return cand
		var hp := hit.get("position", cand) as Vector3
		if hp.distance_to(target) < 1.8:
			return cand
	return target + offsets[0]


func _find_prop_target(level: Node3D, keywords: Array[String], fallback: Vector3,
		prefer_near: Vector3 = Vector3.ZERO, use_prefer: bool = false, highest_y: bool = false) -> Vector3:
	var best_pt := fallback
	var best_score := -1.0e12 if highest_y else 1.0e12
	for node in level.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.instance_count == 0:
			continue
		var nm := String(mmi.name).to_lower()
		var matched := false
		for kw in keywords:
			if nm.contains(kw):
				matched = true
				break
		if not matched:
			continue
		var count := mini(mmi.multimesh.instance_count, 60)
		for i in range(count):
			var wp := mmi.global_transform * mmi.multimesh.get_instance_transform(i).origin
			if highest_y:
				if wp.y > best_score:
					best_score = wp.y
					best_pt = wp
			else:
				var d := wp.distance_to(prefer_near) if use_prefer else wp.length()
				if d < best_score:
					best_score = d
					best_pt = wp
	return best_pt


func _capture_current_view(tag: String, filename: String, level: Node3D,
		show_hud: bool, wait_frames: int = 12) -> void:
	get_viewport().scaling_3d_scale = 1.0
	if show_hud:
		_ensure_hud_visible(level)
	else:
		_hide_all_hud(level)
	for _i in range(12):
		await get_tree().process_frame
		if show_hud:
			_ensure_hud_visible(level)
		else:
			_hide_all_hud(level)
	var t0 := Time.get_ticks_usec()
	for _i in range(wait_frames):
		await get_tree().process_frame
	await RenderingServer.frame_pre_draw
	if show_hud:
		_ensure_hud_visible(level)
	else:
		_hide_all_hud(level)
	await RenderingServer.frame_post_draw
	var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(wait_frames)
	var measured_fps := 1000.0 / maxf(dt_ms, 0.01)
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var eng_fps := float(Performance.get_monitor(Performance.TIME_FPS))
	var vram_mb := float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
	var tex_vram_mb := float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / (1024.0 * 1024.0)
	var buf_vram_mb := float(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / (1024.0 * 1024.0)
	var static_mem_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)

	var img := get_viewport().get_texture().get_image()
	if img != null:
		if img.get_size() != TARGET_SIZE:
			img.resize(TARGET_SIZE.x, TARGET_SIZE.y, Image.INTERPOLATE_LANCZOS)
		var out_p := ProjectSettings.globalize_path("res://" + OUT_DIR + "/" + filename)
		img.save_png(out_p)
	_metrics["views"][tag] = {
		"file": filename,
		"resolution": "%dx%d" % [img.get_width() if img != null else 0, img.get_height() if img != null else 0],
		"draw_calls": dc,
		"primitives": prims,
		"measured_fps": snappedf(measured_fps, 0.1),
		"engine_fps": snappedf(eng_fps, 0.1),
		"frame_ms": snappedf(dt_ms, 0.01),
		"vram_mb": snappedf(vram_mb, 0.1),
		"tex_vram_mb": snappedf(tex_vram_mb, 0.1),
		"buf_vram_mb": snappedf(buf_vram_mb, 0.1),
		"static_mem_mb": snappedf(static_mem_mb, 0.1),
	}
	print("[VUP-SHOTS] %-28s dc=%4d tris=%7d fps=%5.1f (%.2fms) tex=%.1fMB ram=%.1fMB -> %s" % [
		tag, dc, prims, measured_fps, dt_ms, tex_vram_mb, static_mem_mb, filename
	])


func _fly_fpv_shot(level: Node3D, tag: String, filename: String,
		start_pos: Vector3, look_at_pt: Vector3, speed: float = 16.0) -> void:
	_clear_cam()
	var drone := level.get_node_or_null("Drone") as Drone
	if drone == null:
		return
	drone.visible = true
	drone.freeze = false
	drone.global_position = start_pos
	drone.look_at(look_at_pt, Vector3.UP)
	drone.rotate_object_local(Vector3.FORWARD, 0.10)
	drone.linear_velocity = (look_at_pt - start_pos).normalized() * speed
	drone.angular_velocity = Vector3.ZERO
	if drone.flight_controller != null:
		drone.flight_controller.request_arm(true)
	var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.current = true
		fpv.make_current()
	for _i in range(16):
		await get_tree().physics_frame
		await get_tree().process_frame
	await _capture_current_view(tag, filename, level, true, 10)
	drone.freeze = true
	drone.visible = false


func _capture_promzona() -> void:
	var level := await _load_map_level("res://sceneries/PromzonaPlavniLevel.tscn", "promzona_plavni")
	if level == null:
		return
	# Capture FPV flight with live HUD first before hiding UI layers
	var cont_pt := _find_prop_target(level, ["promzonanorthcontainers", "objectkit_"],
			Vector3(-33.0, 2.0, -122.0), Vector3(-40.0, 2.0, -120.0), true)
	await _fly_fpv_shot(level, "promzona_fpv_hud", "02_promzona_props_fpv.png",
			cont_pt + Vector3(22.0, 11.5, 24.0), cont_pt + Vector3(-12.0, 2.5, -18.0), 15.0)
	# Wide overview
	_set_cam(level, Vector3(-62.0, 26.0, -78.0), Vector3(-28.0, 2.0, -124.0), 62.0)
	await _capture_current_view("promzona_wide", "01_promzona_wide.png", level, false, 12)
	await _cleanup_level(level)


func _capture_airport() -> void:
	var level := await _load_map_level("res://sceneries/AirportLevel.tscn", "airport")
	if level == null:
		return
	var drone := level.get_node_or_null("Drone") as Node3D
	if drone != null:
		drone.visible = false
	# 3. Wide Airport apron, terminal, sky & fog horizon
	_set_cam(level, Vector3(-52.0, 24.0, 146.0), Vector3(16.0, 5.0, 22.0), 62.0)
	await _capture_current_view("airport_wide", "03_airport_wide.png", level, false, 12)
	# 4. Close-up on CC0 covered cars, concrete road barriers & shipping containers
	var prop_pt := _find_prop_target(level, ["airportcars", "airportcontainers"],
			Vector3(0.0, 1.0, 224.0), Vector3(0.0, 1.0, 232.0), true)
	var cpos := _pick_unobstructed(level, prop_pt + Vector3(0.0, 1.2, 0.0), [
		Vector3(6.5, 2.8, 8.0), Vector3(-6.5, 2.8, 8.0), Vector3(0.0, 3.8, 9.5)
	])
	_set_cam(level, cpos, prop_pt + Vector3(0.0, 1.0, 0.0), 54.0)
	await _capture_current_view("airport_props_closeup", "04_airport_props_closeup.png", level, false, 12)
	await _cleanup_level(level)


func _capture_ruins() -> void:
	var level := await _load_map_level("res://sceneries/RuinsLevel.tscn", "ruins")
	if level == null:
		return
	# 6. Dynamic FPV flight with live HUD down the main central Ruins avenue
	await _fly_fpv_shot(level, "ruins_fpv_hud", "06_ruins_fpv_hud.png",
			Vector3(-68.0, 15.0, 108.0), Vector3(12.0, 5.5, -18.0), 17.0)
	# 5. Wide Ruins golden-hour atmosphere + PBR ruins & outer perimeter
	_set_cam(level, Vector3(-92.0, 34.0, 145.0), Vector3(12.0, 6.0, 10.0), 62.0)
	await _capture_current_view("ruins_wide", "05_ruins_wide.png", level, false, 12)
	await _cleanup_level(level)


func _capture_lis() -> void:
	var level := await _load_map_level("res://sceneries/LisLevel.tscn", "lis_forest_freestyle")
	if level == null:
		return
	var drone := level.get_node_or_null("Drone") as Node3D
	if drone != null:
		drone.visible = false
	# 7. Wide Lis forest panorama with new Poly Haven conifer branch cards & normal-mapped floor
	_set_cam(level, Vector3(-135.0, 34.0, 175.0), Vector3(-55.0, 10.0, 10.0), 62.0)
	await _capture_current_view("lis_wide", "07_lis_wide.png", level, false, 12)
	# 8. Close-up on Lis CC0 camp crates/barrels/generator & fir needle foliage on forest floor
	var prop_pt := _find_prop_target(level, ["liscc0_portable_generator", "liscc0_barrel_01"],
			Vector3(-78.0, 9.0, -28.0), Vector3(-78.0, 9.0, -28.0), true)
	var cpos := _pick_unobstructed(level, prop_pt + Vector3(0.0, 0.8, 0.0), [
		Vector3(4.8, 2.0, 5.2), Vector3(-4.8, 2.0, 5.2), Vector3(5.2, 2.2, -4.8)
	])
	_set_cam(level, cpos, prop_pt + Vector3(0.0, 0.6, 0.0), 54.0)
	await _capture_current_view("lis_props_closeup", "08_lis_props_closeup.png", level, false, 12)
	await _cleanup_level(level)


func _capture_oilrig() -> void:
	var level := await _load_map_level("res://sceneries/OilRigLevel.tscn", "oilrig")
	if level == null:
		return
	# 10. Dynamic FPV flight over highest open Oil Rig deck with live HUD & new CC0 deck equipment
	var deck_pt := _find_prop_target(level, ["oilrigdeck_portable_generator", "oilrigdeck_barrel", "oilrigdeck_wooden_crate"],
			Vector3(0.0, 42.0, 0.0), Vector3.ZERO, false, true)
	await _fly_fpv_shot(level, "oilrig_deck_fpv_hud", "10_oilrig_deck_fpv_hud.png",
			deck_pt + Vector3(15.0, 8.5, 18.0), deck_pt + Vector3(0.0, 1.0, 0.0), 14.0)
	# 9. Unobstructed wide marine overview of entire Oil Rig above water & horizon blend
	var wide_target := Vector3(0.0, 75.0, 0.0)
	var wide_pos := Vector3(440.0, 260.0, 490.0)
	_set_cam(level, wide_pos, wide_target, 54.0)
	await _capture_current_view("oilrig_wide", "09_oilrig_wide.png", level, false, 12)
	await _cleanup_level(level)
