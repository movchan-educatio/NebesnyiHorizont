extends Node
## Visual QA for the on-foot bodycam mode.  Instantiates the infantry defence
## level, poses the soldier (hip / ADS / lean / reload / pause) and saves a PNG
## per state.  Driven by the FPS_SHOTS_QA environment variable through
## DebugShot, so it never runs in a normal game session.

var _errors := 0
var _dir := ""


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _shot(tag: String) -> void:
	await _wait_frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_errors += 1
		push_error("[FPSSHOT] no image for " + tag)
		return
	var path := _dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("[FPSSHOT] ", path, " size=", img.get_size(), " err=", err)


func _run() -> void:
	_dir = OS.get_environment("FPS_SHOT_DIR")
	if _dir.is_empty():
		_dir = "user://fps_shots"
	DirAccess.make_dir_recursive_absolute(_dir)
	Global.menu_settings["infantry_map"] = "promzona_plavni"
	Global.menu_settings["fps_bodycam_fx"] = true
	var inf_ps := load("res://sceneries/InfantryDefenseLevel.tscn") as PackedScene
	var inf := inf_ps.instantiate()
	get_tree().root.add_child(inf)
	get_tree().current_scene = inf
	for _f in range(180):
		await _wait_frames(2)
		var wh: Variant = inf.get("_world_host")
		if wh != null and inf.get("hud") != null \
				and bool(wh.get_meta("infantry_world_ready", false)):
			break
	await _wait_physics(90)

	var player: Node3D = inf.get("player")
	var hud: Node = inf.get("hud")
	if player == null or hud == null:
		push_error("[FPSSHOT] level did not spawn player/hud")
		get_tree().quit(1)
		return
	await _shot("01_hip")

	# Pause menu via the hamburger button (the crash regression).  Capture it
	# first, while the squad is still at range: by the end of the animation
	# sequence an enemy can be pressed into the lens and the frame reads as a
	# rendering bug instead of a menu test.
	var vp: Vector2 = hud.call("_vp_size")
	var mr: Rect2 = hud.call("_menu_rect", vp)
	hud.call("_pointer_down", 9, mr.get_center())
	hud.call("_pointer_up", 9)
	await _wait_frames(6)
	await _shot("02_pause_menu")
	inf.call("close_pause_menu")
	await _wait_frames(4)

	# ADS: collimator dot should be centred, HUD crosshair hidden.
	player.set("ads_active", true)
	await _wait_physics(70)
	await _shot("03_ads")
	player.set("ads_active", false)
	await _wait_physics(40)

	# Lean left/right: real head offset + roll, controls stay usable.
	player.call("set_lean", -1.0)
	await _wait_physics(55)
	await _shot("04_lean_left")
	player.call("set_lean", 1.0)
	await _wait_physics(70)
	await _shot("05_lean_right")
	player.call("set_lean", 0.0)
	await _wait_physics(30)

	# Reload: capture the mid-animation dip with the magazine/bolt motion.
	player.call("select_weapon", 1)
	await _wait_physics(30)
	player.call("_try_fire")
	await _wait_physics(20)
	player.call("request_reload")
	await _wait_physics(28)
	await _shot("06_reload")
	await _wait_physics(260)

	print("[FPSSHOT] done errors=", _errors, " dir=", _dir)
	get_tree().quit(1 if _errors > 0 else 0)
