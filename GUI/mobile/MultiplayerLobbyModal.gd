class_name MultiplayerLobbyModal
extends Control

## Self-contained VoltTheme online lobby modal for MobileMenu (iOS + PC).
## Powered by GD-Sync (Global Cloud relays + Local LAN Wi-Fi mode).

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

var _status_lbl: Label = null
var _err_lbl: Label = null
var _callsign_edit: LineEdit = null
var _net_mode_opt: OptionButton = null
var _connect_btn: Button = null

var _lobby_box: VBoxContainer = null
var _room_box: VBoxContainer = null
var _code_edit: LineEdit = null
var _map_opt: OptionButton = null
var _mode_opt: OptionButton = null
var _rooms_list_box: VBoxContainer = null

var _room_code_lbl: Label = null
var _room_players_lbl: Label = null
var _start_match_btn: Button = null

const MAP_IDS: Array[String] = ["ruins", "airport", "lis_forest_freestyle", "oilrig", "mountain_dam"]
const MODE_IDS: Array[String] = ["freestyle", "race", "combat"]
const NET_MODES: Array[String] = ["online", "lan"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 95
	_build_ui()
	_connect_signals()
	_refresh_state()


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
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _mk_btn(txt: String, variant: String = "ghost", min_h: int = 40) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_override("font", VoltThemeScript.font_mono())
	b.add_theme_font_size_override("font_size", 13)
	VoltThemeScript.apply_button_variant(b, variant, 10, 14, 6)
	return b


func _mk_lbl(txt: String, sz: int = 13, col: Color = VoltThemeScript.STONE) -> Label:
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
	card.custom_minimum_size = Vector2(640, 420)
	center.add_child(card)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(612, 396)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	scroll.add_child(root)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root.add_child(hdr)

	var has_cloud: bool = mp != null and bool(mp.call("has_cloud_keys"))
	var title_txt := ("ONLINE MULTIPLAYER" if is_en else "ОНЛАЙН-МУЛЬТИПЛЕЄР") if has_cloud \
			else ("LOCAL MULTIPLAYER (WI-FI)" if is_en else "МУЛЬТИПЛЕЄР (ЛОКАЛЬНИЙ WI-FI)")
	var title := _mk_lbl(title_txt, 18, VoltThemeScript.YELLOW)
	title.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_status_lbl = _mk_lbl("OFFLINE", 12, VoltThemeScript.STONE_DIM)
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	hdr.add_child(_status_lbl)

	var close_btn := _mk_btn("✕", "ghost", 34)
	close_btn.custom_minimum_size = Vector2(40, 34)
	close_btn.pressed.connect(func() -> void: queue_free())
	hdr.add_child(close_btn)

	# Connection bar
	var conn_box := _styled_panel(Color(0.04, 0.045, 0.055, 0.9), VoltThemeScript.BORDER, 10)
	root.add_child(conn_box)
	var conn_v := VBoxContainer.new()
	conn_v.add_theme_constant_override("separation", 8)
	conn_box.add_child(conn_v)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	conn_v.add_child(row1)

	_callsign_edit = LineEdit.new()
	_callsign_edit.placeholder_text = "Callsign" if is_en else "Позивний"
	_callsign_edit.text = str(mp.get("callsign")) if mp != null else "PILOT"
	_callsign_edit.custom_minimum_size = Vector2(165, 36)
	row1.add_child(_callsign_edit)

	_net_mode_opt = OptionButton.new()
	_net_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_net_mode_opt.custom_minimum_size = Vector2(200, 36)
	var cur_mode: String = str(mp.get("connection_mode")) if mp != null else "lan"
	if has_cloud:
		_net_mode_opt.add_item("GLOBAL CLOUD" if is_en else "ОНЛАЙН-СЕРВЕР")
		_net_mode_opt.set_item_metadata(0, "online")
		_net_mode_opt.add_item("LOCAL WI-FI (LAN)" if is_en else "ЛОКАЛЬНИЙ WI-FI (LAN)")
		_net_mode_opt.set_item_metadata(1, "lan")
		_net_mode_opt.selected = 1 if cur_mode == "lan" else 0
	else:
		_net_mode_opt.add_item("LOCAL WI-FI (LAN)" if is_en else "ЛОКАЛЬНИЙ WI-FI (LAN)")
		_net_mode_opt.set_item_metadata(0, "lan")
		_net_mode_opt.selected = 0
	row1.add_child(_net_mode_opt)

	_connect_btn = _mk_btn("CONNECT" if is_en else "ПІДКЛЮЧИТИСЯ", "primary", 36)
	_connect_btn.custom_minimum_size = Vector2(142, 36)
	_connect_btn.pressed.connect(_on_connect_pressed)
	row1.add_child(_connect_btn)

	_err_lbl = _mk_lbl("", 12, Color(1.0, 0.45, 0.42))
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_err_lbl.visible = false
	conn_v.add_child(_err_lbl)

	# Lobby view (create / join / public list)
	_lobby_box = VBoxContainer.new()
	_lobby_box.add_theme_constant_override("separation", 10)
	root.add_child(_lobby_box)

	var create_panel := _styled_panel(Color(0.04, 0.045, 0.055, 0.9), VoltThemeScript.BORDER, 10)
	_lobby_box.add_child(create_panel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	create_panel.add_child(cv)
	cv.add_child(_mk_lbl("CREATE ROOM" if is_en else "СТВОРИТИ КІМНАТУ", 13, VoltThemeScript.YELLOW))

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 8)
	cv.add_child(opt_row)

	_map_opt = OptionButton.new()
	_map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_opt.custom_minimum_size = Vector2(0, 36)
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

	_mode_opt = OptionButton.new()
	_mode_opt.custom_minimum_size = Vector2(145, 36)
	_mode_opt.add_item("FREESTYLE" if is_en else "ФРІСТАЙЛ")
	_mode_opt.add_item("RACE" if is_en else "ПЕРЕГОНИ")
	_mode_opt.add_item("COMBAT" if is_en else "БОЙОВИЙ")
	opt_row.add_child(_mode_opt)

	var create_btn := _mk_btn("CREATE" if is_en else "СТВОРИТИ", "primary", 36)
	create_btn.custom_minimum_size = Vector2(126, 36)
	create_btn.pressed.connect(_on_create_pressed)
	opt_row.add_child(create_btn)

	# Join by code
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_lobby_box.add_child(join_row)

	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "ROOM CODE (e.g. K7P2)" if is_en else "КОД КІМНАТИ (напр. K7P2)"
	_code_edit.max_length = 6
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.custom_minimum_size = Vector2(0, 38)
	join_row.add_child(_code_edit)

	var join_btn := _mk_btn("JOIN BY CODE" if is_en else "УВІЙТИ ЗА КОДОМ", "ghost", 38)
	join_btn.custom_minimum_size = Vector2(165, 38)
	join_btn.pressed.connect(_on_join_pressed)
	join_row.add_child(join_btn)

	var refresh_btn := _mk_btn("↻", "ghost", 38)
	refresh_btn.custom_minimum_size = Vector2(44, 38)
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
	_room_box.add_theme_constant_override("separation", 10)
	_room_box.visible = false
	root.add_child(_room_box)

	var room_card := _styled_panel(Color(0.06, 0.07, 0.05, 0.95), VoltThemeScript.YELLOW, 12)
	_room_box.add_child(room_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	room_card.add_child(rv)

	_room_code_lbl = _mk_lbl("ROOM: ----", 22, VoltThemeScript.YELLOW)
	_room_code_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	rv.add_child(_room_code_lbl)

	_room_players_lbl = _mk_lbl("", 13, VoltThemeScript.STONE)
	_room_players_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_room_players_lbl)

	var room_btns := HBoxContainer.new()
	room_btns.add_theme_constant_override("separation", 10)
	rv.add_child(room_btns)

	_start_match_btn = _mk_btn("START FLIGHT" if is_en else "ПОЧАТИ ВИЛІТ", "primary", 44)
	_start_match_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_match_btn.pressed.connect(_on_start_match_pressed)
	room_btns.add_child(_start_match_btn)

	var leave_btn := _mk_btn("LEAVE ROOM" if is_en else "ВИЙТИ З КІМНАТИ", "ghost", 44)
	leave_btn.custom_minimum_size = Vector2(165, 44)
	leave_btn.pressed.connect(func() -> void:
		if mp != null:
			mp.call("leave_room")
	)
	room_btns.add_child(leave_btn)


func _on_connect_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	if bool(mp.call("is_connected_to_server")) or bool(mp.call("is_connecting_to_server")):
		mp.call("disconnect_from_server", true)
		return
	var mode: String = _selected_net_mode()
	mp.call("save_prefs", _callsign_edit.text, mode)
	mp.call("connect_to_server", mode)


func _on_create_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	mp.call("save_prefs", _callsign_edit.text, _selected_net_mode())
	var mid: String = MAP_IDS[clampi(_map_opt.selected, 0, MAP_IDS.size() - 1)]
	var mode: String = MODE_IDS[clampi(_mode_opt.selected, 0, MODE_IDS.size() - 1)]
	mp.call("create_room", mid, mode, true)


func _on_join_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	_err_lbl.visible = false
	mp.call("save_prefs", _callsign_edit.text, _selected_net_mode())
	mp.call("join_room", _code_edit.text)


func _on_start_match_pressed() -> void:
	var mp: Node = get_node_or_null("/root/MultiplayerManager")
	if mp == null:
		return
	var mid: String = MAP_IDS[clampi(_map_opt.selected, 0, MAP_IDS.size() - 1)]
	var mode: String = MODE_IDS[clampi(_mode_opt.selected, 0, MODE_IDS.size() - 1)]
	mp.call("start_match", mid, mode)


func _on_connection_changed(_connected: bool, _status_text: String) -> void:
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
			12, VoltThemeScript.STONE_DIM))
		return
	for raw in rooms:
		if not (raw is Dictionary):
			continue
		var r: Dictionary = raw as Dictionary
		var code: String = str(r.get("code", ""))
		var mid: String = str(r.get("map_id", "airport"))
		var cnt: int = int(r.get("player_count", 0))
		if cnt <= 0:
			var pl: Variant = r.get("players", [])
			cnt = (pl as Array).size() if pl is Array else 1
		var max_p: int = int(r.get("max_players", 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := _mk_lbl("%s  •  %s  (%d/%d)" % [code, mid.to_upper(), cnt, max_p], 13, VoltThemeScript.STONE)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var btn := _mk_btn("JOIN" if is_en else "УВІЙТИ", "ghost", 32)
		btn.custom_minimum_size = Vector2(90, 32)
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

	if conn:
		var is_lan: bool = str(mp.get("connection_mode")) == "lan"
		_status_lbl.text = "● LAN" if is_lan else "● ONLINE"
		_status_lbl.add_theme_color_override("font_color", Color(0.35, 0.92, 0.55))
		_connect_btn.text = "DISCONNECT" if is_en else "ВІДКЛЮЧИТИСЯ"
		_net_mode_opt.disabled = true
	elif connecting:
		var live_st := str(mp.get("last_status"))
		_status_lbl.text = ("◌ " + live_st.to_upper()) if not live_st.is_empty() else ("◌ CONNECTING..." if is_en else "◌ ПІДКЛЮЧЕННЯ...")
		_status_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		_connect_btn.text = "CANCEL" if is_en else "СКАСУВАТИ"
		_net_mode_opt.disabled = true
	else:
		_status_lbl.text = "● OFFLINE"
		_status_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		_connect_btn.text = "CONNECT" if is_en else "ПІДКЛЮЧИТИСЯ"
		_net_mode_opt.disabled = false

	_lobby_box.visible = not in_room
	_room_box.visible = in_room

	if in_room:
		var room: Dictionary = mp.get("current_room") as Dictionary
		var code: String = str(room.get("code", "----"))
		_room_code_lbl.text = ("ROOM CODE: %s" if is_en else "КОД КІМНАТИ: %s") % code
		var lines: Array[String] = []
		var players: Variant = room.get("players", [])
		if players is Array:
			for p_raw in (players as Array):
				if p_raw is Dictionary:
					var pd: Dictionary = p_raw as Dictionary
					var tag: String = " [HOST]" if bool(pd.get("is_host", false)) else ""
					lines.append("• %s%s" % [str(pd.get("name", "PILOT")), tag])
		_room_players_lbl.text = "\n".join(lines)
		_start_match_btn.disabled = not is_host
		_start_match_btn.text = ("START FLIGHT" if is_en else "ПОЧАТИ ВИЛІТ") if is_host \
				else ("WAITING FOR HOST..." if is_en else "ОЧІКУВАННЯ ХОСТА...")
