extends Node3D
## Visual check for the prop cross-fade: every Uman drone is rendered from the
## same 3/4 angle twice - disarmed (authored blades) and at 20k RPM (motion
## disc, blades hidden, motor bells still visible).

const IDS := ["quad5", "freestyle_3", "freestyle_5", "freestyle_7"]

var _dir := ""
var _cam: Camera3D


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _shot(tag: String) -> void:
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("[PROPVIS] ", path, " err=", err)


func _run() -> void:
	_dir = OS.get_environment("PROP_VIS_DIR")
	if _dir.is_empty():
		_dir = "user://prop_visual"
	DirAccess.make_dir_recursive_absolute(_dir)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.20, 0.38, 0.65)
	sky_mat.sky_horizon_color = Color(0.78, 0.80, 0.75)
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30.0, 30.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.28, 0.29, 0.26)
	gm.roughness = 0.95
	ground.material_override = gm
	ground.position.y = -0.4
	add_child(ground)

	_cam = Camera3D.new()
	_cam.fov = 46.0
	_cam.near = 0.01
	_cam.current = true
	add_child(_cam)

	for id in IDS:
		var idx := -1
		for i in range(DroneCatalog.count()):
			if str(DroneCatalog.preset(i).get("id", "")) == str(id):
				idx = i
				break
		if idx < 0:
			push_error("[PROPVIS] missing preset " + str(id))
			continue
		var holder := Node3D.new()
		holder.name = "Holder_" + str(id)
		add_child(holder)
		var model := DroneCatalog.attach_model(holder, idx)
		if model == null:
			push_error("[PROPVIS] model failed " + str(id))
			continue
		await _wait_frames(2)
		var box: AABB = model.transform * DroneCatalog._local_model_bounds(model)
		var center := box.get_center()
		var extent := maxf(box.size.x, maxf(box.size.y, box.size.z))
		var dist := extent * 2.0
		_cam.position = center + Vector3(0.82, 0.62, 0.82).normalized() * dist
		_cam.look_at(center, Vector3.UP)
		_cam.force_update_transform()
		DroneCatalog.animate_propellers(model, 1.0 / 60.0, [0.0, 0.0, 0.0, 0.0])
		await _shot("disarmed_" + str(id))
		DroneCatalog.animate_propellers(model, 1.0 / 60.0,
				[20000.0, 20000.0, 20000.0, 20000.0])
		await _shot("fullrpm_" + str(id))
		holder.queue_free()
		await _wait_frames(2)
	print("[PROPVIS] done")
	get_tree().quit(0)
