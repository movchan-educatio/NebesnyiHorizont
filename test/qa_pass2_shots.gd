extends Node

const ARTIFACT_DIR := "C:/Users/USER_UA/.gemini/antigravity/brain/a4091811-69e3-40bf-82b0-2c02804f5e15"
const SHOTS_DIR := "res://qa_shots/pass2"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS_DIR))
	var win := get_window()
	if win != null:
		win.size = Vector2i(1280, 590)
	call_deferred("_run_shots")


func _save_shot(filename: String, also_res_path: String = "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		push_error("[PASS2_SHOTS] null viewport image for " + filename)
		return
	if img.get_width() != 1280 or img.get_height() != 590:
		img.resize(1280, 590, Image.INTERPOLATE_LANCZOS)
	if not filename.is_empty():
		var local_abs := ProjectSettings.globalize_path(SHOTS_DIR + "/" + filename)
		img.save_png(local_abs)
		img.save_png(ARTIFACT_DIR + "/" + filename)
		print("[PASS2_SHOTS] saved %s (%dx%d)" % [filename, img.get_width(), img.get_height()])
	if not also_res_path.is_empty():
		var thumb := img.duplicate() as Image
		thumb.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		thumb.save_png(ProjectSettings.globalize_path(also_res_path))
		print("[PASS2_SHOTS] updated branding thumb: " + also_res_path)


func _spawn(path: String) -> Node3D:
	print("[PASS2_SHOTS] spawning ", path)
	var ps := load(path) as PackedScene
	var lvl := ps.instantiate() as Node3D
	get_tree().root.add_child(lvl)
	get_tree().current_scene = lvl
	for _i in range(4):
		await get_tree().process_frame
		await get_tree().physics_frame
	print("[PASS2_SHOTS] spawned ", path)
	return lvl


func _despawn(lvl: Node) -> void:
	if lvl != null and is_instance_valid(lvl):
		if get_tree().current_scene == lvl:
			get_tree().current_scene = self
		lvl.queue_free()
	for _i in range(2):
		await get_tree().process_frame


func _set_hud_visible(lvl: Node, vis: bool) -> void:
	lvl.set("_osd_visible", vis)
	for ch in lvl.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = vis
	var hud := lvl.get("_hud") as CanvasLayer
	if hud != null:
		hud.visible = vis
	var crosshair := lvl.get("_crosshair") as Control
	if crosshair != null:
		crosshair.visible = vis
	var chud := lvl.find_child("CombatHUD", true, false) as CanvasLayer
	if chud != null:
		chud.visible = vis
	var rst := lvl.find_child("DesktopResetButton", true, false) as Control
	if rst != null:
		rst.visible = vis
	var tc := get_tree().root.get_node_or_null("TouchControls") as CanvasLayer
	if tc != null:
		tc.visible = vis
	if vis:
		var help := lvl.get_node_or_null("Help") as CanvasLayer
		if help != null:
			help.visible = false


func _find_best_airport_tree(airport: Node3D) -> Vector3:
	var best_pos := Vector3(-212.0, 4.0, 294.0)
	var best_score := INF
	for n in airport.find_children("AirportTree_*_T_*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi == null or not mmi.has_meta("qa_instance_transforms"):
			continue
		var raw: Array = mmi.get_meta("qa_instance_transforms")
		for xf_v in raw:
			var p: Vector3 = (xf_v as Transform3D).origin
			if p.z >= 140.0 and p.z <= 420.0 and p.x >= -340.0 and p.x <= 120.0:
				var sc := Vector2(p.x + 195.0, p.z - 295.0).length()
				if sc < best_score:
					best_score = sc
					best_pos = p
	return best_pos


func _make_cam(lvl: Node3D, fov_deg: float = 78.0) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov_deg
	cam.near = 0.05
	cam.far = 4200.0
	lvl.add_child(cam)
	cam.current = true
	return cam


func _run_shots() -> void:
	var saved_map := String(Global.menu_settings.get("selected_map", "oilrig"))
	var saved_mode := int(Global.play_mode)
	var saved_mission := int(Global.combat_mission)
	var saved_special := int(Global.special_mission)
	var saved_preset := int(Global.drone_preset)
	var saved_props := bool(GameSettings.hud_config.get("fpv_props", true))

	# --------------------------------------------------------- 1..4 & 10: Airport
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 2
	Global.special_mission = 0
	Global.combat_training = false
	Global.drone_preset = 0
	Global.menu_settings["selected_map"] = "airport"
	GameSettings.hud_config["fpv_props"] = true

	var airport := await _spawn("res://sceneries/AirportLevel.tscn")
	_set_hud_visible(airport, false)
	var cam := _make_cam(airport, 74.0)

	# Fresh menu branding shot of New Airport
	cam.global_position = Vector3(115.0, 56.0, -235.0)
	cam.look_at(Vector3(105.0, 10.0, 20.0), Vector3.UP)
	await get_tree().create_timer(0.35).timeout
	await _save_shot("", "res://Assets/Branding/mobile_map_airport.png")

	# Shot 01: Runway 08/26 markings + matte concrete apron
	cam.global_position = Vector3(-995.0, 20.0, -675.0)
	cam.look_at(Vector3(-720.0, 0.5, -675.0), Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _save_shot("01_airport_runway_concrete.png")

	# Shot 02: Hangar_A fly-through angle along open X-axis bore + clean gable roof
	var ha_gy := float(airport.call("_surface_h", 340.0, -185.0))
	var ha_axis := Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, 0.35)
	var ha_center := Vector3(340.0, ha_gy, -185.0)
	cam.global_position = ha_center - ha_axis * 29.0 + Vector3.UP * 3.4
	cam.look_at(ha_center + ha_axis * 22.0 + Vector3.UP * 2.6, Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _save_shot("02_airport_hangar_flythrough.png")

	# Shot 03: Real MultiMesh trees + exponential atmospheric fog + Terminal/ControlTower
	var tp := _find_best_airport_tree(airport)
	var cam3_xz := Vector2(tp.x - 16.0, tp.z + 24.0)
	var cam3_gy := float(airport.call("_surface_h", cam3_xz.x, cam3_xz.y))
	cam.global_position = Vector3(cam3_xz.x, cam3_gy + 7.2, cam3_xz.y)
	cam.look_at(Vector3(110.0, 14.0, 18.0), Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _save_shot("03_airport_trees_fog.png")

	# Shot 04: Neat updated props (PHCar, containers, wrecks) replacing primitives on apron
	cam.global_position = Vector3(-34.0, 8.0, 205.0)
	cam.look_at(Vector3(24.0, 2.2, 224.0), Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _save_shot("04_airport_props_apron.png")

	# Shot 10: Active FPV combat flight with 3D target markers + HUD/OSD + FPV props & warhead
	cam.queue_free()
	_set_hud_visible(airport, true)
	var drone := airport.get_node_or_null("Drone") as RigidBody3D
	var fpv_cam := airport.get_node_or_null("Drone/FPVCamera") as Camera3D
	if drone != null and fpv_cam != null:
		fpv_cam.current = true
		drone.freeze = false
		drone.global_position = Vector3(-58.0, 23.0, -148.0)
		drone.look_at(Vector3(120.0, 6.0, -45.0), Vector3.UP)
		drone.linear_velocity = (Vector3(120.0, 16.0, -45.0) - drone.global_position).normalized() * 14.0
		var rc := airport.get_node_or_null("RadioController")
		if rc != null:
			rc.set("armed", true)
			rc.set("test_throttle", 0.58)
		if airport.has_method("apply_hud_customization"):
			airport.call("apply_hud_customization")
	for _f in range(18):
		await get_tree().process_frame
		await get_tree().physics_frame
	await get_tree().create_timer(0.35).timeout
	await _save_shot("10_active_flight_hud_markers.png")

	await _despawn(airport)

	# --------------------------------------------------------- 05: Promzona 3x + grass border
	Global.play_mode = Global.PlayMode.TRAINING
	Global.menu_settings["selected_map"] = "promzona_plavni"
	var prom := await _spawn("res://sceneries/PromzonaPlavniLevel.tscn")
	_set_hud_visible(prom, false)
	var c5 := _make_cam(prom, 74.0)
	c5.global_position = Vector3(-126.0, 20.0, 62.0)
	c5.look_at(Vector3(-105.0, 3.0, -65.0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await _save_shot("05_promzona_3x_grass_border.png")
	await _despawn(prom)

	# --------------------------------------------------------- 06: Lis 3x overview + river extension
	Global.menu_settings["selected_map"] = "lis_forest_freestyle"
	var lis := await _spawn("res://sceneries/LisLevel.tscn")
	_set_hud_visible(lis, false)
	var c6 := _make_cam(lis, 74.0)
	c6.global_position = Vector3(-195.0, 44.0, -225.0)
	c6.look_at(Vector3(-45.0, -2.0, -540.0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await _save_shot("06_lis_3x_overview.png")
	await _despawn(lis)

	# --------------------------------------------------------- 07: Ruins 3x + grass border
	Global.menu_settings["selected_map"] = "ruins"
	var ruins := await _spawn("res://sceneries/RuinsLevel.tscn")
	_set_hud_visible(ruins, false)
	var c7 := _make_cam(ruins, 74.0)
	c7.global_position = Vector3(-465.0, 24.0, -445.0)
	c7.look_at(Vector3(-380.0, 4.0, -340.0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await _save_shot("07_ruins_3x_grass_border.png")
	await _despawn(ruins)

	# --------------------------------------------------------- 08: OilRig 3x archipelago
	Global.menu_settings["selected_map"] = "oilrig"
	var rig := await _spawn("res://sceneries/OilRigLevel.tscn")
	_set_hud_visible(rig, false)
	var c8 := _make_cam(rig, 78.0)
	c8.global_position = Vector3(-280.0, 170.0, 380.0)
	c8.look_at(Vector3(380.0, 18.0, -340.0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await _save_shot("08_oilrig_3x_archipelago.png")
	await _despawn(rig)

	# Restore user prefs (09_mission_select_ui.png is captured by qa_pass2_menu_shot.tscn)
	Global.menu_settings["selected_map"] = saved_map
	Global.play_mode = saved_mode
	Global.combat_mission = saved_mission
	Global.special_mission = saved_special
	Global.drone_preset = saved_preset
	GameSettings.hud_config["fpv_props"] = saved_props

	print("[PASS2_SHOTS] 9 SCENIC+FLIGHT SCREENSHOTS CAPTURED")
	get_tree().quit(0)
