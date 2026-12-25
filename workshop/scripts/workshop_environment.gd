class_name WorkshopEnvironment
extends Node3D

## Studio lighting & cyclorama controller for DRONE WORKSHOP.
## Implements product-photography 3-point lighting (Key, Fill, Rim) + procedural IBL sky
## with 5 lighting presets (STUDIO, DAYLIGHT, SUNSET, NIGHT, OUTDOOR) and LOW/MEDIUM/HIGH
## scaling integrated with QualityManager.

signal lighting_mode_changed(mode_id: String)

enum LightingMode {
	STUDIO,
	DAYLIGHT,
	SUNSET,
	NIGHT,
	OUTDOOR,
}

const MODE_ORDER: Array[String] = ["STUDIO", "DAYLIGHT", "SUNSET", "NIGHT", "OUTDOOR"]

const SKY_SHADER: Shader = preload("res://workshop/shaders/workshop_studio_sky.gdshader")
const FLOOR_SHADER: Shader = preload("res://workshop/shaders/workshop_contact_shadow.gdshader")
const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")

const MODE_META := {
	"STUDIO": {
		"ua": "Студія",
		"en": "Studio",
		"desc_ua": "Нейтральне предметне студійне світло",
		"desc_en": "Neutral product-photography studio lighting",
		"exposure": 1.04,
		"ambient_energy": 0.58,
		"ambient_sky_contrib": 0.78,
		"key_energy": 1.85,
		"key_color": Color(1.0, 0.985, 0.96),
		"key_rot": Vector3(-42.0, 36.0, 0.0),
		"fill_energy": 0.68,
		"fill_color": Color(0.86, 0.92, 1.0),
		"fill_rot": Vector3(-22.0, -56.0, 0.0),
		"rim_energy": 1.40,
		"rim_color": Color(0.90, 0.96, 1.0),
		"rim_rot": Vector3(-16.0, -148.0, 0.0),
		"under_energy": 0.24,
		"under_color": Color(0.74, 0.80, 0.88),
		"sky_top": Color(0.088, 0.104, 0.128),
		"sky_horizon": Color(0.155, 0.178, 0.212),
		"sky_bottom": Color(0.056, 0.066, 0.080),
		"panel_key_dir": Vector3(0.50, 0.72, 0.48),
		"panel_key_col": Color(1.0, 0.985, 0.96),
		"panel_key_int": 2.6,
		"panel_fill_col": Color(0.84, 0.91, 1.0),
		"panel_fill_int": 1.35,
		"panel_rim_col": Color(0.90, 0.96, 1.0),
		"panel_rim_int": 2.3,
		"overhead_int": 1.50,
		"bg_panel_mix": 0.10,
		"floor_color": Color(0.122, 0.140, 0.168),
		"shadow_color": Color(0.018, 0.022, 0.028),
		"shadow_strength": 0.74,
		"ring_color": Color("36D9FF"),
		"ring_opacity": 0.15,
		"glow_intensity": 0.28,
		"glow_threshold": 1.25,
	},
	"DAYLIGHT": {
		"ua": "День",
		"en": "Daylight",
		"desc_ua": "Чисте природне денне освітлення",
		"desc_en": "Clear natural daylight illumination",
		"exposure": 1.02,
		"ambient_energy": 0.72,
		"ambient_sky_contrib": 0.86,
		"key_energy": 2.25,
		"key_color": Color(1.0, 0.97, 0.91),
		"key_rot": Vector3(-54.0, 28.0, 0.0),
		"fill_energy": 0.78,
		"fill_color": Color(0.72, 0.87, 1.0),
		"fill_rot": Vector3(-28.0, -75.0, 0.0),
		"rim_energy": 1.05,
		"rim_color": Color(0.84, 0.94, 1.0),
		"rim_rot": Vector3(-20.0, -155.0, 0.0),
		"under_energy": 0.30,
		"under_color": Color(0.78, 0.82, 0.86),
		"sky_top": Color(0.16, 0.28, 0.44),
		"sky_horizon": Color(0.36, 0.45, 0.54),
		"sky_bottom": Color(0.16, 0.19, 0.22),
		"panel_key_dir": Vector3(0.42, 0.82, 0.38),
		"panel_key_col": Color(1.0, 0.97, 0.90),
		"panel_key_int": 3.4,
		"panel_fill_col": Color(0.68, 0.84, 1.0),
		"panel_fill_int": 1.75,
		"panel_rim_col": Color(0.85, 0.94, 1.0),
		"panel_rim_int": 1.4,
		"overhead_int": 1.15,
		"bg_panel_mix": 0.16,
		"floor_color": Color(0.24, 0.27, 0.31),
		"shadow_color": Color(0.055, 0.068, 0.085),
		"shadow_strength": 0.68,
		"ring_color": Color("36D9FF"),
		"ring_opacity": 0.12,
		"glow_intensity": 0.18,
		"glow_threshold": 1.35,
	},
	"SUNSET": {
		"ua": "Захід",
		"en": "Sunset",
		"desc_ua": "Тепле вечірнє світло золотої години",
		"desc_en": "Warm golden-hour evening light",
		"exposure": 1.04,
		"ambient_energy": 0.52,
		"ambient_sky_contrib": 0.76,
		"key_energy": 2.15,
		"key_color": Color(1.0, 0.74, 0.48),
		"key_rot": Vector3(-22.0, 52.0, 0.0),
		"fill_energy": 0.62,
		"fill_color": Color(0.55, 0.68, 0.92),
		"fill_rot": Vector3(-26.0, -72.0, 0.0),
		"rim_energy": 1.65,
		"rim_color": Color(1.0, 0.68, 0.38),
		"rim_rot": Vector3(-12.0, -135.0, 0.0),
		"under_energy": 0.22,
		"under_color": Color(0.48, 0.44, 0.52),
		"sky_top": Color(0.095, 0.105, 0.175),
		"sky_horizon": Color(0.32, 0.195, 0.145),
		"sky_bottom": Color(0.070, 0.060, 0.072),
		"panel_key_dir": Vector3(0.76, 0.38, 0.52),
		"panel_key_col": Color(1.0, 0.72, 0.42),
		"panel_key_int": 3.2,
		"panel_fill_col": Color(0.54, 0.68, 0.95),
		"panel_fill_int": 1.15,
		"panel_rim_col": Color(1.0, 0.62, 0.32),
		"panel_rim_int": 2.4,
		"overhead_int": 0.65,
		"bg_panel_mix": 0.18,
		"floor_color": Color(0.14, 0.115, 0.118),
		"shadow_color": Color(0.025, 0.018, 0.026),
		"shadow_strength": 0.76,
		"ring_color": Color("FF8135"),
		"ring_opacity": 0.16,
		"glow_intensity": 0.34,
		"glow_threshold": 1.15,
	},
	"NIGHT": {
		"ua": "Ніч (LED)",
		"en": "Night (LED)",
		"desc_ua": "Темна студія для перевірки LED-підсвічування",
		"desc_en": "Dark studio environment for testing LED lighting",
		"exposure": 0.98,
		"ambient_energy": 0.26,
		"ambient_sky_contrib": 0.62,
		"key_energy": 0.52,
		"key_color": Color(0.68, 0.80, 1.0),
		"key_rot": Vector3(-38.0, 38.0, 0.0),
		"fill_energy": 0.24,
		"fill_color": Color(0.45, 0.58, 0.82),
		"fill_rot": Vector3(-18.0, -58.0, 0.0),
		"rim_energy": 1.15,
		"rim_color": Color(0.55, 0.84, 1.0),
		"rim_rot": Vector3(-15.0, -148.0, 0.0),
		"under_energy": 0.10,
		"under_color": Color(0.32, 0.45, 0.62),
		"sky_top": Color(0.018, 0.024, 0.038),
		"sky_horizon": Color(0.042, 0.056, 0.082),
		"sky_bottom": Color(0.014, 0.018, 0.026),
		"panel_key_dir": Vector3(0.48, 0.68, 0.54),
		"panel_key_col": Color(0.62, 0.78, 1.0),
		"panel_key_int": 1.05,
		"panel_fill_col": Color(0.42, 0.55, 0.78),
		"panel_fill_int": 0.55,
		"panel_rim_col": Color(0.48, 0.82, 1.0),
		"panel_rim_int": 1.85,
		"overhead_int": 0.42,
		"bg_panel_mix": 0.06,
		"floor_color": Color(0.040, 0.048, 0.064),
		"shadow_color": Color(0.006, 0.008, 0.012),
		"shadow_strength": 0.82,
		"ring_color": Color("36D9FF"),
		"ring_opacity": 0.26,
		"glow_intensity": 0.58,
		"glow_threshold": 0.92,
	},
	"OUTDOOR": {
		"ua": "Полігон",
		"en": "Outdoor",
		"desc_ua": "Умови освітлення, близькі до ігрових карт",
		"desc_en": "Lighting close to in-game outdoor maps",
		"exposure": 1.02,
		"ambient_energy": 0.64,
		"ambient_sky_contrib": 0.82,
		"key_energy": 2.05,
		"key_color": Color(1.0, 0.955, 0.87),
		"key_rot": Vector3(-48.0, 42.0, 0.0),
		"fill_energy": 0.62,
		"fill_color": Color(0.76, 0.86, 0.95),
		"fill_rot": Vector3(-24.0, -68.0, 0.0),
		"rim_energy": 0.92,
		"rim_color": Color(0.88, 0.92, 0.86),
		"rim_rot": Vector3(-18.0, -142.0, 0.0),
		"under_energy": 0.34,
		"under_color": Color(0.46, 0.50, 0.42),
		"sky_top": Color(0.15, 0.24, 0.35),
		"sky_horizon": Color(0.32, 0.37, 0.40),
		"sky_bottom": Color(0.14, 0.16, 0.13),
		"panel_key_dir": Vector3(0.52, 0.74, 0.42),
		"panel_key_col": Color(1.0, 0.94, 0.84),
		"panel_key_int": 3.0,
		"panel_fill_col": Color(0.70, 0.82, 0.94),
		"panel_fill_int": 1.45,
		"panel_rim_col": Color(0.85, 0.90, 0.82),
		"panel_rim_int": 1.15,
		"overhead_int": 0.72,
		"bg_panel_mix": 0.14,
		"floor_color": Color(0.18, 0.20, 0.175),
		"shadow_color": Color(0.036, 0.042, 0.036),
		"shadow_strength": 0.72,
		"ring_color": Color("55D890"),
		"ring_opacity": 0.12,
		"glow_intensity": 0.20,
		"glow_threshold": 1.32,
	},
}

var _current_mode: String = "STUDIO"
var _quality_level: int = QualityManager.Level.MEDIUM
var _is_mobile: bool = false

var _world_env: WorldEnvironment = null
var _env: Environment = null
var _sky_mat: ShaderMaterial = null
var _sky: Sky = null

var _key_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _rim_light: DirectionalLight3D = null
var _under_light: DirectionalLight3D = null

var _floor_mesh: MeshInstance3D = null
var _floor_mat: ShaderMaterial = null


func _ready() -> void:
	_ensure_nodes()
	_quality_level = QualityManager.level()
	_is_mobile = QualityManager.is_mobile_renderer()
	apply_quality_level(_quality_level)
	set_lighting_mode(_current_mode)


func _ensure_nodes() -> void:
	if _world_env != null and is_instance_valid(_world_env):
		return

	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _world_env == null:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER

	_sky = Sky.new()
	_sky.sky_material = _sky_mat
	_sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
	_sky.radiance_size = Sky.RADIANCE_SIZE_256

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = _sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 6.0
	_env.ssao_enabled = false
	_env.ssil_enabled = false
	_env.ssr_enabled = false
	_env.sdfgi_enabled = false
	_env.volumetric_fog_enabled = false
	_env.fog_enabled = false
	_world_env.environment = _env

	_key_light = _get_or_create_dir_light("KeyLight")
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 5.5
	_key_light.shadow_bias = 0.012
	_key_light.shadow_normal_bias = 0.65
	_key_light.shadow_opacity = 0.55

	_fill_light = _get_or_create_dir_light("FillLight")
	_fill_light.shadow_enabled = false

	_rim_light = _get_or_create_dir_light("RimLight")
	_rim_light.shadow_enabled = false

	_under_light = _get_or_create_dir_light("UnderBounceLight")
	_under_light.shadow_enabled = false
	_under_light.rotation_degrees = Vector3(68.0, 12.0, 0.0)

	_floor_mesh = get_node_or_null("StudioFloor") as MeshInstance3D
	if _floor_mesh == null:
		_floor_mesh = MeshInstance3D.new()
		_floor_mesh.name = "StudioFloor"
		var plane := PlaneMesh.new()
		plane.size = Vector2(7.0, 7.0)
		plane.subdivide_width = 1
		plane.subdivide_depth = 1
		_floor_mesh.mesh = plane
		_floor_mesh.position = Vector3(0.0, -0.002, 0.0)
		_floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_floor_mesh)

	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = FLOOR_SHADER
	_floor_mesh.material_override = _floor_mat


func _get_or_create_dir_light(light_name: String) -> DirectionalLight3D:
	var existing := get_node_or_null(light_name) as DirectionalLight3D
	if existing != null:
		return existing
	var light := DirectionalLight3D.new()
	light.name = light_name
	add_child(light)
	return light


func get_lighting_mode() -> String:
	return _current_mode


static func get_mode_label(mode_id: String, english: bool = false) -> String:
	var data: Dictionary = MODE_META.get(mode_id, MODE_META["STUDIO"])
	return str(data["en" if english else "ua"])


static func get_mode_description(mode_id: String, english: bool = false) -> String:
	var data: Dictionary = MODE_META.get(mode_id, MODE_META["STUDIO"])
	return str(data["desc_en" if english else "desc_ua"])


func cycle_lighting_mode(step: int = 1) -> String:
	var idx := MODE_ORDER.find(_current_mode)
	if idx < 0:
		idx = 0
	var next_idx := posmod(idx + step, MODE_ORDER.size())
	set_lighting_mode(MODE_ORDER[next_idx])
	return _current_mode


func set_lighting_mode(mode_id: String) -> void:
	_ensure_nodes()
	var resolved := mode_id.to_upper()
	if not MODE_META.has(resolved):
		resolved = "STUDIO"
	_current_mode = resolved
	var cfg: Dictionary = MODE_META[resolved]

	_env.tonemap_exposure = float(cfg["exposure"])
	_env.ambient_light_energy = float(cfg["ambient_energy"])
	_env.ambient_light_sky_contribution = float(cfg["ambient_sky_contrib"])

	_key_light.light_energy = float(cfg["key_energy"])
	_key_light.light_color = cfg["key_color"] as Color
	_key_light.rotation_degrees = cfg["key_rot"] as Vector3

	_fill_light.light_energy = float(cfg["fill_energy"])
	_fill_light.light_color = cfg["fill_color"] as Color
	_fill_light.rotation_degrees = cfg["fill_rot"] as Vector3

	_rim_light.light_energy = float(cfg["rim_energy"])
	_rim_light.light_color = cfg["rim_color"] as Color
	_rim_light.rotation_degrees = cfg["rim_rot"] as Vector3

	_under_light.light_energy = float(cfg["under_energy"])
	_under_light.light_color = cfg["under_color"] as Color

	_sky_mat.set_shader_parameter("top_color", cfg["sky_top"])
	_sky_mat.set_shader_parameter("horizon_color", cfg["sky_horizon"])
	_sky_mat.set_shader_parameter("bottom_color", cfg["sky_bottom"])
	_sky_mat.set_shader_parameter("key_panel_dir", cfg["panel_key_dir"])
	_sky_mat.set_shader_parameter("key_panel_color", cfg["panel_key_col"])
	_sky_mat.set_shader_parameter("key_panel_intensity", float(cfg["panel_key_int"]))
	_sky_mat.set_shader_parameter("fill_panel_color", cfg["panel_fill_col"])
	_sky_mat.set_shader_parameter("fill_panel_intensity", float(cfg["panel_fill_int"]))
	_sky_mat.set_shader_parameter("rim_panel_color", cfg["panel_rim_col"])
	_sky_mat.set_shader_parameter("rim_panel_intensity", float(cfg["panel_rim_int"]))
	_sky_mat.set_shader_parameter("overhead_strip_intensity", float(cfg["overhead_int"]))
	_sky_mat.set_shader_parameter("background_panel_mix", float(cfg["bg_panel_mix"]))

	_floor_mat.set_shader_parameter("floor_color", cfg["floor_color"])
	_floor_mat.set_shader_parameter("shadow_color", cfg["shadow_color"])
	_floor_mat.set_shader_parameter("shadow_strength", float(cfg["shadow_strength"]))
	var menu_ring_col: Color = ThemeTokens.accent() if resolved in ["STUDIO", "NIGHT"] else (cfg["ring_color"] as Color)
	_floor_mat.set_shader_parameter("ring_color", menu_ring_col)
	_floor_mat.set_shader_parameter("ring_opacity", float(cfg["ring_opacity"]))

	_apply_quality_dependent_flags(cfg)
	lighting_mode_changed.emit(_current_mode)


func apply_quality_level(lvl: int) -> void:
	_ensure_nodes()
	_quality_level = clampi(lvl, QualityManager.Level.LOW, QualityManager.Level.HIGH)
	_is_mobile = QualityManager.is_mobile_renderer()
	var cfg: Dictionary = MODE_META.get(_current_mode, MODE_META["STUDIO"])
	_apply_quality_dependent_flags(cfg)


func _apply_quality_dependent_flags(cfg: Dictionary) -> void:
	var low := (_quality_level == QualityManager.Level.LOW)
	var high := (_quality_level == QualityManager.Level.HIGH)

	# Differentiated LOW / MEDIUM / HIGH studio lighting (Section 24):
	#   LOW:    2 directional lights (Key + Rim) + soft IBL ambient lift + baked contact shadow
	#   MEDIUM: 3 directional lights (Key + Fill + Rim) + soft Key shadow + subtle floor sheen
	#   HIGH:   4 directional lights (Key + Fill + Rim + UnderBounce) + smooth Key shadow + full IBL
	_sky.radiance_size = Sky.RADIANCE_SIZE_128 if (low or _is_mobile) else Sky.RADIANCE_SIZE_256
	_fill_light.visible = not low
	_under_light.visible = high
	_env.ambient_light_energy = float(cfg["ambient_energy"]) + (0.16 if low else 0.0)
	_key_light.shadow_enabled = not low
	_key_light.shadow_blur = 2.2 if high else 1.4

	# Subtle floor sheen only when GPU budget allows; baked contact shadow stays active on all tiers
	var sheen := 0.0 if low else (0.06 if high else 0.04)
	var floor_rough := 0.84 if low else (0.62 if high else 0.72)
	var floor_metal := 0.0 if low else (0.04 if high else 0.02)
	_floor_mat.set_shader_parameter("sheen_strength", sheen)
	_floor_mat.set_shader_parameter("floor_roughness", floor_rough)
	_floor_mat.set_shader_parameter("floor_metallic", floor_metal)

	# Restrained glow ONLY for true emissive LEDs (never washes out white paint)
	var allow_glow := (not low) and (not _is_mobile or _current_mode == "NIGHT")
	_env.glow_enabled = allow_glow
	if allow_glow:
		_env.glow_intensity = float(cfg["glow_intensity"]) * (1.0 if high else 0.78)
		_env.glow_bloom = 0.08 if _current_mode == "NIGHT" else 0.03
		_env.glow_hdr_threshold = float(cfg["glow_threshold"])
		_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Screen-space effects remain strictly off on mobile and LOW
	_env.ssao_enabled = false
	_env.ssil_enabled = false
	_env.ssr_enabled = false
	_env.sdfgi_enabled = false


func get_active_light_count() -> int:
	var c := 0
	for l in [_key_light, _fill_light, _rim_light, _under_light]:
		if l != null and is_instance_valid(l) and l.visible:
			c += 1
	return c


func get_quality_level() -> int:
	return _quality_level


## Fits the studio contact shadow and reference ring neatly to the current drone AABB.
func fit_floor_to_bounds(bounds: AABB) -> void:
	_ensure_nodes()
	if bounds.size.length_squared() < 0.0001:
		return
	var rx := clampf(bounds.size.x * 0.44, 0.22, 0.95)
	var rz := clampf(bounds.size.z * 0.44, 0.22, 0.95)
	var max_r := maxf(rx, rz)
	_floor_mat.set_shader_parameter("shadow_radii", Vector2(rx, rz))
	_floor_mat.set_shader_parameter("ring_radius", clampf(max_r * 1.48, 0.48, 1.35))
	_floor_mat.set_shader_parameter("floor_radius", clampf(max_r * 5.2, 2.2, 5.5))
	_floor_mesh.position.y = bounds.position.y - 0.003
