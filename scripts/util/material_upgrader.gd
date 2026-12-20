class_name MaterialUpgrader
extends RefCounted

## Map-wide AAA PBR material upgrade pass.
##
## Walks every MeshInstance3D on a map and:
##   * classifies each material (concrete / brick / plaster / roof / metal /
##     painted_metal / rust / wood / asphalt / glass / crate / sandbag),
##   * attaches cached seamless PBR albedo / normal / ORM (AO+Roughness+Metallic)
##     textures from Assets/Textures/PBR/ when a flat placeholder material is found,
##   * keeps authored albedo textures & UVs intact while adding missing normal/ORM
##     micro-relief and anisotropic filtering,
##   * upgrades concrete/brick/plaster architecture onto arch_weathering.gdshader
##     with rain streaks, ground-contact grime, and winter snow dusting,
##   * caches every result per source material so batching stays single-draw.

const TEX_ROOT := "res://Assets/frontline/"
const HALL_ROOT := "res://Assets/frontline/industrial_hall/"
const PBR_ROOT := "res://Assets/Textures/PBR/"

const ARCH_WEATHER_SHADER := preload("res://shaders/arch_weathering.gdshader")
const ARCH_WEATHER_DOUBLE_SHADER := preload("res://shaders/arch_weathering_double.gdshader")

static var _cache: Dictionary = {}
static var _weather_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _detail_albedo_tex: Texture2D = null
static var _detail_normal_tex: Texture2D = null
static var _height_tex: Texture2D = null

## Cached seamless PBR texture families (Albedo + Normal + ORM).
const SETS := PBR_SETS
const PBR_SETS := {
	"concrete": {
		"pbr": "industrial_concrete",
		"uv": 0.24,
		"roughness": 0.90,
		"metallic": 0.0,
		"normal_scale": 0.95,
		"ao": 0.62,
	},
	"brick": {
		"pbr": "weathered_brick",
		"uv": 0.28,
		"roughness": 0.88,
		"metallic": 0.0,
		"normal_scale": 1.10,
		"ao": 0.68,
	},
	"plaster": {
		"pbr": "aged_plaster",
		"uv": 0.24,
		"roughness": 0.90,
		"metallic": 0.0,
		"normal_scale": 0.85,
		"ao": 0.58,
	},
	"roof": {
		"pbr": "corrugated_steel",
		"uv": 0.30,
		"roughness": 0.72,
		"metallic": 0.26,
		"normal_scale": 0.95,
		"ao": 0.60,
	},
	"metal": {
		"pbr": "corrugated_steel",
		"uv": 0.26,
		"roughness": 0.54,
		"metallic": 0.52,
		"normal_scale": 0.85,
		"ao": 0.58,
	},
	"painted_metal": {
		"pbr": "painted_metal_worn",
		"uv": 0.28,
		"roughness": 0.58,
		"metallic": 0.34,
		"normal_scale": 0.82,
		"ao": 0.56,
	},
	"rust": {
		"pbr": "painted_metal_worn",
		"uv": 0.30,
		"roughness": 0.82,
		"metallic": 0.22,
		"normal_scale": 1.05,
		"ao": 0.66,
	},
	"wood": {
		"pbr": "timber_planks",
		"uv": 0.36,
		"roughness": 0.84,
		"metallic": 0.0,
		"normal_scale": 0.95,
		"ao": 0.62,
	},
	"asphalt": {
		"pbr": "weathered_asphalt",
		"uv": 0.20,
		"roughness": 0.90,
		"metallic": 0.0,
		"normal_scale": 0.90,
		"ao": 0.58,
	},
	"hall_concrete": {
		"pbr": "industrial_concrete",
		"uv": 0.24,
		"roughness": 0.88,
		"metallic": 0.0,
		"normal_scale": 0.95,
		"ao": 0.62,
	},
	"hall_floor": {
		"pbr": "weathered_asphalt",
		"uv": 0.22,
		"roughness": 0.86,
		"metallic": 0.0,
		"normal_scale": 0.88,
		"ao": 0.58,
	},
	"hall_rust": {
		"pbr": "painted_metal_worn",
		"uv": 0.28,
		"roughness": 0.80,
		"metallic": 0.24,
		"normal_scale": 1.05,
		"ao": 0.66,
	},
}

const SKIP_WORDS := [
	"leaf", "leaves", "foliage", "tree", "trunk", "grass", "bush", "plant",
	"flower", "reed", "water", "ocean", "river", "soldier", "rifleman",
	"infantry", "drone", "propeller", "rotor", "hud", "ui", "sprite",
	"cloud", "sky", "muzzle", "tracer", "explosion", "smoke", "fire",
	"batchedprops", "batch", "weeds", "pebbles", "cropfield",
	"ground", "terrain", "landscape", "floor_plane", "sea",
]


static func _load_pbr_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		_tex_cache[path] = null
		return null
	var tex := ResourceLoader.load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


static func upgrade(root: Node3D, biome: String, quality: int = -1) -> void:
	if root == null:
		return
	if quality < 0:
		quality = QualityManager.get_active_level()
	var high := quality >= QualityManager.Level.MEDIUM
	var force_shared := quality == QualityManager.Level.LOW
	var upgraded := 0
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var names := String(mi.name).to_lower()
		var pnames := String(mi.get_parent().name).to_lower() if mi.get_parent() != null else ""
		var combined := names + " " + pnames
		if _skip_name(combined):
			continue
		var override := mi.material_override as StandardMaterial3D
		if override != null:
			if override.normal_enabled and override.albedo_texture != null and override.roughness_texture != null and not force_shared:
				continue
			var ov_cat := _classify(override, combined)
			if ov_cat != "":
				var ov_out := _get_cached_upgrade(override, ov_cat, high)
				if ov_out != null:
					mi.material_override = ov_out
					upgraded += 1
					continue
		var surfaces := mi.mesh.get_surface_count()
		for s in range(surfaces):
			var src: Material = mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if src == null or src is ShaderMaterial:
				continue
			var sm := src as StandardMaterial3D
			if sm == null:
				continue
			var cat := _classify(sm, combined)
			if cat == "":
				continue
			var out := _get_cached_upgrade(sm, cat, high)
			if out != null:
				mi.set_surface_override_material(s, out)
				upgraded += 1
	root.set_meta("gfx_material_upgrades", upgraded)


static func _get_cached_upgrade(sm: StandardMaterial3D, cat: String, high: bool) -> StandardMaterial3D:
	var tex_key := String(sm.albedo_texture.resource_path) if sm.albedo_texture != null else ""
	var nrm_key := "1" if (sm.normal_enabled and sm.normal_texture != null) else "0"
	var key := "%s|%s|%s|%s|%d|%d|%d|%.2f" % [cat, tex_key, nrm_key,
			sm.albedo_color.to_html(), int(high), int(sm.transparency),
			int(sm.emission_enabled), sm.metallic]
	var out: StandardMaterial3D = _cache.get(key, null)
	if out == null:
		out = _upgrade_one(sm, cat, high)
		_cache[key] = out
	return out


static func _skip_name(n: String) -> bool:
	for w in SKIP_WORDS:
		if n.contains(String(w)):
			return true
	return false


static func _classify(sm: StandardMaterial3D, names: String) -> String:
	if sm.emission_enabled or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		var rn_e := String(sm.resource_name).to_lower()
		if (rn_e + " " + names).contains("glass") or (rn_e + " " + names).contains("window"):
			return "glass"
		return ""
	var rn := String(sm.resource_name).to_lower() if sm.resource_name != "" else ""
	var key := rn + " " + names
	if key.contains("glass") or key.contains("window") or key.contains("glazing"):
		return "glass"
	if key.contains("rust") or key.contains("wreck") or key.contains("scrap") or key.contains("hedgehog"):
		return "rust"
	if key.contains("brick") or key.contains("chimney"):
		return "brick"
	if key.contains("plaster") or key.contains("stucco") or key.contains("cottage") or key.contains("house"):
		return "plaster"
	if key.contains("roof") or key.contains("tile") or key.contains("shingle") or key.contains("canopy"):
		return "roof"
	if key.contains("wood") or key.contains("timber") or key.contains("plank") or key.contains("crate") \
			or key.contains("pallet") or key.contains("fence") or key.contains("log") or key.contains("box"):
		return "wood"
	if key.contains("container") or key.contains("barrel") or key.contains("drum") or key.contains("generator") \
			or key.contains("transformer") or key.contains("crane") or key.contains("radar") \
			or key.contains("tank") or key.contains("silo") or key.contains("rig"):
		return "painted_metal"
	if key.contains("steel") or key.contains("metal") or key.contains("iron") or key.contains("pipe") \
			or key.contains("beam") or key.contains("girder") or key.contains("rail") \
			or key.contains("ladder") or key.contains("antenna") or key.contains("mast") or key.contains("pylon"):
		return "metal"
	if key.contains("asphalt") or key.contains("road") or key.contains("runway") or key.contains("apron") \
			or key.contains("tarmac") or key.contains("tire") or key.contains("tyre"):
		return "asphalt"
	if key.contains("concrete") or key.contains("cement") or key.contains("wall") \
			or key.contains("facade") or key.contains("block") or key.contains("floor") \
			or key.contains("building") or key.contains("tower") or key.contains("office") \
			or key.contains("bunker") or key.contains("barrier") or key.contains("jersey") \
			or key.contains("sandbag") or key.contains("rubble") or key.contains("bridge") \
			or key.contains("hangar") or key.contains("pillar") or key.contains("checkpoint"):
		return "concrete"
	# Only apply heuristic PBR fallback to genuinely untextured flat props
	if sm.albedo_texture == null and not sm.vertex_color_use_as_albedo:
		if sm.metallic >= 0.35:
			return "metal" if sm.albedo_color.s < 0.22 else "painted_metal"
		if sm.albedo_color.r > sm.albedo_color.g * 1.18 and sm.albedo_color.g > sm.albedo_color.b * 1.15 \
				and sm.albedo_color.v < 0.70 and sm.roughness >= 0.72:
			return "wood"
		if sm.albedo_color.s < 0.16 and sm.albedo_color.v <= 0.38:
			return "asphalt"
		return "concrete"
	return "" 


static func _upgrade_one(src: StandardMaterial3D, cat: String, high: bool) -> StandardMaterial3D:
	var out: StandardMaterial3D = src.duplicate() as StandardMaterial3D
	if cat == "glass":
		out.roughness = minf(out.roughness, 0.10)
		out.metallic = 0.18
		out.metallic_specular = 0.78
		return out

	var conf: Dictionary = PBR_SETS.get(cat, PBR_SETS["concrete"])
	var pbr_name := String(conf.get("pbr", "industrial_concrete"))
	var is_metal := cat in ["metal", "painted_metal", "rust", "hall_rust", "roof"]

	out.metallic = maxf(out.metallic, float(conf.get("metallic", 0.0)))
	out.metallic = clampf(out.metallic, 0.0, 0.88 if is_metal else 0.08)
	out.metallic_specular = 0.62 if is_metal else 0.38
	out.roughness = clampf(float(conf.get("roughness", 0.84)), 0.24 if is_metal else 0.42, 0.96)
	out.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	out.detail_enabled = false

	if not high:
		return out

	var has_authored_albedo := out.albedo_texture != null
	var has_authored_normal := out.normal_enabled and out.normal_texture != null
	var has_authored_rough := out.roughness_texture != null

	var alb_tex := _load_pbr_tex(PBR_ROOT + pbr_name + "_albedo.png")
	var nrm_tex := _load_pbr_tex(PBR_ROOT + pbr_name + "_normal.png")
	var orm_tex := _load_pbr_tex(PBR_ROOT + pbr_name + "_orm.png")

	# For flat/untextured props, attach full PBR albedo + triplanar world UVs
	# while preserving the prop's authored albedo tint.
	if not has_authored_albedo and alb_tex != null:
		out.albedo_texture = alb_tex
		var uv_s := float(conf.get("uv", 0.26))
		out.uv1_triplanar = true
		out.uv1_world_triplanar = true
		out.uv1_scale = Vector3(uv_s, uv_s, uv_s)
		# Gently lift dark tints so PBR albedo texture detail stays crisp
		out.albedo_color = out.albedo_color.lerp(Color(1.0, 1.0, 1.0, out.albedo_color.a), 0.24)

	# Preserve authored UV-mapped GLB textures cleanly (only tune anisotropy/roughness; never slap mismatched normals onto UV atlases)
	if has_authored_albedo:
		return out

	# Supply normal map micro-relief on untextured props
	if not has_authored_normal and nrm_tex != null:
		out.normal_enabled = true
		out.normal_texture = nrm_tex
		out.normal_scale = float(conf.get("normal_scale", 0.90))

	# Always supply ORM (AO in R, Roughness in G, Metallic in B) when missing
	if not has_authored_rough and orm_tex != null:
		out.roughness_texture = orm_tex
		out.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if not out.ao_enabled:
			out.ao_enabled = true
			out.ao_texture = orm_tex
			out.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			out.ao_light_affect = float(conf.get("ao", 0.60))
		if is_metal and out.metallic_texture == null:
			out.metallic_texture = orm_tex
			out.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE

	return out


static func clear_caches() -> void:
	_cache.clear()
	_weather_cache.clear()
	_tex_cache.clear()
	_detail_albedo_tex = null
	_detail_normal_tex = null
	_height_tex = null


static func _detail_albedo() -> Texture2D:
	if _detail_albedo_tex != null:
		return _detail_albedo_tex
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.22
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.72, 0.72, 1.0))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	_detail_albedo_tex = tex
	return tex


static func _detail_normal() -> Texture2D:
	if _detail_normal_tex != null:
		return _detail_normal_tex
	var p := PBR_ROOT + "industrial_concrete_normal.png"
	if ResourceLoader.exists(p):
		_detail_normal_tex = load(p) as Texture2D
	return _detail_normal_tex


static func _height_texture() -> Texture2D:
	if _height_tex != null:
		return _height_tex
	var p := "res://Assets/textures/terrain/dirt_albedo.png"
	if ResourceLoader.exists(p):
		_height_tex = load(p) as Texture2D
	return _height_tex


## Post-batching architectural weathering pass: swaps concrete, brick and
## plaster StandardMaterial3D surfaces onto arch_weathering.gdshader with
## rain streaks, bottom ~1.65 m grime/dampness, procedural micro-relief, and
## optional winter snow dusting without breaking static batching.
static func apply_arch_weathering(root: Node3D, map_name: String,
		height_tex: Texture2D = null, half_extent: float = 192.0,
		flat_ground_y: float = 0.0, enable_grime: bool = true) -> int:
	if root == null:
		return 0
	var count := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if mi.get_meta("no_batch", false):
			continue
		var names := String(mi.name).to_lower()
		var pnames := String(mi.get_parent().name).to_lower() if mi.get_parent() != null else ""
		var combined_names := names + " " + pnames
		if _skip_arch_node(combined_names):
			continue
		var mat_override := mi.material_override
		if mat_override is StandardMaterial3D:
			var sm_ov := mat_override as StandardMaterial3D
			var cat_ov := _classify_arch(sm_ov, combined_names)
			if cat_ov != "":
				var wmat_ov := _get_weather_mat(sm_ov, cat_ov, map_name, height_tex,
						half_extent, flat_ground_y, enable_grime)
				if wmat_ov != null:
					mi.material_override = wmat_ov
					count += 1
					continue
		for s in range(mi.mesh.get_surface_count()):
			var src: Material = mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var sm := src as StandardMaterial3D
			if sm == null:
				continue
			var cat := _classify_arch(sm, combined_names)
			if cat == "":
				continue
			var wmat := _get_weather_mat(sm, cat, map_name, height_tex,
					half_extent, flat_ground_y, enable_grime)
			if wmat != null:
				mi.set_surface_override_material(s, wmat)
				count += 1
	root.set_meta("gfx_arch_weathering", count)
	return count


static func _skip_arch_node(names: String) -> bool:
	for w in ["terrain", "horizon", "mountain", "water", "river", "road",
			"crater", "contactshadow", "tree", "leaf", "leaves", "grass",
			"reed", "scrub", "bush", "weed", "tuft", "flower", "rubble",
			"pebble", "debris", "crop", "soldier", "infantry", "drone",
			"rotor", "vehicle", "tank", "apc", "truck", "smoke", "fire",
			"cloud", "sky", "beacon", "ring", "gate", "target",
			"train", "loco", "boxcar", "gondola", "rail"]:
		if names.contains(String(w)):
			return true
	return false


static func _classify_arch(sm: StandardMaterial3D, node_names: String) -> String:
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled:
		return ""
	if sm.metallic > 0.15 or sm.roughness < 0.62:
		return ""
	var tex_p := sm.albedo_texture.resource_path.to_lower() if sm.albedo_texture != null else ""
	var rn := String(sm.resource_name).to_lower()
	var key := tex_p + " " + rn + " " + node_names
	for reject in ["grass", "dirt", "mud", "sand", "asphalt", "road", "roof",
			"tile", "shingle", "wood", "timber", "steel", "metal", "iron",
			"rust", "moss", "glass", "window", "glazing", "floor", "car",
			"truck", "crate", "barrel", "tyre", "tire"]:
		if key.contains(String(reject)):
			return ""
	if tex_p.contains("brick") or rn.contains("brick"):
		return "brick"
	if tex_p.contains("plaster") or tex_p.contains("stucco") or rn.contains("plaster"):
		return "plaster"
	if tex_p.contains("concrete") or tex_p.contains("wall") or tex_p.contains("cement"):
		return "concrete"
	for kw in ["concrete", "cement", "brick", "plaster", "stucco", "facade",
			"wall", "bld", "building", "hall", "hangar", "bunker", "bridge",
			"pillar", "tower", "office", "block", "factory", "annex",
			"station", "terminal", "platform", "silo", "revetment"]:
		if (rn + " " + node_names).contains(String(kw)):
			return "concrete"
	return ""


static func _get_weather_mat(sm: StandardMaterial3D, cat: String, map_name: String,
		height_tex: Texture2D, half_extent: float, flat_ground_y: float,
		enable_grime: bool) -> ShaderMaterial:
	var key := "%d|%s|%s|%d|%.1f" % [sm.get_instance_id(), map_name, cat,
			1 if enable_grime else 0, flat_ground_y]
	if _weather_cache.has(key):
		return _weather_cache[key]
	var sh := ARCH_WEATHER_DOUBLE_SHADER if sm.cull_mode == BaseMaterial3D.CULL_DISABLED \
			else ARCH_WEATHER_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("albedo_color", sm.albedo_color)
	mat.set_shader_parameter("has_albedo_tex", sm.albedo_texture != null)
	if sm.albedo_texture != null:
		mat.set_shader_parameter("albedo_tex", sm.albedo_texture)
	var has_norm := sm.normal_enabled and sm.normal_texture != null
	if not has_norm:
		var fallback_nrm := _load_pbr_tex(PBR_ROOT + ("weathered_brick" if cat == "brick" else ("aged_plaster" if cat == "plaster" else "industrial_concrete")) + "_normal.png")
		if fallback_nrm != null:
			mat.set_shader_parameter("has_normal_tex", true)
			mat.set_shader_parameter("normal_tex", fallback_nrm)
			mat.set_shader_parameter("normal_strength", 0.95)
		else:
			mat.set_shader_parameter("has_normal_tex", false)
	else:
		mat.set_shader_parameter("has_normal_tex", true)
		mat.set_shader_parameter("normal_tex", sm.normal_texture)
		mat.set_shader_parameter("normal_strength", maxf(sm.normal_scale, 0.95))
	var has_rough := sm.roughness_texture != null
	mat.set_shader_parameter("has_rough_tex", has_rough)
	if has_rough:
		mat.set_shader_parameter("rough_tex", sm.roughness_texture)
	var has_ao := sm.ao_enabled and sm.ao_texture != null
	mat.set_shader_parameter("has_ao_tex", has_ao)
	if has_ao:
		mat.set_shader_parameter("ao_tex", sm.ao_texture)
		mat.set_shader_parameter("ao_strength", clampf(sm.ao_light_affect, 0.45, 0.85))
	mat.set_shader_parameter("use_triplanar", sm.uv1_triplanar or sm.uv1_world_triplanar)
	mat.set_shader_parameter("use_vertex_color", sm.vertex_color_use_as_albedo)
	mat.set_shader_parameter("uv_scale", maxf(sm.uv1_scale.x, 0.01))
	mat.set_shader_parameter("roughness_base", clampf(sm.roughness, 0.25, 0.98))
	mat.set_shader_parameter("metallic_base", clampf(sm.metallic, 0.0, 0.25))
	mat.set_shader_parameter("specular_base", clampf(sm.metallic_specular, 0.15, 0.65))
	mat.set_shader_parameter("use_heightmap", height_tex != null)
	if height_tex != null:
		mat.set_shader_parameter("terrain_height_tex", height_tex)
	mat.set_shader_parameter("terrain_half_extent", half_extent)
	mat.set_shader_parameter("flat_ground_y", flat_ground_y)
	mat.set_shader_parameter("grime_height", 1.65)

	var grime_col := Color(0.20, 0.18, 0.14)
	var grime_str := 0.48 if cat != "plaster" else 0.40
	var var_str := 0.15 if cat != "plaster" else 0.12
	var streak_str := 0.24
	var snow_amt := 0.0
	match map_name:
		"steppe":
			grime_col = Color(0.30, 0.25, 0.17)
			grime_str = 0.46
			snow_amt = 0.22
		"wetlands":
			grime_col = Color(0.14, 0.17, 0.12)
			grime_str = 0.56
			streak_str = 0.28
		"industrial":
			grime_col = Color(0.14, 0.14, 0.13)
			grime_str = 0.52
			streak_str = 0.30
			snow_amt = 0.18
		"promzona_plavni":
			grime_col = Color(0.14, 0.15, 0.11)
			grime_str = 0.62
			streak_str = 0.34
			snow_amt = 0.0
			mat.set_shader_parameter("grime_height", 2.1)
			mat.set_shader_parameter("rust_streak_strength", 0.68)
			mat.set_shader_parameter("damp_stain_strength", 0.62)
		"ruins", "winter":
			grime_col = Color(0.16, 0.16, 0.17)
			grime_str = 0.50
			streak_str = 0.28
			snow_amt = 0.26
		"airport":
			grime_col = Color(0.22, 0.22, 0.21)
			grime_str = 0.38
			snow_amt = 0.16
		"city", "course":
			grime_col = Color(0.24, 0.23, 0.21)
			grime_str = 0.38
			var_str = 0.11
	if not enable_grime:
		grime_str = 0.0
	mat.set_shader_parameter("grime_color", Vector3(grime_col.r, grime_col.g, grime_col.b))
	mat.set_shader_parameter("grime_strength", grime_str)
	mat.set_shader_parameter("micro_var_strength", var_str)
	mat.set_shader_parameter("streak_strength", streak_str)
	mat.set_shader_parameter("snow_amount", snow_amt)
	_weather_cache[key] = mat
	return mat
