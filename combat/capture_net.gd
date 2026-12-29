extends MeshInstance3D
## A short-lived, dodgeable net. Only the initial aim uses the drone position.

const SPEED := 26.0
const RADIUS := 1.55
const LIFETIME := 1.85
static var _web: ArrayMesh

var _source: CollisionObject3D
var _target: RigidBody3D
var _combat: Node
var _origin: Vector3
var _velocity: Vector3
var _age := 0.0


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
	net._origin = start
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
		for row in range(-5, 6):
			var edge := absi(row) == 5
			var thickness := 0.019 if edge else 0.008
			st.set_color(Color("ffac38") if edge else Color("272f28"))
			for col in range(-5, 5):
				for corner: int in [0, 1, 2, 2, 1, 3]:
					var x: float = (col + (corner & 1)) * 0.2
					var y := row * 0.2 + (thickness if corner > 1 else -thickness)
					var sag: float = 0.23 * (1.0 - x * x) * (1.0 - y * y)
					st.add_vertex(Vector3(x, y, sag) if axis == 0 else Vector3(y, x, sag))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	st.set_material(mat)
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
		_target.linear_velocity *= 0.45
		_combat.damage_drone(12.0, _target.global_position, _origin)
		queue_free()
		return
	global_position = next
