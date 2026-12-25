class_name WorkshopAudio
extends Node

## Contextual Audio Feedback & Bench Ambience for DRONE WORKSHOP (Section 25).
## Integrates cleanly with the project's `Audio` autoload and recorded SFX bank:
##   - Selection / 3D part click / swatch pick cues
##   - Tactile mechanical click on modular part installation & sticker placement
##   - Confirmation chime on Save / Apply / Build Save / Preset Apply
##   - Warning tone on protected zones (lens/copper) or incompatible parts
##   - Subtle camera focus cue
##   - Smooth RPM-linked brushless propeller spin-up & coast-down bench loop
##   - Restrained workshop studio room ambience on the `Ambience` bus
##
## Headless-safe, respects user SFX volume, zero dynamic bus mutations, full cleanup on exit.

const CombatSfxScript = preload("res://combat/sfx.gd")

const PATH_PART_INSTALL := "res://Assets/Audio/SFX/Drone/mode_switch.wav"
const PATH_CAMERA_SWOOSH := "res://Assets/Audio/SFX/Drone/camera_switch.wav"
const PATH_ESC_SPIN := "res://Assets/Audio/SFX/Drone/esc_arm.wav"
const PATH_PROP_LOOP := "res://Assets/Audio/SFX/Propellers/looped/motor1_loop.wav"
const PATH_PROP_FALLBACK := "res://Assets/Audio/SFX/Propellers/idle.wav"
const PATH_AMBIENCE := "res://Assets/Audio/SFX/Ambience/amb_promzona_industrial.wav"

static var _stream_cache: Dictionary = {} # key -> AudioStream

var _sfx_players: Array[AudioStreamPlayer] = []
var _prop_player: AudioStreamPlayer = null
var _amb_player: AudioStreamPlayer = null
var _amb_tween: Tween = null
var _last_cue: String = ""
var _cue_count: int = 0
var _last_camera_ms: int = -1000
var _last_select_ms: int = -1000
var _prop_active: bool = false
var _disposed: bool = false


func _ready() -> void:
	for i in range(3):
		var p := AudioStreamPlayer.new()
		p.name = "WorkshopSfx%d" % i
		p.bus = &"Master"
		add_child(p)
		_sfx_players.append(p)

	_prop_player = AudioStreamPlayer.new()
	_prop_player.name = "WorkshopPropLoop"
	_prop_player.bus = _safe_bus(&"Engine")
	add_child(_prop_player)

	_amb_player = AudioStreamPlayer.new()
	_amb_player.name = "WorkshopAmbience"
	_amb_player.bus = _safe_bus(&"Ambience")
	add_child(_amb_player)

	start_ambience()


func _exit_tree() -> void:
	release_resources()


func release_resources() -> void:
	_disposed = true
	if _amb_tween != null and _amb_tween.is_valid():
		_amb_tween.kill()
	_amb_tween = null
	for p in _sfx_players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	if _prop_player != null and is_instance_valid(_prop_player):
		_prop_player.stop()
		_prop_player.stream = null
	if _amb_player != null and is_instance_valid(_amb_player):
		_amb_player.stop()
		_amb_player.stream = null
	_prop_active = false


static func clear_cache() -> void:
	_stream_cache.clear()


func get_last_cue() -> String:
	return _last_cue


func get_cue_count() -> int:
	return _cue_count


func is_prop_loop_active() -> bool:
	return _prop_active


func _sfx_linear() -> float:
	var a := get_node_or_null("/root/Audio")
	if a != null:
		var settings: Variant = a.get("audio_settings")
		if settings is Dictionary:
			return clampf(float((settings as Dictionary).get("sfx_volume", 0.8)), 0.0, 1.5)
	return 0.8


func _safe_bus(preferred: StringName) -> StringName:
	if AudioServer.get_bus_index(String(preferred)) >= 0:
		return preferred
	return &"Master"


func _is_audible() -> bool:
	return (not _disposed) and DisplayServer.get_name() != "headless" and _sfx_linear() > 0.005


static func _get_cached_stream(key: String, path: String, loop: bool = false) -> AudioStream:
	if _stream_cache.has(key):
		return _stream_cache[key] as AudioStream
	var st: AudioStream = null
	if FileAccess.file_exists(path) or ResourceLoader.exists(path):
		st = CombatSfxScript._load_wav_asset(path, loop)
	if st != null:
		_stream_cache[key] = st
	return st


func _play_stream(stream: AudioStream, base_db: float, pitch: float = 1.0) -> void:
	if stream == null or not _is_audible():
		return
	var player: AudioStreamPlayer = null
	for cand in _sfx_players:
		if is_instance_valid(cand) and not cand.playing:
			player = cand
			break
	if player == null and not _sfx_players.is_empty():
		player = _sfx_players[0]
	if player == null:
		return
	var gain_db := linear_to_db(maxf(0.001, _sfx_linear() * 0.55))
	player.stream = stream
	player.pitch_scale = clampf(pitch, 0.55, 1.8)
	player.volume_db = clampf(base_db + gain_db, -80.0, 0.0)
	player.bus = &"Master"
	player.play()


func _record_cue(cue: String) -> void:
	_last_cue = cue
	_cue_count += 1


# ------------------------------------------------------------------ Public Cues
func play_select(pitch: float = 1.0) -> void:
	_record_cue("select")
	var now := Time.get_ticks_msec()
	if now - _last_select_ms < 45:
		return
	_last_select_ms = now
	if not _is_audible():
		return
	var st := CombatSfxScript.ui_stream("click")
	if st != null:
		_play_stream(st, -7.5, pitch)
	else:
		var a := get_node_or_null("/root/Audio")
		if a != null and a.has_method("play_click"):
			a.call("play_click")


func play_part_install() -> void:
	_record_cue("part_install")
	if not _is_audible():
		return
	var st := _get_cached_stream("part_install", PATH_PART_INSTALL, false)
	if st == null:
		st = CombatSfxScript.ui_stream("toggle_on")
	_play_stream(st, -6.5, 0.94)


func play_confirm() -> void:
	_record_cue("confirm")
	if not _is_audible():
		return
	var a := get_node_or_null("/root/Audio")
	if a != null and a.has_method("play_ui_confirm"):
		a.call("play_ui_confirm")
	else:
		_play_stream(CombatSfxScript.ui_stream("confirm"), -5.0, 1.0)


func play_warning() -> void:
	_record_cue("warning")
	if not _is_audible():
		return
	var a := get_node_or_null("/root/Audio")
	if a != null and a.has_method("play_ui_error"):
		a.call("play_ui_error")
	else:
		_play_stream(CombatSfxScript.ui_stream("error"), -5.5, 1.0)


func play_undo_redo(is_redo: bool) -> void:
	_record_cue("redo" if is_redo else "undo")
	if not _is_audible():
		return
	var st := CombatSfxScript.ui_stream("click" if is_redo else "back")
	_play_stream(st, -7.0, 1.16 if is_redo else 1.06)


func play_camera_focus() -> void:
	_record_cue("camera_focus")
	var now := Time.get_ticks_msec()
	if now - _last_camera_ms < 120:
		return
	_last_camera_ms = now
	if not _is_audible():
		return
	var st := _get_cached_stream("camera_swoosh", PATH_CAMERA_SWOOSH, false)
	if st == null:
		st = CombatSfxScript.ui_stream("hover")
	_play_stream(st, -14.0, 1.05)


func play_prop_spin_engage() -> void:
	_record_cue("prop_engage")
	if not _is_audible():
		return
	var st := _get_cached_stream("esc_spin", PATH_ESC_SPIN, false)
	if st != null:
		_play_stream(st, -13.5, 1.08)


func play_photo_shutter() -> void:
	_record_cue("photo_shutter")
	if not _is_audible():
		return
	var st := _get_cached_stream("camera_swoosh", PATH_CAMERA_SWOOSH, false)
	if st == null:
		st = CombatSfxScript.ui_stream("confirm")
	_play_stream(st, -5.0, 1.42)


func play_exploded_toggle(exploded: bool) -> void:
	_record_cue("exploded_open" if exploded else "exploded_close")
	if not _is_audible():
		return
	var st := _get_cached_stream("part_install", PATH_PART_INSTALL, false)
	if st == null:
		st = CombatSfxScript.ui_stream("toggle_on")
	_play_stream(st, -7.5, 1.14 if exploded else 0.86)


func play_clean_drone() -> void:
	_record_cue("clean_drone")
	if not _is_audible():
		return
	var st := CombatSfxScript.ui_stream("confirm")
	if st != null:
		_play_stream(st, -6.5, 1.24)


# ------------------------------------------------------- Continuous Bench Audio
func start_ambience() -> void:
	if _amb_player == null or not is_instance_valid(_amb_player) or not _is_audible():
		return
	var st := _get_cached_stream("workshop_amb", PATH_AMBIENCE, true)
	if st == null:
		return
	if _amb_player.playing:
		return
	_amb_player.bus = _safe_bus(&"Ambience")
	_amb_player.stream = st
	_amb_player.pitch_scale = 0.88
	_amb_player.volume_db = -54.0
	_amb_player.play()
	var target_db := clampf(-30.0 + linear_to_db(maxf(0.001, _sfx_linear())), -60.0, -24.0)
	if _amb_tween != null and _amb_tween.is_valid():
		_amb_tween.kill()
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb_player, "volume_db", target_db, 0.55)


func update_propeller_spin(rpm_norm: float, delta: float) -> void:
	if _prop_player == null or not is_instance_valid(_prop_player):
		return
	var clamped := clampf(rpm_norm, 0.0, 1.0)
	if clamped < 0.025 or not _is_audible():
		_prop_active = false
		if _prop_player.playing:
			_prop_player.volume_db = lerpf(_prop_player.volume_db, -58.0, minf(delta * 10.0, 1.0))
			if _prop_player.volume_db <= -52.0 or not _is_audible():
				_prop_player.stop()
		return

	if _prop_player.stream == null:
		var st := _get_cached_stream("prop_loop", PATH_PROP_LOOP, true)
		if st == null:
			st = _get_cached_stream("prop_fallback", PATH_PROP_FALLBACK, true)
		if st == null:
			return
		_prop_player.stream = st
		_prop_player.bus = _safe_bus(&"Engine")

	_prop_active = true
	var gain_db := linear_to_db(maxf(0.001, _sfx_linear() * 0.55))
	var target_db := clampf(lerpf(-35.0, -16.0, pow(clamped, 0.72)) + gain_db, -60.0, -12.0)
	var target_pitch := lerpf(0.62, 1.50, clamped)
	if not _prop_player.playing:
		_prop_player.volume_db = -48.0
		_prop_player.pitch_scale = target_pitch
		_prop_player.play()
	else:
		var k := 1.0 - exp(-minf(delta, 0.05) * 9.0)
		_prop_player.volume_db = lerpf(_prop_player.volume_db, target_db, k)
		_prop_player.pitch_scale = lerpf(_prop_player.pitch_scale, target_pitch, k)
