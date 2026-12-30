extends Node
## Run in a fresh, isolated APPDATA under qa_shots (Windows).
## QA_LEVEL=Lis|Ruins|Airport|OilRig, QA_CASES=1-33 (21..33 are OPs).
## QA_LIS_SPAWN=1 checks repeated placement on the forest launch pad.
## DRONE_KILLCAM_TEST=1 checks playback. QA_VEHICLE_ROUNDS=1 tests enemy fire.
## QA_NET_CAPTURE=1 checks capture and respawn, with or without playback.
## QA_REPLAY_FRAMES=1 with a renderer flies one contact strike per run.
## Select a truck in mission 2 with QA_TRUCK=1 or a helicopter in mission 3.
## Exercises real spawners, physics space, damage, goals, debrief and saves.
## The pilot is scripted. This is not a flight-controller or device benchmark.

const MAPS := {"Lis":"lis_forest_freestyle", "Ruins":"ruins", "Airport":"airport", "OilRig":"oilrig"}
var errors := 0
var label := ""
var hp := 0.0
var seconds := 0.0
var count := 0
var scene_name := OS.get_environment("QA_LEVEL")
var level
var drone: Drone
var origin: Vector3


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		print("[FAIL] ", label, " ", message)
		errors += 1


func _run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_shots/") or not MAPS.has(scene_name):
		printerr("QA requires QA_LEVEL and an isolated profile in qa_shots")
		get_tree().quit(2)
		return
	if OS.has_environment("QA_FRAGMENTS"):
		await _check_fragments()
		print("[END] errors=", errors)
		get_tree().quit(0 if errors == 0 else 1)
		return
	var difficulties := OS.get_environment("QA_DIFFICULTY").split(",")
	Global.drone_preset = 3
	Global.chain_briefing_pending = false
	Global.menu_settings["selected_map"] = MAPS[scene_name]
	OS.set_environment("DRONE_MAP", MAPS[scene_name])
	var cases := OS.get_environment("QA_CASES").split("-")
	if cases[0].is_empty():
		cases = "1-33".split("-")
	var packed := load("res://sceneries/%sLevel.tscn" % scene_name) as PackedScene
	for difficulty in difficulties:
		Global.difficulty = int(difficulty)
		await _series(packed, cases)
	if OS.has_environment("QA_MECHANICS"):
		await _mechanics()
	print("[END] errors=", errors)
	get_tree().quit(0 if errors == 0 else 1)


func _series(packed: PackedScene, cases: PackedStringArray) -> void:
	for n in range(int(cases[0]), int(cases[-1]) + 1):
		var only := OS.get_environment("QA_ONLY").split(",", false)
		if not only.is_empty() and str(n) not in only:
			continue
		var previous := errors
		label = "%s D%d %s%02d" % [scene_name, Global.difficulty, "TAC" if n <= 20 else "OP", n if n <= 20 else n - 20]
		if scene_name == "OilRig":
			label = "OilRig LAP"
		print("[START] ", label)
		hp = 0.0
		count = 0
		seconds = 0.0
		Global.play_mode = Global.PlayMode.TRAINING if scene_name == "OilRig" else Global.PlayMode.COMBAT
		Global.special_mission = maxi(0, n - 20)
		Global.combat_mission = n if n <= 20 else 1
		seed(4700 + n + 50 * Global.difficulty)
		if level == null:
			level = packed.instantiate()
			get_tree().root.add_child(level)
			get_tree().current_scene = level
		else:
			_reset_sortie()
		for i in 400:
			if level.is_level_ready:
				break
			await get_tree().process_frame
		check(level.is_level_ready, "load")
		if level.is_operator_launch_active():
			level.force_close_operator_launch()
		get_tree().paused = false
		await get_tree().physics_frame
		await get_tree().physics_frame
		drone = level.get_node("Drone")
		drone.freeze = true
		origin = level.get_node("Respawn").global_position
		level._start_mission()
		if OS.has_environment("QA_LIS_SPAWN"):
			await _check_lis_spawn()
			return
		if OS.has_environment("QA_NET_CAPTURE"):
			await _check_net_capture()
			return
		if OS.has_environment("QA_VEHICLE_ROUNDS"):
			await _check_vehicle_rounds()
			return
		if _capture_frames() or OS.has_environment("QA_CONTACT"):
			await _contact_flight()
			return
		var coins := Progress.coins
		if scene_name == "OilRig":
			_oilrig()
		else:
			await _combat(n)
			if n == 1 and Global.difficulty == 2 and int(OS.get_environment("QA_DIFFICULTY").split(",")[0]) == 2:
				check(Progress.coins > coins, "first reward")
		print("[RESULT] ", label, " ", "PASS" if errors == previous else "FAIL",
				" targets=", count, " hp=", roundi(hp), " seconds=", ceili(seconds),
				" coins=", Progress.coins - coins)
		get_tree().paused = false
		level._mission_started = false
		level._hit_status.hide()
		if scene_name == "OilRig":
			break


## Keep the loaded map and its collision world. Rebuild mission entities
## with production spawners, including all reserved missile waves.
func _reset_sortie() -> void:
	for group in ["escort_convoy", "enemy_kamikaze"]:
		for unit in get_tree().get_nodes_in_group(group):
			if level.is_ancestor_of(unit):
				unit.free()
	for items in [level._vehicles, level._infantry_units, level._aa_guns, level._special_beacons]:
		for unit in items:
			if is_instance_valid(unit):
				unit.free()
		items.clear()
	level._mission_finished = false
	level._special_index = 0
	level._special_zones.clear()
	level._special_extract_active = false
	level._mission_failed = false
	level._mission_phase_active = false
	level._pending_combat_complete = false
	level._results.hide()
	level._hud.show()
	level._score = 0
	level._reinforcement_wave = 0
	level._low_bonus_infantry_count = 0
	drone.global_position = origin
	level._spawn_special_or_campaign()


func _check_lis_spawn() -> void:
	if scene_name != "Lis":
		check(false, "QA_LIS_SPAWN requires QA_LEVEL=Lis")
		return
	var marker := level.get_node("Respawn") as Node3D
	var initial := marker.global_transform
	# Probe both cases: drone away from the pad and already reset onto it.
	drone.global_position = origin + Vector3.UP * 25.0
	for i in 4:
		await get_tree().physics_frame
		await get_tree().physics_frame
		level._place_drone_over_ground()
		check(marker.global_transform.is_equal_approx(initial), "launch marker drift %d" % i)
		check(drone.global_transform.is_equal_approx(initial), "drone drift %d" % i)
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	blocker.add_child(shape)
	level.add_child(blocker)
	blocker.global_position = origin + Vector3.UP * 0.5
	await get_tree().physics_frame
	await get_tree().physics_frame
	var fallback: Vector2 = level._find_lis_spawn()["xz"]
	check(fallback.distance_to(Vector2(origin.x, origin.z)) > 1.0, "obstacle still blocks launch")
	blocker.queue_free()
	print("[SPAWN] initial=", origin, " final=", marker.global_position, " blocked fallback=", fallback)


func _check_small_arms() -> void:
	var rifle_speed := 0.0
	var rifle_damage := 0.0
	var rifle_burst := 0
	var variants := {"assault": AATracer.Round.RIFLE, "heavy": AATracer.Round.MACHINE_GUN,
			"sniper": AATracer.Round.SNIPER, "shotgun": AATracer.Round.BUCKSHOT}
	for weapon in variants:
		var unit := EnemyRifleman.new()
		unit.variant = weapon
		level.add_child(unit)
		unit.set_physics_process(false)
		unit.global_position = drone.global_position + Vector3.BACK * 24.0
		unit._distance = 24.0
		unit._drone = drone
		var first := AATracer.get_active_tracers().size()
		unit._fire()
		var fired := AATracer.get_active_tracers().slice(first)
		check(fired.size() == (7 if weapon == "shotgun" else 1), weapon + " projectile count")
		if weapon == "assault":
			rifle_speed = unit.tracer_speed
			rifle_damage = unit.tracer_damage
			rifle_burst = unit.burst_shots
		elif weapon == "heavy":
			check(unit.burst_shots > rifle_burst, "longer machine gun burst")
		elif weapon == "sniper":
			check(unit.burst_shots == 1 and unit.tracer_speed > rifle_speed
					and unit.tracer_damage > rifle_damage, "single high-calibre round")
		var directions := {}
		for shot: AATracer in fired:
			check(shot.round_type == variants[weapon] and not shot._heavy, weapon + " ammo")
			check(shot.global_position.is_equal_approx(unit._muzzle.global_position), weapon + " origin")
			if weapon == "shotgun":
				check(shot.is_pellet and not shot._glow.visible and shot.life < 1.0, "short range pellet")
				directions[shot.velocity] = true
			else:
				check(shot._round_body.visible and shot._glow.visible, weapon + " visible jacket and tail")
			shot.release_to_pool()
		if weapon == "shotgun":
			check(directions.size() == 7, "independent pellet paths")
		unit.queue_free()


func _check_launchers(combat: CombatSystem) -> void:
	var heli := Vehicle.new()
	heli.kind = Vehicle.Kind.HELI
	heli.hostile = true
	level.add_child(heli)
	heli.set_physics_process(false)
	heli.global_position = drone.global_position + Vector3.BACK * 45.0
	heli._drone = drone
	var left := heli._muzzle_world()
	heli._fire_cd = 0.0
	heli._combat_engage(0.016)
	var launched := get_tree().get_nodes_in_group("aa_tracer").filter(func(n): return n.shooter == heli)
	check(launched.size() == 1, "single helicopter launch")
	for rocket: AATracer in launched:
		check(rocket.round_type == AATracer.Round.ROCKET and rocket._heavy, "helicopter rocket")
		check(rocket.velocity.normalized().dot(rocket.global_position.direction_to(drone.global_position)) > 0.99,
				"helicopter rocket heading")
		check(heli.to_local(left).x * heli.to_local(heli._muzzle_world()).x < 0, "alternate pylons")
		rocket.release_to_pool()
	heli.queue_free()
	var launcher := Vehicle.new()
	launcher.kind = Vehicle.Kind.SAM
	check(launcher._ammo() == AATracer.Round.MISSILE, "SAM missile")
	launcher.variant = "spaag"
	check(launcher._ammo() == AATracer.Round.AUTOCANNON, "gun AA")
	level.add_child(launcher)
	launcher.set_physics_process(false)
	launcher.global_position = drone.global_position + Vector3.BACK * 80.0
	var total := 0.0
	for i in 3:
		var first := AATracer.get_active_tracers().size()
		launcher._fire_at(drone.global_position)
		var fired := AATracer.get_active_tracers().slice(first)
		check(fired.size() == 1 and launcher._fire_cd > 0, "staggered autocannon shot")
		for shot: AATracer in fired:
			total += shot.damage
			shot.release_to_pool()
	check(is_equal_approx(total, launcher.tracer_damage), "autocannon damage per burst")
	launcher.queue_free()

	# Test impact cover independently from the launcher's line-of-sight gate.
	var cover := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	cover.add_child(shape)
	level.add_child(cover)
	cover.global_position = drone.global_position + Vector3.BACK * 1.35
	await get_tree().physics_frame
	var hp_before := combat.drone_health
	var blocked := AATracer.fire_enemy(level, drone.global_position + Vector3.BACK * 4.0,
			Vector3.FORWARD, 100, 10, null, AATracer.Round.ROCKET, drone)
	for i in 10:
		await get_tree().physics_frame
		if blocked._pooled:
			break
	check(blocked._pooled and combat.drone_health == hp_before, "cover stops rocket splash")
	cover.queue_free()
	var flyby := AATracer.fire_enemy(level, drone.global_position + Vector3(0.85, 0, 4),
			Vector3.FORWARD, 96, 10, null, AATracer.Round.MISSILE, drone)
	for i in 15:
		await get_tree().physics_frame
		if flyby._pooled:
			break
	check(flyby._pooled and combat.drone_health < hp_before and combat.drone_health > hp_before - 10.0,
			"SAM proximity damage falls off")


func _check_vehicle_rounds() -> void:
	var combat := level.get_node("CombatSystem") as CombatSystem
	var camera: Camera3D
	if _capture_frames():
		camera = Camera3D.new()
		camera.fov = 46
		level.add_child(camera)
		camera.current = true
		level._hud.hide()
		TouchControls.hide()
	var tank := Vehicle.new()
	tank.kind = Vehicle.Kind.TANK
	level.add_child(tank)
	tank.set_physics_process(false)
	tank.global_position = origin + Vector3.UP * 35.0
	var hull := tank._vehicle_model.find_child("Object_53", true, false) as MeshInstance3D
	check(hull != null and hull.mesh in Vehicle._hull_meshes.values() and not Vehicle._hull_meshes.has(hull.mesh),
			"T-72 fixed barrel removed")
	check(tank._barrel != null and tank._muzzle_world().is_equal_approx(
			tank._barrel.to_global(Vector3.FORWARD * Vehicle.TANK_BARREL_LENGTH)), "single moving muzzle")
	tank._fire_at(tank._muzzle_world() + Vector3.FORWARD * 60.0)
	var shell := AATracer.get_active_tracers().back() as AATracer
	check(shell._heavy and shell.global_position.is_equal_approx(tank._muzzle_world()), "cannon shell origin")
	if camera:
		camera.global_position = tank.global_position + Vector3(24, 10, -8)
		camera.look_at(tank.global_position + Vector3(0, 4, -4))
		await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		_save_frame("shell")
	shell.release_to_pool()
	tank.queue_free()
	await get_tree().process_frame
	var launcher := Vehicle.new()
	launcher.variant = "mlrs"
	launcher.kind = Vehicle.Kind.TRUCK
	launcher.hostile = true
	level.add_child(launcher)
	launcher.set_physics_process(false)
	launcher.global_position = origin + Vector3.UP * 35.0
	check(is_instance_valid(launcher._mlrs_muzzle), "launcher muzzle marker")
	drone.freeze = true
	drone.reset_motion_history()
	drone.global_position = launcher.global_position + Vector3(0, 14, -40)
	drone.linear_velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	drone.flight_controller.state_armed = true
	# The armed signal releases the rigid body. Hold the target at a fixed
	# point for the direct-hit check rather than letting it drop under gravity.
	drone.freeze = true
	combat._grace_was_armed = true
	level._mission_time = 20.0
	combat._grace_timer = 0.0
	launcher._mlrs_cd = 0.0
	var before := combat.drone_health
	var cover := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	cover.add_child(shape)
	level.add_child(cover)
	cover.global_position = launcher._mlrs_muzzle.global_position.lerp(drone.global_position, 0.5)
	await get_tree().physics_frame
	launcher._combat_engage(0.02)
	check(launcher._mlrs_remaining == 0, "cover blocks rocket launch")
	cover.free()
	launcher._combat_engage(0.02)
	launcher._combat_engage(0.18)
	var rockets := get_tree().get_nodes_in_group("mlrs_rocket")
	check(rockets.size() == 1, "single first rocket")
	if not rockets.is_empty():
		var rocket := rockets[0] as AATracer
		check(rocket.velocity.normalized().dot(rocket.global_position.direction_to(drone.global_position)) > 0.999,
				"rocket heading toward current drone")
		if camera:
			camera.global_position = launcher.global_position + Vector3(23, 13, -9)
			camera.look_at(launcher.global_position + Vector3(0, 7, -8))
			await get_tree().create_timer(0.16).timeout
			await RenderingServer.frame_post_draw
			_save_frame("rocket")
		for i in 120:
			if rocket._pooled:
				break
			await get_tree().physics_frame
		check(is_equal_approx(before - combat.drone_health, launcher.tracer_damage), "one rocket damage event")
	_check_small_arms()
	await _check_launchers(combat)
	drone.flight_controller.state_armed = false
	launcher._combat_engage(0.3)
	check(launcher._mlrs_remaining == 0, "salvo stops on disarm")
	var bullet := AATracer.acquire(level, drone.global_position, Vector3.UP, 100, 1, drone,
			Color.WHITE, 1.0, true)
	check(bullet.round_type == AATracer.Round.DEFAULT and not bullet._heavy
			and not bullet.is_pellet and bullet._blast_target == null
			and (not bullet._round_body or not bullet._round_body.visible), "pool resets round")
	bullet.release_to_pool()
	launcher.queue_free()
	if camera:
		camera.queue_free()
	print("[ROUNDS] drone HP ", before, " -> ", combat.drone_health)


func _mechanics() -> void:
	label = "mechanics"
	Global.special_mission = 0
	Global.combat_mission = 1
	_reset_sortie()
	level._start_mission()
	var coins := Progress.coins
	var previous := Global.get_mission_record(1).duplicate(true)
	var cs = level.get_node("CombatSystem")
	var unit = level._infantry_units[0]
	unit.set_physics_process(false)
	var center: Vector3 = unit.global_position + Vector3.UP * 0.8
	var before: float = unit.health
	var edge := Explosion.spawn(level, center + Vector3.UP * 8.1, 8.0, 20.0)
	await edge.damage_resolved
	check(unit.health == before, "outside splash")
	var splash := Explosion.spawn(level, center + Vector3.UP * 4.0, 8.0, 20.0)
	await splash.damage_resolved
	check(is_equal_approx(unit.health, before - 10.0), "linear falloff")
	check(level._mission_targets_destroyed == 0, "wound must not score")
	await _check_tracer(unit, center)
	drone.flight_controller.state_armed = true
	drone._was_airborne = true
	drone.global_position = center + Vector3.UP * 4.0
	check(drone.has_node("WarheadSensor"), "dual sensor")
	level._drop_fpv_payload()
	check(cs.ammo == 0 and cs.drops_count == 1, "dual release")
	level._activate_fpv_payload()
	check(level._payload_drops == 0, "no second warhead after release")
	for i in 100:
		if unit.is_destroyed:
			break
		await get_tree().physics_frame
	check(unit.is_destroyed and level._payload_hits == 1, "physical drop")
	var victim = level._infantry_units[1]
	var killed: int = level._mission_targets_destroyed
	level._reset_fpv_payload()
	cs._on_drone_respawned()
	drone.flight_controller.state_armed = true
	drone._was_airborne = true
	drone.global_position = victim.global_position + Vector3.UP
	check(level.try_strike_warhead_contact(victim, 8.0), "dual contact")
	level.try_strike_warhead_contact(victim, 8.0)
	for i in 8:
		await get_tree().physics_frame
	check(level._payload_drops == 1 and level._payload_hits == 2 and cs.ammo == 0,
			"one charge drops=%d hits=%d ammo=%d" % [level._payload_drops, level._payload_hits, cs.ammo])
	check(victim.is_destroyed and level._mission_targets_destroyed > killed, "contact credit")
	check(level.get_node_or_null("VtxLoss") != null, "contact HUD")
	level._mission_time = Global.get_difficulty_time_limit()
	for i in 100:
		if level._results.visible:
			break
		await get_tree().process_frame
	check(level._mission_failed and level._results.visible, "timeout debrief")
	check(Progress.coins == coins and Global.get_mission_record(1) == previous, "failure reward or unlock")
	get_tree().paused = false
	Global.special_mission = 10
	_reset_sortie()
	level._start_mission()
	for i in level.MISSILE_MAX_LEAKS:
		level._spawn_missile_wave()
		var entry: Dictionary = level._intercept_missiles.pop_back()
		level._missile_leak(entry.vehicle, entry.goal)
	check(level._mission_failed and level._mission_targets_destroyed == 0 and level._results.visible, "leaks")
	get_tree().paused = false
	Global.special_mission = 1
	_reset_sortie()
	level._start_mission()
	level._sortie_airframes_left = 1
	level.consume_sortie_airframe("CRASH")
	level.request_respawn()
	for i in 80:
		if level._mission_finished:
			break
		await get_tree().process_frame
	check(level._mission_finished and level._mission_failed and level._results.visible, "airframes")
	print("[MECHANICS] complete")


func _check_tracer(unit: Node3D, center: Vector3) -> void:
	var cover := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	cover.add_child(col)
	level.add_child(cover)
	# Shoot from above the scaled mobile infantry shape, then from inside it.
	var muzzle := center + Vector3.UP * 15.0
	cover.global_position = center + Vector3.UP * 11.0
	var before: float = unit.health
	for blocked in [true, false]:
		await get_tree().physics_frame
		var ray := PhysicsRayQueryParameters3D.create(muzzle, center, 1)
		var hit := unit.get_world_3d().direct_space_state.intersect_ray(ray)
		check(hit.get("collider") == (cover if blocked else unit), "tracer fixture %s" % hit.get("collider"))
		AATracer.acquire(level, muzzle, Vector3.DOWN, 750.0,
				2.0, drone, Color.WHITE, 1.0, true)
		for i in 6:
			await get_tree().physics_frame
		if blocked:
			check(unit.health == before, "tracer through cover")
			# A rendered frame can contain four physics ticks. Remove the
			# fixture now, before the second shot in the same frame.
			cover.free()
		else:
			check(is_equal_approx(unit.health, before - 2.0) and not unit.is_destroyed, "direct tracer")
	AATracer.acquire(level, unit._collision_node.global_position, Vector3.DOWN, 750.0,
			2.0, drone, Color.WHITE, 1.0, true)
	for i in 3:
		await get_tree().physics_frame
	check(is_equal_approx(unit.health, before - 4.0), "close-range tracer")


func _oilrig() -> void:
	var ordered = level._rig_ordered_indices
	check(ordered.size() == 30, "gate count")
	for idx in ordered:
		level._on_oilrig_gate_entered(drone, idx)
		if count == 0:
			level._rig_lap_start -= 90.0
		count += 1
	check(level._rig_gates_passed.is_empty() and level._rig_best_lap > 0, "lap")
	Global.load_campaign_records()
	check(int(Global.get_training_record("oilrig").get("finishes", 0)) > 0, "lap saved")


func _combat(n: int) -> void:
	var op := Global.special_mission
	check(not level.is_operator_launch_active(), "launch")
	if op in [1, 3, 4, 13]:
		check(not level._special_zones.is_empty(), "zones")
		var prev := origin
		for zone in level._special_zones:
			var pos: Vector3 = zone.pos
			check(_in_bounds(pos, false), "zone bounds")
			seconds += prev.distance_to(pos) / 11.11 + zone.hold + 5.0
			drone.global_position = pos + Vector3.UP * 2.0
			drone.linear_velocity = Vector3.ZERO
			for i in ceili(zone.hold * 10) + 2:
				level._update_special_mission(0.1)
			prev = pos
	elif op in [2, 11]:
		_escort(op)
	elif op == 10:
		var launch := 0.0
		for wave in level.MISSILE_WAVE_COUNTS.size():
			var wait: float = level._intercept_timer
			launch += wait
			level._update_special_mission(wait + 0.01)
			await get_tree().physics_frame
			_check_intercept_window(launch)
			await get_tree().physics_frame
			await _strike_all()
	else:
		if op == 0:
			drone.global_position = level._recon_point
			level._update_mission_phases(3.1)
			check(level._mission_phase == 1, "recon")
			seconds += origin.distance_to(level._recon_point) / 15.0 + 3.1
			drone.global_position = origin
		await _strike_all()
	if op == 0 or op in [5, 6, 7, 8, 9, 10, 12]:
		check(count > 0 and count == level._mission_targets_total, "roster %d/%d" % [count, level._mission_targets_total])
		check(count == level._mission_targets_destroyed, "destroyed %d/%d" % [level._mission_targets_destroyed, count])
		check(level._sortie_airframes_total >= count, "airframes")
		for i in 70:
			if level._mission_finished:
				break
			await get_tree().process_frame
	check(seconds < Global.get_difficulty_time_limit(), "time budget")
	check(level._mission_finished and not level._mission_failed and level._results.visible, "success screen")
	if count > 0:
		check(level._results_stats.text.contains("100%"), "accuracy debrief")
		check(level._results_stats.text.replace(" ", "").contains("%d/%d" % [count, count]), "debrief count")
	Global.load_campaign_records()
	var rec := Global.get_mission_record(n) if op == 0 else Global.get_special_mission_record(op)
	check(rec.completed, "record on disk")
	if op == 0 and n < 20 and OS.get_environment("QA_ONLY").is_empty() and int(OS.get_environment("QA_CASES").split("-")[0]) == 1:
		check(Global.campaign_unlocked_mission() >= n + 1, "next locked")


func _in_bounds(pos: Vector3, air: bool) -> bool:
	var bound: float = level.MAP_AIR_SAFE if air else level.MAP_GROUND_SAFE
	return pos.is_finite() and maxf(absf(pos.x), absf(pos.z)) <= bound + 1.0


func _escort(op: int) -> void:
	var cars := [level._special_convoy]
	if op == 11:
		cars.append(level._special_convoy_b)
	for i in ceili(Global.get_difficulty_time_limit() * 10.0):
		if level._mission_finished:
			return
		for car in cars:
			if not is_instance_valid(car):
				check(false, "missing convoy")
				return
			car._physics_process(0.1)
			if i % 1000 == 0:
				print("[ROUTE] ", label, " ", i, " ", car.global_position, " wp=", car._wp_index, "/", car._waypoints.size(), " goal=", car._waypoints[-1], " speed=", car.move_speed, " step=", car._step)
		drone.global_position = cars[0].global_position + Vector3.UP * 15.0
		level._update_special_mission(0.1)
		seconds += 0.1
	check(false, "convoy stalled")


func _check_intercept_window(launch: float) -> void:
	if level._intercept_missiles.is_empty():
		check(false, "missing missile")
		return
	var entry: Dictionary = level._intercept_missiles.back()
	var missile: Vehicle = entry.vehicle
	var route: Vector3 = entry.goal - entry.start
	check(missile._waypoints[-1].is_equal_approx(entry.goal), "breach waypoint")
	# A fresh quad starts at the pad after the previous interception.
	var ready_at := maxf(launch, seconds) + 4.0
	for i in 1200:
		missile._physics_process(0.1)
		var pos := missile.global_position
		if (pos - entry.start).dot(route) >= route.length_squared() * 0.94:
			break
		var now := launch + (i + 1) * 0.1
		if ready_at + origin.distance_to(pos) / 15.0 <= now:
			seconds = now
			return
	check(false, "intercept window from %s to %s" % [origin, entry.goal])


func _strike_all() -> void:
	var replay: ReconKillCamDirector = level._kill_cam
	var test_replay := OS.has_environment("DRONE_KILLCAM_TEST")
	for target in get_tree().get_nodes_in_group("primary_combat_target"):
		if not level.is_ancestor_of(target) or target.is_destroyed:
			continue
		var p: Vector3 = target.global_position
		var air := target.is_in_group("air_target")
		check(_in_bounds(p, air), "bounds %s" % p)
		var floor_y: float = level._find_ground_y(p.x, p.z)
		check(p.y >= floor_y - 1.0 and (air or p.y < floor_y + 3.0), "ground %s vs %.2f" % [p, floor_y])
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 140, p - Vector3.UP, 1)
		var hit := drone.get_world_3d().direct_space_state.intersect_ray(ray)
		check(hit.get("collider") == target, "approach %s at %s blocked by %s" % [target.name, p, hit.get("collider")])
		check(target.health > 0 and target.collision_layer & 1 and not target.destroyed.get_connections().is_empty(), "hitbox or signal")
		hp += target.health
		var before: float = target.health
		check(before <= level.WARHEAD_DAMAGE, "damage budget")
		target.take_damage(-1.0)
		target.take_damage(0.0)
		check(target.health == before, "invalid damage")
		if count == 0:
			var miss := Explosion.spawn(level, p + Vector3.UP * 200.0, 0.5, 50.0)
			miss.rocket_strike = true
			var outcome: Array = await miss.damage_resolved
			check(not outcome[0] and not outcome[1] and not level._hit_status.visible, "miss")
			check(not replay.is_active(), "no replay on miss")
			var wound := Explosion.spawn(level, p + Vector3.UP * 0.8, 2.0, 1.0)
			wound.rocket_strike = true
			wound.direct_target = target
			outcome = await wound.damage_resolved
			check(outcome[0] and not outcome[1] and level._hit_status.text in ["ВРАЖЕНО", "HIT"], "wound HUD")
			if test_replay:
				check(replay.is_active() and not replay.has_destruction(), "rocket wound replay")
				await _verify_playback(replay)
		else:
			check(Explosion.apply_hit(target, 1.0, Vector3.ZERO) == Explosion.DamageResult.HIT, "wound result")
			check(not replay.is_active(), "no replay for background damage")
		check(target.health > 0 and target.health < before and not target.is_destroyed and level._mission_targets_destroyed == count, "wound")
		# Isolate the direct component so a nearby second kill cannot
		# remove the next test subject before its hitbox is checked.
		var blast := Explosion.spawn(level, p + Vector3.UP * 0.8, 0.0, level.WARHEAD_DAMAGE)
		level._payload_drops += 1
		blast.payload_strike = true
		blast.direct_target = target
		await blast.damage_resolved
		if test_replay:
			check(replay.has_destruction(), "payload destruction replay")
			if level._mission_targets_destroyed == level._mission_targets_total:
				await _verify_playback(replay)
			else:
				replay.cancel()
		count += 1
		check(level._payload_hits == count, "accuracy")
		check(level._hit_status.text.contains("ЗНИЩЕНО") or level._hit_status.text.contains("DESTROYED"), "HUD")
		if Global.special_mission != 10:
			seconds += origin.distance_to(p) / 15.0 + 12.0
		target.take_damage(level.WARHEAD_DAMAGE)
		check(target.health == 0.0 and target.is_destroyed and level._mission_targets_destroyed == count, "credit %s" % target.name)


## Run with a renderer, without a live mission, player, camera or weapon.
func _check_fragments() -> void:
	check(DisplayServer.get_name() != "headless", "requires rendered meshes")
	var stage := Node3D.new()
	add_child(stage)
	for variant in ["assault", "sniper", "heavy", "shotgun", "ew_rifle"]:
		label = variant
		var soldier := EnemyRifleman.new()
		soldier.variant = variant
		stage.add_child(soldier)
		soldier.take_damage(1.0)
		check(soldier._model.visible and not soldier.is_destroyed, "nonlethal hit keeps the model")
		soldier.take_damage(soldier.health)
		check(not soldier._model.visible and soldier.find_children("UniformSection*", "MeshInstance3D", true, false).size() == 7,
				"seven detached sections")
		print("[PARTS] ", variant, " infantry sections=", soldier.find_children("UniformSection*", "MeshInstance3D", true, false).size())
		soldier.queue_free()
		await get_tree().process_frame
	var configs := {}
	for kind in Vehicle.MODEL_PATHS:
		configs[Vehicle.Kind.keys()[kind]] = kind
	for variant in Vehicle.VARIANTS:
		configs[variant] = Vehicle.VARIANTS[variant].kind
	for key in configs:
		label = key
		var vehicle := Vehicle.new()
		vehicle.kind = configs[key]
		if Vehicle.VARIANTS.has(key):
			vehicle.variant = key
		stage.add_child(vehicle)
		vehicle.set_physics_process(false)
		await get_tree().process_frame
		check(vehicle.get_shape_owners().size() >= 2, "compound collision")
		vehicle._detach_wreck_parts(0.0)
		var pieces := vehicle.find_children("WreckSection*", "MeshInstance3D", true, false)
		check(pieces.size() >= 3, "hull split into %d sections" % pieces.size())
		for piece in pieces:
			check(piece.global_transform.is_finite() and piece.is_visible_in_tree(), "visible section")
		print("[PARTS] ", key, " sections=", pieces.size())
		vehicle.queue_free()
		await get_tree().process_frame
	stage.queue_free()


func _check_net_capture() -> void:
	var cs: CombatSystem = level.get_node("CombatSystem")
	var replay: ReconKillCamDirector = level._kill_cam
	var reserve: int = level._sortie_airframes_left
	var source := StaticBody3D.new()
	level.add_child(source)
	drone.global_position = origin + Vector3.UP * 25.0
	drone.reset_motion_history()
	drone.reset_physics_interpolation()
	drone.flight_controller.state_armed = true
	drone.freeze = true
	level._mission_time = 6.0
	cs._grace_was_armed = true
	cs._grace_timer = 0.0
	replay.reset_history()
	var start := drone.global_position - drone.global_basis.z * 22.0
	check(preload("res://combat/capture_net.gd").launch(source, drone, start, cs), "net launch")
	# Hold a steady hover until the net is close, then let the drone fall.
	await get_tree().create_timer(0.6, false, true).timeout
	drone.freeze = false
	await get_tree().create_timer(0.45, false, true).timeout
	check(cs._lost and cs.drone_health == 0.0 and not drone.flight_controller.state_armed, "capture at full HP")
	check(drone.has_node("CaptureNet"), "net attached")
	check(level._sortie_airframes_left == reserve - 1, "one airframe lost")
	if replay.is_processing():
		check(replay.is_net_capture() and replay._hit_time > 0.0, "replay includes approach")
		if replay.is_net_capture():
			replay.trigger(true, source)
			check(replay.is_net_capture(), "late hit cannot replace capture")
			await _verify_playback(replay)
	var deadline := Time.get_ticks_msec() + 5000
	while cs._lost and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await get_tree().process_frame
	check(not cs._lost and cs.drone_health == cs.drone_max_health, "health restored")
	check(not drone.has_node("CaptureNet") and drone.global_position.distance_to(origin) < 5.0, "clean respawn")
	check(level._sortie_airframes_left == reserve - 1, "no duplicate loss")
	print("[NET] ", label, " errors=", errors)


func _capture_frames() -> bool:
	return OS.has_environment("QA_REPLAY_FRAMES") and DisplayServer.get_name() != "headless"


func _save_frame(stem: String) -> void:
	var folder := "res://qa_shots/impact_probe/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	check(get_viewport().get_texture().get_image().save_jpg(folder + stem + ".jpg", 0.94) == OK, "frame export")


## One continuous flight. Only the game's own contact sensor / swept test
## can detonate the charge. Never spawn a blast or reposition a flying pilot.
func _contact_flight() -> void:
	var target: Node3D
	for node in get_tree().get_nodes_in_group("primary_combat_target"):
		if OS.has_environment("QA_TRUCK") and not (node is Vehicle and node.kind == Vehicle.Kind.TRUCK):
			continue
		target = node
		break
	check(is_instance_valid(target), "contact target")
	if not target:
		return
	var heli: bool = target is Vehicle and target.kind == Vehicle.Kind.HELI
	var height := 5.5 if heli else (3.2 if target is Vehicle else 1.55)
	var camera := drone.get_node("FPVCamera") as Camera3D
	camera.current = true
	var aim := target.global_position + Vector3.UP * height
	var side := target.global_basis.x.normalized()
	var offset := (side + Vector3.UP * (0.04 if heli else 0.30)).normalized() * 56.0
	drone.global_position = aim + offset
	drone.look_at(aim)
	drone.reset_motion_history()
	drone.reset_physics_interpolation()
	level._kill_cam.reset_history()
	var sensor := drone.get_node("WarheadSensor") as Area3D
	var contacts: Array[Node] = []
	sensor.body_entered.connect(func(body: Node): contacts.append(body))
	drone.body_entered.connect(func(body: Node): contacts.append(body))
	# The physics sweep can stop the nose just outside the hull before
	# either entered signal. Independently probe the final swept step.
	var probe := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	probe.shape = sphere
	probe.collision_mask = 1
	probe.exclude = [drone.get_rid()]
	await get_tree().physics_frame
	drone.flight_controller.state_armed = true
	drone.freeze = false
	var pivots: Array = drone.get_node("DroneModel").get_meta("prop_pivots", [])
	var turned := false
	var previous_basis := Basis.IDENTITY
	var previous := target.global_position
	var largest_step := 0.0
	var max_target_speed := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var had_exterior := false
	var pilot_step := 0.0
	for frame in range(Engine.physics_ticks_per_second * 9):
		if level._payload_dropped or target.get("is_destroyed") == true:
			break
		var step := target.global_position.distance_to(previous)
		largest_step = maxf(largest_step, step)
		max_target_speed = maxf(max_target_speed, step / dt)
		previous = target.global_position
		aim = target.global_position + Vector3.UP * height
		var direction := drone.global_position.direction_to(aim)
		var velocity := direction * 21.0
		drone._was_airborne = true
		drone.linear_velocity = velocity
		level._drone_last_speed = velocity.length()
		drone.look_at(aim)
		var before := drone.global_position
		probe.transform = Transform3D(drone.global_basis, before + velocity * dt)
		for hit in drone.get_world_3d().direct_space_state.intersect_shape(probe):
			if hit.collider == target and not contacts.has(target):
				contacts.append(target)
				break
		for motor in drone.motors:
			motor.rpm = 8000.0
		if not pivots.is_empty():
			var pivot := pivots[0] as Node3D
			if previous_basis != Basis.IDENTITY and not pivot.basis.is_equal_approx(previous_basis):
				turned = true
			previous_basis = pivot.basis
		had_exterior = had_exterior or not level._kill_cam._exterior.is_empty()
		await get_tree().physics_frame
		pilot_step = maxf(pilot_step, before.distance_to(drone.global_position))
	print("[CONTACT] ", target.name, " bodies=", contacts, " max step=", largest_step,
			" max speed=", max_target_speed, " max pilot step=", pilot_step,
			" separation=", drone.global_position.distance_to(aim))
	check(pilot_step < 21.0 * dt * 2.1, "no pilot teleportation")
	if _capture_frames():
		check(turned and had_exterior, "rotating complete drone")
	if target is Vehicle:
		check(max_target_speed <= maxf(8.0, target.move_speed * 1.5) + 0.3, "no close-range jumps")
	check(level._payload_dropped and contacts.has(target), "target contact precedes blast")
	for frame in 10:
		if level._kill_cam.is_active():
			break
		await get_tree().process_frame
	check(level._kill_cam.has_destruction(), "contact starts destruction replay")
	if level._kill_cam.is_active():
		await _verify_playback(level._kill_cam)
		if _capture_frames() and target is Vehicle and target.kind == Vehicle.Kind.TRUCK:
			check(target.has_node("WreckSection0"), "truck separates into frame and upper panels")


func _verify_playback(replay: ReconKillCamDirector) -> void:
	var deadline := Time.get_ticks_msec() + 19000
	var falling := replay._following_fall
	var subject := replay._target
	var start_y := subject.global_position.y if is_instance_valid(subject) else 0.0
	while replay.is_active() and not replay._playing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	check(replay._playing and get_tree().paused, "playback pauses world")
	if falling and is_instance_valid(subject) and subject is Vehicle:
		print("[FALL] ", start_y, " -> ", subject.global_position.y, " ground=", subject._crash_ground_y)
		check(not subject._crash_falling and subject.global_position.y < start_y, "complete descent before replay")
	var mission_time: float = level._mission_time
	var score: int = level._score
	var hits: int = level._payload_hits
	var start := Time.get_ticks_msec()
	var ended := [0]
	replay.kill_cam_finished.connect(func(): ended[0] = Time.get_ticks_msec(), CONNECT_ONE_SHOT)
	var samples := [0.7, 2.2, 2.55, 3.15, 3.55, 3.88]
	if falling:
		samples = [0.35, 0.87, 1.25, 2.35, 3.14, 3.85]
	if not replay.has_destruction():
		samples = [0.7, 0.76, 2.35, 2.68, 3.25, 3.88]
	if replay.is_net_capture():
		samples = [0.88, 1.55, 1.95, 2.3, 2.85, 3.7]
		var net := drone.get_node_or_null("CaptureNet") as MeshInstance3D
		check(net != null and net.get_blend_shape_count() == 2 and
				is_equal_approx(net.get_blend_shape_value(1), 1.0), "net fully closed before playback")
	var index := 0
	while replay.is_active() and Time.get_ticks_msec() < deadline:
		if _capture_frames() and index < samples.size() and replay._elapsed > samples[index]:
			await RenderingServer.frame_post_draw
			var prefix := "net_capture" if replay.is_net_capture() else "contact"
			_save_frame("%s%d_%d" % [prefix, Global.combat_mission, index])
			index += 1
		await get_tree().process_frame
	var duration := int(ended[0]) - start
	check(absi(duration - 4000) < 200, "playback duration %d ms" % duration)
	check(not get_tree().paused and not replay.is_active(), "automatic resume")
	check(is_equal_approx(level._mission_time, mission_time) and not level._mission_finished, "mission waits")
	check(level._score == score and level._payload_hits == hits, "no duplicate score or accuracy")
	print("[PLAYBACK] ", label, " duration=", duration, "ms score=", score, " hits=", hits)
