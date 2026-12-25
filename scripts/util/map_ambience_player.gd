class_name MapAmbiencePlayer
extends Node
## Lightweight per-map studio ambience loop player (ElevenLabs 44.1 kHz WAV).
## Automatically selects the matching biome loop, enables seamless looping,
## modulates pitch/gain gently with drone altitude, and ducks cleanly on pause.

const TRACKS := {
	"forest": "res://Assets/Audio/SFX/Ambience/amb_lis_forest.wav",
	"lis_forest_freestyle": "res://Assets/Audio/SFX/Ambience/amb_lis_forest.wav",
	"airport": "res://Assets/Audio/SFX/Ambience/amb_airport_tarmac.wav",
	"ruins": "res://Assets/Audio/SFX/Ambience/amb_ruins_winter.wav",
	"steppe": "res://Assets/Audio/SFX/Ambience/amb_ruins_winter.wav",
	"oilrig": "res://Assets/Audio/SFX/Ambience/amb_oilrig_ocean.wav",
}

var _player: AudioStreamPlayer = null
var _base_db: float = -11.0
var _biome_key: String = ""
var _drone_ref: WeakRef = null
var _surface_h_fn: Callable = Callable()


static func _resolve_surface_fn(level: Node, surface_h_fn: Callable) -> Callable:
	if surface_h_fn.is_valid():
		return surface_h_fn
	if level != null and is_instance_valid(level):
		if level.has_method("_surface_h"):
			return Callable(level, "_surface_h")
		if level.has_method("_terrain_height_at"):
			return Callable(level, "_terrain_height_at")
	return Callable()


static func attach(level: Node, biome: String, base_db: float = -11.0,
		surface_h_fn: Callable = Callable()) -> Node:
	if level == null or not is_instance_valid(level):
		return null
	if DisplayServer.get_name() == "headless":
		return null
	var key := biome.to_lower()
	var resolved_fn := _resolve_surface_fn(level, surface_h_fn)
	var existing := level.get_node_or_null("MapAmbiencePlayer")
	if existing != null:
		existing._base_db = base_db
		if resolved_fn.is_valid():
			existing._surface_h_fn = resolved_fn
		if existing._biome_key != key:
			existing._start_biome(key, level.get_node_or_null("Drone") as Node3D)
		elif existing._player != null and is_instance_valid(existing._player):
			existing._player.volume_db = base_db
		return existing
	var cls := load("res://scripts/util/map_ambience_player.gd") as GDScript
	var node: Node = cls.new()
	node.name = "MapAmbiencePlayer"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node._base_db = base_db
	node._surface_h_fn = resolved_fn
	level.add_child(node)
	node._start_biome(key, level.get_node_or_null("Drone") as Node3D)
	return node


func _start_biome(biome: String, drone: Node3D) -> void:
	_biome_key = biome.to_lower()
	_drone_ref = weakref(drone) if drone != null else null
	if _player != null and is_instance_valid(_player):
		_player.stop()
		_player.queue_free()
		_player = null
	var path: String = String(TRACKS.get(_biome_key, TRACKS["ruins"]))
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
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.bus = &"Ambience" if AudioServer.get_bus_index(&"Ambience") >= 0 else (&"Wind" if AudioServer.get_bus_index(&"Wind") >= 0 else &"Master")
	add_child(p)
	p.play()
	_player = p


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if not _player.playing and _player.stream != null:
		_player.play()
	var alt := 0.0
	if _drone_ref != null:
		var d := _drone_ref.get_ref() as Node3D
		if d != null and is_instance_valid(d):
			var ground_y := 0.0
			if _surface_h_fn.is_valid():
				ground_y = float(_surface_h_fn.call(d.global_position.x, d.global_position.z))
			alt = maxf(d.global_position.y - ground_y, 0.0)
	# Subtle altitude wind openness: slightly louder & airier above 35 m AGL
	var alt_t := clampf(alt / 90.0, 0.0, 1.0)
	var pause_duck := -8.0 if (get_tree() != null and get_tree().paused) else 0.0
	var target_db := lerpf(_base_db, _base_db + 3.0, alt_t) + pause_duck
	var target_pitch := lerpf(0.98, 1.06, alt_t)
	var k := clampf(maxf(delta, 0.001) * 6.0, 0.0, 1.0)
	_player.volume_db = lerpf(_player.volume_db, target_db, k)
	_player.pitch_scale = lerpf(_player.pitch_scale, target_pitch, k)
