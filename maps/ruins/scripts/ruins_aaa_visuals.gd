class_name RuinsAaaVisuals
extends RefCounted
## Phase 2.1 AAA Mobile Visual Pass helper for Ruins (iOS Metal, 60 FPS).
## - Authored-UV weathering materials with lower 1.2 m ground dirt gradient
##   and muted saturation to avoid oversaturated orange brick under AgX.
## - Additive depth-faded God Rays streaming through verified broken roof tears
##   and wall openings (zero extra VRAM textures).
## - Procedural window lintel soot Decals above verified openings.
## - Pooled MultiMesh brick/rebar rubble clusters hugging building wall bases.
## - 2-3 UPDATE_ONCE box-projected ReflectionProbes for wet puddles & metal.
## - Subtle muted cinematic AgX LUT curve.

const LIGHT_SHAFT_SHADER := preload("res://shaders/light_shaft_additive.gdshader")
const WALL_WEATHER_SHADER := preload("res://shaders/ruins_wall_weathering.gdshader")
const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")

## Verified broken roof holes, skylight tears, and window/gate openings in FPV_Ruins_Map.glb.
const GOD_RAY_APERTURES: Array[Dictionary] = [
	# Hall #1 broken roof tears
	{"pos": Vector3(-111.0, 16.0, 35.5), "top_r": 1.8, "bot_r": 4.6, "max_len": 24.0, "kind": "roof", "hero": true},
	{"pos": Vector3(-101.5, 16.0, 36.0), "top_r": 1.9, "bot_r": 4.8, "max_len": 24.0, "kind": "roof", "hero": true},
	{"pos": Vector3(-109.5, 14.5, 26.5), "top_r": 1.2, "bot_r": 3.2, "max_len": 21.0, "kind": "roof", "hero": true},
	{"pos": Vector3(-90.0, 14.5, 26.0), "top_r": 1.1, "bot_r": 3.0, "max_len": 21.0, "kind": "roof", "hero": false},
	{"pos": Vector3(-129.0, 13.5, 27.0), "top_r": 1.5, "bot_r": 3.8, "max_len": 20.0, "kind": "roof", "hero": false},
	{"pos": Vector3(-74.0, 13.8, 45.0), "top_r": 1.4, "bot_r": 3.6, "max_len": 20.0, "kind": "roof", "hero": true},
	{"pos": Vector3(-73.5, 9.2, 40.0), "top_r": 1.0, "bot_r": 2.6, "max_len": 16.0, "kind": "window", "hero": true},
	# Hall #3 broken roof & north gate
	{"pos": Vector3(-54.5, 14.2, -11.5), "top_r": 1.3, "bot_r": 3.4, "max_len": 20.0, "kind": "roof", "hero": true},
	{"pos": Vector3(-44.0, 13.0, -5.0), "top_r": 1.1, "bot_r": 2.8, "max_len": 18.0, "kind": "roof", "hero": false},
	{"pos": Vector3(-55.0, 8.0, -17.0), "top_r": 1.0, "bot_r": 2.5, "max_len": 15.0, "kind": "window", "hero": false},
	# Hall #2 broken roof skylights
	{"pos": Vector3(-134.0, 13.8, -64.0), "top_r": 1.5, "bot_r": 3.9, "max_len": 21.0, "kind": "roof", "hero": false},
	{"pos": Vector3(-118.0, 13.5, -57.0), "top_r": 1.4, "bot_r": 3.6, "max_len": 20.0, "kind": "roof", "hero": false},
	# 54 m corrugated pipe tunnel skylight tear
	{"pos": Vector3(196.5, 11.2, -135.8), "top_r": 1.2, "bot_r": 3.0, "max_len": 16.0, "kind": "roof", "hero": true},
	# Ruin #52 foreground breach & Ruin #54 breach
	{"pos": Vector3(-91.0, 10.2, 86.5), "top_r": 1.2, "bot_r": 3.2, "max_len": 16.5, "kind": "window", "hero": true},
	{"pos": Vector3(114.0, 10.8, -11.0), "top_r": 1.2, "bot_r": 3.2, "max_len": 17.0, "kind": "window", "hero": false},
]

## Verified real window lintel positions from FPV_Ruins_Map.glb wall scan.
const SOOT_DECALS: Array[Dictionary] = [
	# Hall #1 South Wall (z = 56.0, outward +Z)
	{"x": -127.0, "y_top": 7.5, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.7, "h": 2.3, "hero": true},
	{"x": -121.0, "y_top": 7.5, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.6, "h": 2.1, "hero": true},
	{"x": -115.0, "y_top": 7.0, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 4.4, "h": 2.8, "hero": true},
	{"x": -97.0, "y_top": 7.5, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.7, "h": 2.4, "hero": true},
	{"x": -79.0, "y_top": 8.0, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.8, "h": 2.3, "hero": true},
	{"x": -89.5, "y_top": 12.5, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 4.2, "h": 1.8, "hero": false},
	{"x": -78.0, "y_top": 12.5, "z": 56.0, "n": Vector3(0.0, 0.0, 1.0), "w": 3.6, "h": 1.8, "hero": false},
	# Hall #1 North Wall (z = 24.0, outward -Z)
	{"x": -121.0, "y_top": 7.5, "z": 24.0, "n": Vector3(0.0, 0.0, -1.0), "w": 2.7, "h": 2.2, "hero": false},
	{"x": -105.0, "y_top": 7.5, "z": 24.0, "n": Vector3(0.0, 0.0, -1.0), "w": 2.8, "h": 2.3, "hero": false},
	{"x": -89.0, "y_top": 7.5, "z": 24.0, "n": Vector3(0.0, 0.0, -1.0), "w": 2.7, "h": 2.1, "hero": false},
	# Hall #3 South Wall (z = 2.0, outward +Z)
	{"x": -66.0, "y_top": 7.5, "z": 2.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.6, "h": 2.3, "hero": true},
	{"x": -48.0, "y_top": 7.5, "z": 2.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.6, "h": 2.2, "hero": true},
	{"x": -54.5, "y_top": 11.5, "z": 2.0, "n": Vector3(0.0, 0.0, 1.0), "w": 4.5, "h": 1.9, "hero": false},
	{"x": -46.0, "y_top": 11.5, "z": 2.0, "n": Vector3(0.0, 0.0, 1.0), "w": 3.4, "h": 1.8, "hero": false},
	# Ruin #52 South Wall (z = 96.0, outward +Z)
	{"x": -100.0, "y_top": 6.0, "z": 96.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.6, "h": 2.1, "hero": true},
	{"x": -93.0, "y_top": 9.0, "z": 96.0, "n": Vector3(0.0, 0.0, 1.0), "w": 2.5, "h": 1.9, "hero": true},
	# Apt #1 South Wall (z = 52.0, outward +Z)
	{"x": 49.5, "y_top": 5.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 1.8, "h": 1.7, "hero": true},
	{"x": 58.5, "y_top": 12.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 4.6, "h": 2.4, "hero": true},
	{"x": 64.5, "y_top": 3.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 4.5, "h": 2.2, "hero": true},
	{"x": 73.5, "y_top": 8.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 1.9, "h": 1.8, "hero": false},
	{"x": 82.5, "y_top": 5.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 1.9, "h": 1.7, "hero": false},
	{"x": 94.5, "y_top": 11.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 1.9, "h": 1.8, "hero": false},
	{"x": 103.5, "y_top": 8.5, "z": 52.0, "n": Vector3(0.0, 0.0, 1.0), "w": 1.9, "h": 1.7, "hero": false},
	# Apt #1 North Wall (z = 38.5, outward -Z)
	{"x": 55.5, "y_top": 8.5, "z": 38.5, "n": Vector3(0.0, 0.0, -1.0), "w": 1.9, "h": 1.7, "hero": false},
	{"x": 70.5, "y_top": 11.5, "z": 38.5, "n": Vector3(0.0, 0.0, -1.0), "w": 1.9, "h": 1.8, "hero": false},
	{"x": 88.5, "y_top": 5.5, "z": 38.5, "n": Vector3(0.0, 0.0, -1.0), "w": 1.9, "h": 1.7, "hero": false},
	# Apt #3 South Wall (z = -86.5, outward +Z)
	{"x": 79.5, "y_top": 5.5, "z": -86.5, "n": Vector3(0.0, 0.0, 1.0), "w": 2.0, "h": 1.8, "hero": true},
	{"x": 79.5, "y_top": 11.5, "z": -86.5, "n": Vector3(0.0, 0.0, 1.0), "w": 2.0, "h": 1.8, "hero": false},
]

## Exterior wall perimeters (x0, z0, x1, z1) of hero buildings for rubble skirt placement.
const RUBBLE_PERIMETERS: Array[Array] = [
	[-137.4, 24.0, -70.0, 56.5],   # Hall #1
	[-156.8, -81.1, -103.2, -42.6], # Hall #2
	[-70.0, -18.5, -39.6, 2.5],    # Hall #3
	[-108.7, 76.0, -76.2, 97.3],   # Ruin #52
	[120.8, 46.1, 149.9, 63.6],    # Ruin #51
	[95.1, -22.7, 127.9, -1.1],    # Ruin #54
	[-165.5, -39.8, -134.2, -16.2], # Ruin #55
	[162.0, -103.3, 193.9, -78.1], # Ruin #56
	[-57.1, -154.3, -33.9, -136.8], # Ruin #57
	[46.0, 38.2, 114.3, 52.8],     # Apt #1
	[115.5, -82.0, 174.5, -48.0],  # Apt #2
	[31.9, -113.7, 86.9, -86.3],   # Apt #3
	[-181.8, -2.7, -148.2, 23.6],  # Warehouse #4
	[161.8, 33.7, 198.2, 58.0],    # Warehouse #5
]

static var _wall_mat_cache: Dictionary = {}
static var _soot_tex: ImageTexture = null
static var _brick_mesh: ArrayMesh = null
static var _rebar_mesh: ArrayMesh = null
static var _brick_mat: StandardMaterial3D = null
static var _rebar_mat: StandardMaterial3D = null
static var _god_ray_mat: ShaderMaterial = null
static var _god_ray_window_mat: ShaderMaterial = null
static var _agx_lut: GradientTexture1D = null
static var _white_1x1_tex: ImageTexture = null


static func clear_static_caches() -> void:
	_wall_mat_cache.clear()
	_soot_tex = null
	_brick_mesh = null
	_rebar_mesh = null
	_brick_mat = null
	_rebar_mat = null
	_god_ray_mat = null
	_god_ray_window_mat = null
	_agx_lut = null
	_white_1x1_tex = null


static func get_white_1x1_tex() -> ImageTexture:
	if _white_1x1_tex != null:
		return _white_1x1_tex
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_1x1_tex = ImageTexture.create_from_image(img)
	return _white_1x1_tex


static func get_cinematic_agx_lut() -> GradientTexture1D:
	if _agx_lut != null:
		return _agx_lut
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.50, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.012, 0.016, 0.024, 1.0),
		Color(0.165, 0.174, 0.192, 1.0),
		Color(0.495, 0.495, 0.495, 1.0),
		Color(0.835, 0.818, 0.790, 1.0),
		Color(0.990, 0.975, 0.950, 1.0),
	])
	var tex := GradientTexture1D.new()
	tex.width = 256
	tex.gradient = grad
	_agx_lut = tex
	return _agx_lut


static func make_wall_weathering_material(mname: String, diff_tex: Texture2D,
		nor_tex: Texture2D, rough_tex: Texture2D, qlevel: int) -> ShaderMaterial:
	var key := "%s|%d" % [mname, qlevel]
	if _wall_mat_cache.has(key):
		return _wall_mat_cache[key] as ShaderMaterial

	var mat := ShaderMaterial.new()
	mat.resource_name = "RuinsWeather_" + mname
	mat.shader = WALL_WEATHER_SHADER

	var use_diff := diff_tex != null
	mat.set_shader_parameter("has_albedo_tex", use_diff)
	if use_diff:
		mat.set_shader_parameter("albedo_tex", diff_tex)

	var use_nor := nor_tex != null
	mat.set_shader_parameter("has_normal_tex", use_nor)
	if use_nor:
		mat.set_shader_parameter("normal_tex", nor_tex)

	var use_rough := rough_tex != null and qlevel > 0
	mat.set_shader_parameter("has_rough_tex", use_rough)
	if use_rough:
		mat.set_shader_parameter("rough_tex", rough_tex)

	mat.set_shader_parameter("use_vertex_color", true)
	mat.set_shader_parameter("flat_ground_y", 0.0)
	mat.set_shader_parameter("grime_color", Color(0.22, 0.19, 0.16))

	match mname:
		"brick":
			mat.set_shader_parameter("albedo_color", Color(1.06, 0.96, 0.90, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.64)
			mat.set_shader_parameter("roughness_base", 0.90)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 1.05)
			mat.set_shader_parameter("grime_height", 1.22)
			mat.set_shader_parameter("grime_strength", 0.68)
			mat.set_shader_parameter("grime_color", Color(0.22, 0.19, 0.16))
			mat.set_shader_parameter("streak_strength", 0.22)
			mat.set_shader_parameter("macro_var_strength", 0.14)
		"concrete":
			mat.set_shader_parameter("albedo_color", Color(0.92, 0.93, 0.94, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.82)
			mat.set_shader_parameter("roughness_base", 0.91)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.15)
			mat.set_shader_parameter("normal_strength", 0.90)
			mat.set_shader_parameter("grime_height", 1.20)
			mat.set_shader_parameter("grime_strength", 0.62)
			mat.set_shader_parameter("grime_color", Color(0.21, 0.19, 0.16))
			mat.set_shader_parameter("streak_strength", 0.22)
			mat.set_shader_parameter("macro_var_strength", 0.12)
		"concrete2":
			mat.set_shader_parameter("albedo_color", Color(1.36, 1.32, 1.26, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.78)
			mat.set_shader_parameter("roughness_base", 0.91)
			mat.set_shader_parameter("metallic_base", 0.0)
			mat.set_shader_parameter("specular_base", 0.14)
			mat.set_shader_parameter("normal_strength", 1.05)
			mat.set_shader_parameter("grime_height", 1.25)
			mat.set_shader_parameter("grime_strength", 0.54)
			mat.set_shader_parameter("grime_color", Color(0.24, 0.22, 0.19))
			mat.set_shader_parameter("streak_strength", 0.22)
			mat.set_shader_parameter("macro_var_strength", 0.15)
		"roof":
			mat.set_shader_parameter("albedo_color", Color(0.94, 0.90, 0.88, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.66)
			mat.set_shader_parameter("roughness_base", 0.80)
			mat.set_shader_parameter("metallic_base", 0.22)
			mat.set_shader_parameter("specular_base", 0.24)
			mat.set_shader_parameter("normal_strength", 1.05)
			mat.set_shader_parameter("grime_height", 0.60)
			mat.set_shader_parameter("grime_strength", 0.0)
			mat.set_shader_parameter("streak_strength", 0.18)
			mat.set_shader_parameter("macro_var_strength", 0.14)
		_:
			mat.set_shader_parameter("albedo_color", Color(0.84, 0.84, 0.84, 1.0))
			mat.set_shader_parameter("saturation_scale", 0.80)
			mat.set_shader_parameter("grime_height", 1.20)
			mat.set_shader_parameter("grime_strength", 0.55)

	_wall_mat_cache[key] = mat
	return mat


static func _compute_sun_ray_dir(sun: DirectionalLight3D) -> Vector3:
	var ray_dir := Vector3(-0.812, -0.284, 0.508).normalized()
	if sun != null and is_instance_valid(sun):
		ray_dir = (-sun.global_transform.basis.z).normalized()
	if ray_dir.y > -0.10:
		ray_dir.y = -0.28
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
	if _god_ray_mat == null:
		var m := ShaderMaterial.new()
		m.shader = LIGHT_SHAFT_SHADER
		m.set_shader_parameter("ray_color", Color(1.0, 0.80, 0.50, 1.0))
		m.set_shader_parameter("intensity", 0.115)
		m.set_shader_parameter("fresnel_power", 2.15)
		m.set_shader_parameter("depth_fade_distance", 4.8)
		m.set_shader_parameter("near_fade_start", 2.0)
		m.set_shader_parameter("near_fade_end", 6.5)
		m.set_shader_parameter("far_fade_start", 82.0)
		m.set_shader_parameter("far_fade_end", 132.0)
		m.set_shader_parameter("streak_strength", 0.34)
		m.set_shader_parameter("drift_speed", 0.08)
		_god_ray_mat = m
	if _god_ray_window_mat == null:
		var mw := ShaderMaterial.new()
		mw.shader = LIGHT_SHAFT_SHADER
		mw.set_shader_parameter("ray_color", Color(1.0, 0.82, 0.54, 1.0))
		mw.set_shader_parameter("intensity", 0.09)
		mw.set_shader_parameter("fresnel_power", 2.25)
		mw.set_shader_parameter("depth_fade_distance", 4.0)
		mw.set_shader_parameter("near_fade_start", 2.0)
		mw.set_shader_parameter("near_fade_end", 6.0)
		mw.set_shader_parameter("far_fade_start", 78.0)
		mw.set_shader_parameter("far_fade_end", 122.0)
		mw.set_shader_parameter("streak_strength", 0.30)
		mw.set_shader_parameter("drift_speed", 0.07)
		_god_ray_window_mat = mw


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


static func _ensure_soot_texture() -> ImageTexture:
	if _soot_tex != null:
		return _soot_tex
	var sz := 256
	var expected_len := sz * sz * 4
	var cache_path := "user://cache/ruins_soot_256_v1.raw"
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	if use_cache and FileAccess.file_exists(cache_path):
		var rf := FileAccess.open(cache_path, FileAccess.READ)
		if rf != null:
			var magic := rf.get_buffer(4).get_string_from_ascii()
			if magic == "RSOT":
				var raw := rf.get_buffer(expected_len)
				rf.close()
				if raw.size() == expected_len:
					var cimg := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, raw)
					_soot_tex = ImageTexture.create_from_image(cimg)
					return _soot_tex
			else:
				rf.close()

	var bytes := PackedByteArray()
	bytes.resize(expected_len)
	var inv_sz := 1.0 / float(sz - 1)
	var idx := 0
	for py in range(sz):
		var v := float(py) * inv_sz # 0 = top, 1 = window lintel bottom
		var h_from_lintel := 1.0 - v
		var lintel_edge := smoothstep(0.0, 0.07, h_from_lintel)
		var top_clamp := 1.0 - smoothstep(0.82, 1.0, h_from_lintel)
		var base_half_w := lerpf(0.92, 0.26, clampf(h_from_lintel * 1.05, 0.0, 1.0))
		for px in range(sz):
			var u := float(px) * inv_sz
			var cx := absf(u - 0.5) * 2.0 # 0 center, 1 side edge
			var n1 := _vnoise2(u * 6.5 + 1.7, v * 5.0 + 3.1)
			var n2 := _vnoise2(u * 14.0 + 9.2, v * 11.0 + 5.7)
			var n3 := _vnoise2(u * 26.0 + 4.3, v * 18.0 + 8.4)
			var fbm := n1 * 0.52 + n2 * 0.30 + n3 * 0.18

			# 3-4 licking smoke/flame tongues rising upward from the lintel
			var tongue := 0.5 + 0.5 * sin((u - 0.5) * 21.0 + (n1 - 0.5) * 2.8)
			var tongue2 := 0.5 + 0.5 * sin((u - 0.34) * 14.0 - (n2 - 0.5) * 1.9)
			var reach := 0.44 + 0.42 * tongue * 0.7 + 0.30 * tongue2 * 0.3 + (fbm - 0.5) * 0.24
			var half_w := base_half_w + (n1 - 0.5) * 0.18

			var side_mask := 1.0 - smoothstep(maxf(0.18, half_w - 0.28), maxf(0.28, half_w + 0.06), cx)
			var vert_mask := 1.0 - smoothstep(maxf(0.15, reach - 0.36), minf(0.98, reach), h_from_lintel)
			var side_clamp := 1.0 - smoothstep(0.84, 1.0, cx)

			var a := side_mask * vert_mask * lintel_edge * side_clamp * top_clamp
			a = clampf(a * (0.76 + 0.40 * fbm) * 0.88, 0.0, 0.86)
			# Dark charcoal core right above lintel fading to warm ash-grey higher up
			var ash := clampf(h_from_lintel * 0.9 + (1.0 - a) * 0.25, 0.0, 1.0)
			bytes[idx] = clampi(int(roundf(lerpf(0.038, 0.125, ash) * 255.0)), 0, 255)
			bytes[idx + 1] = clampi(int(roundf(lerpf(0.036, 0.115, ash) * 255.0)), 0, 255)
			bytes[idx + 2] = clampi(int(roundf(lerpf(0.033, 0.105, ash) * 255.0)), 0, 255)
			bytes[idx + 3] = clampi(int(roundf(a * 255.0)), 0, 255)
			idx += 4
	if use_cache:
		DirAccess.make_dir_recursive_absolute("user://cache")
		var wf := FileAccess.open(cache_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("RSOT".to_ascii_buffer())
			wf.store_buffer(bytes)
			wf.close()
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	_soot_tex = ImageTexture.create_from_image(img)
	return _soot_tex


static func _add_box_to_st(st: SurfaceTool, xf: Transform3D, half: Vector3, col: Color) -> void:
	var corners: Array[Vector3] = [
		Vector3(-half.x, -half.y, -half.z),
		Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, half.y, -half.z),
		Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, -half.y, half.z),
		Vector3(half.x, -half.y, half.z),
		Vector3(half.x, half.y, half.z),
		Vector3(-half.x, half.y, half.z),
	]
	for i in range(corners.size()):
		corners[i] = xf * corners[i]
	var faces: Array[Array] = [
		[4, 5, 6, 7], # +Z
		[1, 0, 3, 2], # -Z
		[5, 1, 2, 6], # +X
		[0, 4, 7, 3], # -X
		[7, 6, 2, 3], # +Y
		[0, 1, 5, 4], # -Y
	]
	var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
	for f in faces:
		var v0: Vector3 = corners[int(f[0])]
		var v1: Vector3 = corners[int(f[1])]
		var v2: Vector3 = corners[int(f[2])]
		var v3: Vector3 = corners[int(f[3])]
		var n := (v1 - v0).cross(v2 - v0).normalized()
		st.set_color(col)
		st.set_normal(n); st.set_uv(uvs[0]); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(uvs[1]); st.add_vertex(v1)
		st.set_normal(n); st.set_uv(uvs[2]); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(uvs[0]); st.add_vertex(v0)
		st.set_normal(n); st.set_uv(uvs[2]); st.add_vertex(v2)
		st.set_normal(n); st.set_uv(uvs[3]); st.add_vertex(v3)


static func _get_brick_rubble_mesh(tex_getter: Callable) -> ArrayMesh:
	if _brick_mesh != null:
		return _brick_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Cluster of 3 broken bricks/concrete chunks in one draw call (36 tris).
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(0.06, 0.25, -0.05)), Vector3(0.0, 0.09, 0.0)),
			Vector3(0.26, 0.09, 0.14), Color(1.0, 0.96, 0.94))
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(-0.14, 1.15, 0.18)), Vector3(0.22, 0.07, 0.16)),
			Vector3(0.18, 0.07, 0.12), Color(0.86, 0.84, 0.82))
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(0.22, -0.78, 0.12)), Vector3(-0.18, 0.11, -0.11)),
			Vector3(0.14, 0.11, 0.13), Color(0.76, 0.74, 0.72))
	var mesh := st.commit()
	if _brick_mat == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "RuinsBrickRubble"
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.72, 0.68, 0.65, 1.0)
		m.roughness = 0.94
		m.metallic = 0.0
		m.metallic_specular = 0.14
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if tex_getter.is_valid():
			var diff_t: Variant = tex_getter.call("red_bricks_04", "diff")
			if diff_t is Texture2D:
				m.albedo_texture = diff_t as Texture2D
			var nor_t: Variant = tex_getter.call("red_bricks_04", "nor")
			if nor_t is Texture2D:
				m.normal_enabled = true
				m.normal_texture = nor_t as Texture2D
				m.normal_scale = 0.95
		_brick_mat = m
	mesh.surface_set_material(0, _brick_mat)
	_brick_mesh = mesh
	return _brick_mesh


static func _get_rebar_rubble_mesh(tex_getter: Callable) -> ArrayMesh:
	if _rebar_mesh != null:
		return _rebar_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Small spalled concrete block base + 3 bent rusted rebar rods protruding outward.
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(0.05, 0.4, -0.06)), Vector3(0.0, 0.10, 0.0)),
			Vector3(0.32, 0.11, 0.22), Color(0.70, 0.69, 0.67))
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(0.38, 0.25, 0.55)), Vector3(0.28, 0.26, 0.06)),
			Vector3(0.46, 0.018, 0.018), Color(0.48, 0.30, 0.22))
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(-0.32, 1.4, -0.45)), Vector3(-0.18, 0.24, 0.22)),
			Vector3(0.42, 0.016, 0.016), Color(0.44, 0.27, 0.20))
	_add_box_to_st(st, Transform3D(Basis.from_euler(Vector3(0.18, -0.85, 0.62)), Vector3(0.06, 0.30, -0.24)),
			Vector3(0.38, 0.015, 0.015), Color(0.50, 0.32, 0.24))
	var mesh := st.commit()
	if _rebar_mat == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "RuinsRebarRubble"
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(0.56, 0.48, 0.44, 1.0)
		m.metallic = 0.42
		m.roughness = 0.78
		m.metallic_specular = 0.30
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if tex_getter.is_valid():
			var diff_t: Variant = tex_getter.call("rust_coarse_01", "diff")
			if diff_t is Texture2D:
				m.albedo_texture = diff_t as Texture2D
			var nor_t: Variant = tex_getter.call("rust_coarse_01", "nor")
			if nor_t is Texture2D:
				m.normal_enabled = true
				m.normal_texture = nor_t as Texture2D
				m.normal_scale = 0.90
		_rebar_mat = m
	mesh.surface_set_material(0, _rebar_mat)
	_rebar_mesh = mesh
	return _rebar_mesh


static func _orient_wall_decal(outward_normal: Vector3) -> Basis:
	# Decal projects along -Y; setting local +Y = outward normal projects onto wall face cleanly.
	var n := outward_normal.normalized()
	var down := Vector3.DOWN
	var right := n.cross(down).normalized()
	return Basis(right, n, down)


static func build_ruins_aaa_pass(map_root: Node3D, sun: DirectionalLight3D,
		ground_fn: Callable, clear_fn: Callable, quality_level: int,
		eco_mode: bool, tex_getter: Callable, map_scale: float = 2.0) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var existing := map_root.get_node_or_null("RuinsAaaVisuals")
	if existing != null:
		existing.queue_free()

	var root := Node3D.new()
	root.name = "RuinsAaaVisuals"
	map_root.add_child(root)

	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	_build_god_rays(root, sun, is_low, map_scale)
	_build_window_soot_decals(root, is_low, map_scale)
	_build_rubble_pool(root, ground_fn, clear_fn, is_low, tex_getter, map_scale)
	_build_reflection_probes(root, is_low, map_scale)


static func _build_god_rays(parent: Node3D, sun: DirectionalLight3D, is_low: bool, map_scale: float = 2.0) -> void:
	var rays_root := Node3D.new()
	rays_root.name = "RuinsGodRays"
	parent.add_child(rays_root)
	if OS.has_environment("QA_NO_GODRAY"):
		return
	_ensure_god_ray_mats()
	var ray_dir := _compute_sun_ray_dir(sun)
	var basis := _basis_for_ray(ray_dir)
	var idx := 0
	for spec in GOD_RAY_APERTURES:
		var hero := bool(spec["hero"])
		var pos: Vector3 = (spec["pos"] as Vector3) * map_scale
		var top_r := float(spec["top_r"]) * map_scale
		var bot_r := float(spec["bot_r"]) * map_scale
		var max_len := float(spec["max_len"]) * map_scale
		var kind := String(spec["kind"])

		var length := clampf(pos.y / maxf(-ray_dir.y, 0.12), 8.0 * map_scale, max_len)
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
		mi.material_override = _god_ray_mat if kind == "roof" else _god_ray_window_mat
		mi.transform = Transform3D(basis, pos + ray_dir * (length * 0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 145.0 * map_scale
		mi.visibility_range_end_margin = 22.0 * map_scale
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.visible = (not is_low) or hero
		mi.set_meta("aperture_pos", pos)
		mi.set_meta("beam_len", length)
		mi.set_meta("hero", hero)
		rays_root.add_child(mi)
		idx += 1


static func _build_window_soot_decals(parent: Node3D, is_low: bool, map_scale: float = 2.0) -> void:
	var decals_root := Node3D.new()
	decals_root.name = "RuinsWindowSootDecals"
	parent.add_child(decals_root)
	var soot_tex := _ensure_soot_texture()
	var idx := 0
	for spec in SOOT_DECALS:
		var hero := bool(spec["hero"])
		if is_low and not hero:
			idx += 1
			continue
		var wx := float(spec["x"]) * map_scale
		var y_top := float(spec["y_top"]) * map_scale
		var wz := float(spec["z"]) * map_scale
		var n: Vector3 = spec["n"] as Vector3
		var w := float(spec["w"]) * map_scale
		var h := float(spec["h"]) * map_scale

		var d := Decal.new()
		d.name = "SootDecal_%02d" % idx
		d.transform = Transform3D(_orient_wall_decal(n), Vector3(wx, y_top + h * 0.44, wz))
		d.size = Vector3(w, 1.8 * map_scale, h)
		d.texture_albedo = soot_tex
		d.albedo_mix = 0.88
		d.upper_fade = 0.20
		d.lower_fade = 0.20
		d.normal_fade = 0.45
		d.distance_fade_enabled = true
		d.distance_fade_begin = 115.0 * map_scale
		d.distance_fade_length = 35.0 * map_scale
		d.cull_mask = 1
		d.set_meta("hero", hero)
		decals_root.add_child(d)
		idx += 1


static func _build_rubble_pool(parent: Node3D, ground_fn: Callable,
		clear_fn: Callable, is_low: bool, tex_getter: Callable, map_scale: float = 2.0) -> void:
	var rubble_root := Node3D.new()
	rubble_root.name = "RuinsRubblePool"
	parent.add_child(rubble_root)

	var brick_static := 180 if is_low else 420
	var brick_dyn := 32 if is_low else 64
	var rebar_static := 48 if is_low else 110
	var rebar_dyn := 8 if is_low else 16
	var vis_end := (105.0 if is_low else 155.0) * map_scale

	var brick_xfs: Array[Transform3D] = []
	var brick_cols: Array[Color] = []
	var rebar_xfs: Array[Transform3D] = []
	var palette: Array[Color] = [
		Color(0.68, 0.56, 0.50, 1.0),
		Color(0.62, 0.62, 0.60, 1.0),
		Color(0.42, 0.40, 0.39, 1.0),
		Color(0.58, 0.50, 0.46, 1.0),
	]

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026021

	var tries := 0
	while brick_xfs.size() < brick_static and tries < brick_static * 10:
		tries += 1
		var p: Array = RUBBLE_PERIMETERS[rng.randi_range(0, RUBBLE_PERIMETERS.size() - 1)]
		var x0 := float(p[0]) * map_scale
		var z0 := float(p[1]) * map_scale
		var x1 := float(p[2]) * map_scale
		var z1 := float(p[3]) * map_scale
		var side := rng.randi_range(0, 3)
		var off := rng.randf_range(0.35, 3.2) * map_scale
		var px := 0.0
		var pz := 0.0
		match side:
			0:
				px = rng.randf_range(x0, x1)
				pz = z0 - off
			1:
				px = rng.randf_range(x0, x1)
				pz = z1 + off
			2:
				px = x0 - off
				pz = rng.randf_range(z0, z1)
			_:
				px = x1 + off
				pz = rng.randf_range(z0, z1)
		if clear_fn.is_valid() and not bool(clear_fn.call(px, pz)):
			continue
		var gy := float(ground_fn.call(px, pz)) if ground_fn.is_valid() else 0.0
		var sc := rng.randf_range(0.75, 1.85) * 1.25
		var sy := sc * rng.randf_range(0.70, 1.25)
		var yaw := rng.randf_range(0.0, TAU)
		var xf := Transform3D(
			Basis(Vector3.UP, yaw).scaled(Vector3(sc, sy, sc)),
			Vector3(px, gy - 0.02, pz)
		)
		brick_xfs.append(xf)
		brick_cols.append(palette[rng.randi_range(0, palette.size() - 1)])

	var rtries := 0
	while rebar_xfs.size() < rebar_static and rtries < rebar_static * 10:
		rtries += 1
		var rp: Array = RUBBLE_PERIMETERS[rng.randi_range(0, RUBBLE_PERIMETERS.size() - 1)]
		var rx0 := float(rp[0]) * map_scale
		var rz0 := float(rp[1]) * map_scale
		var rx1 := float(rp[2]) * map_scale
		var rz1 := float(rp[3]) * map_scale
		var rside := rng.randi_range(0, 3)
		var roff := rng.randf_range(0.45, 2.8) * map_scale
		var rpx := 0.0
		var rpz := 0.0
		match rside:
			0:
				rpx = rng.randf_range(rx0, rx1)
				rpz = rz0 - roff
			1:
				rpx = rng.randf_range(rx0, rx1)
				rpz = rz1 + roff
			2:
				rpx = rx0 - roff
				rpz = rng.randf_range(rz0, rz1)
			_:
				rpx = rx1 + roff
				rpz = rng.randf_range(rz0, rz1)
		if clear_fn.is_valid() and not bool(clear_fn.call(rpx, rpz)):
			continue
		var rgy := float(ground_fn.call(rpx, rpz)) if ground_fn.is_valid() else 0.0
		var rsc := rng.randf_range(0.85, 1.60) * 1.25
		var ryaw := rng.randf_range(0.0, TAU)
		rebar_xfs.append(Transform3D(
			Basis(Vector3.UP, ryaw).scaled(Vector3(rsc, rsc, rsc)),
			Vector3(rpx, rgy - 0.02, rpz)
		))

	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))

	# Bricks MultiMesh with dynamic pooled tail
	var b_mm := MultiMesh.new()
	b_mm.transform_format = MultiMesh.TRANSFORM_3D
	b_mm.use_colors = true
	b_mm.mesh = _get_brick_rubble_mesh(tex_getter)
	b_mm.instance_count = brick_xfs.size() + brick_dyn
	for i in range(brick_xfs.size()):
		b_mm.set_instance_transform(i, brick_xfs[i])
		b_mm.set_instance_color(i, brick_cols[i])
	for i in range(brick_xfs.size(), b_mm.instance_count):
		b_mm.set_instance_transform(i, hidden_xf)
		b_mm.set_instance_color(i, palette[0])

	var b_mmi := MultiMeshInstance3D.new()
	b_mmi.name = "RuinsRubbleBricks_MM"
	b_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	b_mmi.multimesh = b_mm
	b_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b_mmi.visibility_range_end = vis_end
	b_mmi.visibility_range_end_margin = 25.0
	b_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	b_mmi.set_meta("keep_visibility_range", true)
	b_mmi.set_meta("rubble_pool_start", brick_xfs.size())
	b_mmi.set_meta("rubble_pool_cursor", brick_xfs.size())
	b_mmi.set_meta("rubble_pool_cap", b_mm.instance_count)
	rubble_root.add_child(b_mmi)

	# Rebar MultiMesh with dynamic pooled tail
	var r_mm := MultiMesh.new()
	r_mm.transform_format = MultiMesh.TRANSFORM_3D
	r_mm.mesh = _get_rebar_rubble_mesh(tex_getter)
	r_mm.instance_count = rebar_xfs.size() + rebar_dyn
	for i in range(rebar_xfs.size()):
		r_mm.set_instance_transform(i, rebar_xfs[i])
	for i in range(rebar_xfs.size(), r_mm.instance_count):
		r_mm.set_instance_transform(i, hidden_xf)

	var r_mmi := MultiMeshInstance3D.new()
	r_mmi.name = "RuinsRubbleRebar_MM"
	r_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	r_mmi.multimesh = r_mm
	r_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r_mmi.visibility_range_end = vis_end
	r_mmi.visibility_range_end_margin = 25.0
	r_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	r_mmi.set_meta("keep_visibility_range", true)
	r_mmi.set_meta("rubble_pool_start", rebar_xfs.size())
	r_mmi.set_meta("rubble_pool_cursor", rebar_xfs.size())
	r_mmi.set_meta("rubble_pool_cap", r_mm.instance_count)
	rubble_root.add_child(r_mmi)


static func spawn_pooled_rubble_burst(map_root: Node3D, world_pos: Vector3,
		count: int = 4, spread: float = 2.4) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var b_mmi := map_root.find_child("RuinsRubbleBricks_MM", true, false) as MultiMeshInstance3D
	if b_mmi == null or b_mmi.multimesh == null:
		return
	var mm := b_mmi.multimesh
	var start_idx := int(b_mmi.get_meta("rubble_pool_start", mm.instance_count))
	var cap_idx := int(b_mmi.get_meta("rubble_pool_cap", mm.instance_count))
	if start_idx >= cap_idx:
		return
	var cursor := int(b_mmi.get_meta("rubble_pool_cursor", start_idx))
	var span := cap_idx - start_idx
	for i in range(count):
		var ang := randf() * TAU
		var dist := randf() * spread
		var sc := randf_range(0.75, 1.45)
		var xf := Transform3D(
			Basis(Vector3.UP, randf() * TAU).scaled(Vector3(sc, sc * randf_range(0.75, 1.15), sc)),
			Vector3(world_pos.x + cos(ang) * dist, world_pos.y - 0.02, world_pos.z + sin(ang) * dist)
		)
		mm.set_instance_transform(cursor, xf)
		cursor = start_idx + ((cursor - start_idx + 1) % span)
	b_mmi.set_meta("rubble_pool_cursor", cursor)


static func _build_reflection_probes(parent: Node3D, is_low: bool, map_scale: float = 2.0) -> void:
	var probes_root := Node3D.new()
	probes_root.name = "RuinsReflectionProbes"
	parent.add_child(probes_root)

	var p1 := ReflectionProbe.new()
	p1.name = "RuinsReflectionProbe_Courtyard"
	p1.position = Vector3(-18.0, 9.0, 52.0) * map_scale
	p1.size = Vector3(135.0, 32.0, 125.0) * map_scale
	p1.intensity = 1.05
	p1.max_distance = 180.0 * map_scale
	p1.interior = false
	p1.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p1.update_mode = ReflectionProbe.UPDATE_ONCE
	p1.box_projection = true
	p1.enable_shadows = false
	p1.blend_distance = 8.0 * map_scale
	p1.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p1, true)
	probes_root.add_child(p1)

	var p2 := ReflectionProbe.new()
	p2.name = "RuinsReflectionProbe_NorthAvenue"
	p2.position = Vector3(48.0, 11.0, -34.0) * map_scale
	p2.size = Vector3(145.0, 36.0, 130.0) * map_scale
	p2.intensity = 1.05
	p2.max_distance = 180.0 * map_scale
	p2.interior = false
	p2.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p2.update_mode = ReflectionProbe.UPDATE_ONCE
	p2.box_projection = true
	p2.enable_shadows = false
	p2.blend_distance = 8.0 * map_scale
	p2.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p2, true)
	probes_root.add_child(p2)

	var p3 := ReflectionProbe.new()
	p3.name = "RuinsReflectionProbe_Hall1Interior"
	p3.position = Vector3(-104.0, 9.0, 40.0) * map_scale
	p3.size = Vector3(76.0, 26.0, 46.0) * map_scale
	p3.intensity = 0.85
	p3.max_distance = 90.0 * map_scale
	p3.interior = false
	p3.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p3.ambient_color = Color(0.32, 0.40, 0.52, 1.0)
	p3.ambient_color_energy = 0.40
	p3.update_mode = ReflectionProbe.UPDATE_ONCE
	p3.box_projection = true
	p3.enable_shadows = false
	p3.blend_distance = 8.0 * map_scale
	p3.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p3, not is_low)
	probes_root.add_child(p3)


static func sync_to_sun_and_quality(map_root: Node3D, sun: DirectionalLight3D,
		quality_level: int, eco_mode: bool) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	var low_wall := is_low or QualityManager.pc_profile() == "performance" \
			or (QualityManager.is_mobile_renderer() and quality_level <= QualityManager.Level.MEDIUM)
	for wm in _wall_mat_cache.values():
		if wm is ShaderMaterial:
			(wm as ShaderMaterial).set_shader_parameter("low_cost_mode", low_wall)
	var rays_root := map_root.find_child("RuinsGodRays", true, false)
	if rays_root != null:
		var ray_dir := _compute_sun_ray_dir(sun)
		var basis := _basis_for_ray(ray_dir)
		for ch in rays_root.get_children():
			var mi := ch as MeshInstance3D
			if mi == null:
				continue
			if mi.has_meta("aperture_pos") and mi.has_meta("beam_len"):
				var pos: Vector3 = mi.get_meta("aperture_pos") as Vector3
				var length: float = float(mi.get_meta("beam_len"))
				mi.transform = Transform3D(basis, pos + ray_dir * (length * 0.5))
			var hero := bool(mi.get_meta("hero", true))
			mi.visible = (not is_low) or hero

	var decals_root := map_root.find_child("RuinsWindowSootDecals", true, false)
	if decals_root != null:
		for ch in decals_root.get_children():
			var d := ch as Decal
			if d != null:
				var d_hero := bool(d.get_meta("hero", true))
				d.visible = (not is_low) or d_hero

	var p3 := map_root.find_child("RuinsReflectionProbe_Hall1Interior", true, false) as ReflectionProbe
	if p3 != null:
		ReflectionProbeStaggerScript.sync_probe_visibility(p3, not is_low)
