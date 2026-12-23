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
	if OS.get_cmdline_user_args().has("--lifecycle"):
		await _audit_menu_lifecycle()
	print("[DECOR_QA] failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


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
	_check(level.find_children("NewTerminal*", "MeshInstance3D", true, false).is_empty()
			and level.find_children("HeroFacade*", "MeshInstance3D", true, false).is_empty(),
			"legacy terminal meshes not duplicated")
	_check(level.find_children("HeroCab*", "MeshInstance3D", true, false).is_empty() 			and level.find_children("PHGantryCrane*", "MeshInstance3D", true, false).is_empty(),
			"no detached duplicate decor in loaded scenery")
	var count := 0
	var floating := 0
	for item in level.find_children("FSProp_airport_*", "Node3D", true, false):
		var prop := item as Node3D
		var visual := prop.get_node_or_null("Visual") as Node3D
		if visual == null:
			continue
		var bounds := AABB()
		var found := false
		for child in visual.get_children():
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
		var lowest := float(level.call("_surface_h", center.x, center.z))
		for x in [bounds.position.x, bounds.end.x]:
			for z in [bounds.position.z, bounds.end.z]:
				lowest = minf(lowest, float(level.call("_surface_h", float(x), float(z))))
		if bounds.position.y - lowest > 0.25:
			floating += 1
	_check(count > 0 and floating == 0,
			"decorative land props: checked=%d floating=%d" % [count, floating])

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
	var first_scene: WeakRef = weakref(tree.current_scene)
	var first_graphics: Dictionary = Graphics.graphics_settings.duplicate(true)
	var first_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var first_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	if not SceneLoader.start_menu_load("res://GUI/mobile/MobileMenu.tscn"):
		_check(false, "menu transition starts")
		return
	ok = await _wait_scene_loader("menu")
	_check(ok, "menu transition completes")
	_check(first_scene.get_ref() == null, "outgoing scenery node released")
	if not ok:
		return
	var menu_scene: WeakRef = weakref(tree.current_scene)
	# Compare equivalent rendering settings, since the menu reloads its saved preset.
	Graphics.graphics_settings = first_graphics.duplicate(true)
	Graphics.update_quality()
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	if not SceneLoader.start_level_load("res://sceneries/AirportLevel.tscn", "airport", Global.PlayMode.TRAINING, 0):
		_check(false, "second scenery transition starts")
		return
	ok = await _wait_scene_loader("airport")
	_check(ok, "second scenery transition completes")
	_check(menu_scene.get_ref() == null, "outgoing menu node released")
	var second_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var second_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("[DECOR_QA] scene cycle orphans=", first_orphans, " -> ", second_orphans,
			" static_mb=", snappedf(first_mb, 0.1), " -> ", snappedf(second_mb, 0.1))
	_check(second_orphans <= first_orphans, "no growth in orphan nodes across scene cycle")
