class_name PromzonaAaaVisuals
extends RefCounted
## Phase 2.3 AAA Mobile Visual Pass helper for Promzona / Plavni (iOS Metal, 60 FPS).
## - Rich Fresnel river/marsh water shader with warm morning horizon sheen.
## - Subtle drifting morning ground mist ribbons over canal & Plavni lowlands (0 textures).
## - Dense batched shoreline reeds + dry sedge/steppe grass MultiMeshes with wind + rotor downwash.
## - Weathered industrial concrete slabs (expansion joints, damp puddles, rust runoff streaks).
## - Procedural PBR rust-streak & damp-stain Decals on HallYardSlab, bridge piers, and walls.
## - 2 UPDATE_ONCE box-projected ReflectionProbes (river canal + industrial yard).
## - Crisp sunlit Ukrainian Dnipro morning AgX LUT curve.

const RIVER_WATER_SHADER := preload("res://shaders/promzona_river_water.gdshader")
const GROUND_MIST_SHADER := preload("res://shaders/promzona_ground_mist.gdshader")
const INDUSTRIAL_SLAB_SHADER := preload("res://shaders/promzona_industrial_slab.gdshader")
const GRASS_WIND_SHADER := preload("res://Assets/grass_wind.gdshader")

const WATER_LEVEL := -1.2

static var _agx_lut: GradientTexture1D = null
static var _reed_mesh: ArrayMesh = null
static var _dry_grass_mesh: ArrayMesh = null
static var _mist_quad_mesh: QuadMesh = null
static var _rust_decal_albedo: ImageTexture = null
static var _rust_decal_orm: ImageTexture = null
static var _damp_decal_albedo: ImageTexture = null
static var _damp_decal_orm: ImageTexture = null
static var _slab_mat_cache: Dictionary = {}
static var _water_mat: ShaderMaterial = null
static var _mist_mat: ShaderMaterial = null
static var _tex_disk_cache_loaded := false
static var _tex_disk_cache: Dictionary = {}
const PROMZONA_TEX_CACHE_PATH := "user://terrain_cache/promzona_aaa_tex_v1.bin"


static func _ensure_tex_disk_cache() -> void:
	if _tex_disk_cache_loaded:
		return
	_tex_disk_cache_loaded = true
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	if FileAccess.file_exists(PROMZONA_TEX_CACHE_PATH):
		var f := FileAccess.open(PROMZONA_TEX_CACHE_PATH, FileAccess.READ)
		if f != null:
			var loaded: Variant = f.get_var(false)
			f.close()
			if loaded is Dictionary:
				_tex_disk_cache = loaded


static func _save_tex_disk_cache() -> void:
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	DirAccess.make_dir_recursive_absolute("user://terrain_cache")
	var f := FileAccess.open(PROMZONA_TEX_CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_var(_tex_disk_cache)
		f.close()


static func clear_static_caches() -> void:
	_agx_lut = null
	_reed_mesh = null
	_dry_grass_mesh = null
	_mist_quad_mesh = null
	_rust_decal_albedo = null
	_rust_decal_orm = null
	_damp_decal_albedo = null
	_damp_decal_orm = null
	_slab_mat_cache.clear()
	_water_mat = null
	_mist_mat = null
	_tex_disk_cache_loaded = false
	_tex_disk_cache.clear()


static func get_cinematic_agx_lut() -> GradientTexture1D:
	if _agx_lut != null:
		return _agx_lut
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.50, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.012, 0.018, 0.028, 1.0),
		Color(0.162, 0.175, 0.194, 1.0),
		Color(0.495, 0.498, 0.502, 1.0),
		Color(0.842, 0.826, 0.794, 1.0),
		Color(0.992, 0.978, 0.950, 1.0),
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


static func create_river_water_material(ripple_normal: Texture2D, sun: DirectionalLight3D = null) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.resource_name = "PromzonaRiverWaterMat"
	mat.shader = RIVER_WATER_SHADER
	mat.set_shader_parameter("deep_color", Color(0.007, 0.022, 0.030))
	mat.set_shader_parameter("shallow_color", Color(0.034, 0.048, 0.032))
	mat.set_shader_parameter("opacity", 0.94)
	mat.set_shader_parameter("ripple_scale", 0.022)
	mat.set_shader_parameter("ripple_speed", 0.80)
	mat.set_shader_parameter("ripple_strength", 0.24)
	mat.set_shader_parameter("wave_height", 0.022)
	mat.set_shader_parameter("sky_reflect_zenith", Color(0.14, 0.28, 0.48))
	mat.set_shader_parameter("sky_reflect_horizon", Color(0.62, 0.56, 0.48))
	mat.set_shader_parameter("sky_amount", 0.16)
	mat.set_shader_parameter("shore_fade", 1.20)
	mat.set_shader_parameter("rain_wetness", 0.0)
	if ripple_normal != null:
		mat.set_shader_parameter("ripple_normal", ripple_normal)
	if sun != null and is_instance_valid(sun):
		mat.set_shader_parameter("sun_direction", (-sun.global_transform.basis.z).normalized())
		mat.set_shader_parameter("sun_color", sun.light_color)
	else:
		mat.set_shader_parameter("sun_direction", Vector3(-0.68, -0.41, -0.61).normalized())
		mat.set_shader_parameter("sun_color", Color(1.0, 0.90, 0.74))
	_water_mat = mat
	return mat


static func _get_or_make_slab_mat(src: StandardMaterial3D, preset: String,
		use_planar_xz: bool, base_ground_y: float, qlevel: int) -> ShaderMaterial:
	var alb_id := src.albedo_texture.get_instance_id() if src != null and src.albedo_texture != null else 0
	var nrm_id := src.normal_texture.get_instance_id() if src != null and src.normal_texture != null else 0
	var key := "%s|%d|%d|%d|%.1f|%d" % [preset, alb_id, nrm_id, 1 if use_planar_xz else 0, base_ground_y, qlevel]
	if _slab_mat_cache.has(key):
		return _slab_mat_cache[key] as ShaderMaterial

	var mat := ShaderMaterial.new()
	mat.resource_name = "PromzonaSlab_" + preset
	mat.shader = INDUSTRIAL_SLAB_SHADER

	var has_alb := src != null and src.albedo_texture != null
	mat.set_shader_parameter("has_albedo_tex", has_alb)
	if has_alb:
		mat.set_shader_parameter("albedo_tex", src.albedo_texture)
	var has_nrm := src != null and src.normal_enabled and src.normal_texture != null
	mat.set_shader_parameter("has_normal_tex", has_nrm)
	if has_nrm:
		mat.set_shader_parameter("normal_tex", src.normal_texture)

	mat.set_shader_parameter("use_planar_xz", use_planar_xz)
	mat.set_shader_parameter("albedo_color", src.albedo_color if src != null else Color(0.76, 0.76, 0.74, 1.0))
	mat.set_shader_parameter("roughness_base", 0.86)
	mat.set_shader_parameter("specular_base", 0.16)
	mat.set_shader_parameter("normal_strength", 0.85)
	mat.set_shader_parameter("slab_size", 6.0)
	mat.set_shader_parameter("rain_wetness", 0.0)
	mat.set_shader_parameter("base_ground_y", base_ground_y)

	match preset:
		"yard":
			mat.set_shader_parameter("uv_scale", 0.16)
			mat.set_shader_parameter("joint_strength", 0.82)
			mat.set_shader_parameter("rust_strength", 0.48)
			mat.set_shader_parameter("damp_strength", 0.62 if qlevel > 0 else 0.40)
			mat.set_shader_parameter("grime_height", 1.2)
			mat.set_shader_parameter("grime_strength", 0.0)
		"bridge_pier":
			mat.set_shader_parameter("uv_scale", 0.24)
			mat.set_shader_parameter("joint_strength", 0.45)
			mat.set_shader_parameter("rust_strength", 0.64)
			mat.set_shader_parameter("damp_strength", 0.58)
			mat.set_shader_parameter("grime_height", 2.4)
			mat.set_shader_parameter("grime_strength", 0.72)
		"bridge_slab":
			mat.set_shader_parameter("uv_scale", 0.18)
			mat.set_shader_parameter("joint_strength", 0.78)
			mat.set_shader_parameter("rust_strength", 0.64)
			mat.set_shader_parameter("damp_strength", 0.58)
			mat.set_shader_parameter("grime_height", 1.6)
			mat.set_shader_parameter("grime_strength", 0.56)
		"freestyle_block":
			mat.set_shader_parameter("uv_scale", 0.22)
			mat.set_shader_parameter("joint_strength", 0.58)
			mat.set_shader_parameter("rust_strength", 0.64)
			mat.set_shader_parameter("damp_strength", 0.58)
			mat.set_shader_parameter("grime_height", 2.0)
			mat.set_shader_parameter("grime_strength", 0.66)
		_: # north_hall
			mat.set_shader_parameter("uv_scale", 0.22)
			mat.set_shader_parameter("joint_strength", 0.52)
			mat.set_shader_parameter("rust_strength", 0.52)
			mat.set_shader_parameter("damp_strength", 0.44)
			mat.set_shader_parameter("grime_height", 1.55)
			mat.set_shader_parameter("grime_strength", 0.60)

	_slab_mat_cache[key] = mat
	return mat


static func _is_inside_authored_glb(node: Node, stop_root: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != stop_root:
		if cur.scene_file_path != "":
			return true
		var nm := String(cur.name)
		if nm.begins_with("Handcrafted_") or nm == "IndustrialHall" or nm == "PlavniHall" or nm == "PromzonaOuterSectors":
			return true
		cur = cur.get_parent()
	return false


static func _is_concrete_material(mat: Material) -> bool:
	if not (mat is StandardMaterial3D):
		return false
	var sm := mat as StandardMaterial3D
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.metallic > 0.18:
		return false
	var rn := String(sm.resource_name).to_lower()
	var tp := sm.albedo_texture.resource_path.to_lower() if sm.albedo_texture != null else ""
	var key := rn + " " + tp
	for rej in ["asphalt", "timber", "wood", "steel", "metal", "iron", "rust", "brick", "glass", "dirt", "grass"]:
		if key.contains(rej):
			return false
	for ok in ["concrete", "hall_concrete", "hall_floor", "cement", "slab"]:
		if key.contains(ok):
			return true
	return false


static func upgrade_industrial_slabs(terrain_root: Node3D, base_y: float, qlevel: int) -> int:
	if terrain_root == null or not is_instance_valid(terrain_root):
		return 0
	var count := 0
	for n in terrain_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if _is_inside_authored_glb(mi, terrain_root):
			continue
		var nm := String(mi.name)
		var pnm := String(mi.get_parent().name) if mi.get_parent() != null else ""

		# 1. HallYardSlab: horizontal precast concrete apron with damp puddles & rust bleed
		if nm == "HallYardSlab":
			var src_ov := mi.material_override as StandardMaterial3D
			if src_ov == null and mi.mesh.get_surface_count() > 0:
				src_ov = mi.mesh.surface_get_material(0) as StandardMaterial3D
			mi.material_override = _get_or_make_slab_mat(src_ov, "yard", true, base_y + 1.6, qlevel)
			mi.set_meta("no_batch", true)
			count += 1
			continue

		# 2. Canal bridges: concrete decks, parapets, piers & abutments
		if pnm == "CanalBridgeWest" or pnm == "CanalBridgeEast":
			var src_b: Material = mi.material_override if mi.material_override != null else (
					mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null)
			if _is_concrete_material(src_b):
				var is_horiz := false
				if mi.mesh is BoxMesh:
					var bsz := (mi.mesh as BoxMesh).size
					is_horiz = bsz.y < 1.0 and minf(bsz.x, bsz.z) > 4.0
				var preset := "bridge_slab" if is_horiz else "bridge_pier"
				mi.material_override = _get_or_make_slab_mat(src_b as StandardMaterial3D, preset, is_horiz, base_y + WATER_LEVEL, qlevel)
				mi.set_meta("no_batch", true)
				count += 1
			continue

		# 3. Procedural North Promzona concrete hall walls / foundations
		if mi.mesh is BoxMesh and not nm.contains("Road") and not nm.contains("Decal") and not nm.contains("Margin"):
			if pnm == "FrontlineTerrain" or pnm.begins_with("TankCluster") or pnm.begins_with("FactoryTower"):
				var src_h: Material = mi.material_override if mi.material_override != null else (
						mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null)
				if _is_concrete_material(src_h):
					mi.material_override = _get_or_make_slab_mat(src_h as StandardMaterial3D, "north_hall", false, base_y + 1.6, qlevel)
					mi.set_meta("no_batch", true)
					count += 1
	return count


static func upgrade_freestyle_slabs(level_root: Node3D, base_y: float, qlevel: int) -> int:
	if level_root == null or not is_instance_valid(level_root):
		return 0
	var fp_root := level_root.get_node_or_null("FreestyleCourseProps")
	if fp_root == null:
		return 0
	var count := 0
	for n in fp_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or not (mi.mesh is BoxMesh):
			continue
		var src: Material = mi.material_override if mi.material_override != null else (
				mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null)
		if not (src is StandardMaterial3D):
			continue
		var sm := src as StandardMaterial3D
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled:
			continue
		if sm.metallic > 0.18 or sm.roughness < 0.62:
			continue
		var col := sm.albedo_color
		var max_c := maxf(col.r, maxf(col.g, col.b))
		var min_c := minf(col.r, minf(col.g, col.b))
		var sat := (max_c - min_c) / maxf(max_c, 0.001)
		if sat > 0.22:
			continue
		var rn := String(sm.resource_name).to_lower()
		var nm := String(mi.name).to_lower()
		var tp := sm.albedo_texture.resource_path.to_lower() if sm.albedo_texture != null else ""
		var combined := rn + " " + nm + " " + tp
		var skip := false
		for rej in ["ramp", "ring", "gate", "stripe", "hazard", "yellow", "orange", "red", "blue", "wood", "timber", "steel", "metal", "asphalt"]:
			if combined.contains(rej):
				skip = true
				break
		if skip:
			continue
		var is_concrete := _is_concrete_material(sm) or (max_c >= 0.42 and max_c <= 0.88 and sat <= 0.16)
		if not is_concrete:
			continue
		mi.material_override = _get_or_make_slab_mat(sm, "freestyle_block", false, base_y + 1.2, qlevel)
		mi.set_meta("no_batch", true)
		count += 1
	return count


static func apply_to_terrain(terrain_root: Node3D, level: Node3D, base_y: float,
		height_fn: Callable, surf_fn: Callable, road_fn: Callable, clear_fn: Callable) -> void:
	if terrain_root == null or not is_instance_valid(terrain_root):
		return
	var qlevel := QualityManager.get_active_level()
	var is_low := (qlevel == QualityManager.Level.LOW) or QualityManager.is_eco_mode()

	_build_shore_reeds(terrain_root, height_fn, road_fn, clear_fn, is_low)
	_build_dry_grass(terrain_root, height_fn, surf_fn, road_fn, clear_fn, is_low)
	_build_ground_mist(terrain_root, level, is_low)
	_build_slab_weather_decals(terrain_root, height_fn, is_low)
	_build_reflection_probes(terrain_root, base_y)


static func _append_curved_blade(verts: PackedVector3Array, norms: PackedVector3Array,
		uvs: PackedVector2Array, indices: PackedInt32Array,
		origin: Vector3, yaw: float, height: float, base_w: float, lean: float,
		segs: int) -> void:
	var right := Vector3(cos(yaw), 0.0, sin(yaw))
	var fwd := Vector3(-sin(yaw), 0.0, cos(yaw))
	var base_idx := verts.size()
	for s in range(segs + 1):
		var t := float(s) / float(segs)
		var arch := t * t * lean
		var y := height * t
		var w := base_w * (1.0 - t * 0.88)
		var c := origin + fwd * arch + Vector3(0.0, y, 0.0)
		var n := Vector3(0.0, 1.0, 0.0)
		var uv_y := 1.0 - t
		if s == segs:
			verts.append(c)
			norms.append(n)
			uvs.append(Vector2(0.5, 0.0))
		else:
			verts.append(c - right * w)
			verts.append(c + right * w)
			norms.append(n)
			norms.append(n)
			uvs.append(Vector2(0.0, uv_y))
			uvs.append(Vector2(1.0, uv_y))
	for s in range(segs):
		var r0 := base_idx + s * 2
		if s == segs - 1:
			var tip := r0 + 2
			indices.append(r0)
			indices.append(r0 + 1)
			indices.append(tip)
		else:
			var r1 := r0 + 2
			indices.append(r0)
			indices.append(r0 + 1)
			indices.append(r1)
			indices.append(r0 + 1)
			indices.append(r1 + 1)
			indices.append(r1)


static func _append_cattail_head(verts: PackedVector3Array, norms: PackedVector3Array,
		uvs: PackedVector2Array, indices: PackedInt32Array,
		origin: Vector3, yaw: float, height: float, lean: float) -> void:
	var fwd := Vector3(-sin(yaw), 0.0, cos(yaw))
	var t_bot := 0.72
	var t_top := 0.91
	var p_bot := origin + fwd * (t_bot * t_bot * lean) + Vector3(0.0, height * t_bot, 0.0)
	var p_top := origin + fwd * (t_top * t_top * lean) + Vector3(0.0, height * t_top, 0.0)
	var rad := 0.058
	var sides := 4
	var base_idx := verts.size()
	for i in range(sides):
		var a := float(i) / float(sides) * TAU
		var off := Vector3(cos(a) * rad, 0.0, sin(a) * rad)
		verts.append(p_bot + off)
		verts.append(p_top + off * 0.85)
		norms.append(Vector3.UP)
		norms.append(Vector3.UP)
		uvs.append(Vector2(float(i) / float(sides), 0.25))
		uvs.append(Vector2(float(i) / float(sides), 0.08))
	for i in range(sides):
		var i_n := (i + 1) % sides
		var a0 := base_idx + i * 2
		var a1 := base_idx + i * 2 + 1
		var b0 := base_idx + i_n * 2
		var b1 := base_idx + i_n * 2 + 1
		indices.append(a0)
		indices.append(b0)
		indices.append(a1)
		indices.append(b0)
		indices.append(b1)
		indices.append(a1)


static func _get_reed_clump_mesh() -> ArrayMesh:
	if _reed_mesh != null:
		return _reed_mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23101
	for i in range(14):
		var ang := float(i) / 14.0 * TAU + rng.randf_range(-0.22, 0.22)
		var r := rng.randf_range(0.14, 0.54)
		var origin := Vector3(cos(ang) * r, -0.06, sin(ang) * r)
		var h := rng.randf_range(1.50, 2.55)
		var w := rng.randf_range(0.055, 0.095)
		var lean := rng.randf_range(0.16, 0.44)
		var yaw := ang + rng.randf_range(-0.55, 0.55)
		_append_curved_blade(verts, norms, uvs, indices, origin, yaw, h, w, lean, 3)
		if i == 2 or i == 6 or i == 11:
			_append_cattail_head(verts, norms, uvs, indices, origin, yaw, h, lean)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_reed_mesh = mesh
	return _reed_mesh


static func _get_dry_grass_mesh() -> ArrayMesh:
	if _dry_grass_mesh != null:
		return _dry_grass_mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 23102
	for i in range(12):
		var ang := float(i) / 12.0 * TAU + rng.randf_range(-0.28, 0.28)
		var r := rng.randf_range(0.10, 0.46)
		var origin := Vector3(cos(ang) * r, -0.04, sin(ang) * r)
		var h := rng.randf_range(0.55, 1.15)
		var w := rng.randf_range(0.048, 0.080)
		var lean := rng.randf_range(0.14, 0.38)
		var yaw := ang + rng.randf_range(-0.6, 0.6)
		_append_curved_blade(verts, norms, uvs, indices, origin, yaw, h, w, lean, 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_dry_grass_mesh = mesh
	return _dry_grass_mesh


static func _is_blocked_common(p: Vector2, road_fn: Callable, clear_fn: Callable) -> bool:
	# Keep FlightSchool / CombatTraining strip strictly clear
	if absf(p.x + 225.0) < 42.0 and p.y >= -168.0 and p.y <= 232.0:
		return true
	var canal_z := 10.0 + 12.0 * sin(p.x * 0.012)
	# Bridge crossing decks & approach corridors
	if (absf(p.x + 110.0) < 18.0 or absf(p.x - 110.0) < 18.0) and absf(p.y - canal_z) < 28.0:
		return true
	# PlavniTimberCauseway deck at (18, 125)
	if absf(p.x - 18.0) < 16.0 and absf(p.y - 125.0) < 7.0:
		return true
	if road_fn.is_valid() and float(road_fn.call(p.x, p.y)) > 0.18:
		return true
	if clear_fn.is_valid() and bool(clear_fn.call(p.x, p.y, 2.5)):
		return true
	return false


static func _build_multimesh_node(parent: Node3D, node_name: String, mesh: Mesh,
		mat: Material, xfs: Array[Transform3D], cols: Array[Color],
		vis_end: float, vis_margin: float) -> MultiMeshInstance3D:
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.set_meta("no_batch", true)
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = vis_margin
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return mmi


static func _build_shore_reeds(parent: Node3D, height_fn: Callable,
		road_fn: Callable, clear_fn: Callable, is_low: bool) -> void:
	var target := 3200 if is_low else 5400
	var rng := RandomNumberGenerator.new()
	rng.seed = 23091
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []

	var try_add_cluster := func(cx: float, cz: float) -> void:
		if xfs.size() >= target:
			return
		var p := Vector2(cx, cz)
		if _is_blocked_common(p, road_fn, clear_fn):
			return
		var h := float(height_fn.call(cx, cz))
		if h < WATER_LEVEL - 0.38 or h > WATER_LEVEL + 0.72:
			return
		var count := rng.randi_range(2, 3)
		for _k in range(count):
			if xfs.size() >= target:
				break
			var ox := cx + rng.randf_range(-1.45, 1.45)
			var oz := cz + rng.randf_range(-1.45, 1.45)
			var oh := float(height_fn.call(ox, oz))
			if oh < WATER_LEVEL - 0.42 or oh > WATER_LEVEL + 0.78:
				continue
			var s_xz := rng.randf_range(0.88, 1.42)
			var s_y := rng.randf_range(0.90, 1.44)
			var yaw := rng.randf_range(0.0, TAU)
			xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz)),
					Vector3(ox, oh - 0.04, oz)))
			var warm := rng.randf()
			var shade := rng.randf_range(0.82, 1.12)
			cols.append(Color(
					lerpf(0.84, 1.16, warm) * shade,
					lerpf(1.00, 0.96, warm) * shade,
					lerpf(0.76, 0.62, warm) * shade))

	# 1. Both banks of Central Canal (70% concentrated in playable core [-260, 260])
	for _i in range(4200):
		if xfs.size() >= int(target * 0.46):
			break
		var x := rng.randf_range(-260.0, 260.0) if rng.randf() < 0.72 else rng.randf_range(-440.0, 440.0)
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var z := canal_z + side * rng.randf_range(11.0, 32.0)
		try_add_cluster.call(x, z)

	# 2. All 4 southern Plavni marsh channels
	for _i in range(5200):
		if xfs.size() >= int(target * 0.86):
			break
		var ci := rng.randi_range(0, 3)
		var x := rng.randf_range(-260.0, 260.0) if rng.randf() < 0.72 else rng.randf_range(-400.0, 400.0)
		var cz := 95.0 + float(ci) * 52.0 + 16.0 * sin(x * 0.011 + float(ci) * 1.9)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var z := cz + side * rng.randf_range(8.0, 24.0)
		try_add_cluster.call(x, z)

	# 3. Hero shorelines: barge pool, wetlands_dock, causeway channel, PlavniHall shore, bridge banks
	for _i in range(1800):
		if xfs.size() >= target:
			break
		var roll := rng.randf()
		if roll < 0.34:
			var a := rng.randf_range(0.0, TAU)
			var rx := rng.randf_range(26.0, 56.0)
			var rz := rng.randf_range(12.0, 29.0)
			try_add_cluster.call(-155.0 + cos(a) * rx, 110.0 + sin(a) * rz)
		elif roll < 0.56:
			var a2 := rng.randf_range(0.0, TAU)
			var r2 := rng.randf_range(14.0, 34.0)
			try_add_cluster.call(-56.0 + cos(a2) * r2, 145.0 + sin(a2) * r2)
		elif roll < 0.78:
			var x3 := 18.0 + rng.randf_range(-38.0, 38.0)
			var z3 := 125.0 + rng.randf_range(-26.0, 26.0)
			try_add_cluster.call(x3, z3)
		else:
			var bx: float = -110.0 if rng.randf() < 0.65 else 110.0
			var bz := 10.0 + 12.0 * sin(bx * 0.012)
			try_add_cluster.call(bx + rng.randf_range(-44.0, 44.0), bz + (-1.0 if rng.randf() < 0.5 else 1.0) * rng.randf_range(13.0, 29.0))

	var reed_mat := ShaderMaterial.new()
	reed_mat.shader = GRASS_WIND_SHADER
	reed_mat.set_shader_parameter("grass_base_color", Vector3(0.055, 0.105, 0.028))
	reed_mat.set_shader_parameter("grass_tip_color", Vector3(0.30, 0.33, 0.11))
	reed_mat.set_shader_parameter("backlight_strength", 0.38)
	reed_mat.set_shader_parameter("wind_strength", 0.13)
	reed_mat.set_shader_parameter("wind_speed", 1.45)
	reed_mat.set_shader_parameter("downwash_strength", 1.15)
	_build_multimesh_node(parent, "PromzonaShoreReeds", _get_reed_clump_mesh(),
			reed_mat, xfs, cols, 340.0, 45.0)


static func _build_dry_grass(parent: Node3D, height_fn: Callable, surf_fn: Callable,
		road_fn: Callable, clear_fn: Callable, is_low: bool) -> void:
	var target := 3200 if is_low else 5200
	var rng := RandomNumberGenerator.new()
	rng.seed = 23092
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []

	var try_add_tuft := func(cx: float, cz: float, check_bank_height: bool) -> void:
		if xfs.size() >= target:
			return
		var p := Vector2(cx, cz)
		if _is_blocked_common(p, road_fn, clear_fn):
			return
		var h := float(surf_fn.call(cx, cz)) if surf_fn.is_valid() else float(height_fn.call(cx, cz))
		if check_bank_height:
			if h < WATER_LEVEL + 0.44 or h > WATER_LEVEL + 2.40:
				return
		else:
			if h < WATER_LEVEL + 0.50:
				return
		var s_xz := rng.randf_range(0.88, 1.56)
		var s_y := rng.randf_range(0.85, 1.48)
		var yaw := rng.randf_range(0.0, TAU)
		xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s_xz, s_y, s_xz)),
				Vector3(cx, h - 0.03, cz)))
		var straw := rng.randf()
		var shade := rng.randf_range(0.84, 1.14)
		cols.append(Color(
				lerpf(0.95, 1.18, straw) * shade,
				lerpf(0.94, 1.02, straw) * shade,
				lerpf(0.76, 0.62, straw) * shade))

	# 1. Upper canal & marsh banks behind reed fringe
	for _i in range(4200):
		if xfs.size() >= int(target * 0.42):
			break
		var x := rng.randf_range(-260.0, 260.0) if rng.randf() < 0.72 else rng.randf_range(-440.0, 440.0)
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		try_add_tuft.call(x, canal_z + side * rng.randf_range(20.0, 48.0), true)

	for _i in range(3600):
		if xfs.size() >= int(target * 0.66):
			break
		var ci := rng.randi_range(0, 3)
		var x := rng.randf_range(-260.0, 260.0) if rng.randf() < 0.72 else rng.randf_range(-360.0, 360.0)
		var cz := 95.0 + float(ci) * 52.0 + 16.0 * sin(x * 0.011 + float(ci) * 1.9)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		try_add_tuft.call(x, cz + side * rng.randf_range(15.0, 36.0), true)

	# 2. Dike flanks (x ~ -110, 0, 110 in southern Plavni)
	for _i in range(1200):
		if xfs.size() >= int(target * 0.76):
			break
		var dk: float = [-110.0, 0.0, 110.0][rng.randi_range(0, 2)]
		var z := rng.randf_range(75.0, 290.0)
		if is_equal_approx(dk, 0.0) and z < 210.0:
			continue
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		try_add_tuft.call(dk + side * rng.randf_range(4.5, 14.0), z, true)

	# 3. Industrial concrete slab & yard borders (strictly outside slab interiors)
	var border_rects: Array[Rect2] = [
		Rect2(134.0, -207.0, 66.0, 54.0),   # HallYardSlab perimeter
		Rect2(-16.0, -222.0, 136.0, 84.0),  # IndustrialHall perimeter
		Rect2(-161.0, -285.0, 112.0, 80.0), # factory_complex outskirts
		Rect2(-50.0, -135.0, 34.0, 22.0),   # container yard edges
		Rect2(-62.0, -234.0, 54.0, 28.0),   # north tank cluster edges
		Rect2(128.0, -59.0, 54.0, 28.0),    # east tank cluster edges
		Rect2(-16.0, 127.0, 118.0, 76.0),   # PlavniHall perimeter
	]
	for _i in range(4200):
		if xfs.size() >= target:
			break
		var r: Rect2 = border_rects[rng.randi_range(0, border_rects.size() - 1)]
		var edge := rng.randi_range(0, 3)
		var out_d := rng.randf_range(0.6, 5.8)
		var tx := 0.0
		var tz := 0.0
		if edge == 0:
			tx = rng.randf_range(r.position.x - 3.0, r.end.x + 3.0)
			tz = r.position.y - out_d
		elif edge == 1:
			tx = rng.randf_range(r.position.x - 3.0, r.end.x + 3.0)
			tz = r.end.y + out_d
		elif edge == 2:
			tx = r.position.x - out_d
			tz = rng.randf_range(r.position.y - 3.0, r.end.y + 3.0)
		else:
			tx = r.end.x + out_d
			tz = rng.randf_range(r.position.y - 3.0, r.end.y + 3.0)
		try_add_tuft.call(tx, tz, false)

	var grass_mat := ShaderMaterial.new()
	grass_mat.shader = GRASS_WIND_SHADER
	grass_mat.set_shader_parameter("grass_base_color", Vector3(0.18, 0.15, 0.065))
	grass_mat.set_shader_parameter("grass_tip_color", Vector3(0.54, 0.42, 0.18))
	grass_mat.set_shader_parameter("backlight_strength", 0.34)
	grass_mat.set_shader_parameter("wind_strength", 0.16)
	grass_mat.set_shader_parameter("wind_speed", 1.75)
	grass_mat.set_shader_parameter("downwash_strength", 1.25)
	_build_multimesh_node(parent, "PromzonaDryGrass", _get_dry_grass_mesh(),
			grass_mat, xfs, cols, 260.0, 35.0)


static func _build_ground_mist(parent: Node3D, level: Node3D, is_low: bool) -> void:
	if _mist_quad_mesh == null:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		_mist_quad_mesh = q

	var sun := level.get_node_or_null("Sun") as DirectionalLight3D if level != null else null
	var mat := ShaderMaterial.new()
	mat.resource_name = "PromzonaGroundMistMat"
	mat.shader = GROUND_MIST_SHADER
	mat.set_shader_parameter("mist_color_cool", Color(0.74, 0.82, 0.90))
	mat.set_shader_parameter("mist_color_warm", Color(0.98, 0.89, 0.74))
	mat.set_shader_parameter("base_alpha", 0.105)
	mat.set_shader_parameter("drift_speed", 0.24)
	mat.set_shader_parameter("mist_alpha_scale", 1.0)
	if sun != null and is_instance_valid(sun):
		mat.set_shader_parameter("sun_dir", sun.global_transform.basis.z.normalized())
	else:
		mat.set_shader_parameter("sun_dir", Vector3(0.68, 0.41, 0.61).normalized())
	_mist_mat = mat

	var rng := RandomNumberGenerator.new()
	rng.seed = 23093
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []

	var add_mist := func(pos: Vector3, sx: float, sy: float, tilt_deg: float, yaw: float, alpha_m: float) -> void:
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(-90.0 + tilt_deg))
		b = b.scaled_local(Vector3(sx, sy, 1.0))
		xfs.append(Transform3D(b, pos))
		cols.append(Color(rng.randf(), rng.randf(), 1.0, alpha_m))

	# 1. Central Canal morning mist sheets strictly over water (narrower cross-channel width)
	var x_step := 60.0 if is_low else 42.0
	var cx := -420.0
	var idx := 0
	while cx <= 420.0:
		var cz := 10.0 + 12.0 * sin(cx * 0.012)
		var w := rng.randf_range(68.0, 102.0)
		var d := rng.randf_range(34.0, 50.0)
		var y_low := WATER_LEVEL + rng.randf_range(0.35, 1.15)
		add_mist.call(Vector3(cx, y_low, cz + rng.randf_range(-4.0, 4.0)), w, d, 0.0, rng.randf_range(-0.18, 0.18), rng.randf_range(0.75, 1.0))
		if (idx % 3 == 0):
			var y_hi := WATER_LEVEL + rng.randf_range(1.25, 2.20)
			add_mist.call(Vector3(cx + 10.0, y_hi, cz + rng.randf_range(-4.0, 4.0)), w * 0.88, d * 0.82, rng.randf_range(10.0, 15.0), rng.randf_range(0.0, PI), rng.randf_range(0.50, 0.78))
		cx += x_step
		idx += 1

	# 2. Southern Plavni marsh channels
	var channel_xs: Array[float] = []
	if is_low:
		channel_xs = [-280.0, -140.0, 0.0, 140.0, 280.0]
	else:
		channel_xs = [-300.0, -200.0, -100.0, 0.0, 100.0, 200.0, 300.0]
	for ci in range(4):
		for mx in channel_xs:
			var mz := 95.0 + float(ci) * 52.0 + 16.0 * sin(mx * 0.011 + float(ci) * 1.9)
			var mw := rng.randf_range(74.0, 112.0)
			var md := rng.randf_range(34.0, 54.0)
			var my := WATER_LEVEL + rng.randf_range(0.40, 1.55)
			var tilt := rng.randf_range(0.0, 13.0) if (ci % 2 == 1 and not is_low) else 0.0
			add_mist.call(Vector3(mx + rng.randf_range(-12.0, 12.0), my, mz), mw, md, tilt, rng.randf_range(-0.3, 0.3), rng.randf_range(0.68, 0.96))

	# 3. Hero landmarks: western barge pool, PlavniTimberCauseway, wetlands_dock
	var hero_spots := [
		[Vector3(-155.0, WATER_LEVEL + 0.85, 110.0), 92.0, 48.0, 11.0, 0.95],
		[Vector3(18.0, WATER_LEVEL + 1.05, 125.0), 82.0, 46.0, 12.0, 0.92],
		[Vector3(-56.0, WATER_LEVEL + 0.95, 145.0), 78.0, 46.0, 9.0, 0.88],
	]
	for hs in hero_spots:
		add_mist.call(hs[0], hs[1], hs[2], hs[3], rng.randf_range(-0.2, 0.2), hs[4])

	_build_multimesh_node(parent, "PromzonaGroundMist", _mist_quad_mesh,
			mat, xfs, cols, 560.0, 60.0)


static func _ensure_rust_streak_textures() -> void:
	if _rust_decal_albedo != null and _rust_decal_orm != null:
		return
	_ensure_tex_disk_cache()
	var sz := 256
	var expected := sz * sz * 4
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	# Matte iron-oxide rust (roughness ~ 0.88)
	orm.fill(Color(0.68, 0.88, 0.0, 1.0))
	var c_alb: Variant = _tex_disk_cache.get("rust_alb", null)
	if c_alb is PackedByteArray and (c_alb as PackedByteArray).size() == expected:
		_rust_decal_albedo = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_alb as PackedByteArray))
		_rust_decal_orm = ImageTexture.create_from_image(orm)
		return
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(expected)
	var inv_sz := 1.0 / float(sz)
	var off := 0
	for py in range(sz):
		var v := float(py) * inv_sz
		var edge_v := smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.55, 1.0, v))
		var v_32 := v * 3.2
		var v_65 := v * 6.5
		var v_28 := v * 28.0 + 5.7
		var thresh_lo := 0.28 + v * 0.24
		for px in range(sz):
			var u := float(px) * inv_sz
			var dx := absf(u - 0.5) * 2.0
			var edge_x := 1.0 - smoothstep(0.55, 1.0, dx)
			var n_finger := _vnoise2(u * 14.0 + 2.3, v_32) * 0.65 + _vnoise2(u * 29.0 + 7.1, v_65) * 0.35
			var n_fine := _vnoise2(u * 42.0, v_28)
			var finger := smoothstep(thresh_lo, 0.82, n_finger)
			var a := clampf(finger * edge_x * edge_v * (0.78 + 0.22 * n_fine), 0.0, 0.90)
			var dark := lerpf(0.52, 1.0, n_fine)
			alb_bytes[off] = clampi(int(lerpf(0.24, 0.44, n_finger) * dark * 255.0), 0, 255)
			alb_bytes[off + 1] = clampi(int(lerpf(0.11, 0.20, n_finger) * dark * 255.0), 0, 255)
			alb_bytes[off + 2] = clampi(int(lerpf(0.05, 0.09, n_finger) * dark * 255.0), 0, 255)
			alb_bytes[off + 3] = clampi(int(a * 255.0), 0, 255)
			off += 4
	_tex_disk_cache["rust_alb"] = alb_bytes
	_save_tex_disk_cache()
	_rust_decal_albedo = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, alb_bytes))
	_rust_decal_orm = ImageTexture.create_from_image(orm)


static func _ensure_damp_stain_textures() -> void:
	if _damp_decal_albedo != null and _damp_decal_orm != null:
		return
	_ensure_tex_disk_cache()
	var sz := 256
	var expected := sz * sz * 4
	var c_alb: Variant = _tex_disk_cache.get("damp_alb", null)
	var c_orm: Variant = _tex_disk_cache.get("damp_orm", null)
	if c_alb is PackedByteArray and c_orm is PackedByteArray \
			and (c_alb as PackedByteArray).size() == expected and (c_orm as PackedByteArray).size() == expected:
		_damp_decal_albedo = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_alb as PackedByteArray))
		_damp_decal_orm = ImageTexture.create_from_image(
				Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, c_orm as PackedByteArray))
		return
	var alb_bytes := PackedByteArray()
	var orm_bytes := PackedByteArray()
	alb_bytes.resize(expected)
	orm_bytes.resize(expected)
	var inv_sz := 1.0 / float(sz)
	var off := 0
	for py in range(sz):
		var v := float(py) * inv_sz
		var dv := (v - 0.5) * 2.0
		var dv2 := dv * dv
		for px in range(sz):
			var u := float(px) * inv_sz
			var du := (u - 0.5) * 2.0
			var dist := sqrt(du * du + dv2)
			var n1 := _vnoise2(u * 5.2 + 1.9, v * 5.2 + 3.7)
			var n2 := _vnoise2(u * 13.0 + 8.3, v * 13.0 - 4.1)
			var mask := clampf(1.0 - smoothstep(0.32, 0.96, dist + (n1 - 0.5) * 0.42 + (n2 - 0.5) * 0.18), 0.0, 1.0)
			var core := smoothstep(0.45, 0.88, mask)
			var a := clampf(mask * 0.78, 0.0, 0.78)
			var lum := lerpf(0.22, 0.10, core)
			alb_bytes[off] = clampi(int(lum * 0.95 * 255.0), 0, 255)
			alb_bytes[off + 1] = clampi(int(lum * 255.0), 0, 255)
			alb_bytes[off + 2] = clampi(int(lum * 0.96 * 255.0), 0, 255)
			alb_bytes[off + 3] = clampi(int(a * 255.0), 0, 255)
			# Glossy wet core (0.10-0.18 roughness) tapering to damp rim (0.42)
			orm_bytes[off] = clampi(int(lerpf(0.85, 0.58, core) * 255.0), 0, 255)
			orm_bytes[off + 1] = clampi(int(lerpf(0.42, 0.12, core) * 255.0), 0, 255)
			orm_bytes[off + 2] = 0
			orm_bytes[off + 3] = 255
			off += 4
	_tex_disk_cache["damp_alb"] = alb_bytes
	_tex_disk_cache["damp_orm"] = orm_bytes
	_save_tex_disk_cache()
	_damp_decal_albedo = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, alb_bytes))
	_damp_decal_orm = ImageTexture.create_from_image(
			Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, orm_bytes))


static func _compute_node_aabb(node: Node3D) -> AABB:
	var has_box := false
	var acc := AABB()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for c in cur.get_children():
			stack.append(c)
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh == null or not mi.visible:
				continue
			var local_bb := mi.get_aabb()
			var xf := mi.global_transform
			for i in range(8):
				var corner := xf * local_bb.get_endpoint(i)
				if not has_box:
					acc = AABB(corner, Vector3.ZERO)
					has_box = true
				else:
					acc = acc.expand(corner)
	return acc


static func _build_slab_weather_decals(parent: Node3D, height_fn: Callable, is_low: bool) -> void:
	_ensure_rust_streak_textures()
	_ensure_damp_stain_textures()

	var grp := Node3D.new()
	grp.name = "PromzonaSlabWeatherDecals"
	parent.add_child(grp)

	var add_horiz := func(pos_xz: Vector2, sx: float, sz: float, yaw: float,
			is_rust: bool, mix_val: float, hero: bool, y_override: float = -9999.0) -> void:
		var y := y_override if y_override > -9000.0 else float(height_fn.call(pos_xz.x, pos_xz.y))
		var d := Decal.new()
		d.texture_albedo = _rust_decal_albedo if is_rust else _damp_decal_albedo
		d.texture_orm = _rust_decal_orm if is_rust else _damp_decal_orm
		d.size = Vector3(sx, 2.8, sz)
		d.position = Vector3(pos_xz.x, y + 0.14, pos_xz.y)
		d.rotation.y = yaw
		d.albedo_mix = mix_val
		d.normal_fade = 0.35
		d.cull_mask = 1
		d.distance_fade_enabled = true
		d.distance_fade_begin = 240.0
		d.distance_fade_length = 60.0
		d.set_meta("hero", hero)
		d.visible = (not is_low) or hero
		grp.add_child(d)

	var add_vert := func(pos: Vector3, normal: Vector3, w: float, h: float,
			is_rust: bool, mix_val: float, hero: bool) -> void:
		var d := Decal.new()
		d.texture_albedo = _rust_decal_albedo if is_rust else _damp_decal_albedo
		d.texture_orm = _rust_decal_orm if is_rust else _damp_decal_orm
		d.size = Vector3(w, 4.0, h)
		d.position = pos
		var n := normal.normalized()
		# Decal projects along local -Y, so local +Y aligns with outward wall normal
		var y_ax := n
		var x_ax := Vector3.UP.cross(y_ax).normalized()
		var z_ax := x_ax.cross(y_ax).normalized()
		d.basis = Basis(x_ax, y_ax, z_ax)
		d.albedo_mix = mix_val
		d.normal_fade = 0.30
		d.cull_mask = 1
		d.distance_fade_enabled = true
		d.distance_fade_begin = 240.0
		d.distance_fade_length = 60.0
		d.set_meta("hero", hero)
		d.visible = (not is_low) or hero
		grp.add_child(d)

	# Horizontal damp stains & rust runoff on _dress_apron loading slabs outside IndustrialHall doors
	add_horiz.call(Vector2(134.0, -180.0), 14.0, 11.0, 0.25, false, 0.88, true)
	add_horiz.call(Vector2(138.0, -172.0), 11.5, 9.0, -0.45, true, 0.82, true)
	add_horiz.call(Vector2(-30.0, -180.0), 13.5, 10.5, 0.55, false, 0.84, true)

	# Horizontal damp stains & rust runoff on HallYardSlab (134..200, -207..-153)
	add_horiz.call(Vector2(146.0, -165.0), 12.0, 9.5, 0.35, false, 0.84, true)
	add_horiz.call(Vector2(158.0, -178.0), 14.5, 11.5, -0.55, false, 0.86, true)
	add_horiz.call(Vector2(170.0, -190.0), 12.5, 9.5, 1.10, false, 0.80, false)
	add_horiz.call(Vector2(176.0, -162.0), 10.5, 8.5, -0.25, true, 0.78, true)
	add_horiz.call(Vector2(148.0, -196.0), 10.5, 8.0, 0.82, true, 0.74, false)

	# CanalBridgeWest (-110) & CanalBridgeEast (+110) approach decks
	var west_cz := 10.0 + 12.0 * sin(-110.0 * 0.012)
	var east_cz := 10.0 + 12.0 * sin(110.0 * 0.012)
	add_horiz.call(Vector2(-110.0, west_cz - 12.0), 11.5, 9.5, 0.12, false, 0.84, true, 1.15)
	add_horiz.call(Vector2(-110.0, west_cz + 12.0), 11.0, 9.0, -0.28, true, 0.78, true, 1.15)
	add_horiz.call(Vector2(110.0, east_cz - 13.0), 10.5, 8.5, 0.45, false, 0.76, false, 1.15)
	add_horiz.call(Vector2(110.0, east_cz + 13.0), 10.0, 8.0, -0.35, true, 0.72, false, 1.15)

	# Factory complex courtyard, container yard, tank pads, and wetlands dock quay
	add_horiz.call(Vector2(-105.0, -245.0), 14.0, 12.0, 0.6, false, 0.82, true)
	add_horiz.call(Vector2(-92.0, -236.0), 11.0, 8.5, -0.4, true, 0.74, false)
	add_horiz.call(Vector2(-35.0, -124.0), 12.0, 9.5, 0.15, false, 0.78, true)
	add_horiz.call(Vector2(-35.0, -220.0), 13.0, 9.0, 0.05, true, 0.76, false)
	add_horiz.call(Vector2(155.0, -45.0), 13.0, 9.0, -0.15, false, 0.78, false)
	add_horiz.call(Vector2(-56.0, 145.0), 12.5, 10.0, 0.4, false, 0.84, true)
	add_horiz.call(Vector2(42.0, 134.0), 11.5, 9.0, 0.25, false, 0.76, false)

	# Vertical rust streaks & damp grime dynamically aligned to real IndustrialHall AABB walls
	var ind_hall := parent.find_child("IndustrialHall", true, false) as Node3D
	var ind_bb := _compute_node_aabb(ind_hall) if ind_hall != null else AABB()
	if ind_bb.size.length_squared() > 1.0:
		var ex := ind_bb.end.x
		var wx := ind_bb.position.x
		var sz_max := ind_bb.end.z
		var nz_min := ind_bb.position.z
		var gy := ind_bb.position.y
		var cz_mid := ind_bb.get_center().z
		var cx_mid := ind_bb.get_center().x
		# East wall (featured in industrial_slabs view)
		add_vert.call(Vector3(ex, gy + 6.4, cz_mid - 18.0), Vector3(1.0, 0.0, 0.0), 9.0, 10.5, true, 0.90, true)
		add_vert.call(Vector3(ex, gy + 5.8, cz_mid + 16.0), Vector3(1.0, 0.0, 0.0), 9.5, 10.0, true, 0.88, true)
		add_vert.call(Vector3(ex, gy + 3.0, cz_mid), Vector3(1.0, 0.0, 0.0), 11.0, 6.2, false, 0.84, true)
		# South wall (featured in canal_wide_dawn view)
		add_vert.call(Vector3(cx_mid + 24.0, gy + 6.0, sz_max), Vector3(0.0, 0.0, 1.0), 9.5, 10.0, true, 0.88, true)
		add_vert.call(Vector3(cx_mid - 20.0, gy + 5.5, sz_max), Vector3(0.0, 0.0, 1.0), 8.5, 9.0, false, 0.80, true)
		# North & West walls
		add_vert.call(Vector3(cx_mid, gy + 5.8, nz_min), Vector3(0.0, 0.0, -1.0), 9.0, 9.5, true, 0.82, false)
		add_vert.call(Vector3(wx, gy + 5.8, cz_mid), Vector3(-1.0, 0.0, 0.0), 9.0, 9.5, true, 0.82, false)
	else:
		var ind_gy := float(height_fn.call(120.0, -180.0))
		add_vert.call(Vector3(120.0, ind_gy + 6.0, -196.0), Vector3(1.0, 0.0, 0.0), 9.0, 10.0, true, 0.88, true)
		add_vert.call(Vector3(120.0, ind_gy + 5.5, -166.0), Vector3(1.0, 0.0, 0.0), 9.0, 10.0, true, 0.86, true)
		add_vert.call(Vector3(76.0, ind_gy + 5.4, -138.0), Vector3(0.0, 0.0, 1.0), 9.0, 9.5, true, 0.84, true)

	# Vertical rust streaks on CanalBridgeWest / East concrete piers & abutments
	for bx in [-110.0, 110.0]:
		var cz_b := 10.0 + 12.0 * sin(bx * 0.012)
		var is_west: bool = (bx < 0.0)
		add_vert.call(Vector3(bx + 7.0, 0.35, cz_b + 9.0), Vector3(1.0, 0.0, 0.0), 3.4, 4.2, true, 0.90, is_west)
		add_vert.call(Vector3(bx - 7.0, 0.35, cz_b + 9.0), Vector3(-1.0, 0.0, 0.0), 3.4, 4.2, true, 0.90, is_west)
		add_vert.call(Vector3(bx, 0.45, cz_b + 21.5), Vector3(0.0, 0.0, 1.0), 10.0, 3.6, true, 0.86, is_west)
		add_vert.call(Vector3(bx + 7.0, 0.35, cz_b - 9.0), Vector3(1.0, 0.0, 0.0), 3.4, 4.2, false, 0.80, false)
		add_vert.call(Vector3(bx - 7.0, 0.35, cz_b - 9.0), Vector3(-1.0, 0.0, 0.0), 3.4, 4.2, false, 0.80, false)

	# Vertical rust/damp decals dynamically aligned to PlavniHall real AABB walls
	var pl_hall := parent.find_child("PlavniHall", true, false) as Node3D
	var pl_bb := _compute_node_aabb(pl_hall) if pl_hall != null else AABB()
	if pl_bb.size.length_squared() > 1.0:
		var pc := pl_bb.get_center()
		var pgy := pl_bb.position.y
		add_vert.call(Vector3(pc.x, pgy + 5.2, pl_bb.position.z), Vector3(0.0, 0.0, -1.0), 10.0, 8.8, true, 0.86, true)
		add_vert.call(Vector3(pl_bb.position.x, pgy + 4.8, pc.z), Vector3(-1.0, 0.0, 0.0), 9.5, 8.4, true, 0.84, true)
		add_vert.call(Vector3(pl_bb.position.x, pgy + 2.8, pc.z + 12.0), Vector3(-1.0, 0.0, 0.0), 10.0, 5.6, false, 0.80, false)
	else:
		var pl_gy := float(height_fn.call(42.0, 165.0))
		add_vert.call(Vector3(42.0, pl_gy + 4.6, 128.0), Vector3(0.0, 0.0, -1.0), 9.0, 8.2, true, 0.82, true)
		add_vert.call(Vector3(-14.0, pl_gy + 3.2, 165.0), Vector3(-1.0, 0.0, 0.0), 8.5, 7.0, false, 0.78, false)

	var ct_gy := float(height_fn.call(-68.0, -273.0))
	add_vert.call(Vector3(-68.0, ct_gy + 4.5, -259.0), Vector3(0.0, 0.0, 1.0), 7.8, 8.2, true, 0.80, false)
	var fac_gy := float(height_fn.call(-105.0, -245.0))
	add_vert.call(Vector3(-105.0, fac_gy + 5.2, -214.0), Vector3(0.0, 0.0, 1.0), 9.5, 8.6, true, 0.80, false)
	var nh_gy := float(height_fn.call(-160.0, -120.0))
	add_vert.call(Vector3(-140.0, nh_gy + 4.4, -120.0), Vector3(1.0, 0.0, 0.0), 7.0, 7.2, true, 0.78, false)


const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")


static func _build_reflection_probes(parent: Node3D, base_y: float) -> void:
	var probes_root := Node3D.new()
	probes_root.name = "PromzonaReflectionProbes"
	parent.add_child(probes_root)

	var p_canal := ReflectionProbe.new()
	p_canal.name = "PromzonaReflectionProbe_RiverCanal"
	p_canal.position = Vector3(0.0, base_y + 10.0, 48.0)
	p_canal.size = Vector3(520.0, 44.0, 320.0)
	p_canal.intensity = 1.12
	p_canal.max_distance = 360.0
	p_canal.blend_distance = 18.0
	p_canal.interior = false
	p_canal.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p_canal.update_mode = ReflectionProbe.UPDATE_ONCE
	p_canal.box_projection = true
	p_canal.enable_shadows = false
	p_canal.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p_canal, true)
	probes_root.add_child(p_canal)

	var p_yard := ReflectionProbe.new()
	p_yard.name = "PromzonaReflectionProbe_IndustrialYard"
	p_yard.position = Vector3(10.0, base_y + 12.0, -195.0)
	p_yard.size = Vector3(420.0, 46.0, 240.0)
	p_yard.intensity = 1.00
	p_yard.max_distance = 300.0
	p_yard.blend_distance = 16.0
	p_yard.interior = false
	p_yard.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p_yard.update_mode = ReflectionProbe.UPDATE_ONCE
	p_yard.box_projection = true
	p_yard.enable_shadows = false
	p_yard.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p_yard, true)
	probes_root.add_child(p_yard)


static func sync_to_sun_and_quality(level: Node3D, sun: DirectionalLight3D,
		weather: int, qlevel: int, eco_mode: bool) -> void:
	if level == null or not is_instance_valid(level):
		return
	var is_low := (qlevel == QualityManager.Level.LOW) or eco_mode

	var sun_to_sky := Vector3(0.68, 0.41, 0.61).normalized()
	var sun_col := Color(1.0, 0.90, 0.74)
	if sun != null and is_instance_valid(sun):
		sun_to_sky = sun.global_transform.basis.z.normalized()
		sun_col = sun.light_color

	var alpha_scale := 1.0
	var mist_cool := Color(0.74, 0.82, 0.90)
	var mist_warm := Color(0.98, 0.89, 0.74)
	match weather:
		1: # Rain
			alpha_scale = 0.65
			mist_cool = Color(0.58, 0.66, 0.74)
			mist_warm = Color(0.70, 0.75, 0.80)
		2: # Storm
			alpha_scale = 0.50
			mist_cool = Color(0.36, 0.42, 0.52)
			mist_warm = Color(0.46, 0.52, 0.60)
		3: # Night
			alpha_scale = 0.32
			mist_cool = Color(0.14, 0.22, 0.36)
			mist_warm = Color(0.22, 0.30, 0.46)
		4: # Dust
			alpha_scale = 0.45
			mist_cool = Color(0.76, 0.66, 0.50)
			mist_warm = Color(0.92, 0.78, 0.56)

	var mist_node := level.find_child("PromzonaGroundMist", true, false) as MultiMeshInstance3D
	var mmat: ShaderMaterial = null
	if mist_node != null and mist_node.material_override is ShaderMaterial:
		mmat = mist_node.material_override as ShaderMaterial
	elif _mist_mat != null:
		mmat = _mist_mat
	if mmat != null:
		mmat.set_shader_parameter("sun_dir", sun_to_sky)
		mmat.set_shader_parameter("mist_alpha_scale", alpha_scale)
		mmat.set_shader_parameter("mist_color_cool", mist_cool)
		mmat.set_shader_parameter("mist_color_warm", mist_warm)

	var water_node := level.find_child("Water", true, false) as MeshInstance3D
	var wmat: ShaderMaterial = null
	if water_node != null and water_node.mesh != null and water_node.mesh.get_surface_count() > 0:
		var sm := water_node.mesh.surface_get_material(0)
		if sm is ShaderMaterial and (sm as ShaderMaterial).shader != null \
				and (sm as ShaderMaterial).shader.resource_path.ends_with("promzona_river_water.gdshader"):
			wmat = sm as ShaderMaterial
	if wmat == null and _water_mat != null:
		wmat = _water_mat
	if wmat != null:
		wmat.set_shader_parameter("sun_direction", -sun_to_sky)
		wmat.set_shader_parameter("sun_color", sun_col)
		wmat.set_shader_parameter("rain_wetness", 0.95 if weather == 2 else (0.78 if weather == 1 else 0.0))

	var decals := level.find_child("PromzonaSlabWeatherDecals", true, false)
	if decals != null:
		for ch in decals.get_children():
			var d := ch as Decal
			if d != null:
				d.visible = (not is_low) or bool(d.get_meta("hero", true))
