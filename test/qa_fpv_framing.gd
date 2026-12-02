extends Node3D
## FPV framing QA: the small multirotors use a tail-mounted lens so the whole
## airframe (body, camera pod, battery, props) stays inside the frame instead
## of being sliced by the bottom edge or the near plane.
##
## Renders one screenshot per preset and verifies, for every visible mesh:
##  * the lens is outside / behind the airframe,
##  * every mesh AABB corner projects inside the viewport,
##  * no part is closer than the near plane.

const IDS := ["quad5", "freestyle_3", "freestyle_5", "freestyle_7", "grim7m"]
const FOV := 110.0

var _dir := ""
var _errors := 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[FPVFRAME] PASS ", msg)
	else:
		_errors += 1
		push_error("[FPVFRAME] FAIL " + msg)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _run() -> void:
	_dir = OS.get_environment("FPV_FRAME_DIR")
	if _dir.is_empty():
		_dir = "user://fpv_frames"
	DirAccess.make_dir_recursive_absolute(_dir)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.35, 0.62)
	sky_mat.sky_horizon_color = Color(0.75, 0.78, 0.72)
	sky_mat.ground_bottom_color = Color(0.18, 0.17, 0.14)
	sky_mat.ground_horizon_color = Color(0.55, 0.55, 0.48)
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.65
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.30, 0.31, 0.27)
	gm.roughness = 0.95
	ground.material_override = gm
	ground.position.y = -0.35
	add_child(ground)

	var cam := Camera3D.new()
	cam.name = "FPVCamera"
	cam.fov = FOV
	cam.current = true
	add_child(cam)

	for id in IDS:
		var idx := -1
		for i in range(DroneCatalog.count()):
			if str(DroneCatalog.preset(i).get("id", "")) == str(id):
				idx = i
				break
		if idx < 0:
			_check(false, "preset exists: " + str(id))
			continue
		var p := DroneCatalog.preset(idx)
		var holder := Node3D.new()
		holder.name = "Holder_" + str(id)
		add_child(holder)
		var model := DroneCatalog.attach_model(holder, idx)
		if model == null:
			_check(false, "model loads: " + str(id))
			continue
		cam.near = float(p.get("fpv_cam_near", 0.015))
		var local: AABB = DroneCatalog._local_model_bounds(model)
		var box: AABB = model.transform * local
		var extent := maxf(box.size.x, box.size.z)
		var cam_pos := Vector3(0.0,
				box.end.y + maxf(0.02, extent * 0.12),
				box.end.z + maxf(0.08, extent * 0.40))
		var pitch := clampf(float(p.get("fpv_cam_pitch", -10.0)) + 3.0, -18.0, -3.0)
		cam.position = cam_pos
		cam.rotation_degrees = Vector3(pitch, 0.0, 0.0)
		cam.force_update_transform()

		var vp := get_viewport().get_visible_rect().size
		var min_p := Vector2(INF, INF)
		var max_p := Vector2(-INF, -INF)
		var closest := INF
		var behind_cam := false
		var offscreen: Array[String] = []
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var mmin := Vector2(INF, INF)
			var mmax := Vector2(-INF, -INF)
			for s in range(mi.mesh.get_surface_count()):
				var arrays := mi.mesh.surface_get_arrays(s)
				if arrays.is_empty():
					continue
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for v in verts:
					var gp: Vector3 = mi.global_transform * v
					closest = minf(closest, cam.global_position.distance_to(gp))
					if cam.is_position_behind(gp):
						behind_cam = true
						continue
					var sp := cam.unproject_position(gp)
					mmin.x = minf(mmin.x, sp.x)
					mmin.y = minf(mmin.y, sp.y)
					mmax.x = maxf(mmax.x, sp.x)
					mmax.y = maxf(mmax.y, sp.y)
			if mmin.x == INF:
				continue
			min_p = min_p.min(mmin)
			max_p = max_p.max(mmax)
			if mmin.x < 0.0 or mmin.y < 0.0 or mmax.x > vp.x or mmax.y > vp.y:
				offscreen.append("%s=(%.0f,%.0f)-(%.0f,%.0f)" %
						[mi.name, mmin.x, mmin.y, mmax.x, mmax.y])

		print("[FPVFRAME] %-12s box=%s cam=%s pitch=%.1f" %
				[id, box, cam_pos, pitch])
		print("[FPVFRAME]   screen=(%.0f,%.0f)-(%.0f,%.0f) vp=%s closest=%.4f near=%.4f" %
				[min_p.x, min_p.y, max_p.x, max_p.y, vp, closest, cam.near])
		if not offscreen.is_empty():
			print("[FPVFRAME]   offscreen: ", ", ".join(offscreen))
		_check(not box.has_point(cam.global_position),
				"camera is outside the airframe: " + str(id))
		_check(cam.position.z > box.end.z,
				"camera is behind the airframe: " + str(id))
		_check(not behind_cam, "no mesh is behind the lens: " + str(id))
		_check(closest > cam.near + 0.02,
				"nearest mesh clears the near plane: " + str(id))
		_check(min_p.x >= 0.0 and min_p.y >= 0.0
				and max_p.x <= vp.x and max_p.y <= vp.y,
				"whole airframe is inside the frame: " + str(id))

		await _wait_frames(4)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := _dir.path_join(str(id) + ".png")
		var err := img.save_png(path)
		print("[FPVFRAME] ", path, " err=", err)
		holder.queue_free()
		await _wait_frames(2)

	print("[FPVFRAME] errors=", _errors)
	get_tree().quit(1 if _errors > 0 else 0)
