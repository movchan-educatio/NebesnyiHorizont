extends Node3D


var pause_menu = preload("res://GUI/PauseMenu.tscn")
const VisualEnhancer = preload("res://scripts/util/visual_enhancer.gd")
const LevelRainLensScript = preload("res://scripts/util/rain_lens_overlay.gd")
const _LevelMaterialUpgrader = preload("res://scripts/util/material_upgrader.gd")
const _LevelFrontlineTerrain = preload("res://scripts/util/frontline_terrain.gd")
const _LevelExplosion = preload("res://combat/explosion.gd")
const _LevelHitFx = preload("res://combat/hit_fx.gd")
const _LevelCombatSfx = preload("res://combat/sfx.gd")

var cameras := []
var camera_index := 0
var camera: Camera3D = null

@onready var drone := $Drone
@onready var radio_controller := $RadioController

var tracks := []
var _respawn_seq: int = 0
var _level_rain_lens: CanvasLayer = null


func _ready() -> void:
	# Standardize lighting, ACES tonemap, SSAO, soft shadows, ground shader, and SuperView FOV
	VisualEnhancer.apply_to_scene(self)

	# Apply the saved radio/gamepad mapping in every level, not only BigLevel;
	# without this a direct scene launch kept the project's default bindings.
	Controls.load_input_map()
	var radio := get_node_or_null("RadioController")
	if radio != null and radio.has_method("refresh_bindings"):
		radio.call("refresh_bindings")

	if drone != null:
		DroneCatalog.apply_to_drone(drone, Global.drone_preset)

	cameras = get_cameras(self)
	# First-person only: keep the drone's FPV camera and discard every
	# external chase/orbit/front camera.  The cockpit view is the game.
	var fpv_only: Array = []
	for c in cameras:
		if c != null and c.name == "FPVCamera":
			fpv_only.append(c)
	if fpv_only.is_empty() and not cameras.is_empty():
		fpv_only.append(cameras[0])
	cameras = fpv_only
	if not cameras.is_empty():
		camera_index = 0
		camera = cameras[0]
		change_camera()
	
	for c in get_children():
		if c is Track:
			tracks.append(c)
	var _discard = Global.connect("game_mode_changed", Callable(self, "_on_game_mode_changed"))
	
	if drone != null:
		_discard = drone.connect("respawned", Callable(self, "_on_drone_reset"))
		if drone.has_signal("crashed") and not drone.crashed.is_connected(_on_drone_crashed):
			drone.crashed.connect(_on_drone_crashed)
	
	var pause_canvas := CanvasLayer.new()
	pause_canvas.name = "PauseCanvasLayer"
	pause_canvas.layer = 100
	pause_canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_canvas)

	pause_menu = pause_menu.instantiate()
	pause_canvas.add_child(pause_menu)
	pause_menu.visible = false
	_discard = pause_menu.connect("resumed", Callable(self, "_on_resume"))
	_discard = pause_menu.connect("menu", Callable(self, "_on_return_to_menu"))

	# Touch sticks are available in every level, not only BigLevel.  The
	# overlay also owns the on-screen ARM button, so City/Course levels get
	# the same phone control scheme.
	var touch := get_node_or_null("/root/TouchControls")
	if touch != null:
		touch.call("begin", get_instance_id())
	_init_level_rain_lens()
	if GameSettings != null and not GameSettings.hud_config_updated.is_connected(_on_level_hud_config_updated):
		GameSettings.hud_config_updated.connect(_on_level_hud_config_updated)
	if not has_method("_dismiss_global_loading_overlay"):
		call_deferred("_finish_standalone_level_load")


func _finish_standalone_level_load() -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null:
		var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
		if overlay != null and is_instance_valid(overlay):
			overlay.queue_free()
	if Audio != null and Audio.has_method("finish_map_load"):
		Audio.finish_map_load(0.2)


func _init_level_rain_lens() -> void:
	if get_node_or_null("RainLensOverlay") != null:
		return
	if self.get("_rain_lens_overlay") != null:
		return
	_level_rain_lens = LevelRainLensScript.new()
	_level_rain_lens.name = "RainLensOverlay"
	add_child(_level_rain_lens)
	_level_rain_lens.setup(drone)
	if GameSettings != null and not GameSettings.hud_config_updated.is_connected(_sync_level_rain_lens):
		GameSettings.hud_config_updated.connect(_sync_level_rain_lens)
	_sync_level_rain_lens()


func _sync_level_rain_lens() -> void:
	if _level_rain_lens == null or not is_instance_valid(_level_rain_lens):
		return
	if GameSettings == null:
		return
	var w := clampi(int(GameSettings.hud_config.get("weather", 0)), 0, 4)
	var fx_on := bool(GameSettings.hud_config.get("rain_lens_fx", true))
	_level_rain_lens.set_weather_state(w, fx_on)


func _is_true_mobile_or_qa_pause() -> bool:
	return OS.has_feature("ios") or OS.get_name() == "iOS" \
			or OS.has_feature("mobile") or OS.get_environment("QA_TEST_IOS_PAUSE") == "1"


func handle_app_backgrounded(is_paused_notif: bool = true) -> void:
	var tree := get_tree()
	if tree != null and is_inside_tree() and not tree.paused:
		tree.paused = true
		if drone != null and is_instance_valid(drone) and drone is RigidBody3D:
			(drone as RigidBody3D).freeze = true
		if pause_menu != null and is_instance_valid(pause_menu) and pause_menu.has_method("show_menu"):
			pause_menu.call("show_menu", true)
		if DisplayServer.get_name() != "headless":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if Audio != null and is_instance_valid(Audio) and Audio.has_method("on_app_backgrounded"):
		Audio.call("on_app_backgrounded")
	if Graphics != null and is_instance_valid(Graphics) and Graphics.has_method("on_app_backgrounded"):
		Graphics.call("on_app_backgrounded", is_paused_notif)


func handle_app_resumed() -> void:
	if Audio != null and is_instance_valid(Audio) and Audio.has_method("on_app_resumed"):
		Audio.call("on_app_resumed")
	if Graphics != null and is_instance_valid(Graphics) and Graphics.has_method("on_app_resumed"):
		Graphics.call("on_app_resumed")


func _notification(what: int) -> void:
	if not _is_true_mobile_or_qa_pause():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		handle_app_backgrounded(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		handle_app_backgrounded(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		handle_app_resumed()


func _exit_tree() -> void:
	if GameSettings != null and GameSettings.hud_config_updated.is_connected(_on_level_hud_config_updated):
		GameSettings.hud_config_updated.disconnect(_on_level_hud_config_updated)
	if GameSettings != null and GameSettings.hud_config_updated.is_connected(_sync_level_rain_lens):
		GameSettings.hud_config_updated.disconnect(_sync_level_rain_lens)
	if Global != null and Global.game_mode_changed.is_connected(_on_game_mode_changed):
		Global.game_mode_changed.disconnect(_on_game_mode_changed)
	var touch := get_node_or_null("/root/TouchControls")
	if touch != null:
		touch.call("end", get_instance_id())
	_LevelFrontlineTerrain.clear_level_state()
	if DroneCatalog != null and is_instance_valid(DroneCatalog) and DroneCatalog.has_method("trim_model_cache"):
		DroneCatalog.call("trim_model_cache", 4)


func _input(event: InputEvent) -> void:
	if Controls.is_action_edge(event, "respawn"):
		request_respawn()
		get_viewport().set_input_as_handled()

	# Keep arming in the common level handler so training, city and BigLevel all
	# react to the same keyboard, button and synthetic axis-switch events.
	var key_event := event as InputEventKey
	var space_pressed: bool = key_event != null and key_event.pressed \
			and not key_event.echo and (key_event.keycode == KEY_SPACE or key_event.physical_keycode == KEY_SPACE)
	var toggle_arm: bool = space_pressed or Controls.is_action_edge(event, "toggle_arm")
	var arm_pressed: bool = event.is_action_pressed("arm")
	var arm_released: bool = event.is_action_released("arm")
	var active_drone := get_node_or_null("Drone") as Drone
	if active_drone != null and active_drone.flight_controller != null:
		if toggle_arm:
			if active_drone.flight_controller.state_armed:
				active_drone.flight_controller.request_disarm()
			else:
				active_drone.flight_controller.request_arm()
			get_viewport().set_input_as_handled()
		elif arm_pressed:
			active_drone.flight_controller.request_arm()
			get_viewport().set_input_as_handled()
		elif arm_released:
			active_drone.flight_controller.request_disarm()
			get_viewport().set_input_as_handled()
	
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if camera != null and camera.name == "FPVCamera":
			if ke.keycode == KEY_C and not ke.ctrl_pressed and not ke.alt_pressed:
				_adjust_camera_tilt(2.5)
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_V:
				_adjust_camera_tilt(-2.5)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("cycle_video_mode"):
		var vo := get_node_or_null("FPVOverlay")
		if vo != null and vo.has_method("set_user_visible"):
			vo.call("set_user_visible", true)
		Graphics.cycle_fpv_video_mode()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	
	if event.is_action("pause_menu") and event.is_pressed() and not event.is_echo():
		var tree := get_tree()
		if tree != null and not tree.paused and pause_menu != null:
			tree.paused = true
			if pause_menu.has_method("show_menu"):
				pause_menu.show_menu(true)
			else:
				pause_menu.visible = true
			if pause_menu.has_method("_set_drone_frozen"):
				pause_menu._set_drone_frozen(true)
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		elif pause_menu.visible and pause_menu.can_resume:
			pause_menu.emit_signal("resumed")


func _on_level_hud_config_updated() -> void:
	if has_method("_refresh_model_visibility"):
		return
	var is_fpv := camera != null and camera.name == "FPVCamera"
	_configure_drone_visuals_for_camera(is_fpv)


func _adjust_camera_tilt(delta_deg: float) -> void:
	var fpv := camera as Camera3D
	if fpv == null or fpv.name != "FPVCamera":
		return
	var current_tilt: float = fpv.rotation_degrees.x
	var new_tilt: float = clampf(current_tilt + delta_deg,
			GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT)
	fpv.rotation_degrees.x = new_tilt
	fpv.set_meta("base_rot", Vector3(new_tilt, 0.0, 0.0))
	_on_camera_tilt_changed(new_tilt)


func _on_camera_tilt_changed(_tilt_deg: float) -> void:
	pass


func get_cameras(node: Node) -> Array:
	var cams := []
	for child in node.get_children():
		if child is Camera3D:
			cams.append(child)
		if not child is FPVCamera:
			cams += get_cameras(child)
	return cams


func change_camera() -> void:
	if cameras.is_empty():
		return
	camera_index = posmod(camera_index, cameras.size())
	if camera != null and is_instance_valid(camera):
		camera.visible = false
		camera.current = false
		var prev_quad: Variant = camera.get("render_quad") if camera is FPVCamera else null
		if prev_quad is Node3D and is_instance_valid(prev_quad):
			(prev_quad as Node3D).visible = false
	camera = cameras[camera_index]
	if camera == null or not is_instance_valid(camera):
		return
	camera.current = true
	var cur_quad: Variant = camera.get("render_quad") if camera is FPVCamera else null
	if cur_quad is Node3D and is_instance_valid(cur_quad):
		(cur_quad as Node3D).visible = (Graphics.graphics_settings["fisheye_mode"] != Graphics.FisheyeMode.OFF)
	camera.visible = true
	var fpv_overlay := get_node_or_null("FPVOverlay")
	if fpv_overlay != null and fpv_overlay.has_method("_sync_fisheye_barrel"):
		fpv_overlay.call("_sync_fisheye_barrel")
	
	var is_fpv := (camera.name == "FPVCamera")
	_configure_drone_visuals_for_camera(is_fpv)
	
	if drone != null and is_instance_valid(drone) and drone.get("hud") != null:
		drone.hud.visible = is_fpv


func _configure_drone_visuals_for_camera(is_fpv: bool) -> void:
	if drone == null:
		return
	var p := DroneCatalog.preset(Global.drone_preset)
	var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.cull_mask = 1
		fpv.near = clampf(float(p.get("fpv_cam_near", 0.015)), 0.010, 0.035)
		fpv.far = minf(fpv.far, 2500.0)
		fpv.fov = clampf(float(p.get("fpv_fov", 110.0)), 80.0, 120.0)
		var cam_pos = p.get("fpv_cam_pos", null)
		if cam_pos is Vector3:
			fpv.position = cam_pos
			fpv.set_meta("desired_local_pos", fpv.position)
			fpv.set_meta("base_pos", fpv.position)
		var cam_pitch = GameSettings.get_camera_tilt(Global.drone_preset) if GameSettings != null \
				else p.get("fpv_cam_pitch", null)
		if cam_pitch != null:
			fpv.rotation_degrees = Vector3(clampf(float(cam_pitch),
					GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT), 0.0, 0.0)
			fpv.set_meta("base_rot", fpv.rotation_degrees)
	var model_root := drone.get_node_or_null("DroneModel") as Node3D
	if model_root != null:
		model_root.visible = true
		var cam_local: Vector3 = fpv.position if fpv != null else (p.get("fpv_cam_pos", Vector3.ZERO) as Vector3)
		DroneCatalog.apply_ufds_fpv_visibility(model_root, Global.drone_preset, cam_local,
				not is_fpv, false, false)
		var prop_sys = preload("res://scripts/util/DronePropellerSystem.gd")
		var rpms: Array = []
		if is_fpv and drone.get("_rpms") is Array:
			rpms = drone.get("_rpms")
		prop_sys.update_fpv_prop_blur(model_root, rpms, is_fpv)


func _hide_props_recursive(node: Node, hide_props: bool, keep_front: bool = false) -> void:
	if node == null:
		return
	var lower := String(node.name).to_lower()
	if node.is_in_group("drone_prop_pivot") or lower.contains("propeller") \
			or node.name == "PropellerAssembly":
		if node is Node3D:
			var front := lower.contains("fl") or lower.contains("fr") \
					or lower.ends_with("_0") or lower.ends_with("_1")
			(node as Node3D).visible = (not hide_props) or (keep_front and front)
	for child in node.get_children():
		_hide_props_recursive(child, hide_props, keep_front)


func _hide_fpv_obstructions_recursive(node: Node, model_root: Node3D, fpv: Camera3D, is_fpv: bool) -> void:
	if node == null:
		return
	var lower := String(node.name).to_lower()
	var is_obstruction := lower.contains("camera") or lower.contains("gimbal") \
			or lower.contains("lens") or lower.contains("warhead") \
			or lower.contains("payload") or lower.contains("fuze") \
			or lower.contains("bomb") or lower.contains("battery") \
			or lower.contains("lipo") or lower.contains("antenna") \
			or lower.contains("bumper") or lower.contains("skid")
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if not is_fpv:
			if mi.has_meta("_fpv_culled"):
				mi.visible = true
				mi.remove_meta("_fpv_culled")
		else:
			var near_cam := false
			var drone_3d := drone as Node3D
			if fpv != null and drone_3d != null:
				var inv_drone: Transform3D = drone_3d.global_transform.affine_inverse() if drone_3d.is_inside_tree() else Transform3D.IDENTITY
				var cam_local: Vector3 = fpv.position
				var mi_local_xform: Transform3D = (inv_drone * mi.global_transform) if mi.is_inside_tree() else mi.transform
				var box: AABB = mi_local_xform * mi.get_aabb()
				var center: Vector3 = box.get_center()
				var dist: float = center.distance_to(cam_local)
				# Anything sitting directly inside or slightly forward of the lens
				# blocks center-screen sightlines and touch controls.
				near_cam = dist < 0.14 or (center.z < cam_local.z + 0.04 and absf(center.x - cam_local.x) < 0.08 and absf(center.y - cam_local.y) < 0.08)
			if is_obstruction or near_cam:
				mi.visible = false
				mi.set_meta("_fpv_culled", true)
	for child in node.get_children():
		_hide_fpv_obstructions_recursive(child, model_root, fpv, is_fpv)


var _crash_cam_level: Camera3D = null


## Respawn entry point. Subclasses may extend it (BigLevel re-arms the drone).
func request_respawn() -> void:
	_respawn_seq += 1
	if _crash_cam_level != null and is_instance_valid(_crash_cam_level):
		_crash_cam_level.queue_free()
	_crash_cam_level = null
	if drone == null or not is_instance_valid(drone):
		return
	await drone._on_reset()
	var tree := get_tree()
	if tree == null or not is_inside_tree() or not is_instance_valid(drone):
		return
	var fpv := drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.current = true
	_configure_drone_visuals_for_camera(true)
	drone.freeze = false
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	await tree.physics_frame
	await tree.physics_frame
	if not is_inside_tree() or not is_instance_valid(drone):
		return
	if drone.flight_controller != null and not drone.flight_controller.state_armed:
		drone.flight_controller.request_arm(true)


func _on_drone_crashed(_reason: String) -> void:
	_respawn_seq += 1
	var seq := _respawn_seq
	var tree := get_tree()
	if tree == null:
		return
	if drone != null and is_instance_valid(drone):
		_configure_drone_visuals_for_camera(false)
		if _crash_cam_level == null or not is_instance_valid(_crash_cam_level):
			_crash_cam_level = Camera3D.new()
			_crash_cam_level.name = "LevelCrashCamera"
			_crash_cam_level.fov = 58.0
			_crash_cam_level.near = 0.08
			add_child(_crash_cam_level)
		var target: Vector3 = (drone as Node3D).global_position
		_crash_cam_level.global_position = target + Vector3(2.4, 1.35, 2.2)
		_crash_cam_level.look_at(target + Vector3.UP * 0.15, Vector3.UP)
		_crash_cam_level.current = true
	await tree.create_timer(1.85, false).timeout
	if seq != _respawn_seq or not is_inside_tree() or not is_instance_valid(self) or tree.paused:
		return
	request_respawn()


func _on_drone_reset() -> void:
	for track in tracks:
		track.reset_track()
	if Global.game_mode == Global.GameMode.RACE and Global.active_track:
		Global.active_track.initialize_replay(drone)
		Global.active_track.load_replays()
		Global.active_track.start_countdown()


func _on_resume() -> void:
	if pause_menu.can_resume:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		pause_menu.visible = false
		get_tree().paused = false
		if pause_menu.has_method("_set_drone_frozen"):
			pause_menu._set_drone_frozen(false)


## City/Course sit on the shared flat Ground plane.  VisualEnhancer replaces
## its material with the huge-wavelength grass shader, which reads as a flat
## green sheet at street level.  Use a tiled asphalt texture instead.
func use_urban_ground() -> void:
	var ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if ground == null:
		return
	var ft = load("res://scripts/util/frontline_terrain.gd")
	if ft != null:
		ground.material_override = ft._pbr("asphalt", Color(0.42, 0.42, 0.40), 0.10)


func _on_return_to_menu() -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var target_menu := "res://GUI/mobile/MobileMenu.tscn" if MenuUI.is_mobile_ui() else "res://GUI/MainMenu.tscn"
	tree.call_deferred("change_scene_to_file", target_menu)


func _on_game_mode_changed(mode: int) -> void:
	if mode == Global.GameMode.FREE or tracks.is_empty():
		if Global.active_track:
			Global.active_track.stop_race()
			Global.active_track.stop_recording_replay()
		Global.active_track = null
	elif mode == Global.GameMode.RACE:
		Global.active_track = get_closest_track()
		drone.reset()


func get_closest_track() -> Track:
	var has_launchpad := false
	var closest_idx := 0
	var new_idx := -1
	var closest_distance := 9999.9
	var new_distance := 0.0
	if tracks.is_empty():
		return null
	for track in tracks:
		new_idx += 1
		if not track.has_launchpad:
			continue
		has_launchpad = true
		for launch_pos in track.launch_areas:
			new_distance = (launch_pos.global_transform.origin - drone.global_transform.origin).length()
			if new_distance < closest_distance:
				closest_distance = new_distance
				closest_idx = new_idx
	if has_launchpad:
		return tracks[closest_idx]
	return null
