class_name AirportAaaVisuals
extends RefCounted
## Phase 2.2 AAA Mobile Visual Pass helper for Airport (iOS Metal, 60 FPS).
## - Mobile-safe PBR ShaderMaterials reusing existing ASTC-compressed textures:
##   matte concrete (roughness 0.85), painted metal hangars (0.38), reflective
##   puddles (0.07), concrete expansion joints, hairline cracks, and steppe haze.
## - Procedural runway 08/26 touchdown tire skid decals aligned with aiming bars.
## - Procedural oil stain decals near hangars/stands and apron crack repair decals.
## - Additive depth-faded Sun God Rays streaming through open hangar gates,
##   side clerestory openings, and the open NewTerminal roof trusses.
## - 3 UPDATE_ONCE box-projected ReflectionProbes (wet apron + 2 hangars).
## - Lightweight horizon heat haze / aerial perspective skirt (0 screen copies).
## - Crisp daylight aviation AgX LUT curve.

const SURFACE_PBR_SHADER := preload("res://shaders/airport_surface_pbr.gdshader")
const HEAT_HAZE_SHADER := preload("res://shaders/airport_heat_haze.gdshader")
const LIGHT_SHAFT_SHADER := preload("res://shaders/light_shaft_additive.gdshader")

## Matches AirportLevel.gd Hangar.glb placements exactly.
## Local open gates sit at X = +-21.0 * scale, lintel Y = 6.35 * scale, Z in [-11.5, 11.5] * scale.
## Side clerestory openings sit at X = +-10.5 * scale, Y = 4.2..6.2 * scale, Z = +-13.0 * scale.
const HANGAR_SPECS: Array[Dictionary] = [
	{"name": "Hangar_ApronWest",  "pos": Vector2(-155.0, -135.0), "yaw": 0.15,  "scale": 1.18, "hero": true},
	{"name": "Hangar_ApronNorth", "pos": Vector2(155.0, -265.0),  "yaw": -0.25, "scale": 1.18, "hero": true},
	{"name": "Hangar_A",          "pos": Vector2(340.0, -185.0),  "yaw": 0.35,  "scale": 1.20, "hero": true},
	{"name": "Hangar_B",          "pos": Vector2(625.0, 40.0),    "yaw": -0.20, "scale": 1.20, "hero": false},
	{"name": "Hangar_C",          "pos": Vector2(-500.0, -40.0),  "yaw": 0.90,  "scale": 1.20, "hero": false},
]

const APRON_OIL_SPOTS: Array[Dictionary] = [
	{"x": -116.0, "z": -120.0, "sz": 7.8, "yaw": 0.3,  "mix": 0.72, "hero": true},
	{"x": -52.0,  "z": -189.0, "sz": 8.4, "yaw": -0.8, "mix": 0.68, "hero": true},
	{"x": 12.0,   "z": -120.0, "sz": 7.2, "yaw": 1.1,  "mix": 0.64, "hero": true},
	{"x": 76.0,   "z": -189.0, "sz": 8.0, "yaw": 2.2,  "mix": 0.66, "hero": false},
	{"x": -116.0, "z": -258.0, "sz": 7.4, "yaw": -1.4, "mix": 0.62, "hero": false},
	{"x": 250.0,  "z": -284.0, "sz": 11.5, "yaw": 0.5, "mix": 0.78, "hero": true},
	{"x": -580.0, "z": -140.0, "sz": 10.5, "yaw": 1.6, "mix": 0.74, "hero": false},
]

const APRON_CRACK_SPOTS: Array[Dictionary] = [
	{"x": -40.0,  "z": -132.0, "sx": 9.5,  "sz": 7.5, "yaw": 0.15,  "mix": 0.76, "hero": true},
	{"x": -18.0,  "z": -155.0, "sx": 8.5,  "sz": 6.5, "yaw": 1.05,  "mix": 0.68, "hero": true},
	{"x": -82.0,  "z": -130.0, "sx": 10.0, "sz": 8.0, "yaw": -0.45, "mix": 0.74, "hero": true},
	{"x": -118.0, "z": -136.0, "sx": 9.0,  "sz": 7.0, "yaw": 0.60,  "mix": 0.72, "hero": true},
	{"x": -182.0, "z": -132.0, "sx": 9.5,  "sz": 7.0, "yaw": -0.25, "mix": 0.70, "hero": true},
	{"x": 18.0,   "z": -175.0, "sx": 8.5,  "sz": 6.8, "yaw": 0.85,  "mix": 0.66, "hero": true},
	{"x": 118.0,  "z": -250.0, "sx": 9.2,  "sz": 7.4, "yaw": -0.75, "mix": 0.70, "hero": false},
	{"x": 185.0,  "z": -272.0, "sx": 9.8,  "sz": 7.2, "yaw": 0.35,  "mix": 0.68, "hero": false},
	{"x": -12.0,  "z": -108.0, "sx": 8.8,  "sz": 6.6, "yaw": 2.10,  "mix": 0.65, "hero": false},
	{"x": 54.0,   "z": -106.0, "sx": 9.4,  "sz": 7.2, "yaw": -1.20, "mix": 0.68, "hero": false},
]

static var _mat_cache: Dictionary = {}
static var _agx_lut: GradientTexture1D = null
static var _marking_paint_tex: ImageTexture = null
static var _skid_albedo_tex: ImageTexture = null
static var _skid_orm_tex: ImageTexture = null
static var _oil_albedo_tex: ImageTexture = null
static var _oil_orm_tex: ImageTexture = null
static var _crack_albedo_tex: ImageTexture = null
static var _god_ray_gate_mat: ShaderMaterial = null
static var _god_ray_window_mat: ShaderMaterial = null
static var _heat_haze_mat: ShaderMaterial = null


static var _tex_disk_cache_loaded := false
static var _tex_disk_cache: Dictionary = {}
const AIRPORT_TEX_CACHE_PATH := "user://terrain_cache/airport_aaa_tex_v1.bin"


static func _ensure_tex_disk_cache() -> void:
	if _tex_disk_cache_loaded:
		return
	_tex_disk_cache_loaded = true
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	if FileAccess.file_exists(AIRPORT_TEX_CACHE_PATH):
		var f := FileAccess.open(AIRPORT_TEX_CACHE_PATH, FileAccess.READ)
		if f != null:
			var loaded: Variant = f.get_var(false)
			f.close()
			if loaded is Dictionary:
				_tex_disk_cache = loaded


static func _save_tex_disk_cache() -> void:
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	DirAccess.make_dir_recursive_absolute("user://terrain_cache")
	var f := FileAccess.open(AIRPORT_TEX_CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_var(_tex_disk_cache)
		f.close()


static func clear_static_caches() -> void:
	_mat_cache.clear()
	_agx_lut = null
	_marking_paint_tex = null
	_skid_albedo_tex = null
	_skid_orm_tex = null
	_oil_albedo_tex = null
	_oil_orm_tex = null
	_crack_albedo_tex = null
	_god_ray_gate_mat = null
	_god_ray_window_mat = null
	_heat_haze_mat = null
	_tex_disk_cache_loaded = false
	_tex_disk_cache.clear()


static func get_cinematic_agx_lut() -> GradientTexture1D:
	if _agx_lut != null:
		return _agx_lut
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.50, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.014, 0.019, 0.028, 1.0),
		Color(0.172, 0.182, 0.198, 1.0),
		Color(0.495, 0.498, 0.502, 1.0),
		Color(0.838, 0.826, 0.804, 1.0),
		Color(0.992, 0.980, 0.960, 1.0),
	])
	var tex := GradientTexture1D.new()
	tex.width = 256
	tex.gradient = grad
	_agx_lut = tex
	return _agx_lut


static func _hash2(x: float, y: float) -> float:
	var n := sin(x * 127.1 + y * 311.7) * 43758.5453123
	return n - floorf(n)


static func _vnoise2(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var a := _hash2(ix, iy)
	var b := _hash2(ix + 1.0, iy)
	var c := _hash2(ix, iy + 1.0)
	var d := _hash2(ix + 1.0, iy + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _is_mobile_proc_tex() -> bool:
	return (OS.get_name() in ["iOS", "Android"]) or OS.has_feature("mobile") \
			or OS.has_environment("QA_SIMULATE_IOS")


static func get_marking_paint_tex() -> ImageTexture:
	if _marking_paint_tex != null:
		return _marking_paint_tex
	_ensure_tex_disk_cache()
	var sz := 64 if _is_mobile_proc_tex() else 128
	var ckey := "marking_%d" % sz
	var cached_bytes: Variant = _tex_disk_cache.get(ckey, null)
	if cached_bytes is PackedByteArray and (cached_bytes as PackedByteArray).size() == sz * sz * 4:
		var cimg := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, cached_bytes as PackedByteArray)
		_marking_paint_tex = ImageTexture.create_from_image(cimg)
		return _marking_paint_tex
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv_sz := 1.0 / float(sz)
	var off := 0
	for py in range(sz):
		var v := float(py) * inv_sz
		for px in range(sz):
			var u := float(px) * inv_sz
			var n := _vnoise2(u * 14.0, v * 14.0) * 0.6 + _vnoise2(u * 36.0 + 4.1, v * 36.0 + 2.7) * 0.4
			var b := clampi(int(lerpf(0.93, 1.0, n) * 255.0), 0, 255)
			bytes[off] = b
			bytes[off + 1] = b
			bytes[off + 2] = b
			bytes[off + 3] = 255
			off += 4
	_tex_disk_cache[ckey] = bytes
	_save_tex_disk_cache()
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	_marking_paint_tex = ImageTexture.create_from_image(img)
	return _marking_paint_tex


static func make_airport_surface_material(preset: String, albedo_tex: Texture2D,
		normal_tex: Texture2D, orm_tex: Texture2D, qlevel: int) -> ShaderMaterial:
	var key := "%s|%d" % [preset, qlevel]
	if _mat_cache.has(key):
		return _mat_cache[key] as ShaderMaterial

	var mat := ShaderMaterial.new()
	mat.resource_name = "AirportPBR_" + preset
	mat.shader = SURFACE_PBR_SHADER

	if albedo_tex != null:
		mat.set_shader_parameter("albedo_tex", albedo_tex)
	var use_nrm := normal_tex != null
	mat.set_shader_parameter("has_normal_tex", use_nrm)
	if use_nrm:
		mat.set_shader_parameter("normal_tex", normal_tex)
	var use_orm := orm_tex != null and qlevel > 0
	mat.set_shader_parameter("has_orm_tex", use_orm)
	if use_orm:
		mat.set_shader_parameter("orm_tex", orm_tex)

	var is_low := qlevel == QualityManager.Level.LOW
	mat.set_shader_parameter("flat_ground_y", 0.35)
	mat.set_shader_parameter("grime_height", 1.25)
	mat.set_shader_parameter("grime_color", Color(0.20, 0.19, 0.17))
	mat.set_shader_parameter("rain_wetness", 0.0)
	mat.set_shader_parameter("expansion_joint_strength", 0.0)
	mat.set_shader_parameter("crack_strength", 0.0)
	mat.set_shader_parameter("puddle_strength", 0.0)
	mat.set_shader_parameter("wall_grime_strength", 0.0)
	mat.set_shader_parameter("metal_wear_strength", 0.0)
	mat.set_shader_parameter("horizon_haze_strength", 0.0)

	match preset:
		"ApronSlab":
			mat.set_shader_parameter("use_planar_xz", true)
			mat.set_shader_parameter("uv_scale", 0.14)
			mat.set_shader_parameter("albedo_color", Color(0.80, 0.79, 0.76, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.56)
			mat.set_shader_parameter("roughness_base", 0.85)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 0.72)
			mat.set_shader_parameter("ao_strength", 0.56)
			mat.set_shader_parameter("macro_var_strength", 0.14)
			mat.set_shader_parameter("expansion_joint_strength", 0.86)
			mat.set_shader_parameter("slab_size", 6.0)
			mat.set_shader_parameter("crack_strength", 0.48)
			mat.set_shader_parameter("puddle_strength", 0.24 if is_low else 0.36)
			mat.set_shader_parameter("puddle_roughness", 0.085)
		"Asphalt":
			mat.set_shader_parameter("use_planar_xz", true)
			mat.set_shader_parameter("uv_scale", 0.075)
			mat.set_shader_parameter("albedo_color", Color(0.56, 0.57, 0.60, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.68)
			mat.set_shader_parameter("roughness_base", 0.86)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.16)
			mat.set_shader_parameter("normal_strength", 0.72)
			mat.set_shader_parameter("ao_strength", 0.52)
			mat.set_shader_parameter("macro_var_strength", 0.16)
			mat.set_shader_parameter("crack_strength", 0.50)
			mat.set_shader_parameter("puddle_strength", 0.10 if is_low else 0.18)
			mat.set_shader_parameter("puddle_roughness", 0.09)
		"Steppe":
			mat.set_shader_parameter("use_planar_xz", true)
			mat.set_shader_parameter("uv_scale", 0.036)
			mat.set_shader_parameter("albedo_color", Color(0.56, 0.55, 0.45, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.82)
			mat.set_shader_parameter("roughness_base", 0.95)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.08)
			mat.set_shader_parameter("normal_strength", 0.55)
			mat.set_shader_parameter("ao_strength", 0.45)
			mat.set_shader_parameter("macro_var_strength", 0.22)
			mat.set_shader_parameter("horizon_haze_strength", 0.70)
			mat.set_shader_parameter("horizon_haze_color", Color(0.76, 0.82, 0.89))
			mat.set_shader_parameter("haze_start", 600.0)
			mat.set_shader_parameter("haze_end", 2500.0)
		"Concrete":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.28)
			mat.set_shader_parameter("albedo_color", Color(0.76, 0.76, 0.74, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.74)
			mat.set_shader_parameter("roughness_base", 0.85)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 0.72)
			mat.set_shader_parameter("macro_var_strength", 0.14)
			mat.set_shader_parameter("wall_grime_strength", 0.55)
		"ConcreteLight":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.28)
			mat.set_shader_parameter("albedo_color", Color(0.81, 0.81, 0.79, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.74)
			mat.set_shader_parameter("roughness_base", 0.85)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 0.68)
			mat.set_shader_parameter("macro_var_strength", 0.14)
			mat.set_shader_parameter("wall_grime_strength", 0.50)
		"ConcreteDark":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.26)
			mat.set_shader_parameter("albedo_color", Color(0.56, 0.57, 0.57, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.72)
			mat.set_shader_parameter("roughness_base", 0.86)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.14)
			mat.set_shader_parameter("normal_strength", 0.76)
			mat.set_shader_parameter("macro_var_strength", 0.15)
			mat.set_shader_parameter("wall_grime_strength", 0.58)
		"ConcreteSlab":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.18)
			mat.set_shader_parameter("albedo_color", Color(0.72, 0.72, 0.70, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.74)
			mat.set_shader_parameter("roughness_base", 0.85)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 0.74)
			mat.set_shader_parameter("macro_var_strength", 0.14)
			mat.set_shader_parameter("expansion_joint_strength", 0.45)
			mat.set_shader_parameter("slab_size", 4.5)
			mat.set_shader_parameter("wall_grime_strength", 0.48)
		"HangarPaintedCladding":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.28)
			mat.set_shader_parameter("albedo_color", Color(0.56, 0.65, 0.73, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.92)
			mat.set_shader_parameter("roughness_base", 0.38)
			mat.set_shader_parameter("metallic_base", 0.48)
			mat.set_shader_parameter("specular_base", 0.62)
			mat.set_shader_parameter("normal_strength", 0.72)
			mat.set_shader_parameter("macro_var_strength", 0.12)
			mat.set_shader_parameter("metal_wear_strength", 0.22)
			mat.set_shader_parameter("wall_grime_strength", 0.42)
		"HangarPaintedFrame":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.36)
			mat.set_shader_parameter("albedo_color", Color(0.32, 0.38, 0.44, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.88)
			mat.set_shader_parameter("roughness_base", 0.40)
			mat.set_shader_parameter("metallic_base", 0.62)
			mat.set_shader_parameter("specular_base", 0.58)
			mat.set_shader_parameter("normal_strength", 0.62)
			mat.set_shader_parameter("macro_var_strength", 0.10)
			mat.set_shader_parameter("metal_wear_strength", 0.20)
			mat.set_shader_parameter("wall_grime_strength", 0.30)
		"FuelTankPainted":
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("uv_scale", 0.24)
			mat.set_shader_parameter("albedo_color", Color(0.76, 0.77, 0.75, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.82)
			mat.set_shader_parameter("roughness_base", 0.42)
			mat.set_shader_parameter("metallic_base", 0.38)
			mat.set_shader_parameter("specular_base", 0.56)
			mat.set_shader_parameter("normal_strength", 0.58)
			mat.set_shader_parameter("macro_var_strength", 0.12)
			mat.set_shader_parameter("metal_wear_strength", 0.28)
			mat.set_shader_parameter("wall_grime_strength", 0.48)
		_:
			mat.set_shader_parameter("use_planar_xz", false)
			mat.set_shader_parameter("albedo_color", Color(0.72, 0.72, 0.70, 1.0))
			mat.set_shader_parameter("roughness_base", 0.85)

	_mat_cache[key] = mat
	return mat


static func _ensure_tire_skid_textures() -> void:
	if _skid_albedo_tex != null and _skid_orm_tex != null:
		return
	_ensure_tex_disk_cache()
	var w := 512
	var h := 256
	var expected := w * h * 4
	var c_alb: Variant = _tex_disk_cache.get("skid_alb", null)
	var c_orm: Variant = _tex_disk_cache.get("skid_orm", null)
	if c_alb is PackedByteArray and c_orm is PackedByteArray \
			and (c_alb as PackedByteArray).size() == expected and (c_orm as PackedByteArray).size() == expected:
		_skid_albedo_tex = ImageTexture.create_from_image(
				Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, c_alb as PackedByteArray))
		_skid_orm_tex = ImageTexture.create_from_image(
				Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, c_orm as PackedByteArray))
		return
	# Wheel track centers across V (24 m runway touchdown swath): dual main bogies + center nose wheel.
	var tracks: Array[Array] = [
		[0.31, 0.022, 0.82],
		[0.355, 0.024, 0.90],
		[0.40, 0.020, 0.65],
		[0.50, 0.015, 0.38], # nose gear (fainter)
		[0.60, 0.020, 0.65],
		[0.645, 0.024, 0.90],
		[0.69, 0.022, 0.82],
		[0.24, 0.018, 0.40], # wider crosswind drift touchdowns
		[0.76, 0.018, 0.40],
	]
	var inv_wm1 := 1.0 / float(w - 1)
	var inv_hm1 := 1.0 / float(h - 1)
	var num_tracks := tracks.size()
	var end_fade_arr := PackedFloat32Array()
	end_fade_arr.resize(w)
	var t_center := PackedFloat32Array()
	var t_tw := PackedFloat32Array()
	var t_wt := PackedFloat32Array()
	t_center.resize(num_tracks)
	t_tw.resize(num_tracks)
	t_wt.resize(num_tracks)
	var drift_table: Array[PackedFloat32Array] = []
	var start_table: Array[PackedFloat32Array] = []
	for ti in range(num_tracks):
		var tr: Array = tracks[ti]
		var tc := float(tr[0])
		t_center[ti] = tc
		t_tw[ti] = float(tr[1])
		t_wt[ti] = float(tr[2])
		var d_arr := PackedFloat32Array()
		var s_arr := PackedFloat32Array()
		d_arr.resize(w)
		s_arr.resize(w)
		for px in range(w):
			var u := float(px) * inv_wm1
			if ti == 0:
				end_fade_arr[px] = smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.84, 1.0, u))
			d_arr[px] = tc + (_vnoise2(u * 4.5 + tc * 19.0, tc * 7.3) - 0.5) * 0.036
			s_arr[px] = _vnoise2(tc * 23.0 + 2.1, u * 3.8) * 0.72
		drift_table.append(d_arr)
		start_table.append(s_arr)
	var alb_bytes := PackedByteArray()
	var orm_bytes := PackedByteArray()
	alb_bytes.resize(expected)
	orm_bytes.resize(expected)
	var off := 0
	for py in range(h):
		var v := float(py) * inv_hm1
		for px in range(w):
			var u := float(px) * inv_wm1
			var end_fade := end_fade_arr[px]
			var scrub := _vnoise2(u * 26.0 + 1.3, v * 10.0 + 5.1) * 0.55 + _vnoise2(u * 72.0, v * 48.0) * 0.45
			var scrub_42 := scrub * 0.42
			var streak_a := 0.0
			for ti in range(num_tracks):
				var tw := t_tw[ti]
				var dist := absf(v - drift_table[ti][px])
				if dist < tw * 1.35:
					var band := 1.0 - smoothstep(tw * 0.25, tw * 1.35, dist)
					var touch_burst := smoothstep(0.18, 0.82, start_table[ti][px] + scrub_42)
					streak_a = maxf(streak_a, band * t_wt[ti] * touch_burst)
			var a := clampf(streak_a * end_fade * 0.96, 0.0, 0.95)
			var c := lerpf(0.022, 0.055, 1.0 - scrub)
			var ab := clampi(int(a * 255.0), 0, 255)
			alb_bytes[off] = clampi(int(c * 255.0), 0, 255)
			alb_bytes[off + 1] = clampi(int(c * 0.99 * 255.0), 0, 255)
			alb_bytes[off + 2] = clampi(int(c * 0.97 * 255.0), 0, 255)
			alb_bytes[off + 3] = ab
			var rough_v := lerpf(0.82, 0.62, clampf(a * 1.15, 0.0, 1.0))
			orm_bytes[off] = 255
			orm_bytes[off + 1] = clampi(int(rough_v * 255.0), 0, 255)
			orm_bytes[off + 2] = 0
			orm_bytes[off + 3] = ab
			off += 4
	_tex_disk_cache["skid_alb"] = alb_bytes
	_tex_disk_cache["skid_orm"] = orm_bytes
	_save_tex_disk_cache()
	_skid_albedo_tex = ImageTexture.create_from_image(
			Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, alb_bytes))
	_skid_orm_tex = ImageTexture.create_from_image(
			Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, orm_bytes))


static func _ensure_oil_stain_textures() -> void:
	if _oil_albedo_tex != null and _oil_orm_tex != null:
		return
	_ensure_tex_disk_cache()
	var sz := 64 if _is_mobile_proc_tex() else 256
	var expected := sz * sz * 4
	var key_alb := "oil_alb_%d" % sz
	var key_orm := "oil_orm_%d" % sz
	var c_alb: Variant = _tex_disk_cache.get(key_alb, null)
	var c_orm: Variant = _tex_disk_cache.get(key_orm, null)
	if c_alb is PackedByteArray and c_orm is PackedByteArray \
			and (c_alb as PackedByteArray).size() == expected and (c_orm as PackedByteArray).size() == expected:
		_oil_albedo_tex = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_alb as PackedByteArray))
		_oil_orm_tex = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_orm as PackedByteArray))
		return
	var alb_bytes := PackedByteArray()
	var orm_bytes := PackedByteArray()
	alb_bytes.resize(expected)
	orm_bytes.resize(expected)
	var inv_sm1 := 1.0 / float(sz - 1)
	var off := 0
	for py in range(sz):
		var v := float(py) * inv_sm1
		var dv := (v - 0.5) * 2.0
		var dv2 := dv * dv
		for px in range(sz):
			var u := float(px) * inv_sm1
			var du := (u - 0.5) * 2.0
			var r := sqrt(du * du + dv2)
			var n1 := _vnoise2(u * 5.2 + 2.4, v * 5.2 + 8.1)
			var n2 := _vnoise2(u * 12.8 + 9.7, v * 12.8 + 1.9)
			var n3 := _vnoise2(u * 26.0 + 4.5, v * 26.0 + 6.3)
			var fbm := n1 * 0.52 + n2 * 0.30 + n3 * 0.18
			var lobe := 0.58 + (fbm - 0.5) * 0.55
			var outer := (1.0 - smoothstep(lobe - 0.24, lobe + 0.08, r)) * (1.0 - smoothstep(0.86, 1.0, r))
			var core := (1.0 - smoothstep(lobe * 0.22, lobe * 0.62, r)) * outer
			var a := clampf(outer * (0.68 + 0.42 * fbm), 0.0, 0.88)
			var ab := clampi(int(a * 255.0), 0, 255)
			alb_bytes[off] = clampi(int(lerpf(0.095, 0.022, core) * 255.0), 0, 255)
			alb_bytes[off + 1] = clampi(int(lerpf(0.082, 0.020, core) * 255.0), 0, 255)
			alb_bytes[off + 2] = clampi(int(lerpf(0.062, 0.024, core) * 255.0), 0, 255)
			alb_bytes[off + 3] = ab
			orm_bytes[off] = 255
			orm_bytes[off + 1] = clampi(int(lerpf(0.76, 0.14, core) * 255.0), 0, 255)
			orm_bytes[off + 2] = 12
			orm_bytes[off + 3] = ab
			off += 4
	_tex_disk_cache[key_alb] = alb_bytes
	_tex_disk_cache[key_orm] = orm_bytes
	_save_tex_disk_cache()
	_oil_albedo_tex = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, alb_bytes))
	_oil_orm_tex = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, orm_bytes))


static func _ensure_crack_patch_texture() -> void:
	if _crack_albedo_tex != null:
		return
	_ensure_tex_disk_cache()
	var sz := 64 if _is_mobile_proc_tex() else 256
	var expected := sz * sz * 4
	var key_crack := "crack_%d" % sz
	var c_crack: Variant = _tex_disk_cache.get(key_crack, null)
	if c_crack is PackedByteArray and (c_crack as PackedByteArray).size() == expected:
		_crack_albedo_tex = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_crack as PackedByteArray))
		return
	var bytes := PackedByteArray()
	bytes.resize(expected)
	var inv_sm1 := 1.0 / float(sz - 1)
	var off := 0
	for py in range(sz):
		var v := float(py) * inv_sm1
		var dv := (v - 0.5) * 2.0
		var dv2 := dv * dv
		for px in range(sz):
			var u := float(px) * inv_sm1
			var du := (u - 0.5) * 2.0
			var d := sqrt(du * du + dv2)
			var edge_fade := 1.0 - smoothstep(0.55, 0.96, d)
			var warp_x := (_vnoise2(u * 6.0 + 3.1, v * 6.0 + 7.4) - 0.5) * 0.16
			var warp_y := (_vnoise2(u * 6.0 + 11.2, v * 6.0 + 2.9) - 0.5) * 0.16
			var n_a := 1.0 - absf(_vnoise2((u + warp_x) * 4.5, (v + warp_y) * 4.5) * 2.0 - 1.0)
			var n_b := 1.0 - absf(_vnoise2((u - warp_y) * 9.0 + 5.7, (v + warp_x) * 9.0 + 1.3) * 2.0 - 1.0)
			var c_main := smoothstep(0.90, 0.985, n_a)
			var c_branch := smoothstep(0.92, 0.99, n_b) * 0.72
			var tar_halo := smoothstep(0.76, 0.96, n_a) * 0.22
			var a := clampf((maxf(c_main, c_branch) + tar_halo) * edge_fade, 0.0, 0.86)
			var shade := lerpf(0.08, 0.03, c_main)
			bytes[off] = clampi(int(shade * 255.0), 0, 255)
			bytes[off + 1] = clampi(int(shade * 0.98 * 255.0), 0, 255)
			bytes[off + 2] = clampi(int(shade * 0.95 * 255.0), 0, 255)
			bytes[off + 3] = clampi(int(a * 255.0), 0, 255)
			off += 4
	_tex_disk_cache[key_crack] = bytes
	_save_tex_disk_cache()
	_crack_albedo_tex = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes))


static func _compute_sun_ray_dir(sun: DirectionalLight3D) -> Vector3:
	var ray_dir := Vector3(0.76, -0.40, -0.51).normalized()
	if sun != null and is_instance_valid(sun):
		ray_dir = (-sun.global_transform.basis.z).normalized()
	if ray_dir.y > -0.14:
		ray_dir.y = -0.32
		ray_dir = ray_dir.normalized()
	return ray_dir


static func _basis_for_ray(ray_dir: Vector3) -> Basis:
	# CylinderMesh top (+Y, UV.y=0) sits at aperture; bottom (-Y, UV.y=1) points along ray_dir.
	var y_ax := -ray_dir.normalized()
	var ref := Vector3.FORWARD if absf(y_ax.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x_ax := y_ax.cross(ref).normalized()
	var z_ax := x_ax.cross(y_ax).normalized()
	return Basis(x_ax, y_ax, z_ax)


static func _ensure_god_ray_mats() -> void:
	if _god_ray_gate_mat == null:
		var m := ShaderMaterial.new()
		m.shader = LIGHT_SHAFT_SHADER
		m.set_shader_parameter("ray_color", Color(1.0, 0.89, 0.70, 1.0))
		m.set_shader_parameter("intensity", 0.25)
		m.set_shader_parameter("fresnel_power", 2.10)
		m.set_shader_parameter("depth_fade_distance", 2.6)
		m.set_shader_parameter("near_fade_start", 2.5)
		m.set_shader_parameter("near_fade_end", 7.5)
		m.set_shader_parameter("far_fade_start", 140.0)
		m.set_shader_parameter("far_fade_end", 210.0)
		m.set_shader_parameter("streak_strength", 0.32)
		m.set_shader_parameter("drift_speed", 0.06)
		_god_ray_gate_mat = m
	if _god_ray_window_mat == null:
		var mw := ShaderMaterial.new()
		mw.shader = LIGHT_SHAFT_SHADER
		mw.set_shader_parameter("ray_color", Color(1.0, 0.90, 0.72, 1.0))
		mw.set_shader_parameter("intensity", 0.22)
		mw.set_shader_parameter("fresnel_power", 2.15)
		mw.set_shader_parameter("depth_fade_distance", 2.4)
		mw.set_shader_parameter("near_fade_start", 2.0)
		mw.set_shader_parameter("near_fade_end", 6.5)
		mw.set_shader_parameter("far_fade_start", 130.0)
		mw.set_shader_parameter("far_fade_end", 195.0)
		mw.set_shader_parameter("streak_strength", 0.30)
		mw.set_shader_parameter("drift_speed", 0.06)
		_god_ray_window_mat = mw


static func _ensure_heat_haze_mat(sun: DirectionalLight3D) -> ShaderMaterial:
	if _heat_haze_mat == null:
		var m := ShaderMaterial.new()
		m.shader = HEAT_HAZE_SHADER
		m.set_shader_parameter("haze_color_cool", Color(0.72, 0.80, 0.89))
		m.set_shader_parameter("haze_color_warm", Color(0.95, 0.85, 0.70))
		m.set_shader_parameter("base_alpha", 0.24)
		m.set_shader_parameter("shimmer_strength", 0.22)
		m.set_shader_parameter("shimmer_speed", 0.85)
		_heat_haze_mat = m
	var to_sun := -_compute_sun_ray_dir(sun)
	_heat_haze_mat.set_shader_parameter("sun_dir", to_sun)
	return _heat_haze_mat


static func build_airport_aaa_pass(level_root: Node3D, sun: DirectionalLight3D,
		surface_fn: Callable, quality_level: int, eco_mode: bool) -> void:
	if level_root == null or not is_instance_valid(level_root):
		return
	var existing := level_root.get_node_or_null("AirportAaaVisuals")
	if existing != null:
		existing.queue_free()

	var root := Node3D.new()
	root.name = "AirportAaaVisuals"
	level_root.add_child(root)

	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	_build_runway_skid_decals(root, is_low)
	_build_oil_and_crack_decals(root, surface_fn, is_low)
	_build_god_rays(root, sun, surface_fn, is_low)
	_build_reflection_probes(root, surface_fn, is_low)
	_build_horizon_heat_haze(root, sun, is_low)


static func _build_runway_skid_decals(parent: Node3D, is_low: bool) -> void:
	var skids_root := Node3D.new()
	skids_root.name = "AirportRunwaySkidDecals"
	parent.add_child(skids_root)
	_ensure_tire_skid_textures()

	var rwy_ang := deg_to_rad(0.8)
	var specs: Array[Dictionary] = [
		# Runway 08 touchdown zone (west end)
		{"x": -855.0, "mix": 0.72, "w": 120.0, "d": 26.0, "hero": true},
		{"x": -775.0, "mix": 0.95, "w": 120.0, "d": 26.0, "hero": true},
		{"x": -715.0, "mix": 0.94, "w": 120.0, "d": 26.0, "hero": true},
		{"x": -645.0, "mix": 0.80, "w": 120.0, "d": 26.0, "hero": true},
		{"x": -565.0, "mix": 0.68, "w": 120.0, "d": 26.0, "hero": false},
		# Runway 26 touchdown zone (east end)
		{"x": 855.0,  "mix": 0.72, "w": 120.0, "d": 26.0, "hero": true},
		{"x": 775.0,  "mix": 0.95, "w": 120.0, "d": 26.0, "hero": true},
		{"x": 715.0,  "mix": 0.94, "w": 120.0, "d": 26.0, "hero": true},
		{"x": 645.0,  "mix": 0.80, "w": 120.0, "d": 26.0, "hero": true},
		{"x": 565.0,  "mix": 0.68, "w": 120.0, "d": 26.0, "hero": false},
	]
	var idx := 0
	for s in specs:
		var hero := bool(s["hero"])
		if is_low and not hero:
			idx += 1
			continue
		var rx := float(s["x"])
		var rz := -675.0 - rx * sin(rwy_ang)
		var d := Decal.new()
		d.name = "SkidDecal_%02d" % idx
		d.position = Vector3(rx, 0.14, rz)
		d.rotation.y = rwy_ang
		d.size = Vector3(float(s["w"]), 2.2, float(s["d"]))
		d.texture_albedo = _skid_albedo_tex
		d.texture_orm = _skid_orm_tex
		d.albedo_mix = float(s["mix"])
		d.upper_fade = 0.25
		d.lower_fade = 0.25
		d.normal_fade = 0.40
		d.distance_fade_enabled = true
		d.distance_fade_begin = 520.0
		d.distance_fade_length = 160.0
		d.cull_mask = 1
		d.set_meta("hero", hero)
		skids_root.add_child(d)
		idx += 1

	# 2 braking / turn-off skid decals along taxiway throat from runway to Apron K
	var taxi_skids: Array[Dictionary] = [
		{"x": 40.0, "z": -520.0, "yaw": PI * 0.5, "w": 62.0, "d": 14.0, "mix": 0.50, "hero": false},
		{"x": 16.0, "z": -340.0, "yaw": 1.32,     "w": 54.0, "d": 13.0, "mix": 0.46, "hero": false},
	]
	for ts in taxi_skids:
		var hero_t := bool(ts["hero"])
		if is_low and not hero_t:
			idx += 1
			continue
		var td := Decal.new()
		td.name = "SkidDecal_Taxi_%02d" % idx
		td.position = Vector3(float(ts["x"]), 0.30, float(ts["z"]))
		td.rotation.y = float(ts["yaw"])
		td.size = Vector3(float(ts["w"]), 2.2, float(ts["d"]))
		td.texture_albedo = _skid_albedo_tex
		td.texture_orm = _skid_orm_tex
		td.albedo_mix = float(ts["mix"])
		td.upper_fade = 0.25
		td.lower_fade = 0.25
		td.normal_fade = 0.40
		td.distance_fade_enabled = true
		td.distance_fade_begin = 380.0
		td.distance_fade_length = 110.0
		td.cull_mask = 1
		td.set_meta("hero", hero_t)
		skids_root.add_child(td)
		idx += 1


static func _build_oil_and_crack_decals(parent: Node3D, surface_fn: Callable, is_low: bool) -> void:
	var root := Node3D.new()
	root.name = "AirportOilAndCrackDecals"
	parent.add_child(root)
	_ensure_oil_stain_textures()
	_ensure_crack_patch_texture()

	var oil_idx := 0
	# Oil / hydraulic fluid stains inside every open hangar bay & right outside gates
	for h in HANGAR_SPECS:
		var hpos: Vector2 = h["pos"] as Vector2
		var yaw := float(h["yaw"])
		var sc := float(h["scale"])
		var hero := bool(h["hero"])
		var hb := Basis(Vector3.UP, yaw)
		var local_pts: Array[Array] = [
			[Vector3(-3.0 * sc, 0.0, 1.2 * sc), 9.6, 0.84, true],
			[Vector3(10.5 * sc, 0.0, -2.5 * sc), 7.4, 0.72, hero],
			[Vector3(-23.0 * sc, 0.0, 0.8 * sc), 8.2, 0.68, hero],
		]
		for lp in local_pts:
			var is_h := bool(lp[3])
			if is_low and not (hero and is_h):
				oil_idx += 1
				continue
			var wp := Vector3(hpos.x, 0.0, hpos.y) + hb * (lp[0] as Vector3)
			var sy := float(surface_fn.call(wp.x, wp.z)) if surface_fn.is_valid() else 0.35
			var sz := float(lp[1])
			var d := Decal.new()
			d.name = "OilStain_Hangar_%02d" % oil_idx
			d.position = Vector3(wp.x, sy + 0.02, wp.z)
			d.rotation.y = yaw + float(oil_idx) * 0.7
			d.size = Vector3(sz, 1.6, sz * 0.82)
			d.texture_albedo = _oil_albedo_tex
			d.texture_orm = _oil_orm_tex
			d.albedo_mix = float(lp[2])
			d.upper_fade = 0.25
			d.lower_fade = 0.25
			d.normal_fade = 0.45
			d.distance_fade_enabled = true
			d.distance_fade_begin = 260.0
			d.distance_fade_length = 70.0
			d.cull_mask = 1
			d.set_meta("hero", hero and is_h)
			root.add_child(d)
			oil_idx += 1

	# Apron K stands, fuel tanks & collapsed hangar oil spills
	for spec in APRON_OIL_SPOTS:
		var hero_o := bool(spec["hero"])
		if is_low and not hero_o:
			oil_idx += 1
			continue
		var ox := float(spec["x"])
		var oz := float(spec["z"])
		var oy := float(surface_fn.call(ox, oz)) if surface_fn.is_valid() else 0.35
		var osz := float(spec["sz"])
		var d2 := Decal.new()
		d2.name = "OilStain_Apron_%02d" % oil_idx
		d2.position = Vector3(ox, oy + 0.02, oz)
		d2.rotation.y = float(spec["yaw"])
		d2.size = Vector3(osz, 1.6, osz * 0.78)
		d2.texture_albedo = _oil_albedo_tex
		d2.texture_orm = _oil_orm_tex
		d2.albedo_mix = float(spec["mix"])
		d2.upper_fade = 0.25
		d2.lower_fade = 0.25
		d2.normal_fade = 0.45
		d2.distance_fade_enabled = true
		d2.distance_fade_begin = 260.0
		d2.distance_fade_length = 70.0
		d2.cull_mask = 1
		d2.set_meta("hero", hero_o)
		root.add_child(d2)
		oil_idx += 1

	# Concrete expansion crack / tar-sealed repair decals on hero Apron K zones
	var crack_idx := 0
	for cs in APRON_CRACK_SPOTS:
		var hero_c := bool(cs["hero"])
		if is_low and not hero_c:
			crack_idx += 1
			continue
		var cx := float(cs["x"])
		var cz := float(cs["z"])
		var cy := float(surface_fn.call(cx, cz)) if surface_fn.is_valid() else 0.35
		var dc := Decal.new()
		dc.name = "ApronCrack_%02d" % crack_idx
		dc.position = Vector3(cx, cy + 0.02, cz)
		dc.rotation.y = float(cs["yaw"])
		dc.size = Vector3(float(cs["sx"]), 1.6, float(cs["sz"]))
		dc.texture_albedo = _crack_albedo_tex
		dc.albedo_mix = float(cs["mix"])
		dc.upper_fade = 0.25
		dc.lower_fade = 0.25
		dc.normal_fade = 0.45
		dc.distance_fade_enabled = true
		dc.distance_fade_begin = 260.0
		dc.distance_fade_length = 70.0
		dc.cull_mask = 1
		dc.set_meta("hero", hero_c)
		root.add_child(dc)
		crack_idx += 1


static func _build_god_rays(parent: Node3D, sun: DirectionalLight3D,
		surface_fn: Callable, is_low: bool) -> void:
	var rays_root := Node3D.new()
	rays_root.name = "AirportGodRays"
	parent.add_child(rays_root)
	if OS.has_environment("QA_NO_GODRAY"):
		return
	_ensure_god_ray_mats()
	var ray_dir := _compute_sun_ray_dir(sun)
	var ray_basis := _basis_for_ray(ray_dir)
	var idx := 0

	var add_shaft := func(pos: Vector3, top_r: float, bot_r: float, length: float,
			kind: String, hero: bool, local_pos: Vector3, h_origin: Vector3,
			h_yaw: float, is_hangar: bool, h_scale: float) -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = top_r
		mesh.bottom_radius = bot_r
		mesh.height = length
		mesh.radial_segments = 12
		mesh.rings = 1
		mesh.cap_top = false
		mesh.cap_bottom = false

		var mi := MeshInstance3D.new()
		mi.name = "GodRay_%02d_%s" % [idx, kind]
		mi.mesh = mesh
		mi.material_override = _god_ray_gate_mat if kind == "gate" else _god_ray_window_mat
		mi.transform = Transform3D(ray_basis, pos + ray_dir * (length * 0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 195.0
		mi.visibility_range_end_margin = 25.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.visible = (not is_low) or hero
		mi.set_meta("aperture_pos", pos)
		mi.set_meta("beam_len", length)
		mi.set_meta("hero", hero)
		mi.set_meta("is_hangar", is_hangar)
		mi.set_meta("h_origin", h_origin)
		mi.set_meta("h_yaw", h_yaw)
		mi.set_meta("h_scale", h_scale)
		mi.set_meta("local_pos", local_pos)
		mi.set_meta("kind", kind)
		rays_root.add_child(mi)
		idx += 1

	for h in HANGAR_SPECS:
		var hpos: Vector2 = h["pos"] as Vector2
		var yaw := float(h["yaw"])
		var sc := float(h["scale"])
		var hero := bool(h["hero"])
		var surf_y := float(surface_fn.call(hpos.x, hpos.y)) if surface_fn.is_valid() else 0.35
		var h_origin := Vector3(hpos.x, surf_y, hpos.y)
		var hb := Basis(Vector3.UP, yaw)
		var local_ray := hb.inverse() * ray_dir
		var gate_sign := -1.0 if local_ray.x >= 0.0 else 1.0
		var wall_sign := 1.0 if local_ray.z <= 0.0 else -1.0

		# 3 wide tapered gate shafts streaming from the sun-facing open hangar lintel
		for lz in [-6.2, 0.0, 6.2]:
			var lpos := Vector3(gate_sign * (21.0 - 1.0) * sc, 6.0 * sc, float(lz) * sc)
			var wpos := h_origin + hb * lpos
			var len_g := clampf((6.0 * sc) / maxf(-ray_dir.y, 0.18), 10.0, 24.0)
			add_shaft.call(wpos, 2.2, 5.4, len_g, "gate", hero, lpos, h_origin, yaw, true, sc)

		# 2 clerestory shafts entering through the sun-facing side wall openings
		for lx in [-10.5, 10.5]:
			var w_lpos := Vector3(float(lx) * sc, 5.5 * sc, wall_sign * 12.6 * sc)
			var w_wpos := h_origin + hb * w_lpos
			var max_by_width := absf(22.0 * sc) / maxf(absf(local_ray.z), 0.25)
			var len_w := clampf(minf((5.5 * sc) / maxf(-ray_dir.y, 0.20), max_by_width), 7.0, 17.5)
			add_shaft.call(w_wpos, 1.3, 3.2, len_w, "clerestory", hero, w_lpos, h_origin, yaw, true, sc)

	# 3 roof-truss sun shafts inside the open skeleton of NewTerminal
	for tx in [12.0, 46.0, 80.0]:
		var tpos := Vector3(float(tx), 20.5, 76.0)
		var len_t := clampf(20.5 / maxf(-ray_dir.y, 0.22), 18.0, 32.0)
		add_shaft.call(tpos, 2.4, 6.2, len_t, "terminal", false, Vector3.ZERO, Vector3.ZERO, 0.0, false, 1.0)


const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")


static func _build_reflection_probes(parent: Node3D, surface_fn: Callable, is_low: bool) -> void:
	var probes_root := Node3D.new()
	probes_root.name = "AirportReflectionProbes"
	parent.add_child(probes_root)

	var p_apron := ReflectionProbe.new()
	p_apron.name = "AirportReflectionProbe_WetApron"
	p_apron.position = Vector3(-10.0, 14.0, -130.0)
	p_apron.size = Vector3(360.0, 42.0, 320.0)
	p_apron.intensity = 1.05
	p_apron.max_distance = 260.0
	p_apron.interior = false
	p_apron.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p_apron.update_mode = ReflectionProbe.UPDATE_ONCE
	p_apron.box_projection = true
	p_apron.enable_shadows = false
	p_apron.blend_distance = 14.0
	p_apron.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p_apron, true)
	probes_root.add_child(p_apron)

	var hw_y := float(surface_fn.call(-155.0, -135.0)) if surface_fn.is_valid() else 0.35
	var p_hw := ReflectionProbe.new()
	p_hw.name = "AirportReflectionProbe_HangarApronWest"
	p_hw.position = Vector3(-155.0, hw_y + 5.2, -135.0)
	p_hw.rotation.y = 0.15
	p_hw.size = Vector3(54.0, 14.0, 32.0)
	p_hw.intensity = 0.92
	p_hw.max_distance = 80.0
	p_hw.interior = false
	p_hw.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p_hw.ambient_color = Color(0.36, 0.44, 0.56, 1.0)
	p_hw.ambient_color_energy = 0.42
	p_hw.update_mode = ReflectionProbe.UPDATE_ONCE
	p_hw.box_projection = true
	p_hw.enable_shadows = false
	p_hw.blend_distance = 5.0
	p_hw.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p_hw, true)
	probes_root.add_child(p_hw)

	var ha_y := float(surface_fn.call(340.0, -185.0)) if surface_fn.is_valid() else 0.35
	var p_ha := ReflectionProbe.new()
	p_ha.name = "AirportReflectionProbe_HangarA"
	p_ha.position = Vector3(340.0, ha_y + 5.4, -185.0)
	p_ha.rotation.y = 0.35
	p_ha.size = Vector3(56.0, 14.5, 33.0)
	p_ha.intensity = 0.92
	p_ha.max_distance = 80.0
	p_ha.interior = false
	p_ha.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p_ha.ambient_color = Color(0.36, 0.44, 0.56, 1.0)
	p_ha.ambient_color_energy = 0.42
	p_ha.update_mode = ReflectionProbe.UPDATE_ONCE
	p_ha.box_projection = true
	p_ha.enable_shadows = false
	p_ha.blend_distance = 5.0
	p_ha.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p_ha, not is_low)
	probes_root.add_child(p_ha)


static func _build_horizon_heat_haze(parent: Node3D, sun: DirectionalLight3D, is_low: bool) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 1280.0
	cm.bottom_radius = 1280.0
	cm.height = 98.0
	cm.radial_segments = 48
	cm.rings = 2
	cm.cap_top = false
	cm.cap_bottom = false

	var mi := MeshInstance3D.new()
	mi.name = "AirportHorizonHeatHaze"
	mi.mesh = cm
	mi.position = Vector3(0.0, 42.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _ensure_heat_haze_mat(sun)
	mi.visible = not is_low
	parent.add_child(mi)


static func sync_to_sun_and_quality(level_root: Node3D, sun: DirectionalLight3D,
		quality_level: int, eco_mode: bool) -> void:
	if level_root == null or not is_instance_valid(level_root):
		return
	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	var ray_dir := _compute_sun_ray_dir(sun)
	var ray_basis := _basis_for_ray(ray_dir)

	var rays_root := level_root.find_child("AirportGodRays", true, false)
	if rays_root != null:
		for ch in rays_root.get_children():
			var mi := ch as MeshInstance3D
			if mi == null:
				continue
			if bool(mi.get_meta("is_hangar", false)):
				var h_origin: Vector3 = mi.get_meta("h_origin", Vector3.ZERO) as Vector3
				var h_yaw := float(mi.get_meta("h_yaw", 0.0))
				var h_sc := float(mi.get_meta("h_scale", 1.0))
				var lpos: Vector3 = mi.get_meta("local_pos", Vector3.ZERO) as Vector3
				var kind := String(mi.get_meta("kind", "gate"))
				var hb := Basis(Vector3.UP, h_yaw)
				var local_ray := hb.inverse() * ray_dir
				if kind == "gate":
					var gate_sign := -1.0 if local_ray.x >= 0.0 else 1.0
					lpos.x = gate_sign * (21.0 - 1.0) * h_sc
				elif kind == "clerestory":
					var wall_sign := 1.0 if local_ray.z <= 0.0 else -1.0
					lpos.z = wall_sign * 12.6 * h_sc
				var wpos := h_origin + hb * lpos
				var length := float(mi.get_meta("beam_len", 16.0))
				mi.transform = Transform3D(ray_basis, wpos + ray_dir * (length * 0.5))
				mi.set_meta("aperture_pos", wpos)
				mi.set_meta("local_pos", lpos)
			elif mi.has_meta("aperture_pos") and mi.has_meta("beam_len"):
				var pos: Vector3 = mi.get_meta("aperture_pos") as Vector3
				var length2 := float(mi.get_meta("beam_len"))
				mi.transform = Transform3D(ray_basis, pos + ray_dir * (length2 * 0.5))
			var hero := bool(mi.get_meta("hero", true))
			mi.visible = (not is_low) or hero

	for group_name in ["AirportRunwaySkidDecals", "AirportOilAndCrackDecals"]:
		var grp := level_root.find_child(group_name, true, false)
		if grp == null:
			continue
		for ch in grp.get_children():
			var d := ch as Decal
			if d != null:
				d.visible = (not is_low) or bool(d.get_meta("hero", true))

	var p_ha := level_root.find_child("AirportReflectionProbe_HangarA", true, false) as ReflectionProbe
	if p_ha != null:
		ReflectionProbeStaggerScript.sync_probe_visibility(p_ha, not is_low)

	var haze := level_root.find_child("AirportHorizonHeatHaze", true, false) as MeshInstance3D
	if haze != null:
		haze.visible = not is_low
		var hmat := haze.material_override as ShaderMaterial
		if hmat != null:
			hmat.set_shader_parameter("sun_dir", -ray_dir)


static func sync_rain_wetness(mats: Dictionary, rain_wetness: float) -> void:
	var w := clampf(rain_wetness, 0.0, 1.0)
	for k in ["ApronSlab", "Asphalt", "Concrete", "ConcreteLight", "ConcreteDark", "ConcreteSlab"]:
		var m := mats.get(k, null) as ShaderMaterial
		if m != null:
			m.set_shader_parameter("rain_wetness", w)
