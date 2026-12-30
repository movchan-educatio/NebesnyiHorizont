class_name MultiplayerLobbyModal
extends Control

## Self-contained VoltTheme Multiplayer lobby modal (iOS + PC).
## Supports GD-Sync Global Cloud, dedicated `wss://` Relay, and Local Wi-Fi LAN,
## 4 competitive/co-op modes, and Drone Workshop `DW1-...` design sync preview.

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const WsRelayClientScript := preload("res://scripts/multiplayer/ws_relay_client.gd")

# The landscape canvas is at least 1920 x 1080. At 375 pt high, 128 units give a 44 pt tap target.
const TOUCH_HEIGHT := 128
const FIELD_FONT := 30

var _status_lbl: Label = null
var _err_lbl: Label = null
var _callsign_edit: LineEdit = null
var _net_mode_opt: OptionButton = null
var _relay_row: HBoxContainer = null
var _relay_url_edit: LineEdit = null
var _connect_btn: Button = null
var _design_badge_lbl: Label = null

var _lobby_box: VBoxContainer = null
var _room_box: VBoxContainer = null
var _code_edit: LineEdit = null
var _map_opt: OptionButton = null
var _mode_opt: OptionButton = null
var _rooms_list_box: VBoxContainer = null

var _room_code_lbl: Label = null
var _room_players_lbl: Label = null
var _start_match_btn: Button = null

const MAP_IDS: Array[String] = ["ruins", "airport", "lis_forest_freestyle", "oilrig"]
const MODE_IDS: Array[String] = ["freestyle", "race", "coop_strike", "pvp_intercept"]
const NET_MODES: Array[String] = ["online", "relay", "lan"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 95
	_build_ui()
	_connect_signals()
	_refresh_state()
	if not MultiplayerManager.public_rooms.is_empty():
		_on_rooms_listed(MultiplayerManager.public_rooms)
	var discovery := Timer.new()
	discovery.wait_time = 1.5
	discovery.timeout.connect(func():
		if is_visible_in_tree() and MultiplayerManager.connection_mode == "lan" and not MultiplayerManager.is_in_room():
			MultiplayerManager.request_room_list()
	)
	add_child(discovery)
	discovery.start()


func _exit_tree() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	for pair in [
		["connection_changed", "_on_connection_changed"],
		["room_updated", "_on_room_updated"],
		["rooms_listed", "_on_rooms_listed"],
		["error_received", "_on_error_received"],
	]:
		var cb := Callable(self, pair[1])
		if mp.is_connected(pair[0], cb):
			mp.disconnect(pair[0], cb)


func _connect_signals() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	mp.connect("connection_changed", Callable(self, "_on_connection_changed"))
	mp.connect("room_updated", Callable(self, "_on_room_updated"))
	mp.connect("rooms_listed", Callable(self, "_on_rooms_listed"))
	mp.connect("error_received", Callable(self, "_on_error_received"))


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _styled_panel(bg: Color, border: Color, radius: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", sb)
	return p


func _mk_btn(txt: String, variant: String = "ghost", min_w: int = TOUCH_HEIGHT) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, TOUCH_HEIGHT)
	b.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	b.add_theme_font_size_override("font_size", 28)
	VoltThemeScript.apply_button_variant(b, variant, 10, 14, 6)
	return b


func _field(width: int = 0) -> LineEdit:
	var field := LineEdit.new()
	field.custom_minimum_size = Vector2(width, TOUCH_HEIGHT)
	field.add_theme_font_size_override("font_size", FIELD_FONT)
	return field


func _option() -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size.y = TOUCH_HEIGHT
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", FIELD_FONT)
	var popup := opt.get_popup()
	popup.add_theme_font_size_override("font_size", FIELD_FONT)
	popup.add_theme_constant_override("v_separation", 90)
	return opt


func _mk_lbl(txt: String, sz: int = 24, col: Color = VoltThemeScript.STONE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", VoltThemeScript.font_ui())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _selected_net_mode() -> String:
	if _net_mode_opt == null or _net_mode_opt.item_count == 0:
		return "lan"
	var idx := clampi(_net_mode_opt.selected, 0, _net_mode_opt.item_count - 1)
	var meta: Variant = _net_mode_opt.get_item_metadata(idx)
	if meta is String and not String(meta).is_empty():
		return String(meta)
	return NET_MODES[clampi(idx, 0, NET_MODES.size() - 1)]


func _build_ui() -> void:
	var is_en := _is_en()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.025, 0.035, 0.84)
	add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := _styled_panel(Color(0.055, 0.062, 0.075, 0.98), VoltThemeScript.BORDER_STRONG, 16)
	card.custom_minimum_size = Vector2(1640, 880)
	center.add_child(card)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 16)
	card.add_child(layout)

	# Keep the close button accessible even in long public room lists.
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 20)
	layout.add_child(hdr)

	var title := _mk_lbl("MULTIPLAYER" if is_en else "МУЛЬТИПЛЕЄР", 40, VoltThemeScript.YELLOW)
	title.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	hdr.add_child(title)

	_status_lbl = _mk_lbl("OFFLINE", 24, VoltThemeScript.STONE_DIM)
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_status_lbl.clip_text = true
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr.add_child(_status_lbl)

	var close_btn := _mk_btn("✕")
	close_btn.add_theme_font_size_override("font_size", 44)
	close_btn.pressed.connect(func() -> void: queue_free())
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 18)
	scroll.add_child(root)

	# Connection bar
	var conn_box := _styled_panel(Color(0.04, 0.045, 0.055, 0.9), VoltThemeScript.BORDER, 10)
	root.add_child(conn_box)
	var conn_v := VBoxContainer.new()
	conn_v.add_theme_constant_override("separation", 16)
	conn_box.add_child(conn_v)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 16)
	conn_v.add_child(row1)

	_callsign_edit = _field(340)
	_callsign_edit.placeholder_text = "Callsign" if is_en else "Позивний"
	_callsign_edit.text = str(mp.get("callsign")) if mp != null else "PILOT"
	row1.add_child(_callsign_edit)

	_net_mode_opt = _option()
	var has_cloud: bool = mp != null and bool(mp.call("has_cloud_keys"))
	var cur_mode: String = str(mp.get("connection_mode")) if mp != null else "lan"
	var sel_idx := 0
	if has_cloud:
		_net_mode_opt.add_item("GD-SYNC CLOUD" if is_en else "GD-SYNC ОНЛАЙН")
		_net_mode_opt.set_item_metadata(_net_mode_opt.item_count - 1, "online")
		if cur_mode == "online":
			sel_idx = _net_mode_opt.item_count - 1
	_net_mode_opt.add_item("WSS RELAY SERVER" if is_en else "WSS РЕЛЕЙ-СЕРВЕР")
	_net_mode_opt.set_item_metadata(_net_mode_opt.item_count - 1, "relay")
	if cur_mode == "relay":
		sel_idx = _net_mode_opt.item_count - 1
	_net_mode_opt.add_item("LOCAL WI-FI (LAN)" if is_en else "ЛОКАЛЬНИЙ WI-FI (LAN)")
	_net_mode_opt.set_item_metadata(_net_mode_opt.item_count - 1, "lan")
	if cur_mode == "lan":
		sel_idx = _net_mode_opt.item_count - 1
	_net_mode_opt.selected = sel_idx
	_net_mode_opt.item_selected.connect(func(_i: int) -> void: _sync_relay_row_vis())
	row1.add_child(_net_mode_opt)

	_connect_btn = _mk_btn("CONNECT" if is_en else "ПІДКЛЮЧИТИСЯ", "primary", 340)
	_connect_btn.pressed.connect(_on_connect_pressed)
	row1.add_child(_connect_btn)

	# WSS Relay URL row
	_relay_row = HBoxContainer.new()
	_relay_row.add_theme_constant_override("separation", 16)
	conn_v.add_child(_relay_row)
	var rlbl := _mk_lbl("WSS URL:", 24, VoltThemeScript.STONE_DIM)
	rlbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_relay_row.add_child(rlbl)
	_relay_url_edit = _field()
	_relay_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_relay_url_edit.text = str(mp.get("relay_url")) if mp != null else WsRelayClientScript.DEFAULT_RELAY_URL
	_relay_url_edit.placeholder_text = "wss://your-relay.example.com"
	_relay_row.add_child(_relay_url_edit)
	_sync_relay_row_vis()

	# Active Workshop DW1 design sync badge
	_design_badge_lbl = _mk_lbl("", 22, Color(0.45, 0.92, 0.78))
	_design_badge_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_design_badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	conn_v.add_child(_design_badge_lbl)
	_refresh_design_badge()

	_err_lbl = _mk_lbl("", 24, Color(1.0, 0.45, 0.42))
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_err_lbl.visible = false
	conn_v.add_child(_err_lbl)

	# Lobby view (create / join / public list)
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 16)
	root.add_child(_lobby_box)

	var create_panel := _styled_panel(Color(0.04, 0.045, 0.055, 0.9), VoltThemeScript.BORDER, 10)
	_lobby_box.add_child(create_panel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 16)
	create_panel.add_child(cv)
	cv.add_child(_mk_lbl("CREATE ROOM" if is_en else "СТВОРИТИ КІМНАТУ", 28, VoltThemeScript.YELLOW))

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 16)
	cv.add_child(opt_row)

	_map_opt = _option()
	for mid in MAP_IDS:
		_map_opt.add_item(MapRegistryScript.get_label(mid, is_en))
	opt_row.add_child(_map_opt)
	if FullVersion.enabled:
		_map_opt.select(MAP_IDS.find("ruins"))
		_map_opt.item_selected.connect(func(i: int):
			if not FullVersion.allows(MapRegistryScript.get_unlock_id(MAP_IDS[i])):
				_map_opt.select(MAP_IDS.find("ruins"))
				FullVersion.show_offer()
		)

	_mode_opt = _option()
	for mode_id in MODE_IDS:
		var lbl: String = str(mp.call("get_mode_label", mode_id, is_en)) if (mp != null and mp.has_method("get_mode_label")) else mode_id.to_upper()
		_mode_opt.add_item(lbl)
	opt_row.add_child(_mode_opt)

	var create_btn := _mk_btn("CREATE" if is_en else "СТВОРИТИ", "primary", 280)
	create_btn.pressed.connect(_on_create_pressed)
	opt_row.add_child(create_btn)

	# Join by code
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 16)
	_lobby_box.add_child(join_row)

	_code_edit = _field()
	_code_edit.placeholder_text = "ROOM CODE (e.g. K7P2)" if is_en else "КОД КІМНАТИ (напр. K7P2)"
	_code_edit.max_length = 26
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_code_edit)
	_sync_relay_row_vis()

	var join_btn := _mk_btn("JOIN BY CODE" if is_en else "УВІЙТИ ЗА КОДОМ", "secondary", 380)
	join_btn.pressed.connect(_on_join_pressed)
	join_row.add_child(join_btn)

	var refresh_btn := _mk_btn("↻", "secondary")
	refresh_btn.add_theme_font_size_override("font_size", 48)
	refresh_btn.pressed.connect(func() -> void:
		if mp != null:
			mp.call("request_room_list")
	)
	join_row.add_child(refresh_btn)

	_rooms_list_box = VBoxContainer.new()
	_rooms_list_box.add_theme_constant_override("separation", 6)
	_lobby_box.add_child(_rooms_list_box)

	# Active Room view
	_room_box = VBoxContainer.new()
	_room_box.add_theme_constant_override("separation", 16)
	_room_box.visible = false
	root.add_child(_room_box)

	var room_card := _styled_panel(Color(0.06, 0.07, 0.05, 0.95), VoltThemeScript.YELLOW, 12)
	_room_box.add_child(room_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 16)
	room_card.add_child(rv)

	_room_code_lbl = _mk_lbl("ROOM: ----", 32, VoltThemeScript.YELLOW)
	_room_code_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_room_code_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_room_code_lbl)

	_room_players_lbl = _mk_lbl("", 26, VoltThemeScript.STONE)
	_room_players_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_room_players_lbl)

	var room_btns := HBoxContainer.new()
	room_btns.add_theme_constant_override("separation", 16)
	rv.add_child(room_btns)

	_start_match_btn = _mk_btn("START FLIGHT" if is_en else "ПОЧАТИ ВИЛІТ", "primary")
	_start_match_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_match_btn.pressed.connect(_on_start_match_pressed)
	room_btns.add_child(_start_match_btn)

	var leave_btn := _mk_btn("LEAVE ROOM" if is_en else "ВИЙТИ З КІМНАТИ", "secondary", 380)
	leave_btn.pressed.connect(func() -> void:
		if mp != null:
			mp.call("leave_room")
	)
	room_btns.add_child(leave_btn)


func _sync_relay_row_vis() -> void:
	if _relay_row != null:
		_relay_row.visible = (_selected_net_mode() == "relay")
	if _code_edit != null:
		_code_edit.placeholder_text = ("CODE or K7P2@192.168.1.5" if _is_en() else "КОД або K7P2@192.168.1.5") \
				if _selected_net_mode() == "lan" else ("ROOM CODE" if _is_en() else "КОД КІМНАТИ")


func _refresh_design_badge() -> void:
	if _design_badge_lbl == null:
		return
	var is_en := _is_en()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	var dc: String = ""
	if mp != null and mp.has_method("get_local_design_code"):
		dc = str(mp.call("get_local_design_code", Global.drone_preset))
	if not dc.is_empty():
		var short_dc := dc.left(20) + "…" + dc.right(5) if dc.length() > 28 else dc
		_design_badge_lbl.text = ("WORKSHOP SYNC: %s (visible to peers)" if is_en
				else "СИНХРОНІЗАЦІЯ WORKSHOP: %s (видно іншим)") % short_dc
		_design_badge_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.78))
	else:
		_design_badge_lbl.text = "WORKSHOP SYNC: FACTORY STOCK (customize in Workshop to share DW1)" if is_en \
				else "СИНХРОНІЗАЦІЯ WORKSHOP: ЗАВОДСЬКИЙ (налаштуйте в Майстерні для DW1)"
		_design_badge_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)


func _on_connect_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	if bool(mp.call("is_connected_to_server")) or bool(mp.call("is_connecting_to_server")):
		mp.call("disconnect_from_server", true)
		return
	var mode: String = _selected_net_mode()
	var rurl: String = _relay_url_edit.text if _relay_url_edit != null else ""
	mp.call("save_prefs", _callsign_edit.text, mode, rurl)
	mp.call("connect_to_server")


func _on_create_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	var rurl: String = _relay_url_edit.text if _relay_url_edit != null else ""
	mp.call("save_prefs", _callsign_edit.text, _selected_net_mode(), rurl)
	var mid: String = MAP_IDS[clampi(_map_opt.selected, 0, MAP_IDS.size() - 1)]
	var mode: String = MODE_IDS[clampi(_mode_opt.selected, 0, MODE_IDS.size() - 1)]
	mp.call("create_room", mid, mode, true)


func _on_join_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	var rurl: String = _relay_url_edit.text if _relay_url_edit != null else ""
	mp.call("save_prefs", _callsign_edit.text, _selected_net_mode(), rurl)
	mp.call("join_room", _code_edit.text)


func _on_start_match_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	var room: Dictionary = mp.get("current_room")
	mp.call("start_match", room.get("map_id", "ruins"), room.get("mode_id", "freestyle"))


func _on_connection_changed(_connected: bool, _status_text: String) -> void:
	if not _connected:
		for child in _rooms_list_box.get_children():
			child.queue_free()
	_refresh_state()


func _on_room_updated(_room: Dictionary) -> void:
	_refresh_state()


func _on_rooms_listed(rooms: Array) -> void:
	for c in _rooms_list_box.get_children():
		c.queue_free()
	var is_en := _is_en()
	if rooms.is_empty():
		_rooms_list_box.add_child(_mk_lbl(
			"No open public rooms yet — create one!" if is_en else "Відкритих кімнат ще немає — створіть першу!",
			24, VoltThemeScript.STONE_DIM))
		return
	for raw in rooms:
		if not (raw is Dictionary):
			continue
		var r: Dictionary = raw as Dictionary
		var code: String = str(r.get("code", ""))
		var mid: String = str(r.get("map_id", "airport"))
		var mode_id: String = str(r.get("mode_id", "freestyle"))
		var cnt: int = int(r.get("player_count", 0))
		if cnt <= 0:
			var pl: Variant = r.get("players", [])
			cnt = (pl as Array).size() if pl is Array else 1
		var max_p: int = int(r.get("max_players", 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var info := _mk_lbl("%s  •  %s  •  %s  (%d/%d)" % [code, mid.to_upper(), mode_id.to_upper(), cnt, max_p], 24, VoltThemeScript.STONE)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(info)
		var btn := _mk_btn("JOIN" if is_en else "УВІЙТИ", "secondary", 200)
		btn.pressed.connect(func() -> void:
			var mp: Node = get_node_or_null("/root/MultiplayerManager")
			if mp != null:
				mp.call("join_room", code)
		)
		row.add_child(btn)
		_rooms_list_box.add_child(row)


func _on_error_received(msg: String) -> void:
	_err_lbl.text = msg
	_err_lbl.visible = not msg.is_empty()


func _refresh_state() -> void:
	var is_en := _is_en()
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	var conn: bool = bool(mp.call("is_connected_to_server"))
	var connecting: bool = bool(mp.call("is_connecting_to_server"))
	var in_room: bool = bool(mp.call("is_in_room"))
	var is_host: bool = bool(mp.call("is_room_host"))
	var net_mode := str(mp.get("connection_mode"))

	if conn:
		if net_mode == "lan":
			_status_lbl.text = "● LAN"
		elif net_mode == "relay":
			_status_lbl.text = "● WSS RELAY"
		else:
			_status_lbl.text = "● CLOUD"
		_status_lbl.add_theme_color_override("font_color", Color(0.35, 0.92, 0.55))
		_connect_btn.text = "DISCONNECT" if is_en else "ВІДКЛЮЧИТИСЯ"
		_net_mode_opt.disabled = true
		if _relay_url_edit != null:
			_relay_url_edit.editable = false
	elif connecting:
		var live_st := str(mp.get("last_status"))
		_status_lbl.text = ("◌ " + live_st.to_upper()) if not live_st.is_empty() else ("◌ CONNECTING..." if is_en else "◌ ПІДКЛЮЧЕННЯ...")
		_status_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		_connect_btn.text = "CANCEL" if is_en else "СКАСУВАТИ"
		_net_mode_opt.disabled = true
		if _relay_url_edit != null:
			_relay_url_edit.editable = false
	else:
		_status_lbl.text = "● OFFLINE"
		_status_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		_connect_btn.text = "CONNECT" if is_en else "ПІДКЛЮЧИТИСЯ"
		_net_mode_opt.disabled = false
		if _relay_url_edit != null:
			_relay_url_edit.editable = true

	_refresh_design_badge()
	_lobby_box.visible = not in_room
	_room_box.visible = in_room

	if in_room:
		var room: Dictionary = mp.get("current_room") as Dictionary
		var code: String = str(room.get("code", "----"))
		var rmode := str(room.get("mode_id", "freestyle"))
		var mode_lbl: String = str(mp.call("get_mode_label", rmode, is_en)) if mp.has_method("get_mode_label") else rmode
		var map_label := MapRegistryScript.get_label(str(room.get("map_id", "ruins")), is_en)
		_room_code_lbl.text = ("ROOM %s  ·  %s  ·  %s" if is_en else "КІМНАТА %s  ·  %s  ·  %s") % [code, map_label, mode_lbl]
		if net_mode == "lan" and is_host:
			var port := GDSync.local_lobby_port()
			for ip in IP.get_local_addresses():
				if ip.begins_with("192.168.") or ip.begins_with("10.") or (ip.begins_with("172.") and int(ip.get_slice(".", 1)) in range(16, 32)):
					_room_code_lbl.text += "\nLAN  %s@%s%s" % [code, ip, "" if port == 42400 else ":" + str(port)]
		var lines: Array[String] = []
		var players: Variant = room.get("players", [])
		if players is Array:
			for p_raw in (players as Array):
				if p_raw is Dictionary:
					var pd: Dictionary = p_raw as Dictionary
					var tag: String = " [HOST]" if pd.get("is_host") == true else ""
					var dw_tag: String = " [DW1★]" if not str(pd.get("design_code", "")).is_empty() else ""
					lines.append("• %s%s%s" % [str(pd.get("name", "PILOT")), tag, dw_tag])
		_room_players_lbl.text = "\n".join(lines)
		_start_match_btn.disabled = not is_host
		_start_match_btn.text = ("START FLIGHT" if is_en else "ПОЧАТИ ВИЛІТ") if is_host \
				else ("HOST STARTS THE FLIGHT" if is_en else "ВИЛІТ ЗАПУСКАЄ ХОСТ")
