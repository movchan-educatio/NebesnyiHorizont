class_name DroneWorkshop
extends Control

## Main DRONE WORKSHOP scene controller.
## Stage 2 delivers the complete interactive 3D studio, camera controls,
## 5 lighting modes, semantic 3D part clicking/autofocus/inspection,
## real drone specs & camera tilt preview, drone fleet browser,
## Test Flight launch, and responsive desktop/mobile layout with SafeMargins.

const MAIN_MENU_SCENE := "res://GUI/MainMenu.tscn"
const MOBILE_MENU_SCENE := "res://GUI/mobile/MobileMenu.tscn"
const TEST_FLIGHT_SCENES := {
	"oilrig": "res://sceneries/OilRigLevel.tscn",
	"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
	"airport": "res://sceneries/AirportLevel.tscn",
	"ruins": "res://sceneries/RuinsLevel.tscn",
}

const SafeMargins = preload("res://GUI/mobile/SafeMargins.gd")
const LocScript = preload("res://scripts/util/localization_manager.gd")
const WorkshopPreviewScene: PackedScene = preload("res://workshop/scenes/workshop_preview.tscn")
const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const EnvScript = preload("res://workshop/scripts/workshop_environment.gd")
const CamScript = preload("res://workshop/scripts/workshop_camera.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")

const CATEGORIES := [
	{"id": "drones", "icon": "◈", "ua": "МОЇ ДРОНИ", "en": "MY DRONES"},
	{"id": "frame", "icon": "⬡", "ua": "РАМА", "en": "FRAME"},
	{"id": "propellers", "icon": "✣", "ua": "ПРОПЕЛЕРИ", "en": "PROPELLERS"},
	{"id": "motors", "icon": "⚙", "ua": "МОТОРИ", "en": "MOTORS"},
	{"id": "battery", "icon": "▣", "ua": "БАТАРЕЯ", "en": "BATTERY"},
	{"id": "camera", "icon": "◎", "ua": "КАМЕРА", "en": "CAMERA"},
	{"id": "antenna", "icon": "⌁", "ua": "АНТЕНА", "en": "ANTENNA"},
	{"id": "lighting", "icon": "☼", "ua": "ПІДСВІЧУВАННЯ", "en": "LIGHTING"},
	{"id": "accessories", "icon": "❖", "ua": "АКСЕСУАРИ", "en": "ACCESSORIES"},
]

const FILTER_MODES := [
	{"id": "all", "ua": "Усі", "en": "All"},
	{"id": "freestyle", "ua": "Фрістайл", "en": "Freestyle"},
	{"id": "tactical", "ua": "Тактичні", "en": "Tactical"},
]

# State
var _initial_preset: int = 0
var _preview_preset: int = 0
var _active_category: String = "drones"
var _selected_zone: String = ""
var _selected_mesh_name: String = ""
var _drone_filter: String = "all"
var _ui_hidden: bool = false
var _compact_mode: bool = false
var _left_drawer_open: bool = true
var _right_drawer_open: bool = true
var _launching_flight: bool = false

# Core 3D preview node
var _preview: PreviewScript = null

# UI references
var _hud_margin: MarginContainer = null
var _hud_root: VBoxContainer = null
var _restore_ui_btn: Button = null

# Top bar
var _back_btn: Button = null
var _title_lbl: Label = null
var _drone_header_lbl: Label = null
var _dirty_badge: Label = null
var _lighting_buttons: Dictionary = {} # mode_id -> Button
var _toggle_left_btn: Button = null
var _toggle_right_btn: Button = null
var _quality_lbl: Label = null
var _lang_btn: Button = null
var _hide_ui_btn: Button = null

# Left rail
var _left_panel: PanelContainer = null
var _category_buttons: Dictionary = {} # cat_id -> Button
var _category_badges: Dictionary = {}  # cat_id -> Label

# Center overlays
var _focus_pill: PanelContainer = null
var _focus_pill_lbl: Label = null
var _hint_lbl: Label = null
var _view_buttons: Dictionary = {}     # view_id -> Button
var _auto_rotate_btn: Button = null
var _spin_btn: Button = null
var _reset_cam_btn: Button = null
var _highlight_toggle_btn: Button = null

# Right inspector panel
var _right_panel: PanelContainer = null
var _inspector_vbox: VBoxContainer = null

# Bottom bar
var _bottom_panel: PanelContainer = null
var _filter_buttons: Dictionary = {}
var _drone_strip_scroll: ScrollContainer = null
var _drone_strip_hbox: HBoxContainer = null
var _drone_cards: Dictionary = {}      # preset_idx -> Button
var _cancel_btn: Button = null
var _apply_btn: Button = null
var _test_flight_btn: Button = null
var _status_toast_lbl: Label = null
var _toast_tween: Tween = null


func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_resolve_initial_preset()
	_build_ui()
	_connect_preview_signals()
	_load_preview_drone(_preview_preset, true)
	_apply_responsive_layout()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_refresh_all_texts()


func _resolve_initial_preset() -> void:
	_initial_preset = clampi(Global.drone_preset, 0, maxi(DroneCatalog.count() - 1, 0))
	var requested := int(Global.get("workshop_initial_preset")) if Global.get("workshop_initial_preset") != null else -1
	if requested >= 0 and requested < DroneCatalog.count():
		_preview_preset = requested
		Global.set("workshop_initial_preset", -1)
	else:
		_preview_preset = _initial_preset


func _read_safe_area() -> Dictionary:
	return MenuUI.get_safe_margins(get_viewport_rect().size)


# ==============================================================================
# UI CONSTRUCTION
# ==============================================================================
func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 1. Neutral dark fallback strictly BEHIND the 3D viewport
	var bg := ColorRect.new()
	bg.name = "BackdropFallback"
	bg.color = ThemeTokens.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)

	# 2. Full-bleed interactive 3D studio stage (Forza / Gran Turismo layout)
	_preview = get_node_or_null("WorkshopPreview") as PreviewScript
	if _preview == null:
		_preview = WorkshopPreviewScene.instantiate() as PreviewScript
		_preview.name = "WorkshopPreview"
		add_child(_preview)
	move_child(_preview, 1)
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 3. Safe-area responsive overlay HUD
	_hud_margin = SafeMargins.new(_read_safe_area, Vector4i(14, 10, 14, 10))
	_hud_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_margin)

	_hud_root = VBoxContainer.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.add_theme_constant_override("separation", 8)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_margin.add_child(_hud_root)

	_hud_root.add_child(_build_top_bar())
	_hud_root.add_child(_build_middle_row())
	_hud_root.add_child(_build_bottom_bar())

	# 4. Floating restore button visible only in Fullscreen / Hide UI mode
	_restore_ui_btn = Button.new()
	_restore_ui_btn.name = "RestoreUIButton"
	_restore_ui_btn.visible = false
	_restore_ui_btn.custom_minimum_size = Vector2(168, 40)
	_restore_ui_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_restore_ui_btn.offset_left = -194
	_restore_ui_btn.offset_top = 18
	_restore_ui_btn.offset_right = -18
	_restore_ui_btn.offset_bottom = 58
	ThemeTokens.apply_button(_restore_ui_btn, "selected", 999, 14, 6)
	_restore_ui_btn.pressed.connect(func(): _set_ui_hidden(false))
	add_child(_restore_ui_btn)


func _build_top_bar() -> Control:
	var bar := PanelContainer.new()
	bar.name = "TopBar"
	bar.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 10, 12, 7))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	bar.add_child(h)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.custom_minimum_size = Vector2(104, 36)
	ThemeTokens.apply_button(_back_btn, "default", 8, 12, 6)
	_back_btn.pressed.connect(_on_back_pressed)
	h.add_child(_back_btn)

	# Compact drawer toggles (shown only on narrow screens)
	_toggle_left_btn = Button.new()
	_toggle_left_btn.name = "ToggleLeftPanelButton"
	_toggle_left_btn.text = "☰"
	_toggle_left_btn.custom_minimum_size = Vector2(38, 36)
	_toggle_left_btn.visible = false
	ThemeTokens.apply_button(_toggle_left_btn, "ghost", 8, 8, 6)
	_toggle_left_btn.pressed.connect(func():
		_left_drawer_open = not _left_drawer_open
		_apply_drawer_visibility()
	)
	h.add_child(_toggle_left_btn)

	# Title & active drone readout
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	h.add_child(title_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_box.add_child(title_row)

	_title_lbl = ThemeTokens.make_label("DRONE WORKSHOP", 15, ThemeTokens.TEXT_PRIMARY, "display")
	title_row.add_child(_title_lbl)

	_dirty_badge = ThemeTokens.make_label("", 11, ThemeTokens.ACCENT_ORANGE, "mono")
	title_row.add_child(_dirty_badge)

	_drone_header_lbl = ThemeTokens.make_label("", 12, ThemeTokens.ACCENT_CYAN, "mono")
	title_box.add_child(_drone_header_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(spacer)

	# 5-mode studio lighting switcher
	var light_box := HBoxContainer.new()
	light_box.name = "LightingSwitcher"
	light_box.add_theme_constant_override("separation", 4)
	h.add_child(light_box)

	for mode_id in EnvScript.MODE_ORDER:
		var btn := Button.new()
		btn.name = "LightBtn_" + mode_id
		btn.custom_minimum_size = Vector2(0, 32)
		btn.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(btn, "ghost", 999, 10, 4)
		btn.pressed.connect(_on_lighting_mode_pressed.bind(mode_id))
		light_box.add_child(btn)
		_lighting_buttons[mode_id] = btn

	# Quality indicator pill
	var q_pill := PanelContainer.new()
	q_pill.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
			ThemeTokens.BG_SECONDARY, ThemeTokens.BORDER, 9, 4))
	_quality_lbl = ThemeTokens.make_label("", 11, ThemeTokens.TEXT_SECONDARY, "mono")
	q_pill.add_child(_quality_lbl)
	h.add_child(q_pill)

	_lang_btn = Button.new()
	_lang_btn.name = "LanguageToggleButton"
	_lang_btn.custom_minimum_size = Vector2(54, 34)
	_lang_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_lang_btn, "ghost", 8, 8, 4)
	_lang_btn.pressed.connect(_on_toggle_language)
	h.add_child(_lang_btn)

	_toggle_right_btn = Button.new()
	_toggle_right_btn.name = "ToggleRightPanelButton"
	_toggle_right_btn.text = "ℹ"
	_toggle_right_btn.custom_minimum_size = Vector2(38, 36)
	_toggle_right_btn.visible = false
	ThemeTokens.apply_button(_toggle_right_btn, "ghost", 8, 8, 6)
	_toggle_right_btn.pressed.connect(func():
		_right_drawer_open = not _right_drawer_open
		_apply_drawer_visibility()
	)
	h.add_child(_toggle_right_btn)

	_hide_ui_btn = Button.new()
	_hide_ui_btn.name = "HideUIButton"
	_hide_ui_btn.custom_minimum_size = Vector2(40, 34)
	_hide_ui_btn.add_theme_font_size_override("font_size", 13)
	ThemeTokens.apply_button(_hide_ui_btn, "ghost", 8, 10, 4)
	_hide_ui_btn.pressed.connect(func(): _set_ui_hidden(true))
	h.add_child(_hide_ui_btn)

	return bar


func _build_middle_row() -> Control:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left Category Rail
	_left_panel = PanelContainer.new()
	_left_panel.name = "LeftCategoryPanel"
	_left_panel.custom_minimum_size = Vector2(184, 0)
	_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 10, 8, 8))
	row.add_child(_left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.add_child(left_scroll)

	var cat_vbox := VBoxContainer.new()
	cat_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_vbox.add_theme_constant_override("separation", 5)
	left_scroll.add_child(cat_vbox)

	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var btn := Button.new()
		btn.name = "CatBtn_" + cid
		btn.custom_minimum_size = Vector2(0, 40)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 12)
		ThemeTokens.apply_button(btn, "ghost", 8, 10, 6)
		btn.pressed.connect(_on_category_selected.bind(cid))

		var badge := ThemeTokens.make_label("", 11, ThemeTokens.TEXT_MUTED, "mono")
		badge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		badge.offset_left = -38
		badge.offset_right = -8
		badge.offset_top = -10
		badge.offset_bottom = 10
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(badge)

		cat_vbox.add_child(btn)
		_category_buttons[cid] = btn
		_category_badges[cid] = badge

	# Center Transparent Stage Overlay (clicks pass straight through to WorkshopPreview!)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_theme_constant_override("separation", 6)
	row.add_child(center)

	# Top center subtle focus pill
	var top_center := HBoxContainer.new()
	top_center.alignment = BoxContainer.ALIGNMENT_CENTER
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(top_center)

	_focus_pill = PanelContainer.new()
	_focus_pill.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 14, 5))
	_focus_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_pill_lbl = ThemeTokens.make_label("", 11, ThemeTokens.TEXT_SECONDARY, "mono")
	_focus_pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_pill.add_child(_focus_pill_lbl)
	top_center.add_child(_focus_pill)

	# Open 3D touch/mouse area
	var open_stage := Control.new()
	open_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	open_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(open_stage)

	# Toast message above camera controls
	_status_toast_lbl = ThemeTokens.make_label("", 12, ThemeTokens.SUCCESS, "bold")
	_status_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_toast_lbl.modulate.a = 0.0
	center.add_child(_status_toast_lbl)

	# Subtle interaction hint
	_hint_lbl = ThemeTokens.make_label("", 11, ThemeTokens.TEXT_MUTED, "ui")
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_hint_lbl)

	# Quick Camera Views & Showcase Action Strip
	var cam_bar_wrap := HBoxContainer.new()
	cam_bar_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	cam_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(cam_bar_wrap)

	var cam_panel := PanelContainer.new()
	cam_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 10, 8, 5))
	cam_bar_wrap.add_child(cam_panel)

	var cam_vbox := VBoxContainer.new()
	cam_vbox.add_theme_constant_override("separation", 5)
	cam_panel.add_child(cam_vbox)

	var views_row := HBoxContainer.new()
	views_row.alignment = BoxContainer.ALIGNMENT_CENTER
	views_row.add_theme_constant_override("separation", 4)
	cam_vbox.add_child(views_row)

	for vid in CamScript.VIEW_ORDER:
		var vbtn := Button.new()
		vbtn.name = "CamView_" + vid
		vbtn.custom_minimum_size = Vector2(0, 28)
		vbtn.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(vbtn, "ghost", 6, 8, 3)
		vbtn.pressed.connect(_on_quick_view_pressed.bind(vid))
		views_row.add_child(vbtn)
		_view_buttons[vid] = vbtn

	var actions_row := HBoxContainer.new()
	actions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	actions_row.add_theme_constant_override("separation", 6)
	cam_vbox.add_child(actions_row)

	_auto_rotate_btn = Button.new()
	_auto_rotate_btn.name = "AutoRotateButton"
	_auto_rotate_btn.custom_minimum_size = Vector2(0, 28)
	_auto_rotate_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_auto_rotate_btn, "selected", 6, 10, 3)
	_auto_rotate_btn.pressed.connect(_on_toggle_auto_rotate)
	actions_row.add_child(_auto_rotate_btn)

	_spin_btn = Button.new()
	_spin_btn.name = "SpinPropsButton"
	_spin_btn.custom_minimum_size = Vector2(0, 28)
	_spin_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_spin_btn, "ghost", 6, 10, 3)
	_spin_btn.pressed.connect(_on_cycle_spin)
	actions_row.add_child(_spin_btn)

	_highlight_toggle_btn = Button.new()
	_highlight_toggle_btn.name = "HighlightToggleButton"
	_highlight_toggle_btn.custom_minimum_size = Vector2(0, 28)
	_highlight_toggle_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_highlight_toggle_btn, "selected", 6, 10, 3)
	_highlight_toggle_btn.pressed.connect(_on_toggle_highlight)
	actions_row.add_child(_highlight_toggle_btn)

	_reset_cam_btn = Button.new()
	_reset_cam_btn.name = "ResetCamButton"
	_reset_cam_btn.custom_minimum_size = Vector2(0, 28)
	_reset_cam_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_reset_cam_btn, "ghost", 6, 10, 3)
	_reset_cam_btn.pressed.connect(_on_reset_camera)
	actions_row.add_child(_reset_cam_btn)

	# Right Context Inspector Panel
	_right_panel = PanelContainer.new()
	_right_panel.name = "RightInspectorPanel"
	_right_panel.custom_minimum_size = Vector2(292, 0)
	_right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 10, 12, 10))
	row.add_child(_right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.add_child(right_scroll)

	_inspector_vbox = VBoxContainer.new()
	_inspector_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_vbox.add_theme_constant_override("separation", 8)
	right_scroll.add_child(_inspector_vbox)

	return row


func _build_bottom_bar() -> Control:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.name = "BottomStrip"
	_bottom_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.PANEL_DARK_TRANSLUCENT, ThemeTokens.BORDER, 10, 10, 8))
	_bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var outer := HBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_bottom_panel.add_child(outer)

	# Left filter stack
	var filter_col := VBoxContainer.new()
	filter_col.add_theme_constant_override("separation", 4)
	outer.add_child(filter_col)

	for fm in FILTER_MODES:
		var fid: String = str(fm["id"])
		var fbtn := Button.new()
		fbtn.name = "FilterBtn_" + fid
		fbtn.custom_minimum_size = Vector2(84, 24)
		fbtn.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(fbtn, "selected" if fid == _drone_filter else "ghost", 6, 8, 2)
		fbtn.pressed.connect(_on_filter_selected.bind(fid))
		filter_col.add_child(fbtn)
		_filter_buttons[fid] = fbtn

	# Horizontal scrollable fleet carousel
	var strip_scroll := ScrollContainer.new()
	_drone_strip_scroll = strip_scroll
	strip_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_scroll.custom_minimum_size = Vector2(0, 82)
	outer.add_child(strip_scroll)

	_drone_strip_hbox = HBoxContainer.new()
	_drone_strip_hbox.add_theme_constant_override("separation", 8)
	_drone_strip_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	strip_scroll.add_child(_drone_strip_hbox)

	# Action buttons on right: Cancel / Apply / Test Flight
	var act_col := VBoxContainer.new()
	act_col.add_theme_constant_override("separation", 6)
	act_col.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(act_col)

	var top_acts := HBoxContainer.new()
	top_acts.add_theme_constant_override("separation", 6)
	act_col.add_child(top_acts)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelButton"
	_cancel_btn.custom_minimum_size = Vector2(96, 36)
	_cancel_btn.add_theme_font_size_override("font_size", 12)
	ThemeTokens.apply_button(_cancel_btn, "ghost", 8, 10, 6)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	top_acts.add_child(_cancel_btn)

	_apply_btn = Button.new()
	_apply_btn.name = "ApplyButton"
	_apply_btn.custom_minimum_size = Vector2(124, 36)
	_apply_btn.add_theme_font_size_override("font_size", 12)
	ThemeTokens.apply_button(_apply_btn, "primary", 8, 12, 6)
	_apply_btn.pressed.connect(_on_apply_pressed)
	top_acts.add_child(_apply_btn)

	_test_flight_btn = Button.new()
	_test_flight_btn.name = "TestFlightButton"
	_test_flight_btn.custom_minimum_size = Vector2(226, 36)
	_test_flight_btn.add_theme_font_size_override("font_size", 12)
	ThemeTokens.apply_button(_test_flight_btn, "accent_orange", 8, 14, 6)
	_test_flight_btn.pressed.connect(_on_test_flight_pressed)
	act_col.add_child(_test_flight_btn)

	_rebuild_drone_strip()
	return _bottom_panel


# ==============================================================================
# SIGNALS & PREVIEW INTEGRATION
# ==============================================================================
func _connect_preview_signals() -> void:
	if _preview == null:
		return
	_preview.drone_loaded.connect(_on_preview_drone_loaded)
	_preview.part_clicked.connect(_on_preview_part_clicked)
	_preview.spin_mode_changed.connect(_on_spin_mode_changed)

	var cam := _preview.get_workshop_camera()
	if cam != null:
		cam.view_changed.connect(_on_camera_view_changed)
		cam.auto_rotate_changed.connect(_on_auto_rotate_changed)

	var env := _preview.get_studio_environment()
	if env != null:
		env.lighting_mode_changed.connect(_on_lighting_mode_changed)


func _load_preview_drone(preset_idx: int, snap_camera: bool = true) -> void:
	_preview_preset = clampi(preset_idx, 0, maxi(DroneCatalog.count() - 1, 0))
	_selected_zone = ""
	_selected_mesh_name = ""
	if _preview != null:
		_preview.load_drone(_preview_preset, snap_camera)
	_update_header_state()
	_update_drone_card_styles()
	call_deferred("_scroll_to_active_drone_card")


func _scroll_to_active_drone_card() -> void:
	if _drone_strip_scroll == null or not is_instance_valid(_drone_strip_scroll):
		return
	var card := _drone_cards.get(_preview_preset) as Control
	if card != null and is_instance_valid(card):
		_drone_strip_scroll.ensure_control_visible(card)


func _on_preview_drone_loaded(_preset_index: int, classification: Dictionary) -> void:
	_update_category_badges(classification)
	if _active_category != "drones" and _preview != null:
		_preview.focus_category(_active_category)
	_rebuild_inspector()
	_update_focus_pill()


func _on_preview_part_clicked(zone_id: String, mesh_name: String, is_protected: bool) -> void:
	_selected_zone = zone_id
	_selected_mesh_name = mesh_name
	var target_cat := PartClassifier.get_category_for_zone(zone_id)
	_active_category = target_cat
	_update_category_button_styles()
	_rebuild_inspector()
	_update_focus_pill()
	var z_lbl := PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en())
	var msg := (ThemeTokens.tx("Захищена зона: %s", "Protected zone: %s") % z_lbl) if is_protected \
			else (ThemeTokens.tx("Фокус: %s", "Focused: %s") % z_lbl)
	_show_toast(msg, ThemeTokens.WARNING if is_protected else ThemeTokens.ACCENT_CYAN)


func _on_camera_view_changed(_view_id: String) -> void:
	_update_quick_view_styles()
	_update_focus_pill()


func _on_auto_rotate_changed(_enabled: bool) -> void:
	_refresh_studio_action_buttons()


func _on_spin_mode_changed(_mode: int) -> void:
	_refresh_studio_action_buttons()
	if _active_category == "propellers":
		_rebuild_inspector()


func _on_lighting_mode_changed(_mode_id: String) -> void:
	_update_lighting_button_styles()
	_update_focus_pill()
	if _active_category == "lighting":
		_rebuild_inspector()


# ==============================================================================
# INSPECTOR PANEL (CONTEXTUAL RIGHT PANEL)
# ==============================================================================
func _rebuild_inspector() -> void:
	if _inspector_vbox == null:
		return
	for ch in _inspector_vbox.get_children():
		ch.queue_free()

	if _active_category == "drones" and _selected_zone.is_empty():
		_populate_drone_specs_inspector()
	else:
		_populate_zone_inspector()

	# Subtle 150ms fade-in transition (non-blocking)
	_inspector_vbox.modulate.a = 0.35
	var tw := create_tween()
	tw.tween_property(_inspector_vbox, "modulate:a", 1.0, 0.16)


func _populate_drone_specs_inspector() -> void:
	var en := ThemeTokens.is_en()
	var p := DroneCatalog.preset(_preview_preset)

	# Drone identity header
	var name_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_name(_preview_preset), 17, ThemeTokens.TEXT_PRIMARY, "display")
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(name_lbl)

	var tag_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_tag(_preview_preset), 11, ThemeTokens.ACCENT_CYAN, "mono")
	_inspector_vbox.add_child(tag_lbl)

	var desc_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_desc(_preview_preset), 12, ThemeTokens.TEXT_SECONDARY, "ui")
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(desc_lbl)

	_inspector_vbox.add_child(_make_divider())

	# Real flight telemetry / catalog specs (no fabricated numbers)
	var specs_hdr := ThemeTokens.make_label(ThemeTokens.tx("ХАРАКТЕРИСТИКИ", "SPECIFICATIONS"), 11, ThemeTokens.TEXT_MUTED, "mono")
	_inspector_vbox.add_child(specs_hdr)

	var dry_kg := float(p.get("dry", 0.4))
	var batt_kg := float(p.get("batt", 0.2))
	var pay_kg := float(p.get("payload_mass", 0.0))
	var total_kg := dry_kg + batt_kg + pay_kg
	var twr := float(p.get("twr", 4.0))
	var kv := int(p.get("kv", 0))
	var prop_d := float(p.get("prop_d", 5.0))
	var prop_p := float(p.get("prop_p", 4.3))
	var blades := int(p.get("blades", 3))
	var rate := int(p.get("rate", 700))
	var batt_mah := float(p.get("battery_mah", 1500.0))
	var max_a := float(p.get("battery_max_current", 80.0))

	var weight_str := ("%.0f g" % (total_kg * 1000.0)) if total_kg < 2.0 else ("%.2f kg" % total_kg)
	if not en:
		weight_str = ("%.0f г" % (total_kg * 1000.0)) if total_kg < 2.0 else ("%.2f кг" % total_kg)

	_add_stat_bar(ThemeTokens.tx("Злітна маса", "Takeoff Weight"), weight_str, clampf(1.0 - total_kg / 12.0, 0.12, 0.96), ThemeTokens.ACCENT_CYAN)
	_add_stat_bar(ThemeTokens.tx("Тягооснащеність (TWR)", "Thrust-to-Weight"), "%.1f : 1" % twr, clampf(twr / 8.0, 0.15, 1.0), ThemeTokens.SUCCESS)
	_add_stat_bar(ThemeTokens.tx("Маневреність (Rate)", "Agility (Rate)"), "%d °/s" % rate, clampf(float(rate) / 1100.0, 0.18, 1.0), ThemeTokens.ACCENT_ORANGE)
	_add_stat_bar(ThemeTokens.tx("Ємність батареї", "Battery Capacity"), "%d mAh" % int(batt_mah), clampf(log(maxf(batt_mah, 500.0) / 500.0) / log(60.0), 0.18, 1.0), ThemeTokens.ACCENT_CYAN)

	var motor_line := ("%d KV · %d" % [kv, int(p.get("motor_size", 2207))]) if kv > 0 else ThemeTokens.tx("Реактивна турбіна", "Jet Turbine")
	_add_kv_row(ThemeTokens.tx("Мотори", "Motors"), motor_line)
	_add_kv_row(ThemeTokens.tx("Пропелери", "Propellers"), "%.1f×%.1f\" · %d %s" % [prop_d, prop_p, blades, "bl" if en else "лоп."])
	_add_kv_row(ThemeTokens.tx("Батарея", "Battery"), "%d mAh · %dA" % [int(batt_mah), int(max_a)])
	var mode_role := ThemeTokens.tx("Тактичний / Фрістайл", "Tactical / Freestyle") if DroneCatalog.is_combat(_preview_preset) \
			else ThemeTokens.tx("Чистий Фрістайл", "Pure Freestyle")
	_add_kv_row(ThemeTokens.tx("Клас", "Role"), mode_role)

	_inspector_vbox.add_child(_make_divider())

	# Live FPV camera tilt adjustment (updates GameSettings & WorkshopCamera FPV view)
	_add_camera_tilt_widget()

	_inspector_vbox.add_child(_make_divider())

	# 3D Model zone summary
	var cls := _preview.get_classification() if _preview != null else {}
	var cust_cnt := int(cls.get("customizable_count", 0))
	var prot_cnt := int(cls.get("protected_count", 0))
	var summary_hdr := ThemeTokens.make_label(ThemeTokens.tx("СТРУКТУРА 3D-МОДЕЛІ", "3D MODEL STRUCTURE"), 11, ThemeTokens.TEXT_MUTED, "mono")
	_inspector_vbox.add_child(summary_hdr)
	_add_kv_row(ThemeTokens.tx("Кастомізовані вузли", "Customizable meshes"), str(cust_cnt))
	_add_kv_row(ThemeTokens.tx("Захищені (оптика/мідь)", "Protected (optics/copper)"), str(prot_cnt))

	var tip := ThemeTokens.make_label(
			ThemeTokens.tx("Натисніть на будь-яку деталь 3D-дрона або категорію зліва для наближення.", "Click any 3D drone part or a left category to autofocus."),
			11, ThemeTokens.TEXT_MUTED, "ui")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(tip)


func _populate_zone_inspector() -> void:
	var en := ThemeTokens.is_en()
	var cls := _preview.get_classification() if _preview != null else {}
	var zmap: Dictionary = cls.get("zone_to_meshes", {})

	var title_text := ""
	var desc_text := ""
	var is_protected := false
	var zones_to_list: Array[String] = []

	if not _selected_zone.is_empty():
		title_text = PartClassifier.get_zone_label(_selected_zone, en)
		desc_text = PartClassifier.get_zone_description(_selected_zone, en)
		is_protected = PartClassifier.is_protected_zone(_selected_zone)
		zones_to_list = PartClassifier.get_zones_for_category(_active_category)
		if not zones_to_list.has(_selected_zone):
			zones_to_list.insert(0, _selected_zone)
	else:
		for c in CATEGORIES:
			if str(c["id"]) == _active_category:
				title_text = str(c["en" if en else "ua"])
				break
		zones_to_list = PartClassifier.get_zones_for_category(_active_category)
		if not zones_to_list.is_empty():
			desc_text = PartClassifier.get_zone_description(zones_to_list[0], en)

	var hdr := ThemeTokens.make_label(title_text, 16, ThemeTokens.TEXT_PRIMARY, "display")
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(hdr)

	var badge_text := ThemeTokens.tx("ЗАХИЩЕНА ЗОНА (НЕ ФАРБУЄТЬСЯ)", "PROTECTED ZONE (UNPAINTABLE)") if is_protected \
			else ThemeTokens.tx("ІНСПЕКЦІЯ 3D-ЗОНИ", "3D ZONE INSPECTION")
	var badge_col := ThemeTokens.WARNING if is_protected else ThemeTokens.ACCENT_CYAN
	var badge_lbl := ThemeTokens.make_label(badge_text, 10, badge_col, "mono")
	_inspector_vbox.add_child(badge_lbl)

	if not desc_text.is_empty():
		var dlbl := ThemeTokens.make_label(desc_text, 12, ThemeTokens.TEXT_SECONDARY, "ui")
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_vbox.add_child(dlbl)

	if not _selected_mesh_name.is_empty():
		_add_kv_row(ThemeTokens.tx("Вибраний вузол", "Picked node"), _selected_mesh_name)

	_inspector_vbox.add_child(_make_divider())

	# Category-specific live interactive tools
	match _active_category:
		"propellers":
			_add_propeller_spin_controls()
			_inspector_vbox.add_child(_make_divider())
		"camera":
			_add_camera_tilt_widget()
			var fpv_btn := Button.new()
			fpv_btn.text = ThemeTokens.tx("◎  Вигляд із FPV камери", "◎  Switch to FPV Camera View")
			fpv_btn.custom_minimum_size = Vector2(0, 34)
			fpv_btn.add_theme_font_size_override("font_size", 12)
			ThemeTokens.apply_button(fpv_btn, "selected", 8, 10, 6)
			fpv_btn.pressed.connect(func(): _on_quick_view_pressed("FPV"))
			_inspector_vbox.add_child(fpv_btn)
			_inspector_vbox.add_child(_make_divider())
		"lighting":
			var env := _preview.get_studio_environment() if _preview != null else null
			var is_night := env != null and env.get_lighting_mode() == "NIGHT"
			var lbtn := Button.new()
			lbtn.text = ThemeTokens.tx("☀  Повернути студійне світло (STUDIO)", "☀  Return to STUDIO Lighting") if is_night \
					else ThemeTokens.tx("☾  Перевірити LED у темряві (NIGHT)", "☾  Preview LEDs in NIGHT Mode")
			lbtn.custom_minimum_size = Vector2(0, 36)
			lbtn.add_theme_font_size_override("font_size", 12)
			ThemeTokens.apply_button(lbtn, "selected" if not is_night else "default", 8, 10, 6)
			lbtn.pressed.connect(func(): _on_lighting_mode_pressed("STUDIO" if is_night else "NIGHT"))
			_inspector_vbox.add_child(lbtn)
			_inspector_vbox.add_child(_make_divider())
		"battery":
			var p := DroneCatalog.preset(_preview_preset)
			_add_kv_row(ThemeTokens.tx("Ємність", "Capacity"), "%d mAh" % int(p.get("battery_mah", 1500)))
			_add_kv_row(ThemeTokens.tx("Маса батареї", "Pack Weight"), "%.0f %s" % [float(p.get("batt", 0.2)) * 1000.0, "g" if en else "г"])
			_add_kv_row(ThemeTokens.tx("Макс. струм", "Max Current"), "%d A" % int(p.get("battery_max_current", 80)))
			_inspector_vbox.add_child(_make_divider())
		"motors":
			var p := DroneCatalog.preset(_preview_preset)
			var kv := int(p.get("kv", 0))
			_add_kv_row("KV", "%d KV" % kv if kv > 0 else ThemeTokens.tx("Турбіна", "Turbine"))
			_add_kv_row(ThemeTokens.tx("Типорозмір", "Stator Size"), str(int(p.get("motor_size", 2207))))
			_add_kv_row(ThemeTokens.tx("Макс. оберти", "Max RPM"), "%d RPM" % int(p.get("rpm", 30000)))
			_inspector_vbox.add_child(_make_divider())

	# Interactive sub-zone focus chips
	var sub_hdr := ThemeTokens.make_label(ThemeTokens.tx("ЗОНИ В КАТЕГОРІЇ", "ZONES IN CATEGORY"), 11, ThemeTokens.TEXT_MUTED, "mono")
	_inspector_vbox.add_child(sub_hdr)

	var found_any := false
	for zid in zones_to_list:
		var meshes: Array = zmap.get(zid, [])
		var cnt := meshes.size()
		if cnt == 0 and zid != _selected_zone:
			continue
		found_any = true
		var zbtn := Button.new()
		zbtn.custom_minimum_size = Vector2(0, 32)
		zbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		zbtn.add_theme_font_size_override("font_size", 12)
		zbtn.text = "%s  (%d)" % [PartClassifier.get_zone_label(zid, en), cnt]
		ThemeTokens.apply_button(zbtn, "selected" if zid == _selected_zone else "default", 7, 10, 4)
		zbtn.pressed.connect(func():
			_selected_zone = zid
			_selected_mesh_name = ""
			if _preview != null:
				_preview.focus_zone(zid)
			_rebuild_inspector()
			_update_focus_pill()
		)
		_inspector_vbox.add_child(zbtn)

	if not found_any:
		var empty_lbl := ThemeTokens.make_label(
				ThemeTokens.tx("На цій моделі дрона окремі вузли цієї категорії відсутні.", "This drone airframe has no dedicated meshes in this category."),
				11, ThemeTokens.TEXT_MUTED, "ui")
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_vbox.add_child(empty_lbl)

	# Show protected parts belonging to this category (e.g., lens under camera, copper under motors)
	for prot_id in PartClassifier.PROTECTED_ZONES:
		if PartClassifier.get_category_for_zone(prot_id) != _active_category:
			continue
		var pmeshes: Array = zmap.get(prot_id, [])
		if pmeshes.is_empty():
			continue
		var pbtn := Button.new()
		pbtn.custom_minimum_size = Vector2(0, 30)
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.add_theme_font_size_override("font_size", 11)
		pbtn.text = "🔒 %s  (%d)" % [PartClassifier.get_zone_label(prot_id, en), pmeshes.size()]
		ThemeTokens.apply_button(pbtn, "selected" if prot_id == _selected_zone else "ghost", 7, 10, 4)
		pbtn.pressed.connect(func():
			_selected_zone = prot_id
			_selected_mesh_name = ""
			if _preview != null:
				_preview.focus_zone(prot_id)
			_rebuild_inspector()
			_update_focus_pill()
		)
		_inspector_vbox.add_child(pbtn)

	_inspector_vbox.add_child(_make_divider())

	# Return to full drone view
	var full_btn := Button.new()
	full_btn.text = ThemeTokens.tx("⌖  Показати весь дрон", "⌖  Show Full Drone")
	full_btn.custom_minimum_size = Vector2(0, 34)
	full_btn.add_theme_font_size_override("font_size", 12)
	ThemeTokens.apply_button(full_btn, "ghost", 8, 10, 5)
	full_btn.pressed.connect(func():
		_on_category_selected("drones")
	)
	_inspector_vbox.add_child(full_btn)


func _add_propeller_spin_controls() -> void:
	var en := ThemeTokens.is_en()
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("ОБЕРТАННЯ ПРОПЕЛЕРІВ (SPIN PREVIEW)", "PROPELLER SPIN PREVIEW"), 11, ThemeTokens.TEXT_MUTED, "mono")
	_inspector_vbox.add_child(hdr)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_inspector_vbox.add_child(grid)

	var cur_spin := _preview.get_spin_mode() if _preview != null else PreviewScript.SpinMode.IDLE
	for mode in [PreviewScript.SpinMode.STOPPED, PreviewScript.SpinMode.SLOW,
			PreviewScript.SpinMode.IDLE, PreviewScript.SpinMode.HIGH_SPEED]:
		var b := Button.new()
		b.text = PreviewScript.get_spin_mode_label(mode, en)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 32)
		b.add_theme_font_size_override("font_size", 11)
		ThemeTokens.apply_button(b, "selected" if mode == cur_spin else "default", 7, 8, 4)
		b.pressed.connect(func():
			if _preview != null:
				_preview.set_spin_mode(mode)
		)
		grid.add_child(b)


func _add_camera_tilt_widget() -> void:
	var hdr_row := HBoxContainer.new()
	_inspector_vbox.add_child(hdr_row)

	var lbl := ThemeTokens.make_label(ThemeTokens.tx("Кут камери FPV (Tilt)", "FPV Camera Tilt"), 12, ThemeTokens.TEXT_SECONDARY, "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(lbl)

	var cur_tilt := float(GameSettings.get_camera_tilt(_preview_preset))
	var val_lbl := ThemeTokens.make_label("%d°" % int(roundf(cur_tilt)), 12, ThemeTokens.ACCENT_CYAN, "mono")
	hdr_row.add_child(val_lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_inspector_vbox.add_child(row)

	var slider := HSlider.new()
	slider.min_value = GameSettings.MIN_CAMERA_TILT
	slider.max_value = GameSettings.MAX_CAMERA_TILT
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0, 24)
	slider.set_value_no_signal(cur_tilt)
	slider.value_changed.connect(func(v: float):
		GameSettings.set_camera_tilt(_preview_preset, v, true)
		val_lbl.text = "%d°" % int(roundf(v))
		if _preview != null:
			_preview.refresh_fpv_camera_tilt()
	)
	row.add_child(slider)

	var reset_btn := Button.new()
	reset_btn.text = "↺"
	reset_btn.custom_minimum_size = Vector2(32, 28)
	ThemeTokens.apply_button(reset_btn, "ghost", 6, 6, 2)
	reset_btn.pressed.connect(func():
		GameSettings.reset_camera_tilt(_preview_preset)
		var def_tilt := float(GameSettings.get_camera_tilt(_preview_preset))
		slider.set_value_no_signal(def_tilt)
		val_lbl.text = "%d°" % int(roundf(def_tilt))
		if _preview != null:
			_preview.refresh_fpv_camera_tilt()
	)
	row.add_child(reset_btn)


func _add_stat_bar(title: String, value_text: String, ratio: float, bar_color: Color) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_inspector_vbox.add_child(box)

	var row := HBoxContainer.new()
	box.add_child(row)

	var t_lbl := ThemeTokens.make_label(title, 11, ThemeTokens.TEXT_SECONDARY, "ui")
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t_lbl)

	var v_lbl := ThemeTokens.make_label(value_text, 11, ThemeTokens.TEXT_PRIMARY, "mono")
	row.add_child(v_lbl)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(ratio, 0.04, 1.0)
	bar.custom_minimum_size = Vector2(0, 6)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.08)
	bg_sb.set_corner_radius_all(3)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = bar_color
	fill_sb.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	box.add_child(bar)


func _add_kv_row(key_text: String, val_text: String) -> void:
	var row := HBoxContainer.new()
	_inspector_vbox.add_child(row)
	var k := ThemeTokens.make_label(key_text, 11, ThemeTokens.TEXT_SECONDARY, "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(k)
	var v := ThemeTokens.make_label(val_text, 11, ThemeTokens.TEXT_PRIMARY, "mono")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)


func _make_divider() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.BORDER
	sb.content_margin_top = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep


# ==============================================================================
# BOTTOM DRONE FLEET STRIP
# ==============================================================================
func _rebuild_drone_strip() -> void:
	if _drone_strip_hbox == null:
		return
	for ch in _drone_strip_hbox.get_children():
		ch.queue_free()
	_drone_cards.clear()

	var en := ThemeTokens.is_en()
	for i in range(DroneCatalog.count()):
		if not DroneCatalog.is_preset_available(i):
			continue
		var is_freestyle := DroneCatalog.is_uman(i)
		if _drone_filter == "freestyle" and not is_freestyle:
			continue
		if _drone_filter == "tactical" and is_freestyle:
			continue

		var uid := Progress.drone_unlock_id(i)
		var unlocked := (i < 13) or Progress.is_unlocked(uid)
		var price := Progress.price_of(uid)

		var card := Button.new()
		card.name = "DroneCard_%d" % i
		card.custom_minimum_size = Vector2(158, 72)
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.clip_text = true
		card.set_meta("preset_idx", i)
		card.set_meta("unlocked", unlocked)

		var dname := DroneCatalog.get_drone_name(i)
		var dtag := DroneCatalog.get_drone_tag(i)
		var status_tag := ""
		if not unlocked:
			status_tag = "🔒 ◈ %d" % price
		elif i == Global.drone_preset:
			status_tag = "✓ " + ("ACTIVE" if en else "АКТИВНИЙ")
		elif i == _preview_preset:
			status_tag = "● " + ("PREVIEW" if en else "ОГЛЯД")
		else:
			status_tag = dtag

		card.text = "%s\n%s" % [dname, status_tag]
		card.add_theme_font_size_override("font_size", 11)
		card.pressed.connect(_on_drone_card_pressed.bind(i, unlocked, price))
		_drone_strip_hbox.add_child(card)
		_drone_cards[i] = card

	_update_drone_card_styles()


func _update_drone_card_styles() -> void:
	var en := ThemeTokens.is_en()
	for idx_key in _drone_cards.keys():
		var idx: int = int(idx_key)
		var card := _drone_cards[idx_key] as Button
		if card == null or not is_instance_valid(card):
			continue
		var unlocked: bool = bool(card.get_meta("unlocked", true))
		var dname := DroneCatalog.get_drone_name(idx)
		var dtag := DroneCatalog.get_drone_tag(idx)
		if not unlocked:
			var price := Progress.price_of(Progress.drone_unlock_id(idx))
			card.text = "%s\n🔒 ◈ %d" % [dname, price]
			ThemeTokens.apply_button(card, "ghost", 8, 10, 6)
		elif idx == _preview_preset:
			var mark := ("✓ ACTIVE" if en else "✓ АКТИВНИЙ") if idx == Global.drone_preset else ("● PREVIEW" if en else "● ОГЛЯД")
			card.text = "%s\n%s" % [dname, mark]
			ThemeTokens.apply_button(card, "selected", 8, 10, 6)
		elif idx == Global.drone_preset:
			card.text = "%s\n✓ %s" % [dname, "ACTIVE" if en else "АКТИВНИЙ"]
			ThemeTokens.apply_button(card, "default", 8, 10, 6)
		else:
			card.text = "%s\n%s" % [dname, dtag]
			ThemeTokens.apply_button(card, "ghost", 8, 10, 6)


# ==============================================================================
# USER ACTIONS
# ==============================================================================
func _on_drone_card_pressed(preset_idx: int, unlocked: bool, price: int) -> void:
	if not unlocked:
		_show_toast(
				ThemeTokens.tx("Потрібно відкрити в Ангарі за ◈ %d монет", "Unlock in Hangar for ◈ %d coins") % price,
				ThemeTokens.WARNING)
		return
	if preset_idx == _preview_preset:
		return
	_load_preview_drone(preset_idx, false)


func _on_filter_selected(filter_id: String) -> void:
	_drone_filter = filter_id
	for fid in _filter_buttons.keys():
		var btn := _filter_buttons[fid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(fid) == _drone_filter else "ghost", 6, 8, 2)
	_rebuild_drone_strip()


func _on_category_selected(cat_id: String) -> void:
	_active_category = cat_id
	_selected_zone = ""
	_selected_mesh_name = ""
	_update_category_button_styles()
	if _preview != null:
		_preview.focus_category(cat_id)
	_rebuild_inspector()
	_update_focus_pill()


func _on_lighting_mode_pressed(mode_id: String) -> void:
	if _preview == null:
		return
	var env := _preview.get_studio_environment()
	if env != null:
		env.set_lighting_mode(mode_id)
		_show_toast(
				EnvScript.get_mode_description(mode_id, ThemeTokens.is_en()),
				ThemeTokens.ACCENT_CYAN)


func _on_quick_view_pressed(view_id: String) -> void:
	if _preview == null:
		return
	var cam := _preview.get_workshop_camera()
	if cam != null:
		if view_id == "FPV":
			_preview.refresh_fpv_camera_tilt()
		cam.set_quick_view(view_id)


func _on_toggle_auto_rotate() -> void:
	if _preview == null:
		return
	var cam := _preview.get_workshop_camera()
	if cam != null:
		cam.toggle_auto_rotate()


func _on_cycle_spin() -> void:
	if _preview != null:
		_preview.cycle_spin_mode()


func _on_toggle_highlight() -> void:
	if _preview == null:
		return
	_preview.set_highlight_enabled(not _preview.is_highlight_enabled())
	_refresh_studio_action_buttons()


func _on_reset_camera() -> void:
	_selected_zone = ""
	_selected_mesh_name = ""
	if _preview != null:
		_preview.clear_highlight()
		var cam := _preview.get_workshop_camera()
		if cam != null:
			cam.reset_view()
	_update_focus_pill()


func _on_apply_pressed() -> void:
	_commit_selected_drone()
	_show_toast(
			ThemeTokens.tx("✓ Дрон %s застосовано", "✓ Applied %s") % DroneCatalog.get_drone_name(_preview_preset),
			ThemeTokens.SUCCESS)


func _commit_selected_drone() -> void:
	if DroneCatalog.is_uman(_preview_preset):
		Global.play_mode = Global.PlayMode.TRAINING
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		Global.special_mission = 0
		Global.menu_settings["selected_special"] = 0
		Global.combat_training = false
	DroneCatalog.apply(_preview_preset)
	Global.drone_preset = _preview_preset
	Global.menu_settings["drone_preset"] = _preview_preset
	Global.save_menu_settings()
	_initial_preset = _preview_preset
	_update_header_state()
	_update_drone_card_styles()
	call_deferred("_scroll_to_active_drone_card")


func _on_cancel_pressed() -> void:
	if _preview_preset != _initial_preset:
		_load_preview_drone(_initial_preset, false)
		_show_toast(ThemeTokens.tx("Зміни скасовано", "Changes reverted"), ThemeTokens.TEXT_SECONDARY)
	else:
		_on_back_pressed()


func _on_test_flight_pressed() -> void:
	if _launching_flight:
		return
	_launching_flight = true
	_commit_selected_drone()

	# Always run a clean non-combat freestyle test flight so any drone works immediately
	Global.combat_training = false
	Global.special_mission = 0
	Global.play_mode = Global.PlayMode.TRAINING
	Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
	Global.menu_settings["selected_special"] = 0
	var sel_map := str(Global.menu_settings.get("selected_map", "oilrig"))
	if not TEST_FLIGHT_SCENES.has(sel_map):
		sel_map = "oilrig"
	Global.menu_settings["selected_map"] = sel_map
	Global.save_menu_settings()

	var scene_path: String = str(TEST_FLIGHT_SCENES[sel_map])
	if _preview != null:
		_preview.release_resources()

	var sl := get_node_or_null("/root/SceneLoader")
	if sl != null and sl.has_method("start_level_load"):
		var started := bool(sl.call("start_level_load", scene_path, sel_map,
				Global.PlayMode.TRAINING, 1, Global.get_difficulty_name(), false))
		if started:
			return
		_launching_flight = false
		return

	get_tree().change_scene_to_file(scene_path)


func _exit_tree() -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null


func _on_back_pressed() -> void:
	if _preview != null:
		_preview.release_resources()
	var target := str(Global.get("workshop_return_scene")) if Global.get("workshop_return_scene") != null else ""
	if target.is_empty() or not ResourceLoader.exists(target):
		target = MOBILE_MENU_SCENE if (MenuUI.is_mobile_ui() or OS.has_feature("mobile")) else MAIN_MENU_SCENE
	Global.set("workshop_return_scene", "")
	var sl := get_node_or_null("/root/SceneLoader")
	if (MenuUI.is_mobile_ui() or OS.has_feature("mobile")) and sl != null and sl.has_method("start_menu_load"):
		if bool(sl.call("start_menu_load", target)):
			return
	get_tree().change_scene_to_file(target)


func _on_toggle_language() -> void:
	LocScript.toggle_language()
	_refresh_all_texts()
	_rebuild_inspector()
	_rebuild_drone_strip()


func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	if _hud_margin != null:
		_hud_margin.visible = not hidden
	if _restore_ui_btn != null:
		_restore_ui_btn.visible = hidden


# ==============================================================================
# RESPONSIVE & TEXT REFRESH
# ==============================================================================
func _apply_responsive_layout() -> void:
	var vp_sz := get_viewport_rect().size
	_compact_mode = vp_sz.x < 1080.0 or MenuUI.is_mobile_ui()
	if _toggle_left_btn != null:
		_toggle_left_btn.visible = _compact_mode
	if _toggle_right_btn != null:
		_toggle_right_btn.visible = _compact_mode

	if _left_panel != null:
		_left_panel.custom_minimum_size.x = 152.0 if _compact_mode else 186.0
	if _right_panel != null:
		_right_panel.custom_minimum_size.x = 248.0 if _compact_mode else 296.0

	if _compact_mode and vp_sz.x < 920.0:
		_left_drawer_open = false
		_right_drawer_open = false
	else:
		_left_drawer_open = true
		_right_drawer_open = true
	_apply_drawer_visibility()


func _apply_drawer_visibility() -> void:
	if _left_panel != null:
		_left_panel.visible = (not _compact_mode) or _left_drawer_open
	if _right_panel != null:
		_right_panel.visible = (not _compact_mode) or _right_drawer_open


func _refresh_all_texts() -> void:
	var en := ThemeTokens.is_en()
	if _back_btn != null:
		_back_btn.text = "← " + ("BACK" if en else "НАЗАД")
	if _title_lbl != null:
		_title_lbl.text = "DRONE WORKSHOP"
	if _lang_btn != null:
		_lang_btn.text = "EN" if en else "UA"
	if _hide_ui_btn != null:
		_hide_ui_btn.text = "⛶"
		_hide_ui_btn.tooltip_text = "Hide UI (H)" if en else "Сховати інтерфейс (H)"
	if _restore_ui_btn != null:
		_restore_ui_btn.text = "⛶  " + ("SHOW UI" if en else "ПОКАЗАТИ UI")
	if _quality_lbl != null:
		var q_name := QualityManager.level_name(QualityManager.level()).to_upper()
		_quality_lbl.text = ("GFX: %s" if en else "ГРАФІКА: %s") % q_name
	if _hint_lbl != null:
		_hint_lbl.text = "Drag to orbit 360° · Wheel / Pinch to zoom · Click a 3D part to inspect" if en \
				else "Перетягуйте для огляду 360° · Колесо / Pinch — масштаб · Клік по деталі — фокус"
	if _cancel_btn != null:
		_cancel_btn.text = "CANCEL" if en else "СКАСУВАТИ"
	if _apply_btn != null:
		_apply_btn.text = "✓ APPLY" if en else "✓ ЗАСТОСУВАТИ"
	if _test_flight_btn != null:
		_test_flight_btn.text = "▶ TEST FLIGHT" if en else "▶ ТЕСТОВИЙ ПОЛІТ"

	for fm in FILTER_MODES:
		var fid: String = str(fm["id"])
		var fbtn := _filter_buttons.get(fid) as Button
		if fbtn != null:
			fbtn.text = str(fm["en" if en else "ua"])

	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var btn := _category_buttons.get(cid) as Button
		if btn != null:
			btn.text = "%s  %s" % [str(cat["icon"]), str(cat["en" if en else "ua"])]

	for mode_id in EnvScript.MODE_ORDER:
		var lbtn := _lighting_buttons.get(mode_id) as Button
		if lbtn != null:
			lbtn.text = EnvScript.get_mode_label(mode_id, en)

	for vid in CamScript.VIEW_ORDER:
		var vbtn := _view_buttons.get(vid) as Button
		if vbtn != null:
			vbtn.text = CamScript.get_view_label(vid, en)

	_update_header_state()
	_update_category_button_styles()
	_update_lighting_button_styles()
	_update_quick_view_styles()
	_refresh_studio_action_buttons()
	_update_focus_pill()


func _update_header_state() -> void:
	if _drone_header_lbl != null:
		_drone_header_lbl.text = "%s  ·  %s" % [
			DroneCatalog.get_drone_name(_preview_preset),
			DroneCatalog.get_drone_tag(_preview_preset)
		]
	if _dirty_badge != null:
		var dirty := _preview_preset != Global.drone_preset
		_dirty_badge.text = ThemeTokens.tx("● НЕЗБЕРЕЖЕНО", "● UNSAVED") if dirty else ""


func _update_category_badges(classification: Dictionary) -> void:
	var counts: Dictionary = classification.get("category_counts", {})
	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var lbl := _category_badges.get(cid) as Label
		if lbl == null:
			continue
		if cid == "drones":
			lbl.text = "%d" % DroneCatalog.count()
		else:
			var c := int(counts.get(cid, 0))
			lbl.text = str(c) if c > 0 else "—"


func _update_category_button_styles() -> void:
	for cid in _category_buttons.keys():
		var btn := _category_buttons[cid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(cid) == _active_category else "ghost", 8, 10, 6)


func _update_lighting_button_styles() -> void:
	var active_mode := "STUDIO"
	if _preview != null and _preview.get_studio_environment() != null:
		active_mode = _preview.get_studio_environment().get_lighting_mode()
	for mode_id in _lighting_buttons.keys():
		var btn := _lighting_buttons[mode_id] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(mode_id) == active_mode else "ghost", 999, 10, 4)


func _update_quick_view_styles() -> void:
	var active_view := "ISOMETRIC"
	if _preview != null and _preview.get_workshop_camera() != null:
		active_view = _preview.get_workshop_camera().get_active_view()
	for vid in _view_buttons.keys():
		var btn := _view_buttons[vid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(vid) == active_view else "ghost", 6, 8, 3)


func _refresh_studio_action_buttons() -> void:
	var en := ThemeTokens.is_en()
	if _auto_rotate_btn != null and _preview != null and _preview.get_workshop_camera() != null:
		var auto_on := _preview.get_workshop_camera().is_auto_rotate()
		_auto_rotate_btn.text = ("⟳ Auto: ON" if auto_on else "⏸ Auto: OFF") if en \
				else ("⟳ Авто: УВІМК" if auto_on else "⏸ Авто: ВИМК")
		ThemeTokens.apply_button(_auto_rotate_btn, "selected" if auto_on else "ghost", 6, 10, 3)

	if _spin_btn != null and _preview != null:
		var sm := _preview.get_spin_mode()
		var sm_lbl := PreviewScript.get_spin_mode_label(sm, en)
		_spin_btn.text = ("✣ Props: %s" if en else "✣ Гвинти: %s") % sm_lbl
		ThemeTokens.apply_button(_spin_btn, "selected" if sm != PreviewScript.SpinMode.STOPPED else "ghost", 6, 10, 3)

	if _highlight_toggle_btn != null and _preview != null:
		var hl_on := _preview.is_highlight_enabled()
		_highlight_toggle_btn.text = ("✦ Glow: ON" if hl_on else "✦ Glow: OFF") if en \
				else ("✦ Підсвітка: УВІМК" if hl_on else "✦ Підсвітка: ВИМК")
		ThemeTokens.apply_button(_highlight_toggle_btn, "selected" if hl_on else "ghost", 6, 10, 3)

	if _reset_cam_btn != null:
		_reset_cam_btn.text = "⌖ Reset" if en else "⌖ Скинути"


func _update_focus_pill() -> void:
	if _focus_pill_lbl == null:
		return
	var en := ThemeTokens.is_en()
	var view_id := "ISOMETRIC"
	var light_id := "STUDIO"
	if _preview != null:
		if _preview.get_workshop_camera() != null:
			view_id = _preview.get_workshop_camera().get_active_view()
		if _preview.get_studio_environment() != null:
			light_id = _preview.get_studio_environment().get_lighting_mode()
	var light_lbl := EnvScript.get_mode_label(light_id, en)
	if not _selected_zone.is_empty():
		var z_lbl := PartClassifier.get_zone_label(_selected_zone, en)
		_focus_pill_lbl.text = "%s  ·  %s" % [light_lbl.to_upper(), z_lbl]
	else:
		var v_lbl := CamScript.get_view_label(view_id, en)
		_focus_pill_lbl.text = "%s  ·  %s" % [light_lbl.to_upper(), v_lbl]


func _show_toast(message: String, color: Color = ThemeTokens.SUCCESS) -> void:
	if _status_toast_lbl == null:
		return
	_status_toast_lbl.text = message
	_status_toast_lbl.add_theme_color_override("font_color", color)
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_status_toast_lbl.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_status_toast_lbl, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_status_toast_lbl, "modulate:a", 0.0, 0.28)


# ==============================================================================
# KEYBOARD SHORTCUTS (PC)
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		accept_event()
		if _ui_hidden:
			_set_ui_hidden(false)
		else:
			_on_back_pressed()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		match key:
			KEY_H:
				_set_ui_hidden(not _ui_hidden)
				accept_event()
			KEY_R:
				_on_reset_camera()
				accept_event()
			KEY_SPACE:
				_on_cycle_spin()
				accept_event()
			KEY_L:
				if _preview != null and _preview.get_studio_environment() != null:
					_preview.get_studio_environment().cycle_lighting_mode(1)
				accept_event()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				var idx := int(key - KEY_1)
				if idx >= 0 and idx < CamScript.VIEW_ORDER.size():
					_on_quick_view_pressed(CamScript.VIEW_ORDER[idx])
					accept_event()
