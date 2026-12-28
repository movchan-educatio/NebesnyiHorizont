extends Area3D
## Static batch members are identified by their shape owner, never by proximity.
## This layer is additive: normal raycasts and drone collision still see layer 1.
const LAYER := 1 << 27
const Visuals := preload("res://combat/field_visuals.gd")
const Effect := preload("res://combat/field_effect.gd")
const PROPS := ["wooden_crate_02", "wooden_military_crate", "barrel_01", "barrel_02",
		"concrete_road_barrier", "portable_generator", "tree_stump_01", "shipping_container_cc0",
		"modular_chainlink_fence", "street_lamp_02", "utility_box_01", "compost_bags",
		"metal_trash_can", "old_tyre"]


static func register_props(body: StaticBody3D, prop: String) -> void:
	if prop not in PROPS:
		return
	var visual := body.get_parent().get_node_or_null(String(body.name).trim_suffix("_Col")) as MultiMeshInstance3D
	register(body, visual)


static func register(body: StaticBody3D, visual: MultiMeshInstance3D,
		second: MultiMeshInstance3D = null, indices := PackedInt32Array()) -> void:
	if visual == null or Visuals.level_for(body) == null:
		return
	if indices.is_empty() and body.get_child_count() != visual.multimesh.instance_count:
		return
	body.set_meta(&"field_mesh", visual)
	if second != null:
		body.set_meta(&"field_leaves", second)
	if not indices.is_empty():
		body.set_meta(&"field_indices", indices)
	body.collision_layer |= LAYER
	body.add_to_group(&"field_breakable")


var _probe: ShapeCast3D
var _last := Transform3D.IDENTITY
var _first := true


func mount(vehicle: Node3D, size: Vector3) -> void:
	name = "FrontContact"
	collision_layer = 0
	collision_mask = LAYER
	monitorable = false
	var sensor := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x * 1.04, minf(2.2, size.y), 1.3)
	sensor.shape = box
	sensor.position = Vector3(0, box.size.y * 0.5, -size.z * 0.5)
	add_child(sensor)
	body_shape_entered.connect(_contact)
	vehicle.add_child(self)
	# Jolt can omit static bodies from area signals. Reuse the sensor shape
	# for a short forward sweep without allocating query arrays each step.
	_probe = ShapeCast3D.new()
	_probe.shape = box
	_probe.position = sensor.position
	_probe.target_position = Vector3.FORWARD * 0.25
	_probe.collision_mask = LAYER
	_probe.max_results = 6
	_probe.enabled = false
	add_child(_probe)


func _physics_process(_delta: float) -> void:
	if not monitoring or get_parent().is_destroyed:
		set_physics_process(false)
		return
	if not _first and _last.is_equal_approx(global_transform):
		return
	_first = false
	_last = global_transform
	_probe.force_shapecast_update()
	for i in _probe.get_collision_count():
		strike(_probe.get_collider(i), _probe.get_collider_shape(i))


func _contact(_rid: RID, body: Node3D, index: int, _local: int) -> void:
	if not get_parent().is_destroyed:
		strike(body, index)


static func strike(body: Object, shape_index: int) -> void:
	if not body is StaticBody3D or not body.has_meta(&"field_mesh") or shape_index < 0:
		return
	var batch := body as StaticBody3D
	var owner_id := batch.shape_find_owner(shape_index)
	var part := batch.shape_owner_get_owner(owner_id) as CollisionShape3D
	if part == null or part.disabled or part.has_meta(&"broken"):
		return
	var idx := part.get_index()
	if batch.has_meta(&"field_indices"):
		idx = batch.get_meta(&"field_indices")[idx]
	if idx < 0:
		return
	part.set_meta(&"broken", true)
	# Physics callbacks run while the server is flushing. Mark synchronously,
	# then commit before the next physics step. Other shapes keep their IDs.
	part.set_deferred(&"disabled", true)
	var mesh: MultiMeshInstance3D = batch.get_meta(&"field_mesh")
	_topple(mesh, idx)
	if batch.has_meta(&"field_leaves"):
		_topple(batch.get_meta(&"field_leaves"), idx)
	if part.has_meta(&"field_trim"):
		var trim: Array = part.get_meta(&"field_trim")
		var details: MultiMeshInstance3D = trim[0]
		var floor_y := details.to_local(part.global_position).y - (part.shape as BoxShape3D).size.y * 0.5
		for offset in int(trim[2]):
			_topple(details, trim[1] + offset, floor_y)
	var origin := part.global_position
	if part.shape is CylinderShape3D:
		origin.y -= maxf(0.0, part.shape.height * 0.5 - 0.55)
	elif part.shape is BoxShape3D:
		origin.y -= maxf(0.0, part.shape.size.y * 0.5 - 0.75)
	elif part.shape is ConcavePolygonShape3D:
		origin.y -= maxf(0.0, mesh.multimesh.mesh.get_aabb().size.y * 0.5 - 0.75)
	Effect.spawn(batch, origin, Effect.Mode.BREAK)


static func _topple(batch: MultiMeshInstance3D, index: int, floor_y := INF) -> void:
	var mm := batch.multimesh
	if index >= mm.instance_count:
		return
	var xf := mm.get_instance_transform(index)
	# A non-singular sub-pixel transform avoids NaN normals on Metal.
	mm.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001),
			xf.origin - Vector3.UP * 40.0))
	var camera := batch.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_squared_to(batch.global_transform * xf.origin) > 90000.0:
		return
	if batch.get_tree().get_node_count_in_group(&"falling_sections") >= 12:
		return
	var piece := MeshInstance3D.new()
	piece.mesh = mm.mesh
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.material_override = batch.material_override
	piece.transform = xf
	batch.add_child(piece)
	piece.add_to_group(&"falling_sections")
	var end := xf
	end.basis = Basis(Vector3.RIGHT, 1.38) * xf.basis
	var base_height := minf(floor_y, (xf * mm.mesh.get_aabb()).position.y)
	end.origin.y += base_height - (end * mm.mesh.get_aabb()).position.y - 0.08
	var tw := piece.create_tween()
	tw.tween_property(piece, "transform", end, 0.62).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(1.4)
	tw.tween_property(piece, "scale", piece.scale * 0.001, 0.65)
	tw.tween_callback(piece.queue_free)


static func blast(source: Node3D, radius: float) -> void:
	if radius <= 0.0 or Visuals.level_for(source) == null:
		return
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = minf(radius, 12.0)
	query.shape = sphere
	query.collision_mask = LAYER
	query.transform = Transform3D(Basis.IDENTITY, source.global_position)
	for hit in source.get_world_3d().direct_space_state.intersect_shape(query, 16):
		strike(hit.collider, hit.shape)
