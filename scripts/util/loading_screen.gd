## Full-screen mission loading card shared by AsyncSceneLoader, the main menu,
## the flight-school help page, and in-game retry/next-mission transitions.
## Features Safe Area padding, a smooth animated tactical radar spinner,
## smoothly interpolated progress bar, stage status readout, and fade-out.
class_name LoadingScreen
extends RefCounted

const BG_PATH := "res://Assets/ui/mission_loading.jpg"
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const HudLayoutManagerScript = preload("res://scripts/util/hud_layout_manager.gd")

static var _cached_bg_tex: Texture2D = null
static var _cached_bar_bg: StyleBox = null
static var _cached_bar_fill: StyleBox = null


static func clear_caches() -> void:
	_cached_bg_tex = null
	_cached_bar_bg = null
	_cached_bar_fill = null


class _LoadingAnimator:
	extends Control

	var angle: float = 0.0
	var target_pct: float = 6.0
	var display_pct: float = 6.0
	var pulse_t: float = 0.0
	var bar: ProgressBar = null
	var pct_label: Label = null
	var pulse_dot: ColorRect = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS
		custom_minimum_size = Vector2(44.0, 44.0)

	func _process(delta: float) -> void:
		var dt := clampf(delta, 0.001, 0.05)
		angle = fposmod(angle + dt * 3.4, TAU)
		pulse_t += dt * 4.2
		if absf(display_pct - target_pct) > 0.05:
			display_pct = lerpf(display_pct, target_pct, clampf(dt * 12.0, 0.12, 0.65))
		else:
			display_pct = target_pct
		if bar != null and is_instance_valid(bar):
			bar.value = display_pct
		if pct_label != null and is_instance_valid(pct_label):
			pct_label.text = "%d%%" % int(roundf(display_pct))
		if pulse_dot != null and is_instance_valid(pulse_dot):
			pulse_dot.modulate.a = 0.45 + 0.55 * (0.5 + 0.5 * sin(pulse_t))
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := clampf(minf(size.x, size.y) * 0.40, 12.0, 20.0)
		draw_circle(c, r + 3.0, Color(0.04, 0.05, 0.07, 0.72))
		draw_arc(c, r, 0.0, TAU, 36, Color(0.95, 0.85, 0.25, 0.22), 2.0, true)
		draw_arc(c, r, angle, angle + PI * 0.85, 24, VoltThemeScript.YELLOW, 2.8, true)
		draw_arc(c, r * 0.58, -angle * 1.4, -angle * 1.4 + PI * 0.65, 18, Color(0.32, 0.90, 1.0, 0.85), 2.0, true)
		draw_circle(c, 2.2, VoltThemeScript.YELLOW)


static func build(mode: int, mission_id: int, map_name: String,
		difficulty: String = "", with_progress: bool = true) -> Dictionary:
	var is_mobile := MenuUI.is_mobile_ui()
	var layer := CanvasLayer.new()
	layer.name = "GlobalLoadingOverlay"
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS

	var vp := Vector2(1280.0, 720.0)
	var ml := Engine.get_main_loop()
	if ml is SceneTree and (ml as SceneTree).root != null:
		var r := (ml as SceneTree).root.get_visible_rect().size
		if r.x > 10.0 and r.y > 10.0:
			vp = r
	var safe := HudLayoutManagerScript.get_safe_insets(vp)

	var root := Control.new()
	root.name = "LoadingRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = MenuUI.theme()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(root)

	# Full-bleed photograph, cropped to cover without stretching.
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _cached_bg_tex == null and ResourceLoader.exists(BG_PATH):
		_cached_bg_tex = load(BG_PATH) as Texture2D
	if _cached_bg_tex != null:
		bg.texture = _cached_bg_tex
	root.add_child(bg)

	# Soft vignette / contrast pass so the HUD copy stays readable on every map.
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.031, 0.031, 0.036, 0.36) if is_mobile else Color(0.008, 0.014, 0.011, 0.28)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var bottom_band := ColorRect.new()
	bottom_band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_band.offset_top = -(236.0 + safe.w)
	bottom_band.color = Color(0.031, 0.031, 0.036, 0.90) if is_mobile else Color(0.008, 0.014, 0.011, 0.74)
	bottom_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_band)

	# Safe-area-aware bottom dossier.
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	margin.offset_left = maxf(48.0, safe.x + 24.0)
	margin.offset_right = -maxf(48.0, safe.z + 24.0)
	margin.offset_top = -(214.0 + safe.w)
	margin.offset_bottom = -maxf(28.0, safe.w + 14.0)
	root.add_child(margin)

	var outer_row := HBoxContainer.new()
	outer_row.add_theme_constant_override("separation", 16)
	outer_row.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(outer_row)

	var anim := _LoadingAnimator.new()
	anim.size_flags_vertical = Control.SIZE_SHRINK_END
	outer_row.add_child(anim)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_SHRINK_END
	box.add_theme_constant_override("separation", 7)
	outer_row.add_child(box)

	var ctx_row := HBoxContainer.new()
	ctx_row.add_theme_constant_override("separation", 8)
	box.add_child(ctx_row)

	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(8.0, 8.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = VoltThemeScript.YELLOW
	ctx_row.add_child(dot)
	anim.pulse_dot = dot

	var context := Label.new()
	context.text = _context_line(mode, mission_id, map_name, difficulty)
	context.add_theme_font_size_override("font_size", 13)
	if is_mobile:
		context.add_theme_font_override("font", VoltThemeScript.font_mono())
		context.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	else:
		context.add_theme_color_override("font_color", MenuUI.FPV_AMBER)
	ctx_row.add_child(context)

	var title := Label.new()
	title.text = _title(mode)
	title.add_theme_font_size_override("font_size", 26 if is_mobile else 30)
	if is_mobile:
		title.add_theme_font_override("font", VoltThemeScript.font_display())
		title.add_theme_color_override("font_color", VoltThemeScript.TEXT)
		title.add_theme_constant_override("outline_size", 0)
	else:
		title.add_theme_color_override("font_color", MenuUI.FPV_TEXT)
		title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		title.add_theme_constant_override("outline_size", 4)
	box.add_child(title)

	var bar: ProgressBar = null
	if with_progress:
		bar = ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 100.0
		bar.value = 6.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10 if is_mobile else 12)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _cached_bar_bg == null:
			_cached_bar_bg = VoltThemeScript.panel_box(Color(0.08, 0.085, 0.10, 0.96), VoltThemeScript.BORDER, 1, 4, 0, 0, 0)
		if _cached_bar_fill == null:
			_cached_bar_fill = VoltThemeScript.panel_box(VoltThemeScript.YELLOW, VoltThemeScript.YELLOW, 0, 4, 0, 0, 0)
		bar.add_theme_stylebox_override("background", _cached_bar_bg)
		bar.add_theme_stylebox_override("fill", _cached_bar_fill)
		box.add_child(bar)
	anim.bar = bar

	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 10)
	box.add_child(tip_row)

	var tip := Label.new()
	tip.text = ("СТРІМІНГ КАРТИ ТА ПІДГОТОВКА СЦЕНИ…" if not MenuUI.is_english()
			else "STREAMING MAP & PREPARING SCENE…")
	tip.add_theme_font_size_override("font_size", 12)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_mobile:
		tip.add_theme_font_override("font", VoltThemeScript.font_ui())
		tip.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
	else:
		tip.add_theme_color_override("font_color", MenuUI.MUTED)
	tip_row.add_child(tip)

	var pct_lbl: Label = null
	if with_progress:
		pct_lbl = Label.new()
		pct_lbl.text = "6%"
		pct_lbl.add_theme_font_size_override("font_size", 13)
		if is_mobile:
			pct_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
			pct_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		else:
			pct_lbl.add_theme_color_override("font_color", MenuUI.FPV_AMBER)
		tip_row.add_child(pct_lbl)
	anim.pct_label = pct_lbl

	layer.set_meta("loading_root", root)
	layer.set_meta("progress_bar", bar)
	layer.set_meta("tip_label", tip)
	layer.set_meta("pct_label", pct_lbl)
	layer.set_meta("animator", anim)
	return {"layer": layer, "bar": bar, "animator": anim}


static func set_progress(tree: SceneTree, value: float, status_text: String = "") -> void:
	if tree == null or tree.root == null:
		return
	var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
	if overlay == null or not is_instance_valid(overlay):
		return
	var anim := overlay.get_meta("animator", null) as _LoadingAnimator
	var bar := overlay.get_meta("progress_bar", null) as ProgressBar
	var tip := overlay.get_meta("tip_label", null) as Label
	var pct := overlay.get_meta("pct_label", null) as Label
	var clamped := clampf(value, 0.0, 100.0)
	if anim != null and is_instance_valid(anim):
		anim.target_pct = maxf(anim.target_pct, clamped) if clamped > 0.0 else 0.0
		if clamped >= 99.5:
			anim.display_pct = 100.0
	if bar != null and is_instance_valid(bar):
		bar.value = maxf(bar.value, clamped) if clamped > 0.0 else 0.0
	if pct != null and is_instance_valid(pct):
		var display_v := bar.value if (bar != null and is_instance_valid(bar)) else clamped
		pct.text = "%d%%" % int(roundf(display_v))
	if not status_text.is_empty() and tip != null and is_instance_valid(tip):
		tip.text = status_text


static func fade_out_and_free(tree: SceneTree, duration: float = 0.20) -> void:
	if tree == null or tree.root == null:
		return
	var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay")
	if overlay == null or not is_instance_valid(overlay) or overlay.is_queued_for_deletion():
		return
	var lroot := overlay.get_meta("loading_root", null) as Control
	if lroot != null and is_instance_valid(lroot) and DisplayServer.get_name() != "headless" and duration > 0.01:
		var tw := lroot.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		overlay.set_meta("fade_tween", tw)
		tw.tween_property(lroot, "modulate:a", 0.0, duration)
		tw.tween_callback(func() -> void:
			if is_instance_valid(overlay):
				overlay.queue_free()
		)
	else:
		overlay.queue_free()


static func force_close(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	for ch in tree.root.get_children():
		if ch != null and is_instance_valid(ch) and (String(ch.name).begins_with("GlobalLoadingOverlay") or ch.has_meta("loading_root")):
			if ch.has_meta("fade_tween"):
				var tw = ch.get_meta("fade_tween", null)
				if tw is Tween and (tw as Tween).is_valid():
					(tw as Tween).kill()
			tree.root.remove_child(ch)
			ch.queue_free()


static func _title(mode: int) -> String:
	if MenuUI.is_english():
		match mode:
			Global.PlayMode.TUTORIAL:
				return "LOADING TUTORIAL"
			Global.PlayMode.TRAINING:
				return "LOADING TRAINING"
			_:
				return "LOADING COMBAT MISSION"
	match mode:
		Global.PlayMode.TUTORIAL:
			return "ЗАВАНТАЖЕННЯ ТУТОРІАЛУ"
		Global.PlayMode.TRAINING:
			return "ЗАВАНТАЖЕННЯ ТРЕНУВАННЯ"
		_:
			return "ЗАВАНТАЖЕННЯ БОЙОВОГО РЕЖИМУ"


static func _map_display_upper(map_name: String, is_en: bool) -> String:
	match map_name.strip_edges().to_lower():
		"promzona_plavni":
			return "PROMZONA + WETLANDS" if is_en else "ПРОМЗОНА + ПЛАВНІ"
		"lis_forest_freestyle":
			return "FOREST" if is_en else "ЛІС"
		"airport":
			return "AIRPORT" if is_en else "АЕРОПОРТ"
		"oilrig":
			return "OIL RIG" if is_en else "НАФТОВА ПЛАТФОРМА"
		"ruins":
			return "RUINS" if is_en else "РУЇНИ"
		_:
			return map_name.to_upper()


static func _get_global() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree and loop.root != null:
		return loop.root.get_node_or_null("Global")
	return null


static func _context_line(mode: int, mission_id: int, map_name: String,
		difficulty: String) -> String:
	var is_en := MenuUI.is_english()
	var map_upper := _map_display_upper(map_name, is_en)
	if mode == Global.PlayMode.COMBAT:
		var gl := _get_global()
		if gl != null and int(gl.special_mission) > 0:
			var op_prefix := "OP" if is_en else "СО"
			return "%s  ·  %s-%02d: %s  ·  %s" % [
				map_upper, op_prefix, int(gl.special_mission),
				str(gl.get_special_mission_name(int(gl.special_mission))), difficulty.to_upper()]
		return "%s  ·  TAC-%02d  ·  %s" % [map_upper, mission_id, difficulty.to_upper()]
	if mode == Global.PlayMode.TUTORIAL:
		return "%s  ·  %s" % [map_upper, "FLIGHT SCHOOL" if is_en else "ШКОЛА ПІЛОТА"]
	return "%s  ·  %s" % [map_upper, "TRAINING" if is_en else "ТРЕНУВАННЯ"]
