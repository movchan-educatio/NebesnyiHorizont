extends RefCounted

## Workshop beauty shots: Freestyle gallery editions and design presets.

const Gallery = preload("res://workshop/scripts/galaxy_studio.gd")
const PreviewScene = preload("res://workshop/scenes/workshop_preview.tscn")
const Presets = preload("res://workshop/resources/drone_preset_definition.gd")
const GALLERY_IDS := ["factory", "galaxy", "crystal", "abyss", "violet_storm"]
## Each entry: azimuth, elevation, distance at the start and at the end.
const GALLERY_MOVES := {
	1: [Vector3(12, 30, 440), Vector3(52, 22, 350)],
	2: [Vector3(76, 14, 350), Vector3(38, 26, 405)],
	3: [Vector3(150, 24, 420), Vector3(112, 16, 340)],
	4: [Vector3(20, 58, 470), Vector3(58, 30, 360)],
}
const PRESET_ORDER := ["ukraine", "cyberpunk", "racing_red", "royal_gold", "lava",
	"toxic", "arctic", "electric_blue", "liquid_mercury", "aurora_opal"]


static func gallery(director: Node) -> void:
	var studio = Gallery.new()
	director.get_tree().root.add_child(studio)
	director.get_viewport().msaa_3d = Viewport.MSAA_4X
	await director.wait_frames(20)
	for i in GALLERY_MOVES:
		studio.select_finish(i)
		var move: Array = GALLERY_MOVES[i]
		var dir: String = director.shot_dir("gal_" + GALLERY_IDS[i])
		_pose(studio, move[0])
		await director.wait_frames(12)
		for f in range(60):
			_pose(studio, (move[0] as Vector3).lerp(move[1], ease(f / 59.0, -1.6)))
			await director.grab(dir.path_join("%04d.jpg" % f))


static func _pose(studio: Node3D, pose: Vector3) -> void:
	studio._cur_az = deg_to_rad(pose.x)
	studio._cur_el = deg_to_rad(pose.y)
	studio._cur_dist = pose.z
	studio._apply_camera()


static func _open_preview(director: Node, preset_idx: int) -> Control:
	var preview: Control = PreviewScene.instantiate()
	director.get_tree().root.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.set_idle_sleep_enabled(false)
	preview.load_drone(preset_idx, true)
	var camera: Camera3D = preview.get_workshop_camera()
	camera.set_process(false)
	await director.wait_frames(40)
	return preview


static func _config(preset_id: String, idx: int) -> Resource:
	return Presets.build_configuration(preset_id, idx, str(DroneCatalog.preset(idx).get("id", "")))


static func _orbit(director: Node, preview: Control, yaw: float, pitch: float, fill: float) -> void:
	var model: Node3D = preview.get_current_model()
	var bounds: AABB = director.visual_bounds(model)
	var camera: Camera3D = preview.get_workshop_camera()
	camera.fov = 28.0
	var radius := maxf(bounds.size.x, bounds.size.z) * 0.5
	var distance := radius / tan(deg_to_rad(camera.fov * 0.5)) / fill
	var focus := bounds.get_center()
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.position = focus + direction * distance
	camera.look_at(focus, Vector3.UP)
	preview.mark_dirty(2)


## The airframe comes apart while the camera circles it.
static func exploded(director: Node, preset_idx := 11) -> void:
	var preview: Control = await _open_preview(director, preset_idx)
	preview.apply_configuration(_config("royal_gold", preset_idx))
	var dir: String = director.shot_dir("exploded")
	await director.wait_frames(10)
	for f in range(75):
		if f == 8:
			preview.set_exploded_view(true)
		var s := f / 74.0
		_orbit(director, preview, PI - 0.7 + s * 1.5, 0.5 - s * 0.16, 1.22 - 0.06 * s)
		await director.grab(dir.path_join("%04d.jpg" % f))


## One continuous orbit; the skin changes every half second (one beat).
static func presets(director: Node, preset_idx := 11) -> void:
	var preview: Control = await _open_preview(director, preset_idx)
	var dir: String = director.shot_dir("presets")
	var configs := []
	for id in PRESET_ORDER:
		configs.append(_config(id, preset_idx))
	# Warm up every material once so the capture never shows a loading surface.
	for config in configs:
		preview.apply_configuration(config)
		await director.wait_frames(4)
	var total := PRESET_ORDER.size() * 15
	for f in range(total):
		if f % 15 == 0:
			preview.apply_configuration(configs[f / 15])
		var s := f / float(total - 1)
		_orbit(director, preview, PI - 0.9 + s * 2.1, 0.42 + 0.05 * sin(s * TAU), 0.98 + 0.1 * s)
		await director.grab(dir.path_join("%04d.jpg" % f))
	for id in ["liquid_mercury", "aurora_opal", "ukraine"]:
		preview.apply_configuration(_config(id, preset_idx))
		var close: String = director.shot_dir("skin_" + id)
		await director.wait_frames(10)
		for f in range(60):
			var s2 := f / 59.0
			_orbit(director, preview, PI + 0.5 - s2 * 0.9, 0.62 - s2 * 0.3, 1.25 + 0.2 * s2)
			await director.grab(close.path_join("%04d.jpg" % f))
