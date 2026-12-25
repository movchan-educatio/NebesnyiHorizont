## Offline tool: renders clean 1280x720 menu previews for the four active
## mobile maps and writes them to res://Assets/Branding/mobile_map_<id>.png.
##
## Set MOBILE_PREVIEW_DIR to save review frames outside the branding assets.
## In review mode MOBILE_PREVIEW_MAP can select one map by ID.
## Run with a real renderer (not --headless):
##   godot --path . res://tools/capture_mobile_map_previews.tscn
extends Node3D

const OUT_W := 1280
const OUT_H := 720
const SETTLE_FRAMES := 90
const SHOT_FRAMES := 6

const MAPS: Array[Dictionary] = [
	{"id": "oilrig", "path": "res://sceneries/OilRigLevel.tscn"},
	{"id": "lis_forest_freestyle", "path": "res://sceneries/LisLevel.tscn"},
	{"id": "airport", "path": "res://sceneries/AirportLevel.tscn"},
	{"id": "ruins", "path": "res://sceneries/RuinsLevel.tscn"},
]


var review_dir := OS.get_environment("MOBILE_PREVIEW_DIR")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_warning("capture_mobile_map_previews: needs a rendering display server, not --headless.")
		print("[PREVIEW] headless display server - nothing captured")
		get_tree().quit(1)
		return
	if not review_dir.is_empty() and DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(review_dir)) != OK:
		push_error("Cannot create preview directory")
		get_tree().quit(1)
		return
	DisplayServer.window_set_size(Vector2i(OUT_W, OUT_H))
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.size = Vector2i(OUT_W, OUT_H)
	for _i in range(4):
		await get_tree().process_frame
	var saved := 0
	var only := OS.get_environment("MOBILE_PREVIEW_MAP") if not review_dir.is_empty() else ""
	var expected := MAPS.size() if only.is_empty() else 1
	for m in MAPS:
		if not only.is_empty() and only != m["id"]:
			continue
		if await _capture_map(str(m["id"]), str(m["path"])):
			saved += 1
	print("[PREVIEW] saved %d/%d previews" % [saved, expected])
	get_tree().quit(int(saved != expected))


func _capture_map(map_id: String, scene_path: String) -> bool:
	var tree := get_tree()
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = map_id
	var packed := load(scene_path) as PackedScene
	if packed == null:
		push_warning("capture_mobile_map_previews: cannot load %s" % scene_path)
		return false
	var level := packed.instantiate() as Node3D
	if level == null:
		return false
	tree.root.add_child(level)
	tree.current_scene = level
	var deadline := Time.get_ticks_msec() + 120000
	while level.get("is_level_ready") != true:
		if Time.get_ticks_msec() >= deadline:
			push_error("Map not ready: " + map_id)
			tree.current_scene = self
			level.queue_free()
			await tree.process_frame
			return false
		await tree.process_frame
	for i in range(SETTLE_FRAMES):
		await tree.process_frame
		_hide_ui(level)
	await tree.physics_frame
	await tree.physics_frame
	_disable_drone(level)
	_hide_ui(level)

	var cam := Camera3D.new()
	cam.name = "PreviewCamera"
	cam.fov = 58.0
	cam.near = 0.25
	cam.far = 2800.0
	level.add_child(cam)

	var best_img: Image = null
	var best_score := -INF
	var preferred_img: Image = null
	var captured := 0
	var poses := _candidate_poses(map_id, level)
	for index in poses.size():
		var pose := poses[index]
		var pos: Vector3 = pose["pos"]
		var target: Vector3 = pose["target"]
		cam.global_position = pos
		cam.look_at(target, Vector3.UP)
		var blocked := _is_blocked(level, pos, target)
		for _f in range(SHOT_FRAMES):
			cam.current = true
			get_viewport().scaling_3d_scale = 1.0
			_hide_ui(level)
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img == null:
			continue
		# The first pose is composed for the menu's center crop. Contrast
		# alone can favor sun glare on the water or a roof in the foreground.
		if index == 0 and not blocked:
			preferred_img = img
		if not review_dir.is_empty() and captured < 3:
			var path := review_dir.path_join("%s_view_%d.png" % [map_id, captured + 1])
			if img.save_png(path) == OK:
				captured += 1
				print("[PREVIEW] ", map_id, " view=", captured, " eye=", pos, " target=", target,
						" fov=", cam.fov, " size=", img.get_size(), " blocked=", blocked,
						" draws=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
						" primitives=", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		var score := _score_image(img) - (1.0 if blocked else 0.0)
		if score > best_score:
			best_score = score
			best_img = img
	var ok := false
	if preferred_img != null:
		best_img = preferred_img
	if best_img != null:
		best_img.convert(Image.FORMAT_RGB8)
		if best_img.get_width() != OUT_W or best_img.get_height() != OUT_H:
			best_img.resize(OUT_W, OUT_H, Image.INTERPOLATE_LANCZOS)
		var out_path := ProjectSettings.globalize_path(
				"res://Assets/Branding/mobile_map_%s.png" % map_id)
		if not review_dir.is_empty():
			out_path = review_dir.path_join("mobile_map_%s.png" % map_id)
		var err := best_img.save_png(out_path)
		print("[PREVIEW] %s -> %s (%s, err %d)" % [map_id, out_path,
				"preferred" if preferred_img != null else "fallback", err])
		ok = err == OK and (review_dir.is_empty() or captured == 3)
	else:
		push_warning("capture_mobile_map_previews: no image for %s" % map_id)
	tree.current_scene = self
	level.queue_free()
	await tree.process_frame
	await tree.process_frame
	return ok


func _disable_drone(level: Node) -> void:
	var drone := level.get_node_or_null("Drone") as Node3D
	if drone == null:
		return
	if drone is RigidBody3D:
		(drone as RigidBody3D).freeze = true
	drone.visible = false
	drone.process_mode = Node.PROCESS_MODE_DISABLED


## Hides every CanvasLayer (level HUD, /root/TouchControls, loading overlays)
## and stray Controls so no UI is ever part of the preview.
func _hide_ui(level: Node) -> void:
	var root := get_tree().root
	for n in root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in level.find_children("*", "Control", true, false):
		(n as Control).visible = false


func _ground_y(level: Node, x: float, z: float) -> float:
	if level.has_method("_terrain_height_at"):
		return float(level.call("_terrain_height_at", x, z))
	if level.has_method("_find_ground_y"):
		return float(level.call("_find_ground_y", x, z))
	return 0.0


func _ray_height(level: Node3D, x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 450.0, z), Vector3(x, -100.0, z))
	q.collision_mask = 1
	var hit := level.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -INF
	return (hit["position"] as Vector3).y


## Centre of the tall structures (hangars, terminal, ruined blocks, factory
## sheds) found by a coarse downward ray grid over the playable area.
func _interest_center(level: Node3D, half: float, step: float) -> Vector3:
	var heights: Array[float] = []
	var cells: Array[Vector3] = []
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			var h := _ray_height(level, x, z)
			if h > -INF:
				heights.append(h)
				cells.append(Vector3(x, h, z))
			z += step
		x += step
	if cells.is_empty():
		return Vector3(0.0, _ground_y(level, 0.0, 0.0), 0.0)
	var sorted := heights.duplicate()
	sorted.sort()
	var base: float = sorted[int(sorted.size() * 0.2)]
	var sum := Vector3.ZERO
	var weight := 0.0
	for c in cells:
		var rel := c.y - base
		if rel > 6.0:
			var w := minf(rel, 30.0)
			sum += Vector3(c.x, c.y, c.z) * w
			weight += w
	if weight <= 0.0:
		return Vector3(0.0, base, 0.0)
	var centroid := sum / weight
	centroid.y = base + minf(centroid.y - base, 14.0) * 0.5
	return centroid


func _rig_bounds(level: Node) -> AABB:
	var modules := level.find_child("Modules", true, false)
	var box := AABB()
	var first := true
	if modules == null:
		return box
	for node in modules.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var wb := mi.global_transform * mi.get_aabb()
		if first:
			box = wb
			first = false
		else:
			box = box.merge(wb)
	return box if not first else AABB()


func _orbit_poses(center: Vector3, dist: float, height: float, look_up: float,
		first_angle: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(4):
		var a := first_angle + float(i) * PI * 0.5
		out.append({
			"pos": center + Vector3(sin(a) * dist, height, cos(a) * dist),
			"target": center + Vector3(0.0, look_up, 0.0),
		})
	return out


func _candidate_poses(map_id: String, level: Node3D) -> Array[Dictionary]:
	var poses: Array[Dictionary] = []
	match map_id:
		"oilrig":
			var box := _rig_bounds(level)
			var c := box.get_center() if box.size != Vector3.ZERO else Vector3(0.0, 40.0, 0.0)
			var r := maxf(maxf(box.size.x, box.size.z) * 0.5, 120.0)
			poses.append_array(_orbit_poses(c, r * 1.25, maxf(box.size.y, 80.0) * 0.9 + 40.0,
					-box.size.y * 0.15, 0.8 + PI * 0.5))
		"lis_forest_freestyle":
			# Keep the baseline river framing independent of scatter bounds.
			var c := Vector3(79.97587, 10.750702, -76.26391)
			poses.append_array(_orbit_poses(c, 105.0, 48.0, -4.0, 0.7 + PI * 0.5))
		"airport":
			# Look back at the terminal from the apron, clear of the roof.
			poses.append({"pos": Vector3(-116, 52.65, -99.2), "target": Vector3(-31.8, 12.65, 24.6)})
			var base_y := _ground_y(level, 0.0, -20.0)
			var tower_aim := Vector3(0.0, base_y + 10.0, -25.0)
			poses.append({"pos": Vector3(110.0, base_y + 38.0, 95.0), "target": tower_aim})
			poses.append({"pos": Vector3(-115.0, base_y + 42.0, 105.0), "target": tower_aim})
			var c := _interest_center(level, 320.0, 20.0)
			poses.append_array(_orbit_poses(c, 150.0, 46.0, 6.0, 0.6))
		"ruins":
			var base_r := _ground_y(level, 0.0, 0.0)
			poses.append({"pos": Vector3(95.0, base_r + 52.0, 115.0), "target": Vector3(-15.0, base_r + 12.0, -15.0)})
			poses.append({"pos": Vector3(-105.0, base_r + 54.0, 110.0), "target": Vector3(10.0, base_r + 12.0, -20.0)})
			var c := _interest_center(level, 260.0, 16.0)
			poses.append_array(_orbit_poses(c, 155.0, 56.0, 8.0, 0.5))
		_:
			poses.append_array(_orbit_poses(Vector3.ZERO, 220.0, 100.0, 0.0, 0.7))
	# Keep every eye clear of the terrain/structures directly beneath it.
	for p in poses:
		var pos: Vector3 = p["pos"]
		var floor_y := maxf(_ground_y(level, pos.x, pos.z), _ray_height(level, pos.x, pos.z))
		pos.y = maxf(pos.y, floor_y + 25.0)
		p["pos"] = pos
	return poses


func _is_blocked(level: Node3D, from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	var hit := level.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	return from.distance_to(hit["position"] as Vector3) < from.distance_to(to) * 0.45


## Prefers frames with contrast, mid exposure and not mostly sky.
func _score_image(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(64, 36, Image.INTERPOLATE_BILINEAR)
	var n := 64 * 36
	var sum := 0.0
	var sum_sq := 0.0
	var sky := 0
	for y in range(36):
		for x in range(64):
			var col := small.get_pixel(x, y)
			var luma := col.r * 0.2126 + col.g * 0.7152 + col.b * 0.0722
			sum += luma
			sum_sq += luma * luma
			if col.b > col.r * 1.05 and col.b > 0.55 and luma > 0.55 and y < 20:
				sky += 1
	var mean := sum / float(n)
	var variance := maxf(sum_sq / float(n) - mean * mean, 0.0)
	return sqrt(variance) * 2.0 - absf(mean - 0.45) - float(sky) / float(n) * 0.8
