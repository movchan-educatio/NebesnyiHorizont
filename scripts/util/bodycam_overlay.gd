## Body-camera finishing for the on-foot (infantry) mode.
##
## Two layers, both below the touch HUD so the controls stay razor sharp:
##   * a full-screen wide-angle lens shader (barrel distortion, chromatic
##     fringing, sensor grain, scan lines, rounded vignette, washed grade);
##   * a camera OSD: blinking REC dot + running timecode, device id, wall clock,
##     battery / storage and viewfinder corner brackets.
## The lens relaxes while aiming down a sight and glitches when the soldier is
## hit, like a real recorder being jarred.
class_name BodycamOverlay
extends CanvasLayer

const SHADER := preload("res://shaders/bodycam.gdshader")
const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")

const DEVICE_ID := "X81A04CD2"
const REC_RED := Color(1.0, 0.16, 0.12, 0.96)
const OSD_TEXT := Color(0.94, 0.97, 0.94, 0.92)
const OSD_DIM := Color(0.80, 0.86, 0.80, 0.68)

var player: Node = null

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _osd: Control = null
var _rec_dot: Label = null
var _rec_time: Label = null
var _id_label: Label = null
var _clock_label: Label = null
var _batt_label: Label = null
var _brackets: Control = null
var _elapsed := 0.0
var _glitch := 0.0
var _kick := 0.0
var _text_tick := 0.0
var _last_hp := -1.0
var _enabled := true


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = bool(Global.menu_settings.get("fps_bodycam_fx", true))
	_build_lens()
	_build_osd()
	get_viewport().size_changed.connect(_layout_osd)
	_layout_osd()
	_apply_enabled()


func setup(p_player: Node) -> void:
	player = p_player
	if player != null and player.has_signal("health_changed") \
			and not player.is_connected("health_changed", _on_health_changed):
		player.connect("health_changed", _on_health_changed)


func set_enabled(on: bool) -> void:
	_enabled = on
	Global.menu_settings["fps_bodycam_fx"] = on
	Global.save_menu_settings()
	_apply_enabled()


func is_enabled() -> bool:
	return _enabled


func pulse_glitch(amount: float = 1.0) -> void:
	_glitch = maxf(_glitch, clampf(amount, 0.0, 1.0))


func _apply_enabled() -> void:
	if _rect != null:
		_rect.visible = _enabled
	if _osd != null:
		_osd.visible = _enabled


func _build_lens() -> void:
	# CanvasItem screen-reading shaders need an explicit back-buffer copy; without
	# it the lens samples an empty buffer and renders black.
	var copy := BackBufferCopy.new()
	copy.name = "BodycamBackBuffer"
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	_rect = ColorRect.new()
	_rect.name = "BodycamLens"
	_rect.color = Color.WHITE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	var low := QualityManager.get_active_level() == QualityManager.Level.LOW
	if low:
		# One screen tap instead of three and no moving bar on the weakest tier.
		_mat.set_shader_parameter("chroma", 0.0)
		_mat.set_shader_parameter("scan_strength", 0.04)
	_rect.material = _mat
	add_child(_rect)


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", VoltThemeScript.font_mono())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(2, size / 5))
	return l


func _build_osd() -> void:
	_osd = Control.new()
	_osd.name = "BodycamOsd"
	_osd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_osd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_osd)

	_brackets = Control.new()
	_brackets.name = "ViewfinderBrackets"
	_brackets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brackets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_brackets.draw.connect(_draw_brackets)
	_osd.add_child(_brackets)

	var box := VBoxContainer.new()
	box.name = "OsdColumn"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_osd.add_child(box)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7)
	box.add_child(row)
	_rec_dot = _label("●", 17, REC_RED)
	row.add_child(_rec_dot)
	row.add_child(_label("REC", 15, OSD_TEXT))
	_rec_time = _label("00:00:00", 15, OSD_TEXT)
	row.add_child(_rec_time)
	_batt_label = _label("▮▮▮▮ 100%", 11, OSD_DIM)
	row.add_child(_batt_label)

	_id_label = _label("AXON BODY 4  %s" % DEVICE_ID, 11, OSD_DIM)
	_id_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_id_label)
	_clock_label = _label("", 11, OSD_DIM)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_clock_label)
	_update_text()


func _layout_osd() -> void:
	if _osd == null or not is_inside_tree():
		return
	var vp := get_viewport().get_visible_rect().size
	var safe: Vector4 = MenuUI.mobile_notch_insets(vp)
	var box := _osd.get_node_or_null("OsdColumn") as Control
	if box != null:
		box.size = Vector2(300.0, 60.0)
		box.position = Vector2(vp.x * 0.5 - 150.0, safe.y + 6.0)
	if _brackets != null:
		_brackets.queue_redraw()


func _draw_brackets() -> void:
	if _brackets == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var safe: Vector4 = MenuUI.mobile_notch_insets(vp)
	var m := 14.0
	var arm := 26.0
	var col := Color(0.92, 0.96, 0.92, 0.38)
	var l := safe.x + m
	var t := safe.y + m
	var r := vp.x - safe.z - m
	var b := vp.y - safe.w - m
	for corner in [[Vector2(l, t), 1.0, 1.0], [Vector2(r, t), -1.0, 1.0],
			[Vector2(l, b), 1.0, -1.0], [Vector2(r, b), -1.0, -1.0]]:
		var p: Vector2 = corner[0]
		var sx: float = corner[1]
		var sy: float = corner[2]
		_brackets.draw_line(p, p + Vector2(arm * sx, 0.0), col, 2.0)
		_brackets.draw_line(p, p + Vector2(0.0, arm * sy), col, 2.0)


func _on_health_changed(hp: float, _max_hp: float) -> void:
	if _last_hp >= 0.0 and hp < _last_hp - 0.5:
		_glitch = 1.0
		_kick = 1.0
	_last_hp = hp


func _update_text() -> void:
	if _rec_time == null:
		return
	var t := int(_elapsed)
	_rec_time.text = "%02d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]
	var d := Time.get_datetime_dict_from_system()
	_clock_label.text = "%04d-%02d-%02d  %02d:%02d:%02d" % [
		int(d["year"]), int(d["month"]), int(d["day"]),
		int(d["hour"]), int(d["minute"]), int(d["second"])]
	var pct := clampi(100 - int(_elapsed / 60.0), 12, 100)
	var bars := clampi(int(ceil(float(pct) / 25.0)), 1, 4)
	_batt_label.text = "%s%s %d%%" % ["▮".repeat(bars), "▯".repeat(4 - bars), pct]


func _process(delta: float) -> void:
	if not _enabled:
		return
	_elapsed += delta
	_glitch = maxf(_glitch - delta * 2.6, 0.0)
	_kick = maxf(_kick - delta * 4.0, 0.0)
	_text_tick -= delta
	if _text_tick <= 0.0:
		_text_tick = 0.25
		_update_text()
	if _rec_dot != null:
		var blink := fmod(_elapsed, 1.2) < 0.7
		_rec_dot.modulate.a = 1.0 if blink else 0.18
	if _mat == null:
		return
	var ads := 0.0
	var speed := 0.0
	if player != null and is_instance_valid(player):
		ads = float(player.get("ads_blend")) if "ads_blend" in player else 0.0
		var vel: Variant = player.get("velocity")
		if vel is Vector3:
			speed = Vector2((vel as Vector3).x, (vel as Vector3).z).length()
	var shake := clampf(speed / 9.0, 0.0, 1.0) * 0.0007 + _kick * 0.0045
	_mat.set_shader_parameter("shake", shake)
	_mat.set_shader_parameter("glitch", _glitch)
	_mat.set_shader_parameter("ads_relax", clampf(ads, 0.0, 1.0))
