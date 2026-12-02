extends Node
## QA for the on-foot (bodycam) infantry mode.  Reproduces the user's reports:
##  * touch stick "up" must walk FORWARD (it used to walk backwards)
##  * the hamburger (menu) button must open the pause menu, not drop the game
## Usage: godot --headless --path . res://test/qa_fps_bugs.tscn

var _errors := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[FPSQA] PASS ", msg)
	else:
		_errors += 1
		push_error("[FPSQA] FAIL " + msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var tree := get_tree()
	Global.menu_settings["infantry_map"] = OS.get_environment("QA_MAP") if OS.has_environment("QA_MAP") else "promzona_plavni"
	var inf_ps := load("res://sceneries/InfantryDefenseLevel.tscn") as PackedScene
	var inf := inf_ps.instantiate()
	tree.root.add_child(inf)
	tree.current_scene = inf
	for _f in range(120):
		await _wait_frames(2)
		if inf.get("_world_host") != null and inf.get("hud") != null and bool(inf.get("_world_host").get_meta("infantry_world_ready", false)):
			break
	await _wait_physics(40)

	var player: Node3D = inf.get("player")
	var hud: Node = inf.get("hud")
	_check(player != null and hud != null, "level has player + hud")
	var vp: Vector2 = hud.call("_vp_size")

	# ---- 1. touch stick up must go forward -------------------------------
	var start := player.global_position
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var home: Vector2 = hud.call("_pad_home", vp)
	hud.call("_pointer_down", 5, home)
	hud.call("_pointer_move", 5, home + Vector2(0.0, -70.0), Vector2(0.0, -70.0))
	await _wait_physics(60)
	hud.call("_pointer_up", 5)
	var moved := player.global_position - start
	moved.y = 0.0
	var along := moved.dot(fwd)
	print("[FPSQA] stick-up moved=", moved, " along_fwd=", along)
	_check(along > 1.0, "touch stick UP moves the soldier FORWARD (along=%.2f)" % along)

	# ---- 2. menu button opens pause menu --------------------------------
	var mr: Rect2 = hud.call("_menu_rect", vp)
	hud.call("_pointer_down", 6, mr.get_center())
	hud.call("_pointer_up", 6)
	await _wait_frames(4)
	var cur := tree.current_scene
	_check(cur == inf and is_instance_valid(inf), "menu button keeps the level alive (no scene drop)")
	var pause_layer: Variant = inf.get("_pause_layer")
	_check(pause_layer != null and (pause_layer as CanvasLayer).visible and tree.paused, "menu button shows the pause menu")
	inf.call("close_pause_menu")
	await _wait_frames(2)
	_check(not tree.paused, "pause menu closes and unpauses")

	# ---- 3. bodycam layer exists under the touch HUD ---------------------
	var bodycam: Variant = inf.get("bodycam")
	_check(bodycam != null and (bodycam as CanvasLayer).get_node_or_null("BodycamLens") != null,
			"bodycam lens layer is mounted")
	_check(bodycam != null and int((bodycam as CanvasLayer).layer) < int(hud.layer),
			"bodycam renders under the touch HUD controls")

	# ---- 4. lean shifts the head sideways and rolls it -------------------
	var rig: Node = player.get("weapon_rig")
	player.call("set_lean", -1.0)
	await _wait_physics(40)
	var head: Node3D = player.get("head")
	_check(head.position.x < -0.15 and absf(head.rotation.z) > 0.05,
			"lean left offsets + rolls the head (x=%.2f rz=%.2f)" % [head.position.x, head.rotation.z])
	player.call("set_lean", 1.0)
	await _wait_physics(50)
	_check(head.position.x > 0.15 and head.rotation.z < -0.05,
			"lean right mirrors the lean")
	player.call("set_lean", 0.0)
	await _wait_physics(30)

	# ---- 5. field refill restores mags + reserves ------------------------
	player.call("select_weapon", 1)
	await _wait_physics(20)
	player.call("_try_fire")
	await _wait_physics(4)
	var mag_before: int = int((player.get("_mag") as Array)[1])
	player.call("refill_ammo")
	var mag_now: Array = player.get("_mag")
	var res_now: Array = player.get("_reserve")
	_check(mag_before < 30, "rifle consumed a round before refill (mag=%d)" % mag_before)
	_check(int(mag_now[1]) == 30 and int(res_now[1]) >= 120,
			"refill restores rifle magazine + reserve (%d/%d)" % [int(mag_now[1]), int(res_now[1])])

	# ---- 6. reload animation + collimator centring -----------------------
	var ads_off: Vector3 = rig.call("get_ads_offset")
	var glass: Variant = rig.call("_part_center", rig.get("_weapon"), "wp_optic_glass")
	var expect := Vector3(-(glass as Vector3).x, -(glass as Vector3).y, 0.020) if glass is Vector3 else Vector3.ZERO
	print("[FPSQA] ads_offset=", ads_off, " glass=", glass)
	_check(ads_off.distance_to(expect) < 0.004,
			"ADS offset centres the collimator window (err=%.4f)" % ads_off.distance_to(expect))
	_check(rig.get("_weapon").get_node_or_null("CollimatorReticle") != null,
			"optic has a synthetic collimator dot")
	_check(not (rig.get("_reload_parts") as Array).is_empty(),
			"weapon rig found animated reload parts")

	player.call("_try_fire")
	await _wait_physics(30)
	player.call("request_reload")
	await _wait_physics(12)
	var reload_left: float = float(player.get("_reload_left"))
	var rig_t: float = float(rig.get("_reload_t"))
	_check(reload_left > 0.0 and rig_t > 0.02,
			"reload plays a staged animation (t=%.2f left=%.2f)" % [rig_t, reload_left])
	_check(rig.position.y < -0.01 or rig.rotation.x < -0.01,
			"reload visibly dips the weapon")
	await _wait_physics(260)
	_check(float(player.get("_reload_left")) <= 0.0 and int((player.get("_mag") as Array)[1]) == 30,
			"reload completes and refills the magazine")

	# ---- 7. ADS centres the optic and narrows the FOV --------------------
	player.set("ads_active", true)
	await _wait_physics(50)
	var cam: Camera3D = player.get("camera")
	_check(rig.position.distance_to(ads_off) < 0.035 and cam.fov < 66.0,
			"ADS moves the optic to centre + zooms (pos=%s fov=%.1f)" % [rig.position, cam.fov])
	player.set("ads_active", false)
	await _wait_physics(20)

	# ---- 8. falling under the map recovers to safe ground ---------------
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	var ground: float = float(inf.call("_find_ground_y", px, pz))
	player.global_position = Vector3(px, ground - 40.0, pz)
	player.set("velocity", Vector3.ZERO)
	await _wait_physics(40)
	var y_now: float = player.global_position.y
	print("[FPSQA] fall recovery y=%.2f ground=%.2f" % [y_now, ground])
	_check(y_now > ground - 1.5 and is_finite(y_now), "soldier under the map is snapped back to ground")

	# ---- 9. HUD refill/lean controls stay on screen ----------------------
	var lr: Rect2 = hud.call("_lean_rect", vp, 1)
	var ll: Rect2 = hud.call("_lean_rect", vp, -1)
	var fr: Rect2 = hud.call("_refill_rect", vp)
	var vr := Rect2(Vector2.ZERO, vp)
	_check(vr.encloses(lr) and vr.encloses(ll), "lean buttons fit inside the viewport")
	_check((hud.call("_ammo_rect", vp) as Rect2).encloses(fr), "refill control sits inside the ammo panel")

	print("[FPSQA] errors=", _errors)
	tree.quit(1 if _errors > 0 else 0)
