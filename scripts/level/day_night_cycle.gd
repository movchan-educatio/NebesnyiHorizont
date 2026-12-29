## Dynamic 24-Hour Day-Night Cycle Controller (v2.1).
##
## Drives sun/moon azimuth & elevation, color temperature, ambient sky energy,
## canyon/horizon fog tint, and optical night_gain smoothly across Dawn, Day,
## Golden Dusk, and Moonlit Night — both in discrete preset mode and live
## accelerated progression.
class_name DayNightCycle
extends Node

signal time_changed(hours: float, preset: int)

enum Preset {
	DAY = 0,
	DUSK = 1,
	NIGHT = 2,
	DAWN = 3,
}

const PRESET_HOURS := {
	Preset.DAY: 13.0,
	Preset.DUSK: 17.65,
	Preset.NIGHT: 23.25,
	Preset.DAWN: 6.25,
}

const PRESET_NAMES_UA := {
	Preset.DAY: "ДЕНЬ (13:00)",
	Preset.DUSK: "СУТІНКИ (17:40)",
	Preset.NIGHT: "НІЧ (23:15)",
	Preset.DAWN: "СВІТАНОК (06:15)",
}

const PRESET_NAMES_EN := {
	Preset.DAY: "DAY (13:00)",
	Preset.DUSK: "DUSK (17:40)",
	Preset.NIGHT: "NIGHT (23:15)",
	Preset.DAWN: "DAWN (06:15)",
}

@export var time_of_day_hours: float = 13.0
## 0.0 = static time preset; > 0.0 advances clock smoothly (in-game hours per real minute).
@export var cycle_speed_hours_per_min: float = 0.0

var current_preset: int = Preset.DAY
var sun_elevation_deg: float = 54.0
var computed_night_gain: float = 1.0
var is_night_phase: bool = false

var _sun: DirectionalLight3D = null
var _fill: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _apply_accum: float = 0.0


func bind_scene(level: Node) -> void:
	if level == null or not is_instance_valid(level):
		return
	_sun = level.get_node_or_null("Sun") as DirectionalLight3D
	if _sun == null:
		for c in level.get_children():
			if c is DirectionalLight3D:
				_sun = c as DirectionalLight3D
				break
	_fill = level.get_node_or_null("FillLight") as DirectionalLight3D
	_world_env = level.get_node_or_null("WorldEnvironment") as WorldEnvironment
	apply_lighting()


func set_preset(preset: int) -> void:
	current_preset = clampi(preset, 0, 3)
	time_of_day_hours = float(PRESET_HOURS.get(current_preset, 13.0))
	apply_lighting()
	time_changed.emit(time_of_day_hours, current_preset)


func cycle_preset() -> int:
	set_preset((current_preset + 1) % 4)
	return current_preset


func set_time_hours(hours: float) -> void:
	time_of_day_hours = fposmod(hours, 24.0)
	current_preset = _classify_preset(time_of_day_hours)
	apply_lighting()
	time_changed.emit(time_of_day_hours, current_preset)


func get_preset_label(is_en: bool) -> String:
	return str((PRESET_NAMES_EN if is_en else PRESET_NAMES_UA).get(current_preset, "DAY"))


func get_clock_text() -> String:
	var h := int(floor(time_of_day_hours)) % 24
	var m := int(floor((time_of_day_hours - floor(time_of_day_hours)) * 60.0)) % 60
	return "%02d:%02d" % [h, m]


func _classify_preset(h: float) -> int:
	if h >= 5.0 and h < 8.0:
		return Preset.DAWN
	if h >= 8.0 and h < 17.5:
		return Preset.DAY
	if h >= 17.5 and h < 20.5:
		return Preset.DUSK
	return Preset.NIGHT


func _process(delta: float) -> void:
	if cycle_speed_hours_per_min <= 0.0001:
		return
	time_of_day_hours = fposmod(time_of_day_hours + (cycle_speed_hours_per_min / 60.0) * delta, 24.0)
	current_preset = _classify_preset(time_of_day_hours)
	_apply_accum += delta
	if _apply_accum >= 0.12:
		_apply_accum = 0.0
		apply_lighting()


func compute_atmosphere_state(hours: float) -> Dictionary:
	# Solar angle: 06:00 sunrise (0 deg), 12:00 zenith (~62 deg), 18:00 sunset (0 deg), 00:00 nadir (-62 deg)
	var solar_rad := ((hours - 6.0) / 24.0) * TAU
	var sin_el := sin(solar_rad)
	var elev_deg := sin_el * 62.0
	var day_factor := clampf((sin_el + 0.12) / 0.85, 0.0, 1.0)
	var twilight := clampf(1.0 - absf(sin_el) / 0.28, 0.0, 1.0)
	var night_factor := clampf((-sin_el + 0.06) / 0.45, 0.0, 1.0)

	var sun_col := Color(0.98, 0.96, 0.91)
	if twilight > 0.15:
		sun_col = sun_col.lerp(Color(1.0, 0.56, 0.28), twilight * 0.82)
	if night_factor > 0.4:
		sun_col = sun_col.lerp(Color(0.56, 0.74, 1.0), night_factor)

	var sun_energy := lerpf(0.24, 1.35, day_factor)
	if night_factor > 0.65:
		sun_energy = 0.26

	var amb_col := Color(0.58, 0.66, 0.76).lerp(Color(0.76, 0.50, 0.36), twilight * 0.65)
	amb_col = amb_col.lerp(Color(0.20, 0.32, 0.54), night_factor)
	var amb_energy := lerpf(0.52, 0.78, day_factor)

	var fog_col := Color(0.64, 0.72, 0.80).lerp(Color(0.76, 0.52, 0.38), twilight * 0.70)
	fog_col = fog_col.lerp(Color(0.08, 0.14, 0.24), night_factor)

	var bg_energy := lerpf(0.26, 1.0, day_factor)
	var night_gain := lerpf(1.0, 4.8, night_factor)
	if twilight > 0.4 and night_factor < 0.5:
		night_gain = maxf(night_gain, 1.45)

	var light_pitch_deg := -clampf(absf(elev_deg), 11.0, 66.0)
	var light_yaw_deg := fposmod((hours - 6.0) * 15.0 + 35.0, 360.0)

	return {
		"elevation_deg": elev_deg,
		"light_pitch_deg": light_pitch_deg,
		"light_yaw_deg": light_yaw_deg,
		"sun_color": sun_col,
		"sun_energy": sun_energy,
		"ambient_color": amb_col,
		"ambient_energy": amb_energy,
		"fog_color": fog_col,
		"bg_energy": bg_energy,
		"night_gain": night_gain,
		"is_night": night_factor > 0.55,
	}


func apply_lighting() -> Dictionary:
	var st := compute_atmosphere_state(time_of_day_hours)
	sun_elevation_deg = float(st["elevation_deg"])
	computed_night_gain = float(st["night_gain"])
	is_night_phase = bool(st["is_night"])

	if _sun != null and is_instance_valid(_sun):
		_sun.light_color = st["sun_color"] as Color
		_sun.light_energy = float(st["sun_energy"])
		_sun.rotation_degrees = Vector3(float(st["light_pitch_deg"]), float(st["light_yaw_deg"]), 0.0)
	if _fill != null and is_instance_valid(_fill):
		_fill.light_energy = 0.28 if is_night_phase else 0.42
	if _world_env != null and is_instance_valid(_world_env) and _world_env.environment != null:
		var env := _world_env.environment
		env.ambient_light_color = st["ambient_color"] as Color
		env.ambient_light_energy = float(st["ambient_energy"])
		env.fog_light_color = st["fog_color"] as Color
		env.background_energy_multiplier = float(st["bg_energy"])
		env.tonemap_exposure = 1.20 if is_night_phase else 1.04
	return st
