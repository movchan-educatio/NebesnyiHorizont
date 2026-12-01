extends Node

const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")

const EVIDENCE_DIR := "C:/Users/USER_UA/.gemini/antigravity/brain/389c3bda-9026-4c73-8257-82bac462119f/qa_evidence"

var _errors: int = 0
var _capture: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_capture = OS.has_environment("HUD_CAPTURE")
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[QA_HUD] PASS ", msg)
	else:
		_errors += 1
		push_error("[QA_HUD] FAIL " + msg)


func _wait_frames(n: int = 3) -> void:
	var tree := get_tree()
	for _i in range(n):
		await tree.process_frame


func _save_shot(filename: String) -> void:
	if not _capture:
		return
	DirAccess.make_dir_recursive_absolute(EVIDENCE_DIR)
	await _wait_frames(5)
	var img := get_tree().root.get_texture().get_image()
	if img != null and not img.is_empty():
		var out_path := EVIDENCE_DIR.path_join(filename)
		var err := img.save_png(out_path)
		_check(err == OK, "saved screenshot " + filename)
	else:
		_check(false, "captured non-empty image for " + filename)


func _run() -> void:
	var tree := get_tree()
	var root := tree.root
	var global_node := root.get_node_or_null("Global")
	var gs_node := root.get_node_or_null("GameSettings")
	var tc := root.get_node_or_null("TouchControls")
	_check(global_node != null and gs_node != null and tc != null, "autoloads present")

	var saved_menu: Dictionary = global_node.menu_settings.duplicate(true)
	var saved_hud: Dictionary = gs_node.hud_config.duplicate(true)

	# 1. Persistence round-trip for HudLayoutManager
	HudLayoutManagerScript.reset_all(false)
	HudLayoutManagerScript.set_global_scale(1.20, false)
	HudLayoutManagerScript.set_global_opacity(0.65, false)
	HudLayoutManagerScript.set_pos_norm("fpv_telem_left", Vector2(0.18, 0.22), false)
	HudLayoutManagerScript.set_element_scale("fpv_telem_left", 1.35, false)
	HudLayoutManagerScript.set_element_opacity("fpv_telem_left", 0.50, false)
	HudLayoutManagerScript.set_pos_norm("fps_fire", Vector2(0.80, 0.72), false)
	HudLayoutManagerScript.set_element_scale("fps_fire", 1.25, false)
	HudLayoutManagerScript.set_element_opacity("fps_fire", 0.75, true)

	global_node.menu_settings["hud_custom_layout"] = {}
	global_node.load_menu_settings()
	_check(absf(HudLayoutManagerScript.get_global_scale() - 1.20) < 0.01, "global_scale persisted")
	_check(absf(HudLayoutManagerScript.get_global_opacity() - 0.65) < 0.01, "global_opacity persisted")
	var pos_fpv: Variant = HudLayoutManagerScript.get_pos_norm("fpv_telem_left")
	_check(pos_fpv is Vector2 and (pos_fpv as Vector2).distance_to(Vector2(0.18, 0.22)) < 0.01, "fpv pos persisted")
	_check(absf(HudLayoutManagerScript.get_element_scale("fpv_telem_left") - 1.35) < 0.01, "fpv element scale persisted")
	_check(absf(HudLayoutManagerScript.get_element_opacity("fpv_telem_left") - 0.50) < 0.01, "fpv element opacity persisted")
	_check(absf(HudLayoutManagerScript.get_element_scale("fps_fire") - 1.25) < 0.01, "fps element scale persisted")
	_check(absf(HudLayoutManagerScript.get_element_opacity("fps_fire") - 0.75) < 0.01, "fps element opacity persisted")

	HudLayoutManagerScript.reset_element("fpv_telem_left", true)
	_check(not HudLayoutManagerScript.has_custom_pos("fpv_telem_left"), "reset_element cleared pos")
	_check(absf(HudLayoutManagerScript.get_element_scale("fpv_telem_left") - 1.0) < 0.01, "reset_element restored scale")
	HudLayoutManagerScript.reset_all(true)
	_check(absf(HudLayoutManagerScript.get_global_scale() - 1.0) < 0.01, "reset_all restored global_scale")
	_check(absf(HudLayoutManagerScript.get_global_opacity() - 1.0) < 0.01, "reset_all restored global_opacity")

	# 2. MobileMenu Settings -> HUD tab + slider/preview tests
	if get_window() != null:
		get_window().size = Vector2i(1280, 720)
	await _wait_frames(2)
	var menu_ps := load("res://GUI/mobile/MobileMenu.tscn") as PackedScene
	var menu := menu_ps.instantiate()
	root.add_child(menu)
	await _wait_frames(4)
	menu.call("open_tab", "settings", false)
	await _wait_frames(2)
	var tab_btns: Dictionary = menu.get("_settings_tab_buttons")
	if tab_btns.has("hud"):
		(tab_btns["hud"] as Button).emit_signal("pressed")
	await _wait_frames(3)
	var gs_slider := menu.get("_hud_global_scale_slider") as HSlider
	var go_slider := menu.get("_hud_global_opacity_slider") as HSlider
	_check(gs_slider != null and go_slider != null, "MobileMenu HUD tab has global size & opacity sliders")
	gs_slider.value = 1.15
	go_slider.value = 0.80
	await _wait_frames(2)
	_check(absf(HudLayoutManagerScript.get_global_scale() - 1.15) < 0.02, "MobileMenu slider sets global_scale")
	_check(absf(HudLayoutManagerScript.get_global_opacity() - 0.80) < 0.02, "MobileMenu slider sets global_opacity")
	await _save_shot("hud_01_settings_tab.png")

	# Launch standalone Infantry preview from MobileMenu
	menu.call("_open_infantry_hud_editor")
	await _wait_frames(2)
	var fps_prev: Variant = menu.get("_infantry_hud_preview")
	_check(fps_prev != null and bool(fps_prev.call("is_editing")), "MobileMenu opens Infantry HUD preview editor")
	if fps_prev != null:
		fps_prev.call("close_hud_editor")
	await _wait_frames(2)
	menu.queue_free()
	await _wait_frames(2)
	HudLayoutManagerScript.reset_all(true)

	# 3. BigLevel + PauseMenu + TouchControls live HUD customization + OSD drag/scale/opacity
	global_node.menu_settings["selected_map"] = "promzona_plavni"
	global_node.menu_settings["selected_mode"] = 1  # COMBAT
	global_node.play_mode = 1
	var prom_ps := load("res://sceneries/PromzonaPlavniLevel.tscn") as PackedScene
	var prom := prom_ps.instantiate()
	root.add_child(prom)
	tree.current_scene = prom
	await _wait_frames(10)

	var osd_items: Array = prom.call("get_customizable_hud_elements")
	_check(osd_items.size() >= 3, "BigLevel reports customizable OSD elements (count=%d)" % osd_items.size())

	var pause_menu: Node = prom.get_node_or_null("PauseMenu")
	if pause_menu == null:
		pause_menu = prom.get("pause_menu")
	_check(pause_menu != null and pause_menu.get("btn_hud_layout") != null, "PauseMenu has btn_hud_layout")
	if pause_menu != null:
		pause_menu.call("show_menu", true)
		tree.paused = true
		await _wait_frames(2)
		pause_menu.call("_on_hud_layout_pressed")
		await _wait_frames(2)
		_check(bool(tc.get("_layout_editing")), "PauseMenu opens TouchControls HUD editor")

		# Customize OSD + Touch controls via the real toolbar sliders while editing
		tc.call("_select_layout_item", "fpv_telem_left")
		var fpv_tb: HudEditorToolbar = tc.get("_layout_toolbar") as HudEditorToolbar
		_check(fpv_tb != null, "TouchControls exposes HudEditorToolbar")
		if fpv_tb != null:
			fpv_tb.scale_slider.value = 1.30
			fpv_tb.opacity_slider.value = 0.55
		HudLayoutManagerScript.set_pos_norm("fpv_telem_left", Vector2(0.32, 0.24), false)
		HudLayoutManagerScript.set_global_opacity(0.75, false)
		prom.call("apply_hud_customization")
		tc.call("_layout")
		await _wait_frames(3)

		var lvl_hud := prom.get("_hud") as CanvasLayer
		var telem_l := lvl_hud.get_node_or_null("TelemetryLeftRow") as Control
		_check(telem_l != null and telem_l.position.x > 160.0, "fpv_telem_left moved dynamically")
		_check(telem_l != null and absf(telem_l.scale.x - 1.30) < 0.03, "fpv_telem_left scaled dynamically")
		_check(telem_l != null and absf(telem_l.modulate.a - (0.55 * 0.75)) < 0.03, "fpv_telem_left opacity combines global*element")

		var drone: Node = prom.get_node_or_null("Drone")
		var dhud: Variant = drone.get("hud") if drone != null else null
		var cin_rect := dhud.get("_cinematic_rect") as CanvasItem if dhud != null else null
		if cin_rect != null:
			_check(absf(cin_rect.modulate.a - 1.0) < 0.01, "CinematicOverlay alpha stays untouched at 1.0")

		await _save_shot("hud_02_fpv_editor_live.png")
		tc.call("_on_layout_done_pressed")
		await _wait_frames(2)
		_check(not bool(tc.get("_layout_editing")), "TouchControls editor closed cleanly")
		_check(bool(pause_menu.visible), "Closing HUD editor from PauseMenu returns to PauseMenu")
		pause_menu.call("_on_resume_pressed")
		await _wait_frames(2)
		_check(not tree.paused, "Resuming after PauseMenu unpauses cleanly")

	tree.current_scene = self
	prom.queue_free()
	await _wait_frames(4)
	HudLayoutManagerScript.reset_all(true)

	# 4. InfantryDefenseLevel + FpsTouchHud full 11-element customization + hit-test + pause
	global_node.menu_settings["infantry_map"] = "promzona_plavni"
	var inf_ps := load("res://sceneries/InfantryDefenseLevel.tscn") as PackedScene
	var inf := inf_ps.instantiate()
	root.add_child(inf)
	tree.current_scene = inf
	for _f in range(30):
		await _wait_frames(2)
		if inf.get("_world_host") != null and inf.get("hud") != null:
			break
	await _wait_frames(8)

	var fhud: Variant = inf.get("hud")
	_check(fhud != null, "InfantryDefenseLevel has FpsTouchHud")

	inf.call("open_pause_menu")
	await _wait_frames(2)
	var pause_layer := inf.get("_pause_layer") as CanvasLayer
	_check(pause_layer != null and pause_layer.visible and tree.paused, "Infantry pause menu opens & pauses")
	inf.call("close_pause_menu")
	_check(not tree.paused, "Infantry pause menu closes & unpauses")

	fhud.call("open_hud_editor")
	await _wait_frames(2)
	_check(bool(fhud.call("is_editing")) and tree.paused, "FpsTouchHud live editor opens & pauses tree")

	fhud.call("_select_edit_item", "fps_fire")
	var fps_tb: HudEditorToolbar = fhud.get("_toolbar") as HudEditorToolbar
	_check(fps_tb != null, "FpsTouchHud exposes HudEditorToolbar")
	if fps_tb != null:
		fps_tb.scale_slider.value = 1.35
		fps_tb.opacity_slider.value = 0.55
	HudLayoutManagerScript.set_pos_norm("fps_fire", Vector2(0.84, 0.65), false)
	HudLayoutManagerScript.set_pos_norm("fps_weapons", Vector2(0.50, 0.86), false)
	HudLayoutManagerScript.set_element_scale("fps_weapons", 1.15, false)
	HudLayoutManagerScript.set_pos_norm("fps_stats", Vector2(0.16, 0.16), false)
	HudLayoutManagerScript.set_element_opacity("fps_stats", 0.65, false)
	HudLayoutManagerScript.set_global_opacity(0.80, false)
	await _wait_frames(4)
	await _save_shot("hud_03_infantry_editor_live.png")

	fhud.call("close_hud_editor")
	await _wait_frames(3)
	_check(not bool(fhud.call("is_editing")) and not tree.paused, "Closing Infantry HUD editor unpauses cleanly")
	await _save_shot("hud_04_infantry_applied_custom.png")

	var vp := root.get_visible_rect().size
	var new_fire_c: Vector2 = fhud.call("_fire_center", vp)
	_check(absf(new_fire_c.x / vp.x - 0.84) < 0.03 and absf(new_fire_c.y / vp.y - 0.65) < 0.03,
		"fps_fire moved to customized normalized position")
	fhud.call("_pointer_down", 91, new_fire_c)
	var fplayer: Variant = inf.get("player")
	_check(fplayer != null and bool(fplayer.get("firing")), "Tap on moved/resized Fire button triggers firing")
	fhud.call("_pointer_up", 91)
	_check(fplayer != null and not bool(fplayer.get("firing")), "Release Fire button stops firing")

	tree.current_scene = self
	inf.queue_free()
	await _wait_frames(3)

	# Restore clean player settings
	global_node.menu_settings = saved_menu
	global_node.save_menu_settings()
	gs_node.hud_config = saved_hud
	gs_node.save_hud_config()

	print("[QA_HUD_SUMMARY] errors=%d" % _errors)
	tree.quit(0 if _errors == 0 else 1)
