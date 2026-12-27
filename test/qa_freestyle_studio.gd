extends "res://test/qa_workshop_art.gd"

# Keep comparison lenses and distances independent of the production camera.
const ANGLES := {
	"front": Vector3(0, 0.13, -1),
	"side": Vector3(1, 0.13, 0),
	"detail": Vector3(0.56, 0.32, -1),
	"45": Vector3(1, 0.65, -1),
	"daylight": Vector3(1, 0.65, -1),
}

func _run() -> void:
	if base.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	if Global.startup:
		Global.initialize()
	var folder := base.path_join(RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(folder)
	var args := OS.get_cmdline_user_args()
	if args.has("gallery"):
		await _gallery(folder)
		get_tree().quit(int(failures != 0))
		return
	rig = Rig.new()
	add_child(rig)
	rig._ensure_rig()
	rig._viewport.size = Vector2i(1280, 800)
	rig._viewport.msaa_3d = Viewport.MSAA_2X
	rig._studio_env.apply_quality_level(2)
	Engine.max_fps = 0
	for idx in DroneCatalog.count():
		if not args.is_empty() and not args.has("scale") and str(idx) not in args:
			continue
		if not rig._ensure_model_loaded(idx):
			failures += 1
			continue
		var cfg := Designs.build_configuration("factory", idx)
		var model := rig._current_model
		Custom.apply_configuration_to_model(model, idx, cfg, 2, false, "", true)
		var bounds := MenuUI.preview_world_bounds(model)
		rig._model_bounds = bounds
		rig._studio_env.set_lighting_mode("STUDIO")
		rig._studio_env.fit_floor_to_bounds(bounds)
		rig._studio_env.set_design(cfg, model)
		rig._frame_camera_isometric()
		print("BOUNDS ", idx, " ", bounds, " camera=", rig._camera.position)
		var path := folder.path_join("%02d_" % idx)
		if args.has("scale"):
			# Use the same daylight, lens and normalized span for every exhibit.
			rig._studio_env.set_lighting_mode("DAYLIGHT")
			var target := bounds.get_center() - Vector3.UP * 0.04
			rig._camera.fov = 28
			rig._camera.position = target + ANGLES["45"].normalized() * 2.55
			rig._camera.look_at(target)
			await _capture(path + "scale")
			continue
		await _capture(path + "hero")
		var freestyle := idx in [10, 11, 12]
		if freestyle:
			await _measure(idx)
		for angle in ANGLES:
			if not freestyle and angle != "45":
				continue
			if angle == "daylight":
				rig._studio_env.set_lighting_mode("DAYLIGHT")
			var focus := bounds.get_center() - Vector3.UP * bounds.size.y * 0.17
			var distance := 1.99
			if angle == "detail":
				distance = 0.77
				focus += Vector3(0, -0.035, -0.105)
			rig._camera.fov = 28
			rig._camera.position = focus + (ANGLES[angle] as Vector3).normalized() * distance
			rig._camera.look_at(focus)
			await _capture(path + angle)
	print("STUDIO failures=", failures)
	get_tree().quit(int(failures != 0))

func _capture(path: String) -> void:
	rig._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for frame in 3:
		await RenderingServer.frame_post_draw
	var shot := rig._viewport.get_texture().get_image()
	if shot.get_size() != rig._viewport.size or shot.save_png(path + ".png") != OK:
		failures += 1

func _measure(idx: int) -> void:
	for frame in 8:
		await RenderingServer.frame_post_draw
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for frame in 40:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print("TIMING %d median=%.2f p95=%.2f calls=%d texture_MiB=%.2f" % [
		idx, (times[19] + times[20]) * 0.5, times[37],
		rig._viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0])


func _gallery(folder: String) -> void:
	var gallery := preload("res://workshop/scripts/freestyle_gallery.gd").new()
	add_child(gallery)
	for frame in 6:
		await RenderingServer.frame_post_draw
	for inches in [5, 3, 7]:
		gallery.load_exhibit(inches)
		var seen := {}
		for index in gallery.NAMES.size():
			gallery.select_finish(index)
			for frame in 3:
				await RenderingServer.frame_post_draw
			var name_id := "%d_%s" % [inches, gallery.FINISH_IDS[index]]
			var path := folder.path_join(name_id + ".png")
			var shot := gallery.view.get_texture().get_image()
			if shot.save_png(path) != OK:
				failures += 1
			var digest := FileAccess.get_sha256(path)
			if digest.is_empty() or seen.has(digest) or gallery.current != index:
				failures += 1
			seen[digest] = true
			print("EXHIBIT ", name_id, " ", digest.left(10))
	print("GALLERY failures=", failures)
