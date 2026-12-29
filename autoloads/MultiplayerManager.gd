extends Node

## GD-Sync multiplayer client for Sky Horizon (iOS + PC).
## Supports both GD-Sync Global Cloud (online lobbies, relays, host migration)
## and GD-Sync Local LAN mode (free, no API key required on local Wi-Fi).

signal connection_changed(connected: bool, status_text: String)
signal room_updated(room: Dictionary)
signal rooms_listed(rooms: Array)
signal match_started(map_id: String, mode_id: String)
signal peer_state_received(peer_id: String, peer_name: String, state: Dictionary)
signal peer_event_received(peer_id: String, peer_name: String, ev: Dictionary)
signal peer_left(peer_id: String)
signal error_received(message: String)

const MenuUI := preload("res://GUI/ui/MenuUI.gd")
const KeyStoreScript := preload("res://addons/GD-Sync/Scripts/KeyStore.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

const MODE_ONLINE := "online"
const MODE_LAN := "lan"
const ROOM_CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_ROOM_PLAYERS := 8

const MAP_SCENES := {
	"airport": "res://sceneries/AirportLevel.tscn",
	"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
	"lis": "res://sceneries/LisLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
	"oilrig": "res://sceneries/OilRigLevel.tscn",
	"oil_rig": "res://sceneries/OilRigLevel.tscn",
}

const MAP_LABELS := {
	"airport": ["АЕРОПОРТ", "AIRPORT"],
	"lis_forest_freestyle": ["ЛІС (ФРІСТАЙЛ)", "FOREST FREESTYLE"],
	"lis": ["ЛІС (ФРІСТАЙЛ)", "FOREST FREESTYLE"],
	"ruins": ["РУЇНИ", "RUINS"],
	"oilrig": ["НАФТОВА ПЛАТФОРМА", "OIL RIG"],
	"oil_rig": ["НАФТОВА ПЛАТФОРМА", "OIL RIG"],
}

var _connected: bool = false
var _connecting: bool = false
var _gdsync_bound: bool = false
var _rpc_exposed: bool = false
var _host_client_id: int = -1
var _pending_map_id: String = "airport"
var _pending_mode_id: String = "freestyle"

var peer_id: String = ""
var current_room: Dictionary = {}
var public_rooms: Array = []
var connection_mode: String = MODE_ONLINE
var callsign: String = ""
var last_status: String = ""


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_saved_prefs()
	call_deferred("_bind_gdsync")


func _gdsync() -> Node:
	return get_node_or_null("/root/GDSync")


func has_cloud_keys() -> bool:
	return KeyStoreScript.has_keys()


func _bind_gdsync() -> void:
	if _gdsync_bound:
		return
	var gs: Node = _gdsync()
	if gs == null:
		return
	_gdsync_bound = true
	gs.connect("connected", Callable(self, "_on_gs_connected"))
	gs.connect("connection_failed", Callable(self, "_on_gs_connection_failed"))
	gs.connect("disconnected", Callable(self, "_on_gs_disconnected"))
	gs.connect("client_id_changed", Callable(self, "_on_gs_client_id_changed"))
	gs.connect("lobby_created", Callable(self, "_on_gs_lobby_created"))
	gs.connect("lobby_creation_failed", Callable(self, "_on_gs_lobby_creation_failed"))
	gs.connect("lobby_joined", Callable(self, "_on_gs_lobby_joined"))
	gs.connect("lobby_join_failed", Callable(self, "_on_gs_lobby_join_failed"))
	gs.connect("client_joined", Callable(self, "_on_gs_client_joined"))
	gs.connect("client_left", Callable(self, "_on_gs_client_left"))
	gs.connect("host_changed", Callable(self, "_on_gs_host_changed"))
	gs.connect("player_data_changed", Callable(self, "_on_gs_player_data_changed"))
	gs.connect("lobby_data_changed", Callable(self, "_on_gs_lobby_data_changed"))
	gs.connect("lobbies_received", Callable(self, "_on_gs_lobbies_received"))
	gs.connect("kicked", Callable(self, "_on_gs_kicked"))
	_expose_rpcs()


func _expose_rpcs() -> void:
	if _rpc_exposed:
		return
	var gs: Node = _gdsync()
	if gs == null:
		return
	_rpc_exposed = true
	gs.call("expose_func", Callable(self, "_rpc_drone_state"), ENUMS.EXPOSE_PERMISSION.ANYONE)
	gs.call("expose_func", Callable(self, "_rpc_match_event"), ENUMS.EXPOSE_PERMISSION.ANYONE)
	gs.call("expose_func", Callable(self, "_rpc_start_match"), ENUMS.EXPOSE_PERMISSION.HOST)


func _load_saved_prefs() -> void:
	var default_mode: String = MODE_ONLINE if has_cloud_keys() else MODE_LAN
	var saved_mode: String = str(Global.menu_settings.get("mp_mode", default_mode)).strip_edges().to_lower()
	if saved_mode == MODE_ONLINE and not has_cloud_keys():
		saved_mode = MODE_LAN
	connection_mode = MODE_LAN if saved_mode == MODE_LAN else MODE_ONLINE
	var saved_name: String = str(Global.menu_settings.get("mp_callsign", "")).strip_edges()
	if saved_name.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		saved_name = "PILOT-%04d" % rng.randi_range(1000, 9999)
	callsign = saved_name


func save_prefs(new_callsign: String, new_mode: String = "") -> void:
	var clean_name: String = new_callsign.strip_edges().left(20)
	if not clean_name.is_empty():
		callsign = clean_name
		Global.menu_settings["mp_callsign"] = callsign
	var clean_mode: String = new_mode.strip_edges().to_lower()
	if clean_mode == MODE_ONLINE or clean_mode == MODE_LAN:
		connection_mode = clean_mode
		Global.menu_settings["mp_mode"] = connection_mode
	Global.save_menu_settings()
	if is_connected_to_server():
		_push_local_player_meta()


func _push_local_player_meta() -> void:
	var gs: Node = _gdsync()
	if gs == null or not _connected:
		return
	gs.call("player_set_username", callsign)
	gs.call("player_set_data", "preset", Global.drone_preset)


func is_connected_to_server() -> bool:
	var gs: Node = _gdsync()
	return _connected and gs != null and bool(gs.call("is_active"))


func is_connecting_to_server() -> bool:
	return _connecting


func is_in_room() -> bool:
	return is_connected_to_server() and not str(current_room.get("code", "")).is_empty()


func is_room_host() -> bool:
	var gs: Node = _gdsync()
	return is_in_room() and gs != null and bool(gs.call("is_host"))


func room_code() -> String:
	return str(current_room.get("code", ""))


func player_count() -> int:
	var pl: Variant = current_room.get("players", [])
	return (pl as Array).size() if pl is Array else 0


func connect_to_server(mode_override: String = "") -> void:
	_bind_gdsync()
	var gs: Node = _gdsync()
	if gs == null:
		error_received.emit(_tx("Плагін GD-Sync не активовано", "GD-Sync plugin is not active"))
		return
	if not mode_override.strip_edges().is_empty():
		save_prefs(callsign, mode_override)
	if is_connected_to_server() or _connecting:
		disconnect_from_server(false)

	if connection_mode == MODE_ONLINE and not has_cloud_keys():
		last_status = _tx("Онлайн недоступний", "Online unavailable")
		connection_changed.emit(false, last_status)
		error_received.emit(_tx(
			"Онлайн-сервери тимчасово недоступні. Скористайтеся режимом локальної мережі Wi-Fi (LAN).",
			"Online servers are currently unavailable. Use Local Wi-Fi (LAN) mode instead."
		))
		return

	_connecting = true
	_connected = false
	last_status = _tx("Підключення до LAN...", "Starting LAN...") if connection_mode == MODE_LAN \
			else _tx("Підключення до GD-Sync...", "Connecting to GD-Sync...")
	connection_changed.emit(false, last_status)

	if connection_mode == MODE_LAN:
		gs.call("start_local_multiplayer")
	else:
		gs.call("start_multiplayer")


func disconnect_from_server(emit_sig: bool = true) -> void:
	var gs: Node = _gdsync()
	if gs != null and bool(gs.call("is_active")):
		if not str(current_room.get("code", "")).is_empty():
			gs.call("lobby_leave")
		gs.call("stop_multiplayer")
	_connected = false
	_connecting = false
	_host_client_id = -1
	peer_id = ""
	current_room = {}
	public_rooms = []
	if emit_sig:
		last_status = _tx("Відключено", "Disconnected")
		connection_changed.emit(false, last_status)
		room_updated.emit({})


func request_room_list() -> void:
	var gs: Node = _gdsync()
	if gs == null or not is_connected_to_server():
		return
	gs.call("get_public_lobbies")


func _generate_room_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code := ""
	for _i in range(4):
		var idx: int = rng.randi_range(0, ROOM_CODE_ALPHABET.length() - 1)
		code += ROOM_CODE_ALPHABET[idx]
	return code


func create_room(map_id: String = "airport", mode_id: String = "freestyle", is_public: bool = true) -> void:
	var canonical_map: String = MapRegistryScript.normalize_id(map_id)
	if not FullVersion.allows(MapRegistryScript.get_unlock_id(canonical_map)):
		FullVersion.show_offer()
		return
	var gs: Node = _gdsync()
	if gs == null or not is_connected_to_server():
		error_received.emit(_tx("Спочатку підключіться до сервера", "Connect to the server first"))
		return
	_pending_map_id = canonical_map
	_pending_mode_id = mode_id
	_push_local_player_meta()
	var code: String = _generate_room_code()
	var meta: Dictionary = {
		"map_id": canonical_map,
		"mode_id": mode_id,
	}
	gs.call("lobby_create", code, "", is_public, MAX_ROOM_PLAYERS, meta, meta)


func join_room(code: String) -> void:
	var gs: Node = _gdsync()
	if gs == null or not is_connected_to_server():
		error_received.emit(_tx("Спочатку підключіться до сервера", "Connect to the server first"))
		return
	var clean_code: String = code.strip_edges().to_upper()
	if clean_code.length() < 3:
		error_received.emit(_tx("Введіть 4-значний код кімнати", "Enter a 4-character room code"))
		return
	_push_local_player_meta()
	gs.call("lobby_join", clean_code, "")


func leave_room() -> void:
	var gs: Node = _gdsync()
	if gs != null and is_connected_to_server():
		gs.call("lobby_leave")
	current_room = {}
	_host_client_id = -1
	room_updated.emit({})
	if is_connected_to_server():
		request_room_list()


func start_match(map_id: String, mode_id: String) -> void:
	var canonical_map: String = MapRegistryScript.normalize_id(map_id)
	if not FullVersion.allows(MapRegistryScript.get_unlock_id(canonical_map)):
		FullVersion.show_offer()
		return
	var gs: Node = _gdsync()
	if gs == null or not is_room_host():
		return
	gs.call("lobby_set_data", "map_id", canonical_map)
	gs.call("lobby_set_data", "mode_id", mode_id)
	gs.call("call_func_all", Callable(self, "_rpc_start_match"), canonical_map, mode_id)


func send_drone_state(state: Dictionary) -> void:
	var gs: Node = _gdsync()
	if gs == null or not is_in_room():
		return
	var my_id: int = int(gs.call("get_client_id"))
	gs.call("call_func_unreliable", Callable(self, "_rpc_drone_state"), my_id, callsign, state)


func send_match_event(ev: Dictionary) -> void:
	var gs: Node = _gdsync()
	if gs == null or not is_in_room():
		return
	var my_id: int = int(gs.call("get_client_id"))
	gs.call("call_func", Callable(self, "_rpc_match_event"), my_id, callsign, ev)


func _rpc_drone_state(sender_id: int, sender_name: String, state: Dictionary) -> void:
	var gs: Node = _gdsync()
	if gs != null and sender_id == int(gs.call("get_client_id")):
		return
	peer_state_received.emit(str(sender_id), sender_name, state)


func _rpc_match_event(sender_id: int, sender_name: String, ev: Dictionary) -> void:
	var gs: Node = _gdsync()
	if gs != null and sender_id == int(gs.call("get_client_id")):
		return
	peer_event_received.emit(str(sender_id), sender_name, ev)


func _rpc_start_match(map_id: String, mode_id: String) -> void:
	var canonical_map: String = MapRegistryScript.normalize_id(map_id)
	if not FullVersion.allows(MapRegistryScript.get_unlock_id(canonical_map)):
		FullVersion.show_offer()
		return
	match_started.emit(canonical_map, mode_id)
	launch_scene_for_match(canonical_map, mode_id)


func launch_scene_for_match(map_id: String, mode_id: String) -> void:
	var canonical_map: String = MapRegistryScript.normalize_id(map_id)
	if not FullVersion.allows(MapRegistryScript.get_unlock_id(canonical_map)):
		FullVersion.show_offer()
		return
	var scene_path: String = MapRegistryScript.get_scene_path(canonical_map)
	if mode_id == "combat" and MapRegistryScript.supports_combat(canonical_map):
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
		var sl := get_node_or_null("/root/SceneLoader")
		if sl != null and sl.has_method("start_level_load"):
			sl.call("start_level_load", scene_path, canonical_map, Global.play_mode,
					Global.combat_mission, Global.get_difficulty_name(), false)
		else:
			tree.call_deferred("change_scene_to_file", scene_path)


func _rebuild_current_room() -> void:
	var gs: Node = _gdsync()
	if gs == null or not is_connected_to_server():
		return
	var lname: String = str(gs.call("lobby_get_name"))
	if lname.is_empty():
		current_room = {}
		room_updated.emit({})
		return
	var my_id: int = int(gs.call("get_client_id"))
	peer_id = str(my_id)
	if bool(gs.call("is_host")):
		_host_client_id = my_id
	var clients_raw: Variant = gs.call("lobby_get_all_clients")
	var players: Array = []
	if clients_raw is Array:
		for cid_raw in (clients_raw as Array):
			var cid: int = int(cid_raw)
			var uname: String = str(gs.call("player_get_username", cid, ""))
			if uname.is_empty():
				uname = callsign if cid == my_id else ("PILOT-%d" % (cid % 10000))
			players.append({
				"id": str(cid),
				"name": uname,
				"is_host": cid == _host_client_id or (cid == my_id and bool(gs.call("is_host"))),
				"preset": int(gs.call("player_get_data", cid, "preset", 0)),
			})
	var map_id: String = str(gs.call("lobby_get_data", "map_id", _pending_map_id))
	var mode_id: String = str(gs.call("lobby_get_data", "mode_id", _pending_mode_id))
	current_room = {
		"code": lname,
		"host_id": str(_host_client_id) if _host_client_id != -1 else (peer_id if bool(gs.call("is_host")) else ""),
		"map_id": map_id,
		"mode_id": mode_id,
		"players": players,
		"max_players": int(gs.call("lobby_get_player_limit")),
	}
	room_updated.emit(current_room)


func _on_gs_connected() -> void:
	_connecting = false
	_connected = true
	var gs: Node = _gdsync()
	if gs != null:
		peer_id = str(int(gs.call("get_client_id")))
	_expose_rpcs()
	_push_local_player_meta()
	last_status = _tx("LAN-мережа", "LAN Online") if connection_mode == MODE_LAN else _tx("GD-Sync Онлайн", "GD-Sync Online")
	connection_changed.emit(true, last_status)
	request_room_list()


func _on_gs_connection_failed(err: int) -> void:
	_connecting = false
	_connected = false
	var msg: String
	match err:
		ENUMS.CONNECTION_FAILED.INVALID_PUBLIC_KEY:
			msg = _tx("Онлайн-сервери тимчасово недоступні. Скористайтеся режимом LAN (Wi-Fi).", "Online servers are currently unavailable. Switch to LAN (Wi-Fi) mode.")
		ENUMS.CONNECTION_FAILED.TIMEOUT:
			msg = _tx("Таймаут підключення. Перевірте мережу Wi-Fi або інтернет.", "Connection timed out. Check your Wi-Fi or internet connection.")
		ENUMS.CONNECTION_FAILED.LOCAL_PORT_ERROR:
			msg = _tx("Не вдалося відкрити локальний порт LAN.", "Failed to bind local LAN port.")
		_:
			msg = _tx("Не вдалося підключитися до мережі (%d).", "Network connection failed (%d).") % err
	last_status = _tx("Помилка підключення", "Connection failed")
	connection_changed.emit(false, last_status)
	error_received.emit(msg)


func _on_gs_disconnected() -> void:
	var was_active: bool = _connected or _connecting
	_connected = false
	_connecting = false
	_host_client_id = -1
	peer_id = ""
	current_room = {}
	public_rooms = []
	if was_active:
		last_status = _tx("Відключено", "Disconnected")
		connection_changed.emit(false, last_status)
		room_updated.emit({})


func _on_gs_client_id_changed(own_id: int) -> void:
	peer_id = str(own_id)
	if is_in_room():
		_rebuild_current_room()


func _on_gs_lobby_created(lobby_name: String) -> void:
	var gs: Node = _gdsync()
	if gs != null:
		_host_client_id = int(gs.call("get_client_id"))
		gs.call("lobby_join", lobby_name, "")


func _on_gs_lobby_creation_failed(_lobby_name: String, err: int) -> void:
	var msg: String
	match err:
		ENUMS.LOBBY_CREATION_ERROR.LOBBY_ALREADY_EXISTS:
			msg = _tx("Кімната з таким кодом уже існує — спробуйте ще раз.", "Room code already exists — try again.")
		ENUMS.LOBBY_CREATION_ERROR.ON_COOLDOWN:
			msg = _tx("Зачекайте пару секунд перед створенням кімнати.", "Wait a few seconds before creating a room.")
		_:
			msg = _tx("Не вдалося створити кімнату (код %d)", "Failed to create room (code %d)") % err
	error_received.emit(msg)


func _on_gs_lobby_joined(_lobby_name: String) -> void:
	_rebuild_current_room()


func _on_gs_lobby_join_failed(_lobby_name: String, err: int) -> void:
	var msg: String
	match err:
		ENUMS.LOBBY_JOIN_ERROR.LOBBY_DOES_NOT_EXIST:
			msg = _tx("Кімнату з таким кодом не знайдено.", "Room not found.")
		ENUMS.LOBBY_JOIN_ERROR.LOBBY_IS_FULL:
			msg = _tx("Кімната переповнена.", "Room is full.")
		ENUMS.LOBBY_JOIN_ERROR.LOBBY_IS_CLOSED:
			msg = _tx("Кімната вже закрита.", "Room is closed.")
		ENUMS.LOBBY_JOIN_ERROR.DUPLICATE_USERNAME:
			msg = _tx("У кімнаті вже є пілот з таким позивним.", "Callsign already taken in this room.")
		_:
			msg = _tx("Не вдалося увійти в кімнату (код %d)", "Failed to join room (code %d)") % err
	error_received.emit(msg)


func _on_gs_client_joined(_cid: int) -> void:
	_rebuild_current_room()


func _on_gs_client_left(cid: int) -> void:
	peer_left.emit(str(cid))
	_rebuild_current_room()


func _on_gs_host_changed(_is_host_now: bool, new_host_id: int) -> void:
	_host_client_id = new_host_id
	_rebuild_current_room()


func _on_gs_player_data_changed(_cid: int, _key: String, _value: Variant) -> void:
	if is_in_room():
		_rebuild_current_room()


func _on_gs_lobby_data_changed(_key: String, _value: Variant) -> void:
	if is_in_room():
		_rebuild_current_room()


func _on_gs_kicked(reason: String) -> void:
	current_room = {}
	_host_client_id = -1
	room_updated.emit({})
	error_received.emit(_tx("Вас вилучено з кімнати: %s", "Removed from room: %s") % reason)


func _on_gs_lobbies_received(lobbies: Array) -> void:
	var normalized: Array = []
	for raw in lobbies:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var tags: Dictionary = d.get("Tags", {}) as Dictionary if d.get("Tags") is Dictionary else {}
		var cnt: int = int(d.get("PlayerCount", 1))
		var limit: int = int(d.get("PlayerLimit", MAX_ROOM_PLAYERS))
		if limit <= 0:
			limit = MAX_ROOM_PLAYERS
		normalized.append({
			"code": str(d.get("Name", "")),
			"map_id": str(tags.get("map_id", "airport")),
			"mode_id": str(tags.get("mode_id", "freestyle")),
			"player_count": cnt,
			"max_players": limit,
		})
	public_rooms = normalized
	rooms_listed.emit(public_rooms)
