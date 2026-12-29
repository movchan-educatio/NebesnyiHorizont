class_name DvrReplayStudio
extends CanvasLayer

## Interactive FPV DVR & Cinematic Replay Studio.
## Overlays the live 3D map with timeline scrubbing, slow-motion (0.25x-2x),
## 6 camera modes (FPV, Chase, Orbit 360, Ground Operator, Recon UAV, Free),
## Blackbox oscilloscope overlay, FOV control, PNG snapshots, and .shdvr saves.

signal closed

const RecorderScript = preload("res://scripts/replay/dvr_flight_recorder.gd")
const BlackboxHudScript = preload("res://scripts/replay/blackbox_hud.gd")
const PropSysScript = preload("res://scripts/util/DronePropellerSystem.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")

enum CamMode { FPV = 0, CHASE = 1, ORBIT = 2, OPERATOR = 3, RECON = 4, FREE = 5 }

const CAM_LABELS := [
	["FPV", "FPV"],
	["ПЕРЕСЛІД.", "CHASE"],
	["ОРБІТА 360°", "ORBIT 360°"],
	["ОПЕРАТОР", "OPERATOR"],
	["РОЗВІДНИК", "RECON"],
	["ВІЛЬНА", "FREE"],
]
const SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0]

var _level_root: Node3D = null
var _live_drone: Node3D = null
var _prev_cam: Camera3D = null
var _prev_drone_vis: bool = true
var _prev_paused: bool = false

var _clip: Dictionary = {}
var _frame_count: int = 0
var _playhead_sec: float = 0.0
var _duration: float = 0.0
var _playing: bool = true
var _speed_idx: int = 2
var _cam_mode: int = CamMode.ORBIT
var _blackbox_visible: bool = true
var _ui_hidden: bool = false

# Orbit & Free camera state
var _orbit_yaw: float = 0.75
var _orbit_pitch: float = 0.28
var _orbit_dist: float = 2.6
var _dragging_orbit: bool = false
var _last_drag_pos: Vector2 = Vector2.ZERO
var _free_cam_pos: Vector3 = Vector3.ZERO
var _operator_pos: Vector3 = Vector3.ZERO
var _recon_angle: float = 0.0

# 3D replay actors
var _replay_root: Node3D = null
var _replay_drone: Node3D = null
var _replay_model: Node3D = null
var _replay_cam: Camera3D = null

# UI references
var _ui_root: Control = null
var _restore_btn: Button = null
var _blackbox: Control = null
var _scrub: HSlider = null
var _time_lbl: Label = null
var _play_btn: Button = null
var _speed_btn: Button = null
var _fov_slider: HSlider = null
var _fov_lbl: Label = null
var _status_lbl: Label = null
var _cam_btns: Dictionary = {}
var _syncing_scrub: bool = false


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _tx(ua: String, en: String) -> String:
	return en if _is_en() else ua


func open_with_clip(level_root: Node3D, clip: Dictionary) -> bool:
	if level_root == null or not is_instance_valid(level_root) or clip.is_empty():
		return false
	var cnt := int(clip.get("frame_count", 0))
	if cnt <= 1:
		return false
	layer = 92
	process_mode = Node.PROCESS_MODE_ALWAYS
	_level_root = level_root
	_clip = clip
	_frame_count = cnt
	_duration = maxf(float(clip.get("duration", 0.01)), 0.01)
	_playhead_sec = 0.0
	_playing = true
	_speed_idx = 2
	_cam_mode = CamMode.ORBIT

	var tree := level_root.get_tree()
	if tree != null:
		_prev_paused = tree.paused
		tree.paused = true
	var vp := level_root.get_viewport()
	if vp != null:
		_prev_cam = vp.get_camera_3d()
	_live_drone = level_root.get_node_or_null("Drone") as Node3D
	if _live_drone != null and is_instance_valid(_live_drone):
		_prev_drone_vis = _live_drone.visible
		_live_drone.visible = false

	_setup_3d_actors()
	_build_ui()
	_apply_frame(0, 0.0)
	return true


func _setup_3d_actors() -> void:
	_replay_root = Node3D.new()
	_replay_root.name = "DvrReplayRig"
	_level_root.add_child(_replay_root)

	_replay_drone = Node3D.new()
	_replay_drone.name = "ReplayDrone"
	_replay_root.add_child(_replay_drone)

	var preset_idx := int(_clip.get("preset_index", Global.drone_preset))
	_replay_model = DroneCatalog.attach_model(_replay_drone, preset_idx, false)

	_replay_cam = Camera3D.new()
	_replay_cam.name = "DvrReplayCamera"
	_replay_cam.fov = 78.0
	_replay_cam.near = 0.08
	_replay_cam.far = 2200.0
	_replay_root.add_child(_replay_cam)
	if DisplayServer.get_name() != "headless":
		_replay_cam.current = true

	var pos_arr: PackedVector3Array = _clip.get("pos", PackedVector3Array())
	if pos_arr.size() > 0:
		_operator_pos = pos_arr[0] + Vector3(3.5, 1.7, 3.5)
		_free_cam_pos = pos_arr[0] + Vector3(5.0, 3.5, 5.0)


func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_ui_root)

	# Top bar
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.offset_left = 14.0
	top_bar.offset_right = -14.0
	top_bar.offset_top = 12.0
	top_bar.offset_bottom = 58.0
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.05, 0.06, 0.08, 0.88)
	tsb.border_color = VoltThemeScript.YELLOW_BORDER
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(10)
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 6
	top_bar.add_theme_stylebox_override("panel", tsb)
	_ui_root.add_child(top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	top_bar.add_child(th)

	var title := Label.new()
	title.text = _tx("DVR & BLACKBOX СТУДІЯ", "DVR & BLACKBOX STUDIO")
	title.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	th.add_child(title)

	_status_lbl = Label.new()
	_status_lbl.text = "%s · %.1fs" % [str(_clip.get("map_id", "")).to_upper(), _duration]
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
	th.add_child(_status_lbl)

	var bb_btn := _mk_btn("BLACKBOX", "ghost")
	bb_btn.pressed.connect(func():
		_blackbox_visible = not _blackbox_visible
		if _blackbox != null:
			_blackbox.visible = _blackbox_visible
	)
	th.add_child(bb_btn)

	var snap_btn := _mk_btn(_tx("ФОТО", "SNAP"), "ghost")
	snap_btn.pressed.connect(_on_snapshot_pressed)
	th.add_child(snap_btn)

	var save_btn := _mk_btn(_tx("ЗБЕРЕГТИ .SHDVR", "SAVE .SHDVR"), "ghost")
	save_btn.pressed.connect(_on_save_clip_pressed)
	th.add_child(save_btn)

	var hide_btn := _mk_btn(_tx("СХОВАТИ UI", "HIDE UI"), "ghost")
	hide_btn.pressed.connect(func(): _set_ui_hidden(true))
	th.add_child(hide_btn)

	var close_btn := _mk_btn(_tx("ВИХІД ✕", "EXIT ✕"), "primary")
	close_btn.pressed.connect(close_studio)
	th.add_child(close_btn)

	# Blackbox Oscilloscope Overlay (above bottom timeline)
	_blackbox = BlackboxHudScript.new()
	_blackbox.name = "BlackboxHud"
	_blackbox.anchor_left = 0.0
	_blackbox.anchor_right = 1.0
	_blackbox.anchor_top = 1.0
	_blackbox.anchor_bottom = 1.0
	_blackbox.offset_left = 14.0
	_blackbox.offset_right = -14.0
	_blackbox.offset_top = -276.0
	_blackbox.offset_bottom = -132.0
	_blackbox.visible = _blackbox_visible
	_ui_root.add_child(_blackbox)

	# Bottom timeline & camera deck
	var bot := PanelContainer.new()
	bot.anchor_left = 0.0
	bot.anchor_right = 1.0
	bot.anchor_top = 1.0
	bot.anchor_bottom = 1.0
	bot.offset_left = 14.0
	bot.offset_right = -14.0
	bot.offset_top = -124.0
	bot.offset_bottom = -12.0
	bot.add_theme_stylebox_override("panel", tsb.duplicate())
	_ui_root.add_child(bot)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bot.add_child(bv)

	# Scrubber row
	var scrub_row := HBoxContainer.new()
	scrub_row.add_theme_constant_override("separation", 8)
	bv.add_child(scrub_row)

	_play_btn = _mk_btn("⏸", "primary")
	_play_btn.custom_minimum_size = Vector2(46, 32)
	_play_btn.pressed.connect(func():
		_playing = not _playing
		_play_btn.text = "⏸" if _playing else "▶"
	)
	scrub_row.add_child(_play_btn)

	var step_back := _mk_btn("⏮", "ghost")
	step_back.custom_minimum_size = Vector2(36, 32)
	step_back.pressed.connect(func():
		_playing = false
		_play_btn.text = "▶"
		_playhead_sec = maxf(_playhead_sec - 0.5, 0.0)
	)
	scrub_row.add_child(step_back)

	_scrub = HSlider.new()
	_scrub.min_value = 0.0
	_scrub.max_value = _duration
	_scrub.step = 0.01
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.value_changed.connect(func(v: float):
		if _syncing_scrub:
			return
		_playhead_sec = clampf(v, 0.0, _duration)
	)
	scrub_row.add_child(_scrub)

	_time_lbl = Label.new()
	_time_lbl.text = "00:00.0 / 00:00.0"
	_time_lbl.custom_minimum_size = Vector2(126, 0)
	_time_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_time_lbl.add_theme_font_size_override("font_size", 12)
	_time_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
	scrub_row.add_child(_time_lbl)

	_speed_btn = _mk_btn("1.0×", "ghost")
	_speed_btn.custom_minimum_size = Vector2(58, 32)
	_speed_btn.pressed.connect(func():
		_speed_idx = (_speed_idx + 1) % SPEEDS.size()
		_speed_btn.text = "%.2g×" % SPEEDS[_speed_idx]
	)
	scrub_row.add_child(_speed_btn)

	# Camera mode + FOV row
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	bv.add_child(cam_row)

	_cam_btns.clear()
	for i in range(CAM_LABELS.size()):
		var cbtn := _mk_btn(str(CAM_LABELS[i][1 if _is_en() else 0]), "selected" if i == _cam_mode else "ghost")
		cbtn.pressed.connect(func(): set_camera_mode(i))
		cam_row.add_child(cbtn)
		_cam_btns[i] = cbtn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cam_row.add_child(spacer)

	_fov_lbl = Label.new()
	_fov_lbl.text = "FOV 78°"
	_fov_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_fov_lbl.add_theme_font_size_override("font_size", 12)
	_fov_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
	cam_row.add_child(_fov_lbl)

	_fov_slider = HSlider.new()
	_fov_slider.min_value = 45.0
	_fov_slider.max_value = 120.0
	_fov_slider.step = 1.0
	_fov_slider.value = 78.0
	_fov_slider.custom_minimum_size = Vector2(110, 0)
	_fov_slider.value_changed.connect(func(v: float):
		if _replay_cam != null:
			_replay_cam.fov = v
		_fov_lbl.text = "FOV %.0f°" % v
	)
	cam_row.add_child(_fov_slider)

	# Restore UI corner button (when UI hidden)
	_restore_btn = _mk_btn(_tx("ПОКАЗАТИ UI", "SHOW UI"), "primary")
	_restore_btn.anchor_left = 1.0
	_restore_btn.anchor_right = 1.0
	_restore_btn.anchor_top = 0.0
	_restore_btn.offset_left = -150.0
	_restore_btn.offset_right = -16.0
	_restore_btn.offset_top = 14.0
	_restore_btn.offset_bottom = 50.0
	_restore_btn.visible = false
	_restore_btn.pressed.connect(func(): _set_ui_hidden(false))
	add_child(_restore_btn)


func _mk_btn(txt: String, variant: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_override("font", VoltThemeScript.font_mono())
	b.add_theme_font_size_override("font_size", 11)
	VoltThemeScript.apply_button_variant(b, variant, 8, 10, 4)
	return b


func set_camera_mode(mode: int) -> void:
	_cam_mode = clampi(mode, 0, CAM_LABELS.size() - 1)
	if _cam_mode == CamMode.FREE and _replay_cam != null:
		_free_cam_pos = _replay_cam.global_position
	for i in _cam_btns.keys():
		var btn := _cam_btns[i] as Button
		if btn != null:
			VoltThemeScript.apply_button_variant(btn, "selected" if int(i) == _cam_mode else "ghost", 8, 10, 4)


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	if _ui_root != null:
		_ui_root.visible = not hidden
	if _restore_btn != null:
		_restore_btn.visible = hidden


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_studio()
			return
		elif kc == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_playing = not _playing
			if _play_btn != null:
				_play_btn.text = "⏸" if _playing else "▶"
			return
	if _cam_mode == CamMode.ORBIT:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_dragging_orbit = mb.pressed
				_last_drag_pos = mb.position
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_orbit_dist = clampf(_orbit_dist - 0.35, 0.9, 14.0)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_orbit_dist = clampf(_orbit_dist + 0.35, 0.9, 14.0)
		elif event is InputEventMouseMotion and _dragging_orbit:
			var mm := event as InputEventMouseMotion
			_orbit_yaw -= mm.relative.x * 0.008
			_orbit_pitch = clampf(_orbit_pitch + mm.relative.y * 0.006, -0.45, 1.35)
		elif event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			_orbit_yaw -= sd.relative.x * 0.008
			_orbit_pitch = clampf(_orbit_pitch + sd.relative.y * 0.006, -0.45, 1.35)


func _process(delta: float) -> void:
	if _frame_count <= 1:
		return
	if _playing:
		_playhead_sec += delta * SPEEDS[_speed_idx]
		if _playhead_sec > _duration:
			_playhead_sec = 0.0
	var idx := _find_frame_for_time(_playhead_sec)
	_apply_frame(idx, delta)
	if _scrub != null:
		_syncing_scrub = true
		_scrub.value = _playhead_sec
		_syncing_scrub = false
	if _time_lbl != null:
		_time_lbl.text = "%02d:%04.1f / %02d:%04.1f" % [
			int(_playhead_sec) / 60, fmod(_playhead_sec, 60.0),
			int(_duration) / 60, fmod(_duration, 60.0)
		]


func _find_frame_for_time(t_sec: float) -> int:
	var times: PackedFloat32Array = _clip.get("times", PackedFloat32Array())
	if times.is_empty():
		return 0
	var lo := 0
	var hi := times.size() - 1
	while lo < hi:
		var mid := (lo + hi) >> 1
		if times[mid] < t_sec:
			lo = mid + 1
		else:
			hi = mid
	return clampi(lo, 0, _frame_count - 1)


func _apply_frame(idx: int, delta: float) -> void:
	var pos_arr: PackedVector3Array = _clip.get("pos", PackedVector3Array())
	var rot_arr: PackedVector3Array = _clip.get("rot", PackedVector3Array())
	var vel_arr: PackedVector3Array = _clip.get("vel", PackedVector3Array())
	var st_arr: PackedVector4Array = _clip.get("sticks", PackedVector4Array())
	var fl_arr: PackedByteArray = _clip.get("flags", PackedByteArray())
	if idx >= pos_arr.size():
		return

	var p := pos_arr[idx]
	var r := rot_arr[idx] if idx < rot_arr.size() else Vector3.ZERO
	var v := vel_arr[idx] if idx < vel_arr.size() else Vector3.ZERO
	var armed := (int(fl_arr[idx]) & 1) == 1 if idx < fl_arr.size() else false
	var thr := st_arr[idx].x if idx < st_arr.size() else 0.0

	if _replay_drone != null and is_instance_valid(_replay_drone):
		_replay_drone.global_position = p
		_replay_drone.global_rotation = r
		if _replay_model != null and is_instance_valid(_replay_model) and armed and delta > 0.0:
			var rpm := lerpf(6000.0, 24000.0, clampf(thr, 0.0, 1.0))
			PropSysScript.animate_propellers(_replay_model, delta * SPEEDS[_speed_idx], [rpm, rpm, rpm, rpm])

	_update_camera(p, r, v, delta)
	if _blackbox != null and _blackbox.visible:
		_blackbox.set_clip_and_frame(_clip, idx)


func _update_camera(drone_pos: Vector3, drone_rot: Vector3, drone_vel: Vector3, delta: float) -> void:
	if _replay_cam == null or not is_instance_valid(_replay_cam):
		return
	var basis := Basis.from_euler(drone_rot)
	match _cam_mode:
		CamMode.FPV:
			_replay_cam.global_position = drone_pos + basis * Vector3(0.0, 0.06, -0.14)
			var cam_tilt := deg_to_rad(clampf(float(QuadSettings.angle), -15.0, 65.0))
			_replay_cam.global_basis = basis * Basis(Vector3.RIGHT, cam_tilt)
		CamMode.CHASE:
			var back := (-drone_vel.normalized()) if drone_vel.length() > 3.0 else basis.z
			back.y = 0.0
			if back.length_squared() < 0.01:
				back = Vector3.BACK
			back = back.normalized()
			var desired := drone_pos + back * 2.6 + Vector3.UP * 1.15
			_replay_cam.global_position = _replay_cam.global_position.lerp(desired, clampf(delta * 8.0, 0.05, 1.0))
			_replay_cam.look_at(drone_pos + Vector3.UP * 0.1, Vector3.UP)
		CamMode.ORBIT:
			var off := Vector3(
				cos(_orbit_pitch) * sin(_orbit_yaw),
				sin(_orbit_pitch),
				cos(_orbit_pitch) * cos(_orbit_yaw)
			) * _orbit_dist
			_replay_cam.global_position = drone_pos + off
			_replay_cam.look_at(drone_pos, Vector3.UP)
		CamMode.OPERATOR:
			_replay_cam.global_position = _operator_pos
			_replay_cam.look_at(drone_pos, Vector3.UP)
		CamMode.RECON:
			_recon_angle += delta * 0.14
			var r_off := Vector3(cos(_recon_angle) * 48.0, 38.0, sin(_recon_angle) * 48.0)
			_replay_cam.global_position = drone_pos + r_off
			_replay_cam.look_at(drone_pos, Vector3.UP)
		CamMode.FREE:
			_replay_cam.global_position = _free_cam_pos
			_replay_cam.look_at(drone_pos, Vector3.UP)


func _on_snapshot_pressed() -> void:
	if DisplayServer.get_name() == "headless":
		if _status_lbl != null:
			_status_lbl.text = _tx("Знімок доступний у графічному режимі", "Snapshot requires visual viewport")
		return
	var dir_abs := ProjectSettings.globalize_path("user://dvr_shots")
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var was_hidden := _ui_hidden
	_set_ui_hidden(true)
	await RenderingServer.frame_post_draw
	if not is_instance_valid(self):
		return
	var img := get_viewport().get_texture().get_image()
	var fname := "user://dvr_shots/sky_dvr_%d.png" % Time.get_ticks_msec()
	var err := img.save_png(ProjectSettings.globalize_path(fname))
	_set_ui_hidden(was_hidden)
	if _status_lbl != null:
		_status_lbl.text = (_tx("Збережено: ", "Saved: ") + fname.get_file()) if err == OK else _tx("Помилка збереження", "Save failed")


func _on_save_clip_pressed() -> void:
	if not RecorderScript.can_save_library():
		FullVersion.show_offer()
		return
	var saved_path := RecorderScript.save_clip_file(_clip)
	if _status_lbl != null:
		_status_lbl.text = (_tx("Збережено кліп: ", "Saved clip: ") + saved_path.get_file()) if not saved_path.is_empty() else _tx("Помилка збереження", "Save failed")


func close_studio() -> void:
	if _replay_root != null and is_instance_valid(_replay_root):
		_replay_root.queue_free()
		_replay_root = null
	if _live_drone != null and is_instance_valid(_live_drone):
		_live_drone.visible = _prev_drone_vis
	if _prev_cam != null and is_instance_valid(_prev_cam) and DisplayServer.get_name() != "headless":
		_prev_cam.current = true
	if _level_root != null and is_instance_valid(_level_root):
		var tree := _level_root.get_tree()
		if tree != null:
			tree.paused = _prev_paused
	closed.emit()
	queue_free()
