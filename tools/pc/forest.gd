extends "res://maps/lis_forest_freestyle/scripts/setup_collisions.gd"

## Cache only immutable shape resources across a direct Lis restart. No scene
## nodes, mesh instances or physics bodies survive the outgoing flight.
static var restart_shapes := {}


func build_async(yield_cb: Callable = Callable()) -> void:
	# The opaque loading screen is drawn by the canvas. Avoid redrawing
	# the unfinished forest on every collision-building yield.
	var viewport := get_viewport()
	if viewport != null:
		viewport.use_occlusion_culling = true
	var suppress := SceneLoader.is_loading() and not viewport.disable_3d
	var resume := _resume_render.bind(viewport)
	if suppress:
		viewport.disable_3d = true
		tree_exiting.connect(resume, CONNECT_ONE_SHOT)
	await super(yield_cb)
	if suppress:
		tree_exiting.disconnect(resume)
		_resume_render(viewport)


func _resume_render(viewport: Viewport) -> void:
	viewport.disable_3d = false


func _ground_floating_freestyle_structures() -> void:
	var path := "res://tools/pc/forest.res"
	if not ResourceLoader.exists(path):
		super()
		return
	var baked := load(path)
	var count := 0
	for node: MeshInstance3D in get_node("FreestyleGeometry").find_children("FS_*_geo", "MeshInstance3D", true, false):
		if not baked.has_meta(node.name):
			continue
		var entry: Array = baked.get_meta(node.name)
		var mesh: ArrayMesh = entry[1]
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, node.mesh.surface_get_material(i))
		node.transform = entry[0]
		node.mesh = mesh
		count += 1
	print("[PC] grounded meshes=", count, " reused shapes=", restart_shapes.size())
	_shape_cache.merge(restart_shapes)
	restart_shapes.clear()


func _finish_collision_build() -> void:
	for key: String in _shape_cache:
		if key.begins_with("res://") and key.ends_with("|tri"):
			restart_shapes[key] = _shape_cache[key]
	super()
