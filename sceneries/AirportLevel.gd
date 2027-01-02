extends "res://sceneries/BigLevel.gd"
## Donetsk Airport (2100x2100 m real-geo DAP) — replaces the legacy airport.
## Inherits BigLevel flight physics, weapons, FPV camera, HUD, audio and
## mission systems while supplying authored architecture, matte PBR surfaces,
## crisp runway 08/26 markings, MultiMesh vegetation/props and hollow trimesh
## collisions for fly-through hangars, terminal halls and overpass spans.

const MAP_MODELS := "res://maps/airport_new/models/"
const MAP_TEX := "res://maps/airport_new/textures/"
const PbrMapGraphicsScript := preload("res://scripts/util/pbr_map_graphics.gd")
const MAP_DATA := "res://maps/airport_new/data/"
const LOWPOLY_PROPS := "res://Assets/handcrafted/props_lowpoly/"
const FRONTLINE_DIR := "res://Assets/frontline/"

const VegAssetsScript := preload("res://scripts/util/vegetation_assets.gd")
const GRASS_SHADER := preload("res://Assets/grass_wind.gdshader")
const FreecourseScript := preload("res://scripts/util/freestyle_course.gd")
const AirportRingsScript := preload("res://maps/airport_new/scripts/airport_freestyle_rings.gd")
const FreestyleTerminalScript := preload("res://maps/airport_new/scripts/freestyle_terminal.gd")
const AirportAaaVisualsScript := preload("res://maps/airport_new/scripts/airport_aaa_visuals.gd")
const AirportArchOverhaulScript := preload("res://maps/airport_new/scripts/airport_architecture_overhaul.gd")

const DEFAULT_SPAWN_POS := Vector3(0.0, 2.8, -175.0)
const DEFAULT_SPAWN_YAW := PI

const HM_TLAT := 48.0690
const HM_TLON := 37.7415

const FREESTYLE_TERMINAL_FOOTPRINT := Rect2(-240.0, 0.0, 360.0, 110.0)

## Building and hangar clear boxes [x0, z0, x1, z1] in Godot world coords.
const SOLID_SITES := [
	[-32.0, 44.0, 120.0, 110.0],     # NewTerminal + HeroFacade
	[196.0, -24.0, 282.0, 48.0],     # ControlTower including the scaled slab
	[224.0, -326.0, 276.0, -274.0],  # FuelTanks actual world footprint
	[282.0, -98.0, 318.0, -62.0],    # RadarStation
	[-608.0, -168.0, -552.0, -112.0],# CollapsedHangar
	[352.0, 372.0, 442.0, 456.0],    # OldTerminalRuins
	[-235.0, 116.0, 235.0, 162.0],   # DepartureOverpass corridor
	[595.0, -195.0, 645.0, -145.0],  # AircraftWreck_A
	[-545.0, -60.0, -495.0, -10.0],  # AircraftWreck_B
	[405.0, 515.0, 455.0, 565.0],    # AirlinerWreck2
	[-235.0, -255.0, -195.0, -215.0],# RadarStation_West
	[308.0, -352.0, 332.0, -328.0],  # WaterTower
	[-366.0, 106.0, -334.0, 134.0],  # Substation
	[504.0, -276.0, 536.0, -244.0],  # FighterWreck
	[-494.0, -29.0, -466.0, -1.0],   # HeliWreck
	[108.0, 68.0, 162.0, 104.0],     # Crane + Scaffold_Hall
	[232.0, 22.0, 248.0, 38.0],      # Scaffold_Tower
	[-145.0, 203.0, -115.0, 227.0],  # Canopy_0
	[-55.0, 208.0, -25.0, 232.0],    # Canopy_1
	[45.0, 203.0, 75.0, 227.0],      # Canopy_2
	[125.0, 213.0, 155.0, 237.0],    # Canopy_3
	[-105.0, 243.0, -75.0, 267.0],   # Canopy_4
	[75.0, 248.0, 105.0, 272.0],     # Canopy_5
]

const BUILDING_EXCLUSIONS := SOLID_SITES + [
	[310.0, -218.0, 370.0, -152.0],  # Hangar_A
	[592.0, 6.0, 658.0, 74.0],       # Hangar_B (clear east pad)
	[-532.0, -74.0, -468.0, -6.0],   # Hangar_C
	[-186.0, -166.0, -124.0, -104.0],# Hangar_ApronWest
	[124.0, -296.0, 186.0, -234.0],  # Hangar_ApronNorth
]

## Authored open hangar fly-through axes [center, yaw_rad].
const HANGAR_CORRIDORS := [
	[Vector3(340.0, 0.0, -185.0), 0.35],
	[Vector3(625.0, 0.0, 40.0), -0.20],
	[Vector3(-500.0, 0.0, -40.0), 0.90],
	[Vector3(-155.0, 0.0, -135.0), 0.15],
	[Vector3(155.0, 0.0, -265.0), -0.25],
]

static var _cached_hm_grid: Array = []
static var _cached_hm_med := 0.0
static var _cached_hm_bounds := Vector4(-1000.0, 1000.0, -1000.0, 1000.0)
static var _cached_apron_polys: Array = []
static var _cached_taxi_polys: Array = []
static var _cached_apron_bounds: Array[Rect2] = []
static var _cached_taxi_bounds: Array[Rect2] = []
static var _airport_sky_mat: PanoramaSkyMaterial = null
static var _airport_model_cache: Dictionary = {}
static var _cached_context_block_grid: Dictionary = {}
const CONTEXT_GRID_CELL := 64.0

var _mats: Dictionary = {}
var _context_block_grid: Dictionary = {}
var _hm_grid: Array = []
var _hm_med := 0.0
var _hm_x0 := -1000.0
var _hm_x1 := 1000.0
var _hm_y0 := -1000.0
var _hm_y1 := 1000.0
var _apron_polys: Array = []
var _taxi_polys: Array = []
var _apron_bounds: Array[Rect2] = []
var _taxi_bounds: Array[Rect2] = []
var _airport_world_built := false
var _airport_materials_upgraded := false
var _sky_fill_light: DirectionalLight3D = null
var _airport_rng := RandomNumberGenerator.new()
var _grass_hide_attempts := 0
var _freestyle_building_boxes: Array = []


static func clear_static_caches() -> void:
	_cached_hm_grid.clear()
	_cached_apron_polys.clear()
	_cached_taxi_polys.clear()
	_cached_apron_bounds.clear()
	_cached_taxi_bounds.clear()
	_cached_hm_med = 0.0
	_cached_hm_bounds = Vector4(-1000.0, 1000.0, -1000.0, 1000.0)
	_airport_sky_mat = null
	_airport_model_cache.clear()
	_cached_context_block_grid.clear()
	AirportAaaVisualsScript.clear_static_caches()


func _uses_fictional_terminal() -> bool:
	return Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training


func _airport_building_boxes() -> Array:
	if not _uses_fictional_terminal():
		return BUILDING_EXCLUSIONS
	if _freestyle_building_boxes.is_empty():
		_freestyle_building_boxes = BUILDING_EXCLUSIONS.duplicate()
		var f := FREESTYLE_TERMINAL_FOOTPRINT
		_freestyle_building_boxes[0] = [f.position.x, f.position.y, f.end.x, f.end.y]
	return _freestyle_building_boxes


func _build_fictional_terminal() -> void:
	FreestyleTerminalScript.build(self, FREESTYLE_TERMINAL_FOOTPRINT,
			Callable(self, "_surface_h"), _mats)

func _heavy_footprint(x: float, z: float, pad: float) -> bool:
	# The bumper can breach hangar bays. Keep all other site exclusions.
	if _in_context_block_footprint(x, z, pad):
		return true
	return _blocked_by_sites(SOLID_SITES, x, z, pad)


func _in_building_footprint(x: float, z: float, pad: float = 0.0) -> bool:
	if _in_context_block_footprint(x, z, pad):
		return true
	return _blocked_by_sites(_airport_building_boxes(), x, z, pad)


func _in_context_block_footprint(x: float, z: float, pad: float = 0.0) -> bool:
	if _context_block_grid.is_empty():
		return false
	var gx0 := floori((x - pad) / CONTEXT_GRID_CELL)
	var gx1 := floori((x + pad) / CONTEXT_GRID_CELL)
	var gz0 := floori((z - pad) / CONTEXT_GRID_CELL)
	var gz1 := floori((z + pad) / CONTEXT_GRID_CELL)
	for gx in range(gx0, gx1 + 1):
		for gz in range(gz0, gz1 + 1):
			var cell := Vector2i(gx, gz)
			if not _context_block_grid.has(cell):
				continue
			for r in _context_block_grid[cell]:
				var rect: Rect2 = r
				if x >= rect.position.x - pad and x <= rect.end.x + pad \
						and z >= rect.position.y - pad and z <= rect.end.y + pad:
					return true
	return false


func _ensure_context_block_footprints() -> void:
	if not _cached_context_block_grid.is_empty():
		_context_block_grid = _cached_context_block_grid
		return
	var path := MAP_MODELS + "ContextBlocks.glb"
	if not ResourceLoader.exists(path):
		return
	var rects: Array[Rect2] = []
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := "user://terrain_cache/airport_ctx_rects_v1_%d.bin" % FileAccess.get_modified_time(path)
	if use_cache and FileAccess.file_exists(cache_path):
		var rf := FileAccess.open(cache_path, FileAccess.READ)
		if rf != null:
			var loaded: Variant = rf.get_var(false)
			rf.close()
			if loaded is Array:
				for item in loaded:
					if item is Rect2:
						rects.append(item as Rect2)
	if rects.is_empty():
		var packed := load(path) as PackedScene
		if packed == null:
			return
		var inst := packed.instantiate() as Node3D
		if inst == null:
			return
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for ch in n.get_children():
				stack.append(ch)
			if not (n is MeshInstance3D):
				continue
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var gt := mi.transform
			var pnode := mi.get_parent()
			while pnode != null and pnode != inst:
				if pnode is Node3D:
					gt = (pnode as Node3D).transform * gt
				pnode = pnode.get_parent()
			var ab := gt * mi.mesh.get_aabb()
			if ab.size.y < 1.2 or ab.size.x > 180.0 or ab.size.z > 180.0:
				continue
			rects.append(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z))
		inst.free()
		if use_cache and not rects.is_empty():
			DirAccess.make_dir_recursive_absolute("user://terrain_cache")
			var wf := FileAccess.open(cache_path, FileAccess.WRITE)
			if wf != null:
				wf.store_var(rects)
				wf.close()
	var grid: Dictionary = {}
	for rect in rects:
		var gx0 := floori(rect.position.x / CONTEXT_GRID_CELL)
		var gx1 := floori(rect.end.x / CONTEXT_GRID_CELL)
		var gz0 := floori(rect.position.y / CONTEXT_GRID_CELL)
		var gz1 := floori(rect.end.y / CONTEXT_GRID_CELL)
		for gx in range(gx0, gx1 + 1):
			for gz in range(gz0, gz1 + 1):
				var key := Vector2i(gx, gz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(rect)
	_cached_context_block_grid = grid
	_context_block_grid = grid


func _blocked_by_sites(sites: Array, x: float, z: float, pad: float) -> bool:
	for b in sites:
		if x >= float(b[0]) - pad and x <= float(b[2]) + pad and z >= float(b[1]) - pad and z <= float(b[3]) + pad:
			return true
	return super._in_building_footprint(x, z, pad)


func _map_path() -> String:
	return ""


func _apply_map_materials(_node: Node) -> void:
	pass


func _scatter_legacy_map(_instance: Node3D) -> void:
	pass


func _ready() -> void:
	MAP_GROUND_SAFE = 960.0
	MAP_FLIGHT_BOUND = 1040.0
	MAP_AIR_SAFE = 1000.0
	_ground_y = 0.35
	set_meta("disable_procedural_grass", true)
	skip_material_upgrade = true
	super._ready()
	var radio := get_node_or_null("RadioController")
	if radio != null:
		radio.set("hover_assist", false)
		radio.set("test_throttle", -1.0)
	_hide_legacy_grass()


func _load_map_async() -> void:
	var en := MenuUI.is_english()
	var t_ap_start := Time.get_ticks_msec()
	var t_ap := t_ap_start
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	_prepare_bedrock_floor()
	await _maybe_yield_load(54.0,
			"HEIGHTFIELD & DEM…" if en else "ПОБУДОВА РЕЛЬЄФУ АЕРОПОРТУ…")
	_build_heightfield()
	var t_hf := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(58.0,
			"AIRPORT PBR MATERIALS…" if en else "МАТЕРІАЛИ АЕРОПОРТУ…")
	_build_airport_materials()
	var t_mats := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(61.0,
			"TERMINAL & RUNWAY…" if en else "ТЕРМІНАЛ ТА ЗЛІТНА СМУГА…")
	if _airport_world_built:
		return
	_airport_world_built = true
	_airport_rng.seed = 480736
	await _build_airport_world_core_async()
	var t_core := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(67.0,
			"HANGARS & INFRASTRUCTURE…" if en else "АНГАРИ ТА ІНФРАСТРУКТУРА…")
	await _build_airport_world_structures_async()
	var t_structs := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(71.0,
			"RUNWAY MARKINGS…" if en else "РОЗМІТКА ЗПС ТА ПЕРОНУ…")
	_build_runway_markings()
	var t_mark := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(74.0,
			"AIRPORT PROPS…" if en else "ОБ'ЄКТИ АЕРОПОРТУ…")
	_build_airport_props_multimesh()
	var t_props := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(77.0,
			"VEGETATION & TREES…" if en else "РОСЛИННІСТЬ ТА ДЕРЕВА…")
	_build_airport_trees()
	var t_trees := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	await _maybe_yield_load(79.0,
			"STEPPE GRASS…" if en else "СТЕПОВА ТРАВА…")
	_build_airport_steppe_grass()
	var t_grass := Time.get_ticks_msec() - t_ap
	t_ap = Time.get_ticks_msec()
	AirportAaaVisualsScript.build_airport_aaa_pass(
			self,
			get_node_or_null("Sun") as DirectionalLight3D,
			Callable(self, "_surface_h"),
			QualityManagerScript.get_active_level(),
			QualityManagerScript.is_eco_mode())
	AirportArchOverhaulScript.build_all(
			self, Callable(self, "_surface_h"), _mats,
			AirportAaaVisualsScript.HANGAR_SPECS, _uses_fictional_terminal())
	var t_aaa := Time.get_ticks_msec() - t_ap
	print("[LOAD_TIMING] Airport total=%dms hf=%dms mats=%dms core=%dms structs=%dms markings=%dms props=%dms trees=%dms grass=%dms aaa=%dms" % [
		Time.get_ticks_msec() - t_ap_start, t_hf, t_mats, t_core, t_structs, t_mark, t_props, t_trees, t_grass, t_aaa
	])
	# _apply_airport_grade() runs once inside BigLevel._tune_map_environment() right
	# after QualityManager.apply_to_scene(), avoiding duplicate sky/material/LivingWorld work.
	await _maybe_yield_load(82.0,
			"FINALIZING AIRPORT…" if en else "ФІНАЛІЗАЦІЯ АЕРОПОРТУ…")


func _load_map() -> void:
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	_prepare_bedrock_floor()
	_build_heightfield()
	_build_airport_materials()
	_build_airport_world()
	_build_runway_markings()
	_build_airport_props_multimesh()
	_build_airport_trees()
	_build_airport_steppe_grass()
	AirportAaaVisualsScript.build_airport_aaa_pass(
			self,
			get_node_or_null("Sun") as DirectionalLight3D,
			Callable(self, "_surface_h"),
			QualityManagerScript.get_active_level(),
			QualityManagerScript.is_eco_mode())
	AirportArchOverhaulScript.build_all(
			self, Callable(self, "_surface_h"), _mats,
			AirportAaaVisualsScript.HANGAR_SPECS, _uses_fictional_terminal())
	_apply_airport_grade()


func _tune_map_environment() -> void:
	super._tune_map_environment()
	_apply_airport_grade()


func _apply_airport_grade() -> void:
	var qlevel := QualityManagerScript.get_active_level()
	var eco := QualityManagerScript.is_eco_mode()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if we != null and we.environment != null:
		var env := we.environment
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		if _airport_sky_mat != null:
			sky.sky_material = _airport_sky_mat
		else:
			var cc0_sky_path := "res://Assets/cc0_textures/kloofendal_48d_partly_cloudy_puresky.jpg"
			var sky_tex := load(cc0_sky_path) as Texture2D if ResourceLoader.exists(cc0_sky_path) else null
			if sky_tex != null:
				var pm := PanoramaSkyMaterial.new()
				pm.panorama = sky_tex
				pm.filter = true
				_airport_sky_mat = pm
				sky.sky_material = pm
			else:
				var sm := ProceduralSkyMaterial.new()
				sm.sky_top_color = Color(0.24, 0.44, 0.68)
				sm.sky_horizon_color = Color(0.88, 0.76, 0.60)
				sm.sky_curve = 0.14
				sm.sky_energy_multiplier = 0.96
				sm.ground_bottom_color = Color(0.30, 0.27, 0.21)
				sm.ground_horizon_color = Color(0.82, 0.72, 0.56)
				sm.ground_curve = 0.10
				sm.sun_angle_max = 6.0
				sm.sun_curve = 0.05
				sky.sky_material = sm
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky = sky
		QualityManagerScript.apply_daylight_preset(env, sun)
		env.background_energy_multiplier = 1.02
		PbrMapGraphicsScript.apply_ios_pc_grade(env, sun, "airport")
		_apply_airport_agx_grade(env)
		if not _airport_materials_upgraded:
			_airport_materials_upgraded = true
			MaterialUpgrader.upgrade(self, "airport")
		var ambience := preload("res://scripts/util/map_ambience_player.gd").attach(self, "airport", -11.0, Callable(self, "_surface_h"))
		if ambience != null:
			ambience.set_hangars(HANGAR_CORRIDORS)
		WinterSnowSystem.attach(self, Callable(self, "_surface_h"), 1.15)

	if sun != null:
		sun.rotation_degrees = Vector3(-23.5, -56.0, 0.0)
		sun.light_color = Color(1.0, 0.93, 0.81)
		sun.light_energy = 2.48
		sun.light_volumetric_fog_energy = 0.0
		QualityManagerScript.apply_sun(sun)
		if not OS.has_environment("QA_NO_SHADOW"):
			if qlevel == QualityManager.Level.LOW or eco or QualityManager.is_mobile_renderer():
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 100.0 if (qlevel == QualityManager.Level.LOW or eco) else 135.0
				sun.directional_shadow_split_1 = 0.24
				sun.directional_shadow_fade_start = 0.84
				sun.directional_shadow_blend_splits = false
				sun.shadow_bias = 0.030
				sun.shadow_normal_bias = 1.10
				sun.shadow_blur = 0.90
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 220.0
				sun.directional_shadow_split_1 = 0.11
				sun.directional_shadow_split_2 = 0.32
				sun.directional_shadow_split_3 = 0.64
				sun.directional_shadow_fade_start = 0.86
				sun.directional_shadow_blend_splits = true
				sun.shadow_bias = 0.025
				sun.shadow_normal_bias = 1.05
				sun.shadow_blur = 0.90
		if we != null and we.environment != null:
			QualityManagerScript.align_sky_to_sun(we.environment, sun)

	var old_fill := get_node_or_null("FillLight") as DirectionalLight3D
	if old_fill != null:
		old_fill.queue_free()

	# Cool shadowless sky bounce fill for rich shadow/sun contrast inside open hangars.
	var sky_fill := get_node_or_null("AirportSkyFill") as DirectionalLight3D
	if sky_fill == null:
		sky_fill = DirectionalLight3D.new()
		sky_fill.name = "AirportSkyFill"
		add_child(sky_fill)
	_sky_fill_light = sky_fill
	sky_fill.shadow_enabled = false
	sky_fill.rotation_degrees = Vector3(-40.0, (sun.rotation_degrees.y if sun != null else -56.0) + 180.0, 0.0)
	sky_fill.light_color = Color(0.58, 0.75, 0.98)
	sky_fill.light_energy = 0.56
	sky_fill.light_specular = 0.14
	sky_fill.light_volumetric_fog_energy = 0.0

	AirportAaaVisualsScript.sync_to_sun_and_quality(self, sun, qlevel, eco)


func _apply_airport_agx_grade(env: Environment) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.02
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.68
	env.ambient_light_color = Color(0.56, 0.69, 0.86)
	# Keep hangar structure readable against the sunlit apron.
	env.ambient_light_energy = 0.80 if _weather != 3 else 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.03
	env.tonemap_white = 6.4
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.04
	env.adjustment_color_correction = AirportAaaVisualsScript.get_cinematic_agx_lut()
	# Hard Rule 1: keep all Forward+/heavy screen-space passes strictly disabled on iOS Mobile.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0
	env.fog_height_density = 0.0
	env.sdfgi_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ssr_enabled = false
	if _weather != 3:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.00042
		env.fog_light_color = Color(0.76, 0.83, 0.91)
		env.fog_light_energy = 0.96
		env.fog_sun_scatter = 0.26
		env.fog_aerial_perspective = 0.58
		env.fog_sky_affect = 0.20
	if _is_mobile_runtime() and _weather == 0:
		preload("res://scripts/util/mobile_daylight.gd").apply(env, "Airport")


func _apply_weather() -> void:
	super._apply_weather()
	if _weather == 0:
		var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			_apply_airport_agx_grade(we.environment)
	AirportAaaVisualsScript.sync_rain_wetness(_mats, 0.85 if _weather == 1 else 0.0)


func _hide_legacy_grass() -> void:
	_grass_hide_attempts += 1
	for n in ["DenseGrassFoliage", "DenseGrassFar", "FollowGrass"]:
		var node := get_node_or_null(n)
		if node != null:
			node.visible = false
	if _grass_hide_attempts < 4:
		call_deferred("_hide_legacy_grass")


# ------------------------------------------------------------------ heightfield
func _build_heightfield() -> void:
	if not _cached_hm_grid.is_empty():
		_hm_grid = _cached_hm_grid
		_hm_med = _cached_hm_med
		_hm_x0 = _cached_hm_bounds.x
		_hm_x1 = _cached_hm_bounds.y
		_hm_y0 = _cached_hm_bounds.z
		_hm_y1 = _cached_hm_bounds.w
		_apron_polys = _cached_apron_polys
		_taxi_polys = _cached_taxi_polys
		_apron_bounds = _cached_apron_bounds
		_taxi_bounds = _cached_taxi_bounds
		return

	var use_hf_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var hf_cache_path := "user://terrain_cache/airport_hf_v1_%d_%d.bin" % [
		FileAccess.get_modified_time(MAP_DATA + "dem_wide.json"),
		FileAccess.get_modified_time(MAP_DATA + "geo_wide.json"),
	]
	if use_hf_cache and FileAccess.file_exists(hf_cache_path):
		var cf := FileAccess.open(hf_cache_path, FileAccess.READ)
		if cf != null:
			var loaded: Variant = cf.get_var(false)
			cf.close()
			if loaded is Dictionary:
				var d: Dictionary = loaded
				_hm_grid = d.get("hm_grid", [])
				_hm_med = float(d.get("hm_med", 0.0))
				var hb: Vector4 = d.get("hm_bounds", Vector4(-1000.0, 1000.0, -1000.0, 1000.0))
				_hm_x0 = hb.x; _hm_x1 = hb.y; _hm_y0 = hb.z; _hm_y1 = hb.w
				_apron_polys = d.get("apron_polys", [])
				_taxi_polys = d.get("taxi_polys", [])
				var ab_raw: Array = d.get("apron_bounds", [])
				var tb_raw: Array = d.get("taxi_bounds", [])
				_apron_bounds.clear()
				for r in ab_raw:
					_apron_bounds.append(r as Rect2)
				_taxi_bounds.clear()
				for r in tb_raw:
					_taxi_bounds.append(r as Rect2)
				_cached_hm_grid = _hm_grid
				_cached_hm_med = _hm_med
				_cached_hm_bounds = hb
				_cached_apron_polys = _apron_polys
				_cached_taxi_polys = _taxi_polys
				_cached_apron_bounds = _apron_bounds
				_cached_taxi_bounds = _taxi_bounds
				return

	var f := FileAccess.open(MAP_DATA + "dem_wide.json", FileAccess.READ)
	if f != null:
		var dem: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if dem is Dictionary:
			var n: int = int(dem["n"])
			var lat_r: Array = dem["lat_range"]
			var lon_r: Array = dem["lon_range"]
			_hm_y0 = deg_to_rad(float(lat_r[0]) - HM_TLAT) * 6371000.0
			_hm_y1 = deg_to_rad(float(lat_r[1]) - HM_TLAT) * 6371000.0
			var kx := cos(deg_to_rad(HM_TLAT))
			_hm_x0 = deg_to_rad(float(lon_r[0]) - HM_TLON) * 6371000.0 * kx
			_hm_x1 = deg_to_rad(float(lon_r[1]) - HM_TLON) * 6371000.0 * kx
			var g: Array = []
			for row_v in dem["grid_south_to_north"]:
				var r := PackedFloat32Array()
				for v in row_v:
					r.append(float(v))
				g.append(r)
			for _it in 8:
				var ng: Array = []
				for i in n:
					var nr := PackedFloat32Array()
					for j in n:
						var s := 0.0
						var c := 0
						for di in [-1, 0, 1]:
							for dj in [-1, 0, 1]:
								var ii: int = i + di
								var jj: int = j + dj
								if ii >= 0 and ii < n and jj >= 0 and jj < n:
									s += float((g[ii] as PackedFloat32Array)[jj])
									c += 1
						nr.append(s / float(c))
					ng.append(nr)
				g = ng
			_hm_grid = g
			var flat: Array = []
			for row_v in g:
				for v in row_v:
					flat.append(float(v))
			flat.sort()
			_hm_med = float(flat[flat.size() / 2])

	var gf := FileAccess.open(MAP_DATA + "geo_wide.json", FileAccess.READ)
	if gf != null:
		var geo: Variant = JSON.parse_string(gf.get_as_text())
		gf.close()
		if geo is Dictionary:
			for feat_v in geo["features"]:
				var feat: Dictionary = feat_v
				var tags: Dictionary = feat["tags"]
				var aeroway := String(tags.get("aeroway", ""))
				if aeroway != "apron" and aeroway != "taxiway" and aeroway != "taxilane":
					continue
				var pts: Array = feat["pts"]
				if pts.size() < 3:
					continue
				var poly := PackedVector2Array()
				for p_v in pts:
					var pp: Array = p_v
					poly.append(Vector2(float(pp[0]), float(pp[1])))
				if poly.size() > 1 and poly[0] == poly[poly.size() - 1]:
					poly.remove_at(poly.size() - 1)
				var mnx := 1e9
				var mxx := -1e9
				var mny := 1e9
				var mxy := -1e9
				for p2 in poly:
					mnx = minf(mnx, p2.x); mxx = maxf(mxx, p2.x)
					mny = minf(mny, p2.y); mxy = maxf(mxy, p2.y)
				var rect := Rect2(mnx, mny, mxx - mnx, mxy - mny)
				var area := rect.size.x * rect.size.y
				var nm := String(tags.get("name", ""))
				if aeroway == "apron":
					if nm == "Apron K" or nm == "Apron L" or (area > 800.0 and absf(mnx) <= 1080.0 and absf(mny) <= 1080.0):
						_apron_polys.append(poly)
						_apron_bounds.append(rect)
				else:
					if area > 900.0 and absf(mnx) <= 1080.0 and absf(mny) <= 1080.0:
						_taxi_polys.append(poly)
						_taxi_bounds.append(rect)

	_cached_hm_grid = _hm_grid
	_cached_hm_med = _hm_med
	_cached_hm_bounds = Vector4(_hm_x0, _hm_x1, _hm_y0, _hm_y1)
	_cached_apron_polys = _apron_polys
	_cached_taxi_polys = _taxi_polys
	_cached_apron_bounds = _apron_bounds
	_cached_taxi_bounds = _taxi_bounds
	if use_hf_cache and not _hm_grid.is_empty():
		DirAccess.make_dir_recursive_absolute("user://terrain_cache")
		var wcf := FileAccess.open(hf_cache_path, FileAccess.WRITE)
		if wcf != null:
			wcf.store_var({
				"hm_grid": _hm_grid,
				"hm_med": _hm_med,
				"hm_bounds": _cached_hm_bounds,
				"apron_polys": _apron_polys,
				"taxi_polys": _taxi_polys,
				"apron_bounds": _apron_bounds,
				"taxi_bounds": _taxi_bounds,
			})
			wcf.close()


func _terrain_h(x: float, z_godot: float) -> float:
	if _hm_grid.is_empty():
		return -0.2
	var ny := -z_godot
	var n: int = _hm_grid.size()
	var gx := clampf((x - _hm_x0) / maxf(_hm_x1 - _hm_x0, 1.0) * float(n - 1), 0.0, float(n - 1))
	var gy := clampf((ny - _hm_y0) / maxf(_hm_y1 - _hm_y0, 1.0) * float(n - 1), 0.0, float(n - 1))
	var x0i := int(floor(gx))
	var y0i := int(floor(gy))
	var x1i := mini(x0i + 1, n - 1)
	var y1i := mini(y0i + 1, n - 1)
	var fx := gx - float(x0i)
	var fy := gy - float(y0i)
	var g00: float = (_hm_grid[y0i] as PackedFloat32Array)[x0i]
	var g10: float = (_hm_grid[y0i] as PackedFloat32Array)[x1i]
	var g01: float = (_hm_grid[y1i] as PackedFloat32Array)[x0i]
	var g11: float = (_hm_grid[y1i] as PackedFloat32Array)[x1i]
	var hraw := lerpf(lerpf(g00, g10, fx), lerpf(g01, g11, fx), fy)
	var h := clampf(hraw - _hm_med, -1.2, 1.2)
	var pt := Vector2(x, ny)
	if pt.distance_to(Vector2(-40.0, 189.0)) < 520.0 or pt.distance_to(Vector2(545.0, 187.0)) < 470.0:
		h = -0.15
	if pt.distance_to(Vector2(44.0, -41.0)) < 240.0:
		h = -0.15
	if absf(ny - 675.0) < 110.0:
		h = minf(h, -0.05)
	return h - 0.2


func _in_poly_xy(px: float, py: float, poly: PackedVector2Array) -> bool:
	var inside := false
	var j: int = poly.size() - 1
	for i in poly.size():
		var xi: float = poly[i].x
		var yi: float = poly[i].y
		var xj: float = poly[j].x
		var yj: float = poly[j].y
		if ((yi > py) != (yj > py)) and (px < (xj - xi) * (py - yi) / (yj - yi + 1e-9) + xi):
			inside = not inside
		j = i
	return inside


func _surface_h(x: float, z_godot: float) -> float:
	var t := _terrain_h(x, z_godot)
	var ny := -z_godot
	for idx in range(_apron_polys.size()):
		if idx < _apron_bounds.size():
			var b := _apron_bounds[idx]
			if x < b.position.x or x > b.end.x or ny < b.position.y or ny > b.end.y:
				continue
		if _in_poly_xy(x, ny, _apron_polys[idx]):
			t = maxf(t, 0.35)
			break
	for idx in range(_taxi_polys.size()):
		if idx < _taxi_bounds.size():
			var b := _taxi_bounds[idx]
			if x < b.position.x or x > b.end.x or ny < b.position.y or ny > b.end.y:
				continue
		if _in_poly_xy(x, ny, _taxi_polys[idx]):
			t = maxf(t, 0.30)
			break
	if absf(z_godot + 675.0) < 32.0 and absf(x) < 1078.0:
		t = maxf(t, 0.14)
	if x >= -25.0 and x <= 113.0 and z_godot >= 53.0 and z_godot <= 102.0:
		t = maxf(t, 0.45)
	return t


func _find_ground_y(x: float, z: float) -> float:
	return _surface_h(x, z)


func _is_on_paved_surface(x: float, z_godot: float, margin: float = 0.0) -> bool:
	var ny := -z_godot
	for idx in range(_apron_polys.size()):
		if idx < _apron_bounds.size():
			var b := _apron_bounds[idx]
			if x < b.position.x or x > b.end.x or ny < b.position.y or ny > b.end.y:
				continue
		if _in_poly_xy(x, ny, _apron_polys[idx]):
			return true
	for idx in range(_taxi_polys.size()):
		if idx < _taxi_bounds.size():
			var b := _taxi_bounds[idx]
			if x < b.position.x or x > b.end.x or ny < b.position.y or ny > b.end.y:
				continue
		if _in_poly_xy(x, ny, _taxi_polys[idx]):
			return true
	if margin > 0.1:
		for idx in range(_apron_polys.size()):
			if idx < _apron_bounds.size():
				var b := _apron_bounds[idx]
				if x < b.position.x - margin or x > b.end.x + margin \
						or ny < b.position.y - margin or ny > b.end.y + margin:
					continue
			var poly: PackedVector2Array = _apron_polys[idx]
			for off in [Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
				if _in_poly_xy(x + off.x, ny + off.y, poly):
					return true
		for idx in range(_taxi_polys.size()):
			if idx < _taxi_bounds.size():
				var b := _taxi_bounds[idx]
				if x < b.position.x - margin or x > b.end.x + margin \
						or ny < b.position.y - margin or ny > b.end.y + margin:
					continue
			var poly: PackedVector2Array = _taxi_polys[idx]
			for off in [Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
				if _in_poly_xy(x + off.x, ny + off.y, poly):
					return true
	# Runway 08/26 strip (incl. shoulder buffer)
	var rwy_ang := deg_to_rad(0.8)
	var rwy_z := -675.0 - x * sin(rwy_ang)
	if absf(z_godot - rwy_z) < 34.0 + margin and absf(x) < 1085.0 + margin:
		return true
	# South landside road + parking strip
	if z_godot >= 178.0 - margin and z_godot <= 272.0 + margin and absf(x) <= 530.0:
		return true
	# East access road near tower & fuel depot
	if x >= 220.0 - margin and x <= 440.0 + margin and z_godot >= -230.0 and z_godot <= 210.0:
		if absf((z_godot - 60.0) + (x - 264.0) * 0.36) < 12.0 + margin:
			return true
	return false


func _is_inside_building_or_hangar(x: float, z_godot: float, pad: float = 0.0) -> bool:
	for b in _airport_building_boxes():
		if x >= float(b[0]) - pad and x <= float(b[2]) + pad \
				and z_godot >= float(b[1]) - pad and z_godot <= float(b[3]) + pad:
			return true
	return false


func _is_in_hangar_corridor(x: float, z_godot: float, pad: float = 16.0) -> bool:
	for h in HANGAR_CORRIDORS:
		var hc: Vector3 = h[0]
		var yaw: float = float(h[1])
		var rel := Vector3(x - hc.x, 0.0, z_godot - hc.z).rotated(Vector3.UP, -yaw)
		if absf(rel.x) < 28.5 + pad and absf(rel.z) < 17.5 + pad * 0.4:
			return true
	return false


func _build_freestyle_exclusions() -> Array:
	var excl: Array = []
	for box in _airport_building_boxes():
		excl.append(box)
	excl.append([225.0, -325.0, 275.0, -275.0])  # FuelTanks actual footprint
	excl.append([308.0, -352.0, 332.0, -328.0])  # WaterTower actual footprint
	for wp in AirportRingsScript.waypoints():
		excl.append(wp)
	return excl


func _is_in_freestyle_clear_zone(x: float, z_godot: float, extra_pad: float = 0.0) -> bool:
	var zones := [
		[-28.0, -40.0, 0.0, -8.0],     # North Apron Crate & Container Chicane
		[-8.0, 268.0, 66.0, 306.0],    # South Cargo Container Tunnel & Crate Alley
		[36.0, -222.0, 74.0, -188.0],  # NE Apron Cargo Finish Chicane
	]
	for zbox in zones:
		if x >= float(zbox[0]) - extra_pad and x <= float(zbox[2]) + extra_pad \
				and z_godot >= float(zbox[1]) - extra_pad and z_godot <= float(zbox[3]) + extra_pad:
			return true
	var p2 := Vector2(x, z_godot)
	var gate_r := 11.5 + extra_pad
	var gate_r_sq := gate_r * gate_r
	for gpt in AirportRingsScript.gate_xz_points():
		if p2.distance_squared_to(gpt) < gate_r_sq:
			return true
	return false


func _is_ground_spot_clear(x: float, z: float) -> bool:
	if absf(x) > MAP_GROUND_SAFE or absf(z) > MAP_GROUND_SAFE:
		return false
	return not _is_inside_building_or_hangar(x, z, 3.0) \
			and not _in_context_block_footprint(x, z, 2.5) \
			and not _is_in_hangar_corridor(x, z, 10.0)


func _special_ground_point(x: float, z: float) -> Vector3:
	var px := clampf(x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	var pz := clampf(z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	if not _is_ground_spot_clear(px, pz):
		for r in [24.0, 48.0, 76.0]:
			for a_i in range(8):
				var ang := TAU * float(a_i) / 8.0
				var cx := clampf(px + cos(ang) * r, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
				var cz := clampf(pz + sin(ang) * r, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
				if _is_ground_spot_clear(cx, cz):
					return Vector3(cx, _surface_h(cx, cz) + 0.05, cz)
	return Vector3(px, _surface_h(px, pz) + 0.05, pz)


# ------------------------------------------------------------------ materials
func _pbr_mat(mat_name: String, set_name: String, tint: Color, world_scale: float,
		rough: float = 0.94, specular: float = 0.14, metal: float = 0.0,
		normal_scale: float = 0.72) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = mat_name
	m.albedo_texture = load(MAP_TEX + set_name + "_albedo.png")
	m.albedo_color = tint
	var orm := load(MAP_TEX + set_name + "_orm.png") as Texture2D
	if orm != null:
		m.ao_texture = orm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if metal > 0.01:
			m.metallic_texture = orm
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.normal_texture = load(MAP_TEX + set_name + "_normal.png")
	m.normal_enabled = (m.normal_texture != null)
	m.normal_scale = normal_scale
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = specular
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(world_scale, world_scale, world_scale)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _flat_mat(mat_name: String, col: Color, rough: float = 0.92, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = mat_name
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.12
	PbrMapGraphicsScript.apply_markings_microdetail(m)
	return m


func _build_airport_materials() -> void:
	var qlevel := QualityManagerScript.get_active_level()
	var conc_alb := load(MAP_TEX + "concrete_albedo.png") as Texture2D
	var conc_nrm := load(MAP_TEX + "concrete_normal.png") as Texture2D
	var conc_orm := load(MAP_TEX + "concrete_orm.png") as Texture2D
	var asp_alb := load(MAP_TEX + "asphalt_albedo.png") as Texture2D
	var asp_nrm := load(MAP_TEX + "asphalt_normal.png") as Texture2D
	var asp_orm := load(MAP_TEX + "asphalt_orm.png") as Texture2D
	var stp_alb := load(MAP_TEX + "steppe_albedo.png") as Texture2D
	var stp_nrm := load(MAP_TEX + "steppe_normal.png") as Texture2D
	var stp_orm := load(MAP_TEX + "steppe_orm.png") as Texture2D
	var rst_alb := load(MAP_TEX + "rustmetal_albedo.png") as Texture2D
	var rst_nrm := load(MAP_TEX + "rustmetal_normal.png") as Texture2D
	var rst_orm := load(MAP_TEX + "rustmetal_orm.png") as Texture2D

	# Phase 2.2 high-contrast PBR ShaderMaterials (matte concrete 0.85, painted metal hangars 0.38, puddles 0.07)
	_mats["Concrete"] = AirportAaaVisualsScript.make_airport_surface_material("Concrete", conc_alb, conc_nrm, conc_orm, qlevel)
	_mats["ConcreteDark"] = AirportAaaVisualsScript.make_airport_surface_material("ConcreteDark", conc_alb, conc_nrm, conc_orm, qlevel)
	_mats["ConcreteSlab"] = AirportAaaVisualsScript.make_airport_surface_material("ConcreteSlab", conc_alb, conc_nrm, conc_orm, qlevel)
	_mats["ConcreteLight"] = AirportAaaVisualsScript.make_airport_surface_material("ConcreteLight", conc_alb, conc_nrm, conc_orm, qlevel)
	_mats["ApronSlab"] = AirportAaaVisualsScript.make_airport_surface_material("ApronSlab", conc_alb, conc_nrm, conc_orm, qlevel)
	_mats["Asphalt"] = AirportAaaVisualsScript.make_airport_surface_material("Asphalt", asp_alb, asp_nrm, asp_orm, qlevel)
	_mats["Steppe"] = AirportAaaVisualsScript.make_airport_surface_material("Steppe", stp_alb, stp_nrm, stp_orm, qlevel)
	_mats["HangarPaintedCladding"] = AirportAaaVisualsScript.make_airport_surface_material("HangarPaintedCladding", rst_alb, rst_nrm, rst_orm, qlevel)
	_mats["HangarPaintedFrame"] = AirportAaaVisualsScript.make_airport_surface_material("HangarPaintedFrame", rst_alb, rst_nrm, rst_orm, qlevel)
	_mats["FuelTankPainted"] = AirportAaaVisualsScript.make_airport_surface_material("FuelTankPainted", rst_alb, rst_nrm, rst_orm, qlevel)

	# Weathered rusted metal kept for wrecks, collapsed hangar, scaffolds & masts
	_mats["RustSteel"] = _pbr_mat("PBR_RustSteel", "rustmetal", Color(0.70, 0.63, 0.57), 0.42, 0.84, 0.24, 0.42, 0.50)
	_mats["CorrugatedRust"] = _pbr_mat("PBR_CorrugatedRust", "rustmetal", Color(0.76, 0.69, 0.63), 0.28, 0.86, 0.22, 0.34, 0.52)
	_mats["DarkSteel"] = _pbr_mat("PBR_DarkSteel", "rustmetal", Color(0.58, 0.60, 0.62), 0.45, 0.72, 0.28, 0.30, 0.52)

	var flood_lens := StandardMaterial3D.new()
	flood_lens.resource_name = "PBR_FloodlightLens"
	flood_lens.albedo_color = Color(0.92, 0.94, 0.96)
	flood_lens.metallic = 0.12
	flood_lens.metallic_specular = 0.68
	flood_lens.roughness = 0.22
	flood_lens.emission_enabled = true
	flood_lens.emission = Color(1.0, 0.94, 0.80)
	flood_lens.emission_energy_multiplier = 0.55
	_mats["FloodlightLens"] = flood_lens

	# Crisp paint markings with dedicated aggregate texture so MaterialUpgrader preserves bright paint
	var paint_tex := AirportAaaVisualsScript.get_marking_paint_tex()
	var m_white := _flat_mat("MarkingWhite", Color(0.91, 0.90, 0.86), 0.84, 0.0)
	m_white.albedo_texture = paint_tex
	var m_yellow := _flat_mat("MarkingYellow", Color(0.90, 0.69, 0.14), 0.84, 0.0)
	m_yellow.albedo_texture = paint_tex
	_mats["MarkingWhite"] = m_white
	_mats["MarkingYellow"] = m_yellow

	var glass := StandardMaterial3D.new()
	glass.resource_name = "PBR_BrokenGlass"
	glass.albedo_color = Color(0.20, 0.31, 0.41, 0.60)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.24
	glass.metallic_specular = 0.88
	glass.roughness = 0.07
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats["BrokenGlass"] = glass


# ------------------------------------------------------------------ world build
func _build_airport_world() -> void:
	if _airport_world_built:
		return
	_airport_world_built = true
	_airport_rng.seed = 480736
	_build_airport_world_core()
	_build_airport_world_structures()


func _build_airport_world_core() -> void:

	# Deep world plane safety net under DEM terrain
	var gb := StaticBody3D.new()
	gb.name = "AirportBasePlane"
	gb.collision_layer = 1
	gb.collision_mask = 1
	var gs := CollisionShape3D.new()
	gs.shape = WorldBoundaryShape3D.new()
	gb.add_child(gs)
	gb.position = Vector3(0.0, -1.5, 0.0)
	add_child(gb)

	# Distant steppe disc out to 3400 m horizon
	var disc := MeshInstance3D.new()
	disc.name = "SteppeHorizonDisc"
	var dm := CylinderMesh.new()
	dm.top_radius = 3400.0
	dm.bottom_radius = 3400.0
	dm.height = 0.4
	dm.radial_segments = 48
	disc.mesh = dm
	disc.position = Vector3(0.0, -0.62, 0.0)
	disc.material_override = _mats["Steppe"]
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	# Ground + Apron + Runway (exact trimesh floor collision so drone & vehicles sit flush)
	_load_airport_model("ApronAndRunway.glb", Vector3.ZERO, 0.0, true, "ApronAndRunway", 1.0, false, true)

	# Core architectural landmarks (hollow trimesh collisions, fly-through interiors/openings preserved).
	# These GLBs are authored in world coordinates around the apron plane, so
	# their sink depth is relative to the measured apron surface height here
	# instead of a magic absolute Y (-0.3 sat 0.65 m under the 0.35 m apron).
	var apron_y := _surface_h(0.0, 0.0)
	if _uses_fictional_terminal():
		_build_fictional_terminal()
	else:
		_load_airport_model("NewTerminal.glb", Vector3(0.0, apron_y - 0.65, 0.0), 0.0, true, "NewTerminal")
	_load_airport_model("ControlTower.glb", Vector3(0.0, apron_y - 0.65, 0.0), 0.0, true, "ControlTower", 1.15)
	_load_airport_model("DepartureOverpass.glb", Vector3(0.0, apron_y - 0.95, 0.0), 0.0, true, "DepartureOverpass")
	_load_airport_model("ContextBlocks.glb", Vector3(0.0, apron_y - 0.75, 0.0), 0.0, true, "ContextBlocks")
	_ensure_context_block_footprints()
	_load_airport_model("OldTerminalRuins.glb", Vector3(0.0, apron_y - 0.75, 0.0), 0.0, true, "OldTerminalRuins", 1.15)
	if not _uses_fictional_terminal():
		_load_airport_model("HeroFacade.glb", Vector3(20.0, _surface_h(20.0, 102.5), 102.5), 0.0, true, "HeroFacade", 1.28)
		_load_airport_model("HeroFacade.glb", Vector3(20.0, _surface_h(20.0, 52.5), 52.5), PI, true, "HeroFacadeNorth", 1.28)
	# ControlTower.glb already includes its own cab and roof.

	# Wrecks, industrial structures & open-ended hangars
func _build_airport_world_structures() -> void:
	_load_airport_model("AircraftWreck.glb", Vector3(620.0, _surface_h(620.0, -170.0), -170.0), 0.7, true, "AircraftWreck_A", 1.0, false, false, true)
	_load_airport_model("AircraftWreck.glb", Vector3(-520.0, _surface_h(-520.0, -35.0), -35.0), -0.5, true, "AircraftWreck_B", 0.8, false, false, true)
	_load_airport_model("AirlinerWreck2.glb", Vector3(430.0, _surface_h(430.0, 540.0) - 0.2, 540.0), 1.5, true, "AirlinerWreck2", 1.0, false, false, true)
	_load_airport_model("FighterWreck.glb", Vector3(520.0, _surface_h(520.0, -260.0) - 0.35, -260.0), 2.2, true, "FighterWreck", 1.0, true, false, true)
	_load_airport_model("HeliWreck.glb", Vector3(-480.0, _surface_h(-480.0, -15.0) - 0.25, -15.0), 0.8, true, "HeliWreck", 1.0, true, false, true)
	_load_airport_model("RadarStation.glb", Vector3(300.0, _surface_h(300.0, -80.0), -80.0), 0.4, true, "RadarStation", 1.0, true, false, true)
	_load_airport_model("RadarStation.glb", Vector3(-215.0, _surface_h(-215.0, -235.0), -235.0), -0.65, true, "RadarStation_West", 1.0, true, false, true)
	_load_airport_model("FuelTanks.glb", Vector3(250.0, _surface_h(250.0, -300.0), -300.0), 0.3, true, "FuelTanks", 1.0, true, false, false)
	var crane_x := 152.0 if _uses_fictional_terminal() else 118.0
	var scaffold_x := 146.0 if _uses_fictional_terminal() else 112.0
	var scaffold_z := 96.0 if _uses_fictional_terminal() else 95.0
	_load_airport_model("Crane.glb", Vector3(crane_x, _surface_h(crane_x, 78.0), 78.0), -0.5, true, "Crane", 1.0, true)
	_load_airport_model("Scaffold.glb", Vector3(scaffold_x, _surface_h(scaffold_x, scaffold_z), scaffold_z), 0.2, true, "Scaffold_Hall", 1.0, true)
	_load_airport_model("Scaffold.glb", Vector3(240.0, _surface_h(240.0, 30.0), 30.0), -0.3, true, "Scaffold_Tower", 1.0, true)
	_load_airport_model("Substation.glb", Vector3(-350.0, _surface_h(-350.0, 120.0), 120.0), 0.4, true, "Substation", 1.0, true, false, true)
	_load_airport_model("WaterTower.glb", Vector3(320.0, _surface_h(320.0, -340.0), -340.0), 0.0, true, "WaterTower", 1.0, true, false, false)
	_load_airport_model("CollapsedHangar.glb", Vector3(-580.0, _surface_h(-580.0, -140.0), -140.0), 0.5, true, "CollapsedHangar", 1.0, true)

	# Clean widebody fly-through Hangars A, B, C + apron fly-through hangars (monumental scale 1.34)
	_load_airport_model("Hangar.glb", Vector3(340.0, _surface_h(340.0, -185.0), -185.0), 0.35, true, "Hangar_A", 1.34)
	_load_airport_model("Hangar.glb", Vector3(625.0, _surface_h(625.0, 40.0), 40.0), -0.20, true, "Hangar_B", 1.34)
	_load_airport_model("Hangar.glb", Vector3(-500.0, _surface_h(-500.0, -40.0), -40.0), 0.90, true, "Hangar_C", 1.34)
	_load_airport_model("Hangar.glb", Vector3(-155.0, _surface_h(-155.0, -135.0), -135.0), 0.15, true, "Hangar_ApronWest", 1.34)
	_load_airport_model("Hangar.glb", Vector3(155.0, _surface_h(155.0, -265.0), -265.0), -0.25, true, "Hangar_ApronNorth", 1.34)

	# The unsupported decorative crane is not instantiated.

	var watch_spots := [
		[-1005.0, -1005.0, 0.78, "WatchTower_NW"],
		[1005.0, -1005.0, -0.78, "WatchTower_NE"],
		[0.0, -1010.0, 0.0, "WatchTower_N"],
		[0.0, 1010.0, PI, "WatchTower_S"],
	]
	for ws in watch_spots:
		_load_airport_model("WatchTower.glb", Vector3(ws[0], _surface_h(ws[0], ws[1]), ws[1]), ws[2], true, ws[3], 1.0, true)

	var canopy_pos := [
		Vector3(-130.0, 0.0, 215.0), Vector3(-40.0, 0.0, 220.0),
		Vector3(60.0, 0.0, 215.0), Vector3(140.0, 0.0, 225.0),
		Vector3(-90.0, 0.0, 255.0), Vector3(90.0, 0.0, 260.0),
	]
	for ci in range(canopy_pos.size()):
		var cp: Vector3 = canopy_pos[ci]
		var cyaw := 0.0 if (ci == 1 or ci == 2) else _airport_rng.randf_range(-0.3, 0.3)
		_load_airport_model("Canopy.glb", Vector3(cp.x, _surface_h(cp.x, cp.z), cp.z),
				cyaw, true, "Canopy_%d" % ci, 1.15, true)
	# Wave 2: 64 large airport-themed freestyle structures + winter snowfall & vehicle snow tracks
	FreestylePropsScript.populate(self, "airport", Callable(self, "_surface_h"), _build_freestyle_exclusions(), DEFAULT_SPAWN_POS, 64, 52.0, 520.0)
	WinterSnowScript.attach(self, Callable(self, "_surface_h"), 1.05)

	var mast_spots := [
		Vector3(-255.0, 0.0, -355.0), Vector3(165.0, 0.0, -350.0),
		Vector3(-255.0, 0.0, -30.0), Vector3(165.0, 0.0, -20.0),
		Vector3(260.0, 0.0, -120.0), Vector3(-285.0, 0.0, -190.0),
		Vector3(40.0, 0.0, -372.0), Vector3(-120.0, 0.0, -16.0 if _uses_fictional_terminal() else 95.0),
		Vector3(-800.0, 0.0, -640.0), Vector3(800.0, 0.0, -640.0),
		Vector3(-800.0, 0.0, -712.0), Vector3(800.0, 0.0, -712.0),
		Vector3(-85.0, 0.0, -185.0), Vector3(95.0, 0.0, -165.0),
		Vector3(-110.0, 0.0, -40.0), Vector3(175.0, 0.0, -125.0),
	]
	var mast_xfs: Array[Transform3D] = []
	for mp in mast_spots:
		var wy := _surface_h(mp.x, mp.z)
		var yaw := _airport_rng.randf_range(0.0, TAU)
		mast_xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(mp.x, wy, mp.z)))
	_spawn_airport_glb_multimesh("LightMast.glb", mast_xfs, "LightMast", 780.0, false, true)
	_build_airport_occluders()


func _build_airport_world_core_async() -> void:
	var gb := StaticBody3D.new()
	gb.name = "AirportBasePlane"
	gb.collision_layer = 1
	gb.collision_mask = 1
	var gs := CollisionShape3D.new()
	gs.shape = WorldBoundaryShape3D.new()
	gb.add_child(gs)
	gb.position = Vector3(0.0, -1.5, 0.0)
	add_child(gb)

	var disc := MeshInstance3D.new()
	disc.name = "SteppeHorizonDisc"
	var dm := CylinderMesh.new()
	dm.top_radius = 3400.0
	dm.bottom_radius = 3400.0
	dm.height = 0.4
	dm.radial_segments = 48
	disc.mesh = dm
	disc.position = Vector3(0.0, -0.62, 0.0)
	disc.material_override = _mats["Steppe"]
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

	_load_airport_model("ApronAndRunway.glb", Vector3.ZERO, 0.0, true, "ApronAndRunway", 1.0, false, true)
	await _maybe_yield_load(-1.0, "", 36.0)
	if not is_instance_valid(self):
		return

	var apron_y := _surface_h(0.0, 0.0)
	if _uses_fictional_terminal():
		_build_fictional_terminal()
	var core_items := [
		["NewTerminal.glb", Vector3(0.0, apron_y - 0.65, 0.0), 0.0, "NewTerminal", 1.0, false],
		["ControlTower.glb", Vector3(0.0, apron_y - 0.65, 0.0), 0.0, "ControlTower", 1.15, false],
		["DepartureOverpass.glb", Vector3(0.0, apron_y - 0.95, 0.0), 0.0, "DepartureOverpass", 1.0, false],
		["ContextBlocks.glb", Vector3(0.0, apron_y - 0.75, 0.0), 0.0, "ContextBlocks", 1.0, false],
		["OldTerminalRuins.glb", Vector3(0.0, apron_y - 0.75, 0.0), 0.0, "OldTerminalRuins", 1.15, false],
		["HeroFacade.glb", Vector3(20.0, _surface_h(20.0, 102.5), 102.5), 0.0, "HeroFacade", 1.28, false],
		["HeroFacade.glb", Vector3(20.0, _surface_h(20.0, 52.5), 52.5), PI, "HeroFacadeNorth", 1.28, false],
	]
	for item in core_items:
		if _uses_fictional_terminal() and str(item[0]) in ["NewTerminal.glb", "HeroFacade.glb"]:
			continue
		_load_airport_model(str(item[0]), item[1] as Vector3, float(item[2]), true,
				str(item[3]), float(item[4]), false, false, bool(item[5]))
		if str(item[0]) == "ContextBlocks.glb":
			_ensure_context_block_footprints()
		await _maybe_yield_load(-1.0, "", 36.0)
		if not is_instance_valid(self):
			return


func _build_airport_world_structures_async() -> void:
	var struct_items := [
		["AircraftWreck.glb", Vector3(620.0, _surface_h(620.0, -170.0), -170.0), 0.7, "AircraftWreck_A", 1.0, false, true],
		["AircraftWreck.glb", Vector3(-520.0, _surface_h(-520.0, -35.0), -35.0), -0.5, "AircraftWreck_B", 0.8, false, true],
		["AirlinerWreck2.glb", Vector3(430.0, _surface_h(430.0, 540.0) - 0.2, 540.0), 1.5, "AirlinerWreck2", 1.0, false, true],
		["FighterWreck.glb", Vector3(520.0, _surface_h(520.0, -260.0) - 0.35, -260.0), 2.2, "FighterWreck", 1.0, true, true],
		["HeliWreck.glb", Vector3(-480.0, _surface_h(-480.0, -15.0) - 0.25, -15.0), 0.8, "HeliWreck", 1.0, true, true],
		["RadarStation.glb", Vector3(300.0, _surface_h(300.0, -80.0), -80.0), 0.4, "RadarStation", 1.0, true, true],
		["RadarStation.glb", Vector3(-215.0, _surface_h(-215.0, -235.0), -235.0), -0.65, "RadarStation_West", 1.0, true, true],
		["FuelTanks.glb", Vector3(250.0, _surface_h(250.0, -300.0), -300.0), 0.3, "FuelTanks", 1.0, true, false],
		["Crane.glb", Vector3(152.0 if _uses_fictional_terminal() else 118.0, _surface_h(152.0 if _uses_fictional_terminal() else 118.0, 78.0), 78.0), -0.5, "Crane", 1.0, true, false],
		["Scaffold.glb", Vector3(146.0 if _uses_fictional_terminal() else 112.0, _surface_h(146.0 if _uses_fictional_terminal() else 112.0, 96.0 if _uses_fictional_terminal() else 95.0), 96.0 if _uses_fictional_terminal() else 95.0), 0.2, "Scaffold_Hall", 1.0, true, false],
		["Scaffold.glb", Vector3(240.0, _surface_h(240.0, 30.0), 30.0), -0.3, "Scaffold_Tower", 1.0, true, false],
		["Substation.glb", Vector3(-350.0, _surface_h(-350.0, 120.0), 120.0), 0.4, "Substation", 1.0, true, true],
		["WaterTower.glb", Vector3(320.0, _surface_h(320.0, -340.0), -340.0), 0.0, "WaterTower", 1.0, true, false],
		["CollapsedHangar.glb", Vector3(-580.0, _surface_h(-580.0, -140.0), -140.0), 0.5, "CollapsedHangar", 1.0, true, false],
		["Hangar.glb", Vector3(340.0, _surface_h(340.0, -185.0), -185.0), 0.35, "Hangar_A", 1.34, false, false],
		["Hangar.glb", Vector3(625.0, _surface_h(625.0, 40.0), 40.0), -0.20, "Hangar_B", 1.34, false, false],
		["Hangar.glb", Vector3(-500.0, _surface_h(-500.0, -40.0), -40.0), 0.90, "Hangar_C", 1.34, false, false],
		["Hangar.glb", Vector3(-155.0, _surface_h(-155.0, -135.0), -135.0), 0.15, "Hangar_ApronWest", 1.34, false, false],
		["Hangar.glb", Vector3(155.0, _surface_h(155.0, -265.0), -265.0), -0.25, "Hangar_ApronNorth", 1.34, false, false],
	]
	for item in struct_items:
		_load_airport_model(str(item[0]), item[1] as Vector3, float(item[2]), true,
				str(item[3]), float(item[4]), bool(item[5]), false, bool(item[6]))
		await _maybe_yield_load(-1.0, "", 36.0)
		if not is_instance_valid(self):
			return

	var watch_spots := [
		[-1005.0, -1005.0, 0.78, "WatchTower_NW"],
		[1005.0, -1005.0, -0.78, "WatchTower_NE"],
		[0.0, -1010.0, 0.0, "WatchTower_N"],
		[0.0, 1010.0, PI, "WatchTower_S"],
	]
	for ws in watch_spots:
		_load_airport_model("WatchTower.glb", Vector3(ws[0], _surface_h(ws[0], ws[1]), ws[1]), ws[2], true, ws[3], 1.0, true)
		await _maybe_yield_load(-1.0, "", 36.0)
		if not is_instance_valid(self):
			return

	var canopy_pos := [
		Vector3(-130.0, 0.0, 215.0), Vector3(-40.0, 0.0, 220.0),
		Vector3(60.0, 0.0, 215.0), Vector3(140.0, 0.0, 225.0),
		Vector3(-90.0, 0.0, 255.0), Vector3(90.0, 0.0, 260.0),
	]
	for ci in range(canopy_pos.size()):
		var cp: Vector3 = canopy_pos[ci]
		var cyaw := 0.0 if (ci == 1 or ci == 2) else _airport_rng.randf_range(-0.3, 0.3)
		_load_airport_model("Canopy.glb", Vector3(cp.x, _surface_h(cp.x, cp.z), cp.z),
				cyaw, true, "Canopy_%d" % ci, 1.15, true)
		await _maybe_yield_load(-1.0, "", 36.0)
		if not is_instance_valid(self):
			return

	if Global.play_mode != Global.PlayMode.TUTORIAL:
		await FreestylePropsScript.populate_async(self, "airport", Callable(self, "_surface_h"), _build_freestyle_exclusions(), DEFAULT_SPAWN_POS, 64, 52.0, 520.0, Callable(self, "_maybe_yield_load"))
		if not is_instance_valid(self):
			return
	WinterSnowScript.attach(self, Callable(self, "_surface_h"), 1.05)

	var mast_spots := [
		Vector3(-255.0, 0.0, -355.0), Vector3(165.0, 0.0, -350.0),
		Vector3(-255.0, 0.0, -30.0), Vector3(165.0, 0.0, -20.0),
		Vector3(260.0, 0.0, -120.0), Vector3(-285.0, 0.0, -190.0),
		Vector3(40.0, 0.0, -372.0), Vector3(-120.0, 0.0, -16.0 if _uses_fictional_terminal() else 95.0),
		Vector3(-800.0, 0.0, -640.0), Vector3(800.0, 0.0, -640.0),
		Vector3(-800.0, 0.0, -712.0), Vector3(800.0, 0.0, -712.0),
		Vector3(-85.0, 0.0, -185.0), Vector3(95.0, 0.0, -165.0),
		Vector3(-110.0, 0.0, -40.0), Vector3(175.0, 0.0, -125.0),
	]
	var mast_xfs: Array[Transform3D] = []
	for mp in mast_spots:
		var wy := _surface_h(mp.x, mp.z)
		var yaw := _airport_rng.randf_range(0.0, TAU)
		mast_xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(mp.x, wy, mp.z)))
	_spawn_airport_glb_multimesh("LightMast.glb", mast_xfs, "LightMast", 780.0, false, true)
	_build_airport_occluders()


func _get_cached_airport_model(file: String, ground_floor_only: bool, need_faces: bool = false) -> Array:
	var cache_key := "%s|%d" % [file, 1 if ground_floor_only else 0]
	var split := file == "Hangar.glb" and preload("res://combat/field_visuals.gd").level_for(self) != null
	if split:
		cache_key += "|sections"
	if _airport_model_cache.has(cache_key):
		return _airport_model_cache[cache_key] as Array
	var path := MAP_MODELS + file
	if not ResourceLoader.exists(path):
		push_warning("[Airport] missing model: " + path)
		_airport_model_cache[cache_key] = []
		return []
	# AGB1 stores only merged meshes, including their unbroken collision.
	var use_disk_cache := not split and not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var disk_path := ""
	if use_disk_cache:
		var mtime := FileAccess.get_modified_time(path)
		disk_path = "user://terrain_cache/airport_glb_v1_%s_%d_%d.bin" % [
			file.get_basename(), 1 if ground_floor_only else 0, mtime
		]
		if FileAccess.file_exists(disk_path):
			var rf := FileAccess.open(disk_path, FileAccess.READ)
			if rf != null:
				var magic := rf.get_buffer(4).get_string_from_ascii()
				if magic == "AGB1":
					var ecount := rf.get_32()
					var loaded_entries: Array = []
					var ok := true
					for _ei in range(ecount):
						var ekey := rf.get_pascal_string()
						var pos_v := Vector3(rf.get_float(), rf.get_float(), rf.get_float())
						var sz_v := Vector3(rf.get_float(), rf.get_float(), rf.get_float())
						var prim := rf.get_32()
						var arrays_v: Variant = rf.get_var(false)
						var flen := rf.get_32()
						var faces_arr := PackedVector3Array()
						if flen > 0:
							faces_arr = rf.get_buffer(flen).to_vector3_array()
						if not (arrays_v is Array):
							ok = false
							break
						var merged := ArrayMesh.new()
						merged.add_surface_from_arrays(prim, arrays_v as Array)
						loaded_entries.append({
							"key": ekey,
							"mesh": merged,
							"aabb": AABB(pos_v, sz_v),
							"faces": faces_arr,
							"shape_2s": null,
							"shape_1s": null,
						})
					rf.close()
					if ok and not loaded_entries.is_empty():
						_airport_model_cache[cache_key] = loaded_entries
						return loaded_entries
				else:
					rf.close()

	var packed := load(path) as PackedScene
	if packed == null:
		_airport_model_cache[cache_key] = []
		return []
	var inst := packed.instantiate() as Node3D
	if inst == null:
		_airport_model_cache[cache_key] = []
		return []

	var parts: Array[MeshInstance3D] = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			parts.append(n as MeshInstance3D)

	var bays := {}
	var groups := {}
	for mi in parts:
		var gt: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != inst:
			if pnode is Node3D:
				gt = (pnode as Node3D).transform * gt
			pnode = pnode.get_parent()
		var m_lower := String(mi.name).to_lower()
		if split and (m_lower.begins_with("hangarwall") or m_lower.begins_with("hangarcol")):
			var tag := "Walls" if m_lower.begins_with("hangarwall") else "Columns"
			if not bays.has(tag):
				bays[tag] = {"bay": tag, "mesh": mi.mesh, "boxes": []}
			bays[tag].boxes.append(gt * mi.mesh.get_aabb())
			continue
		for s in range(mi.mesh.get_surface_count()):
			var sm := mi.mesh.surface_get_material(s)
			var key := String(sm.resource_name) if sm != null else ""
			if ground_floor_only and (key == "MarkingWhite" or key == "MarkingYellow" or m_lower.contains("crater") or m_lower.contains("lifted")):
				# Skip GLB's own duplicate markings, craters and lifted slabs so
				# _build_runway_markings() renders single crisp ICAO markings.
				continue
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = {"st": st, "mat": sm, "count": 0}
			var g: Dictionary = groups[key]
			(g["st"] as SurfaceTool).append_from(mi.mesh, s, gt)
			g["count"] = int(g["count"]) + 1

	var entries: Array = []
	var no_col_mats := ["MarkingWhite", "MarkingYellow", "BrokenGlass"]
	for key in groups.keys():
		var g2: Dictionary = groups[key]
		if int(g2["count"]) == 0:
			continue
		var merged := (g2["st"] as SurfaceTool).commit()
		if merged == null or merged.get_surface_count() == 0:
			continue
		if g2["mat"] != null:
			merged.surface_set_material(0, g2["mat"])
		var kstr := String(key)
		var faces_arr := merged.get_faces() if (need_faces and not no_col_mats.has(kstr)) else PackedVector3Array()
		entries.append({
			"key": kstr,
			"mesh": merged,
			"aabb": merged.get_aabb(),
			"faces": faces_arr,
			"shape_2s": null,
			"shape_1s": null,
		})
	entries.append_array(bays.values())
	inst.free()
	if use_disk_cache and not disk_path.is_empty() and not entries.is_empty():
		DirAccess.make_dir_recursive_absolute("user://terrain_cache")
		var wf := FileAccess.open(disk_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("AGB1".to_ascii_buffer())
			wf.store_32(entries.size())
			for entry_v in entries:
				var e: Dictionary = entry_v
				var m: ArrayMesh = e["mesh"]
				var ab: AABB = e["aabb"]
				var farr: PackedVector3Array = e["faces"]
				var fraw: PackedByteArray = farr.to_byte_array()
				wf.store_pascal_string(String(e["key"]))
				wf.store_float(ab.position.x); wf.store_float(ab.position.y); wf.store_float(ab.position.z)
				wf.store_float(ab.size.x); wf.store_float(ab.size.y); wf.store_float(ab.size.z)
				wf.store_32(m.surface_get_primitive_type(0))
				wf.store_var(m.surface_get_arrays(0))
				wf.store_32(fraw.size())
				if not fraw.is_empty():
					wf.store_buffer(fraw)
			wf.close()
	_airport_model_cache[cache_key] = entries
	return entries


func _add_hangar_bays(entry: Dictionary, pose: Transform3D, scl: float, tag: String) -> void:
	# Reuse the authored centered panel and column meshes, including their UVs.
	var walls: bool = entry.bay == "Walls"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = entry.mesh
	mm.instance_count = entry.boxes.size()
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = mm
	visual.name = tag + "_" + entry.bay + "_MM"
	visual.material_override = _mats["HangarPaintedCladding" if walls else "HangarPaintedFrame"]
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	visual.visibility_range_end = 2200.0
	visual.transform = pose
	var body := StaticBody3D.new()
	body.name = tag + "_" + entry.bay
	body.transform = pose
	var template := mm.mesh.get_aabb()
	for i in mm.instance_count:
		var box: AABB = entry.boxes[i]
		var size := box.size * scl
		var center := box.get_center() * scl
		var basis := Basis.from_scale(size / template.size)
		mm.set_instance_transform(i, Transform3D(basis, center - basis * template.get_center()))
		var part := CollisionShape3D.new()
		part.position = center
		if walls:
			var panel := BoxShape3D.new()
			panel.size = size
			part.shape = panel
		else:
			var post := CylinderShape3D.new()
			post.radius = size.x * 0.5
			post.height = size.y
			part.shape = post
		body.add_child(part)
	add_child(visual)
	add_child(body)
	preload("res://combat/field_breakage.gd").register(body, visual)


func _load_airport_model(file: String, pos: Vector3, rot_y: float, with_colliders: bool,
		node_name: String, scl := 1.0, minor_prop: bool = false, ground_floor_only: bool = false,
		primitive_collider: bool = false) -> void:
	var entries := _get_cached_airport_model(file, ground_floor_only, with_colliders and not primitive_collider)
	if entries.is_empty():
		return
	var no_col_mats := ["MarkingWhite", "MarkingYellow", "BrokenGlass"]
	for entry_v in entries:
		var entry: Dictionary = entry_v
		if entry.has("bay"):
			_add_hangar_bays(entry, Transform3D(Basis(Vector3.UP, rot_y), pos), scl, node_name)
			continue
		var key: String = entry["key"]
		var merged: ArrayMesh = entry["mesh"]
		var aabb: AABB = entry["aabb"]
		var mi2 := MeshInstance3D.new()
		mi2.name = "%s_%s" % [node_name, key if key != "" else "Mat"]
		mi2.mesh = merged
		mi2.position = pos
		mi2.rotation.y = rot_y
		mi2.scale = Vector3.ONE * scl
		if not node_name.begins_with("PH"):
			var mapped_mat: Material = _mats.get(key, _mats["Concrete"])
			if node_name.begins_with("Hangar_"):
				if key == "CorrugatedRust":
					mapped_mat = _mats["HangarPaintedCladding"]
				elif key == "RustSteel":
					mapped_mat = _mats["HangarPaintedFrame"]
			elif node_name == "FuelTanks" and key == "CorrugatedRust":
				mapped_mat = _mats["FuelTankPainted"]
			mi2.set_surface_override_material(0, mapped_mat)
		if ground_floor_only:
			mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi2.visibility_range_end = 2600.0
		elif minor_prop:
			mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi2.visibility_range_end = 780.0
			mi2.visibility_range_end_margin = 60.0
		else:
			if node_name.begins_with("Hangar_") or node_name == "NewTerminal" \
					or node_name == "ControlTower" or node_name.begins_with("HeroFacade"):
				# Double-sided shadow casting prevents light leaks through thin roof/wall panels.
				mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			mi2.visibility_range_end = 2200.0
		add_child(mi2)
		if with_colliders and not no_col_mats.has(key):
			if primitive_collider:
				var sb := StaticBody3D.new()
				sb.name = mi2.name + "_Col"
				sb.collision_layer = 1
				sb.collision_mask = 1
				var cs := CollisionShape3D.new()
				if node_name.begins_with("LightMast") or node_name == "WaterTower" or node_name == "FuelTanks":
					var cyl := CylinderShape3D.new()
					cyl.radius = clampf(maxf(aabb.size.x, aabb.size.z) * 0.45, 0.25, 24.0)
					cyl.height = maxf(aabb.size.y, 0.5)
					cs.shape = cyl
				else:
					var bs := BoxShape3D.new()
					bs.size = Vector3(maxf(aabb.size.x, 0.3), maxf(aabb.size.y, 0.3), maxf(aabb.size.z, 0.3))
					cs.shape = bs
				cs.position = aabb.get_center()
				sb.add_child(cs)
				mi2.add_child(sb)
			else:
				# Enforce two-sided trimesh collision on every solid ground, apron,
				# hill/berm, and building surface so the drone never tunnels through
				# ApronAndRunway slabs or steppe hills.
				var skey := "shape_2s"
				var shape := entry[skey] as ConcavePolygonShape3D
				if shape == null:
					var faces: PackedVector3Array = entry.get("faces", PackedVector3Array()) as PackedVector3Array
					if faces.is_empty():
						faces = merged.get_faces()
					if not faces.is_empty():
						shape = ConcavePolygonShape3D.new()
						shape.backface_collision = true
						shape.set_faces(faces)
						entry[skey] = shape
						entry["faces"] = PackedVector3Array()
				if shape != null:
					var sb := StaticBody3D.new()
					sb.name = mi2.name + "_Col"
					sb.collision_layer = 1
					sb.collision_mask = 1
					var cs := CollisionShape3D.new()
					cs.shape = shape
					sb.add_child(cs)
					mi2.add_child(sb)


func _spawn_airport_glb_multimesh(file: String, xfs: Array[Transform3D], node_name: String,
		vis_range: float, cast_shadow: bool, primitive_col: bool) -> void:
	if xfs.is_empty():
		return
	var entries := _get_cached_airport_model(file, false, false)
	if entries.is_empty():
		return

	var is_light_mast := file == "LightMast.glb" or node_name.begins_with("LightMast")
	var combined_aabb := AABB()
	var has_aabb := false
	for entry_v in entries:
		var e: Dictionary = entry_v
		var merged: ArrayMesh = e["mesh"]
		var maabb: AABB = e["aabb"]
		var key: String = String(e["key"])
		combined_aabb = maabb if not has_aabb else combined_aabb.merge(maabb)
		has_aabb = true
		var mat: Material = _mats.get(key, _mats["Concrete"])
		if is_light_mast and key == "BrokenGlass" and _mats.has("FloodlightLens"):
			mat = _mats["FloodlightLens"]
		_spawn_mm_batch("%s_%s_MM" % [node_name, key if key != "" else "Mat"],
				merged, xfs, mat, vis_range, cast_shadow)

	if primitive_col and has_aabb:
		var sb := StaticBody3D.new()
		sb.name = node_name + "_Col"
		sb.collision_layer = 1
		sb.collision_mask = 1
		var local_ctr := combined_aabb.get_center()
		if is_light_mast:
			# Accurate two-part solid collider (pole shaft + overhead lamp bar)
			# honoring any uniform mast scale without creating an oversized cylinder.
			var pole_shapes: Dictionary = {}
			var head_shapes: Dictionary = {}
			for xf in xfs:
				var sc_vec := xf.basis.get_scale().abs()
				var sc := maxf(sc_vec.y, 0.25)
				var skey := roundi(sc * 100.0)
				if not pole_shapes.has(skey):
					var cyl := CylinderShape3D.new()
					cyl.radius = maxf(0.32 * sc, 0.24)
					cyl.height = maxf(15.0 * sc, 1.0)
					pole_shapes[skey] = cyl
					var head := BoxShape3D.new()
					head.size = Vector3(3.6 * sc, 0.70 * sc, 0.70 * sc)
					head_shapes[skey] = head
				var rot_basis := xf.basis.orthonormalized()
				var cs_pole := CollisionShape3D.new()
				cs_pole.shape = pole_shapes[skey]
				cs_pole.transform = Transform3D(rot_basis, xf * Vector3(0.0, 7.5, 0.0))
				sb.add_child(cs_pole)
				var cs_head := CollisionShape3D.new()
				cs_head.shape = head_shapes[skey]
				cs_head.transform = Transform3D(rot_basis, xf * Vector3(0.0, 15.1, 0.0))
				sb.add_child(cs_head)
		else:
			var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(combined_aabb.size.x, 0.3), maxf(combined_aabb.size.y, 0.3), maxf(combined_aabb.size.z, 0.3))
			for xf in xfs:
				var cs := CollisionShape3D.new()
				cs.shape = bs
				cs.transform = Transform3D(xf.basis.orthonormalized(), xf * local_ctr)
				sb.add_child(cs)
		add_child(sb)


func _build_airport_occluders() -> void:
	var occ_root := Node3D.new()
	occ_root.name = "AirportOccluders"
	add_child(occ_root)
	var add_occ := func(oname: String, pos: Vector3, size: Vector3, yaw: float = 0.0) -> void:
		var box := BoxOccluder3D.new()
		box.size = size
		var oi := OccluderInstance3D.new()
		oi.name = oname
		oi.occluder = box
		oi.position = pos
		oi.rotation.y = yaw
		occ_root.add_child(oi)
	# Solid non-hollow structures (inset so exteriors never cull prematurely)
	add_occ.call("Occ_ControlTower", Vector3(216.0, 18.0, -4.0), Vector3(6.5, 32.0, 6.5), 0.3)
	add_occ.call("Occ_FuelTanks", Vector3(250.0, _surface_h(250.0, -300.0) + 3.5, -300.0), Vector3(12.0, 6.0, 12.0), 0.3)
	add_occ.call("Occ_Substation", Vector3(-350.0, _surface_h(-350.0, 120.0) + 2.6, 120.0), Vector3(12.0, 4.5, 8.5), 0.4)
	if preload("res://combat/field_visuals.gd").level_for(self) != null:
		return # A breached wall must no longer occlude the interior.
	# Hangar solid lower side walls only (local Z = +-15.6 scaled; leaves X bore and clerestory open)
	for hspec in [
		["A", Vector2(340.0, -185.0), 0.35],
		["B", Vector2(625.0, 40.0), -0.20],
		["C", Vector2(-500.0, -40.0), 0.90],
	]:
		var htag: String = hspec[0]
		var hc: Vector2 = hspec[1]
		var hyaw: float = float(hspec[2])
		var hy := _surface_h(hc.x, hc.y) + 2.2
		var hbasis := Basis(Vector3.UP, hyaw)
		for side_idx in [-1.0, 1.0]:
			var off := hbasis * Vector3(0.0, 0.0, 15.6 * float(side_idx))
			add_occ.call("Occ_Hangar_%s_%s" % [htag, "L" if side_idx < 0.0 else "R"],
					Vector3(hc.x, hy, hc.y) + off, Vector3(44.0, 4.2, 0.5), hyaw)


# ------------------------------------------------------------------ runway & apron markings
func _build_runway_markings() -> void:
	var rwy_ang := deg_to_rad(0.8)
	var st_white := SurfaceTool.new()
	st_white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_yellow := SurfaceTool.new()
	st_yellow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE

	var add_mark := func(st: SurfaceTool, center: Vector3, size: Vector3, yaw: float) -> void:
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), center)
		st.append_from(box_mesh, 0, xf)

	# Runway 08/26 surface is centered at (0, -675), top asphalt at y = 0.12.
	var rwy_y := 0.148
	# Crisp edge stripes + threshold end bars + centerline dashes (clear of 08/26 numerals)
	for s in [-28.2, 28.2]:
		var sv := float(s)
		var ex := sin(rwy_ang) * sv
		var ez := -675.0 + cos(rwy_ang) * sv
		add_mark.call(st_white, Vector3(ex, rwy_y, ez), Vector3(2130.0, 0.022, 0.95), rwy_ang)
	for end_x in [-1040.0, 1040.0]:
		var end_xv := float(end_x)
		var bx := end_xv * cos(rwy_ang)
		var bz := -675.0 - end_xv * sin(rwy_ang)
		add_mark.call(st_white, Vector3(bx, rwy_y, bz), Vector3(1.8, 0.022, 56.4), rwy_ang)
	for lx in range(-880, 881, 40):
		var cx := float(lx) * cos(rwy_ang)
		var cz := -675.0 - float(lx) * sin(rwy_ang)
		add_mark.call(st_white, Vector3(cx, rwy_y, cz), Vector3(22.0, 0.022, 1.15), rwy_ang)

	# Threshold piano keys (both ends: 08 west, 26 east, placed 13 m ahead of 08/26 numerals)
	for side_x in [-982.0, 982.0]:
		var sxv := float(side_x)
		for k in range(10):
			var off := -22.5 + float(k) * 5.0
			var px := sxv * cos(rwy_ang) + sin(rwy_ang) * off
			var pz := -675.0 - sxv * sin(rwy_ang) + cos(rwy_ang) * off
			add_mark.call(st_white, Vector3(px, rwy_y, pz), Vector3(32.0, 0.022, 2.2), rwy_ang)

	# Touchdown zone paired markings & aiming point bars
	for sgn in [-1.0, 1.0]:
		var sgnv := float(sgn)
		for aim_s in [-12.0, 12.0]:
			var asv := float(aim_s)
			var ax := (sgnv * 740.0) * cos(rwy_ang) + sin(rwy_ang) * asv
			var az := -675.0 - (sgnv * 740.0) * sin(rwy_ang) + cos(rwy_ang) * asv
			add_mark.call(st_white, Vector3(ax, rwy_y, az), Vector3(44.0, 0.022, 6.2), rwy_ang)
		for tdz_x in [860.0, 800.0, 660.0, 600.0]:
			for tdz_s in [-11.5, 11.5]:
				var tsv := float(tdz_s)
				var tx := (sgnv * float(tdz_x)) * cos(rwy_ang) + sin(rwy_ang) * tsv
				var tz := -675.0 - (sgnv * float(tdz_x)) * sin(rwy_ang) + cos(rwy_ang) * tsv
				add_mark.call(st_white, Vector3(tx, rwy_y, tz), Vector3(22.0, 0.022, 2.6), rwy_ang)

	# Runway designation numbers: "08" on west end (-945), "26" on east end (+945)
	_append_runway_number(st_white, box_mesh, -945.0, -675.0, rwy_y, rwy_ang, "08", 1.0)
	_append_runway_number(st_white, box_mesh, 945.0, -675.0, rwy_y, rwy_ang, "26", -1.0)

	# Yellow apron taxi guidelines & parking stands flush on Apron K (y = 0.35)
	var apron_y := 0.372
	for gz in [-120.0, -189.0, -258.0]:
		add_mark.call(st_yellow, Vector3(-40.0, apron_y, gz), Vector3(410.0, 0.022, 0.75), 0.0)
	for sx in range(-180, 141, 64):
		for sz in [-120.0, -189.0, -258.0]:
			add_mark.call(st_yellow, Vector3(float(sx), apron_y, sz), Vector3(1.2, 0.022, 14.0), 0.0)
			add_mark.call(st_yellow, Vector3(float(sx), apron_y, sz + 8.5), Vector3(7.0, 0.022, 0.9), 0.0)

	# Hold-short lines & Apron K -> Runway lead-in centerline (taxiway top y = 0.30)
	add_mark.call(st_yellow, Vector3(40.0, 0.322, -540.0), Vector3(68.0, 0.022, 0.9), 0.0)
	add_mark.call(st_yellow, Vector3(40.0, 0.322, -542.4), Vector3(68.0, 0.022, 0.9), 0.0)
	add_mark.call(st_yellow, Vector3(40.0, 0.322, -460.0), Vector3(0.65, 0.022, 340.0), 0.0)

	for pair in [[st_white, _mats["MarkingWhite"], "RunwayMarkingsWhite"],
			[st_yellow, _mats["MarkingYellow"], "RunwayMarkingsYellow"]]:
		var m := (pair[0] as SurfaceTool).commit()
		if m != null:
			m.surface_set_material(0, pair[1] as Material)
			var mi := MeshInstance3D.new()
			mi.name = String(pair[2])
			mi.mesh = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 2400.0
			add_child(mi)


func _append_runway_number(st: SurfaceTool, box_mesh: BoxMesh, cx: float, cz: float,
		y: float, rwy_ang: float, digits: String, dir_sign: float) -> void:
	# 7-segment rectangular runway numerals (each digit ~18 m long x 10 m wide)
	var seg_map := {
		"0": [1, 1, 1, 1, 1, 1, 0],
		"2": [1, 1, 0, 1, 1, 0, 1],
		"6": [1, 0, 1, 1, 1, 1, 1],
		"8": [1, 1, 1, 1, 1, 1, 1],
	}
	var basis_rwy := Basis(Vector3.UP, rwy_ang + (0.0 if dir_sign > 0.0 else PI))
	var origin := Vector3(cx, y, cz)
	var L := 16.0
	var W := 8.4
	var T := 2.1
	# Local frame: +X along runway reading direction, +Z across runway
	var segs := [
		[Vector3(L * 0.5, 0, 0), Vector3(T, 0.03, W)],          # 0: top
		[Vector3(L * 0.25, 0, W * 0.5), Vector3(L * 0.5, 0.03, T)], # 1: top-right
		[Vector3(-L * 0.25, 0, W * 0.5), Vector3(L * 0.5, 0.03, T)],# 2: bot-right
		[Vector3(-L * 0.5, 0, 0), Vector3(T, 0.03, W)],         # 3: bottom
		[Vector3(-L * 0.25, 0, -W * 0.5), Vector3(L * 0.5, 0.03, T)],# 4: bot-left
		[Vector3(L * 0.25, 0, -W * 0.5), Vector3(L * 0.5, 0.03, T)], # 5: top-left
		[Vector3(0, 0, 0), Vector3(T, 0.03, W)],                # 6: middle
	]
	for di in range(digits.length()):
		var ch := digits.substr(di, 1)
		var mask: Array = seg_map.get(ch, [])
		var lat_off := (float(di) - 0.5) * (W + 3.4)
		for si in range(mask.size()):
			if int(mask[si]) == 0:
				continue
			var lp: Vector3 = segs[si][0] + Vector3(0.0, 0.0, lat_off)
			var sz: Vector3 = segs[si][1]
			var xf := Transform3D(basis_rwy.scaled_local(sz), origin + basis_rwy * lp)
			st.append_from(box_mesh, 0, xf)


# ------------------------------------------------------------------ neat MultiMesh props
func _extract_first_mesh_from_glb(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var root := packed.instantiate()
	var found_mi: MeshInstance3D = null
	var stack: Array[Node] = [root]
	while not stack.is_empty() and found_mi == null:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found_mi = n as MeshInstance3D
			break
		for c in n.get_children():
			stack.append(c)
	var out := {}
	if found_mi != null:
		var m := found_mi.mesh.duplicate() as Mesh
		for s in range(m.get_surface_count()):
			var sm := found_mi.get_surface_override_material(s)
			if sm != null:
				m.surface_set_material(s, sm)
		out["mesh"] = m
		out["aabb"] = m.get_aabb()
	root.free()
	return out


func _spawn_mm_batch(batch_name: String, mesh: Mesh, xforms: Array[Transform3D],
		mat_override: Material = null, vis_end: float = 520.0, cast_shadows: bool = false) -> MultiMeshInstance3D:
	if mesh == null or xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.multimesh = mm
	mmi.set_meta("qa_instance_transforms", xforms)
	if mat_override != null:
		mmi.material_override = mat_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 40.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mmi)
	return mmi


func _build_airport_props_multimesh() -> void:
	# Ground helper that prefers exact ApronAndRunway physics surface over polygon estimate,
	# ignoring nearby prop/wreck colliders so crates never perch on top of truck wrecks.
	var _exact_y := func(px: float, pz: float) -> float:
		var est := _surface_h(px, pz)
		var sp := get_world_3d().direct_space_state
		if sp != null:
			var rq := PhysicsRayQueryParameters3D.create(Vector3(px, est + 3.5, pz), Vector3(px, est - 3.5, pz))
			rq.collision_mask = 1
			var excl: Array[RID] = []
			for _i in range(6):
				rq.exclude = excl
				var h := sp.intersect_ray(rq)
				if h.is_empty():
					break
				var col_obj: Object = h.get("collider")
				var nrm: Vector3 = h.get("normal", Vector3.UP)
				if col_obj is Node and String((col_obj as Node).name).begins_with("ApronAndRunway") and nrm.y > 0.65:
					var hy: float = (h["position"] as Vector3).y
					# Prefer true terrain hit when within plausible DEM tolerance of _surface_h.
					if absf(hy - est) < 1.8:
						return hy
				if col_obj is CollisionObject3D:
					excl.append((col_obj as CollisionObject3D).get_rid())
				else:
					break
		return est

	# 1. CC0 covered vehicles along south terminal parking & access road
	if CC0PropLibrary.has_prop("covered_car"):
		var car_xfs: Array[Transform3D] = []
		for gx in range(-150, 151, 14):
			for gz in [206.0, 224.0, 254.0]:
				if _airport_rng.randf() < 0.35:
					continue
				var sx: float = float(gx) + _airport_rng.randf_range(-1.2, 1.2)
				var sz: float = float(gz) + _airport_rng.randf_range(-1.2, 1.2)
				if _is_in_freestyle_clear_zone(sx, sz, 2.0):
					continue
				var yaw := _airport_rng.randf_range(-0.18, 0.18)
				var car_yoff := CC0PropLibrary.get_ground_y_offset("covered_car", 1.0)
				car_xfs.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(sx, _exact_y.call(sx, sz) + car_yoff - 0.04, sz)))
		for i in range(12):
			var rx := _airport_rng.randf_range(-240.0, 240.0)
			var rz := _airport_rng.randf_range(176.0, 198.0)
			if _is_in_freestyle_clear_zone(rx, rz, 2.0):
				continue
			var car_yoff2 := CC0PropLibrary.get_ground_y_offset("covered_car", 1.0)
			car_xfs.append(Transform3D(Basis(Vector3.UP, _airport_rng.randf_range(0.0, TAU)),
					Vector3(rx, _exact_y.call(rx, rz) + car_yoff2 - 0.04, rz)))
		CC0PropLibrary.spawn_multimesh(self, "AirportCars_MM", "covered_car", car_xfs, 580.0, false)
		CC0PropLibrary.add_multimesh_colliders(self, "AirportCars_MM_Col", "covered_car", car_xfs)

	# 2. Truck & APC wrecks with weathered PBR rusty painted metal (replaces black vertex silhouette)
	var wreck_mat := CC0PropLibrary.make_pbr_material(
			"rusty_painted_metal", Color(0.56, 0.53, 0.49), 0.35, 0.86, 0.25, 0.22)
	for wreck_spec in [
		[LOWPOLY_PROPS + "truck_wreck.glb", "AirportTruckWrecks_MM", [
			[605.0, -150.0, 0.9], [32.0, -78.0, 0.25], [268.0, -285.0, -0.4],
			[405.0, -155.0, 1.65], [-86.0, 184.0, 0.1], [-455.0, -68.0, -0.8],
		]],
		[LOWPOLY_PROPS + "apc_wreck.glb", "AirportApcWrecks_MM", [
			[-135.0, 178.0, 0.5], [148.0, 174.0, -0.6], [375.0, -95.0, 2.2],
			[-260.0, -45.0, 1.1], [235.0, 38.0, -1.4],
		]],
	]:
		var info := _extract_first_mesh_from_glb(String(wreck_spec[0]))
		if not info.is_empty():
			var xfs: Array[Transform3D] = []
			var waabb: AABB = info["aabb"] as AABB
			var yoff: float = -float(waabb.position.y)
			for pt in wreck_spec[2]:
				var wx: float = float(pt[0])
				var wz: float = float(pt[1])
				if _is_in_hangar_corridor(wx, wz, 14.0):
					continue
				xfs.append(Transform3D(Basis(Vector3.UP, float(pt[2])).scaled(Vector3.ONE * 1.15),
						Vector3(wx, _exact_y.call(wx, wz) + yoff * 1.15 - 0.05, wz)))
			var wname := String(wreck_spec[1])
			_spawn_mm_batch(wname, info["mesh"] as Mesh, xfs, wreck_mat, 640.0, false)
			CC0PropLibrary.add_mesh_multimesh_box_colliders(self, wname + "_Col", waabb, xfs)

	# 3. CC0 Cargo Shipping Containers
	if CC0PropLibrary.has_prop("shipping_container_cc0"):
		var cxfs: Array[Transform3D] = []
		for gx in range(-90, 131, 18):
			for gz in [275.0, 305.0, 335.0]:
				if _airport_rng.randf() < 0.25:
					continue
				var cx: float = float(gx) + _airport_rng.randf_range(-2.0, 2.0)
				var cz: float = float(gz) + _airport_rng.randf_range(-2.0, 2.0)
				if _is_in_freestyle_clear_zone(cx, cz, 4.0):
					continue
				var sc := _airport_rng.randf_range(0.95, 1.15)
				cxfs.append(Transform3D(Basis(Vector3.UP, _airport_rng.randf_range(-0.18, 0.18)).scaled(Vector3.ONE * sc),
						Vector3(cx, _exact_y.call(cx, cz) + CC0PropLibrary.get_ground_y_offset("shipping_container_cc0", sc) - 0.04, cz)))
		for extra in [[295.0, -305.0, 0.3], [315.0, -290.0, 1.2], [442.0, -145.0, -0.4], [462.0, -165.0, 0.8]]:
			var ex: float = float(extra[0])
			var ez: float = float(extra[1])
			if _is_in_hangar_corridor(ex, ez, 14.0) or _is_in_freestyle_clear_zone(ex, ez, 4.0):
				continue
			cxfs.append(Transform3D(Basis(Vector3.UP, float(extra[2])),
					Vector3(ex, _exact_y.call(ex, ez) + CC0PropLibrary.get_ground_y_offset("shipping_container_cc0", 1.0) - 0.04, ez)))
		var cont_shadows := (not QualityManager.is_mobile_renderer()) and QualityManager.get_active_level() != QualityManager.Level.LOW
		CC0PropLibrary.spawn_multimesh(self, "AirportContainers_MM",
				"shipping_container_cc0", cxfs, 680.0, cont_shadows)
		CC0PropLibrary.add_multimesh_colliders(self, "AirportContainers_MM_Col", "shipping_container_cc0", cxfs)

	# 4. CC0 Concrete Barriers, Sandbags, Crates, Utility Boxes, Barrels, Chainlink, Boulders
	var cc0_batches := [
		["concrete_road_barrier", "AirportJerseyBarriers_MM", 480.0, false, 1.35],
		["compost_bags", "AirportSandbags_MM", 420.0, false, 1.65],
		["wooden_military_crate", "AirportCrates_MM", 360.0, false, 1.25],
		["utility_box_01", "AirportBooths_MM", 560.0, false, 1.35],
		["barrel_01", "AirportBarrels_MM", 360.0, false, 1.1],
		["modular_chainlink_fence", "AirportChainlink_MM", 460.0, false, 1.0],
		["boulder_01", "AirportRubbleRocks_MM", 440.0, false, 1.15],
	]
	var coords_by_batch := {
		"AirportJerseyBarriers_MM": [],
		"AirportSandbags_MM": [],
		"AirportCrates_MM": [],
		"AirportBooths_MM": [],
		"AirportPoles_MM": [],
		"AirportBillboards_MM": [],
		"AirportBarrels_MM": [],
		"AirportChainlink_MM": [],
		"AirportRubbleRocks_MM": [],
	}
	var bx := -170.0
	while bx <= 170.0:
		(coords_by_batch["AirportJerseyBarriers_MM"] as Array).append([bx, 168.0, 0.0, 1.0])
		bx += 8.0
	bx = -220.0
	var bi := 0
	var term_guard := FREESTYLE_TERMINAL_FOOTPRINT.grow(2.0)
	while bx <= 160.0:
		if bi % 3 != 2:
			var bz := 2.0
			if _uses_fictional_terminal() and term_guard.has_point(Vector2(bx, bz)):
				bz = -12.0
			(coords_by_batch["AirportJerseyBarriers_MM"] as Array).append([bx, bz, 0.0, 1.0])
		bx += 10.0
		bi += 1
	for sx in range(200, 325, 16):
		(coords_by_batch["AirportSandbags_MM"] as Array).append([float(sx), 48.0, 0.0, 1.05])
	for sx2 in range(-45, 46, 15):
		(coords_by_batch["AirportSandbags_MM"] as Array).append([float(sx2), 174.0, 0.15, 1.05])
	for z_cr in [Vector2(30.0, -70.0), Vector2(400.0, -145.0), Vector2(260.0, -290.0), Vector2(-460.0, -15.0)]:
		for _i in range(4):
			var crx: float = z_cr.x + _airport_rng.randf_range(-10.0, 10.0)
			var crz: float = z_cr.y + _airport_rng.randf_range(-8.0, 8.0)
			if not _is_in_hangar_corridor(crx, crz, 12.0):
				(coords_by_batch["AirportCrates_MM"] as Array).append([crx, crz, _airport_rng.randf_range(0.0, TAU), 1.1])
	for bp in [[-10.0, 162.0, 0.0], [10.0, 162.0, PI], [0.0, 998.0, 0.0], [998.0, 0.0, PI * 0.5], [-998.0, 0.0, -PI * 0.5]]:
		(coords_by_batch["AirportBooths_MM"] as Array).append([bp[0], bp[1], bp[2], 1.1])
	var pxp := -480.0
	while pxp <= 480.0:
		(coords_by_batch["AirportPoles_MM"] as Array).append([pxp, 208.0, 0.0, 1.25])
		pxp += 55.0
	for bxx in [-260.0, -90.0, 120.0, 300.0]:
		(coords_by_batch["AirportBillboards_MM"] as Array).append([bxx, 212.0, PI, 1.35])
	for zone in [Vector2(250.0, -285.0), Vector2(395.0, -145.0), Vector2(230.0, -55.0)]:
		for _i in range(8):
			var brx: float = zone.x + _airport_rng.randf_range(-14.0, 14.0)
			var brz: float = zone.y + _airport_rng.randf_range(-12.0, 12.0)
			if not _is_in_hangar_corridor(brx, brz, 12.0):
				(coords_by_batch["AirportBarrels_MM"] as Array).append([brx, brz, _airport_rng.randf_range(0.0, TAU), 1.0])
	for fz in [[-28.0, 195.0, 0.04], [-20.0, 195.0, -0.04], [20.0, 195.0, 0.03], [28.0, 195.0, -0.03]]:
		(coords_by_batch["AirportChainlink_MM"] as Array).append([fz[0], fz[1], fz[2], 1.0])
	for rzone in [Vector2(44.0, 46.0), Vector2(395.0, 415.0), Vector2(216.0, -18.0), Vector2(-40.0, 132.0), Vector2(-580.0, -140.0)]:
		for _i in range(6):
			var rrx: float = rzone.x + _airport_rng.randf_range(-24.0, 24.0)
			var rrz: float = rzone.y + _airport_rng.randf_range(-20.0, 20.0)
			var rsc := _airport_rng.randf_range(0.75, 1.35)
			(coords_by_batch["AirportRubbleRocks_MM"] as Array).append([rrx, rrz, _airport_rng.randf_range(0.0, TAU), rsc])

	for spec in cc0_batches:
		var slug := String(spec[0])
		var bname := String(spec[1])
		if not CC0PropLibrary.has_prop(slug):
			continue
		var mult := float(spec[4])
		var xfs: Array[Transform3D] = []
		for item in coords_by_batch[bname]:
			var ix: float = float(item[0])
			var iz: float = float(item[1])
			if _is_in_freestyle_clear_zone(ix, iz, 1.5):
				continue
			var iyaw: float = float(item[2])
			var isc: float = float(item[3]) * mult
			xfs.append(Transform3D(Basis(Vector3.UP, iyaw).scaled(Vector3.ONE * isc),
					Vector3(ix, _exact_y.call(ix, iz) + CC0PropLibrary.get_ground_y_offset(slug, isc) - 0.04, iz)))
		CC0PropLibrary.spawn_multimesh(self, bname, slug, xfs, float(spec[2]), bool(spec[3]))
		CC0PropLibrary.add_multimesh_colliders(self, bname + "_Col", slug, xfs, 0.88)

	# Roadside airfield light masts (textured galvanized LightMast.glb with solid colliders)
	var road_pole_xfs: Array[Transform3D] = []
	for item in coords_by_batch["AirportPoles_MM"]:
		var ix: float = float(item[0])
		var iz: float = float(item[1])
		if _is_in_freestyle_clear_zone(ix, iz, 2.0):
			continue
		var iyaw: float = float(item[2])
		road_pole_xfs.append(Transform3D(Basis(Vector3.UP, iyaw).scaled(Vector3.ONE * 0.68),
				Vector3(ix, _exact_y.call(ix, iz) - 0.04, iz)))
	_spawn_airport_glb_multimesh("LightMast.glb", road_pole_xfs, "AirportPoles", 680.0, false, true)

	var bb_info := _extract_first_mesh_from_glb(LOWPOLY_PROPS + "billboard_ruined.glb")
	if not bb_info.is_empty():
		var bbaabb: AABB = bb_info["aabb"] as AABB
		var bby: float = -float(bbaabb.position.y)
		var bbxfs: Array[Transform3D] = []
		for item in coords_by_batch["AirportBillboards_MM"]:
			var ix: float = float(item[0]); var iz: float = float(item[1])
			var iyaw: float = float(item[2]); var isc: float = float(item[3])
			bbxfs.append(Transform3D(Basis(Vector3.UP, iyaw).scaled(Vector3.ONE * isc),
					Vector3(ix, _surface_h(ix, iz) + bby * isc - 0.04, iz)))
		_spawn_mm_batch("AirportBillboards_MM", bb_info["mesh"] as Mesh, bbxfs, wreck_mat, 620.0, false)
		CC0PropLibrary.add_mesh_multimesh_box_colliders(self, "AirportBillboards_MM_Col", bbaabb, bbxfs)

	# 5. Lightweight procedural MultiMesh perimeter fence (9.0 m segment = ~32 tris, open at runway 08/26 ends)
	var fence_mesh := _build_perimeter_fence_mesh()
	if fence_mesh != null:
		var fence_chunks: Dictionary = {}
		var add_fence := func(fx: float, fz: float, fyaw: float) -> void:
			var ckey := "%d_%d" % [floori(fx / 512.0), floori(fz / 512.0)]
			if not fence_chunks.has(ckey):
				var arr: Array[Transform3D] = []
				fence_chunks[ckey] = arr
			(fence_chunks[ckey] as Array[Transform3D]).append(
				Transform3D(Basis(Vector3.UP, fyaw), Vector3(fx, _surface_h(fx, fz) - 0.04, fz)))
		var fx_pos := -1010.0
		while fx_pos <= 1010.0:
			add_fence.call(fx_pos, -1020.0, 0.0)
			add_fence.call(fx_pos, 1020.0, 0.0)
			fx_pos += 9.0
		var fz_pos := -1010.0
		while fz_pos <= 1010.0:
			if absf(fz_pos + 675.0) >= 48.0:
				add_fence.call(-1020.0, fz_pos, PI * 0.5)
				add_fence.call(1020.0, fz_pos, PI * 0.5)
			fz_pos += 9.0
		for ckey in fence_chunks.keys():
			_spawn_mm_batch("AirportPerimeterFence_" + String(ckey) + "_MM",
					fence_mesh, fence_chunks[ckey], null, 520.0, false)

	_build_airport_freestyle_obstacles()
	_build_airport_apron_course_density()


func _build_airport_apron_course_density() -> void:
	# MultiMesh clusters around the North Apron and 24-gate course
	# with bounded visibility ranges and no shadow casting.
	var density_root := Node3D.new()
	density_root.name = "AirportApronCourseDensity"
	add_child(density_root)

	var spawn_2d := Vector2(DEFAULT_SPAWN_POS.x, DEFAULT_SPAWN_POS.z)
	var slab_xfs: Array[Transform3D] = []
	for pad_c in [
		Vector2(-92.0, -142.0), Vector2(128.0, -146.0),
		Vector2(-215.0, -235.0), Vector2(228.0, -112.0),
	]:
		for ox in [-6.0, 0.0, 6.0]:
			for oz in [-4.0, 0.0, 4.0]:
				var sx: float = pad_c.x + ox
				var sz: float = pad_c.y + oz
				if Vector2(sx, sz).distance_to(spawn_2d) < 18.0:
					continue
				slab_xfs.append(Transform3D(Basis.IDENTITY, Vector3(sx, _surface_h(sx, sz) + 0.04, sz)))
	var batches: Dictionary = {}
	var add_cc0 := func(prop_id: String, px: float, pz: float, yaw: float, sc: float) -> void:
		if not CC0PropLibrary.has_prop(prop_id):
			return
		if Vector2(px, pz).distance_to(spawn_2d) < 20.0:
			return
		if _is_in_freestyle_clear_zone(px, pz, 3.5):
			return
		if _is_inside_building_or_hangar(px, pz, 4.5):
			return
		if _is_in_hangar_corridor(px, pz, 16.0):
			return
		if not batches.has(prop_id):
			var arr: Array[Transform3D] = []
			batches[prop_id] = arr
		var base_y := _surface_h(px, pz) - 0.03
		# Always ground imported CC0 meshes (pivot may be centered!) on BOTH desktop and mobile,
		# elevating cleanly on top of concrete service slabs when overlapping a pad.
		for slab in slab_xfs:
			if absf(slab.origin.x - px) <= 3.05 and absf(slab.origin.z - pz) <= 2.05:
				base_y = maxf(base_y, slab.origin.y + 0.07 - 0.02)
		base_y += CC0PropLibrary.get_ground_y_offset(prop_id, sc)
		(batches[prop_id] as Array[Transform3D]).append(
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc),
				Vector3(px, base_y, pz)))

	# 1. Shipping containers framing NW/NE apron cargo bays and East Tower corridor
	for spec in [
		[-96.0, -142.0, 0.05, 1.0], [-82.0, -142.0, 0.02, 1.0], [-96.0, -112.0, 1.57, 1.0],
		[-64.0, -82.0, 0.25, 1.0], [116.0, -148.0, -0.15, 1.0], [134.0, -148.0, 0.10, 1.0],
		[152.0, -112.0, 1.42, 1.0], [174.0, -112.0, -0.20, 1.0], [218.0, -132.0, 0.40, 1.0],
		[244.0, -96.0, 1.15, 1.0], [-212.0, -190.0, 0.48, 1.0], [192.0, -212.0, -0.32, 1.0],
	]:
		add_cc0.call("shipping_container_cc0", float(spec[0]), float(spec[1]), float(spec[2]), float(spec[3]))

	# 2. Ground support vehicles, power carts, fuel tanks & service equipment around apron & course
	var stand_x := [-132.0, -84.0, -48.0, 36.0, 88.0, 138.0, 188.0]
	for idx in range(stand_x.size()):
		var sx: float = float(stand_x[idx])
		add_cc0.call("covered_car", sx, -158.0 if idx % 2 == 0 else -86.0, float(idx) * 0.45, 1.0)
		add_cc0.call("portable_generator", sx + 6.5, -146.0 if idx % 2 == 0 else -78.0, float(idx) * 0.9, 1.15)
		add_cc0.call("industrial_storage_cart", sx - 6.0, -148.0 if idx % 2 == 0 else -82.0, float(idx) * 0.7, 1.10)
		add_cc0.call("propane_tank", sx + 9.0, -143.0 if idx % 2 == 0 else -74.0, float(idx) * 1.1, 1.25)
		add_cc0.call("metal_jerrycan_green", sx + 4.0, -143.0 if idx % 2 == 0 else -74.0, float(idx) * 0.6, 1.45)

	# Flanks near open hangars, terminal north wall, and both radar pads
	for pad_pt in [
		Vector2(-155.0, -104.0), Vector2(-155.0, -166.0),
		Vector2(155.0, -234.0), Vector2(155.0, -296.0),
		Vector2(-215.0, -206.0), Vector2(300.0, -54.0),
		Vector2(-70.0, 26.0), Vector2(58.0, 26.0),
	]:
		var px: float = pad_pt.x
		var pz: float = pad_pt.y
		add_cc0.call("portable_generator", px - 7.0, pz, 0.35, 1.15)
		add_cc0.call("exterior_aircon_unit", px + 5.0, pz + 2.0, -0.40, 1.20)
		add_cc0.call("utility_box_01", px + 8.5, pz - 1.5, 0.15, 1.30)
		add_cc0.call("steel_frame_shelves_01", px - 10.5, pz + 3.0, 0.0, 1.15)
		add_cc0.call("barrel_02", px + 2.0, pz - 3.0, 0.8, 1.15)

	# 3. Apron & taxiway lighting masts (textured airfield floodlight masts with solid colliders)
	var apron_mast_xfs: Array[Transform3D] = []
	for lx in range(-180, 241, 60):
		for lz in [-235.0, -145.0, -48.0, 36.0]:
			var mx := float(lx)
			var mz := float(lz)
			if Vector2(mx, mz).distance_to(spawn_2d) < 20.0:
				continue
			if _is_in_freestyle_clear_zone(mx, mz, 3.5):
				continue
			if _is_inside_building_or_hangar(mx, mz, 4.5) or _in_context_block_footprint(mx, mz, 4.5):
				continue
			if _is_in_hangar_corridor(mx, mz, 16.0):
				continue
			var m_yaw := 0.0 if mz < 0.0 else PI
			apron_mast_xfs.append(Transform3D(Basis(Vector3.UP, m_yaw).scaled(Vector3.ONE * 0.66),
					Vector3(mx, _surface_h(mx, mz) - 0.03, mz)))
	_spawn_airport_glb_multimesh("LightMast.glb", apron_mast_xfs, "AirportApronMasts", 600.0, false, true)

	# 4. Concrete barriers framing apron taxiway shoulders and radar perimeters
	for bx in range(-168, 181, 14):
		add_cc0.call("concrete_road_barrier_02", float(bx), -194.0, 0.0, 1.25)
		if absf(float(bx)) > 32.0:
			add_cc0.call("concrete_road_barrier_02", float(bx), 28.0, 0.0, 1.25)

	var vis_by_prop := {
		"shipping_container_cc0": 540.0,
		"covered_car": 480.0,
		"concrete_road_barrier_02": 420.0,
		"portable_generator": 360.0,
		"industrial_storage_cart": 340.0,
		"exterior_aircon_unit": 340.0,
		"utility_box_01": 340.0,
		"steel_frame_shelves_01": 340.0,
		"propane_tank": 320.0,
		"metal_jerrycan_green": 300.0,
		"barrel_02": 320.0,
	}
	for pid_k in batches.keys():
		var pid := String(pid_k)
		var xfs: Array[Transform3D] = batches[pid]
		CC0PropLibrary.spawn_multimesh(density_root, "AirportApron_" + pid + "_MM", pid,
				xfs, float(vis_by_prop.get(pid, 360.0)), false)
		if pid != "metal_jerrycan_green":
			CC0PropLibrary.add_multimesh_colliders(density_root, "AirportApron_" + pid + "_Col", pid, xfs, 0.90)

	# 5. Concrete airfield slabs (1 single MultiMeshInstance3D draw call for revetment/service pads)
	if not slab_xfs.is_empty():
		var slab_mesh := BoxMesh.new()
		slab_mesh.size = Vector3(5.9, 0.14, 3.9)
		var slab_mat: Material = _mats.get("ConcreteSlab", _mats.get("Concrete"))
		if slab_mat != null:
			slab_mesh.surface_set_material(0, slab_mat)
		var slab_mm := MultiMesh.new()
		slab_mm.transform_format = MultiMesh.TRANSFORM_3D
		slab_mm.mesh = slab_mesh
		slab_mm.instance_count = slab_xfs.size()
		for i in range(slab_xfs.size()):
			slab_mm.set_instance_transform(i, slab_xfs[i])
		var slab_mmi := MultiMeshInstance3D.new()
		slab_mmi.name = "AirportApronSlabs_MM"
		slab_mmi.multimesh = slab_mm
		if DisplayServer.get_name() == "headless":
			slab_mmi.set_meta("qa_instance_transforms", slab_xfs)
		slab_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slab_mmi.visibility_range_end = 480.0
		slab_mmi.visibility_range_end_margin = 48.0
		slab_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		density_root.add_child(slab_mmi)
	print("[Airport] Apron & course density: %d CC0 batches + %d concrete slabs" % [batches.size(), slab_xfs.size()])


func _build_perimeter_fence_mesh() -> ArrayMesh:
	var st_frame := SurfaceTool.new()
	st_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	# Two thin steel posts + top & bottom rails across a 9.0 m bay (24 box tris total)
	st_frame.append_from(box, 0, Transform3D(Basis().scaled(Vector3(0.09, 2.6, 0.09)), Vector3(-4.5, 1.3, 0.0)))
	st_frame.append_from(box, 0, Transform3D(Basis().scaled(Vector3(0.09, 2.6, 0.09)), Vector3(4.5, 1.3, 0.0)))
	st_frame.append_from(box, 0, Transform3D(Basis().scaled(Vector3(9.0, 0.06, 0.06)), Vector3(0.0, 2.48, 0.0)))
	st_frame.append_from(box, 0, Transform3D(Basis().scaled(Vector3(9.0, 0.06, 0.06)), Vector3(0.0, 0.12, 0.0)))
	var mesh := st_frame.commit()

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.42, 0.44, 0.45)
	frame_mat.metallic = 0.45
	frame_mat.roughness = 0.68
	mesh.surface_set_material(0, frame_mat)

	# Wire mesh diamond panel (2 triangles)
	var st_wire := SurfaceTool.new()
	st_wire.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_wire.set_normal(Vector3(0.0, 0.0, 1.0))
	st_wire.set_uv(Vector2(0.0, 0.0))
	st_wire.add_vertex(Vector3(-4.48, 2.46, 0.0))
	st_wire.set_uv(Vector2(18.0, 0.0))
	st_wire.add_vertex(Vector3(4.48, 2.46, 0.0))
	st_wire.set_uv(Vector2(18.0, 5.0))
	st_wire.add_vertex(Vector3(4.48, 0.12, 0.0))
	st_wire.set_uv(Vector2(0.0, 0.0))
	st_wire.add_vertex(Vector3(-4.48, 2.46, 0.0))
	st_wire.set_uv(Vector2(18.0, 5.0))
	st_wire.add_vertex(Vector3(4.48, 0.12, 0.0))
	st_wire.set_uv(Vector2(0.0, 5.0))
	st_wire.add_vertex(Vector3(-4.48, 0.12, 0.0))
	st_wire.commit(mesh)

	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(32):
		for x in range(32):
			if ((x + y) % 16) < 2 or ((x - y + 32) % 16) < 2:
				img.set_pixel(x, y, Color(0.46, 0.48, 0.50, 0.92))
	var wire_tex := ImageTexture.create_from_image(img)
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_texture = wire_tex
	wire_mat.albedo_color = Color(0.75, 0.77, 0.79, 1.0)
	wire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	wire_mat.alpha_scissor_threshold = 0.35
	wire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wire_mat.roughness = 0.72
	mesh.surface_set_material(1, wire_mat)
	return mesh


func _build_airport_freestyle_obstacles() -> void:
	var obs_root := Node3D.new()
	obs_root.name = "AirportFreestyleObstacles"
	add_child(obs_root)
	var col_body := StaticBody3D.new()
	col_body.name = "AirportFreestyleObstaclesCol"
	col_body.collision_layer = 1
	col_body.collision_mask = 1
	obs_root.add_child(col_body)

	var obs_buckets: Dictionary = {}
	var col_shapes: Dictionary = {}

	var place_cc0 := func(prop_id: String, x: float, z: float, tier_y: float,
			yaw: float, sc: float, shadow: bool = false) -> void:
		if not CC0PropLibrary.has_prop(prop_id):
			return
		var aabb := CC0PropLibrary.get_aabb(prop_id)
		var base_y := _surface_h(x, z) - aabb.position.y * sc + tier_y - 0.02
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(x, base_y, z))
		var bkey := "%s|%s" % [prop_id, "1" if shadow else "0"]
		if not obs_buckets.has(bkey):
			obs_buckets[bkey] = {
				"slug": prop_id,
				"shadow": shadow,
				"xfs": [] as Array[Transform3D],
			}
		((obs_buckets[bkey] as Dictionary)["xfs"] as Array[Transform3D]).append(xf)

		var ckey := "%s|%.2f" % [prop_id, sc]
		if not col_shapes.has(ckey):
			var cshape: Shape3D
			if prop_id == "barrel_01":
				var cyl := CylinderShape3D.new()
				cyl.radius = clampf(maxf(aabb.size.x, aabb.size.z) * 0.44 * sc, 0.18, 4.0)
				cyl.height = maxf(aabb.size.y * sc, 0.25)
				cshape = cyl
			else:
				var bs := BoxShape3D.new()
				bs.size = Vector3(
						maxf(aabb.size.x * sc, 0.25),
						maxf(aabb.size.y * sc, 0.25),
						maxf(aabb.size.z * sc, 0.25))
				cshape = bs
			col_shapes[ckey] = cshape
		var cs := CollisionShape3D.new()
		cs.shape = col_shapes[ckey]
		cs.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, base_y, z) + Basis(Vector3.UP, yaw) * (aabb.get_center() * sc))
		col_body.add_child(cs)

	# Zone 1: North Apron Crate & Container Chicane framing Gate 2 (-14, -24, dir=+Z)
	place_cc0.call("shipping_container_cc0", -19.2, -24.0, 0.0, PI * 0.5, 1.0, true)
	place_cc0.call("shipping_container_cc0", -8.8, -24.0, 0.0, PI * 0.5, 1.0, true)
	for cz in [-26.8, -21.2]:
		for cx in [-17.1, -10.9]:
			for tier in [0.0, 0.96, 1.92]:
				place_cc0.call("wooden_military_crate", cx, cz, tier, PI * 0.5, 2.1, false)
	for bx in [-17.0, -11.0]:
		place_cc0.call("barrel_01", bx, -24.5, 0.0, 0.4, 1.25, false)
		place_cc0.call("barrel_01", bx, -23.5, 0.0, 1.7, 1.25, false)
	place_cc0.call("concrete_road_barrier", -17.8, -31.5, 0.0, 0.35, 1.35, false)
	place_cc0.call("concrete_road_barrier", -10.2, -31.5, 0.0, -0.35, 1.35, false)
	place_cc0.call("concrete_road_barrier", -17.8, -16.5, 0.0, -0.35, 1.35, false)
	place_cc0.call("concrete_road_barrier", -10.2, -16.5, 0.0, 0.35, 1.35, false)

	# Zone 2A: South Cargo Yard 2-Tier Roofed Container Tunnel framing Gate 7 (12, 286, dir=+X)
	for wall_z in [282.65, 289.35]:
		for wx in [8.9, 15.1]:
			place_cc0.call("shipping_container_cc0", wx, wall_z, 0.0, 0.0, 1.0, true)
			place_cc0.call("shipping_container_cc0", wx, wall_z, 2.57, 0.0, 1.0, true)
	for rx in [9.4, 12.0, 14.6]:
		place_cc0.call("shipping_container_cc0", rx, 286.0, 5.14, PI * 0.5, 1.0, true)
	for ex in [5.4, 18.6]:
		place_cc0.call("barrel_01", ex, 283.7, 0.0, 0.2, 1.25, false)
		place_cc0.call("barrel_01", ex, 288.3, 0.0, 1.1, 1.25, false)

	# Zone 2B: South Cargo Yard Staggered Crate, Barrel & Barrier Slalom Alley (Gate 8 at 46, 286)
	for tier in [0.0, 0.96]:
		place_cc0.call("wooden_military_crate", 28.0, 283.2, tier, 0.15, 2.1, false)
		place_cc0.call("wooden_military_crate", 33.5, 289.2, tier, -0.20, 2.1, false)
	place_cc0.call("barrel_01", 29.8, 283.4, 0.0, 0.6, 1.25, false)
	place_cc0.call("concrete_road_barrier", 34.8, 287.6, 0.0, 0.35, 1.35, false)

	var g8_dir := Vector2(0.78, -0.62).normalized()
	var g8_right := Vector2(-g8_dir.y, g8_dir.x)
	var g8_center := Vector2(46.0, 286.0)
	var g8_yaw := atan2(g8_dir.x, g8_dir.y)
	for side_sgn in [-1.0, 1.0]:
		var cr_pt := g8_center + g8_right * (2.9 * float(side_sgn))
		for tier in [0.0, 0.96, 1.92]:
			place_cc0.call("wooden_military_crate", cr_pt.x, cr_pt.y, tier, g8_yaw + PI * 0.5, 2.1, false)
		var cont_pt := g8_center + g8_right * (5.2 * float(side_sgn))
		place_cc0.call("shipping_container_cc0", cont_pt.x, cont_pt.y, 0.0, g8_yaw + PI * 0.5, 1.0, true)
		var br_pt := g8_center + g8_right * (2.7 * float(side_sgn)) + g8_dir * 2.2
		place_cc0.call("barrel_01", br_pt.x, br_pt.y, 0.0, 0.8, 1.25, false)

	# Zone 3: NE Apron Cargo Finish Chicane framing Gate 24 (54, -205, dir=(-0.88, 0.47))
	var g24_dir := Vector2(-0.88, 0.47).normalized()
	var g24_right := Vector2(-g24_dir.y, g24_dir.x)
	var g24_center := Vector2(54.0, -205.0)
	var g24_yaw := atan2(g24_dir.x, g24_dir.y)
	for side_sgn in [-1.0, 1.0]:
		var cr_pt := g24_center + g24_right * (3.5 * float(side_sgn))
		for tier in [0.0, 0.96]:
			place_cc0.call("wooden_military_crate", cr_pt.x, cr_pt.y, tier, g24_yaw + PI * 0.5, 2.1, false)
		var cont_pt := g24_center + g24_right * (5.5 * float(side_sgn))
		place_cc0.call("shipping_container_cc0", cont_pt.x, cont_pt.y, 0.0, g24_yaw + PI * 0.5, 1.0, true)
		var br_pt := g24_center + g24_right * (3.2 * float(side_sgn)) - g24_dir * 2.5
		place_cc0.call("barrel_01", br_pt.x, br_pt.y, 0.0, 0.3, 1.25, false)
		var jb_pt := g24_center + g24_right * (3.6 * float(side_sgn)) + g24_dir * 3.0
		place_cc0.call("concrete_road_barrier", jb_pt.x, jb_pt.y, 0.0, g24_yaw + PI * 0.5, 1.35, false)

	for bkey in obs_buckets.keys():
		var entry: Dictionary = obs_buckets[bkey]
		CC0PropLibrary.spawn_multimesh(obs_root,
				"FreestyleObs_%s_MM" % String(bkey).replace("|", "_"),
				String(entry["slug"]), entry["xfs"], 480.0, bool(entry["shadow"]))


# ------------------------------------------------------------------ real MultiMesh trees (NO yellow cones!)
func _is_tree_spot_valid(x: float, z: float) -> bool:
	if _is_on_paved_surface(x, z, 6.0):
		return false
	if _is_inside_building_or_hangar(x, z, 20.0):
		return false
	if _is_in_hangar_corridor(x, z, 22.0):
		return false
	if _is_in_freestyle_clear_zone(x, z, 6.0):
		return false
	if Vector2(x, z).distance_to(Vector2(0.0, -175.0)) < 36.0:
		return false
	return true


func _build_airport_trees() -> void:
	var veg_trees: Array[Dictionary] = VegAssetsScript.trees()
	if veg_trees.is_empty():
		return
	var q := QualityManagerScript.get_active_level()
	var eco := QualityManagerScript.is_eco_mode()
	var low_or_eco := (q == QualityManagerScript.Level.LOW) or eco
	var veg_range := float(QualityManagerScript.get_value("veg_range", 620.0))
	var cast_shadows := (q >= QualityManagerScript.Level.HIGH) and not eco
	var per_cluster_skip := 2 if low_or_eco else 1

	var tree_buckets: Array[Dictionary] = []
	for _ti in range(veg_trees.size()):
		tree_buckets.append({}) # Vector2i chunk -> Array[Transform3D]

	var add_tree := func(wx: float, wz: float, scale_mult: float = 1.0) -> void:
		if not _is_tree_spot_valid(wx, wz):
			return
		var variant_idx := _airport_rng.randi() % veg_trees.size()
		var s := _airport_rng.randf_range(0.95, 1.45) * scale_mult
		var yaw := _airport_rng.randf_range(0.0, TAU)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)),
				Vector3(wx, _surface_h(wx, wz) - 0.08, wz))
		var cell := Vector2i(floori(wx / 260.0), floori(wz / 260.0))
		var b: Dictionary = tree_buckets[variant_idx]
		if not b.has(cell):
			b[cell] = [] as Array[Transform3D]
		(b[cell] as Array[Transform3D]).append(xf)

	# Perimeter shelter belts
	var step := 22 * per_cluster_skip
	for x in range(-1035, 1036, step):
		for z in [-1035.0, 1035.0]:
			add_tree.call(float(x) + _airport_rng.randf_range(-4.0, 4.0), z + _airport_rng.randf_range(-5.0, 5.0), 1.15)
	for z in range(-1035, 1036, step):
		if absf(float(z) + 675.0) < 62.0:
			continue
		for x in [-1035.0, 1035.0]:
			add_tree.call(x + _airport_rng.randf_range(-5.0, 5.0), float(z) + _airport_rng.randf_range(-4.0, 4.0), 1.15)

	# Landside avenue trees along south road, SW terminal grove & steppe clusters
	var ave_step := 24 * per_cluster_skip
	for tx in range(-520, 521, ave_step):
		add_tree.call(float(tx) + _airport_rng.randf_range(-3.0, 3.0), 212.0 + _airport_rng.randf_range(-3.0, 3.0), 1.0)
	for gp in [
		Vector2(-275.0, 290.0), Vector2(-252.0, 296.0), Vector2(-230.0, 288.0),
		Vector2(-206.0, 294.0), Vector2(-184.0, 289.0), Vector2(-160.0, 296.0),
		Vector2(-136.0, 292.0), Vector2(-262.0, 316.0), Vector2(-238.0, 322.0),
		Vector2(-212.0, 314.0), Vector2(-188.0, 320.0), Vector2(-162.0, 315.0),
		Vector2(-225.0, 336.0), Vector2(-178.0, 338.0),
	]:
		add_tree.call(gp.x, gp.y, _airport_rng.randf_range(1.12, 1.42))
	var scatter_n := 190 if low_or_eco else (320 if q == QualityManagerScript.Level.MEDIUM else 420)
	for _i in range(scatter_n):
		var px := _airport_rng.randf_range(-980.0, 980.0)
		var pz := _airport_rng.randf_range(-980.0, 980.0)
		add_tree.call(px, pz, _airport_rng.randf_range(0.9, 1.3))

	var total_trees := 0
	var col_cells: Dictionary = {}
	var tree_visuals := {}
	for vi in range(veg_trees.size()):
		var entry: Dictionary = veg_trees[vi]
		var trunk := entry.get("trunk") as Mesh
		var leaves := entry.get("leaves") as Mesh
		var b: Dictionary = tree_buckets[vi]
		for cell in b.keys():
			var xfs: Array[Transform3D] = b[cell]
			if xfs.is_empty():
				continue
			total_trees += xfs.size()
			var trunk_batch := _spawn_mm_batch("AirportTree_%s_T_%d_%d" % [String(entry["name"]), cell.x, cell.y],
					trunk, xfs, null, veg_range, cast_shadows)
			var crown_batch := _spawn_mm_batch("AirportTree_%s_L_%d_%d" % [String(entry["name"]), cell.x, cell.y],
					leaves, xfs, null, veg_range, false)
			var key := "%d_%d_%d" % [vi, cell.x, cell.y]
			col_cells[key] = xfs
			tree_visuals[key] = [trunk_batch, crown_batch]

	# Lightweight trunk cylinder colliders in playable area
	var trunk_cyl := CylinderShape3D.new()
	trunk_cyl.radius = 0.42
	trunk_cyl.height = 5.2
	for ckey in col_cells.keys():
		var sb := StaticBody3D.new()
		sb.name = "AirportTreeCol_" + String(ckey)
		sb.collision_layer = 1
		sb.collision_mask = 1
		for xf in col_cells[ckey]:
			var s := (xf as Transform3D).basis.get_scale().y
			var cs := CollisionShape3D.new()
			cs.shape = trunk_cyl
			cs.position = (xf as Transform3D).origin + Vector3(0.0, 2.5 * s, 0.0)
			sb.add_child(cs)
		add_child(sb)
		preload("res://combat/field_breakage.gd").register(sb, tree_visuals[ckey][0], tree_visuals[ckey][1])
	print("[Airport] real MultiMesh trees placed: %d" % total_trees)


# ------------------------------------------------------------------ terrain-only steppe grass
func _is_terrain_grass_allowed(x: float, z: float) -> bool:
	if absf(x) > 960.0 or absf(z) > 960.0:
		return false
	if _is_on_paved_surface(x, z, 3.5):
		return false
	if _is_inside_building_or_hangar(x, z, 4.0):
		return false
	if _is_in_hangar_corridor(x, z, 10.0):
		return false
	return true


func _build_airport_steppe_grass() -> void:
	var tuft := VegAssetsScript.tuft_mesh()
	if tuft == null:
		return
	var q := QualityManagerScript.get_active_level()
	var per_chunk := 82 if q == QualityManagerScript.Level.LOW else (180 if q == QualityManagerScript.Level.MEDIUM else 260)
	var vis_end := 85.0 if q == QualityManagerScript.Level.LOW else (115.0 if q == QualityManagerScript.Level.MEDIUM else 145.0)
	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = GRASS_SHADER
	grass_mat.set_shader_parameter("grass_base_color", Vector3(0.095, 0.085, 0.038))
	grass_mat.set_shader_parameter("grass_tip_color", Vector3(0.245, 0.210, 0.088))
	grass_mat.set_shader_parameter("wind_strength", 0.14)

	var chunk_sz := 240.0
	var placed := 0
	for gz in range(-4, 4):
		for gx in range(-4, 4):
			var cx0 := float(gx) * chunk_sz
			var cz0 := float(gz) * chunk_sz
			var c_center := Vector3(cx0 + chunk_sz * 0.5, 0.0, cz0 + chunk_sz * 0.5)
			var local_xfs: Array[Transform3D] = []
			for _i in range(per_chunk):
				var wx := cx0 + _airport_rng.randf_range(0.0, chunk_sz)
				var wz := cz0 + _airport_rng.randf_range(0.0, chunk_sz)
				if not _is_terrain_grass_allowed(wx, wz):
					continue
				var wy := _surface_h(wx, wz)
				var s := _airport_rng.randf_range(0.85, 1.55)
				var b := Basis(Vector3.UP, _airport_rng.randf_range(0.0, TAU)).scaled(
						Vector3(s, _airport_rng.randf_range(0.80, 1.35), s))
				local_xfs.append(Transform3D(b, Vector3(wx - c_center.x, wy + 0.01, wz - c_center.z)))
			if local_xfs.is_empty():
				continue
			placed += local_xfs.size()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tuft
			mm.instance_count = local_xfs.size()
			for idx in range(local_xfs.size()):
				mm.set_instance_transform(idx, local_xfs[idx])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "AirportSteppeGrass_%d_%d" % [gx, gz]
			mmi.multimesh = mm
			mmi.set_meta("qa_instance_transforms", local_xfs)
			mmi.material_override = grass_mat
			mmi.position = c_center
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = vis_end
			mmi.visibility_range_end_margin = 16.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.custom_aabb = AABB(Vector3(-chunk_sz * 0.5, -8.0, -chunk_sz * 0.5),
					Vector3(chunk_sz, 16.0, chunk_sz))
			add_child(mmi)
	print("[Airport] terrain-only steppe grass instances: %d" % placed)


# ------------------------------------------------------------------ spawn & missions
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_guard_drone_above_airport_surface()


func _guard_drone_above_airport_surface() -> void:
	if is_operator_launch_active():
		return
	var drone := get_node_or_null("Drone") as RigidBody3D
	if drone == null or not is_instance_valid(drone) or drone.freeze:
		return
	var p := drone.global_position
	if absf(p.x) > 2200.0 or absf(p.z) > 2200.0:
		return
	var surf_y := _surface_h(p.x, p.z)
	var bottom_ext := float(drone.call("_body_bottom_extent")) if drone.has_method("_body_bottom_extent") else 0.12
	if p.y < surf_y + bottom_ext - 0.01:
		drone.global_position = Vector3(p.x, surf_y + bottom_ext + 0.02, p.z)
		var lv := drone.linear_velocity
		if lv.y < 0.0:
			drone.linear_velocity = Vector3(lv.x, 0.0, lv.z)


func _ensure_airport_spawn_pad_collider(px: float, py: float, pz: float) -> void:
	var pad_col := get_node_or_null("AirportSpawnPadCol") as StaticBody3D
	if pad_col == null:
		pad_col = StaticBody3D.new()
		pad_col.name = "AirportSpawnPadCol"
		pad_col.collision_layer = 1
		pad_col.collision_mask = 1
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(14.0, 2.0, 14.0)
		cs.shape = box
		pad_col.add_child(cs)
		add_child(pad_col)
	# Place the 2.0 m thick solid collider with its top flush at py + 0.02 so
	# arming at 0% throttle can never tunnel through the ApronAndRunway trimesh.
	pad_col.position = Vector3(px, py - 0.98, pz)


func _place_drone_over_ground() -> void:
	_ground_y = _surface_h(DEFAULT_SPAWN_POS.x, DEFAULT_SPAWN_POS.z)
	_ensure_airport_spawn_pad_collider(DEFAULT_SPAWN_POS.x, _ground_y, DEFAULT_SPAWN_POS.z)
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var half_y := 0.15
	var body_col := d.get_node_or_null("BodyCol") as CollisionShape3D
	if body_col != null and body_col.shape is BoxShape3D:
		half_y = (body_col.shape as BoxShape3D).size.y * 0.5
	var spawn_y := _ground_y + maxf(SPAWN_SAFE_OFFSET, half_y + 0.14)
	var spawn_xform := Transform3D(Basis(Vector3.UP, DEFAULT_SPAWN_YAW),
			Vector3(DEFAULT_SPAWN_POS.x, spawn_y, DEFAULT_SPAWN_POS.z))
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		respawn.global_transform = spawn_xform
	d.global_transform = spawn_xform
	_drone_prev_pos = d.global_position
	_drone_last_speed = 0.0
	_drone_peak_speed = 0.0
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	if d.has_method("reset_motion_history"):
		d.reset_motion_history()
	if d.flight_controller != null and d.flight_controller.has_method("reset"):
		d.flight_controller.reset()
	d.freeze = true
	var existing_model := d.get_node_or_null("DroneModel")
	if existing_model == null or int(existing_model.get_meta("preset_index", -1)) != Global.drone_preset \
			or int(existing_model.get_meta("workshop_config_rev", -1)) != DroneCatalog.get_workshop_config_revision():
		DroneCatalog.apply_to_drone(d, Global.drone_preset)
	else:
		_sync_fpv_drone_model(false, false, true)
	var fc = d.flight_controller
	if fc != null:
		if not fc.armed.is_connected(_on_airport_armed):
			fc.armed.connect(_on_airport_armed)
		if not fc.arm_failed.is_connected(_on_arm_failed):
			fc.arm_failed.connect(_on_arm_failed)
	if not d.respawned.is_connected(_on_respawned):
		d.respawned.connect(_on_respawned)


func _on_airport_armed(mode: int) -> void:
	if is_operator_launch_active():
		var d_lock := get_node_or_null("Drone") as Drone
		if d_lock != null:
			d_lock.freeze = true
			d_lock.linear_velocity = Vector3.ZERO
			d_lock.angular_velocity = Vector3.ZERO
			if d_lock.flight_controller != null and d_lock.flight_controller.state_armed:
				d_lock.flight_controller.set_armed(false)
		return
	super._on_drone_armed(mode)
	var d := get_node_or_null("Drone") as Drone
	if d != null and not d.freeze:
		d.linear_velocity = Vector3.UP * 0.1


func _authored_freestyle_waypoints() -> Array:
	return AirportRingsScript.waypoints()


func _build_freestyle_ring_positions() -> bool:
	var ground_fn := Callable(self, "_surface_h")
	var specs := FreestyleCourseScript.select_specs("airport", AirportRingsScript.build_specs(ground_fn))
	if specs.is_empty():
		return false
	_freestyle_course_authored = true
	_freestyle_ring_specs = specs
	for spec in specs:
		_training_ring_positions.append(spec["pos"])
	return true


func _build_frontline_props() -> void:
	var d := get_node_or_null("Drone") as Drone
	if Global.play_mode == Global.PlayMode.COMBAT:
		_spawn_special_or_campaign()
		_start_reinforcements()
	if Global.play_mode == Global.PlayMode.TRAINING:
		if Global.combat_training:
			_combat_training = CombatTrainingScript.new()
			add_child(_combat_training)
			_combat_training.initialize(self, d, _ground_y)
		else:
			_queue_training_ring_spawn()
	if Global.play_mode == Global.PlayMode.TUTORIAL:
		_flight_school = FlightSchool.new()
		add_child(_flight_school)
		_flight_school.initialize(self, d, _ground_y)


func _spawn_combat_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	randomize()
	_offset_targets = false
	_mission_offset = Vector3(randf_range(-12.0, 12.0), 0.0, randf_range(-12.0, 12.0))

	var _arch := MissionCatalog.get_campaign_archetype(mission_id)
	match _arch:
		1:
			# Spread infantry across 4 distant airport zones instead of one 20 m heap.
			var sectors := [
				Vector3(-420.0, 0.0, -260.0),
				Vector3(390.0, 0.0, 240.0),
				Vector3(460.0, 0.0, -390.0),
				Vector3(-360.0, 0.0, 310.0),
			]
			sectors.shuffle()
			var inf_count := 6
			if Global.difficulty == Global.Difficulty.RECRUIT:
				inf_count = 4
			elif Global.difficulty == Global.Difficulty.ACE:
				inf_count = 8
			for i in range(inf_count):
				var sec: Vector3 = (sectors[i % sectors.size()] as Vector3) + _mission_offset
				var sub_idx := i / sectors.size()
				var angle := float(sub_idx) * 2.4 + float(i) * 0.85 + randf_range(-0.3, 0.3)
				var dist := randf_range(32.0, 68.0)
				var p := _special_ground_point(sec.x + cos(angle) * dist, sec.z + sin(angle) * dist)
				var pang := randf() * TAU
				var ivar: String = ["assault", "heavy", "sniper"][i % 3]
				if Global.difficulty == Global.Difficulty.ACE and i >= 6:
					ivar = "spetsnaz"
				_add_mission_infantry(p, Vector3(cos(pang), 0.0, sin(pang)), randf_range(14.0, 24.0), randf_range(1.05, 1.35), true, ivar)
		2:
			var tank_box := [
				Vector3(-180.0, 0.0, -320.0), Vector3(140.0, 0.0, -320.0),
				Vector3(140.0, 0.0, -220.0), Vector3(-180.0, 0.0, -220.0),
			]
			var apc_box := [
				Vector3(-240.0, 0.0, 176.0), Vector3(240.0, 0.0, 176.0),
				Vector3(240.0, 0.0, 190.0), Vector3(-240.0, 0.0, 190.0),
			]
			_add_vehicle(Vehicle.Kind.TANK, tank_box, randf_range(5.4, 6.4), true, true)
			_add_vehicle(Vehicle.Kind.APC, apc_box, randf_range(9.8, 11.2), true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_vehicle(Vehicle.Kind.TRUCK, [
					Vector3(-320.0, 0.0, -675.0), Vector3(320.0, 0.0, -675.0),
				], 6.8, true, false, 0.0, true, "mlrs")
			if Global.difficulty == Global.Difficulty.ACE:
				_add_vehicle(Vehicle.Kind.BMP, [
					Vector3(455.0, 0.0, -240.0), Vector3(455.0, 0.0, 35.0),
				], 8.6, true, true)
			_add_mission_infantry(_special_ground_point(-390.0, -290.0), Vector3(1.0, 0.0, 0.0), 22.0, 1.65, false)
			_add_aa_gun(_special_ground_point(410.0, -340.0), false)
		3:
			var heli_pts := _loop_waypoints(40.0, -260.0, 220.0, 8, 0.25)
			_add_vehicle(Vehicle.Kind.HELI, heli_pts, randf_range(12.0, 14.5), true, true, randf_range(54.0, 72.0))
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(265.0, 0.0, -240.0), Vector3(390.0, 0.0, -240.0),
				Vector3(390.0, 0.0, -120.0), Vector3(265.0, 0.0, -120.0),
			], 4.4, true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_vehicle(Vehicle.Kind.SAM, [
					Vector3(-280.0, 0.0, -340.0), Vector3(-160.0, 0.0, -340.0),
				], 4.6, true, true, 0.0, true, "spaag")
			_add_aa_gun(_special_ground_point(-220.0, -90.0), false)
			_add_aa_gun(_special_ground_point(255.0, -50.0), false)
		4:
			var p1 := [
				Vector3(-420.0, 0.0, -675.0), Vector3(420.0, 0.0, -675.0),
				Vector3(420.0, 0.0, -120.0), Vector3(-420.0, 0.0, -120.0),
			]
			var p2 := [
				Vector3(380.0, 0.0, -560.0), Vector3(-380.0, 0.0, -560.0),
				Vector3(-380.0, 0.0, 180.0), Vector3(380.0, 0.0, 180.0),
			]
			_add_vehicle(Vehicle.Kind.SHAHED, p1, randf_range(19.0, 23.0), true, false, randf_range(58.0, 76.0))
			_add_vehicle(Vehicle.Kind.SHAHED, p2, randf_range(19.0, 23.0), true, false, randf_range(66.0, 84.0))
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(-220.0, 0.0, -360.0), Vector3(-60.0, 0.0, -360.0),
			], 4.6, true, true)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_vehicle(Vehicle.Kind.SHAHED, [
					Vector3(-360.0, 0.0, -400.0), Vector3(360.0, 0.0, -400.0),
				], Vehicle.RECON_ORBIT_SPEED, true, false, 88.0, true, "recon_uav")
			_add_aa_gun(_special_ground_point(180.0, -280.0), false)
			_add_aa_gun(_special_ground_point(-240.0, 175.0), false)

	if mission_id != 1:
		_add_mission_infantry(_special_ground_point(-430.0, 260.0), Vector3(1.0, 0.0, 0.0), 20.0, 1.65, false)
		_add_mission_infantry(_special_ground_point(460.0, -180.0), Vector3(0.0, 0.0, 1.0), 20.0, 1.65, false)
	print("[Airport] spawned Combat Mission %d/20 with %d required targets" % [mission_id, _mission_targets_total])


	_spawn_extended_mission_reinforcements(mission_id)

func _spawn_special_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	_special_index = 0
	_special_hold = 0.0
	_special_zones.clear()
	_special_beacons.clear()
	_special_convoy = null
	_special_convoy_far_timer = 0.0
	_special_convoy_warned = false
	_special_convoy_stall_anchor = Vector3.ZERO
	_special_convoy_stall = 0.0
	_special_convoy_recoveries = 0
	_special_convoy_b = null
	_special_convoy_b_dest = Vector3.ZERO
	_special_convoy_b_start = Vector3.ZERO
	_special_convoy_b_stall_anchor = Vector3.ZERO
	_special_convoy_b_stall = 0.0
	_special_convoy_b_recoveries = 0
	_dawn_defense_pos = Vector3.ZERO
	_dawn_defense_beacon = null
	_reserved_ground_route.clear()
	_special_extract_active = false
	_special_extract_hold = 0.0
	_special_extract_point = _special_ground_point(-80.0, -210.0)
	_special_extract_beacon = null
	_special_pickup_prop = null
	_offset_targets = false
	_intercept_wave = 0
	_intercept_timer = 0.0
	_intercept_warned = false
	_intercept_leaks = 0
	_intercept_missiles.clear()

	match mission_id:
		1:
			_add_special_zone(Vector3(30.0, 0.0, -30.0), 38.0, 2.0, "РОЗВІДКА 1/3")
			_add_special_zone(Vector3(245.0, 0.0, -260.0), 42.0, 2.0, "РОЗВІДКА 2/3")
			_add_special_zone(Vector3(0.0, 0.0, -675.0), 46.0, 2.0, "РОЗВІДКА 3/3")
			_spawn_special_guards([
				Vector3(-35.0, 0.0, -20.0), Vector3(260.0, 0.0, -240.0), Vector3(60.0, 0.0, -630.0),
			])
		2:
			_setup_special_escort()
		3:
			_add_special_zone(Vector3(380.0, 0.0, 390.0), 36.0, 3.0, "ЕВАКУАЦІЯ · ПІЛОТ")
			_add_special_zone(Vector3(-80.0, 0.0, -210.0), 44.0, 3.0, "ЕВАКУАЦІЯ · БАЗА")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
			_spawn_special_guards([
				Vector3(350.0, 0.0, 360.0), Vector3(410.0, 0.0, 420.0),
			])
		4:
			_add_special_zone(Vector3(-190.0, 0.0, -260.0), 36.0, 2.0, "ВАНТАЖ · ЗАБРАТИ")
			_add_special_zone(Vector3(460.0, 0.0, -140.0), 38.0, 2.0, "ВАНТАЖ · ДОСТАВИТИ")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], false)
			_spawn_special_guards([
				Vector3(-140.0, 0.0, -220.0), Vector3(410.0, 0.0, -135.0),
			])
		5, 6:
			var ew: bool = (mission_id == 6)
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(265.0, 0.0, -245.0), Vector3(365.0, 0.0, -245.0),
			], 4.5, true, true)
			_add_vehicle(Vehicle.Kind.BMP, [
				Vector3(-220.0, 0.0, -260.0), Vector3(60.0, 0.0, -260.0),
			], 8.8, true, true)
			_spawn_special_guards([
				Vector3(-140.0, 0.0, -180.0), Vector3(265.0, 0.0, -120.0),
			], false, "spetsnaz" if ew else "")
			_add_aa_gun(_special_ground_point(175.0, -25.0), false)
		7:
			_add_vehicle(Vehicle.Kind.APC, [
				Vector3(-420.0, 0.0, -675.0), Vector3(420.0, 0.0, -675.0),
			], 9.2, true, true, 0.0, true, "btr8")
			_add_vehicle(Vehicle.Kind.APC, [
				Vector3(-280.0, 0.0, 182.0), Vector3(280.0, 0.0, 182.0),
			], 7.0, true, true, 0.0, true, "mtsm")
			_add_vehicle(Vehicle.Kind.TRUCK, [
				Vector3(455.0, 0.0, -220.0), Vector3(455.0, 0.0, 150.0),
			], 7.6, true, false, 0.0, true, "ural")
			_spawn_special_guards([
				Vector3(-120.0, 0.0, -640.0), Vector3(140.0, 0.0, 185.0),
			], true, "spetsnaz")
		8, 9:
			var deep := (mission_id == 9)
			_add_vehicle(Vehicle.Kind.SAM, [
				Vector3(380.0, 0.0, -675.0), Vector3(640.0, 0.0, -675.0),
			], 3.5, true, true, 0.0, true, "oreshnik")
			_add_vehicle(Vehicle.Kind.APC, [
				Vector3(265.0, 0.0, -340.0), Vector3(480.0, 0.0, -340.0),
			], 8.8, true, true, 0.0, true, "btr8")
			if deep:
				_add_vehicle(Vehicle.Kind.SAM, [
					Vector3(-340.0, 0.0, -675.0), Vector3(-120.0, 0.0, -675.0),
				], 4.5, true, true)
			_add_aa_gun(_special_ground_point(440.0, -560.0), false)
		10:
			_spawn_special_missile_intercept()
		11:
			_setup_special_dual_escort()
		12:
			_dawn_defense_pos = _special_ground_point(0.0, -140.0)
			_dawn_defense_beacon = _spawn_special_beacon(_dawn_defense_pos,
					"ОПОРНИЙ ПУНКТ", Color(0.95, 0.76, 0.28))
			_add_vehicle(Vehicle.Kind.BMP, [
				_special_ground_point(-220.0, -340.0), _special_ground_point(-40.0, -170.0),
			], 7.6, true, true)
			_add_vehicle(Vehicle.Kind.APC, [
				_special_ground_point(220.0, -340.0), _special_ground_point(40.0, -170.0),
			], 8.2, true, true, 0.0, true, "btr8")
			_spawn_special_guards([
				Vector3(-120.0, 0.0, -240.0), Vector3(120.0, 0.0, -240.0),
			], true, "spetsnaz")
			_add_aa_gun(_special_ground_point(160.0, -260.0), false)
		13:
			_add_special_zone(Vector3(595.0, 0.0, -165.0), 38.0, 2.5, "РЯТУВАЛЬНА ЗОНА · ПОСАДКА")
			_add_special_zone(Vector3(-80.0, 0.0, -210.0), 42.0, 2.5, "БАЗА · ПОСАДКА")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
			_spawn_special_guards([
				Vector3(550.0, 0.0, -150.0), Vector3(520.0, 0.0, -210.0),
			], false)
		14:
			_setup_special_recon_strike()

	if mission_id >= 5 and mission_id <= 10:
		_special_extract_beacon = _spawn_special_beacon(_special_extract_point,
				_txt("ВИХІД · БАЗА", "EXFIL · BASE"), Color(0.35, 0.95, 0.75))
		_special_extract_beacon.visible = false
	print("[Airport] spawned Special Operation %d (%s), targets=%d" % [
		mission_id, Global.get_special_mission_name(mission_id), _mission_targets_total
	])


func _ew_truck_route() -> Array:
	return [
		Vector3(-320.0, 0.0, -340.0), Vector3(180.0, 0.0, -340.0),
	]


func _recon_strike_specs() -> Dictionary:
	return {
		"tank": [Vector3(-220.0, 0.0, -260.0), Vector3(110.0, 0.0, -260.0)],
		"sam": [Vector3(265.0, 0.0, -240.0), Vector3(410.0, 0.0, -240.0)],
		"ew": [Vector3(-320.0, 0.0, -675.0), Vector3(240.0, 0.0, -675.0)],
		"g1": _special_ground_point(-140.0, -180.0),
		"g2": _special_ground_point(255.0, -120.0),
	}
