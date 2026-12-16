class_name PbrMapGraphics
extends RefCounted

## Wave 3 PBR Map Material & PC-Level iOS Metal Graphics helper.
## 1. Upgrades flat/untextured procedural map materials with cached seamless
##    baked PBR texture sets (Albedo + Normal + ORM) using world-space triplanar
##    mapping and anisotropic filtering.
## 2. Tunes Environment & DirectionalLight3D for PC-level filmic contrast,
##    aerial perspective, and restrained HDR Kawase bloom on iOS Metal MEDIUM/HIGH
##    while keeping unsupported screen-space passes cleanly disabled on mobile.
## 3. Culls shadow-casting on tiny sub-1.2m decorative meshes for smooth 60 FPS.

const PBR_DIR := "res://Assets/Textures/PBR/"
const QUALITY_MANAGER := preload("res://scripts/util/quality_manager.gd")
const PC_SKY_SHADER := preload("res://shaders/pc_sky.gdshader")

static var _tex_cache: Dictionary = {}


static func clear_cache() -> void:
	_tex_cache.clear()


static func _load_cached_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		_tex_cache[path] = null
		return null
	var tex := ResourceLoader.load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


static func auto_pbr_set_for_surface(albedo: Color, roughness: float, metallic: float) -> String:
	if albedo.a < 0.96 or (roughness <= 0.28 and albedo.v < 0.35):
		return ""
	if metallic >= 0.32:
		if roughness >= 0.58 and albedo.s < 0.18:
			return "corrugated_steel"
		return "painted_metal_worn"
	if metallic >= 0.10 and albedo.s >= 0.25:
		return "painted_metal_worn"
	if albedo.r > albedo.g * 1.15 and albedo.g > albedo.b * 1.15 and albedo.v < 0.72 and roughness >= 0.80:
		return "timber_planks"
	if albedo.s < 0.16 and albedo.v <= 0.42:
		return "weathered_asphalt"
	return "industrial_concrete"


static func apply_pbr_set(mat: StandardMaterial3D, set_name: String,
		world_scale: float = 0.22, normal_scale: float = 0.75,
		ao_strength: float = 0.55) -> void:
	if mat == null or set_name.is_empty():
		return
	var alb := _load_cached_tex(PBR_DIR + set_name + "_albedo.png")
	var nrm := _load_cached_tex(PBR_DIR + set_name + "_normal.png")
	var orm := _load_cached_tex(PBR_DIR + set_name + "_orm.png")
	if alb != null:
		mat.albedo_texture = alb
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = normal_scale
	if orm != null:
		mat.ao_enabled = true
		mat.ao_texture = orm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = ao_strength
		mat.roughness_texture = orm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if mat.metallic > 0.05:
			mat.metallic_texture = orm
			mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(world_scale, world_scale, world_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func apply_markings_microdetail(mat: StandardMaterial3D) -> void:
	if mat == null:
		return
	var nrm := _load_cached_tex(PBR_DIR + "weathered_asphalt_normal.png")
	var orm := _load_cached_tex(PBR_DIR + "weathered_asphalt_orm.png")
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = 0.42
	if orm != null:
		mat.roughness_texture = orm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.32, 0.32, 0.32)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func apply_ios_pc_grade(env: Environment, sun: DirectionalLight3D = null,
		biome: String = "default") -> void:
	if env == null:
		return
	var qlevel := QUALITY_MANAGER.get_active_level()
	var eco := QUALITY_MANAGER.is_eco_mode()
	var mobile := QUALITY_MANAGER.is_mobile_renderer()

	apply_pc_sky(env, biome)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	match biome:
		"oilrig":
			env.tonemap_exposure = 1.02
			env.tonemap_white = 5.6
			env.adjustment_brightness = 1.00
			env.adjustment_contrast = 1.11
			env.adjustment_saturation = 1.12
		"airport":
			env.tonemap_exposure = 1.05
			env.tonemap_white = 5.8
			env.adjustment_brightness = 1.01
			env.adjustment_contrast = 1.10
			env.adjustment_saturation = 1.12
		"ruins":
			env.tonemap_exposure = 1.02
			env.tonemap_white = 5.8
			env.adjustment_brightness = 1.00
			env.adjustment_contrast = 1.11
			env.adjustment_saturation = 0.90
		"forest":
			env.tonemap_exposure = 1.08
			env.tonemap_white = 5.8
			env.adjustment_brightness = 1.02
			env.adjustment_contrast = 1.08
			env.adjustment_saturation = 1.15
		_:
			env.tonemap_exposure = 1.08
			env.tonemap_white = 5.8
			env.adjustment_brightness = 1.01
			env.adjustment_contrast = 1.10
			env.adjustment_saturation = 1.14

	var allow_glow := (qlevel >= QUALITY_MANAGER.Level.MEDIUM) and not eco \
			and not OS.has_environment("QA_NO_GLOW")
	env.glow_enabled = allow_glow
	if allow_glow:
		env.glow_normalized = true
		env.glow_intensity = 0.28
		env.glow_strength = 0.62
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.12
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	if mobile:
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.sdfgi_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false

	if sun != null:
		sun.shadow_bias = clampf(maxf(sun.shadow_bias, 0.11), 0.10, 0.18)
		sun.shadow_normal_bias = clampf(maxf(sun.shadow_normal_bias, 1.65), 1.40, 2.20)
		if mobile:
			sun.directional_shadow_max_distance = minf(sun.directional_shadow_max_distance, 420.0)
			sun.directional_shadow_blend_splits = true


static func optimize_scene_for_mobile(root: Node, small_shadow_cutoff: float = 1.15) -> int:
	if root == null:
		return 0
	var culled := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for ch in node.get_children():
			stack.append(ch)
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				var aabb := mi.mesh.get_aabb()
				var s := mi.scale.abs()
				var max_dim := maxf(aabb.size.x * s.x, maxf(aabb.size.y * s.y, aabb.size.z * s.z))
				if max_dim > 0.001 and max_dim < small_shadow_cutoff:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					culled += 1
	return culled


static func apply_pc_sky(env: Environment, biome: String = "default") -> void:
	if env == null or PC_SKY_SHADER == null:
		return
	# CRITICAL: Preserve photorealistic authored PanoramaSkyMaterial HDRIs on maps!
	# Only upgrade bare ProceduralSkyMaterial or missing skies onto pc_sky.gdshader.
	if env.sky != null and env.sky.sky_material is PanoramaSkyMaterial:
		return
	var smat := ShaderMaterial.new()
	smat.shader = PC_SKY_SHADER
	match biome:
		"ruins":
			smat.set_shader_parameter("sky_zenith_color", Color(0.18, 0.30, 0.48))
			smat.set_shader_parameter("sky_horizon_color", Color(0.66, 0.73, 0.82))
			smat.set_shader_parameter("cloud_lit_color", Color(0.96, 0.97, 1.00))
			smat.set_shader_parameter("cloud_shadow_color", Color(0.42, 0.49, 0.60))
			smat.set_shader_parameter("cloud_coverage", 0.54)
			smat.set_shader_parameter("cloud_density", 1.20)
			smat.set_shader_parameter("haze_strength", 0.28)
		"airport":
			smat.set_shader_parameter("sky_zenith_color", Color(0.15, 0.35, 0.64))
			smat.set_shader_parameter("sky_horizon_color", Color(0.68, 0.78, 0.88))
			smat.set_shader_parameter("cloud_lit_color", Color(0.99, 0.99, 1.00))
			smat.set_shader_parameter("cloud_shadow_color", Color(0.44, 0.52, 0.64))
			smat.set_shader_parameter("cloud_coverage", 0.46)
			smat.set_shader_parameter("cloud_density", 1.15)
			smat.set_shader_parameter("haze_strength", 0.24)
		"oilrig":
			smat.set_shader_parameter("sky_zenith_color", Color(0.10, 0.32, 0.65))
			smat.set_shader_parameter("sky_horizon_color", Color(0.64, 0.77, 0.90))
			smat.set_shader_parameter("cloud_lit_color", Color(1.00, 0.96, 0.90))
			smat.set_shader_parameter("cloud_shadow_color", Color(0.40, 0.50, 0.62))
			smat.set_shader_parameter("cloud_coverage", 0.44)
			smat.set_shader_parameter("cloud_density", 1.15)
			smat.set_shader_parameter("haze_strength", 0.22)
		"forest":
			smat.set_shader_parameter("sky_zenith_color", Color(0.12, 0.36, 0.68))
			smat.set_shader_parameter("sky_horizon_color", Color(0.70, 0.80, 0.88))
			smat.set_shader_parameter("cloud_lit_color", Color(1.00, 0.97, 0.90))
			smat.set_shader_parameter("cloud_shadow_color", Color(0.44, 0.53, 0.65))
			smat.set_shader_parameter("cloud_coverage", 0.42)
			smat.set_shader_parameter("cloud_density", 1.10)
			smat.set_shader_parameter("haze_strength", 0.22)
		_:
			smat.set_shader_parameter("sky_zenith_color", Color(0.14, 0.35, 0.65))
			smat.set_shader_parameter("sky_horizon_color", Color(0.68, 0.78, 0.88))
			smat.set_shader_parameter("cloud_coverage", 0.46)
			smat.set_shader_parameter("haze_strength", 0.24)
	var sky := Sky.new()
	sky.sky_material = smat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
