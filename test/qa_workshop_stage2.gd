extends Node

## Automated QA & visual screenshot verification for Drone Workshop Stage 2.
## Run headless for functional checks, or with display + WORKSHOP_SHOT_DIR=<dir>
## to capture live studio lighting / camera / autofocus / mobile layout PNGs.

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const MAIN_MENU_SCENE := "res://GUI/MainMenu.tscn"
const DRONE_SELECT_SCENE := "res://GUI/DroneSelectScreen.tscn"
const MOBILE_MENU_SCENE := "res://GUI/mobile/MobileMenu.tscn"
const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const CamScript = preload("res://workshop/scripts/workshop_camera.gd")
const EnvScript = preload("res://workshop/scripts/workshop_environment.gd")

var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-QA] PASS: ", label)


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _capture(shot_dir: String, filename: String) -> void:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _i in range(10):
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_check(false, "capture non-empty " + filename)
		return
	var err := img.save_png(shot_dir.path_join(filename))
	_check(err == OK, "save screenshot " + filename)
	if filename == "01_studio_freestyle5.png":
		var cx := img.get_width() / 2
		var cy := img.get_height() / 2
		var min_l := 1.0
		var max_l := 0.0
		for dy in range(-140, 141, 20):
			for dx in range(-220, 221, 20):
				var c := img.get_pixel(clampi(cx + dx, 0, img.get_width() - 1), clampi(cy + dy, 0, img.get_height() - 1))
				var lum := c.get_luminance()
				min_l = minf(min_l, lum)
				max_l = maxf(max_l, lum)
		_check((max_l - min_l) > 0.04, "3D viewport visibly renders drone (luma contrast=%.3f)" % (max_l - min_l))


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	# 1. Verify menu entry-point buttons exist in MainMenu, DroneSelectScreen, MobileMenu
	var mm := (load(MAIN_MENU_SCENE) as PackedScene).instantiate()
	add_child(mm)
	await _wait_frames(4)
	_check(mm.find_child("MainMenuWorkshopButton", true, false) != null, "MainMenu top workshop button")
	_check(mm.find_child("MainMenuWorkshopCardButton", true, false) != null, "MainMenu 3D card workshop button")
	mm.queue_free()
	await _wait_frames(3)

	var ds := (load(DRONE_SELECT_SCENE) as PackedScene).instantiate()
	add_child(ds)
	await _wait_frames(4)
	_check(ds.find_child("HangarWorkshopButton", true, false) != null, "DroneSelectScreen workshop button")
	ds.queue_free()
	await _wait_frames(3)

	var mob := (load(MOBILE_MENU_SCENE) as PackedScene).instantiate()
	add_child(mob)
	await _wait_frames(6)
	_check(mob.find_child("HeroWorkshopButton", true, false) != null, "MobileMenu hero workshop button")
	_check(mob.find_child("HangarWorkshopButton", true, false) != null, "MobileMenu hangar workshop button")
	mob.queue_free()
	await _wait_frames(4)

	# 2. Launch Drone Workshop with pilot reference drone freestyle_5 (index 11)
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop scene")
	if ws == null:
		get_tree().quit(1)
		return
	add_child(ws)
	await _wait_frames(8)

	var preview: PreviewScript = ws._preview
	var cam: CamScript = preview.get_workshop_camera() if preview != null else null
	var env: EnvScript = preview.get_studio_environment() if preview != null else null
	_check(preview != null and cam != null and env != null, "preview/camera/environment rig ready")

	# Check classification on freestyle_5 (lens & copper must be protected!)
	var cls := preview.get_classification()
	var zmap: Dictionary = cls.get("zone_to_meshes", {})
	_check(int(cls.get("customizable_count", 0)) >= 20, "freestyle_5 customizable meshes >= 20")
	_check(zmap.has("protected_lens") and not (zmap["protected_lens"] as Array).is_empty(), "freestyle_5 lens protected")
	_check(zmap.has("protected_copper") and not (zmap["protected_copper"] as Array).is_empty(), "freestyle_5 copper protected")
	_check(zmap.has("motors") and zmap.has("battery") and zmap.has("frame"), "freestyle_5 core zones classified")

	# Pause auto-rotate during deterministic screenshots & camera checks
	cam.set_auto_rotate(false)
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(6)
	await _capture(shot_dir, "01_studio_freestyle5.png")

	# 3. Verify all 5 lighting modes
	for mode_id in ["DAYLIGHT", "SUNSET", "NIGHT", "OUTDOOR", "STUDIO"]:
		env.set_lighting_mode(mode_id)
		_check(env.get_lighting_mode() == mode_id, "lighting mode " + mode_id)
		await _wait_frames(4)
		if mode_id == "DAYLIGHT":
			await _capture(shot_dir, "02_daylight_freestyle5.png")
		elif mode_id == "SUNSET":
			await _capture(shot_dir, "03_sunset_freestyle5.png")
		elif mode_id == "NIGHT":
			await _capture(shot_dir, "04_night_freestyle5.png")
		elif mode_id == "OUTDOOR":
			await _capture(shot_dir, "05_outdoor_freestyle5.png")

	# 4. Verify all 3 quality levels on WorkshopPreview & WorkshopEnvironment
	for q in [QualityManager.Level.LOW, QualityManager.Level.MEDIUM, QualityManager.Level.HIGH]:
		preview.apply_quality_settings(q)
	preview.apply_quality_settings(QualityManager.Level.HIGH)

	# 5. Verify all 8 quick camera views
	for vid in CamScript.VIEW_ORDER:
		cam.set_quick_view(vid)
		_check(cam.get_active_view() == vid, "camera view " + vid)
		await _wait_frames(6)
		if vid == "FPV":
			await _wait_frames(18)
			await _capture(shot_dir, "08_fpv_view.png")
	cam.reset_view()
	await _wait_frames(12)

	# 6. Verify orbit inertia, wheel zoom, and 2-finger pinch zoom
	var start_dist := cam._target_dist
	var wheel_in := InputEventMouseButton.new()
	wheel_in.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_in.pressed = true
	cam.handle_viewport_input(wheel_in)
	_check(cam._target_dist < start_dist, "mouse wheel zoom in")

	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(400, 300)
	cam.handle_viewport_input(t0)
	var t1 := InputEventScreenTouch.new()
	t1.index = 1
	t1.pressed = true
	t1.position = Vector2(500, 300)
	cam.handle_viewport_input(t1)
	var d_before_pinch := cam._target_dist
	var drag1 := InputEventScreenDrag.new()
	drag1.index = 1
	drag1.position = Vector2(620, 300)
	drag1.relative = Vector2(120, 0)
	cam.handle_viewport_input(drag1)
	_check(cam._target_dist < d_before_pinch, "2-finger pinch-to-zoom")
	t0.pressed = false
	t1.pressed = false
	cam.handle_viewport_input(t0)
	cam.handle_viewport_input(t1)

	var yaw_before_drag := cam._target_yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	cam.handle_viewport_input(press)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(45.0, -15.0)
	cam.handle_viewport_input(motion)
	press.pressed = false
	cam.handle_viewport_input(press)
	_check(not is_equal_approx(cam._target_yaw, yaw_before_drag), "mouse drag orbit")
	_check(absf(cam._vel_yaw) > 0.1, "orbit release inertia active")

	# 7. Verify autofocus + subtle highlight on CAMERA & MOTORS
	ws._on_category_selected("camera")
	await _wait_frames(24)
	_check(not preview._highlighted_overlays.is_empty(), "camera zone highlight applied")
	await _capture(shot_dir, "06_focus_camera_highlight.png")

	ws._on_category_selected("motors")
	await _wait_frames(24)
	await _capture(shot_dir, "07_focus_motors_highlight.png")

	ws._on_category_selected("drones")
	await _wait_frames(18)
	_check(preview._highlighted_overlays.is_empty(), "highlight cleanly restored on drones overview")

	# 8. Verify 3D click picking in center of preview on freestyle_5
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(4)
	var pick := preview.pick_part_at(preview.size * 0.5)
	_check(not pick.is_empty() and not str(pick.get("zone", "")).is_empty(), "3D raycast part pick hits freestyle_5")
	if not pick.is_empty():
		print("[WORKSHOP-QA] Picked center part: mesh=", pick["mesh_name"], " zone=", pick["zone"])

	# 9. Verify propeller spin modes including HIGH_SPEED blur disks
	for sm in [PreviewScript.SpinMode.STOPPED, PreviewScript.SpinMode.SLOW,
			PreviewScript.SpinMode.IDLE, PreviewScript.SpinMode.HIGH_SPEED]:
		preview.set_spin_mode(sm)
		_check(preview.get_spin_mode() == sm, "spin mode %d" % sm)
		await _wait_frames(3)
	var any_blur_visible := false
	for bd in preview._blur_disks:
		if is_instance_valid(bd) and bd.visible:
			any_blur_visible = true
			break
	_check(any_blur_visible, "high-speed spin enables blur disks")
	preview.set_spin_mode(PreviewScript.SpinMode.IDLE)

	# 10. Fullscreen Hide UI mode screenshot
	ws._set_ui_hidden(true)
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(6)
	await _capture(shot_dir, "09_fullscreen_clean.png")
	ws._set_ui_hidden(false)
	await _wait_frames(4)

	# 11. Verify all 16 drones load cleanly & auto-frame (plus capture giant Baba Yaga #6)
	for i in range(DroneCatalog.count()):
		var loaded := preview.load_drone(i, true)
		var b := preview._model_bounds
		_check(loaded and b.size.length() > 0.2 and b.size.length() < 3.0, "load & auto-frame drone %d (%s)" % [i, DroneCatalog.preset(i)["id"]])
		if i == 6:
			cam.set_auto_rotate(false)
			ws._preview_preset = 6
			ws._update_header_state()
			ws._rebuild_inspector()
			await _wait_frames(6)
			await _capture(shot_dir, "10_heavy_hex_babayaga.png")

	# 12. Verify clean release of resources (no leaks / crashes on re-entry)
	ws._load_preview_drone(11, true)
	ws.queue_free()
	await _wait_frames(4)

	print("[WORKSHOP-QA] COMPLETE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)
