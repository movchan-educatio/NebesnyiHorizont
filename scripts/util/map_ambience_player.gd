class_name MapAmbiencePlayer
extends Node
## Lightweight per-map studio ambience loop player (ElevenLabs 44.1 kHz WAV).
## Automatically selects the matching biome loop, enables seamless looping,
## modulates pitch/gain gently with drone altitude, and ducks cleanly on pause.

const TRACKS := {
	"forest": "res://Assets/Audio/SFX/Ambience/amb_lis_forest.wav",
	"lis_forest_freestyle": "res://Assets/Audio/SFX/Ambience/amb_lis_forest.wav",
	"industrial": "res://Assets/Audio/SFX/Ambience/amb_promzona_industrial.wav",
	"promzona": "res://Assets/Audio/SFX/Ambience/amb_promzona_industrial.wav",
	"wetlands": "res://Assets/Audio/SFX/Ambience/amb_promzona_industrial.wav",
	"airport": "res://Assets/Audio/SFX/Ambience/amb_airport_tarmac.wav",
	"ruins": "res://Assets/Audio/SFX/Ambience/amb_ruins_winter.wav",
	"steppe": "res://Assets/Audio/SFX/Ambience/amb_ruins_winter.wav",
	"oilrig": "res://Assets/Audio/SFX/Ambience/amb_oilrig_ocean.wav",
}

var _player: AudioStreamPlayer = null
var _base_db: float = -11.0
var _drone_ref: WeakRef = null


static func attach(level: Node, biome: String, base_db: float = -11.0) -> Node:
	if level == null or not is_instance_valid(level):
		return null
	if DisplayServer.get_name() == "headless":
		return null
	var existing := level.get_node_or_null("MapAmbiencePlayer")
	if existing != null:
		return existing
	var cls := load("res://scripts/util/map_ambience_player.gd") as GDScript
	var node: Node = cls.new()
	node.name = "MapAmbiencePlayer"
	node._base_db = base_db
	level.add_child(node)
	node._start_biome(biome, level.get_node_or_null("Drone") as Node3D)
	return node


func _start_biome(biome: String, drone: Node3D) -> void:
	_drone_ref = weakref(drone) if drone != null else null
	var key := biome.to_lower()
	var path: String = String(TRACKS.get(key, TRACKS["promzona"]))
	if not ResourceLoader.exists(path):
		return
	var stream := ResourceLoader.load(path) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamWAV:
		var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		var frame_bytes := maxi(bytes_per_sample * channels, 1)
		wav.loop_end = int(wav.data.size() / frame_bytes)
		stream = wav
	var p := AudioStreamPlayer.new()
	p.name = "AmbienceStream"
	p.stream = stream
	p.volume_db = _base_db
	p.bus = &"Ambience" if AudioServer.get_bus_index(&"Ambience") >= 0 else (&"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master")
	add_child(p)
	p.play()
	_player = p


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not _player.playing and _player.stream != null:
		_player.play()
	var alt := 0.0
	if _drone_ref != null:
		var d := _drone_ref.get_ref() as Node3D
		if d != null and is_instance_valid(d):
			alt = maxf(d.global_position.y, 0.0)
	# Subtle altitude wind openness: slightly louder & airier above 35 m AGL
	var alt_t := clampf(alt / 90.0, 0.0, 1.0)
	_player.volume_db = lerpf(_base_db, _base_db + 3.0, alt_t)
	_player.pitch_scale = lerpf(0.98, 1.06, alt_t)
