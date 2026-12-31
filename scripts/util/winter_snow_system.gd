class_name WinterSnowSystem
extends Node3D
## Reusable winter snow system for Airport & City/Ruins maps:
##  1. GPU-driven falling snowflakes following the active camera
##  2. Ground/roof snow mantle tint + MultiMesh 3D snowdrifts
##  3. Winter wind loop & snow-touchdown crunch audio
##  4. Persistent vehicle snow tracks (1-draw-call MultiMeshInstance3D ring buffer)

const MAX_TRACK_STAMPS := 480
const TRACK_STEP_DIST := 1.15

static var _snowflake_tex_cache: ImageTexture = null
static var _snow_quad_cache: QuadMesh = null
static var _track_quad_cache: PlaneMesh = null
static var _wind_stream_cache: AudioStream = null
static var _crunch_stream_cache: AudioStream = null
static var _audio_streams_checked := false


static func clear_static_caches() -> void:
	_snowflake_tex_cache = null
	_snow_quad_cache = null
	_track_quad_cache = null
	_wind_stream_cache = null
	_crunch_stream_cache = null
	_audio_streams_checked = false

var _surface_h_fn: Callable = Callable()
var _snow_particles: GPUParticles3D = null
var _snow_far_particles: GPUParticles3D = null
var _wind_player: AudioStreamPlayer = null
var _crunch_player: AudioStreamPlayer = null
var _track_mm: MultiMesh = null
var _track_mmi: MultiMeshInstance3D = null
var _track_has_stamps := false
var _track_cursor := 0
var _veh_last_pos: Dictionary = {}
var _tick_accum := 0.0
var _crunch_cd := 0.0
var _was_airborne := true
var _drone_ref: WeakRef = null


static func attach(level: Node3D, surface_h_fn: Callable, intensity: float = 1.0) -> Node3D:
	if level == null or not is_instance_valid(level):
		return null
	var existing := level.get_node_or_null("WinterSnowSystem") as Node3D
	if existing != null:
		if surface_h_fn.is_valid():
			existing._surface_h_fn = surface_h_fn
		return existing
	var cls := load("res://scripts/util/winter_snow_system.gd") as GDScript
	var sys: Node3D = cls.new()
	sys.name = "WinterSnowSystem"
	sys._surface_h_fn = surface_h_fn
	level.add_child(sys)
	sys._setup_snow_particles(intensity)
	# Keep authored PBR terrain/building textures crisp (no milky bleaching or SphereMesh pancakes)
	sys._setup_vehicle_tracks()
	sys._setup_audio()
	return sys


func _setup_snow_particles(intensity: float) -> void:
	var eco := Graphics != null and Graphics.has_method("is_eco_mode") and Graphics.is_eco_mode()
	var mobile := QualityManager.is_mobile_renderer()
	var low_or_eco := eco or mobile or QualityManager.get_active_level() == QualityManager.Level.LOW
	var base_count := 220.0 if mobile else (260.0 if eco else 540.0)
	var count := int(roundf(base_count * clampf(intensity, 0.5, 1.6)))
	var p := GPUParticles3D.new()
	p.name = "SnowfallParticles"
	p.amount = maxi(count, 120)
	p.lifetime = 5.4
	p.preprocess = 0.0 if (OS.get_name() in ["iOS", "Android"] or mobile) else 2.5
	p.visibility_aabb = AABB(Vector3(-42, -24, -42), Vector3(84, 48, 84))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(36.0, 14.0, 36.0)
	pm.direction = Vector3(0.35, -1.0, 0.22).normalized()
	pm.spread = 18.0
	pm.gravity = Vector3(1.3, -2.8, 0.7)
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.scale_min = 0.07
	pm.scale_max = 0.16
	pm.color_ramp = preload("res://scripts/util/particle_profiles.gd").fade()
	pm.lifetime_randomness = 0.18
	pm.turbulence_enabled = not low_or_eco
	pm.turbulence_noise_strength = 0.85
	pm.turbulence_noise_scale = 2.5
	p.process_material = pm

	var quad := _get_snow_quad()
	p.draw_pass_1 = quad

	add_child(p)
	_snow_particles = p

	# Second wide-volume distant snowfall layer for rich PC-grade winter depth (skip on mobile/eco)
	if not eco and not mobile:
		var pf := GPUParticles3D.new()
		pf.name = "SnowfallFarParticles"
		pf.amount = int(roundf(340.0 * clampf(intensity, 0.5, 1.6)))
		pf.lifetime = 6.8
		pf.preprocess = 0.0 if (OS.get_name() in ["iOS", "Android"]) else 3.0
		pf.visibility_aabb = AABB(Vector3(-85, -36, -85), Vector3(170, 72, 170))
		pf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pmf := pm.duplicate() as ParticleProcessMaterial
		pmf.emission_box_extents = Vector3(72.0, 22.0, 72.0)
		pmf.scale_min = 0.11
		pmf.scale_max = 0.24
		pf.process_material = pmf
		pf.draw_pass_1 = quad
		add_child(pf)
		_snow_far_particles = pf


static func _get_snow_quad() -> QuadMesh:
	if _snow_quad_cache != null:
		return _snow_quad_cache
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.88)
	mat.albedo_texture = _make_snowflake_texture()
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat
	_snow_quad_cache = quad
	return _snow_quad_cache


static func _make_snowflake_texture() -> ImageTexture:
	if _snowflake_tex_cache != null:
		return _snowflake_tex_cache
	var sz := 32
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var c := float(sz - 1) * 0.5
	var idx := 0
	for y in range(sz):
		var dy := float(y) - c
		for x in range(sz):
			var dx := float(x) - c
			var d := sqrt(dx * dx + dy * dy) / c
			var a := clampf(1.0 - smoothstep(0.25, 1.0, d), 0.0, 1.0)
			bytes[idx] = 245
			bytes[idx + 1] = 250
			bytes[idx + 2] = 255
			bytes[idx + 3] = clampi(int(roundf(a * a * 255.0)), 0, 255)
			idx += 4
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	_snowflake_tex_cache = ImageTexture.create_from_image(img)
	return _snowflake_tex_cache


func _apply_ground_and_roof_snow(level: Node3D) -> void:
	# Blend terrain, asphalt, roofs & exterior masonry gently toward crisp winter snow cover
	var visited_mats: Dictionary = {}
	for n in level.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lname := String(mi.name).to_lower()
		if lname.contains("drone") or lname.contains("vehicle") or lname.contains("soldier") \
				or lname.contains("gate") or lname.contains("ring") or lname.contains("beacon"):
			continue
		var is_ground := lname.contains("terrain") or lname.contains("steppe") or lname.contains("ground") \
				or lname.contains("apron") or lname.contains("asphalt") or lname.contains("road")
		var is_roof_or_bldg := lname.contains("roof") or lname.contains("terminal") or lname.contains("hangar") \
				or lname.contains("concrete") or lname.contains("block") or lname.contains("ruin")
		if not is_ground and not is_roof_or_bldg:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var mid := mat.get_instance_id()
			if visited_mats.has(mid):
				continue
			visited_mats[mid] = true
			var sm := mat as StandardMaterial3D
			var blend := 0.58 if is_ground else 0.28
			sm.albedo_color = sm.albedo_color.lerp(Color(0.88, 0.91, 0.96), blend)
			sm.roughness = clampf(sm.roughness, 0.72, 0.92)


func _build_snowdrifts(level: Node3D) -> void:
	if not _surface_h_fn.is_valid():
		return
	var count := 180
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 0.65
	mesh.radial_segments = 10
	mesh.rings = 5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.91, 0.94, 0.98)
	mat.roughness = 0.62
	mat.metallic = 0.0
	mat.metallic_specular = 0.68
	mesh.material = mat
	mm.mesh = mesh

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(level.name) + 7731
	for i in range(count):
		var ang := (float(i) / float(count)) * TAU + rng.randf_range(-0.18, 0.18)
		var dist := rng.randf_range(38.0, 420.0)
		var wx := cos(ang) * dist
		var wz := sin(ang) * dist
		var wy := float(_surface_h_fn.call(wx, wz))
		var sx := rng.randf_range(3.5, 9.5)
		var sy := rng.randf_range(0.35, 0.95)
		var sz := rng.randf_range(2.5, 7.0)
		var b := Basis.from_euler(Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)).scaled(Vector3(sx, sy, sz))
		mm.set_instance_transform(i, Transform3D(b, Vector3(wx, wy - sy * 0.28, wz)))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WinterSnowdrifts"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 520.0
	add_child(mmi)


func _setup_vehicle_tracks() -> void:
	_track_mm = MultiMesh.new()
	_track_mm.transform_format = MultiMesh.TRANSFORM_3D
	_track_mm.instance_count = MAX_TRACK_STAMPS
	if _track_quad_cache == null:
		var quad := PlaneMesh.new()
		quad.size = Vector2(0.58, 1.35)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.30, 0.34, 0.40, 0.72)
		mat.roughness = 0.95
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.render_priority = 1
		quad.material = mat
		_track_quad_cache = quad
	_track_mm.mesh = _track_quad_cache
	var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0, -500, 0))
	for i in range(MAX_TRACK_STAMPS):
		_track_mm.set_instance_transform(i, hidden)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VehicleSnowTracks"
	mmi.multimesh = _track_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 420.0
	# Keep hidden until at least one vehicle stamps a track (saves 1 empty transparent draw call).
	mmi.visible = false
	add_child(mmi)
	_track_mmi = mmi


func _load_wav(res_path: String) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var s := ResourceLoader.load(res_path) as AudioStream
		if s != null:
			return s
	if FileAccess.file_exists(res_path) and ClassDB.class_has_method(&"AudioStreamWAV", &"load_from_file"):
		return AudioStreamWAV.load_from_file(res_path)
	return null


func _setup_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _audio_streams_checked:
		_audio_streams_checked = true
		var st := _load_wav("res://Assets/Audio/SFX/Ambience/winter_wind_loop.wav")
		if st is AudioStreamWAV:
			var wav := (st as AudioStreamWAV).duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bps := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch := 2 if wav.stereo else 1
			var fb := maxi(bps * ch, 1)
			wav.loop_end = maxi(1, int(wav.data.size() / fb))
			st = wav
		_wind_stream_cache = st
		_crunch_stream_cache = _load_wav("res://Assets/Audio/SFX/Ambience/snow_crunch.wav")
	if _wind_stream_cache != null:
		_wind_player = AudioStreamPlayer.new()
		_wind_player.name = "WinterWindAudio"
		_wind_player.stream = _wind_stream_cache
		_wind_player.bus = &"Wind" if AudioServer.get_bus_index(&"Wind") >= 0 else &"Master"
		_wind_player.volume_db = -21.5
		_wind_player.autoplay = true
		add_child(_wind_player)
	if _crunch_stream_cache != null:
		_crunch_player = AudioStreamPlayer.new()
		_crunch_player.name = "SnowCrunchAudio"
		_crunch_player.stream = _crunch_stream_cache
		_crunch_player.bus = &"Ambience" if AudioServer.get_bus_index(&"Ambience") >= 0 else (&"Wind" if AudioServer.get_bus_index(&"Wind") >= 0 else &"Master")
		_crunch_player.volume_db = -8.0
		add_child(_crunch_player)


func _process(delta: float) -> void:
	# Keep snowfall centered around the live camera
	if _snow_particles != null and is_instance_valid(_snow_particles):
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		if cam != null and is_instance_valid(cam):
			_snow_particles.global_position = cam.global_position + Vector3(0.0, 10.0, 0.0)

	# Snow touchdown crunch on drone landing
	if _crunch_cd > 0.0:
		_crunch_cd -= delta
	var parent_lvl := get_parent()
	if parent_lvl != null and _surface_h_fn.is_valid():
		var dr: Node3D = _drone_ref.get_ref() as Node3D if _drone_ref != null else null
		if dr == null or not is_instance_valid(dr):
			dr = parent_lvl.get_node_or_null("Drone") as Node3D
			_drone_ref = weakref(dr) if dr != null else null
		if dr != null:
			var dp := dr.global_position
			var gy := float(_surface_h_fn.call(dp.x, dp.z))
			var agl := dp.y - gy
			if agl > 1.2:
				_was_airborne = true
			elif _was_airborne and agl <= 0.42 and _crunch_cd <= 0.0:
				_was_airborne = false
				_crunch_cd = 0.85
				if _crunch_player != null and is_instance_valid(_crunch_player):
					_crunch_player.pitch_scale = randf_range(0.92, 1.08)
					_crunch_player.play()

	# Stamp persistent snow tracks behind moving vehicles
	_tick_accum += delta
	if _tick_accum < 0.14 or _track_mm == null or parent_lvl == null:
		return
	_tick_accum = 0.0
	var tree := parent_lvl.get_tree()
	if tree == null:
		return
	var vehicles := tree.get_nodes_in_group("vehicle")
	if vehicles.is_empty():
		return
	for v in vehicles:
		if not (v is Node3D) or not is_instance_valid(v):
			continue
		if v.get("is_destroyed") == true:
			continue
		var vn := v as Node3D
		var vid := vn.get_instance_id()
		var pos := vn.global_position
		var prev: Vector3 = _veh_last_pos.get(vid, pos)
		var flat_delta := Vector3(pos.x - prev.x, 0.0, pos.z - prev.z)
		if flat_delta.length() >= TRACK_STEP_DIST:
			_veh_last_pos[vid] = pos
			if not _track_has_stamps:
				_track_has_stamps = true
				if _track_mmi != null and is_instance_valid(_track_mmi):
					_track_mmi.visible = true
			var dir := flat_delta.normalized()
			var yaw := atan2(dir.x, dir.z)
			var right := Vector3(dir.z, 0.0, -dir.x)
			var mid := (pos + prev) * 0.5
			for side: float in [-1.05, 1.05]:
				var tp: Vector3 = mid + right * side
				var ty := float(_surface_h_fn.call(tp.x, tp.z)) + 0.05 if _surface_h_fn.is_valid() else (mid.y + 0.05)
				var xf := Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), Vector3(tp.x, ty, tp.z))
				_track_mm.set_instance_transform(_track_cursor, xf)
				_track_cursor = (_track_cursor + 1) % MAX_TRACK_STAMPS
		elif not _veh_last_pos.has(vid):
			_veh_last_pos[vid] = pos
