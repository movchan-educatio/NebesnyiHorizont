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
	Global.campaign_records.clear()
	Global.menu_settings.freestyle_paint = {}
	for old in Paint.LEGACY_STICKERS:
		Global.menu_settings.freestyle_paint["10"] = {"sticker": old}
		check(Paint.choices(10).sticker == Paint.LEGACY_STICKERS[old], "replace " + old)
		check(old not in Paint.STICKERS, "retire " + old)
	Global.menu_settings.freestyle_paint.clear()
	for part in ["pattern", "sticker"]:
		for key in Paint.options(part):
			if key != "none":
				var art := Paint.Art.texture(key)
				check(art != null and art.get_image().has_mipmaps(), "mipmaps " + key)
	var first := Global.record_training_result("ruins", 25.0, 5, 5, true)
	check(first.get("course_finishes") == 1, "first finish")
	Global.record_training_result("airport", 17.0, 2, 5, true)
	check(Global.course_finishes() == 1, "ignore incomplete course")
	Global.record_training_result("airport", 19.0, 5, 5, true)
	check(Global.course_finishes() == 2, "combine different courses")
	Global.campaign_records.clear()
	for key in Paint.REWARDS:
		var goal: int = Paint.REWARDS[key]
		Global.campaign_records.training_ruins = {"finishes": goal - 1}
		Global.campaign_records.training_ruins_d1 = {"finishes": goal - 1}
		var values := Paint.choices(10)
		values.body = key
		check(not Paint.save(10, values), "reject locked " + key)
		Global.campaign_records.training_ruins.finishes = goal
		check(Paint.save(10, values), "earn " + key)
		Global.load_menu_settings()
		check(Paint.choices(10).body == key, "reload " + key)
	Global.campaign_records.clear()
	Global.menu_settings.freestyle_paint = {}
	var holder := Node3D.new()
	add_child(holder)
	for index in DroneCatalog.count():
		for hq in [false, true]:
			var model := DroneCatalog.attach_model(holder, index, hq)
			check(model != null, "model %d" % index)
			if not model:
				continue
			await get_tree().process_frame
			var trial := Paint.choices(index)
			trial.body = "gold"
			trial.pattern = "checks"
			trial.sticker = "fox"
			Paint.apply(model, index, trial)
			var found := false
			for mesh in model.get_meta("hull_panels"):
				if Paint._panel(mesh.name, index) and mesh.material_overlay.get_shader_parameter("motif") == 2:
					found = true
			check(found, "decorated frame %d" % index)
			Paint.apply(model, index)
			for mesh in model.get_meta("hull_panels"):
				check(mesh.material_overlay == null, "revert %d" % index)
			model.queue_free()
			await get_tree().process_frame
	if OS.has_environment("PAINT_SHOT"):
		await gallery()
	print("STUDIO failures=", failures)
	get_tree().quit(int(failures > 0))


func gallery() -> void:
	Global.drone_preset = 0
	var menu := preload("res://GUI/mobile/MobileMenu.tscn").instantiate()
	add_child(menu)
	for i in 18:
		await get_tree().process_frame
	menu.call("_show", "drone")
	menu._paint_btn.pressed.emit()
	menu._paint_tabs.pattern.pressed.emit()
	menu._paint_swatches.chevron.pressed.emit()
	menu._paint_tabs.sticker.pressed.emit()
	menu._paint_swatches.fox.pressed.emit()
	menu._paint_tabs.body.pressed.emit()
	menu._paint_swatches.mint.pressed.emit()
	check(menu._style_save.disabled, "locked preview")
	menu._paint_tabs.sticker.pressed.emit()
	var sheet := Image.create_empty(1600, 1120, false, Image.FORMAT_RGB8)
	var colors := ["mint", "aqua", "sky", "berry", "ruby", "copper", "ice", "ink",
			"jade", "violet", "ember", "sun", "gold", "sky", "ink", "aqua"]
	for button in menu._hangar_list_container.get_children():
		var idx: int = button.get_meta("drone_idx")
		button.pressed.emit()
		for i in 180:
			await get_tree().process_frame
			var model := menu._hangar_holder.get_node_or_null("DroneModel") as Node3D
			if model and model.visible and model.get_meta("preset_idx", -1) == idx:
				break
		menu._paint_tabs.body.pressed.emit()
		menu._paint_swatches[colors[idx]].pressed.emit()
		menu._paint_tabs.pattern.pressed.emit()
		menu._paint_swatches[Paint.PATTERNS[1 + idx % 6]].pressed.emit()
		menu._paint_tabs.sticker.pressed.emit()
		menu._paint_swatches[Paint.STICKERS[1 + (idx + 1) % 6]].pressed.emit()
		menu._hangar_holder.rotation.y = 0
		for i in 4:
			await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		if idx == 0:
			shot.save_png("res://qa_shots/studio_locked.png")
		shot.resize(1920, 1080)
		var tile := shot.get_region(Rect2i(836, 376, 816, 572))
		tile.resize(400, 280)
		tile.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(tile, Rect2i(0, 0, 400, 280), Vector2i(idx % 4 * 400, floori(idx / 4.0) * 280))
	sheet.save_png("res://qa_shots/studio_sheet.png")
	menu.queue_free()
	await get_tree().process_frame
