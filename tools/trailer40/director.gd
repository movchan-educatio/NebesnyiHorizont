extends Node

## Offline capture for the 40-second trailer. Run through capture.ps1 (fixed
## 30 fps, isolated APPDATA). TRAILER_JOB selects the job, TRAILER_OUT the
## frame directory.

const Combat = preload("res://tools/trailer40/combat_shots.gd")
const Studio = preload("res://tools/trailer40/studio_shots.gd")
const Runs = preload("res://tools/trailer40/run_shots.gd")
const Menus = preload("res://tools/trailer40/menu_shots.gd")
const LEVELS := {
	"airport": ["res://sceneries/AirportLevel.tscn", "airport"],
	"ruins": ["res://sceneries/RuinsLevel.tscn", "ruins"],
	"lis": ["res://sceneries/LisLevel.tscn", "lis_forest_freestyle"],
	"oilrig": ["res://sceneries/OilRigLevel.tscn", "oilrig"],
}

var out_dir := ""
var level: Node3D = null
var cam: Camera3D = null
## "game" keeps the flight HUD without touch controls, "clean" hides all UI.
var ui_mode := ""
## Speed of the scripted flight in m/s, shown by the flight HUD.
var speed := 0.0
var _layers: Array = []
var _controls: Array = []
var _tick := 0


func _ready() -> void:
	process_priority = 10000
	process_mode = Node.PROCESS_MODE_ALWAYS
	out_dir = OS.get_environment("TRAILER_OUT")
	call_deferred("_run")


func _run() -> void:
	var job := OS.get_environment("TRAILER_JOB")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = Vector2i(1920, 1080)
	Global.game_mode = Global.GameMode.FREE
	Global.menu_settings["language"] = "uk"
	if job.begins_with("run_"):
		await Runs.freestyle(self, job.trim_prefix("run_"))
	elif job.begins_with("combat"):
		await Combat.run(self, job)
	elif job == "launch":
		await Runs.launch(self)
	elif job == "catapult":
		await Runs.catapult(self)
	elif job == "studio":
		await Studio.gallery(self)
		await Studio.presets(self)
	elif job == "exploded":
		await Studio.exploded(self)
	elif job == "workshop":
		await Menus.workshop(self)
	elif job == "hangar":
		await Menus.hangar(self)
	print("[TRAILER] done ", job)
	await wait_frames(3)
	# Engine shutdown hangs on this GPU driver; frames are already on disk.
	OS.kill(OS.get_process_id())


func load_level(map_id: String, mode: int, preset: int, operator := false,
		catapult := false) -> void:
	OS.set_environment("DRONE_OPERATOR_LAUNCH", "1" if operator else "0")
	OS.set_environment("DRONE_CATAPULT_LAUNCH", "1" if catapult else "0")
	Global.play_mode = mode
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = preset
	Global.menu_settings["drone_preset"] = preset
	Global.menu_settings["drone_weapon"] = "none"
	Global.menu_settings["selected_map"] = LEVELS[map_id][1]
	Global.menu_settings["operator_first_person_launch"] = operator
	DroneCatalog.apply(preset)
	seed(7782)
	level = (load(LEVELS[map_id][0]) as PackedScene).instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var waited := 0
	while not bool(level.get("is_level_ready")) and waited < 3600:
		waited += 1
		await get_tree().process_frame
	print("[TRAILER] level ready ", map_id)
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	await wait_frames(45)


func wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


func drone() -> RigidBody3D:
	return level.get_node_or_null("Drone") as RigidBody3D


func make_camera(fov := 70.0) -> Camera3D:
	if cam == null or not is_instance_valid(cam):
		cam = Camera3D.new()
		cam.name = "TrailerCamera"
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		level.add_child(cam)
	cam.fov = fov
	cam.far = 3200.0
	cam.near = 0.015
	cam.current = true
	return cam


func ground_y(x: float, z: float, from_y := 400.0) -> float:
	var space := level.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -100.0, z), 1)
	var player := drone()
	if player != null:
		query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query)
	return float((hit["position"] as Vector3).y) if not hit.is_empty() else 0.0


func grab(path: String) -> void:
	get_viewport().scaling_3d_scale = 1.0
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_jpg(path, 0.95)


func shot_dir(shot: String) -> String:
	var dir := out_dir.path_join(shot)
	DirAccess.make_dir_recursive_absolute(dir)
	print("[TRAILER] shot ", shot, " ", Time.get_ticks_msec() / 1000)
	return dir


func set_ui(mode: String) -> void:
	if mode != ui_mode:
		for node in _layers + _controls:
			if is_instance_valid(node) and node.has_meta("_trailer_vis"):
				node.visible = bool(node.get_meta("_trailer_vis"))
				node.remove_meta("_trailer_vis")
	ui_mode = mode
	_tick = 0


func _hide(node: Node) -> void:
	if not node.has_meta("_trailer_vis"):
		node.set_meta("_trailer_vis", node.get("visible"))
	node.set("visible", false)


func _process(_delta: float) -> void:
	if ui_mode == "":
		return
	get_viewport().scaling_3d_scale = 1.0
	if _tick % 15 == 0:
		_layers = get_tree().root.find_children("*", "CanvasLayer", true, false)
		_controls = get_tree().root.find_children("*", "Control", true, false)
	_tick += 1
	if ui_mode == "clean":
		for layer in _layers:
			if is_instance_valid(layer):
				_hide(layer)
		# The flight HUD sits directly under the drone, outside any CanvasLayer.
		for control in _controls:
			if is_instance_valid(control) and not (control.get_parent() is Control):
				_hide(control)
		return
	var touch := get_node_or_null("/root/TouchControls")
	if touch != null:
		touch.set("visible", false)
	for control in _controls:
		if is_instance_valid(control):
			_tidy(control)


## Drops touch hints and distant objective markers from the flight HUD.
func _tidy(control: Control) -> void:
	if control is BaseButton or control.name in [&"HUDStatus", &"TopBannerStack", &"ObjectiveMarkers"]:
		control.visible = false
		return
	if not control is Label:
		return
	var label := control as Label
	var text := label.text
	if text.begins_with("СЕНСОРНЕ") or text.begins_with("ОПТИКА"):
		label.self_modulate.a = 0.0
		if label.get_parent() is PanelContainer:
			(label.get_parent() as Control).self_modulate.a = 0.0
		return
	if label.get_parent().get_parent().name == &"HUDSpeedScale":
		label.text = "%03d" % int(speed * 3.6)
		return
	if text.contains(" FPS") and text.contains("\n"):
		text = text.substr(text.find("\n") + 1)
	if text.contains("km/h"):
		var lines := text.split("\n")
		lines[-1] = "%d km/h%s" % [int(speed * 3.6), lines[-1].get_slice("km/h", 1)]
		text = "\n".join(lines)
	if text.contains("ANGLE"):
		var lines := text.split("\n")
		var kept := PackedStringArray()
		for line in lines:
			if not line.contains("КНОПКА"):
				kept.append(line.get_slice("   GAS", 0))
		text = "\n".join(kept)
	if text != label.text:
		label.text = text


func visual_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var empty := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		bounds = box if empty else bounds.merge(box)
		empty = false
	return bounds


func dump_ui() -> void:
	for control in get_tree().root.find_children("*", "Control", true, false):
		if (control as Control).is_visible_in_tree() and control.get("text") != null \
				and str(control.get("text")) != "":
			print("[UI] ", control.get_path(), " = ", str(control.get("text")).replace("\n", " / "))
