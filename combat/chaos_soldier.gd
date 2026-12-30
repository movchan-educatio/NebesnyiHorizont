class_name ChaosSoldier
extends EnemyRifleman

## AI soldier for the two-sided "Бойовий хаос" simulation.  It reuses the
## authored rifleman model, rig, muzzle flash, tracer, sfx and death animation
## from EnemyRifleman, but targets another AI soldier/vehicle instead of the
## player drone.

@export var team := 0
@export var engage_range := 62.0
@export var advance_range := 30.0
@export var walk_speed := 2.1
@export var damage := 2.2

var battle: Node = null
var target: Node3D = null

var _chaos_burst := 0
var _chaos_cd := 0.4
var _chaos_recover := 1.2
var _chaos_aim_timer := 0.0
var _chaos_strafe := 0.0
var _flank_time := 0.0
var _chaos_flank_dir := 1.0

var _chaos_los_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _chaos_fire_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _chaos_los_timer := 0.0
var _chaos_cached_los := false
var _last_snap_x := 1.0e9
var _last_snap_z := 1.0e9


func _ready() -> void:
	if variant.is_empty():
		# Deterministic class mix from instance id + child count, so both teams
		# field assault/heavy/sniper soldiers without any random draw.
		var mix := (absi(get_instance_id()) + get_child_count()) % 5
		variant = "assault" if mix < 3 else ("heavy" if mix == 3 else "sniper")
	super._ready()
	add_to_group("chaos_soldier")
	max_health = 100.0
	health = max_health
	_patrol_active = false
	_chaos_los_query.collision_mask = 1
	_chaos_los_query.exclude = [get_rid()]
	_chaos_fire_query.collision_mask = 1
	_chaos_fire_query.exclude = [get_rid()]
	_chaos_los_timer = randf_range(0.0, 0.14)
	if _label != null:
		_label.text = "СИНІ" if team == 0 else "ЧЕРВОНІ"
		_label.modulate = Color(0.45, 0.78, 1.0) if team == 0 \
				else Color(1.0, 0.42, 0.30)
		_label.font_size = 44
	# The parent starts with the drone as target; chaos overrides processing.
	_drone = null
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if is_destroyed or _disabled:
		return
	_update_field_lod(delta)
	if _detailed_rig != null:
		_detailed_rig.set_firing(_chaos_burst > 0 and _reload_timer <= 0.0
				and target != null and is_instance_valid(target))
	if _mobile_visual_lod_enabled():
		_update_lod(delta)
	if battle == null or not is_instance_valid(battle):
		return
	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)
	if _callout_cd > 0.0:
		_callout_cd = maxf(0.0, _callout_cd - delta)
	if _suppress_timer > 0.0:
		_suppress_timer = maxf(0.0, _suppress_timer - delta)
	if target == null or not is_instance_valid(target) \
			or target.get("is_destroyed") == true:
		target = battle.call("assign_target", self)
		_chaos_burst = 0
		_chaos_recover = randf_range(0.4, 1.1)
		_chaos_los_timer = 0.0
		if target != null:
			# Footsteps and hit sounds come from EnemyRifleman._set_locomotion /
			# take_damage; the chaos layer only adds the initial squad alert.
			_try_callout()
	if _chaos_los_timer > 0.0:
		_chaos_los_timer = maxf(0.0, _chaos_los_timer - delta)
	_apply_recoil(delta)
	if target == null:
		_crouching = false
		if not _using_proxy:
			_update_pose(delta)
		_set_locomotion(delta, 0.0)
		_maybe_snap_to_ground()
		return
	var to := target.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var dist := flat.length()
	# Keep a fire line: advance toward rifle range while engaging once inside engage_range.
	if dist > advance_range:
		_crouching = false
		if not _using_proxy:
			_update_pose(delta)
		var moved := false
		if flat.length_squared() > 0.01:
			var desired_yaw := atan2(-flat.x, -flat.z)
			rotation.y = lerp_angle(rotation.y, desired_yaw,
					clampf(delta * 4.0, 0.0, 1.0))
			if not _is_crouched_or_settling():
				var forward := -global_transform.basis.z
				forward.y = 0.0
				if forward.length_squared() > 0.0001:
					var fnorm := forward.normalized()
					var step_len := walk_speed * delta
					if _can_step(fnorm, step_len):
						global_position += fnorm * step_len
						moved = true
					else:
						var sdir := global_transform.basis.x * _chaos_flank_dir
						sdir.y = 0.0
						if sdir.length_squared() > 0.001:
							sdir = sdir.normalized()
							if _can_step(sdir, step_len):
								global_position += sdir * step_len
								moved = true
							else:
								_chaos_flank_dir = -_chaos_flank_dir
		_set_locomotion(delta, walk_speed if moved else 0.0)
		_maybe_snap_to_ground()
		if dist > engage_range:
			return
	else:
		_crouching = (_reload_timer > 0.0) or (_suppress_timer > 0.0)
		if not _using_proxy:
			_update_pose(delta)
		_set_locomotion(delta, 0.0)
		_maybe_snap_to_ground()
	if dist > engage_range:
		return
	if _chaos_los_timer <= 0.0:
		_chaos_los_timer = 0.15
		_chaos_cached_los = _los_to(target)
	var los := _chaos_cached_los
	if not los:
		if _is_crouched_or_settling():
			return
		# Trees, containers and collapsed walls block the firing line.  Hold
		# and stare at the trunk forever and the battle stalls; instead sidestep
		# around the obstruction until the target is visible again.
		if _flank_time <= 0.0:
			_flank_time = 1.1
			_chaos_flank_dir = -_chaos_flank_dir
		_flank_time -= delta
		var dir := flat.normalized()
		var side := dir.cross(Vector3.UP) * _chaos_flank_dir
		var move := (dir * 0.55 + side).normalized()
		rotation.y = lerp_angle(rotation.y, atan2(-move.x, -move.z),
				clampf(delta * 5.0, 0.0, 1.0))
		var step_len := walk_speed * delta
		if _can_step(move, step_len):
			global_position += move * step_len
		else:
			_chaos_flank_dir = -_chaos_flank_dir
		_set_locomotion(delta, walk_speed)
		_maybe_snap_to_ground()
		return
	if _reload_timer > 0.0:
		return
	_aim_at_target(target, delta)
	if _chaos_burst > 0:
		_chaos_cd -= delta
		if _chaos_cd <= 0.0:
			_fire_at_target(target)
			_chaos_burst -= 1
			_mag_rounds -= 1
			_chaos_cd = shot_interval
			if _mag_rounds <= 0:
				_chaos_burst = 0
				_mag_rounds = _mag_capacity
				_reload_timer = 1.75
				_chaos_recover = 1.9
				if _detailed_rig != null:
					_detailed_rig.start_reload(1.75)
			elif _chaos_burst <= 0:
				_chaos_recover = randf_range(burst_pause_min, burst_pause_max)
	else:
		_chaos_recover -= delta
		if _chaos_recover <= 0.0:
			_chaos_burst = burst_shots
			_chaos_cd = 0.0


func _aim_at_target(t: Node3D, delta: float) -> void:
	var to := t.global_position + Vector3.UP * 1.0 - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length_squared() < 0.01:
		return
	var desired_yaw := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(delta * 7.0, 0.0, 1.0))
	var desired_pitch := clampf(atan2(to.y - 1.25, flat.length()), -0.16, 0.40)
	if _detailed_rig != null:
		_detailed_rig.set_aim_pitch(desired_pitch)
	elif _pitch != null:
		_pitch.rotation.x = lerp_angle(_pitch.rotation.x, desired_pitch,
				clampf(delta * 6.0, 0.0, 1.0))


func _maybe_snap_to_ground() -> void:
	var dx := global_position.x - _last_snap_x
	var dz := global_position.z - _last_snap_z
	if dx * dx + dz * dz < 0.0025:
		return
	_last_snap_x = global_position.x
	_last_snap_z = global_position.z
	_snap_to_ground()


func _los_to(t: Node3D) -> bool:
	if _muzzle == null or not is_inside_tree():
		return false
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return false
	_chaos_los_query.from = _muzzle.global_position
	_chaos_los_query.to = t.global_position + Vector3.UP * 0.9
	var hit := w3d.direct_space_state.intersect_ray(_chaos_los_query)
	if hit.is_empty():
		return true
	return hit.get("collider") == t


func _fire_at_target(t: Node3D) -> void:
	if _muzzle == null or not is_inside_tree():
		return
	var p := get_parent()
	var w3d := get_world_3d()
	if p == null or not is_instance_valid(p) or w3d == null or w3d.direct_space_state == null:
		return
	if _detailed_rig != null:
		_detailed_rig.kick()
	if _anim != null and _anim.get_animation_list().has("Fire"):
		_anim.play("Fire")
	var muzzle_pos := _muzzle.global_position
	var aim := t.global_position + Vector3.UP * randf_range(0.55, 1.25)
	var dir := (aim - muzzle_pos).normalized()
	var spread := 0.022 + global_position.distance_to(t.global_position) * 0.0009
	dir = (dir + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * spread).normalized()
	TracerScript.fire_enemy(p, muzzle_pos, dir, tracer_speed, 0.0, self, _small_arm(), null, [],
			Color(0.55, 0.82, 1.0) if team == 0 else Color(1.0, 0.58, 0.34))
	# Direct damage: the stock AATracer only routes damage to the player drone.
	_chaos_fire_query.from = muzzle_pos
	_chaos_fire_query.to = muzzle_pos + dir * 90.0
	var hit := w3d.direct_space_state.intersect_ray(_chaos_fire_query)
	if not hit.is_empty() and hit.get("collider") == t and t.has_method("take_damage"):
		t.call("take_damage", damage, hit.get("position"))
	CombatSfxScript.play_small_arm(p, muzzle_pos, variant)
	_muzzle_flash(muzzle_pos)
	_recoil = 0.065


## Parent already plays the infantry hit thud; a heavy hit also triggers a
## terse squad alert, rate-limited by the shared callout cooldown.
func take_damage(amount: float, hit_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or not is_finite(amount):
		return
	if is_destroyed:
		return
	if amount >= 15.0:
		_try_callout()
	super.take_damage(amount, hit_position)
	# A fallen chaos soldier has no AI left to run; the rig child still plays
	# its death pose, so only this body's callbacks are switched off.
	if is_destroyed:
		set_physics_process(false)
		set_process(false)
