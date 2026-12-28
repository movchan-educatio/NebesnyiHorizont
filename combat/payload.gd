## Free-fall bomb / mortar mine / anti-tank mine dropped from the drone.
## The aerodynamic model is shared with BombBallistics so the bomb-sight CCIP
## and the physical body always agree (including wind drift).
class_name Payload
extends RigidBody3D

signal exploded

const ExplosionScript = preload("res://combat/explosion.gd")
const Ballistics = preload("res://combat/ballistics.gd")
const TracerScript = preload("res://combat/tracer.gd")

const PAYLOAD_POOL_CAP := 16
const MAX_ACTIVE_PAYLOADS := 12
static var _payload_pool: Array = []
static var _active_payloads: Array = []
static var _shared_meshes: Dictionary = {}
static var _shared_mats: Dictionary = {}
static var _shared_trail_quad: QuadMesh = null
static var _shared_trail_ramp: GradientTexture1D = null

var damage := 480.0
var blast_radius := 9.0
var arm_time := 0.35
var kind := "vog"
var wind := Vector3.ZERO
## Air targets are small, fast crossings; a free-fall store needs a radio
## proximity fuse to be usable against them.  The fuse only reacts to enemy
## aerial vehicles so ground drops keep their contact fuzing.
const AIR_FUSE_RADIUS := 7.5
## Optional per-munition mass (kg).  When > 0 it overrides the profile mass so
## every drone drops a projectile that matches its own payload_mass.
var mass_override := 0.0

var _age := 0.0
var _exploded := false
var _pooled := false
var _built_kind := ""
var _trail: Trail3D = null


static func prewarm(parent: Node = null) -> void:
	_ensure_trail_resources()
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var root := ExplosionScript.vfx_pool_root(parent)
	if root == null:
		return
	_payload_pool = _payload_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _payload_pool.size() < 2:
		var p := Payload.new()
		p.kind = "vog"
		p._pooled = true
		p.visible = false
		p.freeze = true
		p.sleeping = true
		p.set_physics_process(false)
		root.add_child(p)
		_payload_pool.append(p)


static func acquire(parent: Node, world_pos: Vector3 = Vector3.ZERO,
		init_vel: Vector3 = Vector3.ZERO, cfg: Dictionary = {}) -> Payload:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	_active_payloads = _active_payloads.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	while _active_payloads.size() >= MAX_ACTIVE_PAYLOADS:
		var oldest := _active_payloads.pop_front() as Payload
		if oldest != null and is_instance_valid(oldest):
			oldest.release_to_pool()
	var payload: Payload = null
	while not _payload_pool.is_empty() and payload == null:
		var cand = _payload_pool.pop_back()
		if cand != null and is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion() and (cand as Node).is_inside_tree():
			payload = cand as Payload
	var desired_kind := str(cfg.get("kind", "vog"))
	if payload == null:
		payload = Payload.new()
		payload._apply_cfg(cfg)
		parent.add_child(payload)
	else:
		payload._pooled = false
		payload._exploded = false
		payload._age = 0.0
		for sig_conn in payload.exploded.get_connections():
			payload.exploded.disconnect(sig_conn["callable"])
		for exc in payload.get_collision_exceptions():
			if exc != null and is_instance_valid(exc):
				payload.remove_collision_exception_with(exc)
		payload._apply_cfg(cfg)
		if payload.get_parent() != parent:
			payload.reparent(parent, false)
		if payload._built_kind != desired_kind:
			payload._clear_built_children()
			payload._build()
		payload._reset_runtime_body()
	payload.global_position = world_pos
	payload.linear_velocity = init_vel
	if not _active_payloads.has(payload):
		_active_payloads.append(payload)
	return payload


static func clear_level_pools() -> void:
	for node in _payload_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_payload_pool.clear()
	_active_payloads.clear()


static func clear_caches() -> void:
	clear_level_pools()
	_shared_meshes.clear()
	_shared_mats.clear()
	_shared_trail_quad = null
	_shared_trail_ramp = null


func _apply_cfg(cfg: Dictionary) -> void:
	kind = str(cfg.get("kind", kind))
	mass_override = float(cfg.get("mass_override", 0.0))
	damage = float(cfg.get("damage", 480.0))
	blast_radius = float(cfg.get("blast_radius", 9.0))
	arm_time = float(cfg.get("arm_time", 0.35))
	wind = cfg.get("wind", Vector3.ZERO) as Vector3


func _reset_runtime_body() -> void:
	mass = mass_override if mass_override > 0.0 else Ballistics.mass_for(kind)
	freeze = false
	sleeping = false
	can_sleep = false
	angular_velocity = Vector3.ZERO
	linear_velocity = Vector3.ZERO
	visible = true
	set_physics_process(true)
	if _trail != null and is_instance_valid(_trail):
		_trail.visible = true
		_trail.clear()
		_trail.emitting = true


func _ready() -> void:
	mass = mass_override if mass_override > 0.0 else Ballistics.mass_for(kind)
	gravity_scale = 1.0
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp = 0.01
	angular_damp = 0.15
	if _built_kind != kind:
		_clear_built_children()
		_build()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if _pooled:
		freeze = true
		sleeping = true
		visible = false
		set_physics_process(false)
		if _trail != null and is_instance_valid(_trail):
			_trail.emitting = false
	else:
		sleeping = false
		can_sleep = false


func _physics_process(delta: float) -> void:
	if _pooled:
		return
	_age += delta
	if _exploded:
		return
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var scene := tree.current_scene
	if scene != null and scene.get("_current_wind_vector") != null:
		wind = scene.get("_current_wind_vector")
	Ballistics.apply_drag(self, wind, kind)
	if _age > 60.0 or global_position.y < -40.0:
		release_to_pool()
		return
	if _age > arm_time:
		if _air_proximity_fuse():
			explode()
			return
		var bodies := get_colliding_bodies()
		if not bodies.is_empty():
			explode(bodies[0])


## Radio proximity fuse for airborne targets.  A bomb passing within 7.5 m of
## a helicopter or Shahed detonates, which is what makes payload drops a
## viable alternative to ramming in campaign missions 3 and 4.
func _air_proximity_fuse() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for target in TracerScript.get_cached_air_targets(tree):
		if target == null or not is_instance_valid(target) or not (target is Node3D):
			continue
		if target.get("is_destroyed") == true:
			continue
		if not (target.get("hostile") == true or target.is_in_group("primary_combat_target")):
			continue
		var center: Vector3 = (target as Node3D).global_position + Vector3.UP * 1.0
		if global_position.distance_to(center) <= AIR_FUSE_RADIUS:
			return true
	return false


func _on_body_entered(_body: Node) -> void:
	if _exploded or _age < arm_time:
		return
	call_deferred("explode", _body)


func explode(body: Node = null) -> void:
	if _exploded:
		return
	if not is_inside_tree() or not is_instance_valid(self):
		return
	_exploded = true
	var parent := get_parent()
	var at := global_position + Vector3.UP * 0.6
	if parent != null and is_instance_valid(parent):
		var blast := ExplosionScript.spawn(parent, at, blast_radius, damage)
		if blast != null:
			blast.direct_target = ExplosionScript.damage_owner(body)
			blast.payload_strike = true
	exploded.emit()
	release_to_pool()


func release_to_pool() -> void:
	if _pooled:
		return
	_pooled = true
	_active_payloads.erase(self)
	set_physics_process(false)
	freeze = true
	sleeping = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	visible = false
	if _trail != null and is_instance_valid(_trail):
		_trail.emitting = false
	for sig_conn in exploded.get_connections():
		exploded.disconnect(sig_conn["callable"])
	var root := ExplosionScript.vfx_pool_root(self)
	if root == null or not is_instance_valid(root):
		queue_free()
		return
	_payload_pool = _payload_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if _payload_pool.size() >= PAYLOAD_POOL_CAP:
		queue_free()
		return
	if get_parent() != root:
		call_deferred("reparent", root, false)
	_payload_pool.append(self)


func _clear_built_children() -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	_trail = null
	_built_kind = ""


func _build() -> void:
	_built_kind = kind
	var dark := Color(0.16, 0.17, 0.16)
	var metal := Color(0.46, 0.49, 0.52)
	var olive := Color(0.17, 0.21, 0.11)
	match kind:
		"120mm":
			_build_82mm(0.060, 0.40, 0.18, olive, metal)
		"tm62":
			_build_tm62(olive, dark, metal)
		_:
			_build_82mm(0.041, 0.28, 0.13, olive, metal)
	_build_trail()


static func _shared_box(sz: Vector3) -> BoxMesh:
	var key := "b|%.3f|%.3f|%.3f" % [sz.x, sz.y, sz.z]
	if _shared_meshes.has(key):
		return _shared_meshes[key] as BoxMesh
	var bm := BoxMesh.new()
	bm.size = sz
	_shared_meshes[key] = bm
	return bm


static func _shared_cyl(radius: float, height: float, is_cone: bool = false) -> CylinderMesh:
	var key := "%s|%.4f|%.4f" % ["cone" if is_cone else "cyl", radius, height]
	if _shared_meshes.has(key):
		return _shared_meshes[key] as CylinderMesh
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = 0.0 if is_cone else radius
	mesh.height = height
	mesh.radial_segments = 16
	_shared_meshes[key] = mesh
	return mesh


func _build_82mm(radius: float, length: float, nose: float, body_color: Color,
		metal: Color) -> void:
	# mortar mine body, rounded/ogive nose and tail fins
	_add_cylinder(radius, length, Vector3(0.0, 0.0, 0.0), body_color)
	var cone := _add_cone(radius, nose, Vector3(0.0, -length * 0.5 - nose * 0.5, 0.0),
			body_color)
	_add_cylinder(radius * 0.72, 0.018, Vector3(0.0, -length * 0.5 + 0.01, 0.0),
			metal)
	_add_cylinder(radius * 0.55, 0.055, Vector3(0.0, length * 0.52, 0.0), metal)
	for i in range(4):
		var ang := TAU * float(i) / 4.0
		var mi := MeshInstance3D.new()
		mi.mesh = _shared_box(Vector3(radius * 0.7, 0.075, 0.008))
		mi.position = Vector3(cos(ang) * radius * 0.9, length * 0.60,
				sin(ang) * radius * 0.9)
		mi.rotation.y = ang
		mi.material_override = _mat(metal)
		add_child(mi)
	# yellow band
	_add_cylinder(radius * 1.03, 0.018, Vector3(0.0, length * 0.32, 0.0),
			Color(0.75, 0.30, 0.03))
	var shape := SphereShape3D.new()
	shape.radius = radius * 1.35
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)


func _build_tm62(olive: Color, dark: Color, metal: Color) -> void:
	# flat anti-tank mine with central fuze and carry handle
	_add_cylinder(0.16, 0.075, Vector3.ZERO, olive)
	_add_cylinder(0.165, 0.012, Vector3(0.0, 0.043, 0.0), metal)
	_add_cylinder(0.052, 0.025, Vector3(0.0, 0.065, 0.0), dark)
	_add_cylinder(0.036, 0.012, Vector3(0.0, 0.080, 0.0), metal)
	for sx in [-1, 1]:
		var mi := MeshInstance3D.new()
		mi.mesh = _shared_box(Vector3(0.035, 0.085, 0.34))
		mi.position = Vector3(sx * 0.10, 0.0, 0.0)
		mi.material_override = _mat(dark)
		add_child(mi)
	var shape := CylinderShape3D.new()
	shape.radius = 0.16
	shape.height = 0.09
	var collider := CollisionShape3D.new()
	collider.shape = shape
	add_child(collider)


func _add_cylinder(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_cyl(radius, height, false)
	mi.position = pos
	mi.material_override = _mat(color)
	add_child(mi)
	return mi


func _add_cone(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_cyl(radius, height, true)
	mi.position = pos
	mi.material_override = _mat(color)
	add_child(mi)
	return mi


func _mat(color: Color, metallic: float = 0.28, roughness: float = 0.44) -> StandardMaterial3D:
	var key := "%.3f|%.3f|%.3f|%.2f|%.2f" % [color.r, color.g, color.b, metallic, roughness]
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	m.metallic_specular = 0.54
	_shared_mats[key] = m
	return m


static func _ensure_trail_resources() -> void:
	if _shared_trail_ramp == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([
			Color(0.55, 0.55, 0.55, 0.35),
			Color(0.35, 0.35, 0.35, 0.15),
			Color(0.25, 0.25, 0.25, 0.0),
		])
		gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		_shared_trail_ramp = GradientTexture1D.new()
		_shared_trail_ramp.gradient = gradient
	if _shared_trail_quad == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(0.45, 0.45)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		material.vertex_color_use_as_albedo = true
		var pg := Gradient.new()
		pg.offsets = PackedFloat32Array([0.0, 0.45, 0.90, 1.0])
		pg.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)])
		var ptex := GradientTexture2D.new()
		ptex.width = 32
		ptex.height = 32
		ptex.fill = GradientTexture2D.FILL_RADIAL
		ptex.fill_from = Vector2(0.5, 0.5)
		ptex.fill_to = Vector2(0.95, 0.5)
		ptex.gradient = pg
		material.albedo_texture = ptex
		material.albedo_color = Color(0.6, 0.6, 0.6)
		quad.material = material
		_shared_trail_quad = quad


func _build_trail() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_ensure_trail_resources()
	# Godot 4.8 native Trail3D: smooth ribbon contrail with zero GPUParticles3D compute pass.
	var trail := Trail3D.new()
	trail.name = "PayloadTrail3D"
	trail.lifetime = 0.55
	trail.width = 0.16
	trail.min_section_length = 0.18
	trail.emitting = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _shared_trail_ramp != null and _shared_trail_ramp.gradient != null:
		trail.color_gradient = _shared_trail_ramp.gradient
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.15))
	trail.width_curve = curve
	add_child(trail)
	_trail = trail


func _ramp() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([
		Color(0.55, 0.55, 0.55, 0.35),
		Color(0.35, 0.35, 0.35, 0.15),
		Color(0.25, 0.25, 0.25, 0.0),
	])
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture
