class_name WorkshopExplodedOverlay
extends Control

## Interactive 3D-to-2D Component Callout Overlay for Exploded View (`ASSEMBLY`, Stage 8-B).
## Draws clean leader lines from each separated 3D component to clickable pill buttons.
## Passes all background mouse/touch input straight through to WorkshopPreview for orbiting.

signal callout_clicked(category_id: String, zone_id: String)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")

var stage: Control
var safe_content: Control
var _preview: PreviewScript = null
var _suppressed: bool = false
var _drawers_visible := false
var _showing := false
var _fade: Tween
var _anchors: Array[Dictionary] = []
var _buttons: Dictionary = {} # group_id -> Button
var _styled_scale: float = -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hide_immediately()


func bind_preview(preview: PreviewScript) -> void:
	_preview = preview


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	if suppressed:
		_hide_immediately()


func set_drawers_visible(blocked: bool) -> void:
	_drawers_visible = blocked
	if blocked and _showing:
		_fade_to(false)


func _stop_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null


func _fade_to(show_labels: bool) -> void:
	_stop_fade()
	_showing = show_labels
	mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if show_labels else MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED if show_labels else FOCUS_BEHAVIOR_DISABLED
	visible = true
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0 if show_labels else 0.0, 0.15 if show_labels else 0.12)
	if not show_labels:
		_fade.tween_callback(_hide_all_buttons)


func _hide_immediately() -> void:
	_stop_fade()
	_showing = false
	modulate.a = 0.0
	_hide_all_buttons()


func get_visible_callout_count() -> int:
	if not _showing:
		return 0
	var count := 0
	for button: Button in _buttons.values():
		if button.visible:
			count += 1
	return count


func _process(_delta: float) -> void:
	if _suppressed or not is_instance_valid(_preview) or _preview.get_exploded_factor() < 0.22:
		if visible:
			_hide_immediately()
		return
	# Freeze both pills and leaders during fade-out. Never sample a shrinking stage.
	if _drawers_visible:
		return
	if not _preview.is_exploded_view():
		if _showing:
			_fade_to(false)
		return

	_anchors = _preview.get_exploded_callouts(ThemeTokens.is_en())
	_sync_callout_buttons()
	queue_redraw()
	if not _showing:
		_fade_to(true)


func _hide_all_buttons() -> void:
	visible = false
	_anchors.clear()
	for raw_b in _buttons.values():
		var b := raw_b as Button
		if b != null and is_instance_valid(b):
			b.visible = false


func _style_callout_pill(b: Button) -> void:
	var pad_x := ThemeTokens.gap(13)
	var pad_y := ThemeTokens.gap(5)
	var pill_h := ThemeTokens.btn_h(36)
	var fs := ThemeTokens.fs(14)
	var accent := ThemeTokens.accent()
	b.custom_minimum_size = Vector2(ThemeTokens.sz(106, 92), pill_h)
	b.add_theme_font_size_override("font_size", fs)
	var f_bold: Font = ThemeTokens.font_ui_bold()
	if f_bold != null:
		b.add_theme_font_override("font", f_bold)

	var sb_n := ThemeTokens.style_panel(Color(0.035, 0.042, 0.052, 0.94), accent, 999, pad_x, pad_y, 2)
	var sb_h := ThemeTokens.style_panel(Color(0.09, 0.105, 0.13, 0.98), Color(1.0, 0.96, 0.72, 1.0), 999, pad_x, pad_y, 2)
	var sb_p := ThemeTokens.style_panel(accent, accent, 999, pad_x, pad_y, 2)
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_p)
	b.add_theme_stylebox_override("focus", sb_h)
	b.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0, 1.0))
	b.add_theme_color_override("font_hover_color", accent)
	b.add_theme_color_override("font_pressed_color", Color(0.04, 0.05, 0.06, 1.0))


func _sync_callout_buttons() -> void:
	var area := Rect2()
	var inset := 0.0
	if is_instance_valid(stage):
		area = stage.get_global_rect()
		# HBox sorting can lag behind the last drawer's hide by one frame.
		# The HUD already spans the full Safe Area throughout the transition.
		if is_instance_valid(safe_content):
			area.position.x = safe_content.global_position.x
			area.size.x = safe_content.size.x
		area.position -= global_position
		area = area.grow(-6.0)
		if is_instance_valid(safe_content):
			inset = area.size.x * 0.22
		else:
			inset = minf(area.size.x * 0.32, area.size.x * 0.5 - area.size.y * 0.70)
	var cur_scale := ThemeTokens.ui_scale()
	var need_restyle := absf(cur_scale - _styled_scale) > 0.02
	if need_restyle:
		_styled_scale = cur_scale

	var seen: Dictionary = {}
	for item in _anchors:
		var gid: String = str(item["id"])
		seen[gid] = true
		var b := _buttons.get(gid, null) as Button
		if b == null or not is_instance_valid(b):
			b = Button.new()
			b.name = "ExplodedCallout_" + gid
			_style_callout_pill(b)
			b.pressed.connect(_on_pill_pressed.bind(gid))
			add_child(b)
			_buttons[gid] = b
		elif need_restyle:
			_style_callout_pill(b)

		b.text = str(item["label"])
		b.set_meta("cat_id", str(item["category"]))
		b.set_meta("zone_id", str(item["zone"]))
		b.visible = true
		var bsz := b.get_combined_minimum_size()
		var ppos: Vector2 = item["pill_pos"]
		if is_instance_valid(stage):
			var left := ["battery", "propellers", "frame", "camera"]
			var right := ["antenna", "accessories", "lighting", "motors"]
			var lane := left if gid in left else right
			var row := lane.find(gid)
			var dx := maxf(bsz.x * 0.5, inset)
			ppos.x = area.position.x + dx if lane == left else area.end.x - dx
			ppos.y = area.position.y + area.size.y * (row + 0.5) / 4.0
			item["pill_pos"] = ppos
			b.visible = area.size.x >= bsz.x * 2.0 and area.size.y >= bsz.y * 4.0
		b.position = Vector2(ppos.x - bsz.x * 0.5, ppos.y - bsz.y * 0.5)
		b.size = bsz

	for gid in _buttons.keys():
		if not seen.has(gid):
			var ob := _buttons[gid] as Button
			if ob != null and is_instance_valid(ob):
				ob.visible = false


func _on_pill_pressed(gid: String) -> void:
	if not _showing:
		return
	var b := _buttons.get(gid, null) as Button
	if b == null:
		return
	callout_clicked.emit(str(b.get_meta("cat_id", "frame")), str(b.get_meta("zone_id", "frame")))


func _draw() -> void:
	if _anchors.is_empty():
		return
	var s := ThemeTokens.ui_scale()
	var line_col := ThemeTokens.accent()
	line_col.a = 0.88
	var shadow_col := Color(0.02, 0.025, 0.035, 0.72)
	var dot_bg := Color(0.035, 0.042, 0.052, 0.96)
	var line_w := maxf(2.0, 2.0 * s)
	var outer_r := maxf(5.5, 5.2 * s)
	var inner_r := maxf(3.4, 3.2 * s)
	for item in _anchors:
		if not _buttons[item.id].visible:
			continue
		var a: Vector2 = item["anchor_2d"]
		var p: Vector2 = item["pill_pos"]
		draw_line(a, p, shadow_col, line_w + 2.0, true)
		draw_line(a, p, line_col, line_w, true)
		draw_circle(a, outer_r, dot_bg)
		draw_circle(a, inner_r, line_col)
