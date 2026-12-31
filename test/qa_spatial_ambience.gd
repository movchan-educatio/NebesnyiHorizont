extends Node3D

## Exercise the actual Ogg imports and spatial scheduler with the dummy audio driver.
const Mixer := preload("res://scripts/util/map_ambience_player.gd")
const Profiles := preload("res://scripts/util/particle_profiles.gd")
const Field := preload("res://combat/field_effect.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var loops := ["airport", "forest", "oilrig", "ruins", "altitude", "canopy",
			"fire", "flare", "train_rails", "train_body"]
	for cue in loops + Mixer.BIRDS + Mixer.CREAKS + ["gull"]:
		var audio := load(Mixer.BANK + cue + ".ogg") as AudioStreamOggVorbis
		check(audio != null and audio.get_length() > 2.5 and audio.loop == loops.has(cue), cue)
	for level in ["Level", "BigLevel", "CourseLevel", "AirportLevel", "RuinsLevel", "LisLevel", "OilRigLevel"]:
		var packed := load("res://sceneries/" + level + ".tscn") as PackedScene
		check(packed != null, level)
		if packed != null:
			var instance := packed.instantiate()
			check(instance != null, "instantiate " + level)
			instance.free()
	for path in ["shaders/ruins_barrel_fire", "shaders/ruins_plume_fx", "shaders/airport_heat_haze",
			"shaders/shockwave_ring", "shaders/downwash_ripple", "maps/oil_rig/shaders/flame"]:
		var shader := load("res://" + path + ".gdshader") as Shader
		check(shader != null and not shader.get_shader_uniform_list().is_empty(), path)
	check(Profiles.expansion().curve.sample(0.8) > 1.2, "unclipped expansion")
	check(Profiles.embers().gradient.sample(1.0).a == 0.0, "ember fade")
	check(Profiles.smoke().gradient.sample(1.0).a == 0.0, "smoke fade")
	var mixer := Mixer.new()
	add_child(mixer)
	mixer.set_process(false)
	mixer._start_biome("ruins")
	check(mixer._player.bus == &"Ambience", "bus")
	var train := Node3D.new()
	add_child(train)
	train.add_to_group(&"ambient_train")
	mixer._mix(Vector3.ZERO, 0.2)
	check(mixer._voices.has("train_body") and not mixer._voices.has("train_rails"), "idle")
	train.position.x += 2.4
	mixer._mix(Vector3.ZERO, 0.2)
	var rails := mixer._voices.get("train_rails") as AudioStreamPlayer3D
	check(rails != null and rails.get_parent() == train and rails.doppler_tracking ==
			AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP, "moving train")
	train.free()
	mixer._mix(Vector3.ZERO, 0.2)
	check(mixer._voices.is_empty(), "removed train")
	var field := Field.spawn(self, Vector3.ZERO, Field.Mode.WRECK)
	mixer._mix(Vector3.ZERO, 0.2)
	check(mixer._voices.has(field.get_instance_id()), "wreck")
	for i in range(9):
		var flame := Node3D.new()
		add_child(flame)
		flame.position.x = 1.0 + i
		flame.add_to_group(&"ambient_fire")
	mixer._mix(Vector3.ZERO, 0.2)
	check(mixer._voices.size() == Mixer.MAX_LOOPS, "voice budget")
	mixer._mix(Vector3.ONE * 500.0, 0.2)
	check(mixer._voices.is_empty(), "range stop")
	mixer._start_biome("forest")
	mixer._trees.append(Vector3(180, 8, 0))
	mixer._next_shot = 0
	mixer._mix(Vector3(180, 0, 0), 0.2)
	check(mixer._voices.has("canopy") and mixer._previous in Mixer.BIRDS, "forest")
	mixer._start_biome("airport")
	mixer._steel.append(Vector3(160, 9, 0))
	mixer._next_shot = 0
	mixer._mix(Vector3(160, 0, 0), 0.2)
	check(mixer._previous in Mixer.CREAKS, "hangar")
	mixer._start_biome("oilrig")
	var flare := Node3D.new()
	add_child(flare)
	flare.position.y = 130.0
	flare.add_to_group(&"ambient_flare")
	mixer._mix(Vector3.UP * 130, 0.2)
	check(mixer._voices.has(flare.get_instance_id()), "gas flare")
	var drone := Node3D.new()
	drone.name = "Drone"
	add_child(drone)
	var ears := AudioListener3D.new()
	ears.name = "AudioListener3D"
	drone.add_child(ears)
	ears.make_current()
	var cam := Camera3D.new()
	cam.name = "OperatorCamera"
	add_child(cam)
	cam.make_current()
	mixer._process(0.2)
	check(not ears.is_current(), "operator listener")
	cam.name = "FPVCamera"
	drone.position.y = 120.0
	mixer._process(0.2)
	check(ears.is_current() and mixer._altitude > 0.9, "FPV listener")
	mixer.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("[SPATIAL] 18 cues, 7 scenes, 6 shaders, voice lifecycle, curves. Failures=", failures)
	get_tree().quit(1 if failures else 0)
