## Fires the weapon pod mounted on the player drone (shotgun, MG or launcher).
## Applies the pod mass / CoG to the airframe, tracks ammo and cooldown and
## steps launcher rockets with a light ballistic arc.
class_name DroneWeaponController
extends Node

const DroneWeaponsScript = preload("res://combat/drone_weapons.gd")
const TracerScript = preload("res://combat/tracer.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")

const ROCKET_GRAVITY := 3.6
const ROCKET_LIFE := 7.0

var drone: Node3D = null
var level: Node = null
var weapon_id := "none"
var spec: Dictionary = {}

var _ammo := 0
var _max_ammo := 0
var _cooldown := 0.0
var _rockets: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _flash_mesh: SphereMesh = null
var _flash_mat: StandardMaterial3D = null
var _rocket_mesh: CapsuleMesh = null
var _rocket_mat: StandardMaterial3D = null


func setup(p_drone: Node3D, p_level: Node) -> void:
	drone = p_drone
	level = p_level
	_rng.randomize()
	var wanted := Global.get_drone_weapon()
	if Global.play_mode == Global.PlayMode.TUTORIAL or DroneCatalog.is_uman(Global.drone_preset):
		wanted = "none"
	weapon_id = DroneWeaponsScript.normalize_id(wanted)
	spec = DroneWeaponsScript.get_spec(weapon_id)
	_max_ammo = int(spec.get("ammo", 0))
	_ammo = _max_ammo
	_cooldown = 0.0
	if drone == null or not is_instance_valid(drone):
		return
	if drone.has_method("set_weapon_loadout"):
		drone.call("set_weapon_loadout", float(spec.get("mass", 0.0)),
				spec.get("cog", Vector3.ZERO))
	var model := drone.get_node_or_null("DroneModel") as Node3D
	if model != null:
		var visual := model.get_node_or_null("MountedWeaponVisual")
		var current := str(visual.get_meta("weapon_id")) if (visual != null and visual.has_meta("weapon_id")) else "none"
		if current != weapon_id:
			var attached := DroneCatalog.attach_mounted_weapon(model, weapon_id, 1.0)
			if attached != null:
				attached.set_meta("weapon_id", weapon_id)
	set_physics_process(true)


func get_weapon_id() -> String:
	return weapon_id


func get_ammo() -> int:
	return _ammo


func get_max_ammo() -> int:
	return _max_ammo


func get_ammo_text(is_en: bool) -> String:
	if weapon_id == "none":
		return ""
	return "%s %d/%d" % [DroneWeaponsScript.display_name(weapon_id, is_en), _ammo, _max_ammo]


func _physics_process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_step_rockets(delta)
	if weapon_id == "none" or _ammo <= 0 or _cooldown > 0.0:
		return
	if drone == null or not is_instance_valid(drone):
		return
	var fc: Variant = drone.get("flight_controller")
	if fc == null or not bool(fc.get("state_armed")):
		return
	if Input.is_action_pressed("fire_weapon") or _touch_fire_pressed():
		fire_once()


func _touch_fire_pressed() -> bool:
	var touch := get_node_or_null("/root/TouchControls")
	return touch != null and touch.has_method("is_fire_pressed") \
			and bool(touch.call("is_fire_pressed"))


## Fires one shot if ready; returns true when a shot left the barrel.
func fire_once() -> bool:
	if weapon_id == "none" or _ammo <= 0 or _cooldown > 0.0:
		return false
	if drone == null or not is_instance_valid(drone) or level == null:
		return false
	var drone_xf := drone.global_transform
	var forward := (-drone_xf.basis.z).normalized()
	var muzzle_world := drone_xf * (spec.get("muzzle", Vector3.ZERO) as Vector3)
	_ammo -= 1
	_cooldown = float(spec.get("cooldown", 0.2))
	if weapon_id == "launcher":
		_launch_rocket(muzzle_world, forward)
	else:
		_fire_bullets(muzzle_world, drone_xf.basis, forward)
	_spawn_muzzle_flash(muzzle_world)
	var body := drone as RigidBody3D
	if body != null:
		body.apply_central_impulse(forward * -float(spec.get("recoil", 0.0)))
	return true


func _fire_bullets(muzzle_world: Vector3, basis: Basis, forward: Vector3) -> void:
	var spread := float(spec.get("spread", 0.0))
	var speed := float(spec.get("speed", 200.0))
	var damage := float(spec.get("damage", 20.0))
	var width := 0.9 if weapon_id == "shotgun" else 0.75
	for i in range(int(spec.get("pellets", 1))):
		var dir := (forward + basis.x * _rng.randf_range(-spread, spread)
				+ basis.y * _rng.randf_range(-spread, spread)).normalized()
		TracerScript.acquire(level, muzzle_world, dir, speed, damage,
				drone as CollisionObject3D, Color(1.0, 0.85, 0.25), width, true, [])
	if weapon_id == "shotgun":
		CombatSfxScript.play_rifle(level, muzzle_world, -3.0)
	else:
		CombatSfxScript.play_autocannon(level, muzzle_world, -10.0)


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
	node.global_position = muzzle_world
	var drone_vel := Vector3.ZERO
	var body := drone as RigidBody3D
	if body != null:
		drone_vel = body.linear_velocity
	var velocity := forward * float(spec.get("speed", 80.0)) + drone_vel * 0.4
	_orient_rocket(node, velocity)
	_rockets.append({"node": node, "vel": velocity, "life": ROCKET_LIFE})
	CombatSfxScript.play_boom(level, muzzle_world, -8.0)
	CombatSfxScript.play_shot(level, muzzle_world, -4.0)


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


func _spawn_muzzle_flash(world_pos: Vector3) -> void:
	if _flash_mesh == null:
		_flash_mesh = SphereMesh.new()
		_flash_mesh.radius = 0.07
		_flash_mesh.height = 0.14
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.albedo_color = Color(1.0, 0.82, 0.35)
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(1.0, 0.7, 0.2)
		_flash_mat.emission_energy_multiplier = 3.0
	var flash := MeshInstance3D.new()
	flash.name = "MuzzleFlash"
	flash.mesh = _flash_mesh
	flash.material_override = _flash_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	level.add_child(flash)
	flash.global_position = world_pos
	get_tree().create_timer(0.05).timeout.connect(flash.queue_free)


func _exit_tree() -> void:
	for rocket in _rockets:
		var node := rocket["node"] as Node
		if node != null and is_instance_valid(node):
			node.queue_free()
	_rockets.clear()
