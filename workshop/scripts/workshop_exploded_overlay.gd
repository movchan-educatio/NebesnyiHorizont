class_name WorkshopExplodedOverlay
extends Control

## Interactive 3D-to-2D Component Callout Overlay for Exploded View (`ASSEMBLY`, Stage 8-B).
## Draws clean leader lines from each separated 3D component to clickable pill buttons.
## Passes all background mouse/touch input straight through to WorkshopPreview for orbiting.

signal callout_clicked(category_id: String, zone_id: String)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")

var _preview: PreviewScript = null
var _suppressed: bool = false
var _anchors: Array[Dictionary] = []
var _buttons: Dictionary = {} # group_id -> Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func bind_preview(preview: PreviewScript) -> void:
	_preview = preview


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	if suppressed:
		_hide_all_buttons()
		visible = false


func get_visible_callout_count() -> int:
	if not visible:
		return 0
	return _anchors.size()


func _process(_delta: float) -> void:
	if _suppressed or _preview == null or not is_instance_valid(_preview):
		if visible:
			_hide_all_buttons()
			visible = false
		return
	var fac := _preview.get_exploded_factor()
	if fac < 0.22:
		if visible:
			_hide_all_buttons()
			visible = false
		return

	visible = true
	var alpha := clampf((fac - 0.22) / 0.55, 0.0, 1.0)
	modulate.a = alpha
	_anchors = _preview.get_exploded_callouts(ThemeTokens.is_en())
	_sync_callout_buttons()
	queue_redraw()


func _hide_all_buttons() -> void:
	_anchors.clear()
	for raw_b in _buttons.values():
		var b := raw_b as Button
		if b != null and is_instance_valid(b):
			b.visible = false


func _sync_callout_buttons() -> void:
	var seen: Dictionary = {}
	for item in _anchors:
		var gid: String = str(item["id"])
		seen[gid] = true
		var b := _buttons.get(gid, null) as Button
		if b == null or not is_instance_valid(b):
			b = Button.new()
			b.name = "ExplodedCallout_" + gid
			b.custom_minimum_size = Vector2(88, 26)
			b.add_theme_font_size_override("font_size", 10)
			ThemeTokens.apply_button(b, "selected", 999, 10, 3)
			b.pressed.connect(_on_pill_pressed.bind(gid))
			add_child(b)
			_buttons[gid] = b

		b.text = "● " + str(item["label"])
		b.set_meta("cat_id", str(item["category"]))
		b.set_meta("zone_id", str(item["zone"]))
		b.visible = true
		var bsz := b.get_combined_minimum_size()
		var ppos: Vector2 = item["pill_pos"]
		b.position = Vector2(ppos.x - bsz.x * 0.5, ppos.y - bsz.y * 0.5)
		b.size = bsz

	for gid in _buttons.keys():
		if not seen.has(gid):
			var ob := _buttons[gid] as Button
			if ob != null and is_instance_valid(ob):
				ob.visible = false


func _on_pill_pressed(gid: String) -> void:
	var b := _buttons.get(gid, null) as Button
	if b == null:
		return
	callout_clicked.emit(str(b.get_meta("cat_id", "frame")), str(b.get_meta("zone_id", "frame")))


func _draw() -> void:
	if _anchors.is_empty():
		return
	var line_col := ThemeTokens.accent()
	line_col.a = 0.72
	var dot_bg := ThemeTokens.panel_dark()
	for item in _anchors:
		var a: Vector2 = item["anchor_2d"]
		var p: Vector2 = item["pill_pos"]
		draw_line(a, p, line_col, 1.5, true)
		draw_circle(a, 4.5, dot_bg)
		draw_circle(a, 3.0, line_col)
