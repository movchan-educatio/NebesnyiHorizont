class_name WorkshopEnvironment
extends Node3D

## Studio lighting & cyclorama controller for DRONE WORKSHOP.
## Implements product-photography 3-point lighting (Key, Fill, Rim) + procedural IBL sky
## with 5 lighting presets (STUDIO, DAYLIGHT, SUNSET, NIGHT, OUTDOOR) and LOW/MEDIUM/HIGH
## scaling integrated with QualityManager.

signal lighting_mode_changed(mode_id: String)
signal environment_style_changed(style_id: String)

enum LightingMode {
	STUDIO,
	DAYLIGHT,
	SUNSET,
	NIGHT,
	OUTDOOR,
}

const MODE_ORDER: Array[String] = ["STUDIO", "DAYLIGHT", "SUNSET", "NIGHT", "OUTDOOR"]

const ENV_STYLE_ORDER: Array[String] = [
	"studio",
	"garage",
	"racing_pit",
	"industrial",
	"cyber_lab",
	"outdoor_table",
]

const ENV_STYLE_META := {
	"studio": {
		"ua": "Проф. студія",
		"en": "Pro Studio",
		"desc_ua": "Темна предметна фотостудія з преміальним студійним світлом",
		"desc_en": "Neutral dark product-photography cyclorama studio",
		"pattern_mode": 0,
		"default_light": "STUDIO",
		"sky_top": Color(0.088, 0.104, 0.128),
		"sky_horizon": Color("111923"),
		"sky_bottom": Color(0.056, 0.066, 0.080),
		"floor_color": Color(0.122, 0.140, 0.168),
		"pattern_accent": Color("36D9FF"),
		"ring_opacity_mult": 1.0,
		"sky_blend": 0.0,
	},
	"garage": {
		"ua": "Домашній гараж",
		"en": "Home Garage",
		"desc_ua": "Теплий робочий стіл із антистатичним килимком для паяння FPV",
		"desc_en": "Warm home workbench with silicone ESD soldering mat",
		"pattern_mode": 1,
		"default_light": "SUNSET",
		"sky_top": Color(0.105, 0.095, 0.088),
		"sky_horizon": Color(0.195, 0.162, 0.132),
		"sky_bottom": Color(0.078, 0.062, 0.050),
		"floor_color": Color(0.215, 0.162, 0.118),
		"pattern_accent": Color("55D890"),
		"ring_opacity_mult": 0.45,
		"sky_blend": 0.62,
	},
	"racing_pit": {
		"ua": "Гоночний піт-стоп",
		"en": "Racing Pit",
		"desc_ua": "Спортивна піт-зона з гоночним поребриком і контрастними прожекторами",
		"desc_en": "Motorsport pit pad with checkered curb and crisp race lighting",
		"pattern_mode": 2,
		"default_light": "STUDIO",
		"sky_top": Color(0.068, 0.086, 0.122),
		"sky_horizon": Color(0.148, 0.168, 0.205),
		"sky_bottom": Color(0.048, 0.054, 0.068),
		"floor_color": Color(0.105, 0.112, 0.128),
		"pattern_accent": Color("FF671D"),
		"ring_opacity_mult": 0.85,
		"sky_blend": 0.52,
	},
	"industrial": {
		"ua": "Індустріальний цех",
		"en": "Industrial Shop",
		"desc_ua": "Металеві плити, бетонний цех і технічна розмітка майстерні",
		"desc_en": "Brushed steel plates, concrete bay & industrial hazard markings",
		"pattern_mode": 3,
		"default_light": "STUDIO",
		"sky_top": Color(0.082, 0.090, 0.094),
		"sky_horizon": Color(0.175, 0.184, 0.186),
		"sky_bottom": Color(0.062, 0.066, 0.068),
		"floor_color": Color(0.142, 0.150, 0.154),
		"pattern_accent": Color("FFBF47"),
		"ring_opacity_mult": 0.60,
		"sky_blend": 0.56,
	},
	"cyber_lab": {
		"ua": "Кібер-лабораторія",
		"en": "Cyber Lab",
		"desc_ua": "Футуристична темна лабораторія з голографічною сіткою та скан-кільцем",
		"desc_en": "Futuristic obsidian lab with clean telemetry grid & scan rings",
		"pattern_mode": 4,
		"default_light": "NIGHT",
		"sky_top": Color(0.025, 0.036, 0.066),
		"sky_horizon": Color(0.052, 0.086, 0.135),
		"sky_bottom": Color(0.015, 0.022, 0.040),
		"floor_color": Color(0.045, 0.056, 0.082),
		"pattern_accent": Color("00E5FF"),
		"ring_opacity_mult": 1.35,
		"sky_blend": 0.74,
	},
	"outdoor_table": {
		"ua": "Стіл на природі",
		"en": "Outdoor Table",
		"desc_ua": "Польовий дерев'яний стіл пілота під відкритим небом полігону",
		"desc_en": "Field wooden pilot table under natural open-air sky",
		"pattern_mode": 5,
		"default_light": "OUTDOOR",
		"sky_top": Color(0.14, 0.25, 0.39),
		"sky_horizon": Color(0.35, 0.42, 0.46),
		"sky_bottom": Color(0.14, 0.16, 0.12),
		"floor_color": Color(0.245, 0.195, 0.142),
		"pattern_accent": Color("55D890"),
		"ring_opacity_mult": 0.22,
		"sky_blend": 0.66,
	},
}

const PHOTO_BACKDROP_ORDER: Array[String] = [
	"env", "obsidian", "white_studio", "slate_blue", "warm_carbon"
]

const PHOTO_BACKDROP_META := {
	"env": {"ua": "Оточення майстерні", "en": "Workshop Scene"},
	"obsidian": {
		"ua": "Чорна студія", "en": "Obsidian Black",
		"sky_top": Color(0.015, 0.017, 0.022),
		"sky_horizon": Color(0.032, 0.036, 0.045),
		"sky_bottom": Color(0.010, 0.012, 0.016),
		"floor_color": Color(0.028, 0.032, 0.040),
		"ring_opacity": 0.0,
		"pattern_mode": 0,
	},
	"white_studio": {
		"ua": "Біла циклорама", "en": "White Cyclorama",
		"sky_top": Color(0.68, 0.72, 0.77),
		"sky_horizon": Color(0.84, 0.86, 0.89),
		"sky_bottom": Color(0.62, 0.65, 0.70),
		"floor_color": Color(0.76, 0.79, 0.83),
		"ring_opacity": 0.0,
		"pattern_mode": 0,
	},
	"slate_blue": {
		"ua": "Автомобільний графіт", "en": "Automotive Slate",
		"sky_top": Color(0.075, 0.115, 0.175),
		"sky_horizon": Color(0.165, 0.225, 0.295),
		"sky_bottom": Color(0.052, 0.072, 0.105),
		"floor_color": Color(0.115, 0.155, 0.205),
		"ring_opacity": 0.04,
		"pattern_mode": 0,
	},
	"warm_carbon": {
		"ua": "Теплий бронзовий", "en": "Warm Editorial",
		"sky_top": Color(0.095, 0.078, 0.068),
		"sky_horizon": Color(0.185, 0.150, 0.125),
		"sky_bottom": Color(0.060, 0.048, 0.042),
		"floor_color": Color(0.135, 0.110, 0.092),
		"ring_opacity": 0.04,
		"pattern_mode": 0,
	},
}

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
		"ambient_energy": 0.46,
		"ambient_sky_contrib": 0.78,
		"key_energy": 1.54,
		"key_color": Color(1.0, 0.985, 0.96),
		"key_rot": Vector3(-42.0, 36.0, 0.0),
		"fill_energy": 0.51,
		"fill_color": Color(0.86, 0.92, 1.0),
		"fill_rot": Vector3(-22.0, -56.0, 0.0),
		"rim_energy": 1.26,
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
var _current_env_style: String = "studio"
var _photo_backdrop: String = "env"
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
var _podium: MeshInstance3D
var _design := ""
var _freestyle := false
const STUDIO_PRINTS := ["galaxy","abyss","violet_storm","crystal"]
const MYTHIC := preload("res://workshop/scripts/mythic_finish.gd").IDS
var _ring_tint := Color("718397")
var _floor_mat: ShaderMaterial = null
var _stage_props: Node3D = null
var _last_floor_y: float = -0.002
var _last_ring_r: float = 0.66


func _ready() -> void:
	_ensure_nodes()
	_quality_level = QualityManager.level()
	_is_mobile = QualityManager.is_mobile_renderer()
	var saved_style := str(Global.menu_settings.get("workshop_env_style", "studio")).strip_edges().to_lower()
	if ENV_STYLE_META.has(saved_style):
		_current_env_style = saved_style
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
	_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_sky.radiance_size = Sky.RADIANCE_SIZE_128 if (_is_mobile or _quality_level == QualityManager.Level.LOW) else Sky.RADIANCE_SIZE_256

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
	_podium = MeshInstance3D.new()
	_podium.name = "StudioTurntable"
	_podium.mesh = _make_turntable()
	_podium.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://workshop/shaders/workshop_turntable.gdshader")
	_podium.material_override = metal
	add_child(_podium)

	_stage_props = get_node_or_null("StageProps") as Node3D
	if _stage_props == null:
		_stage_props = Node3D.new()
		_stage_props.name = "StageProps"
		add_child(_stage_props)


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


func get_environment_style() -> String:
	return _current_env_style


func get_photo_backdrop() -> String:
	return _photo_backdrop


static func get_style_label(style_id: String, english: bool = false) -> String:
	var data: Dictionary = ENV_STYLE_META.get(style_id.to_lower(), ENV_STYLE_META["studio"])
	return str(data["en" if english else "ua"])


static func get_style_description(style_id: String, english: bool = false) -> String:
	var data: Dictionary = ENV_STYLE_META.get(style_id.to_lower(), ENV_STYLE_META["studio"])
	return str(data["desc_en" if english else "desc_ua"])


static func get_photo_backdrop_label(backdrop_id: String, english: bool = false) -> String:
	var data: Dictionary = PHOTO_BACKDROP_META.get(backdrop_id.to_lower(), PHOTO_BACKDROP_META["env"])
	return str(data["en" if english else "ua"])


func set_environment_style(style_id: String, sync_lighting: bool = false, remember: bool = true) -> void:
	_ensure_nodes()
	var resolved := style_id.strip_edges().to_lower()
	if not ENV_STYLE_META.has(resolved):
		resolved = "studio"
	_current_env_style = resolved
	if remember and Global != null and Global.menu_settings is Dictionary:
		Global.menu_settings["workshop_env_style"] = resolved
	if sync_lighting:
		var def_l := str((ENV_STYLE_META[resolved] as Dictionary).get("default_light", "STUDIO"))
		_current_mode = def_l
	_apply_combined_stage_visuals()
	_rebuild_stage_props()
	environment_style_changed.emit(_current_env_style)
	if sync_lighting:
		lighting_mode_changed.emit(_current_mode)


func cycle_environment_style(step: int = 1, sync_lighting: bool = false) -> String:
	var idx := ENV_STYLE_ORDER.find(_current_env_style)
	if idx < 0:
		idx = 0
	var nxt := ENV_STYLE_ORDER[posmod(idx + step, ENV_STYLE_ORDER.size())]
	set_environment_style(nxt, sync_lighting)
	return _current_env_style


func set_photo_backdrop(backdrop_id: String) -> void:
	_ensure_nodes()
	var key := backdrop_id.strip_edges().to_lower()
	if not PHOTO_BACKDROP_META.has(key):
		key = "env"
	_photo_backdrop = key
	_apply_combined_stage_visuals()
	_update_stage_props_visibility()
	lighting_mode_changed.emit(_current_mode)


func clear_photo_backdrop() -> void:
	if _photo_backdrop != "env":
		set_photo_backdrop("env")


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
	_apply_combined_stage_visuals()
	_rebuild_stage_props()
	lighting_mode_changed.emit(_current_mode)


func _apply_combined_stage_visuals() -> void:
	var cfg: Dictionary = MODE_META.get(_current_mode, MODE_META["STUDIO"])
	var st: Dictionary = ENV_STYLE_META.get(_current_env_style, ENV_STYLE_META["studio"])
	var sky_blend := float(st.get("sky_blend", 0.0))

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

	var s_top: Color = (cfg["sky_top"] as Color).lerp(st["sky_top"] as Color, sky_blend)
	var s_hor: Color = (cfg["sky_horizon"] as Color).lerp(st["sky_horizon"] as Color, sky_blend)
	var s_bot: Color = (cfg["sky_bottom"] as Color).lerp(st["sky_bottom"] as Color, sky_blend)
	var fl_col: Color = (cfg["floor_color"] as Color).lerp(st["floor_color"] as Color, clampf(sky_blend + 0.25, 0.0, 0.88))
	var pat_mode: int = int(st.get("pattern_mode", 0))
	var pat_accent: Color = st.get("pattern_accent", ThemeTokens.accent()) as Color
	var menu_ring_col: Color = ThemeTokens.accent() if (_current_env_style == "studio" and _current_mode in ["STUDIO", "NIGHT"]) \
			else pat_accent
	if _current_env_style == "studio" and _current_mode == "STUDIO":
		menu_ring_col = Color("83C4F2")
	var ring_op := float(cfg["ring_opacity"]) * float(st.get("ring_opacity_mult", 1.0))
	var pat_strength := 1.0

	if _photo_backdrop != "env" and PHOTO_BACKDROP_META.has(_photo_backdrop):
		var pb: Dictionary = PHOTO_BACKDROP_META[_photo_backdrop]
		s_top = pb["sky_top"] as Color
		s_hor = pb["sky_horizon"] as Color
		s_bot = pb["sky_bottom"] as Color
		fl_col = pb["floor_color"] as Color
		ring_op = float(pb.get("ring_opacity", 0.0))
		pat_mode = int(pb.get("pattern_mode", 0))
		pat_strength = 0.0

	_sky_mat.set_shader_parameter("top_color", s_top)
	_sky_mat.set_shader_parameter("horizon_color", s_hor)
	_sky_mat.set_shader_parameter("bottom_color", s_bot)
	_sky_mat.set_shader_parameter("key_panel_dir", cfg["panel_key_dir"])
	_sky_mat.set_shader_parameter("key_panel_color", cfg["panel_key_col"])
	_sky_mat.set_shader_parameter("key_panel_intensity", float(cfg["panel_key_int"]))
	_sky_mat.set_shader_parameter("fill_panel_color", cfg["panel_fill_col"])
	_sky_mat.set_shader_parameter("fill_panel_intensity", float(cfg["panel_fill_int"]))
	_sky_mat.set_shader_parameter("rim_panel_color", cfg["panel_rim_col"])
	_sky_mat.set_shader_parameter("rim_panel_intensity", float(cfg["panel_rim_int"]))
	_sky_mat.set_shader_parameter("overhead_strip_intensity", float(cfg["overhead_int"]))
	_sky_mat.set_shader_parameter("background_panel_mix", float(cfg["bg_panel_mix"]))

	_floor_mat.set_shader_parameter("floor_color", fl_col)
	_floor_mat.set_shader_parameter("shadow_color", cfg["shadow_color"])
	_floor_mat.set_shader_parameter("shadow_strength", float(cfg["shadow_strength"]))
	_floor_mat.set_shader_parameter("ring_color", menu_ring_col)
	_floor_mat.set_shader_parameter("ring_opacity", clampf(ring_op, 0.0, 0.45))
	_floor_mat.set_shader_parameter("floor_pattern_mode", pat_mode)
	_floor_mat.set_shader_parameter("pattern_accent", pat_accent)
	_floor_mat.set_shader_parameter("pattern_strength", pat_strength)
	_update_turntable()

	_apply_quality_dependent_flags(cfg)


func set_design(config: Resource, model: Node3D = null) -> void:
	var previous := _design
	var was_freestyle := _freestyle
	_freestyle = model != null and model.get_meta("preset_index", -1) in [10, 11, 12]
	if _freestyle:
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.visible and not String(mesh.name).begins_with("propeller_"):
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_design = config.finish_id
	_ring_tint = Color.from_string(config.scheme_colors.get("accent","#718397"),Color("718397"))
	if was_freestyle != _freestyle or (previous != _design and (
			previous in STUDIO_PRINTS or _design in STUDIO_PRINTS or previous in MYTHIC or _design in MYTHIC)):
		_apply_combined_stage_visuals()
	# The deck on a suspended-payload model is much higher than on a freestyle
	# quad. Blur the projected arm shadows as the distance to the floor grows.
	var feet := PackedVector4Array()
	var hp: Dictionary = model.get_meta("workshop_hardpoints",{}) if model else {}
	if hp.get("conventional",false) and hp.motors.size() == 4:
		var r := _podium_radius()
		var undo_yaw := Basis(Vector3.UP,-float(hp.yaw_offset))
		for m in hp.motors:
			var p: Vector3 = model.global_transform*(undo_yaw*m.active_pos)
			var lift := clampf((p.y-_last_floor_y)/r,0.0,0.55)
			feet.append(Vector4(p.x/r,p.z/r,0.76*exp(-lift*6.0),92.0/(1.0+lift*11.0)))
	else:
		feet.resize(4)
	(_podium.material_override as ShaderMaterial).set_shader_parameter("supports",feet)
	_update_turntable()


func _podium_radius() -> float:
	return _last_ring_r * (0.79 if _freestyle else 0.94)


func _update_turntable() -> void:
	_podium.visible = _current_env_style == "studio" and _photo_backdrop == "env"
	_floor_mesh.position.y = _last_floor_y
	if not _podium.visible:
		return
	var r := _podium_radius()
	_podium.scale = Vector3.ONE*r
	_podium.position.y = _last_floor_y
	_floor_mesh.position.y -= r*0.092
	_floor_mat.set_shader_parameter("ring_opacity",0.0)
	_floor_mat.set_shader_parameter("floor_color",Color("101316"))
	var mat := _podium.material_override as ShaderMaterial
	mat.set_shader_parameter("freestyle", _freestyle)
	mat.set_shader_parameter("studio_five",_design in STUDIO_PRINTS)
	var cold := _design == "arctic"
	var tint := Color("BAE4FF") if cold else _ring_tint
	var power := 1.07 if _design in ["toxic","lava","arctic"] else 0.41
	if _design in STUDIO_PRINTS:
		power = .76
	if _design in ["stealth","forest","desert",""] or _design in MYTHIC:
		power = 0.0
	mat.set_shader_parameter("accent",tint)
	mat.set_shader_parameter("power",power)
	mat.set_shader_parameter("ticks",cold)


static func _make_turntable() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [Vector2(0,0),Vector2(0.87,0),Vector2(0.876,-0.005),
		Vector2(0.896,-0.005),Vector2(0.902,0),Vector2(0.985,0),Vector2(1,-0.015),
		Vector2(1,-0.074),Vector2(0.986,-0.089)]
	for i in 96:
		var a := Basis(Vector3.UP,TAU*i/96.0)
		var b := Basis(Vector3.UP,TAU*(i+1)/96.0)
		for j in range(1,profile.size()):
			var p := Vector3(profile[j-1].x,profile[j-1].y,0)
			var q := Vector3(profile[j].x,profile[j].y,0)
			var n := Vector3(p.y-q.y,q.x-p.x,0).normalized()
			st.set_normal(a*n)
			st.add_vertex(a*p)
			st.set_normal(b*n)
			st.add_vertex(b*q)
			st.set_normal(a*n)
			st.add_vertex(a*q)
			if j > 1:
				st.add_vertex(a*p)
				st.set_normal(b*n)
				st.add_vertex(b*p)
				st.add_vertex(b*q)
	return st.commit()


func _update_stage_props_visibility() -> void:
	if _stage_props == null or not is_instance_valid(_stage_props):
		return
	var allow_props := (_quality_level > QualityManager.Level.LOW) and (_photo_backdrop == "env") and (_current_env_style != "studio")
	_stage_props.visible = allow_props


## Builds ultra-lightweight peripheral workbench accents (2-4 static primitives, zero extra lights)
## for Medium/High quality; strictly disabled on LOW and in clean Photo Mode backdrops.
func _rebuild_stage_props() -> void:
	if _stage_props == null or not is_instance_valid(_stage_props):
		return
	for ch in _stage_props.get_children():
		ch.queue_free()
	_update_stage_props_visibility()
	if not _stage_props.visible:
		return

	var r := maxf(_last_ring_r, 0.56)
	var fy := _last_floor_y
	var st: Dictionary = ENV_STYLE_META.get(_current_env_style, ENV_STYLE_META["studio"])
	var accent_c: Color = st.get("pattern_accent", Color("36D9FF")) as Color

	match _current_env_style:
		"garage":
			# Subtle anodized tray + battery checker dock at rear workbench edge
			_add_stage_box(Vector3(0.22, 0.016, 0.12), Vector3(-r * 1.15, fy + 0.008, r * 0.92), Vector3(0, 14, 0), Color("282E36"), 0.55, 0.42)
			_add_stage_box(Vector3(0.14, 0.026, 0.09), Vector3(r * 1.08, fy + 0.013, r * 0.98), Vector3(0, -18, 0), Color("1E2429"), 0.10, 0.62)
			_add_stage_box(Vector3(0.10, 0.008, 0.05), Vector3(r * 1.08, fy + 0.028, r * 0.98), Vector3(0, -18, 0), accent_c, 0.0, 0.35, true)
		"racing_pit":
			# Sleek motorsport pit-bay boundary strips on left & right flanks
			for s in [-1.0, 1.0]:
				_add_stage_box(Vector3(0.032, 0.010, r * 1.75), Vector3(s * r * 1.38, fy + 0.005, 0.0), Vector3.ZERO, Color("1A1F26"), 0.25, 0.50)
				_add_stage_box(Vector3(0.014, 0.012, r * 1.55), Vector3(s * r * 1.38, fy + 0.007, 0.0), Vector3.ZERO, accent_c, 0.0, 0.30, true)
		"industrial":
			# Heavy steel deck rails & corner bumpers
			for s in [-1.0, 1.0]:
				_add_stage_box(Vector3(r * 1.65, 0.018, 0.045), Vector3(0.0, fy + 0.009, s * r * 1.42), Vector3.ZERO, Color("383E44"), 0.78, 0.38)
		"cyber_lab":
			# Minimalist emitter pylons framing the holo scan pad
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var ppos := Vector3(sx * r * 1.24, fy + 0.016, sz * r * 1.24)
					_add_stage_box(Vector3(0.05, 0.032, 0.05), ppos, Vector3(0, 45, 0), Color("111622"), 0.6, 0.32)
					_add_stage_box(Vector3(0.03, 0.008, 0.03), ppos + Vector3(0, 0.019, 0), Vector3(0, 45, 0), accent_c, 0.0, 0.2, true)
		"outdoor_table":
			# Weathered field wooden table frame rails
			for s in [-1.0, 1.0]:
				_add_stage_box(Vector3(r * 2.2, 0.022, 0.055), Vector3(0.0, fy + 0.011, s * r * 1.44), Vector3.ZERO, Color("4A3928"), 0.0, 0.85)


func _add_stage_box(sz: Vector3, pos: Vector3, rot_deg: Vector3, col: Color,
		met: float, rough: float, emissive: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = met
	mat.roughness = rough
	if emissive:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.15
	mi.material_override = mat
	_stage_props.add_child(mi)


func apply_quality_level(lvl: int) -> void:
	_ensure_nodes()
	_quality_level = clampi(lvl, QualityManager.Level.LOW, QualityManager.Level.HIGH)
	_is_mobile = QualityManager.is_mobile_renderer()
	var cfg: Dictionary = MODE_META.get(_current_mode, MODE_META["STUDIO"])
	_apply_quality_dependent_flags(cfg)
	_rebuild_stage_props()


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

	# Subtle floor sheen only when GPU budget allows; baked contact shadow stays active on all tiers
	var sheen := 0.0 if low else (0.06 if high else 0.04)
	if _current_env_style == "studio" and _current_mode == "STUDIO":
		sheen *= 0.24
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
	_key_light.light_angular_distance = 2.8 if _freestyle else 0.0
	_key_light.shadow_blur = (3.5 if high else 2.4) if _freestyle else (2.2 if high else 1.4)
	_key_light.directional_shadow_max_distance = 3.2 if _freestyle else 5.5
	_key_light.shadow_opacity = 0.48 if _freestyle else 0.55
	if _design in MYTHIC and _current_mode == "STUDIO" and _current_env_style == "studio":
		# Dark flags and a narrow overhead reflection reveal the curvature of
		# polished surfaces. Reuse the existing rig, including the two-light LOW tier.
		_env.tonemap_exposure = 0.84
		_key_light.shadow_blur = 1.2
		_key_light.light_angular_distance = 0.0
		_env.ambient_light_energy = 0.30 if not low else 0.38
		_key_light.rotation_degrees = Vector3(-46, -32, 0)
		_key_light.light_energy = 1.14
		_fill_light.light_energy = 0.28
		_rim_light.rotation_degrees = Vector3(-19, 144, 0)
		_rim_light.light_energy = 1.28
		_under_light.light_energy = 0.12
		_sky_mat.set_shader_parameter("key_panel_intensity", 1.34)
		_sky_mat.set_shader_parameter("rim_panel_intensity", 1.55)
		_sky_mat.set_shader_parameter("overhead_strip_intensity", 0.78)
		if _photo_backdrop == "env":
			_sky_mat.set_shader_parameter("top_color", Color("1d232a"))
			_sky_mat.set_shader_parameter("horizon_color", Color("111519"))
			_sky_mat.set_shader_parameter("bottom_color", Color("080a0d"))
		return
	if _freestyle and _current_mode == "STUDIO" and _current_env_style == "studio":
		if high and RenderingServer.get_current_rendering_method() == "forward_plus":
			_env.ssao_enabled = true
			_env.ssao_radius = 0.057
			_env.ssao_intensity = 1.8
			_env.ssao_power = 1.35
			_env.ssao_light_affect = 0.46
		_env.tonemap_exposure = 0.97
		_env.ambient_light_energy = 0.41 + (0.12 if low else 0.0)
		_key_light.rotation_degrees = Vector3(-57, -28, 0)
		_key_light.light_energy = 1.52
		_fill_light.rotation_degrees = Vector3(-12, 105, 0)
		_fill_light.light_energy = 0.41
		_rim_light.rotation_degrees = Vector3(-27, 161, 0)
		_rim_light.light_energy = 1.08
		_under_light.light_energy = 0.19
		_sky_mat.set_shader_parameter("rim_panel_intensity", 1.52)
		_sky_mat.set_shader_parameter("key_panel_intensity", 2.0)
		_sky_mat.set_shader_parameter("overhead_strip_intensity", 1.03)
		if _photo_backdrop == "env":
			_sky_mat.set_shader_parameter("horizon_color", Color("343c49"))
			_sky_mat.set_shader_parameter("bottom_color", Color("232731"))
		return
	if _design in STUDIO_PRINTS and _current_mode=="STUDIO" and _current_env_style=="studio":
		_env.tonemap_exposure = 0.88
		_env.ambient_light_energy = 0.36 + (0.12 if low else 0.0)
		_key_light.light_energy = 1.26
		_fill_light.light_energy = 0.40
		_rim_light.light_color = Color.WHITE.lerp(_ring_tint, 0.44)
		_rim_light.light_energy = 1.24
		_under_light.light_energy = 0.36
		if _photo_backdrop == "env":
			_sky_mat.set_shader_parameter("top_color", Color(0.052, 0.064, 0.088))
			_sky_mat.set_shader_parameter("horizon_color", Color(0.092, 0.112, 0.145))
			_sky_mat.set_shader_parameter("bottom_color", Color(0.036, 0.044, 0.058))
		if high and not _is_mobile and RenderingServer.get_current_rendering_method()=="forward_plus":
			_env.ssao_enabled = true
			_env.ssao_radius = 0.107
			_env.ssao_intensity = 3.95
			_env.ssao_power = 1.9
			_env.ssao_light_affect = 0.79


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
	_last_ring_r = clampf(max_r * 1.65, 0.48, 1.35)
	_last_floor_y = bounds.position.y - 0.003
	_floor_mat.set_shader_parameter("shadow_radii", Vector2(rx, rz))
	_floor_mat.set_shader_parameter("ring_radius", _last_ring_r)
	_floor_mat.set_shader_parameter("floor_radius", clampf(max_r * 5.2, 2.2, 5.5))
	_update_turntable()
	_rebuild_stage_props()
