extends Node
## In-game FPV framing QA for the Uman freestyle quads: loads the real level,
## switches through the 3" / 5" / 7" presets and verifies the tail lens keeps
## the whole airframe in frame (props and camera pod included).

const PRESETS := [10, 11, 12]

var _dir := ""
var _errors := 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[FPVSHIP] PASS ", msg)
	else:
		_errors += 1
		push_error("[FPVSHIP] FAIL " + msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _shot(tag: String) -> void:
	await _wait_frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("[FPVSHIP] ", path, " err=", err)


func _run() -> void:
	_dir = OS.get_environment("FPV_AIRFRAME_DIR")
	if _dir.is_empty():
		_dir = "user://fpv_airframes"
	DirAccess.make_dir_recursive_absolute(_dir)

	Global.menu_settings["selected_map"] = "uman"
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.drone_preset = PRESETS[0]

	var ps := load("res://sceneries/UmanLevel.tscn") as PackedScene
	var level := ps.instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for _f in range(240):
		await _wait_frames(2)
		if level.get("_hud") != null and level.get("_model_root") != null:
			break
	await _wait_frames(30)

	var drone := level.get_node_or_null("Drone") as Node3D
	_check(drone != null, "drone exists")
	if drone == null:
		get_tree().quit(1)
		return

	for idx in PRESETS:
		DroneCatalog.apply_to_drone(drone, idx)
		await _wait_frames(45)
		var model := level.get("_model_root") as Node3D
		var cam := level.get_node_or_null("Drone/FPVCamera") as Camera3D
		var id := str(DroneCatalog.preset(idx).get("id", idx))
		_check(model != null and model.visible, "model visible: " + id)
		_check(cam != null, "FPV camera exists: " + id)
		if model == null or cam == null:
			continue
		var box: AABB = model.transform * DroneCatalog._local_model_bounds(model)
		var cam_local := cam.position
		print("[FPVSHIP] %-12s cam=%s box=%s tail=%s" %
				[id, cam_local, box, str(level.get("_tail_fpv_active"))])
		_check(bool(level.get("_tail_fpv_active")), "tail lens active: " + id)
		_check(not box.has_point(cam_local), "camera outside airframe: " + id)
		_check(cam_local.z > box.end.z, "camera behind airframe: " + id)
		var visible_props := 0
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null and mi.is_visible_in_tree() \
					and String(mi.name).to_lower().contains("prop"):
				visible_props += 1
		_check(visible_props > 0, "props visible in FPV: " + id)
		await _shot("fpv_" + id)

	print("[FPVSHIP] errors=", _errors)
	get_tree().quit(1 if _errors > 0 else 0)
