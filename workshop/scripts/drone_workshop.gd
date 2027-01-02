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
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const ColorPickerWidget = preload("res://workshop/scripts/workshop_color_picker.gd")
const MaterialSelectorWidget = preload("res://workshop/scripts/workshop_material_selector.gd")
const HistoryScript = preload("res://workshop/scripts/workshop_history.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const LiveryEditorWidget = preload("res://workshop/scripts/workshop_livery_editor.gd")
const StickerEditorWidget = preload("res://workshop/scripts/workshop_sticker_editor.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")
const PartsEditorWidget = preload("res://workshop/scripts/workshop_parts_editor.gd")
const LightingEditorWidget = preload("res://workshop/scripts/workshop_lighting_editor.gd")
const StatsPanelWidget = preload("res://workshop/scripts/workshop_stats_panel.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const DesignGenScript = preload("res://workshop/scripts/workshop_design_generator.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")
const ThumbRendererScript = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const PresetsEditorWidget = preload("res://workshop/scripts/workshop_presets_editor.gd")
const WorkshopAudioScript = preload("res://workshop/scripts/workshop_audio.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")
const DesignCodeScript = preload("res://workshop/scripts/workshop_design_code.gd")
const ExplodedOverlayWidget = preload("res://workshop/scripts/workshop_exploded_overlay.gd")
const PhotoModeWidget = preload("res://workshop/scripts/workshop_photo_mode.gd")
const QuickEditorWidget = preload("res://workshop/scripts/workshop_quick_editor.gd")
const TuningEditorWidget = preload("res://workshop/scripts/workshop_tuning_editor.gd")

const MODULAR_PART_CATEGORIES: Array[String] = [
	"frame", "propellers", "motors", "battery", "camera", "antenna", "accessories"
]

const CATEGORIES := [
	{"id": "drones", "icon_id": "cat_drones", "ua": "МОЇ ДРОНИ", "en": "MY DRONES"},
	{"id": "tuning", "icon_id": "cat_motors", "ua": "ТЮНІНГ PRO", "en": "TUNING PRO"},
	{"id": "quick", "icon_id": "cat_quick", "ua": "ШВИДКИЙ", "en": "QUICK"},
	{"id": "presets", "icon_id": "cat_presets", "ua": "ПРЕСЕТИ", "en": "PRESETS"},
	{"id": "paint", "icon_id": "cat_paint", "ua": "ФАРБУВАННЯ", "en": "PAINT"},
	{"id": "materials", "icon_id": "cat_materials", "ua": "МАТЕРІАЛИ", "en": "MATERIALS"},
	{"id": "liveries", "icon_id": "cat_liveries", "ua": "ЛІВРЕЇ", "en": "LIVERIES"},
	{"id": "stickers", "icon_id": "cat_stickers", "ua": "НАКЛЕЙКИ", "en": "STICKERS"},
	{"id": "frame", "icon_id": "cat_frame", "ua": "РАМА", "en": "FRAME"},
	{"id": "propellers", "icon_id": "cat_propellers", "ua": "ПРОПЕЛЕРИ", "en": "PROPELLERS"},
	{"id": "motors", "icon_id": "cat_motors", "ua": "МОТОРИ", "en": "MOTORS"},
	{"id": "battery", "icon_id": "cat_battery", "ua": "БАТАРЕЯ", "en": "BATTERY"},
	{"id": "camera", "icon_id": "cat_camera", "ua": "КАМЕРА", "en": "CAMERA"},
	{"id": "antenna", "icon_id": "cat_antenna", "ua": "АНТЕНА", "en": "ANTENNA"},
	{"id": "lighting", "icon_id": "cat_lighting", "ua": "ПІДСВІЧУВАННЯ", "en": "LIGHTING"},
	{"id": "accessories", "icon_id": "cat_accessories", "ua": "АКСЕСУАРИ", "en": "ACCESSORIES"},
]

const PAINT_SCOPES := [
	{"id": "whole", "ua": "Увесь дрон", "en": "Whole Drone"},
	{"id": "group", "ua": "Група", "en": "Part Group"},
	{"id": "zone", "ua": "Зона / Деталь", "en": "Single Zone"},
	{"id": "symmetric", "ua": "Симетрія", "en": "Symmetric"},
	{"id": "front_rear", "ua": "Перед / Зад", "en": "Front / Rear"},
]

const WHOLE_ROLES := [
	{"id": "primary", "ua": "Основний", "en": "Primary"},
	{"id": "secondary", "ua": "Додатковий", "en": "Secondary"},
	{"id": "accent", "ua": "Акцент", "en": "Accent"},
	{"id": "all", "ua": "Усі зони", "en": "All Zones"},
]

const FILTER_MODES := [
	{"id": "all", "ua": "Усі", "en": "All"},
	{"id": "freestyle", "ua": "Фрістайл", "en": "Freestyle"},
	{"id": "tactical", "ua": "Інші класи", "en": "Other Classes"},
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
var _short_mode: bool = false
var _last_ui_scale: float = -1.0
var _left_drawer_open: bool = true
var _right_drawer_open: bool = true
var _left_target_w: float = 224.0
var _right_target_w: float = 372.0
var _launching_flight: bool = false
var _prev_spin_mode: int = PreviewScript.SpinMode.IDLE

# Stage 3 Paint & PBR Material state
var _saved_config: ConfigScript = null
var _working_config: ConfigScript = null
var _paint_scope: String = "zone"
var _whole_role: String = "primary"
var _paint_group: String = "body_frame"
var _front_rear_half: String = "front"
var _active_paint_zone: String = "body_primary"
var _eyedropper_3d_mode: bool = false
var _active_color_picker: ColorPickerWidget = null
var _active_material_selector: MaterialSelectorWidget = null

# Stage 4 Livery, Sticker Editor & Undo/Redo History state
var _history: HistoryScript = HistoryScript.new()
var _selected_sticker_uid: String = ""
var _sticker_place_3d_mode: bool = false
var _live_dragging_sticker: bool = false
var _active_livery_editor: LiveryEditorWidget = null
var _active_sticker_editor: StickerEditorWidget = null

# Stage 5 Modular Parts, LEDs & Telemetry Comparison widgets
var _active_parts_editor: PartsEditorWidget = null
var _active_lighting_editor: LightingEditorWidget = null
var _active_stats_panel: StatsPanelWidget = null
var _tuning_readout := ""
var _menu_frame_overlay: Control = null

# Stage 6 Design Presets, Smart Design Generator, My Builds & 3D Studio Thumbnail Renderer
var _thumb_renderer: ThumbRendererScript = null
var _presets_favs_only := false
var _active_presets_editor: PresetsEditorWidget = null
var _presets_subtab: String = "presets"
var _active_preset_id: String = ""
var _active_build_id: String = ""
var _gen_mode: String = "dark_premium"
var _gen_locks: Dictionary = DesignGenScript.make_default_locks()
var _last_gen_palette: Dictionary = {}

# Stage 8 Premium Features: Photo Mode, Exploded View, Before/After, Wear & Dirt, Favorites, Quick Studio
var _exploded_overlay: ExplodedOverlayWidget = null
var _photo_mode: PhotoModeWidget = null
var _active_quick_editor: QuickEditorWidget = null
var _quick_subtab: String = "quick"
var _before_after_active: bool = false

# Core 3D preview & audio controller
var _curtain: ColorRect
var _preview: PreviewScript = null
var _audio: WorkshopAudioScript = null

# UI references
var _hud_margin: MarginContainer = null
var _hud_root: VBoxContainer = null
var _restore_ui_btn: Button = null

# Top bar
var _top_bar_panel: PanelContainer = null
var _top_bar_hbox: HBoxContainer = null
var _back_btn: Button = null
var _title_lbl: Label = null
var _drone_header_lbl: Label = null
var _dirty_badge: Label = null
var _lighting_row: HBoxContainer = null
var _lighting_cycle_btn: Button = null
var _lighting_buttons: Dictionary = {} # mode_id -> Button
var _toggle_left_btn: Button = null
var _toggle_right_btn: Button = null
var _undo_btn: Button = null
var _redo_btn: Button = null
var _before_after_btn: Button = null
var _reset_design_btn: Button = null
var _quality_btn: Button = null
var _lang_btn: Button = null
var _photo_mode_btn: Button = null
var _hide_ui_btn: Button = null

# Left rail
var _left_panel: PanelContainer = null
var _cat_vbox: VBoxContainer = null
var _category_buttons: Dictionary = {} # cat_id -> Button
var _category_badges: Dictionary = {}  # cat_id -> Label

# Center overlays
var _focus_pill: PanelContainer = null
var _focus_pill_lbl: Label = null
var _hint_lbl: Label = null
var _cam_panel: PanelContainer = null
var _cam_vbox: VBoxContainer = null
var _cam_views_row: HBoxContainer = null
var _cam_actions_row: HBoxContainer = null
var _view_buttons: Dictionary = {}     # view_id -> Button
var _auto_rotate_btn: Button = null
var _spin_btn: Button = null
var _assembly_btn: Button = null
var _reset_cam_btn: Button = null
var _highlight_toggle_btn: Button = null

# Right inspector panel
var _right_panel: PanelContainer = null
var _inspector_vbox: VBoxContainer = null

# Bottom bar
var _bottom_panel: PanelContainer = null
var _bottom_outer: HBoxContainer = null
var _filter_col: VBoxContainer = null
var _filter_buttons: Dictionary = {}
var _drone_strip_scroll: ScrollContainer = null
var _drone_strip_hbox: HBoxContainer = null
var _drone_cards: Dictionary = {}      # preset_idx -> Button
var _act_col: VBoxContainer = null
var _act_top_row: HBoxContainer = null
var _cancel_btn: Button = null
var _apply_btn: Button = null
var _test_flight_btn: Button = null
var _toast_panel: PanelContainer = null
var _status_toast_lbl: Label = null

# Tracked non-blocking micro-animation tweens
var _toast_tween: Tween = null
var _inspector_tween: Tween = null
var _left_drawer_tween: Tween = null
var _right_drawer_tween: Tween = null
var _dirty_pulse_tween: Tween = null


func _ready() -> void:
	FullVersion.access_changed.connect(func():
		_rebuild_drone_strip()
		_rebuild_inspector()
		_update_header_state()
	)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ThemeTokens.update_viewport_metrics(get_viewport_rect().size)
	_resolve_initial_preset()
	_build_ui()
	_connect_preview_signals()
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null:
		if gfx.has_signal("quality_changed") and not gfx.quality_changed.is_connected(_on_graphics_quality_changed):
			gfx.quality_changed.connect(_on_graphics_quality_changed)
		if gfx.has_signal("eco_mode_changed") and not gfx.eco_mode_changed.is_connected(_on_graphics_eco_changed):
			gfx.eco_mode_changed.connect(_on_graphics_eco_changed)
	_load_preview_drone(_preview_preset, true)
	_reveal_studio()
	_apply_responsive_layout()
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_refresh_all_texts()


func _process(delta: float) -> void:
	if _audio != null and _preview != null:
		_audio.update_propeller_spin(_preview.get_normalized_rpm(), delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()


func _handle_back_action() -> void:
	if _photo_mode != null and _photo_mode.is_photo_mode_active():
		set_photo_mode_active(false)
		return
	if _eyedropper_3d_mode:
		_eyedropper_3d_mode = false
		if _active_color_picker != null and is_instance_valid(_active_color_picker):
			_active_color_picker.set_3d_eyedropper_active(false)
		return
	if _sticker_place_3d_mode:
		_sticker_place_3d_mode = false
		if _preview != null:
			_preview.set_surface_pick_no_focus(false)
		if _active_sticker_editor != null and is_instance_valid(_active_sticker_editor):
			_active_sticker_editor.set_place_3d_active(false)
		return
	if _ui_hidden:
		_set_ui_hidden(false)
		return
	if _compact_mode and (_left_drawer_open or _right_drawer_open):
		set_drawers_open(false, false, true)
		return
	_on_back_pressed()


func _on_graphics_quality_changed(lvl: int) -> void:
	if _preview != null:
		_preview.apply_quality_settings(lvl)
	if _thumb_renderer != null:
		_thumb_renderer.apply_quality_level(lvl)
		if _active_presets_editor != null:
			_rebuild_inspector()
	_refresh_quality_button()


func _on_graphics_eco_changed(_enabled: bool) -> void:
	if _preview != null:
		_preview.apply_quality_settings()
	_refresh_quality_button()


func refresh_safe_area() -> void:
	if _hud_margin != null and _hud_margin.has_method("_refresh"):
		_hud_margin.call("_refresh")
	if _photo_mode != null:
		_photo_mode.refresh_safe_area()
	_update_restore_btn_safe_position()
	if _menu_frame_overlay != null:
		_menu_frame_overlay.queue_redraw()


func _resolve_initial_preset() -> void:
	_initial_preset = clampi(Global.drone_preset, 0, maxi(DroneCatalog.count() - 1, 0))
	var requested := int(Global.get("workshop_initial_preset")) if Global.get("workshop_initial_preset") != null else -1
	if requested >= 0 and requested < DroneCatalog.count():
		_preview_preset = requested
		Global.set("workshop_initial_preset", -1)
	else:
		_preview_preset = _initial_preset


func _reveal_studio() -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var fade := create_tween()
	fade.tween_property(_curtain, "modulate:a", 0.0, 0.18)
	fade.tween_callback(_curtain.queue_free)


func _read_safe_area() -> Dictionary:
	var vp := get_viewport_rect().size
	var safe := MenuUI.get_safe_margins(vp)
	if OS.get_name() == "iOS" or OS.has_environment("IPHONE_SAFE_AREA") \
			or OS.has_environment("SIMULATE_IOS") or OS.has_environment("QA_SIMULATE_IOS"):
		var notch := MenuUI.mobile_notch_insets(vp)
		safe["left"] = maxf(float(safe.get("left", 0.0)), notch.x)
		safe["top"] = maxf(float(safe.get("top", 0.0)), notch.y)
		safe["right"] = maxf(float(safe.get("right", 0.0)), notch.z)
		safe["bottom"] = maxf(float(safe.get("bottom", 0.0)), notch.w) + maxf(26.0, 26.0 / maxf(get_viewport().get_screen_transform().get_scale().y, 0.1))
	return safe


# ==============================================================================
# UI CONSTRUCTION
# ==============================================================================
func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 1. Main Menu tone backdrop strictly BEHIND the 3D viewport
	var bg := ColorRect.new()
	bg.name = "BackdropFallback"
	bg.color = ThemeTokens.bg()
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

	_curtain = ColorRect.new()
	_curtain.name = "StudioCurtain"
	_curtain.color = Color("0D1117")
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_curtain)

	# 2b. Single shared offscreen 3D studio thumbnail renderer (zero per-card SubViewports!)
	_thumb_renderer = ThumbRendererScript.new()
	_thumb_renderer.name = "WorkshopThumbnailRenderer"
	add_child(_thumb_renderer)

	# 2c. Contextual workshop audio feedback & bench propeller loop
	_audio = WorkshopAudioScript.new()
	_audio.name = "WorkshopAudio"
	add_child(_audio)

	# 2d. Interactive 3D-to-2D callout overlay for Exploded View (ASSEMBLY)
	_exploded_overlay = ExplodedOverlayWidget.new()
	_exploded_overlay.name = "WorkshopExplodedOverlay"
	_exploded_overlay.bind_preview(_preview)
	_exploded_overlay.callout_clicked.connect(_on_exploded_callout_clicked)
	add_child(_exploded_overlay)

	# 3. Safe-area responsive overlay HUD
	_hud_margin = SafeMargins.new(_read_safe_area, Vector4i(12, 8, 12, 8))
	_hud_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_margin.z_index = 1
	add_child(_hud_margin)

	_hud_root = VBoxContainer.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.add_theme_constant_override("separation", 8)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_margin.add_child(_hud_root)

	_hud_root.add_child(_build_top_bar())
	_hud_root.add_child(_build_middle_row())
	_hud_root.add_child(_build_bottom_bar())

	# 3b. Signature Main Menu corner-bracket frame overlay (Feel FPV Desktop / Volt Monolith Mobile)
	_menu_frame_overlay = Control.new()
	_menu_frame_overlay.name = "MenuFrameOverlay"
	_menu_frame_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_frame_overlay.draw.connect(func():
		ThemeTokens.draw_menu_frame_overlay(_menu_frame_overlay, _read_safe_area())
	)
	add_child(_menu_frame_overlay)

	# 4. Floating restore button visible only in Fullscreen / Hide UI mode
	_restore_ui_btn = Button.new()
	_restore_ui_btn.name = "RestoreUIButton"
	_restore_ui_btn.visible = false
	_restore_ui_btn.custom_minimum_size = Vector2(ThemeTokens.sz(172, 164), ThemeTokens.btn_h(44))
	_restore_ui_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	_restore_ui_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_restore_ui_btn.offset_left = -200
	_restore_ui_btn.offset_top = 18
	_restore_ui_btn.offset_right = -18
	_restore_ui_btn.offset_bottom = 62
	ThemeTokens.apply_button(_restore_ui_btn, "selected", 999, ThemeTokens.gap(14), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(_restore_ui_btn, "show_ui", 20, false)
	_restore_ui_btn.pressed.connect(func(): _set_ui_hidden(false))
	add_child(_restore_ui_btn)

	# 5. Stage 8 Dedicated Photo Mode Studio Overlay
	_photo_mode = PhotoModeWidget.new()
	_photo_mode.name = "WorkshopPhotoMode"
	_photo_mode.z_index = 2
	add_child(_photo_mode)
	_photo_mode.setup(_preview, Callable(self, "_read_safe_area"))
	_photo_mode.photo_mode_closed.connect(_on_photo_mode_closed)
	_photo_mode.snapshot_saved.connect(_on_photo_snapshot_saved)
	_photo_mode.spin_cycle_requested.connect(_on_cycle_spin)
	_photo_mode.explode_toggle_requested.connect(_on_toggle_exploded_view)


func _build_top_bar() -> Control:
	var bar := PanelContainer.new()
	_top_bar_panel = bar
	bar.name = "TopBar"
	bar.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(10), ThemeTokens.gap(6)))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var h := HBoxContainer.new()
	_top_bar_hbox = h
	h.add_theme_constant_override("separation", ThemeTokens.gap(6))
	bar.add_child(h)

	var sq := ThemeTokens.btn_h(42)

	_back_btn = Button.new()
	_back_btn.name = "BackButton"
	_back_btn.custom_minimum_size = Vector2(ThemeTokens.sz(108, 96), sq)
	_back_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.apply_button(_back_btn, "default", -1, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(_back_btn, "back", 19, false)
	_back_btn.pressed.connect(_on_back_pressed)
	h.add_child(_back_btn)

	# Compact slide-out drawer toggle for Left Category Rail (mobile / narrow screens)
	_toggle_left_btn = Button.new()
	_toggle_left_btn.name = "ToggleLeftPanelButton"
	_toggle_left_btn.text = ""
	_toggle_left_btn.custom_minimum_size = Vector2(sq, sq)
	_toggle_left_btn.visible = false
	ThemeTokens.apply_button(_toggle_left_btn, "ghost", -1, 6, 6)
	ThemeTokens.set_button_icon(_toggle_left_btn, "menu", 22, true)
	_toggle_left_btn.pressed.connect(_on_toggle_left_drawer)
	h.add_child(_toggle_left_btn)

	# Title & active drone readout (flexible width so long names never overflow on mobile)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 1)
	h.add_child(title_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", ThemeTokens.gap(8))
	title_box.add_child(title_row)

	_title_lbl = ThemeTokens.make_label("DRONE WORKSHOP", ThemeTokens.fs(17), ThemeTokens.text_primary(), "display")
	_title_lbl.clip_text = false
	title_row.add_child(_title_lbl)

	_dirty_badge = ThemeTokens.make_label("", ThemeTokens.fs(13), ThemeTokens.warning(), "mono")
	title_row.add_child(_dirty_badge)

	_drone_header_lbl = ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	_drone_header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drone_header_lbl.clip_text = true
	title_box.add_child(_drone_header_lbl)

	# 5-mode studio lighting switcher (full row on desktop, compact cycle pill on mobile)
	_lighting_row = HBoxContainer.new()
	_lighting_row.name = "LightingSwitcher"
	_lighting_row.add_theme_constant_override("separation", ThemeTokens.gap(4))
	h.add_child(_lighting_row)

	for mode_id in EnvScript.MODE_ORDER:
		var btn := Button.new()
		btn.name = "LightBtn_" + mode_id
		btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
		btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(btn, "ghost", 999, ThemeTokens.gap(11), ThemeTokens.gap(4))
		btn.pressed.connect(_on_lighting_mode_pressed.bind(mode_id))
		_lighting_row.add_child(btn)
		_lighting_buttons[mode_id] = btn

	_lighting_cycle_btn = Button.new()
	_lighting_cycle_btn.name = "LightingCycleButton"
	_lighting_cycle_btn.custom_minimum_size = Vector2(ThemeTokens.sz(108, 96), sq)
	_lighting_cycle_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	_lighting_cycle_btn.visible = false
	ThemeTokens.apply_button(_lighting_cycle_btn, "selected", 999, ThemeTokens.gap(12), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(_lighting_cycle_btn, "sun", 18, false)
	_lighting_cycle_btn.pressed.connect(func():
		if _preview != null and _preview.get_studio_environment() != null:
			var nxt := _preview.get_studio_environment().cycle_lighting_mode(1)
			_show_toast(EnvScript.get_mode_description(nxt, ThemeTokens.is_en()), ThemeTokens.accent())
	)
	h.add_child(_lighting_cycle_btn)

	# Interactive Quality tier switcher (LOW -> MEDIUM -> HIGH synced with Graphics & QualityManager)
	_quality_btn = Button.new()
	_quality_btn.name = "QualityCycleButton"
	_quality_btn.custom_minimum_size = Vector2(ThemeTokens.sz(58, 52), sq)
	_quality_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_quality_btn, "ghost", 999, ThemeTokens.gap(10), ThemeTokens.gap(5))
	_quality_btn.pressed.connect(_on_cycle_quality_pressed)
	h.add_child(_quality_btn)

	_undo_btn = Button.new()
	_undo_btn.name = "UndoButton"
	_undo_btn.text = ""
	_undo_btn.disabled = true
	_undo_btn.custom_minimum_size = Vector2(sq, sq)
	ThemeTokens.apply_button(_undo_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_undo_btn, "undo", 21, true)
	_undo_btn.pressed.connect(_on_undo_pressed)
	h.add_child(_undo_btn)

	_redo_btn = Button.new()
	_redo_btn.name = "RedoButton"
	_redo_btn.text = ""
	_redo_btn.disabled = true
	_redo_btn.custom_minimum_size = Vector2(sq, sq)
	ThemeTokens.apply_button(_redo_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_redo_btn, "redo", 21, true)
	_redo_btn.pressed.connect(_on_redo_pressed)
	h.add_child(_redo_btn)

	# Stage 8-C: Hold-to-compare Before / After button
	_before_after_btn = Button.new()
	_before_after_btn.name = "BeforeAfterButton"
	_before_after_btn.text = ""
	_before_after_btn.disabled = true
	_before_after_btn.custom_minimum_size = Vector2(sq, sq)
	_before_after_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(_before_after_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_before_after_btn, "compare", 21, true)
	_before_after_btn.button_down.connect(func(): set_before_after_active(true))
	_before_after_btn.button_up.connect(func(): set_before_after_active(false))
	_before_after_btn.focus_exited.connect(func():
		if _before_after_active:
			set_before_after_active(false)
	)
	h.add_child(_before_after_btn)

	_reset_design_btn = Button.new()
	_reset_design_btn.name = "ResetDesignButton"
	_reset_design_btn.text = ""
	_reset_design_btn.custom_minimum_size = Vector2(sq, sq)
	_reset_design_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(_reset_design_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_reset_design_btn, "reset", 21, true)
	_reset_design_btn.pressed.connect(_on_reset_design_pressed)
	h.add_child(_reset_design_btn)

	_lang_btn = Button.new()
	_lang_btn.name = "LanguageToggleButton"
	_lang_btn.custom_minimum_size = Vector2(ThemeTokens.sz(50, 46), sq)
	_lang_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_lang_btn, "ghost", 10, ThemeTokens.gap(8), ThemeTokens.gap(5))
	_lang_btn.pressed.connect(_on_toggle_language)
	h.add_child(_lang_btn)

	_toggle_right_btn = Button.new()
	_toggle_right_btn.name = "ToggleRightPanelButton"
	_toggle_right_btn.text = ""
	_toggle_right_btn.custom_minimum_size = Vector2(sq, sq)
	_toggle_right_btn.visible = false
	ThemeTokens.apply_button(_toggle_right_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_toggle_right_btn, "inspector", 22, true)
	_toggle_right_btn.pressed.connect(_on_toggle_right_drawer)
	h.add_child(_toggle_right_btn)

	# Stage 8-A: Dedicated Studio Photo Mode button
	_photo_mode_btn = Button.new()
	_photo_mode_btn.name = "PhotoModeButton"
	_photo_mode_btn.text = ""
	_photo_mode_btn.custom_minimum_size = Vector2(sq, sq)
	ThemeTokens.apply_button(_photo_mode_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_photo_mode_btn, "camera_photo", 22, true)
	_photo_mode_btn.pressed.connect(func(): set_photo_mode_active(true))
	h.add_child(_photo_mode_btn)

	_hide_ui_btn = Button.new()
	_hide_ui_btn.name = "HideUIButton"
	_hide_ui_btn.text = ""
	_hide_ui_btn.custom_minimum_size = Vector2(sq, sq)
	ThemeTokens.apply_button(_hide_ui_btn, "ghost", 10, 6, 6)
	ThemeTokens.set_button_icon(_hide_ui_btn, "hide_ui", 21, true)
	_hide_ui_btn.pressed.connect(func(): _set_ui_hidden(true))
	h.add_child(_hide_ui_btn)

	return bar


func _build_middle_row() -> Control:
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", ThemeTokens.gap(10))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left Category Rail (clips cleanly during smooth mobile slide-out drawer animation)
	_left_panel = PanelContainer.new()
	_left_panel.name = "LeftCategoryPanel"
	_left_panel.clip_contents = true
	_left_panel.custom_minimum_size = Vector2(ThemeTokens.sz(220, 200), 0)
	_left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(8), ThemeTokens.gap(8)))
	row.add_child(_left_panel)

	var left_scroll := ScrollContainer.new()
	left_scroll.scroll_deadzone = 6
	left_scroll.clip_contents = true
	left_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	left_scroll.child_entered_tree.connect(_prepare_scroll_child)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_panel.add_child(left_scroll)

	var cat_vbox := VBoxContainer.new()
	_cat_vbox = cat_vbox
	cat_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_vbox.add_theme_constant_override("separation", ThemeTokens.gap(6))
	left_scroll.add_child(cat_vbox)

	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var btn := Button.new()
		btn.name = "CatBtn_" + cid
		btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(btn, "ghost", -1, ThemeTokens.gap(10), ThemeTokens.gap(6))
		ThemeTokens.set_button_icon(btn, str(cat["icon_id"]), 20, false)
		btn.pressed.connect(_on_category_selected.bind(cid))

		var badge := ThemeTokens.make_label("", ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
		badge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		badge.offset_left = -ThemeTokens.sz(54, 44)
		badge.offset_right = -ThemeTokens.gap(8)
		badge.offset_top = -ThemeTokens.sz(14, 12)
		badge.offset_bottom = ThemeTokens.sz(14, 12)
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
	center.add_theme_constant_override("separation", ThemeTokens.gap(6))
	row.add_child(center)

	# Top center subtle focus pill
	var top_center := HBoxContainer.new()
	top_center.alignment = BoxContainer.ALIGNMENT_CENTER
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(top_center)

	_focus_pill = PanelContainer.new()
	_focus_pill.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
			ThemeTokens.panel_dark(), ThemeTokens.border_strong(), ThemeTokens.gap(16), ThemeTokens.gap(6)))
	_focus_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_pill_lbl = ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.text_primary(), "mono")
	_focus_pill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_pill.add_child(_focus_pill_lbl)
	top_center.add_child(_focus_pill)

	# Open 3D touch/mouse area
	var open_stage := Control.new()
	open_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	open_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(open_stage)
	_exploded_overlay.stage = open_stage
	center.item_rect_changed.connect(_sync_camera_stage)
	center.visibility_changed.connect(_sync_camera_stage)
	open_stage.resized.connect(_sync_camera_stage)

	# Sleek pill-backed toast above camera controls (readable in both DAYLIGHT & NIGHT)
	var toast_wrap := HBoxContainer.new()
	toast_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(toast_wrap)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "StatusToastPill"
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_toast_panel.modulate.a = 0.0
	_toast_panel.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
			ThemeTokens.panel_dark(), ThemeTokens.border_accent(), ThemeTokens.gap(16), ThemeTokens.gap(7)))
	toast_wrap.add_child(_toast_panel)

	_status_toast_lbl = ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.success(), "bold")
	_status_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_status_toast_lbl)

	# Subtle interaction hint
	_hint_lbl = ThemeTokens.make_label("", ThemeTokens.fs(13), ThemeTokens.text_muted(), "ui")
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_hint_lbl)

	# Quick Camera Views & Showcase Action Strip
	var cam_bar_wrap := HBoxContainer.new()
	cam_bar_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	cam_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(cam_bar_wrap)

	var cam_panel := PanelContainer.new()
	_cam_panel = cam_panel
	cam_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(10), ThemeTokens.gap(7)))
	cam_bar_wrap.add_child(cam_panel)

	var cam_vbox := VBoxContainer.new()
	_cam_vbox = cam_vbox
	cam_vbox.add_theme_constant_override("separation", ThemeTokens.gap(6))
	cam_panel.add_child(cam_vbox)

	var views_row := HBoxContainer.new()
	_cam_views_row = views_row
	views_row.alignment = BoxContainer.ALIGNMENT_CENTER
	views_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	cam_vbox.add_child(views_row)

	var cam_h := ThemeTokens.btn_h(40)
	for vid in CamScript.VIEW_ORDER:
		var vbtn := Button.new()
		vbtn.name = "CamView_" + vid
		vbtn.custom_minimum_size = Vector2(ThemeTokens.sz(48, 42), cam_h)
		vbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(vbtn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		vbtn.pressed.connect(_on_quick_view_pressed.bind(vid))
		views_row.add_child(vbtn)
		_view_buttons[vid] = vbtn

	var actions_row := HBoxContainer.new()
	_cam_actions_row = actions_row
	actions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	actions_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	cam_vbox.add_child(actions_row)

	_auto_rotate_btn = Button.new()
	_auto_rotate_btn.name = "AutoRotateButton"
	_auto_rotate_btn.custom_minimum_size = Vector2(0, cam_h)
	_auto_rotate_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_auto_rotate_btn, "selected", 8, ThemeTokens.gap(11), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(_auto_rotate_btn, "rotate", 18, false)
	_auto_rotate_btn.pressed.connect(_on_toggle_auto_rotate)
	actions_row.add_child(_auto_rotate_btn)

	_spin_btn = Button.new()
	_spin_btn.name = "SpinPropsButton"
	_spin_btn.custom_minimum_size = Vector2(0, cam_h)
	_spin_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_spin_btn, "ghost", 8, ThemeTokens.gap(11), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(_spin_btn, "propeller", 18, false)
	_spin_btn.pressed.connect(_on_cycle_spin)
	actions_row.add_child(_spin_btn)

	# Stage 8-B: Exploded View (ASSEMBLY) toggle
	_assembly_btn = Button.new()
	_assembly_btn.name = "AssemblyExplodeButton"
	_assembly_btn.custom_minimum_size = Vector2(0, cam_h)
	_assembly_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_assembly_btn, "ghost", 8, ThemeTokens.gap(11), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(_assembly_btn, "explode", 18, false)
	_assembly_btn.pressed.connect(_on_toggle_exploded_view)
	actions_row.add_child(_assembly_btn)

	_highlight_toggle_btn = Button.new()
	_highlight_toggle_btn.name = "HighlightToggleButton"
	_highlight_toggle_btn.custom_minimum_size = Vector2(0, cam_h)
	_highlight_toggle_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_highlight_toggle_btn, "selected", 8, ThemeTokens.gap(11), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(_highlight_toggle_btn, "sparkle", 18, false)
	_highlight_toggle_btn.pressed.connect(_on_toggle_highlight)
	actions_row.add_child(_highlight_toggle_btn)

	_reset_cam_btn = Button.new()
	_reset_cam_btn.name = "ResetCamButton"
	_reset_cam_btn.custom_minimum_size = Vector2(cam_h, cam_h)
	_reset_cam_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_reset_cam_btn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(_reset_cam_btn, "crosshair", 19, false)
	_reset_cam_btn.pressed.connect(_on_reset_camera)
	actions_row.add_child(_reset_cam_btn)

	# Right Context Inspector Panel (clips cleanly during smooth mobile slide-out drawer animation)
	_right_panel = PanelContainer.new()
	_right_panel.name = "RightInspectorPanel"
	_right_panel.clip_contents = true
	_right_panel.custom_minimum_size = Vector2(ThemeTokens.sz(380, 320), 0)
	_right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(12), ThemeTokens.gap(10)))
	row.add_child(_right_panel)

	var right_scroll := ScrollContainer.new()
	right_scroll.scroll_deadzone = 6
	right_scroll.follow_focus = true
	right_scroll.clip_contents = true
	right_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	right_scroll.child_entered_tree.connect(_prepare_scroll_child)
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_panel.add_child(right_scroll)

	_inspector_vbox = VBoxContainer.new()
	_inspector_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_vbox.add_theme_constant_override("separation", ThemeTokens.gap(10))
	right_scroll.add_child(_inspector_vbox)

	return row


# Editors rebuild nested tabs and cards on demand.
func _prepare_scroll_child(child: Node) -> void:
	if child is BaseButton or child is PanelContainer or child is Panel:
		if child.mouse_filter == Control.MOUSE_FILTER_STOP:
			child.mouse_filter = Control.MOUSE_FILTER_PASS
	if child is Control and not child is ScrollBar:
		if not child.child_entered_tree.is_connected(_prepare_scroll_child):
			child.child_entered_tree.connect(_prepare_scroll_child)


func _build_bottom_bar() -> Control:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.name = "BottomStrip"
	_bottom_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(10), ThemeTokens.gap(8)))
	_bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var outer := HBoxContainer.new()
	_bottom_outer = outer
	outer.add_theme_constant_override("separation", ThemeTokens.gap(18))
	_bottom_panel.add_child(outer)

	# Left filter stack
	var filter_col := VBoxContainer.new()
	_filter_col = filter_col
	filter_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	filter_col.alignment = BoxContainer.ALIGNMENT_CENTER
	filter_col.add_theme_constant_override("separation", ThemeTokens.gap(4))
	outer.add_child(filter_col)

	for fm in FILTER_MODES:
		var fid: String = str(fm["id"])
		var fbtn := Button.new()
		fbtn.name = "FilterBtn_" + fid
		fbtn.custom_minimum_size = Vector2(ThemeTokens.sz(128, 112), ThemeTokens.sz(32, 30))
		fbtn.clip_text = true
		fbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		fbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(fbtn, "selected" if fid == _drone_filter else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(3))
		fbtn.pressed.connect(_on_filter_selected.bind(fid))
		filter_col.add_child(fbtn)
		_filter_buttons[fid] = fbtn

	# Horizontal scrollable fleet carousel
	var strip_scroll := ScrollContainer.new()
	strip_scroll.scroll_deadzone = 6
	strip_scroll.clip_contents = true
	strip_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	strip_scroll.child_entered_tree.connect(_prepare_scroll_child)
	_drone_strip_scroll = strip_scroll
	strip_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_scroll.custom_minimum_size = Vector2(0, ThemeTokens.sz(98, 92))
	outer.add_child(strip_scroll)

	_drone_strip_hbox = HBoxContainer.new()
	_drone_strip_hbox.add_theme_constant_override("separation", ThemeTokens.gap(8))
	_drone_strip_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	strip_scroll.add_child(_drone_strip_hbox)

	# Action buttons on right: Cancel / Apply / Test Flight
	var act_col := VBoxContainer.new()
	_act_col = act_col
	act_col.add_theme_constant_override("separation", ThemeTokens.gap(6))
	act_col.alignment = BoxContainer.ALIGNMENT_CENTER
	outer.add_child(act_col)

	var top_acts := HBoxContainer.new()
	_act_top_row = top_acts
	top_acts.add_theme_constant_override("separation", ThemeTokens.gap(6))
	act_col.add_child(top_acts)

	var act_h := ThemeTokens.btn_h(44)

	_cancel_btn = Button.new()
	_cancel_btn.name = "CancelButton"
	_cancel_btn.custom_minimum_size = Vector2(ThemeTokens.sz(122, 108), act_h)
	_cancel_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_cancel_btn, "ghost", 9, ThemeTokens.gap(12), ThemeTokens.gap(6))
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	top_acts.add_child(_cancel_btn)

	_apply_btn = Button.new()
	_apply_btn.name = "ApplyButton"
	_apply_btn.custom_minimum_size = Vector2(ThemeTokens.sz(154, 134), act_h)
	_apply_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(_apply_btn, "primary", 9, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(_apply_btn, "check", 18, false)
	_apply_btn.pressed.connect(_on_apply_pressed)
	top_acts.add_child(_apply_btn)

	_test_flight_btn = Button.new()
	_test_flight_btn.name = "TestFlightButton"
	_test_flight_btn.custom_minimum_size = Vector2(ThemeTokens.sz(282, 248), act_h)
	_test_flight_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.apply_button(_test_flight_btn, "accent_orange", 9, ThemeTokens.gap(14), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(_test_flight_btn, "play", 18, false)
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
	_preview.surface_clicked.connect(_on_preview_surface_clicked)
	_preview.spin_mode_changed.connect(_on_spin_mode_changed)
	_preview.exploded_view_changed.connect(_on_exploded_view_changed)
	_history.history_changed.connect(_on_history_changed)

	var cam := _preview.get_workshop_camera()
	if cam != null:
		cam.view_changed.connect(_on_camera_view_changed)
		cam.auto_rotate_changed.connect(_on_auto_rotate_changed)

	var env := _preview.get_studio_environment()
	if env != null:
		env.lighting_mode_changed.connect(_on_lighting_mode_changed)
		env.environment_style_changed.connect(_on_env_style_changed)


func _load_preview_drone(preset_idx: int, snap_camera: bool = true) -> void:
	_preview_preset = clampi(preset_idx, 0, maxi(DroneCatalog.count() - 1, 0))
	_selected_zone = ""
	_selected_mesh_name = ""
	_eyedropper_3d_mode = false
	_sticker_place_3d_mode = false
	_live_dragging_sticker = false
	_before_after_active = false
	_active_preset_id = ""
	_active_build_id = ""
	var did := str(DroneCatalog.preset(_preview_preset).get("id", ""))
	_saved_config = CustomizationScript.get_active_config(_preview_preset, did)
	_working_config = _saved_config.clone_config()
	_last_gen_palette = _working_config.scheme_colors.duplicate()
	if _thumb_renderer != null:
		_thumb_renderer.cancel_pending()
	_history.reset(_working_config)
	_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	if _preview != null:
		_preview.set_surface_pick_no_focus(false)
		_preview.load_drone(_preview_preset, snap_camera)
		_preview.apply_configuration(_working_config)
	_ensure_valid_active_paint_zone()
	_update_header_state()
	_update_drone_card_styles()
	call_deferred("_scroll_to_active_drone_card")


func _ensure_valid_active_paint_zone() -> void:
	if _preview == null:
		return
	var zmap: Dictionary = _preview.get_classification().get("zone_to_meshes", {})
	if PartClassifier.is_paintable_zone(_active_paint_zone) and zmap.has(_active_paint_zone) \
			and not (zmap[_active_paint_zone] as Array).is_empty():
		return
	for zid in PartClassifier.PAINTABLE_ZONE_ORDER:
		if zmap.has(zid) and not (zmap[zid] as Array).is_empty():
			_active_paint_zone = zid
			return
	_active_paint_zone = "frame"


func _apply_working_config(live_uid: String = "") -> void:
	if _preview != null and _working_config != null:
		_preview.apply_configuration(_working_config, live_uid)
	if _active_color_picker != null and is_instance_valid(_active_color_picker) and _working_config != null:
		_active_color_picker.set_config_colors(_working_config.get_used_colors())
	if _active_stats_panel != null and is_instance_valid(_active_stats_panel) and _working_config != null and _saved_config != null:
		var is_compact := (_active_category != "drones")
		_active_stats_panel.set_comparison_data(
			_preview_preset, _saved_config.get_parts(), _working_config.get_parts(),
			_working_config.stickers.size(), is_compact
		)
	if _preview != null:
		_update_category_badges(_preview.get_classification())
	_update_header_state()
	_refresh_sticker_badge()


func _commit_history() -> void:
	if _working_config != null:
		_history.push_state(_working_config)


func _on_history_changed(can_u: bool, can_r: bool) -> void:
	if _undo_btn != null:
		_undo_btn.disabled = not can_u
	if _redo_btn != null:
		_redo_btn.disabled = not can_r


func _on_undo_pressed() -> void:
	var did := str(DroneCatalog.preset(_preview_preset).get("id", ""))
	var prev := _history.undo(_preview_preset, did)
	if prev == null:
		return
	_working_config = prev
	_live_dragging_sticker = false
	if not _selected_sticker_uid.is_empty() and _working_config.find_sticker_index(_selected_sticker_uid) < 0:
		_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_apply_working_config()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_undo_redo(false)
	_show_toast(ThemeTokens.tx("Скасовано дію (Undo)", "Action undone"), ThemeTokens.text_secondary())


func _on_redo_pressed() -> void:
	var did := str(DroneCatalog.preset(_preview_preset).get("id", ""))
	var nxt := _history.redo(_preview_preset, did)
	if nxt == null:
		return
	_working_config = nxt
	_live_dragging_sticker = false
	if not _selected_sticker_uid.is_empty() and _working_config.find_sticker_index(_selected_sticker_uid) < 0:
		_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_apply_working_config()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_undo_redo(true)
	_show_toast(ThemeTokens.tx("Повернено дію (Redo)", "Action redone"), ThemeTokens.text_secondary())


func _refresh_sticker_badge() -> void:
	var lbl := _category_badges.get("stickers") as Label
	if lbl != null and _working_config != null:
		lbl.text = "%d" % _working_config.stickers.size()


func _is_dirty() -> bool:
	if _preview_preset != Global.drone_preset:
		return true
	if _working_config != null and _saved_config != null:
		return not _working_config.equals_config(_saved_config)
	return false


func _scroll_to_active_drone_card() -> void:
	if _drone_strip_scroll == null or not is_instance_valid(_drone_strip_scroll):
		return
	var card := _drone_cards.get(_preview_preset) as Control
	if card == null or not is_instance_valid(card):
		return
	var view_w := _drone_strip_scroll.size.x
	if view_w <= 10.0:
		_drone_strip_scroll.ensure_control_visible(card)
		return
	var c_left := card.position.x
	var c_right := c_left + card.size.x
	var cur := float(_drone_strip_scroll.scroll_horizontal)
	var pad := float(ThemeTokens.gap(10))
	if c_left < cur + pad:
		_drone_strip_scroll.scroll_horizontal = maxi(0, int(c_left - pad))
	elif c_right > cur + view_w - pad:
		_drone_strip_scroll.scroll_horizontal = maxi(0, int(c_right - view_w + pad))


func _on_preview_drone_loaded(_preset_index: int, classification: Dictionary) -> void:
	_update_category_badges(classification)
	_ensure_valid_active_paint_zone()
	if _working_config != null and _preview != null:
		_preview.apply_configuration(_working_config)
	if _active_category != "drones" and _preview != null:
		_preview.focus_category(_active_category)
	_rebuild_inspector()
	_update_focus_pill()


func _on_preview_surface_clicked(hit: Dictionary) -> void:
	if _active_category != "stickers" or _working_config == null or hit.is_empty():
		return
	if not _sticker_place_3d_mode and _selected_sticker_uid.is_empty():
		return
	var zone_id: String = str(hit.get("zone", ""))
	if not StickerManager.is_zone_sticker_eligible(zone_id):
		if _audio != null:
			_audio.play_warning()
		var zlbl := PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en())
		_show_toast(
			ThemeTokens.tx("На «%s» не можна клеїти наклейки (оптика/гвинти/мотори)", "Cannot place stickers on %s (optics/props/motors)") % zlbl,
			ThemeTokens.warning()
		)
		return
	var drone_pos: Vector3 = hit.get("hit_drone_pos", Vector3.ZERO)
	var drone_nrm: Vector3 = hit.get("hit_drone_normal", Vector3.UP)
	var placement := StickerManager.hit_to_sticker_placement(drone_pos, drone_nrm, zone_id)

	if not _selected_sticker_uid.is_empty() and _working_config.find_sticker_index(_selected_sticker_uid) >= 0:
		_working_config.update_sticker(_selected_sticker_uid, placement)
		_live_dragging_sticker = false
		_sticker_place_3d_mode = false
		if _preview != null:
			_preview.set_surface_pick_no_focus(false)
		_commit_history()
		_apply_working_config()
		_rebuild_inspector()
		if _audio != null:
			_audio.play_part_install()
		var face_lbl := StickerManager.get_face_label(int(placement["face"]), ThemeTokens.is_en(), true)
		_show_toast(
			ThemeTokens.tx("Наклейку розміщено на %s (%s)", "Sticker placed on %s (%s)") % [PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en()), face_lbl],
			ThemeTokens.success()
		)


func _on_preview_part_clicked(zone_id: String, mesh_name: String, is_protected: bool) -> void:
	# While inside STICKERS mode, clicks place stickers (handled by _on_preview_surface_clicked)
	if _active_category == "stickers":
		return

	# 3D Eyedropper mode: sample the clicked part's color directly into the Color Picker!
	if _eyedropper_3d_mode and _preview != null:
		var sampled := _preview.sample_zone_color(zone_id, mesh_name)
		_eyedropper_3d_mode = false
		if _active_color_picker != null and is_instance_valid(_active_color_picker):
			_active_color_picker.set_3d_eyedropper_active(false)
			_active_color_picker.set_color(sampled, true)
		_on_picker_color_changed(sampled, true)
		if _audio != null:
			_audio.play_select(1.12)
		_show_toast(
			ThemeTokens.tx("Піпетка: %s", "Eyedropper: %s") % PaletteScript.to_hex(sampled),
			ThemeTokens.accent()
		)
		return

	# While inside PAINT or MATERIALS, clicking a 3D part selects that zone as active paint target!
	if _active_category in ["paint", "materials"]:
		if is_protected or zone_id == "leds":
			if _audio != null:
				_audio.play_warning()
			var prot_lbl := PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en())
			_show_toast(
				ThemeTokens.tx("%s — захищено від фарбування", "%s — protected from paint") % prot_lbl,
				ThemeTokens.warning()
			)
			return
		_active_paint_zone = zone_id
		_selected_zone = zone_id
		_selected_mesh_name = mesh_name
		if _paint_scope == "whole":
			_paint_scope = "zone"
		if _audio != null:
			_audio.play_select(1.06)
		_rebuild_inspector()
		_update_focus_pill()
		_show_toast(
			ThemeTokens.tx("Зона фарбування: %s", "Paint target: %s") % PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en()),
			ThemeTokens.accent()
		)
		return

	_selected_zone = zone_id
	_selected_mesh_name = mesh_name
	var target_cat := PartClassifier.get_category_for_zone(zone_id)
	_active_category = target_cat
	if not is_protected and PartClassifier.is_paintable_zone(zone_id):
		_active_paint_zone = zone_id
	if _audio != null:
		if is_protected:
			_audio.play_warning()
		else:
			_audio.play_select(1.04)
	_update_category_button_styles()
	_rebuild_inspector()
	_update_focus_pill()
	var z_lbl := PartClassifier.get_zone_label(zone_id, ThemeTokens.is_en())
	var msg := (ThemeTokens.tx("Захищена зона: %s", "Protected zone: %s") % z_lbl) if is_protected \
			else (ThemeTokens.tx("Фокус: %s", "Focused: %s") % z_lbl)
	_show_toast(msg, ThemeTokens.warning() if is_protected else ThemeTokens.accent())


func _on_camera_view_changed(_view_id: String) -> void:
	_update_quick_view_styles()
	_update_focus_pill()


func _on_auto_rotate_changed(_enabled: bool) -> void:
	_refresh_studio_action_buttons()


func _on_spin_mode_changed(mode: int) -> void:
	if _audio != null and _prev_spin_mode == PreviewScript.SpinMode.STOPPED and mode != PreviewScript.SpinMode.STOPPED:
		_audio.play_prop_spin_engage()
	_prev_spin_mode = mode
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
	if _thumb_renderer != null:
		_thumb_renderer.cancel_pending()
	if _inspector_vbox == null:
		return
	if _active_category != "tuning" and not _tuning_readout.is_empty():
		_tuning_readout = ""
		_preview.preview_tuning({})
	_active_color_picker = null
	_active_material_selector = null
	_active_livery_editor = null
	_active_sticker_editor = null
	_active_parts_editor = null
	_active_lighting_editor = null
	_active_stats_panel = null
	_active_presets_editor = null
	_active_quick_editor = null
	for ch in _inspector_vbox.get_children():
		ch.queue_free()

	if _active_category == "tuning":
		_populate_tuning_inspector()
	elif _active_category == "quick":
		_populate_quick_inspector()
	elif _active_category == "presets":
		_populate_presets_inspector()
	elif _active_category == "paint":
		_populate_paint_inspector()
	elif _active_category == "materials":
		_populate_materials_inspector()
	elif _active_category == "liveries":
		_populate_liveries_inspector()
	elif _active_category == "stickers":
		_populate_stickers_inspector()
	elif _active_category == "lighting":
		_populate_lighting_inspector()
	elif _active_category in MODULAR_PART_CATEGORIES:
		_populate_parts_inspector()
	elif _active_category == "drones" and _selected_zone.is_empty():
		_populate_drone_specs_inspector()
	else:
		_populate_zone_inspector()

	# Smooth tracked 180ms fade-in transition (non-blocking; kills prior tween cleanly)
	if _inspector_tween != null and _inspector_tween.is_valid():
		_inspector_tween.kill()
	if DisplayServer.get_name() != "headless":
		_inspector_vbox.modulate.a = 0.25
		_inspector_tween = create_tween()
		_inspector_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_inspector_tween.tween_property(_inspector_vbox, "modulate:a", 1.0, 0.18)
	else:
		_inspector_vbox.modulate.a = 1.0


func _populate_tuning_inspector() -> void:
	var ed := TuningEditorWidget.new()
	ed.name = "WorkshopTuningEditor"
	var mounted_preview := bool(_preview.get_hardpoints().get("conventional", false))
	ed.hardware_preview.connect(func(spec: Dictionary, category: String):
		if mounted_preview:
			_preview.preview_tuning(spec)
			_preview.focus_category(category if not category.is_empty() else "drones")
	)
	ed.readout_changed.connect(func(value: String):
		_tuning_readout = value
		_update_focus_pill()
	)
	ed.setup(_preview_preset, mounted_preview)
	if mounted_preview:
		_preview.preview_tuning(ed._eng_spec)
	ed.status_message.connect(func(msg: String, col: Color):
		_show_toast(msg, col)
	)
	_inspector_vbox.add_child(ed)


func _populate_drone_specs_inspector() -> void:
	var en := ThemeTokens.is_en()
	var p := DroneCatalog.preset(_preview_preset)

	# Drone identity header
	var name_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_name(_preview_preset), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(name_lbl)

	var tag_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_tag(_preview_preset), ThemeTokens.fs(13), ThemeTokens.accent(), "mono")
	tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(tag_lbl)

	var desc_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_desc(_preview_preset), ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(desc_lbl)

	_inspector_vbox.add_child(_make_divider())

	# Live telemetry & before/after comparison panel (Section 18)
	_active_stats_panel = StatsPanelWidget.new()
	_active_stats_panel.name = "WorkshopStatsPanel"
	if _working_config != null and _saved_config != null:
		_active_stats_panel.set_comparison_data(
			_preview_preset, _saved_config.get_parts(), _working_config.get_parts(),
			_working_config.stickers.size(), false
		)
	_inspector_vbox.add_child(_active_stats_panel)

	_inspector_vbox.add_child(_make_divider())

	var kv := int(p.get("kv", 0))
	var prop_d := float(p.get("prop_d", 5.0))
	var prop_p := float(p.get("prop_p", 4.3))
	var blades := int(p.get("blades", 3))
	var batt_mah := float(p.get("battery_mah", 1500.0))
	var max_a := float(p.get("battery_max_current", 80.0))

	var motor_line := ("%d KV · %d" % [kv, int(p.get("motor_size", 2207))]) if kv > 0 else ThemeTokens.tx("Реактивна турбіна", "Jet Turbine")
	_add_kv_row(ThemeTokens.tx("Мотори", "Motors"), motor_line)
	_add_kv_row(ThemeTokens.tx("Пропелери", "Propellers"), "%.1f×%.1f\" · %d %s" % [prop_d, prop_p, blades, "bl" if en else "лоп."])
	_add_kv_row(ThemeTokens.tx("Батарея", "Battery"), "%d mAh · %dA" % [int(batt_mah), int(max_a)])
	var mode_role := ThemeTokens.tx("Універсальний / Спеціальний", "Multi-Role / Utility") if DroneCatalog.is_combat(_preview_preset) \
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
	_inspector_vbox.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("СТРУКТУРА 3D-МОДЕЛІ", "3D MODEL STRUCTURE")))
	_add_kv_row(ThemeTokens.tx("Кастомізовані вузли", "Customizable meshes"), str(cust_cnt))
	_add_kv_row(ThemeTokens.tx("Захищені (оптика/мідь)", "Protected (optics/copper)"), str(prot_cnt))

	var tip := ThemeTokens.make_label(
			ThemeTokens.tx("Натисніть на будь-яку деталь 3D-дрона або категорію зліва для наближення.", "Click any 3D drone part or a left category to autofocus."),
			ThemeTokens.fs(13), ThemeTokens.text_muted(), "ui")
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

	var hdr := ThemeTokens.make_label(title_text, ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(hdr)

	var badge_text := ThemeTokens.tx("ЗАХИЩЕНА ЗОНА (НЕ ФАРБУЄТЬСЯ)", "PROTECTED ZONE (UNPAINTABLE)") if is_protected \
			else ThemeTokens.tx("ІНСПЕКЦІЯ 3D-ЗОНИ", "3D ZONE INSPECTION")
	var badge_col := ThemeTokens.warning() if is_protected else ThemeTokens.accent()
	var badge_lbl := ThemeTokens.make_label(badge_text, ThemeTokens.fs(13), badge_col, "mono")
	badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(badge_lbl)

	if not desc_text.is_empty():
		var dlbl := ThemeTokens.make_label(desc_text, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
		dlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_vbox.add_child(dlbl)

	if not _selected_mesh_name.is_empty():
		_add_kv_row(ThemeTokens.tx("Вибраний вузол", "Picked node"), _selected_mesh_name)

	_inspector_vbox.add_child(_make_divider())

	# Quick paint & PBR finish actions for customizable zones
	if not is_protected and _active_category != "lighting":
		var target_z := _selected_zone if (not _selected_zone.is_empty() and PartClassifier.is_paintable_zone(_selected_zone)) \
				else _first_paintable_zone_in_list(zones_to_list, zmap)
		if not target_z.is_empty() and _working_config != null:
			_add_zone_quick_finish_box(target_z)
			_inspector_vbox.add_child(_make_divider())

	# Category-specific live interactive tools
	match _active_category:
		"propellers":
			_add_propeller_spin_controls()
			_inspector_vbox.add_child(_make_divider())
		"camera":
			_add_camera_tilt_widget()
			var fpv_btn := Button.new()
			fpv_btn.text = ThemeTokens.tx("Вигляд із FPV камери", "Switch to FPV Camera View")
			fpv_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
			fpv_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(fpv_btn, "selected", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
			ThemeTokens.set_button_icon(fpv_btn, "cat_camera", 19, false)
			fpv_btn.pressed.connect(func(): _on_quick_view_pressed("FPV"))
			_inspector_vbox.add_child(fpv_btn)
			_inspector_vbox.add_child(_make_divider())
		"lighting":
			var env := _preview.get_studio_environment() if _preview != null else null
			var is_night := env != null and env.get_lighting_mode() == "NIGHT"
			var lbtn := Button.new()
			lbtn.text = ThemeTokens.tx("Повернути студійне світло (STUDIO)", "Return to STUDIO Lighting") if is_night \
					else ThemeTokens.tx("Перевірити LED у темряві (NIGHT)", "Preview LEDs in NIGHT Mode")
			lbtn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
			lbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.apply_button(lbtn, "selected" if not is_night else "default", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
			ThemeTokens.set_button_icon(lbtn, "sun" if is_night else "moon", 19, false)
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
	_inspector_vbox.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ЗОНИ В КАТЕГОРІЇ", "ZONES IN CATEGORY")))

	var found_any := false
	for zid in zones_to_list:
		var meshes: Array = zmap.get(zid, [])
		var cnt := meshes.size()
		if cnt == 0 and zid != _selected_zone:
			continue
		found_any = true
		var zbtn := Button.new()
		zbtn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		zbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		zbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		zbtn.text = "%s  (%d)" % [PartClassifier.get_zone_label(zid, en), cnt]
		ThemeTokens.apply_button(zbtn, "selected" if zid == _selected_zone else "default", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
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
				ThemeTokens.fs(14), ThemeTokens.text_muted(), "ui")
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
		pbtn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		pbtn.text = "%s  (%d)" % [PartClassifier.get_zone_label(prot_id, en), pmeshes.size()]
		ThemeTokens.apply_button(pbtn, "selected" if prot_id == _selected_zone else "ghost", 8, ThemeTokens.gap(12), ThemeTokens.gap(5))
		ThemeTokens.set_button_icon(pbtn, "lock", 17, false)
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
	full_btn.text = ThemeTokens.tx("Показати весь дрон", "Show Full Drone")
	full_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	full_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(full_btn, "ghost", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(full_btn, "crosshair", 18, false)
	full_btn.pressed.connect(func():
		_on_category_selected("drones")
	)
	_inspector_vbox.add_child(full_btn)


# ==============================================================================
# STAGE 3 INSPECTORS: PAINT & PBR MATERIALS
# ==============================================================================
func _first_paintable_zone_in_list(zones: Array[String], zmap: Dictionary) -> String:
	for zid in zones:
		if PartClassifier.is_paintable_zone(zid) and zmap.has(zid) and not (zmap[zid] as Array).is_empty():
			return zid
	return ""


func _add_zone_quick_finish_box(zone_id: String) -> void:
	var en := ThemeTokens.is_en()
	var st := _working_config.get_zone_style(zone_id)
	var col := PaletteScript.parse_hex(str(st["color"]))
	var def := MaterialDefScript.get_definition(str(st["material"])) as MaterialDefScript
	var is_custom := _working_config.has_zone_style(zone_id)

	_inspector_vbox.add_child(ThemeTokens.make_section_header(
			ThemeTokens.tx("ПОТОЧНЕ ПОКРИТТЯ ЗОНИ", "ACTIVE ZONE FINISH")))

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", ThemeTokens.gap(10))
	_inspector_vbox.add_child(status_row)

	var sw_px := ThemeTokens.sz(38, 34)
	var sw := Panel.new()
	sw.custom_minimum_size = Vector2(sw_px, sw_px)
	sw.add_theme_stylebox_override("panel", ThemeTokens.style_panel(col, ThemeTokens.border_strong(), 8, 0, 0, 2))
	status_row.add_child(sw)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 2)
	status_row.add_child(info_col)

	var line1 := ThemeTokens.make_label(
		"%s · %s" % [PaletteScript.find_name_for_hex(str(st["color"]), en), str(st["color"])] if is_custom
		else ThemeTokens.tx("Заводський вигляд", "Factory Finish"),
		ThemeTokens.fs(14), ThemeTokens.text_primary(), "bold"
	)
	info_col.add_child(line1)
	var line2 := ThemeTokens.make_label(def.get_label(en), ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
	info_col.add_child(line2)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_inspector_vbox.add_child(btns)

	var paint_btn := Button.new()
	paint_btn.text = ThemeTokens.tx("Фарбувати", "Paint Zone")
	paint_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paint_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	paint_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(paint_btn, "selected", 8, ThemeTokens.gap(10), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(paint_btn, "cat_paint", 18, false)
	paint_btn.pressed.connect(func():
		_active_paint_zone = zone_id
		_paint_scope = "zone"
		_on_category_selected("paint")
	)
	btns.add_child(paint_btn)

	var mat_btn := Button.new()
	mat_btn.text = ThemeTokens.tx("Матеріал", "Material")
	mat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mat_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	mat_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(mat_btn, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(mat_btn, "cat_materials", 18, false)
	mat_btn.pressed.connect(func():
		_active_paint_zone = zone_id
		_paint_scope = "zone"
		_on_category_selected("materials")
	)
	btns.add_child(mat_btn)


func _build_paint_scope_selector() -> void:
	var en := ThemeTokens.is_en()
	var zmap: Dictionary = _preview.get_classification().get("zone_to_meshes", {}) if _preview != null else {}

	_inspector_vbox.add_child(ThemeTokens.make_section_header(
			ThemeTokens.tx("РЕЖИМ ФАРБУВАННЯ", "PAINTING MODE")))

	var scope_flow := HFlowContainer.new()
	scope_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	scope_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_inspector_vbox.add_child(scope_flow)

	for sc in PAINT_SCOPES:
		var sid: String = str(sc["id"])
		var b := Button.new()
		b.name = "PaintScope_" + sid
		b.text = str(sc["en" if en else "ua"])
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(b, "selected" if sid == _paint_scope else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		b.pressed.connect(func():
			_paint_scope = sid
			if _paint_scope == "whole" and _preview != null:
				_preview.clear_highlight()
			_rebuild_inspector()
			_update_focus_pill()
		)
		scope_flow.add_child(b)

	# Sub-target selector depending on active Paint Scope
	match _paint_scope:
		"whole":
			_inspector_vbox.add_child(ThemeTokens.make_section_header(
					ThemeTokens.tx("КОЛЬОРОВА РОЛЬ", "COLOR ROLE")))
			var r_flow := HFlowContainer.new()
			r_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
			r_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
			_inspector_vbox.add_child(r_flow)
			for wr in WHOLE_ROLES:
				var rid: String = str(wr["id"])
				var rb := Button.new()
				rb.name = "WholeRole_" + rid
				rb.text = str(wr["en" if en else "ua"])
				rb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
				rb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
				ThemeTokens.apply_button(rb, "selected" if rid == _whole_role else "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
				rb.pressed.connect(func():
					_whole_role = rid
					_rebuild_inspector()
				)
				r_flow.add_child(rb)
		"group":
			_inspector_vbox.add_child(ThemeTokens.make_section_header(
					ThemeTokens.tx("ГРУПА ДЕТАЛЕЙ", "PART GROUP")))
			var g_flow := HFlowContainer.new()
			g_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
			g_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
			_inspector_vbox.add_child(g_flow)
			for gid in PartClassifier.PAINT_GROUP_ORDER:
				var gb := Button.new()
				gb.name = "PaintGroup_" + gid
				gb.text = PartClassifier.get_paint_group_label(gid, en)
				gb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
				gb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
				ThemeTokens.apply_button(gb, "selected" if gid == _paint_group else "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
				gb.pressed.connect(func():
					_paint_group = gid
					if _preview != null:
						_preview.highlight_zones(PartClassifier.get_paint_group_zones(gid))
					_rebuild_inspector()
				)
				g_flow.add_child(gb)
		_:
			# Zone chips (used by Single Zone, Symmetric, Front/Rear)
			_inspector_vbox.add_child(ThemeTokens.make_section_header(
					ThemeTokens.tx("ЦІЛЬОВА ЗОНА (АБО КЛІК ПО 3D)", "TARGET ZONE (OR CLICK 3D PART)")))
			var z_flow := HFlowContainer.new()
			z_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
			z_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
			_inspector_vbox.add_child(z_flow)
			for zid in PartClassifier.PAINTABLE_ZONE_ORDER:
				if not zmap.has(zid) or (zmap[zid] as Array).is_empty():
					continue
				var zb := Button.new()
				zb.name = "PaintZone_" + zid
				zb.text = PartClassifier.get_zone_label(zid, en)
				zb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
				zb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
				ThemeTokens.apply_button(zb, "selected" if zid == _active_paint_zone else "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
				zb.pressed.connect(func():
					_active_paint_zone = zid
					_selected_zone = zid
					_selected_mesh_name = ""
					if _preview != null:
						_preview.highlight_zones([zid])
					_rebuild_inspector()
					_update_focus_pill()
				)
				z_flow.add_child(zb)

			if _paint_scope == "front_rear":
				var fr_row := HBoxContainer.new()
				fr_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
				_inspector_vbox.add_child(fr_row)
				for half in ["front", "rear"]:
					var hb := Button.new()
					hb.name = "SplitHalf_" + half
					hb.text = ThemeTokens.tx("Передня частина", "Front Half") if half == "front" \
							else ThemeTokens.tx("Задня частина", "Rear Half")
					hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					hb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
					hb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
					ThemeTokens.apply_button(hb, "selected" if _front_rear_half == half else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
					ThemeTokens.set_button_icon(hb, "up" if half == "front" else "down", 16, false)
					hb.pressed.connect(func():
						_front_rear_half = half
						_rebuild_inspector()
					)
					fr_row.add_child(hb)


func _get_active_target_style() -> Dictionary:
	if _working_config == null:
		return ConfigScript.make_zone_style("#F5F7F8", "satin_paint", false)
	if _paint_scope == "whole" and _whole_role in ["primary", "secondary", "accent"]:
		var hex_s: String = str(_working_config.scheme_colors.get(_whole_role, "#F5F7F8"))
		var ref_z := "body_primary" if _whole_role == "primary" else ("frame" if _whole_role == "secondary" else "accent")
		var st := _working_config.get_zone_style(ref_z)
		st["color"] = hex_s
		return st
	if _paint_scope == "group":
		var gzones := PartClassifier.get_paint_group_zones(_paint_group)
		if not gzones.is_empty():
			return _working_config.get_zone_style(gzones[0])
	if _paint_scope == "front_rear" and _active_paint_zone in ["propellers_front", "propellers_rear"]:
		return _working_config.get_zone_style("propellers_front" if _front_rear_half == "front" else "propellers_rear")
	return _working_config.get_zone_style(_active_paint_zone)


func _populate_paint_inspector() -> void:
	var en := ThemeTokens.is_en()
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("ФАРБУВАННЯ", "PAINT STUDIO"), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub := ThemeTokens.make_label(
			ThemeTokens.tx("Колір і покриття налаштовуються незалежно. Лінзи та обмотки захищені.", "Color and coating are independent. Optics and copper windings stay protected."),
			ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	_build_paint_scope_selector()
	_inspector_vbox.add_child(_make_divider())

	var cur_st := _get_active_target_style()
	var cur_col := PaletteScript.parse_hex(str(cur_st.get("color", "#F5F7F8")))
	var cur_mat_id := str(cur_st.get("material", PartClassifier.get_zone_default_material(_active_paint_zone)))

	_active_color_picker = ColorPickerWidget.new()
	_active_color_picker.name = "WorkshopColorPicker"
	_active_color_picker.set_color(cur_col, true)
	if _working_config != null:
		_active_color_picker.set_config_colors(_working_config.get_used_colors())
	_active_color_picker.set_3d_eyedropper_active(_eyedropper_3d_mode)
	_active_color_picker.color_changed.connect(_on_picker_color_changed)
	_active_color_picker.eyedropper_3d_toggled.connect(func(active: bool):
		_eyedropper_3d_mode = active
		if active:
			_show_toast(ThemeTokens.tx("Клікніть по будь-якій деталі 3D-дрона для піпетки", "Click any 3D drone part to pick its color"), ThemeTokens.accent())
	)
	_active_color_picker.reset_factory_requested.connect(_on_reset_current_target_factory)
	_inspector_vbox.add_child(_active_color_picker)

	_inspector_vbox.add_child(_make_divider())

	# Quick PBR finish switcher right below Color Picker (independent of color!)
	_inspector_vbox.add_child(ThemeTokens.make_section_header(
			ThemeTokens.tx("ШВИДКИЙ ВИБІР ПОКРИТТЯ", "QUICK COATING FINISH")))

	var qm_flow := HFlowContainer.new()
	qm_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	qm_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_inspector_vbox.add_child(qm_flow)

	for mid in ["matte_paint", "satin_paint", "gloss_paint", "metallic_paint", "carbon_matte",
			"carbon_gloss", "anodized_aluminum", "tpu_rubber", "translucent_plastic", "pearlescent"]:
		var def := MaterialDefScript.get_definition(mid) as MaterialDefScript
		var mb := Button.new()
		mb.name = "QuickFinish_" + mid
		mb.text = def.get_label(en)
		mb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		mb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(mb, "selected" if mid == cur_mat_id else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		mb.pressed.connect(func():
			_on_material_selected(mid)
			_rebuild_inspector()
		)
		qm_flow.add_child(mb)

	var open_mat_btn := Button.new()
	open_mat_btn.text = ThemeTokens.tx("Усі 15 PBR-матеріалів і тонке налаштування →", "All 15 PBR Materials & Fine Tuning →")
	open_mat_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
	open_mat_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(open_mat_btn, "default", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(open_mat_btn, "cat_materials", 18, false)
	open_mat_btn.pressed.connect(func(): _on_category_selected("materials"))
	_inspector_vbox.add_child(open_mat_btn)


func _populate_materials_inspector() -> void:
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("PBR-МАТЕРІАЛИ", "PBR MATERIALS"), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub := ThemeTokens.make_label(
			ThemeTokens.tx("15 типів покриттів: карбон, анодований метал, гума TPU, глянець, хром, перламутр, тканина.", "15 physical coatings: 3K/forged carbon, anodized alloy, TPU rubber, gloss, chrome, pearl & fabric."),
			ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	_build_paint_scope_selector()
	_inspector_vbox.add_child(_make_divider())

	var cur_st := _get_active_target_style()
	var cur_col := PaletteScript.parse_hex(str(cur_st.get("color", "#F5F7F8")))
	var cur_mat_id := str(cur_st.get("material", PartClassifier.get_zone_default_material(_active_paint_zone)))

	_active_material_selector = MaterialSelectorWidget.new()
	_active_material_selector.name = "WorkshopMaterialSelector"
	_active_material_selector.set_state(cur_mat_id, cur_col, cur_st)
	_active_material_selector.material_selected.connect(_on_material_selected)
	_active_material_selector.material_params_changed.connect(_on_material_params_changed)
	_active_material_selector.reset_material_requested.connect(_on_reset_current_material_default)
	_active_material_selector.material_favorite_toggled.connect(func(_mid: String, added: bool):
		if _audio != null:
			_audio.play_select(1.12 if added else 0.92)
		_show_toast(ThemeTokens.tx("Матеріал додано в улюблені", "Material bookmarked") if added else ThemeTokens.tx("Прибрано з улюблених", "Removed from favorites"), ThemeTokens.accent())
	)
	_inspector_vbox.add_child(_active_material_selector)

	_inspector_vbox.add_child(_make_divider())

	# Quick Wear & Dirt + CLEAN DRONE access right from Materials
	var wear_row := HBoxContainer.new()
	wear_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_inspector_vbox.add_child(wear_row)

	var open_wear_btn := Button.new()
	open_wear_btn.text = ThemeTokens.tx("Зношення та бруд →", "Wear & Dirt →")
	open_wear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_wear_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	open_wear_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(open_wear_btn, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(open_wear_btn, "wear", 18, false)
	open_wear_btn.pressed.connect(func():
		_quick_subtab = "wear"
		_on_category_selected("quick")
	)
	wear_row.add_child(open_wear_btn)

	if _working_config != null and _working_config.has_wear():
		var q_clean := Button.new()
		q_clean.text = ThemeTokens.tx("Очистити", "Clean")
		q_clean.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		q_clean.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(q_clean, "primary", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
		ThemeTokens.set_button_icon(q_clean, "clean", 18, false)
		q_clean.pressed.connect(_on_clean_drone_pressed)
		wear_row.add_child(q_clean)

	var open_paint_btn := Button.new()
	open_paint_btn.text = ThemeTokens.tx("Перейти до палітри кольорів →", "Open Color Palette & Picker →")
	open_paint_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
	open_paint_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(open_paint_btn, "default", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(open_paint_btn, "cat_paint", 18, false)
	open_paint_btn.pressed.connect(func(): _on_category_selected("paint"))
	_inspector_vbox.add_child(open_paint_btn)


func _on_picker_color_changed(color: Color, commit_recent: bool) -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	match _paint_scope:
		"whole":
			MaterialManager.apply_whole_drone_color(_working_config, _whole_role, color, cls)
		"group":
			MaterialManager.apply_group_color(_working_config, _paint_group, color, cls)
		"symmetric":
			MaterialManager.apply_symmetric_style(_working_config, cls, _active_paint_zone, _selected_mesh_name, color)
		"front_rear":
			MaterialManager.apply_front_rear_style(_working_config, cls, _active_paint_zone, _front_rear_half, color)
		_:
			if PartClassifier.is_paintable_zone(_active_paint_zone):
				_working_config.set_zone_color(_active_paint_zone, color)
				var zmap: Dictionary = cls.get("zone_to_meshes", {})
				var mkeys: Dictionary = cls.get("mesh_keys", {})
				var clear_keys: Array[String] = []
				for raw_mi in zmap.get(_active_paint_zone, []):
					var k := str(mkeys.get(raw_mi, ""))
					if not k.is_empty():
						clear_keys.append(k)
				_working_config.clear_mesh_overrides_for_keys(clear_keys)
	if commit_recent:
		_apply_working_config()
		_commit_history()
		if _audio != null:
			_audio.play_select(1.05)
	else:
		# Zero-hitch uniform-only live drag path (< 0.2 ms, skips swatch & stats rebuilds!)
		_preview.update_zone_colors_fast(_working_config)
		_update_header_state()


func _on_material_selected(material_id: String) -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	match _paint_scope:
		"whole":
			var zmap: Dictionary = cls.get("zone_to_meshes", {})
			var target_zones: Array[String] = []
			match _whole_role:
				"primary":
					target_zones = ["body_primary", "camera_housing"]
					if not zmap.has("body_primary") or (zmap["body_primary"] as Array).is_empty():
						target_zones.append("frame")
				"secondary":
					target_zones = ["frame", "body_secondary", "battery", "prop_guards", "landing_gear"]
				"accent":
					target_zones = ["accent", "motors", "propellers_front", "propellers_tips", "battery_strap", "antenna"]
				_:
					for zid in PartClassifier.PAINTABLE_ZONE_ORDER:
						if zmap.has(zid):
							target_zones.append(zid)
			for zid in target_zones:
				if PartClassifier.is_paintable_zone(zid) and zmap.has(zid):
					_working_config.set_zone_material(zid, material_id)
		"group":
			MaterialManager.apply_group_material(_working_config, _paint_group, material_id, cls)
		"symmetric":
			MaterialManager.apply_symmetric_style(_working_config, cls, _active_paint_zone, _selected_mesh_name, Color.WHITE, material_id)
		"front_rear":
			MaterialManager.apply_front_rear_style(_working_config, cls, _active_paint_zone, _front_rear_half, Color.WHITE, material_id)
		_:
			if PartClassifier.is_paintable_zone(_active_paint_zone):
				_working_config.set_zone_material(_active_paint_zone, material_id)
	_apply_working_config()
	_commit_history()


func _on_material_params_changed(params: Dictionary, commit_hist: bool = false) -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	var zones := _resolve_current_target_zones(cls)
	for zid in zones:
		if not PartClassifier.is_paintable_zone(zid):
			continue
		var st := _working_config.get_zone_style(zid)
		for k in ["roughness_offset", "clearcoat_offset", "scale", "opacity", "pearl_color", "preserve_detail"]:
			if params.has(k):
				st[k] = params[k]
		_working_config.set_zone_style(zid, st)
	_apply_working_config()
	if commit_hist:
		_commit_history()


func _resolve_current_target_zones(cls: Dictionary) -> Array[String]:
	var zmap: Dictionary = cls.get("zone_to_meshes", {})
	var out: Array[String] = []
	match _paint_scope:
		"whole":
			for zid in PartClassifier.PAINTABLE_ZONE_ORDER:
				if zmap.has(zid):
					out.append(zid)
		"group":
			for zid in PartClassifier.get_paint_group_zones(_paint_group):
				if zmap.has(zid):
					out.append(zid)
		"front_rear":
			if _active_paint_zone in ["propellers_front", "propellers_rear"]:
				out.append("propellers_front" if _front_rear_half == "front" else "propellers_rear")
			else:
				out.append(_active_paint_zone)
		_:
			out.append(_active_paint_zone)
	return out


func _on_reset_current_target_factory() -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	if _paint_scope == "whole":
		_working_config.reset_all()
		_show_toast(ThemeTokens.tx("Заводські кольори відновлено", "Factory finish restored"), ThemeTokens.text_secondary())
	else:
		var zmap: Dictionary = cls.get("zone_to_meshes", {})
		var mkeys: Dictionary = cls.get("mesh_keys", {})
		for zid in _resolve_current_target_zones(cls):
			var clear_keys: Array[String] = []
			for raw_mi in zmap.get(zid, []):
				var k := str(mkeys.get(raw_mi, ""))
				if not k.is_empty():
					clear_keys.append(k)
			_working_config.reset_zone(zid, clear_keys)
		_show_toast(ThemeTokens.tx("Зону скинуто до заводської", "Zone reset to factory"), ThemeTokens.text_secondary())
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()


func _on_reset_current_material_default() -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	for zid in _resolve_current_target_zones(cls):
		if PartClassifier.is_paintable_zone(zid):
			_working_config.set_zone_material(zid, PartClassifier.get_zone_default_material(zid))
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Матеріал скинуто до базового", "Material reset to zone default"), ThemeTokens.text_secondary())


func _on_reset_design_pressed() -> void:
	if _working_config == null:
		return
	_working_config.reset_all()
	_active_preset_id = "factory"
	_active_build_id = ""
	_selected_sticker_uid = ""
	_live_dragging_sticker = false
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Повернуто заводський дизайн дрона", "Drone restored to factory design"), ThemeTokens.text_secondary())


# ==============================================================================
# STAGE 6 INSPECTOR: 17 DESIGN PRESETS, SMART GENERATOR & MY BUILDS
# ==============================================================================
func _populate_presets_inspector() -> void:
	var hdr := ThemeTokens.make_label(
		ThemeTokens.tx("ПРЕСЕТИ ТА ЗБІРКИ", "PRESETS & MY BUILDS"),
		ThemeTokens.fs(18), ThemeTokens.text_primary(), "display"
	)
	_inspector_vbox.add_child(hdr)

	_active_presets_editor = PresetsEditorWidget.new()
	_active_presets_editor.name = "WorkshopPresetsEditor"
	_active_presets_editor._presets_favs_only = _presets_favs_only
	_active_presets_editor.filter_changed.connect(func(active: bool): _presets_favs_only = active)
	_active_presets_editor.set_state(
		_preview_preset,
		_working_config,
		_thumb_renderer,
		_presets_subtab,
		_active_preset_id,
		_active_build_id,
		_gen_mode,
		_gen_locks,
		_last_gen_palette
	)
	_active_presets_editor.subtab_changed.connect(func(tid: String): _presets_subtab = tid)
	_active_presets_editor.preset_selected.connect(_on_design_preset_selected)
	_active_presets_editor.generate_design_requested.connect(_on_generate_design_requested)
	_active_presets_editor.save_build_requested.connect(_on_save_my_build_requested)
	_active_presets_editor.load_build_requested.connect(_on_load_my_build_requested)
	_active_presets_editor.duplicate_build_requested.connect(_on_duplicate_my_build_requested)
	_active_presets_editor.rename_build_requested.connect(_on_rename_my_build_requested)
	_active_presets_editor.delete_build_requested.connect(_on_delete_my_build_requested)
	_active_presets_editor.toggle_favorite_requested.connect(_on_toggle_favorite_build_requested)
	_active_presets_editor.restore_factory_requested.connect(_on_reset_design_pressed)
	_active_presets_editor.design_code_imported.connect(_on_design_code_imported)
	_active_presets_editor.preset_favorite_toggled.connect(func(_pid: String, added: bool):
		if _audio != null:
			_audio.play_select(1.12 if added else 0.92)
		_show_toast(ThemeTokens.tx("Стиль додано в улюблені", "Preset bookmarked") if added else ThemeTokens.tx("Прибрано з улюблених", "Removed from favorites"), ThemeTokens.accent())
	)
	_inspector_vbox.add_child(_active_presets_editor)


func _on_design_preset_selected(preset_id: String) -> void:
	var did := str(DroneCatalog.preset(_preview_preset).get("id", "freestyle_5"))
	var cfg := PresetDefScript.build_configuration(preset_id, _preview_preset, did)
	if cfg == null:
		return
	_working_config = cfg
	_active_preset_id = preset_id
	_active_build_id = ""
	_last_gen_palette = cfg.scheme_colors.duplicate()
	_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_live_dragging_sticker = false
	_apply_working_config()
	_commit_history()
	if not (_active_category == "presets" and _active_presets_editor != null \
			and is_instance_valid(_active_presets_editor) \
			and _active_presets_editor.update_selection(_active_preset_id, _working_config)):
		_rebuild_inspector()
	if _audio != null:
		_audio.play_confirm()
	var pdef := PresetDefScript.get_preset(preset_id) as PresetDefScript
	var pname := pdef.get_label(ThemeTokens.is_en()) if pdef != null else preset_id.to_upper()
	if not FullVersion.style_allowed(preset_id == "factory"):
		_show_toast(ThemeTokens.tx("3D-огляд · Збереження у повній версії", "3D preview · Save with Full Version"), ThemeTokens.warning())
		return
	_show_toast(
		ThemeTokens.tx("Застосовано стиль: %s (натисніть ЗАСТОСУВАТИ)", "Applied preset: %s (tap APPLY to save)") % pname,
		ThemeTokens.accent()
	)


func _on_generate_design_requested(mode_id: String, locks: Dictionary, seed_val: int = -1) -> void:
	_gen_mode = mode_id
	_gen_locks = locks.duplicate()
	var res := DesignGenScript.generate(_working_config, _preview_preset, mode_id, _gen_locks, seed_val)
	var cfg := res.get("config", null) as ConfigScript
	if cfg == null:
		return
	_working_config = cfg
	_active_preset_id = ""
	_active_build_id = ""
	_last_gen_palette = {
		"primary": str(res.get("primary", "#16191D")),
		"secondary": str(res.get("secondary", "#25282D")),
		"accent": str(res.get("accent", "#C7AA72")),
	}
	_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_live_dragging_sticker = false
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(
		ThemeTokens.tx("Згенеровано: %s (60/30/10)", "Generated: %s (60/30/10)") % DesignGenScript.get_mode_label(mode_id, ThemeTokens.is_en()),
		ThemeTokens.success()
	)


func _on_save_my_build_requested(build_name: String, overwrite_build_id: String = "") -> void:
	if not _can_commit():
		return
	if _working_config == null:
		return
	_working_config.drone_preset_index = _preview_preset
	_working_config.drone_id = str(DroneCatalog.preset(_preview_preset).get("id", ""))
	var saved := BuildManagerScript.save_build(build_name, _working_config, overwrite_build_id)
	if saved.is_empty():
		_show_toast(ThemeTokens.tx("Не вдалося зберегти збірку (ліміт %d)", "Could not save build (limit %d)") % BuildManagerScript.MAX_BUILDS, ThemeTokens.error())
		return
	_active_build_id = str(saved["id"])
	_working_config.build_name = str(saved["name"])
	_commit_selected_drone()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_confirm()
	_show_toast(
		ThemeTokens.tx("Збірку «%s» збережено та активовано", "Build «%s» saved & activated") % str(saved["name"]),
		ThemeTokens.success()
	)


func _on_load_my_build_requested(build_id: String, set_active: bool) -> void:
	var rec := BuildManagerScript.get_build(build_id)
	var cfg := BuildManagerScript.get_build_config(build_id)
	if rec.is_empty() or cfg == null:
		return
	var target_idx := clampi(int(rec.get("drone_preset_index", _preview_preset)), 0, maxi(DroneCatalog.count() - 1, 0))
	if target_idx != _preview_preset:
		_load_preview_drone(target_idx, false)
	_working_config = cfg.clone_config()
	_active_build_id = build_id
	_active_preset_id = ""
	_last_gen_palette = _working_config.scheme_colors.duplicate()
	_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_live_dragging_sticker = false
	_apply_working_config()
	_commit_history()
	if set_active:
		if not _can_commit():
			_rebuild_inspector()
			return
		_commit_selected_drone()
		_show_toast(
			ThemeTokens.tx("Активовано збірку «%s»", "Activated build «%s»") % str(rec["name"]),
			ThemeTokens.success()
		)
	else:
		_show_toast(
			ThemeTokens.tx("Завантажено для огляду: «%s»", "Loaded preview: «%s»") % str(rec["name"]),
			ThemeTokens.accent()
		)
	_rebuild_inspector()


func _on_duplicate_my_build_requested(build_id: String) -> void:
	if not FullVersion.style_allowed(false):
		FullVersion.show_offer()
		return
	var copy_sfx := "Copy" if ThemeTokens.is_en() else "Копія"
	var dup := BuildManagerScript.duplicate_build(build_id, copy_sfx)
	if dup.is_empty():
		return
	_rebuild_inspector()
	if _preview != null:
		_update_category_badges(_preview.get_classification())
	_show_toast(
		ThemeTokens.tx("Створено копію: «%s»", "Duplicated as «%s»") % str(dup["name"]),
		ThemeTokens.accent()
	)


func _on_rename_my_build_requested(build_id: String, new_name: String) -> void:
	if not BuildManagerScript.rename_build(build_id, new_name):
		return
	if build_id == _active_build_id and _working_config != null:
		_working_config.build_name = BuildManagerScript.sanitize_build_name(new_name)
		_update_header_state()
	_rebuild_inspector()
	_show_toast(
		ThemeTokens.tx("Перейменовано на «%s»", "Renamed to «%s»") % BuildManagerScript.sanitize_build_name(new_name),
		ThemeTokens.success()
	)


func _on_delete_my_build_requested(build_id: String) -> void:
	var rec := BuildManagerScript.get_build(build_id)
	var bname := str(rec.get("name", ""))
	if not BuildManagerScript.delete_build(build_id):
		return
	if _active_build_id == build_id:
		_active_build_id = ""
	_rebuild_inspector()
	if _preview != null:
		_update_category_badges(_preview.get_classification())
	_show_toast(
		ThemeTokens.tx("Збірку «%s» видалено", "Deleted build «%s»") % bname,
		ThemeTokens.text_secondary()
	)


func _on_toggle_favorite_build_requested(build_id: String) -> void:
	var is_fav := BuildManagerScript.toggle_favorite(build_id)
	_rebuild_inspector()
	_show_toast(
		ThemeTokens.tx("Додано в улюблені", "Added to favorites") if is_fav
		else ThemeTokens.tx("Прибрано з улюблених", "Removed from favorites"),
		ThemeTokens.accent()
	)


# ==============================================================================
# STAGE 4 INSPECTORS: LIVERIES (18 STYLES) & STICKER / CUSTOM TEXT EDITOR
# ==============================================================================
func _populate_liveries_inspector() -> void:
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("ЛІВРЕЇ ТА КАМУФЛЯЖІ", "LIVERIES & CAMO"), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub := ThemeTokens.make_label(
			ThemeTokens.tx("18 стилів із 3 незалежними кольорами, масштабом, поворотом і симетрією. Карбон і PBR-рельєф зберігаються.", "18 styles with 3 independent colors, scale, rotation & symmetry. Preserves carbon weave & PBR finish."),
			ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	_active_livery_editor = LiveryEditorWidget.new()
	_active_livery_editor.name = "WorkshopLiveryEditor"
	if _working_config != null:
		_active_livery_editor.set_state(_working_config.get_livery())
	_active_livery_editor.livery_changed.connect(_on_livery_changed)
	_active_livery_editor.livery_reset_requested.connect(_on_livery_reset)
	_inspector_vbox.add_child(_active_livery_editor)


func _on_livery_changed(livery_dict: Dictionary, commit_hist: bool) -> void:
	if _working_config == null:
		return
	_working_config.set_livery(livery_dict)
	_apply_working_config()
	if commit_hist:
		_commit_history()


func _on_livery_reset() -> void:
	if _working_config == null:
		return
	_working_config.reset_livery()
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Ліврею прибрано", "Livery cleared"), ThemeTokens.text_secondary())


func _populate_stickers_inspector() -> void:
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("РЕДАКТОР НАКЛЕЙОК", "STICKER EDITOR"), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub := ThemeTokens.make_label(
			ThemeTokens.tx("15 категорій + UA/EN написи, 4 вінілові покриття, шари, симетрія та клік по 3D-поверхні. Результат кешується для польоту.", "15 categories + UA/EN text, 4 vinyl finishes, layers, symmetry & 3D surface placement. Cached for flight."),
			ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	var cls := _preview.get_classification() if _preview != null else {}
	var compat_zones := StickerManager.get_compatible_zones_for_model(cls)

	_active_sticker_editor = StickerEditorWidget.new()
	_active_sticker_editor.name = "WorkshopStickerEditor"
	_active_sticker_editor.set_state(
		_working_config.stickers if _working_config != null else [],
		_selected_sticker_uid,
		compat_zones,
		_sticker_place_3d_mode,
		_history.can_undo(),
		_history.can_redo()
	)
	_active_sticker_editor.sticker_added.connect(_on_sticker_added)
	_active_sticker_editor.sticker_live_updated.connect(_on_sticker_live_updated)
	_active_sticker_editor.sticker_committed.connect(_on_sticker_committed)
	_active_sticker_editor.sticker_selected.connect(_on_sticker_selected)
	_active_sticker_editor.sticker_removed.connect(_on_sticker_removed)
	_active_sticker_editor.sticker_duplicated.connect(_on_sticker_duplicated)
	_active_sticker_editor.sticker_moved.connect(_on_sticker_moved)
	_active_sticker_editor.sticker_copy_to_zone_requested.connect(_on_sticker_copy_to_zone)
	_active_sticker_editor.sticker_face_focus_requested.connect(func(fid: int):
		if _preview != null:
			_preview.focus_sticker_face(fid)
	)
	_active_sticker_editor.stickers_cleared.connect(_on_stickers_cleared)
	_active_sticker_editor.place_3d_mode_toggled.connect(func(active: bool):
		_sticker_place_3d_mode = active
		if _preview != null:
			_preview.set_surface_pick_no_focus(active)
		if active:
			_show_toast(ThemeTokens.tx("Клікніть по поверхні 3D-дрона, щоб поставити наклейку", "Click a 3D surface on the drone to place the sticker"), ThemeTokens.accent())
	)
	_active_sticker_editor.undo_requested.connect(_on_undo_pressed)
	_active_sticker_editor.redo_requested.connect(_on_redo_pressed)
	_inspector_vbox.add_child(_active_sticker_editor)


func _on_sticker_added(params: Dictionary) -> void:
	if _working_config == null or _preview == null:
		return
	var cls := _preview.get_classification()
	var compat := StickerManager.get_compatible_zones_for_model(cls)
	var default_zone := "body_primary" if compat.has("body_primary") else (compat[0] if not compat.is_empty() else "frame")
	var anchor := StickerManager.compute_zone_anchor(_preview.get_current_model(), cls, default_zone, 0)
	var merged := params.duplicate(true)
	for k in anchor.keys():
		if not merged.has(k):
			merged[k] = anchor[k]
	var added := _working_config.add_sticker(merged)
	if added.is_empty():
		_show_toast(ThemeTokens.tx("Досягнуто ліміт наклейок (%d)", "Sticker limit reached (%d)") % ConfigScript.MAX_STICKERS, ThemeTokens.warning())
		return
	_selected_sticker_uid = str(added["uid"])
	_live_dragging_sticker = false
	_commit_history()
	_apply_working_config()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_part_install()
	_show_toast(
		ThemeTokens.tx("Додано: %s", "Added: %s") % StickerManager.get_layer_display_name(added, ThemeTokens.is_en()),
		ThemeTokens.success()
	)


func _on_sticker_live_updated(uid: String, patch: Dictionary) -> void:
	if _working_config == null or _preview == null:
		return
	if not _working_config.update_sticker(uid, patch):
		return
	var live_stk := _working_config.get_sticker_by_uid(uid)
	if not _live_dragging_sticker:
		# First drag frame: separate this sticker into the 60 FPS live GPU preview slot!
		_live_dragging_sticker = true
		_apply_working_config(uid)
	else:
		# Subsequent drag frames: <0.1 ms shader-uniform-only update (zero atlas rebake!)
		_preview.update_live_sticker_fast(live_stk)
	_update_header_state()


func _on_sticker_committed(uid: String, patch: Dictionary) -> void:
	if _working_config == null:
		return
	_working_config.update_sticker(uid, patch)
	_live_dragging_sticker = false
	_commit_history()
	_apply_working_config()
	_rebuild_inspector()


func _on_sticker_selected(uid: String) -> void:
	_selected_sticker_uid = uid
	_live_dragging_sticker = false
	var stk := _working_config.get_sticker_by_uid(uid) if _working_config != null else {}
	if not stk.is_empty() and _preview != null:
		_preview.focus_sticker_face(int(stk.get("face", 0)))
	_rebuild_inspector()


func _on_sticker_removed(uid: String) -> void:
	if _working_config == null:
		return
	if _working_config.remove_sticker(uid):
		if _selected_sticker_uid == uid:
			_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
		_live_dragging_sticker = false
		_commit_history()
		_apply_working_config()
		_rebuild_inspector()
		_show_toast(ThemeTokens.tx("Наклейку видалено", "Sticker deleted"), ThemeTokens.text_secondary())


func _on_sticker_duplicated(uid: String) -> void:
	if _working_config == null:
		return
	var dup := _working_config.duplicate_sticker(uid, 0.05, 0.05)
	if dup.is_empty():
		return
	_selected_sticker_uid = str(dup["uid"])
	_live_dragging_sticker = false
	_commit_history()
	_apply_working_config()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Шар дубльовано", "Layer duplicated"), ThemeTokens.accent())


func _on_sticker_moved(uid: String, delta: int) -> void:
	if _working_config == null:
		return
	if _working_config.move_sticker_layer(uid, delta):
		_live_dragging_sticker = false
		_commit_history()
		_apply_working_config()
		_rebuild_inspector()


func _on_sticker_copy_to_zone(uid: String, target_zone: String) -> void:
	if _working_config == null or _preview == null:
		return
	var orig := _working_config.get_sticker_by_uid(uid)
	if orig.is_empty() or not StickerManager.is_zone_sticker_eligible(target_zone):
		return
	var cls := _preview.get_classification()
	var anchor := StickerManager.compute_zone_anchor(_preview.get_current_model(), cls, target_zone, int(orig.get("face", 0)))
	var copy := orig.duplicate(true)
	copy["uid"] = ""
	for k in anchor.keys():
		copy[k] = anchor[k]
	var added := _working_config.add_sticker(copy)
	if added.is_empty():
		return
	_selected_sticker_uid = str(added["uid"])
	_live_dragging_sticker = false
	_commit_history()
	_apply_working_config()
	_rebuild_inspector()
	_show_toast(
		ThemeTokens.tx("Скопійовано на: %s", "Copied to: %s") % PartClassifier.get_zone_label(target_zone, ThemeTokens.is_en()),
		ThemeTokens.success()
	)


func _on_stickers_cleared() -> void:
	if _working_config == null:
		return
	_working_config.clear_stickers()
	_selected_sticker_uid = ""
	_live_dragging_sticker = false
	_commit_history()
	_apply_working_config()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Усі наклейки видалено", "All stickers cleared"), ThemeTokens.text_secondary())


# ==============================================================================
# STAGE 5 INSPECTORS: MODULAR PARTS (7 CATEGORIES) & 6-ZONE LED LIGHTING
# ==============================================================================
func _populate_parts_inspector() -> void:
	var en := ThemeTokens.is_en()
	var title_text := ""
	for c in CATEGORIES:
		if str(c["id"]) == _active_category:
			title_text = str(c["en" if en else "ua"])
			break

	var hdr := ThemeTokens.make_label(title_text, ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub_map := {
		"frame": ThemeTokens.tx("Модульні карбонові рами з автоматичним переміщенням кріплень моторів та перевіркою кліренсу.", "Modular carbon airframes with dynamic motor hardpoint sync and prop clearance validation."),
		"propellers": ThemeTokens.tx("2/3/4/5-лопатеві аеропрофілі CW/CCW, 7 матеріалів (включно з прозорими), фарбування та Spin Preview.", "2/3/4/5-blade CW/CCW airfoils, 7 materials (including translucent), per-prop colors & Spin Preview."),
		"motors": ThemeTokens.tx("Фрезеровані дзвони з відкритою короною, гайкою та декоративною смугою. Мідь обмоток захищена.", "CNC open-crown bells, locknuts & trim bands. Internal copper windings stay natural metal."),
		"battery": ThemeTokens.tx("FPV-збірки з реальними характеристиками, термоусадкою, 5 SVG-етикетками та написом на ремінці.", "FPV packs with real specs, heat-shrink finish, 5 SVG factory labels & custom strap text."),
		"camera": ThemeTokens.tx("Корпуси FPV-камер, регулювання кута нахилу, FPV-прев'ю та захищена темна оптика лінзи.", "FPV camera housings, live tilt angle, FPV view & protected anti-reflective optical lens."),
		"antenna": ThemeTokens.tx("VTX / ELRS антени, захисні ковпачки, матеріал кріплення та декоративне маркування.", "VTX / ELRS antennas, protective caps, mount materials & accent trim rings."),
		"accessories": ThemeTokens.tx("Фрістайл-доповнення: захист пропелерів, TPU-бампери, ніжки, екшн-камера, плавник і табличка.", "Freestyle add-ons: prop guards, TPU bumpers, landing feet, action cam, turtle fin & nameplate."),
	}
	var sub := ThemeTokens.make_label(str(sub_map.get(_active_category, "")), ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	_active_parts_editor = PartsEditorWidget.new()
	_active_parts_editor.name = "WorkshopPartsEditor"
	var cur_spin := _preview.get_spin_mode() if _preview != null else PreviewScript.SpinMode.IDLE
	_active_parts_editor.set_state(
		_active_category, _preview_preset,
		_working_config.get_parts() if _working_config != null else PartsManager.make_default_parts_config(),
		_working_config.stickers.size() if _working_config != null else 0,
		cur_spin
	)
	_active_parts_editor.parts_changed.connect(_on_parts_changed)
	_active_parts_editor.spin_mode_requested.connect(func(mode: int):
		if _preview != null:
			_preview.set_spin_mode(mode)
	)
	_active_parts_editor.camera_tilt_changed.connect(func(_tilt_deg: float):
		if _preview != null:
			_preview.refresh_fpv_camera_tilt()
	)
	_active_parts_editor.fpv_view_requested.connect(func(): _on_quick_view_pressed("FPV"))
	_active_parts_editor.compatibility_message.connect(func(msg: String, is_err: bool):
		if _audio != null:
			_audio.play_warning()
		_show_toast(msg, ThemeTokens.error() if is_err else ThemeTokens.warning())
	)
	_active_parts_editor.reset_category_requested.connect(_on_reset_category_parts)
	_active_parts_editor.part_favorite_toggled.connect(func(_pid: String, added: bool):
		if _audio != null:
			_audio.play_select(1.12 if added else 0.92)
		_show_toast(ThemeTokens.tx("Деталь додано в улюблені", "Part bookmarked") if added else ThemeTokens.tx("Прибрано з улюблених", "Removed from favorites"), ThemeTokens.accent())
	)
	_inspector_vbox.add_child(_active_parts_editor)

	_inspector_vbox.add_child(_make_divider())

	# Live compact telemetry comparison (updates immediately as parts change!)
	_active_stats_panel = StatsPanelWidget.new()
	_active_stats_panel.name = "WorkshopStatsPanelCompact"
	if _working_config != null and _saved_config != null:
		_active_stats_panel.set_comparison_data(
			_preview_preset, _saved_config.get_parts(), _working_config.get_parts(),
			_working_config.stickers.size(), true
		)
	_inspector_vbox.add_child(_active_stats_panel)

	_inspector_vbox.add_child(_make_divider())

	var full_btn := Button.new()
	full_btn.text = ThemeTokens.tx("Показати весь дрон", "Show Full Drone")
	full_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	full_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(full_btn, "ghost", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(full_btn, "crosshair", 18, false)
	full_btn.pressed.connect(func(): _on_category_selected("drones"))
	_inspector_vbox.add_child(full_btn)


func _on_parts_changed(parts_dict: Dictionary, commit_hist: bool) -> void:
	if _working_config == null:
		return
	var prev_parts := _working_config.get_parts()
	var prev_frame := str(prev_parts.get("frame", "frame_stock"))
	var part_swapped := false
	for k in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
		if str(prev_parts.get(k, "")) != str(parts_dict.get(k, "")):
			part_swapped = true
			break
	if not part_swapped and (prev_parts.get("accessories", []) as Array).size() != (parts_dict.get("accessories", []) as Array).size():
		part_swapped = true
	_working_config.set_parts(parts_dict)
	var next_frame := str(_working_config.get_parts().get("frame", "frame_stock"))
	_apply_working_config()
	if commit_hist:
		_commit_history()
	if _audio != null and part_swapped:
		_audio.play_part_install()
	if prev_frame != next_frame:
		var fdef := PartDefScript.get_part(next_frame) as PartDefScript
		var flbl := fdef.get_label(ThemeTokens.is_en()) if fdef != null else next_frame
		_show_toast(
			ThemeTokens.tx("Встановлено раму: %s (кріплення синхронізовано)", "Frame fitted: %s (mounts synced)") % flbl,
			ThemeTokens.success()
		)


func _on_reset_category_parts(category_id: String) -> void:
	if _working_config == null:
		return
	var cur := _working_config.get_parts()
	var def := PartsManager.make_default_parts_config()
	match category_id:
		"frame":
			cur["frame"] = def["frame"]
			cur["frame_top_color"] = def["frame_top_color"]
			cur["frame_bottom_color"] = def["frame_bottom_color"]
			cur["frame_carbon_material"] = def["frame_carbon_material"]
			cur["frame_standoff_color"] = def["frame_standoff_color"]
			cur["frame_customized"] = false
		"propellers":
			cur["propellers"] = def["propellers"]
			cur["prop_material"] = def["prop_material"]
			cur["prop_color_mode"] = def["prop_color_mode"]
			cur["prop_all_color"] = def["prop_all_color"]
			cur["prop_front_color"] = def["prop_front_color"]
			cur["prop_rear_color"] = def["prop_rear_color"]
			cur["prop_corner_colors"] = (def["prop_corner_colors"] as Dictionary).duplicate()
			cur["prop_hub_color"] = def["prop_hub_color"]
			cur["prop_tip_color"] = def["prop_tip_color"]
			cur["prop_opacity"] = def["prop_opacity"]
			cur["prop_customized"] = false
		"motors":
			cur["motors"] = def["motors"]
			cur["motor_bell_color"] = def["motor_bell_color"]
			cur["motor_bell_material"] = def["motor_bell_material"]
			cur["motor_crown_color"] = def["motor_crown_color"]
			cur["motor_nut_color"] = def["motor_nut_color"]
			cur["motor_band_enabled"] = def["motor_band_enabled"]
			cur["motor_band_color"] = def["motor_band_color"]
			cur["motor_customized"] = false
			cur["motor_vented_cover"] = false
		"battery":
			cur["battery"] = def["battery"]
			cur["batt_wrap_color"] = def["batt_wrap_color"]
			cur["batt_wrap_gloss"] = def["batt_wrap_gloss"]
			cur["batt_label_style"] = def["batt_label_style"]
			cur["batt_stripe_color"] = def["batt_stripe_color"]
			cur["batt_serial"] = def["batt_serial"]
			cur["batt_strap_color"] = def["batt_strap_color"]
			cur["batt_strap_text"] = def["batt_strap_text"]
			cur["batt_cap_color"] = def["batt_cap_color"]
			cur["batt_customized"] = false
		"camera":
			cur["camera"] = def["camera"]
			cur["cam_housing_color"] = def["cam_housing_color"]
			cur["cam_bezel_color"] = def["cam_bezel_color"]
			cur["cam_guard_enabled"] = def["cam_guard_enabled"]
			cur["cam_guard_color"] = def["cam_guard_color"]
			cur["cam_customized"] = false
		"antenna":
			cur["antenna"] = def["antenna"]
			cur["ant_color"] = def["ant_color"]
			cur["ant_cap_color"] = def["ant_cap_color"]
			cur["ant_mount_material"] = def["ant_mount_material"]
			cur["ant_band_color"] = def["ant_band_color"]
			cur["ant_customized"] = false
		"accessories":
			cur["accessories"] = []
			cur["acc_color"] = def["acc_color"]
			cur["acc_material"] = def["acc_material"]
			cur["nameplate_text"] = def["nameplate_text"]
	_working_config.set_parts(cur)
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("Заводську деталь категорії відновлено", "Category restored to factory part"), ThemeTokens.text_secondary())


func _populate_lighting_inspector() -> void:
	var hdr := ThemeTokens.make_label(ThemeTokens.tx("LED-ПІДСВІЧУВАННЯ", "LED LIGHTING"), ThemeTokens.fs(18), ThemeTokens.text_primary(), "display")
	_inspector_vbox.add_child(hdr)

	var sub := ThemeTokens.make_label(
		ThemeTokens.tx("6 незалежних зон (Перед, Зад, Промені, Мотори, Днище, Статус) та 7 плавних режимів світіння.", "6 independent zones (Front, Rear, Arms, Motors, Underglow, Status) & 7 smooth emission modes."),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_vbox.add_child(sub)

	var env := _preview.get_studio_environment() if _preview != null else null
	var is_night := env != null and env.get_lighting_mode() == "NIGHT"

	_active_lighting_editor = LightingEditorWidget.new()
	_active_lighting_editor.name = "WorkshopLightingEditor"
	_active_lighting_editor.set_state(
		_working_config.get_lighting() if _working_config != null else LEDController.make_default_led_config(),
		is_night
	)
	_active_lighting_editor.lighting_changed.connect(_on_lighting_changed)
	_active_lighting_editor.env_night_toggle_requested.connect(func():
		var cur_n := _preview != null and _preview.get_studio_environment() != null and _preview.get_studio_environment().get_lighting_mode() == "NIGHT"
		_on_lighting_mode_pressed("STUDIO" if cur_n else "NIGHT")
	)
	_active_lighting_editor.lighting_reset_requested.connect(_on_reset_lighting)
	_inspector_vbox.add_child(_active_lighting_editor)

	_inspector_vbox.add_child(_make_divider())

	var full_btn := Button.new()
	full_btn.text = ThemeTokens.tx("Показати весь дрон", "Show Full Drone")
	full_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	full_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(full_btn, "ghost", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(full_btn, "crosshair", 18, false)
	full_btn.pressed.connect(func(): _on_category_selected("drones"))
	_inspector_vbox.add_child(full_btn)


func _on_lighting_changed(led_dict: Dictionary, commit_hist: bool) -> void:
	if _working_config == null:
		return
	_working_config.set_lighting(led_dict)
	_apply_working_config()
	if commit_hist:
		_commit_history()


func _on_reset_lighting() -> void:
	if _working_config == null:
		return
	_working_config.reset_lighting()
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	_show_toast(ThemeTokens.tx("LED-підсвічування скинуто до заводського", "LED lighting restored to factory"), ThemeTokens.text_secondary())


func _add_propeller_spin_controls() -> void:
	var en := ThemeTokens.is_en()
	_inspector_vbox.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ОБЕРТАННЯ ПРОПЕЛЕРІВ", "PROPELLER SPIN PREVIEW")))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_inspector_vbox.add_child(grid)

	var cur_spin := _preview.get_spin_mode() if _preview != null else PreviewScript.SpinMode.IDLE
	for mode in [PreviewScript.SpinMode.STOPPED, PreviewScript.SpinMode.SLOW,
			PreviewScript.SpinMode.IDLE, PreviewScript.SpinMode.HIGH_SPEED]:
		var b := Button.new()
		b.text = PreviewScript.get_spin_mode_label(mode, en)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(b, "selected" if mode == cur_spin else "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		b.pressed.connect(func():
			if _preview != null:
				_preview.set_spin_mode(mode)
		)
		grid.add_child(b)


func _add_camera_tilt_widget() -> void:
	var hdr_row := HBoxContainer.new()
	_inspector_vbox.add_child(hdr_row)

	var lbl := ThemeTokens.make_label(ThemeTokens.tx("Кут камери FPV (Tilt)", "FPV Camera Tilt"), ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(lbl)

	var cur_tilt := float(GameSettings.get_camera_tilt(_preview_preset))
	var val_lbl := ThemeTokens.make_label("%d°" % int(roundf(cur_tilt)), ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr_row.add_child(val_lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ThemeTokens.gap(8))
	_inspector_vbox.add_child(row)

	var slider := HSlider.new()
	slider.min_value = GameSettings.MIN_CAMERA_TILT
	slider.max_value = GameSettings.MAX_CAMERA_TILT
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(slider)
	slider.set_value_no_signal(cur_tilt)
	slider.value_changed.connect(func(v: float):
		GameSettings.set_camera_tilt(_preview_preset, v, true)
		val_lbl.text = "%d°" % int(roundf(v))
		if _preview != null:
			_preview.refresh_fpv_camera_tilt()
	)
	row.add_child(slider)

	var rst_h := ThemeTokens.btn_h(40)
	var reset_btn := Button.new()
	reset_btn.text = ""
	reset_btn.custom_minimum_size = Vector2(rst_h, rst_h)
	ThemeTokens.apply_button(reset_btn, "ghost", 8, 6, 4)
	ThemeTokens.set_button_icon(reset_btn, "reset", 19, true)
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
	box.add_theme_constant_override("separation", 4)
	_inspector_vbox.add_child(box)

	var row := HBoxContainer.new()
	box.add_child(row)

	var t_lbl := ThemeTokens.make_label(title, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t_lbl)

	var v_lbl := ThemeTokens.make_label(value_text, ThemeTokens.fs(14), ThemeTokens.text_primary(), "mono")
	row.add_child(v_lbl)

	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(ratio, 0.04, 1.0)
	bar.custom_minimum_size = Vector2(0, ThemeTokens.sz(7, 6))
	ThemeTokens.style_progress_bar(bar, bar_color)
	box.add_child(bar)


func _add_kv_row(key_text: String, val_text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ThemeTokens.gap(8))
	_inspector_vbox.add_child(row)
	var k := ThemeTokens.make_label(key_text, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(k)
	var v := ThemeTokens.make_label(val_text, ThemeTokens.fs(14), ThemeTokens.text_primary(), "mono")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)


func _make_divider() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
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

	for i in DroneCatalog.menu_display_order():
		if not DroneCatalog.is_preset_available(i):
			continue
		var is_freestyle := DroneCatalog.is_uman(i)
		if _drone_filter == "freestyle" and not is_freestyle:
			continue
		if _drone_filter == "tactical" and is_freestyle:
			continue

		var uid := Progress.drone_unlock_id(i)
		var unlocked := Progress.is_unlocked(uid)
		var price := Progress.price_of(uid)

		var card := Button.new()
		card.name = "DroneCard_%d" % i
		card.text = ""
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.clip_text = false
		card.set_meta("preset_idx", i)
		card.set_meta("unlocked", unlocked)
		card.set_meta("price", price)

		var pad_h := ThemeTokens.gap(12)
		var pad_v := ThemeTokens.gap(7)
		var margin := MarginContainer.new()
		margin.name = "CardMargin"
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", pad_h)
		margin.add_theme_constant_override("margin_right", pad_h)
		margin.add_theme_constant_override("margin_top", pad_v)
		margin.add_theme_constant_override("margin_bottom", pad_v)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(margin)

		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", ThemeTokens.gap(3))
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(vb)

		var title_lbl := ThemeTokens.make_label("", ThemeTokens.fs(15), ThemeTokens.text_primary(), "bold")
		title_lbl.name = "CardTitle"
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(title_lbl)

		var sub_row := HBoxContainer.new()
		sub_row.name = "CardSubRow"
		sub_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
		sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(sub_row)

		var sub_icon := ThemeTokens.make_icon_rect("check", 14, ThemeTokens.accent())
		sub_icon.name = "CardSubIcon"
		sub_icon.visible = false
		sub_row.add_child(sub_icon)

		var sub_lbl := ThemeTokens.make_label("", ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
		sub_lbl.name = "CardSub"
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_row.add_child(sub_lbl)

		card.set_meta("title_lbl", title_lbl)
		card.set_meta("sub_lbl", sub_lbl)
		card.set_meta("sub_icon", sub_icon)
		card.pressed.connect(_on_drone_card_pressed.bind(i, unlocked, price))
		_drone_strip_hbox.add_child(card)
		_drone_cards[i] = card

	_update_drone_card_styles()


func _update_drone_card_styles() -> void:
	var en := ThemeTokens.is_en()
	var fs_title := ThemeTokens.fs(15)
	var fs_sub := ThemeTokens.fs(13)
	var pad_h := ThemeTokens.gap(12)
	var icon_sz := ThemeTokens.icon_px(14)
	var card_h := ThemeTokens.sz(88, 76)
	var base_min_w := float(ThemeTokens.sz(182, 164))
	var f_bold := ThemeTokens.font_ui_bold()
	var f_mono := ThemeTokens.font_mono()

	for idx_key in _drone_cards.keys():
		var idx: int = int(idx_key)
		var card := _drone_cards[idx_key] as Button
		if card == null or not is_instance_valid(card):
			continue
		var unlocked: bool = bool(card.get_meta("unlocked", true))
		var dname := DroneCatalog.get_drone_name(idx)
		var dtag := DroneCatalog.get_drone_tag(idx)
		var title_lbl := card.get_meta("title_lbl") as Label
		var sub_lbl := card.get_meta("sub_lbl") as Label
		var sub_icon := card.get_meta("sub_icon") as TextureRect

		var status_text := dtag
		var variant := "ghost"
		var title_col := ThemeTokens.text_primary()
		var sub_col := ThemeTokens.text_secondary()
		var icon_id := ""
		var icon_col := ThemeTokens.accent()

		if not unlocked:
			var price := Progress.price_of(Progress.drone_unlock_id(idx))
			status_text = ("FULL VERSION" if en else "ПОВНА ВЕРСІЯ") if FullVersion.enabled else "%d" % price
			variant = "ghost"
			title_col = ThemeTokens.text_secondary()
			sub_col = ThemeTokens.warning()
			icon_id = "lock"
			icon_col = ThemeTokens.warning()
		elif idx == _preview_preset:
			variant = "selected"
			title_col = ThemeTokens.accent()
			sub_col = ThemeTokens.accent()
			if idx == Global.drone_preset:
				status_text = "ACTIVE" if en else "АКТИВНИЙ"
				icon_id = "check"
			else:
				status_text = "PREVIEW" if en else "ОГЛЯД"
				icon_id = "eye"
			icon_col = ThemeTokens.accent()
		elif idx == Global.drone_preset:
			variant = "default"
			status_text = "ACTIVE" if en else "АКТИВНИЙ"
			title_col = ThemeTokens.text_primary()
			sub_col = ThemeTokens.success()
			icon_id = "check"
			icon_col = ThemeTokens.success()

		ThemeTokens.apply_button(card, variant, 10, 6, 4)
		card.tooltip_text = "%s — %s" % [dname, dtag]

		if title_lbl != null:
			title_lbl.text = dname
			title_lbl.add_theme_font_size_override("font_size", fs_title)
			title_lbl.add_theme_color_override("font_color", title_col)
		if sub_lbl != null:
			sub_lbl.text = status_text
			sub_lbl.add_theme_font_size_override("font_size", fs_sub)
			sub_lbl.add_theme_color_override("font_color", sub_col)
		if sub_icon != null:
			if icon_id.is_empty():
				sub_icon.visible = false
			else:
				sub_icon.visible = true
				sub_icon.texture = ThemeTokens.IconsScript.get_icon(icon_id, icon_sz)
				sub_icon.custom_minimum_size = Vector2(icon_sz, icon_sz)
				sub_icon.modulate = icon_col

		# Auto-size card width from measured string extents so NO drone name or class tag ever clips mid-word
		var w1 := f_bold.get_string_size(dname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_title).x
		var w2 := f_mono.get_string_size(status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_sub).x
		if not icon_id.is_empty():
			w2 += float(icon_sz + ThemeTokens.gap(6))
		var target_w := maxf(base_min_w, maxf(w1, w2) + float(pad_h * 2 + 16))
		card.custom_minimum_size = Vector2(ceilf(target_w), float(card_h))


# ==============================================================================
# USER ACTIONS
# ==============================================================================
func _on_drone_card_pressed(preset_idx: int, unlocked: bool, price: int) -> void:
	if not FullVersion.allows(Progress.drone_unlock_id(preset_idx)):
		FullVersion.show_offer()
	elif not unlocked:
		if _audio != null:
			_audio.play_warning()
		_show_toast(
				ThemeTokens.tx("Потрібно відкрити в Ангарі за %d монет", "Unlock in Hangar for %d coins") % price,
				ThemeTokens.warning())
		return
	if preset_idx == _preview_preset:
		return
	if _audio != null:
		_audio.play_select(1.04)
	_load_preview_drone(preset_idx, false)
	var card := _drone_cards.get(preset_idx) as Control
	if card != null:
		_pulse_control(card)


func _on_filter_selected(filter_id: String) -> void:
	_drone_filter = filter_id
	for fid in _filter_buttons.keys():
		var btn := _filter_buttons[fid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(fid) == _drone_filter else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(3))
	_rebuild_drone_strip()


func _on_category_selected(cat_id: String) -> void:
	_active_category = cat_id
	_eyedropper_3d_mode = false
	_sticker_place_3d_mode = false
	_live_dragging_sticker = false
	if _preview != null:
		_preview.set_surface_pick_no_focus(cat_id == "stickers")
	if not (cat_id in ["paint", "materials"]):
		_selected_zone = ""
		_selected_mesh_name = ""
	_update_category_button_styles()
	var cbtn := _category_buttons.get(cat_id) as Control
	if cbtn != null:
		_pulse_control(cbtn)
	if _preview != null:
		_preview.focus_category(cat_id)
	if _audio != null:
		_audio.play_camera_focus()
	_rebuild_inspector()
	_update_focus_pill()
	# On narrow mobile screens, picking a category automatically slides out the left rail
	# and opens the right inspector so the user can edit immediately while keeping the drone visible.
	if _compact_mode and _should_mutually_exclude_drawers() and _left_drawer_open:
		_left_drawer_open = false
		_right_drawer_open = true
		_apply_drawer_visibility(true)


func _on_cycle_quality_pressed() -> void:
	var nxt := (QualityManager.level() + 1) % 3
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null and gfx.has_method("apply_quality_preset"):
		gfx.call("apply_quality_preset", nxt)
		if gfx.has_method("save_graphics_settings"):
			gfx.call("save_graphics_settings")
	else:
		_on_graphics_quality_changed(nxt)
	if _audio != null:
		_audio.play_select(1.08)
	_show_toast(
		ThemeTokens.tx("Графіка майстерні: %s", "Workshop Quality: %s") % QualityManager.level_name(nxt).to_upper(),
		ThemeTokens.accent()
	)


func _on_lighting_mode_pressed(mode_id: String) -> void:
	if _preview == null:
		return
	var env := _preview.get_studio_environment()
	if env != null:
		env.set_lighting_mode(mode_id)
		_show_toast(
				EnvScript.get_mode_description(mode_id, ThemeTokens.is_en()),
				ThemeTokens.accent())


func _on_quick_view_pressed(view_id: String) -> void:
	if _preview == null:
		return
	var cam := _preview.get_workshop_camera()
	if cam != null:
		if view_id == "FPV":
			_preview.refresh_fpv_camera_tilt()
		cam.set_quick_view(view_id)
		if _audio != null:
			_audio.play_camera_focus()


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
	if _audio != null:
		_audio.play_camera_focus()
	_update_focus_pill()


func _can_commit() -> bool:
	if not FullVersion.allows(Progress.drone_unlock_id(_preview_preset)) \
			or not FullVersion.style_allowed(_working_config != null and _working_config.is_factory()):
		FullVersion.show_offer()
		return false
	return true


func _on_apply_pressed() -> void:
	if not _can_commit():
		return
	_commit_selected_drone()
	if _audio != null:
		_audio.play_confirm()
	if _apply_btn != null:
		_pulse_control(_apply_btn)
	_show_toast(
			ThemeTokens.tx("Дизайн і дрон %s збережено", "Saved %s & customization") % DroneCatalog.get_drone_name(_preview_preset),
			ThemeTokens.success())


func _commit_selected_drone() -> void:
	if _working_config != null:
		CustomizationScript.save_active_config(_preview_preset, _working_config)
		_saved_config = _working_config.clone_config()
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
	var config_dirty := (_working_config != null and _saved_config != null and not _working_config.equals_config(_saved_config))
	if config_dirty:
		_working_config = _saved_config.clone_config()
		_active_preset_id = ""
		_active_build_id = ""
		_last_gen_palette = _working_config.scheme_colors.duplicate()
		_history.reset(_working_config)
		_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
		_live_dragging_sticker = false
		_apply_working_config()
		_rebuild_inspector()
		_show_toast(ThemeTokens.tx("Зміни дизайну скасовано", "Design changes reverted"), ThemeTokens.text_secondary())
	elif _preview_preset != _initial_preset:
		_load_preview_drone(_initial_preset, false)
		_show_toast(ThemeTokens.tx("Зміни скасовано", "Changes reverted"), ThemeTokens.text_secondary())
	else:
		_on_back_pressed()


func _on_test_flight_pressed() -> void:
	if not _can_commit():
		return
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
	if not FullVersion.allows("map_" + sel_map):
		sel_map = "ruins"
	Global.menu_settings["selected_map"] = sel_map
	Global.save_menu_settings()

	var scene_path: String = str(TEST_FLIGHT_SCENES[sel_map])
	_release_workshop_resources()

	var sl := get_node_or_null("/root/SceneLoader")
	if sl != null and sl.has_method("start_level_load"):
		var started := bool(sl.call("start_level_load", scene_path, sel_map,
				Global.PlayMode.TRAINING, 1, Global.get_difficulty_name(), false))
		if started:
			return
		_launching_flight = false
		return

	get_tree().change_scene_to_file(scene_path)


func _release_workshop_resources() -> void:
	for tw in [_toast_tween, _inspector_tween, _left_drawer_tween, _right_drawer_tween, _dirty_pulse_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	_toast_tween = null
	_inspector_tween = null
	_left_drawer_tween = null
	_right_drawer_tween = null
	_dirty_pulse_tween = null
	if _audio != null and is_instance_valid(_audio):
		_audio.release_resources()
	if _thumb_renderer != null and is_instance_valid(_thumb_renderer):
		_thumb_renderer.release_resources()
	if _preview != null and is_instance_valid(_preview):
		_preview.release_resources()
	CustomizationScript.release_workshop_ui_caches(false)


func _exit_tree() -> void:
	var gfx := get_node_or_null("/root/Graphics")
	if gfx != null:
		if gfx.has_signal("quality_changed") and gfx.quality_changed.is_connected(_on_graphics_quality_changed):
			gfx.quality_changed.disconnect(_on_graphics_quality_changed)
		if gfx.has_signal("eco_mode_changed") and gfx.eco_mode_changed.is_connected(_on_graphics_eco_changed):
			gfx.eco_mode_changed.disconnect(_on_graphics_eco_changed)
	_release_workshop_resources()


func _on_back_pressed() -> void:
	_release_workshop_resources()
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
	if _menu_frame_overlay != null:
		_menu_frame_overlay.visible = not hidden
	if _exploded_overlay != null:
		_exploded_overlay.set_suppressed(hidden or is_photo_mode_active())
	if _restore_ui_btn != null:
		_restore_ui_btn.visible = hidden
		if hidden:
			_update_restore_btn_safe_position()


# ==============================================================================
# STAGE 8 PREMIUM FEATURES: PHOTO MODE, EXPLODED VIEW, BEFORE/AFTER,
# WEAR & DIRT, DESIGN CODE, FAVORITES HUB & QUICK CUSTOMIZATION
# ==============================================================================
func is_photo_mode_active() -> bool:
	return _photo_mode != null and _photo_mode.is_photo_mode_active()


func set_photo_mode_active(active: bool) -> void:
	if _photo_mode == null:
		return
	if active == _photo_mode.is_photo_mode_active():
		return
	if active:
		if _before_after_active:
			set_before_after_active(false)
		_ui_hidden = false
		if _hud_margin != null:
			_hud_margin.visible = false
		if _menu_frame_overlay != null:
			_menu_frame_overlay.visible = false
		if _restore_ui_btn != null:
			_restore_ui_btn.visible = false
		if _exploded_overlay != null:
			_exploded_overlay.set_suppressed(true)
		var bname := _working_config.build_name if _working_config != null else "Factory"
		_photo_mode.enter_photo_mode(_preview_preset, bname)
		if _audio != null:
			_audio.play_camera_focus()
	else:
		_photo_mode.exit_photo_mode()


func _on_photo_mode_closed() -> void:
	if _hud_margin != null:
		_hud_margin.visible = not _ui_hidden
	if _menu_frame_overlay != null:
		_menu_frame_overlay.visible = not _ui_hidden
	if _exploded_overlay != null:
		_exploded_overlay.set_suppressed(_ui_hidden)
	_update_lighting_button_styles()
	_update_quick_view_styles()
	_refresh_studio_action_buttons()
	_update_focus_pill()


func _on_photo_snapshot_saved(res: Dictionary) -> void:
	if _audio != null:
		_audio.play_photo_shutter()
	if bool(res.get("ok", false)):
		_show_toast(
			ThemeTokens.tx("Знімок збережено: %s", "Snapshot saved: %s") % str(res.get("filename", "")),
			ThemeTokens.success()
		)


func is_before_after_active() -> bool:
	return _before_after_active


func set_before_after_active(active: bool) -> void:
	if _preview == null or _working_config == null or _saved_config == null:
		return
	if active == _before_after_active:
		return
	if active:
		var has_unsaved := not _working_config.equals_config(_saved_config)
		if not has_unsaved and _working_config.is_factory():
			return
		_before_after_active = true
		var did := str(DroneCatalog.preset(_preview_preset).get("id", ""))
		var compare_cfg: ConfigScript = _saved_config if has_unsaved else ConfigScript.create_default(_preview_preset, did)
		_preview.apply_configuration(compare_cfg)
		if _audio != null:
			_audio.play_select(0.92)
	else:
		_before_after_active = false
		_preview.apply_configuration(_working_config, _selected_sticker_uid if _live_dragging_sticker else "")
		if _audio != null:
			_audio.play_select(1.06)
	_update_before_after_button_style()
	_update_focus_pill()


func _update_before_after_button_style() -> void:
	if _before_after_btn == null:
		return
	var can_cmp := (_working_config != null and _saved_config != null) \
			and ((not _working_config.equals_config(_saved_config)) or (not _working_config.is_factory()))
	_before_after_btn.disabled = not can_cmp
	ThemeTokens.apply_button(
		_before_after_btn,
		"accent_orange" if _before_after_active else "ghost",
		10,
		6 if _compact_mode else ThemeTokens.gap(10),
		6 if _compact_mode else ThemeTokens.gap(5)
	)
	ThemeTokens.set_button_icon(_before_after_btn, "compare", 20, _compact_mode)


func set_exploded_view(enabled: bool, instant: bool = false) -> void:
	if _preview == null:
		return
	_preview.set_exploded_view(enabled, instant)


func is_exploded_view() -> bool:
	return _preview != null and _preview.is_exploded_view()


func _on_toggle_exploded_view() -> void:
	if _preview == null:
		return
	_preview.toggle_exploded_view(false)


func _on_exploded_view_changed(enabled: bool) -> void:
	if _audio != null:
		_audio.play_exploded_toggle(enabled)
	_refresh_studio_action_buttons()
	if _photo_mode != null and _photo_mode.is_photo_mode_active():
		_photo_mode.refresh_ui()
	_update_focus_pill()
	_show_toast(
		ThemeTokens.tx("Розбирання (ASSEMBLY): натисніть на деталь або підпис для заміни", "Exploded View (ASSEMBLY): tap any part or callout to customize") if enabled
		else ThemeTokens.tx("Дрон зібрано", "Drone reassembled"),
		ThemeTokens.accent()
	)


func _on_exploded_callout_clicked(category_id: String, zone_id: String) -> void:
	_selected_zone = zone_id
	_selected_mesh_name = ""
	if PartClassifier.is_paintable_zone(zone_id):
		_active_paint_zone = zone_id
	_active_category = category_id
	_update_category_button_styles()
	if _preview != null:
		_preview.focus_zone(zone_id)
	if _audio != null:
		_audio.play_select(1.08)
	_rebuild_inspector()
	_update_focus_pill()
	if _compact_mode and _should_mutually_exclude_drawers():
		_left_drawer_open = false
		_right_drawer_open = true
		_apply_drawer_visibility(true)


func _on_env_style_changed(style_id: String) -> void:
	_update_focus_pill()
	if _photo_mode != null and _photo_mode.is_photo_mode_active():
		_photo_mode.refresh_ui()
	if _active_category == "quick" and _active_quick_editor != null and is_instance_valid(_active_quick_editor):
		_active_quick_editor.set_state(_preview_preset, _working_config, style_id, _quick_subtab)


func _populate_quick_inspector() -> void:
	var hdr := ThemeTokens.make_label(
		ThemeTokens.tx("ШВИДКИЙ ТЮНІНГ ТА СТУДІЯ", "QUICK STUDIO & TOOLS"),
		ThemeTokens.fs(18), ThemeTokens.text_primary(), "display"
	)
	_inspector_vbox.add_child(hdr)

	var env_style := "studio"
	if _preview != null and _preview.get_studio_environment() != null:
		env_style = _preview.get_studio_environment().get_environment_style()

	_active_quick_editor = QuickEditorWidget.new()
	_active_quick_editor.name = "WorkshopQuickEditor"
	_active_quick_editor.set_state(_preview_preset, _working_config, env_style, _quick_subtab)
	_active_quick_editor.quick_style_requested.connect(_on_quick_style_requested)
	_active_quick_editor.quick_color_changed.connect(_on_quick_color_changed)
	_active_quick_editor.quick_prop_changed.connect(_on_quick_prop_changed)
	_active_quick_editor.quick_apply_requested.connect(_on_apply_pressed)
	_active_quick_editor.environment_style_selected.connect(_on_environment_style_selected)
	_active_quick_editor.wear_changed.connect(_on_wear_changed)
	_active_quick_editor.clean_drone_requested.connect(_on_clean_drone_pressed)
	_active_quick_editor.favorite_color_applied.connect(_on_favorite_color_applied)
	_active_quick_editor.favorite_material_applied.connect(_on_favorite_material_applied)
	_active_quick_editor.favorite_part_applied.connect(_on_favorite_part_applied)
	_active_quick_editor.favorite_preset_applied.connect(_on_design_preset_selected)
	_active_quick_editor.favorite_build_applied.connect(func(bid: String): _on_load_my_build_requested(bid, false))
	_inspector_vbox.add_child(_active_quick_editor)


func _on_quick_style_requested(preset_id: String) -> void:
	_quick_subtab = "quick"
	_on_design_preset_selected(preset_id)


func _on_quick_color_changed(role: String, color: Color) -> void:
	if _working_config == null or _preview == null:
		return
	_quick_subtab = "quick"
	var cls := _preview.get_classification()
	MaterialManager.apply_whole_drone_color(_working_config, role, color, cls)
	if role == "accent":
		var pts := _working_config.get_parts()
		var hx := PaletteScript.to_hex(color)
		pts["prop_front_color"] = hx
		pts["prop_all_color"] = hx
		pts["motor_band_color"] = hx
		pts["frame_standoff_color"] = hx
		_working_config.set_parts(pts)
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_select(1.06)


func _on_quick_prop_changed(prop_part_id: String, prop_material: String) -> void:
	if _working_config == null:
		return
	_quick_subtab = "quick"
	var pts := _working_config.get_parts()
	pts["propellers"] = prop_part_id
	pts["prop_material"] = prop_material
	var meta := PartDefScript.get_prop_material_meta(prop_material)
	if float(meta.get("opacity", 1.0)) < 0.99:
		pts["prop_opacity"] = float(meta["opacity"])
	pts["prop_customized"] = true
	_working_config.set_parts(pts)
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_part_install()


func _on_environment_style_selected(style_id: String) -> void:
	_quick_subtab = "env"
	if _preview != null and _preview.get_studio_environment() != null:
		_preview.get_studio_environment().set_environment_style(style_id, true)
		Global.save_menu_settings()
	if _audio != null:
		_audio.play_select(1.04)
	_show_toast(
		ThemeTokens.tx("Студія: %s", "Environment: %s") % EnvScript.get_style_label(style_id, ThemeTokens.is_en()),
		ThemeTokens.accent()
	)


func _on_wear_changed(wear_dict: Dictionary, commit_hist: bool) -> void:
	if _working_config == null:
		return
	_quick_subtab = "wear"
	_working_config.set_wear(wear_dict)
	_apply_working_config()
	if commit_hist:
		_commit_history()
		_rebuild_inspector()
		if _audio != null:
			_audio.play_select(0.98)


func _on_clean_drone_pressed() -> void:
	if _working_config == null:
		return
	_working_config.clean_drone()
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_clean_drone()
	_show_toast(ThemeTokens.tx("Дрон ідеально очищено (CLEAN DRONE)", "Drone washed to Factory New!"), ThemeTokens.success())


func _on_design_code_imported(res: Dictionary) -> void:
	if not bool(res.get("ok", false)):
		return
	var cfg := res.get("config", null) as ConfigScript
	if cfg == null:
		return
	var target_idx := clampi(int(res.get("target_preset_idx", _preview_preset)), 0, maxi(DroneCatalog.count() - 1, 0))
	var locked := bool(res.get("drone_locked", false))
	if not locked and target_idx != _preview_preset:
		_load_preview_drone(target_idx, false)
	_working_config = cfg.clone_config()
	_active_preset_id = ""
	_active_build_id = ""
	_last_gen_palette = _working_config.scheme_colors.duplicate()
	_selected_sticker_uid = str((_working_config.stickers[-1] as Dictionary).get("uid", "")) if not _working_config.stickers.is_empty() else ""
	_live_dragging_sticker = false
	_apply_working_config()
	_commit_history()
	_rebuild_inspector()
	if _audio != null:
		_audio.play_confirm()
	var warns: Array = res.get("warnings", [])
	if not warns.is_empty():
		_show_toast(str(warns[0]), ThemeTokens.warning())
	else:
		_show_toast(ThemeTokens.tx("Код дизайну імпортовано (натисніть ЗАСТОСУВАТИ)", "Design code imported (tap APPLY to save)"), ThemeTokens.success())


func _on_favorite_color_applied(color: Color) -> void:
	if _working_config == null or _preview == null:
		return
	_quick_subtab = "favorites"
	MaterialManager.apply_whole_drone_color(_working_config, "accent", color, _preview.get_classification())
	_apply_working_config()
	_commit_history()
	if _audio != null:
		_audio.play_select(1.08)
	_show_toast(ThemeTokens.tx("Застосовано улюблений колір: %s", "Applied favorite color: %s") % PaletteScript.to_hex(color), ThemeTokens.accent())


func _on_favorite_material_applied(mat_id: String) -> void:
	if _working_config == null:
		return
	_quick_subtab = "favorites"
	_ensure_valid_active_paint_zone()
	_working_config.set_zone_material(_active_paint_zone, mat_id)
	_apply_working_config()
	_commit_history()
	if _audio != null:
		_audio.play_select(1.05)
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	_show_toast(ThemeTokens.tx("Матеріал: %s", "Material: %s") % def.get_label(ThemeTokens.is_en()), ThemeTokens.accent())


func _on_favorite_part_applied(part_id: String) -> void:
	if _working_config == null:
		return
	_quick_subtab = "favorites"
	var pdef := PartDefScript.get_part(part_id) as PartDefScript
	if pdef == null:
		return
	var pts := _working_config.get_parts()
	var compat := StatsCalc.check_part_compatibility(_preview_preset, pts, part_id, _working_config.stickers.size())
	if not bool(compat.get("compatible", true)):
		if _audio != null:
			_audio.play_warning()
		var errs: Array = compat.get("errors", [])
		_show_toast(str(errs[0]) if not errs.is_empty() else ThemeTokens.tx("Несумісна деталь", "Incompatible part"), ThemeTokens.warning())
		return
	if pdef.category == "accessories":
		_working_config.toggle_accessory(part_id, true)
	else:
		_working_config.set_installed_part(pdef.category, part_id)
	_apply_working_config()
	_commit_history()
	if _audio != null:
		_audio.play_part_install()
	_show_toast(ThemeTokens.tx("Встановлено: %s", "Fitted: %s") % pdef.get_label(ThemeTokens.is_en()), ThemeTokens.success())


func _update_restore_btn_safe_position() -> void:
	if _restore_ui_btn == null:
		return
	var safe := _read_safe_area()
	var right_pad := maxf(16.0, float(safe.get("right", 0.0)) + 12.0)
	var top_pad := maxf(12.0, float(safe.get("top", 0.0)) + 10.0)
	var rw := float(ThemeTokens.sz(190, 168))
	var rh := float(ThemeTokens.btn_h(44))
	_restore_ui_btn.custom_minimum_size = Vector2(rw, rh)
	_restore_ui_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.set_button_icon(_restore_ui_btn, "show_ui", 20, false)
	_restore_ui_btn.offset_right = -right_pad
	_restore_ui_btn.offset_left = -(right_pad + rw)
	_restore_ui_btn.offset_top = top_pad
	_restore_ui_btn.offset_bottom = top_pad + rh


# ==============================================================================
# RESPONSIVE, MOBILE SAFE AREA & SLIDE-OUT DRAWERS
# ==============================================================================
func is_compact_mode() -> bool:
	return _compact_mode


func is_left_drawer_open() -> bool:
	return _left_drawer_open


func is_right_drawer_open() -> bool:
	return _right_drawer_open


func _should_mutually_exclude_drawers() -> bool:
	var sz := get_viewport_rect().size
	return sz.x < 1160.0 or sz.y < 640.0 or ThemeTokens.is_volt_style()


func _on_toggle_left_drawer() -> void:
	var next_open := not _left_drawer_open
	_left_drawer_open = next_open
	if next_open and _compact_mode and _should_mutually_exclude_drawers():
		_right_drawer_open = false
	_apply_drawer_visibility(true)


func _on_toggle_right_drawer() -> void:
	var next_open := not _right_drawer_open
	_right_drawer_open = next_open
	if next_open and _compact_mode and _should_mutually_exclude_drawers():
		_left_drawer_open = false
	_apply_drawer_visibility(true)


func set_drawers_open(left_open: bool, right_open: bool, animate: bool = false) -> void:
	_left_drawer_open = left_open
	_right_drawer_open = right_open
	_apply_drawer_visibility(animate)


func _apply_responsive_layout() -> void:
	var vp_sz := get_viewport_rect().size
	ThemeTokens.update_viewport_metrics(vp_sz)
	var scale_changed := absf(_last_ui_scale - ThemeTokens.ui_scale()) > 0.04
	_last_ui_scale = ThemeTokens.ui_scale()

	var prev_short := _short_mode
	_compact_mode = vp_sz.x < 1160.0 or vp_sz.y < 640.0 or ThemeTokens.is_volt_style()
	_exploded_overlay.safe_content = _hud_root if _compact_mode else null
	_short_mode = vp_sz.y < 640.0
	var very_narrow := vp_sz.x < 920.0
	var sq := ThemeTokens.btn_h(42)

	if _menu_frame_overlay != null:
		_menu_frame_overlay.queue_redraw()
	if _hud_root != null:
		_hud_root.add_theme_constant_override("separation", ThemeTokens.gap(5 if _short_mode else 7))
	if _top_bar_panel != null:
		_top_bar_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(10), ThemeTokens.gap(6)))
	if _top_bar_hbox != null:
		_top_bar_hbox.add_theme_constant_override("separation", ThemeTokens.gap(6))
	if _toggle_left_btn != null:
		_toggle_left_btn.visible = _compact_mode
		_toggle_left_btn.custom_minimum_size = Vector2(sq, sq)
		ThemeTokens.set_button_icon(_toggle_left_btn, "menu", 22, true)
	if _toggle_right_btn != null:
		_toggle_right_btn.visible = _compact_mode
		_toggle_right_btn.custom_minimum_size = Vector2(sq, sq)
		ThemeTokens.set_button_icon(_toggle_right_btn, "inspector", 22, true)
	if _lighting_row != null:
		_lighting_row.visible = not _compact_mode
	if _lighting_cycle_btn != null:
		_lighting_cycle_btn.visible = _compact_mode
		_lighting_cycle_btn.custom_minimum_size = Vector2(ThemeTokens.sz(106, 94), sq)
		_lighting_cycle_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))

	if _back_btn != null:
		_back_btn.custom_minimum_size = Vector2(sq if very_narrow else ThemeTokens.sz(112, 98), sq)
		_back_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
		ThemeTokens.set_button_icon(_back_btn, "back", 19, very_narrow)
	if _title_lbl != null:
		_title_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(16 if _compact_mode else 18))
	if _dirty_badge != null:
		_dirty_badge.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	if _drone_header_lbl != null:
		_drone_header_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _quality_btn != null:
		_quality_btn.custom_minimum_size = Vector2(ThemeTokens.sz(58, 52) if _compact_mode else 0, sq)
		_quality_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _lang_btn != null:
		_lang_btn.custom_minimum_size = Vector2(ThemeTokens.sz(50, 46), sq)
		_lang_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))

	for sq_pair in [
		[_undo_btn, "undo"],
		[_redo_btn, "redo"],
		[_photo_mode_btn, "camera_photo"],
		[_hide_ui_btn, "hide_ui"],
	]:
		var sb := sq_pair[0] as Button
		if sb != null:
			sb.custom_minimum_size = Vector2(sq, sq)
			ThemeTokens.set_button_icon(sb, str(sq_pair[1]), 21, true)

	if _before_after_btn != null:
		_before_after_btn.custom_minimum_size = Vector2(sq if _compact_mode else 0, sq)
		_before_after_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.set_button_icon(_before_after_btn, "compare", 20, _compact_mode)
	if _reset_design_btn != null:
		_reset_design_btn.custom_minimum_size = Vector2(sq if _compact_mode else 0, sq)
		_reset_design_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.set_button_icon(_reset_design_btn, "reset", 20, _compact_mode)

	if _focus_pill != null:
		_focus_pill.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
			ThemeTokens.panel_dark(), ThemeTokens.border_strong(), ThemeTokens.gap(16), ThemeTokens.gap(5)))
	if _focus_pill_lbl != null:
		_focus_pill_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _status_toast_lbl != null:
		_status_toast_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _hint_lbl != null:
		_hint_lbl.visible = not _compact_mode and not _short_mode
		_hint_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(13))

	# Scale Left Category Rail buttons, icons & badges
	if _cat_vbox != null:
		_cat_vbox.add_theme_constant_override("separation", ThemeTokens.gap(5))
	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var cbtn := _category_buttons.get(cid) as Button
		if cbtn != null:
			cbtn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
			cbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
			ThemeTokens.set_button_icon(cbtn, str(cat["icon_id"]), 20, false)
		var blbl := _category_badges.get(cid) as Label
		if blbl != null:
			blbl.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
			blbl.offset_left = -ThemeTokens.sz(56, 44)
			blbl.offset_right = -ThemeTokens.gap(8)

	# Bottom dock: aligned left filters, spacious drone carousel, large action buttons
	var act_h := ThemeTokens.btn_h(40 if not _short_mode else 38)
	var filt_h := ThemeTokens.sz(28, 26) if _short_mode else ThemeTokens.sz(30, 28)
	var dock_inner_h := maxi(act_h * 2 + ThemeTokens.gap(5), filt_h * 3 + ThemeTokens.gap(4) * 2)

	if _bottom_panel != null:
		_bottom_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(10), ThemeTokens.gap(6)))
	if _bottom_outer != null:
		_bottom_outer.add_theme_constant_override("separation", ThemeTokens.gap(18))
	if _filter_col != null:
		_filter_col.add_theme_constant_override("separation", ThemeTokens.gap(4))
	for fid in _filter_buttons.keys():
		var fbtn := _filter_buttons[fid] as Button
		if fbtn != null:
			fbtn.custom_minimum_size = Vector2(ThemeTokens.sz(128, 112), filt_h)
			fbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	if _drone_strip_scroll != null:
		_drone_strip_scroll.custom_minimum_size.y = float(dock_inner_h)
	if _drone_strip_hbox != null:
		_drone_strip_hbox.add_theme_constant_override("separation", ThemeTokens.gap(8))

	if _act_col != null:
		_act_col.add_theme_constant_override("separation", ThemeTokens.gap(5))
	if _act_top_row != null:
		_act_top_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	var cancel_w := ThemeTokens.sz(122, 106)
	var apply_w := ThemeTokens.sz(154, 134)
	if _cancel_btn != null:
		_cancel_btn.custom_minimum_size = Vector2(ThemeTokens.btn_h(42) if very_narrow else cancel_w, act_h)
		_cancel_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _apply_btn != null:
		_apply_btn.custom_minimum_size = Vector2(apply_w, act_h)
		_apply_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.set_button_icon(_apply_btn, "check", 18, false)
	if _test_flight_btn != null:
		_test_flight_btn.custom_minimum_size = Vector2(cancel_w + apply_w + ThemeTokens.gap(6), act_h)
		_test_flight_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
		ThemeTokens.set_button_icon(_test_flight_btn, "play", 18, false)

	if (prev_short != _short_mode or scale_changed) and _drone_strip_hbox != null:
		_rebuild_drone_strip()
		call_deferred("_scroll_to_active_drone_card")

	# Floating Camera Bar: generous finger-friendly touch zones without overlapping drone
	var cam_h := ThemeTokens.btn_h(38)
	if _cam_panel != null:
		_cam_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(8), ThemeTokens.gap(5)))
	if _cam_vbox != null:
		_cam_vbox.add_theme_constant_override("separation", ThemeTokens.gap(4))
	if _cam_views_row != null:
		_cam_views_row.add_theme_constant_override("separation", ThemeTokens.gap(4))
	if _cam_actions_row != null:
		_cam_actions_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	for vid in _view_buttons.keys():
		var vbtn := _view_buttons[vid] as Button
		if vbtn != null:
			vbtn.custom_minimum_size = Vector2(ThemeTokens.sz(46, 40), cam_h)
			vbtn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	for ab in [_auto_rotate_btn, _spin_btn, _assembly_btn, _highlight_toggle_btn, _reset_cam_btn]:
		if ab != null:
			ab.custom_minimum_size = Vector2(cam_h if ab == _reset_cam_btn else 0, cam_h)
			ab.add_theme_font_size_override("font_size", ThemeTokens.fs(13))

	if _left_panel != null:
		_left_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(8), ThemeTokens.gap(8)))
	if _right_panel != null:
		_right_panel.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(12), ThemeTokens.gap(10)))
	if _inspector_vbox != null:
		_inspector_vbox.add_theme_constant_override("separation", ThemeTokens.gap(10))

	# Generous drawer widths scaled to viewport while keeping center showcase clear
	_left_target_w = clampf(vp_sz.x * 0.22, float(ThemeTokens.sz(222, 200)), float(ThemeTokens.sz(260, 240))) if _compact_mode \
			else float(ThemeTokens.sz(228, 210))
	_right_target_w = clampf(vp_sz.x * 0.34, float(ThemeTokens.sz(340, 316)), float(ThemeTokens.sz(420, 360))) if _compact_mode \
			else float(ThemeTokens.sz(376, 344))

	if _compact_mode and _should_mutually_exclude_drawers():
		_left_drawer_open = false
		_right_drawer_open = false
	else:
		_left_drawer_open = true
		_right_drawer_open = true

	_apply_drawer_visibility(false)
	_update_restore_btn_safe_position()
	_refresh_compact_labels()
	if scale_changed and _inspector_vbox != null and _inspector_vbox.get_child_count() > 0:
		_rebuild_inspector()


func _sync_camera_stage() -> void:
	if not is_instance_valid(_preview) or not is_instance_valid(_cam_panel) or not is_inside_tree():
		return
	var camera := _preview.get_workshop_camera()
	if camera == null or not camera.is_inside_tree() or size.x <= 0 or size.y <= 0:
		return
	var stage := _exploded_overlay.stage
	if not stage.is_visible_in_tree():
		camera.set_stage(Rect2(0,0,1,1))
		return
	# Ignore temporary toast height so a color change cannot move the camera.
	var origin := stage.global_position - global_position
	var extent := Vector2(stage.size.x,_cam_panel.global_position.y-stage.global_position.y)
	camera.set_stage(Rect2(origin/size,extent/size))


func _apply_drawer_visibility(animate: bool = false) -> void:
	var can_anim := animate and is_inside_tree()
	var show_left := (not _compact_mode) or _left_drawer_open
	var show_right := (not _compact_mode) or _right_drawer_open

	# Leave an automatic part close-up with the last drawer. Keep manual orbits intact.
	var closing_last := not show_left and not show_right and (_left_panel.visible or _right_panel.visible)
	if closing_last and is_exploded_view():
		var camera := _preview.get_workshop_camera()
		if camera != null and camera.get_active_view() == "FOCUS":
			camera.reset_view()

	_set_drawer_panel_state(_left_panel, show_left, _left_target_w, can_anim, true)
	_set_drawer_panel_state(_right_panel, show_right, _right_target_w, can_anim, false)
	_sync_callout_drawers()

	if _toggle_left_btn != null:
		ThemeTokens.apply_button(_toggle_left_btn, "selected" if _left_drawer_open else "ghost", 10, 6, 6)
		ThemeTokens.set_button_icon(_toggle_left_btn, "menu", 22, true)
	if _toggle_right_btn != null:
		ThemeTokens.apply_button(_toggle_right_btn, "selected" if _right_drawer_open else "ghost", 10, 6, 6)
		ThemeTokens.set_button_icon(_toggle_right_btn, "inspector", 22, true)


func _sync_callout_drawers() -> void:
	# Fixed desktop columns stay in the layout. Sliding drawers block callouts
	# until the last closing panel has actually left the HBox.
	_exploded_overlay.set_drawers_visible(_compact_mode and (_left_panel.visible or _right_panel.visible))


func _set_drawer_panel_state(panel: PanelContainer, open: bool, target_w: float,
		animate: bool, is_left: bool) -> void:
	if panel == null:
		return
	var prev_tw := _left_drawer_tween if is_left else _right_drawer_tween
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()

	if not animate:
		panel.visible = open
		panel.custom_minimum_size.x = target_w if open else 0.0
		panel.modulate.a = 1.0 if open else 0.0
		if is_left:
			_left_drawer_tween = null
		else:
			_right_drawer_tween = null
		return

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if open:
		if not panel.visible:
			panel.custom_minimum_size.x = 0.0
			panel.modulate.a = 0.0
			panel.visible = true
		tw.tween_property(panel, "custom_minimum_size:x", target_w, 0.20)
		tw.tween_property(panel, "modulate:a", 1.0, 0.16)
	else:
		tw.tween_property(panel, "custom_minimum_size:x", 0.0, 0.18)
		tw.tween_property(panel, "modulate:a", 0.0, 0.14)
		tw.chain().tween_callback(func():
			if is_instance_valid(panel):
				panel.visible = false
				_sync_callout_drawers()
		)
	if is_left:
		_left_drawer_tween = tw
	else:
		_right_drawer_tween = tw


func _refresh_compact_labels() -> void:
	var en := ThemeTokens.is_en()
	var very_narrow := get_viewport_rect().size.x < 920.0
	if _back_btn != null:
		_back_btn.text = "" if very_narrow else ("BACK" if en else "НАЗАД")
		ThemeTokens.set_button_icon(_back_btn, "back", 19, very_narrow)
	if _reset_design_btn != null:
		_reset_design_btn.text = "" if _compact_mode else ("RESET" if en else "СКИД")
		ThemeTokens.set_button_icon(_reset_design_btn, "reset", 20, _compact_mode)
	if _before_after_btn != null:
		_before_after_btn.text = "" if _compact_mode else ("COMPARE" if en else "ДО/ПІСЛЯ")
		_before_after_btn.tooltip_text = "Hold to compare Before / After (B)" if en else "Утримуйте для порівняння До / Після (B)"
		ThemeTokens.set_button_icon(_before_after_btn, "compare", 20, _compact_mode)
	if _photo_mode_btn != null:
		_photo_mode_btn.text = ""
		_photo_mode_btn.tooltip_text = "Photo Studio Mode (P)" if en else "Фоторежим (P)"
		ThemeTokens.set_button_icon(_photo_mode_btn, "camera_photo", 22, true)
	if _cancel_btn != null:
		_cancel_btn.text = "" if very_narrow else ("CANCEL" if en else "СКАСУВАТИ")
		if very_narrow:
			ThemeTokens.set_button_icon(_cancel_btn, "close", 19, true)
		else:
			_cancel_btn.icon = null
	if _apply_btn != null:
		_apply_btn.text = ("SAVE" if en else "ОК") if very_narrow else ("APPLY" if en else "ЗАСТОСУВАТИ")
		ThemeTokens.set_button_icon(_apply_btn, "check", 18, false)
	if _test_flight_btn != null:
		_test_flight_btn.text = ("FLY" if en else "ПОЛІТ") if very_narrow else ("TEST FLIGHT" if en else "ТЕСТОВИЙ ПОЛІТ")
		ThemeTokens.set_button_icon(_test_flight_btn, "play", 18, false)

	var short_views_ua := {"ISOMETRIC": "3D", "FRONT": "Пер", "BACK": "Зад", "LEFT": "Лів", "RIGHT": "Пр", "TOP": "Верх", "BOTTOM": "Низ", "FPV": "FPV"}
	var short_views_en := {"ISOMETRIC": "3D", "FRONT": "Frt", "BACK": "Bck", "LEFT": "L", "RIGHT": "R", "TOP": "Top", "BOTTOM": "Bot", "FPV": "FPV"}
	for vid in CamScript.VIEW_ORDER:
		var vbtn := _view_buttons.get(vid) as Button
		if vbtn != null:
			vbtn.text = str((short_views_en if en else short_views_ua).get(vid, vid)) if _compact_mode \
					else CamScript.get_view_label(vid, en)
	_refresh_quality_button()
	_refresh_lighting_cycle_button()
	_update_quick_view_styles()
	_refresh_studio_action_buttons()


func _refresh_quality_button() -> void:
	if _quality_btn == null:
		return
	var en := ThemeTokens.is_en()
	var lvl := QualityManager.level()
	if _preview != null and _preview._quality_level >= 0:
		lvl = _preview._quality_level
	var short_names: Array = ["LOW", "MED", "HIGH"] if en else ["НИЗ", "СЕР", "ВИС"]
	var q_short := str(short_names[clampi(lvl, 0, 2)])
	var q_full := QualityManager.level_name(lvl).to_upper()
	_quality_btn.text = q_short if _compact_mode else (("GFX: %s" if en else "ГРАФІКА: %s") % q_full)
	_quality_btn.tooltip_text = ThemeTokens.tx(
		"Рівень графіки майстерні (%s) — натисніть для перемикання" % q_full,
		"Workshop Quality Tier (%s) — tap to switch" % q_full
	)


func _refresh_lighting_cycle_button() -> void:
	if _lighting_cycle_btn == null:
		return
	var active_mode := "STUDIO"
	if _preview != null and _preview.get_studio_environment() != null:
		active_mode = _preview.get_studio_environment().get_lighting_mode()
	var lbl := EnvScript.get_mode_label(active_mode, ThemeTokens.is_en())
	var icon_id := "moon" if active_mode == "NIGHT" else "sun"
	_lighting_cycle_btn.text = lbl
	ThemeTokens.set_button_icon(_lighting_cycle_btn, icon_id, 18, false)


func _refresh_all_texts() -> void:
	var en := ThemeTokens.is_en()
	if _title_lbl != null:
		_title_lbl.text = "DRONE WORKSHOP"
	if _lang_btn != null:
		_lang_btn.text = "EN" if en else "UA"
	if _hide_ui_btn != null:
		_hide_ui_btn.text = ""
		_hide_ui_btn.tooltip_text = "Hide UI (H)" if en else "Сховати інтерфейс (H)"
		ThemeTokens.set_button_icon(_hide_ui_btn, "hide_ui", 21, true)
	if _restore_ui_btn != null:
		_restore_ui_btn.text = "SHOW UI" if en else "ПОКАЗАТИ UI"
		ThemeTokens.set_button_icon(_restore_ui_btn, "show_ui", 20, false)
	if _undo_btn != null:
		_undo_btn.text = ""
		_undo_btn.tooltip_text = "Undo (Ctrl+Z)" if en else "Скасувати (Ctrl+Z)"
		ThemeTokens.set_button_icon(_undo_btn, "undo", 21, true)
	if _redo_btn != null:
		_redo_btn.text = ""
		_redo_btn.tooltip_text = "Redo (Ctrl+Y)" if en else "Повернути (Ctrl+Y)"
		ThemeTokens.set_button_icon(_redo_btn, "redo", 21, true)
	if _reset_design_btn != null:
		_reset_design_btn.tooltip_text = "Reset drone to factory finish" if en else "Скинути дрон до заводського вигляду"
	if _toggle_left_btn != null:
		_toggle_left_btn.text = ""
		_toggle_left_btn.tooltip_text = "Categories drawer" if en else "Панель категорій"
		ThemeTokens.set_button_icon(_toggle_left_btn, "menu", 22, true)
	if _toggle_right_btn != null:
		_toggle_right_btn.text = ""
		_toggle_right_btn.tooltip_text = "Inspector drawer" if en else "Панель параметрів"
		ThemeTokens.set_button_icon(_toggle_right_btn, "inspector", 22, true)
	if _hint_lbl != null:
		_hint_lbl.text = "Drag to orbit 360° · Wheel / Pinch to zoom · Click a 3D part to inspect" if en \
				else "Перетягуйте для огляду 360° · Колесо / Pinch — масштаб · Клік по деталі — фокус"
	if _cancel_btn != null:
		_cancel_btn.text = "CANCEL" if en else "СКАСУВАТИ"
	if _apply_btn != null:
		_apply_btn.text = "APPLY" if en else "ЗАСТОСУВАТИ"
	if _test_flight_btn != null:
		_test_flight_btn.text = "TEST FLIGHT" if en else "ТЕСТОВИЙ ПОЛІТ"

	for fm in FILTER_MODES:
		var fid: String = str(fm["id"])
		var fbtn := _filter_buttons.get(fid) as Button
		if fbtn != null:
			fbtn.text = str(fm["en" if en else "ua"])

	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var btn := _category_buttons.get(cid) as Button
		if btn != null:
			btn.text = str(cat["en" if en else "ua"])
			ThemeTokens.set_button_icon(btn, str(cat["icon_id"]), 20, false)

	for mode_id in EnvScript.MODE_ORDER:
		var lbtn := _lighting_buttons.get(mode_id) as Button
		if lbtn != null:
			lbtn.text = EnvScript.get_mode_label(mode_id, en)

	for vid in CamScript.VIEW_ORDER:
		var vbtn := _view_buttons.get(vid) as Button
		if vbtn != null:
			vbtn.text = CamScript.get_view_label(vid, en)

	_refresh_compact_labels()
	_update_header_state()
	_update_category_button_styles()
	_update_lighting_button_styles()
	_update_quick_view_styles()
	_refresh_studio_action_buttons()
	_update_focus_pill()


func _update_header_state() -> void:
	if _drone_header_lbl != null:
		var bname := _working_config.build_name.strip_edges() if _working_config != null else ""
		if not _active_preset_id.is_empty() and _active_build_id.is_empty() and bname != "Factory":
			var preset := PresetDefScript.get_preset(_active_preset_id) as PresetDefScript
			if preset != null and bname == preset.name_en:
				bname = preset.get_label(ThemeTokens.is_en())
		var build_sfx := ("  ·  " + bname) if (not bname.is_empty() and bname != "Factory") else ""
		_drone_header_lbl.text = "%s  ·  %s%s" % [
			DroneCatalog.get_drone_name(_preview_preset),
			DroneCatalog.get_drone_tag(_preview_preset),
			build_sfx
		]
	var dirty := _is_dirty()
	if _dirty_badge != null:
		_dirty_badge.text = ThemeTokens.tx("• НЕЗБЕРЕЖЕНО", "• UNSAVED") if dirty else ""
		if dirty:
			if (_dirty_pulse_tween == null or not _dirty_pulse_tween.is_valid()) \
					and is_inside_tree() and DisplayServer.get_name() != "headless":
				_dirty_pulse_tween = create_tween().set_loops()
				_dirty_pulse_tween.tween_property(_dirty_badge, "modulate:a", 0.45, 0.72)
				_dirty_pulse_tween.tween_property(_dirty_badge, "modulate:a", 1.0, 0.72)
		else:
			if _dirty_pulse_tween != null and _dirty_pulse_tween.is_valid():
				_dirty_pulse_tween.kill()
			_dirty_pulse_tween = null
			_dirty_badge.modulate.a = 1.0
	if _reset_design_btn != null:
		_reset_design_btn.disabled = (_working_config == null or _working_config.is_factory())
	_update_before_after_button_style()


func _pulse_control(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl) or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate", Color(1.22, 1.22, 1.22, 1.0), 0.065)
	tw.tween_property(ctrl, "modulate", Color.WHITE, 0.10)


func _update_category_badges(classification: Dictionary) -> void:
	var counts: Dictionary = classification.get("category_counts", {})
	var parts := _working_config.get_parts() if _working_config != null else {}
	var led := _working_config.get_lighting() if _working_config != null else {}
	for cat in CATEGORIES:
		var cid: String = str(cat["id"])
		var lbl := _category_badges.get(cid) as Label
		if lbl == null:
			continue
		if cid == "drones":
			lbl.text = "%d" % DroneCatalog.count()
		elif cid == "quick":
			var has_w := (_working_config != null and _working_config.has_wear())
			lbl.text = ThemeTokens.tx("ЗНОС", "WEAR") if has_w else "6"
		elif cid == "presets":
			var bcnt := BuildManagerScript.get_build_count(_preview_preset)
			var total := PresetDefScript.PRESET_ORDER.size()
			lbl.text = "%d+%d" % [total,bcnt] if bcnt > 0 else str(total)
		elif cid == "paint":
			lbl.text = "%d" % PaletteScript.get_all_swatches().size()
		elif cid == "materials":
			lbl.text = "%d" % MaterialDefScript.MATERIAL_ORDER.size()
		elif cid == "liveries":
			lbl.text = "%d" % LiveryManager.STYLE_ORDER.size()
		elif cid == "stickers":
			lbl.text = "%d" % (_working_config.stickers.size() if _working_config != null else 0)
		elif cid == "accessories":
			var acnt := (parts.get("accessories", []) as Array).size()
			lbl.text = "+%d" % acnt if acnt > 0 else "%d" % PartDefScript.get_parts_for_category("accessories").size()
		elif cid == "lighting":
			var led_on := bool(led.get("customized", false)) and bool(led.get("enabled", false))
			lbl.text = "ON" if led_on else "6"
		elif cid in MODULAR_PART_CATEGORIES:
			var eq := str(parts.get(cid, PartDefScript.get_default_part_id(cid)))
			var is_mod := (not eq.is_empty() and eq != PartDefScript.get_default_part_id(cid))
			if is_mod:
				lbl.text = "MOD"
			else:
				var c := int(counts.get(cid, 0))
				lbl.text = str(c) if c > 0 else "—"
		else:
			var c := int(counts.get(cid, 0))
			lbl.text = str(c) if c > 0 else "—"


func _update_category_button_styles() -> void:
	var pad_h := ThemeTokens.gap(10)
	var pad_v := ThemeTokens.gap(6)
	var right_reserve := ThemeTokens.sz(54, 44)
	for cid in _category_buttons.keys():
		var btn := _category_buttons[cid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(cid) == _active_category else "ghost", 9, pad_h, pad_v)
			for sb_key in ["normal", "hover", "pressed", "focus", "disabled"]:
				var sb := btn.get_theme_stylebox(sb_key) as StyleBoxFlat
				if sb != null:
					sb.content_margin_right = right_reserve


func _update_lighting_button_styles() -> void:
	var active_mode := "STUDIO"
	if _preview != null and _preview.get_studio_environment() != null:
		active_mode = _preview.get_studio_environment().get_lighting_mode()
	for mode_id in _lighting_buttons.keys():
		var btn := _lighting_buttons[mode_id] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(mode_id) == active_mode else "ghost", 999, ThemeTokens.gap(11), ThemeTokens.gap(4))
	_refresh_lighting_cycle_button()


func _update_quick_view_styles() -> void:
	var active_view := "ISOMETRIC"
	if _preview != null and _preview.get_workshop_camera() != null:
		active_view = _preview.get_workshop_camera().get_active_view()
	var ph := ThemeTokens.gap(9 if _compact_mode else 11)
	var pv := ThemeTokens.gap(4)
	for vid in _view_buttons.keys():
		var btn := _view_buttons[vid] as Button
		if btn != null:
			ThemeTokens.apply_button(btn, "selected" if str(vid) == active_view else "ghost", 8, ph, pv)


func _refresh_studio_action_buttons() -> void:
	var en := ThemeTokens.is_en()
	var ph := ThemeTokens.gap(10 if _compact_mode else 12)
	var pv := ThemeTokens.gap(4)
	if _auto_rotate_btn != null and _preview != null and _preview.get_workshop_camera() != null:
		var auto_on := _preview.get_workshop_camera().is_auto_rotate()
		if _compact_mode:
			_auto_rotate_btn.text = "Auto" if en else "Авто"
		else:
			_auto_rotate_btn.text = ("Auto: ON" if auto_on else "Auto: OFF") if en \
					else ("Авто: УВІМК" if auto_on else "Авто: ВИМК")
		ThemeTokens.apply_button(_auto_rotate_btn, "selected" if auto_on else "ghost", 8, ph, pv)
		ThemeTokens.set_button_icon(_auto_rotate_btn, "rotate" if auto_on else "pause", 18, false)

	if _spin_btn != null and _preview != null:
		var sm := _preview.get_spin_mode()
		var sm_lbl := PreviewScript.get_spin_mode_label(sm, en)
		_spin_btn.text = sm_lbl if _compact_mode else (("Props: %s" if en else "Гвинти: %s") % sm_lbl)
		ThemeTokens.apply_button(_spin_btn, "selected" if sm != PreviewScript.SpinMode.STOPPED else "ghost", 8, ph, pv)
		ThemeTokens.set_button_icon(_spin_btn, "propeller", 18, false)

	if _assembly_btn != null and _preview != null:
		var exp_on := _preview.is_exploded_view()
		if _compact_mode:
			_assembly_btn.text = "Explode" if en else "Розб."
		else:
			_assembly_btn.text = ("Assembly: ON" if exp_on else "Assembly") if en \
					else ("Розбирання: УВІМК" if exp_on else "Розбирання")
		ThemeTokens.apply_button(_assembly_btn, "selected" if exp_on else "ghost", 8, ph, pv)
		ThemeTokens.set_button_icon(_assembly_btn, "explode", 18, false)

	if _highlight_toggle_btn != null and _preview != null:
		var hl_on := _preview.is_highlight_enabled()
		if _compact_mode:
			_highlight_toggle_btn.text = ("Glow" if en else "Підсв.") if hl_on else ("OFF" if en else "ВИМК")
		else:
			_highlight_toggle_btn.text = ("Glow: ON" if hl_on else "Glow: OFF") if en \
					else ("Підсвітка: УВІМК" if hl_on else "Підсвітка: ВИМК")
		ThemeTokens.apply_button(_highlight_toggle_btn, "selected" if hl_on else "ghost", 8, ph, pv)
		ThemeTokens.set_button_icon(_highlight_toggle_btn, "sparkle", 18, false)

	if _reset_cam_btn != null:
		_reset_cam_btn.text = "" if _compact_mode else ("Reset" if en else "Скинути")
		ThemeTokens.apply_button(_reset_cam_btn, "ghost", 8, ph if not _compact_mode else 6, pv)
		ThemeTokens.set_button_icon(_reset_cam_btn, "crosshair", 19, _compact_mode)


func _update_focus_pill() -> void:
	if _focus_pill_lbl == null:
		return
	var en := ThemeTokens.is_en()
	if _before_after_active:
		var has_unsaved := (_working_config != null and _saved_config != null and not _working_config.equals_config(_saved_config))
		_focus_pill_lbl.text = ("BEFORE (%s)" % ("SAVED" if has_unsaved else "FACTORY")) if en \
				else ("ДО ЗМІН (%s)" % ("ЗБЕРЕЖЕНО" if has_unsaved else "ЗАВОД"))
		return
	if _active_category == "tuning" and not _tuning_readout.is_empty():
		_focus_pill_lbl.text = _tuning_readout
		return
	var view_id := "ISOMETRIC"
	var light_id := "STUDIO"
	var env_id := "studio"
	var exp_sfx := ""
	if _preview != null:
		if _preview.get_workshop_camera() != null:
			view_id = _preview.get_workshop_camera().get_active_view()
		if _preview.get_studio_environment() != null:
			light_id = _preview.get_studio_environment().get_lighting_mode()
			env_id = _preview.get_studio_environment().get_environment_style()
		if _preview.is_exploded_view():
			exp_sfx = "  ·  " + ("ASSEMBLY" if en else "РОЗБИРАННЯ")
	var light_lbl := EnvScript.get_mode_label(light_id, en)
	var env_sfx := (" · " + EnvScript.get_style_label(env_id, en)) if env_id != "studio" else ""
	if not _selected_zone.is_empty():
		var z_lbl := PartClassifier.get_zone_label(_selected_zone, en)
		_focus_pill_lbl.text = "%s%s  ·  %s%s" % [light_lbl.to_upper(), env_sfx, z_lbl, exp_sfx]
	else:
		var v_lbl := CamScript.get_view_label(view_id, en)
		_focus_pill_lbl.text = "%s%s  ·  %s%s" % [light_lbl.to_upper(), env_sfx, v_lbl, exp_sfx]


func _show_toast(message: String, color: Color = Color(-1, -1, -1, -1)) -> void:
	if _status_toast_lbl == null:
		return
	var use_col := ThemeTokens.success() if color.r < 0.0 else color
	_status_toast_lbl.text = message
	_status_toast_lbl.add_theme_color_override("font_color", use_col)
	var target_node: Control = _toast_panel if _toast_panel != null else _status_toast_lbl
	if _toast_panel != null:
		_toast_panel.add_theme_stylebox_override("panel", ThemeTokens.style_pill(
				ThemeTokens.panel_dark(), use_col.darkened(0.15), 14, 5))
		_toast_panel.visible = true
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	if DisplayServer.get_name() == "headless":
		target_node.modulate.a = 1.0
		return
	target_node.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(target_node, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(target_node, "modulate:a", 0.0, 0.26)
	_toast_tween.tween_callback(func():
		if _toast_panel != null and is_instance_valid(_toast_panel):
			_toast_panel.visible = false
	)


# ==============================================================================
# KEYBOARD SHORTCUTS (PC)
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		if event.is_action_pressed("ui_cancel"):
			focus_owner.release_focus()
			accept_event()
		return

	if event.is_action_pressed("ui_cancel"):
		accept_event()
		_handle_back_action()
		return

	if event is InputEventKey:
		var kev_all := event as InputEventKey
		if kev_all.keycode == KEY_B and not kev_all.echo:
			if kev_all.pressed and not is_photo_mode_active():
				set_before_after_active(true)
				accept_event()
				return
			elif not kev_all.pressed and _before_after_active:
				set_before_after_active(false)
				accept_event()
				return

	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		var key := kev.keycode
		if kev.ctrl_pressed or kev.meta_pressed:
			if key == KEY_Z and not kev.shift_pressed:
				_on_undo_pressed()
				accept_event()
				return
			if key == KEY_Y or (key == KEY_Z and kev.shift_pressed):
				_on_redo_pressed()
				accept_event()
				return
			if key == KEY_S:
				_on_apply_pressed()
				accept_event()
				return
		match key:
			KEY_P:
				set_photo_mode_active(not is_photo_mode_active())
				accept_event()
			KEY_E:
				_on_toggle_exploded_view()
				accept_event()
			KEY_H:
				if is_photo_mode_active():
					_photo_mode.set_controls_hidden(not _photo_mode._controls_hidden)
				else:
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
