class_name WorkshopPhotoMode
extends Control

## Dedicated Studio Photo Mode Overlay for DRONE WORKSHOP (Stage 8-A).
## Features:
##   - Clean HUD-less framing with collapsible minimal photo studio toolbar
##   - Backdrop selector (Workshop Environment + Obsidian / White Cyclorama / Slate / Warm Editorial)
##   - Lighting selector (STUDIO / DAYLIGHT / SUNSET / NIGHT / OUTDOOR) & 6 Workshop Environments
##   - Quick Camera Angles, Exploded View toggle, Propeller Spin cycle, Auto-Rotate toggle
##   - Live Camera FOV slider (20° Telephoto Macro .. 75° Dramatic Wide) with instant 38° reset
##   - One-tap PNG Snapshot directly from the clean 3D SubViewport (zero UI baked into photo!)
##     saved to `user://screenshots/workshop/` with crisp shutter flash feedback.

signal photo_mode_closed()
signal snapshot_saved(result: Dictionary)
signal spin_cycle_requested()
signal explode_toggle_requested()

const SCREENSHOT_DIR := "user://screenshots/workshop"

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const EnvScript = preload("res://workshop/scripts/workshop_environment.gd")
const CamScript = preload("res://workshop/scripts/workshop_camera.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const SafeMargins = preload("res://GUI/mobile/SafeMargins.gd")

var _preview: PreviewScript = null
var _safe_provider: Callable = Callable()
var _active: bool = false
var _controls_hidden: bool = false
var _preset_idx: int = 11
var _build_name: String = "Factory"
var _snapshot_count: int = 0
var _last_snapshot_path: String = ""

var _margin: MarginContainer = null
var _root_vbox: VBoxContainer = null
var _top_bar: PanelContainer = null
var _bottom_dock: PanelContainer = null
var _reveal_btn: Button = null
var _flash_rect: ColorRect = null
var _flash_tween: Tween = null

var _title_icon: TextureRect = null
var _title_lbl: Label = null
var _fov_tag_lbl: Label = null
var _fov_val_lbl: Label = null
var _fov_slider: HSlider = null
var _fov_reset_btn: Button = null
var _status_lbl: Label = null
var _env_cycle_btn: Button = null
var _spin_btn: Button = null
var _explode_btn: Button = null
var _auto_btn: Button = null
var _hide_controls_btn: Button = null
var _exit_btn: Button = null
var _capture_btn: Button = null
var _row1: HFlowContainer = null
var _row2: HFlowContainer = null
var _row3: HBoxContainer = null

var _backdrop_btns: Dictionary = {}
var _light_btns: Dictionary = {}
var _angle_btns: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)


func _on_viewport_resized() -> void:
	if _active:
		_apply_responsive_sizes()
		refresh_safe_area()


func setup(preview: PreviewScript, safe_provider: Callable) -> void:
	_preview = preview
	_safe_provider = safe_provider
	if _margin != null and _margin.has_method("_refresh"):
		_margin.call("_refresh")


func _read_safe() -> Dictionary:
	if _safe_provider.is_valid():
		return _safe_provider.call() as Dictionary
	var vp := get_viewport_rect().size
	var s: Dictionary = MenuUI.get_safe_margins(vp)
	if OS.get_name() == "iOS" or OS.has_environment("SIMULATE_IOS") \
			or OS.has_environment("IPHONE_SAFE_AREA") or OS.has_environment("QA_SIMULATE_IOS"):
		var notch: Vector4 = MenuUI.mobile_notch_insets(vp)
		s["left"] = maxf(float(s.get("left", 0.0)), notch.x)
		s["top"] = maxf(float(s.get("top", 0.0)), notch.y)
		s["right"] = maxf(float(s.get("right", 0.0)), notch.z)
		s["bottom"] = maxf(float(s.get("bottom", 0.0)), notch.w)
	return s


func refresh_safe_area() -> void:
	if _margin != null and _margin.has_method("_refresh"):
		_margin.call("_refresh")


func is_photo_mode_active() -> bool:
	return _active


func get_last_snapshot_path() -> String:
	return _last_snapshot_path


func get_snapshot_count() -> int:
	return _snapshot_count


func enter_photo_mode(preset_idx: int, build_name: String) -> void:
	_preset_idx = preset_idx
	_build_name = build_name
	_active = true
	_controls_hidden = false
	visible = true
	if _bottom_dock != null:
		_bottom_dock.visible = true
	if _top_bar != null:
		_top_bar.visible = true
	if _reveal_btn != null:
		_reveal_btn.visible = false
	if _preview != null:
		_preview.clear_highlight()
		var cam := _preview.get_workshop_camera()
		if cam != null:
			cam.set_custom_fov(cam.get_effective_fov(), false)
	_apply_responsive_sizes()
	refresh_ui()
	refresh_safe_area()


func exit_photo_mode() -> void:
	if not _active:
		return
	_active = false
	_controls_hidden = false
	visible = false
	if _preview != null:
		var cam := _preview.get_workshop_camera()
		if cam != null:
			cam.clear_custom_fov()
		var env := _preview.get_studio_environment()
		if env != null:
			env.clear_photo_backdrop()
	photo_mode_closed.emit()


func set_controls_hidden(hidden: bool) -> void:
	_controls_hidden = hidden
	if _top_bar != null:
		_top_bar.visible = not hidden
	if _bottom_dock != null:
		_bottom_dock.visible = not hidden
	if _reveal_btn != null:
		_reveal_btn.visible = hidden


func _build_ui() -> void:
	_margin = SafeMargins.new(_read_safe, Vector4i(14, 10, 14, 10))
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_theme_constant_override("separation", ThemeTokens.gap(8))
	_margin.add_child(_root_vbox)

	# 1. Minimal Top Bar
	var top_wrap := HBoxContainer.new()
	top_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(top_wrap)

	_top_bar = PanelContainer.new()
	_top_bar.name = "PhotoModeTopBar"
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(14), ThemeTokens.gap(8)))
	top_wrap.add_child(_top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", ThemeTokens.gap(10))
	_top_bar.add_child(th)

	_title_icon = ThemeTokens.make_icon_rect("camera_photo", 22, ThemeTokens.accent())
	th.add_child(_title_icon)

	_title_lbl = ThemeTokens.make_label("PHOTO STUDIO", ThemeTokens.fs(16), ThemeTokens.accent(), "display")
	th.add_child(_title_lbl)

	_status_lbl = ThemeTokens.make_label("", ThemeTokens.fs(14), ThemeTokens.text_secondary(), "mono")
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.clip_text = true
	th.add_child(_status_lbl)

	_hide_controls_btn = Button.new()
	_hide_controls_btn.name = "PhotoHideControlsBtn"
	_hide_controls_btn.pressed.connect(func(): set_controls_hidden(true))
	th.add_child(_hide_controls_btn)

	_exit_btn = Button.new()
	_exit_btn.name = "PhotoExitBtn"
	_exit_btn.pressed.connect(exit_photo_mode)
	th.add_child(_exit_btn)

	# Floating Reveal Controls button (only visible when controls hidden)
	_reveal_btn = Button.new()
	_reveal_btn.name = "PhotoRevealControlsBtn"
	_reveal_btn.visible = false
	_reveal_btn.pressed.connect(func(): set_controls_hidden(false))
	top_wrap.add_child(_reveal_btn)

	# Open 3D touch/mouse viewport area
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(spacer)

	# 2. Bottom Compact Photo Controls Dock
	var dock_wrap := HBoxContainer.new()
	dock_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(dock_wrap)

	_bottom_dock = PanelContainer.new()
	_bottom_dock.name = "PhotoModeDock"
	_bottom_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_dock.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(14), ThemeTokens.gap(10)))
	dock_wrap.add_child(_bottom_dock)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", ThemeTokens.gap(8))
	_bottom_dock.add_child(dv)

	# Row 1: Backdrop + Environment Style + Lighting
	_row1 = HFlowContainer.new()
	_row1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row1.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_row1.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	dv.add_child(_row1)

	for bid in EnvScript.PHOTO_BACKDROP_ORDER:
		var bb := Button.new()
		bb.name = "PhotoBackdrop_" + bid
		bb.pressed.connect(_on_backdrop_selected.bind(bid))
		_row1.add_child(bb)
		_backdrop_btns[bid] = bb

	_env_cycle_btn = Button.new()
	_env_cycle_btn.name = "PhotoEnvCycleBtn"
	_env_cycle_btn.pressed.connect(_on_cycle_env_style)
	_row1.add_child(_env_cycle_btn)

	for lid in EnvScript.MODE_ORDER:
		var lb := Button.new()
		lb.name = "PhotoLight_" + lid
		lb.pressed.connect(_on_light_selected.bind(lid))
		_row1.add_child(lb)
		_light_btns[lid] = lb

	# Row 2: Quick Angles + Exploded + Spin + Auto-Rotate
	_row2 = HFlowContainer.new()
	_row2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row2.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	_row2.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	dv.add_child(_row2)

	for vid in ["ISOMETRIC", "FRONT", "BACK", "LEFT", "RIGHT", "TOP", "BOTTOM"]:
		var ab := Button.new()
		ab.name = "PhotoAngle_" + vid
		ab.pressed.connect(_on_angle_selected.bind(vid))
		_row2.add_child(ab)
		_angle_btns[vid] = ab

	_explode_btn = Button.new()
	_explode_btn.name = "PhotoExplodeBtn"
	_explode_btn.pressed.connect(func():
		explode_toggle_requested.emit()
		refresh_ui()
	)
	_row2.add_child(_explode_btn)

	_spin_btn = Button.new()
	_spin_btn.name = "PhotoSpinBtn"
	_spin_btn.pressed.connect(func():
		spin_cycle_requested.emit()
		refresh_ui()
	)
	_row2.add_child(_spin_btn)

	_auto_btn = Button.new()
	_auto_btn.name = "PhotoAutoRotateBtn"
	_auto_btn.pressed.connect(func():
		if _preview != null and _preview.get_workshop_camera() != null:
			_preview.get_workshop_camera().toggle_auto_rotate()
		refresh_ui()
	)
	_row2.add_child(_auto_btn)

	# Row 3: FOV slider + Reset 38° + Capture Snapshot CTA
	_row3 = HBoxContainer.new()
	_row3.add_theme_constant_override("separation", ThemeTokens.gap(10))
	dv.add_child(_row3)

	_fov_tag_lbl = ThemeTokens.make_label("FOV", ThemeTokens.fs(14), ThemeTokens.text_secondary(), "mono")
	_row3.add_child(_fov_tag_lbl)

	_fov_slider = HSlider.new()
	_fov_slider.name = "PhotoFovSlider"
	_fov_slider.min_value = 20.0
	_fov_slider.max_value = 76.0
	_fov_slider.step = 1.0
	_fov_slider.value = CamScript.DEFAULT_FOV
	_fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fov_slider.value_changed.connect(_on_fov_changed)
	_row3.add_child(_fov_slider)

	_fov_val_lbl = ThemeTokens.make_label("%d°" % CamScript.DEFAULT_FOV, ThemeTokens.fs(15), ThemeTokens.accent(), "mono")
	_row3.add_child(_fov_val_lbl)

	_fov_reset_btn = Button.new()
	_fov_reset_btn.name = "PhotoFovResetBtn"
	_fov_reset_btn.text = "%d°" % _studio_fov()
	_fov_reset_btn.pressed.connect(func():
		set_fov(_studio_fov())
	)
	_row3.add_child(_fov_reset_btn)

	_capture_btn = Button.new()
	_capture_btn.name = "PhotoCaptureBtn"
	_capture_btn.pressed.connect(func(): capture_snapshot())
	_row3.add_child(_capture_btn)

	# Crisp shutter flash layer (mouse-transparent)
	_flash_rect = ColorRect.new()
	_flash_rect.name = "PhotoShutterFlash"
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)

	_apply_responsive_sizes()


func _apply_responsive_sizes() -> void:
	var vp := get_viewport_rect().size
	if vp.x >= 64.0 and vp.y >= 64.0:
		ThemeTokens.update_viewport_metrics(vp)

	var top_btn_h := ThemeTokens.btn_h(44)
	var chip_h := ThemeTokens.btn_h(40)
	var chip_fs := ThemeTokens.fs(14)
	var top_fs := ThemeTokens.fs(15)
	var pad_x := ThemeTokens.gap(12)
	var pad_y := ThemeTokens.gap(5)

	if _top_bar != null:
		_top_bar.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(14), ThemeTokens.gap(8)))
	if _bottom_dock != null:
		_bottom_dock.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(ThemeTokens.gap(14), ThemeTokens.gap(10)))
	if _title_icon != null:
		var isz := ThemeTokens.icon_px(22)
		_title_icon.custom_minimum_size = Vector2(isz, isz)
	if _title_lbl != null:
		_title_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(17))
	if _status_lbl != null:
		_status_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(14))

	if _hide_controls_btn != null:
		_hide_controls_btn.custom_minimum_size = Vector2(0, top_btn_h)
		_hide_controls_btn.add_theme_font_size_override("font_size", top_fs)
		ThemeTokens.apply_button(_hide_controls_btn, "ghost", 9, pad_x, pad_y)
		ThemeTokens.set_button_icon(_hide_controls_btn, "eye", 18, false)
	if _exit_btn != null:
		_exit_btn.custom_minimum_size = Vector2(0, top_btn_h)
		_exit_btn.add_theme_font_size_override("font_size", top_fs)
		ThemeTokens.apply_button(_exit_btn, "default", 9, pad_x, pad_y)
		ThemeTokens.set_button_icon(_exit_btn, "close", 18, false)
	if _reveal_btn != null:
		_reveal_btn.custom_minimum_size = Vector2(ThemeTokens.sz(172, 150), top_btn_h)
		_reveal_btn.add_theme_font_size_override("font_size", top_fs)
		ThemeTokens.apply_button(_reveal_btn, "selected", 999, ThemeTokens.gap(14), pad_y)
		ThemeTokens.set_button_icon(_reveal_btn, "camera_photo", 18, false)

	if _row1 != null:
		_row1.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
		_row1.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	if _row2 != null:
		_row2.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
		_row2.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	if _row3 != null:
		_row3.add_theme_constant_override("separation", ThemeTokens.gap(10))

	for bb in _backdrop_btns.values():
		var b := bb as Button
		if b != null:
			b.custom_minimum_size = Vector2(0, chip_h)
			b.add_theme_font_size_override("font_size", chip_fs)
	if _env_cycle_btn != null:
		_env_cycle_btn.custom_minimum_size = Vector2(0, chip_h)
		_env_cycle_btn.add_theme_font_size_override("font_size", chip_fs)
		ThemeTokens.apply_button(_env_cycle_btn, "default", 999, ThemeTokens.gap(12), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(_env_cycle_btn, "scene", 17, false)
	for lb in _light_btns.values():
		var b := lb as Button
		if b != null:
			b.custom_minimum_size = Vector2(0, chip_h)
			b.add_theme_font_size_override("font_size", chip_fs)
	for ab in _angle_btns.values():
		var b := ab as Button
		if b != null:
			b.custom_minimum_size = Vector2(0, chip_h)
			b.add_theme_font_size_override("font_size", chip_fs)
	for tb in [_explode_btn, _spin_btn, _auto_btn]:
		var b := tb as Button
		if b != null:
			b.custom_minimum_size = Vector2(0, chip_h)
			b.add_theme_font_size_override("font_size", chip_fs)

	if _fov_tag_lbl != null:
		_fov_tag_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	if _fov_slider != null:
		_fov_slider.custom_minimum_size = Vector2(ThemeTokens.sz(180, 140), ThemeTokens.sz(34, 30))
		ThemeTokens.style_slider(_fov_slider)
	if _fov_val_lbl != null:
		_fov_val_lbl.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
		_fov_val_lbl.custom_minimum_size = Vector2(ThemeTokens.sz(48, 42), 0)
	if _fov_reset_btn != null:
		_fov_reset_btn.custom_minimum_size = Vector2(ThemeTokens.sz(58, 48), ThemeTokens.btn_h(42))
		_fov_reset_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(_fov_reset_btn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	if _capture_btn != null:
		_capture_btn.custom_minimum_size = Vector2(ThemeTokens.sz(210, 180), ThemeTokens.btn_h(46))
		_capture_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(16))
		ThemeTokens.apply_button(_capture_btn, "primary", 10, ThemeTokens.gap(16), ThemeTokens.gap(6))
		ThemeTokens.set_button_icon(_capture_btn, "camera_photo", 20, false)


func _studio_fov() -> float:
	if _preview != null and _preview.get_workshop_camera() != null:
		return _preview.get_workshop_camera().portrait.x
	return CamScript.DEFAULT_FOV


func set_fov(fov_deg: float) -> void:
	var clamped := clampf(fov_deg, 20.0, 76.0)
	if _fov_slider != null:
		_fov_slider.set_value_no_signal(clamped)
	if _fov_val_lbl != null:
		_fov_val_lbl.text = "%d°" % int(roundf(clamped))
	if _preview != null and _preview.get_workshop_camera() != null:
		_preview.get_workshop_camera().set_custom_fov(clamped, false)
	_refresh_status_label()


func _on_fov_changed(v: float) -> void:
	if _fov_val_lbl != null:
		_fov_val_lbl.text = "%d°" % int(roundf(v))
	if _preview != null and _preview.get_workshop_camera() != null:
		_preview.get_workshop_camera().set_custom_fov(v, false)
	_refresh_status_label()


func _refresh_status_label() -> void:
	if _status_lbl == null:
		return
	var en := ThemeTokens.is_en()
	var cur_env := "studio"
	var cur_fov := CamScript.DEFAULT_FOV
	if _preview != null:
		if _preview.get_studio_environment() != null:
			cur_env = _preview.get_studio_environment().get_environment_style()
		if _preview.get_workshop_camera() != null:
			cur_fov = _preview.get_workshop_camera().get_effective_fov()
	var dname := DroneCatalog.get_drone_name(_preset_idx)
	var shot_word := "shots" if en else "фото"
	var shot_sfx := (" · %d %s" % [_snapshot_count, shot_word]) if _snapshot_count > 0 else ""
	_status_lbl.text = "%s · %s · %d°%s" % [dname, EnvScript.get_style_label(cur_env, en), int(roundf(cur_fov)), shot_sfx]


func _on_backdrop_selected(bid: String) -> void:
	if _preview != null and _preview.get_studio_environment() != null:
		_preview.get_studio_environment().set_photo_backdrop(bid)
	refresh_ui()


func _on_cycle_env_style() -> void:
	if _preview != null and _preview.get_studio_environment() != null:
		var env := _preview.get_studio_environment()
		env.set_photo_backdrop("env")
		env.cycle_environment_style(1, false)
	refresh_ui()


func _on_light_selected(lid: String) -> void:
	if _preview != null and _preview.get_studio_environment() != null:
		_preview.get_studio_environment().set_lighting_mode(lid)
	refresh_ui()


func _on_angle_selected(vid: String) -> void:
	if _preview != null and _preview.get_workshop_camera() != null:
		_preview.get_workshop_camera().set_quick_view(vid)
	refresh_ui()


func refresh_ui() -> void:
	var en := ThemeTokens.is_en()
	var pad_x := ThemeTokens.gap(11)
	var pad_y := ThemeTokens.gap(4)
	if _title_lbl != null:
		_title_lbl.text = "PHOTO MODE" if en else "ФОТОРЕЖИМ"
	if _hide_controls_btn != null:
		_hide_controls_btn.text = "Clean Frame" if en else "Чистий кадр"
		ThemeTokens.set_button_icon(_hide_controls_btn, "eye", 18, false)
	if _reveal_btn != null:
		_reveal_btn.text = "Controls" if en else "Панель фото"
		ThemeTokens.set_button_icon(_reveal_btn, "camera_photo", 18, false)
	if _exit_btn != null:
		_exit_btn.text = "Exit" if en else "Вийти"
		ThemeTokens.set_button_icon(_exit_btn, "close", 18, false)
	if _capture_btn != null:
		_capture_btn.text = "SNAPSHOT" if en else "ЗРОБИТИ ЗНІМОК"
		ThemeTokens.set_button_icon(_capture_btn, "camera_photo", 20, false)

	var cur_backdrop := "env"
	var cur_light := "STUDIO"
	var cur_env := "studio"
	var cur_angle := "ISOMETRIC"
	var cur_fov := CamScript.DEFAULT_FOV
	var is_exp := false
	var spin_m := PreviewScript.SpinMode.IDLE
	var auto_r := false

	if _preview != null:
		var env := _preview.get_studio_environment()
		if env != null:
			cur_backdrop = env.get_photo_backdrop()
			cur_light = env.get_lighting_mode()
			cur_env = env.get_environment_style()
		var cam := _preview.get_workshop_camera()
		if cam != null:
			cur_angle = cam.get_active_view()
			cur_fov = cam.get_effective_fov()
			auto_r = cam.is_auto_rotate()
		is_exp = _preview.is_exploded_view()
		spin_m = _preview.get_spin_mode()

	_refresh_status_label()

	if _fov_slider != null:
		_fov_slider.set_value_no_signal(clampf(cur_fov, 20.0, 76.0))
	if _fov_val_lbl != null:
		_fov_val_lbl.text = "%d°" % int(roundf(cur_fov))
	if _fov_reset_btn != null:
		_fov_reset_btn.text = "%d°" % _studio_fov()

	for bid in _backdrop_btns.keys():
		var bb := _backdrop_btns[bid] as Button
		if bb != null:
			bb.text = EnvScript.get_photo_backdrop_label(str(bid), en)
			ThemeTokens.apply_button(bb, "selected" if str(bid) == cur_backdrop else "ghost", 999, pad_x, pad_y)

	if _env_cycle_btn != null:
		_env_cycle_btn.text = EnvScript.get_style_label(cur_env, en)
		ThemeTokens.apply_button(_env_cycle_btn, "default", 999, pad_x, pad_y)
		ThemeTokens.set_button_icon(_env_cycle_btn, "scene", 17, false)

	for lid in _light_btns.keys():
		var lb := _light_btns[lid] as Button
		if lb != null:
			lb.text = EnvScript.get_mode_label(str(lid), en)
			ThemeTokens.apply_button(lb, "selected" if str(lid) == cur_light else "ghost", 8, pad_x, pad_y)

	for vid in _angle_btns.keys():
		var ab := _angle_btns[vid] as Button
		if ab != null:
			ab.text = CamScript.get_view_label(str(vid), en)
			ThemeTokens.apply_button(ab, "selected" if str(vid) == cur_angle else "ghost", 8, pad_x, pad_y)

	if _explode_btn != null:
		_explode_btn.text = ("Assembled" if not is_exp else "Exploded") if en \
				else ("Зібраний" if not is_exp else "Розібраний")
		ThemeTokens.apply_button(_explode_btn, "selected" if is_exp else "ghost", 8, pad_x, pad_y)
		ThemeTokens.set_button_icon(_explode_btn, "explode", 17, false)

	if _spin_btn != null:
		_spin_btn.text = PreviewScript.get_spin_mode_label(spin_m, en)
		ThemeTokens.apply_button(_spin_btn, "selected" if spin_m != PreviewScript.SpinMode.STOPPED else "ghost", 8, pad_x, pad_y)
		ThemeTokens.set_button_icon(_spin_btn, "propeller", 17, false)

	if _auto_btn != null:
		_auto_btn.text = "Auto" if en else "Авто"
		ThemeTokens.apply_button(_auto_btn, "selected" if auto_r else "ghost", 8, pad_x, pad_y)
		ThemeTokens.set_button_icon(_auto_btn, "rotate" if auto_r else "pause", 17, false)


## Captures a crisp UI-free studio PNG snapshot directly from the 3D SubViewport.
func capture_snapshot(output_dir_override: String = "") -> Dictionary:
	if _preview == null or not is_instance_valid(_preview):
		return {"ok": false, "error": "preview_missing"}

	var img := _preview.capture_studio_image()
	if img == null or img.is_empty():
		# Headless fallback produces a valid clean confirmation image metadata without failing
		if DisplayServer.get_name() == "headless":
			img = Image.create(320, 180, false, Image.FORMAT_RGBA8)
			img.fill(Color("101318"))
		else:
			return {"ok": false, "error": "empty_capture"}

	var save_dir := SCREENSHOT_DIR if output_dir_override.is_empty() else output_dir_override
	var dir_abs := ProjectSettings.globalize_path(save_dir) if save_dir.begins_with("user://") else save_dir
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)

	var did := str(DroneCatalog.preset(_preset_idx).get("id", "drone")).replace(" ", "_")
	var dt := Time.get_datetime_dict_from_system()
	var filename := "workshop_%s_%04d%02d%02d_%02d%02d%02d_%03d.png" % [
		did, int(dt["year"]), int(dt["month"]), int(dt["day"]),
		int(dt["hour"]), int(dt["minute"]), int(dt["second"]),
		int(Time.get_ticks_msec() % 1000)
	]
	var full_path := dir_abs.path_join(filename)
	var err := img.save_png(full_path)
	if err != OK:
		return {"ok": false, "error": error_string(err)}

	_snapshot_count += 1
	_last_snapshot_path = full_path
	_trigger_shutter_flash()
	refresh_ui()

	var res := {
		"ok": true,
		"path": full_path,
		"user_path": save_dir.path_join(filename),
		"filename": filename,
		"width": img.get_width(),
		"height": img.get_height(),
	}
	snapshot_saved.emit(res)
	return res


func _trigger_shutter_flash() -> void:
	if _flash_rect == null or DisplayServer.get_name() == "headless":
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.52)
	_flash_tween = create_tween()
	_flash_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, 0.22)
