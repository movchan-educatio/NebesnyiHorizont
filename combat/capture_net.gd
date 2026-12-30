extends MeshInstance3D
## A short-lived, dodgeable net. Only the initial aim uses the drone position.

const SPEED := 26.0
const RADIUS := 1.05
const GRID_HALF := 7
const SEGMENTS := GRID_HALF * 3
const LIFETIME := 1.85
static var _web: ArrayMesh

var _source: CollisionObject3D
var _target: RigidBody3D
var _combat: Node
var _velocity: Vector3
var _age := 0.0
var wrap_center: Vector3
var wrap_radius: float


static func launch(source: CollisionObject3D, target: RigidBody3D, start: Vector3, combat: Node) -> bool:
	if not is_instance_valid(target) or not is_instance_valid(combat) or not combat.can_take_damage():
		return false
	var controller = target.get("flight_controller")
	if controller == null or not controller.state_armed:
		return false
	var offset := target.global_position - start
	if offset.length() > 38.0 or offset.length() < 2.0:
		return false
	var net = new()
	net.name = "CaptureNet"
	net._source = source
	net._target = target
	net._combat = combat
	net._velocity = (offset.normalized() * SPEED + target.linear_velocity.limit_length(12.0) * 0.7).normalized() * SPEED
	source.get_parent().add_child(net)
	net.global_position = start
	net.look_at(start + net._velocity, Vector3.RIGHT if absf(net._velocity.y) > SPEED * 0.98 else Vector3.UP)
	net.scale = Vector3.ONE * 0.1
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _web == null:
		_web = _build_web()
	net.mesh = _web
	net.reset_physics_interpolation()
	var level := combat.get_parent()
	if level != null and level.has_method("report_incoming_fire"):
		level.call("report_incoming_fire", start, "NET" if MenuUI.is_english() else "СІТКА")
	return true


static func _build_web() -> ArrayMesh:
	# One shared draw surface with contrasting perimeter cords and a bowed center.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 2:
		for row in range(-GRID_HALF, GRID_HALF + 1):
			var edge := absi(row) == GRID_HALF
			var thickness := 0.019 if edge else 0.006
			st.set_color(Color("ffac38") if edge or row == 0 else Color("272f28"))
			# Subdivide each cord between knots so it bends around the airframe.
			for col in range(-SEGMENTS, SEGMENTS):
				for corner: int in [0, 1, 2, 2, 1, 3]:
					var x: float = (col + (corner & 1)) / float(SEGMENTS)
					var y := row / float(GRID_HALF) + (thickness if corner > 1 else -thickness)
					var sag: float = 0.23 * (1.0 - x * x) * (1.0 - y * y)
					st.add_vertex(Vector3(x, y, sag) if axis == 0 else Vector3(y, x, sag))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	st.set_material(mat)
	st.index()
	return st.commit()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME or not is_instance_valid(_target) or not is_instance_valid(_combat) \
			or not _combat.can_take_damage() or _target.get("flight_controller") == null \
			or not _target.get("flight_controller").state_armed:
		queue_free()
		return
	var radius := RADIUS * smoothstep(0.0, 0.28, _age) + 0.08
	scale = Vector3.ONE * radius
	var next := global_position + _velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	if is_instance_valid(_source):
		query.exclude = [_source.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider != _target:
		queue_free()
		return
	var nearest := Geometry3D.get_closest_point_to_segment(_target.global_position, global_position, next)
	if nearest.distance_squared_to(_target.global_position) <= radius * radius:
		if _combat.capture_drone(_target):
			_bind_to_drone()
		else:
			queue_free()
		return
	global_position = next


func _bind_to_drone() -> void:
	set_physics_process(false)
	reparent(_target)
	_target.connect("respawned", queue_free, CONNECT_ONE_SHOT)
	_measure_airframe()
	# Only the net that made contact needs its own mesh. Keep all three
	# poses in drone space so the closed net follows the falling airframe.
	var arrays := _web.surface_get_arrays(0)
	var flat: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pocket := _wrap_shape(flat, 0.58, 1.35)
	var closed := _wrap_shape(flat, 1.0, 1.0)
	arrays[Mesh.ARRAY_VERTEX] = transform * flat
	var caught := ArrayMesh.new()
	caught.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	caught.add_blend_shape("Pocket")
	caught.add_blend_shape("Closed")
	caught.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [pocket, closed])
	caught.surface_set_material(0, _web.surface_get_material(0))
	transform = Transform3D.IDENTITY
	mesh = caught
	reset_physics_interpolation()
	var wrap := create_tween()
	wrap.tween_property(self, "blend_shapes/Pocket", 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	wrap.tween_property(self, "blend_shapes/Pocket", 0.0, 0.32)
	wrap.parallel().tween_property(self, "blend_shapes/Closed", 1.0, 0.32)


func _measure_airframe() -> void:
	# Measure in local axes, including the propellers and suspended payload.
	var bounds := AABB()
	var parts: Array[AABB] = []
	var model := _target.get_node_or_null("DroneModel")
	if model != null:
		var inverse := _target.global_transform.affine_inverse()
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if part.mesh != null and part.is_visible_in_tree():
				var box := (inverse * part.global_transform) * part.get_aabb()
				parts.append(box)
				bounds = bounds.merge(box)
	if parts.is_empty():
		var size: Vector3 = DroneCatalog.preset(Global.drone_preset).dimensions
		bounds = AABB(-size * 0.5, size)
		parts.append(bounds)
	wrap_center = bounds.get_center()
	# Fit the sphere to actual parts rather than the empty corners of the
	# overall bounding box. Allow a little clearance between cords and rotors.
	for box in parts:
		var farthest := (box.get_center() - wrap_center).abs() + box.size * 0.5
		wrap_radius = maxf(wrap_radius, farthest.length())
	wrap_radius += 0.008


func _wrap_shape(flat: PackedVector3Array, coverage: float, slack: float) -> Array:
	var frame := basis.orthonormalized()
	var points := PackedVector3Array()
	points.resize(flat.size())
	for i in flat.size():
		var uv := Vector2(flat[i].x, flat[i].y)
		# All four edges travel around the sides and meet at the opposite pole.
		var radius := minf(1.0, maxf(absf(uv.x), absf(uv.y)))
		var angle := PI * coverage * radius
		# Gather the loose ends in a twist as the weighted rim closes.
		var radial := uv.normalized().rotated(coverage * (radius - 0.5) * 2.8) * sin(angle)
		var dir := frame * Vector3(radial.x, radial.y, cos(angle))
		points[i] = wrap_center + dir * wrap_radius * slack
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = points
	return shape
