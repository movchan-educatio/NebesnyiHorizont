extends Node

## Mobile-only visual check for map-card thumbnails and the Play screen.
## Output: MOBILE_MENU_SHOT_DIR/play.png plus selected maps in both languages.
const MAP_IDS := ["airport", "ruins", "lis_forest_freestyle", "oilrig"]
var failures := 0
const MENU := preload("res://GUI/mobile/MobileMenu.tscn")


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	if output.is_empty():
		push_error("[MOBILE_MENU_SHOTS] missing MOBILE_MENU_SHOT_DIR")
		get_tree().quit(1)
		return
	OS.set_environment("MOBILE_UI", "1")
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		# The menu's hero SubViewport is not renderable under the dummy
		# headless display. Validate the card assets without pretending a
		# screenshot was captured.
		var missing := []
		for map_id in MAP_IDS:
			var path := "res://Assets/Branding/mobile_map_%s.png" % map_id
			var texture := load(path) as Texture2D
			if texture == null or texture.get_size() != Vector2(1280, 720):
				missing.append(path)
		print("[MOBILE_MENU_SHOTS] headless card-resource check ",
				"PASS" if missing.is_empty() else "FAIL: " + str(missing))
		get_tree().quit(0 if missing.is_empty() else 1)
		return
	OS.set_environment("QA_UNLOCK_ALL", "1")
	var old_lang := Loc.get_language()
	Loc.set_language(0, false)
	var menu := MENU.instantiate() as Control
	add_child(menu)
	await get_tree().create_timer(1.0).timeout
	_menu_show(menu, "play")
	await get_tree().create_timer(0.8).timeout
	await _save(output.path_join("play.png"))
	var viewports := menu.find_children("*", "SubViewport", true, false)
	for lang in [0, 1]:
		if Loc.get_language() != lang:
			Loc.set_language(lang, false)
			menu.call("_apply_language_in_place")
			await get_tree().create_timer(0.35).timeout
		if viewports != menu.find_children("*", "SubViewport", true, false):
			push_error("Language change replaced a live menu viewport")
			failures += 1
		_check_cards(menu.get("_maps_row") as HBoxContainer)
		for map_id in MAP_IDS:
			menu.call("_select_map", map_id)
			if menu.get("_selected_map") != map_id:
				push_error("Selection failed " + map_id)
				failures += 1
			await get_tree().create_timer(0.35).timeout
			var prefix := "play_en_" if lang == 1 else "play_"
			await _save(output.path_join(prefix + map_id + ".png"))
	Loc.set_language(old_lang, false)
	menu.queue_free()
	Audio.stop_menu_music()
	await get_tree().create_timer(0.6).timeout
	print("[MOBILE_MENU_SHOTS] complete")
	get_tree().quit(1 if failures else 0)


func _menu_show(menu: Control, screen: String) -> void:
	if menu.has_method("_show"):
		menu.call("_show", screen)


func _check_cards(row: HBoxContainer) -> void:
	var remaining := MAP_IDS.duplicate()
	if row != null:
		for card in row.get_children():
			var id := str(card.get_meta("map_id", ""))
			if not remaining.has(id):
				push_error("Unexpected or duplicate map card: " + id)
				failures += 1
				continue
			var expected := "res://Assets/Branding/mobile_map_%s.png" % id
			var button := card.get_meta("btn") as Button
			var labels := ["SELECT", "SELECTED"] if Loc.get_language() == 1 else ["ОБРАТИ", "ОБРАНО"]
			if button == null or not labels.has(button.text):
				push_error("Incorrect map button language: " + id)
				failures += 1
			for node in card.find_children("*", "TextureRect", true, false):
				var preview := node as TextureRect
				if preview.texture == null or preview.texture.resource_path != expected:
					continue
				if preview.is_visible_in_tree() and preview.size.x > 0 and preview.size.y > 0:
					remaining.erase(id)
					break
	if not remaining.is_empty():
		push_error("Missing visible map previews: " + str(remaining))
		failures += 1


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(path)
	if err != OK:
		failures += 1
		push_error("[MOBILE_MENU_SHOTS] save failed: %s (%d)" % [path, err])
	else:
		print("[MOBILE_MENU_SHOTS] saved ", path)
