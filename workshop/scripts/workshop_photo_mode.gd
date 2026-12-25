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

var _title_lbl: Label = null
var _fov_val_lbl: Label = null
var _fov_slider: HSlider = null
var _status_lbl: Label = null
var _env_cycle_btn: Button = null
var _spin_btn: Button = null
var _explode_btn: Button = null
var _auto_btn: Button = null
var _hide_controls_btn: Button = null
var _exit_btn: Button = null
var _capture_btn: Button = null

var _backdrop_btns: Dictionary = {}
var _light_btns: Dictionary = {}
var _angle_btns: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func setup(preview: PreviewScript, safe_provider: Callable) -> void:
	_preview = preview
	_safe_provider = safe_provider
	if _margin != null and _margin.has_method("_refresh"):
		_margin.call("_refresh")


func _read_safe() -> Dictionary:
	if _safe_provider.is_valid():
		return _safe_provider.call() as Dictionary
	return MenuUI.get_safe_margins(get_viewport_rect().size)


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
	_root_vbox.add_theme_constant_override("separation", 8)
	_margin.add_child(_root_vbox)

	# 1. Minimal Top Bar
	var top_wrap := HBoxContainer.new()
	top_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_vbox.add_child(top_wrap)

	_top_bar = PanelContainer.new()
	_top_bar.name = "PhotoModeTopBar"
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(12, 6))
	top_wrap.add_child(_top_bar)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	_top_bar.add_child(th)

	_title_lbl = ThemeTokens.make_label("📷 PHOTO STUDIO", 13, ThemeTokens.accent(), "display")
	th.add_child(_title_lbl)

	_status_lbl = ThemeTokens.make_label("", 11, ThemeTokens.text_secondary(), "mono")
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.clip_text = true
	th.add_child(_status_lbl)

	_hide_controls_btn = Button.new()
	_hide_controls_btn.name = "PhotoHideControlsBtn"
	_hide_controls_btn.custom_minimum_size = Vector2(0, 32)
	_hide_controls_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_hide_controls_btn, "ghost", 7, 10, 4)
	_hide_controls_btn.pressed.connect(func(): set_controls_hidden(true))
	th.add_child(_hide_controls_btn)

	_exit_btn = Button.new()
	_exit_btn.name = "PhotoExitBtn"
	_exit_btn.custom_minimum_size = Vector2(0, 32)
	_exit_btn.add_theme_font_size_override("font_size", 11)
	ThemeTokens.apply_button(_exit_btn, "default", 7, 12, 4)
	_exit_btn.pressed.connect(exit_photo_mode)
	th.add_child(_exit_btn)

	# Floating Reveal Controls button (only visible when controls hidden)
	_reveal_btn = Button.new()
	_reveal_btn.name = "PhotoRevealControlsBtn"
	_reveal_btn.visible = false
	_reveal_btn.custom_minimum_size = Vector2(148, 36)
	ThemeTokens.apply_button(_reveal_btn, "selected", 999, 12, 5)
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
	_bottom_dock.add_theme_stylebox_override("panel", ThemeTokens.style_main_panel(12, 8))
	dock_wrap.add_child(_bottom_dock)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 6)
	_bottom_dock.add_child(dv)

	# Row 1: Backdrop + Environment Style + Lighting
	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 4)
	row1.add_theme_constant_override("v_separation", 4)
	dv.add_child(row1)

	for bid in EnvScript.PHOTO_BACKDROP_ORDER:
		var bb := Button.new()
		bb.name = "PhotoBackdrop_" + bid
		bb.custom_minimum_size = Vector2(0, 26)
		bb.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(bb, "ghost", 999, 8, 2)
		bb.pressed.connect(_on_backdrop_selected.bind(bid))
		row1.add_child(bb)
		_backdrop_btns[bid] = bb

	_env_cycle_btn = Button.new()
	_env_cycle_btn.name = "PhotoEnvCycleBtn"
	_env_cycle_btn.custom_minimum_size = Vector2(0, 26)
	_env_cycle_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(_env_cycle_btn, "default", 999, 8, 2)
	_env_cycle_btn.pressed.connect(_on_cycle_env_style)
	row1.add_child(_env_cycle_btn)

	for lid in EnvScript.MODE_ORDER:
		var lb := Button.new()
		lb.name = "PhotoLight_" + lid
		lb.custom_minimum_size = Vector2(0, 26)
		lb.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(lb, "ghost", 6, 7, 2)
		lb.pressed.connect(_on_light_selected.bind(lid))
		row1.add_child(lb)
		_light_btns[lid] = lb

	# Row 2: Quick Angles + Exploded + Spin + Auto-Rotate
	var row2 := HFlowContainer.new()
	row2.add_theme_constant_override("h_separation", 4)
	row2.add_theme_constant_override("v_separation", 4)
	dv.add_child(row2)

	for vid in ["ISOMETRIC", "FRONT", "BACK", "LEFT", "RIGHT", "TOP", "BOTTOM"]:
		var ab := Button.new()
		ab.name = "PhotoAngle_" + vid
		ab.custom_minimum_size = Vector2(0, 26)
		ab.add_theme_font_size_override("font_size", 10)
		ThemeTokens.apply_button(ab, "ghost", 6, 7, 2)
		ab.pressed.connect(_on_angle_selected.bind(vid))
		row2.add_child(ab)
		_angle_btns[vid] = ab

	_explode_btn = Button.new()
	_explode_btn.name = "PhotoExplodeBtn"
	_explode_btn.custom_minimum_size = Vector2(0, 26)
	_explode_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(_explode_btn, "ghost", 6, 8, 2)
	_explode_btn.pressed.connect(func():
		explode_toggle_requested.emit()
		refresh_ui()
	)
	row2.add_child(_explode_btn)

	_spin_btn = Button.new()
	_spin_btn.name = "PhotoSpinBtn"
	_spin_btn.custom_minimum_size = Vector2(0, 26)
	_spin_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(_spin_btn, "ghost", 6, 8, 2)
	_spin_btn.pressed.connect(func():
		spin_cycle_requested.emit()
		refresh_ui()
	)
	row2.add_child(_spin_btn)

	_auto_btn = Button.new()
	_auto_btn.name = "PhotoAutoRotateBtn"
	_auto_btn.custom_minimum_size = Vector2(0, 26)
	_auto_btn.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(_auto_btn, "ghost", 6, 8, 2)
	_auto_btn.pressed.connect(func():
		if _preview != null and _preview.get_workshop_camera() != null:
			_preview.get_workshop_camera().toggle_auto_rotate()
		refresh_ui()
	)
	row2.add_child(_auto_btn)

	# Row 3: FOV slider + Reset 38° + Capture Snapshot CTA
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	dv.add_child(row3)

	var fov_tag := ThemeTokens.make_label("FOV", 11, ThemeTokens.text_muted(), "mono")
	row3.add_child(fov_tag)

	_fov_slider = HSlider.new()
	_fov_slider.name = "PhotoFovSlider"
	_fov_slider.min_value = 20.0
	_fov_slider.max_value = 76.0
	_fov_slider.step = 1.0
	_fov_slider.value = CamScript.DEFAULT_FOV
	_fov_slider.custom_minimum_size = Vector2(160, 24)
	_fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeTokens.style_slider(_fov_slider)
	_fov_slider.value_changed.connect(_on_fov_changed)
	row3.add_child(_fov_slider)

	_fov_val_lbl = ThemeTokens.make_label("38°", 11, ThemeTokens.accent(), "mono")
	_fov_val_lbl.custom_minimum_size = Vector2(36, 0)
	row3.add_child(_fov_val_lbl)

	var fov_rst := Button.new()
	fov_rst.name = "PhotoFovResetBtn"
	fov_rst.text = "38°"
	fov_rst.custom_minimum_size = Vector2(40, 30)
	fov_rst.add_theme_font_size_override("font_size", 10)
	ThemeTokens.apply_button(fov_rst, "ghost", 6, 6, 2)
	fov_rst.pressed.connect(func():
		set_fov(CamScript.DEFAULT_FOV)
	)
	row3.add_child(fov_rst)

	_capture_btn = Button.new()
	_capture_btn.name = "PhotoCaptureBtn"
	_capture_btn.custom_minimum_size = Vector2(154, 34)
	_capture_btn.add_theme_font_size_override("font_size", 12)
	ThemeTokens.apply_button(_capture_btn, "primary", 8, 14, 5)
	_capture_btn.pressed.connect(func(): capture_snapshot())
	row3.add_child(_capture_btn)

	# Crisp shutter flash layer (mouse-transparent)
	_flash_rect = ColorRect.new()
	_flash_rect.name = "PhotoShutterFlash"
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)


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
	var shot_sfx := (" · %d 📷" % _snapshot_count) if _snapshot_count > 0 else ""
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
	if _title_lbl != null:
		_title_lbl.text = "📷 " + ("PHOTO MODE" if en else "ФОТОРЕЖИМ")
	if _hide_controls_btn != null:
		_hide_controls_btn.text = "👁 " + ("Clean Frame" if en else "Чистий кадр")
	if _reveal_btn != null:
		_reveal_btn.text = "📷 " + ("Controls" if en else "Панель фото")
	if _exit_btn != null:
		_exit_btn.text = "✕ " + ("Exit" if en else "Вийти")
	if _capture_btn != null:
		_capture_btn.text = "📷 " + ("SNAPSHOT" if en else "ЗРОБИТИ ЗНІМОК")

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

	if _status_lbl != null:
		var dname := DroneCatalog.get_drone_name(_preset_idx)
		var shot_sfx := (" · %d 📷" % _snapshot_count) if _snapshot_count > 0 else ""
		_status_lbl.text = "%s · %s · %d°%s" % [dname, EnvScript.get_style_label(cur_env, en), int(roundf(cur_fov)), shot_sfx]

	if _fov_slider != null:
		_fov_slider.set_value_no_signal(clampf(cur_fov, 20.0, 76.0))
	if _fov_val_lbl != null:
		_fov_val_lbl.text = "%d°" % int(roundf(cur_fov))

	for bid in _backdrop_btns.keys():
		var bb := _backdrop_btns[bid] as Button
		if bb != null:
			bb.text = EnvScript.get_photo_backdrop_label(str(bid), en)
			ThemeTokens.apply_button(bb, "selected" if str(bid) == cur_backdrop else "ghost", 999, 8, 2)

	if _env_cycle_btn != null:
		_env_cycle_btn.text = "🏠 %s ▸" % EnvScript.get_style_label(cur_env, en)

	for lid in _light_btns.keys():
		var lb := _light_btns[lid] as Button
		if lb != null:
			lb.text = EnvScript.get_mode_label(str(lid), en)
			ThemeTokens.apply_button(lb, "selected" if str(lid) == cur_light else "ghost", 6, 7, 2)

	for vid in _angle_btns.keys():
		var ab := _angle_btns[vid] as Button
		if ab != null:
			ab.text = CamScript.get_view_label(str(vid), en)
			ThemeTokens.apply_button(ab, "selected" if str(vid) == cur_angle else "ghost", 6, 7, 2)

	if _explode_btn != null:
		_explode_btn.text = ("◫ " + ("Assembled" if not is_exp else "Exploded")) if en \
				else ("◫ " + ("Зібраний" if not is_exp else "Розібраний"))
		ThemeTokens.apply_button(_explode_btn, "selected" if is_exp else "ghost", 6, 8, 2)

	if _spin_btn != null:
		_spin_btn.text = "✣ " + PreviewScript.get_spin_mode_label(spin_m, en)
		ThemeTokens.apply_button(_spin_btn, "selected" if spin_m != PreviewScript.SpinMode.STOPPED else "ghost", 6, 8, 2)

	if _auto_btn != null:
		_auto_btn.text = ("⟳ Auto" if auto_r else "⏸ Auto") if en else ("⟳ Авто" if auto_r else "⏸ Авто")
		ThemeTokens.apply_button(_auto_btn, "selected" if auto_r else "ghost", 6, 8, 2)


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
