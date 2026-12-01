class_name HomingMissile
extends Node3D

signal detonated(hit_target: bool, hit_pos: Vector3)

const ExplosionScript = preload("res://combat/explosion.gd")
const FUSE_RADIUS: float = 3.4
const SMOKE_INTERVAL: float = 0.035
const SMOKE_LIFE: float = 0.6

@export var target: Node3D = null
@export var speed: float = 95.0
@export var turn_rate: float = 4.0
@export var damage: float = 180.0
@export var blast_radius: float = 8.0
@export var max_life: float = 7.5
var owner_node: Node = null

var _vel: Vector3 = Vector3.ZERO
var _active: bool = false
var _life: float = 0.0
var _smoke_timer: float = 0.0
var _smoke_puffs: Array[Dictionary] = []
var _smoke_mesh: SphereMesh = null
var _smoke_mat: StandardMaterial3D = null


func _ready() -> void:
	if get_child_count() == 0:
		_build_mesh()
	_smoke_mesh = SphereMesh.new()
	_smoke_mesh.radius = 0.18
	_smoke_mesh.height = 0.36
	_smoke_mesh.radial_segments = 6
	_smoke_mesh.rings = 3
	_smoke_mat = StandardMaterial3D.new()
	_smoke_mat.albedo_color = Color(0.8, 0.8, 0.8, 0.5)
	_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func launch(origin: Vector3, dir: Vector3, p_target: Node3D, p_owner: Node = null) -> void:
	target = p_target
	owner_node = p_owner
	var d: Vector3 = dir.normalized()
	if d.is_zero_approx():
		d = Vector3.FORWARD
	global_position = origin
	_vel = d * speed
	_orient_to_velocity()
	_life = 0.0
	_active = true


func _physics_process(delta: float) -> void:
	_update_smoke(delta)
	if not _active:
		return
	_life += delta
	if _life > max_life:
		_detonate(false)
		return

	if _target_alive():
		var desired: Vector3 = target.global_position - global_position
		if not desired.is_zero_approx():
			desired = desired.normalized()
			var cur: Vector3 = _vel.normalized()
			var angle: float = cur.angle_to(desired)
			var max_step: float = turn_rate * delta
			var new_dir: Vector3 = desired
			if angle > max_step and angle > 0.0001:
				var axis: Vector3 = cur.cross(desired)
				if axis.length_squared() < 0.000001:
					axis = cur.cross(Vector3.UP)
					if axis.length_squared() < 0.000001:
						axis = Vector3.RIGHT
				new_dir = cur.rotated(axis.normalized(), max_step)
			_vel = new_dir.normalized() * speed

	var from: Vector3 = global_position
	var to: Vector3 = from + _vel * delta
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	if owner_node is CollisionObject3D:
		query.exclude = [(owner_node as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(query)

	global_position = to
	_orient_to_velocity()
	_emit_smoke(delta)

	if not hit.is_empty():
		global_position = hit.get("position", to) as Vector3
		var near: bool = _target_alive() and target.global_position.distance_to(global_position) <= blast_radius
		_detonate(near)
		return
	if _target_alive() and global_position.distance_to(target.global_position) <= FUSE_RADIUS:
		_detonate(true)


func _target_alive() -> bool:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return false
	if target.get("is_destroyed") == true or target.get("dead") == true:
		return false
	var hp: Variant = target.get("health")
	if hp != null and float(hp) <= 0.0:
		return false
	var ph: Variant = target.get("phase")
	if ph != null and (int(ph) == 5 or int(ph) == 6):
		return false
	return true


func _orient_to_velocity() -> void:
	if _vel.length_squared() < 0.0001 or not is_inside_tree():
		return
	var dir: Vector3 = _vel.normalized()
	var up: Vector3 = Vector3.UP
	if absf(dir.dot(up)) > 0.98:
		up = Vector3.RIGHT
	look_at(global_position + dir, up)


func _detonate(hit_target: bool) -> void:
	if not _active:
		return
	_active = false
	var pos: Vector3 = global_position
	var scene: Node = get_tree().current_scene

	if ExplosionScript != null and scene != null:
		# Blast damage is applied below, so the explosion node deals none.
		ExplosionScript.spawn(scene, pos, 1.35, 0.0)

	var hurt: Dictionary = {}
	if target != null and is_instance_valid(target):
		_damage(target, pos, hurt)
	for grp in ["air_target", "ground_enemy", "infantry_enemy", "vehicle", "combat_target"]:
		for n in get_tree().get_nodes_in_group(grp):
			var t: Node3D = n as Node3D
			if t == null or not is_instance_valid(t) or hurt.has(t.get_instance_id()):
				continue
			if t.is_in_group("player") or t.is_in_group("friendly_vehicle"):
				continue
			if t.global_position.distance_to(pos) <= blast_radius:
				_damage(t, pos, hurt)

	detonated.emit(hit_target, pos)
	queue_free()


func _damage(t: Node3D, pos: Vector3, hurt: Dictionary) -> void:
	hurt[t.get_instance_id()] = true
	if t.has_method("take_damage"):
		t.call("take_damage", damage, pos)


func _build_mesh() -> void:
	var olive: StandardMaterial3D = _mat(Color(0.28, 0.32, 0.18))
	var steel: StandardMaterial3D = _mat(Color(0.12, 0.13, 0.15))
	olive.roughness = 0.9
	steel.metallic = 0.6
	steel.roughness = 0.4

	# Missile points along -Z so look_at aligns the nose with velocity.
	var body: CylinderMesh = CylinderMesh.new()
	body.top_radius = 0.1
	body.bottom_radius = 0.1
	body.height = 1.6
	body.radial_segments = 8
	body.rings = 1
	_add_mesh(body, olive, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))

	var nose: CylinderMesh = CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.1
	nose.height = 0.4
	nose.radial_segments = 8
	nose.rings = 1
	_add_mesh(nose, steel, Vector3(0.0, 0.0, -1.0), Vector3(-90.0, 0.0, 0.0))

	for i in 4:
		var fin: BoxMesh = BoxMesh.new()
		fin.size = Vector3(0.02, 0.28, 0.3)
		var ang: float = float(i) * 90.0
		var fin_node: MeshInstance3D = _add_mesh(fin, steel, Vector3.ZERO, Vector3(0.0, 0.0, ang))
		fin_node.position = Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(ang))) * Vector3(0.0, 0.14, 0.6)

	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 0.09
	disc.bottom_radius = 0.09
	disc.height = 0.02
	disc.radial_segments = 8
	disc.rings = 1
	var glow: StandardMaterial3D = StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.55, 0.15)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.5, 0.1)
	glow.emission_energy_multiplier = 2.0
	_add_mesh(disc, glow, Vector3(0.0, 0.0, 0.81), Vector3(90.0, 0.0, 0.0))


func _mat(c: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _emit_smoke(delta: float) -> void:
	_smoke_timer -= delta
	if _smoke_timer > 0.0 or _smoke_mesh == null:
		return
	_smoke_timer = SMOKE_INTERVAL
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _smoke_mesh
	mi.material_override = _smoke_mat.duplicate() as Material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(mi)
	mi.global_position = global_position + global_transform.basis.z * 0.85
	_smoke_puffs.append({"node": mi, "age": 0.0})


func _update_smoke(delta: float) -> void:
	var i: int = _smoke_puffs.size() - 1
	while i >= 0:
		var puff: Dictionary = _smoke_puffs[i]
		var node: MeshInstance3D = puff["node"] as MeshInstance3D
		var age: float = float(puff["age"]) + delta
		if node == null or not is_instance_valid(node) or age >= SMOKE_LIFE:
			if node != null and is_instance_valid(node):
				node.queue_free()
			_smoke_puffs.remove_at(i)
		else:
			puff["age"] = age
			var k: float = age / SMOKE_LIFE
			node.scale = Vector3.ONE * (1.0 + k * 2.0)
			var m: StandardMaterial3D = node.material_override as StandardMaterial3D
			if m != null:
				m.albedo_color.a = 0.5 * (1.0 - k)
		i -= 1


func _exit_tree() -> void:
	for puff in _smoke_puffs:
		var node: MeshInstance3D = puff["node"] as MeshInstance3D
		if node != null and is_instance_valid(node):
			node.queue_free()
	_smoke_puffs.clear()
