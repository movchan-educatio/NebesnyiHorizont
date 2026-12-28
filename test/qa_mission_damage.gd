extends Node
## Run in a fresh, isolated APPDATA under qa_shots (Windows).
## QA_LEVEL=Lis|Ruins|Airport|OilRig, QA_CASES=1-33 (21..33 are OPs).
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
			var outcome: Array = await miss.damage_resolved
			check(not outcome[0] and not outcome[1] and not level._hit_status.visible, "miss")
			var wound := Explosion.spawn(level, p + Vector3.UP * 0.8, 2.0, 1.0)
			wound.direct_target = target
			outcome = await wound.damage_resolved
			check(outcome[0] and not outcome[1] and level._hit_status.text in ["ВРАЖЕНО", "HIT"], "wound HUD")
		else:
			check(Explosion.apply_hit(target, 1.0, Vector3.ZERO) == Explosion.DamageResult.HIT, "wound result")
		check(target.health > 0 and target.health < before and not target.is_destroyed and level._mission_targets_destroyed == count, "wound")
		# Isolate the direct component so a nearby second kill cannot
		# remove the next test subject before its hitbox is checked.
		var blast := Explosion.spawn(level, p + Vector3.UP * 0.8, 0.0, level.WARHEAD_DAMAGE)
		level._payload_drops += 1
		blast.payload_strike = true
		blast.direct_target = target
		await blast.damage_resolved
		count += 1
		check(level._payload_hits == count, "accuracy")
		check(level._hit_status.text.contains("ЗНИЩЕНО") or level._hit_status.text.contains("DESTROYED"), "HUD")
		if Global.special_mission != 10:
			seconds += origin.distance_to(p) / 15.0 + 12.0
		target.take_damage(level.WARHEAD_DAMAGE)
		check(target.health == 0.0 and target.is_destroyed and level._mission_targets_destroyed == count, "credit %s" % target.name)
