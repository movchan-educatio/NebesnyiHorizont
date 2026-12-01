class_name FriendlyCombatVehicle
extends CharacterBody3D

signal occupant_changed(driver: Node)
signal health_changed(hp: float, max_hp: float)
signal hit_confirmed(killed: bool)
signal destroyed()

const TracerScript = preload("res://combat/tracer.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const ExplosionScript = preload("res://combat/explosion.gd")

const MODEL_PATH := "res://Assets/vehicles/gaz_tigr_low_poly.glb"
const MAX_SPEED: float = 19.5
const REVERSE_SPEED: float = 9.0
const ACCEL: float = 18.0
const TURN_RATE: float = 1.65
const FIRE_COOLDOWN: float = 0.11
const TURRET_DMG: float = 48.0
const LOOK_SENS: float = 0.0028
const DAMAGE_GROUPS: Array[String] = [
	"infantry_enemy", "ground_enemy", "combat_target", "vehicle",
	"enemy_fpv_drone", "shahed", "recon_uav", "heli"
]

var max_health: float = 340.0
var health: float = 340.0
var is_destroyed: bool = false
var driver: Node3D = null
var move_input: Vector2 = Vector2.ZERO
var firing: bool = false

var turret_yaw_node: Node3D = null
var turret_pitch_node: Node3D = null
var gunner_cam: Camera3D = null
var muzzle_point: Node3D = null

var _speed: float = 0.0
var _cooldown: float = 0.0
var _turret_yaw: float = 0.0
var _turret_pitch: float = 0.0
var _ground_fn: Callable = Callable()


func setup(ground_fn: Callable) -> void:
	_ground_fn = ground_fn


func _ready() -> void:
	add_to_group("friendly_vehicle")
	collision_layer = 4
	collision_mask = 1
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.6
	_build_body()


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.0, 5.1)
	col.shape = box
	col.position = Vector3(0.0, 1.05, 0.0)
	add_child(col)

	var chassis := Node3D.new()
	chassis.name = "Chassis"
	add_child(chassis)

	var hull_loaded := false
	if ResourceLoader.exists(MODEL_PATH):
		var ps := load(MODEL_PATH) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				hull_loaded = true
				var b := _compute_aabb(inst)
				var target_len := 5.2
				var cur_len := maxf(b.size.x, b.size.z)
				var s := target_len / maxf(cur_len, 0.1)
				inst.scale = Vector3.ONE * s
				inst.rotation.y = PI
				var ctr := b.get_center()
				inst.position = Vector3(ctr.x * s, -b.position.y * s, ctr.z * s)
				chassis.add_child(inst)
	if not hull_loaded:
		var fb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.3, 1.7, 5.0)
		fb.mesh = bm
		fb.position = Vector3(0.0, 1.0, 0.0)
		chassis.add_child(fb)

	# Roof RWS Heavy 14.5mm Autocannon Turret
	turret_yaw_node = Node3D.new()
	turret_yaw_node.name = "TurretYaw"
	turret_yaw_node.position = Vector3(0.0, 2.38, -0.15)
	add_child(turret_yaw_node)

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.20, 0.24, 0.14)
	base_mat.roughness = 0.62
	base_mat.metallic = 0.35

	var gun_mat := StandardMaterial3D.new()
	gun_mat.albedo_color = Color(0.11, 0.12, 0.13)
	gun_mat.roughness = 0.35
	gun_mat.metallic = 0.85

	var ped := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.38
	pm.bottom_radius = 0.44
	pm.height = 0.18
	ped.mesh = pm
	ped.material_override = base_mat
	turret_yaw_node.add_child(ped)

	turret_pitch_node = Node3D.new()
	turret_pitch_node.name = "TurretPitch"
	turret_pitch_node.position = Vector3(0.0, 0.18, 0.0)
	turret_yaw_node.add_child(turret_pitch_node)

	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.56, 0.34, 0.62)
	housing.mesh = hm
	housing.material_override = base_mat
	turret_pitch_node.add_child(housing)

	for sx in [-0.14, 0.14]:
		var barrel := MeshInstance3D.new()
		var bmesh := CylinderMesh.new()
		bmesh.top_radius = 0.032
		bmesh.bottom_radius = 0.042
		bmesh.height = 1.45
		barrel.mesh = bmesh
		barrel.material_override = gun_mat
		barrel.rotation_degrees.x = 90.0
		barrel.position = Vector3(sx, 0.04, -0.92)
		turret_pitch_node.add_child(barrel)

	muzzle_point = Node3D.new()
	muzzle_point.name = "MuzzlePoint"
	muzzle_point.position = Vector3(0.0, 0.04, -1.72)
	turret_pitch_node.add_child(muzzle_point)

	gunner_cam = Camera3D.new()
	gunner_cam.name = "GunnerCamera"
	gunner_cam.fov = 66.0
	gunner_cam.near = 0.1
	gunner_cam.far = 2200.0
	gunner_cam.position = Vector3(0.0, 0.56, 0.78)
	turret_pitch_node.add_child(gunner_cam)


func _compute_aabb(node: Node, xform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var acc := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc = xform * (node as MeshInstance3D).mesh.get_aabb()
		has = true
	for c in node.get_children():
		var cx := xform * (c as Node3D).transform if c is Node3D else xform
		var sub := _compute_aabb(c, cx)
		if sub.size.length_squared() > 0.0:
			acc = sub if not has else acc.merge(sub)
			has = true
	return acc


func enter_driver(p_driver: Node3D) -> bool:
	if is_destroyed or driver != null or p_driver == null:
		return false
	driver = p_driver
	_turret_yaw = 0.0
	_turret_pitch = 0.0
	if gunner_cam != null:
		gunner_cam.current = true
	occupant_changed.emit(driver)
	return true


func exit_driver() -> Vector3:
	var out_pos := global_position + global_transform.basis.x * 2.8 + Vector3(0.0, 0.4, 0.0)
	if _ground_fn.is_valid():
		out_pos.y = maxf(out_pos.y, float(_ground_fn.call(out_pos.x, out_pos.z)) + 0.15)
	driver = null
	move_input = Vector2.ZERO
	firing = false
	occupant_changed.emit(null)
	return out_pos


func add_aim_delta(delta_px: Vector2) -> void:
	_turret_yaw -= delta_px.x * LOOK_SENS
	_turret_pitch = clampf(_turret_pitch - delta_px.y * LOOK_SENS, deg_to_rad(-16.0), deg_to_rad(72.0))


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return
	_cooldown = maxf(0.0, _cooldown - delta)

	if driver != null and is_instance_valid(driver):
		var kb := Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_A): kb.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D): kb.x += 1.0
		if Input.is_physical_key_pressed(KEY_W): kb.y += 1.0
		if Input.is_physical_key_pressed(KEY_S): kb.y -= 1.0
		var inp := move_input + kb
		inp.x = clampf(inp.x, -1.0, 1.0)
		inp.y = clampf(inp.y, -1.0, 1.0)

		var target_spd := inp.y * (MAX_SPEED if inp.y >= 0.0 else REVERSE_SPEED)
		_speed = move_toward(_speed, target_spd, ACCEL * delta)
		if absf(inp.x) > 0.05:
			var steer_sign := -1.0 if _speed < -0.5 else 1.0
			rotate_y(-inp.x * TURN_RATE * steer_sign * delta)

		var fwd := -global_transform.basis.z
		velocity.x = fwd.x * _speed
		velocity.z = fwd.z * _speed
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		else:
			velocity.y = maxf(velocity.y, -0.5)
		move_and_slide()
		if _ground_fn.is_valid():
			var gy := float(_ground_fn.call(global_position.x, global_position.z))
			if global_position.y < gy:
				global_position.y = gy
				velocity.y = 0.0

		if turret_yaw_node != null:
			turret_yaw_node.rotation.y = _turret_yaw
		if turret_pitch_node != null:
			turret_pitch_node.rotation.x = _turret_pitch

		var wants_fire := firing or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
				or Input.is_physical_key_pressed(KEY_SPACE)
		if wants_fire and _cooldown <= 0.0:
			_fire_turret()
	else:
		_speed = move_toward(_speed, 0.0, ACCEL * 1.5 * delta)
		if _ground_fn.is_valid():
			var gy := float(_ground_fn.call(global_position.x, global_position.z))
			if absf(global_position.y - gy) > 0.15:
				global_position.y = gy


func _fire_turret() -> void:
	if gunner_cam == null:
		return
	_cooldown = FIRE_COOLDOWN
	var dir := -gunner_cam.global_transform.basis.z.normalized()
	var origin := muzzle_point.global_position if muzzle_point != null else gunner_cam.global_position + dir * 1.4
	var root_scene := get_tree().current_scene if get_tree().current_scene != null else get_parent()
	TracerScript.acquire(root_scene, origin, dir, 225.0, TURRET_DMG, self, Color(1.0, 0.65, 0.22), 1.5, true)
	CombatSfxScript.play_autocannon(self, origin)
	_hit_along_ray(gunner_cam.global_position, dir, 260.0)


func _hit_along_ray(origin: Vector3, dir: Vector3, max_range: float) -> void:
	var best: Node3D = null
	var best_t: float = max_range
	for g in DAMAGE_GROUPS:
		for n in get_tree().get_nodes_in_group(g):
			var t := n as Node3D
			if t == null or not is_instance_valid(t) or t.is_queued_for_deletion():
				continue
			if t == self or t == driver or t.is_in_group("friendly_vehicle") or t.is_in_group("player"):
				continue
			if t.get("dead") == true or t.get("is_destroyed") == true:
				continue
			var center := t.global_position + Vector3(0.0, 1.0, 0.0) if t.is_in_group("ground_enemy") else t.global_position
			var to_t := center - origin
			var along := to_t.dot(dir)
			if along < 1.5 or along > best_t:
				continue
			var perp := (to_t - dir * along).length()
			var tol := 2.4 if t.is_in_group("vehicle") else 1.8
			if perp <= tol:
				best = t
				best_t = along
	if best != null and best.has_method("take_damage"):
		var hp_before: Variant = best.get("health") if "health" in best else null
		best.call("take_damage", TURRET_DMG, best.global_position)
		var killed: bool = not is_instance_valid(best) or best.is_queued_for_deletion()
		if not killed and hp_before != null and "health" in best:
			killed = float(best.get("health")) <= 0.0 and float(hp_before) > 0.0
		hit_confirmed.emit(killed)
		CombatSfxScript.play_hitmarker(self, killed)


func take_damage(amount: float, _pos: Vector3 = Vector3.ZERO) -> void:
	if is_destroyed:
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		is_destroyed = true
		if driver != null and driver.has_method("exit_vehicle"):
			driver.call("exit_vehicle")
		var root_scene := get_tree().current_scene if get_tree().current_scene != null else get_parent()
		if root_scene != null:
			ExplosionScript.spawn(root_scene, global_position + Vector3(0.0, 1.2, 0.0), 4.0)
		destroyed.emit()
		visible = false
		collision_layer = 0
