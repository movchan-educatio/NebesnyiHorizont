extends "res://test/qa_mobile_menu_cards.gd"

const Loc := preload("res://scripts/util/localization_manager.gd")

func _run() -> void:
	var out := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	if out.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var old_lang := Loc.get_language()
	for variant in [[1280, 590, 0], [1024, 768, 1], [960, 540, 0]]:
		var target := Vector2i(variant[0], variant[1])
		get_window().size = target
		Loc.set_language(variant[2], false)
		await get_tree().create_timer(0.35).timeout
		var menu := MENU.instantiate()
		add_child(menu)
		await get_tree().create_timer(1.2).timeout
		for page in ["main", "play", "privacy"]:
			if page == "privacy":
				menu.call("_open_legal_modal")
			else:
				menu.call("_show", page)
			await get_tree().create_timer(0.45).timeout
			var tag := "%s_%d" % [page, target.x]
			await _save(out.path_join(tag + ".png"))
			var viewport := get_viewport().get_visible_rect()
			for b in menu.find_children("*", "Button", true, false):
				if b.is_visible_in_tree() and not viewport.encloses(b.get_global_rect().grow(-1.0)):
					print("[LAYOUT] ", tag, " outside ", b.name, " ", b.text, " ", b.get_global_rect())
			if page == "main":
				var start := menu.get("_hero_play_btn") as Button
				if not start.is_visible_in_tree() or not viewport.encloses(start.get_global_rect()):
					failures += 1
		menu.queue_free()
		await get_tree().process_frame
	Loc.set_language(old_lang, false)
	Audio.stop_menu_music()
	await get_tree().create_timer(0.5).timeout
	print("[LAYOUT] failures=", failures)
	get_tree().quit(1 if failures else 0)
