extends Control


@onready var speed_label := $HBoxContainer/Label
@onready var speed_gauge := $HBoxContainer/SpeedGauge

var speed := 0.0
var speed_prev := 0.0
var _last_speed_text := ""


func update_speed(s: float, dt: float) -> void:
	speed_prev = speed
	speed = s
	var next_spd := "%03d" % [s * 3.6]
	if next_spd != _last_speed_text:
		_last_speed_text = next_spd
		speed_label.text = next_spd
	
	var speed_delta := 0.0
	if dt != 0:
		speed_delta = (speed - speed_prev) / dt
	speed_gauge.update_gauge(speed_delta)
