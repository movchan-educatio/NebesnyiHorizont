extends Node

## Run one authored map per process to stay within mobile memory budgets.
## godot --headless res://test/qa_drop_maps.tscn -- AirportLevel
const MAPS := ["AirportLevel", "RuinsLevel", "OilRigLevel", "LisLevel"]
const Builder = preload("res://GUI/DroneBuilder.gd")
var failures := 0
var cases := 0

class Target extends Node3D:
	var health := 100.0


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", Global.drone_preset, " ", label)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var map := args[0] if args.size() else "AirportLevel"
	if map not in MAPS:
		get_tree().quit(2)
		return
	var freestyle := map == "OilRigLevel"
	Global.play_mode = Global.PlayMode.TRAINING if freestyle else Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.combat_training = false
	Global.chain_briefing_pending = false
	Global.menu_settings["operator_first_person_launch"] = false
	Global.menu_settings["drone_weapon"] = "none"
	DroneCatalog.custom_presets.clear()
	var presets: Array[int] = []
	for i in DroneCatalog.count():
		if DroneCatalog.preset(i).get("has_drop", false):
			presets.append(i)
	Global.drone_preset = presets[0]
	var scene := load("res://sceneries/%s.tscn" % map) as PackedScene
	var level := scene.instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	if not level.is_level_ready:
		await level.level_load_completed
	await get_tree().process_frame
	if not freestyle:
		_check(is_instance_valid(level._bomb_sight), "initial sight")
	for i in presets:
		await _check_preset(level, i, freestyle)
	var builder := Builder.new()
	builder._load_database()
	builder._current_build.payload = "payload_drop_vog"
	builder._apply_to_catalog()
	builder.free()
	var slot := DroneCatalog.custom_preset_index()
	_check(DroneCatalog.preset(slot).get("is_builder_custom", false), "builder preset")
	await _check_preset(level, slot, freestyle)
	if freestyle:
		_finish(map)
		return
	_check(level.switch_drone_in_mission(0), "switch to warhead")
	_check(not level._bomb_sight.visible and not TouchControls._drop_locked, "stale lock")
	_check(TouchControls._touch_payload_action() == "activate_payload", "warhead action")
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = true
	_sync_touch()
	_check(TouchControls._drop_button.visible and _border(TouchControls._drop_button) == BombSight.VoltThemeScript.YELLOW, "training warhead")
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.menu_settings["drone_weapon"] = "mg"
	_check(level.switch_drone_in_mission(presets[0]), "switch to MG")
	_check(level._has_mounted_weapon() and not level._bomb_sight.visible, "mounted weapon")
	_check(not TouchControls._payload_available("deploy_payload"), "MG excludes drop")
	_sync_touch()
	_check(TouchControls._fire_button.visible and not TouchControls._drop_button.visible, "MG trigger")
	_finish(map)


func _finish(map: String) -> void:
	print("[DROP_MAP] ", map, " cases=", cases, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _sync_touch() -> void:
	TouchControls.enabled = true
	TouchControls.touch_mode = true
	TouchControls._layout()


func _border(button: Button) -> Color:
	return (button.get_theme_stylebox("normal") as StyleBoxFlat).border_color


func _check_preset(level: Node, index: int, freestyle: bool) -> void:
	if Global.drone_preset != index or DroneCatalog.preset(index).get("is_builder_custom", false):
		_check(level.switch_drone_in_mission(index), "switch")
	for i in 8:
		await get_tree().physics_frame
	await get_tree().process_frame
	var drone := level.get_node("Drone") as Drone
	drone.freeze = true
	drone.global_position.y += 55.0
	drone.linear_velocity = Vector3(8, 0, -7)
	drone.flight_controller.state_armed = true
	drone.reset_physics_interpolation()
	var sight: BombSight = level._bomb_sight
	_sync_touch()
	if freestyle:
		_check(not TouchControls._drop_button.visible and not TouchControls._drop_button_right.visible
				and not TouchControls._fire_button.visible, "freestyle controls")
		if is_instance_valid(sight):
			sight._process(0.016)
			_check(sight._solution.is_empty() and not sight._locked, "freestyle sight")
		_check(not TouchControls._drop_locked and not level._payload_enabled, "freestyle payload")
		cases += 1
		return
	sight.force_recompute()
	_check(not sight._solution.is_empty() and sight.visible, "active sight")
	var aim := sight._display_impact
	var target := Target.new()
	level.add_child(target)
	target.global_position = aim + Vector3(0.5, 0, 0)
	for group in [&"enemy_infantry", &"vehicle", &"aa_gun", &"mission_targets"]:
		target.add_to_group(group)
		sight._process(0.016)
		_check(sight._locked and sight._locked_target == target and TouchControls._drop_locked, "lock " + str(group))
		target.health = 0
		sight._process(0.016)
		_check(sight._locked_target != target, "dead " + str(group))
		target.health = 100
		target.remove_from_group(group)
	target.add_to_group("combat_target")
	sight._process(0.016)
	_check(TouchControls._drop_button.visible and _border(TouchControls._drop_button) == BombSight.LOCK_GREEN, "green border")
	if TouchControls._is_dual_payload():
		_check(TouchControls._drop_button_right.visible and _border(TouchControls._drop_button_right) == BombSight.VoltThemeScript.YELLOW, "dual yellow warhead")
	var state: Dictionary = level._bomb_release_state(drone)
	var velocity: Vector3 = state.velocity
	var adjusted := sight.assisted_velocity(state.origin, velocity)
	_check(adjusted != velocity and adjusted.angle_to(velocity) <= deg_to_rad(6.01),
			"bounded assist origin=%s aim=%s tof=%.2f hit=%s" % [
				state.origin, aim, sight._solution.tof, sight._solution.hit_collider])
	target.global_position.x += 9.0
	sight._process(0.016)
	_check(not sight._locked and not TouchControls._drop_locked and sight._locked_target == target, "grace")
	_check(_border(TouchControls._drop_button) == BombSight.VoltThemeScript.YELLOW, "yellow during grace")
	_check(sight.assisted_velocity(state.origin, velocity) != velocity, "grace assist")
	sight._lock_until_usec = Time.get_ticks_usec() - 1
	_check(sight.assisted_velocity(state.origin, velocity) == velocity, "expired grace")
	target.global_position = aim + Vector3(0.5, 0, 0)
	sight._process(0.016)
	_check(TouchControls._payload_available("deploy_payload"), "drop available")
	if DroneCatalog.preset(index).get("kamikaze", false):
		_check(TouchControls._is_dual_payload() and TouchControls._payload_available("activate_payload"), "dual")
	var before: int = level._ammo_count()
	level._bomb_cooldown = 0.0
	level._drop_fpv_payload()
	_check(level._ammo_count() == before - 1, "ammo consumption")
	var found := false
	for child in level.get_children():
		if child is Payload and not child._pooled and child.global_position.distance_to(state.origin) < 0.1:
			found = true
			_check(child.linear_velocity.is_equal_approx(adjusted), "spawn velocity")
			child.release_to_pool()
			break
	_check(found, "physical release")
	target.free()
	cases += 1
