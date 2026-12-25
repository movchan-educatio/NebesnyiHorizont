class_name MultiplayerSessionBridge
extends Node

## Lightweight runtime bridge attached to active flight levels when in an online room.
## Syncs local drone telemetry at 20 Hz and renders interpolated 3D remote drones.

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const DronePropellerSystemScript := preload("res://scripts/util/DronePropellerSystem.gd")

const SEND_INTERVAL := 0.05  # 20 Hz

var _level: Node3D = null
var _drone: Node3D = null
var _avatars_root: Node3D = null
var _avatars: Dictionary = {}  # peer_id -> Dictionary
var _send_accum: float = 0.0
var _hud_layer: CanvasLayer = null
var _hud_label: Label = null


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
	_build_hud_badge()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null:
		if not mp.is_connected("peer_state_received", Callable(self, "_on_peer_state")):
			mp.connect("peer_state_received", Callable(self, "_on_peer_state"))
		if not mp.is_connected("peer_left", Callable(self, "_on_peer_left")):
			mp.connect("peer_left", Callable(self, "_on_peer_left"))
		if not mp.is_connected("room_updated", Callable(self, "_on_room_updated")):
			mp.connect("room_updated", Callable(self, "_on_room_updated"))
	_refresh_badge()


func _exit_tree() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp != null:
		if mp.is_connected("peer_state_received", Callable(self, "_on_peer_state")):
			mp.disconnect("peer_state_received", Callable(self, "_on_peer_state"))
		if mp.is_connected("peer_left", Callable(self, "_on_peer_left")):
			mp.disconnect("peer_left", Callable(self, "_on_peer_left"))
		if mp.is_connected("room_updated", Callable(self, "_on_room_updated")):
			mp.disconnect("room_updated", Callable(self, "_on_room_updated"))
	if _avatars_root != null and is_instance_valid(_avatars_root):
		_avatars_root.queue_free()
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.queue_free()


func _build_hud_badge() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 18
	add_child(_hud_layer)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -125.0
	panel.offset_right = 125.0
	panel.offset_top = 8.0
	panel.offset_bottom = 34.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.06, 0.78)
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
	_hud_layer.add_child(panel)


func _refresh_badge() -> void:
	if _hud_label == null or not is_instance_valid(_hud_label):
		return
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null or not bool(mp.call("is_in_room")):
		_hud_label.text = "OFFLINE"
		return
	var code: String = str(mp.call("room_code"))
	var cnt: int = int(mp.call("player_count"))
	var is_en: bool = MenuUI.is_english() if MenuUI != null else false
	_hud_label.text = ("ONLINE %s • %d PILOTS" if is_en else "ONLINE %s • %d ПІЛОТ.") % [code, cnt]


func _on_room_updated(_room: Dictionary) -> void:
	_refresh_badge()


func _process(delta: float) -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null or not bool(mp.call("is_in_room")):
		return
	if _drone == null or not is_instance_valid(_drone):
		if _level != null and is_instance_valid(_level):
			_drone = _level.get_node_or_null("Drone") as Node3D

	_send_accum += delta
	if _send_accum >= SEND_INTERVAL and _drone != null and is_instance_valid(_drone):
		_send_accum = 0.0
		var pos: Vector3 = _drone.global_position
		var rot: Vector3 = _drone.global_rotation
		var vel: Vector3 = Vector3.ZERO
		if _drone is RigidBody3D:
			vel = (_drone as RigidBody3D).linear_velocity
		var armed: bool = false
		var fc: Variant = _drone.get("flight_controller")
		if fc != null and fc.get("state_armed") != null:
			armed = bool(fc.get("state_armed"))
		elif _drone.get("is_armed") != null:
			armed = bool(_drone.get("is_armed"))
		mp.call("send_drone_state", {
			"p": [snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01)],
			"r": [snappedf(rot.x, 0.005), snappedf(rot.y, 0.005), snappedf(rot.z, 0.005)],
			"v": [snappedf(vel.x, 0.05), snappedf(vel.y, 0.05), snappedf(vel.z, 0.05)],
			"pr": Global.drone_preset,
			"a": 1 if armed else 0,
		})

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
		root.global_position = root.global_position.lerp(predicted_pos, alpha)
		var cur_q: Quaternion = Quaternion.from_euler(root.global_rotation)
		var tgt_q: Quaternion = Quaternion.from_euler(target_rot)
		root.global_rotation = cur_q.slerp(tgt_q, alpha).get_euler()

		var model: Node3D = entry.get("model", null) as Node3D
		if model != null and is_instance_valid(model):
			var spin_rpm: float = 16000.0 if bool(entry.get("armed", false)) else 0.0
			if spin_rpm > 0.0:
				DronePropellerSystemScript.animate_propellers(model, delta, [spin_rpm, spin_rpm, spin_rpm, spin_rpm])

		var lbl: Label3D = entry.get("label", null) as Label3D
		if lbl != null and is_instance_valid(lbl):
			var dist_m: int = int(roundf(root.global_position.distance_to(local_pos)))
			var pname: String = str(entry.get("name", "PILOT"))
			lbl.text = "%s\n%dm" % [pname, dist_m]

	for sid in stale_ids:
		_remove_avatar(sid)


func _on_peer_state(pid: String, pname: String, state: Dictionary) -> void:
	if _avatars_root == null or not is_instance_valid(_avatars_root):
		return
	var p_arr: Variant = state.get("p", [0.0, 2.0, 0.0])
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
	var preset_idx: int = clampi(int(state.get("pr", 0)), 0, maxi(0, DroneCatalog.PRESETS.size() - 1))
	var armed: bool = int(state.get("a", 0)) == 1

	if not _avatars.has(pid):
		var root := Node3D.new()
		root.name = "RemotePeer_" + pid
		_avatars_root.add_child(root)
		root.global_position = pos
		root.global_rotation = rot
		var model: Node3D = DroneCatalog.attach_model(root, preset_idx, false)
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
			"root": root,
			"model": model,
			"label": lbl,
			"preset": preset_idx,
			"name": pname,
			"target_pos": pos,
			"target_rot": rot,
			"vel": vel,
			"armed": armed,
			"last_seen": Time.get_ticks_msec() * 0.001,
		}
	else:
		var entry: Dictionary = _avatars[pid] as Dictionary
		entry["name"] = pname
		entry["target_pos"] = pos
		entry["target_rot"] = rot
		entry["vel"] = vel
		entry["armed"] = armed
		entry["last_seen"] = Time.get_ticks_msec() * 0.001
		if int(entry.get("preset", -1)) != preset_idx:
			entry["preset"] = preset_idx
			var old_model: Node3D = entry.get("model", null) as Node3D
			if old_model != null and is_instance_valid(old_model):
				if old_model.get_parent() != null:
					old_model.get_parent().remove_child(old_model)
				old_model.queue_free()
			var root2: Node3D = entry.get("root", null) as Node3D
			if root2 != null and is_instance_valid(root2):
				entry["model"] = DroneCatalog.attach_model(root2, preset_idx, false)


func _on_peer_left(pid: String) -> void:
	_remove_avatar(pid)


func _remove_avatar(pid: String) -> void:
	if not _avatars.has(pid):
		return
	var entry: Dictionary = _avatars[pid] as Dictionary
	var root: Node3D = entry.get("root", null) as Node3D
	if root != null and is_instance_valid(root):
		root.queue_free()
	_avatars.erase(pid)
