extends "res://test/qa_mobile_menu_cards.gd"

const Loc := preload("res://scripts/util/localization_manager.gd")

func _run() -> void:
	var output := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	if output.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var original := GameSettings.hud_config.duplicate(true)
	var language := Loc.get_language()
	for lang in [Loc.Language.UA, Loc.Language.EN]:
		Loc.set_language(lang, false)
		var menu := MENU.instantiate()
		add_child(menu)
		menu.call("show_settings_tab", "hud")
		await get_tree().create_timer(0.6).timeout
		for key in ["SimpleHUD", "AdvancedHUD"]:
			var button := menu.find_child(key, true, false) as Button
			if button == null or not button.is_visible_in_tree():
				push_error("Unavailable " + key)
				failures += 1
				continue
			button.pressed.emit()
			await get_tree().create_timer(0.25).timeout
			if GameSettings.hud_config["rpm"] != (key == "AdvancedHUD"):
				failures += 1
			await _save(output.path_join("%s_%s.png" % [lang, key]))
		menu.queue_free()
		await get_tree().process_frame
	GameSettings.hud_config = original
	GameSettings.save_hud_config()
	Loc.set_language(language, false)
	Audio.stop_menu_music()
	await get_tree().create_timer(0.4).timeout
	get_tree().quit(1 if failures else 0)
