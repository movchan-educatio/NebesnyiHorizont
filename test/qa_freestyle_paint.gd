extends Node

const Paint := preload("res://scripts/util/FreestylePaint.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_shots/altqa_test/"):
		get_tree().quit(2)
		return
	Global.menu_settings["freestyle_paint"] = {}
	var holder := Node3D.new()
	add_child(holder)
	for index in [10, 11, 12]:
		var model := DroneCatalog.attach_model(holder, index)
		await get_tree().process_frame
		var body := model.find_child("*_accent", true, false) as MeshInstance3D
		var stock := body.get_active_material(0)
		check(Paint.choices(index).body == "stock", "separate presets")
		Paint.select(index, "body", "sun")
		Paint.select(index, "props", "aqua")
		Paint.select(index, "motors", "berry")
		Global.load_menu_settings()
		Paint.apply(model, index)
		await get_tree().process_frame
		check(body.get_active_material(0).albedo_color == Paint.COLORS.sun.darkened(0.36), "body")
		check(model.find_child("motor_FL_bell", true, false).material_override.albedo_color == Paint.COLORS.berry.darkened(0.20), "motor")
		check(model.find_child("propeller_FR_blades", true, false).material_override.albedo_color == Paint.COLORS.aqua.darkened(0.36), "blades")
		check(model.find_child("FpvPropBlurDisk", true, false).material_override.get_shader_parameter("prop_color") == Paint.COLORS.aqua, "blur")
		Paint.select(index, "body", "stock")
		Paint.apply(model, index)
		check(body.get_active_material(0) == stock, "restore original")
		await get_tree().process_frame
		model.queue_free()
		await get_tree().process_frame
	Global.drone_preset = 10
	Global.menu_settings["drone_preset"] = 10
	Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
	Global.save_menu_settings()
	var menu := preload("res://GUI/mobile/MobileMenu.tscn").instantiate()
	add_child(menu)
	for i in 20:
		await get_tree().process_frame
	menu.call("_show", "drone")
	for i in 40:
		await get_tree().process_frame
	menu._paint_btn.pressed.emit()
	check(menu._current == "styles", "open studio")
	menu._paint_tabs.pattern.pressed.emit()
	menu._paint_swatches.racing.pressed.emit()
	menu._paint_tabs.pattern_color.pressed.emit()
	menu._paint_swatches.violet.pressed.emit()
	menu._paint_tabs.sticker.pressed.emit()
	menu._paint_swatches.bolt.pressed.emit()
	check(menu._placement_row.visible, "placement controls")
	menu._placement_sliders.scale_pct.value = 175
	menu._placement_reset.pressed.emit()
	check(menu._placement_sliders.scale_pct.value == 100, "default placement")
	menu._placement_sliders.scale_pct.value = 80
	menu._placement_sliders.offset_x.value = -14
	menu._placement_sliders.offset_y.value = 12
	if OS.has_environment("PAINT_SHOT"):
		for i in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://qa_shots/placement.png")
	menu._paint_tabs.body.pressed.emit()
	menu._paint_swatches.ember.pressed.emit()
	check(Paint.choices(10).body == "stock", "preview does not persist")
	menu._style_save.pressed.emit()
	Global.menu_settings.freestyle_paint = {}
	Global.load_menu_settings()
	var style := Paint.choices(10)
	check(style.pattern_color == "violet" and style.scale_pct == 80 and style.offset_x == -14 and style.offset_y == 12, "reload local placement and ink")
	check(Paint.choices(11).scale_pct == 100 and Paint.choices(11).pattern_color == "stock", "per-model defaults")
	style.scale_pct = 999
	check(not Paint.save(10, style), "reject invalid placement")
	check(Paint.choices(10).pattern == "racing" and Paint.choices(10).sticker == "bolt", "persist graphics")
	var shown := menu._hangar_holder.get_node("DroneModel") as Node3D
	var duct := shown.find_child("*_duct", true, false) as MeshInstance3D
	check(duct.material_overlay.get_shader_parameter("custom_ink"), "custom ink enabled")
	check(is_equal_approx(duct.material_overlay.get_shader_parameter("diameter"), Paint.BADGE_SIZES[10] * 0.8), "scaled decal")
	check(duct.material_overlay.get_shader_parameter("badge_offset").is_equal_approx(Vector2(-0.0105, 0.0156)), "offset decal")
	check(duct != null and duct.get_active_material(0).albedo_color == Paint.COLORS.ember.darkened(0.36), "live duct tint")
	check(shown.find_child("*_accent", true, false).get_active_material(0).albedo_color == Paint.COLORS.ember.darkened(0.36), "live accent")
	check(menu._paint_panel.is_visible_in_tree() and Paint.choices(10).body == "ember", "paint UI")
	if OS.has_environment("PAINT_SHOT"):
		for i in 12:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://qa_shots/paint.png")
	for index in [11, 12, 10]:
		for button in menu._hangar_list_container.get_children():
			if button.get_meta("drone_idx", -1) == index:
				button.pressed.emit()
				break
		for i in 120:
			await get_tree().process_frame
			var current := menu._hangar_holder.get_node_or_null("DroneModel") as Node3D
			if current and current.visible and current.get_meta("preset_idx", -1) == index:
				break
		var preview := menu._hangar_holder.get_node_or_null("DroneModel") as Node3D
		check(preview != null and preview.get_meta("preset_idx", -1) == index, "switch %d" % index)
		check(menu._trial_values().scale_pct == (80 if index == 10 else 100), "isolated placement %d" % index)
		if index == 10:
			check(Paint.choices(10).body == "ember", "persist on return")
			break
		menu._paint_tabs.body.pressed.emit()
		menu._paint_swatches["sky" if index == 11 else "violet"].pressed.emit()
		menu._paint_tabs.props.pressed.emit()
		menu._paint_swatches["sun" if index == 11 else "ice"].pressed.emit()
		menu._paint_tabs.motors.pressed.emit()
		menu._paint_swatches["ice" if index == 11 else "aqua"].pressed.emit()
		check(Global.drone_preset == 10, "trial does not select a drone")
		menu._style_save.pressed.emit()
		if OS.has_environment("PAINT_SHOT"):
			for i in 8:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://qa_shots/paint_%d.png" % index)
	menu._style_reset.pressed.emit()
	check(menu._trial.is_empty() and menu._style_save.disabled, "revert to saved")
	menu._paint_btn.pressed.emit()
	check(menu._paint_specs.visible and not menu._paint_panel.visible, "return to specs")
	for i in 24:
		await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame
	print("PAINT failures=", failures)
	get_tree().quit(int(failures > 0))
