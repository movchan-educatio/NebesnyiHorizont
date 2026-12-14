extends Node

## WebSocket multiplayer client for Sky Horizon (iOS + PC).
## Connects to a free cloud WebSocket relay (wss://...) or local LAN relay (ws://...).

signal connection_changed(connected: bool, status_text: String)
signal room_updated(room: Dictionary)
signal rooms_listed(rooms: Array)
signal match_started(map_id: String, mode_id: String)
signal peer_state_received(peer_id: String, peer_name: String, state: Dictionary)
signal peer_event_received(peer_id: String, peer_name: String, ev: Dictionary)
signal peer_left(peer_id: String)
signal error_received(message: String)

const DEFAULT_SERVER_URL := "wss://sky-horizon-mp-relay.onrender.com"

const MAP_SCENES := {
	"airport": "res://sceneries/AirportLevel.tscn",
	"lis": "res://sceneries/LisLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
	"oil_rig": "res://sceneries/OilRigLevel.tscn",
	"promzona": "res://sceneries/PromzonaPlavniLevel.tscn",
}

const MAP_LABELS := {
	"airport": ["АЕРОПОРТ", "AIRPORT"],
	"lis": ["ЛІС (ФРІСТАЙЛ)", "FOREST FREESTYLE"],
	"ruins": ["РУЇНИ", "RUINS"],
	"oil_rig": ["НАФТОВА ПЛАТФОРМА", "OIL RIG"],
	"promzona": ["ПРОМЗОНА", "INDUSTRIAL ZONE"],
}

var _socket: WebSocketPeer = null
var _was_open: bool = false
var _connecting: bool = false
var _connect_timer: float = 0.0

var peer_id: String = ""
var current_room: Dictionary = {}
var public_rooms: Array = []
var server_url: String = DEFAULT_SERVER_URL
var callsign: String = ""
var last_status: String = ""


func _ready() -> void:
	set_process(true)
	_load_saved_prefs()


func _load_saved_prefs() -> void:
	var saved_url: String = str(Global.menu_settings.get("mp_server_url", "")).strip_edges()
	server_url = saved_url if not saved_url.is_empty() else DEFAULT_SERVER_URL
	var saved_name: String = str(Global.menu_settings.get("mp_callsign", "")).strip_edges()
	if saved_name.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		saved_name = "PILOT-%04d" % rng.randi_range(1000, 9999)
	callsign = saved_name


func save_prefs(new_callsign: String, new_url: String) -> void:
	var clean_name: String = new_callsign.strip_edges().left(20)
	if not clean_name.is_empty():
		callsign = clean_name
		Global.menu_settings["mp_callsign"] = callsign
	var clean_url: String = _normalize_ws_url(new_url)
	if not clean_url.is_empty():
		server_url = clean_url
		Global.menu_settings["mp_server_url"] = server_url
	Global.save_menu_settings()
	if is_connected_to_server():
		_send_packet({"t": "hello", "name": callsign, "preset": Global.drone_preset})


static func _normalize_ws_url(raw: String) -> String:
	var u: String = raw.strip_edges()
	if u.is_empty():
		return ""
	if u.begins_with("https://"):
		return "wss://" + u.substr(8)
	if u.begins_with("http://"):
		return "ws://" + u.substr(7)
	if not u.begins_with("ws://") and not u.begins_with("wss://"):
		return "wss://" + u
	return u


func is_connected_to_server() -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_connecting_to_server() -> bool:
	return _connecting


func is_in_room() -> bool:
	return is_connected_to_server() and not str(current_room.get("code", "")).is_empty()


func is_room_host() -> bool:
	return is_in_room() and str(current_room.get("host_id", "")) == peer_id and not peer_id.is_empty()


func room_code() -> String:
	return str(current_room.get("code", ""))


func player_count() -> int:
	var pl: Variant = current_room.get("players", [])
	return (pl as Array).size() if pl is Array else 0


func connect_to_server(url_override: String = "") -> void:
	if not url_override.strip_edges().is_empty():
		save_prefs(callsign, url_override)
	disconnect_from_server(false)
	var target: String = _normalize_ws_url(server_url)
	if target.is_empty():
		error_received.emit("Empty server URL")
		return
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 262144
	_socket.outbound_buffer_size = 262144
	var err: int = _socket.connect_to_url(target)
	if err != OK:
		_socket = null
		_connecting = false
		last_status = "connect_failed"
		connection_changed.emit(false, "Помилка підключення (%d)" % err)
		error_received.emit("WebSocket connect failed (%d)" % err)
		return
	_connecting = true
	_was_open = false
	_connect_timer = 0.0
	last_status = "connecting"
	connection_changed.emit(false, "Підключення...")


func disconnect_from_server(emit_sig: bool = true) -> void:
	if _socket != null:
		if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_send_packet({"t": "leave_room"})
		_socket.close(1000, "client_disconnect")
	_socket = null
	_was_open = false
	_connecting = false
	peer_id = ""
	current_room = {}
	public_rooms = []
	if emit_sig:
		last_status = "disconnected"
		connection_changed.emit(false, "Відключено")
		room_updated.emit({})


func request_room_list() -> void:
	if not is_connected_to_server():
		return
	_send_packet({"t": "list_rooms"})


func create_room(map_id: String = "airport", mode_id: String = "freestyle", is_public: bool = true) -> void:
	if not is_connected_to_server():
		error_received.emit("Спочатку підключіться до сервера")
		return
	_send_packet({
		"t": "create_room",
		"name": callsign,
		"preset": Global.drone_preset,
		"map_id": map_id,
		"mode_id": mode_id,
		"is_public": is_public,
	})


func join_room(code: String) -> void:
	if not is_connected_to_server():
		error_received.emit("Спочатку підключіться до сервера")
		return
	var clean_code: String = code.strip_edges().to_upper()
	if clean_code.length() < 3:
		error_received.emit("Введіть 4-значний код кімнати")
		return
	_send_packet({
		"t": "join_room",
		"code": clean_code,
		"name": callsign,
		"preset": Global.drone_preset,
	})


func leave_room() -> void:
	if is_connected_to_server():
		_send_packet({"t": "leave_room"})
	current_room = {}
	room_updated.emit({})


func start_match(map_id: String, mode_id: String) -> void:
	if not is_room_host():
		return
	_send_packet({
		"t": "start_match",
		"map_id": map_id,
		"mode_id": mode_id,
	})


func send_drone_state(state: Dictionary) -> void:
	if not is_in_room():
		return
	_send_packet({"t": "state", "d": state})


func send_match_event(ev: Dictionary) -> void:
	if not is_in_room():
		return
	_send_packet({"t": "event", "ev": ev})


func launch_scene_for_match(map_id: String, mode_id: String) -> void:
	var scene_path: String = str(MAP_SCENES.get(map_id, "res://sceneries/AirportLevel.tscn"))
	if mode_id == "combat":
		Global.play_mode = Global.PlayMode.COMBAT
		Global.combat_mission = 1
	elif mode_id == "race":
		Global.play_mode = Global.PlayMode.TRAINING
	else:
		Global.play_mode = Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.chain_briefing_pending = false
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false
		tree.call_deferred("change_scene_to_file", scene_path)


func _send_packet(payload: Dictionary) -> void:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_socket.send_text(JSON.stringify(payload))


func _process(delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	var state: int = _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		_connect_timer += delta
		if _connect_timer > 45.0:
			disconnect_from_server(false)
			last_status = "timeout"
			connection_changed.emit(false, "Таймаут підключення")
			error_received.emit("Сервер не відповідає (Render Free може прокидатися ~30 сек)")
		return
	if state == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_connecting = false
			last_status = "connected"
			_send_packet({"t": "hello", "name": callsign, "preset": Global.drone_preset})
			_send_packet({"t": "list_rooms"})
			connection_changed.emit(true, "Онлайн")
		while _socket != null and _socket.get_available_packet_count() > 0:
			var raw: String = _socket.get_packet().get_string_from_utf8()
			_handle_message(raw)
	elif state == WebSocketPeer.STATE_CLOSED:
		var was_connected: bool = _was_open or _connecting
		_socket = null
		_was_open = false
		_connecting = false
		peer_id = ""
		current_room = {}
		if was_connected:
			last_status = "closed"
			connection_changed.emit(false, "З'єднання закрито")
			room_updated.emit({})


func _handle_message(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed as Dictionary
	var t: String = str(msg.get("t", ""))
	match t:
		"welcome":
			peer_id = str(msg.get("peer_id", ""))
		"room_update":
			var r: Variant = msg.get("room", {})
			if r is Dictionary:
				current_room = r as Dictionary
				room_updated.emit(current_room)
		"left_room":
			current_room = {}
			room_updated.emit({})
		"rooms_list":
			var lst: Variant = msg.get("rooms", [])
			public_rooms = lst as Array if lst is Array else []
			rooms_listed.emit(public_rooms)
		"start_match":
			var map_id: String = str(msg.get("map_id", "airport"))
			var mode_id: String = str(msg.get("mode_id", "freestyle"))
			match_started.emit(map_id, mode_id)
			launch_scene_for_match(map_id, mode_id)
		"state":
			var pid: String = str(msg.get("peer_id", ""))
			var pname: String = str(msg.get("name", "PILOT"))
			var d: Variant = msg.get("d", {})
			if not pid.is_empty() and d is Dictionary:
				peer_state_received.emit(pid, pname, d as Dictionary)
		"event":
			var pid2: String = str(msg.get("peer_id", ""))
			var pname2: String = str(msg.get("name", "PILOT"))
			var ev: Variant = msg.get("ev", {})
			if not pid2.is_empty() and ev is Dictionary:
				peer_event_received.emit(pid2, pname2, ev as Dictionary)
		"peer_left":
			var pid3: String = str(msg.get("peer_id", ""))
			if not pid3.is_empty():
				peer_left.emit(pid3)
		"error":
			error_received.emit(str(msg.get("message", "Server error")))
