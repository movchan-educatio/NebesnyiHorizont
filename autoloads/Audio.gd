extends Node

## Global UI audio: a looping menu theme and contextual button feedback.
## The mission levels keep their own engine/wind/combat audio; this player only
## runs in the menus and fades out when a mission starts.

signal propwash_audio_changed(enabled: bool)

var audio_settings_path := "%s/Audio.cfg" % Global.config_dir

var audio_settings := {
	"master_volume": 1.0,
	"music_volume": 0.65,
	"sfx_volume": 0.8,
	"propwash_audio_enabled": true,
}

const GAME_SOUNDTRACK := "res://Assets/Audio/midnight_altitude.mp3"
const MENU_THEME := "res://Assets/Audio/menu_theme_loop.wav"
const MENU_MUSIC_ATTENUATION_DB := -10.0
const MENU_CLICK := "res://Assets/Audio/menu_click.wav"
const UI_CLICK := "res://Assets/Audio/SFX/UI/ui_click.wav"
const CombatSfxScript = preload("res://combat/sfx.gd")

const RADIO_DIR := "res://Assets/Audio/radio/"
const RADIO_LINE_FILES := {
	"01": "radio_01_bort_target_spotted.wav",
	"1": "radio_01_bort_target_spotted.wav",
	"target_spotted": "radio_01_bort_target_spotted.wav",
	"bort_target_spotted": "radio_01_bort_target_spotted.wav",
	"radio_01_bort_target_spotted": "radio_01_bort_target_spotted.wav",
	"02": "radio_02_hq_cleared_hot.wav",
	"2": "radio_02_hq_cleared_hot.wav",
	"cleared_hot": "radio_02_hq_cleared_hot.wav",
	"hq_cleared_hot": "radio_02_hq_cleared_hot.wav",
	"radio_02_hq_cleared_hot": "radio_02_hq_cleared_hot.wav",
	"03": "radio_03_bort_direct_hit.wav",
	"3": "radio_03_bort_direct_hit.wav",
	"direct_hit": "radio_03_bort_direct_hit.wav",
	"bort_direct_hit": "radio_03_bort_direct_hit.wav",
	"radio_03_bort_direct_hit": "radio_03_bort_direct_hit.wav",
	"04": "radio_04_hq_rtb.wav",
	"4": "radio_04_hq_rtb.wav",
	"rtb": "radio_04_hq_rtb.wav",
	"hq_rtb": "radio_04_hq_rtb.wav",
	"radio_04_hq_rtb": "radio_04_hq_rtb.wav",
}
const RADIO_LINE_FILES_EN := {
	"01": "radio_01_en_bort_target_spotted.wav",
	"1": "radio_01_en_bort_target_spotted.wav",
	"target_spotted": "radio_01_en_bort_target_spotted.wav",
	"bort_target_spotted": "radio_01_en_bort_target_spotted.wav",
	"radio_01_bort_target_spotted": "radio_01_en_bort_target_spotted.wav",
	"radio_01_en_bort_target_spotted": "radio_01_en_bort_target_spotted.wav",
	"02": "radio_02_en_hq_cleared_hot.wav",
	"2": "radio_02_en_hq_cleared_hot.wav",
	"cleared_hot": "radio_02_en_hq_cleared_hot.wav",
	"hq_cleared_hot": "radio_02_en_hq_cleared_hot.wav",
	"radio_02_hq_cleared_hot": "radio_02_en_hq_cleared_hot.wav",
	"radio_02_en_hq_cleared_hot": "radio_02_en_hq_cleared_hot.wav",
	"03": "radio_03_en_bort_direct_hit.wav",
	"3": "radio_03_en_bort_direct_hit.wav",
	"direct_hit": "radio_03_en_bort_direct_hit.wav",
	"bort_direct_hit": "radio_03_en_bort_direct_hit.wav",
	"radio_03_bort_direct_hit": "radio_03_en_bort_direct_hit.wav",
	"radio_03_en_bort_direct_hit": "radio_03_en_bort_direct_hit.wav",
	"04": "radio_04_en_hq_rtb.wav",
	"4": "radio_04_en_hq_rtb.wav",
	"rtb": "radio_04_en_hq_rtb.wav",
	"hq_rtb": "radio_04_en_hq_rtb.wav",
	"radio_04_hq_rtb": "radio_04_en_hq_rtb.wav",
	"radio_04_en_hq_rtb": "radio_04_en_hq_rtb.wav",
}

## Five cockpit/combat sub-buses under Master exposed to Settings sliders.
const SUB_BUSES := ["Engine", "Wind", "Combat", "Warning"]

## Dedicated buses let the mission mix the cockpit by priority instead of
## letting wind, engines and gunfire all fight over Master.
const AUDIO_BUSES := ["Music", "Engine", "Wind", "Combat", "Radio", "Warning", "Ambience"]

## Buses silenced while a mission map is being loaded.
const MISSION_MUTE_BUSES := ["Engine", "Wind", "Combat", "Warning", "Ambience", "Music"]

var _music: AudioStreamPlayer = null
var _click: AudioStreamPlayer = null
var _ui_sfx_players: Array[AudioStreamPlayer] = []
var _radio_player: AudioStreamPlayer = null
var _shockwave_player: AudioStreamPlayer = null
var _static_player: AudioStreamPlayer = null
var _confirm_player: AudioStreamPlayer = null
var _gate_player: AudioStreamPlayer = null
var _radio_cache: Dictionary = {}
var _shockwave_stream: AudioStreamWAV = null
var _static_cache: Dictionary = {}
var _confirm_stream: AudioStreamWAV = null
var _subbus_volumes: Dictionary = {
	"Engine": 1.0,
	"Wind": 1.0,
	"Combat": 1.0,
	"Radio": 1.0,
	"Warning": 1.0,
	"Ambience": 1.0,
}
var _music_tween: Tween = null
var _loading_muted := false
var _loading_fade_tween: Tween = null
var _application_suspended := false
var _resume_bus_mutes: Array[bool] = []
var _wind_lpf: AudioEffectLowPassFilter = null
var _wind_cutoff_cur := 1200.0


func _ready() -> void:
	_ensure_audio_buses()
	_music = AudioStreamPlayer.new()
	_music.name = "MenuMusic"
	_music.bus = "Music"
	add_child(_music)
	_click = AudioStreamPlayer.new()
	_click.name = "MenuClick"
	_click.bus = "Master"
	add_child(_click)
	for i in range(2):
		var ui_player := AudioStreamPlayer.new()
		ui_player.name = "UiSfx%d" % i
		ui_player.bus = "Master"
		add_child(ui_player)
		_ui_sfx_players.append(ui_player)
	if ResourceLoader.exists(MENU_THEME):
		_music.stream = load(MENU_THEME)
	if ResourceLoader.exists(UI_CLICK):
		var ui_click := ResourceLoader.load(UI_CLICK)
		if ui_click is AudioStream:
			_click.stream = ui_click as AudioStream
	if _click.stream == null and ResourceLoader.exists(MENU_CLICK):
		var menu_click := ResourceLoader.load(MENU_CLICK)
		if menu_click is AudioStream:
			_click.stream = menu_click as AudioStream
	_configure_music_loop()
	if _music.stream == null:
		push_warning("[Audio] menu theme not found: %s" % MENU_THEME)
	if _click.stream == null:
		push_warning("[Audio] UI click not found: %s (fallback %s)" % [UI_CLICK, MENU_CLICK])
	# Every Button in every menu gets the click, including buttons created at
	# runtime by the procedural menu builders.
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().root.find_children("*", "Button", true, false):
		_hook_button(node as Button)
	# Every combat unit now plays its own one-shots (footsteps, rifles, engines).
	# A soft limiter keeps the Master bus from clipping when dozens overlap.
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectLimiter.new()
		limiter.ceiling_db = -1.0
		limiter.threshold_db = -1.5
		limiter.soft_clip_db = 2.0
		AudioServer.add_bus_effect(0, limiter)
	update_master_volume()
	# Always process across pause/results transitions so radio & kill-cam static
	# play reliably on all platforms (including iOS interruptions).
	process_mode = Node.PROCESS_MODE_ALWAYS


func _is_true_mobile_or_qa_pause() -> bool:
	return OS.has_feature("ios") or OS.get_name() == "iOS" \
			or OS.has_feature("mobile") or OS.get_environment("QA_TEST_IOS_PAUSE") == "1"


func on_app_backgrounded() -> void:
	if _application_suspended:
		return
	_application_suspended = true
	_resume_bus_mutes.clear()
	for i in range(AudioServer.bus_count):
		_resume_bus_mutes.append(AudioServer.is_bus_mute(i))
	if AudioServer.bus_count > 0:
		AudioServer.set_bus_mute(0, true)
	for p in [_music, _radio_player, _static_player]:
		if p != null and is_instance_valid(p) and p.playing:
			p.stream_paused = true


func on_app_resumed() -> void:
	if not _application_suspended:
		return
	_application_suspended = false
	_restore_after_audio_interruption()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if _is_true_mobile_or_qa_pause():
			on_app_backgrounded()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _is_true_mobile_or_qa_pause():
			on_app_backgrounded()
		elif DisplayServer.get_name() != "headless" \
				and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
			on_app_backgrounded()
	elif _application_suspended and (what == NOTIFICATION_APPLICATION_RESUMED \
			or what == NOTIFICATION_APPLICATION_FOCUS_IN):
		on_app_resumed()


func _restore_after_audio_interruption() -> void:
	if not is_inside_tree():
		return
	# Do not leave a stale OS-interruption mute behind. Reapply the user's
	# master/music/SFX levels; the active level then recomputes its ducking mix.
	for i in range(mini(AudioServer.bus_count, _resume_bus_mutes.size())):
		AudioServer.set_bus_mute(i, _resume_bus_mutes[i])
	_resume_bus_mutes.clear()
	for p in [_music, _radio_player, _static_player]:
		if p != null and is_instance_valid(p) and p.stream_paused:
			p.stream_paused = false
	update_master_volume()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("_on_audio_resumed"):
		scene.call_deferred("_on_audio_resumed")
	elif scene != null and String(scene.scene_file_path).contains("mobile/MobileMenu"):
		play_menu_music()


func _on_node_added(node: Node) -> void:
	if node is Button:
		_hook_button(node as Button)


## Create the cockpit buses once.  They are simple children of Master and can
## be ducked independently by the mission's priority mixer.
func _ensure_audio_buses() -> void:
	for bus_name in AUDIO_BUSES:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
			AudioServer.set_bus_volume_db(index, 0.0)
	var engine_idx := AudioServer.get_bus_index("Engine")
	if engine_idx >= 0 and AudioServer.get_bus_effect_count(engine_idx) == 0:
		var engine_eq := AudioEffectEQ6.new()
		engine_eq.set_band_gain_db(0, 1.2)
		engine_eq.set_band_gain_db(1, 1.5)
		engine_eq.set_band_gain_db(2, 1.8)
		engine_eq.set_band_gain_db(3, 1.2)
		engine_eq.set_band_gain_db(4, 1.0)
		engine_eq.set_band_gain_db(5, -2.5)
		AudioServer.add_bus_effect(engine_idx, engine_eq)
		var engine_comp := AudioEffectCompressor.new()
		engine_comp.threshold = -9.0
		engine_comp.ratio = 2.6
		engine_comp.attack_us = 1800.0
		engine_comp.release_ms = 90.0
		AudioServer.add_bus_effect(engine_idx, engine_comp)
	var wind_idx := AudioServer.get_bus_index("Wind")
	if wind_idx >= 0:
		if AudioServer.get_bus_effect_count(wind_idx) == 0:
			var lpf := AudioEffectLowPassFilter.new()
			lpf.cutoff_hz = 1200.0
			lpf.resonance = 0.62
			AudioServer.add_bus_effect(wind_idx, lpf)
			_wind_lpf = lpf
		elif _wind_lpf == null:
			var existing := AudioServer.get_bus_effect(wind_idx, 0)
			if existing is AudioEffectLowPassFilter:
				_wind_lpf = existing as AudioEffectLowPassFilter
	var combat_idx := AudioServer.get_bus_index("Combat")
	if combat_idx >= 0 and AudioServer.get_bus_effect_count(combat_idx) == 0:
		var combat_eq := AudioEffectEQ6.new()
		combat_eq.set_band_gain_db(0, 1.6)
		combat_eq.set_band_gain_db(1, 2.2)
		combat_eq.set_band_gain_db(4, 1.6)
		AudioServer.add_bus_effect(combat_idx, combat_eq)
		var combat_limiter := AudioEffectLimiter.new()
		combat_limiter.ceiling_db = -1.0
		combat_limiter.threshold_db = -2.0
		combat_limiter.soft_clip_db = 2.0
		AudioServer.add_bus_effect(combat_idx, combat_limiter)


func update_wind_bus_filter(airspeed_ratio: float, propwash_ratio: float, delta: float) -> void:
	if DisplayServer.get_name() == "headless" or _loading_muted or _wind_lpf == null:
		return
	var drive := clampf(airspeed_ratio * 0.70 + propwash_ratio * 0.65, 0.0, 1.0)
	var target_cutoff := lerpf(680.0, 5200.0, drive)
	var k := 1.0 - exp(-maxf(delta, 0.001) / 0.09)
	_wind_cutoff_cur = lerpf(_wind_cutoff_cur, target_cutoff, k)
	_wind_lpf.cutoff_hz = _wind_cutoff_cur
	_wind_lpf.resonance = lerpf(0.55, 0.88, clampf(propwash_ratio, 0.0, 1.0))


func set_subbus_volume_linear(bus_name: String, linear: float, persist: bool = true) -> void:
	_ensure_audio_buses()
	var clamped := clampf(linear, 0.0, 1.5)
	_subbus_volumes[bus_name] = clamped
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		var muted := clamped <= 0.001
		AudioServer.set_bus_mute(idx, muted)
		AudioServer.set_bus_volume_db(idx, -80.0 if muted else linear_to_db(clamped))
	if persist:
		save_audio_settings()


func is_radio_playing() -> bool:
	return _radio_player != null and is_instance_valid(_radio_player) and _radio_player.playing


func get_subbus_volume_linear(bus_name: String) -> float:
	_ensure_audio_buses()
	if _subbus_volumes.has(bus_name):
		return float(_subbus_volumes[bus_name])
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return 1.0
	if AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func play_radio_line(line_key: String) -> float:
	# Radio briefing removed from gameplay.
	return 0.0
	_ensure_audio_buses()
	var stream := _get_radio_stream(line_key)
	if stream == null:
		stream = _build_ptt_fallback_stream()
	var dur := stream.get_length()
	if _radio_player == null or not is_instance_valid(_radio_player):
		_radio_player = AudioStreamPlayer.new()
		_radio_player.name = "RadioCommsPlayer"
		_radio_player.bus = &"Radio"
		_radio_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_radio_player)
	_radio_player.stop()
	_radio_player.bus = &"Radio"
	_radio_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_radio_player.pitch_scale = 1.0
	_radio_player.stream = stream
	_radio_player.volume_db = 0.0
	_radio_player.play()
	return dur


func stop_radio() -> void:
	if _radio_player != null and is_instance_valid(_radio_player):
		_radio_player.stop()
		_radio_player.stream = null
		_radio_player.pitch_scale = 1.0
	if _static_player != null and is_instance_valid(_static_player):
		_static_player.stop()


func is_loading_muted() -> bool:
	return _loading_muted


func prepare_for_map_load() -> void:
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if _music != null and is_instance_valid(_music):
		_music.stop()
	stop_radio()
	set_loading_audio_muted(true)


func set_loading_audio_muted(muted: bool) -> void:
	_ensure_audio_buses()
	_loading_muted = muted
	if _loading_fade_tween != null and _loading_fade_tween.is_valid():
		_loading_fade_tween.kill()
	for bus_name in MISSION_MUTE_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		if muted:
			AudioServer.set_bus_mute(idx, true)
		elif _subbus_volumes.has(bus_name):
			var lin := clampf(float(_subbus_volumes[bus_name]), 0.0, 1.5)
			var user_muted := lin <= 0.001
			AudioServer.set_bus_mute(idx, user_muted)
			AudioServer.set_bus_volume_db(idx, -80.0 if user_muted else linear_to_db(lin))
		else:
			AudioServer.set_bus_mute(idx, false)
			AudioServer.set_bus_volume_db(idx, 0.0)


func finish_map_load(fade_sec: float = 0.35) -> void:
	if not _loading_muted:
		return
	_loading_muted = false
	_ensure_audio_buses()
	if _loading_fade_tween != null and _loading_fade_tween.is_valid():
		_loading_fade_tween.kill()
	if fade_sec <= 0.0 or DisplayServer.get_name() == "headless" or not is_inside_tree():
		set_loading_audio_muted(false)
		return
	var active_buses: Array[String] = []
	var target_lins: Array[float] = []
	for bus_name in MISSION_MUTE_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx < 0:
			continue
		var target_lin := float(_subbus_volumes.get(bus_name, 1.0)) if _subbus_volumes.has(bus_name) else 1.0
		if target_lin <= 0.001:
			AudioServer.set_bus_mute(idx, true)
			AudioServer.set_bus_volume_db(idx, -80.0)
			continue
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, -36.0)
		active_buses.append(bus_name)
		target_lins.append(target_lin)
	if active_buses.is_empty():
		return
	_loading_fade_tween = create_tween()
	_loading_fade_tween.tween_method(_apply_loading_fade.bind(active_buses, target_lins),
			0.0, 1.0, fade_sec)


func _apply_loading_fade(t: float, buses: Array, target_lins: Array) -> void:
	for i in range(buses.size()):
		var idx := AudioServer.get_bus_index(str(buses[i]))
		if idx < 0:
			continue
		AudioServer.set_bus_volume_db(idx, lerpf(-36.0, linear_to_db(float(target_lins[i])), t))


func play_signal_loss_static(dur_s: float = 0.16, vol_db: float = -5.0) -> void:
	_ensure_audio_buses()
	var clamped_dur := clampf(dur_s, 0.06, 0.6)
	var key := int(round(clamped_dur * 1000.0))
	var stream: AudioStreamWAV = _static_cache.get(key, null) as AudioStreamWAV
	if stream == null:
		stream = _build_signal_loss_static_stream(clamped_dur)
		_static_cache[key] = stream
	if _static_player == null or not is_instance_valid(_static_player):
		_static_player = AudioStreamPlayer.new()
		_static_player.name = "SignalLossStaticPlayer"
		_static_player.bus = &"Radio"
		_static_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_static_player)
	_static_player.stop()
	_static_player.bus = &"Radio"
	_static_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_static_player.pitch_scale = 1.0
	_static_player.stream = stream
	_static_player.volume_db = vol_db
	_static_player.play()


func play_radio_confirm_beep(vol_db: float = -7.5) -> void:
	_ensure_audio_buses()
	if _confirm_stream == null:
		_confirm_stream = _build_radio_confirm_stream()
	if _confirm_player == null or not is_instance_valid(_confirm_player):
		_confirm_player = AudioStreamPlayer.new()
		_confirm_player.name = "RadioConfirmBeepPlayer"
		_confirm_player.bus = &"Radio"
		_confirm_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_confirm_player)
	_confirm_player.stop()
	_confirm_player.bus = &"Radio"
	_confirm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_confirm_player.pitch_scale = 1.0
	_confirm_player.stream = _confirm_stream
	_confirm_player.volume_db = vol_db
	_confirm_player.play()


## Audible gate / ring pass cue. Uses the recorded race asset on the SFX
## (Warning) bus; falls back to the radio confirm beep when it is missing.
func play_gate_pass(vol_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	_ensure_audio_buses()
	if DisplayServer.get_name() == "headless":
		return
	var sfx_vol := clampf(float(audio_settings.get("sfx_volume", 0.8)), 0.0, 1.5)
	if sfx_vol <= 0.001:
		return
	var final_db := clampf(vol_db + linear_to_db(sfx_vol), -80.0, 2.0)
	var stream: AudioStream = CombatSfxScript.race_stream("gate")
	if stream == null:
		play_radio_confirm_beep(final_db)
		return
	if _gate_player == null or not is_instance_valid(_gate_player):
		_gate_player = AudioStreamPlayer.new()
		_gate_player.name = "GatePassPlayer"
		_gate_player.process_mode = Node.PROCESS_MODE_ALWAYS
		_gate_player.max_polyphony = 3
		add_child(_gate_player)
	var warn_idx := AudioServer.get_bus_index("Warning")
	var warn_available := warn_idx >= 0 and (not AudioServer.is_bus_mute(warn_idx) or _loading_muted)
	if warn_available and _loading_muted and float(_subbus_volumes.get("Warning", 1.0)) > 0.001:
		_gate_player.bus = &"Master"
	elif warn_idx >= 0:
		_gate_player.bus = &"Warning"
	else:
		_gate_player.bus = &"Master"
	_gate_player.stream = stream
	_gate_player.pitch_scale = clampf(pitch_scale, 0.75, 1.35)
	_gate_player.volume_db = final_db
	_gate_player.play()


func play_recon_shockwave(volume_db: float = -4.0) -> void:
	_ensure_audio_buses()
	if _shockwave_stream == null:
		_shockwave_stream = _build_shockwave_stream()
	if _shockwave_player == null or not is_instance_valid(_shockwave_player):
		_shockwave_player = AudioStreamPlayer.new()
		_shockwave_player.name = "ReconShockwavePlayer"
		_shockwave_player.bus = &"Combat"
		_shockwave_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_shockwave_player)
	_shockwave_player.stop()
	_shockwave_player.stream = _shockwave_stream
	_shockwave_player.volume_db = volume_db
	_shockwave_player.play()


func _get_radio_stream(line_key: String) -> AudioStream:
	var key := line_key.strip_edges().to_lower()
	if key.ends_with(".wav"):
		key = key.substr(0, key.length() - 4)
	var is_en := MenuUI.is_english()
	var table: Dictionary = RADIO_LINE_FILES_EN if is_en else RADIO_LINE_FILES
	var fname := String(table.get(key, RADIO_LINE_FILES.get(key, "")))
	if fname.is_empty():
		return null
	if _radio_cache.has(fname):
		return _radio_cache[fname] as AudioStream
	var res_path := RADIO_DIR + fname
	var stream: AudioStream = null
	if FileAccess.file_exists(res_path):
		stream = _load_pcm16_wav(res_path)
	if stream == null and ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is AudioStream:
			stream = res as AudioStream
	if stream != null:
		_radio_cache[fname] = stream
	return stream


func _load_pcm16_wav(res_path: String) -> AudioStreamWAV:
	var raw := FileAccess.get_file_as_bytes(res_path)
	if raw.size() < 44:
		return null
	if raw.slice(0, 4).get_string_from_ascii() != "RIFF" or raw.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var offset := 12
	var audio_format := 1
	var channels := 1
	var sample_rate := 22050
	var bits_per_sample := 16
	var has_fmt := false
	var pcm_data := PackedByteArray()
	while offset + 8 <= raw.size():
		var chunk_id := raw.slice(offset, offset + 4).get_string_from_ascii()
		var chunk_size := int(raw.decode_u32(offset + 4))
		var chunk_start := offset + 8
		var chunk_end := mini(chunk_start + chunk_size, raw.size())
		if chunk_id == "fmt " and chunk_size >= 16 and chunk_end <= raw.size():
			audio_format = int(raw.decode_u16(chunk_start))
			channels = maxi(int(raw.decode_u16(chunk_start + 2)), 1)
			sample_rate = maxi(int(raw.decode_u32(chunk_start + 4)), 8000)
			bits_per_sample = int(raw.decode_u16(chunk_start + 14))
			has_fmt = true
		elif chunk_id == "data" and chunk_end > chunk_start:
			pcm_data = raw.slice(chunk_start, chunk_end)
		offset = chunk_start + chunk_size + (chunk_size & 1)
	if not has_fmt or pcm_data.is_empty():
		return null
	var wav := AudioStreamWAV.new()
	wav.mix_rate = sample_rate
	wav.stereo = channels >= 2
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	if audio_format == 1 and bits_per_sample == 16:
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.data = pcm_data
		return wav
	if audio_format == 1 and bits_per_sample == 8:
		wav.format = AudioStreamWAV.FORMAT_8_BITS
		wav.data = pcm_data
		return wav
	if audio_format == 1 and bits_per_sample == 24:
		var samples_24 := pcm_data.size() / 3
		var out_16 := PackedByteArray()
		out_16.resize(samples_24 * 2)
		for i in range(samples_24):
			var b1 := int(pcm_data[i * 3 + 1])
			var b2 := int(pcm_data[i * 3 + 2])
			var val := (b2 << 8) | b1
			if val >= 32768:
				val -= 65536
			out_16.encode_s16(i * 2, val)
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.data = out_16
		return wav
	if (audio_format == 3 or audio_format == 1) and bits_per_sample == 32:
		var samples_32 := pcm_data.size() / 4
		var out_32 := PackedByteArray()
		out_32.resize(samples_32 * 2)
		for i in range(samples_32):
			var s_val := 0
			if audio_format == 3:
				s_val = clampi(int(round(pcm_data.decode_float(i * 4) * 32767.0)), -32768, 32767)
			else:
				s_val = clampi(pcm_data.decode_s32(i * 4) >> 16, -32768, 32767)
			out_32.encode_s16(i * 2, s_val)
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.data = out_32
		return wav
	return null


func _build_ptt_fallback_stream() -> AudioStreamWAV:
	var sr := 22050
	var dur := 4.5
	var count := int(dur * float(sr))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90125
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var sig := rng.randf_range(-0.028, 0.028)
		if t < 0.045:
			sig += sin(TAU * 1180.0 * t) * 0.34
		elif t >= 0.14 and t <= dur - 0.18:
			var local := t - 0.14
			var slot := fmod(local, 0.48)
			# Spoken-word phrase bursts (~2.1 Hz) with short inter-word pauses.
			var phrase_gate := 1.0 if fmod(local, 1.44) < 1.18 else 0.15
			var env := sin(clampf(slot / 0.48, 0.0, 1.0) * PI) * 0.22 * phrase_gate
			var n := rng.randf_range(-1.0, 1.0)
			lp = lerpf(lp, n, 0.18)
			var carrier := sin(TAU * 260.0 * local) * 0.42 + sin(TAU * 740.0 * local) * 0.24
			sig += (carrier * 0.55 + (lp - n * 0.4) * 0.45) * env
		elif t > dur - 0.14:
			sig += sin(TAU * 760.0 * t) * 0.28 * exp(-(t - (dur - 0.14)) * 18.0)
		var s := clampi(int(round(sig * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav


func _build_signal_loss_static_stream(dur_s: float) -> AudioStreamWAV:
	var sr := 22050
	var count := maxi(int(round(dur_s * float(sr))), 64)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 65150
	var prev := 0.0
	for i in range(count):
		var u := float(i) / float(maxi(count - 1, 1))
		var fade_in := clampf(u * 16.0, 0.0, 1.0)
		var fade_out := clampf((1.0 - u) * 14.0, 0.0, 1.0)
		var env := fade_in * fade_out
		var white := rng.randf_range(-1.0, 1.0)
		var crisp := white - prev * 0.35
		prev = white
		var hum := sin(TAU * 150.0 * (float(i) / float(sr))) * 0.08
		var sig := clampf((crisp * 0.58 + hum) * env, -1.0, 1.0)
		pcm.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav


func _build_radio_confirm_stream() -> AudioStreamWAV:
	var sr := 22050
	var dur := 0.24
	var count := int(dur * float(sr))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	for i in range(count):
		var t := float(i) / float(sr)
		var sig := rng.randf_range(-0.02, 0.02)
		if t < 0.075:
			var env1 := sin(clampf(t / 0.075, 0.0, 1.0) * PI)
			sig += sin(TAU * 980.0 * t) * 0.28 * env1
		elif t >= 0.095 and t < 0.195:
			var lt := t - 0.095
			var env2 := sin(clampf(lt / 0.10, 0.0, 1.0) * PI)
			sig += sin(TAU * 1320.0 * t) * 0.30 * env2
		pcm.encode_s16(i * 2, clampi(int(round(sig * 32767.0)), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav


func _build_shockwave_stream() -> AudioStreamWAV:
	var sr := 22050
	var dur := 1.35
	var count := int(dur * float(sr))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 34301
	var phase := 0.0
	var lp_noise := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var freq := 24.0 + 91.0 * exp(-t * 9.5)
		phase += TAU * freq / float(sr)
		var boom := sin(phase) * 0.72 * exp(-t * 3.1)
		var cutoff := 180.0 + 1420.0 * exp(-t * 3.8)
		var alpha := clampf((TAU * cutoff / float(sr)) / (1.0 + TAU * cutoff / float(sr)), 0.01, 0.9)
		lp_noise = lerpf(lp_noise, rng.randf_range(-1.0, 1.0), alpha)
		var attack := clampf(t / 0.018, 0.0, 1.0)
		var rumble := lp_noise * 0.55 * exp(-t * 2.2)
		var sample := tanh((boom + rumble) * attack * 1.25) * 0.88
		pcm.encode_s16(i * 2, clampi(int(round(sample * 32767.0)), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = pcm
	return wav


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	if _music_tween != null:
		_music_tween.kill()
		_music_tween = null
	for p in [_music, _click, _radio_player, _shockwave_player, _static_player, _confirm_player, _gate_player]:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
			if p.get_parent() == self:
				remove_child(p)
			p.free()
	for ui_player in _ui_sfx_players:
		if ui_player != null and is_instance_valid(ui_player):
			ui_player.stop()
			ui_player.stream = null
			if ui_player.get_parent() == self:
				remove_child(ui_player)
			ui_player.free()
	_ui_sfx_players.clear()
	_music = null
	_click = null
	_radio_player = null
	_shockwave_player = null
	_static_player = null
	_confirm_player = null
	_gate_player = null
	_radio_cache.clear()
	_shockwave_stream = null
	_static_cache.clear()
	_confirm_stream = null
	var sfx = load("res://combat/sfx.gd")
	if sfx != null and sfx.has_method("clear_caches"):
		sfx.call("clear_caches")
	for cache_entry in [
		["res://scripts/util/frontline_terrain.gd", "clear_caches"],
		["res://scripts/util/frontline_assets.gd", "clear_static_caches"],
		["res://scripts/util/material_upgrader.gd", "clear_caches"],
		["res://sceneries/AirportLevel.gd", "clear_static_caches"],
		["res://sceneries/RuinsLevel.gd", "clear_static_caches"],
		["res://sceneries/OilRigLevel.gd", "clear_static_caches"],
		["res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd", "clear_static_caches"],
		["res://maps/lis_forest_freestyle/scripts/lis_freestyle_rings.gd", "clear_static_caches"],
		["res://maps/lis_forest_freestyle/scripts/scatter_multimesh.gd", "clear_static_caches"],
		["res://maps/lis_forest_freestyle/scripts/setup_collisions.gd", "clear_static_caches"],
	]:
		var res_path: String = String(cache_entry[0])
		if not ResourceLoader.has_cached(res_path):
			continue
		var cached_script := ResourceLoader.load(res_path)
		var method_name: String = String(cache_entry[1])
		if cached_script != null and cached_script.has_method(method_name):
			cached_script.call(method_name)
	var mm := load("res://scripts/util/memory_manager.gd")
	if mm != null and mm.has_method("prepare_for_map_switch"):
		mm.call("prepare_for_map_switch", "", true)


## Restore the cockpit mix before a new level or the menu theme after a sortie.
func reset_mission_buses() -> void:
	stop_radio()
	for bus_name in AUDIO_BUSES:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			if _subbus_volumes.has(bus_name):
				var lin := clampf(float(_subbus_volumes[bus_name]), 0.0, 1.5)
				var muted := lin <= 0.001
				AudioServer.set_bus_mute(index, muted)
				AudioServer.set_bus_volume_db(index, -80.0 if muted else linear_to_db(lin))
			else:
				AudioServer.set_bus_mute(index, false)
				AudioServer.set_bus_volume_db(index, 0.0)
			if _loading_muted:
				AudioServer.set_bus_mute(index, true)


## The imported menu theme has loop_mode disabled.  Force a forward loop over
## the whole file so the menu never falls silent after one pass.
func get_gameplay_soundtrack_stream() -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(GAME_SOUNDTRACK):
		var loaded := ResourceLoader.load(GAME_SOUNDTRACK)
		if loaded is AudioStream:
			stream = loaded as AudioStream
	if stream == null and FileAccess.file_exists(GAME_SOUNDTRACK):
		var mp3_bytes := FileAccess.get_file_as_bytes(GAME_SOUNDTRACK)
		if not mp3_bytes.is_empty():
			var mp3 := AudioStreamMP3.new()
			mp3.data = mp3_bytes
			mp3.loop = true
			stream = mp3

	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
	return stream


func _music_volume_db() -> float:
	var lin := clampf(float(audio_settings.get("music_volume", 0.65)), 0.0, 1.0)
	if lin <= 0.001:
		return -80.0
	return MENU_MUSIC_ATTENUATION_DB


func _apply_music_bus_volume() -> void:
	var idx := AudioServer.get_bus_index("Music")
	if idx < 0:
		return
	var lin := clampf(float(audio_settings.get("music_volume", 0.65)), 0.0, 1.0)
	var muted := lin <= 0.001
	AudioServer.set_bus_mute(idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(idx, linear_to_db(lin))


func _configure_music_loop() -> void:
	if _music == null or _music.stream == null:
		return
	var stream := _music.stream
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))


func set_music_volume(value: float) -> void:
	audio_settings["music_volume"] = clampf(value, 0.0, 1.0)
	_apply_music_bus_volume()
	if _music != null:
		_music.volume_db = _music_volume_db()
	save_audio_settings()


func _apply_ambience_bus_volume() -> void:
	var idx := AudioServer.get_bus_index("Ambience")
	if idx < 0:
		return
	var sfx_lin := clampf(float(audio_settings.get("sfx_volume", 0.8)), 0.0, 1.5)
	var bus_lin := clampf(float(_subbus_volumes.get("Ambience", 1.0)), 0.0, 1.5)
	var lin := sfx_lin * bus_lin
	var muted := _loading_muted or lin <= 0.001
	AudioServer.set_bus_mute(idx, muted)
	if not muted:
		AudioServer.set_bus_volume_db(idx, linear_to_db(lin))


func set_sfx_volume(value: float) -> void:
	audio_settings["sfx_volume"] = clampf(value, 0.0, 1.0)
	_apply_ambience_bus_volume()
	save_audio_settings()


func is_propwash_audio_enabled() -> bool:
	return bool(audio_settings.get("propwash_audio_enabled", true))


func set_propwash_audio_enabled(enabled: bool) -> void:
	audio_settings["propwash_audio_enabled"] = enabled
	save_audio_settings()
	propwash_audio_changed.emit(enabled)
	var tree := get_tree()
	if tree != null:
		for d in tree.get_nodes_in_group("drone"):
			if is_instance_valid(d) and d.has_method("refresh_motor_audio"):
				d.call("refresh_motor_audio")


func _hook_button(button: Button) -> void:
	if button == null or button.has_meta("audio_button_hooked"):
		return
	button.set_meta("audio_button_hooked", true)
	button.pressed.connect(_on_button_pressed.bind(button))
	button.mouse_entered.connect(_on_button_mouse_entered.bind(button))


func _on_button_pressed(button: Button) -> void:
	if button == null:
		return
	if button.toggle_mode or button is CheckButton or button is CheckBox:
		play_ui_toggle(button.button_pressed)
	elif _is_back_button(button):
		play_ui_back()
	else:
		play_click()


func _on_button_mouse_entered(_button: Button) -> void:
	if OS.has_feature("ios") or OS.get_name() == "iOS" \
			or OS.has_feature("android") or OS.has_feature("mobile"):
		return
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and bool(tc.get("touch_mode")):
		return
	play_ui_hover()


func _is_back_button(button: Button) -> bool:
	var label := "%s %s" % [button.name, button.text]
	var lower := label.to_lower()
	return lower.contains("back") or lower.contains("cancel") \
			or lower.contains("назад") or lower.contains("скасувати")


func play_menu_music() -> void:
	if _music == null or _music.stream == null:
		return
	_loading_muted = false
	reset_mission_buses()
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music.volume_db = _music_volume_db()
	if not _music.playing:
		_music.play()


func stop_menu_music(fade: float = 0.0) -> void:
	if _music == null:
		return
	if fade <= 0.0:
		_music.stop()
		return
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -60.0, fade)
	_music_tween.tween_callback(_music.stop)


func _play_ui_stream(stream: AudioStreamWAV, volume_db: float) -> void:
	if stream == null:
		return
	var player: AudioStreamPlayer = null
	for candidate in _ui_sfx_players:
		if is_instance_valid(candidate) and not candidate.playing:
			player = candidate
			break
	if player == null and not _ui_sfx_players.is_empty():
		player = _ui_sfx_players[0]
	if player == null:
		return
	player.stream = stream
	var gain_db := linear_to_db(maxf(0.001, float(audio_settings["sfx_volume"]) * 0.5))
	player.volume_db = clampf(volume_db + gain_db, -80.0, 0.0)
	player.bus = "Master"
	player.play()


func play_ui_hover() -> void:
	_play_ui_stream(CombatSfxScript.ui_stream("hover"), -8.0)


func play_ui_toggle(enabled: bool) -> void:
	_play_ui_stream(CombatSfxScript.ui_stream("toggle_on" if enabled else "toggle_off"), -7.0)


func play_ui_back() -> void:
	_play_ui_stream(CombatSfxScript.ui_stream("back"), -6.0)


func play_ui_confirm() -> void:
	_play_ui_stream(CombatSfxScript.ui_stream("confirm"), -5.0)


func play_ui_error() -> void:
	_play_ui_stream(CombatSfxScript.ui_stream("error"), -5.0)


func play_click() -> void:
	if _click == null or _click.stream == null:
		return
	_click.volume_db = linear_to_db(maxf(0.001, float(audio_settings["sfx_volume"]) * 0.5))
	_click.play()


func load_audio_settings() -> String:
	audio_settings_path = "%s/Audio.cfg" % Global.config_dir
	var config := ConfigFile.new()
	var text := ""
	var err := config.load(audio_settings_path)
	if err == OK:
		for key in audio_settings.keys():
			if config.has_section_key("audio", key):
				audio_settings[key] = config.get_value("audio", key)
		for bus_name in SUB_BUSES:
			set_subbus_volume_linear(bus_name, float(config.get_value("subbuses", bus_name, 1.0)), false)
		update_master_volume()
		if _music != null and _music.playing:
			_music.volume_db = _music_volume_db()
	elif err == ERR_PARSE_ERROR:
		Global.log_error(err, "Parse error while loading audio configuration file.")
		text = "Failed to read audio configuration file."
		text = "%s\nThe default settings will be loaded." % text
	elif err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Could not open audio config file.")
		text = "Could not open audio configuration file."
		text = "%s\nThe default settings will be loaded." % err
	return text


func save_audio_settings() -> void:
	audio_settings_path = "%s/Audio.cfg" % Global.config_dir
	if not DirAccess.dir_exists_absolute(Global.config_dir):
		DirAccess.make_dir_recursive_absolute(Global.config_dir)
	var config := ConfigFile.new()
	var err := config.load(audio_settings_path)
	if err == OK or err == ERR_FILE_NOT_FOUND or err == ERR_PARSE_ERROR:
		for key in audio_settings.keys():
			config.set_value("audio", key, audio_settings[key])
		for bus_name in SUB_BUSES:
			config.set_value("subbuses", bus_name, float(_subbus_volumes.get(bus_name, 1.0)))
		err = config.save(audio_settings_path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Error while saving audio settings.")


func update_master_volume() -> void:
	var volume: float = audio_settings["master_volume"]
	AudioServer.set_bus_volume_db(0, linear_to_db(volume))
	_apply_music_bus_volume()
	_apply_ambience_bus_volume()
