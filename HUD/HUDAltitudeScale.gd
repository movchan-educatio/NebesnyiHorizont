extends Control


@onready var altitude_label := $HBoxContainer/VBoxContainer/LabelAltitude
@onready var radioaltitude_label := $HBoxContainer/VBoxContainer/LabelRadioAltitude
@onready var vertical_speed_label := $HBoxContainer/VBoxContainer/LabelVerticalSpeed
@onready var altitude_gauge := $HBoxContainer/AltitudeGauge

var altitude := 0.0
var altitude_prev := 0.0
var _last_alt_text := ""
var _last_vs_text := ""
var _last_rad_text := ""
var _has_prev := false


func _ready() -> void:
	custom_minimum_size = Vector2(184.0, 0.0)
	var vbox := get_node_or_null("HBoxContainer/VBoxContainer") as VBoxContainer
	if vbox != null:
		vbox.custom_minimum_size = Vector2(166.0, 0.0)
		vbox.add_theme_constant_override("separation", 2)
	var f_small := load("res://HUD/HUD_dynamic_font_20.tres") as Font
	var f_main := load("res://HUD/HUD_dynamic_font_26.tres") as Font
	for lbl in [radioaltitude_label, altitude_label, vertical_speed_label]:
		if lbl is Label:
			var l := lbl as Label
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.clip_text = false
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if radioaltitude_label is Label and f_small != null:
		(radioaltitude_label as Label).add_theme_font_override("font", f_small)
	if altitude_label is Label and f_main != null:
		(altitude_label as Label).add_theme_font_override("font", f_main)
	if vertical_speed_label is Label and f_small != null:
		(vertical_speed_label as Label).add_theme_font_override("font", f_small)


func update_altitude(a : float, dt : float) -> void:
	if not _has_prev:
		altitude_prev = a
		altitude = a
		_has_prev = true
	else:
		altitude_prev = altitude
		altitude = a
	var next_alt := "%5.1f m" % clampf(altitude, -999.9, 9999.9)
	if next_alt != _last_alt_text:
		_last_alt_text = next_alt
		altitude_label.text = next_alt
	var vertical_speed := 0.0
	if dt > 0.0001:
		vertical_speed = clampf((altitude - altitude_prev) / dt, -99.9, 99.9)
	altitude_gauge.update_gauge(vertical_speed)
	var next_vs := "%+5.1f VS" % vertical_speed
	if next_vs != _last_vs_text:
		_last_vs_text = next_vs
		vertical_speed_label.text = next_vs


func update_radio_altitude(a: float) -> void:
	var next_rad := "R ---" if (a > 10.0 or a < 0.0) else ("R %4.1f" % a)
	if next_rad != _last_rad_text:
		_last_rad_text = next_rad
		radioaltitude_label.text = next_rad
