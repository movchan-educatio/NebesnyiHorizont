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
const AIM_RANGE := 180.0
const AIR_AIM_ASSIST_DEG := 3.6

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

var _barrel_heat := 0.0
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
var _weapon_rest_xf := Transform3D.IDENTITY
var _muzzle_node: Node3D = null
var _heat_mats: Array[ShaderMaterial] = []
var _muzzle_rig: Dictionary = {}


func setup(p_drone: Node3D, p_level: Node) -> void:
	drone = p_drone
	level = p_level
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
	_flash_timer = 0.0
	_recoil_z = 0.0
	_recoil_z_vel = 0.0
	_recoil_pitch = 0.0
	_recoil_pitch_vel = 0.0
	_cam_kick_deg = 0.0
	_cam_shake_amp = 0.0
	_cam_applied_rot = Vector3.ZERO
	_heat_mats.clear()
	_muzzle_rig.clear()
	_weapon_visual = null
	_weapon_anim = null
	_muzzle_node = null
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
	_weapon_visual = vis
	_weapon_rest_xf = vis.transform
	_weapon_anim = _find_weapon_anim(vis)
	if _weapon_anim != null:
		_weapon_anim.playback_default_blend_time = 0.05
	var found_muzzle := WeaponFxScript.find_muzzle_node(vis)
	if found_muzzle == null:
		found_muzzle = Node3D.new()
		found_muzzle.name = "MuzzlePoint"
		vis.add_child(found_muzzle)
		found_muzzle.position = Vector3(0.0, 0.0, -0.45)
	_muzzle_node = found_muzzle
	_heat_mats = WeaponFxScript.attach_barrel_heat(vis, found_muzzle)
	var fscale := 1.25 if weapon_id == "launcher" else (1.10 if weapon_id == "shotgun" else 0.85)
	_muzzle_rig = WeaponFxScript.build_muzzle_rig(found_muzzle, fscale)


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
	if not silent:
		play_reload_anim()
		CombatSfxScript.play_ammo_refill(drone if drone != null else self)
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
	_step_rockets(delta)
	_step_weapon_fx(delta)
	if weapon_id == "none" or _ammo <= 0 or _cooldown > 0.0:
		return
	if drone == null or not is_instance_valid(drone):
		return
	var fc: Variant = drone.get("flight_controller")
	if fc == null or not bool(fc.get("state_armed")):
		return
	if Input.is_action_pressed("fire_weapon") or _touch_fire_pressed():
		fire_once()


func _step_weapon_fx(delta: float) -> void:
	if weapon_id == "none":
		return
	# Pod clips are mounted with manual callback mode; advance them here so
	# Fire / Burst / Reload actually move the weapon parts during flight.
	if _weapon_anim != null and is_instance_valid(_weapon_anim) and _weapon_anim.is_playing():
		_weapon_anim.advance(delta)
	var cool_rate := 0.11 if weapon_id == "shotgun" else (0.10 if weapon_id == "launcher" else 0.14)
	if _barrel_heat > 0.0:
		_barrel_heat = maxf(_barrel_heat - cool_rate * delta, 0.0)
		WeaponFxScript.set_heat(_heat_mats, _barrel_heat)
	var heat_smoke := _muzzle_rig.get("heat_smoke", null) as GPUParticles3D
	WeaponFxScript.update_heat_smoke(heat_smoke, _barrel_heat)

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		WeaponFxScript.decay_muzzle_fx(_muzzle_rig, _flash_timer)

	# Spring-damped weapon pod kickback on the drone belly.
	var k := 130.0
	var c := 16.0
	_recoil_z_vel += (-k * _recoil_z - c * _recoil_z_vel) * delta
	_recoil_z += _recoil_z_vel * delta
	_recoil_pitch_vel += (-k * _recoil_pitch - c * _recoil_pitch_vel) * delta
	_recoil_pitch += _recoil_pitch_vel * delta
	if _weapon_visual != null and is_instance_valid(_weapon_visual):
		var rec_basis := _weapon_rest_xf.basis.rotated(Vector3.RIGHT, _recoil_pitch)
		var rec_pos := _weapon_rest_xf.origin + Vector3(0.0, 0.0, _recoil_z)
		_weapon_visual.transform = Transform3D(rec_basis, rec_pos)

	# Subtle non-drifting FPV camera kick + vibration.
	var cam := _fpv_camera()
	if cam != null and cam.current:
		var base_rot: Vector3 = cam.rotation_degrees - _cam_applied_rot
		_cam_kick_deg = move_toward(_cam_kick_deg, 0.0, delta * 18.0)
		_cam_shake_amp = move_toward(_cam_shake_amp, 0.0, delta * 12.0)
		if _cam_kick_deg > 0.001 or _cam_shake_amp > 0.001:
			_cam_applied_rot = Vector3(
				_cam_kick_deg + _rng.randf_range(-_cam_shake_amp, _cam_shake_amp),
				_rng.randf_range(-_cam_shake_amp, _cam_shake_amp) * 0.8,
				_rng.randf_range(-_cam_shake_amp, _cam_shake_amp) * 0.6
			)
		else:
			_cam_applied_rot = Vector3.ZERO
		cam.rotation_degrees = base_rot + _cam_applied_rot
	else:
		_cam_applied_rot = Vector3.ZERO


func _touch_fire_pressed() -> bool:
	var touch := get_node_or_null("/root/TouchControls")
	return touch != null and touch.has_method("is_fire_pressed") \
			and bool(touch.call("is_fire_pressed"))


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


func _resolve_aim_point(cam: Camera3D, fallback_origin: Vector3, fallback_fwd: Vector3) -> Vector3:
	if cam == null or not is_instance_valid(cam):
		return fallback_origin + fallback_fwd * AIM_RANGE
	var cam_origin := cam.global_position
	var cam_fwd := (-cam.global_transform.basis.z).normalized()
	# Slight mobile air-target convergence within 3.6 deg of crosshair so flying
	# kamikaze drones/UAVs are reliably hit at the reticle.
	var tree := get_tree()
	if tree != null and weapon_id != "launcher":
		var cos_lim := cos(deg_to_rad(AIR_AIM_ASSIST_DEG))
		var best_dot := cos_lim
		var best_pt := Vector3.ZERO
		var found := false
		for grp in ["enemy_kamikaze", "air_target"]:
			for raw in tree.get_nodes_in_group(grp):
				var n := raw as Node3D
				if n == null or not is_instance_valid(n) or not n.is_inside_tree():
					continue
				if n.get("is_destroyed") == true or n.get("phase") == 5 or n.get("phase") == 6:
					continue
				var to_n := n.global_position - cam_origin
				var d := to_n.length()
				if d < 2.0 or d > 150.0:
					continue
				var dot := cam_fwd.dot(to_n / d)
				if dot >= best_dot:
					best_dot = dot
					best_pt = n.global_position
					found = true
		if found:
			return best_pt
	var space := (cam.get_world_3d().direct_space_state if cam.get_world_3d() != null else null)
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(cam_origin, cam_origin + cam_fwd * AIM_RANGE)
		q.collision_mask = 1
		q.collide_with_areas = false
		if drone is CollisionObject3D:
			q.exclude = [(drone as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit.get("position", cam_origin + cam_fwd * AIM_RANGE)
			if cam_origin.distance_to(hp) >= 2.0:
				return hp
	return cam_origin + cam_fwd * AIM_RANGE


## Fires one shot if ready; returns true when a shot left the barrel.
func fire_once() -> bool:
	if weapon_id == "none" or _ammo <= 0 or _cooldown > 0.0:
		return false
	if drone == null or not is_instance_valid(drone) or level == null:
		return false
	if _weapon_visual == null or not is_instance_valid(_weapon_visual):
		var m := drone.get_node_or_null("DroneModel") as Node3D
		if m != null:
			_bind_weapon_visual(m.get_node_or_null("MountedWeaponVisual") as Node3D)

	var drone_xf := drone.global_transform
	var muzzle_world := _muzzle_world_pos()
	var cam := _fpv_camera()
	var fallback_fwd := (-drone_xf.basis.z).normalized()
	var aim_point := _resolve_aim_point(cam, muzzle_world, fallback_fwd)
	var forward := (aim_point - muzzle_world)
	if forward.length_squared() < 0.01:
		forward = fallback_fwd
	else:
		forward = forward.normalized()
	var aim_up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var aim_basis := Basis.looking_at(forward, aim_up)

	_ammo -= 1
	_cooldown = float(spec.get("cooldown", 0.2))

	if _weapon_anim != null and is_instance_valid(_weapon_anim):
		var anim_name := "Fire"
		if weapon_id == "mg" and _weapon_anim.has_animation("Burst") \
				and Input.is_action_pressed("fire_weapon"):
			anim_name = "Burst"
		if _weapon_anim.has_animation(anim_name):
			_weapon_anim.stop()
			_weapon_anim.play(anim_name)

	if weapon_id == "launcher":
		_launch_rocket(muzzle_world, forward)
	else:
		_fire_bullets(muzzle_world, aim_basis, forward)

	# Heat, barrel smoke, volumetric flash, light, recoil & ejected brass/hull.
	var heat_add := 0.28 if weapon_id == "shotgun" else (0.48 if weapon_id == "launcher" else 0.075)
	_barrel_heat = clampf(_barrel_heat + heat_add, 0.0, 1.0)
	WeaponFxScript.set_heat(_heat_mats, _barrel_heat)
	var heat_smoke := _muzzle_rig.get("heat_smoke", null) as GPUParticles3D
	WeaponFxScript.update_heat_smoke(heat_smoke, _barrel_heat)
	_flash_timer = 0.055 if weapon_id == "launcher" else (0.048 if weapon_id == "shotgun" else 0.036)
	var fscale := 1.35 if weapon_id == "launcher" else (1.15 if weapon_id == "shotgun" else 0.85)
	WeaponFxScript.trigger_muzzle_fx(_muzzle_rig, fscale, weapon_id != "mg")

	var kick := 0.075 if weapon_id == "launcher" else (0.055 if weapon_id == "shotgun" else 0.022)
	_recoil_z_vel += kick * 18.0
	_recoil_pitch_vel += kick * 3.5
	_cam_kick_deg = minf(_cam_kick_deg + (2.6 if weapon_id == "launcher" else (2.1 if weapon_id == "shotgun" else 0.65)), 5.5)
	_cam_shake_amp = minf(_cam_shake_amp + (1.4 if weapon_id == "launcher" else (1.0 if weapon_id == "shotgun" else 0.42)), 2.5)

	if weapon_id == "shotgun" or weapon_id == "mg":
		var breech := muzzle_world - forward * 0.22 + drone_xf.basis.x * 0.06
		WeaponFxScript.spawn_shell_casing(level, breech, drone_xf.basis, weapon_id == "shotgun")

	Haptics.pulse(18 if weapon_id == "mg" else 34, 0.55 if weapon_id == "mg" else 0.88, "weapon_fire")
	var body := drone as RigidBody3D
	if body != null:
		body.apply_central_impulse(forward * -float(spec.get("recoil", 0.0)) * 1.25)
	return true


func _fire_bullets(muzzle_world: Vector3, basis: Basis, forward: Vector3) -> void:
	var spread := float(spec.get("spread", 0.0))
	var speed := float(spec.get("speed", 200.0))
	var damage := float(spec.get("damage", 20.0))
	var width := 0.85 if weapon_id == "shotgun" else 0.70
	var spawn_origin := muzzle_world + forward * 0.40
	for i in range(int(spec.get("pellets", 1))):
		var dir := (forward + basis.x * _rng.randf_range(-spread, spread)
				+ basis.y * _rng.randf_range(-spread, spread)).normalized()
		TracerScript.acquire(level, spawn_origin, dir, speed, damage,
				drone as CollisionObject3D, Color(1.0, 0.85, 0.30), width, true, [])
	if weapon_id == "shotgun":
		CombatSfxScript.play_player_shotgun(level, -2.5)
	else:
		CombatSfxScript.play_player_mg(level, -6.0)


func _launch_rocket(muzzle_world: Vector3, forward: Vector3) -> void:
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
	var trail := MeshInstance3D.new()
	trail.mesh = _rocket_mesh
	trail.material_override = _rocket_mat
	trail.position = Vector3(0.0, 0.0, 0.32)
	trail.rotation_degrees.x = 90.0
	trail.scale = Vector3(0.6, 1.9, 0.6)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(trail)
	level.add_child(node)
	node.global_position = muzzle_world + forward * 0.35
	var drone_vel := Vector3.ZERO
	var body := drone as RigidBody3D
	if body != null:
		drone_vel = body.linear_velocity
	var velocity := forward * float(spec.get("speed", 80.0)) + drone_vel * 0.4
	_orient_rocket(node, velocity)
	_rockets.append({"node": node, "vel": velocity, "life": ROCKET_LIFE})
	CombatSfxScript.play_player_launcher(level, -2.0)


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
	if level is Node3D:
		space = (level as Node3D).get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if drone != null and is_instance_valid(drone) and drone is CollisionObject3D:
		exclude.append((drone as CollisionObject3D).get_rid())
	for i in range(_rockets.size() - 1, -1, -1):
		var rocket: Dictionary = _rockets[i]
		var node := rocket["node"] as Node3D
		if node == null or not is_instance_valid(node):
			_rockets.remove_at(i)
			continue
		var velocity: Vector3 = rocket["vel"]
		velocity.y -= ROCKET_GRAVITY * delta
		var from := node.global_position
		var next_pos := from + velocity * delta
		var hit: Dictionary = {}
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(from, next_pos)
			query.collision_mask = 1
			query.exclude = exclude
			hit = space.intersect_ray(query)
		if hit.is_empty():
			var air_pos := _check_rocket_air_proximity(from, next_pos)
			if air_pos != Vector3.INF:
				hit = {"position": air_pos}
		var life := float(rocket["life"]) - delta
		if not hit.is_empty():
			var hit_pos: Vector3 = hit.get("position", next_pos)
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


func _check_rocket_air_proximity(from: Vector3, to: Vector3) -> Vector3:
	var tree := get_tree()
	if tree == null:
		return Vector3.INF
	for grp in ["enemy_kamikaze", "air_target"]:
		for raw in tree.get_nodes_in_group(grp):
			var n := raw as Node3D
			if n == null or not is_instance_valid(n) or not n.is_inside_tree():
				continue
			if n.get("is_destroyed") == true or n.get("phase") == 5 or n.get("phase") == 6:
				continue
			var closest := Geometry3D.get_closest_point_to_segment(n.global_position, from, to)
			if closest.distance_squared_to(n.global_position) <= 2.6 * 2.6:
				return closest
	return Vector3.INF


func _exit_tree() -> void:
	for rocket in _rockets:
		var node := rocket["node"] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_rockets.clear()
