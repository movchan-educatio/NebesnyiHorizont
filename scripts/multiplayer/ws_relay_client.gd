class_name WsRelayClient
extends Node

## WebSocket (`wss://` / `ws://`) multiplayer relay client compatible with `server/mp_relay/server.js`.
## Provides stable room matchmaking, Workshop `DW1-...` design code sync, 20 Hz drone telemetry,
## and reliable match events with automatic keepalive and safe reconnection.

signal connected(peer_id: String)
signal disconnected(reason: String)
signal connection_failed(message: String)
signal rooms_listed(rooms: Array)
signal room_updated(room: Dictionary)
signal left_room()
signal match_started(map_id: String, mode_id: String, room_code: String)
signal peer_state_received(peer_id: String, peer_name: String, state: Dictionary)
signal peer_event_received(peer_id: String, peer_name: String, ev: Dictionary)
signal peer_left(peer_id: String)
signal error_received(message: String)

const DEFAULT_RELAY_URL := "wss://sky-horizon-mp-relay.onrender.com"
const LEGACY_RELAY_URL := "wss://sky-horizon-relay.onrender.com"
const CONNECT_TIMEOUT_SEC := 90.0
const HEARTBEAT_INTERVAL_SEC := 12.0
const MAX_PACKET_BYTES := 65536
const MAX_RECONNECT_ATTEMPTS := 3

var relay_url: String = DEFAULT_RELAY_URL
var peer_id: String = ""
var current_room: Dictionary = {}
var auto_reconnect: bool = false

var _ws: WebSocketPeer = null
var _connecting: bool = false
var _connected: bool = false
var _connect_deadline_ms := 0
var _retry_after_ms := 0
var _warmup: HTTPRequest
var _hello_sent := false
var _heartbeat_timer: float = 0.0
var _reconnect_timer: float = 0.0
var _reconnect_attempts: int = 0
var _last_hello: Dictionary = {}
var _pending_room_code: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_ws_connected() -> bool:
	return _connected and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_ws_connecting() -> bool:
	return _connecting


func is_in_room() -> bool:
	return is_ws_connected() and not str(current_room.get("code", "")).is_empty()


func is_room_host() -> bool:
	return is_in_room() and not peer_id.is_empty() and str(current_room.get("host_id", "")) == peer_id


static func normalize_relay_url(raw_url: String) -> String:
	var clean := raw_url.strip_edges()
	if clean.is_empty() or clean.trim_suffix("/") == LEGACY_RELAY_URL:
		return DEFAULT_RELAY_URL
	if clean.begins_with("https://"):
		clean = "wss://" + clean.substr(8)
	elif clean.begins_with("http://"):
		clean = "ws://" + clean.substr(7)
	elif not clean.begins_with("wss://") and not clean.begins_with("ws://"):
		clean = "wss://" + clean
	return clean


static func is_valid_relay_url(raw_url: String) -> bool:
	var u := normalize_relay_url(raw_url)
	if not (u.begins_with("wss://") or u.begins_with("ws://")):
		return false
	var rest := u.substr(6) if u.begins_with("wss://") else u.substr(5)
	return rest.length() >= 3 and not rest.contains(" ")


static func encode_message(payload: Dictionary) -> String:
	return JSON.stringify(payload)


static func parse_message(raw_text: String) -> Dictionary:
	if raw_text.is_empty() or raw_text.length() > MAX_PACKET_BYTES:
		return {}
	var jp := JSON.new()
	if jp.parse(raw_text) != OK or not (jp.data is Dictionary):
		return {}
	var d := jp.data as Dictionary
	if not (d.get("t", "") is String) or str(d.get("t", "")).is_empty():
		return {}
	return d


func connect_to_relay(url: String, callsign: String, preset: int, design_code: String = "") -> Error:
	disconnect_from_relay(false)
	var clean_url := normalize_relay_url(url)
	if not is_valid_relay_url(clean_url):
		connection_failed.emit("Invalid relay URL: %s" % clean_url)
		return ERR_INVALID_PARAMETER
	relay_url = clean_url
	_last_hello = {
		"name": callsign.strip_edges().left(20),
		"preset": maxi(0, preset),
		"design_code": design_code.strip_edges().left(320),
	}
	_connect_deadline_ms = Time.get_ticks_msec() + int(CONNECT_TIMEOUT_SEC * 1000)
	# Wake the hosted service with a regular HTTPS request. An upgrade made
	# while the free instance is asleep can hang or return a proxy error.
	if relay_url == DEFAULT_RELAY_URL and is_inside_tree():
		_warmup = HTTPRequest.new()
		add_child(_warmup)
		_warmup.timeout = 65.0
		_warmup.body_size_limit = 8192
		_warmup.request_completed.connect(_on_warmup_finished.bind(_warmup), CONNECT_ONE_SHOT)
		if _warmup.request(relay_url.replace("wss://", "https://") + "/health") == OK:
			_connecting = true
			return OK
		_warmup.queue_free()
		_warmup = null
	return _open_socket()


func _on_warmup_finished(_result: int, _status: int, _headers: PackedStringArray,
		_body: PackedByteArray, request: HTTPRequest) -> void:
	if _warmup != request:
		return
	request.queue_free()
	_warmup = null
	_open_socket()


func _open_socket() -> Error:
	_retry_after_ms = 0
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = MAX_PACKET_BYTES
	_ws.outbound_buffer_size = MAX_PACKET_BYTES
	var err := _ws.connect_to_url(relay_url)
	if err != OK:
		_ws = null
		_connecting = false
		_connected = false
		connection_failed.emit("WebSocket connect failed (%d)" % err)
		return err
	_connecting = true
	_connected = false
	_hello_sent = false
	_heartbeat_timer = 0.0
	return OK


func disconnect_from_relay(emit_sig: bool = true) -> void:
	_retry_after_ms = 0
	if _warmup != null:
		_warmup.cancel_request()
		_warmup.queue_free()
		_warmup = null
	auto_reconnect = false
	_reconnect_timer = 0.0
	_reconnect_attempts = 0
	_pending_room_code = ""
	if _ws != null:
		var st := _ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN or st == WebSocketPeer.STATE_CONNECTING:
			_ws.close(1000, "client_disconnect")
	_ws = null
	var was_live := _connected or _connecting
	_connected = false
	_connecting = false
	peer_id = ""
	current_room = {}
	if emit_sig and was_live:
		disconnected.emit("disconnected")


func _send_json(payload: Dictionary) -> bool:
	if _ws == null or _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	var raw := encode_message(payload)
	if raw.length() > MAX_PACKET_BYTES:
		return false
	return _ws.send_text(raw) == OK


func send_hello(callsign: String, preset: int, design_code: String = "") -> void:
	_last_hello = {
		"name": callsign.strip_edges().left(20),
		"preset": maxi(0, preset),
		"design_code": design_code.strip_edges().left(320),
	}
	_send_json({
		"t": "hello",
		"name": _last_hello["name"],
		"preset": _last_hello["preset"],
		"design_code": _last_hello["design_code"],
	})


func request_rooms() -> void:
	_send_json({"t": "list_rooms"})


func create_room(map_id: String, mode_id: String, is_public: bool, callsign: String, preset: int, design_code: String = "") -> void:
	_last_hello = {
		"name": callsign.strip_edges().left(20),
		"preset": maxi(0, preset),
		"design_code": design_code.strip_edges().left(320),
	}
	_send_json({
		"t": "create_room",
		"map_id": map_id,
		"mode_id": mode_id,
		"is_public": is_public,
		"name": _last_hello["name"],
		"preset": _last_hello["preset"],
		"design_code": _last_hello["design_code"],
	})


func join_room(code: String, callsign: String, preset: int, design_code: String = "") -> void:
	_last_hello = {
		"name": callsign.strip_edges().left(20),
		"preset": maxi(0, preset),
		"design_code": design_code.strip_edges().left(320),
	}
	var clean_code := code.strip_edges().to_upper()
	_pending_room_code = clean_code
	_send_json({
		"t": "join_room",
		"code": clean_code,
		"name": _last_hello["name"],
		"preset": _last_hello["preset"],
		"design_code": _last_hello["design_code"],
	})


func leave_room() -> void:
	_pending_room_code = ""
	current_room = {}
	_send_json({"t": "leave_room"})


func start_match(map_id: String, mode_id: String) -> void:
	_send_json({
		"t": "start_match",
		"map_id": map_id,
		"mode_id": mode_id,
	})


func send_state(state: Dictionary) -> void:
	_send_json({"t": "state", "d": state})


func send_event(ev: Dictionary) -> void:
	_send_json({"t": "event", "ev": ev})


func _process(delta: float) -> void:
	# A sleeping relay can reject an upgrade before its service is ready.
	# All handshake attempts share one deadline, including the welcome frame.
	if _connecting and Time.get_ticks_msec() >= _connect_deadline_ms:
		disconnect_from_relay(false)
		connection_failed.emit("Connection timed out")
		return
	if _retry_after_ms > 0:
		if Time.get_ticks_msec() >= _retry_after_ms:
			_open_socket()
		return
	if _ws == null:
		if auto_reconnect and _reconnect_timer > 0.0:
			_reconnect_timer -= delta
			if _reconnect_timer <= 0.0:
				_attempt_reconnect()
		return

	_ws.poll()
	var st := _ws.get_ready_state()

	if st == WebSocketPeer.STATE_OPEN:
		if not _hello_sent:
			_hello_sent = true
			_heartbeat_timer = 0.0
			if not _last_hello.is_empty():
				send_hello(
					str(_last_hello.get("name", "PILOT")),
					int(_last_hello.get("preset", 0)),
					str(_last_hello.get("design_code", ""))
				)
		while _ws != null and _ws.get_available_packet_count() > 0:
			var raw_bytes := _ws.get_packet()
			if raw_bytes.size() > 0:
				var msg := parse_message(raw_bytes.get_string_from_utf8())
				if not msg.is_empty():
					handle_incoming_message(msg)
		_heartbeat_timer += delta
		if _heartbeat_timer >= HEARTBEAT_INTERVAL_SEC:
			_heartbeat_timer = 0.0
			if not _last_hello.is_empty():
				send_hello(
					str(_last_hello.get("name", "PILOT")),
					int(_last_hello.get("preset", 0)),
					str(_last_hello.get("design_code", ""))
				)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was_connecting := _connecting
		var was_connected := _connected
		var close_reason := _ws.get_close_reason()
		_ws = null
		if was_connecting and not _hello_sent and relay_url == DEFAULT_RELAY_URL:
			_reconnect_attempts += 1
			_retry_after_ms = Time.get_ticks_msec() + mini(10000, 2000 * _reconnect_attempts)
			return
		_connecting = false
		_connected = false
		if was_connecting:
			connection_failed.emit(close_reason if not close_reason.is_empty() else "Relay closed during handshake")
		elif was_connected:
			if auto_reconnect and _reconnect_attempts < MAX_RECONNECT_ATTEMPTS:
				_reconnect_attempts += 1
				_reconnect_timer = 1.5 * float(_reconnect_attempts)
			else:
				current_room = {}
				disconnected.emit(close_reason if not close_reason.is_empty() else "Relay disconnected")


func _attempt_reconnect() -> void:
	var saved_room := str(current_room.get("code", _pending_room_code))
	_pending_room_code = saved_room
	connect_to_relay(
		relay_url,
		str(_last_hello.get("name", "PILOT")),
		int(_last_hello.get("preset", 0)),
		str(_last_hello.get("design_code", ""))
	)


## Public handler so deterministic unit tests can feed relay JSON frames directly without live sockets.
func handle_incoming_message(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	match t:
		"welcome":
			if _connected or str(msg.get("peer_id", "")).is_empty():
				return
			peer_id = str(msg.get("peer_id", ""))
			_connected = true
			_connecting = false
			_reconnect_attempts = 0
			connected.emit(peer_id)
			if not _pending_room_code.is_empty():
				join_room(
					_pending_room_code,
					str(_last_hello.get("name", "PILOT")),
					int(_last_hello.get("preset", 0)),
					str(_last_hello.get("design_code", ""))
				)
			else:
				request_rooms()
		"rooms_list":
			var raw_rooms: Variant = msg.get("rooms", [])
			var out: Array = []
			if raw_rooms is Array:
				for item in (raw_rooms as Array):
					if item is Dictionary:
						var rd := item as Dictionary
						var pl: Variant = rd.get("players", [])
						var cnt := (pl as Array).size() if pl is Array else int(rd.get("player_count", 1))
						out.append({
							"code": str(rd.get("code", "")),
							"map_id": str(rd.get("map_id", "airport")),
							"mode_id": str(rd.get("mode_id", "freestyle")),
							"player_count": cnt,
							"max_players": int(rd.get("max_players", 8)),
						})
			rooms_listed.emit(out)
		"room_update":
			var r: Variant = msg.get("room", {})
			if r is Dictionary:
				current_room = (r as Dictionary).duplicate(true)
				_pending_room_code = str(current_room.get("code", ""))
				room_updated.emit(current_room)
		"left_room":
			current_room = {}
			_pending_room_code = ""
			left_room.emit()
		"start_match":
			var mid := str(msg.get("map_id", current_room.get("map_id", "airport")))
			var mode_id := str(msg.get("mode_id", current_room.get("mode_id", "freestyle")))
			var rcode := str(msg.get("code", current_room.get("code", "")))
			match_started.emit(mid, mode_id, rcode)
		"state":
			var sid := str(msg.get("peer_id", ""))
			if sid.is_empty() or sid == peer_id:
				return
			var sname := str(msg.get("name", "PILOT"))
			var st: Variant = msg.get("d", {})
			if st is Dictionary:
				peer_state_received.emit(sid, sname, st as Dictionary)
		"event":
			var eid := str(msg.get("peer_id", ""))
			if eid.is_empty() or eid == peer_id:
				return
			var ename := str(msg.get("name", "PILOT"))
			var ev: Variant = msg.get("ev", {})
			if ev is Dictionary:
				peer_event_received.emit(eid, ename, ev as Dictionary)
		"peer_left":
			var lpid := str(msg.get("peer_id", ""))
			if not lpid.is_empty():
				peer_left.emit(lpid)
		"error":
			error_received.emit(str(msg.get("message", "Relay error")))
