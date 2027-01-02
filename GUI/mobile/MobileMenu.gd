## Mobile tactical menu — a phone-first shell with 3D rotating drone hero and tactical FPV controls.
##
## Features:
##   - Interactive 3D drone turntable with slow continuous rotation and finger swipe
##   - Next / Previous drone selector buttons with live name, class and TWR specs
##   - Tactical radio controller screen: 2D live stick monitor, AETR/TAER mapping,
##     per-axis inversion, level-switched ARM, AUX switches, and quick auto-detect
##   - Safe area handling for iPhone 14 (Notch / Dynamic Island & Home indicator)
##   - Self-contained navigation (pause menu and flight returns cleanly to this menu)
extends Control

const SafeMargins = preload("res://GUI/mobile/SafeMargins.gd")
const ROUNDED_SHADER: Shader = preload("res://GUI/mobile/rounded_rect.gdshader")
const DronePropellerSystem = preload("res://scripts/util/DronePropellerSystem.gd")
const GlbMaterialUtilsScript = preload("res://scripts/util/glb_material_utils.gd")
const MenuDioramaStageScript = preload("res://scripts/util/MenuDioramaStage.gd")
const MenuIcons = preload("res://GUI/ui/MenuIcons.gd")
const CinematicOverlay = preload("res://scripts/util/cinematic_overlay.gd")
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const DroneWeaponsScript = preload("res://combat/drone_weapons.gd")
const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")
## OptionButton id for the disabled action row.  Godot's -1 means "auto id",
## so a dedicated sentinel is required to represent "no channel".
const ACTION_DISABLED_ID := 99

static func _safe_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	var global_p: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path) or FileAccess.file_exists(global_p):
		var img: Image = Image.load_from_file(global_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

var _bg_tex: Texture2D
var _bg_blur_tex: Texture2D
var _knob_tex: Texture2D
const MAP_META := [
	{"id": "oilrig", "name": "НАФТОВА ПЛАТФОРМА", "name_en": "OIL RIG", "tag": "ФРІСТАЙЛ", "tag_en": "FREESTYLE", "diff": "ЛЕГКА", "diff_en": "EASY", "col": "79a58a"},
	{"id": "lis_forest_freestyle", "name": "ЛІС", "name_en": "FOREST", "tag": "ВСІ МІСІЇ", "tag_en": "ALL MISSIONS", "diff": "СЕРЕДНЯ", "diff_en": "MEDIUM", "col": "79a58a"},
	{"id": "airport", "name": "АЕРОПОРТ", "name_en": "AIRPORT", "tag": "ВСІ МІСІЇ", "tag_en": "ALL MISSIONS", "diff": "СЕРЕДНЯ", "diff_en": "MEDIUM", "col": "e2c276"},
	{"id": "ruins", "name": "РУЇНИ", "name_en": "RUINS", "tag": "ФРІСТАЙЛ + БОЙОВІ", "tag_en": "FREESTYLE + COMBAT", "diff": "СКЛАДНА", "diff_en": "HARD", "col": "e29a52"},
]
const FREESTYLE_ONLY_MAPS := ["oilrig"]

static func _is_freestyle_map(id: String) -> bool:
	return FREESTYLE_ONLY_MAPS.has(id)

const MODE_META := [
	{"id": 3, "name": "ТУТОРІАЛ", "name_en": "TUTORIAL"},
	{"id": 0, "name": "ФРІСТАЙЛ", "name_en": "FREESTYLE"},
	{"id": 1, "name": "БОЙОВИЙ", "name_en": "COMBAT"},
]
const RATE_AXES := [
	{"key": "roll", "name": "ROLL", "col": VoltThemeScript.YELLOW},
	{"key": "pitch", "name": "PITCH", "col": VoltThemeScript.STONE},
	{"key": "yaw", "name": "YAW", "col": VoltThemeScript.DANGER},
]
const COLOR_SWATCHES := [
	{"name": "ХАКІ", "col": Color("59604a")},
	{"name": "ЧОРНИЙ", "col": Color("202622")},
	{"name": "ПІСОК", "col": Color("b09a72")},
	{"name": "СІРИЙ", "col": Color("5e6b66")},
]

signal closed

var is_pause_mode := false
var _bg_blur: TextureRect
var _screen_scrim: ColorRect
var _hud_frame_overlay: Control = null
var _root: VBoxContainer
var _body_hbox: HBoxContainer = null
var _nav_capsule: PanelContainer = null
var _nav_buttons: Dictionary = {}
var _content: Control
var _masthead: HBoxContainer = null
var _chips: HBoxContainer = null
var _gc_top_btn: Button = null
var _lang_top_btn: Button = null
var _main_logo: Label = null
var _main_hero: Control = null
var _hero_watermark: Label = null
var _hangar_watermark: Label = null
var _screens: Dictionary = {}
var _current := "main"
var _back_btn: Button
var _top_brand: HBoxContainer = null
var _bottom_bar: HBoxContainer
var _elrs_chip: PanelContainer
var _elrs_label: Label
var _elrs_dot: ColorRect = null
var _input_chip: PanelContainer
var _input_label: Label
var _coin_chip: PanelContainer = null
var _coin_label: Label = null
var _pending_unlock_id: String = ""

# --- 3D Drone Hero Turntable ---
var _hero_container: SubViewportContainer
var _hero_viewport: SubViewport
var _hero_holder: Node3D
var _hero_camera: Camera3D
var _hero_diorama: Node3D = null
var _hero_pad_rotator: Node3D = null
var _hero_drone_name: Label
var _hero_drone_tag: Label
var _hero_drone_specs: Label
var _hero_index_lbl: Label = null
var _hero_loaded_preset: int = -1
var _hero_loaded_rev: int = -1
var _hero_loading_preset: int = -1
var _hero_loading_badge: PanelContainer = null
var _hero_loading_lbl: Label = null
var _hero_perf_bars: Dictionary = {}
var _hero_tut_btn: Button = null
const StartHint := preload("res://GUI/mobile/StartHint.gd")
var _start_hint: StartHint
var _hero_play_btn: Button = null
var _ctrl_dead_lbl: Label = null
var _ctrl_smooth_lbl: Label = null
var _hangar_filter_btns: Dictionary = {}
var _hangar_shell_btn: Button = null
const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const Paint := preload("res://scripts/util/FreestylePaint.gd")
const DroneCustomizationScript := preload("res://workshop/scripts/drone_customization.gd")
var _hero_workshop_btn: Button = null
var _hangar_workshop_btn: Button = null
var _hero_multiplayer_btn: Button = null
var _paint_btn: Button
var _paint_panel: Control
var _paint_specs: Control
var _paint_part := "body"
var _paint_tabs := {}
var _paint_swatches := {}
var _placement_row: HBoxContainer
var _placement_sliders := {}
var _placement_labels := {}
var _placement_reset: Button
var _style_page: VBoxContainer
var _hangar_page: VBoxContainer
var _showroom: HBoxContainer
var _style_save: Button
var _style_reset: Button
var _style_status: Label
var _style_title: Label
var _trial := {}
var _style_drafts := {}
var _is_dragging_hero := false

# --- Sortie Setup (Play) ---
var _selected_map := "oilrig"
var _selected_mode := Global.PlayMode.TUTORIAL
var _selected_mission := 1
var _selected_special := 0
var _map_cards: Dictionary = {}
var _maps_row: HBoxContainer = null
var _play_modes_row: HBoxContainer = null
var _mission_row: HBoxContainer = null
var _mission_bar: ScrollContainer = null
var _mission_buttons: Dictionary = {}
var _diff_bar: HBoxContainer = null
var _diff_buttons: Dictionary = {}
var _briefing_btn: Button = null
var _briefing_modal: Control = null
var _briefing_title: Label = null
var _briefing_body: Label = null
var _kropyva_panel: Control = null
var _kropyva_canvas: Control = null
var _briefing_fiber_btn: Button = null
var _briefing_flank_btn: Button = null
const FlightCaption := preload("res://GUI/mobile/FlightCaption.gd")
var _play_caption: FlightCaption
var _mission_intel_panel: PanelContainer = null
var _mission_intel_title: Label = null
var _mission_intel_stages: Label = null
var _mission_intel_rules: Label = null
var _mission_intel_reward: Label = null
var _play_daily_lbl: Label = null
var _loading_layer: CanvasLayer = null
var _prefetch_timer: Timer = null
var _prefetch_stage := 0

# --- Tactical Controller Setup & RadioMaster TX12 ---
var _radio: Node = null
var _radio_skeleton: Skeleton3D = null
var _radio_viewport: SubViewport = null
var _radio_camera: Camera3D = null
var _radio_3d_loaded: bool = false
var _stick_readout: Label = null
var _source_status: Label
var _source_status_pill: PanelContainer = null
var _ctrl_mode_sw: ToggleSwitch = null
var _controls_scan_accum: float = 0.0
var _channel_options: Dictionary = {}
var _invert_buttons: Dictionary = {}
var _channel_bars: Dictionary = {}
var _action_options: Dictionary = {}
var _switch_status_labels: Dictionary = {}
var _arm_status_label: Label
var _arm_status_panel: PanelContainer
var _auto_target := ""
var _auto_detect_buttons: Dictionary = {}
var _calib_btn: Button
var _calib_hint: Label
var _calib_step := 0
var _calib_mins: Dictionary = {}
var _calib_maxs: Dictionary = {}
var _bt_info_panel: PanelContainer = null
var _bt_info_label: Label = null
var _bt_diag_label: Label = null
var _bt_throttle_mode_btn: Button = null
var _bt_connected_row: HBoxContainer = null
var _bt_scan_btn: Button = null
var _bt_status_pill: PanelContainer = null
var _bt_status_label: Label = null
var _bt_status_dot: ColorRect = null
var _bt_panel_style_state := ""
var _controls_ui_mode := ""
const BT_BIND_CURRENT_ID := 1000
const BT_BIND_BTN_BASE_ID := 2000

# --- Rates ---
var _rate_tab := "radio"
var _rate_profiles: Dictionary = {}
var _rate_curve: RateCurve
var _rate_status: Label

# --- Drone Hangar & 3D Showroom ---
var _hangar_container: SubViewportContainer = null
var _hangar_viewport: SubViewport = null
var _hangar_holder: Node3D = null
var _weapon_buttons: Array[Dictionary] = []
var _hangar_camera: Camera3D = null
var _hangar_diorama: Node3D = null
var _hangar_pad_rotator: Node3D = null
var _hangar_3d_built: bool = false
var _hangar_drone_name: Label = null
var _hangar_drone_tag: Label = null
var _hangar_specs_lbl: Label = null
var _hangar_perf_bars: Dictionary = {}
var _hangar_select_btn: Button = null
var _hangar_preview_idx: int = 0
var _hangar_loaded_rev: int = -1
var _hangar_list_container: VBoxContainer = null
var _hangar_scroll: ScrollContainer = null
var _hangar_scroll_dragging := false
var _hangar_scroll_drag_dist := 0.0
var _is_dragging_hangar: bool = false
# Guards the deferred one/two-frame fit.  The imported GLB prop nodes settle
# their transforms after being added; fitting the same frame can read an
# origin-space AABB and shrink the whole drone to a speck.
var _hero_load_token := 0
var _hangar_load_token := 0
## target ("hero"/"hangar") -> {"slider": HSlider, "lbl": Label, "eye": Button}
var _tilt_rows: Dictionary = {}
var _rebuilding_screens := false
var _rebuild_generation := 0
var _lang_toggle_busy := false
var _gfx_refresh_pending := false
var _last_lang_toggle_msec := 0
var _handing_off_loading := false
var _async_load_active := false
var _async_load_path := ""
var _async_loading_bar: ProgressBar = null

# --- Settings Tabs & PC Parity ---
var _settings_panels: Dictionary = {}
var _settings_tab: String = "sim"
var _settings_body_container: Control = null
var _settings_tab_buttons: Dictionary = {}
var _sim_toggles: Dictionary = {}
var _sim_arcade_btn: Button = null
var _sim_combat_btn: Button = null
var _hud_toggles: Dictionary = {}
var _quality_buttons: Dictionary = {}
var _fps_slider_hud: HSlider = null
var _fps_label_hud: Label = null
var _hud_global_scale_slider: HSlider = null
var _hud_global_scale_lbl: Label = null
var _hud_global_opacity_slider: HSlider = null
var _hud_global_opacity_lbl: Label = null
var _settings_tilt_slider: HSlider = null
var _settings_tilt_lbl: Label = null
var _stick_readout_accum: float = 0.0
var _last_stick_readout_text: String = ""
var _status_accum: float = 0.0
var _save_settings_timer: Timer = null
var _save_settings_pending: bool = false


# ---------------------------------------------------------------- UI Controls
class ToggleSwitch extends Button:
	func _init(value: bool = false) -> void:
		toggle_mode = true
		button_pressed = value
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(92, 46)
		add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	func _draw() -> void:
		var on := button_pressed
		var h := size.y
		var r := h * 0.5
		var track := StyleBoxFlat.new()
		track.bg_color = VoltThemeScript.YELLOW if on else Color(0.13, 0.13, 0.15, 0.95)
		track.border_color = VoltThemeScript.YELLOW if on else VoltThemeScript.BORDER_STRONG
		track.set_border_width_all(1)
		track.set_corner_radius_all(int(r))
		draw_style_box(track, Rect2(Vector2.ZERO, size))
		var knob_x := size.x - r if on else r
		var knob_col := VoltThemeScript.TEXT_DARK if on else VoltThemeScript.STONE
		draw_circle(Vector2(knob_x, r), r * 0.72, knob_col)


## 2D Stick Monitor (Tactical FPV HUD: twin circles with crosshairs and live stick positions)
class StickPreview extends Control:
	var left := Vector2.ZERO   # Mode 2 Left: X = Yaw (-1..1), Y = Throttle (0..1)
	var right := Vector2.ZERO  # Mode 2 Right: X = Roll (-1..1), Y = Pitch (-1..1)

	func _init() -> void:
		custom_minimum_size = Vector2(0, 250)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(l: Vector2, r: Vector2) -> void:
		left = l
		right = r
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 20 or h < 30:
			return
		var radius := minf(w * 0.2, h * 0.30)
		var cy := h * 0.40
		var lc := Vector2(w * 0.28, cy)
		var rc := Vector2(w * 0.72, cy)
		_draw_stick(lc, radius, left, "ГАЗ / РИСКАННЯ", true)
		# (підписи тепер мають широку область і не обрізаються)
		_draw_stick(rc, radius, right, "ТАНГАЖ / КРЕН", false)

	func _draw_stick(c: Vector2, r: float, value: Vector2, title: String, is_left: bool) -> void:
		var fill := Color(0.02, 0.05, 0.04, 0.85)
		var rim := Color(0.40, 0.65, 0.50, 0.8)
		var cross := Color(0.40, 0.65, 0.50, 0.3)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 48, rim, 1.8, true)
		draw_line(c - Vector2(r * 0.85, 0), c + Vector2(r * 0.85, 0), cross, 1.0)
		draw_line(c - Vector2(0, r * 0.85), c + Vector2(0, r * 0.85), cross, 1.0)

		var norm_pos: Vector2
		if is_left:
			var thr_norm := clampf(value.y, 0.0, 1.0) * 2.0 - 1.0
			norm_pos = Vector2(clampf(value.x, -1.0, 1.0), -thr_norm)
		else:
			# value.y is pitch: -1.0 forward, +1.0 backward.
			# In 2D, -Y is UP (forward), +Y is DOWN (backward).
			norm_pos = Vector2(clampf(value.x, -1.0, 1.0), clampf(value.y, -1.0, 1.0))

		var kp := c + norm_pos * (r * 0.76)
		draw_circle(kp, r * 0.20, Color(0.35, 0.90, 0.55, 0.95))
		draw_circle(kp, r * 0.12, Color(0.95, 1.0, 0.95, 1.0))
		draw_arc(kp, r * 0.20, 0.0, TAU, 24, Color(0.8, 1.0, 0.8, 0.9), 1.5, true)

		var font := ThemeDB.fallback_font
		var tw := maxf(r * 3.4, 200.0)
		var fs_title := int(clampf(r * 0.2, 12.0, 18.0))
		var fs_sub := int(clampf(r * 0.17, 11.0, 15.0))
		draw_string(font, c + Vector2(-tw * 0.5, -r - 10), title,
				HORIZONTAL_ALIGNMENT_CENTER, tw, fs_title,
				Color(0.85, 0.92, 0.85, 0.95))

		var line1 := ""
		var line2 := ""
		if is_left:
			var thr_pct := int(round(clampf(value.y, 0.0, 1.0) * 100.0))
			line1 = "ГАЗ: %d%%" % thr_pct
			line2 = "РИСКАННЯ: %+d%%" % int(round(value.x * 100.0))
		else:
			# Forward stick (-value.y) displays positive % forward pitch
			line1 = "ТАНГАЖ: %+d%%" % int(round(-value.y * 100.0))
			line2 = "КРЕН: %+d%%" % int(round(value.x * 100.0))
		var sub_col := Color(0.70, 0.85, 0.72, 0.95)
		draw_string(font, c + Vector2(-tw * 0.5, r + 8 + fs_sub), line1,
				HORIZONTAL_ALIGNMENT_CENTER, tw, fs_sub, sub_col)
		draw_string(font, c + Vector2(-tw * 0.5, r + 10 + fs_sub * 2), line2,
				HORIZONTAL_ALIGNMENT_CENTER, tw, fs_sub, sub_col)


## Visual Rate Curve representation
class RateCurve extends Control:
	var profile: Dictionary = {}
	# >= 0 means a touch curve: TouchControls applies this expo to the stick
	# first and the flight profile then runs without expo (no double expo).
	var touch_expo: float = -1.0
	var _cp: ControlProfile = ControlProfile.new()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 150)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _cp != null and is_instance_valid(_cp) and _cp.get_parent() == null:
			add_child(_cp)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _cp != null and is_instance_valid(_cp) and _cp.get_parent() == null:
			_cp.free()

	func set_profile(value: Dictionary, p_touch_expo: float = -1.0) -> void:
		profile = value
		touch_expo = p_touch_expo
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 10 or h < 10:
			return
		var left := 42.0
		var right := w - 16.0
		var top := 14.0
		var bottom := h - 24.0
		var plot_rect := Rect2(Vector2(left, top), Vector2(right - left, bottom - top))
		draw_rect(plot_rect, Color(0.031, 0.031, 0.036, 0.96), true)
		draw_rect(plot_rect, VoltThemeScript.BORDER_STRONG, false, 1.2)
		draw_line(Vector2(left, bottom), Vector2(right, top), Color(0.918, 0.906, 0.875, 0.08), 1.0)
		var grid := Color(0.918, 0.906, 0.875, 0.08)
		for i in range(5):
			var x := left + (right - left) * i / 4.0
			draw_line(Vector2(x, top), Vector2(x, bottom), grid, 1.0)
			var y := top + (bottom - top) * i / 4.0
			draw_line(Vector2(left, y), Vector2(right, y), grid, 1.0)
		var font := VoltThemeScript.font_mono()
		draw_string(font, Vector2(8, bottom + 12), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, VoltThemeScript.STONE_DIM)
		var stick_axis_lbl := "STICK" if MenuUI.is_english() else "СТІК"
		draw_string(font, Vector2(right - 40, bottom + 12), stick_axis_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, VoltThemeScript.STONE_DIM)
		var legend := [
			{"key": "roll", "name": "ROLL", "col": VoltThemeScript.YELLOW},
			{"key": "pitch", "name": "PITCH", "col": VoltThemeScript.STONE},
			{"key": "yaw", "name": "YAW", "col": VoltThemeScript.DANGER},
		]
		for n in range(legend.size()):
			var item: Dictionary = legend[n]
			var lx := left + 10.0 + n * 74.0
			draw_rect(Rect2(lx, top + 5.0, 8.0, 8.0), item["col"] as Color, true)
			draw_string(font, Vector2(lx + 12.0, top + 12.0), str(item["name"]),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, VoltThemeScript.TEXT)
		# Evaluate the real flight curve (ControlProfile) for each axis.
		_cp.apply_rate_profile(profile, touch_expo >= 0.0)
		var curves: Array = []
		var peak := 200.0
		for n in range(legend.size()):
			var rates := PackedFloat32Array()
			for i in range(33):
				var x := i / 32.0
				var stick := x
				if touch_expo >= 0.0:
					stick = x * (1.0 - touch_expo) + touch_expo * x * x * x
				var deg := absf(_cp.get_axis_rate(n, stick))
				rates.append(deg)
				peak = maxf(peak, deg)
			curves.append(rates)
		draw_string(font, Vector2(2, top + 7), "%d" % int(peak),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, VoltThemeScript.STONE_DIM)
		for n in range(legend.size()):
			var axis: Dictionary = legend[n]
			var rates: PackedFloat32Array = curves[n]
			var shift := (float(n) - 1.0) * 2.2
			var points := PackedVector2Array()
			for i in range(33):
				var x := i / 32.0
				var norm := clampf(rates[i] / peak, 0.0, 1.0)
				points.append(Vector2(left + (right - left) * x,
						bottom - (bottom - top) * norm + shift))
			draw_polyline(points, axis["col"] as Color, 2.5 - n * 0.25, true)


# ---------------------------------------------------------------- Lifecycle
var _version_button: Button


func _refresh_version_button() -> void:
	if not is_instance_valid(_version_button):
		return
	_version_button.text = "FULL VERSION" if MenuUI.is_english() else "ПОВНА ВЕРСІЯ"
	_version_button.icon = MenuIcons.icon_check(VoltThemeScript.GOOD, 22) if FullVersion.owned else MenuIcons.icon_star(VoltThemeScript.YELLOW, 22)


func _on_access_changed() -> void:
	_refresh_version_button()
	if not has_meta("embedded_pause") and not FullVersion.allows(Progress.drone_unlock_id(Global.drone_preset)):
		DroneCatalog.apply(DroneCatalog.DEFAULT_STOCK_PRESET, false)
	if not FullVersion.allows(Progress.map_unlock_id(_selected_map)):
		_selected_map = "ruins"
	if not FullVersion.mission_allowed(_selected_mission, _selected_special):
		_selected_mission = FullVersion.FREE_MISSIONS[0]
		_selected_special = 0
	_hero_loaded_rev = -1
	_hangar_loaded_rev = -1
	_update_hero_drone_info(Global.drone_preset)
	if is_instance_valid(_maps_row):
		_update_map_cards(_maps_row)
		_update_play_modes(_play_modes_row)
		_refresh_mobile_mission_strip()
	if is_instance_valid(_hangar_list_container):
		_update_hangar_list_styles()
		_update_hangar_info(_hangar_preview_idx)
		_refresh_paint()
	if _current in ["drone", "styles"]:
		_load_hangar_model(_hangar_preview_idx)
	elif _current == "main":
		_load_hero_model(Global.drone_preset)


func _ready() -> void:
	FullVersion.access_changed.connect(_on_access_changed)
	if not Graphics.eco_mode_changed.is_connected(_on_eco_mode_changed):
		Graphics.eco_mode_changed.connect(_on_eco_mode_changed)
	_bg_tex = _safe_texture("res://Assets/Branding/mobile_menu_bg.png")
	_bg_blur_tex = _safe_texture("res://Assets/Branding/mobile_menu_bg_blur.png")
	_knob_tex = VoltThemeScript.make_volt_knob_texture(24)
	if OS.has_feature("mobile") or OS.get_name() == "iOS":
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	if Global.startup:
		Global.initialize()
	# Safety net for direct MobileMenu launches: load the persisted HUD/ELRS/
	# calibration file before any row is built.  On a normal iOS boot
	# GameSettings._ready() has already done this, but the menu must not depend
	# on the autoload order.
	GameSettings.load_hud_config()
	Graphics.load_graphics_settings()
	Audio.load_audio_settings()
	Controls.load_input_map(true)
	Controls.ensure_active_joypad()
	KeyboardControls.ensure_bindings()
	var embedded := has_meta("embedded_pause")
	if not embedded:
		Global.load_menu_settings()
		if not FullVersion.allows(Progress.drone_unlock_id(Global.drone_preset)):
			DroneCatalog.apply(DroneCatalog.DEFAULT_STOCK_PRESET, false)
	if Global.menu_settings.has("selected_map"):
		var sm := str(Global.menu_settings["selected_map"])
		if not sm.is_empty():
			_selected_map = sm
	if Global.menu_settings.has("selected_mode"):
		_selected_mode = Global.sanitize_play_mode(int(Global.menu_settings["selected_mode"]))
	else:
		_selected_mode = Global.sanitize_play_mode(Global.play_mode)
	# Видалені карти (steppe/village) не можуть лишатися в старих конфігах.
	var map_valid := false
	for mp in MAP_META:
		if str(mp["id"]) == _selected_map:
			map_valid = true
			break
	if _is_freestyle_map(_selected_map):
		_selected_map = "oilrig"  # legacy збереження
		map_valid = true
	if not map_valid:
		_selected_map = "oilrig"
	if not Progress.is_unlocked(Progress.map_unlock_id(_selected_map)):
		_selected_map = "ruins" if FullVersion.enabled else "oilrig"
		Global.menu_settings["selected_map"] = _selected_map
	# Нафтова платформа — тільки фрістайл (без бою й туторіалу).
	if not embedded and _is_freestyle_map(_selected_map):
		_selected_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		Global.menu_settings["selected_special"] = 0
	elif not embedded and _selected_mode == Global.PlayMode.COMBAT and not DroneCatalog.is_combat(Global.drone_preset):
		_selected_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		Global.menu_settings["selected_special"] = 0
	if Global.menu_settings.has("selected_mission"):
		_selected_mission = clampi(int(Global.menu_settings["selected_mission"]), 1, 20)
	if Global.menu_settings.has("selected_special"):
		_selected_special = clampi(int(Global.menu_settings["selected_special"]), 0, 13)
	if _selected_special > 0 and not Progress.is_unlocked("mode_special_%d" % _selected_special):
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_special"] = 0
	if not embedded and _is_freestyle_map(_selected_map):
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_special"] = 0
	if not embedded:
		Graphics.set_power_state(Graphics.PowerState.MENU)
	if not Progress.coins_changed.is_connected(_on_mobile_coins_changed):
		Progress.coins_changed.connect(_on_mobile_coins_changed)
	if not FullVersion.mission_allowed(_selected_mission):
		_selected_mission = FullVersion.FREE_MISSIONS[0]
	elif not Global.is_mission_unlocked(_selected_mission):
		_selected_mission = 1 if Global.campaign_is_complete() else Global.campaign_unlocked_mission()
	if not embedded:
		Global.play_mode = _selected_mode
		if DisplayServer.get_name() != "headless":
			Audio.play_menu_music()
	else:
		is_pause_mode = true
	theme = MenuUI.theme()
	_load_profiles()
	_build_background()
	_build_root()
	if not embedded:
		_build_main()
		_show("main")
	if not visibility_changed.is_connected(_sync_3d_viewports):
		visibility_changed.connect(_sync_3d_viewports)
	_sync_3d_viewports()
	if not get_viewport().size_changed.is_connected(_on_mobile_viewport_resized):
		get_viewport().size_changed.connect(_on_mobile_viewport_resized)
	_apply_masthead_layout()
	_update_status()
	if BluetoothControllerInput != null:
		if not BluetoothControllerInput.connection_changed.is_connected(_on_bt_controller_changed):
			BluetoothControllerInput.connection_changed.connect(_on_bt_controller_changed)
		if not BluetoothControllerInput.status_changed.is_connected(_on_bt_status_changed):
			BluetoothControllerInput.status_changed.connect(_on_bt_status_changed)
	MenuUI.localize_tree(self)
	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and not Global.is_connected("hud_layout_changed", Callable(self, "_sync_hud_sliders")):
		Global.connect("hud_layout_changed", Callable(self, "_sync_hud_sliders"))
	set_process(true)
	if not embedded:
		call_deferred("_prefetch_roster")


func _is_mobile_prefetch_disabled() -> bool:
	return (OS.get_name() in ["iOS", "Android"]) or OS.has_feature("mobile") \
			or OS.has_environment("QA_SIMULATE_IOS")


func _prefetch_roster() -> void:
	if _is_mobile_prefetch_disabled():
		return
	if not is_inside_tree() or _prefetch_timer != null:
		return
	_prefetch_stage = 0
	_prefetch_timer = Timer.new()
	_prefetch_timer.one_shot = true
	_prefetch_timer.wait_time = 0.25
	_prefetch_timer.timeout.connect(_on_prefetch_timer_timeout)
	add_child(_prefetch_timer)
	_prefetch_timer.start()


func _on_prefetch_timer_timeout() -> void:
	if not is_inside_tree() or _is_mobile_prefetch_disabled():
		return
	if _prefetch_stage == 0:
		_prefetch_stage = 1
		var n := DroneCatalog.count()
		if n > 0:
			var cur := posmod(Global.drone_preset, n)
			DroneCatalog.prefetch_model(posmod(cur + 1, n))
			DroneCatalog.prefetch_model(posmod(cur - 1, n))
		if _prefetch_timer != null and is_instance_valid(_prefetch_timer):
			_prefetch_timer.wait_time = 1.75
			_prefetch_timer.start()
	else:
		DroneCatalog.prefetch_all_models()
		if _prefetch_timer != null and is_instance_valid(_prefetch_timer):
			_prefetch_timer.queue_free()
			_prefetch_timer = null


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_status_accum += delta
	if _status_accum >= 0.15:
		_status_accum = 0.0
		_update_status()
	if not _is_mobile_prefetch_disabled():
		# One background model load per frame on desktop only.
		DroneCatalog.poll_model_prefetch()

	# 3D Drone Hero Turntable: continuous idle rotation and propeller animation.
	# Skip it while another screen is open; the hero viewport is hidden then.
	if _hero_holder != null and is_instance_valid(_hero_holder) and _current == "main":
		if not _is_dragging_hero:
			var hero_idle := delta * 0.45
			_hero_holder.rotation.y += hero_idle
			if _hero_pad_rotator != null and is_instance_valid(_hero_pad_rotator):
				_hero_pad_rotator.rotation.y += hero_idle
			if _hero_diorama != null and is_instance_valid(_hero_diorama):
				_hero_diorama.sync_idle_spin(hero_idle)
		if _hero_watermark != null and is_instance_valid(_hero_watermark):
			_hero_watermark.position.x = sin(_hero_holder.rotation.y) * 18.0
		if _hero_diorama != null and is_instance_valid(_hero_diorama):
			_hero_diorama.step(delta)
		for child in _hero_holder.get_children():
			if is_instance_valid(child):
				DroneCatalog.animate_propellers(child, delta * 1.15)

	# 3D Drone Hangar Turntable: rotation and propeller animation when viewing Hangar
	if _hangar_holder != null and is_instance_valid(_hangar_holder) and _current in ["drone", "styles"]:
		if not _is_dragging_hangar:
			var hangar_idle := delta * 0.45
			_hangar_holder.rotation.y += hangar_idle
			if _hangar_pad_rotator != null and is_instance_valid(_hangar_pad_rotator):
				_hangar_pad_rotator.rotation.y += hangar_idle
			if _hangar_diorama != null and is_instance_valid(_hangar_diorama):
				_hangar_diorama.sync_idle_spin(hangar_idle)
		if _hangar_watermark != null and is_instance_valid(_hangar_watermark):
			_hangar_watermark.position.x = sin(_hangar_holder.rotation.y) * 18.0
		if _hangar_diorama != null and is_instance_valid(_hangar_diorama):
			_hangar_diorama.step(delta)
		for child in _hangar_holder.get_children():
			if is_instance_valid(child):
				DroneCatalog.animate_propellers(child, delta * 1.15)

	# 2D Live Stick Monitor & 3D RadioMaster TX12 Sticks Animation
	if _current == "controls":
		var elrs := get_node_or_null("/root/ElrsWifiInput")
		if elrs != null and elrs.has_method("poll_now"):
			elrs.call("poll_now")
		var touch := get_node_or_null("/root/TouchControls")
		var thr := 0.0
		var yaw := 0.0
		var pit := 0.0
		var rol := 0.0
		var is_elrs: bool = elrs != null and (
				bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active")
				else (elrs.get("valid") == true))
		if not is_elrs and elrs != null:
			_controls_scan_accum += delta
			if _controls_scan_accum >= 4.0:
				_controls_scan_accum = 0.0
				if elrs.has_method("scan_now"):
					elrs.call("scan_now")
		else:
			_controls_scan_accum = 0.0
		if is_elrs:
			thr = float(elrs.throttle())
			yaw = float(elrs.yaw())
			pit = float(elrs.pitch())
			rol = float(elrs.roll())
		elif BluetoothControllerInput != null and BluetoothControllerInput.is_active():
			thr = clampf((float(BluetoothControllerInput.throttle_signed(false)) + 1.0) * 0.5, 0.0, 1.0)
			yaw = float(BluetoothControllerInput.yaw())
			pit = float(BluetoothControllerInput.pitch())
			rol = float(BluetoothControllerInput.roll())
		elif Controls.active_device >= 0 or Input.get_connected_joypads().size() > 0:
			var c_thr := Controls.physical_channel_value("throttle")
			var c_yaw := Controls.physical_channel_value("yaw")
			var c_pit := Controls.physical_channel_value("pitch")
			var c_rol := Controls.physical_channel_value("roll")
			thr = 0.0 if is_nan(c_thr) else c_thr
			yaw = 0.0 if is_nan(c_yaw) else c_yaw
			pit = 0.0 if is_nan(c_pit) else c_pit
			rol = 0.0 if is_nan(c_rol) else c_rol
		elif touch != null and (touch.get("touch_mode") == true):
			thr = (float(touch.get("throttle")) if touch.get("throttle") != null else 0.0)
			yaw = (float(touch.get("yaw")) if touch.get("yaw") != null else 0.0)
			pit = (float(touch.get("pitch")) if touch.get("pitch") != null else 0.0)
			rol = (float(touch.get("roll")) if touch.get("roll") != null else 0.0)

		var thr_disp: float = clampf(thr, 0.0, 1.0)
		_stick_readout_accum += delta
		if _stick_readout_accum >= 0.066:
			_stick_readout_accum = 0.0
			if _stick_readout != null and is_instance_valid(_stick_readout):
				var thr_pct := int(round(thr_disp * 100.0))
				var yaw_pct := int(round(yaw * 100.0))
				var pit_pct := int(round(-pit * 100.0))
				var rol_pct := int(round(rol * 100.0))
				var next_stick_txt := ("THROTTLE: %d%%  •  YAW: %+d%%  •  PITCH: %+d%%  •  ROLL: %+d%%" \
					if MenuUI.is_english() else "ГАЗ: %d%%  •  РИСКАННЯ: %+d%%  •  ТАНГАЖ: %+d%%  •  КРЕН: %+d%%") \
					% [thr_pct, yaw_pct, pit_pct, rol_pct]
				if _stick_readout.text != next_stick_txt:
					_stick_readout.text = next_stick_txt

		# RadioMaster TX12 3D stick deflections:
		# In Mode 2, Throttle ranges 0.0 (idle/bottom) to 1.0 (full/top).
		# In 3D bone space, +1.0 tilts DOWN and -1.0 tilts UP.
		var thr_3d: float = 1.0 - (thr_disp * 2.0)

		if _radio != null and is_instance_valid(_radio):
			if _radio.has_method("set_throttle_stick"):
				_radio.call("set_throttle_stick", thr_3d)
			if _radio.has_method("set_yaw_stick"):
				_radio.call("set_yaw_stick", yaw)
			if _radio.has_method("set_pitch_stick"):
				_radio.call("set_pitch_stick", pit)
			if _radio.has_method("set_roll_stick"):
				_radio.call("set_roll_stick", rol)

		_process_controls_screen()


func _set_radio_stick_bone(bone_name: String, axis: Vector3, angle: float) -> void:
	if _radio_skeleton == null:
		return
	var b: int = _radio_skeleton.find_bone(bone_name)
	if b < 0:
		return
	var pose: Transform3D = _radio_skeleton.get_bone_rest(b)
	pose.basis = pose.basis.rotated(axis, angle)
	_radio_skeleton.set_bone_pose(b, pose)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _load_radio_model() -> Node3D:
	for glb_path in [
		"res://Assets/Drones/ua_norm/rc_transmitter_rig.glb",
		"res://Assets/Drones/ua_norm/rc_transmitter.glb"
	]:
		if ResourceLoader.exists(glb_path):
			var packed = load(glb_path)
			if packed is PackedScene:
				var inst := (packed as PackedScene).instantiate() as Node3D
				if inst != null:
					return inst
		var real_p := ProjectSettings.globalize_path(glb_path)
		var check_path: String = ""
		if FileAccess.file_exists(glb_path):
			check_path = glb_path
		elif FileAccess.file_exists(real_p):
			check_path = real_p
		if not check_path.is_empty():
			var bytes := FileAccess.get_file_as_bytes(check_path)
			if bytes.size() > 0:
				var doc := GLTFDocument.new()
				var state := GLTFState.new()
				var err := doc.append_from_buffer(bytes, "", state)
				if err == OK:
					var inst := doc.generate_scene(state) as Node3D
					if inst != null:
						return inst
	return null


# ---------------------------------------------------------------- Shell & Layout
func _vsize() -> Vector2:
	return get_viewport_rect().size


func _fs(px: float) -> int:
	var scale := clampf(_vsize().y / 760.0, 1.15, 1.55)
	return maxi(16, int(round(px * scale)))


func _fs_small(px: float) -> int:
	var scale := clampf(_vsize().y / 760.0, 1.10, 1.45)
	return maxi(12, int(round(px * scale)))


func _gap(px: float) -> int:
	var scale := clampf(_vsize().y / 850.0, 0.85, 1.35)
	return maxi(3, int(round(px * scale)))


func _ui_sz(px: float) -> int:
	var scale := clampf(_vsize().y / 680.0, 1.18, 1.65)
	return maxi(46, int(round(px * scale)))


func _label(text: String, size: float, color: Color = VoltThemeScript.TEXT,
		font_override: Font = null) -> Label:
	var l := Label.new()
	l.text = MenuUI.translate_text(text)
	if font_override != null:
		l.add_theme_font_override("font", font_override)
	else:
		l.add_theme_font_override("font", VoltThemeScript.font_ui())
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", 2)
	return l


func _panel_style(bg: Color = VoltThemeScript.SURFACE,
		border: Color = VoltThemeScript.BORDER,
		border_width: int = 1, radius: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	if border_width > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.52)
		sb.shadow_size = 12
		sb.shadow_offset = Vector2(0, 4)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = _gap(14)
	sb.content_margin_right = _gap(14)
	sb.content_margin_top = _gap(10)
	sb.content_margin_bottom = _gap(10)
	return sb


func _panel(bg: Color = VoltThemeScript.SURFACE,
		border: Color = VoltThemeScript.BORDER,
		border_width: int = 1, radius: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panel_style(bg, border, border_width, radius))
	return p


func _chip_panel(border: Color = VoltThemeScript.BORDER,
		bg: Color = VoltThemeScript.SURFACE) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(999)
	sb.content_margin_left = _gap(12)
	sb.content_margin_right = _gap(12)
	sb.content_margin_top = _gap(6)
	sb.content_margin_bottom = _gap(6)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _button_style(bg: Color, border: Color, border_width: int = 1, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	if border_width > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.40)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = _gap(14)
	sb.content_margin_right = _gap(14)
	sb.content_margin_top = _gap(4)
	sb.content_margin_bottom = _gap(4)
	return sb


func _button(text: String, height: float = 44.0, primary: bool = false, variant: String = "") -> Button:
	var b := Button.new()
	var leading_spaces := ""
	for character in text:
		if character != " ":
			break
		leading_spaces += " "
	b.text = leading_spaces + MenuUI.translate_text(text.strip_edges())
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	var min_h: int = maxi(_ui_sz(height), _fs(40.0))
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", _fs(17 if not primary else 19))
	var v_name := variant if not variant.is_empty() else ("primary" if primary else "secondary")
	VoltThemeScript.apply_button_variant(b, v_name, 10, _gap(14), _gap(4))
	return b


func _nav_button(icon_tex: Texture2D, text: String, primary: bool, callback: Callable,
		height_override: float = 0.0, font_override: float = 0.0) -> Button:
	var height: float = height_override if height_override > 0.0 else (50.0 if not primary else 56.0)
	var b := _button("  " + text, height, primary)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if icon_tex != null:
		b.icon = icon_tex
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.expand_icon = true
	var fpx: float = font_override if font_override > 0.0 else (17.0 if not primary else 19.0)
	b.add_theme_font_size_override("font_size", _fs(fpx))
	b.add_theme_constant_override("h_separation", _gap(10))
	b.pressed.connect(callback)
	return b


func _slider(value: float, minv: float, maxv: float, step: float, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = minv
	s.max_value = maxv
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, _fs(28))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _knob_tex != null:
		s.add_theme_icon_override("grabber", _knob_tex)
		s.add_theme_icon_override("grabber_highlight", _knob_tex)
	s.add_theme_stylebox_override("slider", VoltThemeScript.slider_track())
	s.add_theme_stylebox_override("grabber_area", VoltThemeScript.slider_fill(false))
	s.add_theme_stylebox_override("grabber_area_highlight", VoltThemeScript.slider_fill(true))
	s.value_changed.connect(on_change)
	return s


func _style_option_button(opt: OptionButton) -> void:
	opt.focus_mode = Control.FOCUS_NONE
	opt.add_theme_font_override("font", VoltThemeScript.font_ui())
	opt.add_theme_font_size_override("font_size", _fs(15))
	opt.add_theme_stylebox_override("normal", VoltThemeScript.button_box(VoltThemeScript.SURFACE_SOLID, VoltThemeScript.BORDER, 1, 10, _gap(10), _gap(4)))
	opt.add_theme_stylebox_override("hover", VoltThemeScript.button_box(VoltThemeScript.SURFACE_HOVER, VoltThemeScript.YELLOW_BORDER, 1, 10, _gap(10), _gap(4)))
	opt.add_theme_stylebox_override("pressed", VoltThemeScript.button_box(VoltThemeScript.YELLOW_SOFT, VoltThemeScript.YELLOW, 1, 10, _gap(10), _gap(4)))
	opt.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	opt.add_theme_color_override("font_hover_color", VoltThemeScript.YELLOW)
	opt.add_theme_color_override("font_pressed_color", VoltThemeScript.YELLOW)


func _style_progress_bar(bar: ProgressBar) -> void:
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.08)
	bg_sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	bg_sb.set_border_width_all(1)
	bg_sb.set_corner_radius_all(99)
	bar.add_theme_stylebox_override("background", bg_sb)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = VoltThemeScript.YELLOW
	fill_sb.set_corner_radius_all(99)
	bar.add_theme_stylebox_override("fill", fill_sb)


func _build_background() -> void:
	var obsidian_base := ColorRect.new()
	obsidian_base.color = VoltThemeScript.BG
	obsidian_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	obsidian_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(obsidian_base)

	var bg := TextureRect.new()
	if _bg_tex != null:
		bg.texture = _bg_tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(1.0, 1.0, 1.0, 0.16)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_bg_blur = TextureRect.new()
	if _bg_blur_tex != null:
		_bg_blur.texture = _bg_blur_tex
	_bg_blur.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_blur.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_blur.modulate = Color(1.0, 1.0, 1.0, 0.10)
	_bg_blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_blur.visible = false
	add_child(_bg_blur)

	_screen_scrim = ColorRect.new()
	_screen_scrim.color = Color(0.031, 0.031, 0.034, 0.72)
	_screen_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen_scrim)

	_hud_frame_overlay = Control.new()
	_hud_frame_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_frame_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_frame_overlay.draw.connect(_on_draw_hud_frame)
	add_child(_hud_frame_overlay)


func _on_draw_hud_frame() -> void:
	if _hud_frame_overlay == null:
		return
	var sz := _hud_frame_overlay.size
	if sz.x <= 40.0 or sz.y <= 40.0:
		return
	# Subtle Volt Monolith micro-dot architectural matrix across the obsidian canvas
	var dot_col := Color(0.918, 0.906, 0.875, 0.065)
	var spacing := 28.0
	var x := spacing
	while x < sz.x:
		var y := spacing
		while y < sz.y:
			_hud_frame_overlay.draw_rect(Rect2(x, y, 1.5, 1.5), dot_col, true)
			y += spacing
		x += spacing

	var safe_m: Dictionary = MenuUI.get_safe_margins(sz)
	var lp := maxf(10.0, float(safe_m.get("left", 0)) * 0.5 + 8.0)
	var rp := maxf(10.0, float(safe_m.get("right", 0)) * 0.5 + 8.0)
	var tp := maxf(8.0, float(safe_m.get("top", 0)) * 0.5 + 6.0)
	var bp := maxf(8.0, float(safe_m.get("bottom", 0)) * 0.5 + 6.0)
	var tl := Vector2(lp, tp)
	var tr := Vector2(sz.x - rp, tp)
	var bl := Vector2(lp, sz.y - bp)
	var br := Vector2(sz.x - rp, sz.y - bp)
	var br_len := 20.0
	var line_col := Color(0.918, 0.906, 0.875, 0.22)
	var pip_col := VoltThemeScript.YELLOW
	_hud_frame_overlay.draw_rect(Rect2(tl, br - tl), Color(0.918, 0.906, 0.875, 0.07), false, 1.0)
	_hud_frame_overlay.draw_line(tl, tl + Vector2(br_len, 0), line_col, 1.5)
	_hud_frame_overlay.draw_line(tl, tl + Vector2(0, br_len), line_col, 1.5)
	_hud_frame_overlay.draw_rect(Rect2(tl - Vector2(1.5, 1.5), Vector2(4.0, 4.0)), pip_col, true)
	_hud_frame_overlay.draw_line(tr, tr + Vector2(-br_len, 0), line_col, 1.5)
	_hud_frame_overlay.draw_line(tr, tr + Vector2(0, br_len), line_col, 1.5)
	_hud_frame_overlay.draw_rect(Rect2(tr - Vector2(2.5, 1.5), Vector2(4.0, 4.0)), pip_col, true)
	_hud_frame_overlay.draw_line(bl, bl + Vector2(br_len, 0), line_col, 1.5)
	_hud_frame_overlay.draw_line(bl, bl + Vector2(0, -br_len), line_col, 1.5)
	_hud_frame_overlay.draw_rect(Rect2(bl - Vector2(1.5, 2.5), Vector2(4.0, 4.0)), pip_col, true)
	_hud_frame_overlay.draw_line(br, br + Vector2(-br_len, 0), line_col, 1.5)
	_hud_frame_overlay.draw_line(br, br + Vector2(0, -br_len), line_col, 1.5)
	_hud_frame_overlay.draw_rect(Rect2(br - Vector2(2.5, 2.5), Vector2(4.0, 4.0)), pip_col, true)


func _build_perf_bars_row(store: Dictionary) -> HBoxContainer:
	store.clear()
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", _gap(10))
	var defs := [
		{"key": "speed", "ua": "ШВИДКІСТЬ", "en": "SPEED", "col": VoltThemeScript.STONE},
		{"key": "thrust", "ua": "ТЯГА", "en": "THRUST", "col": VoltThemeScript.YELLOW},
		{"key": "agility", "ua": "МАНЕВР", "en": "AGILITY", "col": VoltThemeScript.STONE},
		{"key": "payload", "ua": "БЧ", "en": "PAYLOAD", "col": VoltThemeScript.YELLOW},
	]
	for d in defs:
		var col_box := VBoxContainer.new()
		col_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", _gap(3))
		var lbl := _label(str(d["en" if MenuUI.is_english() else "ua"]), 10, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_box.add_child(lbl)
		var bar := ProgressBar.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 70.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(_ui_sz(68), _gap(5))
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.11)
		bg_sb.set_corner_radius_all(99)
		bar.add_theme_stylebox_override("background", bg_sb)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = d["col"] as Color
		fill_sb.set_corner_radius_all(99)
		bar.add_theme_stylebox_override("fill", fill_sb)
		col_box.add_child(bar)
		row.add_child(col_box)
		store[str(d["key"])] = {"label": lbl, "bar": bar, "ua": str(d["ua"]), "en": str(d["en"])}
	return row


func _build_perf_bars_grid(store: Dictionary) -> GridContainer:
	store.clear()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", _gap(14))
	grid.add_theme_constant_override("v_separation", _gap(5))
	var defs := [
		{"key": "speed", "ua": "ШВИДКІСТЬ", "en": "SPEED", "col": VoltThemeScript.STONE},
		{"key": "thrust", "ua": "ТЯГА", "en": "THRUST", "col": VoltThemeScript.YELLOW},
		{"key": "agility", "ua": "МАНЕВР", "en": "AGILITY", "col": VoltThemeScript.STONE},
		{"key": "payload", "ua": "ВАНТАЖ", "en": "PAYLOAD", "col": VoltThemeScript.YELLOW},
	]
	for d in defs:
		var col_box := VBoxContainer.new()
		col_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", _gap(3))
		var lbl := _label(str(d["en" if MenuUI.is_english() else "ua"]), 10, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col_box.add_child(lbl)
		var bar := ProgressBar.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 70.0
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(_ui_sz(116), _gap(4))
		var bg_sb := StyleBoxFlat.new()
		bg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.11)
		bg_sb.set_corner_radius_all(99)
		bar.add_theme_stylebox_override("background", bg_sb)
		var fill_sb := StyleBoxFlat.new()
		fill_sb.bg_color = d["col"] as Color
		fill_sb.set_corner_radius_all(99)
		bar.add_theme_stylebox_override("fill", fill_sb)
		col_box.add_child(bar)
		grid.add_child(col_box)
		store[str(d["key"])] = {"label": lbl, "bar": bar, "ua": str(d["ua"]), "en": str(d["en"])}
	return grid


func _update_perf_bars(store: Dictionary, p: Dictionary) -> void:
	if store.is_empty():
		return
	var is_en := MenuUI.is_english()
	var kv := float(p.get("kv", 1800.0))
	var twr := float(p.get("twr", 4.5))
	var dry := float(p.get("dry", 0.45))
	var batt := float(p.get("batt", 0.25))
	var vals := {
		"speed": clampf((kv / 2600.0) * 52.0 + (twr / 9.0) * 48.0, 32.0, 98.0),
		"thrust": clampf((twr / 9.2) * 100.0, 34.0, 99.0),
		"agility": clampf((1.85 - clampf(dry, 0.15, 1.65)) / 1.70 * 100.0, 28.0, 98.0),
		"payload": clampf(((dry + batt) / 2.1) * 100.0, 26.0, 98.0),
	}
	for k in vals.keys():
		if not store.has(k):
			continue
		var item: Dictionary = store[k]
		var v_pct := int(round(float(vals[k])))
		var bar: ProgressBar = item.get("bar") as ProgressBar
		if bar != null and is_instance_valid(bar):
			bar.value = float(v_pct)
		var lbl: Label = item.get("label") as Label
		if lbl != null and is_instance_valid(lbl):
			var t_str := str(item.get("en" if is_en else "ua", ""))
			lbl.text = "%s %d%%" % [t_str, v_pct]


func _read_mobile_safe_area() -> Dictionary:
	return MenuUI.get_safe_margins(_vsize())


func _build_root() -> void:
	var margin := SafeMargins.new(_read_mobile_safe_area, Vector4i(22, 10, 22, 12))
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(margin)

	_root = VBoxContainer.new()
	_root.add_theme_constant_override("separation", _gap(6))
	margin.add_child(_root)

	# Top Masthead (03 · VOLT MONOLITH)
	_masthead = HBoxContainer.new()
	var top := _masthead
	top.custom_minimum_size.y = _fs(48)
	top.add_theme_constant_override("separation", _gap(10))
	_root.add_child(top)

	_back_btn = _button(" НАЗАД", 44, false, "ghost")
	_back_btn.icon = MenuIcons.icon_back(VoltThemeScript.STONE, 22)
	_back_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_back_btn.add_theme_constant_override("h_separation", _gap(6))
	_back_btn.add_theme_font_size_override("font_size", _fs(16))
	_back_btn.custom_minimum_size = Vector2(_ui_sz(138), _ui_sz(44))
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.pressed.connect(_on_back)
	_back_btn.visible = false
	top.add_child(_back_btn)

	_top_brand = HBoxContainer.new()
	_top_brand.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_top_brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_brand.add_theme_constant_override("separation", _gap(8))
	_top_brand.visible = true
	top.add_child(_top_brand)

	var brand_bar := ColorRect.new()
	brand_bar.color = VoltThemeScript.YELLOW
	brand_bar.custom_minimum_size = Vector2(3, _fs(24))
	brand_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top_brand.add_child(brand_bar)

	var brand_txt := VBoxContainer.new()
	brand_txt.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_txt.add_theme_constant_override("separation", 0)
	_top_brand.add_child(brand_txt)

	var logo := _label("SKY HORIZON", 17, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	logo.name = "TopBrandLogo"
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_main_logo = logo
	brand_txt.add_child(logo)

	var brand_sub := _label("ТАКТИЧНИЙ FPV-СИМУЛЯТОР", 10, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	brand_sub.name = "TopBrandSub"
	brand_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	brand_txt.add_child(brand_sub)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(top_spacer)

	_chips = HBoxContainer.new()
	var chips := _chips
	chips.alignment = BoxContainer.ALIGNMENT_END
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.add_theme_constant_override("separation", _gap(6))
	top.add_child(chips)

	# Inverted Warm Stone Coins Chip (#EAE7DF)
	_coin_chip = _chip_panel(VoltThemeScript.STONE, VoltThemeScript.STONE)
	_coin_chip.name = "CoinsChip"
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", _gap(5))
	coin_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var coin_ico := TextureRect.new()
	coin_ico.texture = MenuIcons.icon_coin(VoltThemeScript.TEXT_DARK, 18)
	coin_ico.custom_minimum_size = Vector2(_fs(14), _fs(14))
	coin_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_row.add_child(coin_ico)
	_coin_label = _label(str(maxi(0, Progress.coins)), 12, VoltThemeScript.TEXT_DARK, VoltThemeScript.font_mono())
	coin_row.add_child(_coin_label)
	_coin_chip.add_child(coin_row)
	chips.add_child(_coin_chip)

	var gc_top_label := ("GC" if Global.is_game_center_available() else "RECORDS") \
			if MenuUI.is_english() else "РЕКОРДИ"
	_gc_top_btn = _button(gc_top_label, 42, false, "ghost")
	var gc_top_btn := _gc_top_btn
	gc_top_btn.name = "GcTopButton"
	gc_top_btn.icon = MenuIcons.icon_trophy(VoltThemeScript.YELLOW, 20)
	gc_top_btn.expand_icon = false
	gc_top_btn.add_theme_constant_override("h_separation", _gap(6))
	gc_top_btn.add_theme_font_override("font", VoltThemeScript.font_mono())
	gc_top_btn.add_theme_font_size_override("font_size", _fs_small(13))
	gc_top_btn.custom_minimum_size = Vector2(_ui_sz(126 if MenuUI.is_english() else 138), _ui_sz(42))
	VoltThemeScript.apply_button_variant(gc_top_btn, "ghost", 999, _gap(12), _gap(4))
	gc_top_btn.tooltip_text = Global.get_leaderboard_summary(MenuUI.is_english())
	gc_top_btn.pressed.connect(_open_mobile_records)
	chips.add_child(gc_top_btn)

	_lang_top_btn = _button("EN" if MenuUI.is_english() else "UA", 42, false, "ghost")
	var lang_top_btn := _lang_top_btn
	lang_top_btn.add_theme_font_override("font", VoltThemeScript.font_mono())
	lang_top_btn.add_theme_font_size_override("font_size", _fs_small(13))
	lang_top_btn.custom_minimum_size = Vector2(_ui_sz(58), _ui_sz(42))
	VoltThemeScript.apply_button_variant(lang_top_btn, "ghost", 999, _gap(10), _gap(4))
	lang_top_btn.pressed.connect(_on_toggle_language)
	chips.add_child(lang_top_btn)

	_elrs_chip = _chip_panel(VoltThemeScript.BORDER, VoltThemeScript.SURFACE)
	_elrs_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	_elrs_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var elrs_row := HBoxContainer.new()
	elrs_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elrs_row.add_theme_constant_override("separation", _gap(6))
	elrs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_elrs_dot = ColorRect.new()
	_elrs_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elrs_dot.custom_minimum_size = Vector2(7, 7)
	_elrs_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_elrs_dot.color = VoltThemeScript.STONE_DIM
	elrs_row.add_child(_elrs_dot)
	_elrs_label = _label("ELRS: ПОШУК", 12, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_elrs_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_elrs_label.add_theme_font_size_override("font_size", _fs_small(12))
	elrs_row.add_child(_elrs_label)
	_elrs_chip.add_child(elrs_row)
	_elrs_chip.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
				or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			if _current == "controls":
				var elrs_n := get_node_or_null("/root/ElrsWifiInput")
				if elrs_n != null and elrs_n.has_method("reconnect_now"):
					elrs_n.call("reconnect_now")
					_last_elrs_status_key = ""
					_update_status()
			else:
				_show("controls")
	)
	chips.add_child(_elrs_chip)

	_input_chip = _chip_panel(VoltThemeScript.BORDER, VoltThemeScript.SURFACE)
	_input_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	_input_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_input_label = _label("ВХІД: СЕНСОР", 12, VoltThemeScript.STONE, VoltThemeScript.font_mono())
	_input_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_input_label.add_theme_font_size_override("font_size", _fs_small(12))
	_input_chip.add_child(_input_label)
	_input_chip.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
				or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			_on_input_chip_pressed()
	)
	chips.add_child(_input_chip)

	_body_hbox = HBoxContainer.new()
	_body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_hbox.add_theme_constant_override("separation", _gap(10))
	_root.add_child(_body_hbox)

	_build_nav_capsule(_body_hbox)

	_content = Control.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_hbox.add_child(_content)


func _build_nav_capsule(parent: HBoxContainer) -> void:
	_nav_buttons.clear()
	_nav_capsule = PanelContainer.new()
	_nav_capsule.name = "VoltNavCapsule"
	_nav_capsule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_nav_capsule.add_theme_stylebox_override("panel", VoltThemeScript.capsule_box())
	parent.add_child(_nav_capsule)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", _gap(6))
	_nav_capsule.add_child(vb)

	var items := [
		{"id": "main", "ico": "home", "ua": "Головна", "en": "Home"},
		{"id": "play", "ico": "sortie", "ua": "Виліт", "en": "Sortie"},
		{"id": "drone", "ico": "hangar", "ua": "Ангар", "en": "Hangar"},
		{"id": "controls", "ico": "radio", "ua": "Пульт 3D", "en": "Radio 3D"},
		{"id": "rates", "ico": "rates", "ua": "Рейти", "en": "Rates"},
		{"id": "settings", "ico": "settings", "ua": "Налаштування", "en": "Settings"},
	]
	for it in items:
		var sid := str(it["id"])
		var ico_kind := str(it["ico"])
		var btn := Button.new()
		btn.name = "CapsuleNav_" + sid
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(_ui_sz(56), _ui_sz(56))
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		btn.expand_icon = false
		btn.tooltip_text = str(it["en" if MenuUI.is_english() else "ua"])
		btn.set_meta("nav_id", sid)
		btn.set_meta("ico_kind", ico_kind)
		btn.set_meta("ua", str(it["ua"]))
		btn.set_meta("en", str(it["en"]))
		btn.pressed.connect(func(): _show(sid))
		vb.add_child(btn)
		_nav_buttons[sid] = btn
	_update_nav_capsule()


func _capsule_icon(kind: String, col: Color, icon_px: int = 30) -> Texture2D:
	match kind:
		"home":
			return MenuIcons.icon_home(col, icon_px)
		"sortie":
			return MenuIcons.icon_sortie(col, icon_px)
		"radio":
			return MenuIcons.icon_radio(col, icon_px)
		"rates":
			return MenuIcons.icon_rates(col, icon_px)
		"hangar":
			return MenuIcons.icon_hangar(col, icon_px)
		_:
			return MenuIcons.icon_settings(col, icon_px)


func _update_nav_capsule() -> void:
	if _nav_capsule == null or not is_instance_valid(_nav_capsule):
		return
	var compact := _vsize().x < 700.0
	_nav_capsule.visible = not is_pause_mode
	var cap_px := 46 if compact else 80
	var ico_px := 24 if compact else 48
	var cap_sz := Vector2(_ui_sz(cap_px), _ui_sz(cap_px))
	for sid in _nav_buttons.keys():
		var btn: Button = _nav_buttons[sid] as Button
		if btn == null or not is_instance_valid(btn):
			continue
		btn.custom_minimum_size = cap_sz
		var active := (str(sid) == _current)
		var kind := str(btn.get_meta("ico_kind", "home"))
		if active:
			btn.add_theme_stylebox_override("normal", VoltThemeScript.button_box(VoltThemeScript.YELLOW, VoltThemeScript.YELLOW, 1, 999, 6, 6, Color(1.0, 0.882, 0.0, 0.25), 8))
			btn.add_theme_stylebox_override("hover", VoltThemeScript.button_box(VoltThemeScript.YELLOW_HOVER, VoltThemeScript.YELLOW, 1, 999, 6, 6))
			btn.add_theme_stylebox_override("pressed", VoltThemeScript.button_box(VoltThemeScript.YELLOW_PRESSED, VoltThemeScript.YELLOW, 1, 999, 6, 6))
			btn.icon = _capsule_icon(kind, VoltThemeScript.TEXT_DARK, ico_px)
		else:
			btn.add_theme_stylebox_override("normal", VoltThemeScript.button_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 999, 6, 6, Color(0, 0, 0, 0), 0))
			btn.add_theme_stylebox_override("hover", VoltThemeScript.button_box(Color(1.0, 1.0, 1.0, 0.08), VoltThemeScript.BORDER, 1, 999, 6, 6, Color(0, 0, 0, 0), 0))
			btn.add_theme_stylebox_override("pressed", VoltThemeScript.button_box(VoltThemeScript.YELLOW_SOFT, VoltThemeScript.YELLOW_BORDER, 1, 999, 6, 6, Color(0, 0, 0, 0), 0))
			btn.icon = _capsule_icon(kind, VoltThemeScript.STONE_DIM, ico_px)


func _make_screen(name: String) -> Control:
	var s := Control.new()
	s.name = "Screen_" + name
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.visible = false
	_content.add_child(s)
	_screens[name] = s
	return s


func _is_real_mobile_hw() -> bool:
	return OS.get_name() in ["iOS", "Android"] \
			or OS.has_feature("ios") or OS.has_feature("mobile")


func _set_viewport_3d_active(vp: SubViewport, active: bool) -> void:
	if vp == null or not is_instance_valid(vp):
		return
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	if active:
		var eco := Graphics.is_eco_mode() or _is_real_mobile_hw()
		var adapter := RenderingServer.get_video_adapter_name().to_lower()
		var is_igpu := (not _is_real_mobile_hw()) and (adapter.contains("intel") or adapter.contains("uhd") \
				or adapter.contains("iris") or adapter.contains("vega") \
				or (adapter.contains("radeon") and not adapter.contains("rx")))
		var base_scale := 0.75 if eco else 1.0
		var tree := get_tree()
		if tree != null and tree.root != null:
			var win_sz := Vector2(tree.root.size)
			var vp_sz := Vector2(vp.size)
			if win_sz.x >= 100.0 and vp_sz.x >= 100.0:
				base_scale *= clampf(minf(win_sz.x / vp_sz.x, win_sz.y / vp_sz.y), 0.50, 1.0)
		vp.scaling_3d_scale = clampf(base_scale, 0.50, 1.0)
		vp.msaa_3d = Viewport.MSAA_DISABLED if (eco or is_igpu) else Viewport.MSAA_2X
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if eco else Viewport.SCREEN_SPACE_AA_FXAA
		vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if (eco or is_igpu) else Viewport.ANISOTROPY_8X
	for child in vp.get_children():
		if child is Node3D:
			(child as Node3D).visible = active


func _on_eco_mode_changed(_enabled: bool) -> void:
	_sync_3d_viewports()


func _sync_3d_viewports() -> void:
	var vis := is_visible_in_tree()
	var hero_on := vis and _current == "main"
	var hangar_on := vis and _current in ["drone", "styles"]
	var radio_on := vis and _current == "controls"
	if hangar_on:
		_ensure_hangar_3d_world()
	if radio_on:
		_ensure_radio_3d_loaded()
	_set_viewport_3d_active(_hero_viewport, hero_on)
	_set_viewport_3d_active(_hangar_viewport, hangar_on)
	_set_viewport_3d_active(_radio_viewport, radio_on)
	var cur_rev := DroneCustomizationScript.get_config_revision()
	if hero_on and ((_hero_loaded_preset != Global.drone_preset or _hero_loaded_rev != cur_rev) and _hero_loading_preset != Global.drone_preset):
		_load_hero_model(Global.drone_preset)
	if hangar_on and ((_current == "drone" and (_hangar_preview_idx != Global.drone_preset or _hangar_loaded_rev != cur_rev)) \
			or (_hangar_holder != null and is_instance_valid(_hangar_holder) \
			and _hangar_holder.get_child_count() == 0)):
		if _current == "drone":
			_hangar_preview_idx = Global.drone_preset
		_load_hangar_model(_hangar_preview_idx)


func _ensure_screen(name: String) -> void:
	if _screens.has(name) or _content == null or not is_instance_valid(_content):
		return
	var embedded := has_meta("embedded_pause")
	match name:
		"main":
			if not embedded:
				_build_main()
		"play":
			if not embedded:
				_build_play()
		"controls":
			_build_controls()
		"rates":
			_build_rates()
		"drone", "styles":
			if not embedded:
				_build_drone()
		"settings":
			_build_settings()
	if _screens.has(name):
		var built := _screens[name] as Node
		if built != null and is_instance_valid(built):
			MenuUI.localize_tree(built)
	if name in ["drone", "styles"] and _screens.has("styles"):
		var st_scr := _screens["styles"] as Node
		if st_scr != null and is_instance_valid(st_scr):
			MenuUI.localize_tree(st_scr)


func _show(name: String) -> void:
	_flush_pending_menu_saves()
	_ensure_screen(name)
	if not _screens.has(name):
		return
	if is_instance_valid(_showroom) and (name == "styles" or _current == "styles"):
		var studio := name == "styles"
		var page := _style_page if studio else _hangar_page
		if _showroom.get_parent() != page:
			_showroom.reparent(page, false)
		_paint_panel.visible = studio
		if not studio:
			_trial.clear()
			_style_drafts.clear()
			_render_trial()
		_refresh_paint()
	for key in _screens.keys():
		var scr := _screens[key] as Control
		if scr != null and is_instance_valid(scr):
			scr.visible = str(key) == name
	_current = name
	if _bg_blur != null and is_instance_valid(_bg_blur):
		_bg_blur.visible = name != "main"
	if _back_btn != null and is_instance_valid(_back_btn):
		_back_btn.visible = name != "main"
	if _top_brand != null and is_instance_valid(_top_brand):
		_top_brand.visible = true
	_apply_masthead_layout()
	_update_nav_capsule()
	if name == "controls":
		_ensure_radio_3d_loaded()
		_controls_scan_accum = 0.0
		_last_elrs_status_key = ""
		_controls_ui_mode = ""
		if BluetoothControllerInput != null:
			BluetoothControllerInput.refresh_connected_devices()
		_sync_controls_mode_ui()
		var elrs := get_node_or_null("/root/ElrsWifiInput")
		if elrs != null and elrs.has_method("ensure_started"):
			elrs.call("ensure_started", true)
	else:
		if not _auto_target.is_empty():
			_auto_target = ""
		if BluetoothControllerInput != null:
			BluetoothControllerInput.set_capture_mode(false)
	if name == "main":
		_update_hero_drone_info(Global.drone_preset)
		var main_rev := DroneCustomizationScript.get_config_revision()
		if is_visible_in_tree() and (_hero_loaded_preset != Global.drone_preset or _hero_loaded_rev != main_rev) and _hero_loading_preset != Global.drone_preset:
			_load_hero_model(Global.drone_preset)
	if name == "play":
		if _play_modes_row != null and is_instance_valid(_play_modes_row):
			_update_play_modes(_play_modes_row)
		if _maps_row != null and is_instance_valid(_maps_row):
			_update_map_cards(_maps_row)
		_refresh_mobile_mission_strip()
	if name in ["drone", "styles"]:
		_ensure_hangar_3d_world()
		var h_rev := DroneCustomizationScript.get_config_revision()
		if name == "drone" and is_visible_in_tree() and (_hangar_preview_idx != Global.drone_preset or _hangar_loaded_rev != h_rev):
			_hangar_preview_idx = Global.drone_preset
			_load_hangar_model(_hangar_preview_idx)
		_update_hangar_list_styles()
		_sync_weapon_selector_ui()
		call_deferred("_fit_hangar_camera")
	if name == "settings":
		_refresh_sim_toggles()
		_sync_hud_switches()
		_sync_hud_sliders()
		_refresh_settings_tilt_row()
	if _screen_scrim != null and is_instance_valid(_screen_scrim):
		_screen_scrim.color = Color(0.031, 0.031, 0.034, 0.68 if name == "main" else 0.80)
	_update_status()
	var active_scr := _screens.get(name, null) as Control
	if active_scr != null and is_instance_valid(active_scr):
		VoltThemeScript.animate_pop_in(active_scr, 0.18)
	_sync_3d_viewports()


func _on_mobile_viewport_resized() -> void:
	_apply_masthead_layout()
	if _hud_frame_overlay != null:
		_hud_frame_overlay.queue_redraw()
	if _root != null:
		_root.queue_sort()


func _apply_masthead_layout() -> void:
	if _masthead == null or not is_instance_valid(_masthead):
		return
	var compact := _vsize().x < 700.0
	if _main_logo != null and is_instance_valid(_main_logo):
		_main_logo.add_theme_font_size_override("font_size",
				_fs(14 if compact else 17))
	if _main_hero != null and is_instance_valid(_main_hero):
		_main_hero.visible = true
	if _top_brand != null and is_instance_valid(_top_brand):
		_top_brand.visible = true
		var sub_lbl := _top_brand.find_child("TopBrandSub", true, false) as Label
		if sub_lbl != null and is_instance_valid(sub_lbl):
			sub_lbl.visible = _vsize().x >= 620.0
	_update_nav_capsule()
	if _gc_top_btn != null and is_instance_valid(_gc_top_btn):
		var gc_label := ("GC" if Global.is_game_center_available() else "RECORDS") \
				if MenuUI.is_english() else "РЕКОРДИ"
		_gc_top_btn.text = "" if compact else gc_label
		_gc_top_btn.custom_minimum_size = Vector2(_ui_sz(52 if compact else (126 if MenuUI.is_english() else 138)),
				_ui_sz(42))
	if _elrs_chip != null and is_instance_valid(_elrs_chip):
		_elrs_chip.visible = not compact
	if _input_chip != null and is_instance_valid(_input_chip):
		_input_chip.visible = not compact
	if _back_btn != null and is_instance_valid(_back_btn):
		_back_btn.custom_minimum_size = Vector2(_ui_sz(106 if compact else 138), _ui_sz(44))
	if _chips != null and is_instance_valid(_chips):
		_chips.add_theme_constant_override("separation", _gap(6))


func _on_back() -> void:
	if _current == "styles":
		_show("drone")
		return
	if is_pause_mode:
		emit_signal("closed")
		visible = false
		is_pause_mode = false
	else:
		_show("main")


func open_tab(tab_name: String, pause_mode: bool = false) -> void:
	is_pause_mode = pause_mode
	visible = true
	_show(tab_name)


func show_main() -> void:
	_show("main")


func show_play() -> void:
	_show("play")


func show_controls() -> void:
	_show("controls")


func show_rates() -> void:
	_show("rates")


func show_drone() -> void:
	_show("drone")


func show_settings() -> void:
	_show("settings")


func show_settings_tab(tab_id: String) -> void:
	show_settings()
	if _settings_tab_buttons.has(tab_id):
		_settings_tab = tab_id
		_switch_settings_tab()


var _last_elrs_status_key := ""
var _elrs_pill_active: StyleBoxFlat = null
var _elrs_pill_waiting: StyleBoxFlat = null
var _elrs_pill_idle: StyleBoxFlat = null
var _cached_elrs_node: Node = null


func _on_input_chip_pressed() -> void:
	var elrs := _cached_elrs_node if (_cached_elrs_node != null and is_instance_valid(_cached_elrs_node)) \
			else get_node_or_null("/root/ElrsWifiInput")
	var elrs_live: bool = elrs != null and (
			bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active")
			else (elrs.get("valid") == true))
	var bt_live: bool = BluetoothControllerInput != null and BluetoothControllerInput.is_active()
	var hid := Controls.has_radio_sticks()
	var mode := str(Global.menu_settings.get("touch_input_mode", "auto")).to_lower()
	var tc := get_node_or_null("/root/TouchControls")
	if elrs_live or bt_live or hid:
		# Toggle between manual touch override and automatic radio input.
		var next_mode := "auto" if mode == "touch" else "touch"
		if next_mode == "auto" and tc != null and tc.has_method("set_automatic_input"):
			tc.call("set_automatic_input")
		elif next_mode == "touch" and tc != null and tc.has_method("set_controller_only"):
			tc.call("set_controller_only", false)
		else:
			Global.menu_settings["touch_input_mode"] = next_mode
			Global.save_menu_settings()
	elif mode == "controller":
		if tc != null and tc.has_method("set_automatic_input"):
			tc.call("set_automatic_input")
		else:
			Global.menu_settings["touch_input_mode"] = "auto"
			Global.save_menu_settings()
	else:
		_show("controls")
	if _ctrl_mode_sw != null and is_instance_valid(_ctrl_mode_sw):
		var locked_now := str(Global.menu_settings.get("touch_input_mode", "auto")).to_lower() == "controller"
		_ctrl_mode_sw.set_pressed_no_signal(locked_now)
		_ctrl_mode_sw.queue_redraw()
	_last_elrs_status_key = ""
	_update_status()


func _update_status() -> void:
	if _elrs_label == null or not is_instance_valid(_elrs_label):
		return
	if _cached_elrs_node == null or not is_instance_valid(_cached_elrs_node):
		_cached_elrs_node = get_node_or_null("/root/ElrsWifiInput")
	var elrs := _cached_elrs_node
	var is_en := MenuUI.is_english()
	var elrs_info: Dictionary = elrs.call("get_display_status", is_en) \
			if (elrs != null and elrs.has_method("get_display_status")) \
			else {
				"active": elrs != null and (elrs.get("valid") == true),
				"state": "streaming" if (elrs != null and (elrs.get("valid") == true)) else "searching",
				"text": MenuUI.translate_text(str(elrs.get("status_text")) if elrs != null else "ELRS: ВИМК."),
			}
	var elrs_live: bool = bool(elrs_info.get("active", false))
	var elrs_state: String = str(elrs_info.get("state", "searching"))
	var elrs_text: String = str(elrs_info.get("text", "ELRS: SEARCHING" if is_en else "ELRS: ПОШУК"))
	var bt_info: Dictionary = BluetoothControllerInput.get_display_status(is_en) \
			if BluetoothControllerInput != null else {"active": false, "text": ""}
	var bt_live: bool = bool(bt_info.get("active", false))
	var bt_text: String = str(bt_info.get("text", ""))
	var hid := Controls.has_radio_sticks()
	var mode := str(Global.menu_settings.get("touch_input_mode", "auto")).to_lower()
	var source := "ELRS" if elrs_live else ("BT" if bt_live else ("HID" if hid else ""))
	if mode == "touch":
		source = ""
	var has_src_lbl := _source_status != null and is_instance_valid(_source_status)
	var key := ("E:" if is_en else "U:") + source + "|" + mode + "|" + elrs_state + "|" + elrs_text + "|" + str(elrs_live) + "|" + bt_text + "|" + str(bt_live) + "|" + str(has_src_lbl)
	if key == _last_elrs_status_key:
		return
	_last_elrs_status_key = key
	if _elrs_pill_active == null:
		_elrs_pill_active = VoltThemeScript.pill_box(VoltThemeScript.SURFACE, Color(0.298, 0.851, 0.541, 0.55), _gap(10), _gap(4))
		_elrs_pill_waiting = VoltThemeScript.pill_box(VoltThemeScript.SURFACE, Color(1.0, 0.882, 0.0, 0.45), _gap(10), _gap(4))
		_elrs_pill_idle = VoltThemeScript.pill_box(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, _gap(10), _gap(4))

	var badge_color: Color = VoltThemeScript.STONE_DIM
	var badge_pill: StyleBoxFlat = _elrs_pill_idle
	if elrs_live:
		badge_color = VoltThemeScript.GOOD
		badge_pill = _elrs_pill_active
	elif elrs_state == "waiting":
		badge_color = VoltThemeScript.YELLOW
		badge_pill = _elrs_pill_waiting
	elif elrs_state == "error":
		badge_color = VoltThemeScript.DANGER
		badge_pill = _elrs_pill_idle

	_elrs_label.text = elrs_text
	_elrs_label.add_theme_color_override("font_color", badge_color)
	if _elrs_dot != null and is_instance_valid(_elrs_dot):
		_elrs_dot.color = badge_color
	if _elrs_chip != null and is_instance_valid(_elrs_chip):
		_elrs_chip.add_theme_stylebox_override("panel", badge_pill)

	# Keep the Radio Setup screen badge synchronized with the exact same source of truth.
	if has_src_lbl:
		var src_text := elrs_text
		var src_col := badge_color
		var src_pill_box := badge_pill
		if not elrs_live and bt_live:
			src_text = bt_text
			src_col = VoltThemeScript.GOOD
			src_pill_box = _elrs_pill_active
		elif not elrs_live and hid:
			src_text = "HID: CONNECTED" if is_en else "ПУЛЬТ (HID): ПІДКЛЮЧЕНО"
			src_col = VoltThemeScript.GOOD
			src_pill_box = _elrs_pill_active
		_source_status.text = src_text
		_source_status.add_theme_color_override("font_color", src_col)
		if _source_status_pill != null and is_instance_valid(_source_status_pill):
			_source_status_pill.add_theme_stylebox_override("panel", src_pill_box)

	if _bt_status_label != null and is_instance_valid(_bt_status_label):
		var bt_pill_txt := bt_text if bt_live else ("BT: SEARCHING" if is_en else "BT: ПОШУК")
		var bt_pill_col: Color = VoltThemeScript.GOOD if bt_live else Color(0.45, 0.78, 1.0, 0.95)
		_bt_status_label.text = bt_pill_txt
		_bt_status_label.add_theme_color_override("font_color", bt_pill_col)
		if _bt_status_dot != null and is_instance_valid(_bt_status_dot):
			_bt_status_dot.color = bt_pill_col
		if _bt_status_pill != null and is_instance_valid(_bt_status_pill):
			var bt_border := Color(0.298, 0.851, 0.541, 0.55) if bt_live else Color(0.32, 0.68, 1.0, 0.45)
			_bt_status_pill.add_theme_stylebox_override("panel",
					VoltThemeScript.pill_box(VoltThemeScript.SURFACE, bt_border, _gap(12), _gap(5)))

	if is_instance_valid(_input_label):
		match source:
			"ELRS":
				_input_label.text = MenuUI.translate_text("ВХІД: ELRS (RC)")
			"BT":
				_input_label.text = "INPUT: BT" if is_en else "ВХІД: BT (ПУЛЬТ)"
			"HID":
				_input_label.text = "INPUT: HID" if is_en else "ВХІД: ПУЛЬТ"
			_:
				_input_label.text = MenuUI.translate_text("ВХІД: СЕНСОР")
				if mode == "controller":
					_input_label.text = "RC: WAITING" if is_en else "ПУЛЬТ: ПОШУК"
		_input_label.add_theme_color_override("font_color", VoltThemeScript.STONE if source.is_empty() else VoltThemeScript.YELLOW)
	if _ctrl_mode_sw != null and is_instance_valid(_ctrl_mode_sw):
		var want_ctrl_sw := (mode == "controller")
		if _ctrl_mode_sw.button_pressed != want_ctrl_sw:
			_ctrl_mode_sw.set_pressed_no_signal(want_ctrl_sw)
			_ctrl_mode_sw.queue_redraw()


# ---------------------------------------------------------------- MAIN SCREEN WITH 3D HERO
func _build_main() -> void:
	var screen := _make_screen("main")
	# Full-bleed 03 · VOLT MONOLITH panoramic 3D showcase + diorama (no duplicated text nav rail)
	var hero := _build_3d_hero()
	_main_hero = hero
	hero.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(hero)


func _build_3d_hero() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", VoltThemeScript.panel_box(
			Color(0.038, 0.038, 0.044, 0.94), VoltThemeScript.BORDER, 1, 16, 0, 0, 12))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.clip_contents = true

	# Giant subtle Unbounded callsign parallax watermark behind the 3D drone (clipped so long names never widen card)
	var wm_wrap := Control.new()
	wm_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wm_wrap.clip_contents = true
	wm_wrap.custom_minimum_size = Vector2.ZERO
	wm_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(wm_wrap)

	_hero_watermark = Label.new()
	_hero_watermark.text = "GRIM-7"
	_hero_watermark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hero_watermark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_watermark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hero_watermark.clip_text = true
	_hero_watermark.custom_minimum_size = Vector2.ZERO
	_hero_watermark.add_theme_font_override("font", VoltThemeScript.font_display())
	_hero_watermark.add_theme_font_size_override("font_size", _fs(84))
	_hero_watermark.add_theme_color_override("font_color", Color(0.918, 0.906, 0.875, 0.055))
	_hero_watermark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm_wrap.add_child(_hero_watermark)

	# Full-bleed 3D Viewport container for interactive turntable + crates + falling brass shells
	_hero_container = SubViewportContainer.new()
	_hero_container.stretch = true
	_hero_container.custom_minimum_size = Vector2(0, 0)
	_hero_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero_container.mouse_filter = Control.MOUSE_FILTER_PASS
	_hero_container.gui_input.connect(_on_hero_gui_input)
	card.add_child(_hero_container)

	_hero_viewport = SubViewport.new()
	_hero_viewport.own_world_3d = true
	_hero_viewport.transparent_bg = true
	var hero_low_aa := Graphics.is_eco_mode() or _is_real_mobile_hw()
	_hero_viewport.msaa_3d = Viewport.MSAA_DISABLED if hero_low_aa else Viewport.MSAA_2X
	_hero_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if hero_low_aa else Viewport.SCREEN_SPACE_AA_FXAA
	_hero_viewport.scaling_3d_scale = 0.75 if hero_low_aa else 1.0
	_hero_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if hero_low_aa else Viewport.ANISOTROPY_8X
	_hero_viewport.use_debanding = true
	_hero_viewport.positional_shadow_atlas_size = 1024
	_hero_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_hero_container.add_child(_hero_viewport)

	_setup_hero_3d_world()

	# Floating Corner HUD Overlay on top of Full-Bleed 3D Hero Stage
	var overlay := MarginContainer.new()
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		overlay.add_theme_constant_override("margin_%s" % side, _gap(16))
	card.add_child(overlay)

	var load_layer := Control.new()
	load_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	load_layer.clip_contents = true
	load_layer.custom_minimum_size = Vector2.ZERO
	load_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(load_layer)

	_hero_loading_badge = PanelContainer.new()
	_hero_loading_badge.anchor_left = 0.5
	_hero_loading_badge.anchor_right = 0.5
	_hero_loading_badge.anchor_top = 1.0
	_hero_loading_badge.anchor_bottom = 1.0
	_hero_loading_badge.offset_bottom = -_ui_sz(78)
	_hero_loading_badge.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hero_loading_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hero_loading_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_loading_badge.visible = false
	_hero_loading_badge.add_theme_stylebox_override("panel", VoltThemeScript.pill_box(
			Color(0.055, 0.055, 0.064, 0.88), VoltThemeScript.YELLOW_BORDER, _gap(14), _gap(6)))
	load_layer.add_child(_hero_loading_badge)

	_hero_loading_lbl = _label("LOADING 3D..." if MenuUI.is_english() else "ЗАВАНТАЖЕННЯ 3D...", 11, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_hero_loading_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hero_loading_badge.add_child(_hero_loading_lbl)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(v)

	# TOP CORNER ROW: Left Editorial Drone Telemetry Card + Right Quick Ops & Intel Strip
	var top_info := HBoxContainer.new()
	top_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_info.add_theme_constant_override("separation", _gap(12))
	v.add_child(top_info)

	var info_card := PanelContainer.new()
	info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	info_card.custom_minimum_size.x = _ui_sz(316)
	info_card.add_theme_stylebox_override("panel", VoltThemeScript.panel_box(
			Color(0.031, 0.031, 0.036, 0.72), VoltThemeScript.BORDER, 1, 12, _gap(12), _gap(10), 8))
	top_info.add_child(info_card)

	var info_v := VBoxContainer.new()
	info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_theme_constant_override("separation", _gap(6))
	info_card.add_child(info_v)

	var lockup := HBoxContainer.new()
	lockup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lockup.add_theme_constant_override("separation", _gap(10))
	info_v.add_child(lockup)

	var accent_bar := ColorRect.new()
	accent_bar.color = VoltThemeScript.YELLOW
	accent_bar.custom_minimum_size = Vector2(3, 0)
	accent_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lockup.add_child(accent_bar)

	var info_box := VBoxContainer.new()
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", _gap(2))
	lockup.add_child(info_box)

	_hero_drone_tag = _label("УДАРНИЙ 8–10\" · БОЙОВИЙ БПЛА", 11, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_hero_drone_tag.add_theme_font_size_override("font_size", _fs_small(11))
	_hero_drone_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hero_drone_tag.custom_minimum_size.x = _ui_sz(288)
	_hero_drone_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(_hero_drone_tag)

	_hero_drone_name = _label("«ГРІМ-7»", 26, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	_hero_drone_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hero_drone_name.custom_minimum_size.x = _ui_sz(288)
	_hero_drone_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(_hero_drone_name)

	_hero_drone_specs = _label("МАСА 1400Г  //  ТЯГА 3.5:1  //  1350 KV", 11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_hero_drone_specs.add_theme_font_size_override("font_size", _fs_small(10.5))
	_hero_drone_specs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hero_drone_specs.custom_minimum_size.x = _ui_sz(288)
	_hero_drone_specs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_child(_hero_drone_specs)

	var perf_grid := _build_perf_bars_grid(_hero_perf_bars)
	for k in _hero_perf_bars.keys():
		var item: Dictionary = _hero_perf_bars[k]
		var lbl := item.get("label") as Label
		if lbl != null:
			lbl.add_theme_font_size_override("font_size", _fs_small(10))
	info_v.add_child(perf_grid)
	perf_grid.visible = Global.is_tutorial_completed()
	_hero_drone_specs.visible = perf_grid.visible
	_hero_drone_tag.visible = perf_grid.visible
	info_v.add_child(_build_tilt_row("hero"))

	top_info.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	# Top-Right Quick Ops & Compact Updates Strip
	var right_cluster := VBoxContainer.new()
	right_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_cluster.size_flags_horizontal = Control.SIZE_SHRINK_END
	right_cluster.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_cluster.add_theme_constant_override("separation", _gap(6))
	top_info.add_child(right_cluster)

	var is_en := MenuUI.is_english()
	var quick_row := HBoxContainer.new()
	quick_row.alignment = BoxContainer.ALIGNMENT_END
	quick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_row.add_theme_constant_override("separation", _gap(6))
	right_cluster.add_child(quick_row)
	if FullVersion.enabled and not is_pause_mode:
		_version_button = _button("", 80, false, "active_soft")
		_version_button.name = "FullVersion"
		_version_button.add_theme_font_size_override("font_size", _fs_small(14))
		_version_button.pressed.connect(FullVersion.show_offer)
		quick_row.add_child(_version_button)
		_refresh_version_button()

	var tut_need := not Global.is_tutorial_completed()
	var tut_txt := ("TUTORIAL" if is_en else "НАВЧАННЯ") if not tut_need \
			else ("FIRST FLIGHT" if is_en else "ПЕРШИЙ ПОЛІТ")
	var tut_btn := _button(tut_txt, 80, false, "secondary")
	_hero_tut_btn = tut_btn
	tut_btn.icon = MenuIcons.icon_school(VoltThemeScript.YELLOW, 20)
	tut_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	tut_btn.expand_icon = false
	tut_btn.add_theme_constant_override("h_separation", _gap(7))
	tut_btn.add_theme_font_size_override("font_size", _fs_small(14))
	tut_btn.pressed.connect(func():
		_selected_mode = Global.PlayMode.TUTORIAL
		_selected_map = "ruins"
		if DroneCatalog.is_uman(Global.drone_preset):
			DroneCatalog.apply(DroneCatalog.first_combat_index())
		_launch()
	)
	quick_row.add_child(tut_btn)

	if not is_pause_mode:
		var mp_hero_btn := _button("MULTIPLAYER" if is_en else "МУЛЬТИПЛЕЄР", 80, false, "secondary")
		mp_hero_btn.name = "HeroMultiplayerButton"
		_hero_multiplayer_btn = mp_hero_btn
		mp_hero_btn.icon = MenuIcons.icon_multiplayer(VoltThemeScript.YELLOW, 20)
		mp_hero_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		mp_hero_btn.expand_icon = false
		mp_hero_btn.add_theme_constant_override("h_separation", _gap(7))
		mp_hero_btn.add_theme_font_size_override("font_size", _fs_small(14))
		mp_hero_btn.pressed.connect(_open_multiplayer_lobby)
		quick_row.add_child(mp_hero_btn)

	_start_hint = StartHint.new()
	_start_hint.custom_minimum_size.x = _ui_sz(286)
	_start_hint.add_theme_font_size_override("font_size", _fs(16))
	right_cluster.add_child(_start_hint)

	# Keep center open for 3D drone showcase & 360° touch drag
	v.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	# BOTTOM TWO-ISLAND BAR: Left Drone Cycle Island + Right Primary Launch CTA
	var bottom_selector := HBoxContainer.new()
	bottom_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_selector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_selector.add_theme_constant_override("separation", _gap(8))
	v.add_child(bottom_selector)

	var cycle_row := HBoxContainer.new()
	cycle_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cycle_row.size_flags_vertical = Control.SIZE_SHRINK_END
	cycle_row.add_theme_constant_override("separation", _gap(6))
	bottom_selector.add_child(cycle_row)

	var prev_btn := _button("ПОПЕРЕДНІЙ", 50, false, "stone")
	prev_btn.icon = MenuIcons.icon_chevron_left(VoltThemeScript.TEXT_DARK, 20)
	prev_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	prev_btn.expand_icon = false
	prev_btn.add_theme_constant_override("h_separation", _gap(7))
	prev_btn.add_theme_font_size_override("font_size", _fs(15))
	prev_btn.custom_minimum_size = Vector2(_ui_sz(148), _ui_sz(80))
	prev_btn.pressed.connect(_select_prev_drone)
	cycle_row.add_child(prev_btn)

	var idx_pill := PanelContainer.new()
	idx_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idx_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	idx_pill.custom_minimum_size = Vector2(_ui_sz(78), _ui_sz(80))
	idx_pill.add_theme_stylebox_override("panel", VoltThemeScript.pill_box(
			VoltThemeScript.SURFACE_SOLID, VoltThemeScript.BORDER_STRONG, _gap(10), _gap(6)))
	cycle_row.add_child(idx_pill)

	_hero_index_lbl = _label("01 / %02d" % maxi(DroneCatalog.count(), 1), 13, VoltThemeScript.STONE, VoltThemeScript.font_mono())
	_hero_index_lbl.add_theme_font_size_override("font_size", _fs_small(13))
	_hero_index_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hero_index_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hero_index_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idx_pill.add_child(_hero_index_lbl)

	var next_btn := _button("НАСТУПНИЙ", 50, false, "stone")
	next_btn.icon = MenuIcons.icon_chevron_right(VoltThemeScript.TEXT_DARK, 20)
	next_btn.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	next_btn.expand_icon = false
	next_btn.add_theme_constant_override("h_separation", _gap(7))
	next_btn.add_theme_font_size_override("font_size", _fs(15))
	next_btn.custom_minimum_size = Vector2(_ui_sz(148), _ui_sz(80))
	next_btn.pressed.connect(_select_next_drone)
	cycle_row.add_child(next_btn)

	# Removed duplicate АНГАР (already in left sidebar) and ↻ shell-spin buttons.

	bottom_selector.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	if not is_pause_mode:
		var hero_ws_btn := _button("WORKSHOP" if is_en else "МАЙСТЕРНЯ", 54, false, "secondary")
		hero_ws_btn.name = "HeroWorkshopButton"
		_hero_workshop_btn = hero_ws_btn
		hero_ws_btn.icon = MenuIcons.icon_wrench(VoltThemeScript.YELLOW, 22)
		hero_ws_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hero_ws_btn.expand_icon = false
		hero_ws_btn.add_theme_constant_override("h_separation", _gap(8))
		hero_ws_btn.add_theme_font_override("font", VoltThemeScript.font_display())
		hero_ws_btn.add_theme_font_size_override("font_size", _fs(16))
		hero_ws_btn.custom_minimum_size = Vector2(_ui_sz(216), maxf(52, _ui_sz(80)))
		hero_ws_btn.size_flags_vertical = Control.SIZE_SHRINK_END
		hero_ws_btn.pressed.connect(func(): _open_drone_workshop(Global.drone_preset))
		bottom_selector.add_child(hero_ws_btn)

	var play_text := "ПРОДОВЖИТИ ПОЛІТ" if is_pause_mode else "ПОЧАТИ ВИЛІТ"
	var play_btn := _button(play_text, 54, true, "primary")
	_hero_play_btn = play_btn
	play_btn.icon = MenuIcons.icon_play(VoltThemeScript.TEXT_DARK, 22)
	play_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	play_btn.expand_icon = false
	play_btn.add_theme_constant_override("h_separation", _gap(8))
	play_btn.add_theme_font_size_override("font_size", _fs(20))
	play_btn.custom_minimum_size = Vector2(_ui_sz(292), maxf(52, _ui_sz(80)))
	play_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	play_btn.pressed.connect(func():
		if is_pause_mode:
			emit_signal("closed")
			visible = false
			is_pause_mode = false
		else:
			_show("play")
	)
	bottom_selector.add_child(play_btn)

	_update_hero_drone_info(Global.drone_preset)
	return card


func _setup_hero_3d_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.78, 0.76)
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	if not Graphics.is_eco_mode() and QualityManager.level() >= 1:
		env.glow_enabled = true
		env.glow_intensity = 0.28
		env.glow_hdr_threshold = 1.25
		env.glow_bloom = 0.08
	var world := WorldEnvironment.new()
	world.environment = env
	world.set_meta("studio_env", true)
	_hero_viewport.add_child(world)

	# Warm studio key light with crisp ground contact shadows
	var key := DirectionalLight3D.new()
	key.light_energy = 2.55
	key.light_color = Color(1.0, 0.96, 0.88)
	key.shadow_enabled = true
	key.shadow_bias = 0.02
	key.directional_shadow_max_distance = 3.2
	key.rotation_degrees = Vector3(-38.0, 42.0, 0.0)
	_hero_viewport.add_child(key)

	# Cool titanium fill light (left)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 1.35
	fill.light_color = Color(0.68, 0.78, 0.92)
	fill.rotation_degrees = Vector3(-22.0, -64.0, 0.0)
	_hero_viewport.add_child(fill)

	# Volt Yellow subtle grazing rim light (back-right)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 1.65
	rim.light_color = Color(1.0, 0.89, 0.25)
	rim.rotation_degrees = Vector3(22.0, -142.0, 0.0)
	_hero_viewport.add_child(rim)

	# Soft neutral front specular fill
	var front := DirectionalLight3D.new()
	front.light_energy = 0.95
	front.light_color = Color(0.92, 0.93, 0.95)
	front.rotation_degrees = Vector3(-12.0, 4.0, 0.0)
	_hero_viewport.add_child(front)

	# Illuminated matte obsidian turntable pedestal
	var pedestal := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.50
	cyl.bottom_radius = 0.54
	cyl.height = 0.018
	cyl.radial_segments = 48
	pedestal.mesh = cyl
	pedestal.position = Vector3(0.0, -0.215, 0.0)
	var ped_mat := StandardMaterial3D.new()
	ped_mat.albedo_color = Color(0.075, 0.078, 0.088)
	ped_mat.roughness = 0.72
	ped_mat.metallic = 0.35
	pedestal.material_override = ped_mat
	_hero_viewport.add_child(pedestal)

	# Glowing Volt Yellow calibration ring
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.44
	torus.outer_radius = 0.48
	torus.rings = 48
	torus.ring_segments = 24
	ring.mesh = torus
	ring.scale = Vector3(1.0, 0.04, 1.0)
	ring.position = Vector3(0.0, -0.2045, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = VoltThemeScript.YELLOW
	ring.material_override = ring_mat
	_hero_viewport.add_child(ring)
	_hero_pad_rotator = _add_tactical_podium_details(_hero_viewport, -0.2045, 0.50)
	_hero_diorama = MenuDioramaStageScript.attach(_hero_viewport, -0.2045, 0.50, Vector2(0.48, 0.76), false)

	_hero_camera = Camera3D.new()
	_hero_camera.fov = 30.0
	_hero_camera.current = true
	_hero_viewport.add_child(_hero_camera)

	_hero_holder = Node3D.new()
	_hero_viewport.add_child(_hero_holder)
	_fit_hero_camera()
	if not is_pause_mode:
		_load_hero_model(Global.drone_preset)


func _enable_preview_shadows(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	for n in model.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if gi == null:
			continue
		var ln := String(gi.name).to_lower()
		if ln.contains("propblur") or ln.contains("ukrainemark") or ln.contains("flag"):
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _set_hero_loading(active: bool) -> void:
	if _hero_loading_badge != null and is_instance_valid(_hero_loading_badge):
		_hero_loading_badge.visible = active
	if active and _hero_loading_lbl != null and is_instance_valid(_hero_loading_lbl):
		_hero_loading_lbl.text = "LOADING 3D..." if MenuUI.is_english() else "ЗАВАНТАЖЕННЯ 3D..."


func _load_hero_model(preset_idx: int) -> void:
	if _hero_holder == null or not is_instance_valid(_hero_holder):
		return
	var is_vtol: bool = DroneCatalog.is_vtol(preset_idx)
	var target_sz: float = 0.40 if is_vtol else 0.52
	var cur_rev := DroneCustomizationScript.get_config_revision()
	_update_hero_drone_info(preset_idx)
	if preset_idx == _hero_loaded_preset and _hero_loaded_rev == cur_rev and _hero_holder.get_child_count() > 0:
		_hero_loading_preset = -1
		_set_hero_loading(false)
		return
	_hero_load_token += 1
	var token := _hero_load_token
	var had_loaded := _hero_loaded_preset >= 0
	_hero_loading_preset = preset_idx
	if not DroneCatalog.is_model_ready(preset_idx):
		_set_hero_loading(true)
	# Coalesce rapid Next/Prev presses (2-frame window) before loading or instantiating
	# intermediate GLBs while keeping the previous model visible on the podium.
	if had_loaded:
		var pre_tree := get_tree()
		if pre_tree == null or not is_inside_tree():
			return
		await pre_tree.process_frame
		if token != _hero_load_token or not is_instance_valid(_hero_holder):
			return
		await pre_tree.process_frame
		if token != _hero_load_token or not is_instance_valid(_hero_holder):
			return
	await DroneCatalog.wait_for_model(preset_idx)
	if token != _hero_load_token or not is_instance_valid(_hero_holder):
		return
	for child in _hero_holder.get_children():
		if child.name == "DroneModel":
			child.name = "_OldDroneModel"
	var prefer_hq := not Graphics.is_eco_mode()
	var model: Node3D = DroneCatalog.attach_model(_hero_holder, preset_idx, prefer_hq)
	if model == null:
		for child in _hero_holder.get_children():
			_hero_holder.remove_child(child)
			child.queue_free()
		_fit_hero_camera()
		_hero_loaded_preset = -1
		_hero_loading_preset = -1
		_set_hero_loading(false)
		return
	model.set_meta("preset_idx", preset_idx)
	_enable_preview_shadows(model)
	# Hide during the two-frame transform settle so full-scale 2m–2.8m planes
	# never flash visibly over the pedestal before fit_preview_model scales them.
	model.visible = false
	# Let the imported prop/motor children enter the tree and update their
	# global transforms before measuring the bounds.  Measuring on the same
	# frame occasionally produced an origin-space AABB and a tiny drone.
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if model.get_parent() == _hero_holder:
				_hero_holder.remove_child(model)
			model.queue_free()
		return
	await tree.process_frame
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if is_instance_valid(_hero_holder) and model.get_parent() == _hero_holder:
				_hero_holder.remove_child(model)
			model.queue_free()
		return
	await tree.process_frame
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if is_instance_valid(_hero_holder) and model.get_parent() == _hero_holder:
				_hero_holder.remove_child(model)
			model.queue_free()
		return
	if token != _hero_load_token or not is_instance_valid(_hero_holder) \
			or not is_instance_valid(model) or model.get_parent() != _hero_holder:
		if is_instance_valid(model):
			if is_instance_valid(_hero_holder) and model.get_parent() == _hero_holder:
				_hero_holder.remove_child(model)
			model.queue_free()
		return
	for child in _hero_holder.get_children():
		if child != model:
			_hero_holder.remove_child(child)
			child.queue_free()
	MenuUI.fit_preview_model(model, target_sz, -0.205)
	_ensure_preview_scale(_hero_holder, model, target_sz, -0.205)
	model.visible = true
	_fit_hero_camera()
	_hero_loaded_preset = preset_idx
	_hero_loaded_rev = DroneCustomizationScript.get_config_revision()
	_hero_loading_preset = -1
	_set_hero_loading(false)


func _fit_hero_camera() -> void:
	if _hero_holder == null or not is_instance_valid(_hero_holder) \
			or _hero_camera == null or not is_instance_valid(_hero_camera):
		return
	var box := _combined_bounds(_hero_holder, false)
	var center := box.get_center() if box.size.length() > 0.01 else Vector3.ZERO
	center.x = clampf(center.x, -0.14, 0.14)
	center.y = clampf(center.y, -0.16, 0.24)
	center.z = clampf(center.z, -0.14, 0.14)
	var max_dim := clampf(maxf(box.size.x, maxf(box.size.y, box.size.z)), 0.0, 0.85)
	var focus := Vector3(center.x, center.y + 0.015, center.z)
	_hero_camera.fov = 30.0
	var dist := clampf(max_dim * 1.52 + 0.42, 1.55, 2.15)
	var dir := Vector3(0.48, 0.28, 0.76).normalized()
	var cam_pos := focus + dir * dist
	if _hero_camera.is_inside_tree():
		_hero_camera.look_at_from_position(cam_pos, focus, Vector3.UP)
	else:
		_hero_camera.transform = Transform3D(Basis.looking_at(focus - cam_pos, Vector3.UP), cam_pos)
	_apply_tilt_preview("hero", false)


func _combined_bounds(node: Node3D, include_hidden: bool = false) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [node]
	while not stack.is_empty():
		var n = stack.pop_back()
		if not include_hidden and n is Node3D and not (n as Node3D).visible:
			continue
		if n is VisualInstance3D:
			var vi := n as VisualInstance3D
			var b: AABB = vi.global_transform * vi.get_aabb()
			if first:
				result = b
				first = false
			else:
				result = result.merge(b)
		for c in (n as Node).get_children():
			if c is Node3D:
				stack.append(c)
	return result


## Keeps a preview model inside a sane size band on the card.  The old guard
## only up-scaled tiny models, so one bad AABB measurement could leave an
## oversized model clipped by the card and covering the specs text.  Clamp
## both ways (±18%) and re-seat the model on the pedestal.
func _ensure_preview_scale(_holder: Node3D, model: Node3D, target: float,
		bottom: float) -> void:
	if model == null or target <= 0.0:
		return
	# Measure visible branches only, even during the two-frame hidden swap.
	var was_visible := model.visible
	model.visible = true
	var box := _combined_bounds(model)
	var max_dim := box.size[box.size.max_axis_index()]
	if max_dim > 0.0001:
		var wanted := clampf(max_dim, target * 0.82, target * 1.18)
		model.scale *= wanted / max_dim
		model.force_update_transform()
		var fitted := _combined_bounds(model)
		model.position.y += bottom + 0.003 - fitted.position.y
		model.force_update_transform()
	model.visible = was_visible


func _update_hero_drone_info(preset_idx: int) -> void:
	var p := DroneCatalog.preset(preset_idx)
	var d_name := MenuUI.translate_text(DroneCatalog.get_drone_name(preset_idx))
	if _hero_drone_name != null and is_instance_valid(_hero_drone_name):
		_hero_drone_name.text = d_name
		var name_fs := _fs(19) if d_name.length() > 20 else (_fs(22) if d_name.length() > 14 else _fs(26))
		_hero_drone_name.add_theme_font_size_override("font_size", name_fs)
	if _hero_watermark != null and is_instance_valid(_hero_watermark):
		_hero_watermark.text = d_name.to_upper()
		var wm_fs := _fs(60) if d_name.length() > 16 else _fs(84)
		_hero_watermark.add_theme_font_size_override("font_size", wm_fs)
	if _hero_drone_tag != null and is_instance_valid(_hero_drone_tag):
		_hero_drone_tag.text = MenuUI.translate_text(DroneCatalog.get_drone_tag(preset_idx))
	if _hero_drone_specs != null and is_instance_valid(_hero_drone_specs):
		var mass := int(round((float(p.get("dry", 0.4)) + float(p.get("batt", 0.2))) * 1000.0))
		var twr := float(p.get("twr", 5.0))
		var kv := int(p.get("kv", 2000))
		var loaded := _weapon_loadout(preset_idx, mass, twr)
		mass = int(loaded["mass"])
		twr = float(loaded["twr"])
		if MenuUI.is_english():
			_hero_drone_specs.text = "MASS %dG  //  TWR %.1f:1  //  %d KV" % [mass, twr, kv]
		else:
			_hero_drone_specs.text = "МАСА %dГ  //  ТЯГА %.1f:1  //  %d KV" % [mass, twr, kv]
	if _hero_index_lbl != null and is_instance_valid(_hero_index_lbl):
		# Number airframes by canonical menu display order (3", 5", 7" -> 01..03 / 16).
		var order := DroneCatalog.allowed_for_map() if FullVersion.enabled else DroneCatalog.menu_display_order()
		var tot := maxi(order.size(), 1)
		var pos := maxi(order.find(preset_idx), 0)
		_hero_index_lbl.text = "%02d / %02d" % [pos + 1, tot]
	_update_perf_bars(_hero_perf_bars, p)
	_refresh_tilt_row("hero")


# ---------------------------------------------------------------- FPV CAMERA TILT (live preview)
func _tilt_preset(target: String) -> int:
	return _hangar_preview_idx if target == "hangar" else Global.drone_preset


func _tilt_holder(target: String) -> Node3D:
	return _hangar_holder if target == "hangar" else _hero_holder


func _tilt_camera(target: String) -> Camera3D:
	return _hangar_camera if target == "hangar" else _hero_camera


func _build_tilt_row(target: String) -> Control:
	var is_en := MenuUI.is_english()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap(6))
	var lbl := _label("", 11, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	lbl.add_theme_font_size_override("font_size", _fs_small(11))
	lbl.custom_minimum_size.x = _ui_sz(96)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = GameSettings.MIN_CAMERA_TILT
	slider.max_value = GameSettings.MAX_CAMERA_TILT
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(_ui_sz(120), _ui_sz(30))
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.tooltip_text = "FPV camera tilt (-15–45°)" if is_en else "Нахил FPV-камери (-15–45°)"
	slider.set_value_no_signal(GameSettings.get_camera_tilt(_tilt_preset(target)))
	slider.value_changed.connect(func(v: float):
		GameSettings.set_camera_tilt(_tilt_preset(target), v, true)
		_refresh_tilt_row(target)
		_refresh_settings_tilt_row()
		_apply_tilt_preview(target, false)
	)
	row.add_child(slider)
	# FPV showcase preview mode removed — keep 3D orbit showcase clean.
	var reset := _button("↺", 34, false, "ghost")
	reset.mouse_filter = Control.MOUSE_FILTER_STOP
	reset.custom_minimum_size = Vector2(_ui_sz(40), _ui_sz(34))
	reset.tooltip_text = "Reset camera tilt" if is_en else "Скинути кут камери"
	reset.pressed.connect(func():
		GameSettings.reset_camera_tilt(_tilt_preset(target))
		_refresh_tilt_row(target)
		_refresh_settings_tilt_row()
		_apply_tilt_preview(target, false)
	)
	row.add_child(reset)
	_tilt_rows[target] = {"slider": slider, "lbl": lbl}
	_refresh_tilt_row(target)
	return row


func _refresh_tilt_row(target: String) -> void:
	var rec: Dictionary = _tilt_rows.get(target, {})
	if rec.is_empty():
		return
	var tilt := GameSettings.get_camera_tilt(_tilt_preset(target))
	var slider := rec.get("slider") as HSlider
	if slider != null and is_instance_valid(slider):
		slider.set_value_no_signal(tilt)
	var lbl := rec.get("lbl") as Label
	if lbl != null and is_instance_valid(lbl):
		lbl.text = ("TILT %d°" if MenuUI.is_english() else "КАМЕРА %d°") % int(roundf(tilt))


func _refresh_settings_tilt_row() -> void:
	var tilt := GameSettings.get_camera_tilt(Global.drone_preset)
	if _settings_tilt_slider != null and is_instance_valid(_settings_tilt_slider):
		_settings_tilt_slider.set_value_no_signal(tilt)
	if _settings_tilt_lbl != null and is_instance_valid(_settings_tilt_lbl):
		_settings_tilt_lbl.text = "%d°" % int(roundf(tilt))


func _apply_tilt_preview(_target: String, _visibility_changed: bool) -> void:
	pass


func _select_next_drone() -> void:
	_uman_cycle_hero(1)


func _select_prev_drone() -> void:
	_uman_cycle_hero(-1)


func _schedule_menu_settings_save() -> void:
	_save_settings_pending = true
	if _save_settings_timer == null or not is_instance_valid(_save_settings_timer):
		_save_settings_timer = Timer.new()
		_save_settings_timer.one_shot = true
		_save_settings_timer.wait_time = 0.30
		_save_settings_timer.timeout.connect(_flush_pending_menu_saves)
		add_child(_save_settings_timer)
	_save_settings_timer.start(0.30)


func _flush_pending_menu_saves() -> void:
	if _save_settings_timer != null and is_instance_valid(_save_settings_timer):
		_save_settings_timer.stop()
	if not _save_settings_pending:
		return
	_save_settings_pending = false
	QuadSettings.save_quad_settings()
	Global.save_menu_settings()


## Карусель на головному екрані циклить лише доступні на карті дрони (лічильник
## при цьому синхронізований з повним каталогом); для фрістайлових перемикає режим.
func _uman_cycle_hero(dir: int) -> void:
	var list := DroneCatalog.allowed_for_map(_selected_map)
	if list.is_empty():
		return
	var total := list.size()
	var pos := maxi(list.find(Global.drone_preset), 0)
	var new_pos := (pos + dir + total) % total
	var new_idx := list[new_pos]
	Global.drone_preset = new_idx
	Global.menu_settings["drone_preset"] = new_idx
	DroneCatalog.apply(new_idx, false)
	if _selected_mode == Global.PlayMode.COMBAT and not DroneCatalog.is_combat(new_idx):
		_selected_mode = Global.PlayMode.TRAINING
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		Global.menu_settings["selected_special"] = 0
	_schedule_menu_settings_save()
	if _play_modes_row != null:
		_update_play_modes(_play_modes_row)
	DroneCatalog.prefetch_model(list[(new_pos + 1) % total])
	DroneCatalog.prefetch_model(list[(new_pos - 1 + total) % total])
	_load_hero_model(new_idx)
	_sync_weapon_selector_ui()


func _on_hero_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging_hero = mb.pressed
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_is_dragging_hero = st.pressed
	elif event is InputEventMouseMotion and _is_dragging_hero:
		var mm := event as InputEventMouseMotion
		var dyaw := mm.relative.x * 0.012
		if _hero_holder != null and is_instance_valid(_hero_holder):
			_hero_holder.rotation.y += dyaw
		if _hero_pad_rotator != null and is_instance_valid(_hero_pad_rotator):
			_hero_pad_rotator.rotation.y += dyaw
		if _hero_diorama != null and is_instance_valid(_hero_diorama):
			_hero_diorama.apply_swipe_spin(dyaw)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		var dyaw := sd.relative.x * 0.012
		if _hero_holder != null and is_instance_valid(_hero_holder):
			_hero_holder.rotation.y += dyaw
		if _hero_pad_rotator != null and is_instance_valid(_hero_pad_rotator):
			_hero_pad_rotator.rotation.y += dyaw
		if _hero_diorama != null and is_instance_valid(_hero_diorama):
			_hero_diorama.apply_swipe_spin(dyaw)


# ---------------------------------------------------------------- TACTICAL CONTROLLER SCREEN
func _build_controls() -> void:
	var screen := _make_screen("controls")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", _gap(10))
	screen.add_child(v)

	# Header with status
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", _gap(14))
	v.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", _gap(2))
	hdr.add_child(title_box)
	title_box.add_child(_label("НАЛАШТУВАННЯ ПУЛЬТА ТА СТІКІВ", 22, VoltThemeScript.TEXT, VoltThemeScript.font_display()))
	title_box.add_child(_label("Канали AETR/TAER, інверсія, калібрування та тумблери", 12, VoltThemeScript.STONE_DIM))

	hdr.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	# Dedicated always-visible Bluetooth status pill in header (click to rescan)
	_bt_status_pill = PanelContainer.new()
	_bt_status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bt_status_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_bt_status_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bt_status_pill.add_theme_stylebox_override("panel", VoltThemeScript.pill_box(
			VoltThemeScript.SURFACE, Color(0.32, 0.68, 1.0, 0.45), _gap(12), _gap(5)))
	var bt_pill_row := HBoxContainer.new()
	bt_pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bt_pill_row.add_theme_constant_override("separation", _gap(6))
	bt_pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bt_status_dot = ColorRect.new()
	_bt_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bt_status_dot.custom_minimum_size = Vector2(7, 7)
	_bt_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bt_status_dot.color = Color(0.45, 0.78, 1.0, 0.95)
	bt_pill_row.add_child(_bt_status_dot)
	_bt_status_label = _label("BT: ПОШУК", 12, Color(0.45, 0.78, 1.0, 0.95), VoltThemeScript.font_mono())
	_bt_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bt_status_label.add_theme_font_size_override("font_size", _fs_small(12))
	bt_pill_row.add_child(_bt_status_label)
	_bt_status_pill.add_child(bt_pill_row)
	_bt_status_pill.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
				or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			_on_bt_scan_pressed()
	)
	hdr.add_child(_bt_status_pill)

	var src_pill := PanelContainer.new()
	_source_status_pill = src_pill
	src_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	src_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	src_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	src_pill.add_theme_stylebox_override("panel", VoltThemeScript.pill_box(
			VoltThemeScript.SURFACE, VoltThemeScript.BORDER, _gap(12), _gap(5)))
	src_pill.gui_input.connect(func(ev: InputEvent):
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) \
				or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			var elrs_btn := get_node_or_null("/root/ElrsWifiInput")
			if elrs_btn != null and elrs_btn.has_method("reconnect_now"):
				elrs_btn.call("reconnect_now")
				_last_elrs_status_key = ""
				_update_status()
	)
	hdr.add_child(src_pill)

	_source_status = _label("ELRS: ПОШУК", 12, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_source_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_source_status.add_theme_font_size_override("font_size", _fs_small(12))
	src_pill.add_child(_source_status)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", _gap(14))
	v.add_child(cols)

	# --- Left Column: 3D RadioMaster TX12 Transmitter + Stick Monitor & Calibration ---
	var left_card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 0.88
	cols.add_child(left_card)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", _gap(6))
	left_card.add_child(left_v)

	left_v.add_child(_label("RC-ПУЛЬТ // MODE 2", 13, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	# RadioMaster TX12 3D Realtime Animated Transmitter (Prominent & Centered)
	var radio_panel := _panel(Color(0.031, 0.031, 0.036, 0.96), VoltThemeScript.BORDER_STRONG, 1, 12)
	radio_panel.custom_minimum_size = Vector2(0, _fs(310))
	radio_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(radio_panel)

	var radio_holder := SubViewportContainer.new()
	radio_holder.stretch = true
	radio_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	radio_panel.add_child(radio_holder)

	var radio_vp := SubViewport.new()
	_radio_viewport = radio_vp
	radio_vp.own_world_3d = true
	radio_vp.transparent_bg = true
	var radio_low_aa := Graphics.is_eco_mode() or _is_real_mobile_hw()
	radio_vp.msaa_3d = Viewport.MSAA_DISABLED if radio_low_aa else Viewport.MSAA_2X
	radio_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if radio_low_aa else Viewport.SCREEN_SPACE_AA_FXAA
	radio_vp.scaling_3d_scale = 0.75 if radio_low_aa else 1.0
	radio_vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if radio_low_aa else Viewport.ANISOTROPY_8X
	radio_vp.use_debanding = true
	radio_vp.handle_input_locally = false
	radio_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	radio_holder.add_child(radio_vp)
	_radio_3d_loaded = false

	# Clean tactical stick telemetry readout (ZERO 2D circular overlays!)
	_stick_readout = _label("ГАЗ: 0%  •  РИСКАННЯ: +0%  •  ТАНГАЖ: +0%  •  КРЕН: +0%",
			12, VoltThemeScript.STONE, VoltThemeScript.font_mono())
	_stick_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left_v.add_child(_stick_readout)

	_calib_hint = _label("Стіки мають досягати 100% у кутах та повертатися в 0%", 12, VoltThemeScript.STONE_DIM)
	_calib_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_calib_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_v.add_child(_calib_hint)

	_calib_btn = _button("КАЛІБРУВАТИ СТІКИ", 42, true)
	_calib_btn.icon = MenuIcons.icon_sliders(VoltThemeScript.TEXT_DARK, 18)
	_calib_btn.add_theme_constant_override("h_separation", _gap(8))
	_calib_btn.pressed.connect(_on_calibrate_pressed)
	left_v.add_child(_calib_btn)

	var bt_help_btn := _button("ПІДКЛЮЧЕННЯ BLUETOOTH / ДОВІДКА", 38, false)
	bt_help_btn.pressed.connect(_open_bt_guide_modal)
	left_v.add_child(bt_help_btn)

	var elrs_help_btn := _button("ДОВІДКА: ПІДКЛЮЧЕННЯ ELRS Wi-Fi", 38, false)
	elrs_help_btn.icon = MenuIcons.icon_wifi(VoltThemeScript.YELLOW, 18)
	elrs_help_btn.add_theme_constant_override("h_separation", _gap(8))
	elrs_help_btn.pressed.connect(_open_elrs_guide_modal)
	left_v.add_child(elrs_help_btn)

	var tuning_v := VBoxContainer.new()
	tuning_v.add_theme_constant_override("separation", _gap(2))
	left_v.add_child(tuning_v)

	var dead_row := HBoxContainer.new()
	var dead_txt := "Deadzone: %d%%" if MenuUI.is_english() else "Мертва зона: %d%%"
	var dead_lbl := _label(dead_txt % int(round(Controls.stick_deadzone * 100.0)),
			11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_ctrl_dead_lbl = dead_lbl
	dead_lbl.custom_minimum_size.x = _fs(118)
	dead_row.add_child(dead_lbl)
	dead_row.add_child(_slider(Controls.stick_deadzone, 0.0, 0.15, 0.01, func(val: float):
		Controls.stick_deadzone = val
		Controls.save_bindings()
		if BluetoothControllerInput != null:
			BluetoothControllerInput.set_deadzone(val)
		dead_lbl.text = ("Deadzone: %d%%" if MenuUI.is_english() else "Мертва зона: %d%%") % int(round(val * 100.0))
	))
	tuning_v.add_child(dead_row)

	var smooth_row := HBoxContainer.new()
	var smooth_txt := "Smoothing: %.2f" if MenuUI.is_english() else "Згладжування: %.2f"
	var smooth_lbl := _label(smooth_txt % Controls.stick_smoothing,
			11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_ctrl_smooth_lbl = smooth_lbl
	smooth_lbl.custom_minimum_size.x = _fs(118)
	smooth_row.add_child(smooth_lbl)
	smooth_row.add_child(_slider(Controls.stick_smoothing, 0.0, 0.35, 0.01, func(val: float):
		Controls.stick_smoothing = val
		Controls.save_bindings()
		smooth_lbl.text = ("Smoothing: %.2f" if MenuUI.is_english() else "Згладжування: %.2f") % val
	))
	tuning_v.add_child(smooth_row)

	# --- Right Column: Channels & Switches Mapping ---
	var right_card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.15
	cols.add_child(right_card)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	right_card.add_child(scroll)

	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", _gap(8))
	scroll.add_child(right_v)

	# Always-visible Bluetooth controller card (hidden only while an active ELRS Wi-Fi stream is driving controls)
	_bt_info_panel = _panel(Color(0.045, 0.062, 0.082, 0.94), Color(0.32, 0.68, 1.0, 0.50), 1, 10)
	_bt_info_panel.visible = true
	right_v.add_child(_bt_info_panel)
	var bt_v := VBoxContainer.new()
	bt_v.add_theme_constant_override("separation", _gap(6))
	_bt_info_panel.add_child(bt_v)
	_bt_info_label = _label("BLUETOOTH: ПОШУК ПУЛЬТА (HID / GCController)", 12, Color(0.45, 0.78, 1.0, 1.0), VoltThemeScript.font_mono())
	_bt_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bt_v.add_child(_bt_info_label)
	_bt_diag_label = _label("Увімкніть BLE Joystick на пульті (або спарювання геймпада) та підключіть у Bluetooth системи — гра підхопить автоматично.", 11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_bt_diag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bt_v.add_child(_bt_diag_label)

	var bt_pair_row := HBoxContainer.new()
	bt_pair_row.add_theme_constant_override("separation", _gap(6))
	bt_v.add_child(bt_pair_row)
	_bt_scan_btn = _button("ПЕРЕВІРИТИ BT", 34)
	_bt_scan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_scan_btn.pressed.connect(_on_bt_scan_pressed)
	bt_pair_row.add_child(_bt_scan_btn)
	if OS.get_name() == "Windows" or OS.get_name() == "macOS":
		var bt_os_btn := _button("ВІДКРИТИ BLUETOOTH", 34)
		bt_os_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt_os_btn.pressed.connect(func():
			if BluetoothControllerInput != null:
				BluetoothControllerInput.open_system_bluetooth_settings()
		)
		bt_pair_row.add_child(bt_os_btn)
	var bt_guide_small := _button("ІНСТРУКЦІЯ BT", 34)
	bt_guide_small.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bt_guide_small.pressed.connect(_open_bt_guide_modal)
	bt_pair_row.add_child(bt_guide_small)

	_bt_connected_row = HBoxContainer.new()
	_bt_connected_row.add_theme_constant_override("separation", _gap(6))
	_bt_connected_row.visible = false
	bt_v.add_child(_bt_connected_row)
	_bt_throttle_mode_btn = _button("ГАЗ: АВТО", 34)
	_bt_throttle_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bt_throttle_mode_btn.pressed.connect(_on_bt_cycle_throttle_mode)
	_bt_connected_row.add_child(_bt_throttle_mode_btn)
	var bt_pad_btn := _button("BT ГЕЙМПАД", 34)
	bt_pad_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bt_pad_btn.pressed.connect(func():
		if BluetoothControllerInput != null:
			BluetoothControllerInput.apply_gamepad_preset(true)
			_controls_ui_mode = ""
			_sync_controls_mode_ui()
	)
	_bt_connected_row.add_child(bt_pad_btn)
	var bt_rc_btn := _button("RC AETR", 34)
	bt_rc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bt_rc_btn.pressed.connect(func():
		if BluetoothControllerInput != null:
			BluetoothControllerInput.apply_fpv_aetr_preset(true)
			_controls_ui_mode = ""
			_sync_controls_mode_ui()
	)
	_bt_connected_row.add_child(bt_rc_btn)

	right_v.add_child(_label("ОСНОВНІ КАНАЛИ СТІКІВ", 14, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	right_v.add_child(_build_stick_row("roll", "КРЕН (ROLL)", 0))
	right_v.add_child(_build_stick_row("pitch", "ТАНГАЖ (PITCH)", 1))
	right_v.add_child(_build_stick_row("throttle", "ГАЗ (THROTTLE)", 2))
	right_v.add_child(_build_stick_row("yaw", "РИСКАННЯ (YAW)", 3))

	right_v.add_child(_spacer(_gap(4)))
	right_v.add_child(_label("БОЙОВІ ФУНКЦІЇ, СКИД ТА ПІДРИВ", 13, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	right_v.add_child(_build_switch_row("arm", "АРМУВАННЯ ДВИГУНІВ (ARM)", 4, true))
	right_v.add_child(_build_switch_row("deploy_payload", "СКИД БОЄПРИПАСУ (DROP)", 5, false))
	right_v.add_child(_build_switch_row("activate_payload", "ПІДРИВ ДРОНА / БЧ (DETONATE)", 6, false))
	right_v.add_child(_build_switch_row("fire_weapon", "СТРІЛЬБА / ВОГОНЬ (FIRE)", -1, false))

	right_v.add_child(_spacer(_gap(4)))
	right_v.add_child(_label("РЕЖИМИ ПОЛЬОТУ ТА АСИСТЕНТИ", 13, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	right_v.add_child(_build_switch_row("cycle_flight_modes", "ЦИКЛ РЕЖИМІВ (CYCLE MODES)", 7, false))
	right_v.add_child(_build_switch_row("mode_turtle", "РЕЖИМ TURTLE (ПЕРЕВЕРТАННЯ)", 8, false))
	right_v.add_child(_build_switch_row("mode_angle", "РЕЖИМ ANGLE (СТАБІЛІЗАЦІЯ)", 9, false))
	right_v.add_child(_build_switch_row("mode_horizon", "РЕЖИМ HORIZON (ГОРИЗОНТ+АКРО)", 10, false))
	right_v.add_child(_build_switch_row("altitude_hold", "УТРИМАННЯ ВИСОТИ (ASSIST)", 11, false))

	right_v.add_child(_spacer(_gap(4)))
	right_v.add_child(_label("СИСТЕМНІ ТА ОПТИЧНІ ТУМБЛЕРИ", 13, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	right_v.add_child(_build_switch_row("cycle_video_mode", "ВІДЕО / ПНБ / ТЕПЛОВІЗОР", 12, false))
	right_v.add_child(_build_switch_row("respawn", "ШВИДКИЙ РЕСПАВН (RESPAWN)", 13, false))
	right_v.add_child(_build_switch_row("toggle_weather", "ЗМІНА ПОГОДИ / ВІТЕР", 14, false))
	right_v.add_child(_build_switch_row("pause_menu", "МЕНЮ ПАУЗИ (PAUSE)", 15, false))
	right_v.add_child(_build_switch_row("toggle_osd", "ПЕРЕМИКАННЯ OSD (HUD)", -1, false))


func _build_stick_row(stick_name: String, label_txt: String, default_ch: int) -> Control:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap(10))
	row.custom_minimum_size.y = _fs(48)

	var lbl := _label(label_txt, 15, VoltThemeScript.TEXT, VoltThemeScript.font_ui_bold())
	lbl.custom_minimum_size.x = _fs(180)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(_fs(110), _fs(42))
	_style_option_button(opt)
	for i in range(16):
		opt.add_item("CH %d" % [i + 1], i)
	var cur_ch: int = int(elrs.get_stick_channel(stick_name)) if elrs != null else default_ch
	opt.selected = cur_ch
	opt.item_selected.connect(func(idx: int):
		if _controls_uses_bt():
			BluetoothControllerInput.set_stick_axis(stick_name, idx, true)
			_sync_bt_stick_rows()
			return
		if elrs != null:
			elrs.set_stick_channel(stick_name, idx)
	)
	_channel_options[stick_name] = opt
	row.add_child(opt)

	var auto_b := _button("АВТО", 42)
	auto_b.custom_minimum_size.x = _fs(80)
	auto_b.pressed.connect(_start_auto_detect.bind(stick_name, auto_b))
	_auto_detect_buttons[stick_name] = auto_b
	row.add_child(auto_b)

	var inv_b := _button("ІНВЕРТ", 42)
	inv_b.custom_minimum_size.x = _fs(92)
	var is_inv: bool = bool(elrs.is_stick_inverted(stick_name)) if elrs != null else false
	_update_invert_style(inv_b, is_inv)
	inv_b.pressed.connect(func():
		if _controls_uses_bt():
			var bt_inv: bool = not BluetoothControllerInput.is_stick_inverted(stick_name)
			BluetoothControllerInput.set_stick_invert(stick_name, bt_inv, true)
			_update_invert_style(inv_b, bt_inv)
			return
		if elrs != null:
			var now_inv: bool = not bool(elrs.is_stick_inverted(stick_name))
			elrs.set_stick_invert(stick_name, now_inv)
			_update_invert_style(inv_b, now_inv)
	)
	_invert_buttons[stick_name] = inv_b
	row.add_child(inv_b)

	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = _fs(18)
	bar.min_value = -1.0 if stick_name != "throttle" else 0.0
	bar.max_value = 1.0
	bar.value = 0.0
	bar.show_percentage = false
	_style_progress_bar(bar)
	_channel_bars[stick_name] = bar
	row.add_child(bar)

	return row


func _build_switch_row(action_name: String, label_txt: String, default_ch: int, is_arm: bool) -> Control:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _gap(10))
	row.custom_minimum_size.y = _fs(48)

	var lbl := _label(label_txt, 14, VoltThemeScript.TEXT, VoltThemeScript.font_ui_bold())
	lbl.custom_minimum_size.x = _fs(240)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(_fs(150), _fs(42))
	_style_option_button(opt)
	# Godot treats an explicit id of -1 as "assign automatically" (0), so use
	# a separate sentinel for the disabled row.  Otherwise "ВИМК." would pass
	# channel 0 and the guard below would refuse to disable the action.
	opt.add_item("ВИМК. (-)", ACTION_DISABLED_ID)
	# Only CH5-CH16 are AUX switches.  CH1-CH4 are the sticks: putting an
	# action there makes it fire while the pilot is only flying.
	for i in range(4, 16):
		var tag := " (AUX%d)" % [i - 3]
		opt.add_item("CH %d%s" % [i + 1, tag], i)
	var cur_ch: int = int(elrs.get_action_channel(action_name)) if elrs != null else default_ch
	if cur_ch >= 0 and cur_ch < 16:
		for item_idx in range(opt.item_count):
			if opt.get_item_id(item_idx) == cur_ch:
				opt.selected = item_idx
				break
	else:
		opt.selected = 0
	opt.item_selected.connect(func(idx: int):
		if _controls_uses_bt():
			var item_id: int = opt.get_item_id(idx)
			if item_id == ACTION_DISABLED_ID:
				BluetoothControllerInput.clear_action_binding(action_name, true)
			elif item_id >= BT_BIND_BTN_BASE_ID and item_id < BT_BIND_BTN_BASE_ID + 64:
				BluetoothControllerInput.bind_action_button(action_name, item_id - BT_BIND_BTN_BASE_ID, "", true, false)
			elif item_id >= 0 and item_id < BluetoothControllerInput.AXIS_COUNT:
				BluetoothControllerInput.bind_action_axis(action_name, item_id,
						BluetoothControllerInput.DEFAULT_SWITCH_HIGH,
						BluetoothControllerInput.DEFAULT_SWITCH_LOW, false, "", true)
			_sync_bt_action_options()
			return
		if elrs != null:
			var target_ch: int = opt.get_item_id(idx)
			if target_ch == ACTION_DISABLED_ID:
				target_ch = -1
			elrs.set_action_channel(action_name, target_ch)
			# A bind can move ARM to another free AUX channel; update every
			# row so the screen never shows a stale switch.
			_refresh_action_options()
	)
	_action_options[action_name] = opt
	row.add_child(opt)

	var auto_b := _button("АВТО", 42)
	auto_b.custom_minimum_size.x = _fs(80)
	auto_b.pressed.connect(_start_auto_detect.bind(action_name, auto_b))
	_auto_detect_buttons[action_name] = auto_b
	row.add_child(auto_b)

	if is_arm:
		_arm_status_panel = _panel(VoltThemeScript.SURFACE_2, VoltThemeScript.BORDER_STRONG, 1, 8)
		_arm_status_panel.custom_minimum_size = Vector2(_fs(110), _fs(34))
		_arm_status_label = _label("ДИЗАРМ", 11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		_arm_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_arm_status_panel.add_child(_arm_status_label)
		row.add_child(_arm_status_panel)
	else:
		var st_panel := _panel(VoltThemeScript.SURFACE_2, VoltThemeScript.BORDER, 1, 8)
		st_panel.custom_minimum_size = Vector2(_fs(56), _fs(34))
		var st_lbl := _label("OFF", 11, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st_panel.add_child(st_lbl)
		row.add_child(st_panel)
		_switch_status_labels[action_name] = st_lbl

	return row


func _refresh_action_options() -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return
	for action in _action_options.keys():
		var opt: OptionButton = _action_options[action]
		if opt == null or not is_instance_valid(opt):
			continue
		var ch := int(elrs.get_action_channel(action))
		var selected_idx := 0
		for item_idx in range(opt.item_count):
			if opt.get_item_id(item_idx) == ch:
				selected_idx = item_idx
				break
		opt.selected = selected_idx


func _update_invert_style(btn: Button, is_inv: bool) -> void:
	VoltThemeScript.apply_button_variant(btn, "active_soft" if is_inv else "secondary", 8)


func _on_bt_controller_changed(_active: bool) -> void:
	_last_elrs_status_key = ""
	_controls_ui_mode = ""
	_update_status()
	if _current == "controls":
		_sync_controls_mode_ui()


func _on_bt_status_changed(_text: String) -> void:
	_last_elrs_status_key = ""
	_update_status()
	if _current == "controls":
		_refresh_bt_info_banner()


func _is_elrs_stream_live() -> bool:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return false
	return bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active") \
			else (elrs.get("valid") == true)


func _controls_uses_bt() -> bool:
	return not _is_elrs_stream_live() \
			and BluetoothControllerInput != null and BluetoothControllerInput.is_active()


func _on_bt_cycle_throttle_mode() -> void:
	if BluetoothControllerInput == null:
		return
	var cur := BluetoothControllerInput.throttle_mode
	if cur == "auto":
		BluetoothControllerInput.set_throttle_range_preset("fpv_bipolar", true)
	elif cur == "fpv_full" and float((BluetoothControllerInput.stick_config.get("throttle", {}) as Dictionary).get("min", -1.0)) < -0.2:
		BluetoothControllerInput.set_throttle_range_preset("fpv_unipolar", true)
	elif cur == "fpv_full":
		BluetoothControllerInput.set_throttle_range_preset("gamepad_centered", true)
	else:
		BluetoothControllerInput.set_throttle_mode("auto", true)
	_refresh_bt_info_banner()


func _on_bt_scan_pressed() -> void:
	if BluetoothControllerInput == null:
		return
	var found := BluetoothControllerInput.scan_now()
	_last_elrs_status_key = ""
	_controls_ui_mode = ""
	_update_status()
	_sync_controls_mode_ui()
	if _calib_hint != null and is_instance_valid(_calib_hint):
		var is_en := MenuUI.is_english()
		if found:
			_calib_hint.text = ("Bluetooth connected: %s" if is_en else "Bluetooth підключено: %s") % BluetoothControllerInput.device_name
		else:
			_calib_hint.text = ("No active Bluetooth controller found. Pair & connect it in system Bluetooth settings (or enable BLE Joystick on your radio)." if is_en \
					else "Активний Bluetooth-пульт не знайдено. Увімкніть BLE Joystick на пульті й натисніть «Підключити» в Bluetooth системи.")


func _refresh_bt_info_banner() -> void:
	var elrs_live := _is_elrs_stream_live()
	var use_bt := _controls_uses_bt()
	if _bt_info_panel != null and is_instance_valid(_bt_info_panel):
		_bt_info_panel.visible = not elrs_live
	if elrs_live:
		return
	var is_en := MenuUI.is_english()
	if _bt_connected_row != null and is_instance_valid(_bt_connected_row):
		_bt_connected_row.visible = use_bt
	var want_style := "connected" if use_bt else "waiting"
	if use_bt:
		if _bt_panel_style_state != want_style and _bt_info_panel != null and is_instance_valid(_bt_info_panel):
			_bt_panel_style_state = want_style
			var ok_sb := StyleBoxFlat.new()
			ok_sb.bg_color = Color(0.055, 0.085, 0.068, 0.94)
			ok_sb.border_color = Color(0.298, 0.851, 0.541, 0.55)
			ok_sb.set_border_width_all(1)
			ok_sb.set_corner_radius_all(10)
			ok_sb.content_margin_left = _gap(10)
			ok_sb.content_margin_right = _gap(10)
			ok_sb.content_margin_top = _gap(8)
			ok_sb.content_margin_bottom = _gap(8)
			_bt_info_panel.add_theme_stylebox_override("panel", ok_sb)
		if _bt_info_label != null and is_instance_valid(_bt_info_label):
			var mode_tag := ("GAMEPAD" if BluetoothControllerInput.is_throttle_centered() else "FPV FULL") \
					if is_en else ("ГЕЙМПАД" if BluetoothControllerInput.is_throttle_centered() else "FPV ПОВНИЙ")
			var next_lbl := ("BLUETOOTH: %s · %s" % [BluetoothControllerInput.device_name, mode_tag])
			if _bt_info_label.text != next_lbl:
				_bt_info_label.text = next_lbl
				_bt_info_label.add_theme_color_override("font_color", VoltThemeScript.GOOD)
		if _bt_diag_label != null and is_instance_valid(_bt_diag_label):
			var next_diag := BluetoothControllerInput.get_live_diagnostic_text(is_en)
			if _bt_diag_label.text != next_diag:
				_bt_diag_label.text = next_diag
	else:
		if _bt_panel_style_state != want_style and _bt_info_panel != null and is_instance_valid(_bt_info_panel):
			_bt_panel_style_state = want_style
			var wait_sb := StyleBoxFlat.new()
			wait_sb.bg_color = Color(0.045, 0.062, 0.082, 0.94)
			wait_sb.border_color = Color(0.32, 0.68, 1.0, 0.50)
			wait_sb.set_border_width_all(1)
			wait_sb.set_corner_radius_all(10)
			wait_sb.content_margin_left = _gap(10)
			wait_sb.content_margin_right = _gap(10)
			wait_sb.content_margin_top = _gap(8)
			wait_sb.content_margin_bottom = _gap(8)
			_bt_info_panel.add_theme_stylebox_override("panel", wait_sb)
		if _bt_info_label != null and is_instance_valid(_bt_info_label):
			var wait_lbl := "BLUETOOTH: WAITING FOR CONTROLLER (HID / GCController)" if is_en \
					else "BLUETOOTH: ОЧІКУВАННЯ ПУЛЬТА (HID / GCController)"
			if _bt_info_label.text != wait_lbl:
				_bt_info_label.text = wait_lbl
				_bt_info_label.add_theme_color_override("font_color", Color(0.45, 0.78, 1.0, 1.0))
		if _bt_diag_label != null and is_instance_valid(_bt_diag_label):
			var wait_diag := ""
			if OS.get_name() == "iOS":
				wait_diag = "Pair your controller in iPhone Settings → Bluetooth; the game detects it automatically." if is_en \
						else "Підключіть пульт / геймпад у Налаштуваннях iPhone → Bluetooth — гра підхопить автоматично."
			else:
				wait_diag = "Enable BLE Joystick on your RC radio (or gamepad pairing) and connect in system Bluetooth settings." if is_en \
						else "Увімкніть BLE Joystick на пульті (або спарювання геймпада) і підключіть у Bluetooth Windows — гра підхопить автоматично."
			if _bt_diag_label.text != wait_diag:
				_bt_diag_label.text = wait_diag
	if use_bt and _bt_throttle_mode_btn != null and is_instance_valid(_bt_throttle_mode_btn):
		var tm := BluetoothControllerInput.throttle_mode
		var t_cfg: Dictionary = BluetoothControllerInput.stick_config.get("throttle", {})
		if tm == "fpv_full" and float(t_cfg.get("min", -1.0)) >= -0.05:
			_bt_throttle_mode_btn.text = "THR: FPV 0..+1" if is_en else "ГАЗ: FPV 0..+1"
		elif tm == "fpv_full":
			_bt_throttle_mode_btn.text = "THR: FPV -1..+1" if is_en else "ГАЗ: FPV -1..+1"
		elif tm == "gamepad_centered":
			_bt_throttle_mode_btn.text = "THR: GAMEPAD" if is_en else "ГАЗ: ГЕЙМПАД"
		else:
			_bt_throttle_mode_btn.text = "THR: AUTO" if is_en else "ГАЗ: АВТО"


func _sync_bt_stick_rows() -> void:
	if BluetoothControllerInput == null:
		return
	var is_en := MenuUI.is_english()
	for stick_name in ["roll", "pitch", "throttle", "yaw"]:
		var opt: OptionButton = _channel_options.get(stick_name) as OptionButton
		if opt != null and is_instance_valid(opt):
			opt.clear()
			for i in range(BluetoothControllerInput.AXIS_COUNT):
				opt.add_item(BluetoothControllerInput.axis_short_name(i, is_en), i)
			var ax := BluetoothControllerInput.get_stick_axis(stick_name)
			if ax >= 0 and ax < opt.item_count:
				opt.selected = ax
		var inv_b: Button = _invert_buttons.get(stick_name) as Button
		if inv_b != null and is_instance_valid(inv_b):
			_update_invert_style(inv_b, BluetoothControllerInput.is_stick_inverted(stick_name))


func _sync_bt_action_options() -> void:
	if BluetoothControllerInput == null:
		return
	var is_en := MenuUI.is_english()
	for action in _action_options.keys():
		var opt: OptionButton = _action_options[action] as OptionButton
		if opt == null or not is_instance_valid(opt):
			continue
		opt.clear()
		opt.add_item("OFF (-)" if is_en else "ВИМК. (-)", ACTION_DISABLED_ID)
		var b := BluetoothControllerInput.get_action_binding(action)
		var btype := String(b.get("type", "none"))
		var bidx := int(b.get("index", -1))
		var selected_idx := 0
		if btype == "button" and bidx >= 0 and bidx >= 16:
			opt.add_item(BluetoothControllerInput.describe_action_binding(action, is_en), BT_BIND_CURRENT_ID)
			selected_idx = opt.item_count - 1
		for ax in range(BluetoothControllerInput.AXIS_COUNT):
			if BluetoothControllerInput.is_stick_axis(ax):
				continue
			opt.add_item(BluetoothControllerInput.axis_short_name(ax, is_en), ax)
			if btype == "axis" and bidx == ax:
				selected_idx = opt.item_count - 1
		for btn_idx in range(16):
			opt.add_item("BTN %s" % BluetoothControllerInput.button_short_name(btn_idx), BT_BIND_BTN_BASE_ID + btn_idx)
			if btype == "button" and bidx == btn_idx:
				selected_idx = opt.item_count - 1
		opt.selected = selected_idx


func _sync_elrs_stick_and_action_rows() -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	for stick_name in ["roll", "pitch", "throttle", "yaw"]:
		var opt: OptionButton = _channel_options.get(stick_name) as OptionButton
		if opt != null and is_instance_valid(opt):
			opt.clear()
			for i in range(16):
				opt.add_item("CH %d" % [i + 1], i)
			if elrs != null:
				opt.selected = clampi(int(elrs.get_stick_channel(stick_name)), 0, 15)
		var inv_b: Button = _invert_buttons.get(stick_name) as Button
		if inv_b != null and is_instance_valid(inv_b) and elrs != null:
			_update_invert_style(inv_b, bool(elrs.is_stick_inverted(stick_name)))
	for action in _action_options.keys():
		var opt: OptionButton = _action_options[action] as OptionButton
		if opt == null or not is_instance_valid(opt):
			continue
		opt.clear()
		opt.add_item("ВИМК. (-)", ACTION_DISABLED_ID)
		for i in range(4, 16):
			opt.add_item("CH %d (AUX%d)" % [i + 1, i - 3], i)
	_refresh_action_options()


func _sync_controls_mode_ui() -> void:
	var use_bt := _controls_uses_bt()
	var want_mode := ("bt:" + BluetoothControllerInput.profile_key) if use_bt else "elrs"
	_refresh_bt_info_banner()
	if want_mode == _controls_ui_mode:
		return
	_controls_ui_mode = want_mode
	if use_bt:
		_sync_bt_stick_rows()
		_sync_bt_action_options()
	else:
		_sync_elrs_stick_and_action_rows()


func _start_auto_detect(target: String, btn: Button) -> void:
	if _controls_uses_bt():
		if _auto_target == target:
			_auto_target = ""
			BluetoothControllerInput.set_capture_mode(false)
			btn.text = "АВТО"
			VoltThemeScript.apply_button_variant(btn, "secondary", 8)
			return
		# Reset any previous auto-detect button text.
		if not _auto_target.is_empty() and _auto_detect_buttons.has(_auto_target):
			var prev_b: Button = _auto_detect_buttons[_auto_target] as Button
			if prev_b != null and is_instance_valid(prev_b):
				prev_b.text = "АВТО"
				VoltThemeScript.apply_button_variant(prev_b, "secondary", 8)
		_auto_target = target
		btn.text = "РУХ..."
		VoltThemeScript.apply_button_variant(btn, "active_soft", 8)
		BluetoothControllerInput.set_capture_mode(true)
		BluetoothControllerInput.capture_baseline()
		if _calib_hint != null:
			if target in ["roll", "pitch", "throttle", "yaw"]:
				_calib_hint.text = "Порухайте стік на Bluetooth-пульті для призначення осі…"
			else:
				_calib_hint.text = "Натисніть кнопку або перемкніть тумблер на Bluetooth-пульті…"
		return
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	var elrs_live: bool = elrs != null and (
			bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active")
			else (elrs.get("valid") == true))
	if not elrs_live:
		if _calib_hint != null:
			_calib_hint.text = "Підключіть Bluetooth-пульт або ELRS Wi-Fi перед призначенням!"
		return
	_auto_target = target
	btn.text = "РУХ..."
	VoltThemeScript.apply_button_variant(btn, "active_soft", 8)
	elrs.capture_baseline()


func _process_controls_screen() -> void:
	_sync_controls_mode_ui()
	if _controls_uses_bt():
		_process_controls_screen_bt()
		return
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs == null:
		return
	var elrs_live: bool = bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active") \
			else (elrs.get("valid") == true)

	# Handle Auto-Detect movement
	if not _auto_target.is_empty() and elrs_live:
		var is_aux: bool = not (_auto_target in ["roll", "pitch", "throttle", "yaw"])
		var moved_ch: int = int(elrs.detect_moved_channel(3800.0, is_aux))
		if moved_ch >= 0:
			if _auto_target in ["roll", "pitch", "throttle", "yaw"]:
				elrs.set_stick_channel(_auto_target, moved_ch)
				if _channel_options.has(_auto_target):
					var opt: OptionButton = _channel_options[_auto_target] as OptionButton
					if opt != null and is_instance_valid(opt):
						opt.selected = moved_ch
			else:
				elrs.set_action_channel(_auto_target, moved_ch)
				_refresh_action_options()
			if _auto_detect_buttons.has(_auto_target):
				var b: Button = _auto_detect_buttons[_auto_target] as Button
				if b != null and is_instance_valid(b):
					b.text = "АВТО"
					VoltThemeScript.apply_button_variant(b, "secondary", 8)
			_auto_target = ""

	# Update ARM Status Badge in real-time
	if _arm_status_label != null and is_instance_valid(_arm_status_label):
		var arm_ch := int(elrs.get_action_channel("arm"))
		if arm_ch >= 0 and arm_ch < elrs.channels.size():
			var is_armed: bool = elrs_live and _switch_level(float(elrs.channels[arm_ch]), _arm_status_label.text.begins_with("АРМОВАНО"))
			if is_armed:
				_arm_status_label.text = "АРМОВАНО"
				_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.GOOD)
			else:
				_arm_status_label.text = "ДИЗАРМ (OFF)"
				_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		else:
			_arm_status_label.text = "ВИМКНЕНО"
			_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)

	# Update AUX Switches Live Indicator Pills
	for act in _switch_status_labels.keys():
		var ch: int = int(elrs.get_action_channel(act))
		var lbl: Label = _switch_status_labels[act] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		if ch >= 0 and ch < elrs.channels.size():
			var is_on: bool = elrs_live and _switch_level(float(elrs.channels[ch]), lbl.text == "ON")
			if is_on:
				lbl.text = "ON"
				lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
			else:
				lbl.text = "OFF"
				lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		else:
			lbl.text = "-"
			lbl.add_theme_color_override("font_color", VoltThemeScript.MUTED)

	# Update Live Signal Bars
	for key in _channel_bars.keys():
		var b: ProgressBar = _channel_bars[key] as ProgressBar
		if b == null or not is_instance_valid(b):
			continue
		if elrs_live:
			match key:
				"roll": b.value = elrs.roll()
				"pitch": b.value = elrs.pitch()
				"throttle": b.value = elrs.throttle()
				"yaw": b.value = elrs.yaw()
		else:
			b.value = 0.0

	# Live Calibration recording in Step 1.  Samples are taken in the SAME space the
	# flight code calibrates (after inversion/deadband), otherwise inverted axes
	# would be calibrated backwards.
	if _calib_step == 1 and elrs_live:
		for stick_name in ["roll", "pitch", "throttle", "yaw"]:
			var norm := _calib_sample(elrs, stick_name)
			_calib_mins[stick_name] = minf(float(_calib_mins.get(stick_name, norm)), norm)
			_calib_maxs[stick_name] = maxf(float(_calib_maxs.get(stick_name, norm)), norm)


func _process_controls_screen_bt() -> void:
	var bt := BluetoothControllerInput
	if bt == null or not bt.is_active():
		return

	# Auto-detect stick axis or button/AUX switch on Bluetooth controller
	if not _auto_target.is_empty():
		var captured := false
		if _auto_target in ["roll", "pitch", "throttle", "yaw"]:
			var moved_ax := bt.detect_moved_axis(0.35, false)
			if moved_ax >= 0:
				bt.set_stick_axis(_auto_target, moved_ax, true)
				_sync_bt_stick_rows()
				_sync_bt_action_options()
				captured = true
		else:
			var hit := bt.detect_action_input(0.28)
			if not hit.is_empty():
				var htype := String(hit.get("type", ""))
				var hidx := int(hit.get("index", -1))
				if htype == "button" and hidx >= 0:
					bt.bind_action_button(_auto_target, hidx, "", true, bool(hit.get("invert", false)))
					captured = true
				elif htype == "axis" and hidx >= 0:
					captured = bt.bind_action_axis_from_delta(
							_auto_target, hidx, float(hit.get("baseline", 0.0)),
							float(hit.get("value", 0.0)), true)
				if captured:
					_sync_bt_action_options()
		if captured:
			bt.set_capture_mode(false)
			if _auto_detect_buttons.has(_auto_target):
				var b: Button = _auto_detect_buttons[_auto_target] as Button
				if b != null and is_instance_valid(b):
					b.text = "АВТО"
					VoltThemeScript.apply_button_variant(b, "secondary", 8)
			if _calib_hint != null:
				_calib_hint.text = "Призначено для Bluetooth-пульта і збережено!"
			_auto_target = ""

	# Update ARM Status Badge in real-time
	if _arm_status_label != null and is_instance_valid(_arm_status_label):
		var arm_bind := bt.get_action_binding("arm")
		if String(arm_bind.get("type", "none")) != "none":
			var is_armed := bt.is_action_active("arm")
			if is_armed:
				_arm_status_label.text = "АРМОВАНО"
				_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.GOOD)
			else:
				_arm_status_label.text = "ДИЗАРМ (OFF)"
				_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		else:
			_arm_status_label.text = "ВИМКНЕНО"
			_arm_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)

	# Update AUX Switches / Buttons Live Indicator Pills
	for act in _switch_status_labels.keys():
		var lbl: Label = _switch_status_labels[act] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var ab := bt.get_action_binding(act)
		if String(ab.get("type", "none")) != "none":
			if bt.is_action_active(act):
				lbl.text = "ON"
				lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
			else:
				lbl.text = "OFF"
				lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		else:
			lbl.text = "-"
			lbl.add_theme_color_override("font_color", VoltThemeScript.MUTED)

	# Update Live Stick Signal Bars
	for key in _channel_bars.keys():
		var bar: ProgressBar = _channel_bars[key] as ProgressBar
		if bar == null or not is_instance_valid(bar):
			continue
		match key:
			"roll": bar.value = bt.roll()
			"pitch": bar.value = bt.pitch()
			"throttle": bar.value = clampf((bt.throttle_signed(false) + 1.0) * 0.5, 0.0, 1.0)
			"yaw": bar.value = bt.yaw()

	if _bt_diag_label != null and is_instance_valid(_bt_diag_label):
		var next_diag := bt.get_live_diagnostic_text(MenuUI.is_english())
		if _bt_diag_label.text != next_diag:
			_bt_diag_label.text = next_diag

	# Live Calibration recording in Step 1 (raw Bluetooth joypad axis space)
	if _calib_step == 1:
		for stick_name in ["roll", "pitch", "throttle", "yaw"]:
			var raw_v := bt.raw_stick_axis(stick_name)
			_calib_mins[stick_name] = minf(float(_calib_mins.get(stick_name, raw_v)), raw_v)
			_calib_maxs[stick_name] = maxf(float(_calib_maxs.get(stick_name, raw_v)), raw_v)


func _switch_level(raw: float, prev_on: bool) -> bool:
	# Same hysteresis as ElrsWifiInput so the menu badge matches real behaviour.
	if raw > 18000.0:
		return true
	if raw < 14000.0:
		return false
	return prev_on


func _calib_sample(elrs: Node, stick_name: String) -> float:
	match stick_name:
		"roll": return float(elrs.roll())
		"pitch": return float(elrs.pitch())
		"yaw": return float(elrs.yaw())
		"throttle": return float(elrs.throttle()) * 2.0 - 1.0
	return 0.0


func _on_calibrate_pressed() -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	var mobile := get_node_or_null("/root/MobileInput")
	var elrs_valid: bool = elrs != null and (
			bool(elrs.call("is_stream_active")) if elrs.has_method("is_stream_active")
			else (elrs.get("valid") == true))
	var bt_valid: bool = not elrs_valid and BluetoothControllerInput != null and BluetoothControllerInput.is_active()
	var joy_valid: bool = bt_valid or Controls.active_device >= 0 or Input.get_connected_joypads().size() > 0
	if not elrs_valid and not joy_valid and not DisplayServer.is_touchscreen_available():
		_calib_step = 0
		_calib_btn.text = "КАЛІБРУВАТИ СТІКИ"
		if _calib_hint != null:
			_calib_hint.text = "Підключіть пульт (Bluetooth, USB або ELRS Wi-Fi), щоб відкалібрувати стіки!"
		return
	if _calib_step == 0:
		_calib_step = 1
		_calib_mins.clear()
		_calib_maxs.clear()
		_calib_btn.text = "ДАЛІ: ВІДПУСТІТЬ СТІКИ"
		if _calib_hint != null:
			_calib_hint.text = "КРОК 1: Покрутіть обидва стіки пульта до крайніх положень по колу!"
	elif _calib_step == 1:
		_calib_step = 2
		_calib_btn.text = "ГОТОВО: ЗБЕРЕГТИ"
		if _calib_hint != null:
			_calib_hint.text = "КРОК 2: Відпустіть стіки по центру (газ у нуль для FPV-пульта) і натисніть Зберегти."
	elif _calib_step == 2:
		var saved := 0
		var failed: Array[String] = []
		if bt_valid:
			for stick_name in ["roll", "pitch", "throttle", "yaw"]:
				var center := BluetoothControllerInput.raw_stick_axis(stick_name)
				var lo: float = float(_calib_mins.get(stick_name, -1.0))
				var hi: float = float(_calib_maxs.get(stick_name, 1.0))
				if absf(hi - lo) < 0.20:
					failed.append(stick_name)
					continue
				# Preserve existing axis polarity (e.g. gamepad Left Y where down > up).
				var cur_cfg: Dictionary = BluetoothControllerInput.stick_config.get(stick_name, {})
				var was_reversed := float(cur_cfg.get("min", -1.0)) > float(cur_cfg.get("max", 1.0))
				var neg_end := hi if was_reversed else lo
				var pos_end := lo if was_reversed else hi
				if BluetoothControllerInput.set_stick_calibration(stick_name, neg_end, pos_end, center, -1, false):
					saved += 1
			if saved > 0:
				BluetoothControllerInput.save_profile()
				_refresh_bt_info_banner()
		elif elrs_valid and mobile != null:
			for stick_name in ["roll", "pitch", "throttle", "yaw"]:
				var center := _calib_sample(elrs, stick_name)
				var lo: float = float(_calib_mins.get(stick_name, -1.0))
				var hi: float = float(_calib_maxs.get(stick_name, 1.0))
				if absf(hi - lo) < 0.20:
					failed.append(stick_name)
					continue
				mobile.call("set_calibration", "elrs", stick_name, lo, hi, center)
				saved += 1
			if saved > 0:
				mobile.call("save_calibration")
				if elrs.has_method("save_settings"):
					elrs.save_settings()
		if joy_valid and not bt_valid:
			for stick_name in ["roll", "pitch", "throttle", "yaw"]:
				var b: Dictionary = Controls.stick_bindings.get(stick_name, {})
				if not b.is_empty():
					var axis: int = int(b["axis"])
					var lo: float = float(_calib_mins.get(stick_name, -1.0))
					var hi: float = float(_calib_maxs.get(stick_name, 1.0))
					var center := _calib_sample(elrs, stick_name)
					Controls.apply_stick_calibrated(stick_name, axis, lo, hi, center)
					saved += 1
			Controls.save_bindings()
		_calib_step = 0
		_calib_btn.text = "КАЛІБРУВАТИ СТІКИ"
		if _calib_hint != null:
			if failed.is_empty() and saved > 0:
				_calib_hint.text = "Калібрування збережено! Діапазони та центри оновлено."
			elif saved > 0:
				_calib_hint.text = "Збережено. Не рухались: %s." % ", ".join(failed)
			else:
				_calib_hint.text = "Калібрування завершено та збережено для активного пульта."


# ---------------------------------------------------------------- RATES SCREEN
func _load_profiles() -> void:
	var gs := get_node_or_null("/root/GameSettings")
	var stored := {}
	if gs != null:
		var hud: Dictionary = gs.get("hud_config")
		stored = hud.get("mobile_rate_profiles", {})
		if not (stored is Dictionary):
			stored = {}
	_rate_profiles = stored.duplicate(true)
	for default_tab in ["radio", "touch"]:
		var base: Dictionary = gs.default_mobile_rate_profile(default_tab) if gs != null \
				else {"rate_type": 0, "rate_roll": 667, "rate_pitch": 667, "rate_yaw": 667,
				"rc_rate_roll": 1.0, "rc_rate_pitch": 1.0, "rc_rate_yaw": 1.0,
				"super_rate_roll": 0.7, "super_rate_pitch": 0.7, "super_rate_yaw": 0.7,
				"expo_roll": 0.2, "expo_pitch": 0.2, "expo_yaw": 0.2}
		var saved_tab: Variant = _rate_profiles.get(default_tab, {})
		if saved_tab is Dictionary:
			for key in saved_tab:
				base[key] = saved_tab[key]
		_rate_profiles[default_tab] = base
	if QuadSettings.custom_rates:
		# Mirror QuadSettings back into the profile that owns the mirror only.
		# Mirroring into "radio" unconditionally let a touch flight rewrite the
		# radio tab (and vice versa); legacy desktop customs still land on radio.
		var src := ""
		if gs != null:
			src = str(gs.mobile_rate_source())
		var mirror_tab := src if (src == "radio" or src == "touch") else "radio"
		if _rate_profiles.has(mirror_tab):
			_rate_profiles[mirror_tab]["rate_roll"] = QuadSettings.rate_roll
			_rate_profiles[mirror_tab]["rate_pitch"] = QuadSettings.rate_pitch
			_rate_profiles[mirror_tab]["rate_yaw"] = QuadSettings.rate_yaw
			_rate_profiles[mirror_tab]["expo_roll"] = QuadSettings.expo_roll
			_rate_profiles[mirror_tab]["expo_pitch"] = QuadSettings.expo_pitch
			_rate_profiles[mirror_tab]["expo_yaw"] = QuadSettings.expo_yaw
			_rate_profiles[mirror_tab]["rate_type"] = QuadSettings.rate_type
			for ax in ["roll", "pitch", "yaw"]:
				_rate_profiles[mirror_tab]["rc_rate_" + ax] = (float(QuadSettings.get("rc_rate_" + ax)) if QuadSettings.get("rc_rate_" + ax) != null else 0.0)
				_rate_profiles[mirror_tab]["super_rate_" + ax] = (float(QuadSettings.get("super_rate_" + ax)) if QuadSettings.get("super_rate_" + ax) != null else 0.0)


## Mirror one mobile rate profile into the shared QuadSettings for flight and
## record ownership so the other tab (and the desktop menu) stay untouched.
func _sync_profile_to_quad(tab: String) -> void:
	var prof: Dictionary = _rate_profiles.get(tab, {})
	if prof.is_empty():
		return
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null:
		gs.set_mobile_rate_source(tab)
	QuadSettings.custom_rates = true
	QuadSettings.rate_roll = float(prof.get("rate_roll", QuadSettings.rate_roll))
	QuadSettings.rate_pitch = float(prof.get("rate_pitch", QuadSettings.rate_pitch))
	QuadSettings.rate_yaw = float(prof.get("rate_yaw", QuadSettings.rate_yaw))
	QuadSettings.expo_roll = float(prof.get("expo_roll", QuadSettings.expo_roll))
	QuadSettings.expo_pitch = float(prof.get("expo_pitch", QuadSettings.expo_pitch))
	QuadSettings.expo_yaw = float(prof.get("expo_yaw", QuadSettings.expo_yaw))
	QuadSettings.rate_type = clampi(int(prof.get("rate_type", QuadSettings.rate_type)), 0, 2)
	for ax in ["roll", "pitch", "yaw"]:
		QuadSettings.set("rc_rate_" + ax, clampf(float(prof.get("rc_rate_" + ax,
				QuadSettings.get("rc_rate_" + ax))), 0.1, 2.5))
		QuadSettings.set("super_rate_" + ax, clampf(float(prof.get("super_rate_" + ax,
				QuadSettings.get("super_rate_" + ax))), 0.0, 0.95))
	QuadSettings.save_quad_settings()


func _build_rates() -> void:
	var screen := _make_screen("rates")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", _gap(12))
	screen.add_child(v)

	var is_en := MenuUI.is_english()
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", _gap(12))
	v.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", _gap(2))
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_box)
	var title_lbl := _label("", 22, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	title_box.add_child(title_lbl)
	title_box.add_child(_label("Крива чутливості для радіопульта та сенсорних стіків",
			12, VoltThemeScript.STONE_DIM))

	var prof_seg := HBoxContainer.new()
	prof_seg.add_theme_constant_override("separation", _gap(6))
	prof_seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(prof_seg)

	var radio_tab_btn := _button("RADIO" if is_en else "ПУЛЬТ", 36, _rate_tab == "radio")
	radio_tab_btn.custom_minimum_size = Vector2(_ui_sz(104), _fs(36))
	prof_seg.add_child(radio_tab_btn)

	var touch_tab_btn := _button("TOUCH" if is_en else "СЕНСОР", 36, _rate_tab == "touch")
	touch_tab_btn.custom_minimum_size = Vector2(_ui_sz(104), _fs(36))
	prof_seg.add_child(touch_tab_btn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", _gap(16))
	v.add_child(cols)

	var left_card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left_card)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", _gap(10))
	left_card.add_child(left_v)
	left_v.add_child(_label("КРИВА ВІДГУКУ СТІКІВ", 13, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	_rate_curve = RateCurve.new()
	_rate_curve.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(_rate_curve)

	left_v.add_child(_label("ТИП РЕЙТІВ" if not is_en else "RATE TYPE", 12,
			VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	var type_row := HBoxContainer.new()
	type_row.add_theme_constant_override("separation", _gap(6))
	left_v.add_child(type_row)
	# [label, QuadSettings/ControlProfile rate_type id]
	var type_defs := [["BETAFLIGHT", 1], ["ACTUAL", 0], ["QUICK", 2]]
	var type_btns: Array = []
	for td in type_defs:
		var tb := _button(str(td[0]), 34, false)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		type_row.add_child(tb)
		type_btns.append(tb)

	var right_card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right_card)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_child(right_scroll)

	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", _gap(10))
	right_scroll.add_child(right_v)

	# Touch Acro expo is a single stick-shaping value owned by TouchControls
	# (Global touch_expo); the per-axis expo sliders only drive the radio profile.
	var touch_expo_box := VBoxContainer.new()
	touch_expo_box.add_theme_constant_override("separation", _gap(2))
	right_v.add_child(touch_expo_box)
	var cur_touch_expo := clampf(float(Global.menu_settings.get("touch_expo", 0.40)), 0.0, 0.85)
	var touch_expo_lbl := _label(("TOUCH EXPO: %.2f" if is_en else "EXPO СЕНСОРА: %.2f") % cur_touch_expo,
			12, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	touch_expo_box.add_child(touch_expo_lbl)
	var touch_expo_slider := _slider(cur_touch_expo, 0.0, 0.85, 0.01, func(val: float):
		_set_touch_expo_setting(val)
		touch_expo_lbl.text = ("TOUCH EXPO: %.2f" if is_en else "EXPO СЕНСОРА: %.2f") % val
		_rate_curve.set_profile(_rate_profiles[_rate_tab], val)
	)
	touch_expo_box.add_child(touch_expo_slider)

	var persist_rates := func():
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null:
			var hud: Dictionary = gs.get("hud_config")
			hud["mobile_rate_profiles"] = _rate_profiles.duplicate(true)
			gs.save_hud_config()
		_sync_profile_to_quad(_rate_tab)

	var axis_controls := {}
	for axis in RATE_AXES:
		var ax_box := VBoxContainer.new()
		ax_box.add_theme_constant_override("separation", _gap(2))
		right_v.add_child(ax_box)

		var a_key: String = str(axis["key"])
		var a_name: String = str(axis["name"])
		var a_col: Color = axis["col"] as Color

		var rate_box := VBoxContainer.new()
		ax_box.add_child(rate_box)
		var rate_lbl := _label("", 13, a_col, VoltThemeScript.font_mono())
		rate_box.add_child(rate_lbl)
		var rate_slider := _slider(667, 200, 1000, 10, func(val: float):
			_rate_profiles[_rate_tab]["rate_" + a_key] = val
			rate_lbl.text = "%s MAX RATE: %d deg/s" % [a_name, int(val)]
			_rate_curve.set_profile(_rate_profiles[_rate_tab], _curve_touch_expo())
			persist_rates.call()
		)
		rate_box.add_child(rate_slider)

		var bf_box := VBoxContainer.new()
		ax_box.add_child(bf_box)
		var rc_lbl := _label("", 13, a_col, VoltThemeScript.font_mono())
		bf_box.add_child(rc_lbl)
		var rc_slider := _slider(1.0, 0.10, 2.50, 0.01, func(val: float):
			_rate_profiles[_rate_tab]["rc_rate_" + a_key] = val
			rc_lbl.text = "%s RC RATE: %.2f" % [a_name, val]
			_rate_curve.set_profile(_rate_profiles[_rate_tab], _curve_touch_expo())
			persist_rates.call()
		)
		bf_box.add_child(rc_slider)
		var sup_lbl := _label("", 12, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		bf_box.add_child(sup_lbl)
		var sup_slider := _slider(0.70, 0.0, 0.95, 0.01, func(val: float):
			_rate_profiles[_rate_tab]["super_rate_" + a_key] = val
			sup_lbl.text = "%s SUPER RATE: %.2f" % [a_name, val]
			_rate_curve.set_profile(_rate_profiles[_rate_tab], _curve_touch_expo())
			persist_rates.call()
		)
		bf_box.add_child(sup_slider)

		var expo_box := VBoxContainer.new()
		ax_box.add_child(expo_box)
		var expo_lbl := _label("", 12, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
		expo_box.add_child(expo_lbl)
		var expo_slider := _slider(0.2, 0.0, 0.85, 0.01, func(val: float):
			_rate_profiles[_rate_tab]["expo_" + a_key] = val
			expo_lbl.text = "%s EXPO: %.2f" % [a_name, val]
			_rate_curve.set_profile(_rate_profiles[_rate_tab], _curve_touch_expo())
			persist_rates.call()
		)
		expo_box.add_child(expo_slider)
		axis_controls[a_key] = {
			"rate_box": rate_box, "rate_lbl": rate_lbl, "rate_slider": rate_slider,
			"bf_box": bf_box, "rc_lbl": rc_lbl, "rc_slider": rc_slider,
			"sup_lbl": sup_lbl, "sup_slider": sup_slider,
			"expo_box": expo_box, "expo_lbl": expo_lbl, "expo_slider": expo_slider,
			"name": a_name
		}

	# Pull every control, the title and the curve in line with the active tab.
	var refresh_controls := func():
		var prof: Dictionary = _rate_profiles[_rate_tab]
		var rtype := clampi(int(prof.get("rate_type", 0)), 0, 2)
		var is_touch_tab := _rate_tab == "touch"
		VoltThemeScript.apply_button_variant(radio_tab_btn, "primary" if _rate_tab == "radio" else "secondary", 10)
		VoltThemeScript.apply_button_variant(touch_tab_btn, "primary" if is_touch_tab else "secondary", 10)
		for i in range(type_btns.size()):
			VoltThemeScript.apply_button_variant(type_btns[i],
					"primary" if int(type_defs[i][1]) == rtype else "secondary", 10)
		var mode_name := "ACTUAL RATES"
		if rtype == 1:
			mode_name = "BETAFLIGHT"
		elif rtype == 2:
			mode_name = "QUICK"
		title_lbl.text = "РЕЙТИ ТА ЕКСПОНЕНТА (%s)" % mode_name
		var te := clampf(float(Global.menu_settings.get("touch_expo", 0.40)), 0.0, 0.85)
		touch_expo_box.visible = is_touch_tab
		touch_expo_slider.set_value_no_signal(te)
		touch_expo_lbl.text = ("TOUCH EXPO: %.2f" if is_en else "EXPO СЕНСОРА: %.2f") % te
		for a_key in axis_controls:
			var ctrl: Dictionary = axis_controls[a_key]
			var nm: String = ctrl["name"]
			var r_v: float = float(prof.get("rate_" + a_key, 667.0))
			var rc_v: float = float(prof.get("rc_rate_" + a_key, 1.0))
			var sp_v: float = float(prof.get("super_rate_" + a_key, 0.70))
			var e_v: float = float(prof.get("expo_" + a_key, 0.20))
			(ctrl["rate_box"] as Control).visible = rtype != 1
			(ctrl["bf_box"] as Control).visible = rtype == 1
			(ctrl["expo_box"] as Control).visible = not is_touch_tab
			(ctrl["rate_lbl"] as Label).text = "%s MAX RATE: %d deg/s" % [nm, int(r_v)]
			(ctrl["rate_slider"] as Slider).set_value_no_signal(r_v)
			(ctrl["rc_lbl"] as Label).text = "%s RC RATE: %.2f" % [nm, rc_v]
			(ctrl["rc_slider"] as Slider).set_value_no_signal(rc_v)
			(ctrl["sup_lbl"] as Label).text = "%s SUPER RATE: %.2f" % [nm, sp_v]
			(ctrl["sup_slider"] as Slider).set_value_no_signal(sp_v)
			(ctrl["expo_lbl"] as Label).text = "%s EXPO: %.2f" % [nm, e_v]
			(ctrl["expo_slider"] as Slider).set_value_no_signal(e_v)
		_rate_curve.set_profile(prof, te if is_touch_tab else -1.0)
	refresh_controls.call()

	for i in range(type_btns.size()):
		var type_id: int = int(type_defs[i][1])
		(type_btns[i] as Button).pressed.connect(func():
			_rate_profiles[_rate_tab]["rate_type"] = type_id
			refresh_controls.call()
			persist_rates.call()
		)
	radio_tab_btn.pressed.connect(func():
		_rate_tab = "radio"
		refresh_controls.call()
	)
	touch_tab_btn.pressed.connect(func():
		_rate_tab = "touch"
		refresh_controls.call()
	)

	right_v.add_child(_spacer(_gap(6)))
	right_v.add_child(_label("ГОТОВІ ПРЕСЕТИ РЕЙТІВ", 12, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", _gap(6))
	right_v.add_child(preset_row)

	# rate = max deg/s for Actual/Quick; rc/sup = Betaflight RC and Super rate.
	var presets: Array[Dictionary] = [
		{"name": "ТРЕНУВАННЯ", "icon": "school", "rate": 450.0, "expo": 0.30, "rc": 1.00, "sup": 0.55},
		{"name": "ФРІСТАЙЛ", "icon": "bolt", "rate": 667.0, "expo": 0.20, "rc": 1.00, "sup": 0.70},
		{"name": "ГОНКИ", "icon": "flag", "rate": 850.0, "expo": 0.15, "rc": 1.20, "sup": 0.72},
		{"name": "КІНОДРОН", "icon": "camera", "rate": 350.0, "expo": 0.40, "rc": 0.80, "sup": 0.40},
	]
	for p_info in presets:
		var p_btn := _button(str(p_info["name"]), 38)
		p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ic_kind := str(p_info["icon"])
		if ic_kind == "school":
			p_btn.icon = MenuIcons.icon_school(VoltThemeScript.STONE, 16)
		elif ic_kind == "bolt":
			p_btn.icon = MenuIcons.icon_bolt(VoltThemeScript.YELLOW, 16)
		elif ic_kind == "flag":
			p_btn.icon = MenuIcons.icon_flag(VoltThemeScript.STONE, 16)
		else:
			p_btn.icon = MenuIcons.icon_camera(VoltThemeScript.STONE, 16)
		p_btn.add_theme_constant_override("h_separation", _gap(6))
		var r_val: float = float(p_info["rate"])
		var e_val: float = float(p_info["expo"])
		var rc_val: float = float(p_info["rc"])
		var sup_val: float = float(p_info["sup"])
		p_btn.pressed.connect(func():
			for a_key in axis_controls:
				_rate_profiles[_rate_tab]["rate_" + a_key] = r_val
				_rate_profiles[_rate_tab]["expo_" + a_key] = e_val
				_rate_profiles[_rate_tab]["rc_rate_" + a_key] = rc_val
				_rate_profiles[_rate_tab]["super_rate_" + a_key] = sup_val
			if _rate_tab == "touch":
				_set_touch_expo_setting(e_val)
			refresh_controls.call()
			persist_rates.call()
		)
		preset_row.add_child(p_btn)

	right_v.add_child(_spacer(_gap(4)))
	var save_rates_btn := _button("ЗБЕРЕГТИ РЕЙТИ ДЛЯ ПОЛЬОТУ", 44, true)
	save_rates_btn.icon = MenuIcons.icon_check(VoltThemeScript.TEXT_DARK, 18)
	save_rates_btn.add_theme_constant_override("h_separation", _gap(8))
	save_rates_btn.pressed.connect(func():
		var gs := get_node_or_null("/root/GameSettings")
		if gs != null:
			var hud: Dictionary = gs.get("hud_config")
			hud["mobile_rate_profiles"] = _rate_profiles.duplicate(true)
			gs.save_hud_config()
		# Apply exactly the tab the pilot edited, and mark it as the mirror owner.
		_sync_profile_to_quad(_rate_tab)
		save_rates_btn.text = MenuUI.translate_text("ЗБЕРЕЖЕНО!")
	)
	right_v.add_child(save_rates_btn)


## Touch curves are previewed with the touch expo; radio curves with none.
func _curve_touch_expo() -> float:
	if _rate_tab != "touch":
		return -1.0
	return clampf(float(Global.menu_settings.get("touch_expo", 0.40)), 0.0, 0.85)


func _set_touch_expo_setting(val: float) -> void:
	Global.menu_settings["touch_expo"] = clampf(val, 0.0, 0.85)
	Global.save_menu_settings()
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("refresh_touch_settings"):
		tc.call("refresh_touch_settings")


# ---------------------------------------------------------------- SORTIE SETUP (PLAY)
func _build_play() -> void:
	var screen := _make_screen("play")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", _gap(5))
	screen.add_child(v)

	v.add_child(_label("MODE AND MAP" if MenuUI.is_english() else "РЕЖИМ І КАРТА", 20, VoltThemeScript.TEXT, VoltThemeScript.font_display()))

	# Mode tabs (strictly: Tutorial -> Training -> Combat)
	var modes_row := HBoxContainer.new()
	modes_row.add_theme_constant_override("separation", _gap(8))
	v.add_child(modes_row)
	_play_modes_row = modes_row

	var is_en := MenuUI.is_english()
	for m in MODE_META:
		var m_title := str(m.get("name_en" if is_en else "name", m.get("name", "")))
		var btn := _button(m_title, 46, int(m["id"]) == _selected_mode)
		btn.pressed.connect(func():
			var m_id := Global.sanitize_play_mode(int(m["id"]))
			if _is_freestyle_map(_selected_map) and m_id != Global.PlayMode.TRAINING:
				m_id = Global.PlayMode.TRAINING
			elif m_id == Global.PlayMode.COMBAT and not DroneCatalog.is_combat(Global.drone_preset):
				DroneCatalog.apply(DroneCatalog.first_combat_index())
				Global.menu_settings["drone_preset"] = Global.drone_preset
				_hero_loaded_preset = -1
				_hero_loading_preset = -1
				_update_hero_drone_info(Global.drone_preset)
			_selected_mode = m_id
			Global.play_mode = _selected_mode
			Global.menu_settings["selected_mode"] = _selected_mode
			Global.save_menu_settings()
			_update_play_modes(modes_row)
		)
		btn.set_meta("mode_id", int(m["id"]))
		modes_row.add_child(btn)

	var play_mp_btn := _button("MULTIPLAYER" if is_en else "МУЛЬТИПЛЕЄР", 46, false, "secondary")
	play_mp_btn.name = "PlayMultiplayerButton"
	play_mp_btn.icon = MenuIcons.icon_multiplayer(VoltThemeScript.YELLOW, 18)
	play_mp_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	play_mp_btn.expand_icon = false
	play_mp_btn.add_theme_constant_override("h_separation", _gap(7))
	play_mp_btn.pressed.connect(_open_multiplayer_lobby)
	modes_row.add_child(play_mp_btn)
	_update_play_modes(modes_row)

	var modes_spacer := Control.new()
	modes_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes_row.add_child(modes_spacer)

	_diff_bar = HBoxContainer.new()
	_diff_bar.add_theme_constant_override("separation", _gap(5))
	_diff_bar.visible = _selected_mode != Global.PlayMode.TUTORIAL
	modes_row.add_child(_diff_bar)
	var diff_defs := [
		[Global.Difficulty.RECRUIT, "RECRUIT" if is_en else "РЕКРУТ"],
		[Global.Difficulty.OPERATOR, "OPERATOR" if is_en else "ОПЕРАТОР"],
		[Global.Difficulty.ACE, "ACE" if is_en else "АС"],
	]
	for dd in diff_defs:
		var d_id := int(dd[0])
		var db := _button(str(dd[1]), 42, Global.difficulty == d_id)
		db.custom_minimum_size = Vector2(_ui_sz(96), _fs(42))
		db.add_theme_font_size_override("font_size", _fs(13))
		db.pressed.connect(_select_mobile_difficulty.bind(d_id))
		_diff_bar.add_child(db)
		_diff_buttons[d_id] = db

	_briefing_btn = _button("BRIEFING" if is_en else "БРИФІНГ", 42, false)
	_briefing_btn.icon = MenuIcons.icon_briefing(VoltThemeScript.YELLOW, 18)
	_briefing_btn.add_theme_constant_override("h_separation", _gap(6))
	_briefing_btn.custom_minimum_size = Vector2(_ui_sz(124), _fs(42))
	_briefing_btn.add_theme_font_size_override("font_size", _fs(13))
	_briefing_btn.visible = (_selected_mode == Global.PlayMode.COMBAT)
	_briefing_btn.pressed.connect(_open_mobile_briefing)
	modes_row.add_child(_briefing_btn)

	var daily_row := HBoxContainer.new()
	daily_row.add_theme_constant_override("separation", _gap(8))
	v.add_child(daily_row)
	var dc := Global.get_daily_challenge()
	var dc_title := str(dc.get("title_en" if is_en else "title_ua", dc.get("title_uk", "")))
	var dc_done := " [OK]" if bool(dc.get("completed", false)) else ""
	_play_daily_lbl = _label((("DAILY: %s (+%d pts)%s" if is_en else "ЗАВДАННЯ ДНЯ: %s (+%d оч.)%s") % [dc_title, int(dc.get("bonus_score", 500)), dc_done]),
			12, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_play_daily_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily_row.add_child(_play_daily_lbl)

	_build_mobile_mission_strip(v, is_en)

	# Map cards
	_maps_row = HBoxContainer.new()
	_maps_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_maps_row.add_theme_constant_override("separation", _gap(10))
	v.add_child(_maps_row)

	var map_idx := 0
	for mp in MAP_META:
		map_idx += 1
		var card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 14)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.size_flags_stretch_ratio = 1.0
		card.custom_minimum_size = Vector2(0, 0)
		card.clip_contents = true
		card.set_meta("map_id", str(mp["id"]))
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		var card_id := str(mp["id"])
		card.gui_input.connect(func(ev: InputEvent):
			if (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
				_select_map(card_id)
		)
		_maps_row.add_child(card)

		var card_v := VBoxContainer.new()
		card_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_v.add_theme_constant_override("separation", _gap(5))
		card.add_child(card_v)

		var sec_lbl := _label(("SECTOR 0%d" if is_en else "СЕКТОР 0%d") % map_idx,
				11, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
		sec_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sec_lbl.clip_text = true
		sec_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sec_lbl.set_meta("map_text_ua", "СЕКТОР 0%d" % map_idx)
		sec_lbl.set_meta("map_text_en", "SECTOR 0%d" % map_idx)
		sec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_v.add_child(sec_lbl)

		var img_id := str(mp["id"])
		var map_img_path: String = "res://Assets/Branding/mobile_map_%s.png" % img_id
		var map_tex: Texture2D = _safe_texture(map_img_path)
		if map_tex != null:
			var img_frame := PanelContainer.new()
			img_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			img_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			img_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var f_sb := StyleBoxFlat.new()
			f_sb.bg_color = Color(0.025, 0.025, 0.03, 0.95)
			f_sb.border_color = VoltThemeScript.BORDER_STRONG
			f_sb.set_border_width_all(1)
			f_sb.set_corner_radius_all(8)
			f_sb.content_margin_left = 2
			f_sb.content_margin_right = 2
			f_sb.content_margin_top = 2
			f_sb.content_margin_bottom = 2
			img_frame.add_theme_stylebox_override("panel", f_sb)
			var img_rect := TextureRect.new()
			img_rect.texture = map_tex
			img_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			img_rect.custom_minimum_size = Vector2(0, _fs(86))
			img_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			img_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
			img_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			img_frame.add_child(img_rect)
			card_v.add_child(img_frame)

		var name_lbl := _label(str(mp.get("name_en" if is_en else "name", mp["name"])),
				13, VoltThemeScript.TEXT, VoltThemeScript.font_display())
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.set_meta("map_text_ua", str(mp["name"]))
		name_lbl.set_meta("map_text_en", str(mp.get("name_en", mp["name"])))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_v.add_child(name_lbl)
		var tag_lbl := _label(str(mp.get("tag_en" if is_en else "tag", mp["tag"])),
				11, VoltThemeScript.STONE_DIM)
		tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag_lbl.clip_text = true
		tag_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tag_lbl.set_meta("map_text_ua", str(mp["tag"]))
		tag_lbl.set_meta("map_text_en", str(mp.get("tag_en", mp["tag"])))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_v.add_child(tag_lbl)
		var diff_raw := str(mp.get("diff", "СЕРЕДНЯ"))
		var diff_col := VoltThemeScript.GOOD if diff_raw == "ЛЕГКА" else (VoltThemeScript.YELLOW if diff_raw == "СЕРЕДНЯ" else VoltThemeScript.DANGER)
		var diff_lbl := _label(("DIFFICULTY: " if is_en else "СКЛАДНІСТЬ: ")
				+ str(mp.get("diff_en" if is_en else "diff",
				"MEDIUM" if is_en else "СЕРЕДНЯ")), 11, diff_col, VoltThemeScript.font_mono())
		diff_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		diff_lbl.clip_text = true
		diff_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		diff_lbl.set_meta("map_text_ua", "СКЛАДНІСТЬ: " + str(mp.get("diff", "СЕРЕДНЯ")))
		diff_lbl.set_meta("map_text_en", "DIFFICULTY: " + str(mp.get("diff_en", "MEDIUM")))
		diff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_v.add_child(diff_lbl)

		var is_sel := (str(mp["id"]) == _selected_map)
		var sel_btn := _button(("SELECTED" if is_sel else "SELECT") if is_en \
				else ("ОБРАНО" if is_sel else "ОБРАТИ"), 44, is_sel)
		sel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_btn.clip_text = true
		sel_btn.custom_minimum_size = Vector2(0, _fs(44))
		sel_btn.pressed.connect(func():
			_select_map(card_id)
		)
		sel_btn.set_meta("map_id", card_id)
		card.set_meta("btn", sel_btn)
		card_v.add_child(sel_btn)

	_update_map_cards(_maps_row)

	# Structured Mission Intel Panel (stages, win/fail rules, coin/XP rewards)
	_mission_intel_panel = PanelContainer.new()
	_mission_intel_panel.custom_minimum_size = Vector2(0, _fs(64))
	_mission_intel_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ip_sb := StyleBoxFlat.new()
	ip_sb.bg_color = Color(0.055, 0.065, 0.078, 0.94)
	ip_sb.border_color = Color(0.88, 0.72, 0.24, 0.55)
	ip_sb.border_width_left = 3
	ip_sb.border_width_top = 1
	ip_sb.border_width_right = 1
	ip_sb.border_width_bottom = 1
	ip_sb.set_corner_radius_all(8)
	ip_sb.content_margin_left = _gap(10)
	ip_sb.content_margin_right = _gap(10)
	ip_sb.content_margin_top = _gap(5)
	ip_sb.content_margin_bottom = _gap(5)
	_mission_intel_panel.add_theme_stylebox_override("panel", ip_sb)
	v.add_child(_mission_intel_panel)

	var intel_v := VBoxContainer.new()
	intel_v.add_theme_constant_override("separation", _gap(2))
	_mission_intel_panel.add_child(intel_v)

	var intel_hdr := HBoxContainer.new()
	intel_hdr.add_theme_constant_override("separation", _gap(8))
	intel_v.add_child(intel_hdr)
	_mission_intel_title = _label("", 13, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	_mission_intel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_intel_title.clip_text = true
	_mission_intel_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intel_hdr.add_child(_mission_intel_title)
	_mission_intel_reward = _label("", 12, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	intel_hdr.add_child(_mission_intel_reward)

	_mission_intel_stages = _label("", 11, Color(0.45, 0.88, 0.98), VoltThemeScript.font_mono())
	_mission_intel_stages.clip_text = true
	_mission_intel_stages.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intel_v.add_child(_mission_intel_stages)

	_mission_intel_rules = _label("", 11, VoltThemeScript.STONE_DIM)
	_mission_intel_rules.clip_text = true
	_mission_intel_rules.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intel_v.add_child(_mission_intel_rules)

	# Centered Bottom Bar (Finger-friendly Launch Button at Bottom Center)
	var bottom_center := VBoxContainer.new()
	bottom_center.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_center.add_theme_constant_override("separation", _gap(4))
	v.add_child(bottom_center)

	_play_caption = FlightCaption.new()
	_play_caption.add_theme_font_override("font", VoltThemeScript.font_ui())
	_play_caption.add_theme_font_size_override("font_size", _fs(16))
	_play_caption.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	_play_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_play_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom_center.add_child(_play_caption)
	bottom_center.add_child(_build_weapon_row("flight"))
	_update_play_caption()

	var start_mission_btn := _button("ПОЧАТИ ВИЛІТ", 46, true)
	start_mission_btn.icon = MenuIcons.icon_play(VoltThemeScript.TEXT_DARK, 18)
	start_mission_btn.add_theme_constant_override("h_separation", _gap(8))
	start_mission_btn.custom_minimum_size = Vector2(_fs(460), maxf(48, _fs(60)))
	start_mission_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_mission_btn.pressed.connect(_launch)
	bottom_center.add_child(start_mission_btn)

	_build_mobile_briefing_modal(self, is_en)


func _on_mobile_coins_changed(value: int) -> void:
	if _coin_label != null and is_instance_valid(_coin_label):
		_coin_label.text = str(maxi(0, value))


func _try_confirm_unlock(uid: String, status_lbl: Label = null) -> bool:
	if not FullVersion.allows(uid):
		FullVersion.show_offer()
		return false
	if Progress.is_unlocked(uid):
		_pending_unlock_id = ""
		return true
	var cost := Progress.price_of(uid)
	if cost <= 0:
		return false
	var is_en := MenuUI.is_english()
	if Progress.coins < cost:
		_pending_unlock_id = ""
		var need_msg := ("NEED %d COINS (HAVE %d)" if is_en else "ПОТРІБНО %d МОНЕТ (Є %d)") % [cost, Progress.coins]
		if status_lbl != null and is_instance_valid(status_lbl):
			status_lbl.text = need_msg
		if _coin_label != null and is_instance_valid(_coin_label):
			_coin_label.text = "%d / %d" % [Progress.coins, cost]
		return false
	if _pending_unlock_id != uid:
		_pending_unlock_id = uid
		var tap_msg := ("TAP AGAIN TO UNLOCK (%d)" if is_en else "ТАПНІТЬ ЩЕ РАЗ: %d") % cost
		if status_lbl != null and is_instance_valid(status_lbl):
			status_lbl.text = tap_msg
		return false
	_pending_unlock_id = ""
	if Progress.try_unlock(uid):
		_on_mobile_coins_changed(Progress.coins)
		return true
	return false


func _select_map(card_id: String, row: HBoxContainer = null) -> void:
	var unlock_id := "map_" + card_id
	var target_row: HBoxContainer = row if row != null else _maps_row
	if not _try_confirm_unlock(unlock_id, _play_caption):
		if target_row != null:
			_update_map_cards(target_row)
		return
	_selected_map = card_id
	Global.menu_settings["selected_map"] = _selected_map
	# Нафтова платформа — тільки режим Фрістайл.
	if _is_freestyle_map(card_id):
		_selected_mode = Global.PlayMode.TRAINING
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_special"] = 0
	Global.save_menu_settings()
	if target_row != null:
		_update_map_cards(target_row)
	if _play_modes_row != null:
		_update_play_modes(_play_modes_row)


func _apply_button_primary_style(btn: Button, primary: bool) -> void:
	if btn == null:
		return
	var h: float = btn.custom_minimum_size.y if btn.custom_minimum_size.y > 0 else 44.0
	var r := int(minf(h * 0.36, 12.0))
	VoltThemeScript.apply_button_variant(btn, "primary" if primary else "secondary", r)


func _mode_title(mode_id: int) -> String:
	var key := "name_en" if MenuUI.is_english() else "name"
	for m in MODE_META:
		if int(m["id"]) == mode_id:
			return str(m.get(key, m.get("name", ""))).to_upper()
	return "TUTORIAL" if MenuUI.is_english() else "ТУТОРІАЛ"


func _build_mobile_mission_strip(parent: VBoxContainer, is_en: bool) -> void:
	_mission_buttons.clear()
	_mission_row = HBoxContainer.new()
	_mission_row.add_theme_constant_override("separation", _gap(6))
	_mission_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_row.visible = (_selected_mode == Global.PlayMode.COMBAT)
	parent.add_child(_mission_row)

	_mission_bar = ScrollContainer.new()
	_mission_bar.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mission_bar.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_mission_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_bar.custom_minimum_size = Vector2(0, _fs(38))
	_mission_row.add_child(_mission_bar)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", _gap(6))
	_mission_bar.add_child(strip)

	for m_id in range(1, 21):
		var unlocked := Global.is_mission_unlocked(m_id)
		var b := _button("TAC-%02d" % m_id, 34, _selected_special == 0 and _selected_mission == m_id)
		b.custom_minimum_size = Vector2(_ui_sz(82), _fs(34))
		b.add_theme_font_size_override("font_size", _fs(13))
		b.disabled = not (unlocked or FullVersion.enabled)
		b.modulate = Color(1, 1, 1, 1 if unlocked else 0.45)
		b.pressed.connect(_select_mobile_mission.bind(m_id, 0))
		strip.add_child(b)
		_mission_buttons["tac:%d" % m_id] = b

	for s_id in range(1, 15):
		var op_prefix := "OP" if is_en else "СО"
		var b := _button("%s-%02d · %s" % [op_prefix, s_id, Global.get_special_mission_name(s_id)],
				34, _selected_special == s_id)
		b.custom_minimum_size = Vector2(0, _fs(34))
		b.add_theme_font_size_override("font_size", _fs(13))
		b.pressed.connect(_select_mobile_mission.bind(-1, s_id))
		strip.add_child(b)
		_mission_buttons["spec:%d" % s_id] = b

	var scroll_btn := _button("", 34, false)
	scroll_btn.icon = MenuIcons.icon_chevron_right(VoltThemeScript.YELLOW, 16)
	scroll_btn.custom_minimum_size = Vector2(_ui_sz(40), _fs(34))
	scroll_btn.pressed.connect(func():
		if _mission_bar != null:
			_mission_bar.scroll_horizontal += _ui_sz(280)
	)
	_mission_row.add_child(scroll_btn)
	_refresh_mobile_mission_strip()


func _select_mobile_mission(mission_id: int, special_id: int) -> void:
	if not FullVersion.mission_allowed(mission_id, special_id):
		FullVersion.show_offer()
		return
	var target_special := clampi(special_id, 0, 13)
	if target_special >= 11:
		var uid := "mode_special_%d" % target_special
		if not _try_confirm_unlock(uid, _play_caption):
			_refresh_mobile_mission_strip()
			return
	else:
		_pending_unlock_id = ""
	if mission_id >= 1:
		_selected_mission = clampi(mission_id, 1, 20)
	_selected_special = target_special
	if _selected_special == 0 and not Global.is_mission_unlocked(_selected_mission):
		_selected_mission = 1 if Global.campaign_is_complete() else Global.campaign_unlocked_mission()
	Global.menu_settings["selected_mission"] = _selected_mission
	Global.menu_settings["selected_special"] = _selected_special
	Global.save_menu_settings()
	_refresh_mobile_mission_strip()
	_update_play_caption()


func _refresh_mobile_mission_strip() -> void:
	var is_combat := (_selected_mode == Global.PlayMode.COMBAT)
	if _mission_row != null:
		_mission_row.visible = is_combat
	if _mission_bar != null:
		_mission_bar.visible = is_combat
	if _diff_bar != null:
		_diff_bar.visible = is_combat or _selected_mode == Global.PlayMode.TRAINING
	if _briefing_btn != null:
		_briefing_btn.visible = is_combat
	for d_id in _diff_buttons.keys():
		var db: Button = _diff_buttons[d_id] as Button
		if db != null:
			_apply_button_primary_style(db, int(Global.difficulty) == int(d_id))
	var is_en := MenuUI.is_english()
	for m_id in range(1, 21):
		var b: Button = _mission_buttons.get("tac:%d" % m_id, null) as Button
		if b != null:
			var unlocked := Global.is_mission_unlocked(m_id)
			var mrec := Global.get_mission_record(m_id)
			var m_stars := int(mrec.get("stars", 0)) if bool(mrec.get("completed", false)) else 0
			b.text = ("TAC-%02d [%d*]" % [m_id, m_stars]) if m_stars > 0 else ("TAC-%02d" % m_id)
			b.icon = null if unlocked else MenuIcons.icon_lock(VoltThemeScript.YELLOW, 14)
			b.disabled = not (unlocked or FullVersion.enabled)
			b.modulate = Color(1, 1, 1, 1 if unlocked else 0.45)
			_apply_button_primary_style(b, _selected_special == 0 and _selected_mission == m_id)
	var op_prefix := "OP" if is_en else "СО"
	for s_id in range(1, 15):
		var b: Button = _mission_buttons.get("spec:%d" % s_id, null) as Button
		if b != null:
			var srec := Global.get_special_mission_record(s_id) if Global.has_method("get_special_mission_record") else {}
			var s_stars := int(srec.get("stars", 0)) if bool(srec.get("completed", false)) else 0
			var suffix := (" [%d*]" % s_stars) if s_stars > 0 else ""
			var lock_txt := ""
			var is_locked_spec := not FullVersion.mission_allowed(-1, s_id)
			if not FullVersion.enabled and s_id >= 11:
				var suid := "mode_special_%d" % s_id
				var scost := Progress.price_of(suid)
				if not Progress.is_unlocked(suid) and scost > 0:
					is_locked_spec = true
					lock_txt = (" · CONFIRM %d?" if is_en else " · ЩЕ РАЗ %d?") % scost \
							if _pending_unlock_id == suid else (" · %d" % scost)
			b.icon = MenuIcons.icon_lock(VoltThemeScript.YELLOW, 14) if is_locked_spec else null
			b.text = "%s-%02d · %s%s%s" % [op_prefix, s_id, Global.get_special_mission_name(s_id), suffix, lock_txt]
			_apply_button_primary_style(b, _selected_special == s_id)


func _select_mobile_difficulty(diff: int) -> void:
	Global.difficulty = clampi(diff, 0, 2)
	Global.menu_settings["difficulty"] = Global.difficulty
	Global.save_menu_settings()
	_refresh_mobile_mission_strip()
	_update_play_caption()


func _mobile_airframe_budget() -> int:
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			return 5
		Global.Difficulty.ACE:
			return 2
		_:
			return 3


func _build_mobile_briefing_modal(host: Control, is_en: bool) -> void:
	if _briefing_modal != null and is_instance_valid(_briefing_modal):
		if _briefing_modal.get_parent() != null:
			_briefing_modal.get_parent().remove_child(_briefing_modal)
		_briefing_modal.queue_free()
		_briefing_modal = null
	_briefing_modal = PanelContainer.new()
	_briefing_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_briefing_modal.z_index = 40
	_briefing_modal.visible = false
	_briefing_modal.add_theme_stylebox_override("panel", _panel_style(
			Color(0.039, 0.039, 0.045, 0.99), VoltThemeScript.YELLOW_BORDER, 2, 16))
	host.add_child(_briefing_modal)

	var margin := SafeMargins.new(_read_mobile_safe_area, Vector4i(24, 18, 24, 18),
			Vector4i(_gap(12), _gap(8), _gap(12), _gap(8)))
	_briefing_modal.add_child(margin)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", _gap(10))
	margin.add_child(bv)

	var hdr := HBoxContainer.new()
	bv.add_child(hdr)
	_briefing_title = _label("BRIEFING" if is_en else "БРИФІНГ МІСІЇ",
			22, VoltThemeScript.YELLOW, VoltThemeScript.font_display())
	_briefing_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_briefing_title)
	var close_btn := _button("CLOSE" if is_en else "ЗАКРИТИ", 36, false)
	close_btn.icon = MenuIcons.icon_close(VoltThemeScript.STONE, 16)
	close_btn.add_theme_constant_override("h_separation", _gap(6))
	close_btn.custom_minimum_size = Vector2(_ui_sz(124), _fs(36))
	close_btn.pressed.connect(func():
		if _briefing_modal != null:
			_briefing_modal.visible = false)
	hdr.add_child(close_btn)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", _gap(14))
	bv.add_child(split)

	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", _gap(8))
	split.add_child(left_col)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_child(scroll)
	_briefing_body = _label("", 15, VoltThemeScript.TEXT)
	_briefing_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_briefing_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_briefing_body)

	var tac_opts := HBoxContainer.new()
	tac_opts.add_theme_constant_override("separation", _gap(8))
	left_col.add_child(tac_opts)
	_briefing_fiber_btn = _button("", 42, false)
	_briefing_fiber_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_briefing_fiber_btn.pressed.connect(func():
		var cur_f := bool(Global.menu_settings.get("fiber_optic_mode", false))
		Global.menu_settings["fiber_optic_mode"] = not cur_f
		Global.save_menu_settings()
		_refresh_briefing_tactical_buttons()
		if _kropyva_canvas != null:
			_kropyva_canvas.queue_redraw())
	tac_opts.add_child(_briefing_fiber_btn)

	_briefing_flank_btn = _button("", 42, false)
	_briefing_flank_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_briefing_flank_btn.pressed.connect(func():
		var cur_fl := bool(Global.menu_settings.get("flank_spawn", false))
		Global.menu_settings["flank_spawn"] = not cur_fl
		Global.save_menu_settings()
		_refresh_briefing_tactical_buttons()
		if _kropyva_canvas != null:
			_kropyva_canvas.queue_redraw())
	tac_opts.add_child(_briefing_flank_btn)

	_kropyva_panel = PanelContainer.new()
	_kropyva_panel.custom_minimum_size = Vector2(_ui_sz(340), _ui_sz(280))
	_kropyva_panel.add_theme_stylebox_override("panel", _panel_style(
			Color(0.035, 0.035, 0.043, 0.99), VoltThemeScript.YELLOW_BORDER, 1, 10))
	split.add_child(_kropyva_panel)
	_kropyva_canvas = Control.new()
	_kropyva_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kropyva_canvas.draw.connect(_draw_kropyva_map)
	_kropyva_panel.add_child(_kropyva_canvas)
	_refresh_briefing_tactical_buttons()


func _refresh_briefing_tactical_buttons() -> void:
	var is_en := MenuUI.is_english()
	var fiber := bool(Global.menu_settings.get("fiber_optic_mode", false)) if Global != null else false
	var flank := bool(Global.menu_settings.get("flank_spawn", false)) if Global != null else false
	if _briefing_fiber_btn != null:
		if is_en:
			_briefing_fiber_btn.text = "LINK: FIBER-OPTIC 2.5 KM" if fiber else "LINK: RADIO (STANDARD)"
		else:
			_briefing_fiber_btn.text = "ЗВ'ЯЗОК: ОПТОВОЛОКНО 2.5 КМ" if fiber else "ЗВ'ЯЗОК: РАДІОКАНАЛ"
		VoltThemeScript.apply_button_variant(_briefing_fiber_btn, "active_soft" if fiber else "secondary", 10)
		_briefing_fiber_btn.icon = MenuIcons.icon_check(VoltThemeScript.YELLOW, 16) if fiber else null
	if _briefing_flank_btn != null:
		if is_en:
			_briefing_flank_btn.text = "APPROACH: FLANK BYPASS" if flank else "APPROACH: MAIN VECTOR"
		else:
			_briefing_flank_btn.text = "ЗАХІД: ОБХІД З ФЛАНГУ" if flank else "ЗАХІД: ОСНОВНА ПОЗИЦІЯ"
		VoltThemeScript.apply_button_variant(_briefing_flank_btn, "active_soft" if flank else "secondary", 10)
		_briefing_flank_btn.icon = MenuIcons.icon_check(VoltThemeScript.YELLOW, 16) if flank else null


func _draw_kropyva_map() -> void:
	if _kropyva_canvas == null:
		return
	var sz := _kropyva_canvas.size
	if sz.x < 40.0 or sz.y < 40.0:
		return
	var is_en := MenuUI.is_english()
	var font := VoltThemeScript.font_mono()
	var pad := 14.0
	var rect := Rect2(Vector2(pad, pad + 22.0), Vector2(sz.x - pad * 2.0, sz.y - pad * 2.0 - 26.0))
	_kropyva_canvas.draw_rect(rect, Color(0.035, 0.035, 0.043, 1.0), true)
	# Topographic grid lines
	var grid_col := Color(0.918, 0.906, 0.875, 0.12)
	for i in range(1, 6):
		var gx := rect.position.x + rect.size.x * (float(i) / 6.0)
		var gy := rect.position.y + rect.size.y * (float(i) / 6.0)
		_kropyva_canvas.draw_line(Vector2(gx, rect.position.y), Vector2(gx, rect.end.y), grid_col, 1.0)
		_kropyva_canvas.draw_line(Vector2(rect.position.x, gy), Vector2(rect.end.x, gy), grid_col, 1.0)
	_kropyva_canvas.draw_rect(rect, VoltThemeScript.YELLOW_BORDER, false, 1.5)

	# Header bar ("TACTICAL MAP // SECTOR ALPHA-01")
	var hdr_txt := "TACTICAL MAP // SECTOR ALPHA-01" if is_en else "ТАКТИЧНА МАПА // СЕКТОР ALPHA-01"
	_kropyva_canvas.draw_string(font, Vector2(pad, pad + 15.0), hdr_txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, VoltThemeScript.YELLOW)

	var center := rect.get_center()
	# EW / SAM threat zone ring
	var ew_pos := center + Vector2(14.0, -18.0)
	_kropyva_canvas.draw_arc(ew_pos, minf(rect.size.x, rect.size.y) * 0.28, 0.0, TAU, 36,
			Color(VoltThemeScript.DANGER.r, VoltThemeScript.DANGER.g, VoltThemeScript.DANGER.b, 0.50), 1.5)
	_kropyva_canvas.draw_circle(ew_pos, minf(rect.size.x, rect.size.y) * 0.28,
			Color(VoltThemeScript.DANGER.r, VoltThemeScript.DANGER.g, VoltThemeScript.DANGER.b, 0.10))

	# Friendly launch position (Main vs Flank)
	var flank := bool(Global.menu_settings.get("flank_spawn", false)) if Global != null else false
	var fiber := bool(Global.menu_settings.get("fiber_optic_mode", false)) if Global != null else false
	var start_pt := Vector2(center.x - rect.size.x * 0.28, rect.end.y - 26.0) if flank \
			else Vector2(center.x + 12.0, rect.end.y - 24.0)
	var recon_pt := center + Vector2(-8.0, 18.0)
	var line_col := VoltThemeScript.YELLOW if fiber else VoltThemeScript.STONE
	_kropyva_canvas.draw_line(start_pt, recon_pt, line_col, 2.4)
	_kropyva_canvas.draw_line(recon_pt, ew_pos, VoltThemeScript.YELLOW, 2.0)

	# Hostile target diamonds (NATO style)
	var tgt_offsets := [Vector2(-24, -12), Vector2(18, -28), Vector2(36, 4), Vector2(-6, -38)]
	for off in tgt_offsets:
		var tp: Vector2 = center + off
		var d_pts := PackedVector2Array([
			tp + Vector2(0, -7), tp + Vector2(7, 0),
			tp + Vector2(0, 7), tp + Vector2(-7, 0)
		])
		_kropyva_canvas.draw_colored_polygon(d_pts, VoltThemeScript.DANGER)
		_kropyva_canvas.draw_polyline(d_pts, VoltThemeScript.STONE, 1.2)

	# Friendly Launch Triangle
	var s_pts := PackedVector2Array([
		start_pt + Vector2(0, -9), start_pt + Vector2(8, 7), start_pt + Vector2(-8, 7)
	])
	_kropyva_canvas.draw_colored_polygon(s_pts, VoltThemeScript.STONE)
	var st_lbl := "FLANK" if (is_en and flank) else ("START" if is_en else ("ФЛАНГ" if flank else "СТАРТ"))
	_kropyva_canvas.draw_string(font, start_pt + Vector2(-22.0, 20.0), st_lbl,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VoltThemeScript.STONE)
	var tgt_lbl := "TARGETS / EW" if is_en else "ЦІЛІ / РЕБ"
	_kropyva_canvas.draw_string(font, ew_pos + Vector2(-32.0, -minf(rect.size.x, rect.size.y) * 0.28 - 6.0),
			tgt_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, VoltThemeScript.DANGER)


func _open_multiplayer_lobby() -> void:
	if get_node_or_null("MultiplayerLobbyModal") != null:
		return
	var modal_script = load("res://GUI/mobile/MultiplayerLobbyModal.gd")
	if modal_script == null:
		return
	var modal: Control = modal_script.new() as Control
	if modal != null:
		modal.name = "MultiplayerLobbyModal"
		add_child(modal)


func _open_mobile_records() -> void:
	var is_en := MenuUI.is_english()
	Global.open_game_center_leaderboard()
	if Global.is_game_center_available():
		return
	if _briefing_modal == null or _briefing_title == null or _briefing_body == null:
		return
	_briefing_title.text = "PILOT RECORDS & STATS" if is_en else "РЕКОРДИ ТА СТАТИСТИКА ПІЛОТА"
	_briefing_body.text = Global.get_records_report(is_en)
	if _kropyva_panel != null:
		_kropyva_panel.visible = false
	if _briefing_fiber_btn != null:
		_briefing_fiber_btn.visible = false
	if _briefing_flank_btn != null:
		_briefing_flank_btn.visible = false
	_briefing_modal.visible = true
	VoltThemeScript.animate_pop_in(_briefing_modal, 0.16)


func _open_mobile_briefing() -> void:
	if _briefing_modal == null or _briefing_title == null or _briefing_body == null:
		return
	var is_en := MenuUI.is_english()
	var mm = load("res://GUI/MainMenu.gd")
	var craft_cap := _mobile_airframe_budget()
	var lines: PackedStringArray = []
	if _selected_special > 0:
		var op_name := Global.get_special_mission_name(_selected_special)
		_briefing_title.text = "%s-%02d · %s" % ["OP" if is_en else "СО", _selected_special, op_name]
		var desc := ""
		var sdiff := Global.get_difficulty_name()
		if mm != null:
			for md in mm.SPECIAL_MISSIONS:
				if int(md.get("id", 0)) == _selected_special:
					desc = str(md.get("desc_en" if is_en else "desc", md.get("desc", "")))
					sdiff = str(md.get("diff_en" if is_en else "diff", sdiff))
					break
		lines.append(desc if not desc.is_empty() else op_name)
		lines.append("")
		lines.append("%s: %s · %s: %d" % [
			"DIFFICULTY" if is_en else "СКЛАДНІСТЬ", Global.get_difficulty_name(),
			"MIN. AIRFRAMES" if is_en else "МІН. БОРТІВ", craft_cap])
		lines.append("%s: %s" % ["PROFILE" if is_en else "ПРОФІЛЬ", sdiff])
		var srec := Global.get_special_mission_record(_selected_special) if Global.has_method("get_special_mission_record") else {}
		if bool(srec.get("completed", false)):
			lines.append("%s: %d · %d*" % [
				"BEST SCORE" if is_en else "РЕКОРД",
				int(srec.get("best_score", 0)), int(srec.get("stars", 1))])
	else:
		var mid := clampi(_selected_mission, 1, 20)
		var b: Dictionary = mm.BRIEFINGS.get(mid, {}) if mm != null else {}
		var content: Dictionary = mm.BRIEFINGS_EN.get(mid, b) if (mm != null and is_en) else b
		_briefing_title.text = "%s · %s" % [str(b.get("code", "TAC-%02d" % mid)), str(content.get("name", b.get("name", "")))]
		lines.append(str(content.get("op_name", b.get("op_name", ""))))
		lines.append(str(content.get("intel", b.get("intel", ""))))
		lines.append("")
		lines.append("TASKS:" if is_en else "ЗАВДАННЯ:")
		for t in content.get("tasks", b.get("tasks", [])):
			lines.append("  [+] " + str(t))
		lines.append("")
		lines.append("THREATS:" if is_en else "ЗАГРОЗИ:")
		for th in content.get("threats", b.get("threats", [])):
			lines.append("  - " + str(th))
		lines.append("")
		lines.append("%s: %s · %s: %d" % [
			"DIFFICULTY" if is_en else "СКЛАДНІСТЬ", Global.get_difficulty_name(),
			"MIN. AIRFRAMES" if is_en else "МІН. БОРТІВ", craft_cap])
		lines.append("%s: %s" % ["RECOMMENDED" if is_en else "РЕКОМЕНДОВАНО", str(content.get("drone", b.get("drone", "")))])
	_briefing_body.text = "\n".join(lines)
	var m_spec := MissionCatalog.get_spec(_selected_mode, _selected_mission, _selected_special, _selected_map, is_en, Global.difficulty)
	if not m_spec.is_empty():
		var st_arr: Array = m_spec.get("stages", [])
		var extra: PackedStringArray = [
			"%s: %s" % ["SECTOR" if is_en else "СЕКТОР", str(m_spec.get("map_brief", ""))],
			"",
			"STAGES:" if is_en else "ЕТАПИ ОПЕРАЦІЇ:",
		]
		for st_line in st_arr:
			extra.append("  > " + str(st_line))
		extra.append("")
		extra.append("%s: %s" % ["WIN" if is_en else "ПЕРЕМОГА", str(m_spec.get("win_condition", ""))])
		extra.append("%s: %s" % ["FAIL" if is_en else "ПОРАЗКА", str(m_spec.get("fail_condition", ""))])
		extra.append("XP by score. CR for the first 6 victories each day." if is_en
				else "XP за очки. Монети за перші 6 перемог на день.")
		_briefing_body.text = _briefing_body.text + "\n\n" + "\n".join(extra)
	if _kropyva_panel != null:
		_kropyva_panel.visible = true
	if _briefing_fiber_btn != null:
		_briefing_fiber_btn.visible = true
	if _briefing_flank_btn != null:
		_briefing_flank_btn.visible = true
	_refresh_briefing_tactical_buttons()
	if _kropyva_canvas != null:
		_kropyva_canvas.queue_redraw()
	_briefing_modal.visible = true
	VoltThemeScript.animate_pop_in(_briefing_modal, 0.16)


func _update_play_caption() -> void:
	if _play_caption == null:
		return
	var is_en := MenuUI.is_english()
	var map_name := "OIL RIG" if is_en else "НАФТОВА ПЛАТФОРМА"
	for mp in MAP_META:
		if str(mp["id"]) == _selected_map:
			map_name = str(mp.get("name_en" if is_en else "name", mp["name"])).to_upper()
			break
	var mode_name := _mode_title(_selected_mode)
	var mission_tag := ""
	if _selected_mode == Global.PlayMode.COMBAT:
		var d_tag := "%s/%d+" % [Global.get_difficulty_name(), _mobile_airframe_budget()]
		if _selected_special > 0:
			mission_tag = " · %s-%02d (%s) · %s" % [
				"OP" if MenuUI.is_english() else "СО",
				_selected_special,
				Global.get_special_mission_name(_selected_special),
				d_tag,
			]
		else:
			mission_tag = " · TAC-%02d · %s" % [_selected_mission, d_tag]
	var dname := MenuUI.translate_text(DroneCatalog.get_drone_name(Global.drone_preset))
	var selector := _play_caption.get_parent().get_node_or_null("WeaponSelectorRow") as Control
	if selector != null:
		selector.visible = _selected_mode == Global.PlayMode.COMBAT
	var detail := ("%s%s // CRAFT: %s" if is_en else "%s%s // ДРОН: %s") % [mode_name, mission_tag, dname]
	_play_caption.configure(_selected_mode, is_en, map_name, detail)
	var spec := MissionCatalog.get_spec(_selected_mode, _selected_mission, _selected_special, _selected_map, is_en, Global.difficulty)
	if _mission_intel_title != null and is_instance_valid(_mission_intel_title):
		_mission_intel_title.text = "[%s] %s  ·  %s" % [
			str(spec.get("code", "")),
			str(spec.get("title", "")),
			str(spec.get("map_brief", "")),
		]
		if _selected_mode != Global.PlayMode.COMBAT:
			_mission_intel_title.text = "%s  ·  %s" % [map_name, mode_name]
	if _mission_intel_reward != null and is_instance_valid(_mission_intel_reward):
		_mission_intel_reward.text = "CR · XP" if is_en else "МОН. · XP"
	const Summary := preload("res://GUI/mobile/ArcadeSummary.gd")
	var course := Global.get_training_record(_selected_map) if _selected_mode == Global.PlayMode.TRAINING else {}
	if _mission_intel_stages != null and is_instance_valid(_mission_intel_stages):
		var st_parts: PackedStringArray = []
		for s_item in spec.get("stages", []):
			st_parts.append(str(s_item))
		_mission_intel_stages.text = ("STAGES: " if is_en else "ЕТАПИ: ") + "  →  ".join(st_parts)
		if _selected_mode == Global.PlayMode.TUTORIAL:
			_mission_intel_stages.text = "Take off  →  Hover  →  Fly through a gate" if is_en else "Злетіть  →  Зависніть  →  Пролетіть крізь ворота"
		elif _selected_mode == Global.PlayMode.TRAINING:
			var progress := Summary.goal(course, is_en)
			_mission_intel_stages.text = progress.hint
			_mission_intel_reward.text = progress.badge
	if _mission_intel_rules != null and is_instance_valid(_mission_intel_rules):
		if _selected_mode == Global.PlayMode.TRAINING:
			_mission_intel_rules.text = Summary.sprint(course, is_en)
			_mission_intel_rules.visible = not _mission_intel_rules.text.is_empty()
			_mission_intel_rules.add_theme_color_override("font_color", Summary.sprint_color(course))
			return
		_mission_intel_rules.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
		_mission_intel_rules.visible = _selected_mode == Global.PlayMode.COMBAT
		_mission_intel_rules.text = ("%s: %s   |   %s: %s" % [
			"WIN" if is_en else "ПЕРЕМОГА",
			str(spec.get("win_condition", "")),
			"FAIL" if is_en else "ПОРАЗКА",
			str(spec.get("fail_condition", "")),
		])


func _update_play_modes(row: HBoxContainer) -> void:
	var only_freestyle := _is_freestyle_map(_selected_map)
	if only_freestyle and _selected_mode != Global.PlayMode.TRAINING:
		_selected_mode = Global.PlayMode.TRAINING
		_selected_special = 0
	for c in row.get_children():
		if c is Button and c.has_meta("mode_id"):
			var mid := int(c.get_meta("mode_id", -1))
			# На нафтовій платформі доступний тільки Фрістайл; на бойових картах усі режими видимі.
			if only_freestyle:
				c.visible = (mid == Global.PlayMode.TRAINING)
			else:
				c.visible = true
			_apply_button_primary_style(c, mid == _selected_mode)
	_refresh_mobile_mission_strip()
	_update_play_caption()


func _update_map_cards(row: HBoxContainer) -> void:
	var is_en := MenuUI.is_english()
	for c in row.get_children():
		var mid := str(c.get_meta("map_id", ""))
		var is_sel := (mid == _selected_map)
		c.add_theme_stylebox_override("panel", _panel_style(
			Color(0.085, 0.080, 0.048, 0.96) if is_sel else VoltThemeScript.SURFACE,
			VoltThemeScript.YELLOW if is_sel else VoltThemeScript.BORDER,
			3 if is_sel else 1,
			14
		))
		var b: Button = c.get_meta("btn", null) as Button
		if b != null:
			var uid := Progress.map_unlock_id(mid)
			var cost := Progress.price_of(uid)
			if not FullVersion.allows(uid):
				b.icon = MenuIcons.icon_lock(VoltThemeScript.YELLOW, 18)
				b.text = "FULL VERSION" if is_en else "ПОВНА ВЕРСІЯ"
			elif not Progress.is_unlocked(uid) and cost > 0:
				b.icon = MenuIcons.icon_lock(VoltThemeScript.YELLOW, 16)
				b.add_theme_constant_override("h_separation", _gap(6))
				if _pending_unlock_id == uid:
					b.text = ("TAP · %d?" if is_en else "ЩЕ РАЗ · %d?") % cost
				else:
					b.text = ("%d CR" if is_en else "%d МОН.") % cost
			else:
				b.icon = MenuIcons.icon_check(VoltThemeScript.TEXT_DARK, 16) if is_sel else null
				b.add_theme_constant_override("h_separation", _gap(6))
				b.text = ("SELECTED" if is_sel else "SELECT") if is_en \
						else ("ОБРАНО" if is_sel else "ОБРАТИ")
			_apply_button_primary_style(b, is_sel)
		var card_content := c.get_child(0) as VBoxContainer if c.get_child_count() > 0 else null
		if card_content != null:
			for child in card_content.get_children():
				if child is Label and child.has_meta("map_text_ua"):
					var label := child as Label
					label.text = str(label.get_meta("map_text_en" if is_en else "map_text_ua"))
	_update_play_caption()


func _open_drone_workshop(preset_idx: int) -> void:
	if _async_load_active or _handing_off_loading:
		return
	_flush_pending_menu_saves()
	Global.workshop_return_scene = "res://GUI/mobile/MobileMenu.tscn"
	Global.workshop_initial_preset = clampi(preset_idx, 0, maxi(DroneCatalog.count() - 1, 0))
	DroneCatalog.flush_prefetch()
	if _prefetch_timer != null and is_instance_valid(_prefetch_timer):
		_prefetch_timer.stop()
	_set_viewport_3d_active(_hero_viewport, false)
	_set_viewport_3d_active(_hangar_viewport, false)
	_set_viewport_3d_active(_radio_viewport, false)
	var sl := get_node_or_null("/root/SceneLoader")
	if sl != null and sl.has_method("start_menu_load"):
		if bool(sl.call("start_menu_load", WORKSHOP_SCENE)):
			return
	get_tree().change_scene_to_file(WORKSHOP_SCENE)


func _launch(combat_training: bool = false) -> void:
	if not FullVersion.allows(Progress.map_unlock_id(_selected_map)) \
			or not FullVersion.allows(Progress.drone_unlock_id(1 if combat_training else Global.drone_preset)) \
			or (_selected_mode == Global.PlayMode.COMBAT and not FullVersion.mission_allowed(_selected_mission, _selected_special)):
		FullVersion.show_offer()
		return
	if _async_load_active or _handing_off_loading:
		return
	_flush_pending_menu_saves()
	Global.combat_training = combat_training
	if combat_training:
		# Unified proving ground + GRIM-7M (a combat airframe with a real
		# payload release).  The guide replaces the freestyle ring course.
		_selected_mode = Global.PlayMode.TRAINING
		_selected_map = "ruins"
		_selected_special = 0
		Global.special_mission = 0
		DroneCatalog.apply(1)
	# Нафтова платформа — тільки фрістайл; на бойових картах у режимі БОЙОВІ авто-підбираємо бойовий дрон.
	elif _is_freestyle_map(_selected_map):
		_selected_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		_selected_special = 0
		Global.special_mission = 0
	_selected_mode = Global.sanitize_play_mode(_selected_mode)
	Global.play_mode = _selected_mode
	if _selected_mode == Global.PlayMode.COMBAT:
		if not DroneCatalog.is_combat(Global.drone_preset):
			DroneCatalog.apply(DroneCatalog.first_combat_index())
		Global.special_mission = _selected_special
		if _selected_special > 0:
			Global.combat_mission = 1
		else:
			if not Global.is_mission_unlocked(_selected_mission):
				_selected_mission = 1 if Global.campaign_is_complete() else Global.campaign_unlocked_mission()
			Global.combat_mission = _selected_mission
	else:
		Global.special_mission = 0
	# The non-airport tutorial strip lives on the Ruins map.
	if _selected_mode == Global.PlayMode.TUTORIAL and not _is_freestyle_map(_selected_map) \
			and _selected_map != "airport" and _selected_map != "ruins":
		_selected_map = "ruins"
	Global.menu_settings["selected_map"] = _selected_map
	Global.menu_settings["selected_mode"] = _selected_mode
	Global.menu_settings["selected_mission"] = _selected_mission
	Global.menu_settings["selected_special"] = _selected_special
	Global.menu_settings["drone_preset"] = Global.drone_preset
	Global.save_menu_settings()
	var scenes := {
		"airport": "res://sceneries/AirportLevel.tscn",
		"oilrig": "res://sceneries/OilRigLevel.tscn",
		"lis_forest_freestyle": "res://sceneries/LisLevel.tscn",
		"ruins": "res://sceneries/RuinsLevel.tscn",
	}
	var launch_map := "ruins" if (_selected_mode == Global.PlayMode.TUTORIAL and not _is_freestyle_map(_selected_map) and _selected_map != "airport" and _selected_map != "ruins") else _selected_map
	var path: String = scenes.get(launch_map, "res://sceneries/LisLevel.tscn")

	# Ensure QuadSettings has the active mobile rate profile applied for flight
	var tc := get_node_or_null("/root/TouchControls")
	var active_tab: String = "touch" if (tc != null and (tc.get("touch_mode") == true)) else "radio"
	_sync_profile_to_quad(active_tab)

	# Stop menu ambient / music, pause 3D viewports, and release prefetch before loading level.
	Global.chain_briefing_pending = false
	Audio.prepare_for_map_load()
	DroneCatalog.flush_prefetch()
	if _prefetch_timer != null and is_instance_valid(_prefetch_timer):
		_prefetch_timer.stop()
	_set_viewport_3d_active(_hero_viewport, false)
	_set_viewport_3d_active(_hangar_viewport, false)
	_set_viewport_3d_active(_radio_viewport, false)
	_async_load_active = false
	_async_load_path = ""
	var scene_loader := get_node_or_null("/root/SceneLoader")
	if scene_loader != null and scene_loader.has_method("start_level_load"):
		var started := bool(scene_loader.call("start_level_load", path, launch_map,
				_selected_mode, _selected_mission, Global.get_difficulty_name(), false))
		_handing_off_loading = started
		if not started:
			_set_viewport_3d_active(_hero_viewport, true)
		return
	_handing_off_loading = true
	var async_loader := load("res://scripts/util/async_scene_loader.gd")
	if async_loader != null:
		async_loader.call("load_level_async", get_tree(), path, launch_map,
				_selected_mode, _selected_mission, Global.get_difficulty_name(), false)
		return
	var overlay: Dictionary = LoadingScreen.build(_selected_mode, _selected_mission,
			launch_map, Global.get_difficulty_name(), true)
	_loading_layer = overlay.get("layer") as CanvasLayer
	_async_loading_bar = overlay.get("bar") as ProgressBar
	if _loading_layer != null:
		get_tree().root.add_child(_loading_layer)
	LoadingScreen.set_progress(get_tree(), 45.0)
	await get_tree().process_frame
	if not is_inside_tree():
		_handing_off_loading = false
		return
	get_tree().call_deferred("change_scene_to_file", path)
	return


## Deprecated: MobileMenu delegates all loading to the /root/SceneLoader autoload.
func _poll_async_load() -> void:
	_async_load_active = false
	_async_load_path = ""


# ---------------------------------------------------------------- HANGAR / DRONE SHOWROOM
func _build_drone() -> void:
	var screen := _make_screen("drone")
	var v := VBoxContainer.new()
	_hangar_page = v
	_style_page = VBoxContainer.new()
	_style_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_make_screen("styles").add_child(_style_page)
	_style_title = _label("", 22, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	_style_title.clip_text = true
	_style_page.add_child(_style_title)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", _gap(8))
	screen.add_child(v)

	var is_en := MenuUI.is_english()
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", _gap(12))
	v.add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", _gap(2))
	hdr.add_child(title_box)
	title_box.add_child(_label("АНГАР ДРОНІВ", 22, VoltThemeScript.TEXT, VoltThemeScript.font_display()))
	title_box.add_child(_label("Оберіть борт для бойових завдань та тренувань", 12, VoltThemeScript.STONE_DIM))

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", _gap(12))
	v.add_child(cols)

	# --- Left Column: Filter Pills + All-16 Drones Scrollable List ---
	_showroom = cols
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size.x = _fs(340)
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", _gap(6))
	cols.add_child(left_col)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", _gap(6))
	left_col.add_child(filter_row)

	var filter_btns := {}
	_hangar_filter_btns.clear()
	var filter_defs := [
		["all", "ALL" if is_en else "УСІ"],
		["combat", "COMBAT" if is_en else "БОЙОВІ"],
		["freestyle", "FREESTYLE" if is_en else "ФРІСТАЙЛ"],
	]
	for fd in filter_defs:
		var fk := str(fd[0])
		var fb := _button(str(fd[1]), 40, fk == "all")
		fb.set_meta("ua", "УСІ" if fk == "all" else ("БОЙОВІ" if fk == "combat" else "ФРІСТАЙЛ"))
		fb.set_meta("en", "ALL" if fk == "all" else ("COMBAT" if fk == "combat" else "FREESTYLE"))
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.add_theme_font_size_override("font_size", _fs(13))
		fb.pressed.connect(func():
			for key_f in filter_btns.keys():
				var btn_f: Button = filter_btns[key_f]
				if btn_f != null and is_instance_valid(btn_f):
					VoltThemeScript.apply_button_variant(btn_f, "primary" if str(key_f) == fk else "secondary", 8)
			if _hangar_list_container != null and is_instance_valid(_hangar_list_container):
				for row_c in _hangar_list_container.get_children():
					if row_c is Button:
						var didx: int = int(row_c.get_meta("drone_idx", -1))
						var is_fs_drone: bool = DroneCatalog.is_uman(didx)
						row_c.visible = (fk == "all") \
								or (fk == "freestyle" and is_fs_drone) \
								or (fk == "combat" and not is_fs_drone)
		)
		filter_row.add_child(fb)
		filter_btns[fk] = fb
		_hangar_filter_btns[fk] = fb

	var list_card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 14)
	list_card.custom_minimum_size.x = _fs(340)
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_card.clip_contents = true
	left_col.add_child(list_card)

	var scroll := ScrollContainer.new()
	scroll.name = "HangarScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone = 4
	scroll.follow_focus = false
	list_card.add_child(scroll)
	_hangar_scroll = scroll
	scroll.gui_input.connect(_on_hangar_scroll_gui_input.bind(scroll))

	_hangar_list_container = VBoxContainer.new()
	_hangar_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hangar_list_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_hangar_list_container.add_theme_constant_override("separation", _gap(6))
	scroll.add_child(_hangar_list_container)

	var allowed := DroneCatalog.allowed_for_map(_selected_map)
	if allowed.is_empty():
		allowed.append(0)
	if allowed.find(Global.drone_preset) < 0:
		DroneCatalog.apply(allowed[0])
	_hangar_preview_idx = Global.drone_preset
	# Keep locked airframes available for 3D inspection.
	var hangar_list: Array[int] = allowed.duplicate()
	for idx_all in DroneCatalog.menu_display_order():
		var duid := Progress.drone_unlock_id(idx_all)
		if (Progress.price_of(duid) > 0 or FullVersion.enabled) and not hangar_list.has(idx_all) and DroneCatalog.is_preset_available(idx_all):
			hangar_list.append(idx_all)

	for i in hangar_list:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, _fs(64))
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("drone_idx", i)

		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_theme_constant_override("margin_left", _fs(12))
		m.add_theme_constant_override("margin_right", _fs(10))
		m.add_theme_constant_override("margin_top", _fs(6))
		m.add_theme_constant_override("margin_bottom", _fs(6))
		btn.add_child(m)

		var bv := VBoxContainer.new()
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_theme_constant_override("separation", _gap(2))
		m.add_child(bv)

		var title_lbl := Label.new()
		title_lbl.name = "TitleLabel"
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
		title_lbl.add_theme_font_size_override("font_size", _fs(14))
		bv.add_child(title_lbl)

		var tag_lbl := Label.new()
		tag_lbl.name = "TagLabel"
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
		tag_lbl.add_theme_font_size_override("font_size", _fs(10))
		bv.add_child(tag_lbl)

		var cur_i := i
		btn.gui_input.connect(_on_hangar_scroll_gui_input.bind(scroll))
		btn.pressed.connect(func():
			# A vertical swipe that started on a row must scroll the hangar,
			# not select the drone under the finger.
			if _hangar_scroll_drag_dist > 18.0:
				return
			if _hangar_preview_idx != cur_i:
				_pending_unlock_id = ""
				if _current == "styles":
					_style_drafts[_hangar_preview_idx] = _trial
					_trial = _style_drafts.get(cur_i, {})
			_hangar_preview_idx = cur_i
			var total := hangar_list.size()
			var pos: int = maxi(hangar_list.find(cur_i), 0)
			DroneCatalog.prefetch_model(hangar_list[(pos + 1) % total])
			DroneCatalog.prefetch_model(hangar_list[(pos - 1 + total) % total])
			var row_uid := Progress.drone_unlock_id(cur_i)
			if _current != "styles" and not FullVersion.allows(row_uid):
				FullVersion.show_offer()
			if _current != "styles" and Progress.is_unlocked(row_uid):
				Global.drone_preset = cur_i
				Global.menu_settings["drone_preset"] = cur_i
				DroneCatalog.apply(cur_i)
				if _selected_mode == Global.PlayMode.COMBAT and not DroneCatalog.is_combat(cur_i):
					_selected_mode = Global.PlayMode.TRAINING
					Global.play_mode = Global.PlayMode.TRAINING
					Global.combat_training = false
					_selected_special = 0
					Global.special_mission = 0
					Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
					Global.menu_settings["selected_special"] = 0
				Global.save_menu_settings()
				_hero_loaded_preset = -1
				_hero_loading_preset = -1
				if _play_modes_row != null:
					_update_play_modes(_play_modes_row)
				_load_hero_model(cur_i)
				_update_play_caption()
			_load_hangar_model(cur_i)
			_update_hangar_info(cur_i)
			_update_hangar_list_styles()
			_sync_weapon_selector_ui()
		)
		_hangar_list_container.add_child(btn)

	_update_hangar_list_styles()

	# --- Right Column: 3D Turntable Showroom ---
	var showroom_card := _panel(Color(0.047, 0.047, 0.055, 0.94), VoltThemeScript.BORDER, 1, 16)
	showroom_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showroom_card.clip_contents = true
	cols.add_child(showroom_card)

	var wm_wrap := CenterContainer.new()
	wm_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wm_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showroom_card.add_child(wm_wrap)

	_hangar_watermark = Label.new()
	_hangar_watermark.text = "GRIM-7"
	_hangar_watermark.add_theme_font_override("font", VoltThemeScript.font_display())
	_hangar_watermark.add_theme_font_size_override("font_size", _fs(56))
	_hangar_watermark.add_theme_color_override("font_color", Color(0.918, 0.906, 0.875, 0.055))
	_hangar_watermark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm_wrap.add_child(_hangar_watermark)

	_hangar_container = SubViewportContainer.new()
	_hangar_container.stretch = true
	_hangar_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hangar_container.mouse_filter = Control.MOUSE_FILTER_PASS
	_hangar_container.gui_input.connect(_on_hangar_gui_input)
	showroom_card.add_child(_hangar_container)

	_hangar_viewport = SubViewport.new()
	_hangar_viewport.own_world_3d = true
	_hangar_viewport.transparent_bg = true
	var hangar_low_aa := Graphics.is_eco_mode() or _is_real_mobile_hw()
	_hangar_viewport.msaa_3d = Viewport.MSAA_DISABLED if hangar_low_aa else Viewport.MSAA_2X
	_hangar_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if hangar_low_aa else Viewport.SCREEN_SPACE_AA_FXAA
	_hangar_viewport.scaling_3d_scale = 0.75 if hangar_low_aa else 1.0
	_hangar_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if hangar_low_aa else Viewport.ANISOTROPY_8X
	_hangar_viewport.use_debanding = true
	_hangar_viewport.positional_shadow_atlas_size = 1024
	_hangar_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_hangar_container.add_child(_hangar_viewport)

	_hangar_camera = Camera3D.new()
	_hangar_camera.fov = 30.0
	_hangar_camera.current = true
	_hangar_viewport.add_child(_hangar_camera)

	_hangar_holder = Node3D.new()
	_hangar_viewport.add_child(_hangar_holder)
	_hangar_3d_built = false

	# Overlay UI on top of 3D Showroom
	var overlay := MarginContainer.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		overlay.add_theme_constant_override("margin_%s" % side, _gap(10))
	showroom_card.add_child(overlay)

	var ov_box := VBoxContainer.new()
	ov_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(ov_box)

	# Top Specs Overlay
	var info_panel := _panel(Color(0.031, 0.031, 0.036, 0.88), VoltThemeScript.BORDER_STRONG, 1, 12)
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_box.add_child(info_panel)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_theme_constant_override("separation", _gap(2))
	info_panel.add_child(info_v)

	var info_top := HBoxContainer.new()
	info_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(info_top)

	_hangar_drone_name = _label("«ГРІМ-7»", 20, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	_hangar_drone_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hangar_drone_name.clip_text = true
	_hangar_drone_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_top.add_child(_hangar_drone_name)

	# Decorative 360° pill removed from Hangar (swipe orbit works directly).

	_hangar_drone_tag = _label("ТАКТИЧНИЙ 8–10\" • FPV", 11, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_hangar_drone_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hangar_drone_tag.clip_text = true
	_hangar_drone_tag.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_v.add_child(_hangar_drone_tag)
	_hangar_specs_lbl = _label("МАСА: 1400 г • TWR: 3.5:1 • МОТОРИ: 1350 KV",
			10, VoltThemeScript.STONE_DIM, VoltThemeScript.font_mono())
	_hangar_specs_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hangar_specs_lbl.clip_text = true
	_hangar_specs_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_v.add_child(_hangar_specs_lbl)
	info_v.add_child(_build_weapon_row("hangar"))
	info_v.add_child(_build_perf_bars_row(_hangar_perf_bars))
	info_v.add_child(_build_tilt_row("hangar"))

	ov_box.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	# Centered Bottom Selection Bar (responsive width so buttons never clip on any phone)
	var sel_bar := HBoxContainer.new()
	sel_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sel_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	sel_bar.add_theme_constant_override("separation", _gap(8))
	ov_box.add_child(sel_bar)

	_hangar_select_btn = _button("ОБРАТИ ЦЕЙ ДРОН", 48, true)
	_hangar_select_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hangar_select_btn.custom_minimum_size = Vector2(_fs(180), _fs(48))
	_hangar_select_btn.clip_text = true
	_hangar_select_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hangar_select_btn.add_theme_constant_override("h_separation", _gap(6))
	_hangar_select_btn.pressed.connect(_on_hangar_choose_pressed)
	sel_bar.add_child(_hangar_select_btn)
	_build_paint_controls(ov_box, info_panel, sel_bar)

	var hangar_ws_btn := _button("WORKSHOP" if is_en else "МАЙСТЕРНЯ", 48, false, "secondary")
	hangar_ws_btn.name = "HangarWorkshopButton"
	_hangar_workshop_btn = hangar_ws_btn
	hangar_ws_btn.icon = MenuIcons.icon_wrench(VoltThemeScript.YELLOW, 18)
	hangar_ws_btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hangar_ws_btn.expand_icon = false
	hangar_ws_btn.add_theme_constant_override("h_separation", _gap(6))
	hangar_ws_btn.add_theme_font_size_override("font_size", _fs(14))
	hangar_ws_btn.custom_minimum_size = Vector2(_ui_sz(164), _fs(48))
	hangar_ws_btn.pressed.connect(func(): _open_drone_workshop(_hangar_preview_idx))
	sel_bar.add_child(hangar_ws_btn)

	var hangar_shell_btn := _button("", 48, false, "secondary")
	_hangar_shell_btn = hangar_shell_btn
	hangar_shell_btn.name = "HangarShellSpinButton"
	hangar_shell_btn.icon = MenuIcons.icon_rotate(VoltThemeScript.YELLOW, 20)
	hangar_shell_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hangar_shell_btn.expand_icon = false
	hangar_shell_btn.custom_minimum_size = Vector2(_ui_sz(48), _fs(48))
	hangar_shell_btn.tooltip_text = "Скид гільз" if not is_en else "Roll & drop shells"
	hangar_shell_btn.pressed.connect(func():
		if _hangar_diorama != null and is_instance_valid(_hangar_diorama):
			_hangar_diorama.apply_swipe_spin(0.45)
	)
	sel_bar.add_child(hangar_shell_btn)

	_update_hangar_info(_hangar_preview_idx)


const STYLE_NAMES := {
	"stock": ["Заводський", "Stock"], "ice": ["Крига", "Ice"], "sun": ["Сонце", "Sun"],
	"ember": ["Жар", "Ember"], "berry": ["Малина", "Berry"], "aqua": ["Бірюза", "Aqua"],
	"sky": ["Небо", "Sky"], "violet": ["Фіалка", "Violet"], "mint": Paint.REWARD_NAMES.mint,
	"ink": ["Індиго", "Indigo"], "ruby": ["Рубін", "Ruby"], "jade": ["Нефрит", "Jade"],
	"copper": Paint.REWARD_NAMES.copper, "gold": Paint.REWARD_NAMES.gold,
	"none": ["Без", "None"], "racing": ["Смуги", "Stripes"], "checks": ["Шахи", "Checks"],
	"chevron": ["Шеврон", "Chevron"], "bolt": ["Блискавка", "Bolt"],
	"shard": ["Грані", "Facets"], "pulse": ["Пульс", "Pulse"], "drift": ["Хвилі", "Waves"],
	"fox": ["Лис", "Fox"], "orbit": ["Орбіта", "Orbit"], "fang": ["Ікла", "Fangs"],
	"bot": ["Бот", "Bot"], "flare": ["Полум’я", "Flame"]
}


func _build_paint_controls(overlay: VBoxContainer, specs: Control, actions: HBoxContainer) -> void:
	_paint_specs = specs
	_paint_btn = _button("", 48)
	_paint_btn.name = "HangarPaint"
	_paint_btn.pressed.connect(func(): _show("drone" if _current == "styles" else "styles"))
	actions.add_child(_paint_btn)
	_style_reset = _button("", 48)
	_style_reset.pressed.connect(func():
		_trial.clear()
		_render_trial()
		_refresh_paint()
	)
	actions.add_child(_style_reset)
	_style_save = _button("", 48, true)
	_style_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_save.pressed.connect(func():
		if not FullVersion.style_allowed(false):
			FullVersion.show_offer()
			return
		if Paint.save(_hangar_preview_idx, _trial_values()):
			_trial.clear()
			_render_trial()
			_refresh_paint()
			var hero := _hero_holder.get_node_or_null("DroneModel") as Node3D if is_instance_valid(_hero_holder) else null
			if hero and hero.get_meta("preset_idx", -1) == _hangar_preview_idx:
				Paint.apply(hero, _hangar_preview_idx)
		else:
			_style_status.text = "Could not save locally" if MenuUI.is_english() else "Не вдалося зберегти на пристрої"
	)
	actions.add_child(_style_save)
	_paint_panel = _panel(Color("10131af5"), VoltThemeScript.BORDER_STRONG, 1, 12)
	_paint_panel.hide()
	overlay.add_child(_paint_panel)
	overlay.move_child(_paint_panel, 1)
	var rows := VBoxContainer.new()
	_paint_panel.add_child(rows)
	var tabs := HBoxContainer.new()
	rows.add_child(tabs)
	for part in Paint.PARTS:
		var tab := _button("", 40)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", _fs(13))
		VoltThemeScript.apply_button_variant(tab, "secondary", 8, _gap(3), _gap(2))
		tab.pressed.connect(func():
			_paint_part = part
			_refresh_paint()
			_fit_hangar_camera()
		)
		tabs.add_child(tab)
		_paint_tabs[part] = tab
	var palette := HBoxContainer.new()
	palette.add_theme_constant_override("separation", _gap(4))
	rows.add_child(palette)
	for key in STYLE_NAMES:
		var chip := _button("", 44)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", _fs(13))
		chip.pressed.connect(_choose_paint.bind(key))
		palette.add_child(chip)
		_paint_swatches[key] = chip
	_placement_row = HBoxContainer.new()
	_placement_row.add_theme_constant_override("separation", _gap(10))
	rows.add_child(_placement_row)
	for field in Paint.PLACEMENT:
		var limits: Array = Paint.PLACEMENT[field]
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 0)
		_placement_row.add_child(column)
		var caption := _label("", 13, VoltThemeScript.TEXT)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		_placement_labels[field] = caption
		var slider := _slider(limits[2], limits[0], limits[1], 1, _move_sticker.bind(field))
		slider.custom_minimum_size.y = _ui_sz(34)
		column.add_child(slider)
		_placement_sliders[field] = slider
	_placement_reset = _button("", 40)
	VoltThemeScript.apply_button_variant(_placement_reset, "secondary", 8, _gap(6), _gap(2))
	_placement_reset.add_theme_font_size_override("font_size", _fs(13))
	_placement_reset.pressed.connect(func():
		for field in Paint.PLACEMENT:
			_trial[field] = Paint.PLACEMENT[field][2]
		_render_trial()
		_refresh_paint()
	)
	_placement_row.add_child(_placement_reset)
	_style_status = _label("", 14, VoltThemeScript.YELLOW)
	_style_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_style_status)


func _trial_values() -> Dictionary:
	var values := Paint.choices(_hangar_preview_idx)
	for part in _trial:
		if Paint.available(_hangar_preview_idx, part):
			values[part] = _trial[part]
	return values


func _move_sticker(value: float, field: String) -> void:
	_trial[field] = roundi(value)
	var model := _hangar_holder.get_node_or_null("DroneModel") as Node3D
	if model and model.get_meta("preset_idx", -1) == _hangar_preview_idx:
		Paint.position_sticker(model, _hangar_preview_idx, _trial_values())
	_refresh_paint(true)


func _refresh_paint(placing := false) -> void:
	if not is_instance_valid(_paint_btn):
		return
	var english := MenuUI.is_english()
	var lang := int(english)
	var studio := _paint_panel.visible
	_paint_specs.visible = not studio
	_hangar_select_btn.visible = not studio
	_hangar_shell_btn.visible = not studio
	if _hangar_workshop_btn != null and is_instance_valid(_hangar_workshop_btn):
		_hangar_workshop_btn.visible = not studio
		_hangar_workshop_btn.text = "WORKSHOP" if english else "МАЙСТЕРНЯ"
	_style_reset.visible = studio
	_style_save.visible = studio
	_paint_btn.text = ("HANGAR" if english else "АНГАР") if studio else ("STUDIO" if english else "СТИЛЬ")
	if not studio:
		return
	_style_title.text = ("STYLE STUDIO   /   " if english else "СТУДІЯ СТИЛЮ   /   ") + MenuUI.translate_text(DroneCatalog.get_drone_name(_hangar_preview_idx))
	_style_reset.text = "REVERT" if english else "СКАСУВАТИ"
	if not Paint.available(_hangar_preview_idx, _paint_part):
		_paint_part = "body"
	var labels := ["FRAME", "PROPS", "MOTORS", "PATTERN", "PATTERN INK", "STICKER"] if english else ["КОРПУС", "ГВИНТИ", "МОТОРИ", "ВІЗЕРУНОК", "КОЛІР УЗОРУ", "НАКЛЕЙКА"]
	for i in Paint.PARTS.size():
		var part: String = Paint.PARTS[i]
		var tab: Button = _paint_tabs[part]
		tab.visible = Paint.available(_hangar_preview_idx, part)
		tab.text = labels[i]
		tab.add_theme_color_override("font_color", VoltThemeScript.YELLOW if part == _paint_part else VoltThemeScript.TEXT)
	var values := _trial_values()
	var selected: String = values[_paint_part]
	var ink_tab := _paint_part == "pattern_color"
	var auto_label := "Auto" if english else "Авто"
	_placement_row.visible = _paint_part == "sticker" and selected != "none"
	if _placement_row.visible:
		_placement_reset.text = "RESET" if english else "СКИНУТИ"
		var captions := ["Size", "Left / Right", "Up / Down"] if english else ["Розмір", "Ліворуч / праворуч", "Вгору / вниз"]
		var i := 0
		for field in Paint.PLACEMENT:
			_placement_sliders[field].set_value_no_signal(values[field])
			_placement_labels[field].text = "%s  %d%%" % [captions[i], values[field]]
			i += 1
	var count := Global.course_finishes()
	var threshold := 0
	for key in values.values():
		if key is String and not FullVersion.enabled:
			threshold = maxi(threshold, int(Paint.REWARDS.get(key, 0)))
	var locked := not Progress.is_unlocked(Progress.drone_unlock_id(_hangar_preview_idx))
	var saved := values == Paint.choices(_hangar_preview_idx)
	_style_save.disabled = locked or saved or threshold > count
	_style_save.text = "SAVE" if english else "ЗБЕРЕГТИ"
	if locked or threshold > count:
		_style_save.text = "PREVIEW ONLY" if english else "ЛИШЕ ПЕРЕГЛЯД"
	elif saved:
		_style_save.text = "SAVED" if english else "ЗБЕРЕЖЕНО"
	var hint := "Drag to rotate" if english else "Проведіть по моделі для обертання"
	if threshold > count:
		hint = ("Finishes on all courses  %d / %d" if english else "Фініші на всіх трасах  %d / %d") % [count, threshold]
	elif locked:
		hint = "Unlock this drone in the hangar" if english else "Відкрийте дрон в ангарі"
	elif not FullVersion.enabled and selected in Paint.REWARDS:
		hint = ("Reward for %d finishes" if english else "Нагорода за фініші • %d") % Paint.REWARDS[selected]
	elif ink_tab and values.pattern == "none":
		hint = "Select a pattern to see the color" if english else "Виберіть візерунок, щоб побачити колір"
	if not FullVersion.style_allowed(false):
		_style_save.disabled = false
		_style_save.text = "FULL VERSION" if english else "ПОВНА ВЕРСІЯ"
		hint = "Preview only" if english else "Лише перегляд"
	var title: String = auto_label if ink_tab and selected == "stock" else STYLE_NAMES[selected][lang]
	_style_status.text = "%s   ·   %s" % [title, hint]
	if placing:
		return
	for key in _paint_swatches:
		var chip: Button = _paint_swatches[key]
		chip.visible = key in Paint.options(_paint_part)
		if not chip.visible:
			continue
		var tint: bool = key in Paint.COLORS and key != "stock"
		var graphic: bool = key != "none" and _paint_part in ["pattern", "sticker"]
		chip.tooltip_text = auto_label if ink_tab and key == "stock" else STYLE_NAMES[key][lang]
		var box := StyleBoxFlat.new()
		box.bg_color = Paint.COLORS[key] if tint else Color("333842")
		box.set_corner_radius_all(_gap(7))
		box.set_border_width_all(_gap(3) if key == selected else 0)
		box.border_color = Color.WHITE if tint else VoltThemeScript.YELLOW
		for state in ["normal", "hover", "pressed", "focus"]:
			chip.add_theme_stylebox_override(state, box)
		var paid_color := FullVersion.enabled and not FullVersion.owned and tint
		var reward_locked := not FullVersion.enabled and count < int(Paint.REWARDS.get(key, 0))
		chip.icon = MenuIcons.icon_lock(Color("11151b") if box.bg_color.get_luminance() > 0.46 else Color.WHITE, 15) if paid_color or reward_locked else null
		chip.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.expand_icon = graphic
		if graphic:
			chip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			chip.icon = Paint.Art.texture(key, true)
			chip.add_theme_constant_override("icon_max_width", _ui_sz(36))
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
				chip.add_theme_color_override(state, Color.WHITE)
		chip.text = ("STD" if english else "СТД") if key == "stock" else ("" if tint else STYLE_NAMES[key][lang])
		if graphic:
			chip.text = ""
		elif ink_tab and key == "stock":
			chip.text = auto_label
		if tint and key == selected and chip.icon == null:
			chip.text = "●"
		for state in ["font_color", "font_hover_color", "font_pressed_color"]:
			chip.add_theme_color_override(state, Color("11151b") if tint and box.bg_color.get_luminance() > 0.46 else Color.WHITE)


func _choose_paint(key: String) -> void:
	_trial[_paint_part] = key
	_render_trial()
	_refresh_paint()


func _render_trial() -> void:
	if is_instance_valid(_hangar_holder):
		if _current != "styles" and DroneCustomizationScript.has_custom_config(_hangar_preview_idx):
			return
		var model := _hangar_holder.get_node_or_null("DroneModel") as Node3D
		if model and model.get_meta("preset_idx", -1) == _hangar_preview_idx:
			Paint.apply(model, _hangar_preview_idx, _trial_values())


func _ensure_radio_3d_loaded() -> void:
	if _radio_3d_loaded:
		return
	if _radio_viewport == null or not is_instance_valid(_radio_viewport):
		return
	_radio_3d_loaded = true
	var radio_scn = load("res://GUI/ControlsMenuRadioTransmitter.tscn")
	if radio_scn != null:
		_radio = radio_scn.instantiate()
		_radio.set_meta("studio_env", true)
		_radio_viewport.add_child(_radio)
		_radio.set("accept_input", false)
		var rim_tx := DirectionalLight3D.new()
		rim_tx.light_energy = 0.55
		rim_tx.light_color = VoltThemeScript.YELLOW
		_radio.add_child(rim_tx)
		rim_tx.look_at_from_position(Vector3(-1.4, 0.8, -1.6), Vector3.ZERO, Vector3.UP)


func _ensure_hangar_3d_world() -> void:
	if _hangar_3d_built:
		return
	if _hangar_viewport == null or not is_instance_valid(_hangar_viewport):
		return
	_hangar_3d_built = true
	_setup_hangar_3d_world()


func _setup_hangar_3d_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.78, 0.76)
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	if not Graphics.is_eco_mode() and QualityManager.level() >= 1:
		env.glow_enabled = true
		env.glow_intensity = 0.28
		env.glow_hdr_threshold = 1.25
		env.glow_bloom = 0.08
	var world := WorldEnvironment.new()
	world.environment = env
	world.set_meta("studio_env", true)
	_hangar_viewport.add_child(world)

	var key := DirectionalLight3D.new()
	key.light_energy = 2.55
	key.light_color = Color(1.0, 0.96, 0.88)
	key.shadow_enabled = true
	key.shadow_bias = 0.02
	key.directional_shadow_max_distance = 3.2
	_hangar_viewport.add_child(key)
	key.look_at_from_position(Vector3(2.5, 3.5, 2.8), Vector3.ZERO, Vector3.UP)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 1.35
	fill.light_color = Color(0.68, 0.78, 0.92)
	_hangar_viewport.add_child(fill)
	fill.look_at_from_position(Vector3(-2.8, 1.8, -2.0), Vector3.ZERO, Vector3.UP)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 1.65
	rim.light_color = Color(1.0, 0.89, 0.25)
	rim.rotation_degrees = Vector3(22.0, -142.0, 0.0)
	_hangar_viewport.add_child(rim)

	var front := DirectionalLight3D.new()
	front.light_energy = 0.95
	front.light_color = Color(0.92, 0.93, 0.95)
	front.rotation_degrees = Vector3(-12.0, 4.0, 0.0)
	_hangar_viewport.add_child(front)

	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.50
	cyl.bottom_radius = 0.54
	cyl.height = 0.018
	cyl.radial_segments = 48
	ring.mesh = cyl
	ring.position = Vector3(0.0, -0.1875, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.075, 0.078, 0.088)
	ring_mat.roughness = 0.72
	ring_mat.metallic = 0.35
	ring.material_override = ring_mat
	_hangar_viewport.add_child(ring)

	var h_ring := MeshInstance3D.new()
	var h_torus := TorusMesh.new()
	h_torus.inner_radius = 0.44
	h_torus.outer_radius = 0.48
	h_torus.rings = 48
	h_torus.ring_segments = 24
	h_ring.mesh = h_torus
	h_ring.scale = Vector3(1.0, 0.04, 1.0)
	h_ring.position = Vector3(0.0, -0.1770, 0.0)
	var h_ring_mat := StandardMaterial3D.new()
	h_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	h_ring_mat.albedo_color = VoltThemeScript.YELLOW
	h_ring.material_override = h_ring_mat
	_hangar_viewport.add_child(h_ring)
	_hangar_pad_rotator = _add_tactical_podium_details(_hangar_viewport, -0.1770, 0.50)
	_hangar_diorama = MenuDioramaStageScript.attach(_hangar_viewport, -0.1770, 0.50, Vector2(0.48, 0.76), false)

	_fit_hangar_camera()


func _add_tactical_podium_details(vp: Node, top_y: float, radius: float) -> Node3D:
	var pad_rotator := Node3D.new()
	pad_rotator.name = "TurntableDeckDetails"
	vp.add_child(pad_rotator)

	# Inner concentric calibration ring flush on the deck
	var inner_ring := MeshInstance3D.new()
	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = radius * 0.52
	inner_torus.outer_radius = radius * 0.55
	inner_torus.rings = 36
	inner_torus.ring_segments = 16
	inner_ring.mesh = inner_torus
	inner_ring.scale = Vector3(1.0, 0.03, 1.0)
	inner_ring.position = Vector3(0.0, top_y + 0.001, 0.0)
	var ir_mat := StandardMaterial3D.new()
	ir_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ir_mat.albedo_color = VoltThemeScript.YELLOW
	inner_ring.material_override = ir_mat
	pad_rotator.add_child(inner_ring)

	# 8 radial compass ticks + 4 outer corner lugs batched into 3 MultiMeshInstance3Ds (12 draws -> 3)
	var lug_mat := StandardMaterial3D.new()
	lug_mat.albedo_color = Color(0.11, 0.115, 0.125)
	lug_mat.roughness = 0.65
	lug_mat.metallic = 0.45
	var t_box := BoxMesh.new()
	t_box.size = Vector3(0.016, 0.003, radius * 0.18)
	var l_box := BoxMesh.new()
	l_box.size = Vector3(0.065, 0.022, 0.045)

	var mm_yellow := MultiMesh.new()
	mm_yellow.transform_format = MultiMesh.TRANSFORM_3D
	mm_yellow.mesh = t_box
	mm_yellow.instance_count = 4
	var mm_dark := MultiMesh.new()
	mm_dark.transform_format = MultiMesh.TRANSFORM_3D
	mm_dark.mesh = t_box
	mm_dark.instance_count = 4
	var mm_lug := MultiMesh.new()
	mm_lug.transform_format = MultiMesh.TRANSFORM_3D
	mm_lug.mesh = l_box
	mm_lug.instance_count = 4

	var r_mid := radius * 0.74
	var r_lug := radius * 0.99
	var y_idx := 0
	var d_idx := 0
	for i in range(8):
		var a := float(i) * PI * 0.25
		var rot := Basis(Vector3.UP, a)
		var tick_xf := Transform3D(rot, Vector3(sin(a) * r_mid, top_y + 0.0015, cos(a) * r_mid))
		if i % 2 == 0:
			mm_yellow.set_instance_transform(y_idx, tick_xf)
			y_idx += 1
		else:
			mm_dark.set_instance_transform(d_idx, tick_xf)
			mm_lug.set_instance_transform(d_idx, Transform3D(rot, Vector3(sin(a) * r_lug, top_y - 0.004, cos(a) * r_lug)))
			d_idx += 1

	for batch_pair in [[mm_yellow, ir_mat, "TicksYellow"], [mm_dark, lug_mat, "TicksDark"], [mm_lug, lug_mat, "OuterLugs"]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = str(batch_pair[2])
		mmi.multimesh = batch_pair[0] as MultiMesh
		mmi.material_override = batch_pair[1] as Material
		pad_rotator.add_child(mmi)
	return pad_rotator


func _load_hangar_model(preset_idx: int) -> void:
	_ensure_hangar_3d_world()
	if _hangar_holder == null or not is_instance_valid(_hangar_holder):
		return
	_hangar_load_token += 1
	var token := _hangar_load_token
	var is_vtol: bool = DroneCatalog.is_vtol(preset_idx)
	var target_sz: float = 0.38 if is_vtol else 0.52
	var had_loaded := _hangar_holder.get_child_count() > 0
	_update_hangar_info(preset_idx)
	if had_loaded:
		var pre_tree := get_tree()
		if pre_tree == null or not is_inside_tree():
			return
		await pre_tree.process_frame
		if token != _hangar_load_token or not is_instance_valid(_hangar_holder):
			return
	await DroneCatalog.wait_for_model(preset_idx)
	if token != _hangar_load_token or not is_instance_valid(_hangar_holder):
		return
	# Keep any currently displayed model visible on the turntable during the two-frame
	# settle of the incoming model so switching presets never blanks the pedestal.
	for child in _hangar_holder.get_children():
		if child.name == "DroneModel":
			child.name = "_OldDroneModel"
	var model: Node3D = DroneCatalog.attach_model(_hangar_holder, preset_idx, true)
	if model == null:
		for child in _hangar_holder.get_children():
			_hangar_holder.remove_child(child)
			child.queue_free()
		_fit_hangar_camera()
		return
	model.set_meta("preset_idx", preset_idx)
	if _current == "styles":
		_render_trial()
	# Hide during the two-frame settle so unscaled aircraft never flash over
	# the pedestal before MenuUI.fit_preview_model fits them to target_sz.
	model.visible = false
	# Same two-frame settle as the hero podium.  Without it the first drone
	# opened in the hangar could be a speck until Next/Previous reloaded it.
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if model.get_parent() == _hangar_holder:
				_hangar_holder.remove_child(model)
			model.queue_free()
		return
	await tree.process_frame
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if is_instance_valid(_hangar_holder) and model.get_parent() == _hangar_holder:
				_hangar_holder.remove_child(model)
			model.queue_free()
		return
	await tree.process_frame
	if tree == null or not is_inside_tree():
		if is_instance_valid(model):
			if is_instance_valid(_hangar_holder) and model.get_parent() == _hangar_holder:
				_hangar_holder.remove_child(model)
			model.queue_free()
		return
	if token != _hangar_load_token or not is_instance_valid(_hangar_holder) \
			or not is_instance_valid(model) or model.get_parent() != _hangar_holder:
		if is_instance_valid(model):
			if is_instance_valid(_hangar_holder) and model.get_parent() == _hangar_holder:
				_hangar_holder.remove_child(model)
			model.queue_free()
		return
	for child in _hangar_holder.get_children():
		if child != model:
			_hangar_holder.remove_child(child)
			child.queue_free()
	MenuUI.fit_preview_model(model, target_sz, -0.1775)
	_ensure_preview_scale(_hangar_holder, model, target_sz, -0.1775)
	_enable_preview_shadows(model)
	model.visible = true
	_hangar_loaded_rev = DroneCustomizationScript.get_config_revision()
	_fit_hangar_camera()


func _fit_hangar_camera() -> void:
	if _hangar_holder == null or not is_instance_valid(_hangar_holder) \
			or _hangar_camera == null or not is_instance_valid(_hangar_camera):
		return
	var box := _combined_bounds(_hangar_holder, false)
	var center := box.get_center() if box.size.length() > 0.01 else Vector3.ZERO
	center.x = clampf(center.x, -0.14, 0.14)
	center.y = clampf(center.y, -0.16, 0.24)
	center.z = clampf(center.z, -0.14, 0.14)
	var radius := maxf(box.size.length() * 0.5, 0.24)
	var y_bias := 0.045 if DroneCatalog.is_vtol(_hangar_preview_idx) else 0.024
	var focus := Vector3(center.x, center.y + y_bias, center.z)
	_hangar_camera.fov = 30.0
	var vp_sz := _hangar_viewport.size if _hangar_viewport != null else Vector2i(1280, 720)
	var aspect := maxf(float(vp_sz.x) / maxf(float(vp_sz.y), 1.0), 0.75)
	var half_vfov := deg_to_rad(_hangar_camera.fov * 0.5)
	var half_hfov := atan(tan(half_vfov) * aspect)
	var dist_v := (radius * 1.28) / maxf(sin(half_vfov), 0.1)
	var dist_h := (radius * 1.24) / maxf(sin(half_hfov), 0.1)
	var dist := clampf(maxf(dist_v, dist_h), 1.58, 3.20)
	var dir := Vector3(0.48, 0.28, 0.76).normalized()
	if is_instance_valid(_paint_panel) and _paint_panel.visible:
		dir = Vector3(0.42, 0.60, 0.78).normalized()
		if _paint_part == "sticker" and not DroneCatalog.is_vtol(_hangar_preview_idx):
			dir = Vector3(0.18, 1.0, 0.32).normalized()
		dist *= 0.84
		focus.y += 0.025
	var cam_pos := focus + dir * dist
	if _hangar_camera.is_inside_tree():
		_hangar_camera.look_at_from_position(cam_pos, focus, Vector3.UP)
	else:
		_hangar_camera.transform = Transform3D(Basis.looking_at(focus - cam_pos, Vector3.UP), cam_pos)
	_apply_tilt_preview("hangar", false)


## Mass (g) and TWR including the selected weapon pod; Uman & aircraft-type craft carry none.
func _weapon_loadout(preset_idx: int, base_mass_g: int, base_twr: float) -> Dictionary:
	if not DroneCatalog.weapon_allowed(preset_idx):
		return {"mass": base_mass_g, "twr": base_twr}
	var spec: Dictionary = DroneWeaponsScript.get_spec(Global.get_drone_weapon())
	var extra_g := int(round(float(spec.get("mass", 0.0)) * 1000.0))
	if extra_g <= 0 or base_mass_g <= 0:
		return {"mass": base_mass_g, "twr": base_twr}
	return {"mass": base_mass_g + extra_g,
			"twr": base_twr * float(base_mass_g) / float(base_mass_g + extra_g)}


func _build_weapon_row(ctx: String = "flight") -> HBoxContainer:
	var is_en := MenuUI.is_english()
	var row := HBoxContainer.new()
	row.name = "WeaponSelectorRow"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", _gap(4))
	var title := _label("WEAPON:" if is_en else "ЗБРОЯ:", 10, VoltThemeScript.STONE_DIM,
			VoltThemeScript.font_mono())
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(title)
	var captions := {
		"none": "NONE" if is_en else "БЕЗ",
		"shotgun": "12G" if is_en else "ДРОБ.",
		"mg": "MG" if is_en else "КУЛЕМ.",
		"launcher": "GL40" if is_en else "40мм",
		"rocket": "RKT" if is_en else "РАКЕТА",
	}
	for weapon_id in DroneWeaponsScript.ids():
		var btn := _button(str(captions[weapon_id]), 30, false)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, _ui_sz(30))
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_font_size_override("font_size", _fs_small(10))
		btn.pressed.connect(_on_weapon_selected.bind(weapon_id, ctx))
		row.add_child(btn)
		_weapon_buttons.append({"id": weapon_id, "btn": btn, "ctx": ctx, "row": row})
	_sync_weapon_selector_ui()
	return row


func _sync_weapon_selector_ui() -> void:
	var active := Global.get_drone_weapon()
	var hangar_idx := _hangar_preview_idx if _hangar_preview_idx >= 0 else Global.drone_preset
	for i in range(_weapon_buttons.size() - 1, -1, -1):
		var raw_btn: Variant = _weapon_buttons[i].get("btn", null)
		if raw_btn == null or not is_instance_valid(raw_btn):
			_weapon_buttons.remove_at(i)
			continue
		var btn := raw_btn as Button
		if btn == null:
			_weapon_buttons.remove_at(i)
			continue
		var wid := str(_weapon_buttons[i]["id"])
		var ctx := str(_weapon_buttons[i].get("ctx", "flight"))
		var craft_idx := hangar_idx if ctx == "hangar" else Global.drone_preset
		var allowed := DroneCatalog.weapon_allowed(craft_idx)
		var raw_row: Variant = _weapon_buttons[i].get("row", null)
		if raw_row != null and is_instance_valid(raw_row) and raw_row is Control:
			(raw_row as Control).visible = allowed
		var locked_pod := not allowed and wid != "none"
		btn.disabled = locked_pod
		btn.modulate.a = 0.38 if locked_pod else 1.0
		var shown_active := active if allowed else "none"
		var variant := "primary" if wid == shown_active else "secondary"
		VoltThemeScript.apply_button_variant(btn, variant, 8, _gap(4), _gap(3))


## Re-seats the hangar model with the currently mounted pod so the whole
## silhouette (airframe + pod) stays inside the fitted target band on the
## pedestal after a weapon swap.
func _refit_hangar_model(model: Node3D) -> void:
	if _hangar_holder == null or not is_instance_valid(_hangar_holder) or model == null \
			or not is_instance_valid(model):
		return
	var target_sz: float = 0.38 if DroneCatalog.is_vtol(_hangar_preview_idx) else 0.52
	MenuUI.fit_preview_model(model, target_sz, -0.1775)
	_ensure_preview_scale(_hangar_holder, model, target_sz, -0.1775)


func _on_weapon_selected(weapon_id: String, ctx: String = "flight") -> void:
	var craft_idx := (_hangar_preview_idx if _hangar_preview_idx >= 0 else Global.drone_preset) if ctx == "hangar" else Global.drone_preset
	if not DroneCatalog.weapon_allowed(craft_idx) and DroneWeaponsScript.normalize_id(weapon_id) != "none":
		_sync_weapon_selector_ui()
		return
	Global.menu_settings["drone_weapon"] = DroneWeaponsScript.normalize_id(weapon_id)
	Global.save_menu_settings()
	_sync_weapon_selector_ui()
	var holders := [[_hangar_holder, _hangar_preview_idx], [_hero_holder, Global.drone_preset]]
	for entry in holders:
		var holder := entry[0] as Node3D
		if holder == null or not is_instance_valid(holder):
			continue
		var model := holder.get_node_or_null("DroneModel") as Node3D
		if model != null:
			var wanted := weapon_id if DroneCatalog.weapon_allowed(int(entry[1])) else "none"
			DroneCatalog.attach_mounted_weapon(model, wanted, 1.0)
			_enable_preview_shadows(model)
			if holder == _hangar_holder:
				_refit_hangar_model(model)
				_fit_hangar_camera()
			elif holder == _hero_holder:
				var hero_sz: float = 0.40 if DroneCatalog.is_vtol(int(entry[1])) else 0.52
				MenuUI.fit_preview_model(model, hero_sz, -0.205)
				_ensure_preview_scale(_hero_holder, model, hero_sz, -0.205)
				_fit_hero_camera()
	_fit_hangar_camera()
	_fit_hero_camera()
	_update_hangar_info(_hangar_preview_idx)
	_update_hero_drone_info(Global.drone_preset)
	_update_play_caption()
	var tree := get_tree()
	if tree != null and is_inside_tree():
		await tree.process_frame
		_fit_hangar_camera()
		_fit_hero_camera()


func _update_hangar_info(preset_idx: int) -> void:
	_refresh_paint()
	var p := DroneCatalog.preset(preset_idx)
	var is_en := MenuUI.is_english()
	var d_name := MenuUI.translate_text(DroneCatalog.get_drone_name(preset_idx))
	if _hangar_drone_name != null and is_instance_valid(_hangar_drone_name):
		_hangar_drone_name.text = d_name
	if _hangar_watermark != null and is_instance_valid(_hangar_watermark):
		_hangar_watermark.text = d_name.to_upper()
	if _hangar_drone_tag != null and is_instance_valid(_hangar_drone_tag):
		_hangar_drone_tag.text = MenuUI.translate_text(DroneCatalog.get_drone_tag(preset_idx))
	if _hangar_specs_lbl != null and is_instance_valid(_hangar_specs_lbl):
		var mass: int = int(round((float(p.get("dry", 0.4)) + float(p.get("batt", 0.2))) * 1000.0))
		var twr: float = float(p.get("twr", 5.0))
		var kv: int = int(p.get("kv", 2000))
		var tilt: int = int(roundf(GameSettings.get_camera_tilt(preset_idx)))
		var loaded := _weapon_loadout(preset_idx, mass, twr)
		mass = int(loaded["mass"])
		twr = float(loaded["twr"])
		if is_en:
			_hangar_specs_lbl.text = "MASS %dG // TWR %.1f:1 // %d KV // TILT %d°" % [mass, twr, kv, tilt]
		else:
			_hangar_specs_lbl.text = "МАСА %dГ // ТЯГА %.1f:1 // %d KV // КАМЕРА %d°" % [mass, twr, kv, tilt]
	_update_perf_bars(_hangar_perf_bars, p)
	_refresh_tilt_row("hangar")
	if _hangar_select_btn != null and is_instance_valid(_hangar_select_btn):
		var duid := Progress.drone_unlock_id(preset_idx)
		var dcost := Progress.price_of(duid)
		_hangar_select_btn.modulate = Color.WHITE
		if not FullVersion.allows(duid):
			_hangar_select_btn.icon = MenuIcons.icon_lock(VoltThemeScript.YELLOW, 18)
			VoltThemeScript.apply_button_variant(_hangar_select_btn, "active_soft", 10)
			_hangar_select_btn.text = "FULL VERSION" if is_en else "ПОВНА ВЕРСІЯ"
		elif not Progress.is_unlocked(duid) and dcost > 0:
			_hangar_select_btn.icon = MenuIcons.icon_lock(VoltThemeScript.YELLOW, 18)
			VoltThemeScript.apply_button_variant(_hangar_select_btn, "active_soft", 10)
			if _pending_unlock_id == duid:
				_hangar_select_btn.text = ("CONFIRM UNLOCK · %d?" if is_en else "ПІДТВЕРДИТИ · %d?") % dcost
			elif Progress.coins < dcost:
				# Not enough coins: high-contrast solid-gold variant so the
				# price stays readable against the 3D hangar backdrop.
				VoltThemeScript.apply_button_variant(_hangar_select_btn, "locked_gold", 10)
				_hangar_select_btn.icon = MenuIcons.icon_lock(VoltThemeScript.TEXT_DARK, 18)
				_hangar_select_btn.text = ("NEED %d COINS" if is_en else "ПОТРІБНО %d МОН.") % dcost
			else:
				_hangar_select_btn.text = ("UNLOCK FOR %d" if is_en else "ВІДКРИТИ ЗА %d") % dcost
		elif preset_idx == Global.drone_preset:
			_hangar_select_btn.icon = MenuIcons.icon_check(VoltThemeScript.TEXT_DARK, 18)
			_hangar_select_btn.text = "SELECTED FOR SORTIES" if is_en else "ОБРАНО ДЛЯ ВИЛЬОТІВ"
			VoltThemeScript.apply_button_variant(_hangar_select_btn, "stone", 10)
		else:
			_hangar_select_btn.icon = MenuIcons.icon_play(VoltThemeScript.TEXT_DARK, 16)
			_hangar_select_btn.text = "SELECT THIS CRAFT" if is_en else "ОБРАТИ ЦЕЙ ДРОН"
			VoltThemeScript.apply_button_variant(_hangar_select_btn, "primary", 10)


func _update_hangar_list_styles() -> void:
	if _hangar_list_container == null:
		return
	var is_en := MenuUI.is_english()
	for c in _hangar_list_container.get_children():
		if c is Button:
			var idx: int = int(c.get_meta("drone_idx", -1))
			var is_sel := (idx == _hangar_preview_idx)
			var is_cur := (idx == Global.drone_preset)
			var duid := Progress.drone_unlock_id(idx)
			var dcost := Progress.price_of(duid)
			var is_locked := (not Progress.is_unlocked(duid) and dcost > 0)
			if FullVersion.enabled:
				is_locked = false
				c.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				c.icon = null if FullVersion.allows(duid) else MenuIcons.icon_lock(VoltThemeScript.YELLOW, 19)
			var mark := (" · %d CR" % dcost) if is_locked \
					else ((" · SELECTED" if is_en else " · ОБРАНО") if is_cur else "")

			var title_lbl := c.find_child("TitleLabel", true, false) as Label
			var tag_lbl := c.find_child("TagLabel", true, false) as Label

			if title_lbl != null:
				title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				title_lbl.text = "%02d. %s" % [idx + 1,
						MenuUI.translate_text(DroneCatalog.get_drone_name(idx))]
				if is_sel:
					title_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
				elif is_cur:
					title_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
				else:
					title_lbl.add_theme_color_override("font_color", VoltThemeScript.TEXT)

			if tag_lbl != null:
				tag_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				tag_lbl.text = MenuUI.translate_text(
						DroneCatalog.get_drone_tag(idx).to_upper()) + mark
				if is_sel:
					tag_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
				elif is_cur:
					tag_lbl.add_theme_color_override("font_color", VoltThemeScript.GOOD)
				else:
					tag_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)

			var bg_col: Color
			var b_col: Color
			var b_w: int = 1
			if is_sel:
				bg_col = VoltThemeScript.YELLOW_SOFT
				b_col = VoltThemeScript.YELLOW
				b_w = 2
			elif is_cur:
				bg_col = VoltThemeScript.SURFACE_2
				b_col = VoltThemeScript.STONE_DIM
			else:
				bg_col = VoltThemeScript.SURFACE
				b_col = VoltThemeScript.BORDER

			c.add_theme_stylebox_override("normal", _panel_style(bg_col, b_col, b_w, 10))
			c.add_theme_stylebox_override("hover", _panel_style(VoltThemeScript.SURFACE_HOVER, VoltThemeScript.BORDER_STRONG, b_w, 10))
			c.add_theme_stylebox_override("pressed", _panel_style(VoltThemeScript.YELLOW_SOFT, VoltThemeScript.YELLOW, 2, 10))


func _on_hangar_choose_pressed() -> void:
	var uid := Progress.drone_unlock_id(_hangar_preview_idx)
	if not Progress.is_unlocked(uid):
		if not _try_confirm_unlock(uid, _hangar_specs_lbl):
			_update_hangar_info(_hangar_preview_idx)
			_update_hangar_list_styles()
			return
	Global.drone_preset = _hangar_preview_idx
	Global.menu_settings["drone_preset"] = _hangar_preview_idx
	DroneCatalog.apply(_hangar_preview_idx)
	if DroneCatalog.is_uman(_hangar_preview_idx):
		_selected_mode = Global.PlayMode.TRAINING
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		_selected_special = 0
		Global.special_mission = 0
		Global.menu_settings["selected_mode"] = Global.PlayMode.TRAINING
		Global.menu_settings["selected_special"] = 0
	Global.save_menu_settings()
	_hero_loaded_preset = -1
	_hero_loading_preset = -1
	if _play_modes_row != null:
		_update_play_modes(_play_modes_row)
	# Hero viewport is hidden while in Hangar; _show("main") / _sync_3d_viewports()
	# reloads the Hero model lazily on return, avoiding redundant background 3D work.
	_update_hero_drone_info(_hangar_preview_idx)
	_update_hangar_info(_hangar_preview_idx)
	_update_hangar_list_styles()
	_sync_weapon_selector_ui()
	_update_play_caption()
	_refresh_settings_tilt_row()


## Manual drag-to-scroll for the hangar list.  iOS sends touch drags directly
## (the rows are Buttons and consume the press), so scrolling is driven here
## instead of relying only on ScrollContainer's built-in desktop wheel path.
func _on_hangar_scroll_gui_input(event: InputEvent, scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_hangar_scroll_drag_dist = 0.0
			else:
				set_deferred("_hangar_scroll_drag_dist", 0.0)
			_hangar_scroll_dragging = mb.pressed
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_hangar_scroll_drag_dist = 0.0
		else:
			set_deferred("_hangar_scroll_drag_dist", 0.0)
		_hangar_scroll_dragging = st.pressed
	elif event is InputEventMouseMotion and _hangar_scroll_dragging:
		var mm := event as InputEventMouseMotion
		scroll.scroll_vertical -= int(mm.relative.y)
		_hangar_scroll_drag_dist += absf(mm.relative.y)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		scroll.scroll_vertical -= int(sd.relative.y)
		_hangar_scroll_drag_dist += absf(sd.relative.y)


func _on_hangar_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging_hangar = mb.pressed
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		_is_dragging_hangar = st.pressed
	elif event is InputEventMouseMotion and _is_dragging_hangar:
		var mm := event as InputEventMouseMotion
		var dyaw := mm.relative.x * 0.012
		if _hangar_holder != null and is_instance_valid(_hangar_holder):
			_hangar_holder.rotation.y += dyaw
		if _hangar_pad_rotator != null and is_instance_valid(_hangar_pad_rotator):
			_hangar_pad_rotator.rotation.y += dyaw
		if _hangar_diorama != null and is_instance_valid(_hangar_diorama):
			_hangar_diorama.apply_swipe_spin(dyaw)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		var dyaw := sd.relative.x * 0.012
		if _hangar_holder != null and is_instance_valid(_hangar_holder):
			_hangar_holder.rotation.y += dyaw
		if _hangar_pad_rotator != null and is_instance_valid(_hangar_pad_rotator):
			_hangar_pad_rotator.rotation.y += dyaw
		if _hangar_diorama != null and is_instance_valid(_hangar_diorama):
			_hangar_diorama.apply_swipe_spin(dyaw)


# ---------------------------------------------------------------- SETTINGS SCREEN (100% PC PARITY)
func _build_settings() -> void:
	var screen := _make_screen("settings")
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", _gap(10))
	screen.add_child(v)

	var compact := _vsize().x < 700.0
	var settings_heading := "SETTINGS" if MenuUI.is_english() else "НАЛАШТУВАННЯ"
	if not compact:
		settings_heading = "SETTINGS & SIMULATION" if MenuUI.is_english() \
				else "НАЛАШТУВАННЯ ТА СИМУЛЯЦІЯ"
	var heading := _label(settings_heading, 22, VoltThemeScript.TEXT, VoltThemeScript.font_display())
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(heading)

	# 4 Tabs Bar
	var tabs_row: Container
	if compact:
		var tabs_grid := GridContainer.new()
		tabs_grid.columns = 1
		tabs_grid.add_theme_constant_override("h_separation", _gap(8))
		tabs_grid.add_theme_constant_override("v_separation", _gap(6))
		tabs_row = tabs_grid
	else:
		var tabs_hbox := HBoxContainer.new()
		tabs_hbox.add_theme_constant_override("separation", _gap(8))
		tabs_row = tabs_hbox
	v.add_child(tabs_row)

	var tab_defs := [
		{"id": "sim", "label": ("SIMULATION" if MenuUI.is_english() else "СИМУЛЯЦІЯ") \
				if compact else ("СИМУЛЯЦІЯ ТА РЕБ" if not MenuUI.is_english() else "SIMULATION & EW")},
		{"id": "hud", "label": "HUD" if compact else ("ІНТЕРФЕЙС (HUD)" if not MenuUI.is_english() else "INTERFACE (HUD)")},
		{"id": "gfx", "label": ("GRAPHICS" if MenuUI.is_english() else "ГРАФІКА") \
				if compact else ("ГРАФІКА ТА FPS" if not MenuUI.is_english() else "GRAPHICS & FPS")},
		{"id": "sys", "label": ("SYSTEM" if MenuUI.is_english() else "СИСТЕМА") \
				if compact else ("ЗВУК ТА СИСТЕМА" if not MenuUI.is_english() else "AUDIO & SYSTEM")},
	]

	for td in tab_defs:
		var tab_id: String = td["id"]
		var btn := _button(td["label"], 50, tab_id == _settings_tab)
		btn.add_theme_font_size_override("font_size", _fs(16 if compact else 18))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func():
			_settings_tab = tab_id
			_switch_settings_tab()
		)
		_settings_tab_buttons[tab_id] = btn
		tabs_row.add_child(btn)

	_settings_body_container = Control.new()
	_settings_body_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_settings_body_container)

	_build_settings_tab_sim()
	_build_settings_tab_hud()
	_build_settings_tab_gfx()
	_build_settings_tab_sys()

	_switch_settings_tab()


func _switch_settings_tab() -> void:
	for tab_id in _settings_panels.keys():
		var p: Control = _settings_panels[tab_id] as Control
		if p != null and is_instance_valid(p):
			p.visible = (tab_id == _settings_tab)
	for tab_id in _settings_tab_buttons.keys():
		var b: Button = _settings_tab_buttons[tab_id] as Button
		if b != null and is_instance_valid(b):
			var is_active: bool = (tab_id == _settings_tab)
			VoltThemeScript.apply_button_variant(b, "primary" if is_active else "secondary", 10)
			b.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _build_settings_tab_sim() -> void:
	var card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_body_container.add_child(card)
	_settings_panels["sim"] = card

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(scroll)

	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", _gap(14))
	scroll.add_child(sv)

	var compact := _vsize().x < 700.0
	var is_en := MenuUI.is_english()
	sv.add_child(_label(
			("TRAINING / REALISM" if is_en else "ТРЕНАЖЕР / РЕАЛІЗМ") if compact \
			else ("TRAINING / SIMULATION REALISM" if is_en else "ТРЕНАЖЕР / СИМУЛЯЦІЯ РЕАЛІЗМУ"),
			18 if compact else 20, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))
	sv.add_child(_label(
			("Assists active in flight" if is_en else "Полегшення під час польоту") if compact \
			else ("Assists and physics apply during flight" if is_en else "Полегшення та фізика діють одразу під час польоту"),
			13 if compact else 14, VoltThemeScript.STONE_DIM))

	var prof_row: BoxContainer
	if compact:
		var prof_vbox := VBoxContainer.new()
		prof_vbox.add_theme_constant_override("separation", _gap(6))
		prof_row = prof_vbox
		sv.add_child(_label("Профіль:" if not is_en else "PROFILE:", 16, VoltThemeScript.TEXT))
	else:
		var prof_hbox := HBoxContainer.new()
		prof_hbox.add_theme_constant_override("separation", _gap(12))
		prof_row = prof_hbox
		prof_row.add_child(_label("Профіль реалізму:" if not is_en else "Realism profile:", 18, VoltThemeScript.TEXT))

	var cur_prof: String = str(GameSettings.hud_config.get("realism_profile", GameSettings.REALISM_ARCADE))
	var arcade_text := ("ARCADE" if is_en else "АРКАДА") if compact \
			else ("ARCADE (ASSISTED)" if is_en else "АРКАДА (ПОЛЕГШЕНА)")
	var arcade_btn := _button(arcade_text, 44, cur_prof == GameSettings.REALISM_ARCADE)
	arcade_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim_arcade_btn = arcade_btn
	prof_row.add_child(arcade_btn)

	var combat_text := ("COMBAT" if is_en else "БОЙОВИЙ") if compact \
			else ("COMBAT REALISM" if is_en else "БОЙОВИЙ РЕАЛІЗМ")
	var combat_btn := _button(combat_text, 44, cur_prof == GameSettings.REALISM_COMBAT)
	combat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sim_combat_btn = combat_btn
	prof_row.add_child(combat_btn)

	arcade_btn.pressed.connect(func():
		GameSettings.apply_realism_profile(GameSettings.REALISM_ARCADE)
		_refresh_sim_toggles()
	)
	combat_btn.pressed.connect(func():
		GameSettings.apply_realism_profile(GameSettings.REALISM_COMBAT)
		_refresh_sim_toggles()
	)
	sv.add_child(prof_row)

	var grid := GridContainer.new()
	grid.columns = 1 if compact else 2
	grid.add_theme_constant_override("h_separation", _gap(24))
	grid.add_theme_constant_override("v_separation", _gap(12))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(grid)

	var sim_items := [
		["link_limit", "Зв'язок" if compact else "Обмеження зв'язку (дальність/рельєф)", "Link" if compact else "Link limits (range and terrain)"],
		["reb_zones", "РЕБ" if compact else "Зони РЕБ (глушіння)", "EW" if compact else "EW zones (jamming)"],
		["wind_sim", "Вітер" if compact else "Імітація вітру та поривів", "Wind" if compact else "Wind and gusts"],
		["angle_mode", "Режим Angle" if compact else "Режим Angle (стабілізація)", "Angle" if compact else "Angle mode (self-level)"],
		["acro_mode", "Режим Acro" if compact else "Режим Acro (ручний)", "Acro" if compact else "Acro mode (manual)"],
		["infinite_battery", "Безлімітна батарея" if compact else "Нескінченна батарея (тренажер)", "Unlimited battery"],
		["auto_refill_ammo", "Авто-БК" if compact else "Автопоповнення БК після знищення цілі", "Auto ammo" if compact else "Refill ammo after destroying a target"],
		["prop_damage", "Пошкодження гвинтів", "Propeller damage"],
	]

	for item in sim_items:
		var key: String = item[0]
		var label_txt: String = item[2 if is_en else 1]
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := _label(label_txt, 16 if compact else 17, VoltThemeScript.TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var cur_val: bool = bool(GameSettings.hud_config.get(key, true))
		var sw := ToggleSwitch.new(cur_val)
		sw.toggled.connect(func(on: bool):
			GameSettings.hud_config[key] = on
			if key == "reb_zones" and on:
				GameSettings.hud_config["link_limit"] = true
			elif key == "link_limit" and not on:
				GameSettings.hud_config["reb_zones"] = false
			GameSettings.refresh_realism_profile()
			GameSettings.save_hud_config()
			_refresh_sim_toggles()
		)
		_sim_toggles[key] = sw
		row.add_child(sw)
		grid.add_child(row)

	var fp_launch_row := HBoxContainer.new()
	fp_launch_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fp_launch_lbl := _label(
			("First-person launch" if compact else "First-person launch (missions)") if is_en \
			else ("Старт від 1-ї особи" if compact else "Старт від 1-ї особи (місії)"),
			16 if compact else 17, VoltThemeScript.TEXT)
	fp_launch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fp_launch_row.add_child(fp_launch_lbl)
	var fp_launch_val := bool(Global.menu_settings.get("operator_first_person_launch", true)) if Global != null else true
	var fp_launch_sw := ToggleSwitch.new(fp_launch_val)
	fp_launch_sw.toggled.connect(func(on: bool):
		if Global != null:
			Global.menu_settings["operator_first_person_launch"] = on
			Global.save_menu_settings()
	)
	fp_launch_row.add_child(fp_launch_sw)
	sv.add_child(fp_launch_row)

	sv.add_child(_label(("TOUCH HUD" if is_en else "СЕНСОРНИЙ HUD") if compact \
			else ("СЕНСОРНЕ КЕРУВАННЯ (TOUCH)" if not is_en else "TOUCH CONTROLS"),
			16 if compact else 18, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	var touch_grid := GridContainer.new()
	touch_grid.columns = 1 if compact else 2
	touch_grid.add_theme_constant_override("h_separation", _gap(24))
	touch_grid.add_theme_constant_override("v_separation", _gap(10))
	touch_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(touch_grid)

	var touch_items := [
		["touch_floating_sticks", "Плаваючий стік" if not is_en else "Floating sticks", false],
		["touch_left_spring", "Throttle spring (Angle)" if is_en else "Автоцентр газу (Angle)", false],
	]
	for t_item in touch_items:
		var t_key: String = t_item[0]
		var t_lbl_txt: String = t_item[1]
		var t_def: bool = bool(t_item[2])
		var trow := HBoxContainer.new()
		trow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tlbl := _label(t_lbl_txt, 16 if compact else 17, VoltThemeScript.TEXT)
		tlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trow.add_child(tlbl)
		var tsw := ToggleSwitch.new(bool(Global.menu_settings.get(t_key, t_def)))
		tsw.toggled.connect(func(on: bool):
			Global.menu_settings[t_key] = on
			Global.save_menu_settings()
			var tc := get_node_or_null("/root/TouchControls")
			if tc != null and tc.has_method("refresh_touch_settings"):
				tc.call("refresh_touch_settings")
		)
		trow.add_child(tsw)
		touch_grid.add_child(trow)

	var ctrl_row := HBoxContainer.new()
	ctrl_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ctrl_text := ("Режим пульта" if compact else "Режим пульта (вимкнути сенсорні стіки)") \
			if not is_en else ("Controller mode" if compact else "Controller-only mode (disable touch sticks)")
	var ctrl_lbl := _label(ctrl_text, 16 if compact else 17, VoltThemeScript.TEXT)
	ctrl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_row.add_child(ctrl_lbl)
	var is_ctrl_locked := str(Global.menu_settings.get("touch_input_mode", "auto")).to_lower() == "controller"
	var ctrl_sw := ToggleSwitch.new(is_ctrl_locked)
	_ctrl_mode_sw = ctrl_sw
	ctrl_sw.toggled.connect(func(on: bool):
		var tc := get_node_or_null("/root/TouchControls")
		if not on and tc != null:
			tc.call("set_automatic_input")
		elif tc != null and tc.has_method("set_controller_only"):
			tc.call("set_controller_only", on)
		else:
			Global.menu_settings["touch_input_mode"] = "controller" if on else "auto"
			Global.save_menu_settings()
		_last_elrs_status_key = ""
		_update_status()
	)
	ctrl_row.add_child(ctrl_sw)
	sv.add_child(ctrl_row)

	# Duplicate HUD layout button removed from Controls tab (already in HUD tab).

	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", _gap(12))
	var sens_lbl := _label(("Sensitivity" if compact else "Touch sensitivity") if is_en else ("Чутливість" if compact else "Чутливість сенсора"),
			16 if compact else 17, VoltThemeScript.TEXT)
	sens_lbl.custom_minimum_size.x = _fs(128 if compact else 210)
	sens_row.add_child(sens_lbl)
	var cur_sens := clampf(float(Global.menu_settings.get("touch_sensitivity", 1.0)), 0.4, 1.6)
	var sens_val_lbl := _label("%.2fx" % cur_sens,
			16 if compact else 17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	sens_val_lbl.custom_minimum_size.x = _fs(48 if compact else 64)
	var sens_sl := _slider(cur_sens, 0.4, 1.6, 0.05, func(val: float):
		var v := clampf(val, 0.4, 1.6)
		sens_val_lbl.text = "%.2fx" % v
		Global.menu_settings["touch_sensitivity"] = v
		Global.save_menu_settings()
		var tc := get_node_or_null("/root/TouchControls")
		if tc != null and tc.has_method("refresh_touch_settings"):
			tc.call("refresh_touch_settings")
	)
	sens_row.add_child(sens_sl)
	sens_row.add_child(sens_val_lbl)
	sv.add_child(sens_row)

	var expo_row := HBoxContainer.new()
	expo_row.add_theme_constant_override("separation", _gap(12))
	var expo_lbl := _label(("Expo" if compact else "Touch expo") if is_en else ("Експо" if compact else "Експо сенсора"),
			16 if compact else 17, VoltThemeScript.TEXT)
	expo_lbl.custom_minimum_size.x = _fs(128 if compact else 210)
	expo_row.add_child(expo_lbl)
	var cur_expo := clampf(float(Global.menu_settings.get("touch_expo", 0.40)), 0.0, 0.85)
	var expo_val_lbl := _label("%.2f" % cur_expo,
			16 if compact else 17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	expo_val_lbl.custom_minimum_size.x = _fs(48 if compact else 64)
	var expo_sl := _slider(cur_expo, 0.0, 0.85, 0.05, func(val: float):
		var v := clampf(val, 0.0, 0.85)
		expo_val_lbl.text = "%.2f" % v
		Global.menu_settings["touch_expo"] = v
		Global.save_menu_settings()
		var tc := get_node_or_null("/root/TouchControls")
		if tc != null and tc.has_method("refresh_touch_settings"):
			tc.call("refresh_touch_settings")
	)
	expo_row.add_child(expo_sl)
	expo_row.add_child(expo_val_lbl)
	sv.add_child(expo_row)

	# Extra Touch Acro shaping; Radio/ELRS sensitivity stays in the Rates screen.
	var touch_extra := [
		{"key": "touch_deadzone", "max": 0.15, "def": 0.04,
				"label": "Мертва зона:" if compact else "Мертва зона (Touch Acro):",
				"label_en": "Deadzone:" if compact else "Touch Acro Deadzone:"},
		{"key": "touch_smoothing", "max": 0.35, "def": 0.0,
				"label": "Згладжування:" if compact else "М'яке згладжування (Touch Acro):",
				"label_en": "Smoothing:" if compact else "Touch Acro Gentle Smoothing:"},
	]
	for item in touch_extra:
		var t_key: String = str(item["key"])
		var t_max: float = float(item["max"])
		var t_row := HBoxContainer.new()
		t_row.add_theme_constant_override("separation", _gap(12))
		var t_lbl := _label(str(item["label_en"]) if is_en else str(item["label"]),
				16 if compact else 17, VoltThemeScript.TEXT)
		t_lbl.custom_minimum_size.x = _fs(128 if compact else 210)
		t_row.add_child(t_lbl)
		var t_cur := clampf(float(Global.menu_settings.get(t_key, float(item["def"]))), 0.0, t_max)
		var t_val_lbl := _label("%.2f" % t_cur,
				16 if compact else 17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
		t_val_lbl.custom_minimum_size.x = _fs(48 if compact else 64)
		var t_sl := _slider(t_cur, 0.0, t_max, 0.01, func(val: float):
			var tv := clampf(val, 0.0, t_max)
			t_val_lbl.text = "%.2f" % tv
			Global.menu_settings[t_key] = tv
			Global.save_menu_settings()
			var tc2 := get_node_or_null("/root/TouchControls")
			if tc2 != null and tc2.has_method("refresh_touch_settings"):
				tc2.call("refresh_touch_settings")
		)
		t_row.add_child(t_sl)
		t_row.add_child(t_val_lbl)
		sv.add_child(t_row)


func _open_touch_layout_settings() -> void:
	var touch := get_node_or_null("/root/TouchControls")
	if touch == null or not touch.has_method("open_layout_editor"):
		return
	if is_pause_mode:
		visible = false
		var pm := get_parent().get_node_or_null("PauseMenu") if get_parent() != null else null
		if pm != null and pm.has_method("set_hud_suppressed_from_child"):
			pm.call("set_hud_suppressed_from_child", false)
		touch.call("open_layout_editor", false, Callable(self, "_on_embedded_hud_editor_closed"))
		return
	touch.call("open_layout_editor", true, Callable(self, "_sync_hud_sliders"))


func _on_embedded_hud_editor_closed() -> void:
	_sync_hud_sliders()
	var pm := get_parent().get_node_or_null("PauseMenu") if get_parent() != null else null
	if pm != null and pm.has_method("set_hud_suppressed_from_child"):
		pm.call("set_hud_suppressed_from_child", true)
	visible = true


func _sync_hud_sliders() -> void:
	var sc := HudLayoutManagerScript.get_global_scale()
	var op := HudLayoutManagerScript.get_global_opacity()
	if _hud_global_scale_slider != null and is_instance_valid(_hud_global_scale_slider):
		_hud_global_scale_slider.set_value_no_signal(sc)
	if _hud_global_scale_lbl != null and is_instance_valid(_hud_global_scale_lbl):
		_hud_global_scale_lbl.text = "%d%%" % int(roundf(sc * 100.0))
	if _hud_global_opacity_slider != null and is_instance_valid(_hud_global_opacity_slider):
		_hud_global_opacity_slider.set_value_no_signal(op)
	if _hud_global_opacity_lbl != null and is_instance_valid(_hud_global_opacity_lbl):
		_hud_global_opacity_lbl.text = "%d%%" % int(roundf(op * 100.0))


func _refresh_sim_toggles() -> void:
	for key in _sim_toggles.keys():
		var sw: ToggleSwitch = _sim_toggles[key] as ToggleSwitch
		if sw != null and is_instance_valid(sw):
			sw.set_pressed_no_signal(bool(GameSettings.hud_config.get(key, true)))
			sw.queue_redraw()
	var prof := str(GameSettings.hud_config.get("realism_profile", GameSettings.infer_realism_profile()))
	if _sim_arcade_btn != null and is_instance_valid(_sim_arcade_btn):
		VoltThemeScript.apply_button_variant(_sim_arcade_btn,
				"primary" if prof == GameSettings.REALISM_ARCADE else "secondary", 10)
	if _sim_combat_btn != null and is_instance_valid(_sim_combat_btn):
		VoltThemeScript.apply_button_variant(_sim_combat_btn,
				"primary" if prof == GameSettings.REALISM_COMBAT else "secondary", 10)


func _sync_hud_switches() -> void:
	for key in _hud_toggles:
		var sw: ToggleSwitch = _hud_toggles[key]
		sw.set_pressed_no_signal(bool(GameSettings.hud_config.get(key, true)))
		sw.queue_redraw()


func _build_settings_tab_hud() -> void:
	var compact := _vsize().x < 700.0
	var card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_body_container.add_child(card)
	_settings_panels["hud"] = card

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", _gap(14))
	scroll.add_child(sv)

	var hud_heading := ("HUD / OSD" if MenuUI.is_english() else "НАЛАШТУВАННЯ HUD / OSD") \
			if compact else ("COMBAT / FLIGHT HUD ELEMENTS" if MenuUI.is_english() \
			else "ЕЛЕМЕНТИ БОЙОВОГО ТА ПОЛЬОТНОГО ІНТЕРФЕЙСУ (HUD / OSD)")
	sv.add_child(_label(hud_heading, 17 if compact else 20, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	var is_en := MenuUI.is_english()
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", _gap(10))
	sv.add_child(presets)
	for advanced in [false, true]:
		var title := "ADVANCED" if is_en else "РОЗШИРЕНИЙ"
		if not advanced:
			title = "SIMPLE" if is_en else "ПРОСТИЙ"
		var preset := _button(title, 48)
		preset.name = "AdvancedHUD" if advanced else "SimpleHUD"
		preset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preset.pressed.connect(func():
			preload("res://GUI/mobile/HudPresets.gd").apply(GameSettings.hud_config, advanced)
			GameSettings.save_hud_config()
			_sync_hud_switches()
		)
		presets.add_child(preset)
	# Global HUD size & opacity + interactive FPV layout editor
	var cur_g_scale := HudLayoutManagerScript.get_global_scale()
	var gscale_row := HBoxContainer.new()
	gscale_row.add_theme_constant_override("separation", _gap(12))
	var gscale_lbl := _label(
		("HUD Size:" if is_en else "Розмір HUD:") if compact else ("Global HUD size:" if is_en else "Загальний розмір HUD:"),
		16 if compact else 17, VoltThemeScript.TEXT)
	gscale_lbl.custom_minimum_size.x = _fs(124 if compact else 220)
	gscale_row.add_child(gscale_lbl)
	_hud_global_scale_lbl = _label("%d%%" % int(roundf(cur_g_scale * 100.0)),
		17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_hud_global_scale_lbl.custom_minimum_size.x = _fs(56)
	_hud_global_scale_slider = _slider(cur_g_scale,
		HudLayoutManagerScript.MIN_GLOBAL_SCALE, HudLayoutManagerScript.MAX_GLOBAL_SCALE, 0.05,
		func(val: float):
			var clamped := clampf(val, HudLayoutManagerScript.MIN_GLOBAL_SCALE, HudLayoutManagerScript.MAX_GLOBAL_SCALE)
			if _hud_global_scale_lbl != null:
				_hud_global_scale_lbl.text = "%d%%" % int(roundf(clamped * 100.0))
			HudLayoutManagerScript.set_global_scale(clamped, true)
	)
	gscale_row.add_child(_hud_global_scale_slider)
	gscale_row.add_child(_hud_global_scale_lbl)
	sv.add_child(gscale_row)

	var cur_g_opacity := HudLayoutManagerScript.get_global_opacity()
	var gop_row := HBoxContainer.new()
	gop_row.add_theme_constant_override("separation", _gap(12))
	var gop_lbl := _label(
		("HUD Alpha:" if is_en else "Прозорість:") if compact else ("Global HUD opacity:" if is_en else "Загальна прозорість HUD:"),
		16 if compact else 17, VoltThemeScript.TEXT)
	gop_lbl.custom_minimum_size.x = _fs(124 if compact else 220)
	gop_row.add_child(gop_lbl)
	_hud_global_opacity_lbl = _label("%d%%" % int(roundf(cur_g_opacity * 100.0)),
		17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_hud_global_opacity_lbl.custom_minimum_size.x = _fs(56)
	_hud_global_opacity_slider = _slider(cur_g_opacity,
		HudLayoutManagerScript.MIN_OPACITY, HudLayoutManagerScript.MAX_OPACITY, 0.05,
		func(val: float):
			var clamped := clampf(val, HudLayoutManagerScript.MIN_OPACITY, HudLayoutManagerScript.MAX_OPACITY)
			if _hud_global_opacity_lbl != null:
				_hud_global_opacity_lbl.text = "%d%%" % int(roundf(clamped * 100.0))
			HudLayoutManagerScript.set_global_opacity(clamped, true)
	)
	gop_row.add_child(_hud_global_opacity_slider)
	gop_row.add_child(_hud_global_opacity_lbl)
	sv.add_child(gop_row)

	var editors_box: BoxContainer
	if compact:
		var evb := VBoxContainer.new()
		evb.add_theme_constant_override("separation", _gap(8))
		editors_box = evb
	else:
		var ehb := HBoxContainer.new()
		ehb.add_theme_constant_override("separation", _gap(10))
		editors_box = ehb
	var fpv_edit_lbl := ("CUSTOMIZE FPV HUD" if is_en else "НАЛАШТУВАТИ HUD ПОЛЬОТУ (FPV)")
	var fpv_edit_btn := _button(fpv_edit_lbl, 46, true)
	fpv_edit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fpv_edit_btn.icon = MenuIcons.icon_sliders(VoltThemeScript.TEXT_DARK, 18)
	fpv_edit_btn.add_theme_constant_override("h_separation", _gap(8))
	fpv_edit_btn.pressed.connect(_open_touch_layout_settings)
	editors_box.add_child(fpv_edit_btn)
	sv.add_child(editors_box)

	# FPS Counter row (Toggle + Slider 5..60 + Number)
	var fps_row := HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", _gap(12))
	var fps_lbl := _label("FPS:" if compact else ("FPS:" if MenuUI.is_english() else "Лічильник FPS:"),
			16 if compact else 17, VoltThemeScript.TEXT)
	fps_row.add_child(fps_lbl)

	var is_fps_on: bool = int(GameSettings.hud_config.get("fps", 0)) > 0
	var fps_sw := ToggleSwitch.new(is_fps_on)
	fps_row.add_child(fps_sw)

	var cur_fps_rate: int = maxi(5, int(GameSettings.hud_config.get("fps", 20)))
	_fps_label_hud = _label("%d" % cur_fps_rate, 18, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_fps_label_hud.custom_minimum_size.x = _fs(40)

	_fps_slider_hud = _slider(cur_fps_rate, 5, 60, 1, func(val: float):
		if _fps_label_hud != null:
			_fps_label_hud.text = "%d" % int(val)
		if int(GameSettings.hud_config.get("fps", 0)) > 0:
			GameSettings.hud_config["fps"] = int(val)
			GameSettings.save_hud_config()
	)
	_fps_slider_hud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_row.add_child(_fps_slider_hud)
	fps_row.add_child(_fps_label_hud)
	sv.add_child(fps_row)

	fps_sw.toggled.connect(func(on: bool):
		if on:
			var target_val: int = int(_fps_slider_hud.value) if _fps_slider_hud != null else 20
			GameSettings.hud_config["fps"] = maxi(5, target_val)
		else:
			GameSettings.hud_config["fps"] = 0
		GameSettings.save_hud_config()
	)

	# HUD toggles use one column on phones so labels never disappear beyond the
	# portrait safe area.
	var grid := GridContainer.new()
	grid.columns = 1 if compact else 2
	grid.add_theme_constant_override("h_separation", _gap(24))
	grid.add_theme_constant_override("v_separation", _gap(10))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(grid)

	var hud_items := [
		["ladder", "Шкала тангажу" if not compact else "Тангаж"],
		["speed", "Швидкість"],
		["altitude", "Висота"],
		["heading", "Курс"],
		["sticks", "Позиція стіків" if not compact else "Стіки"],
		["rpm", "Оберти моторів" if not compact else "Оберти"],
		["osd", "Увесь OSD (H)" if not compact else "Увесь OSD"],
		["fpv_props", "Пропелери у FPV" if compact else "Відображення пропелерів у FPV"],
		["fpv_rig", "FPV-обвіс: вусики + бомба (J)" if not compact else "FPV-обвіс"],
	]

	for item in hud_items:
		var key: String = item[0]
		var label_txt: String = item[1]
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := _label(label_txt, 16 if compact else 17, VoltThemeScript.TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var cur_val: bool = bool(GameSettings.hud_config.get(key, true))
		var sw := ToggleSwitch.new(cur_val)
		sw.toggled.connect(func(on: bool):
			GameSettings.hud_config[key] = on
			GameSettings.save_hud_config()
		)
		_hud_toggles[key] = sw
		row.add_child(sw)
		grid.add_child(row)

	# FPV camera tilt slider right below the FPV visibility toggles.
	var tilt_row := HBoxContainer.new()
	tilt_row.add_theme_constant_override("separation", _gap(10))
	var tilt_cap := _label(
		("Camera Tilt:" if is_en else "Кут камери (Tilt):"),
		16 if compact else 17, VoltThemeScript.TEXT)
	tilt_cap.custom_minimum_size.x = _fs(124 if compact else 220)
	tilt_row.add_child(tilt_cap)
	var cur_tilt := GameSettings.get_camera_tilt(Global.drone_preset)
	_settings_tilt_lbl = _label("%d°" % int(roundf(cur_tilt)),
		17, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	_settings_tilt_lbl.custom_minimum_size.x = _fs(48)
	_settings_tilt_slider = _slider(cur_tilt,
		GameSettings.MIN_CAMERA_TILT, GameSettings.MAX_CAMERA_TILT, 1.0,
		func(val: float):
			var clamped := GameSettings.set_camera_tilt(Global.drone_preset, val, true)
			if _settings_tilt_lbl != null:
				_settings_tilt_lbl.text = "%d°" % int(roundf(clamped))
			_refresh_tilt_row("hero")
			_refresh_tilt_row("hangar")
	)
	tilt_row.add_child(_settings_tilt_slider)
	tilt_row.add_child(_settings_tilt_lbl)
	var tilt_rst := _button("↺", 38, false, "ghost")
	tilt_rst.custom_minimum_size = Vector2(_ui_sz(40), _ui_sz(38))
	tilt_rst.tooltip_text = "Reset camera tilt" if is_en else "Скинути кут камери"
	tilt_rst.pressed.connect(func():
		var def_t := GameSettings.reset_camera_tilt(Global.drone_preset)
		if _settings_tilt_slider != null:
			_settings_tilt_slider.set_value_no_signal(def_t)
		if _settings_tilt_lbl != null:
			_settings_tilt_lbl.text = "%d°" % int(roundf(def_t))
		_refresh_tilt_row("hero")
		_refresh_tilt_row("hangar")
	)
	tilt_row.add_child(tilt_rst)
	sv.add_child(tilt_row)

	sv.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	var reset_hud_text := ("RESET HUD" if MenuUI.is_english() else "СКИНУТИ HUD") if compact \
			else ("RESET HUD TO DEFAULTS" if MenuUI.is_english() else "СКИНУТИ HUD ДО СТАНДАРТНИХ")
	var reset_hud_btn := _button(reset_hud_text, 44)
	reset_hud_btn.custom_minimum_size.x = _fs(140 if compact else 280)
	reset_hud_btn.pressed.connect(func():
		GameSettings.reset_hud_to_defaults()
		_sync_hud_switches()
		_sync_hud_sliders()
	)
	sv.add_child(reset_hud_btn)


func _build_settings_tab_gfx() -> void:
	var compact := _vsize().x < 700.0
	var is_en := MenuUI.is_english()
	var card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_body_container.add_child(card)
	_settings_panels["gfx"] = card

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", _gap(14))
	scroll.add_child(sv)

	var gfx_heading := ("GRAPHICS / FPS" if is_en else "ГРАФІКА / FPS") if compact \
			else ("GRAPHICS & MOBILE OPTIMIZATION" if is_en \
			else "ГРАФІКА ТА ОПТИМІЗАЦІЯ ДЛЯ iOS")
	sv.add_child(_label(gfx_heading, 17 if compact else 20, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	# 3 Quality Presets Row
	var q_row: BoxContainer
	if compact:
		var q_vbox := VBoxContainer.new()
		q_vbox.add_theme_constant_override("separation", _gap(6))
		q_row = q_vbox
	else:
		var q_hbox := HBoxContainer.new()
		q_hbox.add_theme_constant_override("separation", _gap(10))
		q_row = q_hbox
	var cur_q := clampi(int(Graphics.graphics_settings.get("quality", 0)), 0, 2)
	var q_labels := [
		("LOW" if is_en else "НИЗЬКА") if compact else ("1. LOW (60 FPS)" if is_en else "1. НИЗЬКА (60 FPS)"),
		("MEDIUM" if is_en else "СЕРЕДНЯ") if compact else ("2. MEDIUM (BALANCE)" if is_en else "2. СЕРЕДНЯ (БАЛАНС)"),
		("HIGH" if is_en else "ВИСОКА") if compact else ("3. HIGH (DETAIL)" if is_en else "3. ВИСОКА (ДЕТАЛІ)"),
	]
	var q_btns: Array[Button] = []
	for q_i in range(3):
		var q_btn := _button(q_labels[q_i], 42 if compact else 44, q_i == cur_q)
		q_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target_q := q_i
		q_btn.pressed.connect(func():
			Graphics.apply_quality_preset(target_q)
			Graphics.save_graphics_settings()
			_refresh_gfx_tab()
		)
		q_row.add_child(q_btn)
		q_btns.append(q_btn)
	sv.add_child(q_row)

	# Prominent Anti-Heat / Eco Mode Card
	var eco_on := Graphics.is_eco_mode()
	var eco_card := _panel(
		Color(0.08, 0.16, 0.10, 0.94) if eco_on else Color(0.05, 0.06, 0.07, 0.92),
		VoltThemeScript.YELLOW if eco_on else VoltThemeScript.BORDER_STRONG,
		2 if eco_on else 1,
		10
	)
	eco_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eco_hbox := HBoxContainer.new()
	eco_hbox.add_theme_constant_override("separation", _gap(12))
	eco_card.add_child(eco_hbox)
	var eco_text_col := VBoxContainer.new()
	eco_text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eco_text_col.add_theme_constant_override("separation", 2)
	var eco_title := _label(
		("ANTI-HEAT / ECO MODE" if is_en else "АНТИНАГРІВ / ЕКО-РЕЖИМ") + ("  [ACTIVE]" if (eco_on and is_en) else ("  [АКТИВНИЙ]" if eco_on else "")),
		16 if compact else 17,
		VoltThemeScript.YELLOW if eco_on else VoltThemeScript.TEXT,
		VoltThemeScript.font_mono()
	)
	eco_text_col.add_child(eco_title)
	var eco_desc := _label(
		"3D scale 75–82%, lighter shadows, heavy post-FX & MSAA off, cool iPhone chassis" if is_en
		else "Масштаб 3D 75–82%, легші тіні, без важких пост-ефектів та MSAA — холодний корпус",
		12 if compact else 13,
		VoltThemeScript.STONE_DIM
	)
	eco_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eco_text_col.add_child(eco_desc)
	eco_hbox.add_child(eco_text_col)
	var eco_sw := ToggleSwitch.new(eco_on)
	eco_sw.name = "EcoModeToggle"
	eco_sw.toggled.connect(func(on: bool):
		Graphics.set_eco_mode(on, true)
		_refresh_gfx_tab()
	)
	eco_hbox.add_child(eco_sw)
	sv.add_child(eco_card)

	var thermal_badge := _label(
		("FLIGHT: %d FPS + VSYNC · MENU/PAUSE: 30 FPS · ECO: %s" % [45 if eco_on else 60, "ON" if eco_on else "OFF"]) if is_en
		else ("ПОЛІТ: %d FPS + VSYNC · МЕНЮ/ПАУЗА: 30 FPS · ЕКО: %s" % [45 if eco_on else 60, "УВІМК" if eco_on else "ВИМК"]),
		11 if compact else 12,
		Color(0.38, 0.86, 0.45) if eco_on else VoltThemeScript.STONE_DIM,
		VoltThemeScript.font_mono()
	)
	sv.add_child(thermal_badge)

	var grid := GridContainer.new()
	grid.columns = 1 if compact else 2
	grid.add_theme_constant_override("h_separation", _gap(24))
	grid.add_theme_constant_override("v_separation", _gap(10))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_child(grid)

	# FPV video channel dropdown
	var fpv_row := HBoxContainer.new()
	fpv_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fpv_row.add_child(_label(("FPV CHANNEL:" if is_en else "FPV-КАНАЛ:") if compact \
			else ("FPV video channel:" if is_en else "FPV-канал (відеолінк):"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var fpv_opt := OptionButton.new()
	fpv_opt.custom_minimum_size = Vector2(_fs(100 if compact else 190), _fs(40))
	_style_option_button(fpv_opt)
	var fpv_modes := ["ANALOG", "DIGITAL", "THERMAL W", "THERMAL B"] if compact \
			else ["Аналог 5.8 GHz", "Digital HD" if is_en else "Цифровий HD", "Thermal White-Hot" if is_en else "Тепловізор Білий", "Thermal Black-Hot" if is_en else "Тепловізор Чорний"]
	for item in fpv_modes:
		fpv_opt.add_item(item)
	fpv_opt.selected = clampi(int(Graphics.graphics_settings.get("fpv_video_mode", 0)), 0, 3)
	fpv_opt.item_selected.connect(func(idx: int):
		Graphics.set_fpv_video_mode(idx)
	)
	fpv_row.add_child(fpv_opt)
	grid.add_child(fpv_row)

	# Resolution scale dropdown
	var res_row := HBoxContainer.new()
	res_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_row.add_child(_label(("RESOLUTION:" if is_en else "РОЗДІЛЬНІСТЬ:") if compact \
			else ("Resolution scale:" if is_en else "Масштаб роздільності:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var res_opt := OptionButton.new()
	res_opt.custom_minimum_size = Vector2(_fs(96 if compact else 160), _fs(40))
	_style_option_button(res_opt)
	var res_vals := [100, 85, 75, 50]
	var res_items := ["100%", "85%", "75%", "50%"]
	for item in res_items:
		res_opt.add_item(item)
	var cur_res: int = int(Graphics.graphics_settings.get("resolution", 100))
	var sel_res_idx: int = res_vals.find(cur_res)
	res_opt.selected = sel_res_idx if sel_res_idx >= 0 else 0
	res_opt.item_selected.connect(func(idx: int):
		Graphics.graphics_settings["resolution"] = res_vals[idx]
		Graphics.update_resolution()
		Graphics.save_graphics_settings()
	)
	res_row.add_child(res_opt)
	grid.add_child(res_row)

	# Shadows quality
	var sh_row := HBoxContainer.new()
	sh_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_row.add_child(_label(("SHADOWS:" if is_en else "ТІНІ:") if compact \
			else ("Shadow quality:" if is_en else "Якість тіней:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var sh_opt := OptionButton.new()
	sh_opt.custom_minimum_size = Vector2(_fs(96 if compact else 160), _fs(40))
	_style_option_button(sh_opt)
	var sh_items := ["Вимкнено", "Низька", "Середня", "Висока", "Ультра"]
	for item in sh_items:
		sh_opt.add_item(item)
	sh_opt.selected = clampi(int(Graphics.graphics_settings.get("shadows", 1)), 0, 4)
	sh_opt.item_selected.connect(func(idx: int):
		Graphics.graphics_settings["shadows"] = idx
		Graphics.update_shadows()
		Graphics.save_graphics_settings()
	)
	sh_row.add_child(sh_opt)
	grid.add_child(sh_row)

	# MSAA
	var msaa_row := HBoxContainer.new()
	msaa_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msaa_row.add_child(_label(("MSAA:" if is_en else "MSAA:") if compact \
			else ("Anti-aliasing (MSAA):" if is_en else "Згладжування (MSAA):"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var msaa_opt := OptionButton.new()
	msaa_opt.custom_minimum_size = Vector2(_fs(80 if compact else 160), _fs(40))
	_style_option_button(msaa_opt)
	var msaa_items := ["Вимкнено", "2x", "4x", "8x", "16x"]
	for item in msaa_items:
		msaa_opt.add_item(item)
	msaa_opt.selected = clampi(int(Graphics.graphics_settings.get("msaa", 0)), 0, 4)
	msaa_opt.item_selected.connect(func(idx: int):
		Graphics.graphics_settings["msaa"] = idx
		Graphics.update_msaa()
		Graphics.save_graphics_settings()
	)
	msaa_row.add_child(msaa_opt)
	grid.add_child(msaa_row)

	# Fisheye mode
	var fish_row := HBoxContainer.new()
	fish_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fish_row.add_child(_label(("LENS:" if is_en else "ОБ'ЄКТИВ:") if compact \
			else ("Fisheye lens:" if is_en else "FPV-об'єктив (риб'яче око):"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var fish_opt := OptionButton.new()
	fish_opt.custom_minimum_size = Vector2(_fs(88 if compact else 160), _fs(40))
	_style_option_button(fish_opt)
	var fish_items := ["OFF", "FULL", "FAST"] if compact else ["Вимкнено", "Повний", "Швидкий"]
	for item in fish_items:
		fish_opt.add_item(item)
	fish_opt.selected = clampi(int(Graphics.graphics_settings.get("fisheye_mode", 0)), 0, 2)
	fish_opt.item_selected.connect(func(idx: int):
		Graphics.graphics_settings["fisheye_mode"] = idx
		Graphics.update_fisheye_mode()
		Graphics.save_graphics_settings()
	)
	fish_row.add_child(fish_opt)
	grid.add_child(fish_row)

	# FPS limit
	var fps_lim_row := HBoxContainer.new()
	fps_lim_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_lim_row.add_child(_label(("FPS LIMIT:" if is_en else "FPS ЛІМІТ:") if compact \
			else ("FPS limit:" if is_en else "Обмеження FPS:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var fps_lim_opt := OptionButton.new()
	fps_lim_opt.custom_minimum_size = Vector2(_fs(100 if compact else 190), _fs(40))
	_style_option_button(fps_lim_opt)
	var fps_lim_vals := [0, 30, 45, 60, 90, 120, 144]
	var fps_lim_items := ["UNLIMITED", "30", "45 (ECO)", "60", "90", "120", "144"] if compact \
			else (["Unlimited", "30", "45 (Eco — iPhone protection)", "60", "90", "120 (ProMotion)", "144"] \
			if is_en else ["Без обмежень", "30", "45 (Eco — захист iPhone)", "60", "90", "120 (ProMotion)", "144"])
	for item in fps_lim_items:
		fps_lim_opt.add_item(item)
	var cur_fps_lim: int = int(Graphics.graphics_settings.get("fps_limit", 60))
	if bool(Graphics.graphics_settings.get("eco_mode", false)):
		cur_fps_lim = 45
	var fps_lim_idx: int = fps_lim_vals.find(cur_fps_lim)
	fps_lim_opt.selected = fps_lim_idx if fps_lim_idx >= 0 else 3
	fps_lim_opt.item_selected.connect(func(idx: int):
		var chosen: int = int(fps_lim_vals[idx])
		var want_eco := (chosen == 45)
		Graphics.graphics_settings["fps_limit"] = chosen
		if want_eco != bool(Graphics.graphics_settings.get("eco_mode", false)):
			Graphics.set_eco_mode(want_eco, false)
			Graphics.graphics_settings["fps_limit"] = chosen
			Graphics.update_fps_limit()
			Graphics.save_graphics_settings()
		else:
			Graphics.update_fps_limit()
			Graphics.save_graphics_settings()
		_refresh_gfx_tab()
	)
	fps_lim_row.add_child(fps_lim_opt)
	grid.add_child(fps_lim_row)

	# V-Sync toggle
	var vsync_row := HBoxContainer.new()
	vsync_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vsync_row.add_child(_label(("V-SYNC" if is_en else "V-SYNC") if compact \
			else ("Vertical sync (V-Sync):" if is_en else "Вертикальна синхронізація (V-Sync):"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var vsync_sw := ToggleSwitch.new(bool(Graphics.graphics_settings.get("vsync", true)))
	vsync_sw.toggled.connect(func(on: bool):
		Graphics.graphics_settings["vsync"] = on
		Graphics.update_vsync()
		Graphics.save_graphics_settings()
	)
	vsync_row.add_child(vsync_sw)
	grid.add_child(vsync_row)

	# Weather preset (Clear / Rain / Storm / Night / Dust)
	var weather_row := HBoxContainer.new()
	weather_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weather_row.add_child(_label(("WEATHER:" if is_en else "ПОГОДА:") if compact \
			else ("Weather:" if is_en else "Погода:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var weather_opt := OptionButton.new()
	weather_opt.custom_minimum_size = Vector2(_fs(110 if compact else 190), _fs(40))
	_style_option_button(weather_opt)
	var weather_items := ["Clear", "Rain", "Storm", "Night", "Dust"] if is_en \
			else ["Ясно", "Дощ", "Шторм", "Ніч", "Пил"]
	for item in weather_items:
		weather_opt.add_item(item)
	weather_opt.selected = clampi(int(GameSettings.hud_config.get("weather", 0)), 0, 4)
	weather_opt.item_selected.connect(func(idx: int):
		GameSettings.hud_config["weather"] = idx
		# save_hud_config() persists and emits hud_config_updated, so an active
		# level re-applies the weather palette and the rain-lens layer live.
		GameSettings.save_hud_config()
	)
	weather_row.add_child(weather_opt)
	grid.add_child(weather_row)

	# Time of day preset (Day / Dusk / Night / Dawn)
	var tod_row := HBoxContainer.new()
	tod_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tod_row.add_child(_label(("TIME:" if is_en else "ЧАС ДОБИ:") if compact \
			else ("Time of day:" if is_en else "Час доби:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var tod_opt := OptionButton.new()
	tod_opt.custom_minimum_size = Vector2(_fs(110 if compact else 190), _fs(40))
	_style_option_button(tod_opt)
	var tod_items := ["Day (13:00)", "Dusk (17:40)", "Night (23:15)", "Dawn (06:15)"] if is_en \
			else ["День (13:00)", "Сутінки (17:40)", "Ніч (23:15)", "Світанок (06:15)"]
	for item in tod_items:
		tod_opt.add_item(item)
	var cur_tod := clampi(int(GameSettings.hud_config.get("time_of_day_preset", 0)), 0, 3)
	var cur_scene := get_tree().current_scene if get_tree() != null else null
	if cur_scene != null:
		var dnc: Variant = cur_scene.get("_day_night_cycle")
		if dnc != null and is_instance_valid(dnc) and dnc.get("current_preset") != null:
			cur_tod = clampi(int(dnc.get("current_preset")), 0, 3)
	tod_opt.selected = cur_tod
	tod_opt.item_selected.connect(func(idx: int):
		GameSettings.hud_config["time_of_day_preset"] = idx
		GameSettings.save_hud_config()
		var sc := get_tree().current_scene if get_tree() != null else null
		if sc != null:
			var dnc_live: Variant = sc.get("_day_night_cycle")
			if dnc_live != null and is_instance_valid(dnc_live) and dnc_live.has_method("set_preset"):
				dnc_live.call("set_preset", idx)
				var vm: Variant = sc.get("_vision_material")
				if vm != null and dnc_live.get("computed_night_gain") != null:
					vm.set_shader_parameter("night_gain", float(dnc_live.get("computed_night_gain")))
	)
	tod_row.add_child(tod_opt)
	grid.add_child(tod_row)

	# Rain-on-lens FX: hidden and GPU-free outside Rain/Storm or when off.
	var lens_row := HBoxContainer.new()
	lens_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lens_row.add_child(_label(("Raindrops on FPV lens:" if is_en \
			else "Краплі дощу на лінзі:"),
			16 if compact else 17, VoltThemeScript.TEXT))
	var lens_sw := ToggleSwitch.new(bool(GameSettings.hud_config.get("rain_lens_fx", true)))
	lens_sw.toggled.connect(func(on: bool):
		GameSettings.hud_config["rain_lens_fx"] = on
		GameSettings.save_hud_config()
		GameSettings.hud_config_updated.emit()
	)
	lens_row.add_child(lens_sw)
	grid.add_child(lens_row)

	sv.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))

	var reset_gfx_text := ("RESET GRAPHICS" if MenuUI.is_english() else "СКИНУТИ ГРАФІКУ") if compact \
			else ("RESET GRAPHICS TO DEFAULTS" if MenuUI.is_english() else "СКИНУТИ ГРАФІКУ ДО СТАНДАРТНИХ")
	var reset_gfx_btn := _button(reset_gfx_text, 44)
	reset_gfx_btn.custom_minimum_size.x = _fs(150 if compact else 280)
	reset_gfx_btn.pressed.connect(func():
		Graphics.reset_to_defaults()
		_refresh_gfx_tab()
	)
	sv.add_child(reset_gfx_btn)


func _refresh_gfx_tab() -> void:
	if _gfx_refresh_pending:
		return
	_gfx_refresh_pending = true
	call_deferred("_refresh_gfx_tab_deferred")


func _refresh_gfx_tab_deferred() -> void:
	_gfx_refresh_pending = false
	if not is_inside_tree() or not is_instance_valid(self) \
			or _settings_body_container == null or not is_instance_valid(_settings_body_container):
		return
	if _settings_panels.has("gfx"):
		var old_gfx: Node = _settings_panels["gfx"] as Node
		_settings_panels.erase("gfx")
		if old_gfx != null and is_instance_valid(old_gfx):
			if old_gfx.get_parent() != null:
				old_gfx.get_parent().remove_child(old_gfx)
			old_gfx.queue_free()
	_build_settings_tab_gfx()
	if _settings_panels.has("gfx") and is_instance_valid(_settings_panels["gfx"]):
		MenuUI.localize_tree(_settings_panels["gfx"])
	_switch_settings_tab()


func _build_settings_tab_sys() -> void:
	var compact := _vsize().x < 700.0
	var card := _panel(VoltThemeScript.SURFACE, VoltThemeScript.BORDER, 1, 16)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_body_container.add_child(card)
	_settings_panels["sys"] = card

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.add_child(scroll)

	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", _gap(14))
	scroll.add_child(sv)

	var is_en := MenuUI.is_english()
	var sys_heading := ("AUDIO / SYSTEM" if is_en else "ЗВУК / СИСТЕМА") if compact \
			else ("AUDIO & SYSTEM" if is_en else "ЗВУК ТА СИСТЕМА")
	sv.add_child(_label(sys_heading, 17 if compact else 20, VoltThemeScript.YELLOW, VoltThemeScript.font_mono()))

	# 1. Master Volume
	var vol_box := VBoxContainer.new()
	vol_box.add_theme_constant_override("separation", _gap(6))
	var vol_hdr := HBoxContainer.new()
	vol_hdr.add_child(_label(("Volume" if is_en else "Гучність") if compact \
			else ("Master Audio Volume" if is_en else "Загальна гучність аудіо"),
			16 if compact else 18, VoltThemeScript.TEXT))
	var cur_vol: float = round(float(Audio.audio_settings.get("master_volume", 1.0)) * 100.0)
	var vol_lbl := _label("%d%%" % int(cur_vol), 16 if compact else 18, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
	vol_lbl.custom_minimum_size.x = _fs(48 if compact else 60)
	vol_hdr.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))
	vol_hdr.add_child(vol_lbl)
	vol_box.add_child(vol_hdr)
	vol_box.add_child(_label(("Motors, music, wind & FX" if is_en else "Мотори, музика, вітер й ефекти") if compact \
			else ("Controls motors, soundtrack, wind and combat effects" if is_en else "Регулює звук моторів FPV, музику, вітер та бойові ефекти"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))

	var vol_slider := _slider(cur_vol, 0, 100, 1, func(val: float):
		vol_lbl.text = "%d%%" % int(val)
		Audio.audio_settings["master_volume"] = val / 100.0
		Audio.update_master_volume()
		Audio.save_audio_settings()
	)
	vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_box.add_child(vol_slider)
	sv.add_child(vol_box)

	# 1b. Channel sliders: Music, UI SFX, and cockpit/combat sub-buses
	var bus_grid := GridContainer.new()
	bus_grid.columns = 1 if compact else 2
	bus_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bus_grid.add_theme_constant_override("h_separation", _gap(16))
	bus_grid.add_theme_constant_override("v_separation", _gap(8))

	var channel_rows: Array = [
		{"type": "music", "id": "Music", "uk": "Музика (Трек)", "en": "Music (Soundtrack)", "short_uk": "МУЗИКА", "short_en": "MUSIC"},
		{"type": "sfx", "id": "UI", "uk": "Звуки інтерфейсу (UI)", "en": "Interface SFX (UI)", "short_uk": "ІНТЕРФЕЙС", "short_en": "UI SFX"},
	]
	if Audio.has_method("set_subbus_volume_linear") and Audio.has_method("get_subbus_volume_linear"):
		channel_rows.append_array([
			{"type": "bus", "id": "Engine", "uk": "Мотори і пропелери", "en": "Motors & Props", "short_uk": "МОТОРИ", "short_en": "ENGINE"},
			{"type": "bus", "id": "Wind", "uk": "Вітер і турбулентність", "en": "Wind & Airflow", "short_uk": "ВІТЕР", "short_en": "WIND"},
			{"type": "bus", "id": "Combat", "uk": "Бій, зброя, вибухи", "en": "Combat & Weapons", "short_uk": "БОЙОВІ", "short_en": "COMBAT"},
			{"type": "bus", "id": "Warning", "uk": "Сигнали тривоги / HUD", "en": "Alerts & HUD", "short_uk": "ТРИВОГА", "short_en": "ALERTS"},
		])
	for entry in channel_rows:
		var row_type := str(entry["type"])
		var bid := str(entry["id"])
		var btitle := str(entry["short_en" if is_en else "short_uk"]) if compact else str(entry["en" if is_en else "uk"])
		var bval := 100.0
		if row_type == "music":
			bval = roundf(float(Audio.audio_settings.get("music_volume", 0.65)) * 100.0)
		elif row_type == "sfx":
			bval = roundf(float(Audio.audio_settings.get("sfx_volume", 0.8)) * 100.0)
		else:
			bval = roundf(float(Audio.get_subbus_volume_linear(bid)) * 100.0)
		var bv := VBoxContainer.new()
		bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bv.add_theme_constant_override("separation", _gap(2))
		var bh := HBoxContainer.new()
		bh.add_child(_label(btitle, 14 if compact else 15, VoltThemeScript.TEXT))
		bh.add_child(_spacer(0, Control.SIZE_EXPAND_FILL))
		var bl := _label("%d%%" % int(bval), 14 if compact else 15, VoltThemeScript.YELLOW, VoltThemeScript.font_mono())
		bh.add_child(bl)
		bv.add_child(bh)
		var bs := _slider(bval, 0, 100, 1, func(val: float):
			bl.text = "%d%%" % int(val)
			if row_type == "music":
				Audio.set_music_volume(val / 100.0)
			elif row_type == "sfx":
				Audio.set_sfx_volume(val / 100.0)
			else:
				Audio.set_subbus_volume_linear(bid, val / 100.0)
		)
		bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bv.add_child(bs)
		bus_grid.add_child(bv)
	sv.add_child(bus_grid)

	# 1c. Propwash / Blade Air-Chop Toggle
	var pw_box := HBoxContainer.new()
	var pw_info := VBoxContainer.new()
	pw_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pw_info.add_child(_label(("Blade air chop" if is_en else "Шум лопатей") if compact \
			else ("Blade Chop & Propwash Audio" if is_en else "Шум лопатей і потоку повітря"),
			16 if compact else 18, VoltThemeScript.TEXT))
	pw_info.add_child(_label(("Turn off harsh prop chop" if is_en else "Вимкнути хрипіння лопатей") if compact \
			else ("Mutes turbulent blade-chop & airflow wash while keeping clean motor pitch" if is_en else "Вимикає різкий шум лопатей і вихорів, залишаючи чистий звук моторів"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	pw_box.add_child(pw_info)
	var pw_on: bool = Audio.is_propwash_audio_enabled() if Audio != null and Audio.has_method("is_propwash_audio_enabled") else true
	var pw_sw := ToggleSwitch.new(pw_on)
	pw_sw.toggled.connect(func(on: bool):
		if Audio != null and Audio.has_method("set_propwash_audio_enabled"):
			Audio.call("set_propwash_audio_enabled", on)
	)
	pw_box.add_child(pw_sw)
	sv.add_child(pw_box)

	# 2. Haptics toggle
	var hap_box := HBoxContainer.new()
	var hap_info := VBoxContainer.new()
	hap_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hap_info.add_child(_label(("Haptics" if is_en else "Тактильний відгук") if compact \
			else ("Haptic Feedback (Vibration)" if is_en else "Тактильний відгук (Haptics / Вібрація)"),
			16 if compact else 18, VoltThemeScript.TEXT))
	hap_info.add_child(_label(("Impact / landing vibration" if is_en else "Вібрація при ударах і посадці") if compact \
			else ("Haptic feedback on G-force, landing and impacts" if is_en else "Тактильний відгук при перевантаженнях, торканні землі та вибухах"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	hap_box.add_child(hap_info)
	var is_hap: bool = bool(Global.menu_settings.get("haptics_enabled", true))
	var hap_sw := ToggleSwitch.new(is_hap)
	hap_sw.toggled.connect(func(on: bool):
		Global.menu_settings["haptics_enabled"] = on
		Global.save_menu_settings()
	)
	hap_box.add_child(hap_sw)
	sv.add_child(hap_box)

	# 4. Safe area
	var safe_box := HBoxContainer.new()
	var safe_info := VBoxContainer.new()
	safe_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	safe_info.add_child(_label(("Safe area" if is_en else "Безпечна зона") if compact else ("Screen safe area" if is_en else "Безпечна зона екрана"),
			16 if compact else 18, VoltThemeScript.TEXT))
	safe_info.add_child(_label(("Notch / home bar" if is_en else "Виріз / домашня панель") if compact \
			else ("Automatic insets for Notch, Dynamic Island and Home bar" if is_en else "Автоматичні поля від динамічного острова (Dynamic Island) та закруглень"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	safe_box.add_child(safe_info)
	var safe_tag_text := "ACTIVE" if is_en else "АКТИВНА"
	var safe_tag := _label(safe_tag_text, 15, VoltThemeScript.GOOD, VoltThemeScript.font_mono())
	safe_box.add_child(safe_tag)
	sv.add_child(safe_box)

	# 5. Interactive Language Switcher (UA <-> EN)
	var lang_box := HBoxContainer.new()
	var lang_info := VBoxContainer.new()
	lang_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_info.add_child(_label(("Language" if is_en else "Мова інтерфейсу") if compact \
			else ("Interface & HUD Language" if is_en else "Мова інтерфейсу та HUD"),
			16 if compact else 18, VoltThemeScript.TEXT))
	lang_info.add_child(_label(("Menus and HUD language" if is_en else "Мова меню та HUD") if compact \
			else ("Switch between Ukrainian and English across menus and telemetry" if is_en else "Перемикання української та англійської мов для меню, дронів та OSD"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	lang_box.add_child(lang_info)
	var lang_btn := _button("EN / UA" if compact else ("ENGLISH (EN) → UA" if is_en else "УКРАЇНСЬКА (UA) → EN"), 42, true)
	lang_btn.custom_minimum_size = Vector2(_ui_sz(100 if compact else 230), _ui_sz(42))
	lang_btn.pressed.connect(_on_toggle_language)
	lang_box.add_child(lang_btn)
	sv.add_child(lang_box)

	# 6. Pilot records / optional Game Center leaderboard hook
	var gc_box := HBoxContainer.new()
	var gc_info := VBoxContainer.new()
	gc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gc_sys_title := ("Game Center & Records" if Global.is_game_center_available() else "Pilot Records & Stats") \
			if is_en else ("Game Center та рекорди" if Global.is_game_center_available() else "Рекорди та статистика пілота")
	gc_info.add_child(_label(("Records" if is_en else "Рекорди") if compact else gc_sys_title,
			16 if compact else 18, VoltThemeScript.TEXT))
	gc_info.add_child(_label(("Leaderboard" if is_en else "Таблиця лідерів") if compact \
			else Global.get_leaderboard_summary(is_en), 12 if compact else 14, VoltThemeScript.STONE_DIM))
	gc_box.add_child(gc_info)
	var gc_btn := _button(("OPEN" if is_en else "ВІДКРИТИ"), 40, false)
	gc_btn.icon = MenuIcons.icon_trophy(VoltThemeScript.YELLOW, 20)
	gc_btn.expand_icon = false
	gc_btn.add_theme_constant_override("h_separation", _gap(8))
	gc_btn.custom_minimum_size = Vector2(_ui_sz(88 if compact else 150), _ui_sz(40))
	gc_btn.pressed.connect(_open_mobile_records)
	gc_box.add_child(gc_btn)
	sv.add_child(gc_box)

	# 8. Step-by-step ELRS Wi-Fi Connection Guide
	var elrs_box := HBoxContainer.new()
	var elrs_info := VBoxContainer.new()
	elrs_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	elrs_info.add_child(_label(("ELRS Wi-Fi Guide" if is_en else "Підключення ELRS Wi-Fi") if compact \
			else ("ELRS Wi-Fi & RC Transmitter Guide" if is_en else "Довідка: Як підключити пульт через ELRS Wi-Fi"),
			16 if compact else 18, VoltThemeScript.TEXT))
	elrs_info.add_child(_label(("Step-by-step setup (UDP 11000)" if is_en else "Покрокова інструкція (UDP 11000)") if compact \
			else ("Step-by-step instructions to connect an ExpressLRS transmitter over Wi-Fi (UDP 11000)" if is_en else "Покрокова інструкція з підключення апаратури ExpressLRS по Wi-Fi (UDP 11000)"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	elrs_box.add_child(elrs_info)
	var elrs_btn := _button("GUIDE" if is_en else "ІНСТРУКЦІЯ", 40, false)
	elrs_btn.icon = MenuIcons.icon_wifi(VoltThemeScript.YELLOW, 18)
	elrs_btn.add_theme_constant_override("h_separation", _gap(8))
	elrs_btn.custom_minimum_size = Vector2(_ui_sz(106 if compact else 160), _ui_sz(40))
	elrs_btn.pressed.connect(_open_elrs_guide_modal)
	elrs_box.add_child(elrs_btn)
	sv.add_child(elrs_box)

	# 9. Privacy Policy & Open Licenses / Credits
	var legal_box := HBoxContainer.new()
	var legal_info := VBoxContainer.new()
	legal_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	legal_info.add_child(_label(("Privacy & Licenses" if is_en else "Конфіденційність та ліцензії") if compact \
			else ("Privacy Policy & Open Asset Credits" if is_en else "Політика конфіденційності та ліцензії"),
			16 if compact else 18, VoltThemeScript.TEXT))
	legal_info.add_child(_label(("Local saves and licenses" if is_en else "Збереження й ліцензії") if compact \
			else ("Local saves, network features and credits" if is_en else "Локальні збереження, мережеві функції й автори"),
			12 if compact else 14, VoltThemeScript.STONE_DIM))
	legal_box.add_child(legal_info)
	var legal_btn := _button("VIEW" if is_en else "ВІДКРИТИ", 40, false)
	legal_btn.custom_minimum_size = Vector2(_ui_sz(106 if compact else 160), _ui_sz(40))
	legal_btn.pressed.connect(_open_legal_modal)
	legal_box.add_child(legal_btn)
	sv.add_child(legal_box)
	var diagnostics := preload("res://GUI/mobile/SessionControls.gd").new()
	sv.add_child(diagnostics)
	diagnostics.configure(is_en,
			_button("START" if is_en else "СТАРТ", 46, false),
			_button("COPY REPORT" if is_en else "КОПІЮВАТИ ЗВІТ", 46, false),
			_label("Performance test · FPS, memory and loading times. Starting replaces the previous local report." if is_en
					else "Тест продуктивності · FPS, пам’ять і час завантаження. Новий тест замінить попередній локальний звіт.",
					14, VoltThemeScript.TEXT))


func _open_legal_modal() -> void:
	var existing := get_node_or_null("MobileLegalModal")
	if existing != null:
		existing.queue_free()
	var is_en := MenuUI.is_english()
	var backdrop := ColorRect.new()
	backdrop.name = "MobileLegalModal"
	backdrop.color = Color(0.02, 0.02, 0.025, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.z_index = 95
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var margin := SafeMargins.new(_read_mobile_safe_area, Vector4i.ZERO,
			Vector4i(_gap(28), _gap(18), _gap(28), _gap(18)))
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(margin)

	var card := _panel(Color(0.039, 0.039, 0.045, 0.99), VoltThemeScript.YELLOW_BORDER, 2, 16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", _gap(12))
	card.add_child(vbox)

	var hdr := HBoxContainer.new()
	var title := _label(
		"PRIVACY POLICY & CREDITS — v1.20.0" if is_en else "КОНФІДЕНЦІЙНІСТЬ ТА АВТОРСТВО — v1.20.0",
		18, VoltThemeScript.YELLOW, VoltThemeScript.font_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := _button("CLOSE" if is_en else "ЗАКРИТИ", 38, true)
	close_btn.icon = MenuIcons.icon_close(VoltThemeScript.TEXT_DARK, 16)
	close_btn.add_theme_constant_override("h_separation", _gap(6))
	close_btn.custom_minimum_size = Vector2(_ui_sz(132), _ui_sz(38))
	close_btn.pressed.connect(func(): backdrop.queue_free())
	hdr.add_child(close_btn)
	vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var legal_txt := preload("res://GUI/mobile/MobileNotices.gd").content(is_en)
	var body_lbl := _label(legal_txt, 17, VoltThemeScript.TEXT)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body_lbl)
	VoltThemeScript.animate_pop_in(card, 0.16)


func _open_bt_guide_modal() -> void:
	var existing := get_node_or_null("MobileBtGuideModal")
	if existing != null and is_instance_valid(existing):
		existing.queue_free()
	var is_en := MenuUI.is_english()
	var backdrop := ColorRect.new()
	backdrop.name = "MobileBtGuideModal"
	backdrop.color = Color(0.02, 0.02, 0.025, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.z_index = 95
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var margin := SafeMargins.new(_read_mobile_safe_area, Vector4i.ZERO,
			Vector4i(_gap(28), _gap(18), _gap(28), _gap(18)))
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(margin)

	var card := _panel(Color(0.039, 0.039, 0.045, 0.99), Color(0.32, 0.68, 1.0, 0.75), 2, 16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", _gap(10))
	card.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := _label(
		"HOW TO CONNECT BLUETOOTH CONTROLLER (iPHONE & PC)" if is_en else "ЯК ПІДКЛЮЧИТИ BLUETOOTH-ПУЛЬТ (iPHONE ТА ПК)",
		18, Color(0.45, 0.78, 1.0, 1.0), VoltThemeScript.font_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_b := _button("CLOSE" if is_en else "ЗАКРИТИ", 38, false)
	close_b.icon = MenuIcons.icon_close(VoltThemeScript.STONE, 16)
	close_b.add_theme_constant_override("h_separation", _gap(6))
	close_b.custom_minimum_size = Vector2(_ui_sz(126), _ui_sz(38))
	close_b.pressed.connect(func(): backdrop.queue_free())
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	var body_txt := (
		"1. iPHONE / iPAD (iOS — Apple GCController):\n"
		+ "   • Відкрийте на iPhone: Налаштування → Bluetooth.\n"
		+ "   • Увімкніть режим спарювання на контролері (DualSense, Xbox Wireless, MFi, 8BitDo, Backbone/Kishi або пульт із підтримкою MFi/Gamepad) та підключіть його до iPhone.\n"
		+ "   • Поверніться в гру — вона автоматично підхопить пульт одразу після повернення (бейдж BT стане зеленим і покаже назву пульта).\n"
		+ "   • Важливо для iPhone: звичайний ExpressLRS BLE Joystick без MFi-профілю iOS не передає в GCController — для таких FPV-пультів на iPhone використовуйте вбудований режим ELRS Wi-Fi.\n\n"
		+ "2. ПК (Windows / macOS — Bluetooth-геймпад або ELRS BLE Joystick):\n"
		+ "   • Для FPV-пульта: на пульті відкрийте SYS → ExpressLRS → BLE Joystick.\n"
		+ "   • У Bluetooth Windows оберіть «ELRS Joystick» (або ваш геймпад) і переконайтеся, що статус «Підключено», а не лише «Спарено».\n\n"
		+ "3. НАЛАШТУВАННЯ ОСЕЙ, ГАЗУ ТА ТУМБЛЕРІВ (ЯК У ELRS):\n"
		+ "   • Натисніть «АВТО» біля будь-якої осі або дії (ARM, СКИД, БЧ, Режими) і посуньте стік, натисніть кнопку або перемкніть тумблер.\n"
		+ "   • Перемикач «ГАЗ» підтримує нецентрований FPV-газ (-1..+1 і 0..+1) та центрований газ геймпада.\n"
		+ "   • Натисніть «КАЛІБРУВАТИ СТІКИ» — діапазони min/max/center збережуться окремо в user://bluetooth_controller.cfg."
		if not is_en else
		"1. iPHONE / iPAD (iOS — Apple GCController):\n"
		+ "   • On iPhone open Settings → Bluetooth.\n"
		+ "   • Put your controller into pairing mode (DualSense, Xbox Wireless, MFi, 8BitDo, Backbone/Kishi, or MFi/Gamepad-capable radio) and connect it.\n"
		+ "   • Switch back to Sky Horizon — the controller is detected immediately on resume (green BT badge with device name).\n"
		+ "   • iOS note: Apple GCController only exposes MFi/Xbox/PlayStation gamepad profiles; for raw ExpressLRS FPV radios on iPhone, use the built-in ELRS Wi-Fi mode.\n\n"
		+ "2. PC (Windows / macOS — Bluetooth Gamepad or ELRS BLE Joystick):\n"
		+ "   • For FPV radios: open SYS → ExpressLRS → BLE Joystick.\n"
		+ "   • In OS Bluetooth settings ensure 'ELRS Joystick' (or your gamepad) is Connected, not merely Paired.\n\n"
		+ "3. AXES, THROTTLE & SWITCHES (SAME AS ELRS):\n"
		+ "   • Press AUTO next to any stick or action (ARM, DROP, WARHEAD, Modes) and move a stick, press a button, or flip an AUX switch.\n"
		+ "   • The THROTTLE selector supports non-centered FPV (-1..+1 or 0..+1) and centered gamepad sticks.\n"
		+ "   • Press CALIBRATE STICKS to store min/max/center separately in user://bluetooth_controller.cfg."
	)
	var body := _label(body_txt, 14, VoltThemeScript.TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", _gap(8))
	vb.add_child(foot)
	if OS.get_name() == "Windows" or OS.get_name() == "macOS":
		var open_bt := _button("OPEN SYSTEM BLUETOOTH" if is_en else "ВІДКРИТИ BLUETOOTH СИСТЕМИ", 40, true)
		open_bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open_bt.pressed.connect(func():
			if BluetoothControllerInput != null:
				BluetoothControllerInput.open_system_bluetooth_settings()
		)
		foot.add_child(open_bt)
	var scan_close := _button("CHECK NOW" if is_en else "ПЕРЕВІРИТИ ЗАРАЗ", 40, OS.get_name() == "iOS")
	scan_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scan_close.pressed.connect(func():
		_on_bt_scan_pressed()
		backdrop.queue_free()
	)
	foot.add_child(scan_close)


func _open_elrs_guide_modal() -> void:
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs != null and elrs.has_method("ensure_started"):
		elrs.call("ensure_started", true)
	var existing := get_node_or_null("MobileElrsGuideModal")
	if existing != null:
		existing.queue_free()
	var is_en := MenuUI.is_english()
	var backdrop := ColorRect.new()
	backdrop.name = "MobileElrsGuideModal"
	backdrop.color = Color(0.02, 0.02, 0.025, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.z_index = 95
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var margin := SafeMargins.new(_read_mobile_safe_area, Vector4i.ZERO,
			Vector4i(_gap(28), _gap(18), _gap(28), _gap(18)))
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(margin)

	var card := _panel(Color(0.039, 0.039, 0.045, 0.99), VoltThemeScript.YELLOW_BORDER, 2, 16)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", _gap(10))
	card.add_child(vbox)

	var hdr := HBoxContainer.new()
	var title := _label(
		"HOW TO CONNECT RC TRANSMITTER VIA ELRS Wi-Fi" if is_en else "ЯК ПІДКЛЮЧИТИ ПУЛЬТ ЧЕРЕЗ ELRS Wi-Fi",
		19, VoltThemeScript.YELLOW, VoltThemeScript.font_display())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := _button("CLOSE" if is_en else "ЗАКРИТИ", 38, true)
	close_btn.icon = MenuIcons.icon_close(VoltThemeScript.TEXT_DARK, 16)
	close_btn.add_theme_constant_override("h_separation", _gap(6))
	close_btn.custom_minimum_size = Vector2(_ui_sz(132), _ui_sz(38))
	close_btn.pressed.connect(func(): backdrop.queue_free())
	hdr.add_child(close_btn)
	vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var guide_txt := (
		"1. УВІМКНІТЬ Wi-Fi НА ПЕРЕДАВАЧІ (ELRS):\n"
		+ "   • Відкрийте системне меню скриптів на пульті → ExpressLRS → WiFi Connectivity → Enable WiFi.\n"
		+ "   • На екрані пульта з'явиться повідомлення WiFi Running (IP: 10.0.0.1).\n\n"
		+ "2. ПІДКЛЮЧІТЬ ТЕЛЕФОН / ПЛАНШЕТ ДО МЕРЕЖІ ПУЛЬТА:\n"
		+ "   • Відкрийте Налаштування iOS → Wi-Fi та оберіть мережу «ExpressLRS TX».\n"
		+ "   • Стандартний пароль мережі: expresslrs\n\n"
		+ "3. ДОЗВІЛ «ЛОКАЛЬНА МЕРЕЖА» В iOS:\n"
		+ "   • При першому запуску дозвольте грі пошук пристроїв у локальній мережі (Налаштування → Sky Horizon → Локальна мережа: УВІМК).\n\n"
		+ "4. АВТОМАТИЧНИЙ ПРИЙОМ КАНАЛІВ (CRSF / UDP 11000):\n"
		+ "   • Відкрийте розділ «ПУЛЬТ ТА ELRS» у грі. При русі стіків індикатори ГАЗ / РИСКАННЯ / ТАНГАЖ / КРЕН та 3D-модель пульта реагуватимуть у реальному часі.\n"
		+ "   • Натисніть «КАЛІБРУВАТИ СТІКИ» для точного центрування осей.\n\n"
		+ "5. СТАНДАРТНА СХЕМА КАНАЛІВ Mode 2 (AETR):\n"
		+ "   • CH1: Крен (Roll)  |  CH2: Тангаж (Pitch)  |  CH3: Газ (Throttle)  |  CH4: Рискання (Yaw)\n"
		+ "   • CH5 (SA): Армування двигунів (ARM)\n"
		+ "   • CH6 (SB): Перемикання режимів польоту (ANGLE / HORIZON / ACRO)\n"
		+ "   • CH7 (SC): Скид корисного навантаження (DROP)\n"
		+ "   • CH8 (SD): Підрив бойової частини (DETONATE)"
	) if not is_en else (
		"1. ENABLE Wi-Fi ON YOUR RC TRANSMITTER (ELRS):\n"
		+ "   • Open the system tools menu on your radio → ExpressLRS → WiFi Connectivity → Enable WiFi.\n"
		+ "   • The transmitter screen will show WiFi Running (IP: 10.0.0.1).\n\n"
		+ "2. CONNECT YOUR iPHONE / iPAD TO THE TRANSMITTER Wi-Fi:\n"
		+ "   • Open iOS Settings → Wi-Fi and join the “ExpressLRS TX” network.\n"
		+ "   • Default Wi-Fi password: expresslrs\n\n"
		+ "3. iOS LOCAL NETWORK PERMISSION:\n"
		+ "   • Allow Local Network access when prompted (or enable it in iOS Settings → Sky Horizon → Local Network).\n\n"
		+ "4. AUTOMATIC CHANNEL STREAMING (CRSF / UDP 11000):\n"
		+ "   • Open “RADIO & ELRS” in the game. Moving your physical sticks will immediately animate the 3D transmitter and live channel bars.\n"
		+ "   • Tap “CALIBRATE STICKS” to center and scale all axes.\n\n"
		+ "5. STANDARD Mode 2 (AETR) CHANNEL MAPPING:\n"
		+ "   • CH1: Roll  |  CH2: Pitch  |  CH3: Throttle  |  CH4: Yaw\n"
		+ "   • CH5 (SA): Arm Motors (ARM)\n"
		+ "   • CH6 (SB): Cycle Flight Modes (ANGLE / HORIZON / ACRO)\n"
		+ "   • CH7 (SC): Payload Drop (DROP)\n"
		+ "   • CH8 (SD): Warhead Detonate (DETONATE)"
	)
	var body_lbl := _label(guide_txt, 15, VoltThemeScript.TEXT)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body_lbl)
	VoltThemeScript.animate_pop_in(card, 0.16)


func _on_toggle_language() -> void:
	if _rebuilding_screens or _lang_toggle_busy:
		return
	_lang_toggle_busy = true
	Loc.toggle_language()
	# Keep the in-game touch overlay in sync with the menu language.
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and is_instance_valid(tc) and tc.has_method("_refresh_language_labels"):
		tc.call("_refresh_language_labels")
	# Never destroy live 3D SubViewports on language change (iOS Metal crash / OOM).
	call_deferred("_apply_language_in_place")


func _refresh_masthead_and_nav_language() -> void:
	var is_en := MenuUI.is_english()
	if _lang_top_btn != null and is_instance_valid(_lang_top_btn):
		_lang_top_btn.text = "EN" if is_en else "UA"
	if _back_btn != null and is_instance_valid(_back_btn):
		_back_btn.text = " " + MenuUI.translate_text("НАЗАД")
	if _coin_label != null and is_instance_valid(_coin_label):
		_coin_label.text = str(maxi(0, Progress.coins))
	if _gc_top_btn != null and is_instance_valid(_gc_top_btn):
		_gc_top_btn.tooltip_text = Global.get_leaderboard_summary(is_en)
	if _top_brand != null and is_instance_valid(_top_brand):
		var logo_lbl := _top_brand.find_child("TopBrandLogo", true, false) as Label
		var sub_lbl := _top_brand.find_child("TopBrandSub", true, false) as Label
		if logo_lbl != null and is_instance_valid(logo_lbl):
			logo_lbl.text = "SKY HORIZON"
		if sub_lbl != null and is_instance_valid(sub_lbl):
			sub_lbl.text = "TACTICAL FPV SIMULATOR" if is_en \
					else "ТАКТИЧНИЙ FPV-СИМУЛЯТОР"
	for sid in _nav_buttons.keys():
		var nb := _nav_buttons[sid] as Button
		if nb != null and is_instance_valid(nb):
			var tip_key := "en" if is_en else "ua"
			if nb.has_meta(tip_key):
				nb.tooltip_text = str(nb.get_meta(tip_key))


## Refresh all 3D screens in-place without tearing down SubViewports, and
## rebuild only lightweight pure-2D screens (play/rates/settings) atomically.
func _apply_language_in_place() -> void:
	_refresh_version_button()
	if not is_inside_tree() or not is_instance_valid(self) \
			or _content == null or not is_instance_valid(_content):
		_lang_toggle_busy = false
		return
	if _rebuilding_screens:
		_lang_toggle_busy = false
		return
	var embedded := has_meta("embedded_pause")
	var keep := _current
	var keep_settings_tab := _settings_tab
	var is_en := MenuUI.is_english()

	# 1. Rebuild ONLY already-built pure-2D screens (zero SubViewport destruction / reallocation).
	var pure_2d_screens: Array = ["rates", "settings"] if embedded else ["play", "rates", "settings"]
	var built_2d: Array[String] = []
	for sname in pure_2d_screens:
		if _screens.has(sname):
			built_2d.append(str(sname))
			var old_scr: Node = _screens[sname] as Node
			_screens.erase(sname)
			if old_scr != null and is_instance_valid(old_scr):
				if old_scr.get_parent() != null:
					old_scr.get_parent().remove_child(old_scr)
				old_scr.queue_free()

	if _briefing_modal != null and is_instance_valid(_briefing_modal):
		if _briefing_modal.get_parent() != null:
			_briefing_modal.get_parent().remove_child(_briefing_modal)
		_briefing_modal.queue_free()
	_briefing_modal = null
	_briefing_title = null
	_briefing_body = null
	_kropyva_panel = null
	_kropyva_canvas = null
	_briefing_fiber_btn = null
	_briefing_flank_btn = null
	_mission_intel_panel = null
	_mission_intel_title = null
	_mission_intel_stages = null
	_mission_intel_rules = null
	_mission_intel_reward = null
	_maps_row = null
	_play_modes_row = null
	_mission_row = null
	_mission_bar = null
	_diff_bar = null
	_briefing_btn = null
	_play_caption = null
	_play_daily_lbl = null
	_map_cards.clear()
	_mission_buttons.clear()
	_diff_buttons.clear()
	for wi in range(_weapon_buttons.size() - 1, -1, -1):
		var w_entry: Dictionary = _weapon_buttons[wi]
		var w_btn: Variant = w_entry.get("btn", null)
		if str(w_entry.get("ctx", "")) != "hangar" or w_btn == null or not is_instance_valid(w_btn):
			_weapon_buttons.remove_at(wi)
	_rate_curve = null
	_rate_status = null
	_settings_body_container = null
	_fps_slider_hud = null
	_fps_label_hud = null
	_hud_global_scale_slider = null
	_hud_global_scale_lbl = null
	_hud_global_opacity_slider = null
	_hud_global_opacity_lbl = null
	_settings_tilt_slider = null
	_settings_tilt_lbl = null
	_settings_panels.clear()
	_settings_tab_buttons.clear()
	_sim_toggles.clear()
	_sim_arcade_btn = null
	_sim_combat_btn = null
	_hud_toggles.clear()
	_quality_buttons.clear()

	_settings_tab = keep_settings_tab
	if built_2d.has("play") and not embedded:
		_build_play()
	if built_2d.has("rates"):
		_build_rates()
	if built_2d.has("settings"):
		_build_settings()

	# 2. Refresh live 3D screens ("main", "controls", "drone") strictly in-place.
	if not embedded:
		if _hero_loading_lbl != null and is_instance_valid(_hero_loading_lbl):
			_hero_loading_lbl.text = "LOADING 3D..." if is_en else "ЗАВАНТАЖЕННЯ 3D..."
		if _hero_tut_btn != null and is_instance_valid(_hero_tut_btn):
			var tut_need := not Global.is_tutorial_completed()
			_hero_tut_btn.text = ("TUTORIAL" if is_en else "НАВЧАННЯ") if not tut_need \
					else ("FIRST FLIGHT" if is_en else "ПЕРШИЙ ПОЛІТ")
		if is_instance_valid(_start_hint):
			_start_hint.update_text(is_en)
		if _hero_play_btn != null and is_instance_valid(_hero_play_btn):
			_hero_play_btn.text = ("CONTINUE FLIGHT" if is_en else "ПРОДОВЖИТИ ПОЛІТ") if is_pause_mode \
					else ("START SORTIE" if is_en else "ПОЧАТИ ВИЛІТ")
		if _hero_workshop_btn != null and is_instance_valid(_hero_workshop_btn):
			_hero_workshop_btn.text = "WORKSHOP" if is_en else "МАЙСТЕРНЯ"
		if _hero_multiplayer_btn != null and is_instance_valid(_hero_multiplayer_btn):
			_hero_multiplayer_btn.text = "MULTIPLAYER" if is_en else "МУЛЬТИПЛЕЄР"
		if _hangar_workshop_btn != null and is_instance_valid(_hangar_workshop_btn):
			_hangar_workshop_btn.text = "WORKSHOP" if is_en else "МАЙСТЕРНЯ"
		_update_hero_drone_info(Global.drone_preset)

		for fk in _hangar_filter_btns.keys():
			var fb := _hangar_filter_btns[fk] as Button
			if fb != null and is_instance_valid(fb):
				fb.text = str(fb.get_meta("en" if is_en else "ua", fb.text))
		if _hangar_shell_btn != null and is_instance_valid(_hangar_shell_btn):
			_hangar_shell_btn.tooltip_text = "Roll & drop shells" if is_en else "Скид гільз"
		_update_hangar_info(_hangar_preview_idx)
		_update_hangar_list_styles()
		_sync_weapon_selector_ui()
		_refresh_tilt_row("hangar")

	if _ctrl_dead_lbl != null and is_instance_valid(_ctrl_dead_lbl):
		_ctrl_dead_lbl.text = ("Deadzone: %d%%" if is_en else "Мертва зона: %d%%") % int(round(Controls.stick_deadzone * 100.0))
	if _ctrl_smooth_lbl != null and is_instance_valid(_ctrl_smooth_lbl):
		_ctrl_smooth_lbl.text = ("Smoothing: %.2f" if is_en else "Згладжування: %.2f") % Controls.stick_smoothing
	if _stick_readout != null and is_instance_valid(_stick_readout):
		_last_stick_readout_text = ""

	# 3. Refresh masthead, nav capsule tooltips, status chips, and remaining static labels.
	_last_elrs_status_key = ""
	_refresh_masthead_and_nav_language()
	MenuUI.localize_tree(self)
	_apply_masthead_layout()
	var target_screen := keep if _screens.has(keep) else ("settings" if embedded else "main")
	if target_screen == "settings":
		_switch_settings_tab()
	_show(target_screen)
	_update_status()
	_update_nav_capsule()
	_lang_toggle_busy = false


func _reset_screen_refs() -> void:
	_hero_load_token += 1
	_hero_loaded_preset = -1
	_hero_loading_preset = -1
	_hangar_load_token += 1
	_hero_loading_badge = null
	_hero_loading_lbl = null
	_is_dragging_hero = false
	_is_dragging_hangar = false
	_pending_unlock_id = ""
	_main_hero = null
	_hero_container = null
	_hero_viewport = null
	_hero_holder = null
	_hero_camera = null
	_hero_diorama = null
	_hero_pad_rotator = null
	_hero_watermark = null
	_hero_drone_name = null
	_hero_drone_tag = null
	_hero_drone_specs = null
	_hero_index_lbl = null
	_maps_row = null
	_play_modes_row = null
	_mission_row = null
	_mission_bar = null
	_diff_bar = null
	_briefing_btn = null
	if _briefing_modal != null and is_instance_valid(_briefing_modal):
		if _briefing_modal.get_parent() != null:
			_briefing_modal.get_parent().remove_child(_briefing_modal)
		_briefing_modal.queue_free()
	_briefing_modal = null
	_briefing_title = null
	_briefing_body = null
	_kropyva_panel = null
	_kropyva_canvas = null
	_briefing_fiber_btn = null
	_briefing_flank_btn = null
	_play_caption = null
	_mission_intel_panel = null
	_mission_intel_title = null
	_mission_intel_stages = null
	_mission_intel_rules = null
	_mission_intel_reward = null
	_play_daily_lbl = null
	_hero_tut_btn = null
	_start_hint = null
	_hero_play_btn = null
	_hero_workshop_btn = null
	_hangar_workshop_btn = null
	_hero_multiplayer_btn = null
	_ctrl_dead_lbl = null
	_ctrl_smooth_lbl = null
	_hangar_filter_btns.clear()
	_hangar_shell_btn = null
	_paint_btn = null
	_paint_panel = null
	_paint_specs = null
	_paint_tabs.clear()
	_paint_swatches.clear()
	_placement_sliders.clear()
	_placement_labels.clear()
	_placement_row = null
	_placement_reset = null
	_style_drafts.clear()
	_trial.clear()
	_showroom = null
	_style_page = null
	_hangar_page = null
	_tilt_rows.clear()
	_radio = null
	_radio_skeleton = null
	_radio_viewport = null
	_radio_camera = null
	_radio_3d_loaded = false
	_stick_readout = null
	_source_status = null
	_source_status_pill = null
	_ctrl_mode_sw = null
	_last_elrs_status_key = ""
	_arm_status_label = null
	_arm_status_panel = null
	_calib_btn = null
	_calib_hint = null
	_rate_curve = null
	_rate_status = null
	_hangar_container = null
	_hangar_viewport = null
	_hangar_holder = null
	_hangar_camera = null
	_hangar_diorama = null
	_hangar_pad_rotator = null
	_hangar_3d_built = false
	_hangar_watermark = null
	_hangar_drone_name = null
	_hangar_drone_tag = null
	_hangar_specs_lbl = null
	_hangar_select_btn = null
	_hangar_list_container = null
	_hangar_scroll = null
	_settings_body_container = null
	_fps_slider_hud = null
	_fps_label_hud = null
	_hud_global_scale_slider = null
	_hud_global_scale_lbl = null
	_hud_global_opacity_slider = null
	_hud_global_opacity_lbl = null
	_settings_tilt_slider = null
	_settings_tilt_lbl = null
	_auto_target = ""
	_calib_step = 0
	_bt_info_panel = null
	_bt_info_label = null
	_bt_diag_label = null
	_bt_throttle_mode_btn = null
	_bt_connected_row = null
	_bt_scan_btn = null
	_bt_status_pill = null
	_bt_status_label = null
	_bt_status_dot = null
	_bt_panel_style_state = ""
	_controls_ui_mode = ""
	if BluetoothControllerInput != null:
		BluetoothControllerInput.set_capture_mode(false)
	_screens.clear()
	_hero_perf_bars.clear()
	_hangar_perf_bars.clear()
	_map_cards.clear()
	_mission_buttons.clear()
	_diff_buttons.clear()
	_weapon_buttons.clear()
	_channel_options.clear()
	_invert_buttons.clear()
	_channel_bars.clear()
	_action_options.clear()
	_switch_status_labels.clear()
	_auto_detect_buttons.clear()
	_settings_panels.clear()
	_settings_tab_buttons.clear()
	_sim_toggles.clear()
	_sim_arcade_btn = null
	_sim_combat_btn = null
	_hud_toggles.clear()
	_quality_buttons.clear()


## Rebuild every menu screen in place after a layout/presentation/language change.
## Detaches & queue_frees children cleanly (never synchronous .free() on live SubViewports).
func _rebuild_screens() -> void:
	if _content == null or not is_instance_valid(_content) or _rebuilding_screens:
		_lang_toggle_busy = false
		return
	_rebuilding_screens = true
	_rebuild_generation += 1
	var gen := _rebuild_generation
	var keep := _current if _screens.has(_current) else "main"
	# Stop the live SubViewports and detach their 3D children before the old
	# render targets are freed, so the render thread cannot draw stale nodes.
	for vp in [_hero_viewport, _hangar_viewport, _radio_viewport]:
		if vp != null and is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			for vc in vp.get_children():
				vp.remove_child(vc)
				vc.queue_free()
	_reset_screen_refs()
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	# Give the render thread two frames to release the old SubViewport GPU
	# targets before new ones are allocated.  Headless/off-tree rebuilds skip it.
	var tree := get_tree()
	if tree != null and is_inside_tree() and DisplayServer.get_name() != "headless":
		await tree.process_frame
		if not is_inside_tree() or not is_instance_valid(self) \
				or not is_instance_valid(_content) or gen != _rebuild_generation:
			_rebuilding_screens = false
			_lang_toggle_busy = false
			return
		await tree.process_frame
		if not is_inside_tree() or not is_instance_valid(self) \
				or not is_instance_valid(_content) or gen != _rebuild_generation:
			_rebuilding_screens = false
			_lang_toggle_busy = false
			return
	var embedded := has_meta("embedded_pause")
	var target_scr := keep if not keep.is_empty() else ("settings" if embedded else "main")
	if not embedded:
		_ensure_screen("main")
	_ensure_screen(target_scr)
	_last_elrs_status_key = ""
	_refresh_masthead_and_nav_language()
	_apply_masthead_layout()
	_show(target_scr if _screens.has(target_scr) else ("settings" if embedded else "main"))
	_update_status()
	_update_nav_capsule()
	MenuUI.localize_tree(self)
	_rebuilding_screens = false
	_lang_toggle_busy = false


func _spacer(height: float, flags: int = Control.SIZE_SHRINK_CENTER) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = _fs(height)
	c.size_flags_vertical = flags
	if (flags & Control.SIZE_EXPAND) != 0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _release_preview(holder: Node3D) -> void:
	if not is_instance_valid(holder):
		return
	# Release per-instance mesh bindings before the preview subtree is destroyed.
	# Leave shared catalog meshes and their surface materials untouched.
	for instance in holder.find_children("*", "MeshInstance3D", true, false):
		instance.mesh = null
	for child in holder.get_children():
		child.queue_free()


func _exit_tree() -> void:
	_flush_pending_menu_saves()
	if _save_settings_timer != null and is_instance_valid(_save_settings_timer):
		_save_settings_timer.stop()
		_save_settings_timer.queue_free()
		_save_settings_timer = null
	if _async_load_active and _async_load_path != "":
		# Drain the pending request so the worker thread never outlives the menu.
		ResourceLoader.load_threaded_get(_async_load_path)
	_async_load_active = false
	_async_load_path = ""
	_async_loading_bar = null
	_hero_load_token += 1
	_hangar_load_token += 1
	var vp := get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_mobile_viewport_resized):
		vp.size_changed.disconnect(_on_mobile_viewport_resized)
	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and Global.is_connected("hud_layout_changed", Callable(self, "_sync_hud_sliders")):
		Global.disconnect("hud_layout_changed", Callable(self, "_sync_hud_sliders"))
	if is_instance_valid(Progress) and Progress.coins_changed.is_connected(_on_mobile_coins_changed):
		Progress.coins_changed.disconnect(_on_mobile_coins_changed)
	if BluetoothControllerInput != null:
		BluetoothControllerInput.set_capture_mode(false)
		if BluetoothControllerInput.connection_changed.is_connected(_on_bt_controller_changed):
			BluetoothControllerInput.connection_changed.disconnect(_on_bt_controller_changed)
		if BluetoothControllerInput.status_changed.is_connected(_on_bt_status_changed):
			BluetoothControllerInput.status_changed.disconnect(_on_bt_status_changed)
	if _prefetch_timer != null and is_instance_valid(_prefetch_timer):
		_prefetch_timer.stop()
		_prefetch_timer.queue_free()
		_prefetch_timer = null
	if DroneCatalog != null and DroneCatalog.has_method("flush_prefetch"):
		DroneCatalog.call("flush_prefetch")
	_release_preview(_hero_holder)
	_release_preview(_hangar_holder)
	if not _handing_off_loading and _loading_layer != null and is_instance_valid(_loading_layer):
		_loading_layer.queue_free()
		_loading_layer = null
	_screens.clear()
	_settings_panels.clear()
	_settings_tab_buttons.clear()
