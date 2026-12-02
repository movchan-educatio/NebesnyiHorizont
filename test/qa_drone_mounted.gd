extends Node
## Visual + logic QA for the drone FPV case where a gun pod replaces the БЧ
## warhead: the full airframe must stay visible, the CCIP/amber reticle must be
## gone, and the runtime battery/camera detail must exist on the airframe.

var _errors := 0
var _dir := ""


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[DRONEQA] PASS ", msg)
	else:
		_errors += 1
		push_error("[DRONEQA] FAIL " + msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _shot(tag: String) -> void:
	await _wait_frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_errors += 1
		push_error("[DRONEQA] no image for " + tag)
		return
	var path := _dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("[DRONEQA] ", path, " size=", img.get_size(), " err=", err)


func _run() -> void:
	_dir = OS.get_environment("DRONE_SHOT_DIR")
	if _dir.is_empty():
		_dir = "user://drone_shots"
	DirAccess.make_dir_recursive_absolute(_dir)

	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = true
	Global.drone_preset = 1  # Grim-7M: has a droppable payload + pod support.
	Global.menu_settings["drone_weapon"] = "shotgun"
	Global.menu_settings["selected_map"] = "promzona_plavni"

	var ps := load("res://sceneries/PromzonaPlavniLevel.tscn") as PackedScene
	var level := ps.instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for _f in range(240):
		await _wait_frames(2)
		if level.get("_hud") != null and level.get("_model_root") != null:
			break
	await _wait_physics(90)

	_check(level.call("_has_mounted_weapon"), "shotgun pod is mounted in FPV")
	var wc: Node = level.get("_weapon_controller")
	_check(wc != null and str(wc.call("get_weapon_id")) == "shotgun",
			"weapon controller reports shotgun")
	var bomb: Variant = level.get("_bomb_sight")
	_check(bomb == null or not (bomb as Control).visible,
			"CCIP / amber bomb reticle is hidden with a pod mounted")

	var model: Node3D = level.get("_model_root")
	_check(model != null and model.visible, "drone model root stays visible")
	var visible_meshes := 0
	var body_meshes := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.visible:
			visible_meshes += 1
			var nm := String(mi.name).to_lower()
			if not nm.contains("prop") and not nm.contains("rotor"):
				body_meshes += 1
	print("[DRONEQA] visible_meshes=", visible_meshes, " body=", body_meshes)
	_check(visible_meshes >= 8 and body_meshes >= 6,
			"airframe body is not cropped to the warhead (%d meshes)" % visible_meshes)
	var mounted := model.get_node_or_null("MountedWeaponVisual")
	_check(mounted != null and mounted.visible, "mounted weapon visual is visible")
	var fpv_cam := level.get_node_or_null("Drone/FPVCamera") as Camera3D
	if fpv_cam != null:
		print("[DRONEQA] fpv_cam pos=", fpv_cam.position, " rot=", fpv_cam.rotation_degrees,
				" desired=", fpv_cam.get_meta("desired_local_pos", Vector3.ZERO))
		print("[DRONEQA] chase=", level.call("_use_chase_fpv", DroneCatalog.preset(Global.drone_preset)))
	var obj5 := model.find_child("Object_5", true, false) as MeshInstance3D
	if obj5 != null:
		print("[DRONEQA] Object_5 visible=", obj5.visible, " parent_vis=", obj5.get_parent().visible)
	print("[DRONEQA] local_box=", DroneCatalog._local_model_bounds(model))

	var rd := model.get_node_or_null("RuntimeDetails")
	_check(rd != null and rd.get_child_count() >= 6,
			"runtime battery / camera / VTX detail exists (%d parts)"
			% (rd.get_child_count() if rd != null else 0))
	_check(rd != null and rd.get_node_or_null("DetailBatteryPack") != null,
			"airframe has a battery pack")
	_check(rd != null and rd.get_node_or_null("DetailCameraLens") != null,
			"airframe has an FPV camera lens")
	var ant_base := rd.get_node_or_null("DetailVtxBase") as MeshInstance3D if rd != null else null
	var ant_rod := rd.get_node_or_null("DetailVtxAntenna") as MeshInstance3D if rd != null else null
	if ant_base != null and ant_rod != null:
		var model_xf: Transform3D = model.global_transform.affine_inverse()
		var bb: AABB = model_xf * ant_base.global_transform * ant_base.get_aabb()
		var rb: AABB = model_xf * ant_rod.global_transform * ant_rod.get_aabb()
		print("[DRONEQA] ant_base=", bb, " ant_rod=", rb)
		_check(rb.position.y <= bb.end.y + 0.002,
				"VTX antenna rod is seated in its base")
		_check(bb.position.y < 0.06, "VTX antenna base sits on the deck")
	var disc := model.find_child("PropBlurDisc", true, false) as MeshInstance3D
	if disc != null:
		# The blur is a radial ArrayMesh that must cover the real swept area;
		# the old CylinderMesh check asserted the opposite (smaller than blades).
		var pivot := disc.get_parent() as Node3D
		var prop := pivot.find_child("propeller_*", true, false) as Node3D if pivot != null else null
		var tip := DronePropellerSystem._blade_tip_radius(pivot, prop)
		var outer := 0.0
		if disc.mesh is ArrayMesh:
			var arrays := disc.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				outer = maxf(outer, sqrt(v.x * v.x + v.z * v.z))
		print("[DRONEQA] blur_disc=", disc.mesh is ArrayMesh,
				" radius=", outer, " blade_radius=", tip, " disc_pos=", disc.position)
		_check(disc.mesh is ArrayMesh, "prop blur disc uses the radial mesh")
		_check(tip > 0.001 and outer >= tip * 0.99 and outer <= tip * 1.08,
				"prop blur disc radius matches the blade tips")

	await _shot("01_fpv_shotgun")

	# Close-up of the airframe for the model-detail report.
	var cam := Camera3D.new()
	cam.name = "QaDroneDetailCam"
	cam.fov = 42.0
	cam.near = 0.02
	level.add_child(cam)
	# Re-evaluate FPV visibility rules with the inspection camera: propellers
	# and the camera pod become visible again for the detail shots.
	level.set("camera", cam)
	level.call("_refresh_model_visibility")
	# Leaving FPV must restore the parts the payload-only crop used to hide.
	var props_back := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var pmi := node as MeshInstance3D
		if pmi != null and pmi.visible \
				and String(pmi.name).to_lower().contains("prop"):
			props_back = true
			break
	_check(props_back, "propellers return in the external / third-person view")
	var mounted_back := model.get_node_or_null("MountedWeaponVisual")
	_check(mounted_back != null and mounted_back.visible,
			"mounted pod stays visible in the external view")
	var box := AABB()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.visible and mi.mesh != null:
			var b: AABB = mi.global_transform * mi.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
	print("[DRONEQA] model_xf=", model.global_transform, " box=", box)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi2 := node as MeshInstance3D
		if mi2 != null and mi2.visible:
			print("[DRONEQA]   visible ", mi2.name, " size=", mi2.get_aabb().size)
	var center := box.get_center() if box.size != Vector3.ZERO else model.global_position
	# The airframe is only ~0.4 m across: park the lens ~0.8 m out so the
	# battery deck, camera and pod fill the frame instead of the landing pad.
	cam.global_position = center + Vector3(0.52, 0.34, 0.56)
	cam.look_at(center, Vector3.UP)
	for c in level.find_children("*", "Camera3D", true, false):
		(c as Camera3D).current = false
	cam.current = true
	await _shot("02_airframe_detail")

	# Third-person from the other side to show the battery deck / VTX.
	cam.global_position = center + Vector3(-0.50, 0.40, -0.62)
	cam.look_at(center, Vector3.UP)
	await _shot("03_airframe_detail_rear")

	print("[DRONEQA] errors=", _errors)
	get_tree().quit(1 if _errors > 0 else 0)
