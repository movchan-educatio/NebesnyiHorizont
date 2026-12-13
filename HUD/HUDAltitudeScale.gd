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


func update_altitude(a : float, dt : float) -> void:
	altitude_prev = altitude
	altitude = a
	var alt_sign := " "
	if altitude < 0:
		alt_sign = "-"
	var next_alt := "%s%04d.%d" % [alt_sign, abs(a), (abs(a) - floor(abs(a))) * 10]
	if next_alt != _last_alt_text:
		_last_alt_text = next_alt
		altitude_label.text = next_alt
	
	var vertical_speed := 0.0
	if dt != 0:
		vertical_speed = (altitude - altitude_prev) / dt
	altitude_gauge.update_gauge(vertical_speed)
	var vs_sign := " "
	if vertical_speed < 0:
		vs_sign = "-"
	var next_vs := "%s%02d.%d VS" % [vs_sign, abs(vertical_speed),
			(abs(vertical_speed) - floor(abs(vertical_speed))) * 10]
	if next_vs != _last_vs_text:
		_last_vs_text = next_vs
		vertical_speed_label.text = next_vs


func update_radio_altitude(a: float) -> void:
	var next_rad := "R---" if (a > 10 or a < 0) else ("R%02d.%d" % [a, (a - floor(a)) * 10])
	if next_rad != _last_rad_text:
		_last_rad_text = next_rad
		radioaltitude_label.text = next_rad
