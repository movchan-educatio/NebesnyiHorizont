extends Node

## Run the scene with a graphics driver. Optional arguments after -- are
## finish indices. Leave empty to verify the whole five-shot approval set.
const Gallery = preload("res://workshop/scripts/freestyle_gallery.gd")
const OUT := "res://qa_shots/atelier/freestyle/approval/"

func _ready() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var gallery := Gallery.new()
	add_child(gallery)
	# Resolve thin metal edges and translucent blades in one supersampled pass.
	gallery.view.msaa_3d = Viewport.MSAA_DISABLED
	gallery.camera.fov = rad_to_deg(2.*atan(.9*tan(deg_to_rad(gallery.camera.fov)*.5)))
	gallery.view.size = Vector2i(3840,2160)
	for frame in 6:
		await RenderingServer.frame_post_draw
	if gallery.size_id != 5 or not gallery.model.has_node("StudioTrim"):
		push_error("Missing Freestyle 5 studio model")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var indices := OS.get_cmdline_user_args()
	if indices.is_empty():
		indices = PackedStringArray(["0","1","3","4","2"])
	var reference: Image
	var hashes := {}
	var failures := 0
	for id in indices:
		var i := id.to_int()
		gallery.tiles[i].pressed.emit()
		if i==1:
			if not gallery.galaxy or gallery.galaxy.get("assigned")!=6 or gallery.model.visible:
				push_error("Galaxy model or finish missing")
				get_tree().quit(1)
				return
			# Settle the new camera's reflection map before reading its viewport.
			for frame in 4:
				await RenderingServer.frame_post_draw
			gallery._redraw()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shot := _image(gallery)
		var file: String = "5_"+gallery.NAMES[i].to_lower().replace(" ","_")+".png"
		var ok := gallery.current == i and gallery.tiles[i].button_pressed
		ok = ok and gallery.view.render_target_update_mode == SubViewport.UPDATE_DISABLED
		ok = ok and shot.get_size()==Vector2i(1920,1080) and shot.save_png(OUT+file)==OK
		var digest := FileAccess.get_sha256(OUT+file)
		if not ok or hashes.has(digest) or digest.is_empty():
			failures += 1
		hashes[digest] = true
		print(file," ",shot.get_size()," ",digest.left(12)," ok=",ok)
		if i==0:
			reference = shot
	if reference:
		gallery.select_finish(0)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var diff := reference.compute_image_metrics(_image(gallery),false)
		print("Factory reset ",diff)
		if diff.max > 1.:
			failures += 1
	print("Freestyle 5 | captures=",hashes.size()," failures=",failures)
	get_tree().quit(failures)

func _image(gallery: Gallery) -> Image:
	var shot := gallery.view.get_texture().get_image()
	shot.resize(1920,1080,Image.INTERPOLATE_LANCZOS)
	return shot
