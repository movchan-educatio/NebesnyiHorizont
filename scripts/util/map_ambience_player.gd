class_name MapAmbiencePlayer
extends Node
## Mission-local ambience. One stereo bed, high wind and a bounded spatial mix.
const BANK := "res://Assets/Audio/SFX/Ambience/Spatial/"
const MAX_LOOPS := 5
const TICK := 0.18
const BIRDS := ["bird_1", "bird_2", "bird_3", "bird_4"]
const CREAKS := ["metal_1", "metal_2", "metal_3"]

const BIOMES := ["airport", "forest", "oilrig", "ruins"]

var _player: AudioStreamPlayer = null
var _base_db: float = -11.0
var _biome_key: String = ""
var _wind: AudioStreamPlayer
var _voices: Dictionary = {}
var _bank: Dictionary = {}
var _trees: Array[Vector3] = []
var _steel: Array[Vector3] = []
var _train_pos: Dictionary = {}
var _crane: Node3D
var _random := RandomNumberGenerator.new()
var _shot: AudioStreamPlayer3D
var _previous := ""
var _next_shot := 2.0
var _tick := 0.0
var _altitude := 0.0
var _indexed := false
var _operator := false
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
	if OS.has_environment("QA_NO_AMBIENT") or DisplayServer.get_name() == "headless":
		return null
	var key := "forest" if biome == "lis_forest_freestyle" else biome.to_lower()
	var resolved_fn := _resolve_surface_fn(level, surface_h_fn)
	var existing := level.get_node_or_null("MapAmbiencePlayer")
	if existing != null:
		existing._base_db = base_db
		if resolved_fn.is_valid():
			existing._surface_h_fn = resolved_fn
		if existing._biome_key != key:
			existing._start_biome(key)
		elif existing._player != null and is_instance_valid(existing._player):
			existing._player.volume_db = base_db
		return existing
	var node := new()
	node.name = "MapAmbiencePlayer"
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	node._base_db = base_db
	node._surface_h_fn = resolved_fn
	level.add_child(node)
	node._start_biome(key)
	return node


func _stream(cue: String) -> AudioStreamOggVorbis:
	if not _bank.has(cue):
		var path := BANK + cue + ".ogg"
		_bank[cue] = load(path) as AudioStreamOggVorbis if ResourceLoader.exists(path) else null
	return _bank[cue]


func _bed(cue: String) -> AudioStreamPlayer:
	var stream := _stream(cue)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = -60.0
	player.bus = &"Ambience"
	add_child(player)
	return player


func _start_biome(key: String) -> void:
	for child in get_children():
		child.queue_free()
	_clear_voices()
	_bank.clear()
	_trees.clear()
	_steel.clear()
	_train_pos.clear()
	_crane = null
	_indexed = false
	_biome_key = key
	_player = _bed(key if BIOMES.has(key) else "ruins")
	if _player:
		_player.play()
	_wind = _bed("altitude")
	_shot = null


func set_hangars(corridors: Array) -> void:
	_steel.clear()
	for row: Array in corridors:
		var p: Vector3 = row[0]
		p.y = float(_surface_h_fn.call(p.x, p.z)) + 9.0
		_steel.append(p)


func _index_map(level: Node) -> void:
	_indexed = true
	if _biome_key == "forest":
		# Sample actual crowns once, one representative per 40 m cell.
		var cells := {}
		var scatter := level.find_child("ScatterMultiMesh", true, false)
		if scatter == null:
			return
		for node in scatter.find_children("mm_*", "MultiMeshInstance3D", true, false):
			var batch := node as MultiMeshInstance3D
			var tag := String(batch.name)
			if not ("pine_" in tag or "fir" in tag or "ridge" in tag or "rich_dec" in tag):
				continue
			if batch.multimesh == null or batch.multimesh.instance_count == 0:
				continue
			var p := batch.global_transform * batch.multimesh.get_instance_transform(0).origin
			var cell := Vector2i(floori(p.x / 40.0), floori(p.z / 40.0))
			if not cells.has(cell):
				cells[cell] = true
				_trees.append(p + Vector3.UP * 8.0)
	elif _biome_key == "oilrig":
		for node in level.find_children("Omni_*", "OmniLight3D", true, false):
			_steel.append((node as Node3D).global_position)
	elif _biome_key == "ruins":
		_crane = level.find_child("P_overhead_crane", true, false) as Node3D
		for node in level.get_tree().get_nodes_in_group(&"ambient_fire"):
			if level.is_ancestor_of(node) and node is OmniLight3D:
				_steel.append(node.global_position)


func _spatial(host: Node, unit: float, reach: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.bus = &"Ambience"
	voice.unit_size = unit
	voice.max_distance = reach
	voice.max_db = -8.0
	voice.attenuation_filter_cutoff_hz = 6500.0
	voice.attenuation_filter_db = -15.0
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	host.add_child(voice)
	return voice


func _event(at: Vector3, selection: Array, gain: float) -> void:
	var i := _random.randi_range(0, selection.size() - 1)
	if selection[i] == _previous:
		i = (i + 1) % selection.size()
	_previous = selection[i]
	var stream := _stream(_previous)
	if not stream:
		return
	if not is_instance_valid(_shot):
		_shot = _spatial(self, 18.0, 115.0)
	_shot.global_position = at
	_shot.stream = stream
	_shot.volume_db = gain
	_shot.pitch_scale = _random.randf_range(0.96, 1.04)
	_shot.play()
	_next_shot = stream.get_length() + _random.randf_range(3.5, 12.0)


func _clear_voices() -> void:
	for voice in _voices.values():
		if is_instance_valid(voice):
			voice.stop()
			voice.queue_free()
	_voices.clear()


func _exit_tree() -> void:
	_clear_voices()


func _mix(listener: Vector3, elapsed: float) -> void:
	var level := get_parent()
	var wanted := {}
	var near: Array[Vector3] = []
	for p in _trees:
		if listener.distance_squared_to(p) < 90.0 * 90.0:
			near.append(p)
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(listener) < b.distance_squared_to(listener))
	if not near.is_empty():
		_loop(wanted, self, "canopy", 20.0, 90.0, -12.0, 1.0, near[0])
	for train: Node3D in get_tree().get_nodes_in_group(&"ambient_train"):
		if not level.is_ancestor_of(train):
			continue
		var pos := train.global_position
		var speed := pos.distance_to(_train_pos.get(train, pos)) / elapsed
		_train_pos[train] = pos
		if pos.distance_squared_to(listener) < 320.0 * 320.0:
			var drive := smoothstep(0.25, 8.0, speed)
			_loop(wanted, train, "train_body", 29.0, 320.0, -14.0 + drive * 5.0, 0.88 + drive * 0.12)
			if drive > 0.01 and pos.distance_squared_to(listener) < 210.0 * 210.0:
				_loop(wanted, train, "train_rails", 21.0, 210.0, -19.0 + drive * 14.0, 0.68 + drive * 0.36)
	var fires: Array[Node3D] = []
	for group in [&"ambient_fire", &"ambient_flare"]:
		for source: Node3D in get_tree().get_nodes_in_group(group):
			if not level.is_ancestor_of(source) or not source.is_visible_in_tree():
				continue
			var reach := 185.0 if group == &"ambient_flare" else 72.0
			if listener.distance_squared_to(source.global_position) < reach * reach:
				fires.append(source)
	fires.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(listener) < b.global_position.distance_squared_to(listener))
	for source in fires:
		if wanted.size() >= MAX_LOOPS:
			break
		var flare := source.is_in_group(&"ambient_flare")
		_loop(wanted, source, "flare" if flare else "fire", 23.0 if flare else 8.0,
				185.0 if flare else 72.0, -11.0 if flare else -8.0)
	for key in _voices.keys():
		if not wanted.has(key) or not is_instance_valid(_voices[key]):
			if is_instance_valid(_voices[key]):
				_voices[key].stop()
				_voices[key].queue_free()
			_voices.erase(key)
	_next_shot -= elapsed
	if _next_shot > 0.0 or (is_instance_valid(_shot) and _shot.playing):
		return
	_next_shot = 1.0
	if not near.is_empty():
		_event(near[_random.randi_range(0, near.size() - 1)], BIRDS, -10.0)
	elif _biome_key == "oilrig" and _random.randf() < 0.35:
		_event(listener + Vector3(34, 7, -18).rotated(Vector3.UP, _random.randf() * TAU), ["gull"], -13.0)
	else:
		var closest := 95.0 * 95.0
		var anchor := Vector3.ZERO
		if is_instance_valid(_crane):
			anchor = _crane.global_position
			closest = minf(closest, anchor.distance_squared_to(listener))
		for p in _steel:
			var d := p.distance_squared_to(listener)
			if d < closest:
				closest = d
				anchor = p
		if closest < 95.0 * 95.0:
			_event(anchor, CREAKS, -11.0)


func _loop(wanted: Dictionary, host: Node, cue: String, unit: float, reach: float,
		gain: float, pitch := 1.0, at := Vector3.ZERO) -> void:
	if wanted.size() >= MAX_LOOPS:
		return
	var key: Variant = cue
	if cue in ["fire", "flare"]:
		key = host.get_instance_id()
	wanted[key] = true
	var voice: AudioStreamPlayer3D
	if is_instance_valid(_voices.get(key)):
		voice = _voices[key]
	if not is_instance_valid(voice):
		var stream := _stream(cue)
		if stream == null:
			return
		voice = _spatial(host, unit, reach)
		if host.is_in_group(&"ambient_train"):
			voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		if host == self:
			voice.global_position = at
		voice.stream = stream
		voice.pitch_scale = pitch
		voice.volume_db = -55.0
		voice.play(_random.randf() * stream.get_length())
		voice.create_tween().tween_property(voice, "volume_db", gain, 0.12)
		_voices[key] = voice
	else:
		if host == self and voice.global_position != at:
			voice.create_tween().tween_property(voice, "global_position", at, TICK)
		voice.pitch_scale = lerpf(voice.pitch_scale, pitch, 0.55)
		voice.volume_db = lerpf(voice.volume_db, gain, 0.55)


func _process(delta: float) -> void:
	_tick += delta
	var paused := get_tree().paused
	if _tick >= TICK and not paused:
		var level := get_parent()
		if not _indexed and ("is_level_ready" not in level or level.get("is_level_ready")):
			_index_map(level)
		var listener := level.get_node_or_null("Drone/AudioListener3D") as AudioListener3D
		var camera := get_viewport().get_camera_3d()
		var operator := camera != null and camera.name == &"OperatorCamera"
		if listener and (operator != _operator or (operator and listener.is_current())):
			if operator:
				listener.clear_current()
			else:
				listener.make_current()
		_operator = operator
		var ear: Node3D = listener if listener and listener.is_current() else camera
		if ear:
			var pos := ear.global_position
			var ground := float(_surface_h_fn.call(pos.x, pos.z)) if _surface_h_fn.is_valid() else 0.0
			_altitude = smoothstep(10.0, 95.0, pos.y - ground)
			_mix(pos, _tick)
		_tick = 0.0
	var gain := (-9.0 if paused else 0.0) + (2.0 if _operator else 0.0)
	var k := minf(1.0, delta * 5.0)
	if _player:
		_player.volume_db = lerpf(_player.volume_db, _base_db + gain - _altitude * 5.0, k)
	if _wind:
		if _altitude > 0.01 and not _wind.playing:
			_wind.play()
		_wind.volume_db = lerpf(_wind.volume_db, -50.0 + 36.0 * _altitude + gain, k)
		if _wind.playing and _altitude < 0.005 and _wind.volume_db <= -47.9:
			_wind.stop()
