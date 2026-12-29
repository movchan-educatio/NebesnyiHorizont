extends "res://test/qa_mobile_menu_cards.gd"

class TestMenu extends "res://GUI/mobile/MobileMenu.gd":
	var left := true
	var tablet := false

	func _read_mobile_safe_area() -> Dictionary:
		var size := get_viewport_rect().size
		if tablet:
			return {"left": 0.0, "right": 0.0, "top": 36.0, "bottom": 32.0}
		var inset := size.x * 0.068
		return {"left": inset if left else 0.0, "right": 0.0 if left else inset,
				"top": 0.0, "bottom": size.y * 0.05}


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var out := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	var render := DisplayServer.get_name() != "headless"
	if render and out.is_empty():
		get_tree().quit(1)
		return
	if render:
		DirAccess.make_dir_recursive_absolute(out)
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 590)
	screen.size_2d_override = Vector2i(2343, 1080)
	screen.size_2d_override_stretch = true
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(screen)
	var menu := TestMenu.new()
	screen.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().create_timer(1.0).timeout
	if menu._nav_buttons.size() != 6 or menu._nav_buttons.has("multiplayer") or menu._nav_buttons.has("workshop"):
		failures += 1
	for action in [menu._hero_multiplayer_btn, menu._hero_workshop_btn]:
		if not is_instance_valid(action) or not action.is_visible_in_tree() or action.size.y < 126:
			failures += 1
	for tag in ["left", "right", "system_right", "system_left", "privacy_right", "privacy_left"]:
		menu.left = tag.ends_with("left")
		if tag.begins_with("system"):
			menu.show_settings_tab("sys")
			await get_tree().process_frame
			var scroll := menu._settings_panels["sys"].get_child(0) as ScrollContainer
			scroll.scroll_vertical = 100000
		if tag == "privacy_right":
			menu._open_legal_modal()
		await get_tree().create_timer(0.65).timeout
		var margins := menu._read_mobile_safe_area()
		var frame := screen.get_visible_rect()
		var safe := frame.grow_individual(-margins.left, 0, -margins.right, -margins.bottom)
		var root := menu._root.get_global_rect()
		if tag.begins_with("system"):
			var list := menu._settings_panels["sys"].get_child(0).get_child(0) as VBoxContainer
			var diagnostic := list.get_child(-1)
			for button in diagnostic.find_children("*", "Button", true, false):
				if not button.is_visible_in_tree() or not safe.encloses(button.get_global_rect().grow(-1)):
					print("[SAFE] hidden control ", button.text, " ", button.get_global_rect())
					failures += 1
		if not safe.encloses(root.grow(-1.0)):
			failures += 1
			print("[SAFE] outside ", tag, " ", root, " vs ", safe)
		if tag.begins_with("privacy"):
			var dialogs := menu.find_children("*", "MarginContainer", true, false)
			var checked := 0
			for dialog in dialogs:
				if dialog.is_visible_in_tree() and dialog.get_parent().get_parent() == menu and dialog.get_parent().z_index >= 90:
					checked += 1
					if not safe.encloses(dialog.get_child(0).get_global_rect().grow(-1.0)):
						failures += 1
			if checked == 0:
				print("[SAFE] missing dialog")
				failures += 1
		if render:
			await RenderingServer.frame_post_draw
			if screen.get_texture().get_image().save_png(out.path_join(tag + ".png")) != OK:
				failures += 1
	menu.queue_free()
	await get_tree().process_frame
	screen.size = Vector2i(1024, 768)
	screen.size_2d_override = Vector2i(1920, 1440)
	const Loc := preload("res://scripts/util/localization_manager.gd")
	var old_lang := Loc.get_language()
	Loc.set_language(1, false)
	var tablet := TestMenu.new()
	tablet.tablet = true
	screen.add_child(tablet)
	tablet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for page in ["main", "play", "privacy"]:
		if page == "privacy":
			tablet._open_legal_modal()
		else:
			tablet._show(page)
		await get_tree().create_timer(0.8).timeout
		var safe := screen.get_visible_rect().grow_individual(0, -36, 0, -32)
		if not safe.encloses(tablet._root.get_global_rect().grow(-1)):
			print("[SAFE] tablet outside ", page, " ", tablet._root.get_global_rect())
			failures += 1
		if render:
			await RenderingServer.frame_post_draw
			if screen.get_texture().get_image().save_png(out.path_join("tablet_" + page + ".png")) != OK:
				failures += 1
	tablet.queue_free()
	await get_tree().process_frame
	Loc.set_language(old_lang, false)
	Audio.stop_menu_music()
	await get_tree().create_timer(0.5).timeout
	print("[SAFE] failures=", failures)
	get_tree().quit(int(failures > 0))
