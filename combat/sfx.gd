## Procedurally generated combat audio. Keeps the project asset-free:
## the explosion is synthesised once and cached, then reused by every boom.
class_name CombatSfx


const MAX_LOW_VOICES := 16
const BOOM_MAIN_PATH := "res://Assets/Audio/SFX/Combat/explosion_main.wav"
const BOOM_HEAVY_PATH := "res://Assets/Audio/SFX/Combat/explosion_heavy.wav"
const TARGET_HIT_PATH := "res://Assets/Audio/SFX/Combat/target_hit.wav"
const TARGET_KILL_PATH := "res://Assets/Audio/SFX/Combat/target_kill.wav"

## All recorded 44.1 kHz assets are indexed by a short logical key so callers
## never have to hard-code a path.  Missing assets always fall back to the
## original procedural synthesiser.
const SFX_PATHS := {
	"ui_click": "res://Assets/Audio/SFX/UI/ui_click.wav",
	"ui_hover": "res://Assets/Audio/SFX/UI/ui_hover.wav",
	"ui_toggle_on": "res://Assets/Audio/SFX/UI/ui_toggle_on.wav",
	"ui_toggle_off": "res://Assets/Audio/SFX/UI/ui_toggle_off.wav",
	"ui_back": "res://Assets/Audio/SFX/UI/ui_back.wav",
	"ui_confirm": "res://Assets/Audio/SFX/UI/ui_confirm.wav",
	"ui_error": "res://Assets/Audio/SFX/UI/ui_error.wav",
	"esc_arm": "res://Assets/Audio/SFX/Drone/esc_arm.wav",
	"esc_disarm": "res://Assets/Audio/SFX/Drone/esc_disarm.wav",
	"mode_switch": "res://Assets/Audio/SFX/Drone/mode_switch.wav",
	"camera_switch": "res://Assets/Audio/SFX/Drone/camera_switch.wav",
	"drone_crash": "res://Assets/Audio/SFX/Drone/drone_crash.wav",
	"wind_loop": "res://Assets/Audio/SFX/Drone/wind_loop.wav",
	"propwash_loop": "res://Assets/Audio/SFX/Drone/propwash_loop.wav",
	"weapon_shotgun": "res://Assets/Audio/SFX/Weapons/weapon_shotgun.wav",
	"weapon_mg": "res://Assets/Audio/SFX/Weapons/weapon_mg.wav",
	"weapon_gl40": "res://Assets/Audio/SFX/Weapons/weapon_gl40.wav",
	"weapon_rocket": "res://Assets/Audio/SFX/Weapons/weapon_rocket.wav",
	"footstep_1": "res://Assets/Audio/SFX/Combat/footstep_1.wav",
	"footstep_2": "res://Assets/Audio/SFX/Combat/footstep_2.wav",
	"footstep_3": "res://Assets/Audio/SFX/Combat/footstep_3.wav",
	"enemy_drone_destroy": "res://Assets/Audio/SFX/Combat/enemy_drone_destroy.wav",
	"tank_cannon": "res://Assets/Audio/SFX/Vehicles/tank_cannon.wav",
	"ambient_outdoor_loop": "res://Assets/Audio/SFX/Weather/ambient_outdoor_loop.wav",
	"infantry_hit": "res://Assets/Audio/SFX/Combat/infantry_hit.wav",
	"soldier_death": "res://Assets/Audio/SFX/Combat/soldier_death.wav",
	"heli_rotor_loop": "res://Assets/Audio/SFX/Vehicles/heli_rotor_loop.wav",
	"heli_fall": "res://Assets/Audio/SFX/Vehicles/heli_fall.wav",
	"shahed_engine_loop": "res://Assets/Audio/SFX/Vehicles/shahed_engine_loop.wav",
	"kamikaze_engine_loop": "res://Assets/Audio/SFX/Vehicles/kamikaze_engine_loop.wav",
	"artillery_distant": "res://Assets/Audio/SFX/Combat/artillery_distant.wav",
	"kamikaze_warning": "res://Assets/Audio/SFX/Combat/kamikaze_warning.wav",
	"kamikaze_fall": "res://Assets/Audio/SFX/Combat/kamikaze_fall.wav",
	"prop_snap": "res://Assets/Audio/SFX/Drone/prop_snap.wav",
	"air_brake": "res://Assets/Audio/SFX/Vehicles/air_brake.wav",
	"weapon_reload": "res://Assets/Audio/SFX/Weapons/weapon_reload.wav",
	"ammo_refill": "res://Assets/Audio/SFX/Weapons/ammo_refill.wav",
	"payload_drop": "res://Assets/Audio/SFX/Weapons/payload_drop.wav",
	"aa_cannon": "res://Assets/Audio/SFX/Weapons/aa_cannon.wav",
	"enemy_rifle_1": "res://Assets/Audio/SFX/Combat/enemy_rifle_1.wav",
	"enemy_rifle_2": "res://Assets/Audio/SFX/Combat/enemy_rifle_2.wav",
	"bullet_whiz": "res://Assets/Audio/SFX/Combat/bullet_whiz.wav",
	"armor_hit_heavy": "res://Assets/Audio/SFX/Combat/armor_hit_heavy.wav",
	"armor_hit_light": "res://Assets/Audio/SFX/Combat/armor_hit_light.wav",
	"cookoff": "res://Assets/Audio/SFX/Combat/cookoff.wav",
	"fire_loop": "res://Assets/Audio/SFX/Combat/fire_loop.wav",
	"ew_static_loop": "res://Assets/Audio/SFX/Combat/ew_static_loop.wav",
	"alert_lock": "res://Assets/Audio/SFX/Combat/alert_lock.wav",
	"alert_danger": "res://Assets/Audio/SFX/Combat/alert_danger.wav",
	"alert_destroy": "res://Assets/Audio/SFX/Combat/alert_destroy.wav",
	"alert_victory": "res://Assets/Audio/SFX/Combat/alert_victory.wav",
	"engine_diesel_loop": "res://Assets/Audio/SFX/Vehicles/engine_diesel_loop.wav",
	"engine_truck_loop": "res://Assets/Audio/SFX/Vehicles/engine_truck_loop.wav",
	"track_clatter_loop": "res://Assets/Audio/SFX/Vehicles/track_clatter_loop.wav",
	"rain_ambient_loop": "res://Assets/Audio/SFX/Weather/rain_ambient_loop.wav",
	"thunder_clap": "res://Assets/Audio/SFX/Weather/thunder_clap.wav",
	"gate_pass": "res://Assets/Audio/SFX/Race/gate_pass.wav",
	"countdown_tick": "res://Assets/Audio/SFX/Race/countdown_tick.wav",
	"countdown_go": "res://Assets/Audio/SFX/Race/countdown_go.wav",
}

static var _ui_streams: Dictionary = {}
static var _drone_sfx_streams: Dictionary = {}
static var _weapon_sfx_streams: Dictionary = {}
static var _combat_sfx_streams: Dictionary = {}
static var _vehicle_sfx_streams: Dictionary = {}
static var _race_streams: Dictionary = {}
static var _rain_ambient_stream_cached: AudioStreamWAV = null
static var _ammo_refill_stream_cached: AudioStreamWAV = null

static var _active_3d_voices := 0
static var _last_hit_sfx_ms := -1000
static var _last_hit_was_kill := false
static var _last_boom_2d_ms := -1000

static var _boom_stream: AudioStreamWAV = null
static var _boom_heavy_stream: AudioStreamWAV = null
static var _shot_stream: AudioStreamWAV = null
static var _rifle_stream: AudioStreamWAV = null
static var _radio_stream: AudioStreamWAV = null
static var _hitmarker_stream: AudioStreamWAV = null
static var _target_kill_stream: AudioStreamWAV = null
static var _prop_snap_stream: AudioStreamWAV = null
static var _prop_chip_stream: AudioStreamWAV = null
static var _kamikaze_engines: Dictionary = {}
static var _kamikaze_warning_stream: AudioStreamWAV = null
static var _kamikaze_fall_stream: AudioStreamWAV = null
static var _player_shotgun_streams: Dictionary = {}
static var _player_mg_streams: Dictionary = {}
static var _player_launcher_stream: AudioStreamWAV = null
static var _player_rifle_streams: Dictionary = {}
static var _player_turret_streams: Dictionary = {}
static var _weapon_reload_streams: Dictionary = {}
static var _gl40_whistle_stream: AudioStreamWAV = null
const PLAYER_WEAPON_VOICES := 6
const PLAYER_MECH_VOICES := 3
static var _player_weapon_pool: Array[AudioStreamPlayer] = []
static var _player_weapon_pool_idx := 0
static var _player_mech_pool: Array[AudioStreamPlayer] = []
static var _player_mech_pool_idx := 0
static var _player_mech_streams: Dictionary = {}


static func _load_wav_asset(res_path: String, loop: bool = false) -> AudioStreamWAV:
	var imported: AudioStreamWAV = null
	var has_import := ResourceLoader.exists(res_path)
	# A source WAV can exist before the editor has generated its remap.
	# Avoid a failed ResourceLoader request and retain the existing raw fallback.
	if has_import and FileAccess.file_exists(res_path) and FileAccess.file_exists(res_path + ".import"):
		var metadata := ConfigFile.new()
		if metadata.load(res_path + ".import") == OK:
			var imported_path := String(metadata.get_value("remap", "path", ""))
			has_import = not imported_path.is_empty() and FileAccess.file_exists(imported_path)
	if has_import:
		var loaded := ResourceLoader.load(res_path)
		if loaded is AudioStreamWAV and not (loaded as AudioStreamWAV).data.is_empty():
			imported = loaded as AudioStreamWAV
	# Prefer uncompressed PCM when the project source WAV is available. Some
	# imports use QOA, whose payload is intentionally not an inspectable
	# waveform buffer and therefore violates the procedural-audio contract.
	if imported != null and imported.format == AudioStreamWAV.FORMAT_16_BITS:
		return _prepare_wav_asset(imported, loop)
	var raw := _load_raw_wav_asset(res_path, false)
	if raw != null:
		return _prepare_wav_asset(raw, loop)
	# Export builds may contain only the imported resource. Keep it as a safe
	# runtime fallback even when it cannot satisfy the PCM regression contract.
	if imported == null:
		return null
	return _prepare_wav_asset(imported, loop)


static func _prepare_wav_asset(wav: AudioStreamWAV, loop: bool) -> AudioStreamWAV:
	if wav == null or not loop:
		return wav
	# Imported resources are shared: never mutate the original, or every
	# consumer of the same WAV would suddenly start looping.
	var looping := wav.duplicate() as AudioStreamWAV
	if looping == null:
		return wav
	looping.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looping.loop_begin = 0
	looping.loop_end = maxi(1, int(looping.get_length() * float(looping.mix_rate)))
	return looping


## Reads the source WAV as uncompressed 16-bit PCM. Some imported assets use
## QOA compression, while waveform regression tests and procedural fallbacks
## require an inspectable PCM buffer.
static func _load_raw_wav_asset(res_path: String, loop: bool = false) -> AudioStreamWAV:
	if not FileAccess.file_exists(res_path):
		return null
	var raw := FileAccess.get_file_as_bytes(res_path)
	if raw.size() < 44 or raw.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var offset := 12
	var sample_rate := 44100
	var channels := 1
	var bits_per_sample := 16
	var audio_format := 1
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
	if not has_fmt or pcm_data.is_empty() or audio_format != 1 or bits_per_sample != 16:
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = channels >= 2
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm_data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = maxi(1, pcm_data.size() / (2 * channels))
	return wav


static func _cached_asset(path: String, cache: Dictionary, key: String,
		loop: bool = false) -> AudioStreamWAV:
	if cache.has(key):
		return cache[key] as AudioStreamWAV
	if not SFX_PATHS.has(path):
		return null
	var wav := _load_wav_asset(String(SFX_PATHS[path]), loop)
	if wav != null:
		cache[key] = wav
	return wav


## Crisp UI feedback.  Unknown kinds simply return null so the caller can fall
## back to the legacy menu click without any hard failure.
static func ui_stream(kind: String) -> AudioStreamWAV:
	var key := kind.to_lower()
	match key:
		"click", "press", "select":
			key = "ui_click"
		"hover", "focus":
			key = "ui_hover"
		"toggle_on", "on", "enabled":
			key = "ui_toggle_on"
		"toggle_off", "off", "disabled":
			key = "ui_toggle_off"
		"back", "cancel":
			key = "ui_back"
		"confirm", "ok", "launch", "start":
			key = "ui_confirm"
		"error", "fail", "invalid":
			key = "ui_error"
	if not SFX_PATHS.has(key):
		return null
	return _cached_asset(key, _ui_streams, key)


static func race_stream(kind: String) -> AudioStreamWAV:
	var key := kind.to_lower()
	match key:
		"gate", "checkpoint", "lap":
			key = "gate_pass"
		"tick", "count", "countdown":
			key = "countdown_tick"
		"go", "start", "high":
			key = "countdown_go"
	if not SFX_PATHS.has(key):
		return null
	return _cached_asset(key, _race_streams, key)


static func rain_ambient_stream() -> AudioStreamWAV:
	if _rain_ambient_stream_cached != null:
		return _rain_ambient_stream_cached
	_rain_ambient_stream_cached = _load_wav_asset(
			String(SFX_PATHS["rain_ambient_loop"]), true)
	return _rain_ambient_stream_cached


## Small 2D feedback layers.  They are deliberately quiet and headless-safe so
## menus, tests and mobile builds never create rogue audio players.
static func _play_ui_sfx_2d(parent: Node, stream: AudioStreamWAV,
		bus: String, volume_db: float) -> void:
	if stream == null or DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.bus = bus
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


static func play_esc_arm(parent: Node) -> void:
	_play_ui_sfx_2d(parent, _cached_asset("esc_arm", _drone_sfx_streams, "esc_arm"),
			"Warning", -7.0)


static func play_esc_disarm(parent: Node) -> void:
	_play_ui_sfx_2d(parent, _cached_asset("esc_disarm", _drone_sfx_streams, "esc_disarm"),
			"Warning", -8.0)


static func play_mode_switch(parent: Node) -> void:
	_play_ui_sfx_2d(parent, _cached_asset("mode_switch", _drone_sfx_streams, "mode_switch"),
			"Engine", -8.0)


static func play_camera_switch(parent: Node) -> void:
	_play_ui_sfx_2d(parent, _cached_asset("camera_switch", _drone_sfx_streams, "camera_switch"),
			"Engine", -8.0)


static func play_ammo_refill(parent: Node, volume_db: float = -4.0) -> void:
	if _ammo_refill_stream_cached == null:
		_ammo_refill_stream_cached = _load_wav_asset(String(SFX_PATHS["ammo_refill"]))
	_play_ui_sfx_2d(parent, _ammo_refill_stream_cached, "Combat", volume_db)


static func _can_spawn_3d_voice(priority: bool = false) -> bool:
	if QualityManager.get_active_level() == QualityManager.Level.LOW \
			or OS.get_name() == "iOS" or OS.has_feature("mobile"):
		var cap := MAX_LOW_VOICES + (4 if priority else 0)
		return _active_3d_voices < cap
	return true


static func _on_3d_voice_exited() -> void:
	_active_3d_voices = maxi(_active_3d_voices - 1, 0)


static func _configure_3d_player(player: AudioStreamPlayer3D, volume_db: float,
		unit_size: float, max_distance: float, is_loop: bool = false) -> void:
	player.volume_db = volume_db
	player.unit_size = unit_size
	player.max_distance = max_distance
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.max_db = minf(volume_db + (2.0 if is_loop else 1.5), -0.5 if is_loop else 0.0)
	player.attenuation_filter_cutoff_hz = 12000.0
	player.attenuation_filter_db = -18.0


static func _track_3d_voice(player: AudioStreamPlayer3D) -> void:
	_active_3d_voices += 1
	player.tree_exiting.connect(_on_3d_voice_exited, CONNECT_ONE_SHOT)


static func boom_stream() -> AudioStreamWAV:
	if _boom_stream != null:
		return _boom_stream
	var wav := _load_wav_asset(BOOM_MAIN_PATH)
	if wav != null:
		_boom_stream = wav
		return _boom_stream
	var rate := 22050
	var length := 1.15
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 4.6)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.14)
		lp2 = lerpf(lp2, lp, 0.08)
		var thump: float = sin(TAU * 52.0 * t) * exp(-t * 7.0)
		var crack := 0.0
		if t < 0.06:
			crack = randf_range(-0.7, 0.7) * (1.0 - t / 0.06)
		var s: float = (lp2 * 2.6 + thump * 0.85 + crack) * env
		s = tanh(s * 1.15)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29000.0))
	_boom_stream = AudioStreamWAV.new()
	_boom_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_boom_stream.mix_rate = rate
	_boom_stream.stereo = false
	_boom_stream.data = data
	return _boom_stream


static func heavy_boom_stream() -> AudioStreamWAV:
	if _boom_heavy_stream != null:
		return _boom_heavy_stream
	var wav := _load_wav_asset(BOOM_HEAVY_PATH)
	if wav != null:
		_boom_heavy_stream = wav
		return _boom_heavy_stream
	_boom_heavy_stream = boom_stream()
	return _boom_heavy_stream


static func play_boom_2d(parent: Node, world_position: Vector3, heavy: bool = false,
		base_db: float = 5.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _last_boom_2d_ms < 90:
		return
	_last_boom_2d_ms = now
	var atten_db := 0.0
	var vp := parent.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and is_instance_valid(cam):
		var dist := cam.global_position.distance_to(world_position)
		if dist > 420.0:
			return
		atten_db = clampf(-dist * 0.032, -10.5, 0.0)
	var player := AudioStreamPlayer.new()
	player.stream = heavy_boom_stream() if heavy else boom_stream()
	player.pitch_scale = randf_range(0.95, 1.04)
	player.volume_db = clampf(base_db - 6.0 + atten_db, -30.0, -3.0)
	player.bus = &"Combat"
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


static func play_boom(parent: Node, world_position: Vector3, volume_db: float = 5.0,
		punch_2d: bool = false, heavy: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if _can_spawn_3d_voice(true):
		var player := AudioStreamPlayer3D.new()
		player.stream = heavy_boom_stream() if heavy else boom_stream()
		player.pitch_scale = randf_range(0.93, 1.07)
		player.bus = &"Combat"
		_configure_3d_player(player, volume_db, 55.0, 950.0, false)
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		_track_3d_voice(player)
		parent.add_child(player)
		player.global_position = world_position
		player.play()
		player.finished.connect(player.queue_free)
	if punch_2d:
		play_boom_2d(parent, world_position, heavy, volume_db)


## Short, dry AA cannon crack. Cached once and reused for every tracer.
static func shot_stream() -> AudioStreamWAV:
	if _shot_stream != null:
		return _shot_stream
	var wav := _cached_asset("aa_cannon", _weapon_sfx_streams, "aa_cannon")
	if wav != null:
		_shot_stream = wav
		return _shot_stream
	var rate := 22050
	var length := 0.17
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 24.0)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.32)
		var crack: float = lp * 1.5 + randf_range(-0.35, 0.35)
		var thump: float = sin(TAU * 95.0 * t) * exp(-t * 28.0)
		var s: float = clampf((crack + thump * 0.7) * env, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	_shot_stream = AudioStreamWAV.new()
	_shot_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_shot_stream.mix_rate = rate
	_shot_stream.stereo = false
	_shot_stream.data = data
	return _shot_stream


static func play_shot(parent: Node, world_position: Vector3, volume_db: float = -6.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if not _can_spawn_3d_voice(false):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = shot_stream()
	player.bus = "Combat"
	_configure_3d_player(player, volume_db, 14.0, 260.0, false)
	_track_3d_voice(player)
	parent.add_child(player)
	player.global_position = world_position
	player.play()
	player.finished.connect(player.queue_free)


## Short, sharp rifle crack for the enemy infantry.  Quieter and higher pitched
## than the AA cannon so a squad reads as small-arms fire.
static func rifle_stream() -> AudioStreamWAV:
	if _rifle_stream != null:
		return _rifle_stream
	var wav := _cached_asset("enemy_rifle_1", _combat_sfx_streams, "enemy_rifle_1")
	if wav != null:
		_rifle_stream = wav
		return _rifle_stream
	var rate := 22050
	var length := 0.26
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 38.0)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.55)
		lp2 = lerpf(lp2, lp, 0.10)
		var crack: float = lp * 1.8 + randf_range(-0.28, 0.28)
		var thump: float = sin(TAU * 145.0 * t) * exp(-t * 42.0)
		var s: float = (crack + thump * 0.45) * env
		# A short slap-back tail makes a lone rifle read across the valley
		# instead of sounding like a dry click.
		if t > 0.13:
			s += lp2 * exp(-(t - 0.13) * 9.0) * 0.32
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	_rifle_stream = AudioStreamWAV.new()
	_rifle_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_rifle_stream.mix_rate = rate
	_rifle_stream.stereo = false
	_rifle_stream.data = data
	return _rifle_stream


static func play_small_arm(parent: Node, world_position: Vector3, weapon: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	match weapon:
		"shotgun":
			_play_3d(parent, player_shotgun_stream(randi() % 2), world_position, -3.0, 16.0, 210.0, randf_range(0.94, 1.06))
		"sniper":
			_play_3d(parent, player_rifle_stream(randi() % 3), world_position, -2.5, 22.0, 360.0, randf_range(0.72, 0.78))
		"heavy":
			_play_3d(parent, player_mg_stream(randi() % 3), world_position, -6.5, 16.0, 280.0, randf_range(0.9, 1.0))
		_:
			play_rifle(parent, world_position)


static func play_rifle(parent: Node, world_position: Vector3, volume_db: float = -6.5) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if not _can_spawn_3d_voice(false):
		return
	var player := AudioStreamPlayer3D.new()
	# Three distinct weapon voices + a small pitch jitter stop a whole squad
	# from sounding like one sample repeated on a timer.
	player.stream = rifle_variant_stream(randi() % 3)
	player.pitch_scale = randf_range(0.93, 1.08)
	player.bus = "Combat"
	_configure_3d_player(player, volume_db, 14.0, 240.0, false)
	_track_3d_voice(player)
	parent.add_child(player)
	player.global_position = world_position
	player.play()
	player.finished.connect(player.queue_free)


# ---------------------------------------------------------------------------
#  Infantry detail: footsteps, reloads, suppressive bursts and squad barks.
#  Every stream is cached procedurally; the play helpers are headless-safe.
# ---------------------------------------------------------------------------
static var _footstep_variants := {}
static var _rifle_variants := {}
static var _callout_variants := {}
static var _reload_stream_cached: AudioStreamWAV = null
static var _mg_burst_stream_cached: AudioStreamWAV = null
static var _bullet_whiz_stream_cached: AudioStreamWAV = null
static var _infantry_hit_stream_cached: AudioStreamWAV = null


## 0 = gravel crunch, 1 = boot thump, 2 = dry grass / dirt scuff.
static func footstep_stream(variant: int = 0) -> AudioStreamWAV:
	var slot := clampi(variant, 0, 2)
	var recorded := _cached_asset("footstep_%d" % (slot + 1), _combat_sfx_streams,
			"footstep_%d" % (slot + 1))
	if recorded != null:
		return recorded
	if _footstep_variants.has(slot):
		return _footstep_variants[slot] as AudioStreamWAV
	var rate := 22050
	var length := 0.22 if slot == 2 else 0.16
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4200 + slot * 977
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * (30.0 if slot == 1 else 20.0))
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.34 if slot == 0 else 0.14)
		lp2 = lerpf(lp2, lp, 0.28)
		var s := 0.0
		match slot:
			0:  # sharp gravel crunch with discrete stone clicks (readable >250 Hz on phone speakers)
				s = lp * 0.90 + lp2 * 0.35 \
						+ rng.randf_range(-0.62, 0.62) * exp(-t * 48.0) \
						+ sin(TAU * 380.0 * t) * exp(-t * 44.0) * 0.25
			1:  # heavy boot impact + mid heel transient
				s = sin(TAU * 112.0 * t) * exp(-t * 30.0) * 0.85 \
						+ sin(TAU * 310.0 * t) * exp(-t * 46.0) * 0.34 + lp * 0.48
			2:  # dry grass / loose dirt scuff
				s = (lp2 - lp) * 2.1 + lp * 0.80 + sin(TAU * 460.0 * t) * exp(-t * 50.0) * 0.16
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 28000.0))
	var stream := _make_stream(rate, data, false)
	_footstep_variants[slot] = stream
	return stream


## Metallic magazine slap followed by a two-click bolt rack (~0.35 s).
static func reload_stream() -> AudioStreamWAV:
	if _reload_stream_cached != null:
		return _reload_stream_cached
	var wav := _cached_asset("weapon_reload", _weapon_sfx_streams, "weapon_reload")
	if wav != null:
		_reload_stream_cached = wav
		return _reload_stream_cached
	var rate := 22050
	var count := int(rate * 0.35)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33117
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		# Magazine snap.
		if t < 0.075:
			s += rng.randf_range(-1.0, 1.0) * exp(-t * 62.0) * 0.75
			s += sin(TAU * 630.0 * t) * exp(-t * 48.0) * 0.35
		# Bolt pulled back then driven home.
		if t >= 0.16 and t < 0.29:
			var dt := t - 0.16
			s += sin(TAU * (1500.0 - 850.0 * dt) * dt) * exp(-dt * 42.0) * 0.55
			s += rng.randf_range(-1.0, 1.0) * exp(-dt * 78.0) * 0.30
		if t >= 0.21 and t < 0.31:
			var dt2 := t - 0.21
			s += sin(TAU * 1980.0 * dt2) * exp(-dt2 * 55.0) * 0.38
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.20)
		s += lp * 0.10
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 27000.0))
	_reload_stream_cached = _make_stream(rate, data, false)
	return _reload_stream_cached


## Four rapid rounds with a short ringing tail (~0.42 s).
static func mg_burst_stream() -> AudioStreamWAV:
	if _mg_burst_stream_cached != null:
		return _mg_burst_stream_cached
	var rate := 22050
	var count := int(rate * 0.42)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51503
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		for k in range(4):
			var dt := t - 0.11 * float(k)
			if dt >= 0.0 and dt < 0.17:
				s += sin(TAU * (1180.0 - 460.0 * dt) * dt) * exp(-dt * 40.0) * 0.40
				s += rng.randf_range(-1.0, 1.0) * exp(-dt * 60.0) * 0.50
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.30)
		s += lp * 0.20 * exp(-t * 6.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29000.0))
	_mg_burst_stream_cached = _make_stream(rate, data, false)
	return _mg_burst_stream_cached


## 0 = sharp AK-74 crack, 1 = punchy AKM, 2 = suppressed / distant thud.
static func rifle_variant_stream(variant: int = 0) -> AudioStreamWAV:
	var slot := clampi(variant, 0, 2)
	if _rifle_variants.has(slot):
		return _rifle_variants[slot] as AudioStreamWAV
	if slot < 2:
		var recorded := _cached_asset("enemy_rifle_%d" % (slot + 1), _combat_sfx_streams,
				"enemy_rifle_%d" % (slot + 1))
		if recorded != null:
			_rifle_variants[slot] = recorded
			return recorded
	var rate := 22050
	var length := 0.30 if slot == 2 else 0.26
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + slot * 313
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var decay := 34.0 if slot == 2 else (38.0 if slot == 0 else 30.0)
		var env := exp(-t * decay)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.24 if slot == 2 else 0.55)
		lp2 = lerpf(lp2, lp, 0.12)
		var s := 0.0
		match slot:
			0:  # AK-74: bright, thin, sharp
				s = lp * 1.70 + n * 0.28 + sin(TAU * 165.0 * t) * exp(-t * 44.0) * 0.35
			1:  # AKM: heavier low-end punch
				s = lp * 1.25 + n * 0.20 + sin(TAU * 118.0 * t) * exp(-t * 30.0) * 0.85
			2:  # suppressed / far: dull thud, little high crack
				s = lp2 * 1.55 + sin(TAU * 74.0 * t) * exp(-t * 22.0) * 0.65
		if t > 0.11:
			s += lp2 * exp(-(t - 0.11) * 11.0) * 0.30
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 28500.0))
	var stream := _make_stream(rate, data, false)
	_rifle_variants[slot] = stream
	return stream


## Supersonic crack + descending zip as the round passes the listener (~0.16 s).
static func bullet_whiz_stream() -> AudioStreamWAV:
	if _bullet_whiz_stream_cached != null:
		return _bullet_whiz_stream_cached
	var wav := _cached_asset("bullet_whiz", _combat_sfx_streams, "bullet_whiz")
	if wav != null:
		_bullet_whiz_stream_cached = wav
		return _bullet_whiz_stream_cached
	var rate := 22050
	var count := int(rate * 0.16)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61133
	var lp := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var frac := t / 0.16
		var hz := 900.0 - 6600.0 * frac
		phase += TAU * maxf(hz, 120.0) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.45)
		var s := sin(phase) * 0.50 * exp(-t * 16.0)
		s += (n - lp) * 0.55 * exp(-t * 34.0)
		s += sin(TAU * 2100.0 * t) * exp(-t * 70.0) * 0.30
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29000.0))
	_bullet_whiz_stream_cached = _make_stream(rate, data, false)
	return _bullet_whiz_stream_cached


## Webbing / kevlar impact: muffled body thud plus a small metal click (~0.12 s).
static func infantry_hit_stream() -> AudioStreamWAV:
	if _infantry_hit_stream_cached != null:
		return _infantry_hit_stream_cached
	_infantry_hit_stream_cached = _load_wav_asset(String(SFX_PATHS["infantry_hit"]), false)
	if _infantry_hit_stream_cached != null:
		return _infantry_hit_stream_cached
	var rate := 22050
	var count := int(rate * 0.12)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.18)
		var s := sin(TAU * 132.0 * t) * exp(-t * 30.0) * 0.80
		s += lp * 0.65 * exp(-t * 38.0)
		if t < 0.025:
			s += n * exp(-t * 150.0) * 0.55
			s += sin(TAU * 720.0 * t) * exp(-t * 110.0) * 0.35
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 27500.0))
	_infantry_hit_stream_cached = _make_stream(rate, data, false)
	return _infantry_hit_stream_cached


## Three terse, non-verbal squad alerts: squelch + clipped formant barks.
static func infantry_callout_stream(variant: int = 0) -> AudioStreamWAV:
	var slot := clampi(variant, 0, 2)
	if _callout_variants.has(slot):
		return _callout_variants[slot] as AudioStreamWAV
	var rate := 22050
	var count := int(rate * 0.26)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99100 + slot * 719
	var lp := 0.0
	var roots := [410.0, 540.0, 330.0]
	var formant := float(roots[slot])
	for i in range(count):
		var t := float(i) / float(rate)
		var env := sin(clampf(t / 0.26, 0.0, 1.0) * PI)
		# Gate into two short barks inside the 0.26 s window.
		var gate := 0.12 if fmod(t, 0.13) > 0.085 else 1.0
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var voice := sin(TAU * formant * t) * 0.55 \
				+ sin(TAU * formant * 2.4 * t) * 0.24 \
				+ sin(TAU * formant * 4.1 * t) * 0.11
		var s := (voice * 0.62 + (n - lp) * 0.40) * env * gate
		if t < 0.02:
			s += n * (1.0 - t / 0.02) * 0.45  # radio squelch onset
		if t > 0.22:
			s += n * ((t - 0.22) / 0.04) * 0.20  # release hiss
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 27000.0))
	var stream := _make_stream(rate, data, false)
	_callout_variants[slot] = stream
	return stream


static func play_reload(parent: Node, world_position: Vector3,
		volume_db: float = -10.0) -> void:
	_play_3d(parent, reload_stream(), world_position, volume_db,
			4.5, 85.0, randf_range(0.95, 1.05))


static func play_mg_burst(parent: Node, world_position: Vector3,
		volume_db: float = -5.5) -> void:
	_play_3d(parent, mg_burst_stream(), world_position, volume_db,
			16.0, 260.0, randf_range(0.93, 1.07))


static func play_bullet_whiz(parent: Node, world_position: Vector3,
		volume_db: float = -7.0) -> void:
	_play_3d(parent, bullet_whiz_stream(), world_position, volume_db,
			4.0, 75.0, randf_range(0.92, 1.10))


static func play_infantry_hit(parent: Node, world_position: Vector3,
		volume_db: float = -3.0) -> void:
	_play_3d(parent, infantry_hit_stream(), world_position, volume_db,
			18.0, 280.0, randf_range(0.94, 1.06))


## `variant < 0` picks a random voice; callers may request a specific one.
static func play_infantry_callout(parent: Node, world_position: Vector3,
		volume_db: float = -9.0, variant: int = -1) -> void:
	var slot := randi() % 3 if variant < 0 else clampi(variant, 0, 2)
	_play_3d(parent, infantry_callout_stream(slot), world_position, volume_db,
			8.0, 150.0, randf_range(0.94, 1.06))


# ---------------------------------------------------------------------------
#  Heavy weapons, tracks, burning wrecks and distant artillery
# ---------------------------------------------------------------------------
static var _cannon_stream: AudioStreamWAV = null
static var _autocannon_stream: AudioStreamWAV = null
static var _track_stream: AudioStreamWAV = null
static var _fire_stream: AudioStreamWAV = null
static var _artillery_stream: AudioStreamWAV = null
static var _servo_stream: AudioStreamWAV = null


## 125 mm MBT cannon: dedicated deep thump + metallic breech punch & midrange roar
## (>250 Hz content ensures punchy delivery on iPhone speakers).
static func cannon_stream() -> AudioStreamWAV:
	if _cannon_stream != null:
		return _cannon_stream
	_cannon_stream = _load_wav_asset(String(SFX_PATHS["tank_cannon"]), false)
	if _cannon_stream != null:
		return _cannon_stream
	var rate := 22050
	var count := int(rate * 1.15)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12542
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 2.8)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.28)
		lp2 = lerpf(lp2, lp, 0.07)
		var thump: float = sin(TAU * (46.0 + 38.0 * exp(-t * 20.0)) * t) * exp(-t * 4.5) * 0.90
		var mid_punch: float = sin(TAU * 285.0 * t) * exp(-t * 16.0) * 0.42 \
				+ sin(TAU * 620.0 * t) * exp(-t * 26.0) * 0.26
		var crack: float = noise * exp(-t * 32.0) * 0.65
		var blast: float = (lp * 0.95 + lp2 * 1.65)
		var s: float = tanh((thump + mid_punch + crack + blast) * env * 1.15)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30500.0))
	_cannon_stream = _make_stream(rate, data, false)
	return _cannon_stream


static var _rocket_launch_stream: AudioStreamWAV = null
static var _heli_fall_stream: AudioStreamWAV = null


static func rocket_launch_stream() -> AudioStreamWAV:
	if _rocket_launch_stream != null:
		return _rocket_launch_stream
	_rocket_launch_stream = _load_wav_asset(String(SFX_PATHS["weapon_rocket"]), false)
	if _rocket_launch_stream != null:
		return _rocket_launch_stream
	var rate := 22050
	var dur := 1.05
	var count := int(float(rate) * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88210
	var lp := 0.0
	var hp_prev := 0.0
	var hp_in := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var hp := 0.84 * (hp_prev + n - hp_in)
		hp_prev = hp
		hp_in = n
		var env := minf(t / 0.025, 1.0) * exp(-maxf(t - 0.06, 0.0) * 2.5)
		var pop := sin(TAU * 135.0 * t) * exp(-t * 28.0) * 0.65
		var whoosh := hp * 0.85 + lp * 0.90 + sin(TAU * 540.0 * t) * exp(-t * 6.0) * 0.16
		var s := tanh((pop + whoosh) * env * 1.25)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	_rocket_launch_stream = _make_stream(rate, data, false)
	return _rocket_launch_stream


static func play_rocket_launch(parent: Node, world_position: Vector3,
		volume_db: float = -2.0) -> void:
	_play_3d(parent, rocket_launch_stream(), world_position, volume_db,
			38.0, 820.0, randf_range(0.93, 1.08), "Combat", true)


static func heli_fall_stream() -> AudioStreamWAV:
	if _heli_fall_stream != null:
		return _heli_fall_stream
	_heli_fall_stream = _load_wav_asset(String(SFX_PATHS["heli_fall"]), false)
	if _heli_fall_stream != null:
		return _heli_fall_stream
	var rate := 22050
	var dur := 2.1
	var count := int(float(rate) * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 91920
	var lp := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var frac := t / dur
		var hz := lerpf(920.0, 185.0, frac)
		phase += TAU * hz / float(rate)
		var chop_hz := lerpf(11.0, 4.0, frac)
		var slap := 0.45 + 0.55 * pow(maxf(0.0, sin(TAU * chop_hz * t)), 2.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.25)
		var env := minf(t / 0.04, 1.0) * (1.0 - frac * 0.72)
		var s := (sin(phase) * 0.45 + sin(phase * 2.0) * 0.18 + lp * 0.65 * slap) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29000.0))
	_heli_fall_stream = _make_stream(rate, data, false)
	return _heli_fall_stream


static func play_heli_fall(parent: Node, world_position: Vector3,
		volume_db: float = -1.5) -> void:
	_play_3d(parent, heli_fall_stream(), world_position, volume_db,
			34.0, 620.0, randf_range(0.96, 1.04), "Combat", true)


## Autocannon / heavy machine gun: shorter and harder than the rifle, with a
## mechanical low thump so BMP/APC bursts read as cannon fire.
static func autocannon_stream() -> AudioStreamWAV:
	if _autocannon_stream != null:
		return _autocannon_stream
	var wav := _cached_asset("aa_cannon", _weapon_sfx_streams, "autocannon_aa")
	if wav != null:
		_autocannon_stream = wav
		return _autocannon_stream
	var rate := 22050
	var count := int(rate * 0.16)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 20.0)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.38)
		var crack: float = lp * 1.5 + randf_range(-0.3, 0.3)
		var thump: float = sin(TAU * 78.0 * t) * exp(-t * 26.0) * 0.9
		var s: float = (crack + thump) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	_autocannon_stream = _make_stream(rate, data, false)
	return _autocannon_stream


## Track clatter: 9 clanks per second plus a low rumble, looped seamlessly.
## Played as a second layer whose volume/pitch follows the vehicle speed.
static func track_clatter_stream() -> AudioStreamWAV:
	if _track_stream != null:
		return _track_stream
	var wav := _load_wav_asset(String(SFX_PATHS["track_clatter_loop"]), true)
	if wav != null:
		_track_stream = wav
		return _track_stream
	var rate := 22050
	var count := rate
	var values := PackedFloat32Array()
	values.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.18)
		# Rhythmic track pin impacts at ~14 Hz with metallic ringing
		var pin_cycle := fmod(t * 14.0, 1.0)
		var pin_click := exp(-pin_cycle * 24.0) * sin(TAU * 440.0 * t) * 0.42
		# Low diesel track guide rumble + road wheel squeak
		var s := sin(TAU * 38.0 * t) * 0.28 + sin(TAU * 76.0 * t) * 0.16
		s += sin(TAU * 1150.0 * t) * 0.07 * (sin(TAU * 3.5 * t) * 0.5 + 0.5)
		s += lp * 0.22 + pin_click
		values[i] = clampf(s * 0.95, -1.0, 1.0)
	_track_stream = _finalise_loop(values, rate)
	return _track_stream


## Burning wreck: filtered roar with random pops; looped for the fire lifetime.
static func fire_stream() -> AudioStreamWAV:
	if _fire_stream != null:
		return _fire_stream
	var wav := _load_wav_asset(String(SFX_PATHS["fire_loop"]), true)
	if wav != null:
		_fire_stream = wav
		return _fire_stream
	var rate := 22050
	var count := int(rate * 2.0)
	var values := PackedFloat32Array()
	values.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.05)
		var s := lp * 1.5 + sin(TAU * 73.0 * t) * 0.05
		if randf() < 0.0025:
			s += randf_range(-0.8, 0.8)
		values[i] = clampf(s, -1.0, 1.0)
	_fire_stream = _finalise_loop(values, rate)
	return _fire_stream


## Distant artillery rumble: a long, low boom with no muzzle crack.
static func artillery_stream() -> AudioStreamWAV:
	if _artillery_stream != null:
		return _artillery_stream
	_artillery_stream = _load_wav_asset(String(SFX_PATHS["artillery_distant"]), false)
	if _artillery_stream != null:
		return _artillery_stream
	var rate := 22050
	var count := int(rate * 2.6)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 1.25)
		var noise := randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.07)
		lp2 = lerpf(lp2, lp, 0.03)
		var thump: float = sin(TAU * 33.0 * t) * exp(-t * 1.8) * 0.8
		var s: float = (thump + lp2 * 2.4) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	_artillery_stream = _make_stream(rate, data, false)
	return _artillery_stream


static func _play_3d(parent: Node, stream: AudioStream, world_position: Vector3,
		volume_db: float, unit_size: float, max_distance: float,
		pitch: float = 1.0, bus: String = "Combat", priority: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if not _can_spawn_3d_voice(priority):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = bus
	player.pitch_scale = pitch
	_configure_3d_player(player, volume_db, unit_size, max_distance, false)
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	_track_3d_voice(player)
	parent.add_child(player)
	player.global_position = world_position
	player.play()
	if not (stream is AudioStreamWAV) \
			or (stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
		player.finished.connect(player.queue_free)


static func play_cannon(parent: Node, world_position: Vector3,
		volume_db: float = -4.0) -> void:
	_play_3d(parent, cannon_stream(), world_position, volume_db, 34.0, 900.0, 1.0, "Combat", true)


static func play_autocannon(parent: Node, world_position: Vector3,
		volume_db: float = -7.0) -> void:
	_play_3d(parent, autocannon_stream(), world_position, volume_db, 17.0, 420.0)


## Low, pitch-down exhaust pop for a truck/tank under load.
static func play_backfire(parent: Node, world_position: Vector3,
		volume_db: float = -16.0) -> void:
	_play_3d(parent, autocannon_stream(), world_position, volume_db, 12.0, 140.0, 0.62)


## Short electric motor whine for a tank/SAM turret traversing.
static func servo_stream() -> AudioStreamWAV:
	if _servo_stream != null:
		return _servo_stream
	var rate := 22050
	var count := int(rate * 0.34)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 7.0) * smoothstep(0.0, 0.02, t)
		var sweep: float = 520.0 - 230.0 * (t / 0.34)
		var s: float = (sin(TAU * sweep * t) * 0.34
				+ sin(TAU * sweep * 2.0 * t) * 0.11
				+ randf_range(-0.05, 0.05)) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	_servo_stream = _make_stream(rate, data, false)
	return _servo_stream


static func play_servo(parent: Node, world_position: Vector3,
		volume_db: float = -18.0) -> void:
	_play_3d(parent, servo_stream(), world_position, volume_db, 8.0, 110.0)


static func play_artillery(parent: Node, world_position: Vector3,
		volume_db: float = -10.0) -> void:
	_play_3d(parent, artillery_stream(), world_position, volume_db, 55.0, 1500.0)


# ---------------------------------------------------------------------------
#  Wheeled-vehicle detail: tire roll, air brakes, armor hits and cook-offs
# ---------------------------------------------------------------------------
static var _wheel_roll_cached: AudioStreamWAV = null
static var _air_brake_cached: AudioStreamWAV = null
static var _armor_hit_cache := {}
static var _cookoff_cached: AudioStreamWAV = null


## Seamless gravel/tire roll, pitched by vehicle speed in vehicle.gd.
static func wheel_roll_stream() -> AudioStreamWAV:
	if _wheel_roll_cached != null:
		return _wheel_roll_cached
	var rate := 22050
	var count := int(rate * 1.0)
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13801
	var lp := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.12)
		lp2 = lerpf(lp2, lp, 0.40)
		# Regular tread clumps over loose gravel plus a low rolling rumble.
		var tread := pow(maxf(0.0, sin(TAU * 17.0 * t)), 4.0)
		var s := lp2 * 1.45 + lp * 0.35 + sin(TAU * 48.0 * t) * 0.14
		s *= 0.82 + 0.18 * tread
		values[i] = clampf(s, -1.0, 1.0)
	_wheel_roll_cached = _finalise_loop(values, rate)
	return _wheel_roll_cached


## Pneumatic brake hiss with a short mechanical latch clank.
static func air_brake_stream() -> AudioStreamWAV:
	if _air_brake_cached != null:
		return _air_brake_cached
	var real_wav := _cached_asset("air_brake", _combat_sfx_streams, "air_brake")
	if real_wav != null:
		_air_brake_cached = real_wav
		return _air_brake_cached
	var rate := 22050
	var count := int(rate * 0.34)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 24601
	var hp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		hp = lerpf(hp, n, 0.55)
		var hiss := (n - hp) * 0.70 * exp(-t * 6.0) * smoothstep(0.0, 0.025, t)
		var clank := 0.0
		if t >= 0.03 and t < 0.11:
			clank = sin(TAU * 480.0 * (t - 0.03)) * exp(-(t - 0.03) * 48.0) * 0.45
		data.encode_s16(i * 2, int(clampf(hiss + clank, -1.0, 1.0) * 27000.0))
	_air_brake_cached = _make_stream(rate, data, false)
	return _air_brake_cached


## Metallic armor clang + spark crunch. Heavy armor gets a deeper ring.
static func armor_hit_stream(heavy: bool = true) -> AudioStreamWAV:
	var slot := 1 if heavy else 0
	if _armor_hit_cache.has(slot):
		return _armor_hit_cache[slot] as AudioStreamWAV
	var key := "armor_hit_heavy" if heavy else "armor_hit_light"
	var wav := _cached_asset(key, _combat_sfx_streams, key)
	if wav != null:
		_armor_hit_cache[slot] = wav
		return wav
	var rate := 22050
	var count := int(rate * 0.22)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 30601 + slot * 811
	var base := 390.0 if heavy else 720.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * (16.0 if heavy else 24.0))
		var ring := sin(TAU * base * t) * 0.55 \
				+ sin(TAU * base * 1.63 * t) * 0.30 \
				+ sin(TAU * base * 2.71 * t) * 0.15
		var crunch := rng.randf_range(-1.0, 1.0) * exp(-t * 70.0) * 0.65
		var s := (ring * env + crunch) * 0.9
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	var stream := _make_stream(rate, data, false)
	_armor_hit_cache[slot] = stream
	return stream


## Secondary ammo crackle after a vehicle is destroyed (~0.85 s).
static func cookoff_stream() -> AudioStreamWAV:
	if _cookoff_cached != null:
		return _cookoff_cached
	var wav := _cached_asset("cookoff", _combat_sfx_streams, "cookoff")
	if wav != null:
		_cookoff_cached = wav
		return _cookoff_cached
	var rate := 22050
	var count := int(rate * 0.85)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41411
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.16)
		var s := lp * 0.35 * exp(-t * 2.6)
		# Discrete rounds cooking off at irregular intervals.
		var phase := fmod(t, 0.115)
		if phase < 0.022 and rng.randf() < 0.22:
			s += n * exp(-phase * 95.0) * 0.85
			s += sin(TAU * 155.0 * phase) * exp(-phase * 70.0) * 0.40
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26500.0))
	_cookoff_cached = _make_stream(rate, data, false)
	return _cookoff_cached


static func play_air_brake(parent: Node, world_position: Vector3,
		volume_db: float = -14.0) -> void:
	_play_3d(parent, air_brake_stream(), world_position, volume_db,
			8.0, 140.0, randf_range(0.95, 1.05))


static func play_armor_hit(parent: Node, world_position: Vector3,
		heavy: bool = true, volume_db: float = -3.0) -> void:
	_play_3d(parent, armor_hit_stream(heavy), world_position, volume_db,
			28.0, 450.0, randf_range(0.94, 1.06))


static func play_cookoff(parent: Node, world_position: Vector3,
		volume_db: float = -6.0) -> void:
	_play_3d(parent, cookoff_stream(), world_position, volume_db,
			12.0, 220.0, randf_range(0.92, 1.08))


## Starts a burning-wreck loop and schedules a few secondary pops.  The player
## frees itself after `duration`.
static func start_burning(parent: Node, world_position: Vector3,
		duration: float = 26.0) -> void:
	if DisplayServer.get_name() == "headless" or parent == null or not parent.is_inside_tree():
		return
	# Mission ambience owns the loop on the actual flame, including moving wrecks.
	# Keep the independent cook-off timer and legacy preview playback.
	var fire: Node3D
	var level := parent
	while level and not level.has_node("MapAmbiencePlayer"):
		level = level.get_parent()
	if level != null:
		if QualityManager.get_active_level() == QualityManager.Level.LOW:
			return
		fire = Node3D.new()
		fire.name = "CookoffAnchor"
		parent.add_child(fire)
	else:
		if not _can_spawn_3d_voice(false):
			return
		var voice := AudioStreamPlayer3D.new()
		voice.stream = fire_stream()
		voice.bus = "Combat"
		_configure_3d_player(voice, -13.0, 11.0, 220.0, true)
		_track_3d_voice(voice)
		parent.add_child(voice)
		voice.global_position = world_position
		voice.play()
		fire = voice
	fire.global_position = world_position
	var timer := Timer.new()
	timer.wait_time = duration
	timer.one_shot = true
	fire.add_child(timer)
	timer.timeout.connect(fire.queue_free)
	timer.start()
	# Secondary ammunition pops at random moments (skipped on LOW voice budget).
	if QualityManager.get_active_level() != QualityManager.Level.LOW:
		var pop_timer := Timer.new()
		pop_timer.one_shot = true
		pop_timer.wait_time = randf_range(1.6, 4.2)
		fire.add_child(pop_timer)
		pop_timer.timeout.connect(func():
			if not is_instance_valid(fire) or not is_instance_valid(parent) or not parent.is_inside_tree():
				return
			play_autocannon(parent, world_position + Vector3(
					randf_range(-1.2, 1.2), randf_range(0.2, 1.2),
					randf_range(-1.2, 1.2)), -17.0)
			pop_timer.wait_time = randf_range(1.6, 4.2)
			pop_timer.start()
		)
		pop_timer.start()


static var _engine_stream: AudioStreamWAV = null
static var _wind_stream: AudioStreamWAV = null
static var _beeper_stream: AudioStreamWAV = null
static var _drop_stream: AudioStreamWAV = null
static var _music_stream: AudioStreamWAV = null
static var _combat_music: AudioStreamWAV = null
static var _soldier_death_stream: AudioStreamWAV = null
static var _drone_impact_stream: AudioStreamWAV = null
static var _fpv_stream: AudioStreamWAV = null
static var _tank_stream: AudioStreamWAV = null
static var _bmp_stream: AudioStreamWAV = null
static var _apc_stream: AudioStreamWAV = null
static var _truck_stream: AudioStreamWAV = null
static var _heli_stream: AudioStreamWAV = null
static var _shahed_stream: AudioStreamWAV = null
static var _motor_streams := {}
static var _motor_streams_clean := {}
static var _propwash_stream: AudioStreamWAV = null
static var _sam_stream: AudioStreamWAV = null
static var _cruise_missile_stream: AudioStreamWAV = null
static var _recon_uav_stream: AudioStreamWAV = null


static func _make_stream(rate: int, samples: PackedByteArray,
		loop: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = samples
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size() / 2
	return stream


static func engine_stream() -> AudioStreamWAV:
	if _engine_stream != null:
		return _engine_stream
	var rate := 22050
	var count := int(rate * 0.35)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var s := sin(TAU * 88.0 * t) * 0.5 + sin(TAU * 176.0 * t) * 0.22 \
			+ sin(TAU * 44.0 * t) * 0.2
		s += randf_range(-0.06, 0.06)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	_engine_stream = _make_stream(rate, data, true)
	return _engine_stream


static var _thunder_stream: AudioStreamWAV = null


## Heavy diesel for MBT: 44 Hz fundamental + rich midrange harmonics (>250 Hz) + turbo hum.
static func tank_engine_stream() -> AudioStreamWAV:
	if _tank_stream != null:
		return _tank_stream
	_tank_stream = _load_wav_asset(String(SFX_PATHS["engine_diesel_loop"]), true)
	if _tank_stream == null:
		_tank_stream = _engine_loop(22050, 1.0, 44.0, 8, 0.24, 580.0, 0.08, 7.0, 0.24)
	return _tank_stream


## BMP IFV: brisk, punchier tracked diesel (distinct from MBT, no shared asset overlap).
static func bmp_engine_stream() -> AudioStreamWAV:
	if _bmp_stream != null:
		return _bmp_stream
	_bmp_stream = _engine_loop(22050, 1.0, 66.0, 8, 0.20, 760.0, 0.095, 9.0, 0.20)
	return _bmp_stream


## Wheeled APC: smooth 8x8 diesel with transfer-case whine (~510 Hz).
static func apc_engine_stream() -> AudioStreamWAV:
	if _apc_stream != null:
		return _apc_stream
	_apc_stream = _engine_loop(22050, 1.0, 84.0, 6, 0.16, 510.0, 0.075, 4.0, 0.08)
	return _apc_stream


## Utility / MLRS truck: higher-RPM valvetrain chatter & gearbox tone.
static func truck_engine_stream() -> AudioStreamWAV:
	if _truck_stream != null:
		return _truck_stream
	_truck_stream = _load_wav_asset(String(SFX_PATHS["engine_truck_loop"]), true)
	if _truck_stream == null:
		_truck_stream = _engine_loop(22050, 1.0, 98.0, 6, 0.15, 980.0, 0.06, 12.0, 0.16)
	return _truck_stream


## SAM Launcher: generator APU hum + radar/servo tracking tone (>320 Hz).
static func sam_engine_stream() -> AudioStreamWAV:
	if _sam_stream != null:
		return _sam_stream
	_sam_stream = _engine_loop(22050, 1.0, 110.0, 5, 0.14, 1180.0, 0.11, 2.0, 0.18)
	return _sam_stream


## Cruise Missile: clean high-thrust turbojet whine & afterburner exhaust (>480 Hz).
static func cruise_missile_stream() -> AudioStreamWAV:
	if _cruise_missile_stream != null:
		return _cruise_missile_stream
	var rate := 22050
	var fade := mini(int(rate * 0.05), rate / 6)
	var count := rate + fade
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 48024
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.24)
		var s := sin(TAU * 480.0 * t) * 0.22 + sin(TAU * 960.0 * t) * 0.18 \
				+ sin(TAU * 1920.0 * t) * 0.12 + (n * 0.28 + lp * 0.36)
		values[i] = clampf(s, -1.0, 1.0)
	_cruise_missile_stream = _finalise_loop(values, rate)
	return _cruise_missile_stream


## Recon UAV: high-revving two-stroke pusher + aerodynamic airframe whistle.
static func recon_uav_stream() -> AudioStreamWAV:
	if _recon_uav_stream != null:
		return _recon_uav_stream
	_recon_uav_stream = _engine_loop(22050, 1.0, 168.0, 5, 0.14, 672.0, 0.12, 16.0, 0.14)
	return _recon_uav_stream


## Helicopter: 13 Hz blade-slap air bursts + 312/624 Hz gearbox & turbine whine
## tuned with rich >250 Hz energy so iPhone speakers project it clearly.
static func heli_rotor_stream() -> AudioStreamWAV:
	if _heli_stream != null:
		return _heli_stream
	_heli_stream = _load_wav_asset(String(SFX_PATHS["heli_rotor_loop"]), true)
	if _heli_stream != null:
		return _heli_stream
	var rate := 22050
	var fade := mini(int(rate * 0.05), rate / 6)
	var count := rate + fade
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13312
	var lp := 0.0
	var hp_in := 0.0
	var hp_prev := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.24)
		var hp := 0.80 * (hp_prev + n - hp_in)
		hp_prev = hp
		hp_in = n
		var slap: float = pow(maxf(0.0, sin(TAU * 13.0 * t)), 3.2)
		var mid_slap := (sin(TAU * 260.0 * t) * 0.28 + sin(TAU * 416.0 * t) * 0.20 + hp * 0.42) * slap
		var wash := lp * (0.24 + 0.65 * slap)
		var turbine := sin(TAU * 312.0 * t) * 0.14 + sin(TAU * 624.0 * t) * 0.12 + sin(TAU * 1248.0 * t) * 0.075
		var sub := sin(TAU * 52.0 * t) * 0.15 + sin(TAU * 104.0 * t) * 0.12
		var s := wash + mid_slap + turbine + sub
		values[i] = clampf(s * 0.86, -1.0, 1.0)
	_heli_stream = _finalise_loop(values, rate)
	return _heli_stream


## Strike delta UAV: noisy 2-stroke pusher drone buzz + high-harmonic exhaust.
static func shahed_engine_stream() -> AudioStreamWAV:
	if _shahed_stream != null:
		return _shahed_stream
	_shahed_stream = _load_wav_asset(String(SFX_PATHS["shahed_engine_loop"]), true)
	if _shahed_stream != null:
		return _shahed_stream
	var rate := 22050
	var fade := mini(int(rate * 0.05), rate / 6)
	var count := rate + fade
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11214
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.24)
		var s := sin(TAU * 112.0 * t) * 0.24
		s += sin(TAU * 224.0 * t) * 0.22
		s += sin(TAU * 336.0 * t) * 0.17
		s += sin(TAU * 448.0 * t) * 0.12
		s += sin(TAU * 672.0 * t) * 0.08
		s += lp * 0.20
		s *= 0.80 + 0.20 * sin(TAU * 14.0 * t)
		values[i] = clampf(s, -1.0, 1.0)
	_shahed_stream = _finalise_loop(values, rate)
	return _shahed_stream


## Large enemy FPV kamikaze drones: two distinct electric props + airframe hum.
## Cached per model id; identical to the other combat streams (no audio assets).
static func kamikaze_engine_stream(variant: int = 0) -> AudioStreamWAV:
	var wav := _load_wav_asset(String(SFX_PATHS["kamikaze_engine_loop"]), true)
	if wav != null:
		return wav
	if _kamikaze_engines.has(variant):
		return _kamikaze_engines[variant] as AudioStreamWAV
	var base := 148.0 if variant == 0 else 116.0
	var whine := 940.0 if variant == 0 else 720.0
	var stream := _engine_loop(22050, 1.0, base, 8, 0.10, whine, 0.055, 22.0, 0.22)
	_kamikaze_engines[variant] = stream
	return stream


## Two short rising tones: proximity warning while the drone lines up a dive.
static func kamikaze_warning_stream() -> AudioStreamWAV:
	if _kamikaze_warning_stream != null:
		return _kamikaze_warning_stream
	var real_wav := _cached_asset("kamikaze_warning", _combat_sfx_streams, "kamikaze_warning")
	if real_wav != null:
		_kamikaze_warning_stream = real_wav
		return _kamikaze_warning_stream
	var rate := 22050
	var count := int(rate * 0.55)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var hz := 620.0 if t < 0.22 else 930.0
		var env := sin(clampf(fmod(t, 0.22) / 0.22, 0.0, 1.0) * PI) * 0.45
		data.encode_s16(i * 2, int(clampf(sin(TAU * hz * t) * env, -1.0, 1.0) * 24000.0))
	_kamikaze_warning_stream = _make_stream(rate, data, false)
	return _kamikaze_warning_stream


## Falling/whistling airframe after a kill — descending pitch, no loop.
static func kamikaze_fall_stream() -> AudioStreamWAV:
	if _kamikaze_fall_stream != null:
		return _kamikaze_fall_stream
	var real_wav := _cached_asset("kamikaze_fall", _combat_sfx_streams, "kamikaze_fall")
	if real_wav != null:
		_kamikaze_fall_stream = real_wav
		return _kamikaze_fall_stream
	var rate := 22050
	var count := int(rate * 1.2)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var k := float(i) / float(count)
		var hz := lerpf(1250.0, 180.0, k)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.18)
		var env := (1.0 - k) * 0.42
		var s := (sin(TAU * hz * t) * 0.7 + lp * 0.3) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 22000.0))
	_kamikaze_fall_stream = _make_stream(rate, data, false)
	return _kamikaze_fall_stream


static func play_kamikaze_warning(parent: Node, world_position: Vector3,
		volume_db: float = -6.0) -> void:
	_play_3d(parent, kamikaze_warning_stream(), world_position, volume_db,
			18.0, 260.0, 1.0, "Warning", true)


static func play_kamikaze_fall(parent: Node, world_position: Vector3,
		volume_db: float = -8.0) -> void:
	_play_3d(parent, kamikaze_fall_stream(), world_position, volume_db,
			20.0, 320.0, 1.0, "Combat")


## Shared diesel synthesiser: a harmonic stack plus filtered noise and an
## optional turbo whine. Frequencies are whole numbers so the 1 s loop is
## musically seamless; a short crossfade hides the noise seam.
static func _engine_loop(rate: int, length: float, base: float, harmonics: int,
		noise_mix: float, whine_hz: float, whine_mix: float,
		pulse_hz: float, pulse_mix: float) -> AudioStreamWAV:
	var fade := mini(int(rate * 0.05), int(rate * length) / 6)
	var count := int(rate * length) + fade
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base * 100.0) + int(whistle_or_zero(whine_hz)) * 17 + harmonics * 41
	var lp := 0.0
	var base_w := roundf(base)
	var whine_w := roundf(whine_hz)
	var pulse_w := roundf(pulse_hz)
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		for h in range(1, harmonics + 1):
			var w := 0.55 / pow(float(h), 0.82)
			s += sin(TAU * base_w * float(h) * t) * w
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		s += lp * noise_mix
		if whine_w > 0.0:
			s += sin(TAU * whine_w * t) * whine_mix
		if pulse_w > 0.0:
			var p_mix := minf(pulse_mix, 0.26)
			s *= 1.0 - p_mix * 0.5 + p_mix * 0.5 * sin(TAU * pulse_w * t)
		values[i] = clampf(s * 0.78, -1.0, 1.0)
	return _finalise_loop(values, rate)


static func whistle_or_zero(v: float) -> float:
	return v if v > 0.0 else 0.0


static func _finalise_loop(values: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var count := values.size()
	var fade := mini(int(rate * 0.05), count / 6)
	var out_count := count - fade
	for i in range(fade):
		var w := float(i) / float(maxi(fade, 1))
		values[i] = lerpf(values[out_count + i], values[i], w)
	var data := PackedByteArray()
	data.resize(out_count * 2)
	for i in range(out_count):
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 30000.0))
	return _make_stream(rate, data, true)


static func wind_stream() -> AudioStreamWAV:
	if _wind_stream != null:
		return _wind_stream
	_wind_stream = _load_wav_asset(String(SFX_PATHS["wind_loop"]), true)
	if _wind_stream != null:
		return _wind_stream
	var rate := 22050
	var count := int(rate * 1.1)
	var values := PackedFloat32Array()
	values.resize(count)
	var lp := 0.0
	for i in range(count):
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.04)
		values[i] = clampf(lp * 1.5, -1.0, 1.0)
	_wind_stream = _finalise_loop(values, rate)
	return _wind_stream


## Classic two-beep low-voltage warning.  One 0.42 s buffer contains both
## pulses, so the OSD only has to call play() on the chosen cadence.
static func beeper_stream() -> AudioStreamWAV:
	if _beeper_stream != null:
		return _beeper_stream
	var rate := 22050
	var count := int(rate * 0.42)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		var t := float(i) / float(rate)
		var beep := 0.0
		if t < 0.09:
			beep = t / 0.09
		elif t >= 0.15 and t < 0.24:
			beep = (t - 0.15) / 0.09
		var env := clampf(sin(beep * PI), 0.0, 1.0) if beep > 0.0 else 0.0
		var s := (sin(TAU * 2600.0 * t) + sin(TAU * 5200.0 * t) * 0.25) * env * 0.55
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	_beeper_stream = _make_stream(rate, data, false)
	return _beeper_stream


static var _alert_streams := {}
static var _ew_crackle_stream: AudioStreamWAV = null


## Short cockpit alert tones.  Keeping them synthesised avoids shipping voice
## assets and lets the warning bus duck the engine/wind bed cleanly.
static func alert_stream(kind: String) -> AudioStreamWAV:
	if _alert_streams.has(kind):
		return _alert_streams[kind] as AudioStreamWAV
	# Recorded alerts keep their distinct meanings: lock = SAM, danger =
	# kamikaze/critical link, destroy = kill/EW exit, victory = success.
	var recorded_key := ""
	match kind:
		"sam_lock", "lock":
			recorded_key = "alert_lock"
		"kamikaze", "lq_critical", "ew_enter", "incoming", "critical":
			recorded_key = "alert_danger"
		"target_destroy", "ew_exit", "destroy", "kill":
			recorded_key = "alert_destroy"
		"victory", "win", "mission_complete", "success":
			recorded_key = "alert_victory"
	if not recorded_key.is_empty():
		var recorded := _cached_asset(recorded_key, _combat_sfx_streams, recorded_key)
		if recorded != null:
			_alert_streams[kind] = recorded
			return recorded
	var rate := 22050
	var length := 0.45
	match kind:
		"ew_enter":
			length = 0.50
		"ew_exit":
			length = 0.36
		"lq_critical":
			length = 0.55
		"sam_lock":
			length = 0.40
		"kamikaze":
			length = 0.44
		"incoming":
			length = 0.16
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := 1.0
		var s := 0.0
		match kind:
			"ew_enter":
				if t < 0.16:
					env = sin(clampf(t / 0.16, 0.0, 1.0) * PI)
				elif t >= 0.26 and t < 0.46:
					env = sin(clampf((t - 0.26) / 0.20, 0.0, 1.0) * PI)
				else:
					env = 0.0
				s = (sin(TAU * 180.0 * t) + sin(TAU * 360.0 * t) * 0.45) * env * 0.5
			"ew_exit":
				env = sin(clampf(t / length, 0.0, 1.0) * PI)
				s = sin(TAU * (520.0 + 900.0 * (t / length)) * t) * env * 0.45
			"lq_critical":
				var gate := 1.0 if fmod(t, 0.18) < 0.10 else 0.0
				s = (sin(TAU * 1250.0 * t) * 0.5 + rng.randf_range(-0.35, 0.35)) * gate * 0.62
			"sam_lock":
				env = exp(-t * 9.0)
				s = sin(TAU * (1500.0 - 600.0 * t / length) * t) * env * 0.55
			"kamikaze":
				env = 1.0 if (t < 0.08 or (t >= 0.16 and t < 0.24) or (t >= 0.30 and t < 0.38)) else 0.0
				s = (sin(TAU * 920.0 * t) + sin(TAU * 1840.0 * t) * 0.3) * env * 0.45
			"incoming":
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.55)
				env = exp(-t * 24.0)
				s = (rng.randf_range(-1.0, 1.0) - lp) * env * 0.55
			_:
				env = sin(clampf(t / length, 0.0, 1.0) * PI)
				s = sin(TAU * 880.0 * t) * env * 0.4
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var stream := _make_stream(rate, data, false)
	_alert_streams[kind] = stream
	return stream


## Looping REB crackle: filtered static with occasional pops.  This is the
## audio counterpart to the analog video interference.
static func ew_crackle_stream() -> AudioStreamWAV:
	if _ew_crackle_stream != null:
		return _ew_crackle_stream
	var recorded := _load_wav_asset(String(SFX_PATHS["ew_static_loop"]), true)
	if recorded != null:
		_ew_crackle_stream = recorded
		return _ew_crackle_stream
	var rate := 22050
	var count := int(rate * 1.4)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var lp := 0.0
	for i in range(count):
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12)
		var pop := 0.0
		if rng.randf() < 0.004:
			pop = rng.randf_range(-0.8, 0.8)
		var s := (lp - rng.randf_range(-1.0, 1.0) * 0.35) * 0.55 + pop
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 26000.0))
	_ew_crackle_stream = _make_stream(rate, data, true)
	return _ew_crackle_stream


static func play_alert_3d(parent: Node, world_position: Vector3, kind: String,
		volume_db: float = -8.0, unit_size: float = 22.0,
		max_distance: float = 650.0) -> void:
	_play_3d(parent, alert_stream(kind), world_position, volume_db,
			unit_size, max_distance, 1.0, "Warning", true)


static func drop_stream() -> AudioStreamWAV:
	if _drop_stream != null:
		return _drop_stream
	var recorded := _cached_asset("payload_drop", _weapon_sfx_streams, "payload_drop")
	if recorded != null:
		_drop_stream = recorded
		return _drop_stream
	var rate := 22050
	var count := int(rate * 0.5)
	var data := PackedByteArray()
	data.resize(count * 2)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env: float = exp(-t * 5.0)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.25)
		var tone: float = sin(TAU * (300.0 - 200.0 * t) * t) * 0.3
		var s: float = (lp * 1.6 + tone) * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 24000.0))
	_drop_stream = _make_stream(rate, data, false)
	return _drop_stream


static func music_stream() -> AudioStreamWAV:
	if _music_stream != null:
		return _music_stream
	var rate := 22050
	var notes := [220.0, 277.0, 330.0, 277.0, 220.0, 330.0, 440.0, 330.0]
	var total := int(rate * 0.32 * notes.size())
	var data := PackedByteArray()
	data.resize(total * 2)
	for n in range(notes.size()):
		var start := int(rate * 0.32 * n)
		var span := int(rate * 0.32)
		for i in range(span):
			var t := float(i) / float(rate)
			var env: float = exp(-t * 6.0)
			var s := sin(TAU * notes[n] * t) * 0.35
			s += sin(TAU * notes[n] * 2.0 * t) * 0.12
			var idx := start + i
			if idx < total:
				data.encode_s16(idx * 2, int(clampf(s, -1.0, 1.0) * env * 22000.0))
	_music_stream = _make_stream(rate, data, true)
	return _music_stream


## Long-form combat ambience: low drone and a slow minor pad.
## 24 s seamless loop, generated once and cached.
static func combat_music_stream() -> AudioStreamWAV:
	if _combat_music != null:
		return _combat_music
	var rate := 22050
	var length := 24.0
	var total := int(rate * length)
	var data := PackedByteArray()
	data.resize(total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261105
	var roots := [110.0, 98.0, 87.31, 98.0]
	for i in range(total):
		var t := float(i) / float(rate)
		var s := sin(TAU * 55.0 * t) * 0.12
		var bar := int(t / 6.0) % roots.size()
		var next_bar := (bar + 1) % roots.size()
		var local_t := fmod(t, 6.0)
		var xf := clampf((local_t - 4.8) / 1.2, 0.0, 1.0)
		var chord := float(roots[bar])
		var next_chord := float(roots[next_bar])
		var chord_amp := 1.0 - xf
		var next_amp := xf
		# Keep absolute oscillator phase while crossfading amplitudes. The
		# incoming chord is already present throughout the fade, so both the
		# waveform value and its derivative remain continuous at bar edges.
		s += (sin(TAU * chord * t) * 0.05
				+ sin(TAU * chord * 1.5 * t) * 0.03
				+ sin(TAU * chord * 2.0 * t) * 0.02) * chord_amp
		s += (sin(TAU * next_chord * t) * 0.05
				+ sin(TAU * next_chord * 1.5 * t) * 0.03
				+ sin(TAU * next_chord * 2.0 * t) * 0.02) * next_amp
		s += rng.randf_range(-1.0, 1.0) * 0.005
		var edge := minf(1.0, minf(t, length - t) / 1.5)
		data.encode_s16(i * 2, int(clampf(s * edge, -1.0, 1.0) * 22000.0))
	_combat_music = _make_stream(rate, data, true)
	return _combat_music


## Short shout + body-fall thud when an infantryman is killed.
static func soldier_death_stream() -> AudioStreamWAV:
	if _soldier_death_stream != null:
		return _soldier_death_stream
	_soldier_death_stream = _load_wav_asset(String(SFX_PATHS["soldier_death"]), false)
	if _soldier_death_stream != null:
		return _soldier_death_stream
	var rate := 22050
	var length := 0.75
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * 4.2)
		var f := 175.0 - 55.0 * t
		var s := sin(TAU * f * t) * 0.32 + sin(TAU * f * 2.0 * t) * 0.10
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.20)
		s += lp * 0.30 * exp(-t * 10.0)
		if t > 0.34:
			var tt := t - 0.34
			s += sin(TAU * 52.0 * tt) * exp(-tt * 20.0) * 0.55
			s += rng.randf_range(-1.0, 1.0) * exp(-tt * 30.0) * 0.18
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 22000.0))
	_soldier_death_stream = _make_stream(rate, data, false)
	return _soldier_death_stream


## Carbon frame + ground impact for a crashing drone.
static func drone_impact_stream() -> AudioStreamWAV:
	if _drone_impact_stream != null:
		return _drone_impact_stream
	var wav := _cached_asset("drone_crash", _drone_sfx_streams, "drone_crash")
	if wav != null:
		_drone_impact_stream = wav
		return _drone_impact_stream
	var rate := 22050
	var length := 0.9
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9911
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := exp(-t * 5.5)
		var s := sin(TAU * 62.0 * t) * exp(-t * 9.0) * 0.45
		s += sin(TAU * 34.0 * t) * exp(-t * 6.0) * 0.30
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.45)
		s += lp * exp(-t * 7.0) * 0.55
		# fractured blade / carbon snap
		if t < 0.08:
			s += rng.randf_range(-1.0, 1.0) * exp(-t * 60.0) * 0.9
		data.encode_s16(i * 2, int(clampf(s * env, -1.0, 1.0) * 24000.0))
	_drone_impact_stream = _make_stream(rate, data, false)
	return _drone_impact_stream


static func play_footstep(parent: Node, world_position: Vector3,
		volume_db: float = -12.0) -> void:
	_play_3d(parent, footstep_stream(randi() % 3), world_position, volume_db,
			4.5, 85.0, randf_range(0.92, 1.12))


static func play_soldier_death(parent: Node, world_position: Vector3,
		volume_db: float = -3.0) -> void:
	_play_3d(parent, soldier_death_stream(), world_position, volume_db,
			8.0, 145.0, randf_range(0.94, 1.06))


static func play_drone_impact(parent: Node, world_position: Vector3,
		volume_db: float = 0.0) -> void:
	_play_3d(parent, drone_impact_stream(), world_position, volume_db,
			1.3, 120.0, randf_range(0.9, 1.1), "Combat", true)


static func make_looping_player(stream: AudioStreamWAV, volume_db: float,
		unit_size: float, max_distance: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "Engine"
	_configure_3d_player(player, volume_db, unit_size, max_distance, true)
	return player


static func play_drop(parent: Node, world_position: Vector3, volume_db: float = -4.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if not _can_spawn_3d_voice(true):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = drop_stream()
	player.bus = "Combat"
	_configure_3d_player(player, volume_db, 10.0, 120.0, false)
	_track_3d_voice(player)
	parent.add_child(player)
	player.global_position = world_position
	player.play()
	player.finished.connect(player.queue_free)


## Recorded rotor bands: the FPV quadcopter recording packed by
## tools/pack_recorded_sfx.py into res://Assets/Audio/SFX/Propellers/looped.
## The eight bands form the RPM ladder 46 -> 176 Hz, one band per stage.
const ROTOR_LOOP_PATHS: Array[String] = [
	"res://Assets/Audio/SFX/Propellers/looped/idle_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor1_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor2_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor3_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor4_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor5_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor6_loop.wav",
	"res://Assets/Audio/SFX/Propellers/looped/motor7_loop.wav",
]
const ROTOR_BAND_BLADE_HZ: Array[float] = [
	46.0, 66.0, 86.0, 106.0, 126.0, 146.0, 166.0, 176.0,
]
## Mix level per band: hover stays quiet, the top band is the loudest stage.
const ROTOR_BAND_TARGET_RMS: Array[float] = [
	0.055, 0.065, 0.075, 0.085, 0.095, 0.105, 0.115, 0.125,
]
## Authored blade-pass frequency per motor kind, i.e. the numbers the
## procedural synthesiser used.  They drive band choice and pitch trim.
##   0  5" combat quad       1  VTOL twin-prop      2  naval USV waterjet
##   3  Leleka pusher        4  Chaklun jet         5  Baba Yaga hexacopter
##   6  GRIM-7 long range    7  GRIM-7M high KV     8  Strila-8 tri-blade
##   9  10" military lifter  10 Furia wing pusher  11 3" micro whoop
##   12 5" juicy freestyle   13 7" cinematic cruiser 14 Wraith 15 Komar  16 Shmel
const ROTOR_KIND_BLADE_HZ: Array[float] = [
	245.0, 134.0, 58.0, 94.0, 460.0, 64.0, 118.0,
	156.0, 128.0, 86.0, 116.0, 340.0, 215.0, 106.0,
	96.0, 355.0, 168.0,
]

## Drone / vessel motor sound.  The recorded rotor bands come first: a real
## quadcopter carries blade-pass, bearing whine and aerodynamic wash that the
## procedural synthesiser could only approximate.  A band is picked by nearest
## RPM and pitch-trimmed, then level-matched to its stage of the RPM ladder.
## Falls back to the procedural synthesiser when the WAVs are missing or the
## import is compressed (no inspectable PCM payload).
static func drone_motor_stream(kind: int = 0, with_propwash: bool = true) -> AudioStreamWAV:
	var cache := _motor_streams if with_propwash else _motor_streams_clean
	if cache.has(kind):
		return cache[kind] as AudioStreamWAV
	var recorded := _recorded_rotor_stream(kind, with_propwash)
	var stream: AudioStreamWAV = recorded if recorded != null \
			else _synth_drone_motor_stream(kind, with_propwash)
	cache[kind] = stream
	return stream


## Pre-authored seamless 16-bit mono 22.05 kHz WAV loops per airframe class
## (zero runtime GDScript PCM resampling -> instant first-launch load on iOS).
const ROTOR_CLASS_PATHS: Array[String] = [
	"res://Assets/Audio/SFX/Propellers/classes/fpv_5in.wav",        # 0  5" combat quad
	"res://Assets/Audio/SFX/Propellers/classes/vtol_wing_prop.wav", # 1  VTOL twin-prop
	"res://Assets/Audio/SFX/Propellers/classes/waterjet.wav",       # 2  naval USV waterjet
	"res://Assets/Audio/SFX/Propellers/classes/vtol_wing_prop.wav", # 3  Leleka pusher
	"res://Assets/Audio/SFX/Propellers/classes/jet_turbine.wav",    # 4  Chaklun / Vyhor jet
	"res://Assets/Audio/SFX/Propellers/classes/heavy_hex.wav",      # 5  Baba Yaga / Atlant-6 hex
	"res://Assets/Audio/SFX/Propellers/classes/tactical_7_10in.wav",# 6  GRIM-7 long range
	"res://Assets/Audio/SFX/Propellers/classes/tactical_7_10in.wav",# 7  GRIM-7M high KV
	"res://Assets/Audio/SFX/Propellers/classes/tactical_7_10in.wav",# 8  Strila-8 tri-blade
	"res://Assets/Audio/SFX/Propellers/classes/tactical_7_10in.wav",# 9  10" military lifter
	"res://Assets/Audio/SFX/Propellers/classes/vtol_wing_prop.wav", # 10 Furia wing pusher
	"res://Assets/Audio/SFX/Propellers/classes/micro_3in.wav",      # 11 3" micro whoop
	"res://Assets/Audio/SFX/Propellers/classes/fpv_5in.wav",        # 12 5" juicy freestyle
	"res://Assets/Audio/SFX/Propellers/classes/tactical_7_10in.wav",# 13 7" cinematic cruiser
	"res://Assets/Audio/SFX/Propellers/classes/vtol_wing_prop.wav", # 14 Wraith stealth wing
	"res://Assets/Audio/SFX/Propellers/classes/micro_3in.wav",      # 15 Komar 3" micro
	"res://Assets/Audio/SFX/Propellers/classes/fpv_5in.wav",        # 16 Shmel 5" fast quad
]

## One recorded class loop per airframe kind (instant load, no runtime PCM resampling).
static func _recorded_rotor_stream(kind: int, _with_propwash: bool = true) -> AudioStreamWAV:
	var clamped := clampi(kind, 0, ROTOR_CLASS_PATHS.size() - 1)
	var class_path := ROTOR_CLASS_PATHS[clamped]
	if ResourceLoader.exists(class_path):
		var direct := _load_wav_asset(class_path, true)
		if direct != null:
			direct.loop_mode = AudioStreamWAV.LOOP_FORWARD
			return direct
	return _recorded_rotor_stream_legacy(kind, _with_propwash)

static func _recorded_rotor_stream_legacy(kind: int, with_propwash: bool = true) -> AudioStreamWAV:
	var clamped := clampi(kind, 0, ROTOR_KIND_BLADE_HZ.size() - 1)
	var target := ROTOR_KIND_BLADE_HZ[clamped]
	var band := 0
	var best := absf(log(target / ROTOR_BAND_BLADE_HZ[0]))
	for i in range(1, ROTOR_BAND_BLADE_HZ.size()):
		var distance := absf(log(target / ROTOR_BAND_BLADE_HZ[i]))
		if distance < best:
			best = distance
			band = i
	var source := _load_wav_asset(ROTOR_LOOP_PATHS[band], false)
	if source == null or source.data.is_empty() \
			or source.format != AudioStreamWAV.FORMAT_16_BITS:
		return null
	# Pitch trim happens in the PCM domain: the blade-pass frequency sets the
	# note of the loop, so the recording is resampled rather than only retimed
	# at playback.  That also makes every kind's waveform genuinely distinct.
	var factor := clampf(target / ROTOR_BAND_BLADE_HZ[band], 0.55, 2.40)
	var stream := _resample_wav(source, factor)
	if stream == null:
		return null
	# A neighbouring band is mixed in at a kind-unique share, so fourteen drone
	# kinds never share one identical loop even when they share a band.
	var blend := (band + 1 + clamped % 3) % ROTOR_LOOP_PATHS.size()
	var blend_share := 0.22 + 0.06 * float((clamped + band) % 4)
	if blend != band:
		var neighbour := _load_raw_wav_asset(ROTOR_LOOP_PATHS[blend], false)
		if neighbour != null:
			_bend_into_band(stream, neighbour, blend_share)
	# Keep the recorded level ladder but clamp the trim: the quietest band sits
	# near the noise floor, and a full normalisation would just amplify hiss.
	var rms := _wav_payload_rms(stream.data)
	var want := ROTOR_BAND_TARGET_RMS[band]
	if not with_propwash:
		want *= 0.6
	if rms > 0.0001:
		_scale_wav_payload(stream, clampf(want / rms, 0.2, 4.0))
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = maxi(1, stream.data.size() / (4 if stream.stereo else 2))
	return stream


## Resamples a 16-bit PCM stream by `factor` (>1 pitches up and shortens it)
## with linear interpolation, keeping the source mix rate and channel layout.
static func _resample_wav(source: AudioStreamWAV, factor: float) -> AudioStreamWAV:
	if source == null or source.format != AudioStreamWAV.FORMAT_16_BITS:
		return null
	if factor <= 0.0:
		return null
	if is_equal_approx(factor, 1.0):
		return source.duplicate() as AudioStreamWAV
	var channels := 2 if source.stereo else 1
	var src_frames := source.data.size() / (2 * channels)
	if src_frames < 2:
		return null
	var out_frames := maxi(1, int(round(float(src_frames) / factor)))
	var src: PackedByteArray = source.data
	var out := PackedByteArray()
	out.resize(out_frames * channels * 2)
	for i in range(out_frames):
		var pos := float(i) * factor
		var i0 := mini(int(pos), src_frames - 1)
		var i1 := mini(i0 + 1, src_frames - 1)
		var frac := pos - float(i0)
		for c in range(channels):
			var a := float(src.decode_s16((i0 * channels + c) * 2))
			var b := float(src.decode_s16((i1 * channels + c) * 2))
			out.encode_s16((i * channels + c) * 2,
					int(clampf(lerpf(a, b, frac), -32768.0, 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = source.mix_rate
	stream.stereo = source.stereo
	stream.data = out
	return stream


## Mixes a second recorded band under `stream` at `share` of its level.  The
## payload is written back explicitly: `stream.data` returns a copy, so mutating
## it in place would silently do nothing.
static func _bend_into_band(stream: AudioStreamWAV, other: AudioStreamWAV, share: float) -> void:
	if stream == null or other == null or share <= 0.0:
		return
	if stream.format != AudioStreamWAV.FORMAT_16_BITS \
			or other.format != AudioStreamWAV.FORMAT_16_BITS:
		return
	if stream.stereo != other.stereo:
		return
	var channels := 2 if stream.stereo else 1
	var frames := stream.data.size() / (2 * channels)
	var other_frames := other.data.size() / (2 * channels)
	if frames <= 0 or other_frames <= 0:
		return
	var step := float(other.mix_rate) / float(stream.mix_rate)
	var data: PackedByteArray = stream.data
	var other_data: PackedByteArray = other.data
	for i in range(frames):
		var pos := fmod(float(i) * step, float(other_frames))
		var i0 := int(pos)
		var i1 := mini(i0 + 1, other_frames - 1)
		var frac := pos - float(i0)
		for c in range(channels):
			var idx := (i * channels + c) * 2
			var a := float(other_data.decode_s16((i0 * channels + c) * 2))
			var b := float(other_data.decode_s16((i1 * channels + c) * 2))
			var mixed := float(data.decode_s16(idx)) + share * lerpf(a, b, frac)
			data.encode_s16(idx, int(clampf(mixed, -32768.0, 32767.0)))
	stream.data = data


## Sampled RMS of a 16-bit PCM payload, normalised to [-1, 1].
static func _wav_payload_rms(data: PackedByteArray) -> float:
	var frames := data.size() / 2
	if frames <= 0:
		return 0.0
	var stride := maxi(1, frames / 4096)
	var sum := 0.0
	var count := 0
	var i := 0
	while i < frames:
		var sample := float(data.decode_s16(i * 2)) / 32768.0
		sum += sample * sample
		count += 1
		i += stride
	return sqrt(sum / float(maxi(count, 1)))


## Scales a 16-bit PCM payload in place.  Never used on compiled payloads.
static func _scale_wav_payload(wav: AudioStreamWAV, gain: float) -> void:
	if wav == null or gain <= 0.0 or is_equal_approx(gain, 1.0):
		return
	if wav.format != AudioStreamWAV.FORMAT_16_BITS:
		return
	var data: PackedByteArray = wav.data
	var frames := data.size() / 2
	for i in range(frames):
		var scaled := float(data.decode_s16(i * 2)) * gain
		data.encode_s16(i * 2, int(clampf(scaled, -32768.0, 32767.0)))
	wav.data = data


## Fallback synthesiser: harmonic stack per kind, blade-pass beat, whistle and
## aerodynamic wash.  Deterministic seeded noise keeps the cached sample
## identical between runs (QA waveform hashes).  Used only when the recorded
## rotor bands are unavailable.
static func _synth_drone_motor_stream(kind: int = 0, with_propwash: bool = true) -> AudioStreamWAV:
	var stream: AudioStreamWAV
	match kind:
		1:  # 134 Hz twin-prop thrum + 40 Hz flutter
			stream = _synth_quad_motor(22050, 1.0, 134.0, 7, 0.24 if with_propwash else 0.0, 536.0, 0.12,
					40.0, 0.26 if with_propwash else 0.0, [1.0, 1.0075], 0.22)
		2:  # 58 Hz marine diesel + cavitation wash + 1150 Hz waterjet whine
			stream = _synth_quad_motor(22050, 1.0, 58.0, 5, 0.30 if with_propwash else 0.0, 1150.0, 0.10,
					12.0, 0.30 if with_propwash else 0.0, [1.0, 1.02], 0.10)
		3:  # 94 Hz steady 2-blade pusher buzz + 18 Hz pulse, thin wash
			stream = _synth_quad_motor(22050, 1.0, 94.0, 4, 0.08 if with_propwash else 0.0, 376.0, 0.06,
					18.0, 0.12 if with_propwash else 0.0, [1.0, 1.003], 0.12)
		4:  # 460 Hz clean turbine + 1840 Hz compressor, no blade beat
			stream = _synth_quad_motor(22050, 1.0, 460.0, 3, 0.42 if with_propwash else 0.0, 1840.0, 0.30,
					0.0, 0.0, [1.0], 0.16)
		5:  # 64 Hz six-rotor throb, 10 harmonics, 13 Hz chop, sub wash
			stream = _synth_quad_motor(22050, 1.0, 64.0, 10, 0.28 if with_propwash else 0.0, 320.0, 0.12,
					13.0, 0.30 if with_propwash else 0.0, [1.0, 0.992, 1.008], 0.09, 0.28)
		6:  # 118 Hz balanced endurance hum + 520 Hz whistle
			stream = _synth_quad_motor(22050, 1.0, 118.0, 6, 0.16 if with_propwash else 0.0, 520.0, 0.11,
					22.0, 0.18 if with_propwash else 0.0, [1.0, 1.015], 0.18, 0.28)
		7:  # 156 Hz punchy high-KV snarl + 690 Hz tip bite
			stream = _synth_quad_motor(22050, 1.0, 156.0, 6, 0.18 if with_propwash else 0.0, 690.0, 0.17,
					31.0, 0.22 if with_propwash else 0.0, [1.0, 1.02], 0.18, 0.28)
		8:  # 128 Hz crisp tri-blade chop (34 Hz, 0.28 mix)
			stream = _synth_quad_motor(22050, 1.0, 128.0, 5, 0.16 if with_propwash else 0.0, 512.0, 0.14,
					34.0, 0.28 if with_propwash else 0.0, [1.0, 1.01], 0.16, 0.28)
		9:  # 86 Hz lugging low-KV groan + 16 Hz loaded wash
			stream = _synth_quad_motor(22050, 1.0, 86.0, 8, 0.26 if with_propwash else 0.0, 344.0, 0.10,
					16.0, 0.30 if with_propwash else 0.0, [1.0, 0.99], 0.18, 0.28)
		10:  # 116 Hz higher-RPM pusher raspy buzz + 560 Hz airframe whistle
			stream = _synth_quad_motor(22050, 1.0, 116.0, 5, 0.12 if with_propwash else 0.0, 560.0, 0.16,
					20.0, 0.16 if with_propwash else 0.0, [1.0, 1.02], 0.16)
		11:  # 340 Hz frantic micro scream + 1480 Hz duct whine + 62 Hz chatter
			stream = _synth_quad_motor(22050, 1.0, 340.0, 6, 0.12 if with_propwash else 0.0, 1480.0, 0.22,
					62.0, 0.24 if with_propwash else 0.0, [1.0, 1.025], 0.24, 0.28)
		12:  # 215 Hz warm mid-rich chord + 32 Hz flip/throttle chop
			stream = _synth_quad_motor(22050, 1.0, 215.0, 7, 0.18 if with_propwash else 0.0, 860.0, 0.12,
					32.0, 0.30 if with_propwash else 0.0, [1.0, 1.005, 0.995], 0.20, 0.28)
		13:  # 106 Hz silky purr, soft low-pass wash, minimal harsh whistle
			stream = _synth_quad_motor(22050, 1.0, 106.0, 5, 0.14 if with_propwash else 0.0, 424.0, 0.04,
					11.0, 0.10 if with_propwash else 0.0, [1.0, 1.004], 0.06, 0.28)
		14:  # Wraith: low flying-wing throb + ducted-fan whistle
			stream = _synth_quad_motor(22050, 1.0, 96.0, 7, 0.20 if with_propwash else 0.0, 720.0, 0.15,
					19.0, 0.22 if with_propwash else 0.0, [1.0, 0.996], 0.12, 0.28)
		15:  # Komar: high-pitched micro whoop + duct chatter
			stream = _synth_quad_motor(22050, 1.0, 355.0, 6, 0.11 if with_propwash else 0.0, 1520.0, 0.20,
					58.0, 0.22 if with_propwash else 0.0, [1.0, 1.03], 0.20, 0.28)
		16:  # Shmel: aggressive 5" tri-blade snarl
			stream = _synth_quad_motor(22050, 1.0, 168.0, 7, 0.19 if with_propwash else 0.0, 810.0, 0.17,
					36.0, 0.28 if with_propwash else 0.0, [1.0, 1.012], 0.16, 0.28)
		_:  # 245 Hz sharp BLDC scream + 980 Hz whistle + 48 Hz beat
			stream = _synth_quad_motor(22050, 1.0, 245.0, 7, 0.14 if with_propwash else 0.0, 980.0, 0.20,
					48.0, 0.15 if with_propwash else 0.0, [1.0, 1.015], 0.18, 0.28)
	return stream


## Shared loop synthesiser. `detunes` creates the small whole-Hz offsets that
## make multiple motors beat against each other; `beat_hz` adds the real blade
## chop amplitude envelope; `lp_cutoff` sets the aerodynamic wash brightness.
static func _synth_quad_motor(rate: int, length: float, base_hz: float, harmonics: int,
		wash_mix: float, whistle_hz: float, whistle_mix: float,
		beat_hz: float, beat_mix: float,
		detunes: Array = [1.0, 1.015], lp_cutoff: float = 0.18,
		output_gain: float = 0.75) -> AudioStreamWAV:
	beat_mix = minf(beat_mix, 0.02)
	var count := int(rate * (length + 0.05))
	var values := PackedFloat32Array()
	values.resize(count)
	var lp := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base_hz * 10.0) + int(whistle_hz) * 7 + harmonics * 131
	var factors: Array[float] = []
	for d in detunes:
		factors.append(float(d))
	if factors.is_empty():
		factors.append(1.0)
	var beat_rate := roundf(beat_hz)
	for i in range(count):
		var t := float(i) / float(rate)
		var s := 0.0
		# Detuned harmonic stacks: rounded to whole Hz so the loop stays seamless.
		for d in factors:
			var share := 1.0 / float(factors.size())
			for h in range(1, harmonics + 1):
				var h_amp: float = 0.55 / float(h)
				var hz := roundf(base_hz * d * float(h))
				s += sin(TAU * hz * t) * h_amp * 0.6 * share
		# Aerodynamic propeller wash (deterministic filtered noise).
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), clampf(lp_cutoff, 0.01, 1.0))
		s += lp * wash_mix
		# Blade-tip whistle plus distinct blade-pass harmonics.
		if whistle_hz > 0.0:
			var w := roundf(whistle_hz)
			s += sin(TAU * w * t) * whistle_mix
			s += sin(TAU * roundf(w * 2.0) * t) * whistle_mix * 0.35
			s += sin(TAU * maxf(roundf(w * 0.5), 1.0) * t) * whistle_mix * 0.18
		# Real blade-chop amplitude modulation.
		if beat_hz > 0.0 and beat_mix > 0.0:
			var beat_env := 1.0 - beat_mix * 0.5 \
					+ beat_mix * 0.5 * sin(TAU * beat_rate * t)
			s *= beat_env
		values[i] = clampf(s * output_gain, -1.0, 1.0)
	return _finalise_loop(values, rate)


## 1.2 s seamless dual-stage aerodynamic wash without periodic flutter.
static func drone_propwash_stream() -> AudioStreamWAV:
	if _propwash_stream != null:
		return _propwash_stream
	var recorded := _load_wav_asset(String(SFX_PATHS["propwash_loop"]), true)
	if recorded != null:
		_propwash_stream = recorded
		return _propwash_stream
	var rate := 22050
	var count := int(rate * 1.2)
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51500
	var low := 0.0
	var mid := 0.0
	var high := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		# Two-stage band-pass plus a turbulent high band.
		low = lerpf(low, n, 0.04)
		mid = lerpf(mid, n, 0.18) - low
		high = lerpf(high, n, 0.55) - mid
		values[i] = clampf(low * 1.6 + mid * 1.25 + high * 0.55, -1.0, 1.0)
	_propwash_stream = _finalise_loop(values, rate)
	return _propwash_stream


## Distant and near thunderclap for thunderstorms and storm operations.
static func thunder_stream() -> AudioStreamWAV:
	if _thunder_stream != null:
		return _thunder_stream
	var recorded := _cached_asset("thunder_clap", _combat_sfx_streams, "thunder_clap")
	if recorded != null:
		_thunder_stream = recorded
		return _thunder_stream
	var rate := 22050
	var length := 3.2
	var count := int(rate * length)
	var values := PackedFloat32Array()
	values.resize(count)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		# Leading lightning whip crack at t < 0.08
		var crack := 0.0
		if t < 0.08:
			crack = randf_range(-0.9, 0.9) * (1.0 - t / 0.08)
		# Low rolling rumble (35 - 75 Hz)
		var n := randf_range(-1.0, 1.0)
		lp1 = lerpf(lp1, n, 0.07)
		lp2 = lerpf(lp2, lp1, 0.04)
		var rumble: float = sin(TAU * 48.0 * t) * 0.5 + sin(TAU * 72.0 * t) * 0.35 + sin(TAU * 34.0 * t) * 0.4
		var env := exp(-t * 1.2) * (0.8 + 0.2 * sin(TAU * 2.5 * t))
		var s: float = (crack * 0.6 + lp2 * 2.8 + rumble * 0.4) * env
		values[i] = clampf(s * 0.95, -1.0, 1.0)

	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 31000.0))
	_thunder_stream = _make_stream(rate, data, false)
	return _thunder_stream


static func play_thunder(parent: Node, world_position: Vector3, volume_db: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if not _can_spawn_3d_voice(true):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = thunder_stream()
	player.bus = "Combat"
	_configure_3d_player(player, volume_db, 45.0, 1800.0, false)
	_track_3d_voice(player)
	parent.add_child(player)
	player.global_position = world_position
	player.play()
	player.finished.connect(player.queue_free)


## Squelch + clipped formant chatter.  This is intentionally non-verbal: it
## reads as a military radio net without shipping voice assets, and it sits on
## top of the HUD callout ("STRIKE, STRIKE", "EXTRACT").
static func radio_stream() -> AudioStreamWAV:
	if _radio_stream != null:
		return _radio_stream
	var rate := 22050
	var length := 4.8
	var count := int(rate * length)
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 44117
	var lp := 0.0
	var phase1 := 0.0
	var phase2 := 0.0
	var phase3 := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var env := 0.0
		if t < 0.08:
			env = 1.0 - t / 0.08
		elif t > 0.16 and t < 4.60:
			# Natural radio cadence: ~2.1 Hz syllables (~0.48 s) with inter-word gaps.
			var local := t - 0.16
			var syllable := fmod(local, 0.48)
			var phrase_gate := 1.0 if fmod(local, 1.48) < 1.16 else 0.16
			env = sin(clampf(syllable / 0.48, 0.0, 1.0) * PI) * 0.8 * phrase_gate
			env *= 0.75 + 0.25 * sin(TAU * 2.1 * local)
		elif t >= 4.60:
			env = maxf(0.0, 1.0 - (t - 4.60) / 0.18)
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.22)
		phase1 += TAU * 320.0 / rate
		phase2 += TAU * 880.0 / rate
		phase3 += TAU * 1760.0 / rate
		var voice := sin(phase1) * 0.45 + sin(phase2) * 0.25 + sin(phase3) * 0.12
		var hiss := (lp - noise * 0.55) * 0.55
		values[i] = clampf((voice * 0.65 + hiss) * env, -1.0, 1.0)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in range(count):
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 30000.0))
	_radio_stream = _make_stream(rate, data, false)
	return _radio_stream


static func play_radio(parent: Node, _text: String = "", volume_db: float = -7.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = radio_stream()
	player.volume_db = volume_db
	player.bus = "Radio"
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


## Crisp 2D tactile target hit & kill confirmation SFX.
static func hitmarker_stream() -> AudioStreamWAV:
	if _hitmarker_stream != null:
		return _hitmarker_stream
	var wav := _load_wav_asset(TARGET_HIT_PATH)
	if wav != null:
		_hitmarker_stream = wav
		return _hitmarker_stream
	var rate := 22050
	var length := 0.085
	var count := int(rate * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9182
	for i in range(count):
		var t := float(i) / float(rate)
		var p1 := exp(-t * 68.0) * (sin(TAU * 1720.0 * t) * 0.60 + sin(TAU * 2880.0 * t) * 0.35)
		var p2 := 0.0
		if t >= 0.026:
			var dt := t - 0.026
			p2 = exp(-dt * 58.0) * (sin(TAU * 2240.0 * dt) * 0.55 + rng.randf_range(-0.15, 0.15) * exp(-dt * 120.0))
		var s := clampf((p1 + p2) * 0.85, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 28000.0))
	_hitmarker_stream = _make_stream(rate, data, false)
	return _hitmarker_stream


static func target_kill_stream() -> AudioStreamWAV:
	if _target_kill_stream != null:
		return _target_kill_stream
	var wav := _load_wav_asset(TARGET_KILL_PATH)
	if wav != null:
		_target_kill_stream = wav
		return _target_kill_stream
	_target_kill_stream = hitmarker_stream()
	return _target_kill_stream


static func play_hitmarker(parent: Node, is_kill: bool = false,
		volume_db: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _last_hit_sfx_ms < 65 and (not is_kill or _last_hit_was_kill):
		return
	_last_hit_sfx_ms = now
	_last_hit_was_kill = is_kill
	var player := AudioStreamPlayer.new()
	player.stream = target_kill_stream() if is_kill else hitmarker_stream()
	player.pitch_scale = randf_range(0.97, 1.04)
	player.volume_db = volume_db
	player.bus = &"Combat"
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(player)
	player.play()
	player.finished.connect(player.queue_free)


static func prop_snap_stream(broken: bool = true) -> AudioStreamWAV:
	if broken and _prop_snap_stream != null:
		return _prop_snap_stream
	if (not broken) and _prop_chip_stream != null:
		return _prop_chip_stream
	var real_wav := _cached_asset("prop_snap", _drone_sfx_streams, "prop_snap")
	if real_wav != null:
		_prop_snap_stream = real_wav
		_prop_chip_stream = real_wav
		return real_wav
	var rate := 22050
	var dur := 0.22 if broken else 0.14
	var count := int(float(rate) * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4417 if broken else 2203
	var hp_prev := 0.0
	var hp_in_prev := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var wn := rng.randf_range(-1.0, 1.0)
		var hp := 0.86 * (hp_prev + wn - hp_in_prev)
		hp_prev = hp
		hp_in_prev = wn
		# Sharp carbon snap transient + descending splinter crackle in iPhone speaker range (450-3400 Hz)
		var snap_env := exp(-t * (28.0 if broken else 42.0))
		var splinter_env := exp(-maxf(t - 0.038, 0.0) * 32.0) if t >= 0.035 else 0.0
		var pitch_drop := 1350.0 * exp(-t * 22.0) + 420.0
		var crack := sin(TAU * pitch_drop * t) * 0.48 * snap_env
		var click2 := sin(TAU * 2150.0 * t) * 0.34 * exp(-t * 58.0)
		var noise_burst := hp * (0.78 * snap_env + (0.48 * splinter_env if broken else 0.18 * snap_env))
		var sample := clampf(crack + click2 + noise_burst, -1.0, 1.0)
		data.encode_s16(i * 2, int(sample * 29500.0))
	var stream := _make_stream(rate, data, false)
	if broken:
		_prop_snap_stream = stream
	else:
		_prop_chip_stream = stream
	return stream


static func play_prop_snap(parent: Node, world_position: Vector3,
		broken: bool = true, volume_db: float = -1.5) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var stream := prop_snap_stream(broken)
	_play_3d(parent, stream, world_position, volume_db,
			8.0, 55.0, randf_range(0.92, 1.08), "Combat", true)


static func play_target_hit(parent: Node, world_position: Vector3,
		is_kill: bool = false, heavy: bool = true) -> void:
	play_hitmarker(parent, is_kill, 0.5 if is_kill else -1.5)
	if world_position != Vector3.ZERO:
		play_armor_hit(parent, world_position, heavy, -2.0)


static var _prewarmed := false


## Lightweight first-launch prewarm: warm only core impact/explosion & active
## weapon streams up front; remaining SFX load lazily on first use.
static func prewarm() -> void:
	if _prewarmed:
		return
	_prewarmed = true
	boom_stream()
	hitmarker_stream()
	drone_impact_stream()
	var tree := Engine.get_main_loop() as SceneTree
	var g := tree.root.get_node_or_null("Global") if tree != null and tree.root != null else null
	var active_w := str(g.call("get_drone_weapon")) if g != null and g.has_method("get_drone_weapon") else "none"
	match active_w:
		"shotgun":
			player_shotgun_stream(0)
		"mg":
			player_mg_stream(0)
		"launcher", "rocket":
			player_launcher_stream()
			player_rocket_stream()
			enemy_drone_destroy_stream()
			footstep_stream(0)
			footstep_stream(1)
			footstep_stream(2)
			cannon_stream()
			ambient_outdoor_stream()
		_:
			drop_stream()


static func _acquire_pooled_2d(parent: Node, pool: Array[AudioStreamPlayer], cap: int,
		idx_is_mech: bool) -> AudioStreamPlayer:
	for i in range(pool.size() - 1, -1, -1):
		var p := pool[i]
		if p == null or not is_instance_valid(p) or p.is_queued_for_deletion():
			pool.remove_at(i)
	for p in pool:
		if not p.playing:
			if p.get_parent() != parent:
				if p.get_parent() != null:
					p.reparent(parent, false)
				else:
					parent.add_child(p)
			return p
	if pool.size() < cap:
		var player := AudioStreamPlayer.new()
		player.name = "PlayerMechVoice" if idx_is_mech else "PlayerWeaponVoice"
		player.bus = &"Combat"
		parent.add_child(player)
		pool.append(player)
		return player
	var idx := _player_mech_pool_idx if idx_is_mech else _player_weapon_pool_idx
	var chosen := pool[idx % pool.size()]
	if idx_is_mech:
		_player_mech_pool_idx = (idx + 1) % pool.size()
	else:
		_player_weapon_pool_idx = (idx + 1) % pool.size()
	if chosen.get_parent() != parent:
		if chosen.get_parent() != null:
			chosen.reparent(parent, false)
		else:
			parent.add_child(chosen)
	return chosen


static func _player_mech_click_stream(kind: String) -> AudioStreamWAV:
	if _player_mech_streams.has(kind):
		return _player_mech_streams[kind] as AudioStreamWAV
	var rate := 44100
	var dur := 0.055 if kind == "mg" else (0.070 if kind == "launcher" else 0.080)
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 51700 + kind.hash()
	var prev_n := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		var hp := (n - prev_n) * 0.65
		prev_n = n
		var s := 0.0
		if kind == "mg":
			var dt1 := t
			s += (sin(TAU * 2350.0 * dt1) * 0.36 + hp * 0.42) * exp(-dt1 * 120.0)
			if t >= 0.018:
				var dt2 := t - 0.018
				s += (sin(TAU * 3400.0 * dt2) * 0.28 + hp * 0.30) * exp(-dt2 * 140.0)
		elif kind == "shotgun":
			s += (sin(TAU * 1480.0 * t) * 0.40 + hp * 0.38) * exp(-t * 85.0)
			if t >= 0.028:
				var dt := t - 0.028
				s += (sin(TAU * 2550.0 * dt) * 0.35 + hp * 0.32) * exp(-dt * 95.0)
		else:
			s += (sin(TAU * 1120.0 * t) * 0.42 + hp * 0.32) * exp(-t * 95.0)
			if t >= 0.022:
				var dt_l := t - 0.022
				s += (sin(TAU * 1920.0 * dt_l) * 0.30 + hp * 0.24) * exp(-dt_l * 110.0)
		data.encode_s16(i * 2, int(clampf(s * 0.72, -1.0, 1.0) * 26000.0))
	var stream := _make_stream(rate, data, false)
	_player_mech_streams[kind] = stream
	return stream


static func _schedule_player_mech_click(parent: Node, kind: String, base_volume_db: float,
		delay_min: float, delay_max: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var tree := parent.get_tree()
	if tree == null:
		return
	var delay := randf_range(delay_min, delay_max)
	# Capture the instance id, not the Object: a SceneTreeTimer can fire
	# after a map switch freed `parent`, and a freed Object capture makes
	# the engine print "Lambda capture freed" even though we guard it.
	var parent_id := parent.get_instance_id()
	tree.create_timer(delay, false).timeout.connect(func() -> void:
		var parent_node := instance_from_id(parent_id) as Node
		if parent_node == null or not parent_node.is_inside_tree():
			return
		var mech_stream := _player_mech_click_stream(kind)
		if mech_stream == null:
			return
		var player := _acquire_pooled_2d(parent_node, _player_mech_pool, PLAYER_MECH_VOICES, true)
		player.stream = mech_stream
		player.pitch_scale = randf_range(0.92, 1.08)
		player.volume_db = base_volume_db - 14.0 + randf_range(-1.0, 1.0)
		player.bus = &"Combat"
		player.play()
	)


## High-definition 44.1 kHz weapon SFX for player-fired weapons using a 6-voice polyphonic Combat pool.
static func _make_player_weapon_2d(parent: Node, stream: AudioStreamWAV, volume_db: float, pitch: float) -> void:
	if stream == null or DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	var player := _acquire_pooled_2d(parent, _player_weapon_pool, PLAYER_WEAPON_VOICES, false)
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.bus = &"Combat"
	player.play()


static func player_shotgun_stream(variant: int = 0) -> AudioStreamWAV:
	var real_wav := _cached_asset("weapon_shotgun", _weapon_sfx_streams, "weapon_shotgun")
	if real_wav != null:
		return real_wav
	var slot := clampi(variant, 0, 1)
	if _player_shotgun_streams.has(slot):
		return _player_shotgun_streams[slot] as AudioStreamWAV
	var rate := 44100
	var dur := 0.68
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21200 + slot * 409
	var lp_body := 0.0
	var lp_tail := 0.0
	var prev_n := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp_body = lerpf(lp_body, n, 0.12)
		lp_tail = lerpf(lp_tail, lp_body, 0.05)
		var hp_crack := (n - prev_n) * 0.45
		prev_n = n
		# Heavy 12G chest thump sweeping from 140 Hz -> 36 Hz + 2nd harmonic warmth.
		var hz := 36.0 + 104.0 * exp(-t * 32.0)
		phase += TAU * hz / float(rate)
		var punch := (sin(phase) * 0.92 + sin(phase * 2.0) * 0.28) * exp(-t * 11.5)
		# Wide cordite blast + dense low-mid roar + rolling canyon slapback.
		var crack := (hp_crack * 0.72 + n * 0.55) * exp(-t * 42.0) * smoothstep(0.0, 0.0016, t)
		var boom := lp_body * 1.95 * exp(-t * 8.5)
		var echo := lp_tail * 0.75 * exp(-maxf(t - 0.15, 0.0) * 5.2) if t > 0.12 else 0.0
		# Double metallic pump-action / bolt cycling rack around 220 & 310 ms.
		var rack := 0.0
		if t >= 0.21 and t < 0.37:
			var dt1 := t - 0.21
			rack += (sin(TAU * 880.0 * dt1) * 0.22 + rng.randf_range(-0.18, 0.18)) * exp(-dt1 * 48.0)
		if t >= 0.30 and t < 0.42:
			var dt2 := t - 0.30
			rack += (sin(TAU * 1340.0 * dt2) * 0.24 + rng.randf_range(-0.16, 0.16)) * exp(-dt2 * 56.0)
		var s := tanh((punch + crack + boom + echo + rack) * 1.38) * 0.94
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 31000.0))
	var stream := _make_stream(rate, data, false)
	_player_shotgun_streams[slot] = stream
	return stream


static func player_mg_stream(variant: int = 0) -> AudioStreamWAV:
	var real_wav := _cached_asset("weapon_mg", _weapon_sfx_streams, "weapon_mg")
	if real_wav != null:
		return real_wav
	var slot := clampi(variant, 0, 2)
	if _player_mg_streams.has(slot):
		return _player_mg_streams[slot] as AudioStreamWAV
	var rate := 44100
	var dur := 0.25
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37620 + slot * 577
	var lp := 0.0
	var lp2 := 0.0
	var prev_n := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.28)
		lp2 = lerpf(lp2, lp, 0.10)
		var hp := (n - prev_n) * 0.80
		prev_n = n
		# Crisp 7.62 supersonic crack + slotted muzzle-brake metallic ring.
		var hz := 78.0 + 165.0 * exp(-t * 58.0)
		phase += TAU * hz / float(rate)
		var thump := sin(phase) * exp(-t * 25.0) * 0.72
		var snap := (n * 0.85 + hp * 0.65) * exp(-t * 92.0) * smoothstep(0.0, 0.0008, t)
		var ring := (sin(TAU * 1680.0 * t) * 0.24 + sin(TAU * 2980.0 * t) * 0.14) * exp(-t * 46.0)
		var body := lp * 1.15 * exp(-t * 22.0)
		# Crisp reciprocating steel bolt + brass link clack at 26 ms and 48 ms.
		var bolt := 0.0
		if t >= 0.026 and t < 0.065:
			var dt := t - 0.026
			bolt += sin(TAU * 1950.0 * dt) * exp(-dt * 95.0) * 0.26
		if t >= 0.048 and t < 0.090:
			var dt2 := t - 0.048
			bolt += (sin(TAU * 2650.0 * dt2) * 0.20 + rng.randf_range(-0.14, 0.14)) * exp(-dt2 * 85.0)
		var tail := lp2 * 0.40 * exp(-maxf(t - 0.06, 0.0) * 11.0) if t > 0.05 else 0.0
		var s := tanh((thump + snap + ring + body + bolt + tail) * 1.28) * 0.90
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var stream := _make_stream(rate, data, false)
	_player_mg_streams[slot] = stream
	return stream


static func player_launcher_stream() -> AudioStreamWAV:
	var real_wav := _cached_asset("weapon_gl40", _weapon_sfx_streams, "weapon_gl40")
	if real_wav != null:
		return real_wav
	if _player_launcher_stream != null:
		return _player_launcher_stream
	var rate := 44100
	var dur := 0.78
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40040
	var lp := 0.0
	var lp_dark := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.085)
		lp_dark = lerpf(lp_dark, lp, 0.05)
		# Classic hollow 40mm tube "THOOMP" resonance + warm dark propellant puff + drum index click.
		var hz := 40.0 + 75.0 * exp(-t * 15.0)
		phase += TAU * hz / float(rate)
		var thoomp := sin(phase) * exp(-t * 7.8) * 1.05
		var tube_ring := (sin(TAU * 166.0 * t) * 0.38 + sin(TAU * 332.0 * t) * 0.14) * exp(-t * 16.0)
		var whoosh := lp_dark * 1.85 * smoothstep(0.0, 0.024, t) * exp(-t * 4.5)
		var latch := sin(TAU * 540.0 * t) * exp(-t * 58.0) * 0.22 if t < 0.05 else 0.0
		# Revolver 90-deg drum indexing pawl clack-CLICK at 170 ms & 245 ms.
		var drum_idx := 0.0
		if t >= 0.17 and t < 0.24:
			var dt := t - 0.17
			drum_idx += (sin(TAU * 760.0 * dt) * 0.22 + rng.randf_range(-0.14, 0.14)) * exp(-dt * 65.0)
		if t >= 0.245 and t < 0.32:
			var dt2 := t - 0.245
			drum_idx += (sin(TAU * 1420.0 * dt2) * 0.26 + rng.randf_range(-0.12, 0.12)) * exp(-dt2 * 72.0)
		var s := tanh((thoomp + tube_ring + whoosh + latch + drum_idx) * 1.32) * 0.94
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30800.0))
	_player_launcher_stream = _make_stream(rate, data, false)
	return _player_launcher_stream


static func gl40_whistle_stream() -> AudioStreamWAV:
	if _gl40_whistle_stream != null:
		return _gl40_whistle_stream
	var rate := 22050
	var dur := 1.15
	var count := int(rate * dur) + int(rate * 0.05)
	var values := PackedFloat32Array()
	values.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40409
	var lp := 0.0
	var hp_prev := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var u := clampf(t / dur, 0.0, 1.0)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.22)
		var air := lp - hp_prev * 0.65
		hp_prev = lp
		var whistle_hz := roundf(lerpf(1180.0, 860.0, u))
		var tone := sin(TAU * whistle_hz * t) * 0.22 + sin(TAU * (whistle_hz * 1.98) * t) * 0.08
		var env := 0.65 + 0.35 * sin(u * PI)
		values[i] = clampf((tone + air * 0.42) * env, -1.0, 1.0)
	_gl40_whistle_stream = _finalise_loop(values, rate)
	return _gl40_whistle_stream


static func attach_gl40_whistle(projectile_node: Node3D, volume_db: float = -7.5) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if projectile_node == null or not is_instance_valid(projectile_node):
		return
	if not _can_spawn_3d_voice(false):
		return
	var player := make_looping_player(gl40_whistle_stream(), volume_db, 14.0, 180.0)
	player.bus = &"Combat"
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	_track_3d_voice(player)
	projectile_node.add_child(player)
	player.play()


static func weapon_reload_stream(weapon_id: String) -> AudioStreamWAV:
	var key := weapon_id.strip_edges().to_lower()
	if _weapon_reload_streams.has(key):
		return _weapon_reload_streams[key] as AudioStreamWAV
	# Prefer the recorded reload take (normalized to -1 dBFS); the
	# synthesized layers below are only a fallback if the file is missing.
	var real_wav := _cached_asset("weapon_reload", _weapon_sfx_streams, "weapon_reload")
	if real_wav != null:
		_weapon_reload_streams[key] = real_wav
		return real_wav
	var rate := 22050
	var dur := 0.88 if key == "shotgun" else (0.95 if key == "mg" else (1.05 if key == "launcher" else 0.45))
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 62000 + key.hash()
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.24)
		var s := lp * 0.06
		match key:
			"shotgun":
				# 3 rapid 12G shell insertions into tube mag + heavy pump rack chk-CHK.
				for k in range(3):
					var t0 := 0.06 + float(k) * 0.16
					if t >= t0 and t < t0 + 0.09:
						var dt := t - t0
						s += (sin(TAU * 420.0 * dt) * 0.40 + n * 0.45) * exp(-dt * 46.0)
				if t >= 0.58 and t < 0.72:
					var dt_p1 := t - 0.58
					s += (sin(TAU * 1050.0 * dt_p1) * 0.48 + n * 0.45) * exp(-dt_p1 * 42.0)
				if t >= 0.70 and t < 0.86:
					var dt_p2 := t - 0.70
					s += (sin(TAU * 1580.0 * dt_p2) * 0.55 + n * 0.42) * exp(-dt_p2 * 48.0)
			"mg":
				# Ammo box unlatch + box seat clunk + brass link jingle + feed cover slam + charging handle.
				if t >= 0.04 and t < 0.22:
					var dt0 := t - 0.04
					s += (sin(TAU * 220.0 * dt0) * 0.65 + lp * 0.55) * exp(-dt0 * 24.0)
				if t >= 0.26 and t < 0.52:
					var dt1 := t - 0.26
					var jingle := sin(TAU * 3200.0 * dt1) * 0.22 + sin(TAU * 4400.0 * dt1) * 0.16
					s += (jingle + n * 0.30) * exp(-dt1 * 18.0)
				if t >= 0.56 and t < 0.72:
					var dt2 := t - 0.56
					s += (sin(TAU * 190.0 * dt2) * 0.70 + n * 0.55) * exp(-dt2 * 36.0)
				if t >= 0.74 and t < 0.92:
					var dt3 := t - 0.74
					s += (sin(TAU * (1850.0 - 650.0 * dt3) * dt3) * 0.52 + n * 0.35) * exp(-dt3 * 40.0)
			"launcher":
				# Latch pop + 4 hollow 40mm grenade drops into drum + crisp heavy drum lock click.
				if t < 0.08:
					s += (sin(TAU * 680.0 * t) * 0.45 + n * 0.35) * exp(-t * 48.0)
				for k in range(4):
					var t0 := 0.12 + float(k) * 0.17
					if t >= t0 and t < t0 + 0.12:
						var dt := t - t0
						s += (sin(TAU * 210.0 * dt) * 0.55 + sin(TAU * 840.0 * dt) * 0.25 + n * 0.25) * exp(-dt * 34.0)
				if t >= 0.84 and t < 1.02:
					var dt_l := t - 0.84
					s += (sin(TAU * 1360.0 * dt_l) * 0.58 + sin(TAU * 320.0 * dt_l) * 0.42) * exp(-dt_l * 38.0)
			_:
				return reload_stream()
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29000.0))
	var stream := _make_stream(rate, data, false)
	_weapon_reload_streams[key] = stream
	return stream


static func play_weapon_reload(parent: Node, weapon_id: String, volume_db: float = -3.0) -> void:
	_make_player_weapon_2d(parent, weapon_reload_stream(weapon_id), volume_db, randf_range(0.97, 1.03))


static func player_rifle_stream(variant: int = 0) -> AudioStreamWAV:
	var slot := clampi(variant, 0, 2)
	if _player_rifle_streams.has(slot):
		return _player_rifle_streams[slot] as AudioStreamWAV
	var rate := 44100
	var dur := 0.30
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 54574 + slot * 331
	var lp := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.28)
		lp2 = lerpf(lp2, lp, 0.10)
		var hz := 82.0 + 165.0 * exp(-t * 58.0)
		phase += TAU * hz / float(rate)
		var thump := sin(phase) * exp(-t * 25.0) * 0.72
		var crack := n * exp(-t * 72.0) * 0.98 * smoothstep(0.0, 0.001, t)
		var body := lp * 1.35 * exp(-t * 24.0)
		var tail := lp2 * 0.42 * exp(-maxf(t - 0.08, 0.0) * 8.5) if t > 0.07 else 0.0
		var s := tanh((thump + crack + body + tail) * 1.25) * 0.88
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 29500.0))
	var stream := _make_stream(rate, data, false)
	_player_rifle_streams[slot] = stream
	return stream


static func player_turret_stream(variant: int = 0) -> AudioStreamWAV:
	var slot := clampi(variant, 0, 1)
	if _player_turret_streams.has(slot):
		return _player_turret_streams[slot] as AudioStreamWAV
	var rate := 44100
	var dur := 0.34
	var count := int(rate * dur)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23230 + slot * 419
	var lp := 0.0
	var lp2 := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(rate)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.16)
		lp2 = lerpf(lp2, lp, 0.07)
		var hz := 52.0 + 125.0 * exp(-t * 42.0)
		phase += TAU * hz / float(rate)
		var thump := sin(phase) * exp(-t * 18.0) * 0.92
		var bark := (n * 0.7 + lp * 1.35) * exp(-t * 22.0)
		var tail := lp2 * 0.55 * exp(-maxf(t - 0.08, 0.0) * 7.5) if t > 0.07 else 0.0
		var s := tanh((thump + bark + tail) * 1.30) * 0.90
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 30000.0))
	var stream := _make_stream(rate, data, false)
	_player_turret_streams[slot] = stream
	return stream


static func play_player_shotgun(parent: Node, volume_db: float = -1.5) -> void:
	var v_db := volume_db + randf_range(-1.2, 1.2)
	_make_player_weapon_2d(parent, player_shotgun_stream(randi() % 2), v_db, randf_range(0.94, 1.06))
	_schedule_player_mech_click(parent, "shotgun", v_db, 0.06, 0.09)


static func play_player_mg(parent: Node, volume_db: float = -5.0) -> void:
	var v_db := volume_db + randf_range(-1.2, 1.2)
	_make_player_weapon_2d(parent, player_mg_stream(randi() % 3), v_db, randf_range(0.94, 1.06))
	_schedule_player_mech_click(parent, "mg", v_db, 0.04, 0.065)


static func play_player_launcher(parent: Node, volume_db: float = -1.0) -> void:
	var v_db := volume_db + randf_range(-1.2, 1.2)
	_make_player_weapon_2d(parent, player_launcher_stream(), v_db, randf_range(0.94, 1.06))
	_schedule_player_mech_click(parent, "launcher", v_db, 0.055, 0.085)


static func player_rocket_stream() -> AudioStreamWAV:
	var real_wav := _cached_asset("weapon_rocket", _weapon_sfx_streams, "weapon_rocket")
	if real_wav != null:
		return real_wav
	return rocket_launch_stream()


static func play_player_rocket(parent: Node, volume_db: float = -0.5) -> void:
	var v_db := volume_db + randf_range(-1.0, 1.0)
	_make_player_weapon_2d(parent, player_rocket_stream(), v_db, randf_range(0.95, 1.05))


static func enemy_drone_destroy_stream() -> AudioStreamWAV:
	var real_wav := _cached_asset("enemy_drone_destroy", _combat_sfx_streams, "enemy_drone_destroy")
	if real_wav != null:
		return real_wav
	return boom_stream()


static func play_enemy_drone_destroy(parent: Node, world_position: Vector3,
		volume_db: float = -1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not parent.is_inside_tree():
		return
	if _can_spawn_3d_voice(true):
		var player := AudioStreamPlayer3D.new()
		player.stream = enemy_drone_destroy_stream()
		player.pitch_scale = randf_range(0.93, 1.07)
		player.bus = &"Combat"
		_configure_3d_player(player, volume_db, 42.0, 420.0, false)
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		_track_3d_voice(player)
		parent.add_child(player)
		player.global_position = world_position
		player.play()
		player.finished.connect(player.queue_free)


static var _ambient_outdoor_stream_cached: AudioStreamWAV = null


static func ambient_outdoor_stream() -> AudioStreamWAV:
	if _ambient_outdoor_stream_cached != null:
		return _ambient_outdoor_stream_cached
	_ambient_outdoor_stream_cached = _load_wav_asset(String(SFX_PATHS["ambient_outdoor_loop"]), true)
	if _ambient_outdoor_stream_cached != null:
		return _ambient_outdoor_stream_cached
	return wind_stream()


static func play_player_rifle(parent: Node, volume_db: float = -6.5) -> void:
	_make_player_weapon_2d(parent, player_rifle_stream(randi() % 3), volume_db, randf_range(0.96, 1.04))


static func play_player_turret(parent: Node, volume_db: float = -4.5) -> void:
	_make_player_weapon_2d(parent, player_turret_stream(randi() % 2), volume_db, randf_range(0.95, 1.05))


static func reset_level_counters() -> void:
	_active_3d_voices = 0
	for pool in [_player_weapon_pool, _player_mech_pool]:
		for i in range(pool.size() - 1, -1, -1):
			var p := pool[i] as AudioStreamPlayer
			if p == null or not is_instance_valid(p) or p.is_queued_for_deletion() or not p.is_inside_tree():
				pool.remove_at(i)


static func clear_caches() -> void:
	for pool in [_player_weapon_pool, _player_mech_pool]:
		for p in pool:
			if p != null and is_instance_valid(p):
				(p as Node).queue_free()
		pool.clear()
	_player_weapon_pool_idx = 0
	_player_mech_pool_idx = 0
	_player_mech_streams.clear()
	_boom_stream = null
	_boom_heavy_stream = null
	_shot_stream = null
	_rifle_stream = null
	_radio_stream = null
	_hitmarker_stream = null
	_target_kill_stream = null
	_last_hit_sfx_ms = -1000
	_last_hit_was_kill = false
	_last_boom_2d_ms = -1000
	_cannon_stream = null
	_autocannon_stream = null
	_track_stream = null
	_fire_stream = null
	_artillery_stream = null
	_servo_stream = null
	_engine_stream = null
	_wind_stream = null
	_beeper_stream = null
	_drop_stream = null
	_music_stream = null
	_combat_music = null
	_footstep_variants.clear()
	_rifle_variants.clear()
	_callout_variants.clear()
	_ui_streams.clear()
	_drone_sfx_streams.clear()
	_weapon_sfx_streams.clear()
	_combat_sfx_streams.clear()
	_vehicle_sfx_streams.clear()
	_race_streams.clear()
	_rain_ambient_stream_cached = null
	_ammo_refill_stream_cached = null
	_reload_stream_cached = null
	_mg_burst_stream_cached = null
	_bullet_whiz_stream_cached = null
	_infantry_hit_stream_cached = null
	_wheel_roll_cached = null
	_air_brake_cached = null
	_armor_hit_cache.clear()
	_cookoff_cached = null
	_soldier_death_stream = null
	_drone_impact_stream = null
	_fpv_stream = null
	_tank_stream = null
	_bmp_stream = null
	_apc_stream = null
	_truck_stream = null
	_sam_stream = null
	_cruise_missile_stream = null
	_recon_uav_stream = null
	_heli_stream = null
	_shahed_stream = null
	_rocket_launch_stream = null
	_heli_fall_stream = null
	_prop_snap_stream = null
	_prop_chip_stream = null
	_motor_streams.clear()
	_motor_streams_clean.clear()
	_propwash_stream = null
	_thunder_stream = null
	_alert_streams.clear()
	_ew_crackle_stream = null
	_kamikaze_warning_stream = null
	_kamikaze_fall_stream = null
	_kamikaze_engines.clear()
	_player_shotgun_streams.clear()
	_player_mg_streams.clear()
	_player_launcher_stream = null
	_player_rifle_streams.clear()
	_player_turret_streams.clear()
	_weapon_reload_streams.clear()
	_gl40_whistle_stream = null
	_active_3d_voices = 0
	_prewarmed = false
