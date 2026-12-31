## Authored Blender hit-reaction VFX, one GLB per target class.
##
## Every scene contains a single "Hit" animation (flash, debris, sparks,
## dust/smoke and class-specific fragments).  A small active-effect budget keeps
## a rocket barrage from spawning dozens of multi-draw-call scenes at once.
class_name HitFx
extends RefCounted

const INFANTRY_SCENE := preload("res://Assets/combat/hit_infantry.glb")
const TANK_SCENE := preload("res://Assets/combat/hit_tank.glb")
const BMP_SCENE := preload("res://Assets/combat/hit_bmp.glb")
const APC_SCENE := preload("res://Assets/combat/hit_apc.glb")
const TRUCK_SCENE := preload("res://Assets/combat/hit_truck.glb")
const SAM_SCENE := preload("res://Assets/combat/hit_sam.glb")
const HELI_SCENE := preload("res://Assets/combat/hit_heli.glb")
const SHAHED_SCENE := preload("res://Assets/combat/hit_shahed.glb")
const VEHICLE_SCENE := preload("res://Assets/combat/hit_vehicle.glb")

const MAX_ACTIVE := 16
const MAX_ACTIVE_LOW := 12
const POOL_PER_KIND := 6
static var _pool: Dictionary = {}
static var _active_list: Array = []
static var _process_cache: Dictionary = {}
static var _spark_texture: Texture2D = null
static var _smoke_texture: Texture2D = null
static var _dust_texture: Texture2D = null
static var _burst_quad_add: Dictionary = {}
static var _burst_quad_mix: Dictionary = {}


static func clear_level_pools() -> void:
	for arr in _pool.values():
		if arr is Array:
			for n in (arr as Array):
				if n != null and is_instance_valid(n):
					(n as Node).queue_free()
	_pool.clear()
	_active_list.clear()


static func clear_caches() -> void:
	clear_level_pools()
	_process_cache.clear()
	_spark_texture = null
	_smoke_texture = null
	_dust_texture = null
	_burst_quad_add.clear()
	_burst_quad_mix.clear()


static func _ensure_textures() -> void:
	if _spark_texture == null:
		_spark_texture = _radial_texture([
			Color(1.0, 1.0, 0.95, 1.0),
			Color(1.0, 0.62, 0.16, 0.9),
			Color(1.0, 0.25, 0.02, 0.0),
		])
		_smoke_texture = _radial_texture([
			Color(1.0, 1.0, 1.0, 0.75),
			Color(0.55, 0.55, 0.55, 0.30),
			Color(0.2, 0.2, 0.2, 0.0),
		])
		_dust_texture = _radial_texture([
			Color(0.82, 0.69, 0.48, 0.65),
			Color(0.48, 0.38, 0.25, 0.25),
			Color(0.2, 0.15, 0.10, 0.0),
		])


static func _cached_burst_quad(tex: Texture2D, additive: bool) -> QuadMesh:
	var key := tex.get_instance_id() if tex != null else 0
	var table := _burst_quad_add if additive else _burst_quad_mix
	if table.has(key):
		return table[key] as QuadMesh
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = mat
	table[key] = quad
	return quad


static func prewarm(parent: Node = null) -> void:
	_ensure_textures()
	_cached_burst_quad(_spark_texture, true)
	_cached_burst_quad(_smoke_texture, false)
	_cached_burst_quad(_dust_texture, false)
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var root := Explosion.vfx_pool_root(parent)
	if root == null:
		return
	for kind in ["infantry", "tank", "truck", "vehicle"]:
		var list: Array = _pool.get(kind, [])
		list = list.filter(func(n) -> bool: return is_instance_valid(n))
		_pool[kind] = list
		if not list.is_empty():
			continue
		var fx := _make_fx(kind)
		if fx == null:
			continue
		root.add_child(fx)
		fx.visible = false
		_spawn_particles(fx, kind, 1.0)
		_set_particles_emitting(fx, false)
		fx.set_meta("hitfx_pooled", true)
		list.append(fx)


static func _max_active() -> int:
	if QualityManager.get_active_level() == QualityManager.Level.LOW:
		return MAX_ACTIVE_LOW
	return MAX_ACTIVE


static func _live_active_count() -> int:
	_active_list = _active_list.filter(func(n) -> bool:
		return is_instance_valid(n) and not bool((n as Node).get_meta("hitfx_pooled", false)))
	return _active_list.size()


static func _make_fx(kind: String) -> Node3D:
	var packed := scene_for(kind)
	if packed == null:
		return null
	var fx := packed.instantiate() as Node3D
	if fx == null:
		return null
	fx.set_meta("hitfx_kind", kind)
	var ap := _find_player(fx)
	if ap != null:
		ap.animation_finished.connect(func(_name: String) -> void:
			if is_instance_valid(fx):
				_release(fx))
	return fx


static func _find_player(fx: Node) -> AnimationPlayer:
	var players := fx.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return null
	return players[0] as AnimationPlayer


static func _set_particles_emitting(fx: Node, on: bool) -> void:
	for node in fx.find_children("*", "GPUParticles3D", true, false):
		var gp := node as GPUParticles3D
		if on:
			gp.restart()
		gp.emitting = on


static func _release(fx: Node3D) -> void:
	if bool(fx.get_meta("hitfx_pooled", false)):
		return
	var tw = fx.get_meta("hitfx_tween", null)
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	var ap := _find_player(fx)
	if ap != null:
		ap.stop()
	_set_particles_emitting(fx, false)
	var light := fx.get_meta("hitfx_light", null) as OmniLight3D
	if light != null and is_instance_valid(light):
		light.visible = false
	fx.visible = false
	var kind := String(fx.get_meta("hitfx_kind", "vehicle"))
	var root: Node3D = Explosion.vfx_pool_root(fx) if fx.is_inside_tree() else null
	var list: Array = _pool.get(kind, [])
	list = list.filter(func(n) -> bool: return is_instance_valid(n))
	_pool[kind] = list
	if root == null or list.size() >= POOL_PER_KIND:
		fx.queue_free()
		return
	if not is_instance_valid(fx):
		return
	fx.set_meta("hitfx_pooled", true)
	if fx.is_inside_tree() and fx.get_parent() != root:
		fx.call_deferred("reparent", root, false)
	list.append(fx)


static func scene_for(kind: String) -> PackedScene:
	match kind:
		"infantry":
			return INFANTRY_SCENE
		"tank":
			return TANK_SCENE
		"bmp":
			return BMP_SCENE
		"apc":
			return APC_SCENE
		"truck":
			return TRUCK_SCENE
		"sam":
			return SAM_SCENE
		"heli":
			return HELI_SCENE
		"shahed":
			return SHAHED_SCENE
		_:
			return VEHICLE_SCENE


static func spawn(parent: Node, world_position: Vector3, kind: String = "vehicle",
		scale_mult: float = 1.0, power: float = 1.0) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var tree := parent.get_tree()
	if tree == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	if _live_active_count() >= _max_active():
		return
	var pw := clampf(power, 0.25, 1.0)
	var fx: Node3D = null
	var list: Array = _pool.get(kind, [])
	while not list.is_empty() and fx == null:
		var cand = list.pop_back()
		if is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion() \
				and (cand as Node).is_inside_tree():
			fx = cand as Node3D
	_pool[kind] = list
	if fx != null:
		fx.set_meta("hitfx_pooled", false)
		fx.reparent(parent, false)
		fx.visible = true
	else:
		fx = _make_fx(kind)
		if fx == null:
			return
		parent.add_child(fx)
	_active_list.append(fx)
	fx.global_position = world_position
	var base_scale := 1.0
	match kind:
		"tank":
			base_scale = 2.0
		"bmp":
			base_scale = 1.8
		"apc":
			base_scale = 1.8
		"truck":
			base_scale = 1.6
		"sam":
			base_scale = 1.8
		"heli":
			base_scale = 2.2
		"shahed":
			base_scale = 1.5
		"infantry":
			base_scale = 1.3
	fx.scale = Vector3.ONE * scale_mult * base_scale * pw
	_spawn_particles(fx, kind, pw)
	_set_particles_emitting(fx, true)
	_arm_light(fx, pw)
	var gen := int(fx.get_meta("hitfx_gen", 0)) + 1
	fx.set_meta("hitfx_gen", gen)
	var ap := _find_player(fx)
	var duration := 1.2
	if ap != null:
		var names := ap.get_animation_list()
		ap.stop()
		if names.has("Hit"):
			ap.play("Hit")
		elif not names.is_empty():
			ap.play(names[0])
		duration = 6.0
	var t := tree.create_timer(duration)
	t.timeout.connect(func() -> void:
		if is_instance_valid(fx) and int(fx.get_meta("hitfx_gen", 0)) == gen:
			_release(fx))


## Engine-side particle layer around the authored GLB: soft smoke, dust and
## additive sparks.  The Blender scene supplies the big readable fragments and
## flash; these particles give the hit the fine, high-frame-rate detail that a
## small GLB cannot carry efficiently.  Built once per pooled effect.
static func _spawn_particles(fx: Node3D, kind: String, power: float = 1.0) -> void:
	if bool(fx.get_meta("hitfx_particles", false)):
		return
	fx.set_meta("hitfx_particles", true)
	_ensure_textures()
	var is_inf := kind == "infantry"
	var low_q := QualityManager.get_active_level() == QualityManager.Level.LOW
	var count_mult := 0.55 if low_q else 1.0
	var spark_amount := maxi(3, int((10 if is_inf else 18) * (0.45 + 0.55 * power) * count_mult))
	var smoke_amount := maxi(3, int((7 if is_inf else 10) * (0.45 + 0.55 * power) * count_mult))
	var dust_amount := maxi(3, int((8 if is_inf else 14) * (0.45 + 0.55 * power) * count_mult))
	_particle_burst(fx, spark_amount, 0.55, Color(1.0, 0.55, 0.10, 1.0),
			_spark_texture, 3.5, 9.0, Vector3(0, -7.0, 0),
			0.05, 0.12, true)
	_particle_burst(fx, smoke_amount, 1.5, Color(0.32, 0.32, 0.31, 0.55),
			_smoke_texture, 0.8, 2.4, Vector3(0, 1.2, 0),
			0.5, 1.1, false)
	_particle_burst(fx, dust_amount, 1.0, Color(0.55, 0.43, 0.28, 0.55),
			_dust_texture, 1.0, 3.2, Vector3(0, -1.6, 0),
			0.35, 0.8, false)
	if not low_q:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.42, 0.08)
		light.shadow_enabled = false
		light.light_energy = 0.0
		light.omni_range = (9.0 if not is_inf else 4.0)
		fx.add_child(light)
		fx.set_meta("hitfx_light", light)


static func _arm_light(fx: Node3D, power: float) -> void:
	var light := fx.get_meta("hitfx_light", null) as OmniLight3D
	if light == null or not is_instance_valid(light):
		return
	var is_inf := String(fx.get_meta("hitfx_kind", "")) == "infantry"
	var old = fx.get_meta("hitfx_tween", null)
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	light.visible = true
	light.light_energy = 2.4 * power
	light.omni_range = (9.0 if not is_inf else 4.0) * (0.6 + 0.4 * power)
	var tw := fx.create_tween()
	fx.set_meta("hitfx_tween", tw)
	tw.tween_property(light, "light_energy", 0.0, 0.30)
	tw.tween_callback(light.hide)


static func _radial_texture(colors: Array) -> GradientTexture2D:
	var grad := Gradient.new()
	var offsets := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in range(colors.size()):
		offsets.append(float(i) / float(maxi(colors.size() - 1, 1)))
		cols.append(colors[i] as Color)
	grad.offsets = offsets
	grad.colors = cols
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


static func _particle_burst(parent: Node3D, amount: int, lifetime: float,
		color: Color, tex: Texture2D, speed_min: float, speed_max: float,
		gravity: Vector3, size_min: float, size_max: float,
		additive: bool) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.randomness = 0.45
	particles.fixed_fps = 30
	particles.local_coords = false
	var process_key := "%s_%s_%s_%s_%s_%s_%s_%s" % [str(color), str(speed_min), str(speed_max),
			str(gravity), str(size_min), str(size_max), str(lifetime), str(additive)]
	var process: ParticleProcessMaterial = _process_cache.get(process_key)
	if process == null:
		process = ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = 0.30
		process.direction = Vector3(0.0, 1.0, 0.0)
		process.spread = 180.0
		process.initial_velocity_min = speed_min
		process.initial_velocity_max = speed_max
		process.gravity = gravity
		process.scale_min = size_min
		process.scale_max = size_max
		process.color = color
		process.damping_min = 1.0
		process.damping_max = 3.5
		process.angle_min = 0.0
		process.angle_max = 360.0
		process.lifetime_randomness = 0.24
		process.color_ramp = preload("res://scripts/util/particle_profiles.gd").embers() if additive else preload("res://scripts/util/particle_profiles.gd").fade()
		if not additive:
			process.scale_curve = preload("res://scripts/util/particle_profiles.gd").expansion()
		process.angular_velocity_min = -180.0
		process.angular_velocity_max = 180.0
		_process_cache[process_key] = process
	particles.process_material = process
	particles.draw_pass_1 = _cached_burst_quad(tex, additive)
	var reach := 0.4 + speed_max * lifetime + 0.5 * gravity.length() * lifetime * lifetime + size_max
	particles.visibility_aabb = AABB(-Vector3.ONE * reach, Vector3.ONE * (2.0 * reach))
	parent.add_child(particles)
	particles.emitting = true
