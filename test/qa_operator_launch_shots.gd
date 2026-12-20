extends Node
## Captures 5 high-clarity screenshots of the first-person operator launch flow
## on Mobile renderer (1280x590 iPhone aspect, TOUCH_CONTROLS=1, MOBILE_UI=1):
##   01_operator_holding_grim7.png        - OPERATOR_HOLDING with GRIM-7 + tactical gloved hands + touch UI
##   02_placement_preview_valid.png       - PLACEMENT_PREVIEW (valid flat ground, real PBR preview + sage-white ring)
##   03_quad5_compact_grip_invalid_spot.png - Dynamic AABB grip on compact 5" QUAD-5 + invalid red preview ring
##   04_placing_and_goggles_anim.png      - PLACING_AND_GOGGLES mid-crouch drone placement animation
##   05_fpv_flight_and_relay_marker.png   - FPV_FLIGHT after takeoff looking back at OperatorRelayPack marker

const OUT_DIR := "qa_shots/operator_launch"
const TARGET_SIZE := Vector2i(1280, 590)
const PROMZONA_SCENE := "res://sceneries/PromzonaPlavniLevel.tscn"
const OperatorLaunchScript = preload("res://scripts/util/operator_launch_controller.gd")


func _ready() -> void:
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1")
	OS.set_environment("DRONE_QUALITY", "medium")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	# Keep shots focused on the pure drone + payload without random saved minigun clutter.
	if Global != null:
		Global.menu_settings["drone_weapon"] = "none"

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))
	DisplayServer.window_set_size(TARGET_SIZE)
	get_window().size = TARGET_SIZE
	get_viewport().scaling_3d_scale = 1.0

	await get_tree().process_frame
	await get_tree().process_frame

	await _capture_grim7_sequence()
	await _capture_quad5_invalid_shot()

	print("[OP_SHOTS] ALL 5 SCREENSHOTS SAVED TO ", OUT_DIR)
	get_tree().quit(0)


func _load_combat_level(preset_idx: int) -> Node3D:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.game_mode = Global.GameMode.FREE
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = preset_idx
	Global.menu_settings["operator_first_person_launch"] = true
	DroneCatalog.apply(preset_idx)

	var packed := load(PROMZONA_SCENE) as PackedScene
	var lvl := packed.instantiate() as Node3D
	add_child(lvl)
	for _i in range(60):
		await get_tree().physics_frame
		await get_tree().process_frame
		if lvl.get("is_level_ready") == true:
			break
	DisplayServer.window_set_size(TARGET_SIZE)
	get_window().size = TARGET_SIZE
	get_viewport().scaling_3d_scale = 1.0
	for _i in range(6):
		await get_tree().physics_frame
		await get_tree().process_frame
	return lvl


func _save_shot(filename: String) -> void:
	for _i in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_path := ProjectSettings.globalize_path("res://" + OUT_DIR + "/" + filename)
	var err := img.save_png(abs_path)
	print("[OP_SHOTS] saved ", filename, " size=", img.get_size(), " err=", err)


func _free_level(lvl: Node3D) -> void:
	if lvl != null and is_instance_valid(lvl):
		lvl.queue_free()
	for _i in range(8):
		await get_tree().process_frame


func _capture_grim7_sequence() -> void:
	var lvl := await _load_combat_level(0) # GRIM-7 heavy 8-10" with underbody warhead
	var ctrl := lvl.get_node_or_null("OperatorLaunchController")
	if ctrl == null:
		printerr("[OP_SHOTS] FAIL OperatorLaunchController not found")
		return

	# Shot 1: OPERATOR_HOLDING looking straight forward over the combat valley
	ctrl.set("_pitch", deg_to_rad(-6.0))
	ctrl.set("_target_pitch", deg_to_rad(-6.0))
	for _i in range(8):
		await get_tree().physics_frame
		await get_tree().process_frame
	await _save_shot("01_operator_holding_grim7.png")

	# Shot 2: PLACEMENT_PREVIEW (valid flat ground ~2.1 m ahead)
	ctrl.set("_pitch", deg_to_rad(-34.0))
	ctrl.set("_target_pitch", deg_to_rad(-34.0))
	var op_body := ctrl.get("_operator_body") as Node3D
	var op_pos := op_body.global_position if op_body != null else Vector3.ZERO
	var yaw := float(ctrl.get("_yaw"))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var spot := op_pos + fwd * 2.15
	spot.y = float(ctrl.call("_sample_ground_y", spot.x, spot.z, op_pos.y))
	ctrl.call("force_set_preview_for_qa", spot, Vector3.UP, true, "")
	for _i in range(6):
		await get_tree().process_frame
	# Re-assert valid preview after physics frames so it's perfectly framed
	ctrl.call("force_set_preview_for_qa", spot, Vector3.UP, true, "")
	await _save_shot("02_placement_preview_valid.png")

	# Shot 4: PLACING_AND_GOGGLES mid-animation (operator stepping closer & lowering drone onto pad)
	ctrl.call("force_set_preview_for_qa", spot, Vector3.UP, true, "")
	ctrl.call("begin_placement")
	for _i in range(44):
		ctrl.call("_tick_placing_and_goggles", 0.01)
		if float(ctrl.get("_place_t")) >= 0.44:
			break
	# Pause ticks for exact frame grab
	ctrl.set_physics_process(false)
	await _save_shot("04_placing_and_goggles_anim.png")
	ctrl.set_physics_process(true)

	# Finish transition to FPV_FLIGHT for Shot 5
	for _i in range(80):
		if int(ctrl.call("get_state")) == OperatorLaunchScript.State.FPV_FLIGHT:
			break
		ctrl.call("_tick_placing_and_goggles", 0.02)
	for _i in range(12):
		await get_tree().physics_frame
		await get_tree().process_frame

	# Shot 5: FPV_FLIGHT airborne looking back at the OperatorRelayPack marker on the launch pad
	var drone := lvl.get_node_or_null("Drone") as RigidBody3D
	var pack := lvl.get_node_or_null("OperatorRelayPack") as Node3D
	if drone != null and pack != null:
		drone.freeze = true
		var pack_pos := pack.global_position
		var cam_pos := pack_pos + fwd * 2.4 + Vector3(0.75, 1.35, 0.0)
		drone.global_position = cam_pos
		drone.look_at(pack_pos + Vector3(0.0, 0.50, 0.0), Vector3.UP)
		var fpv_cam := drone.get_node_or_null("FPVCamera") as Camera3D
		if fpv_cam != null:
			fpv_cam.rotation_degrees = Vector3.ZERO
			fpv_cam.fov = 76.0
			fpv_cam.current = true
	await _save_shot("05_fpv_flight_and_relay_marker.png")
	await _free_level(lvl)


func _capture_quad5_invalid_shot() -> void:
	# Shot 3: Compact 5" QUAD-5 dynamic AABB hand grip + invalid steep surface red ring
	var lvl := await _load_combat_level(3) # QUAD-5 compact 5"
	var ctrl := lvl.get_node_or_null("OperatorLaunchController")
	if ctrl == null:
		printerr("[OP_SHOTS] FAIL OperatorLaunchController not found for QUAD-5")
		return
	ctrl.set("_pitch", deg_to_rad(-30.0))
	ctrl.set("_target_pitch", deg_to_rad(-30.0))
	var op_body := ctrl.get("_operator_body") as Node3D
	var op_pos := op_body.global_position if op_body != null else Vector3.ZERO
	var yaw := float(ctrl.get("_yaw"))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var spot := op_pos + fwd * 2.05
	spot.y = float(ctrl.call("_sample_ground_y", spot.x, spot.z, op_pos.y))
	var steep_normal := (Vector3.UP + Vector3(-fwd.x, 0.0, -fwd.z) * 0.72).normalized()
	ctrl.call("force_set_preview_for_qa", spot + Vector3.UP * 0.08, steep_normal, false, "НАДТО КРУТИЙ СХИЛ (36°)")
	# Pause physics so the deterministic invalid preview stays exact for screenshot
	ctrl.set_physics_process(false)
	await _save_shot("03_quad5_compact_grip_invalid_spot.png")
	await _free_level(lvl)
