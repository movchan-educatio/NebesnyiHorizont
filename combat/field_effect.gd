extends VisibleOnScreenNotifier3D
## World-space GPU particles. The anchor may follow an airframe, but emitted
## particles remain in its wake. Shared immutable draw/process resources.
enum Mode { WRECK, TRAIL, DAMAGE, BREAK, BLAST, HIT }
enum Layer { SMOKE, CORE, FLAME, SPARKS, DUST, CHUNKS, FLASH }
const COUNTS := [16, 7, 11, 8, 9, 10, 3]
const LIFE := [3.4, 0.46, 0.86, 1.15, 1.75, 1.35, 0.22]
const LAYERS := [
	[Layer.SMOKE, Layer.CORE, Layer.FLAME, Layer.SPARKS],
	[Layer.SMOKE, Layer.FLAME, Layer.SPARKS],
	[Layer.SMOKE, Layer.SPARKS],
	[Layer.DUST, Layer.CHUNKS],
	[Layer.FLASH, Layer.CHUNKS, Layer.SPARKS, Layer.SMOKE],
	[Layer.SPARKS, Layer.FLASH]
]
const DURATION := [32.0, 14.0, 5.2, 2.0, 3.6, 1.3]
var _mode: int
var _age := 0.0
var _next_check := 0.05
var _sources: Array[GPUParticles3D] = []
var _headless := DisplayServer.get_name() == "headless"


static func spawn(host: Node3D, at: Vector3, mode: Mode, size := 1.0) -> Node3D:
	var tree := host.get_tree()
	if tree == null:
		return null
	var key := &"field_bursts" if mode >= Mode.BREAK else &"field_plumes"
	var number := tree.get_node_count_in_group(key)
	if number >= 8 or (mode == Mode.DAMAGE and number >= 3):
		return null
	var fx := new()
	fx.name = "FieldEffect"
	fx._mode = mode
	fx.aabb = AABB(Vector3(-18, -15, -18), Vector3(36, 52, 36))
	host.add_child(fx)
	fx.add_to_group(key)
	fx.global_transform = Transform3D(Basis.IDENTITY, at)
	fx._build(size)
	if mode in [Mode.WRECK, Mode.TRAIL]:
		fx.add_to_group(&"ambient_fire")
	return fx


static func prepare(root: Node) -> void:
	if not root.has_meta(&"combat_particles"):
		root.set_meta(&"combat_particles", {&"soot": _soot()})


func _build(size: float) -> void:
	var root := preload("res://combat/field_visuals.gd").level_for(self)
	if root == null:
		root = get_tree().root
	prepare(root)
	var cache: Dictionary = root.get_meta(&"combat_particles")
	var burst := _mode >= Mode.BREAK
	for layer: int in LAYERS[_mode]:
		var p := GPUParticles3D.new()
		p.name = Layer.keys()[layer]
		if _mode == Mode.WRECK and layer == Layer.SMOKE:
			p.position.y = size * 1.42
		p.emitting = false
		p.amount = COUNTS[layer] if _mode != Mode.DAMAGE else 5
		p.lifetime = LIFE[layer]
		p.local_coords = false
		p.fixed_fps = 30
		p.visibility_aabb = aabb
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.one_shot = burst
		p.explosiveness = 0.98 if burst else 0.0
		p.randomness = 0.22
		var small := _mode == Mode.DAMAGE or _mode == Mode.HIT
		var scale_bin := clampi(roundi(size * 2.0), 1, 4)
		var key := layer + 8 * scale_bin + (64 if small else 0) + (128 if burst else 0)
		if not cache.has(key):
			cache[key] = _resources(layer, scale_bin * 0.5 * (0.42 if small else 1.0), burst, cache[&"soot"])
		p.process_material = cache[key][0]
		p.draw_pass_1 = cache[key][1]
		add_child(p)
		_sources.append(p)
		if _mode == Mode.WRECK and layer != Layer.SMOKE:
			p.preprocess = 0.34
		p.emitting = true


static func _soot() -> Texture2D:
	# Dense middle, ragged translucent rim. Generate once per level.
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.086
	noise.fractal_octaves = 3
	for y in 64:
		for x in 64:
			var n := noise.get_noise_2d(x, y)
			var r := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var opacity := 1.0 - smoothstep(0.24, 0.94, r + n * 0.22)
			var shade := 0.82 + 0.18 * n
			img.set_pixel(x, y, Color(shade, shade, shade, opacity * shade))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _resources(layer: int, size: float, burst: bool, soot: Texture2D) -> Array:
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.56 * size
	process.spread = 23.0
	process.gravity = Vector3(0.38, 1.65, -0.12)
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 2.1
	var quad := QuadMesh.new()
	var draw: Mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = DestructionFx.create_cloud_puff_texture()
	quad.material = mat
	var start := Color(0.065, 0.057, 0.051, 0.92)
	var mid := Color(0.19, 0.18, 0.17, 0.78)
	var widths := Vector3(0.32, 0.75, 1.0)
	var diameter := 7.5
	match layer:
		Layer.SMOKE, Layer.DUST:
			process.angle_max = 360.0
			process.angular_velocity_min = -68.0
			process.angular_velocity_max = 68.0
			if layer == Layer.SMOKE:
				start.a = 0.65
				mat.albedo_texture = soot
				process.gravity = Vector3(0.74, 2.25, -0.38)
				process.initial_velocity_min = 1.7
				process.initial_velocity_max = 3.3
			if layer == Layer.DUST:
				start = Color(0.46, 0.37, 0.26, 0.95)
				mid = Color(0.76, 0.68, 0.54, 0.72)
				process.spread = 78.0
				process.gravity = Vector3(0.3, -0.55, 0.0)
				process.initial_velocity_max = 3.8
		Layer.CORE, Layer.FLAME, Layer.FLASH:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.render_priority = 1
			start = Color(2.4, 1.91, 0.95, 1.0)
			mid = Color(1.65, 0.29, 0.025, 0.89)
			widths = Vector3(0.62, 1.0, 0.06)
			diameter = 3.65
			if layer == Layer.FLAME:
				mat.albedo_texture = DestructionFx._flame_texture()
				quad.size = Vector2(1.14, 1.85)
				process.initial_velocity_max = 4.8
				process.angle_min = -18.0
				process.angle_max = 18.0
				mid = Color(1.0, 0.19, 0.012, 0.88)
			elif layer == Layer.FLASH:
				diameter = 9.5
				widths = Vector3(0.9, 1.0, 0.1)
		Layer.SPARKS, Layer.CHUNKS:
			process.spread = 69.0
			process.initial_velocity_min = 3.8
			process.initial_velocity_max = 10.5 if burst else 6.0
			process.gravity = Vector3(0, -13.5 if burst else -2.0, 0)
			if layer == Layer.CHUNKS:
				draw = DestructionFx.debris_mesh().duplicate() as Mesh
				var charred := StandardMaterial3D.new()
				charred.albedo_color = Color(0.18, 0.16, 0.14)
				charred.roughness = 0.93
				draw.surface_set_material(0, charred)
				process.angular_velocity_min = -485.0
				process.angular_velocity_max = 680.0
				process.particle_flag_rotate_y = true
				widths = Vector3(1, 1, 0)
				diameter = 1.8
				start = Color.WHITE
				mid = start
			else:
				mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				mat.albedo_texture = DestructionFx._texture("spark")
				quad.size = Vector2(0.70, 1.85)
				start = Color(2.7, 1.4, 0.38)
				mid = Color(1.7, 0.45, 0.07)
				widths = Vector3(1, 0.85, 0.12)
				diameter = 0.16
	process.lifetime_randomness = 0.24 if layer != Layer.FLASH else 0.08
	process.scale_min = size * diameter * 0.62
	process.scale_max = size * diameter
	var curve := Curve.new()
	curve.add_point(Vector2(0, widths.x))
	curve.add_point(Vector2(0.42, widths.y))
	curve.add_point(Vector2(1, widths.z))
	var shape := CurveTexture.new()
	shape.curve = curve
	process.scale_curve = shape
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	colors.colors = PackedColorArray([start, mid, Color(mid, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = colors
	process.color_ramp = ramp
	if layer == Layer.SMOKE:
		process.color_ramp = preload("res://scripts/util/particle_profiles.gd").smoke()
	elif layer in [Layer.CORE, Layer.FLAME, Layer.SPARKS]:
		colors.offsets = PackedFloat32Array([0.0, 0.32, 0.72, 1.0])
		colors.colors = PackedColorArray([start, mid, Color(0.68, 0.085, 0.012, 0.38), Color(0.28, 0.02, 0.005, 0.0)])
	return [process, draw]


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION[_mode]:
		queue_free()
		return
	if _age < _next_check:
		return
	_next_check = _age + 0.2
	var cam := get_viewport().get_camera_3d()
	var d2 := global_position.distance_squared_to(cam.global_position) if cam else 0.0
	var active := (_headless or cam == null or is_on_screen()) and d2 < 360000.0
	var far := d2 > 32400.0
	var fade := 1.0 - smoothstep(17.0, 25.0, _age)
	if _mode == Mode.WRECK and fade <= 0.01 and is_in_group(&"ambient_fire"):
		remove_from_group(&"ambient_fire")
	for i in _sources.size():
		var p := _sources[i]
		var layer: int = LAYERS[_mode][i]
		var enabled := active and (not far or layer != Layer.SPARKS)
		p.visible = enabled
		p.speed_scale = 1.0 if enabled else 0.0
		var hz := 15 if far else 30
		if p.fixed_fps != hz:
			p.fixed_fps = hz
		if p.one_shot:
			continue
		var intensity := 0.4 if far else 1.0
		if _mode == Mode.WRECK:
			intensity *= (0.22 + 0.78 * fade) if layer == Layer.SMOKE else fade
		p.amount_ratio = intensity
		p.emitting = enabled and intensity > 0.01 and _age < DURATION[_mode] - p.lifetime
