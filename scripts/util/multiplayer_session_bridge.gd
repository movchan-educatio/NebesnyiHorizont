class_name MultiplayerSessionBridge
extends Node

## Multiplayer runtime bridge attached to active flight levels when in an online/LAN/WSS room.
## Features:
##   - 20 Hz drone telemetry with smooth dead-reckoning interpolation
##   - Live Drone Workshop `DW1-...` design sync applied onto remote peer 3D models
##   - 4 multiplayer gameplay modes:
##       `freestyle`     (Free-Roam + VTX Spectator + trick feed)
##       `race`          (FPV Racing League — gate checkpoint sync & live leaderboard)
##       `coop_strike`   (Co-op Tactical Strike — shared squad kill credit & feed)
##       `pvp_intercept` (Aerial Intercept PvP — proximity/air-to-air intercept scoring)
##   - Live VTX Spectator Mode (`F8` or HUD button) attaching an FPV camera to any peer's drone

signal spectator_changed(active: bool, peer_id: String, peer_name: String)
signal scoreboard_updated(mode_id: String, entries: Array)
signal feed_event_posted(text: String)

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const DronePropellerSystemScript := preload("res://scripts/util/DronePropellerSystem.gd")
const DroneCustomizationScript := preload("res://workshop/scripts/drone_customization.gd")
const WorkshopDesignCodeScript := preload("res://workshop/scripts/workshop_design_code.gd")

const SEND_INTERVAL := 0.05  # 20 Hz
const DESIGN_SYNC_EVERY_N_PACKETS := 40  # Re-send DW1 code every 2.0s for late joiners
const PVP_INTERCEPT_RADIUS_M := 2.85
const PVP_HIT_COOLDOWN_SEC := 4.0

var _level: Node3D = null
var _drone: Node3D = null
var _avatars_root: Node3D = null
var _avatars: Dictionary = {}  # peer_id -> Dictionary
var _send_accum: float = 0.0
var _packet_seq: int = 0

var _hud_layer: CanvasLayer = null
var _hud_label: Label = null
var _scoreboard_label: Label = null
var _feed_label: Label = null
var _spectator_btn: Button = null
var _vtx_banner: PanelContainer = null
var _vtx_label: Label = null

var _spectator_peer_id: String = ""
var _spectator_cam: Camera3D = null
var _saved_local_cam: Camera3D = null

var _mode_id: String = "freestyle"
var _scores: Dictionary = {}  # peer_id ("local" or remote pid) -> Dictionary
var _feed_lines: Array[String] = []
var _pvp_hit_cooldowns: Dictionary = {}  # peer_id -> float timestamp
var _coop_squad_score: int = 0
var _coop_squad_kills: int = 0


static func attach_if_active(level: Node3D) -> Node:
	if level == null or not is_instance_valid(level):
		return null
	var mp: Node = level.get_node_or_null("/root/MultiplayerManager")
	if mp == null or not mp.has_method("is_in_room") or not bool(mp.call("is_in_room")):
		return null
	var existing: Node = level.get_node_or_null("MultiplayerSessionBridge")
	if existing != null:
		return existing
	var bridge := new()
	bridge.name = "MultiplayerSessionBridge"
	bridge._level = level
	level.add_child(bridge)
	return bridge


func _ready() -> void:
	if _level == null:
		_level = get_parent() as Node3D
	_avatars_root = Node3D.new()
	_avatars_root.name = "RemoteDrones"
	if _level != null:
		_level.add_child(_avatars_root)
		_drone = _level.get_node_or_null("Drone") as Node3D
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null:
		if mp.has_method("room_mode"):
			_mode_id = str(mp.call("room_mode"))
		if not mp.is_connected("peer_state_received", Callable(self, "_on_peer_state")):
			mp.connect("peer_state_received", Callable(self, "_on_peer_state"))
		if not mp.is_connected("peer_event_received", Callable(self, "_on_peer_event")):
			mp.connect("peer_event_received", Callable(self, "_on_peer_event"))
		if not mp.is_connected("peer_left", Callable(self, "_on_peer_left")):
			mp.connect("peer_left", Callable(self, "_on_peer_left"))
		if not mp.is_connected("room_updated", Callable(self, "_on_room_updated")):
			mp.connect("room_updated", Callable(self, "_on_room_updated"))
		var local_name := str(mp.get("callsign"))
		_ensure_score_entry("local", local_name if not local_name.is_empty() else "YOU")
	else:
		_ensure_score_entry("local", "YOU")
	_build_hud()
	_refresh_badge()
	_refresh_scoreboard()


func _exit_tree() -> void:
	exit_spectator()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null:
		if mp.is_connected("peer_state_received", Callable(self, "_on_peer_state")):
			mp.disconnect("peer_state_received", Callable(self, "_on_peer_state"))
		if mp.is_connected("peer_event_received", Callable(self, "_on_peer_event")):
			mp.disconnect("peer_event_received", Callable(self, "_on_peer_event"))
		if mp.is_connected("peer_left", Callable(self, "_on_peer_left")):
			mp.disconnect("peer_left", Callable(self, "_on_peer_left"))
		if mp.is_connected("room_updated", Callable(self, "_on_room_updated")):
			mp.disconnect("room_updated", Callable(self, "_on_room_updated"))
	if _avatars_root != null and is_instance_valid(_avatars_root):
		_avatars_root.queue_free()
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.queue_free()


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 18
	add_child(_hud_layer)

	# Top-center room status pill + VTX Spectator toggle button
	var top_row := HBoxContainer.new()
	top_row.anchor_left = 0.5
	top_row.anchor_right = 0.5
	top_row.anchor_top = 0.0
	top_row.anchor_bottom = 0.0
	top_row.offset_left = -220.0
	top_row.offset_right = 220.0
	top_row.offset_top = 8.0
	top_row.offset_bottom = 36.0
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 6)
	_hud_layer.add_child(top_row)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.06, 0.82)
	sb.border_color = VoltThemeScript.YELLOW
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(999)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	panel.add_theme_stylebox_override("panel", sb)
	_hud_label = Label.new()
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_hud_label.add_theme_font_size_override("font_size", 12)
	_hud_label.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	panel.add_child(_hud_label)
	top_row.add_child(panel)

	_spectator_btn = Button.new()
	_spectator_btn.text = "VTX [F8]"
	_spectator_btn.focus_mode = Control.FOCUS_NONE
	_spectator_btn.custom_minimum_size = Vector2(84, 26)
	_spectator_btn.add_theme_font_override("font", VoltThemeScript.font_mono())
	_spectator_btn.add_theme_font_size_override("font_size", 11)
	VoltThemeScript.apply_button_variant(_spectator_btn, "ghost", 999, 10, 3)
	_spectator_btn.pressed.connect(cycle_spectator)
	top_row.add_child(_spectator_btn)

	# Compact right-side live scoreboard & event feed
	var side_box := VBoxContainer.new()
	side_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_box.anchor_left = 1.0
	side_box.anchor_right = 1.0
	side_box.anchor_top = 0.0
	side_box.anchor_bottom = 0.0
	side_box.offset_left = -268.0
	side_box.offset_right = -12.0
	side_box.offset_top = 52.0
	side_box.offset_bottom = 260.0
	side_box.add_theme_constant_override("separation", 4)
	_hud_layer.add_child(side_box)

	_scoreboard_label = Label.new()
	_scoreboard_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scoreboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scoreboard_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_scoreboard_label.add_theme_font_size_override("font_size", 11)
	_scoreboard_label.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.92))
	_scoreboard_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.9))
	_scoreboard_label.add_theme_constant_override("outline_size", 4)
	side_box.add_child(_scoreboard_label)

	_feed_label = Label.new()
	_feed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_feed_label.add_theme_font_size_override("font_size", 11)
	_feed_label.add_theme_color_override("font_color", Color(0.42, 0.95, 0.72, 0.92))
	_feed_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.9))
	_feed_label.add_theme_constant_override("outline_size", 4)
	side_box.add_child(_feed_label)

	# Bottom-center VTX Spectator OSD bar (visible only while spectating a peer)
	_vtx_banner = PanelContainer.new()
	_vtx_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vtx_banner.anchor_left = 0.5
	_vtx_banner.anchor_right = 0.5
	_vtx_banner.anchor_top = 1.0
	_vtx_banner.anchor_bottom = 1.0
	_vtx_banner.offset_left = -260.0
	_vtx_banner.offset_right = 260.0
	_vtx_banner.offset_top = -54.0
	_vtx_banner.offset_bottom = -14.0
	var vsb := StyleBoxFlat.new()
	vsb.bg_color = Color(0.03, 0.04, 0.05, 0.86)
	vsb.border_color = Color(0.18, 0.92, 1.0, 0.92)
	vsb.set_border_width_all(2)
	vsb.set_corner_radius_all(8)
	vsb.content_margin_left = 14
	vsb.content_margin_right = 14
	vsb.content_margin_top = 6
	vsb.content_margin_bottom = 6
	_vtx_banner.add_theme_stylebox_override("panel", vsb)
	_vtx_banner.visible = false
	_vtx_label = Label.new()
	_vtx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vtx_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_vtx_label.add_theme_font_size_override("font_size", 13)
	_vtx_label.add_theme_color_override("font_color", Color(0.32, 0.95, 1.0))
	_vtx_banner.add_child(_vtx_label)
	_hud_layer.add_child(_vtx_banner)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_F8:
			cycle_spectator()
			get_viewport().set_input_as_handled()


func _refresh_badge() -> void:
	if _hud_label == null or not is_instance_valid(_hud_label):
		return
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null or not bool(mp.call("is_in_room")):
		_hud_label.text = "OFFLINE"
		return
	var code: String = str(mp.call("room_code"))
	var cnt: int = int(mp.call("player_count"))
	var mode_short := _mode_id.to_upper()
	match _mode_id:
		"race":
			mode_short = "RACE" if _is_en() else "ЛІГА"
		"coop_strike":
			mode_short = "CO-OP" if _is_en() else "КООП"
		"pvp_intercept":
			mode_short = "PvP"
		_:
			mode_short = "FREE"
	_hud_label.text = "%s • %s • %dP" % [mode_short, code, cnt]


func _on_room_updated(room: Dictionary) -> void:
	if room.is_empty():
		for pid in _avatars.keys():
			_on_peer_left(str(pid))
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null and mp.has_method("room_mode"):
		_mode_id = str(mp.call("room_mode"))
	var players: Variant = room.get("players", [])
	if players is Array:
		for raw in (players as Array):
			if raw is Dictionary:
				var pd := raw as Dictionary
				var pid := str(pd.get("id", ""))
				var dc := str(pd.get("design_code", ""))
				if not pid.is_empty() and _avatars.has(pid) and not dc.is_empty():
					_apply_peer_design_if_needed(pid, dc)
	_refresh_badge()
	_refresh_scoreboard()


func _ensure_score_entry(pid: String, pname: String) -> Dictionary:
	if not _scores.has(pid):
		_scores[pid] = {
			"id": pid,
			"name": pname,
			"gates": 0,
			"lap": 1,
			"time": 0.0,
			"score": 0,
			"kills": 0,
			"intercepts": 0,
		}
	else:
		var d := _scores[pid] as Dictionary
		if not pname.is_empty():
			d["name"] = pname
	return _scores[pid] as Dictionary


func _push_feed(msg: String) -> void:
	_feed_lines.append(msg)
	while _feed_lines.size() > 4:
		_feed_lines.pop_front()
	if _feed_label != null and is_instance_valid(_feed_label):
		_feed_label.text = "\n".join(_feed_lines)
	feed_event_posted.emit(msg)


func _refresh_scoreboard() -> void:
	var entries: Array = []
	for k in _scores.keys():
		entries.append(_scores[k])
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if _mode_id == "race":
			var ga := int(a.get("gates", 0))
			var gb := int(b.get("gates", 0))
			if ga != gb:
				return ga > gb
			return float(a.get("time", 9999.0)) < float(b.get("time", 9999.0))
		if _mode_id == "pvp_intercept":
			return int(a.get("intercepts", 0)) > int(b.get("intercepts", 0))
		return int(a.get("score", 0)) > int(b.get("score", 0))
	)
	scoreboard_updated.emit(_mode_id, entries)
	if _scoreboard_label == null or not is_instance_valid(_scoreboard_label):
		return
	var lines: PackedStringArray = []
	match _mode_id:
		"race":
			lines.append("FPV RACE STANDINGS" if _is_en() else "ЛІГА ПЕРЕГОНІВ")
			for i in range(mini(entries.size(), 6)):
				var e := entries[i] as Dictionary
				lines.append("#%d %s · G%d (%.1fs)" % [i + 1, str(e.get("name", "PILOT")), int(e.get("gates", 0)), float(e.get("time", 0.0))])
		"coop_strike":
			lines.append(("SQUAD CO-OP · %d KILLS · %d PTS" if _is_en() else "КООП ЗАГІН · %d ЦІЛЕЙ · %d ОЧ.") % [_coop_squad_kills, _coop_squad_score])
			for i in range(mini(entries.size(), 5)):
				var e := entries[i] as Dictionary
				lines.append("• %s · %d kills (%d)" % [str(e.get("name", "PILOT")), int(e.get("kills", 0)), int(e.get("score", 0))])
		"pvp_intercept":
			lines.append("AERIAL INTERCEPT PvP" if _is_en() else "ПЕРЕХОПЛЕННЯ PvP")
			for i in range(mini(entries.size(), 6)):
				var e := entries[i] as Dictionary
				lines.append("#%d %s · %d HIT" % [i + 1, str(e.get("name", "PILOT")), int(e.get("intercepts", 0))])
		_:
			if entries.size() > 1:
				lines.append("FREESTYLE SESSION" if _is_en() else "ФРІСТАЙЛ-СЕСІЯ")
				for i in range(mini(entries.size(), 5)):
					var e := entries[i] as Dictionary
					lines.append("• %s · %d pts" % [str(e.get("name", "PILOT")), int(e.get("score", 0))])
	_scoreboard_label.text = "\n".join(lines)


## Public match-event broadcasters called by BigLevel / Vehicle kills.
func report_race_gate(gate_index: int, lap: int, elapsed_sec: float) -> void:
	var local := _ensure_score_entry("local", _local_callsign())
	local["gates"] = maxi(int(local.get("gates", 0)), gate_index)
	local["lap"] = lap
	local["time"] = elapsed_sec
	_refresh_scoreboard()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null and bool(mp.call("is_in_room")):
		mp.call("send_match_event", {"t": "race_gate", "gate": gate_index, "lap": lap, "time": snappedf(elapsed_sec, 0.01)})


func report_coop_kill(target_label: String, points: int) -> void:
	var local := _ensure_score_entry("local", _local_callsign())
	local["kills"] = int(local.get("kills", 0)) + 1
	local["score"] = int(local.get("score", 0)) + points
	_coop_squad_kills += 1
	_coop_squad_score += points
	_push_feed("%s ✕ %s (+%d)" % [_local_callsign(), target_label, points])
	_refresh_scoreboard()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null and bool(mp.call("is_in_room")):
		mp.call("send_match_event", {"t": "coop_kill", "target": target_label.left(28), "pts": points})


func _local_callsign() -> String:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null:
		var cs := str(mp.get("callsign"))
		if not cs.is_empty():
			return cs
	return "PILOT"


# --- VTX Spectator Mode ----------------------------------------------------

func is_spectating() -> bool:
	return not _spectator_peer_id.is_empty() and _spectator_cam != null and is_instance_valid(_spectator_cam)


func get_spectated_peer_id() -> String:
	return _spectator_peer_id


func cycle_spectator() -> bool:
	var ids: Array[String] = []
	for k in _avatars.keys():
		ids.append(str(k))
	ids.sort()
	if ids.is_empty():
		exit_spectator()
		return false
	if _spectator_peer_id.is_empty():
		return set_spectator_peer(ids[0])
	var idx := ids.find(_spectator_peer_id)
	if idx < 0 or idx + 1 >= ids.size():
		exit_spectator()
		return false
	return set_spectator_peer(ids[idx + 1])


func set_spectator_peer(pid: String) -> bool:
	if not _avatars.has(pid):
		return false
	var entry: Dictionary = _avatars[pid] as Dictionary
	var root: Node3D = entry.get("root", null) as Node3D
	if root == null or not is_instance_valid(root):
		return false
	if _saved_local_cam == null or not is_instance_valid(_saved_local_cam):
		var vp := get_viewport()
		if vp != null:
			var cur_cam := vp.get_camera_3d()
			if cur_cam != null and cur_cam != _spectator_cam:
				_saved_local_cam = cur_cam
	if _spectator_cam != null and is_instance_valid(_spectator_cam):
		_spectator_cam.queue_free()
		_spectator_cam = null

	var preset_idx := int(entry.get("preset", 0))
	var p_data := DroneCatalog.preset(preset_idx)
	var cam_pos: Vector3 = p_data.get("fpv_cam_pos", Vector3(0.0, 0.08, -0.18))
	var cam_pitch: float = float(p_data.get("fpv_cam_pitch", 18.0))
	_spectator_cam = Camera3D.new()
	_spectator_cam.name = "VtxSpectatorCamera"
	_spectator_cam.fov = 104.0
	_spectator_cam.near = 0.08
	_spectator_cam.far = 2600.0
	_spectator_cam.position = cam_pos + Vector3(0.0, 0.08, -0.12)
	_spectator_cam.rotation_degrees = Vector3(cam_pitch, 0.0, 0.0)
	root.add_child(_spectator_cam)
	_spectator_cam.current = true
	_spectator_peer_id = pid
	if _vtx_banner != null and is_instance_valid(_vtx_banner):
		_vtx_banner.visible = true
	var pname := str(entry.get("name", "PILOT"))
	_update_vtx_osd(entry)
	spectator_changed.emit(true, pid, pname)
	return true


func exit_spectator() -> void:
	var was := not _spectator_peer_id.is_empty()
	_spectator_peer_id = ""
	if _spectator_cam != null and is_instance_valid(_spectator_cam):
		_spectator_cam.current = false
		_spectator_cam.queue_free()
	_spectator_cam = null
	if _saved_local_cam != null and is_instance_valid(_saved_local_cam):
		_saved_local_cam.current = true
	_saved_local_cam = null
	if _vtx_banner != null and is_instance_valid(_vtx_banner):
		_vtx_banner.visible = false
	if was:
		spectator_changed.emit(false, "", "")


func _update_vtx_osd(entry: Dictionary) -> void:
	if _vtx_label == null or not is_instance_valid(_vtx_label):
		return
	var root: Node3D = entry.get("root", null) as Node3D
	var vel: Vector3 = entry.get("vel", Vector3.ZERO) as Vector3
	var spd_kmh := int(roundf(vel.length() * 3.6))
	var alt_m := int(roundf(root.global_position.y)) if (root != null and is_instance_valid(root)) else 0
	var pname := str(entry.get("name", "PILOT"))
	var ch := "R%d" % ((absi(pname.hash()) % 8) + 1)
	_vtx_label.text = ("VTX %s · SPECTATING: %s · %d KM/H · ALT %dM · [F8] NEXT/EXIT" if _is_en()
			else "VTX %s · СПОСТЕРЕЖЕННЯ: %s · %d КМ/Г · ВИС %dМ · [F8] ДАЛІ/ВИХІД") % [ch, pname, spd_kmh, alt_m]


# --- Telemetry, Interpolation, Workshop DW1 Sync & PvP Intercept -----------

func _process(delta: float) -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	var in_room: bool = mp != null and bool(mp.call("is_in_room"))
	if _drone == null or not is_instance_valid(_drone):
		if _level != null and is_instance_valid(_level):
			_drone = _level.get_node_or_null("Drone") as Node3D

	if in_room:
		_send_accum += delta
		if _send_accum >= SEND_INTERVAL and _drone != null and is_instance_valid(_drone):
			_send_accum = fmod(_send_accum, SEND_INTERVAL)
			_packet_seq += 1
			var pos: Vector3 = _drone.global_position
			var rot: Vector3 = _drone.global_rotation
			var vel: Vector3 = Vector3.ZERO
			if _drone is RigidBody3D:
				vel = (_drone as RigidBody3D).linear_velocity
			var armed: bool = false
			var fc: Variant = _drone.get("flight_controller")
			if fc != null and fc.get("state_armed") == true:
				armed = true
			elif _drone.get("is_armed") == true:
				armed = true
			var pkt: Dictionary = {
				"seq": Time.get_ticks_msec(),
				"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
				"r": [snappedf(rot.x, 0.005), snappedf(rot.y, 0.005), snappedf(rot.z, 0.005)],
				"v": [snappedf(vel.x, 0.05), snappedf(vel.y, 0.05), snappedf(vel.z, 0.05)],
				"pr": Global.drone_preset,
				"a": 1 if armed else 0,
			}
			if _packet_seq == 1 or (_packet_seq % DESIGN_SYNC_EVERY_N_PACKETS) == 0:
				if mp.has_method("get_local_design_code"):
					var dc := str(mp.call("get_local_design_code", Global.drone_preset))
					if not dc.is_empty():
						pkt["dc"] = dc
			mp.call("send_drone_state", pkt)

	var now: float = Time.get_ticks_msec() * 0.001
	var local_pos: Vector3 = _drone.global_position if (_drone != null and is_instance_valid(_drone)) else Vector3.ZERO
	var stale_ids: Array[String] = []
	for pid_raw in _avatars.keys():
		var pid: String = str(pid_raw)
		var entry: Dictionary = _avatars[pid] as Dictionary
		var root: Node3D = entry.get("root", null) as Node3D
		if root == null or not is_instance_valid(root):
			stale_ids.append(pid)
			continue
		var last_seen: float = float(entry.get("last_seen", now))
		if now - last_seen > 15.0:
			stale_ids.append(pid)
			continue
		var target_pos: Vector3 = entry.get("target_pos", root.global_position) as Vector3
		var vel_v: Vector3 = entry.get("vel", Vector3.ZERO) as Vector3
		var target_rot: Vector3 = entry.get("target_rot", root.global_rotation) as Vector3
		var dt_since: float = clampf(now - last_seen, 0.0, 0.12)
		var predicted_pos: Vector3 = target_pos + vel_v * dt_since
		var alpha: float = clampf(delta * 14.0, 0.0, 1.0)
		if root.global_position.distance_squared_to(predicted_pos) > 25.0 * 25.0:
			root.global_position = predicted_pos
		else:
			root.global_position = root.global_position.lerp(predicted_pos, alpha)
		var cur_q: Quaternion = Quaternion.from_euler(root.global_rotation)
		var tgt_q: Quaternion = Quaternion.from_euler(target_rot)
		root.global_rotation = cur_q.slerp(tgt_q, alpha).get_euler()

		var model: Node3D = entry.get("model", null) as Node3D
		if model != null and is_instance_valid(model):
			var spin_rpm: float = 16000.0 if entry.get("armed") == true else 0.0
			if spin_rpm > 0.0:
				DronePropellerSystemScript.animate_propellers(model, delta, [spin_rpm, spin_rpm, spin_rpm, spin_rpm])

		var dist_f: float = root.global_position.distance_to(local_pos)
		var lbl: Label3D = entry.get("label", null) as Label3D
		if lbl != null and is_instance_valid(lbl):
			var dist_m: int = int(roundf(dist_f))
			var pname: String = str(entry.get("name", "PILOT"))
			var custom_tag := " ★" if not str(entry.get("design_code", "")).is_empty() else ""
			lbl.text = "%s%s\n%dm" % [pname, custom_tag, dist_m]

		if pid == _spectator_peer_id:
			_update_vtx_osd(entry)

		# Aerial Intercept PvP proximity intercept detection
		if _mode_id == "pvp_intercept" and _drone != null and is_instance_valid(_drone) and not is_spectating():
			if dist_f <= PVP_INTERCEPT_RADIUS_M:
				var last_hit := float(_pvp_hit_cooldowns.get(pid, -99.0))
				if now - last_hit >= PVP_HIT_COOLDOWN_SEC:
					_pvp_hit_cooldowns[pid] = now
					_register_pvp_intercept("local", _local_callsign(), pid, str(entry.get("name", "PILOT")))
					if mp != null and in_room:
						mp.call("send_match_event", {"t": "pvp_hit", "victim": pid, "victim_name": str(entry.get("name", "PILOT"))})

	for sid in stale_ids:
		_remove_avatar(sid)


func _register_pvp_intercept(attacker_id: String, attacker_name: String, victim_id: String, victim_name: String) -> void:
	var att := _ensure_score_entry(attacker_id, attacker_name)
	att["intercepts"] = int(att.get("intercepts", 0)) + 1
	att["score"] = int(att.get("score", 0)) + 250
	_push_feed("⚡ %s ➔ %s (+250)" % [attacker_name, victim_name])
	_refresh_scoreboard()
	if victim_id == "local" and _drone != null and is_instance_valid(_drone) and _drone is RigidBody3D:
		(_drone as RigidBody3D).apply_central_impulse(Vector3(0.0, 2.5, 0.0))


func _apply_peer_design_if_needed(pid: String, design_code: String) -> bool:
	if not _avatars.has(pid):
		return false
	var clean_dc := design_code.strip_edges()
	var entry: Dictionary = _avatars[pid] as Dictionary
	if clean_dc.is_empty() or clean_dc == str(entry.get("design_code", "")):
		return false
	var model: Node3D = entry.get("model", null) as Node3D
	if model == null or not is_instance_valid(model):
		return false
	var preset_idx := int(entry.get("preset", 0))
	var decoded := WorkshopDesignCodeScript.decode(clean_dc, preset_idx, false)
	if decoded.get("ok") == true:
		var cfg = decoded.get("config", null)
		if cfg != null:
			DroneCustomizationScript.apply_to_model(model, preset_idx, cfg, QualityManager.level(), true)
			entry["design_code"] = clean_dc
			entry["design_applied"] = true
			return true
	return false


func _attach_peer_model(root: Node3D, preset_idx: int) -> Node3D:
	# The pilot's own saved parts must never replace the remote drone's stock meshes.
	var previous := DroneCustomizationScript.suppress_auto_apply
	DroneCustomizationScript.suppress_auto_apply = true
	var model := DroneCatalog.attach_model(root, preset_idx, false)
	DroneCustomizationScript.suppress_auto_apply = previous
	return model


func _on_peer_state(pid: String, pname: String, state: Dictionary) -> void:
	if _avatars_root == null or not is_instance_valid(_avatars_root):
		return
	var seq := int(state.get("seq", -1))
	if seq >= 0 and _avatars.has(pid) and seq <= int(_avatars[pid].get("seq", -1)):
		return
	var p_arr: Variant = state.get("p", [])
	var r_arr: Variant = state.get("r", [0.0, 0.0, 0.0])
	var v_arr: Variant = state.get("v", [0.0, 0.0, 0.0])
	if not (p_arr is Array) or (p_arr as Array).size() < 3:
		return
	var pa: Array = p_arr as Array
	var ra: Array = r_arr as Array if (r_arr is Array and (r_arr as Array).size() >= 3) else [0.0, 0.0, 0.0]
	var va: Array = v_arr as Array if (v_arr is Array and (v_arr as Array).size() >= 3) else [0.0, 0.0, 0.0]
	var pos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
	var rot := Vector3(float(ra[0]), float(ra[1]), float(ra[2]))
	var vel := Vector3(float(va[0]), float(va[1]), float(va[2]))
	if not pos.is_finite() or not rot.is_finite() or not vel.is_finite():
		return
	var preset_idx: int = clampi(int(state.get("pr", 0)), 0, maxi(0, DroneCatalog.PRESETS.size() - 1))
	var armed: bool = int(state.get("a", 0)) == 1
	var dc: String = str(state.get("dc", "")).strip_edges()
	if dc.is_empty() and not _avatars.has(pid):
		var mp: Node = get_node_or_null("/root/MultiplayerManager")
		if mp != null and mp.has_method("get_peer_design_code"):
			dc = str(mp.call("get_peer_design_code", pid))

	_ensure_score_entry(pid, pname)

	if not _avatars.has(pid):
		var root := Node3D.new()
		root.name = "RemotePeer_" + pid
		_avatars_root.add_child(root)
		root.global_position = pos
		root.global_rotation = rot
		var model := _attach_peer_model(root, preset_idx)
		var lbl := Label3D.new()
		lbl.text = pname
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.fixed_size = true
		lbl.pixel_size = 0.0022
		lbl.font_size = 24
		lbl.modulate = VoltThemeScript.YELLOW
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.02, 0.02, 0.03, 0.92)
		lbl.position = Vector3(0.0, 0.55, 0.0)
		root.add_child(lbl)
		_avatars[pid] = {
			"seq": seq,
			"root": root,
			"model": model,
			"label": lbl,
			"preset": preset_idx,
			"name": pname,
			"design_code": "",
			"design_applied": false,
			"target_pos": pos,
			"target_rot": rot,
			"vel": vel,
			"armed": armed,
			"last_seen": Time.get_ticks_msec() * 0.001,
		}
		if not dc.is_empty():
			_apply_peer_design_if_needed(pid, dc)
	else:
		var entry: Dictionary = _avatars[pid] as Dictionary
		entry["seq"] = seq
		entry["name"] = pname
		entry["target_pos"] = pos
		entry["target_rot"] = rot
		entry["vel"] = vel
		entry["armed"] = armed
		entry["last_seen"] = Time.get_ticks_msec() * 0.001
		if int(entry.get("preset", -1)) != preset_idx:
			entry["preset"] = preset_idx
			entry["design_code"] = ""
			entry["design_applied"] = false
			var old_model: Node3D = entry.get("model", null) as Node3D
			if old_model != null and is_instance_valid(old_model):
				if old_model.get_parent() != null:
					old_model.get_parent().remove_child(old_model)
				old_model.queue_free()
			var root2: Node3D = entry.get("root", null) as Node3D
			if root2 != null and is_instance_valid(root2):
				entry["model"] = _attach_peer_model(root2, preset_idx)
		if not dc.is_empty():
			_apply_peer_design_if_needed(pid, dc)


func _on_peer_event(pid: String, pname: String, ev: Dictionary) -> void:
	var et := str(ev.get("t", ""))
	var entry := _ensure_score_entry(pid, pname)
	match et:
		"race_gate":
			entry["gates"] = maxi(int(entry.get("gates", 0)), int(ev.get("gate", 0)))
			entry["lap"] = int(ev.get("lap", 1))
			entry["time"] = float(ev.get("time", 0.0))
			_refresh_scoreboard()
		"coop_kill":
			var pts := maxi(0, int(ev.get("pts", 100)))
			entry["kills"] = int(entry.get("kills", 0)) + 1
			entry["score"] = int(entry.get("score", 0)) + pts
			_coop_squad_kills += 1
			_coop_squad_score += pts
			_push_feed("%s ✕ %s (+%d)" % [pname, str(ev.get("target", "TARGET")), pts])
			_refresh_scoreboard()
		"pvp_hit":
			var vname := str(ev.get("victim_name", "PILOT"))
			var mp: Node = get_node_or_null("/root/MultiplayerManager")
			var my_pid := str(mp.get("peer_id")) if mp != null else ""
			var victim_id := "local" if str(ev.get("victim", "")) == my_pid else str(ev.get("victim", ""))
			_register_pvp_intercept(pid, pname, victim_id, vname)
		"trick":
			var tpts := maxi(0, int(ev.get("pts", 50)))
			entry["score"] = int(entry.get("score", 0)) + tpts
			_push_feed("★ %s: %s (+%d)" % [pname, str(ev.get("name", "TRICK")), tpts])
			_refresh_scoreboard()


func _on_peer_left(pid: String) -> void:
	if pid == _spectator_peer_id:
		exit_spectator()
	_remove_avatar(pid)
	_scores.erase(pid)
	_refresh_scoreboard()


func _remove_avatar(pid: String) -> void:
	if not _avatars.has(pid):
		return
	var entry: Dictionary = _avatars[pid] as Dictionary
	var root: Node3D = entry.get("root", null) as Node3D
	if root != null and is_instance_valid(root):
		root.queue_free()
	_avatars.erase(pid)
