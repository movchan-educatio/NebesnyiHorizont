extends Node

## Visual capture of the premium weapon pods (Blunderbuss, rotary MG,
## grenade launcher, rocket rail) in the three places players see them:
##   * in flight (FPV viewmodel + HUD),
##   * in the mobile menu / hangar preview,
##   * on the hangar pedestal after selecting each pod.
## Run windowed:
##   Godot --path . res://test/qa_premium_weapons_shots.tscn
## Output: res://qa_shots/premium_weapons/*.png

const LevelScene := preload("res://sceneries/BigLevel.tscn")
const MENU := preload("res://GUI/mobile/MobileMenu.tscn")
const OUT_DIR := "res://qa_shots/premium_weapons"
const WEAPONS: Array[String] = ["shotgun", "mg", "launcher", "rocket"]

var _saved_mode := 0
var _saved_weapon := "mg"
var _saved_preset := 0


func _ready() -> void:
	get_window().size = Vector2i(1600, 900)
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("[PREMIUM_SHOTS] FAIL no image for ", name)
		return
	var err := img.save_png(OUT_DIR.path_join(name))
	print("[PREMIUM_SHOTS] ", name, " size=", img.get_size(), " err=", err)


func _free_level(level: Node) -> void:
	if level == null or not is_instance_valid(level):
		return
	if get_tree().current_scene == level:
		get_tree().current_scene = null
	level.queue_free()
	await get_tree().create_timer(0.6).timeout


func _spawn_level() -> Node3D:
	var level := LevelScene.instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for _i in range(240):
		await get_tree().process_frame
		if (level.get("is_level_ready") == true):
			break
	await get_tree().create_timer(1.2).timeout
	return level


func _run() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_saved_mode = Global.play_mode
	_saved_weapon = Global.get_drone_weapon()
	_saved_preset = Global.drone_preset
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	Global.chain_briefing_pending = false
	Global.drone_preset = 0

	# --- in flight: one sortie per pod ----------------------------------
	var idx := 1
	for wid in WEAPONS:
		Global.menu_settings["drone_weapon"] = wid
		var level := await _spawn_level()
		var drone := level.get_node_or_null("Drone") as RigidBody3D
		if drone != null:
			drone.freeze = true
			drone.gravity_scale = 0.0
			drone.global_position = Vector3(0.0, 42.0, 110.0)
			drone.linear_velocity = Vector3.ZERO
			drone.rotation = Vector3(deg_to_rad(-9.0), deg_to_rad(24.0), 0.0)
			var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
			if fpv != null:
				fpv.current = true
		await get_tree().create_timer(1.4).timeout
		await _shot("%02d_fpv_%s.png" % [idx, wid])
		idx += 1
		await _free_level(level)

	# --- menu / hangar: weapon row + mounted pod on the pedestal --------
	var menu := MENU.instantiate()
	add_child(menu)
	await get_tree().create_timer(1.2).timeout
	menu.call("_show", "drone")
	await get_tree().create_timer(1.0).timeout
	for wid in WEAPONS:
		menu.call("_on_weapon_selected", wid, "hangar")
		await get_tree().create_timer(0.9).timeout
		await _shot("%02d_hangar_%s.png" % [idx, wid])
		idx += 1
	await get_tree().create_timer(0.4).timeout
	menu.queue_free()

	Global.menu_settings["drone_weapon"] = _saved_weapon
	Global.play_mode = _saved_mode
	Global.drone_preset = _saved_preset
	await get_tree().create_timer(0.4).timeout
	print("[PREMIUM_SHOTS] COMPLETE")
	get_tree().quit(0)
