extends Node

## Windowed & headless QA verification for:
##   1. Vykhor Jet (chaklun_jet) normal & animated 4-blade rear pusher propeller
##   2. Freestyle mode warhead (БЧ) visibility per drone type with touch БЧ hidden
##   3. Fixed-wing catapult launcher (3D model, all 3 fixed-wing planes, full launch, respawn & switch)

const PropSystem := preload("res://scripts/util/DronePropellerSystem.gd")

var _fails := 0
var _checks := 0
var _shot_dir := ""


func _ready() -> void:
	_shot_dir = OS.get_environment("QA_SHOT_DIR")
	if _shot_dir.is_empty():
		_shot_dir = "user://qa_catapult_prop_freestyle"
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	if DisplayServer.get_name() != "headless":
		get_window().size = Vector2i(1280, 720)
	call_deferred("_run_all")


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("[QA-ALL] PASS: ", msg)
	else:
		_fails += 1
		printerr("[QA-ALL] FAIL: ", msg)


func _save_shot(filename: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_check(false, "Screenshot image valid: " + filename)
		return
	var err := img.save_png(_shot_dir.path_join(filename))
	_check(err == OK, "Saved screenshot " + filename)


func _find_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for c in node.get_children():
		out.append_array(_find_meshes(c))
	return out


func _run_all() -> void:
	await get_tree().process_frame
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("QA_NO_AIRFRAME_LIMIT", "1")

	var saved_preset := Global.drone_preset
	var saved_mode := Global.play_mode
	var saved_training := Global.combat_training
	var saved_settings := Global.menu_settings.duplicate(true)

	Global.menu_settings["language"] = "uk"
	Global.chain_briefing_pending = false

	await _test_chaklun_propeller()
	await _test_freestyle_warheads_and_touch()
	await _test_fixed_wing_catapult()
	await _test_multi_map_corridors()

	OS.unset_environment("MOBILE_UI")
	OS.unset_environment("TOUCH_CONTROLS")
	OS.unset_environment("DRONE_OPERATOR_LAUNCH")
	OS.unset_environment("DRONE_CATAPULT_LAUNCH")
	Global.drone_preset = saved_preset
	Global.play_mode = saved_mode
	Global.combat_training = saved_training
	Global.menu_settings = saved_settings
	Global.save_menu_settings()

	print("[QA-ALL] SUMMARY checks=", _checks, " fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _test_chaklun_propeller() -> void:
	print("--- 1. VYKHOR JET REAR PROPELLER ---")
	var stage := Node3D.new()
	stage.name = "ChaklunPropStage"
	get_tree().root.add_child(stage)

	var env := WorldEnvironment.new()
	var we := Environment.new()
	we.background_mode = Environment.BG_COLOR
	we.background_color = Color(0.11, 0.13, 0.16, 1.0)
	we.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.ambient_light_color = Color(0.55, 0.58, 0.62)
	we.ambient_light_energy = 1.0
	env.environment = we
	stage.add_child(env)

	var key := DirectionalLight3D.new()
	key.light_energy = 2.6
	key.rotation_degrees = Vector3(-32.0, -35.0, 0.0)
	stage.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 1.1
	fill.rotation_degrees = Vector3(18.0, 140.0, 0.0)
	stage.add_child(fill)

	var holder := Node3D.new()
	stage.add_child(holder)
	var model := DroneCatalog.attach_model(holder, 9)
	_check(model != null, "chaklun_jet model attached")
	if model != null:
		var pivots: Array = model.get_meta("prop_pivots", [])
		_check(pivots.size() == 1, "chaklun_jet has 1 animated rear prop pivot (got %d)" % pivots.size())
		var pv: Node3D = pivots[0] as Node3D if not pivots.is_empty() else null
		_check(pv != null and pv.name == "propeller_rear", "chaklun_jet pivot is propeller_rear")
		if pv != null:
			var axis: Vector3 = pv.get_meta("spin_axis", Vector3.ZERO)
			_check(axis.is_equal_approx(Vector3(0.0, 0.0, 1.0)), "chaklun_jet spin_axis is local +Z (got %s)" % str(axis))
			var blades := 0
			var tips := 0
			for mi in _find_meshes(pv):
				var ln := String(mi.name).to_lower()
				if ln.contains("blade"):
					blades += 1
				elif ln.contains("tip") and not ln.contains("spinner"):
					tips += 1
			_check(blades == 4 and tips == 4, "chaklun_jet has 4 blades & 4 tips (%d/%d)" % [blades, tips])
			var blur := pv.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D
			_check(blur != null, "chaklun_jet rear prop has FpvPropBlurDisk")

			var cam := Camera3D.new()
			cam.fov = 38.0
			cam.near = 0.02
			stage.add_child(cam)
			cam.make_current()
			cam.look_at_from_position(Vector3(0.55, 0.28, 1.52), Vector3(0.0, 0.02, 0.72), Vector3.UP)
			await _save_shot("01_chaklun_prop_rest.png")

			var z0 := pv.rotation.z
			var x0 := pv.rotation.x
			var y0 := pv.rotation.y
			DroneCatalog.animate_propellers(model, 0.04, [9000.0, 9000.0, 9000.0, 9000.0])
			_check(absf(pv.rotation.z - z0) > 0.25 and absf(pv.rotation.x - x0) < 0.001 and absf(pv.rotation.y - y0) < 0.001,
					"chaklun_jet rotates purely around +Z (dz=%.3f dx=%.4f dy=%.4f)" % [
						pv.rotation.z - z0, pv.rotation.x - x0, pv.rotation.y - y0])
			PropSystem.update_fpv_prop_blur(model, [9000.0, 9000.0, 9000.0, 9000.0], false)
			await _save_shot("02_chaklun_prop_spin.png")

			cam.look_at_from_position(Vector3(-1.15, 0.65, 1.55), Vector3(0.0, 0.02, 0.05), Vector3.UP)
			await _save_shot("03_chaklun_full_rear34.png")

	var mob_packed := load("res://Assets/Drones/ua_norm/chaklun_jet_mobile.glb") as PackedScene
	_check(mob_packed != null, "chaklun_jet_mobile.glb loads")
	if mob_packed != null:
		var mob_inst := mob_packed.instantiate() as Node3D
		stage.add_child(mob_inst)
		var mob_pv := mob_inst.find_child("propeller_rear", true, false) as Node3D
		_check(mob_pv != null and mob_pv.get_child_count() >= 10,
				"chaklun_jet_mobile.glb preserves propeller_rear & blades (children=%d)" % (mob_pv.get_child_count() if mob_pv else 0))

	stage.queue_free()
	await get_tree().process_frame


func _test_freestyle_warheads_and_touch() -> void:
	print("--- 2. FREESTYLE WARHEAD VISIBILITY & HIDDEN TOUCH BUTTON ---")
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "0")

	var cases := [
		[3, "quad5", true, "04_freestyle_quad5_fpv.png"],
		[0, "grim7", true, "05_freestyle_grim7_fpv.png"],
		[5, "military_fpv", true, "06_freestyle_military_fpv.png"],
		[11, "freestyle_5", false, "07_freestyle_stock5_fpv.png"],
	]
	var packed := load("res://sceneries/RuinsLevel.tscn") as PackedScene
	_check(packed != null, "RuinsLevel.tscn loaded for freestyle test")
	if packed == null:
		return

	for item in cases:
		var idx := int(item[0])
		var pname := str(item[1])
		var expect_wh := bool(item[2])
		var shot := str(item[3])

		Global.drone_preset = idx
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		Global.menu_settings["drone_weapon"] = "none"

		var level := packed.instantiate() as Node3D
		get_tree().root.add_child(level)
		get_tree().current_scene = level
		for _i in range(40):
			await get_tree().process_frame
		await get_tree().create_timer(0.8).timeout

		var fpv := level.get_node_or_null("Drone/FPVCamera") as Camera3D
		if fpv != null:
			fpv.current = true
		if level.has_method("_refresh_model_visibility"):
			level.call("_refresh_model_visibility")
		var model := level.get("_model_root") as Node3D
		_check(model != null and model.visible, "%s freestyle model visible" % pname)

		var wh_vis := 0
		var wh_tot := 0
		var prop_vis := 0
		if model != null:
			var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
			for mi in _find_meshes(model):
				var ln := String(mi.name).to_lower()
				if DroneCatalog.is_warhead_mesh_name(ln, src_glb):
					wh_tot += 1
					if mi.is_visible_in_tree():
						wh_vis += 1
			var pivots = model.get_meta("prop_pivots", [])
			for pv in pivots:
				if pv is Node3D and (pv as Node3D).is_visible_in_tree():
					prop_vis += 1
		if expect_wh:
			_check(wh_tot > 0 and wh_vis > 0, "%s freestyle shows warhead БЧ (%d/%d) & front props (%d)" % [pname, wh_vis, wh_tot, prop_vis])
		else:
			_check(wh_tot == 0 and prop_vis >= 2, "%s pure freestyle has no БЧ (wh=%d) & shows front props (%d)" % [pname, wh_tot, prop_vis])

		_check(level.get("_payload_enabled") == false, "%s freestyle keeps _payload_enabled=false (no detonation)" % pname)
		var tc := get_node_or_null("/root/TouchControls")
		if tc != null:
			var db := tc.get("_drop_button") as Button
			var dbr := tc.get("_drop_button_right") as Button
			_check((db == null or not db.visible) and (dbr == null or not dbr.visible),
					"%s freestyle keeps touch БЧ/СКИД buttons hidden" % pname)

		await _save_shot(shot)
		get_tree().current_scene = null
		level.queue_free()
		for _j in range(4):
			await get_tree().process_frame


func _test_fixed_wing_catapult() -> void:
	print("--- 3. FIXED-WING CATAPULT LAUNCHER ---")
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1")
	OS.set_environment("DRONE_CATAPULT_LAUNCH", "1")

	var packed := load("res://sceneries/RuinsLevel.tscn") as PackedScene
	_check(packed != null, "RuinsLevel.tscn loaded for catapult test")
	if packed == null:
		return

	var fw_cases := [
		[8, "furia", Global.PlayMode.COMBAT, "08_catapult_furia_ready.png"],
		[9, "chaklun_jet", Global.PlayMode.TRAINING, "09_catapult_chaklun_ready.png"],
		[7, "leleka100", Global.PlayMode.COMBAT, "10_catapult_leleka_ready.png"],
	]

	for item in fw_cases:
		var idx := int(item[0])
		var pname := str(item[1])
		var pmode := int(item[2])
		var shot := str(item[3])

		Global.drone_preset = idx
		Global.play_mode = pmode
		Global.combat_training = false
		Global.combat_mission = 1
		Global.difficulty = Global.Difficulty.RECRUIT

		var level := packed.instantiate() as Node3D
		get_tree().root.add_child(level)
		get_tree().current_scene = level
		for _i in range(45):
			await get_tree().process_frame
		await get_tree().create_timer(0.8).timeout

		var op_ctrl := level.get_node_or_null("OperatorLaunchController")
		_check(op_ctrl == null, "%s fixed-wing skips hand-held operator launch" % pname)

		var cat := level.get_node_or_null("FixedWingCatapultController")
		_check(cat != null and bool(level.call("is_catapult_launch_active")),
				"%s catapult controller active on rail" % pname)
		if cat != null and cat.has_method("get_corridor_clear_distance"):
			var clr := float(cat.call("get_corridor_clear_distance"))
			_check(clr >= 85.0, "%s catapult found clear sky launch corridor (%.1f m)" % [pname, clr])

		var drone := level.get_node_or_null("Drone") as Drone
		_check(drone != null and drone.freeze and drone.is_catapult_locked(),
				"%s drone locked cleanly on catapult carriage" % pname)
		if drone != null:
			var nose_up := (-drone.global_transform.basis.z).y
			_check(nose_up > 0.28 and nose_up < 0.42,
					"%s nose pitched ~20 deg up on rail (sin=%.3f)" % [pname, nose_up])

		await _save_shot(shot)

		if idx == 9 and cat != null and drone != null:
			var start_y := drone.global_position.y
			var tc_cat := get_node_or_null("/root/TouchControls")
			var arm_btn := tc_cat.get("_arm_button") as Button if tc_cat != null else null
			_check(arm_btn != null and arm_btn.visible, "ARM button visible on catapult")
			_check(cat.find_child("CatapultLaunchBtn", true, false) == null, "no extra catapult launch button")
			if tc_cat != null:
				tc_cat.call("_on_arm_pressed")
			else:
				cat.call("trigger_launch")
			_check(int(cat.call("get_state")) == 2, "pressing ARM automatically triggers catapult SPOOLING")
			await get_tree().create_timer(0.62).timeout
			await _save_shot("11_catapult_chaklun_midrail.png")
			# Right after the ~1.0s launch sequence, camera must immediately switch to 1st-person FPV
			await get_tree().create_timer(0.55).timeout
			var fpv_now := drone.get_node_or_null("FPVCamera") as Camera3D
			var spd_exit := drone.linear_velocity.length()
			_check(not drone.freeze and not drone.is_catapult_locked() and spd_exit >= 10.0 and spd_exit <= 22.0,
					"chaklun_jet detached smoothly into controlled slow flight (speed=%.1f m/s, vy=%.1f)" % [
						spd_exit, drone.linear_velocity.y])
			_check(fpv_now != null and fpv_now.current and not bool(level.call("is_catapult_launch_active")),
					"chaklun_jet switched immediately to 1st-person FPVCamera after ~1s launch")
			await _save_shot("12_catapult_chaklun_climb.png")

			# Fly hands-free for 0.95s in FPV to prove slow gentle climb & ZERO collisions
			await get_tree().create_timer(0.95).timeout
			var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
			_check(fpv != null and fpv.current and not bool(level.call("is_catapult_launch_active")),
					"chaklun_jet stays cleanly in FPVCamera after launch")
			_check(not cat.is_processing() and not cat.is_physics_processing(),
					"catapult controller has 0% overhead after launch")
			var alt_gain := drone.global_position.y - start_y
			var cruise_spd := drone.linear_velocity.length()
			var prop_states: Array = drone.call("get_propeller_states") if drone.has_method("get_propeller_states") else [0]
			var any_dmg := false
			for st in prop_states:
				if int(st) > 0:
					any_dmg = true
			_check(alt_gain > 3.5 and cruise_spd >= 8.0 and cruise_spd <= 22.0 and not any_dmg and not bool(level.get("_crash_handled_sortie")),
					"chaklun_jet climbed gently obstacle-free (dY=+%.1fm speed=%.1fm/s dmg=%s)" % [
						alt_gain, cruise_spd, str(any_dmg)])
			await _save_shot("13_catapult_chaklun_fpv_flight.png")

			level.call("_respawn_and_rearm")
			await get_tree().create_timer(0.4).timeout
			_check(bool(level.call("is_catapult_launch_active")) and drone.is_catapult_locked(),
					"chaklun_jet respawn re-seats cleanly onto catapult rail")

			level.call("switch_drone_in_mission", 3)
			await get_tree().create_timer(0.4).timeout
			_check(not bool(level.call("is_catapult_launch_active")) and level.get_node_or_null("FixedWingCatapultController") == null,
					"switching to quadcopter removes catapult cleanly")

		get_tree().current_scene = null
		level.queue_free()
		for _j in range(5):
			await get_tree().process_frame


func _test_multi_map_corridors() -> void:
	print("--- 4. MULTI-MAP OBSTACLE-FREE CATAPULT CORRIDORS ---")
	var map_cases := [
		["res://sceneries/BigLevel.tscn", "BigLevel", 9, Global.PlayMode.COMBAT],
		["res://sceneries/AirportLevel.tscn", "AirportLevel", 8, Global.PlayMode.TRAINING],
		["res://sceneries/LisLevel.tscn", "LisLevel", 9, Global.PlayMode.TRAINING],
		["res://sceneries/OilRigLevel.tscn", "OilRigLevel", 7, Global.PlayMode.TRAINING],
	]
	for item in map_cases:
		var path := str(item[0])
		var mname := str(item[1])
		var preset_idx := int(item[2])
		var pmode := int(item[3])
		var packed := load(path) as PackedScene
		_check(packed != null, "%s loaded" % mname)
		if packed == null:
			continue
		Global.drone_preset = preset_idx
		Global.play_mode = pmode
		Global.combat_training = false
		Global.combat_mission = 1
		var level := packed.instantiate() as Node3D
		get_tree().root.add_child(level)
		get_tree().current_scene = level
		for _w in range(90):
			await get_tree().process_frame
			if bool(level.get("is_level_ready")):
				break
		await get_tree().create_timer(0.6).timeout

		var cat := level.get_node_or_null("FixedWingCatapultController")
		var drone := level.get_node_or_null("Drone") as Drone
		_check(cat != null and bool(level.call("is_catapult_launch_active")) and drone != null,
				"%s catapult active on rail" % mname)
		if cat != null and drone != null:
			var clr := float(cat.call("get_corridor_clear_distance"))
			_check(clr >= 85.0, "%s clear sky launch corridor (%.1f m)" % [mname, clr])
			var start_y := drone.global_position.y
			var tc_m := get_node_or_null("/root/TouchControls")
			if tc_m != null:
				tc_m.call("_on_arm_pressed")
			else:
				cat.call("trigger_launch")
			await get_tree().create_timer(2.65).timeout
			var alt_gain := drone.global_position.y - start_y
			var spd := drone.linear_velocity.length()
			var crashed := bool(level.get("_crash_handled_sortie"))
			_check(alt_gain > 3.0 and spd >= 7.0 and spd <= 22.0 and not crashed,
					"%s slow obstacle-free climb (dY=+%.1fm speed=%.1fm/s crashed=%s)" % [
						mname, alt_gain, spd, str(crashed)])

		get_tree().current_scene = null
		level.queue_free()
		for _j in range(5):
			await get_tree().process_frame
