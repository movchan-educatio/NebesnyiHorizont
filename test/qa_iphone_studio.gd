extends Node

const Vtx = preload("res://combat/vtx_loss.gd")
const Workshop = preload("res://workshop/scripts/drone_workshop.gd")
var failures := 0


func _ready() -> void:
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("QA_SIMULATE_IOS", "1")
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1")
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)


func shot(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://qa_shots"))
	var image := get_viewport().get_texture().get_image()
	check(image.save_png("res://qa_shots/" + id + ".png") == OK, id)


func swipe(scroller: ScrollContainer, horizontal: bool) -> void:
	var rect := scroller.get_global_rect()
	var bar: ScrollBar = scroller.get_h_scroll_bar() if horizontal else scroller.get_v_scroll_bar()
	if not bar.visible:
		return
	bar.value = 0.0
	await get_tree().process_frame
	var pos := get_viewport().get_screen_transform() * rect.get_center()
	var delta := Vector2.LEFT * 14.0 if horizontal else Vector2.UP * 14.0
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = pos
	Input.parse_input_event(touch)
	for i in 6:
		await get_tree().process_frame
		var drag := InputEventScreenDrag.new()
		pos += delta
		drag.position = pos
		drag.relative = delta
		drag.screen_relative = delta
		Input.parse_input_event(drag)
	await get_tree().process_frame
	var release := InputEventScreenTouch.new()
	release.position = pos
	Input.parse_input_event(release)
	await get_tree().process_frame
	print("[SWIPE] ", scroller.get_parent().name, " offset=", bar.value)
	check(bar.value > 5.0, "swipe " + scroller.get_parent().name)


func run() -> void:
	if Global.startup:
		Global.initialize()
	Global.menu_settings["language"] = "uk"
	Global.menu_settings["drone_weapon"] = "none"
	Global.workshop_initial_preset = 11
	Global.drone_preset = 11
	var studio := (load("res://workshop/scenes/drone_workshop.tscn") as PackedScene).instantiate() as Workshop
	add_child(studio)
	studio._on_design_preset_selected("racing_red")
	studio._on_category_selected("presets")
	await get_tree().create_timer(0.65).timeout
	check(studio._preview._sub_viewport.render_target_clear_mode == SubViewport.CLEAR_MODE_ALWAYS, "clear mode")
	check(studio._drone_strip_scroll.clip_contents, "clip")
	check(studio._bottom_panel.get_global_rect().end.y <= studio.size.y - 22.0, "bottom inset")
	studio.set_drawers_open(true, true)
	await get_tree().create_timer(0.3).timeout
	await shot("studio_iphone")
	studio.set_exploded_view(true, true)
	await get_tree().create_timer(0.45).timeout
	await shot("studio_assembly")
	if DisplayServer.get_name() != "headless":
		studio._preview._camera.set_auto_rotate(false)
		var yaw := studio._preview._camera._target_yaw
		for panel in [studio._left_panel, studio._right_panel]:
			await swipe(panel.find_children("*", "ScrollContainer", false, false)[0], false)
		await swipe(studio._drone_strip_scroll, true)
		check(is_equal_approx(yaw, studio._preview._camera._target_yaw), "panel rotated studio")
	studio.queue_free()
	await get_tree().process_frame
	Vtx.show_hit(self, false)
	check(has_node("VtxLoss") and get_node("VtxLoss")._label.text == "УРАЖЕНО", "signal overlay")
	Vtx.show_hit(self, true)
	await get_tree().process_frame
	await shot("studio_vtx")
	await get_node("VtxLoss").finished
	await get_tree().process_frame
	check(not has_node("VtxLoss"), "signal cleanup")
	for map in ["Ruins", "Airport", "Lis", "OilRig"]:
		await run_map(map)
	print("[IPHONE] failures=", failures)
	get_tree().quit(1 if failures else 0)


func run_map(map: String) -> void:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.game_mode = Global.GameMode.FREE
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = 0
	Global.chain_briefing_pending = false
	Global.menu_settings["operator_first_person_launch"] = true
	var packed := load("res://sceneries/%sLevel.tscn" % map) as PackedScene
	var level := packed.instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for i in 1400:
		get_tree().paused = false
		await get_tree().process_frame
		if level.get("is_level_ready") == true:
			break
	check(level.get("is_level_ready") == true, map + " ready")
	var operator := level.get_node_or_null("OperatorLaunchController")
	var infantry: Array = level.get("_infantry_units")
	print("[MAP] ", map, " operator=", operator != null, " infantry=", infantry.size())
	for unit in infantry:
		# The unit's own StaticBody now occupies the validated capsule.
		var point: Vector3 = unit.global_position
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 40.0, point - Vector3.UP, 1, [unit.get_rid()])
		var hit := (level as Node3D).get_world_3d().direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and absf(hit.position.y - point.y) <= 0.32 and hit.normal.y >= 0.90
				and not level.call("_in_building_footprint", point.x, point.z, 1.2), map + " blocked spawn " + str(point))
	check(operator != null, map + " operator")
	if operator != null:
		operator.set("_pitch", deg_to_rad(-35.0))
		operator.set("_target_pitch", deg_to_rad(-35.0))
		for i in 8:
			await get_tree().physics_frame
		var ring := operator.get("_ground_ring") as MeshInstance3D
		# A forward ray can point off a deck. Check the reachable area around spawn.
		var yaw: float = operator.get("_yaw")
		for turn in 8:
			if operator.is_placement_valid():
				break
			operator.set("_yaw", yaw + turn * PI / 4.0)
			operator.set("_target_yaw", yaw + turn * PI / 4.0)
			operator.set("_pitch", deg_to_rad(-55.0))
			operator.set("_target_pitch", deg_to_rad(-55.0))
			for frame in 3:
				await get_tree().physics_frame
		check(operator.is_placement_valid() and ring.is_visible_in_tree(), map + " placement")
		if not operator.is_placement_valid():
			print("BODY ", operator.get("_operator_body").global_position, " reason ", operator.get("_placement_reason"))
		check(is_equal_approx(ring.position.y, 0.04), map + " ring offset")
		print("[RING] ", map, " valid=", operator.is_placement_valid(), " visible=", ring.is_visible_in_tree(), " pos=", ring.global_position)
		if map == "Ruins":
			await shot("studio_placement")
		operator.call("quick_start")
		await get_tree().physics_frame
		check(not level.call("is_operator_launch_active"), map + " launch")
	get_tree().current_scene = self
	level.queue_free()
	get_tree().paused = false
	for i in 4:
		await get_tree().process_frame
