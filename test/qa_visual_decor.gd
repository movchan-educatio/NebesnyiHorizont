extends Node

## Visual-only regression checks for decorative asset placement and menu replacement.
const Props = preload("res://scripts/util/freestyle_course_props.gd")
const Diorama = preload("res://scripts/util/MenuDioramaStage.gd")

var failures := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	print("[DECOR_QA] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _run() -> void:
	await _audit_gamepad_and_character_geometry()
	var prop := Node3D.new()
	var visual := Node3D.new()
	visual.name = "Visual"
	visual.scale = Vector3.ONE * 2.0
	prop.add_child(visual)
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = BoxMesh.new()
	mesh_node.mesh.size = Vector3(2.0, 2.0, 4.0)
	mesh_node.position.y = 2.0
	visual.add_child(mesh_node)
	var flat := func(_x: float, _z: float) -> float: return 5.0
	var y := Props._grounded_prop_y(prop, 0.0, 0.0, 0.0, flat, -999.0)
	_check(is_equal_approx(y, 2.9), "offset and scaled mesh bottom")
	var slope := func(x: float, _z: float) -> float: return 5.0 + 0.5 * x
	y = Props._grounded_prop_y(prop, 0.0, 0.0, PI * 0.5, slope, -999.0)
	_check(is_equal_approx(y, 0.9), "rotated footprint on sloped ground")
	prop.free()

	var holder := Node3D.new()
	add_child(holder)
	var first := Node3D.new()
	first.name = "MenuDioramaStage"
	holder.add_child(first)
	var second := Diorama.attach(holder, 0.0, 0.4, Vector2(0.0, 1.0))
	_check(second != null and holder.get_child_count() == 1 and holder.get_node_or_null("MenuDioramaStage") == second,
			"replacement retains stable node name")
	var third := Diorama.attach(holder, 0.0, 0.4, Vector2(0.0, 1.0))
	_check(third != null and holder.get_child_count() == 1 and holder.get_node_or_null("MenuDioramaStage") == third,
			"repeat replacement does not leave duplicate stages")
	holder.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not is_instance_valid(first) and not is_instance_valid(second) and not is_instance_valid(third),
			"detached and replaced stages freed")
	Diorama.clear_caches()

	var source := FileAccess.get_file_as_string("res://sceneries/AirportLevel.gd")
	_check(not source.contains("HeroCab.glb") and not source.contains("PHGantryCrane.glb"),
			"unsupported duplicate decorations no longer instantiated")
	if OS.get_cmdline_user_args().has("--airport"):
		await _audit_airport_decor()
	if OS.get_cmdline_user_args().has("--ruins"):
		await _audit_other_land_map("RuinsLevel", "ruins")
	if OS.get_cmdline_user_args().has("--forest"):
		await _audit_other_land_map("LisLevel", "forest")
	if OS.get_cmdline_user_args().has("--oilrig"):
		await _audit_other_land_map("OilRigLevel", "oilrig")
	if OS.get_cmdline_user_args().has("--devices"):
		_report_navigation_devices()
	if OS.get_cmdline_user_args().has("--lifecycle"):
		await _audit_menu_lifecycle()
		await _release_level()
	if OS.get_cmdline_user_args().has("--render-terminal") and MenuUI.is_mobile_ui():
		# Run the normal return path so the renderer drains level work with
		# an active viewport before shutting down.
		get_tree().current_scene = null
		var menu_path := "res://GUI/mobile/MobileMenu.tscn"
		await preload("res://scripts/util/async_scene_loader.gd").load_menu_async(get_tree(), menu_path)
		var menu := get_tree().current_scene
		_check(menu != null and menu.scene_file_path == menu_path, "mobile menu restored after review")
		Audio.stop_menu_music()
		await get_tree().create_timer(0.5).timeout
	print("[DECOR_QA] failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _release_level() -> void:
	var tree := get_tree()
	tree.paused = false
	var current := tree.current_scene
	if current == null or current == self:
		return
	var old: WeakRef = weakref(current)
	tree.current_scene = self
	current.queue_free()
	for frame in range(8):
		await tree.process_frame
	_check(old.get_ref() == null, "level released before next audit")


func _audit_airport_decor() -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	var packed := load("res://sceneries/AirportLevel.tscn") as PackedScene
	if packed == null:
		_check(false, "Airport scenery loads")
		return
	var level := packed.instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline and level.get("is_level_ready") != true:
		await get_tree().create_timer(0.25, true).timeout
	if level.get("is_level_ready") != true:
		_check(false, "Airport scenery ready")
		return
	_check(true, "Airport scenery ready")
	var terminal := level.get_node_or_null("FreestyleTerminal") as Node3D
	_check(terminal != null, "fictional freestyle terminal is mounted")
	if terminal != null:
		var footprint: Rect2 = terminal.get_meta("footprint", Rect2())
		var count_visual := 0
		for batch_node in terminal.find_children("Batch_*", "MultiMeshInstance3D", true, false):
			var batch := batch_node as MultiMeshInstance3D
			if batch.multimesh != null:
				count_visual += batch.multimesh.instance_count
		var count_solid := terminal.find_children("*", "CollisionShape3D", true, false).size()
		_check(footprint.get_area() >= 39000.0 and footprint.get_area() <= 41000.0,
				"fictional terminal footprint enlarged")
		_check(count_visual > 0 and count_visual == count_solid,
				"every solid visible architecture box has a matching collision")
		var trim := terminal.get_node_or_null("TerminalFinishes") as MultiMeshInstance3D
		var sign := terminal.get_node_or_null("TerminalSign") as Label3D
		_check(trim != null and trim.multimesh != null and trim.multimesh.use_colors
				and trim.multimesh.instance_count > 100, "terminal finishes share one colored batch")
		_check(sign != null and not sign.text.is_empty(), "terminal sign present")
		_audit_terminal_contacts(level, terminal, trim)
		if OS.get_cmdline_user_args().has("--render-terminal"):
			await _capture_terminal_views(level, terminal)
	_check(level.find_children("NewTerminal*", "MeshInstance3D", true, false).is_empty()
			and level.find_children("HeroFacade*", "MeshInstance3D", true, false).is_empty(),
			"legacy terminal meshes not duplicated")
	_check(level.find_children("HeroCab*", "MeshInstance3D", true, false).is_empty() 			and level.find_children("PHGantryCrane*", "MeshInstance3D", true, false).is_empty(),
			"no detached duplicate decor in loaded scenery")
	_check_land_decor(level, "airport", "_surface_h")
	if MenuUI.is_mobile_ui():
		await _check_batched_decor(level, "AirportApronCourseDensity", "Airport apron", "AirportApron_")
		await _check_batched_decor(level, "AirportApronCourseDensity", "Airport slabs", "AirportApronSlabs_")
	await _release_level()


func _audit_terminal_contacts(level: Node3D, terminal: Node3D, trim: MultiMeshInstance3D) -> void:
	# The terminal consists of axis-aligned boxes. Start at the buried foundation
	# and walk actual contacts, so a floating group cannot support itself.
	var bounds: Array[AABB] = []
	var names: Array[String] = []
	var attached: Array[int] = []
	for node in terminal.find_children("*", "CollisionShape3D", true, false):
		var shape := node as CollisionShape3D
		var box := shape.shape as BoxShape3D
		if box == null:
			continue
		var world_box: AABB = shape.global_transform * AABB(-box.size * 0.5, box.size)
		if shape.position.y < 0.0:
			var center := world_box.get_center()
			var ground := float(level.call("_surface_h", center.x, center.z))
			if world_box.position.y <= ground and world_box.end.y >= ground:
				attached.append(bounds.size())
		names.append(str(terminal.get_path_to(shape)))
		bounds.append(world_box)
	var solid_count := bounds.size()
	# The dummy renderer cannot read back instance transforms reliably.
	if DisplayServer.get_name() != "headless" and trim != null:
		for i in range(trim.multimesh.instance_count):
			var xf := trim.global_transform * trim.multimesh.get_instance_transform(i)
			names.append("TerminalFinishes[%d]" % i)
			bounds.append(xf * trim.multimesh.mesh.get_aabb())
	var seen := {}
	var cursor := 0
	while cursor < attached.size():
		var origin := attached[cursor]
		seen[origin] = true
		cursor += 1
		var surface := bounds[origin].grow(0.002)
		for i in range(bounds.size()):
			if not seen.has(i) and surface.intersects(bounds[i]):
				seen[i] = true
				attached.append(i)
	for i in range(bounds.size()):
		if not seen.has(i):
			print("[DECOR_QA] detached ", names[i], " bounds=", bounds[i])
	_check(solid_count > 0 and seen.size() == bounds.size(),
			"terminal contacts solids=%d finishes=%d detached=%d" % [
				solid_count, bounds.size() - solid_count, bounds.size() - seen.size()])


func _audit_other_land_map(scene_name: String, theme: String) -> void:
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	var packed := load("res://sceneries/%s.tscn" % scene_name) as PackedScene
	if packed == null:
		_check(false, scene_name + " scenery loads")
		return
	var level := packed.instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < deadline and level.get("is_level_ready") != true:
		await get_tree().create_timer(0.25, true).timeout
	if level.get("is_level_ready") != true:
		_check(false, scene_name + " scenery ready")
		return
	_check(true, scene_name + " scenery ready")
	if theme == "forest":
		await _check_batched_decor(level, "LisCC0Props", "Lis", "LisCC0_")
		_check_outer_forest(level)
	elif theme == "oilrig":
		await _check_batched_decor(level, "OilRigCC0DeckProps", "OilRig deck", "OilRigDeck_")
	else:
		_check_land_decor(level, theme, "_terrain_height_at")
		await _check_batched_decor(level, "RuinsCC0Props", "Ruins", "RuinsCC0_")
	await _release_level()


func _check_outer_forest(level: Node3D) -> void:
	var setup := preload("res://maps/lis_forest_freestyle/scripts/setup_collisions.gd")
	_check(setup._trimesh_disk_cache.is_empty() and setup._convex_disk_cache.is_empty(),
			"Lis serialized collision data released after build")
	var ground := level.find_child("OuterForestTerrainCollision", true, false) as StaticBody3D
	var horizon := level.find_child("terrain_horizon", true, false) as MeshInstance3D
	_check(ground != null and horizon != null and not horizon.visible, "Lis single outer surface")
	var terrain := level.find_child("OuterForestTerrain", true, false) as MeshInstance3D
	var faces := terrain.mesh.get_faces()
	var surface = level.get("_outer_ground")
	var errors := 0
	for k in range(0, faces.size(), 3):
		var p := (faces[k] + faces[k + 1] + faces[k + 2]) / 3.0
		if absf(surface.height(p.x, p.z) - p.y) > .005:
			errors += 1
	_check(errors == 0 and faces.size() > 0 and faces.size() <= 81000,
			"Lis outer triangles=%d height errors=%d" % [faces.size() / 3, errors])
	var trees := 0
	var bad := 0
	var probes := 0
	var space := level.get_world_3d().direct_space_state
	var groups := level.find_children("mm_ext_fir_*", "MultiMeshInstance3D", true, false)
	for batch: MultiMeshInstance3D in groups:
		var trunks := batch.get_node("Trunks") as StaticBody3D
		var mm := batch.multimesh
		var world: Array = batch.get_meta("qa_instance_transforms", [])
		var owners := trunks.get_shape_owners()
		if owners.size() != mm.instance_count or batch.visibility_range_end < 990.0:
			bad += 1
			continue
		for i in mm.instance_count:
			trees += 1
			var xf: Transform3D = world[i] if i < world.size() else batch.global_transform * mm.get_instance_transform(i)
			var p := xf.origin
			var axis := trunks.global_transform * trunks.shape_owner_get_transform(owners[i])
			if Vector2(axis.origin.x - p.x, axis.origin.z - p.z).length() > .01:
				bad += 1
			if i % 11 != 0:
				continue
			probes += 1
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .55, p - Vector3.UP, 1, [trunks.get_rid()])
			var hit := space.intersect_ray(ray)
			if hit.get("collider") != ground or absf(hit.position.y - p.y - .12) > .04:
				bad += 1
	_check(trees == 1440 and groups.size() <= 16 and probes > 100 and bad == 0,
			"Lis firs=%d batches=%d ground probes=%d mismatches=%d" % [trees, groups.size(), probes, bad])


func _check_land_decor(level: Node3D, theme: String, height_method: String) -> void:
	var count := 0
	var floating := 0
	for item in level.find_children("FSProp_%s_*" % theme, "Node3D", true, false):
		var prop := item as Node3D
		var visual := prop.get_node_or_null("Visual") as Node3D
		if visual == null:
			continue
		var bounds := AABB()
		var found := false
		for child in visual.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := child as MeshInstance3D
			if mesh_node == null or mesh_node.mesh == null:
				continue
			var box: AABB = mesh_node.global_transform * mesh_node.mesh.get_aabb()
			bounds = bounds.merge(box) if found else box
			found = true
		if not found:
			continue
		count += 1
		var center := prop.global_position
		var lowest := float(level.call(height_method, center.x, center.z))
		for x in [bounds.position.x, bounds.end.x]:
			for z in [bounds.position.z, bounds.end.z]:
				lowest = minf(lowest, float(level.call(height_method, float(x), float(z))))
		if bounds.position.y - lowest > 0.25:
			floating += 1
	_check(count > 0 and floating == 0,
			"decorative land props %s: checked=%d floating=%d" % [theme, count, floating])

func _wait_scene_loader(expected_map: String) -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while SceneLoader.is_loading() and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.1, true).timeout
	for i in range(10):
		await get_tree().process_frame
	var metrics := SceneLoader.get_last_load_metrics()
	return not SceneLoader.is_loading() and metrics.get("map_id") == expected_map 			and metrics.get("level_ready") == true and metrics.get("timed_out") == false

## Check generic scene ownership and menu teardown. No player movement or combat.
func _audit_menu_lifecycle() -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		var placeholder := Node.new()
		tree.root.add_child(placeholder)
		tree.current_scene = placeholder
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	if not SceneLoader.start_level_load("res://sceneries/AirportLevel.tscn", "airport", Global.PlayMode.TRAINING, 0):
		_check(false, "initial scenery transition starts")
		return
	var ok := await _wait_scene_loader("airport")
	_check(ok, "initial scenery transition completes")
	if not ok:
		return
	var first_graphics: Dictionary = Graphics.graphics_settings.duplicate(true)
	var first_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var first_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var prior_mb := first_mb
	var cycles := 3 if OS.get_cmdline_user_args().has("--stress") else 1
	print("[DECOR_QA] baseline orphans=", first_orphans, " static_mb=", snappedf(first_mb, 0.1))
	for cycle in range(cycles):
		var previous_scene: WeakRef = weakref(tree.current_scene)
		if not SceneLoader.start_menu_load("res://GUI/mobile/MobileMenu.tscn"):
			_check(false, "menu transition starts")
			return
		ok = await _wait_scene_loader("menu")
		_check(ok, "menu transition completes")
		_check(previous_scene.get_ref() == null, "outgoing scenery node released")
		if not ok:
			return
		var menu_scene: WeakRef = weakref(tree.current_scene)
		# Compare equivalent rendering settings even when the menu reloads its saved preset.
		Graphics.graphics_settings = first_graphics.duplicate(true)
		# The incoming scene applies the restored settings itself; avoid a QA-only update on the outgoing menu.
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		Global.special_mission = 0
		if not SceneLoader.start_level_load("res://sceneries/AirportLevel.tscn", "airport", Global.PlayMode.TRAINING, 0):
			_check(false, "scenery transition starts")
			return
		ok = await _wait_scene_loader("airport")
		_check(ok, "scenery transition completes")
		_check(menu_scene.get_ref() == null, "outgoing menu node released")
		if not ok:
			return
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var static_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		print("[DECOR_QA] cycle=", cycle + 1, " orphans=", orphans,
				" static_mb=", snappedf(static_mb, 0.1), " delta_mb=", snappedf(static_mb - prior_mb, 0.1))
		_check(orphans <= first_orphans, "no growth in orphan nodes across scene cycle")
		prior_mb = static_mb


func _audit_gamepad_and_character_geometry() -> void:
	var pad := preload("res://scripts/util/gamepad_navigation.gd")
	var clearance := preload("res://scripts/util/character_clearance.gd")
	_check(pad.radial_deadzone(Vector2(0.07, 0.07)) == Vector2.ZERO,
			"centered standard gamepad ignores drift")
	_check(is_equal_approx(pad.radial_deadzone(Vector2(0.56, 0)).length(), 0.5),
			"gamepad stick rescales after deadzone")
	_check(is_equal_approx(pad.radial_deadzone(Vector2(1, 1)).length(), 1.0),
			"diagonal gamepad stick is normalized")
	_check(pad.left_stick(-1) == Vector2.ZERO and pad.right_stick(-1) == Vector2.ZERO,
			"disconnected gamepad has no input")
	_check(pad.calibrated_walk(0.0, 1.0, true) == Vector2(0.0, -1.0)
			and pad.calibrated_walk(0.0, -1.0, true) == Vector2(0.0, 1.0),
			"left joystick vertical direction forward and backward")
	_check(pad.calibrated_walk(-1.0, 0.0, true) == Vector2.LEFT
			and pad.calibrated_walk(1.0, 0.0, true) == Vector2.RIGHT,
			"left joystick horizontal direction")
	_check(pad.calibrated_walk(NAN, 0.2, true) == Vector2.ZERO,
			"uncalibrated joystick does not move avatar")
	_check(pad.radio_vertical_centered(0.18) and not pad.radio_vertical_centered(0.26),
			"non-centering vertical axis has a comfortable center deadzone")
	_check(pad.calibrated_walk(0.0, -1.0, false) == Vector2.ZERO
			and pad.calibrated_walk(0.0, 0.18, true) == Vector2.ZERO,
			"vertical walk inhibited until centered and quiet near center")
	_check(pad.calibrated_look(0.0, -1.0) == Vector2(0.0, -1.0)
			and pad.calibrated_look(1.0, 0.0) == Vector2.RIGHT,
			"right joystick camera directions")
	var fixture := StaticBody3D.new()
	fixture.collision_layer = 1
	var obstacle := CollisionShape3D.new()
	var obstacle_box := BoxShape3D.new()
	obstacle_box.size = Vector3(2, 2, 2)
	obstacle.shape = obstacle_box
	fixture.add_child(obstacle)
	add_child(fixture)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var character_box := BoxShape3D.new()
	character_box.size = Vector3(1, 1, 1)
	var query := PhysicsShapeQueryParameters3D.new()
	var space := get_viewport().world_3d.direct_space_state
	var excluded: Array[RID] = []
	_check(clearance.overlaps_world(space, query, character_box, Transform3D.IDENTITY, excluded),
			"generic character overlap detects solid obstacle")
	_check(not clearance.overlaps_world(space, query, character_box,
			Transform3D(Basis.IDENTITY, Vector3(4, 0, 0)), excluded),
			"generic character overlap accepts empty space")
	fixture.queue_free()
	await get_tree().process_frame


func _capture_terminal_views(level: Node3D, terminal: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "terminal screenshots require a graphics window")
		return
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var footprint: Rect2 = terminal.get_meta("footprint", Rect2())
	var origin := terminal.global_position
	var camera := Camera3D.new()
	camera.name = "ArchitectureReviewCamera"
	camera.fov = 66.0
	camera.far = 1600.0
	level.add_child(camera)
	camera.make_current()
	var output := OS.get_environment("TERMINAL_SHOT_DIR")
	if output.is_empty():
		output = "res://.godot"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	for shot in [
		["terminal_overview.png", Vector3(footprint.size.x * 0.37, 95.0, -footprint.size.y * 2.7), Vector3(0.0, 17.0, 0.0)],
		["terminal_facade.png", Vector3(-footprint.size.x * 0.18, 27.0, -footprint.size.y * 1.20), Vector3(0.0, 18.0, 0.0)],
		["terminal_atrium.png", Vector3(-35, 6, -40), Vector3(46, 14, 17)],
		["apron_west.png", Vector3(-110, 5, -128) - origin, Vector3(-90, 0, -142) - origin],
		["apron_contact.png", Vector3(-99, 1.1, -106) - origin, Vector3(-96, 0.95, -112) - origin],
		["apron_east.png", Vector3(157, 2.5, -106) - origin, Vector3(151, 1.0, -112) - origin]
	]:
		camera.global_position = origin + (shot[1] as Vector3)
		camera.look_at(origin + (shot[2] as Vector3), Vector3.UP)
		for frame_index in range(4):
			await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		_check(frame != null and not frame.is_empty() and frame.save_png(output.path_join(str(shot[0]))) == OK,
				"Godot screenshot: " + str(shot[0]))
	camera.queue_free()

## The asynchronous loaders use CC0 MultiMesh batches instead of FSProp nodes.
## Audit only grounded scenery; water buoys intentionally float.
func _check_batched_decor(level: Node3D, root_name: String, label: String, batch_prefix: String) -> void:
	var roots := level.find_children(root_name, "Node3D", true, false)
	_check(not roots.is_empty(), label + " decorative batches are present")
	if roots.is_empty():
		return
	var root := roots[0] as Node3D
	var excluded: Array[RID] = []
	for child in root.find_children("*", "CollisionObject3D", true, false):
		excluded.append((child as CollisionObject3D).get_rid())
	var player := level.get_node_or_null("Drone") as CollisionObject3D
	if player != null:
		excluded.append(player.get_rid())
	get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := level.get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.new()
	rq.collision_mask = 1
	rq.exclude = excluded
	var count := 0
	var floating := 0
	for child in root.find_children(batch_prefix + "*", "MultiMeshInstance3D", true, false):
		var batch := child as MultiMeshInstance3D
		if batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var saved_xforms: Array = batch.get_meta("qa_instance_transforms", [])
		# Dummy/headless rendering does not expose instance transforms reliably.
		for i in range(batch.multimesh.instance_count):
			var instance_xf: Transform3D = saved_xforms[i] if i < saved_xforms.size() else batch.multimesh.get_instance_transform(i)
			var xf := batch.global_transform * instance_xf
			var bounds: AABB = xf * batch.multimesh.mesh.get_aabb()
			var expected := bounds.position.y
			if root_name == "AirportApronCourseDensity":
				# A buried mesh may start below the paved surface and hit the lower terrain.
				expected = level.call("_surface_h", xf.origin.x, xf.origin.z)
			rq.from = Vector3(xf.origin.x, expected + 0.26, xf.origin.z)
			rq.to = Vector3(xf.origin.x, bounds.position.y - 3.0, xf.origin.z)
			var hit := space.intersect_ray(rq)
			count += 1
			var buried := root_name == "AirportApronCourseDensity" and bounds.position.y < expected - 0.15
			if buried or hit.is_empty() or bounds.position.y - float((hit["position"] as Vector3).y) > 0.25:
				floating += 1
				if floating <= 12:
					print("support: ", batch.name, i, " base=", bounds.position, " target=", expected, " hit=", hit.get("position"))
	_check(count > 0 and floating == 0, "%s batched decor checked=%d unsupported=%d" % [label, count, floating])

func _report_navigation_devices() -> void:
	var radios := 0
	var pads := Input.get_connected_joypads()
	for device in pads:
		var name := Input.get_joy_name(device).to_lower()
		if "edgetx" in name or "radiomaster" in name or "pocket" in name or "opentx" in name:
			radios += 1
	print("[DECOR_QA] navigation joystick devices=", pads.size(), " recognized_radio_names=", radios)
