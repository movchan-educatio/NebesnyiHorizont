extends RefCounted

## The two phone interfaces: Drone Workshop and the main menu hangar.

const Styles = preload("res://workshop/resources/drone_preset_definition.gd")
const Finish = preload("res://workshop/scripts/drone_customization.gd")


static func _phone(director: Node, size: Vector2i) -> void:
	OS.set_environment("TOUCH_CONTROLS", "1")
	OS.set_environment("QA_SIMULATE_IOS", "1")
	if Global.startup:
		Global.initialize()
	Global.menu_settings["language"] = "uk"
	director.get_window().content_scale_size = size
	director.get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


static func workshop(director: Node) -> void:
	_phone(director, Vector2i(1120, 630))
	Global.workshop_initial_preset = 11
	var tree := director.get_tree()
	var studio = load("res://workshop/scenes/drone_workshop.tscn").instantiate()
	tree.root.add_child(studio)
	tree.current_scene = studio
	await director.wait_frames(30)
	studio._on_category_selected("presets")
	studio._on_design_preset_selected("ukraine")
	studio.set_drawers_open(false, true)
	var lens = studio._preview.get_workshop_camera()
	lens.set_auto_rotate(false)
	await director.wait_frames(60)
	var dir: String = director.shot_dir("workshop")
	# Interface with preset picks, then the exploded view, then paint changes.
	var picks := {20: "cyberpunk", 40: "royal_gold", 60: "lava", 80: "liquid_mercury",
		200: "aurora_opal", 215: "galaxy"}
	for i in 240:
		if i in picks:
			studio._on_design_preset_selected(picks[i])
		if i == 100:
			studio._set_ui_hidden(true)
		if i == 112:
			studio.set_exploded_view(true)
		if i == 180:
			studio.set_exploded_view(false)
		if studio._restore_ui_btn:
			studio._restore_ui_btn.hide()
		if studio._toast_panel:
			studio._toast_panel.hide()
		lens._target_yaw = 2.3 + i * 0.016
		lens._target_pitch = 0.43 + 0.18 * sin(i / 42.0)
		await director.grab(dir.path_join("%04d.jpg" % i))


static func hangar(director: Node) -> void:
	_phone(director, Vector2i(1440, 810))
	var tree := director.get_tree()
	var menu = load("res://GUI/mobile/MobileMenu.tscn").instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	await director.wait_frames(45)
	if menu._start_hint:
		menu._start_hint.hide()
	var dir: String = director.shot_dir("hangar")
	var skins := {11: "ukraine", 0: "violet_storm", 12: "lava"}
	var n := 0
	for idx in skins:
		Global.drone_preset = idx
		menu._load_hero_model(idx)
		menu._update_hero_drone_info(idx)
		await director.wait_frames(32)
		var model = menu._hero_holder.get_node("DroneModel")
		Finish.apply_configuration_to_model(model, idx,
				Styles.build_configuration(skins[idx], idx), 2, false, "", true)
		await director.wait_frames(5)
		for k in 30:
			if menu._start_hint:
				menu._start_hint.hide()
			menu._hero_holder.rotation.y += 0.014
			await director.grab(dir.path_join("%04d.jpg" % n))
			n += 1
