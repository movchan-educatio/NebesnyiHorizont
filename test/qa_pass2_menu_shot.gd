extends Node

const ARTIFACT_DIR := "C:/Users/USER_UA/.gemini/antigravity/brain/a4091811-69e3-40bf-82b0-2c02804f5e15"
const SHOTS_DIR := "res://qa_shots/pass2"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS_DIR))
	var win := get_window()
	if win != null:
		win.size = Vector2i(1280, 590)
	call_deferred("_run_menu_shot")


func _run_menu_shot() -> void:
	print("[PASS2_MENU_SHOT] start")
	var saved_map := String(Global.menu_settings.get("selected_map", "oilrig"))
	var saved_mode := int(Global.play_mode)
	var saved_mission := int(Global.combat_mission)
	var saved_special := int(Global.special_mission)
	var saved_menu_mode := int(Global.menu_settings.get("selected_mode", Global.PlayMode.COMBAT))
	var saved_menu_mission := int(Global.menu_settings.get("selected_mission", 1))
	var saved_menu_special := int(Global.menu_settings.get("selected_special", 0))

	var tc := get_tree().root.get_node_or_null("TouchControls") as CanvasLayer
	if tc != null:
		tc.visible = false

	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.menu_settings["selected_map"] = "airport"
	Global.menu_settings["selected_mode"] = Global.PlayMode.COMBAT
	Global.menu_settings["selected_mission"] = 1
	Global.menu_settings["selected_special"] = 0

	print("[PASS2_MENU_SHOT] loading MobileMenu.tscn")
	var ps := load("res://GUI/mobile/MobileMenu.tscn") as PackedScene
	var menu := ps.instantiate()
	print("[PASS2_MENU_SHOT] add_child(menu)")
	get_tree().root.add_child(menu)
	print("[PASS2_MENU_SHOT] add_child done -> switching to play immediately")

	if menu.has_method("_show"):
		menu.call("_show", "play")
	var pt := menu.get("_prefetch_timer") as Timer
	if pt != null and is_instance_valid(pt):
		pt.stop()
		pt.queue_free()
		menu.set("_prefetch_timer", null)

	menu.set("_selected_map", "airport")
	menu.set("_selected_mode", Global.PlayMode.COMBAT)
	menu.set("_selected_mission", 1)
	menu.set("_selected_special", 0)
	var cards_row := menu.get("_maps_row") as HBoxContainer
	if cards_row != null and menu.has_method("_update_map_cards"):
		menu.call("_update_map_cards", cards_row)
	var modes_row := menu.get("_play_modes_row") as HBoxContainer
	if modes_row != null and menu.has_method("_update_play_modes"):
		menu.call("_update_play_modes", modes_row)
	if menu.has_method("_refresh_mobile_mission_strip"):
		menu.call("_refresh_mobile_mission_strip")
	if menu.has_method("_update_play_caption"):
		menu.call("_update_play_caption")

	var airport_img := Image.load_from_file(ProjectSettings.globalize_path("res://Assets/Branding/mobile_map_airport.png"))
	if airport_img != null and not airport_img.is_empty() and cards_row != null:
		var itex := ImageTexture.create_from_image(airport_img)
		for c in cards_row.get_children():
			if str(c.get_meta("map_id", "")) == "airport":
				for tr in c.find_children("*", "TextureRect", true, false):
					(tr as TextureRect).texture = itex

	print("[PASS2_MENU_SHOT] awaiting frames")
	for _i in range(4):
		await get_tree().process_frame
	print("[PASS2_MENU_SHOT] awaiting frame_post_draw")
	await RenderingServer.frame_post_draw
	print("[PASS2_MENU_SHOT] capturing image")

	var img := get_viewport().get_texture().get_image()
	if img != null:
		if img.get_width() != 1280 or img.get_height() != 590:
			img.resize(1280, 590, Image.INTERPOLATE_LANCZOS)
		img.save_png(ProjectSettings.globalize_path(SHOTS_DIR + "/09_mission_select_ui.png"))
		img.save_png(ARTIFACT_DIR + "/09_mission_select_ui.png")
		print("[PASS2_MENU_SHOT] saved 09_mission_select_ui.png (%dx%d)" % [img.get_width(), img.get_height()])
	else:
		push_error("[PASS2_MENU_SHOT] null viewport image")

	menu.queue_free()
	Global.menu_settings["selected_map"] = saved_map
	Global.play_mode = saved_mode
	Global.combat_mission = saved_mission
	Global.special_mission = saved_special
	Global.menu_settings["selected_mode"] = saved_menu_mode
	Global.menu_settings["selected_mission"] = saved_menu_mission
	Global.menu_settings["selected_special"] = saved_menu_special
	get_tree().quit(0)
