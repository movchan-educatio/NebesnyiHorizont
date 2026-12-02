extends Node
## In-game FPV framing QA for the Uman freestyle quads: loads the real level,
## switches through the 3" / 5" / 7" presets.  The 5"/7" use the tail lens that
## keeps the whole airframe in frame; the 3" cinewhoop uses a nose lens so only
## the front duct rims enter the bottom corners.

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
	_hide_touch_ui()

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
		var tail_expected := bool(DroneCatalog.preset(idx).get("fpv_tail_cam", true))
		var duct_box := _duct_bounds(model)
		print("[FPVSHIP] %-12s cam=%s pitch=%.1f box=%s duct=%s tail=%s expected=%s" %
				[id, cam_local, cam.rotation_degrees.x, box, duct_box,
				str(level.get("_tail_fpv_active")), str(tail_expected)])
		_check(bool(level.get("_tail_fpv_active")) == tail_expected,
				"camera mode matches preset: " + id)
		if tail_expected:
			_check(not box.has_point(cam_local), "camera outside airframe: " + id)
			_check(cam_local.z > box.end.z, "camera behind airframe: " + id)
		else:
			# Cinewhoop nose lens: above the duct rings and ahead of their
			# centres, so only the front rims can enter the lower frame.
			_check(duct_box.size.length() > 0.01, "duct cage is measurable: " + id)
			_check(cam_local.y > duct_box.end.y, "cinewhoop lens sits above the duct cage: " + id)
			_check(cam_local.z < duct_box.get_center().z, "cinewhoop lens sits at the nose: " + id)
			_check(not duct_box.has_point(cam_local), "cinewhoop lens is outside the duct mesh: " + id)
		var visible_props := 0
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi != null and mi.is_visible_in_tree() \
					and String(mi.name).to_lower().contains("prop"):
				visible_props += 1
		_check(visible_props > 0, "props visible in FPV: " + id)
		_hide_touch_ui()
		await _shot("fpv_" + id)

	print("[FPVSHIP] errors=", _errors)
	get_tree().quit(1 if _errors > 0 else 0)


## The mobile touch sticks are huge translucent discs in the middle of the
## frame; hide them so the screenshots show the airframe, not the overlay.
## The level re-enables them during setup, so call this after loading and
## again right before each capture.
func _hide_touch_ui() -> void:
	var touch := get_node_or_null("/root/TouchControls")
	if touch == null:
		return
	if touch.has_method("set_enabled"):
		touch.call("set_enabled", false)
	elif touch is CanvasLayer:
		(touch as CanvasLayer).visible = false
	if touch is CanvasItem:
		(touch as CanvasItem).visible = false


## Bounds of the duct cage in the same space as the FPV camera (the drone
## root), so the cinewhoop check measures the rings rather than the body.
func _duct_bounds(model: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in model.find_children("*duct*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != model:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for s in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := xf * v
				if first:
					box = AABB(p, Vector3.ZERO)
					first = false
				else:
					box = box.expand(p)
	return model.transform * box
