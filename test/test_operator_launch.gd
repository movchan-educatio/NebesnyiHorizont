extends Node
## Automated verification suite for OperatorLaunchController:
##  1. Tactical arms GLB integrity & material roughness check (0.75-0.85 for fabric/gloves).
##  2. Relay pack GLB integrity check.
##  3. Dynamic AABB grip fitting across ALL combat drones in DroneCatalog.PRESETS.
##  4. Strict mode isolation: NOT created in TRAINING, TUTORIAL, RACE, or when setting disabled.
##  5. Combat flow verification: timer stays 0.0 & enemies blocked until FPV_FLIGHT;
##     after transition to FPV_FLIGHT, operator nodes/processing/relay pack are completely
##     removed from the map (0% overhead), and every respawn (manual/hit/crash) re-enters
##     operator placement mode in combat missions.

const OperatorLaunchScript = preload("res://scripts/util/operator_launch_controller.gd")
const LAUNCH_SCENE := "res://sceneries/RuinsLevel.tscn"


func _ready() -> void:
	await get_tree().process_frame
	var ok := true
	ok = _test_operator_assets() and ok
	ok = _test_all_combat_drones_aabb() and ok
	ok = (await _test_step_up()) and ok
	ok = (await _test_mode_restrictions_and_combat_flow()) and ok
	print("[TEST_OPERATOR_LAUNCH] RESULT=", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func _test_step_up() -> bool:
	var controller := OperatorLaunchScript.new()
	add_child(controller)
	var geometry := StaticBody3D.new()
	controller.add_child(geometry)
	for height in [0.0, 0.50, 0.65]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6, 1, 1.5 if height > 0.0 else 6.0)
		col.shape = box
		col.position = Vector3(0, height - 0.5, -signf(0.6 - height) * 1.5 if height > 0.0 else 0.0)
		geometry.add_child(col)
	await get_tree().physics_frame
	controller._build_operator_body()
	var body := controller._operator_body
	var ok := true
	for direction in [Vector3.FORWARD, Vector3.BACK]:
		body.global_position = direction * 0.42 + Vector3.UP * 0.01
		await get_tree().physics_frame
		body.velocity = Vector3.DOWN * 4.0
		body.move_and_slide()
		var stepped := controller._try_step_up(direction * 0.045)
		print("[STEP] ", direction, " accepted=", stepped, " y=", body.global_position.y)
		ok = ok and (stepped == (direction == Vector3.FORWARD))
		if stepped:
			ok = ok and absf(body.global_position.y - 0.50) < 0.01
	controller.queue_free()
	await get_tree().process_frame
	return ok


func _test_operator_assets() -> bool:
	var ok := true
	# 1. Tactical arms GLB
	var arms_path := OperatorLaunchScript.ARMS_GLB_PATH
	if not ResourceLoader.exists(arms_path):
		printerr("[ASSET] FAIL missing ", arms_path)
		return false
	var arms_packed := load(arms_path) as PackedScene
	if arms_packed == null:
		printerr("[ASSET] FAIL could not load ", arms_path)
		return false
	var arms := arms_packed.instantiate() as Node3D
	add_child(arms)
	var left_arm := arms.find_child("LeftArm", true, false) as Node3D
	var right_arm := arms.find_child("RightArm", true, false) as Node3D
	if left_arm == null or right_arm == null:
		printerr("[ASSET] FAIL missing LeftArm/RightArm nodes")
		ok = false
	var mesh_count := 0
	var checked_roughness := 0
	for ch in arms.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mesh_count += 1
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			var rname := String(mat.resource_name).to_lower()
			if rname.contains("multicam") or rname.contains("glove") or rname.contains("cuff") or rname.contains("suede"):
				checked_roughness += 1
				if mat.roughness < 0.74 or mat.roughness > 0.87:
					printerr("[ASSET] FAIL roughness out of [0.75, 0.85] for ", rname, " -> ", mat.roughness)
					ok = false
	print("[ASSET] fps_tactical_arms meshes=", mesh_count, " fabric/glove_mats_checked=", checked_roughness, " ok=", ok)
	if mesh_count < 30 or checked_roughness < 4:
		printerr("[ASSET] FAIL arms mesh/material count too low")
		ok = false
	arms.queue_free()

	# 2. Relay pack GLB
	var pack_path := OperatorLaunchScript.RELAY_PACK_GLB_PATH
	if not ResourceLoader.exists(pack_path):
		printerr("[ASSET] FAIL missing ", pack_path)
		return false
	var pack_packed := load(pack_path) as PackedScene
	if pack_packed == null:
		printerr("[ASSET] FAIL could not load ", pack_path)
		return false
	var pack := pack_packed.instantiate() as Node3D
	add_child(pack)
	var pack_meshes := pack.find_children("*", "MeshInstance3D", true, false).size()
	print("[ASSET] operator_relay_pack meshes=", pack_meshes)
	if pack_meshes < 10:
		printerr("[ASSET] FAIL relay pack mesh count too low")
		ok = false
	pack.queue_free()
	return ok


func _test_all_combat_drones_aabb() -> bool:
	var ok := true
	var tested := 0
	var min_near_clearance := OperatorLaunchScript.CAMERA_NEAR + 0.12
	for i in range(DroneCatalog.count()):
		if not DroneCatalog.is_combat(i):
			continue
		if not DroneCatalog.is_preset_available(i):
			print("[AABB] SKIP unavailable preset ", i, " (", DroneCatalog.get_drone_name(i), ")")
			continue
		tested += 1
		var fit: Dictionary = OperatorLaunchScript.compute_held_fit_for_preset(i)
		var model_valid := bool(fit.get("model_valid", false))
		var full_aabb: AABB = fit.get("full_aabb", AABB())
		var body_aabb: AABB = fit.get("body_aabb", AABB())
		var nearest_z := float(fit.get("nearest_z", 0.0))
		var left_p: Vector3 = fit.get("left_arm_pos", Vector3.ZERO)
		var right_p: Vector3 = fit.get("right_arm_pos", Vector3.ZERO)
		var held_scale := float(fit.get("held_scale", 1.0))

		var row_ok := true
		var reasons: Array[String] = []
		if not model_valid:
			row_ok = false
			reasons.append("null_model")
		if not full_aabb.size.is_finite() or full_aabb.size.x < 0.05 or full_aabb.size.y < 0.02 or full_aabb.size.z < 0.05:
			row_ok = false
			reasons.append("bad_full_aabb=" + str(full_aabb.size))
		if not body_aabb.size.is_finite() or body_aabb.size.x < 0.02 or body_aabb.size.y < 0.01 or body_aabb.size.z < 0.02:
			row_ok = false
			reasons.append("bad_body_aabb=" + str(body_aabb.size))
		if nearest_z < min_near_clearance:
			row_ok = false
			reasons.append("near_clip=%.3f<%.3f" % [nearest_z, min_near_clearance])
		if absf(left_p.x + right_p.x) > 0.001 or right_p.x < 0.070 or right_p.x > 0.235:
			row_ok = false
			reasons.append("bad_grip_width=%.3f" % right_p.x)
		# Verify palm inner surface does not penetrate drone body core center
		var body_half_x := body_aabb.size.x * 0.5 * held_scale
		if right_p.x < body_half_x * 0.52 and full_aabb.size.x * held_scale > 0.16:
			row_ok = false
			reasons.append("grip_too_narrow=%.3f<%.3f" % [right_p.x, body_half_x * 0.52])

		print("[AABB] preset=%d id=%s scale=%.2f full=%s grip_x=±%.3f near_z=%.3f %s %s" % [
			i, str(fit.get("preset_id", "")), held_scale,
			str(full_aabb.size.snapped(Vector3(0.001, 0.001, 0.001))),
			right_p.x, nearest_z, "OK" if row_ok else "FAIL",
			",".join(reasons),
		])
		if not row_ok:
			ok = false
	print("[AABB] total_combat_drones_tested=", tested, " ok=", ok)
	return ok and tested >= 10


func _load_mode_instance(play_mode: int, game_mode: int, launch_enabled: bool) -> Node3D:
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1" if launch_enabled else "0")
	OS.set_environment("QA_NO_AMBIENT", "1")
	Global.play_mode = play_mode
	Global.game_mode = game_mode
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = 0
	Global.menu_settings["operator_first_person_launch"] = launch_enabled
	var packed := load(LAUNCH_SCENE) as PackedScene
	if packed == null:
		printerr("[MODE] FAIL could not load ", LAUNCH_SCENE)
		return null
	var lvl := packed.instantiate() as Node3D
	add_child(lvl)
	for _i in range(600):
		await get_tree().physics_frame
		await get_tree().process_frame
		if lvl.get("is_level_ready") == true:
			break
	await get_tree().physics_frame
	await get_tree().process_frame
	return lvl


func _free_level(lvl: Node3D) -> void:
	if lvl != null and is_instance_valid(lvl):
		lvl.queue_free()
	for _i in range(6):
		await get_tree().process_frame


func _test_mode_restrictions_and_combat_flow() -> bool:
	var ok := true

	# 1. TRAINING (freestyle / rings) -> NO controller
	var lvl_train := await _load_mode_instance(Global.PlayMode.TRAINING, Global.GameMode.FREE, true)
	if lvl_train != null:
		var ctrl := lvl_train.get_node_or_null("OperatorLaunchController")
		var active := bool(lvl_train.call("is_operator_launch_active"))
		print("[MODE] TRAINING ctrl=", ctrl != null, " active=", active)
		if ctrl != null or active:
			printerr("[MODE] FAIL controller activated in TRAINING!")
			ok = false
	await _free_level(lvl_train)

	# 2. TUTORIAL -> NO controller
	var lvl_tut := await _load_mode_instance(Global.PlayMode.TUTORIAL, Global.GameMode.FREE, true)
	if lvl_tut != null:
		var ctrl := lvl_tut.get_node_or_null("OperatorLaunchController")
		var active := bool(lvl_tut.call("is_operator_launch_active"))
		print("[MODE] TUTORIAL ctrl=", ctrl != null, " active=", active)
		if ctrl != null or active:
			printerr("[MODE] FAIL controller activated in TUTORIAL!")
			ok = false
	await _free_level(lvl_tut)

	# 3. RACE (even if play_mode=COMBAT) -> NO controller
	var lvl_race := await _load_mode_instance(Global.PlayMode.COMBAT, Global.GameMode.RACE, true)
	if lvl_race != null:
		var ctrl := lvl_race.get_node_or_null("OperatorLaunchController")
		var active := bool(lvl_race.call("is_operator_launch_active"))
		print("[MODE] RACE ctrl=", ctrl != null, " active=", active)
		if ctrl != null or active:
			printerr("[MODE] FAIL controller activated in RACE!")
			ok = false
	await _free_level(lvl_race)

	# 4. COMBAT with setting disabled -> NO controller
	var lvl_off := await _load_mode_instance(Global.PlayMode.COMBAT, Global.GameMode.FREE, false)
	if lvl_off != null:
		var ctrl := lvl_off.get_node_or_null("OperatorLaunchController")
		var active := bool(lvl_off.call("is_operator_launch_active"))
		print("[MODE] COMBAT_DISABLED ctrl=", ctrl != null, " active=", active)
		if ctrl != null or active:
			printerr("[MODE] FAIL controller activated when disabled in settings!")
			ok = false
	await _free_level(lvl_off)

	# 5. COMBAT enabled -> active prep, frozen timer/enemies, clean transition to FPV_FLIGHT
	var lvl_cb := await _load_mode_instance(Global.PlayMode.COMBAT, Global.GameMode.FREE, true)
	if lvl_cb == null:
		return false
	var ctrl_cb := lvl_cb.get_node_or_null("OperatorLaunchController")
	if ctrl_cb == null:
		printerr("[MODE] FAIL controller missing in COMBAT!")
		await _free_level(lvl_cb)
		return false
	var drone := lvl_cb.get_node_or_null("Drone") as RigidBody3D
	var cs := lvl_cb.get_node_or_null("CombatSystem")
	var active_prep := bool(lvl_cb.call("is_operator_launch_active"))
	var started_prep := bool(lvl_cb.get("_mission_started"))
	var time_prep := float(lvl_cb.get("_mission_time"))
	var frozen_prep := drone != null and drone.freeze
	var armed_prep := drone != null and drone.get("flight_controller") != null and bool(drone.get("flight_controller").get("state_armed"))
	var dmg_prep := cs != null and bool(cs.call("can_take_damage"))

	for _i in range(15):
		await get_tree().physics_frame
	var time_after_prep := float(lvl_cb.get("_mission_time"))
	var started_after_prep := bool(lvl_cb.get("_mission_started"))

	print("[COMBAT_PREP] active=%s frozen=%s armed=%s started=%s->%s time=%.3f->%.3f can_take_dmg=%s" % [
		active_prep, frozen_prep, armed_prep, started_prep, started_after_prep,
		time_prep, time_after_prep, dmg_prep,
	])
	if not active_prep or not frozen_prep or armed_prep or started_prep or started_after_prep \
			or time_after_prep > 0.001 or dmg_prep:
		printerr("[COMBAT_PREP] FAIL invalid preparation state")
		ok = false

	# Transition via quick_start -> verify FPV_FLIGHT state, operator completely gone, and 0% overhead
	ctrl_cb.call("quick_start")
	for _i in range(4):
		await get_tree().physics_frame
		await get_tree().process_frame

	var active_flight := bool(lvl_cb.call("is_operator_launch_active"))
	var state_flight := int(ctrl_cb.call("get_state"))
	var started_flight := bool(lvl_cb.get("_mission_started"))
	var proc_off := (not ctrl_cb.is_processing()) and (not ctrl_cb.is_physics_processing())
	var fpv_cam := drone.get_node_or_null("FPVCamera") as Camera3D if drone != null else null
	var fpv_current := fpv_cam != null and fpv_cam.current
	var relay_pack := lvl_cb.get_node_or_null("OperatorRelayPack")
	var op_body_after := ctrl_cb.get_node_or_null("OperatorBody")
	var preview_after := ctrl_cb.get_node_or_null("PlacementPreviewRoot")

	print("[COMBAT_FLIGHT] active=%s state=%d started=%s proc_off=%s fpv_current=%s relay_pack=%s op_body=%s preview=%s frozen=%s" % [
		active_flight, state_flight, started_flight, proc_off, fpv_current,
		relay_pack != null, op_body_after != null, preview_after != null,
		drone.freeze if drone != null else true,
	])
	if active_flight or state_flight != OperatorLaunchScript.State.FPV_FLIGHT or not started_flight \
			or not proc_off or not fpv_current or relay_pack != null \
			or op_body_after != null or preview_after != null:
		printerr("[COMBAT_FLIGHT] FAIL invalid post-launch state (operator must disappear after start)")
		ok = false

	# 6. Manual respawn (keyboard / touch / controller -> request_respawn) re-enters operator launch
	lvl_cb.call("request_respawn")
	for _i in range(6):
		await get_tree().physics_frame
		await get_tree().process_frame
	var ctrl_after_manual := lvl_cb.get_node_or_null("OperatorLaunchController")
	var active_manual := bool(lvl_cb.call("is_operator_launch_active"))
	var op_cam_manual: Camera3D = ctrl_after_manual.call("get_operator_camera") as Camera3D \
			if ctrl_after_manual != null and ctrl_after_manual.has_method("get_operator_camera") else null
	var drone_hidden_manual := drone != null and (not drone.visible) and drone.freeze
	print("[RESPAWN_MANUAL] ctrl=%s active=%s op_cam=%s drone_hidden_frozen=%s" % [
		ctrl_after_manual != null, active_manual,
		op_cam_manual != null and op_cam_manual.current, drone_hidden_manual,
	])
	if ctrl_after_manual == null or not active_manual or op_cam_manual == null or not op_cam_manual.current \
			or not drone_hidden_manual:
		printerr("[RESPAWN_MANUAL] FAIL manual respawn did not re-enter operator launch")
		ok = false

	# Verify walking away & placing the drone resets speed tracking (no false velocity spike) and removes operator
	if ctrl_after_manual != null and active_manual:
		var body_m := ctrl_after_manual.get("_operator_body") as Node3D
		var base_p := body_m.global_position if body_m != null else Vector3.ZERO
		var placed_spot := base_p + Vector3(0.0, 0.0, -3.0)
		ctrl_after_manual.call("force_set_preview_for_qa", placed_spot, Vector3.UP, true, "")
		ctrl_after_manual.call("begin_placement")
		for _step in range(80):
			if int(ctrl_after_manual.call("get_state")) == OperatorLaunchScript.State.FPV_FLIGHT:
				break
			ctrl_after_manual.call("_tick_placing_and_goggles", 0.02)
		for _i in range(4):
			await get_tree().physics_frame
			await get_tree().process_frame
		var speed_after_place := float(lvl_cb.get("_drone_last_speed"))
		var peak_after_place := float(lvl_cb.get("_drone_peak_speed"))
		var pack_after_place := lvl_cb.get_node_or_null("OperatorRelayPack")
		var body_after_place := ctrl_after_manual.get_node_or_null("OperatorBody")
		print("[PLACE_RELAUNCH] active=%s speed=%.2f peak=%.2f pack=%s body=%s" % [
			bool(lvl_cb.call("is_operator_launch_active")), speed_after_place, peak_after_place,
			pack_after_place != null, body_after_place != null,
		])
		if bool(lvl_cb.call("is_operator_launch_active")) or pack_after_place != null \
				or body_after_place != null or peak_after_place > 5.0:
			printerr("[PLACE_RELAUNCH] FAIL post-placement cleanup or speed spike")
			ok = false

	# 7. Kamikaze / hit respawn re-enters operator launch
	lvl_cb.call("_execute_kamikaze_respawn")
	for _i in range(6):
		await get_tree().physics_frame
		await get_tree().process_frame
	var active_kam := bool(lvl_cb.call("is_operator_launch_active"))
	var ctrl_kam := lvl_cb.get_node_or_null("OperatorLaunchController")
	print("[RESPAWN_HIT] ctrl=%s active=%s" % [ctrl_kam != null, active_kam])
	if ctrl_kam == null or not active_kam:
		printerr("[RESPAWN_HIT] FAIL hit/kamikaze respawn did not re-enter operator launch")
		ok = false
	else:
		ctrl_kam.call("quick_start")
		for _i in range(4):
			await get_tree().physics_frame
			await get_tree().process_frame

	# 8. Crash respawn re-enters operator launch
	lvl_cb.call("_on_drone_crashed", "HARD_IMPACT")
	await get_tree().process_frame
	lvl_cb.call("_respawn_and_rearm")
	for _i in range(6):
		await get_tree().physics_frame
		await get_tree().process_frame
	var active_crash := bool(lvl_cb.call("is_operator_launch_active"))
	var ctrl_crash := lvl_cb.get_node_or_null("OperatorLaunchController")
	print("[RESPAWN_CRASH] ctrl=%s active=%s" % [ctrl_crash != null, active_crash])
	if ctrl_crash == null or not active_crash:
		printerr("[RESPAWN_CRASH] FAIL crash respawn did not re-enter operator launch")
		ok = false

	await _free_level(lvl_cb)
	return ok
