class_name OilRigAaaVisuals
extends RefCounted
## Phase 2.5 AAA Mobile Visual Pass helper for Oil Rig (iOS Metal, 60 FPS).
## - Authored-UV steel PBR shader with matte weathered rust (0.88), painted marine
##   metal (0.38), ocean splash zone, and wet steel deck puddles / iridescent oil slicks.
## - Deep North Sea ocean upgrade with exact piling/caisson/tanker foam rings and a
##   compact 512x512 R8 outer_foam_mask for distant satellite rigs & tankers.
## - 4 UPDATE_ONCE box-projected ReflectionProbes for crisp puddle & steel reflections.
## - Batched MultiMesh red aviation beacons & warm sodium industrial floodlights with
##   selective AgX bloom + 9 budgeted shadowless OmniLight3Ds (2 flickering flares).

const STEEL_PBR_SHADER := preload("res://shaders/oilrig_steel_pbr.gdshader")
const BEACON_DOME_SHADER := preload("res://shaders/oilrig_beacon_dome.gdshader")
const BEACON_GLOW_SHADER := preload("res://shaders/oilrig_beacon_glow.gdshader")
const FLARE_SMOKE_SHADER := preload("res://shaders/ruins_plume_fx.gdshader")
const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")
const FLAME_OUTER_MAT_PATH := "res://maps/oil_rig/materials/flame_outer.tres"
const FLAME_CORE_MAT_PATH := "res://maps/oil_rig/materials/flame.tres"

const DECK_ALB_PATH := "res://maps/oil_rig/textures/atlas_deck_albedo.png"
const DECK_NRM_PATH := "res://maps/oil_rig/textures/atlas_deck_normal.png"
const DECK_ORM_PATH := "res://maps/oil_rig/textures/atlas_deck_orm.png"
const STRUCT_ALB_PATH := "res://maps/oil_rig/textures/atlas_structures_albedo.png"
const STRUCT_NRM_PATH := "res://maps/oil_rig/textures/atlas_structures_normal.png"
const STRUCT_ORM_PATH := "res://maps/oil_rig/textures/atlas_structures_orm.png"

const OUTER_FOAM_SIZE := 512
const OUTER_FOAM_WORLD := 2600.0

static var _agx_lut: GradientTexture1D = null
static var _deck_pbr_mat: ShaderMaterial = null
static var _struct_pbr_mat: ShaderMaterial = null
static var _floodlight_mat: StandardMaterial3D = null
static var _emissive_mat: StandardMaterial3D = null
static var _post_steel_mat: StandardMaterial3D = null
static var _beacon_dome_mat: ShaderMaterial = null
static var _beacon_glow_mat: ShaderMaterial = null
static var _outer_foam_tex: ImageTexture = null


static func clear_static_caches() -> void:
	_agx_lut = null
	_deck_pbr_mat = null
	_struct_pbr_mat = null
	_floodlight_mat = null
	_emissive_mat = null
	_post_steel_mat = null
	_beacon_dome_mat = null
	_beacon_glow_mat = null
	_outer_foam_tex = null


static func get_north_sea_agx_lut() -> GradientTexture1D:
	if _agx_lut != null:
		return _agx_lut
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.48, 0.80, 1.0])
	grad.colors = PackedColorArray([
		Color(0.012, 0.022, 0.038, 1.0),
		Color(0.140, 0.174, 0.212, 1.0),
		Color(0.490, 0.502, 0.510, 1.0),
		Color(0.840, 0.832, 0.808, 1.0),
		Color(0.996, 0.980, 0.946, 1.0),
	])
	var tex := GradientTexture1D.new()
	tex.width = 256
	tex.gradient = grad
	_agx_lut = tex
	return _agx_lut


static func _make_steel_pbr_material(is_deck: bool, is_low: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = STEEL_PBR_SHADER
	mat.resource_name = "MAT_Deck" if is_deck else "MAT_Structures"
	mat.set_meta("is_opaque_pbr", true)
	if is_deck:
		mat.set_shader_parameter("albedo_tex", load(DECK_ALB_PATH) as Texture2D)
		mat.set_shader_parameter("normal_tex", load(DECK_NRM_PATH) as Texture2D)
		mat.set_shader_parameter("orm_tex", load(DECK_ORM_PATH) as Texture2D)
		mat.set_shader_parameter("is_deck_atlas", true)
		mat.set_shader_parameter("puddle_coverage", 0.34 if is_low else 0.52)
		mat.set_shader_parameter("oil_slick_strength", 0.38 if is_low else 0.60)
		mat.set_shader_parameter("normal_strength", 0.95)
		mat.set_shader_parameter("ao_strength", 0.64)
	else:
		mat.set_shader_parameter("albedo_tex", load(STRUCT_ALB_PATH) as Texture2D)
		mat.set_shader_parameter("normal_tex", load(STRUCT_NRM_PATH) as Texture2D)
		mat.set_shader_parameter("orm_tex", load(STRUCT_ORM_PATH) as Texture2D)
		mat.set_shader_parameter("is_deck_atlas", false)
		mat.set_shader_parameter("puddle_coverage", 0.28 if is_low else 0.42)
		mat.set_shader_parameter("oil_slick_strength", 0.32 if is_low else 0.50)
		mat.set_shader_parameter("normal_strength", 1.0)
		mat.set_shader_parameter("ao_strength", 0.62)
	mat.set_shader_parameter("rust_roughness", 0.88)
	mat.set_shader_parameter("paint_roughness", 0.38)
	mat.set_shader_parameter("rain_wetness", 0.0)
	mat.set_shader_parameter("splash_height", 10.5)
	return mat


static func _ensure_materials(is_low: bool) -> void:
	if _deck_pbr_mat == null:
		_deck_pbr_mat = _make_steel_pbr_material(true, is_low)
	if _struct_pbr_mat == null:
		_struct_pbr_mat = _make_steel_pbr_material(false, is_low)
	if _floodlight_mat == null:
		_floodlight_mat = StandardMaterial3D.new()
		_floodlight_mat.resource_name = "MAT_Light"
		_floodlight_mat.albedo_color = Color(1.0, 0.78, 0.42, 1.0)
		_floodlight_mat.emission_enabled = true
		_floodlight_mat.emission = Color(1.0, 0.74, 0.34, 1.0)
		_floodlight_mat.emission_energy_multiplier = 4.4
		_floodlight_mat.roughness = 0.18
		_floodlight_mat.metallic = 0.12
		_floodlight_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _emissive_mat == null:
		_emissive_mat = StandardMaterial3D.new()
		_emissive_mat.resource_name = "MAT_Emissive"
		_emissive_mat.albedo_color = Color(1.0, 0.36, 0.04, 1.0)
		_emissive_mat.emission_enabled = true
		_emissive_mat.emission = Color(1.0, 0.34, 0.03, 1.0)
		_emissive_mat.emission_energy_multiplier = 5.0
		_emissive_mat.roughness = 0.32
		_emissive_mat.metallic = 0.0
		_emissive_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _post_steel_mat == null:
		_post_steel_mat = StandardMaterial3D.new()
		_post_steel_mat.resource_name = "MAT_Post"
		_post_steel_mat.albedo_texture = load(STRUCT_ALB_PATH) as Texture2D
		_post_steel_mat.normal_enabled = true
		_post_steel_mat.normal_scale = 0.85
		_post_steel_mat.normal_texture = load(STRUCT_NRM_PATH) as Texture2D
		_post_steel_mat.ao_enabled = true
		_post_steel_mat.ao_texture = load(STRUCT_ORM_PATH) as Texture2D
		_post_steel_mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		_post_steel_mat.roughness = 0.40
		_post_steel_mat.metallic = 0.25
		_post_steel_mat.metallic_specular = 0.58
		_post_steel_mat.uv1_scale = Vector3(0.25, 0.25, 1.0)
		_post_steel_mat.uv1_offset = Vector3(0.5, 0.0, 0.0)
		_post_steel_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_post_steel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


static func apply_pbr_materials(map_instance: Node3D, is_low: bool) -> int:
	if map_instance == null or not is_instance_valid(map_instance):
		return 0
	_ensure_materials(is_low)
	var flame_outer: Material = load(FLAME_OUTER_MAT_PATH) as Material
	var flame_core: Material = load(FLAME_CORE_MAT_PATH) as Material
	var shared := {
		"MAT_Structures": _struct_pbr_mat,
		"MAT_Deck": _deck_pbr_mat,
		"MAT_Emissive": _emissive_mat,
		"MAT_FlameCore": flame_core,
		"MAT_Light": _floodlight_mat,
	}
	var applied := 0
	for child in map_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for surface in range(mi.mesh.get_surface_count()):
			if mi.name == "MS_flare_emissive" and surface == 0 and flame_outer != null:
				mi.set_surface_override_material(surface, flame_outer)
				applied += 1
				continue
			var src: Material = mi.get_surface_override_material(surface)
			if src == null:
				src = mi.mesh.surface_get_material(surface)
			if src == null:
				continue
			var key := String(src.resource_name)
			if shared.has(key):
				mi.set_surface_override_material(surface, shared[key])
				applied += 1

	var posts := map_instance.find_child("RailPosts", true, false) as MultiMeshInstance3D
	if posts != null and _post_steel_mat != null:
		posts.material_override = _post_steel_mat
		applied += 1
	return applied


static func _foam_size() -> int:
	return 256 if ((OS.get_name() in ["iOS", "Android"]) or OS.has_feature("mobile") or OS.has_environment("QA_SIMULATE_IOS")) else OUTER_FOAM_SIZE


static func _stamp_foam_ring_bytes(buf: PackedByteArray, sz: int, wx: float, wz: float, radius_m: float, ring_w_m: float) -> void:
	var half := OUTER_FOAM_WORLD * 0.5
	var px_per_m := float(sz) / OUTER_FOAM_WORLD
	var cx := (wx + half) * px_per_m
	var cz := (wz + half) * px_per_m
	var r_px := radius_m * px_per_m
	var w_px := maxf(ring_w_m * px_per_m, 1.8)
	var span := int(ceil(r_px + w_px + 2.0))
	var x0 := maxi(0, int(floor(cx)) - span)
	var x1 := mini(sz - 1, int(ceil(cx)) + span)
	var z0 := maxi(0, int(floor(cz)) - span)
	var z1 := mini(sz - 1, int(ceil(cz)) + span)
	for iz in range(z0, z1 + 1):
		var dz := float(iz) + 0.5 - cz
		var dz2 := dz * dz
		var row := iz * sz
		for ix in range(x0, x1 + 1):
			var dx := float(ix) + 0.5 - cx
			var d := sqrt(dx * dx + dz2) - r_px
			if d < -r_px - 1.0 or d > w_px:
				continue
			var val := 0.0
			if d <= 0.6:
				val = 0.92
			else:
				var t := clampf(1.0 - (d - 0.6) / w_px, 0.0, 1.0)
				val = t * t * 0.88
			var byte_val := clampi(int(val * 255.0), 0, 255)
			var idx := row + ix
			if byte_val > buf[idx]:
				buf[idx] = byte_val


static func _build_outer_foam_texture(map_instance: Node3D) -> ImageTexture:
	if _outer_foam_tex != null:
		return _outer_foam_tex
	var sz := _foam_size()
	var buf := PackedByteArray()
	buf.resize(sz * sz)
	buf.fill(0)

	if map_instance != null and is_instance_valid(map_instance):
		var modules := map_instance.get_node_or_null("Modules")
		var ring := map_instance.get_node_or_null("ExpandedOffshoreRing")
		var containers: Array[Node] = []
		if modules != null:
			containers.append(modules)
		if ring != null:
			containers.append(ring)

		for cont in containers:
			for ch in cont.get_children():
				var n3 := ch as Node3D
				if n3 == null:
					continue
				var nm := String(n3.name)
				var is_distant_plat := nm.begins_with("Platform_core_3") or nm.begins_with("SatelliteRig_")
				var is_distant_ship := nm.begins_with("Tanker_38") or nm.begins_with("Tanker_39") or nm.begins_with("OffshoreTanker_")
				if is_distant_plat:
					var xf := n3.global_transform
					var r_scale := maxf(xf.basis.x.length(), 0.25)
					for corner: Vector3 in [Vector3(89.6, 0.0, 89.6), Vector3(-89.6, 0.0, 89.6), Vector3(89.6, 0.0, -89.6), Vector3(-89.6, 0.0, -89.6)]:
						var wp: Vector3 = xf * corner
						_stamp_foam_ring_bytes(buf, sz, wp.x, wp.z, 11.2 * r_scale, 10.5)
					for side_p: Vector3 in [
						Vector3(77.0, 0.0, 15.4), Vector3(77.0, 0.0, 46.2), Vector3(77.0, 0.0, -15.4), Vector3(77.0, 0.0, -46.2),
						Vector3(-77.0, 0.0, 15.4), Vector3(-77.0, 0.0, 46.2), Vector3(-77.0, 0.0, -15.4), Vector3(-77.0, 0.0, -46.2),
						Vector3(15.4, 0.0, 77.0), Vector3(46.2, 0.0, 77.0), Vector3(-15.4, 0.0, 77.0), Vector3(-46.2, 0.0, 77.0),
						Vector3(15.4, 0.0, -77.0), Vector3(46.2, 0.0, -77.0), Vector3(-15.4, 0.0, -77.0), Vector3(-46.2, 0.0, -77.0),
					]:
						var sp: Vector3 = xf * side_p
						_stamp_foam_ring_bytes(buf, sz, sp.x, sp.z, 4.5 * r_scale, 8.5)
				elif is_distant_ship:
					var sxf := n3.global_transform
					var sh_r := maxf(sxf.basis.z.length(), 0.25)
					for lx: float in [-52.0, -26.0, 0.0, 26.0, 46.0]:
						var wp: Vector3 = sxf * Vector3(lx, 0.0, 0.0)
						_stamp_foam_ring_bytes(buf, sz, wp.x, wp.z, 11.5 * sh_r, 11.0)

	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_R8, buf)
	img.generate_mipmaps()
	_outer_foam_tex = ImageTexture.create_from_image(img)
	return _outer_foam_tex


static func upgrade_ocean(map_instance: Node3D, sun: DirectionalLight3D, weather: int, _is_low: bool) -> void:
	if map_instance == null or not is_instance_valid(map_instance):
		return
	var ocean := map_instance.find_child("Ocean", true, false) as MeshInstance3D
	if ocean == null:
		return
	var smat := ocean.material_override as ShaderMaterial
	if smat == null:
		return
	var foam_tex := _build_outer_foam_texture(map_instance)
	smat.set_shader_parameter("outer_foam_mask", foam_tex)
	smat.set_shader_parameter("outer_foam_world_size", OUTER_FOAM_WORLD)
	smat.set_shader_parameter("use_legacy_foam_mask", false)
	smat.set_shader_parameter("water_quality", int(QualityManager.get_value("water_quality", 1)))
	_sync_ocean_lighting(smat, sun, weather)


static func _sync_ocean_lighting(smat: ShaderMaterial, sun: DirectionalLight3D, weather: int) -> void:
	if smat == null:
		return
	var sun_to_sky := Vector3(-0.72, 0.41, -0.56).normalized()
	var sun_col := Color(1.0, 0.92, 0.80)
	if sun != null and is_instance_valid(sun):
		sun_to_sky = sun.global_transform.basis.z.normalized()
		sun_col = sun.light_color
	var rain_wet := 0.85 if (weather == 1 or weather == 2) else 0.0
	var deep := Color(0.006, 0.022, 0.046)
	var shallow := Color(0.015, 0.056, 0.088)
	var zenith := Color(0.14, 0.28, 0.46)
	var horizon := Color(0.46, 0.59, 0.72)
	match weather:
		1:
			zenith = Color(0.20, 0.27, 0.36)
			horizon = Color(0.46, 0.53, 0.60)
		2:
			deep = Color(0.003, 0.012, 0.026)
			shallow = Color(0.010, 0.038, 0.058)
			zenith = Color(0.10, 0.15, 0.24)
			horizon = Color(0.28, 0.34, 0.42)
		3:
			deep = Color(0.002, 0.008, 0.020)
			shallow = Color(0.006, 0.022, 0.044)
			zenith = Color(0.04, 0.08, 0.16)
			horizon = Color(0.10, 0.15, 0.24)
	smat.set_shader_parameter("deep_color", deep)
	smat.set_shader_parameter("shallow_color", shallow)
	smat.set_shader_parameter("sky_zenith_color", zenith)
	smat.set_shader_parameter("sky_horizon_color", horizon)
	smat.set_shader_parameter("sun_dir", sun_to_sky)
	smat.set_shader_parameter("sun_color", sun_col)
	smat.set_shader_parameter("rain_wetness", rain_wet)


static func _build_reflection_probes(root: Node3D, is_low: bool) -> void:
	var probes_root := Node3D.new()
	probes_root.name = "OilRigReflectionProbes"
	root.add_child(probes_root)

	var specs := [
		{"name": "OilRigProbe_TankerCenter", "pos": Vector3(0.0, 34.0, 0.0), "size": Vector3(140.0, 82.0, 140.0), "intensity": 1.25, "hero": true},
		{"name": "OilRigProbe_PlatformSW", "pos": Vector3(-157.5, 138.0, 157.5), "size": Vector3(220.0, 136.0, 220.0), "intensity": 1.18, "hero": true},
		{"name": "OilRigProbe_PlatformSE", "pos": Vector3(157.5, 138.0, 157.5), "size": Vector3(220.0, 136.0, 220.0), "intensity": 1.18, "hero": false},
		{"name": "OilRigProbe_PlatformNorth", "pos": Vector3(0.0, 128.0, -157.5), "size": Vector3(530.0, 148.0, 230.0), "intensity": 1.12, "hero": false},
	]
	for sp in specs:
		var p := ReflectionProbe.new()
		p.name = String(sp["name"])
		p.position = sp["pos"] as Vector3
		p.size = sp["size"] as Vector3
		p.intensity = float(sp["intensity"])
		p.max_distance = 320.0
		p.interior = false
		p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		p.ambient_color = Color(0.42, 0.56, 0.72, 1.0)
		p.ambient_color_energy = 0.34
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.box_projection = true
		p.enable_shadows = false
		p.blend_distance = 14.0
		p.cull_mask = 1
		var hero := bool(sp["hero"])
		p.set_meta("hero", hero)
		ReflectionProbeStaggerScript.register_probe(p, hero or (not is_low))
		probes_root.add_child(p)


static func _build_beacons_and_floodlights(root: Node3D, map_instance: Node3D) -> void:
	if map_instance == null or not is_instance_valid(map_instance):
		return
	var bl_root := Node3D.new()
	bl_root.name = "OilRigBeaconsAndLights"
	root.add_child(bl_root)

	var entries: Array[Dictionary] = []
	var phase_seq := 0.0
	var add_light := func(pos: Vector3, dome_scale: float, halo_scale: float, freq: float, hdr: float, cmix: float) -> void:
		entries.append({
			"pos": pos,
			"dome_scale": dome_scale,
			"halo_scale": halo_scale,
			"custom": Color(phase_seq, freq, hdr, cmix),
		})
		phase_seq += 1.37

	var modules := map_instance.get_node_or_null("Modules")
	var ring := map_instance.get_node_or_null("ExpandedOffshoreRing")
	var flare_world_pts: Array[Vector3] = []

	if modules != null:
		for ch in modules.get_children():
			var n3 := ch as Node3D
			if n3 == null:
				continue
			var nm := String(n3.name)
			var xf := n3.global_transform
			if nm.begins_with("Derrick_"):
				# Aviation red crown strobe + 2 mid-tower red obstruction beacons.
				add_light.call(xf * Vector3(0.0, 70.1, 0.0), 1.15, 13.5, 3.2, 7.2, 0.0)
				add_light.call(xf * Vector3(6.8, 38.0, 6.8), 0.65, 7.5, 2.8, 5.8, 0.0)
				add_light.call(xf * Vector3(-6.8, 38.0, -6.8), 0.65, 7.5, 2.8, 5.8, 0.0)
			elif nm.begins_with("Crane_"):
				add_light.call(xf * Vector3(43.0, 55.4, 0.0), 0.95, 10.5, 3.0, 6.8, 0.0)
			elif nm.begins_with("Helipad_"):
				for ang_i in range(4):
					var ang := PI * 0.25 + float(ang_i) * PI * 0.5
					var rp := Vector3(0.5 + cos(ang) * 17.5, 40.8, sin(ang) * 17.5)
					add_light.call(xf * rp, 0.55, 5.6, 2.2, 5.2, 0.0)
					var wp := Vector3(0.5 + cos(ang + 0.35) * 17.2, 40.8, sin(ang + 0.35) * 17.2)
					add_light.call(xf * wp, 0.48, 6.4, 0.0, 3.8, 1.0)
			elif nm.begins_with("Flare_"):
				var fp := xf * Vector3(55.0, 79.0, 0.0)
				flare_world_pts.append(fp)
				add_light.call(fp, 0.01, 22.0, 0.0, 5.4, 0.72)
			elif nm in ["Platform_core_01", "Platform_core_07", "Platform_core_14", "Platform_core_20"]:
				# Upper outer corner red obstruction lights mounted on light hoods + real perimeter floodlights.
				for corner: Vector3 in [Vector3(81.2, 53.9, 81.2), Vector3(-81.2, 53.9, 81.2), Vector3(81.2, 53.9, -81.2), Vector3(-81.2, 53.9, -81.2)]:
					add_light.call(xf * corner, 0.58, 8.2, 2.6, 6.2, 0.0)
				for fp_pos: Vector3 in [
					Vector3(84.0, 40.3, 70.0), Vector3(84.0, 40.3, 42.0), Vector3(84.0, 40.3, 14.0),
					Vector3(84.0, 40.3, -14.0), Vector3(84.0, 40.3, -42.0), Vector3(84.0, 40.3, -70.0),
					Vector3(-84.0, 40.3, 70.0), Vector3(-84.0, 40.3, 42.0), Vector3(-84.0, 40.3, 14.0),
					Vector3(-84.0, 40.3, -14.0), Vector3(-84.0, 40.3, -42.0), Vector3(-84.0, 40.3, -70.0),
					Vector3(70.0, 40.3, 84.0), Vector3(42.0, 40.3, 84.0), Vector3(14.0, 40.3, 84.0),
					Vector3(-14.0, 40.3, 84.0), Vector3(-42.0, 40.3, 84.0), Vector3(-70.0, 40.3, 84.0),
					Vector3(70.0, 40.3, -84.0), Vector3(42.0, 40.3, -84.0), Vector3(14.0, 40.3, -84.0),
					Vector3(-14.0, 40.3, -84.0), Vector3(-42.0, 40.3, -84.0), Vector3(-70.0, 40.3, -84.0),
				]:
					add_light.call(xf * fp_pos, 0.52, 7.6, 0.0, 3.8, 1.0)
			elif nm == "Tanker_31":
				# Real mast & bridge-wing aviation beacons only (no floating mid-air orbs).
				add_light.call(xf * Vector3(-68.0, 42.7, 0.0), 0.92, 10.5, 3.1, 6.8, 0.0)
				add_light.call(xf * Vector3(-68.0, 29.8, 10.5), 0.56, 6.4, 2.6, 5.4, 0.0)
				add_light.call(xf * Vector3(-68.0, 29.8, -10.5), 0.56, 6.4, 2.6, 5.4, 0.0)
				add_light.call(xf * Vector3(51.0, 34.4, 0.0), 0.72, 8.2, 2.9, 6.0, 0.0)
				# Bridge exterior warm work floodlights attached to superstructure face.
				add_light.call(xf * Vector3(-61.5, 29.2, 8.8), 0.45, 6.2, 0.0, 3.6, 1.0)
				add_light.call(xf * Vector3(-61.5, 29.2, -8.8), 0.45, 6.2, 0.0, 3.6, 1.0)
			elif nm.begins_with("Skybridge_"):
				for bx: float in [-30.0, 30.0]:
					add_light.call(xf * Vector3(bx, 47.0, 6.0), 0.45, 5.8, 0.0, 3.6, 1.0)
					add_light.call(xf * Vector3(bx, 47.0, -6.0), 0.45, 5.8, 0.0, 3.6, 1.0)
			elif nm.begins_with("Platform_core_3"):
				add_light.call(xf * Vector3(0.0, 60.0, 0.0), 1.15, 14.0, 2.4, 6.2, 0.0)
			elif nm.begins_with("Tanker_38") or nm.begins_with("Tanker_39"):
				add_light.call(xf * Vector3(-68.0, 43.0, 0.0), 1.05, 12.0, 2.7, 6.0, 0.0)

	if ring != null:
		for ch in ring.get_children():
			var n3 := ch as Node3D
			if n3 == null:
				continue
			var nm := String(n3.name)
			if nm.begins_with("SatelliteRig_"):
				var placed_sat := false
				for sub in n3.get_children():
					var sn := String(sub.name)
					if sub is Node3D and sn.to_lower().contains("derrick"):
						add_light.call((sub as Node3D).global_transform * Vector3(0.0, 70.1, 0.0), 1.15, 15.0, 2.3, 6.6, 0.0)
						placed_sat = true
					elif sub is Node3D and sn.to_lower().contains("crane"):
						add_light.call((sub as Node3D).global_transform * Vector3(43.0, 55.4, 0.0), 1.05, 13.5, 2.3, 6.4, 0.0)
						placed_sat = true
				if not placed_sat:
					add_light.call(n3.global_transform * Vector3(0.0, 146.0, 0.0), 1.10, 14.0, 2.3, 6.4, 0.0)
			elif nm.begins_with("OffshoreTanker_"):
				add_light.call(n3.global_transform * Vector3(-68.0, 43.0, 0.0), 1.05, 12.0, 2.8, 6.0, 0.0)

	if _beacon_dome_mat == null:
		_beacon_dome_mat = ShaderMaterial.new()
		_beacon_dome_mat.shader = BEACON_DOME_SHADER
		_beacon_dome_mat.set_shader_parameter("brightness_scale", 1.0)
	if _beacon_glow_mat == null:
		_beacon_glow_mat = ShaderMaterial.new()
		_beacon_glow_mat.shader = BEACON_GLOW_SHADER
		_beacon_glow_mat.set_shader_parameter("brightness_scale", 1.0)

	var count := entries.size()
	if count > 0:
		var dome_mm := MultiMesh.new()
		dome_mm.transform_format = MultiMesh.TRANSFORM_3D
		dome_mm.use_custom_data = true
		var sph := SphereMesh.new()
		sph.radius = 0.85
		sph.height = 1.70
		sph.radial_segments = 8
		sph.rings = 4
		dome_mm.mesh = sph
		dome_mm.instance_count = count

		var halo_mm := MultiMesh.new()
		halo_mm.transform_format = MultiMesh.TRANSFORM_3D
		halo_mm.use_custom_data = true
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		halo_mm.mesh = qm
		halo_mm.instance_count = count

		for i in range(count):
			var e: Dictionary = entries[i]
			var p: Vector3 = e["pos"] as Vector3
			var ds := float(e["dome_scale"])
			var hs := float(e["halo_scale"])
			var cd: Color = e["custom"] as Color
			dome_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * ds), p))
			dome_mm.set_instance_custom_data(i, cd)
			halo_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * hs), p))
			halo_mm.set_instance_custom_data(i, cd)

		var dome_mmi := MultiMeshInstance3D.new()
		dome_mmi.name = "OilRigBeaconDomes"
		dome_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		dome_mmi.multimesh = dome_mm
		dome_mmi.material_override = _beacon_dome_mat
		dome_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dome_mmi.visibility_range_end = 2200.0
		bl_root.add_child(dome_mmi)

		var halo_mmi := MultiMeshInstance3D.new()
		halo_mmi.name = "OilRigBeaconHalos"
		halo_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		halo_mmi.multimesh = halo_mm
		halo_mmi.material_override = _beacon_glow_mat
		halo_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo_mmi.visibility_range_end = 2200.0
		bl_root.add_child(halo_mmi)

	# Budgeted shadowless warm industrial deck & gas-flare OmniLight3Ds (9 total).
	var omni_root := Node3D.new()
	omni_root.name = "OilRigDeckFloodlights"
	root.add_child(omni_root)

	var omni_specs: Array[Dictionary] = [
		{"name": "Omni_TankerAft", "pos": Vector3(-14.0, 46.5, -4.0), "color": Color(1.0, 0.72, 0.34), "energy": 5.5, "range": 52.0, "hero": true, "flare": false},
		{"name": "Omni_TankerFwd", "pos": Vector3(14.0, 46.0, 4.0), "color": Color(1.0, 0.72, 0.34), "energy": 5.2, "range": 48.0, "hero": true, "flare": false},
		{"name": "Omni_DeckSW", "pos": Vector3(-145.0, 146.0, 157.5), "color": Color(1.0, 0.70, 0.30), "energy": 5.8, "range": 62.0, "hero": true, "flare": false},
		{"name": "Omni_DeckSE", "pos": Vector3(145.0, 146.0, 157.5), "color": Color(1.0, 0.70, 0.30), "energy": 5.6, "range": 60.0, "hero": false, "flare": false},
		{"name": "Omni_DeckNE", "pos": Vector3(145.0, 146.0, -157.5), "color": Color(1.0, 0.70, 0.30), "energy": 5.4, "range": 58.0, "hero": false, "flare": false},
		{"name": "Omni_DeckNW", "pos": Vector3(-145.0, 146.0, -157.5), "color": Color(1.0, 0.70, 0.30), "energy": 5.4, "range": 58.0, "hero": false, "flare": false},
		{"name": "Omni_HangarP3", "pos": Vector3(157.5, 86.0, -110.25), "color": Color(1.0, 0.68, 0.28), "energy": 5.4, "range": 50.0, "hero": false, "flare": false},
	]
	for fi in range(flare_world_pts.size()):
		omni_specs.append({
			"name": "Omni_Flare_%d" % fi,
			"pos": flare_world_pts[fi],
			"color": Color(1.0, 0.44, 0.08),
			"energy": 7.8,
			"range": 86.0,
			"hero": true,
			"flare": true,
		})

	for sp in omni_specs:
		var ol := OmniLight3D.new()
		ol.name = String(sp["name"])
		ol.position = sp["pos"] as Vector3
		ol.light_color = sp["color"] as Color
		var base_e := float(sp["energy"])
		ol.light_energy = base_e
		ol.omni_range = float(sp["range"])
		ol.omni_attenuation = 1.15
		ol.shadow_enabled = false
		ol.distance_fade_enabled = true
		ol.distance_fade_begin = 130.0
		ol.distance_fade_length = 50.0
		var hero := bool(sp["hero"])
		ol.set_meta("hero", hero)
		ol.set_meta("base_energy", base_e)
		ol.set_meta("is_flare_light", bool(sp["flare"]))
		ol.visible = hero
		omni_root.add_child(ol)


static func build_oilrig_aaa_pass(level_root: Node3D, map_instance: Node3D,
		sun: DirectionalLight3D, quality_level: int, eco_mode: bool) -> void:
	if level_root == null or not is_instance_valid(level_root):
		return
	var existing := level_root.get_node_or_null("OilRigAaaVisuals")
	if existing != null:
		existing.queue_free()

	var root := Node3D.new()
	root.name = "OilRigAaaVisuals"
	root.transform = Transform3D.IDENTITY
	level_root.add_child(root)

	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	apply_pbr_materials(map_instance, is_low)
	upgrade_ocean(map_instance, sun, 0, is_low)
	_build_reflection_probes(root, is_low)
	_build_beacons_and_floodlights(root, map_instance)
	_build_flare_smoke_plumes(root, map_instance, is_low)


static func _build_flare_smoke_plumes(root: Node3D, map_instance: Node3D, is_low: bool) -> void:
	if map_instance == null or not is_instance_valid(map_instance):
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rsegs := 10 if is_low else 14
	var hsegs := 10 if is_low else 14
	var r_bot := 2.6
	var r_top := 12.5
	var height := 52.0
	for j in range(hsegs):
		var v0 := float(j) / float(hsegs)
		var v1 := float(j + 1) / float(hsegs)
		var y0 := v0 * height
		var y1 := v1 * height
		var r0 := lerpf(r_bot, r_top, pow(v0, 0.85))
		var r1 := lerpf(r_bot, r_top, pow(v1, 0.85))
		for i in range(rsegs):
			var u0 := float(i) / float(rsegs)
			var u1 := float(i + 1) / float(rsegs)
			var a0 := u0 * TAU; var a1 := u1 * TAU
			var c0 := cos(a0); var s0 := sin(a0)
			var c1 := cos(a1); var s1 := sin(a1)
			var n0 := Vector3(c0, 0.15, s0).normalized()
			var n1 := Vector3(c1, 0.15, s1).normalized()
			var p00 := Vector3(c0 * r0, y0, s0 * r0)
			var p10 := Vector3(c1 * r0, y0, s1 * r0)
			var p11 := Vector3(c1 * r1, y1, s1 * r1)
			var p01 := Vector3(c0 * r1, y1, s0 * r1)
			st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_normal(n1); st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_normal(n0); st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	var plume_mesh := st.commit()

	var f_idx := 0
	for mi_n in map_instance.find_children("MS_flare_emissive", "MeshInstance3D", true, false):
		var mi := mi_n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var wb: AABB = mi.global_transform * mi.mesh.get_aabb()
		var ctr := wb.get_center()
		# Anchor smoke root right inside the upper roaring flare flame so fire->smoke is seamless!
		var anchor := Vector3(ctr.x, lerpf(wb.position.y, wb.end.y, 0.62), ctr.z)
		var smat := ShaderMaterial.new()
		smat.shader = FLARE_SMOKE_SHADER
		smat.set_shader_parameter("smoke_color_base", Color(0.14, 0.12, 0.11))
		smat.set_shader_parameter("smoke_color_tip", Color(0.32, 0.34, 0.36))
		smat.set_shader_parameter("alpha_max", 0.56)
		smat.set_shader_parameter("scroll_speed", 0.65)
		smat.set_shader_parameter("wind_drift", Vector2(24.0, -15.0))
		smat.set_shader_parameter("sway_amp", 2.8)
		smat.set_shader_parameter("phase_seed", float(f_idx) * 3.1 + 0.7)
		smat.set_shader_parameter("warm_base_glow", 1.15)
		smat.set_shader_parameter("warm_color", Color(1.0, 0.42, 0.08))
		var smi := MeshInstance3D.new()
		smi.name = "OilRigFlareSmoke_%d" % f_idx
		smi.mesh = plume_mesh
		smi.material_override = smat
		smi.position = anchor
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visibility_range_end = 1500.0
		smi.custom_aabb = AABB(Vector3(-40.0, -4.0, -40.0), Vector3(80.0, height + 10.0, 80.0))
		root.add_child(smi)
		smi.add_to_group(&"ambient_flare")
		var embers := DestructionFx._emitter(smi, "FlareEmbers", 8 if is_low else 14, 1.85,
				Color.WHITE, DestructionFx._texture("spark"), 3.0, 6.5,
				Vector3(1.9, 1.2, -0.9), 0.11, 0.24, true)
		if embers != null:
			embers.visibility_range_end = 165.0
			embers.visibility_aabb = AABB(Vector3(-12, -3, -12), Vector3(28, 25, 26))
		f_idx += 1


static func sync_to_sun_and_quality(level_root: Node3D, map_instance: Node3D,
		sun: DirectionalLight3D, weather: int, quality_level: int, eco_mode: bool) -> void:
	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	var rain_wet := 0.85 if (weather == 1 or weather == 2) else 0.0
	var b_scale := 1.0
	var omni_mult := 1.0
	match weather:
		1:
			b_scale = 1.24
			omni_mult = 1.15
		2:
			b_scale = 1.48
			omni_mult = 1.32
		3:
			b_scale = 1.60
			omni_mult = 1.42

	var low_steel := is_low or QualityManager.pc_profile() == "performance" \
			or (QualityManager.is_mobile_renderer() and quality_level <= QualityManager.Level.MEDIUM)
	if _deck_pbr_mat != null:
		_deck_pbr_mat.set_shader_parameter("rain_wetness", rain_wet)
		_deck_pbr_mat.set_shader_parameter("puddle_coverage", 0.34 if is_low else 0.52)
		_deck_pbr_mat.set_shader_parameter("low_cost_mode", low_steel)
	if _struct_pbr_mat != null:
		_struct_pbr_mat.set_shader_parameter("rain_wetness", rain_wet)
		_struct_pbr_mat.set_shader_parameter("puddle_coverage", 0.28 if is_low else 0.42)
		_struct_pbr_mat.set_shader_parameter("low_cost_mode", low_steel)
	if _beacon_dome_mat != null:
		_beacon_dome_mat.set_shader_parameter("brightness_scale", b_scale)
	if _beacon_glow_mat != null:
		_beacon_glow_mat.set_shader_parameter("brightness_scale", b_scale)
	if _floodlight_mat != null:
		_floodlight_mat.emission_energy_multiplier = 4.4 * b_scale

	if map_instance != null and is_instance_valid(map_instance):
		var ocean := map_instance.find_child("Ocean", true, false) as MeshInstance3D
		if ocean != null and ocean.material_override is ShaderMaterial:
			var omat := ocean.material_override as ShaderMaterial
			omat.set_shader_parameter("water_quality", int(QualityManager.get_value("water_quality", 1)))
			_sync_ocean_lighting(omat, sun, weather)

	if level_root == null or not is_instance_valid(level_root):
		return
	var probes_root := level_root.find_child("OilRigReflectionProbes", true, false)
	if probes_root != null:
		for ch in probes_root.get_children():
			var p := ch as ReflectionProbe
			if p != null:
				ReflectionProbeStaggerScript.sync_probe_visibility(p, bool(p.get_meta("hero", true)) or (not is_low))

	var omni_root := level_root.find_child("OilRigDeckFloodlights", true, false)
	if omni_root != null:
		for ch in omni_root.get_children():
			var ol := ch as OmniLight3D
			if ol == null:
				continue
			var hero := bool(ol.get_meta("hero", true))
			ol.visible = hero or (not is_low)
			var base_e := float(ol.get_meta("base_energy", 5.0))
			ol.set_meta("weather_mult", omni_mult)
			if not bool(ol.get_meta("is_flare_light", false)):
				ol.light_energy = base_e * omni_mult


static func tick_flare_lights(level_root: Node3D, time_s: float) -> void:
	if level_root == null or not is_instance_valid(level_root):
		return
	var omni_root := level_root.find_child("OilRigDeckFloodlights", true, false)
	if omni_root == null:
		return
	var idx := 0
	for ch in omni_root.get_children():
		var ol := ch as OmniLight3D
		if ol == null or not bool(ol.get_meta("is_flare_light", false)):
			continue
		var base_e := float(ol.get_meta("base_energy", 7.8))
		var w_mult := float(ol.get_meta("weather_mult", 1.0))
		var flick := 0.86 + 0.14 * sin(time_s * 1.9 + float(idx) * 2.1) \
				+ 0.08 * sin(time_s * 4.7 + float(idx) * 0.9)
		ol.light_energy = base_e * w_mult * flick
		idx += 1
