class_name CreatorHub
extends Control

## Self-contained VoltTheme Creator Hub Modal (Update 3 — Phase 3.3).
## Includes:
##   1. Weekly Showcase («Вітрина тижня») — 6 curated tracks & tactical missions across the 4 authored maps
##   2. Share Code Import (`SH-TRK-...` / `SH-MSN-...`) with live CRC16 validation preview
##   3. My Creations library + one-click launch into the 3D In-Game Track & Mission Editor

signal closed()

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const CodecScript := preload("res://scripts/creator/creator_item_codec.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

const MAP_IDS: Array[String] = ["ruins", "airport", "lis_forest_freestyle", "oilrig"]

var _tab_showcase_btn: Button = null
var _tab_import_btn: Button = null
var _tab_library_btn: Button = null

var _showcase_box: VBoxContainer = null
var _import_box: VBoxContainer = null
var _library_box: VBoxContainer = null
var _library_list: VBoxContainer = null

var _import_edit: TextEdit = null
var _import_preview_lbl: Label = null
var _import_play_btn: Button = null
var _import_save_btn: Button = null
var _editor_map_opt: OptionButton = null
var _status_lbl: Label = null

var _validated_import: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 95
	_build_ui()
	_show_tab("showcase")


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _styled_panel(bg: Color, border: Color, radius: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	return p


func _mk_btn(txt: String, variant: String = "ghost", min_h: int = 36) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_override("font", VoltThemeScript.font_mono())
	b.add_theme_font_size_override("font_size", 12)
	VoltThemeScript.apply_button_variant(b, variant, 8, 12, 4)
	return b


func _mk_lbl(txt: String, sz: int = 13, col: Color = VoltThemeScript.STONE) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", VoltThemeScript.font_ui())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _build_ui() -> void:
	var is_en := _is_en()

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.025, 0.035, 0.86)
	add_child(dimmer)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var vp := get_viewport_rect().size
	var card_w := minf(760.0, maxf(540.0, vp.x - 64.0))
	var card_h := minf(520.0, maxf(380.0, vp.y - 64.0))

	var card := _styled_panel(Color(0.055, 0.062, 0.075, 0.98), VoltThemeScript.BORDER_STRONG, 16)
	card.custom_minimum_size = Vector2(card_w, card_h)
	center.add_child(card)

	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", 10)
	card.add_child(outer)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	outer.add_child(hdr)

	var title := _mk_lbl("CREATOR HUB · TRACKS & MISSIONS" if is_en else "CREATOR HUB · ТРАСИ ТА МІСІЇ", 18, VoltThemeScript.YELLOW)
	title.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	_status_lbl = _mk_lbl("", 11, Color(0.40, 0.95, 0.72))
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	hdr.add_child(_status_lbl)

	var close_btn := _mk_btn("✕", "ghost", 34)
	close_btn.custom_minimum_size = Vector2(38, 34)
	close_btn.pressed.connect(func() -> void:
		closed.emit()
		queue_free()
	)
	hdr.add_child(close_btn)

	# Tabs + Launch 3D Editor strip
	var tabs_row := HBoxContainer.new()
	tabs_row.add_theme_constant_override("separation", 8)
	outer.add_child(tabs_row)

	_tab_showcase_btn = _mk_btn("★ WEEKLY SHOWCASE" if is_en else "★ ВІТРИНА ТИЖНЯ", "primary", 36)
	_tab_showcase_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_showcase_btn.pressed.connect(func() -> void: _show_tab("showcase"))
	tabs_row.add_child(_tab_showcase_btn)

	_tab_import_btn = _mk_btn("IMPORT CODE" if is_en else "ІМПОРТ КОДУ", "ghost", 36)
	_tab_import_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_import_btn.pressed.connect(func() -> void: _show_tab("import"))
	tabs_row.add_child(_tab_import_btn)

	_tab_library_btn = _mk_btn("MY CREATIONS" if is_en else "МОЇ ПРОЄКТИ", "ghost", 36)
	_tab_library_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_library_btn.pressed.connect(func() -> void: _show_tab("library"))
	tabs_row.add_child(_tab_library_btn)

	# Scroll body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	# 1. Showcase tab
	_showcase_box = VBoxContainer.new()
	_showcase_box.add_theme_constant_override("separation", 8)
	body.add_child(_showcase_box)
	_populate_showcase()

	# 2. Import tab
	_import_box = VBoxContainer.new()
	_import_box.add_theme_constant_override("separation", 8)
	_import_box.visible = false
	body.add_child(_import_box)
	_build_import_tab()

	# 3. Library tab
	_library_box = VBoxContainer.new()
	_library_box.add_theme_constant_override("separation", 8)
	_library_box.visible = false
	body.add_child(_library_box)
	_build_library_tab()

	# Footer: Quick launch 3D Editor on any active map
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	outer.add_child(foot)

	foot.add_child(_mk_lbl("3D EDITOR MAP:" if is_en else "КАРТА ДЛЯ 3D-РЕДАКТОРА:", 12, VoltThemeScript.STONE_DIM))
	_editor_map_opt = OptionButton.new()
	_editor_map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_map_opt.custom_minimum_size = Vector2(0, 36)
	for mid in MAP_IDS:
		_editor_map_opt.add_item(MapRegistryScript.get_label(mid, is_en))
	foot.add_child(_editor_map_opt)

	var launch_ed_btn := _mk_btn("+ OPEN 3D EDITOR" if is_en else "+ ВІДКРИТИ 3D-РЕДАКТОР", "primary", 38)
	launch_ed_btn.custom_minimum_size = Vector2(210, 38)
	launch_ed_btn.pressed.connect(_on_launch_editor_pressed)
	foot.add_child(launch_ed_btn)


func _show_tab(tab_id: String) -> void:
	_showcase_box.visible = (tab_id == "showcase")
	_import_box.visible = (tab_id == "import")
	_library_box.visible = (tab_id == "library")
	VoltThemeScript.apply_button_variant(_tab_showcase_btn, "primary" if tab_id == "showcase" else "ghost", 8, 12, 4)
	VoltThemeScript.apply_button_variant(_tab_import_btn, "primary" if tab_id == "import" else "ghost", 8, 12, 4)
	VoltThemeScript.apply_button_variant(_tab_library_btn, "primary" if tab_id == "library" else "ghost", 8, 12, 4)
	if tab_id == "library":
		_refresh_library_list()


func _populate_showcase() -> void:
	var is_en := _is_en()
	var items := CodecScript.get_weekly_showcase()
	for sp in items:
		var card := _styled_panel(Color(0.04, 0.045, 0.058, 0.94), VoltThemeScript.BORDER, 10)
		_showcase_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		row.add_child(info)

		var badge_txt := str(sp.get("badge_en" if is_en else "badge_ua", ""))
		var kind_tag := "MISSION" if str(sp.get("kind", "track")) == "mission" else "TRACK"
		var map_lbl := MapRegistryScript.get_label(str(sp.get("map", "ruins")), is_en)
		var b_lbl := _mk_lbl("[%s]  •  %s  •  %s  (%d obj)" % [badge_txt, kind_tag, map_lbl, int(sp.get("item_count", 0))], 11, Color(0.32, 0.92, 1.0))
		b_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
		info.add_child(b_lbl)

		var t_lbl := _mk_lbl("%s  —  by %s" % [str(sp.get("title", "")), str(sp.get("author", ""))], 14, VoltThemeScript.YELLOW)
		t_lbl.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
		info.add_child(t_lbl)

		var d_lbl := _mk_lbl(str(sp.get("desc_en" if is_en else "desc_ua", "")), 12, VoltThemeScript.STONE)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(d_lbl)

		var btns := VBoxContainer.new()
		btns.add_theme_constant_override("separation", 6)
		row.add_child(btns)

		var code: String = str(sp.get("code", ""))
		var creation_dict: Dictionary = sp.get("creation", {}) as Dictionary

		var play_btn := _mk_btn("▶ PLAY" if is_en else "▶ ГРАТИ", "primary", 32)
		play_btn.custom_minimum_size = Vector2(104, 32)
		play_btn.pressed.connect(func() -> void: _launch_creation(creation_dict, false))
		btns.add_child(play_btn)

		var copy_btn := _mk_btn("COPY CODE" if is_en else "КОПІЮВАТИ", "ghost", 28)
		copy_btn.custom_minimum_size = Vector2(104, 28)
		copy_btn.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(code)
			_status_lbl.text = "CODE COPIED ✓" if is_en else "КОД СКОПІЙОВАНО ✓"
		)
		btns.add_child(copy_btn)


func _build_import_tab() -> void:
	var is_en := _is_en()
	_import_box.add_child(_mk_lbl(
		"Paste a verified Sky Horizon track (SH-TRK-...) or mission (SH-MSN-...) share code:" if is_en
		else "Вставте код траси (SH-TRK-...) або тактичної місії (SH-MSN-...) із перевіркою CRC16:",
		13, VoltThemeScript.STONE))

	_import_edit = TextEdit.new()
	_import_edit.custom_minimum_size = Vector2(0, 88)
	_import_edit.placeholder_text = "SH-TRK-...-XXXX  or  SH-MSN-...-XXXX"
	_import_edit.text_changed.connect(_validate_import_text)
	_import_box.add_child(_import_edit)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_import_box.add_child(row)

	var paste_btn := _mk_btn("PASTE CLIPBOARD" if is_en else "ВСТАВИТИ З БУФЕРА", "ghost", 36)
	paste_btn.pressed.connect(func() -> void:
		_import_edit.text = DisplayServer.clipboard_get()
		_validate_import_text()
	)
	row.add_child(paste_btn)

	_import_save_btn = _mk_btn("SAVE TO LIBRARY" if is_en else "ЗБЕРЕГТИ", "secondary", 36)
	_import_save_btn.disabled = true
	_import_save_btn.pressed.connect(func() -> void:
		if not _validated_import.is_empty():
			CodecScript.save_to_library(_validated_import)
			_status_lbl.text = "SAVED TO LIBRARY ✓" if is_en else "ЗБЕРЕЖЕНО В БІБЛІОТЕКУ ✓"
	)
	row.add_child(_import_save_btn)

	_import_play_btn = _mk_btn("▶ PLAY NOW" if is_en else "▶ ЗАПУСТИТИ", "primary", 36)
	_import_play_btn.disabled = true
	_import_play_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_import_play_btn.pressed.connect(func() -> void:
		if not _validated_import.is_empty():
			_launch_creation(_validated_import, false)
	)
	row.add_child(_import_play_btn)

	_import_preview_lbl = _mk_lbl("", 12, VoltThemeScript.STONE_DIM)
	_import_preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_import_box.add_child(_import_preview_lbl)


func _validate_import_text() -> void:
	var is_en := _is_en()
	var res := CodecScript.decode(_import_edit.text)
	if res.get("ok") == true:
		_validated_import = res["data"] as Dictionary
		var map_lbl := MapRegistryScript.get_label(str(_validated_import.get("map", "ruins")), is_en)
		_import_preview_lbl.text = ("✓ CRC16 OK · %s (%s) · Map: %s · Objects: %d · Author: %s" if is_en
				else "✓ CRC16 OK · %s (%s) · Карта: %s · Об'єктів: %d · Автор: %s") % [
			str(_validated_import.get("title", "")),
			str(_validated_import.get("kind", "track")).to_upper(),
			map_lbl,
			(_validated_import.get("items", []) as Array).size(),
			str(_validated_import.get("author", "PILOT")),
		]
		_import_preview_lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.58))
		_import_play_btn.disabled = false
		_import_save_btn.disabled = false
	else:
		_validated_import = {}
		_import_preview_lbl.text = str(res.get("error_en" if is_en else "error_ua", "Invalid code"))
		_import_preview_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.42))
		_import_play_btn.disabled = true
		_import_save_btn.disabled = true


func _build_library_tab() -> void:
	_library_list = VBoxContainer.new()
	_library_list.add_theme_constant_override("separation", 6)
	_library_box.add_child(_library_list)


func _refresh_library_list() -> void:
	for ch in _library_list.get_children():
		ch.queue_free()
	var is_en := _is_en()
	var lib := CodecScript.load_library()
	if lib.is_empty():
		_library_list.add_child(_mk_lbl(
			"No saved creations yet. Open the 3D Editor below or import a share code!" if is_en
			else "Збережених трас і місій ще немає. Відкрийте 3D-редактор нижче або імпортуйте код!",
			12, VoltThemeScript.STONE_DIM))
		return
	for raw in lib:
		if not (raw is Dictionary):
			continue
		var entry := raw as Dictionary
		var code := str(entry.get("code", ""))
		var card := _styled_panel(Color(0.04, 0.045, 0.058, 0.94), VoltThemeScript.BORDER, 10)
		_library_list.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var lbl := _mk_lbl("%s  [%s · %s · %d obj]" % [
			str(entry.get("title", "CUSTOM")),
			str(entry.get("kind", "track")).to_upper(),
			MapRegistryScript.get_label(str(entry.get("map", "ruins")), is_en),
			int(entry.get("item_count", 0)),
		], 13, VoltThemeScript.STONE)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var play_b := _mk_btn("▶", "primary", 32)
		play_b.custom_minimum_size = Vector2(42, 32)
		play_b.pressed.connect(func() -> void:
			var d := CodecScript.decode(code)
			if d.get("ok") == true:
				_launch_creation(d["data"] as Dictionary, false)
		)
		row.add_child(play_b)

		var ed_b := _mk_btn("EDIT" if is_en else "РЕД.", "ghost", 32)
		ed_b.custom_minimum_size = Vector2(64, 32)
		ed_b.pressed.connect(func() -> void:
			var d := CodecScript.decode(code)
			if d.get("ok") == true:
				_launch_creation(d["data"] as Dictionary, true)
		)
		row.add_child(ed_b)

		var cp_b := _mk_btn("COPY" if is_en else "КОД", "ghost", 32)
		cp_b.custom_minimum_size = Vector2(64, 32)
		cp_b.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(code)
			_status_lbl.text = "COPIED ✓" if is_en else "СКОПІЙОВАНО ✓"
		)
		row.add_child(cp_b)

		var del_b := _mk_btn("✕", "danger", 32)
		del_b.custom_minimum_size = Vector2(36, 32)
		del_b.pressed.connect(func() -> void:
			CodecScript.delete_from_library(code)
			_refresh_library_list()
		)
		row.add_child(del_b)


func _on_launch_editor_pressed() -> void:
	var mid := MAP_IDS[clampi(_editor_map_opt.selected, 0, MAP_IDS.size() - 1)]
	_launch_creation({"kind": "track", "map": mid, "title": "NEW TRACK", "items": []}, true)


func _launch_creation(creation: Dictionary, open_in_editor: bool) -> void:
	var canonical_map := MapRegistryScript.normalize_id(str(creation.get("map", "ruins")))
	if not FullVersion.allows(MapRegistryScript.get_unlock_id(canonical_map)):
		FullVersion.show_offer()
		return
	Global.pending_creator_content = creation.duplicate(true)
	Global.pending_creator_editor = open_in_editor
	Global.pending_acro_academy = false
	var is_mission := str(creation.get("kind", "track")) == "mission"
	Global.play_mode = Global.PlayMode.COMBAT if (is_mission and not open_in_editor and MapRegistryScript.supports_combat(canonical_map)) else Global.PlayMode.TRAINING
	Global.special_mission = 0
	Global.combat_training = false
	Global.chain_briefing_pending = false
	var scene_path := MapRegistryScript.get_scene_path(canonical_map)
	var tree := get_tree()
	if tree != null:
		tree.paused = false
		var sl := get_node_or_null("/root/SceneLoader")
		if sl != null and sl.has_method("start_level_load"):
			sl.call("start_level_load", scene_path, canonical_map, Global.play_mode,
					Global.combat_mission, Global.get_difficulty_name(), false)
		else:
			tree.call_deferred("change_scene_to_file", scene_path)
	queue_free()
