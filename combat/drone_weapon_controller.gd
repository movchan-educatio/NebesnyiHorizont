## Fires the weapon pod mounted on the player drone (shotgun, MG or launcher).
## Applies the pod mass / CoG to the airframe, aims at the FPV reticle, drives
## red-hot barrel heating, rising smoke, volumetric flash, recoil, shell
## ejection, and ballistic rockets.
class_name DroneWeaponController
extends Node

const DroneWeaponsScript = preload("res://combat/drone_weapons.gd")
const TracerScript = preload("res://combat/tracer.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")

const ROCKET_GRAVITY := 3.6
const ROCKET_LIFE := 7.0
const AIM_RANGE := 420.0
const AIR_AIM_ASSIST_DEG := 3.6
const GROUND_AIM_ASSIST_DEG := 1.85
const LAUNCHER_AIM_ASSIST_DEG := 2.8
const COMBAT_COLLISION_MASK := 0xFFFFFFFF
const TARGET_CACHE_TTL_MS := 200

var drone: Node3D = null
var level: Node = null
var weapon_id := "none"
var spec: Dictionary = {}

var _ammo := 0
var _max_ammo := 0
var _cooldown := 0.0
var _rockets: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _rocket_mesh: CapsuleMesh = null
var _rocket_mat: StandardMaterial3D = null
var _rocket_smoke_mat: StandardMaterial3D = null

var _barrel_heat := 0.0
var _post_burst_smoke_timer := 0.0
var _flash_timer := 0.0
var _recoil_z := 0.0
var _recoil_z_vel := 0.0
var _recoil_pitch := 0.0
var _recoil_pitch_vel := 0.0
var _cam_kick_deg := 0.0
var _cam_shake_amp := 0.0
var _cam_applied_rot := Vector3.ZERO

var _weapon_visual: Node3D = null
var _weapon_anim: AnimationPlayer = null
var _recoil_roll := 0.0
var _recoil_roll_vel := 0.0
var _bloom := 0.0
var _drum_node: Node3D = null
var _drum_grenades: Array[Node3D] = []
var _drum_angle := 0.0
var _drum_target_angle := 0.0
var _buffer_node: Node3D = null
var _buffer_rest_z := 0.0
var _buffer_slide := 0.0
var _barrel_node: Node3D = null
var _barrel_rest_z := 0.0
var _barrel_slide := 0.0
var _belt_node: Node3D = null
var _belt_rest_pos := Vector3.ZERO
var _belt_jitter := 0.0
var _burst_count := 0
var _burst_reset_timer := 0.0
var _mg_next_tracer := 0

func get_crosshair_bloom() -> float:
	return _bloom
var _weapon_rest_xf := Transform3D.IDENTITY
var _muzzle_node: Node3D = null
var _heat_mats: Array[ShaderMaterial] = []
var _muzzle_rig: Dictionary = {}
var _touch_controls: Node = null
var _cached_air_targets: Array[Node3D] = []
var _targets_cache_ms: int = -1000
var _drone_exclude_rids: Array[RID] = []


func setup(p_drone: Node3D, p_level: Node) -> void:
	drone = p_drone
	level = p_level
	_touch_controls = get_node_or_null("/root/TouchControls")
	_rng.randomize()
	var wanted := Global.get_drone_weapon()
	if Global.play_mode == Global.PlayMode.TUTORIAL or not DroneCatalog.weapon_allowed(Global.drone_preset):
		wanted = "none"
	weapon_id = DroneWeaponsScript.normalize_id(wanted)
	spec = DroneWeaponsScript.get_spec(weapon_id)
	_max_ammo = int(spec.get("ammo", 0))
	_ammo = _max_ammo
	_cooldown = 0.0
	_barrel_heat = 0.0
	_post_burst_smoke_timer = 0.0
	_flash_timer = 0.0
	_recoil_z = 0.0
	_recoil_z_vel = 0.0
	_recoil_pitch = 0.0
	_recoil_pitch_vel = 0.0
	_clear_cam_kick()
	_cam_kick_deg = 0.0
	_cam_shake_amp = 0.0
	_cam_applied_rot = Vector3.ZERO
	_mg_next_tracer = 0
	_heat_mats.clear()
	WeaponFxScript.release_muzzle_rig(_muzzle_rig)
	_muzzle_rig.clear()
	_cached_air_targets.clear()
	_drone_exclude_rids.clear()
	_targets_cache_ms = -1000
	_weapon_visual = null
	_weapon_anim = null
	_muzzle_node = null
	_drum_node = null
	_drum_grenades.clear()
	_drum_angle = 0.0
	_drum_target_angle = 0.0
	_buffer_node = null
	_buffer_rest_z = 0.0
	_buffer_slide = 0.0
	_barrel_node = null
	_barrel_rest_z = 0.0
	_barrel_slide = 0.0
	_belt_node = null
	_belt_rest_pos = Vector3.ZERO
	_belt_jitter = 0.0
	_burst_count = 0
	_burst_reset_timer = 0.0
	if drone == null or not is_instance_valid(drone):
		return
	if drone.has_method("set_weapon_loadout"):
		drone.call("set_weapon_loadout", float(spec.get("mass", 0.0)),
				spec.get("cog", Vector3.ZERO))
	var model := drone.get_node_or_null("DroneModel") as Node3D
	if model != null:
		var visual := model.get_node_or_null("MountedWeaponVisual") as Node3D
		var current := str(visual.get_meta("weapon_id")) if (visual != null and visual.has_meta("weapon_id")) else "none"
		if current != weapon_id:
			var attached := DroneCatalog.attach_mounted_weapon(model, weapon_id, 1.0)
			if attached != null:
				attached.set_meta("weapon_id", weapon_id)
		_bind_weapon_visual(model.get_node_or_null("MountedWeaponVisual") as Node3D)
	set_physics_process(true)


func _bind_weapon_visual(vis: Node3D) -> void:
	if vis == null or not is_instance_valid(vis) or weapon_id == "none":
		return
	WeaponFxScript.release_muzzle_rig(_muzzle_rig)
	_weapon_visual = vis
	_weapon_rest_xf = vis.transform
	_weapon_anim = _find_weapon_anim(vis)
	if _weapon_anim != null:
		_weapon_anim.playback_default_blend_time = 0.05
	var found_muzzle := WeaponFxScript.find_muzzle_node(vis)
	if found_muzzle == null:
		# Premium pods ship a baked MuzzlePoint at the barrel tip; this
		# per-weapon spec offset is only the fallback if a pod lacks one.
		found_muzzle = Node3D.new()
		found_muzzle.name = "MuzzlePoint"
		vis.add_child(found_muzzle)
		found_muzzle.position = spec.get("muzzle", Vector3(0.0, 0.0, -0.45)) as Vector3
	_muzzle_node = found_muzzle
	_heat_mats = WeaponFxScript.attach_barrel_heat(vis, found_muzzle)
	var fscale := float(spec.get("flash_scale", 1.25 if (weapon_id == "launcher" or weapon_id == "rocket") else (1.20 if weapon_id == "shotgun" else 0.85)))
	var fwide := spec.get("flash_wide", Vector3.ONE) as Vector3
	_muzzle_rig = WeaponFxScript.build_muzzle_rig(found_muzzle, fscale, fwide)
	_drum_node = vis.find_child("Cylinder_Drum", true, false) as Node3D
	_drum_grenades.clear()
	for i in range(4):
		var g := vis.find_child("Grenade_%d" % i, true, false) as Node3D
		if g != null:
			_drum_grenades.append(g)
	_buffer_node = vis.find_child("Recoil_Buffer", true, false) as Node3D
	_buffer_rest_z = _buffer_node.position.z if _buffer_node != null else 0.0
	_buffer_slide = 0.0
	_barrel_node = vis.find_child("Barrel_Assembly", true, false) as Node3D
	_barrel_rest_z = _barrel_node.position.z if _barrel_node != null else 0.0
	_barrel_slide = 0.0
	_belt_node = vis.find_child("Ammo_Belt", true, false) as Node3D
	_belt_rest_pos = _belt_node.position if _belt_node != null else Vector3.ZERO
	_belt_jitter = 0.0
	_drum_angle = 0.0
	_drum_target_angle = 0.0
	_sync_gl40_drum(true)


func _sync_gl40_drum(instant: bool = false) -> void:
	if weapon_id != "launcher":
		return
	var chambers := maxi(int(spec.get("drum_chambers", 4)), 1)
	var fired := clampi(_max_ammo - _ammo, 0, chambers)
	_drum_target_angle = float(fired) * (TAU / float(chambers))
	for i in range(_drum_grenades.size()):
		var g := _drum_grenades[i]
		if g != null and is_instance_valid(g):
			g.visible = (i >= fired)
	if instant and _drum_node != null and is_instance_valid(_drum_node):
		_drum_angle = _drum_target_angle
		_drum_node.rotation.z = _drum_angle


func _find_weapon_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_weapon_anim(child)
		if found != null:
			return found
	return null


func refresh_weapon_rest_transform() -> void:
	if _weapon_visual != null and is_instance_valid(_weapon_visual):
		_weapon_rest_xf = _weapon_visual.transform
		_recoil_z = 0.0
		_recoil_z_vel = 0.0
		_recoil_pitch = 0.0
		_recoil_pitch_vel = 0.0


func play_reload_anim() -> void:
	if _weapon_anim != null and is_instance_valid(_weapon_anim) \
			and _weapon_anim.has_animation("Reload"):
		_weapon_anim.stop()
		_weapon_anim.play("Reload")


func refill_ammo(silent: bool = false) -> bool:
	if _max_ammo <= 0:
		return false
	_ammo = _max_ammo
	_barrel_heat = maxf(_barrel_heat * 0.4, 0.0)
	_sync_gl40_drum(false)
	if not silent:
		play_reload_anim()
		CombatSfxScript.play_weapon_reload(drone if drone != null else self, weapon_id)
	return true


func get_weapon_id() -> String:
	return weapon_id


func get_ammo() -> int:
	return _ammo


func get_max_ammo() -> int:
	return _max_ammo


func get_barrel_heat() -> float:
	return _barrel_heat


func get_ammo_text(is_en: bool) -> String:
	if weapon_id == "none":
		return ""
	return "%s %d/%d" % [DroneWeaponsScript.display_name(weapon_id, is_en), _ammo, _max_ammo]


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_bloom = maxf(_bloom - delta * 2.8, 0.0)
	_step_rockets(delta)
	var fired_ok := false
	var op_locked := level != null and is_instance_valid(level) \
			and level.has_method("is_operator_launch_active") \
			and bool(level.call("is_operator_launch_active"))
	if not op_locked and weapon_id != "none" and _ammo > 0 and _cooldown <= 0.0 \
			and drone != null and is_instance_valid(drone):
		var fc: Variant = drone.get("flight_controller")
		if fc != null and (fc.get("state_armed") == true):
			if Input.is_action_pressed("fire_weapon") or _touch_fire_pressed():
				fired_ok = fire_once()
	_step_weapon_fx(delta)


func _step_weapon_fx(delta: float) -> void:
	if weapon_id == "none":
		return
	# Pod clips are mounted with manual callback mode; advance them here so
	# Fire / Burst / Reload actually move the weapon parts during flight.
	if _weapon_anim != null and is_instance_valid(_weapon_anim) and _weapon_anim.is_playing():
		_weapon_anim.advance(delta)
	if _burst_reset_timer > 0.0:
		_burst_reset_timer = maxf(_burst_reset_timer - delta, 0.0)
		if _burst_reset_timer <= 0.0:
			_burst_count = 0
	var cool_rate := 0.085 if weapon_id == "shotgun" else (0.080 if (weapon_id == "launcher" or weapon_id == "rocket") else 0.075)
	if _barrel_heat > 0.0:
		_barrel_heat = maxf(_barrel_heat - cool_rate * delta, 0.0)
		WeaponFxScript.set_heat(_heat_mats, _barrel_heat)
	if _post_burst_smoke_timer > 0.0:
		_post_burst_smoke_timer = maxf(_post_burst_smoke_timer - delta, 0.0)
	var airspeed := (drone as RigidBody3D).linear_velocity.length() if (drone is RigidBody3D) else 0.0
	var heat_smoke := _muzzle_rig.get("heat_smoke", null) as GPUParticles3D
	WeaponFxScript.update_heat_smoke(heat_smoke, _barrel_heat, clampf(_post_burst_smoke_timer / 2.6, 0.0, 1.0), airspeed)

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		WeaponFxScript.decay_muzzle_fx(_muzzle_rig, _flash_timer)

	if _drum_node != null and is_instance_valid(_drum_node):
		_drum_angle = lerpf(_drum_angle, _drum_target_angle, clampf(delta * 14.0, 0.0, 1.0))
		_drum_node.rotation.z = _drum_angle
	if _buffer_node != null and is_instance_valid(_buffer_node):
		_buffer_slide = lerpf(_buffer_slide, 0.0, clampf(delta * 12.0, 0.0, 1.0))
		_buffer_node.position.z = _buffer_rest_z + _buffer_slide
	if _barrel_node != null and is_instance_valid(_barrel_node):
		_barrel_slide = lerpf(_barrel_slide, 0.0, clampf(delta * 28.0, 0.0, 1.0))
		if _barrel_slide < 0.0002:
			_barrel_slide = 0.0
		_barrel_node.position.z = _barrel_rest_z + _barrel_slide
	if _belt_node != null and is_instance_valid(_belt_node):
		_belt_jitter = move_toward(_belt_jitter, 0.0, delta * 6.5)
		var buzz := sin(float(Time.get_ticks_msec()) * 0.085) * 0.003 * _belt_jitter
		_belt_node.position = _belt_rest_pos + Vector3(0.0, buzz, 0.0)

	# Spring-damped weapon pod kickback strictly in weapon-local basis (+Z back, +X pitch).
	var k := 280.0
	var c := 24.0
	_recoil_z_vel += (-k * _recoil_z - c * _recoil_z_vel) * delta
	_recoil_z += _recoil_z_vel * delta
	_recoil_pitch_vel += (-k * _recoil_pitch - c * _recoil_pitch_vel) * delta
	_recoil_pitch += _recoil_pitch_vel * delta
	_recoil_roll_vel += (-k * _recoil_roll - c * _recoil_roll_vel) * delta
	_recoil_roll += _recoil_roll_vel * delta
	if _weapon_visual != null and is_instance_valid(_weapon_visual):
		var rec_basis := (_weapon_rest_xf.basis
				* Basis(Vector3.RIGHT, _recoil_pitch)
				* Basis(Vector3.FORWARD, _recoil_roll))
		var fwd_axis := _weapon_rest_xf.basis.z
		var up_axis := _weapon_rest_xf.basis.y
		var rec_pos := _weapon_rest_xf.origin + fwd_axis * _recoil_z + up_axis * (_recoil_z * 0.16)
		_weapon_visual.transform = Transform3D(rec_basis, rec_pos)

	var cam := _fpv_camera()
	if cam != null and not cam.has_method("add_weapon_kick"):
		if _cam_applied_rot.length_squared() > 0.0:
			cam.rotation_degrees -= _cam_applied_rot
			_cam_applied_rot = Vector3.ZERO
		if _cam_kick_deg > 0.005 or _cam_shake_amp > 0.005:
			var t_ms := float(Time.get_ticks_msec()) * 0.075
			var kick_rot := Vector3(
				_cam_kick_deg,
				sin(t_ms * 1.37) * _cam_shake_amp * 0.55,
				cos(t_ms * 1.91) * _cam_shake_amp * 0.70
			)
			cam.rotation_degrees += kick_rot
			_cam_applied_rot = kick_rot
			_cam_kick_deg = lerpf(_cam_kick_deg, 0.0, clampf(delta * 18.0, 0.0, 1.0))
			_cam_shake_amp = lerpf(_cam_shake_amp, 0.0, clampf(delta * 20.0, 0.0, 1.0))
		else:
			_cam_kick_deg = 0.0
			_cam_shake_amp = 0.0


func _clear_cam_kick() -> void:
	if _cam_applied_rot.length_squared() <= 0.0:
		return
	var cam := _fpv_camera()
	if cam != null and is_instance_valid(cam):
		cam.rotation_degrees -= _cam_applied_rot
	_cam_applied_rot = Vector3.ZERO


func _touch_fire_pressed() -> bool:
	if _touch_controls == null or not is_instance_valid(_touch_controls):
		_touch_controls = get_node_or_null("/root/TouchControls")
	return _touch_controls != null and _touch_controls.has_method("is_fire_pressed") \
			and bool(_touch_controls.call("is_fire_pressed"))


func _fpv_camera() -> Camera3D:
	if drone == null or not is_instance_valid(drone):
		return null
	var cam := drone.get_node_or_null("FPVCamera") as Camera3D
	if cam != null:
		return cam
	if drone.is_inside_tree() and drone.get_viewport() != null:
		return drone.get_viewport().get_camera_3d()
	return null


func _muzzle_world_pos() -> Vector3:
	if _muzzle_node != null and is_instance_valid(_muzzle_node) and _muzzle_node.is_inside_tree():
		return _muzzle_node.global_position
	if drone != null and is_instance_valid(drone):
		return drone.global_transform * (spec.get("muzzle", Vector3(0.0, -0.075, -0.47)) as Vector3)
	return Vector3.ZERO


func _collect_drone_exclude_rids() -> Array[RID]:
	if not _drone_exclude_rids.is_empty():
		return _drone_exclude_rids
	if drone == null or not is_instance_valid(drone):
		return _drone_exclude_rids
	var stack: Array[Node] = [drone]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			_drone_exclude_rids.append((cur as CollisionObject3D).get_rid())
		for ch in cur.get_children():
			stack.append(ch)
	return _drone_exclude_rids


func _refresh_air_target_cache() -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _targets_cache_ms < TARGET_CACHE_TTL_MS:
		return
	_targets_cache_ms = now_ms
	_cached_air_targets.clear()
	var tree := get_tree()
	if tree == null:
		return
	var seen: Dictionary = {}
	for grp in ["enemy_kamikaze", "air_target"]:
		for raw in tree.get_nodes_in_group(grp):
			var n := raw as Node3D
			if n == null or not is_instance_valid(n) or not n.is_inside_tree():
				continue
			var nid := n.get_instance_id()
			if seen.has(nid):
				continue
			seen[nid] = true
			_cached_air_targets.append(n)


func _is_combat_area(area: Area3D) -> bool:
	if area == null or not is_instance_valid(area):
		return false
	for grp in ["combat_target", "enemy_infantry", "enemy_kamikaze", "air_target"]:
		if area.is_in_group(grp):
			return true
	if area.has_method("take_damage"):
		return true
	var p := area.get_parent()
	if p != null and is_instance_valid(p):
		for grp in ["combat_target", "enemy_infantry", "enemy_kamikaze", "air_target"]:
			if p.is_in_group(grp):
				return true
		if p.has_method("take_damage"):
			return true
	return false


func _resolve_damageable_target(obj: Object) -> Object:
	if obj == null or not is_instance_valid(obj):
		return null
	if obj.has_method("take_damage"):
		return obj
	if obj is Area3D:
		var p := (obj as Area3D).get_parent()
		if p != null and is_instance_valid(p) and p.has_method("take_damage"):
			return p
	return null


func _is_target_dead(target: Object) -> bool:
	if target == null or not is_instance_valid(target):
		return true
	if target is Node and (target as Node).is_queued_for_deletion():
		return true
	# Godot 4.7 removed the bool() constructor for null Variants; a duck-typed
	# target without the property returns null, so test for presence first.
	var destroyed: Variant = target.get("is_destroyed")
	if destroyed != null and destroyed:
		return true
	var ph: Variant = target.get("phase")
	if ph != null and (int(ph) == 5 or int(ph) == 6):
		return true
	var hp: Variant = target.get("health")
	if hp != null and float(hp) <= 0.0:
		return true
	return false


func _raycast_combat(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		base_exclude: Array[RID]) -> Dictionary:
	if space == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = COMBAT_COLLISION_MASK
	q.collide_with_bodies = true
	q.collide_with_areas = true
	var excl: Array[RID] = base_exclude.duplicate()
	q.exclude = excl
	for _attempt in range(4):
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col = hit.get("collider")
		if col is Area3D and not _is_combat_area(col as Area3D):
			excl.append((col as Area3D).get_rid())
			q.exclude = excl
			continue
		return hit
	return {}


func _notify_instant_hit(killed: bool) -> void:
	if level != null and is_instance_valid(level) and level.is_inside_tree():
		CombatSfxScript.play_hitmarker(level, killed, 0.5 if killed else -0.5)
		if level.has_method("notify_weapon_hit"):
			level.call("notify_weapon_hit", killed)
		return
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene != null and is_instance_valid(scene) and scene.is_inside_tree():
		CombatSfxScript.play_hitmarker(scene, killed, 0.5 if killed else -0.5)
		if scene.has_method("notify_weapon_hit"):
			scene.call("notify_weapon_hit", killed)


func _resolve_aim_point(cam: Camera3D, fallback_origin: Vector3, fallback_fwd: Vector3) -> Vector3:
	if cam == null or not is_instance_valid(cam):
		return fallback_origin + fallback_fwd * AIM_RANGE
	var cam_origin := cam.global_position
	var cam_fwd := (-cam.global_transform.basis.z).normalized()
	# Slight air-target convergence within 3.6 deg (2.8 deg for launcher) of crosshair
	# so flying kamikaze drones/UAVs are reliably hit at the reticle.
	_refresh_air_target_cache()
	if not _cached_air_targets.is_empty():
		var assist_deg := LAUNCHER_AIM_ASSIST_DEG if (weapon_id == "launcher" or weapon_id == "rocket") else AIR_AIM_ASSIST_DEG
		var cos_lim := cos(deg_to_rad(assist_deg))
		var best_dot := cos_lim
		var best_pt := Vector3.ZERO
		var found := false
		for n in _cached_air_targets:
			if n == null or not is_instance_valid(n) or not n.is_inside_tree():
				continue
			if _is_target_dead(n):
				continue
			var to_n := n.global_position - cam_origin
			var d := to_n.length()
			if d < 0.5 or d > 150.0:
				continue
			var dot := cam_fwd.dot(to_n / d)
			if dot >= best_dot:
				best_dot = dot
				best_pt = n.global_position
				found = true
		if found:
			return best_pt
	# Gentle long-range reticle convergence onto live ground targets so MG/weapons
	# reliably connect at 80-380 m instead of missing a 2-pixel target.
	var tree := get_tree()
	if tree != null:
		var g_cos_lim := cos(deg_to_rad(GROUND_AIM_ASSIST_DEG))
		var g_best_dot := g_cos_lim
		var g_best_pt := Vector3.ZERO
		var g_found := false
		for grp in ["enemy_infantry", "primary_combat_target", "combat_target", "aa_gun"]:
			for raw in tree.get_nodes_in_group(grp):
				var n := raw as Node3D
				if n == null or not is_instance_valid(n) or not n.is_inside_tree() or _is_target_dead(n):
					continue
				var aim_y := 1.05 if grp == "enemy_infantry" else 1.45
				var tgt_pt := n.global_position + Vector3.UP * aim_y
				var to_n := tgt_pt - cam_origin
				var d := to_n.length()
				if d < 6.0 or d > AIM_RANGE:
					continue
				var dot := cam_fwd.dot(to_n / d)
				if dot >= g_best_dot:
					g_best_dot = dot
					g_best_pt = tgt_pt
					g_found = true
		if g_found:
			return g_best_pt
	var space := (cam.get_world_3d().direct_space_state if cam.get_world_3d() != null else null)
	if space != null:
		var hit := _raycast_combat(space, cam_origin, cam_origin + cam_fwd * AIM_RANGE,
				_collect_drone_exclude_rids())
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", cam_origin + cam_fwd * AIM_RANGE)
			if cam_origin.distance_to(hp) >= 0.5:
				return hp
	return cam_origin + cam_fwd * AIM_RANGE


## Fires one shot if ready; returns true when a shot left the barrel.
func fire_once() -> bool:
	if weapon_id == "none" or _ammo <= 0 or _cooldown > 0.0:
		return false
	if drone == null or not is_instance_valid(drone) or not drone.is_inside_tree() \
			or level == null or not is_instance_valid(level) or not level.is_inside_tree():
		return false
	var live_model := drone.get_node_or_null("DroneModel") as Node3D
	var live_vis := live_model.get_node_or_null("MountedWeaponVisual") as Node3D if live_model != null else null
	if live_vis != null and (_weapon_visual != live_vis or _muzzle_node == null or not is_instance_valid(_muzzle_node)):
		_bind_weapon_visual(live_vis)

	var drone_xf := drone.global_transform
	var muzzle_world := _muzzle_world_pos()
	var cam := _fpv_camera()
	var fallback_fwd := (-drone_xf.basis.z).normalized()
	var aim_point := _resolve_aim_point(cam, muzzle_world, fallback_fwd)
	var forward := (aim_point - muzzle_world)
	if cam != null and is_instance_valid(cam):
		var cam_fwd := (-cam.global_transform.basis.z).normalized()
		if forward.dot(cam_fwd) <= 0.25:
			# Target is closer than the barrel plane: keep origin strictly at the
			# barrel tip and fire along the camera sightline instead of jumping to drone center.
			aim_point = muzzle_world + cam_fwd * AIM_RANGE
			forward = cam_fwd
	if forward.length_squared() < 0.01:
		forward = (-cam.global_transform.basis.z).normalized() if (cam != null and is_instance_valid(cam)) else fallback_fwd
	else:
		forward = forward.normalized()
	var aim_up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var aim_basis := Basis.looking_at(forward, aim_up)

	_ammo -= 1
	_cooldown = float(spec.get("cooldown", 0.2))

	if _weapon_anim != null and is_instance_valid(_weapon_anim):
		var holding := Input.is_action_pressed("fire_weapon") or _touch_fire_pressed()
		var anim_name := "Fire"
		if weapon_id == "mg" and _weapon_anim.has_animation("Burst") and holding:
			anim_name = "Burst"
		if _weapon_anim.has_animation(anim_name):
			if anim_name != "Burst" or not _weapon_anim.is_playing() \
					or _weapon_anim.current_animation != "Burst":
				_weapon_anim.stop()
				_weapon_anim.play(anim_name)
				_weapon_anim.advance(0.0)

	if (weapon_id == "launcher" or weapon_id == "rocket"):
		_sync_gl40_drum(false)
		_buffer_slide = 0.036
		_barrel_slide = minf(_barrel_slide + 0.028, 0.036)
		_launch_rocket(muzzle_world, forward, aim_point)
	else:
		if weapon_id == "mg":
			_burst_count += 1
			_burst_reset_timer = 0.25
			_barrel_slide = minf(_barrel_slide + 0.020, 0.028)
			_belt_jitter = 1.0
		elif weapon_id == "shotgun":
			_barrel_slide = minf(_barrel_slide + 0.032, 0.042)
		_fire_bullets(muzzle_world, aim_basis, forward, aim_point)

	# Heat, barrel smoke, volumetric flash, light, recoil & ejected brass/hull.
	var heat_add := 0.36 if weapon_id == "shotgun" else (0.56 if (weapon_id == "launcher" or weapon_id == "rocket") else 0.125)
	_barrel_heat = clampf(_barrel_heat + heat_add, 0.0, 1.0)
	if weapon_id == "mg":
		_post_burst_smoke_timer = maxf(_post_burst_smoke_timer, 3.2 if _burst_count >= 2 else 1.4)
	else:
		_post_burst_smoke_timer = maxf(_post_burst_smoke_timer, 2.6)
	var fire_airspeed := (drone as RigidBody3D).linear_velocity.length() if (drone is RigidBody3D) else 0.0
	WeaponFxScript.set_heat(_heat_mats, _barrel_heat)
	var heat_smoke := _muzzle_rig.get("heat_smoke", null) as GPUParticles3D
	WeaponFxScript.update_heat_smoke(heat_smoke, _barrel_heat, clampf(_post_burst_smoke_timer / 2.6, 0.0, 1.0), fire_airspeed)
	_flash_timer = _rng.randf_range(0.055, 0.068) if weapon_id != "mg" else _rng.randf_range(0.042, 0.052)
	var fscale := float(spec.get("flash_scale", 1.35 if (weapon_id == "launcher" or weapon_id == "rocket") else (1.25 if weapon_id == "shotgun" else 0.85)))
	var fwide := spec.get("flash_wide", Vector3.ONE) as Vector3
	WeaponFxScript.trigger_muzzle_fx(_muzzle_rig, fscale * 1.22, weapon_id != "mg", fwide)

	var kick := 0.095 if (weapon_id == "launcher" or weapon_id == "rocket") else (0.074 if weapon_id == "shotgun" else 0.036)
	_recoil_z_vel += kick * 28.5
	_recoil_pitch_vel += kick * 5.2
	var roll_dir := (1.0 if (_burst_count % 2 == 0) else -1.0) if weapon_id == "mg" else _rng.randf_range(-1.0, 1.0)
	_recoil_roll_vel += roll_dir * kick * (4.8 if weapon_id == "mg" else 3.8)
	_bloom = clampf(_bloom + (0.95 if weapon_id == "shotgun" else (1.0 if (weapon_id == "launcher" or weapon_id == "rocket") else 0.28)), 0.0, 1.4)

	if cam != null and cam.has_method("add_weapon_kick"):
		if (weapon_id == "launcher" or weapon_id == "rocket"):
			cam.call("add_weapon_kick", 3.4, _rng.randf_range(-0.70, 0.70), 2.8, 0.44)
		elif weapon_id == "shotgun":
			cam.call("add_weapon_kick", 2.6, _rng.randf_range(-0.65, 0.65), 2.0, 0.34)
		else:
			cam.call("add_weapon_kick", 0.72, _rng.randf_range(-0.42, 0.42), 0.55, 0.14)
	elif cam != null:
		if (weapon_id == "launcher" or weapon_id == "rocket"):
			_cam_kick_deg = clampf(_cam_kick_deg + _rng.randf_range(0.65, 0.80), 0.0, 0.85)
			_cam_shake_amp = clampf(_cam_shake_amp + 0.42, 0.0, 0.72)
		elif weapon_id == "shotgun":
			_cam_kick_deg = clampf(_cam_kick_deg + _rng.randf_range(0.58, 0.78), 0.0, 0.85)
			_cam_shake_amp = clampf(_cam_shake_amp + 0.36, 0.0, 0.65)
		else:
			_cam_kick_deg = clampf(_cam_kick_deg + _rng.randf_range(0.30, 0.42), 0.0, 0.80)
			_cam_shake_amp = clampf(_cam_shake_amp + 0.20, 0.0, 0.48)

	var drone_vel := (drone as RigidBody3D).linear_velocity if drone is RigidBody3D else Vector3.ZERO
	if weapon_id == "shotgun" or weapon_id == "mg":
		var breech := muzzle_world - forward * 0.20 + drone_xf.basis.x * 0.06
		WeaponFxScript.spawn_shell_casing(level, breech, drone_xf.basis,
				weapon_id == "shotgun", drone_vel)

	Haptics.pulse(18 if weapon_id == "mg" else 34, 0.55 if weapon_id == "mg" else 0.88, "weapon_fire")
	if drone != null and drone.has_method("apply_weapon_recoil"):
		var rec_imp := float(spec.get("recoil", 0.0)) * 1.45
		var pitch_rad := deg_to_rad(14.0 if (weapon_id == "launcher" or weapon_id == "rocket") else (11.0 if weapon_id == "shotgun" else 3.2))
		drone.call("apply_weapon_recoil", -forward * rec_imp, pitch_rad,
				_rng.randf_range(-0.25, 0.25) * pitch_rad)
	return true


func _fire_bullets(muzzle_world: Vector3, _basis: Basis, forward: Vector3,
		aim_point: Vector3) -> void:
	var spread := float(spec.get("spread", 0.0))
	var speed := float(spec.get("speed", 200.0))
	var damage := float(spec.get("damage", 20.0))
	var spawn_origin := muzzle_world + forward * 0.03
	var to_aim := aim_point - spawn_origin
	var u := to_aim.normalized() if to_aim.length_squared() > 0.0001 else forward
	var inherit_vel := ((drone as RigidBody3D).linear_velocity * 0.85) if drone is RigidBody3D else Vector3.ZERO
	var v_perp := inherit_vel - u * inherit_vel.dot(u)
	var max_perp := speed * 0.85
	if v_perp.length_squared() > max_perp * max_perp:
		v_perp = v_perp.normalized() * max_perp
	var along := sqrt(maxf(speed * speed - v_perp.length_squared(), 1.0))
	var comp_dir := (u * along - v_perp).normalized()
	var comp_up := Vector3.UP if absf(comp_dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var comp_basis := Basis.looking_at(comp_dir, comp_up)
	var is_shotgun := weapon_id == "shotgun"
	var show_tracer := true
	if not is_shotgun:
		show_tracer = _mg_next_tracer <= 0
		if show_tracer:
			_mg_next_tracer = _rng.randi_range(2, 3) - 1
		else:
			_mg_next_tracer -= 1
	var t_color := Color(1.0, 0.86, 0.46) if is_shotgun else Color(1.0, 0.94, 0.68)
	var t_width := 0.72 if is_shotgun else 0.85
	for i in range(int(spec.get("pellets", 1))):
		var dir := (comp_dir + comp_basis.x * _rng.randf_range(-spread, spread)
				+ comp_basis.y * _rng.randf_range(-spread, spread)).normalized()
		TracerScript.acquire(level, spawn_origin, dir, speed, damage,
				drone as CollisionObject3D, t_color, t_width, true, [], inherit_vel,
				show_tracer, is_shotgun)
	if weapon_id == "shotgun":
		CombatSfxScript.play_player_shotgun(level, -1.5)
	else:
		CombatSfxScript.play_player_mg(level, -5.0)


func _launch_rocket(muzzle_world: Vector3, forward: Vector3, aim_point: Vector3) -> void:
	if _rocket_mesh == null:
		_rocket_mesh = CapsuleMesh.new()
		_rocket_mesh.radius = 0.035
		_rocket_mesh.height = 0.26
		_rocket_mat = StandardMaterial3D.new()
		_rocket_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rocket_mat.albedo_color = Color(1.0, 0.62, 0.20)
		_rocket_mat.emission_enabled = true
		_rocket_mat.emission = Color(1.0, 0.45, 0.10)
		_rocket_mat.emission_energy_multiplier = 2.0
	var node := Node3D.new()
	node.name = "LauncherRocket"
	var mesh := MeshInstance3D.new()
	mesh.mesh = _rocket_mesh
	mesh.material_override = _rocket_mat
	mesh.rotation_degrees.x = 90.0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mesh)
	if _rocket_smoke_mat == null:
		_rocket_smoke_mat = StandardMaterial3D.new()
		_rocket_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rocket_smoke_mat.albedo_color = Color(0.78, 0.75, 0.70, 0.26)
		_rocket_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var trail := MeshInstance3D.new()
	trail.mesh = _rocket_mesh
	# Thin translucent smoke trail, not the thick orange emissive capsule
	# that read as a solid "laser line" behind the 40 mm grenade.
	trail.material_override = _rocket_smoke_mat
	trail.position = Vector3(0.0, 0.0, 0.22)
	trail.rotation_degrees.x = 90.0
	trail.scale = Vector3(0.45, 1.25, 0.45)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(trail)
	level.add_child(node)
	var spawn_pos := muzzle_world + forward * 0.08
	node.global_position = spawn_pos
	var drone_vel := Vector3.ZERO
	var body := drone as RigidBody3D
	if body != null:
		drone_vel = body.linear_velocity
	var speed := float(spec.get("speed", 82.0))
	var v_inh := drone_vel * 0.4
	var delta_vec := aim_point - spawn_pos
	var dist := delta_vec.length()
	var u := delta_vec.normalized() if dist > 0.01 else forward
	var proj_grav := 0.75 if weapon_id == "rocket" else ROCKET_GRAVITY
	var t := clampf(dist / maxf(speed + v_inh.dot(u), speed * 0.5), 0.01, ROCKET_LIFE * 0.85)
	for _iter in range(3):
		var t_g := minf(t, 2.2)
		var req_prop := delta_vec / t + Vector3.UP * (0.5 * proj_grav * (t_g + 0.016)) - v_inh
		var req_len := req_prop.length()
		if req_len > 0.01:
			t = clampf(t * (req_len / speed), 0.01, ROCKET_LIFE * 0.85)
	var t_g_final := minf(t, 2.2)
	var req_final := delta_vec / t + Vector3.UP * (0.5 * proj_grav * (t_g_final + 0.016)) - v_inh
	var launch_dir := req_final.normalized() if req_final.length_squared() > 0.0001 else u
	var velocity := launch_dir * speed + v_inh
	_orient_rocket(node, velocity)
	_rockets.append({"node": node, "vel": velocity, "life": ROCKET_LIFE, "grav": proj_grav})
	CombatSfxScript.attach_gl40_whistle(node)
	if weapon_id == "rocket":
		CombatSfxScript.play_player_rocket(level, -0.5)
	else:
		CombatSfxScript.play_player_launcher(level, -1.0)


func _orient_rocket(node: Node3D, velocity: Vector3) -> void:
	if velocity.length_squared() < 0.01:
		return
	var dir := velocity.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	node.look_at(node.global_position + dir, up)


func _step_rockets(delta: float) -> void:
	if _rockets.is_empty():
		return
	var space: PhysicsDirectSpaceState3D = null
	var w3d := (level as Node3D).get_world_3d() if level is Node3D else null
	if w3d != null:
		space = w3d.direct_space_state
	var exclude := _collect_drone_exclude_rids()
	_refresh_air_target_cache()
	for i in range(_rockets.size() - 1, -1, -1):
		var rocket: Dictionary = _rockets[i]
		var node := rocket["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_rockets.remove_at(i)
			continue
		var velocity: Vector3 = rocket["vel"]
		var proj_grav := float(rocket.get("grav", ROCKET_GRAVITY))
		velocity.y -= proj_grav * delta
		var from := node.global_position
		var next_pos := from + velocity * delta
		var hit: Dictionary = _raycast_combat(space, from, next_pos, exclude) if space != null else {}
		if hit.is_empty():
			var air_hit := _check_rocket_air_proximity(from, next_pos)
			if not air_hit.is_empty():
				hit = air_hit
		var life := float(rocket["life"]) - delta
		if not hit.is_empty():
			var hit_pos: Vector3 = hit.get("position", next_pos)
			var hit_target := _resolve_damageable_target(hit.get("collider"))
			if hit_target != null and not _is_target_dead(hit_target):
				_notify_instant_hit(false)
			ExplosionScript.spawn(level, hit_pos, float(spec.get("blast_radius", 7.5)),
					float(spec.get("damage", 360.0)))
			node.queue_free()
			_rockets.remove_at(i)
			continue
		if life <= 0.0:
			node.queue_free()
			_rockets.remove_at(i)
			continue
		node.global_position = next_pos
		_orient_rocket(node, velocity)
		rocket["vel"] = velocity
		rocket["life"] = life


func _check_rocket_air_proximity(from: Vector3, to: Vector3) -> Dictionary:
	for n in _cached_air_targets:
		if n == null or not is_instance_valid(n) or not n.is_inside_tree():
			continue
		if _is_target_dead(n):
			continue
		var closest := Geometry3D.get_closest_point_to_segment(n.global_position, from, to)
		if closest.distance_squared_to(n.global_position) <= 2.6 * 2.6:
			return {"position": closest, "collider": n}
	return {}


func _exit_tree() -> void:
	_clear_cam_kick()
	WeaponFxScript.release_muzzle_rig(_muzzle_rig)
	for rocket in _rockets:
		var node := rocket["node"] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_rockets.clear()
	_cached_air_targets.clear()
	_drone_exclude_rids.clear()
