class_name LisAaaVisuals
extends RefCounted
## Phase 2.4 AAA Mobile Visual Pass helper for Forest / Lis (iOS Metal, 60 FPS).
## - Cool alpine sky fill support & blue-slate AgX color grade LUT.
## - Conformed feathered forest dirt trails (zone_flow_paths) with twin worn ruts
##   and rain wetness response (0 extra draw calls beyond the existing ribbon).
## - Batched chunked MultiMesh forest floor undergrowth reusing authored GLB UV
##   prototypes: ferns, mossy rocks, slope-conformed fallen logs, and woodland
##   shrubs — strictly grounded to terrain_playable, clear of gates/river/trails.
## - Subtle golden-alpine additive depth-faded God Rays filtering through real
##   conifer canopy gaps across Z01..Z08 (zero extra VRAM textures).
## - 2 UPDATE_ONCE box-projected ReflectionProbes (river valley + west forest).

const LIGHT_SHAFT_SHADER := preload("res://shaders/light_shaft_additive.gdshader")
const DIRT_TRAIL_SHADER := preload("res://shaders/lis_dirt_trail.gdshader")
const LisWaterMaskScript := preload("res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd")
const ReflectionProbeStaggerScript := preload("res://scripts/util/reflection_probe_stagger.gd")
const ScatterMultiMeshScript := preload("res://maps/lis_forest_freestyle/scripts/scatter_multimesh.gd")

const PROTO_DIR := "res://maps/lis_forest_freestyle/meshes/"
const SCATTER_JSON := "res://maps/lis_forest_freestyle/scatter_transforms.json"
const DIRT_DIFF_PATH := "res://Assets/cc0_textures/brown_mud_leaves_01/brown_mud_leaves_01_diff.jpg"
const DIRT_NOR_PATH := "res://Assets/cc0_textures/brown_mud_leaves_01/brown_mud_leaves_01_nor_gl.jpg"
const DIRT_ARM_PATH := "res://Assets/cc0_textures/brown_mud_leaves_01/brown_mud_leaves_01_arm.jpg"

const TERR_GRID_N := 201
const TERR_HALF := 300.0
const TERR_STEP := 3.0
const DEFAULT_SPAWN := Vector2(-176.0, 205.0)

## Verified conifer canopy-gap beam origins across Z01..Z08 (x, z, top_r, bot_r, height_above_ground, kind, hero).
const CANOPY_GOD_RAY_SPECS: Array[Dictionary] = [
	# Z01 Basecamp pines (hero view)
	{"x": -190.0, "z": 238.0, "top_r": 1.2, "bot_r": 3.4, "h_agl": 15.0, "kind": "canopy", "hero": true},
	{"x": -171.0, "z": 212.0, "top_r": 1.0, "bot_r": 3.0, "h_agl": 14.0, "kind": "clearing", "hero": false},
	# Z02 Sawmill pine grove (directly in backlit canopy_god_rays view)
	{"x": -162.0, "z": 133.0, "top_r": 1.3, "bot_r": 3.8, "h_agl": 16.0, "kind": "canopy", "hero": true},
	{"x": -142.0, "z": 136.0, "top_r": 1.2, "bot_r": 3.6, "h_agl": 15.5, "kind": "canopy", "hero": true},
	{"x": -181.0, "z": 134.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 15.0, "kind": "clearing", "hero": true},
	{"x": -152.0, "z": 152.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 14.5, "kind": "clearing", "hero": false},
	# Z03 River ridge pines
	{"x": -68.0, "z": -12.0, "top_r": 1.2, "bot_r": 3.6, "h_agl": 15.5, "kind": "canopy", "hero": true},
	{"x": -78.0, "z": 6.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 15.0, "kind": "clearing", "hero": false},
	{"x": -48.0, "z": -24.0, "top_r": 1.2, "bot_r": 3.6, "h_agl": 15.5, "kind": "canopy", "hero": true},
	# Z04 Watchtower ridge
	{"x": 176.0, "z": -127.0, "top_r": 1.3, "bot_r": 3.8, "h_agl": 16.0, "kind": "canopy", "hero": true},
	{"x": 168.0, "z": -110.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 14.5, "kind": "clearing", "hero": false},
	# Z05 Cableway slope
	{"x": -96.0, "z": -146.0, "top_r": 1.2, "bot_r": 3.4, "h_agl": 15.0, "kind": "canopy", "hero": false},
	{"x": -50.0, "z": -158.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 14.5, "kind": "clearing", "hero": false},
	# Z06 Ruins pines
	{"x": -207.0, "z": -33.0, "top_r": 1.2, "bot_r": 3.4, "h_agl": 15.5, "kind": "canopy", "hero": false},
	{"x": -186.0, "z": -72.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 15.0, "kind": "clearing", "hero": false},
	{"x": -153.0, "z": -41.0, "top_r": 1.2, "bot_r": 3.4, "h_agl": 15.0, "kind": "canopy", "hero": false},
	# Z07 Treehouse canopy
	{"x": 220.0, "z": 81.0, "top_r": 1.3, "bot_r": 3.6, "h_agl": 16.0, "kind": "canopy", "hero": true},
	{"x": 238.0, "z": 74.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 15.0, "kind": "clearing", "hero": false},
	# Z08 Trestle pines
	{"x": 86.0, "z": 205.0, "top_r": 1.2, "bot_r": 3.4, "h_agl": 15.5, "kind": "canopy", "hero": false},
	{"x": 80.0, "z": 214.0, "top_r": 1.1, "bot_r": 3.2, "h_agl": 14.5, "kind": "clearing", "hero": false},
]

static var _agx_lut: GradientTexture1D = null
static var _dirt_trail_mat: ShaderMaterial = null
static var _god_ray_canopy_mat: ShaderMaterial = null
static var _god_ray_clearing_mat: ShaderMaterial = null
static var _proto_mesh_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _terr_heights: PackedFloat32Array = PackedFloat32Array()
static var _terr_normals: PackedVector3Array = PackedVector3Array()
static var _conifer_points: PackedVector2Array = PackedVector2Array()


static func clear_static_caches() -> void:
	_agx_lut = null
	_dirt_trail_mat = null
	_god_ray_canopy_mat = null
	_god_ray_clearing_mat = null
	_proto_mesh_cache.clear()
	_tex_cache.clear()
	_terr_heights = PackedFloat32Array()
	_terr_normals = PackedVector3Array()
	_conifer_points = PackedVector2Array()


static func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		_tex_cache[path] = null
		return null
	var tex := ResourceLoader.load(path) as Texture2D
	_tex_cache[path] = tex
	return tex


static func get_alpine_agx_lut() -> GradientTexture1D:
	if _agx_lut != null:
		return _agx_lut
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.50, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.015, 0.024, 0.042, 1.0),
		Color(0.155, 0.182, 0.218, 1.0),
		Color(0.495, 0.504, 0.508, 1.0),
		Color(0.842, 0.834, 0.808, 1.0),
		Color(0.992, 0.980, 0.955, 1.0),
	])
	var tex := GradientTexture1D.new()
	tex.width = 256
	tex.gradient = grad
	_agx_lut = tex
	return _agx_lut


static func _build_terrain_sampler(map_root: Node3D) -> void:
	if not _terr_heights.is_empty():
		return
	var shared_h := ScatterMultiMeshScript.get_shared_terrain_heights()
	if shared_h.size() == TERR_GRID_N * TERR_GRID_N:
		_terr_heights = shared_h  # Read-only, packed arrays use copy-on-write.
		var snormals := PackedVector3Array()
		snormals.resize(TERR_GRID_N * TERR_GRID_N)
		var inv_2step := 1.0 / (TERR_STEP * 2.0)
		for iz in range(TERR_GRID_N):
			var iz0 := maxi(iz - 1, 0)
			var iz1 := mini(iz + 1, TERR_GRID_N - 1)
			var row := iz * TERR_GRID_N
			for ix in range(TERR_GRID_N):
				var ix0 := maxi(ix - 1, 0)
				var ix1 := mini(ix + 1, TERR_GRID_N - 1)
				var hc := _terr_heights[row + ix]
				if hc < -900.0:
					snormals[row + ix] = Vector3.UP
					continue
				var hl := _terr_heights[row + ix0]
				var hr := _terr_heights[row + ix1]
				var hd := _terr_heights[iz0 * TERR_GRID_N + ix]
				var hu := _terr_heights[iz1 * TERR_GRID_N + ix]
				if hl < -900.0: hl = hc
				if hr < -900.0: hr = hc
				if hd < -900.0: hd = hc
				if hu < -900.0: hu = hc
				snormals[row + ix] = Vector3((hl - hr) * inv_2step, 1.0, (hd - hu) * inv_2step).normalized()
		_terr_normals = snormals
		return
	var tp := map_root.find_child("terrain_playable", true, false) as MeshInstance3D
	if tp == null or tp.mesh == null or tp.mesh.get_surface_count() == 0:
		return
	var arr := tp.mesh.surface_get_arrays(0)
	if arr.is_empty():
		return
	var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] \
			if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null \
			else PackedVector3Array()
	var heights := PackedFloat32Array()
	heights.resize(TERR_GRID_N * TERR_GRID_N)
	heights.fill(-999.0)
	var normals := PackedVector3Array()
	normals.resize(TERR_GRID_N * TERR_GRID_N)
	normals.fill(Vector3.UP)
	var xf := tp.global_transform if tp.is_inside_tree() else tp.transform
	var n_basis := xf.basis.orthonormalized()
	for i in range(verts.size()):
		var wp := xf * verts[i]
		var ix := roundi((wp.x + TERR_HALF) / TERR_STEP)
		var iz := roundi((wp.z + TERR_HALF) / TERR_STEP)
		if ix >= 0 and ix < TERR_GRID_N and iz >= 0 and iz < TERR_GRID_N:
			var cell := iz * TERR_GRID_N + ix
			if wp.y > heights[cell]:
				heights[cell] = wp.y
				if i < norms.size():
					var wn := (n_basis * norms[i]).normalized()
					normals[cell] = wn if wn.y > 0.0 else Vector3.UP
	_terr_heights = heights
	_terr_normals = normals


static func ensure_terrain_grid(map_root: Node3D) -> void:
	_build_terrain_sampler(map_root)


static func sample_terrain_height(x: float, z: float) -> float:
	if _terr_heights.is_empty() or absf(x) > TERR_HALF or absf(z) > TERR_HALF:
		return -999.0
	var fx := (x + TERR_HALF) / TERR_STEP
	var fz := (z + TERR_HALF) / TERR_STEP
	var ix0 := clampi(int(floor(fx)), 0, TERR_GRID_N - 2)
	var iz0 := clampi(int(floor(fz)), 0, TERR_GRID_N - 2)
	var tx := clampf(fx - float(ix0), 0.0, 1.0)
	var tz := clampf(fz - float(iz0), 0.0, 1.0)
	var i00 := iz0 * TERR_GRID_N + ix0
	var h00 := _terr_heights[i00]
	var h10 := _terr_heights[i00 + 1]
	var h01 := _terr_heights[i00 + TERR_GRID_N]
	var h11 := _terr_heights[i00 + TERR_GRID_N + 1]
	if h00 < -900.0 or h10 < -900.0 or h01 < -900.0 or h11 < -900.0:
		return -999.0
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


static func sample_terrain_normal(x: float, z: float) -> Vector3:
	if _terr_normals.is_empty() or absf(x) > TERR_HALF or absf(z) > TERR_HALF:
		return Vector3.UP
	var fx := (x + TERR_HALF) / TERR_STEP
	var fz := (z + TERR_HALF) / TERR_STEP
	var ix0 := clampi(int(floor(fx)), 0, TERR_GRID_N - 2)
	var iz0 := clampi(int(floor(fz)), 0, TERR_GRID_N - 2)
	var tx := clampf(fx - float(ix0), 0.0, 1.0)
	var tz := clampf(fz - float(iz0), 0.0, 1.0)
	var i00 := iz0 * TERR_GRID_N + ix0
	var n0 := _terr_normals[i00].lerp(_terr_normals[i00 + 1], tx)
	var n1 := _terr_normals[i00 + TERR_GRID_N].lerp(_terr_normals[i00 + TERR_GRID_N + 1], tx)
	var nn := n0.lerp(n1, tz)
	return nn.normalized() if nn.length_squared() > 0.01 else Vector3.UP


static func _load_conifer_points() -> void:
	if not _conifer_points.is_empty():
		return
	var groups: Dictionary = ScatterMultiMeshScript.get_shared_scatter_groups()
	if groups.is_empty():
		var f := FileAccess.open(SCATTER_JSON, FileAccess.READ)
		if f == null:
			return
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			return
		groups = (parsed as Dictionary).get("groups", {})
	var pts := PackedVector2Array()
	for k in ["pine_tall", "pine_mid", "pine_slim", "fir_dense"]:
		var arr: Array = groups.get(k, [])
		for e in arr:
			if e is Array and (e as Array).size() >= 3:
				var bx := float(e[0])
				var by := float(e[1])
				var gz := -by
				if absf(bx) <= 292.0 and absf(gz) <= 292.0:
					pts.append(Vector2(bx, gz))
	_conifer_points = pts


static func _load_proto_mesh(mid: String) -> Mesh:
	if _proto_mesh_cache.has(mid):
		return _proto_mesh_cache[mid] as Mesh
	var best: Mesh = null
	var shared_meshes: Array = ScatterMultiMeshScript.get_shared_proto_meshes(mid)
	if not shared_meshes.is_empty():
		var best_shared_tris := -1
		for sm_v in shared_meshes:
			var m := sm_v as Mesh
			if m == null:
				continue
			var tris := 0
			if m is ArrayMesh:
				var am := m as ArrayMesh
				for s in range(am.get_surface_count()):
					var ilen := am.surface_get_array_index_len(s)
					tris += ilen if ilen > 0 else am.surface_get_array_len(s)
			else:
				tris = m.get_faces().size()
			if tris > best_shared_tris:
				best_shared_tris = tris
				best = m
	if best == null:
		var path := PROTO_DIR + "proto_%s.glb" % mid
		if not ResourceLoader.exists(path):
			_proto_mesh_cache[mid] = null
			return null
		var packed := ResourceLoader.load(path) as PackedScene
		if packed == null:
			_proto_mesh_cache[mid] = null
			return null
		var inst := packed.instantiate()
		var best_tris := -1
		var stack: Array[Node] = [inst]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is MeshInstance3D:
				var m := (cur as MeshInstance3D).mesh
				if m != null:
					var tris := 0
					if m is ArrayMesh:
						var am := m as ArrayMesh
						for s in range(am.get_surface_count()):
							var ilen := am.surface_get_array_index_len(s)
							tris += ilen if ilen > 0 else am.surface_get_array_len(s)
					else:
						tris = m.get_faces().size()
					if tris > best_tris:
						best_tris = tris
						best = m
			for ch in cur.get_children():
				stack.append(ch)
		inst.free()

	if best != null:
		for s in range(best.get_surface_count()):
			var mat := best.surface_get_material(s)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if mid == "fern_02":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.44
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.backlight_enabled = true
					bm.backlight = Color(0.28, 0.42, 0.16)
					bm.metallic = 0.0
					bm.metallic_specular = 0.12
					bm.roughness = 0.86
					bm.albedo_color = Color(0.92, 1.00, 0.84, 1.0)
				elif mid == "shrub_02":
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					bm.alpha_scissor_threshold = 0.46
					bm.cull_mode = BaseMaterial3D.CULL_DISABLED
					bm.backlight_enabled = true
					bm.backlight = Color(0.22, 0.34, 0.12)
					bm.metallic = 0.0
					bm.metallic_specular = 0.12
					bm.roughness = 0.90
				elif mid == "rock_moss_set_01" or mid == "rock_moss_set_02":
					bm.metallic = 0.0
					bm.metallic_specular = 0.16
					bm.roughness = 0.88
				elif mid == "dead_tree_trunk" or mid == "dead_tree_trunk_02":
					bm.metallic = 0.0
					bm.metallic_specular = 0.14
					bm.roughness = 0.90

	_proto_mesh_cache[mid] = best
	return best


static func _collect_exclusions(map_root: Node3D) -> Dictionary:
	var gate_pts := PackedVector2Array()
	var gates := map_root.get_node_or_null("FPVGates")
	if gates != null:
		for ch in gates.get_children():
			if ch is Marker3D:
				var p := (ch as Marker3D).global_position if ch.is_inside_tree() else (ch as Marker3D).position
				gate_pts.append(Vector2(p.x, p.z))

	var struct_rects: Array[Rect2] = []
	var structs := map_root.get_node_or_null("Structures")
	if structs != null:
		for n in structs.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var nm := String(mi.name)
			if "-colonly" in nm or "foundation" in nm.to_lower():
				continue
			var xf := mi.global_transform if mi.is_inside_tree() else mi.transform
			var wa := xf * mi.mesh.get_aabb()
			# Skip giant multi-zone merged meshes (bridges, cableway, trestle) so they don't wipe undergrowth across whole valley.
			if wa.size.x > 46.0 or wa.size.z > 46.0:
				continue
			struct_rects.append(Rect2(wa.position.x - 1.8, wa.position.z - 1.8, wa.size.x + 3.6, wa.size.z + 3.6))

	# Compact Basecamp & Sawmill building pads
	struct_rects.append(Rect2(-228.0, 184.0, 38.0, 26.0))
	struct_rects.append(Rect2(-128.0, 102.0, 58.0, 32.0))
	struct_rects.append(Rect2(184.0, -176.0, 22.0, 22.0))
	# Tutorial west flight strip
	struct_rects.append(Rect2(-268.0, 45.0, 26.0, 205.0))

	return {"gates": gate_pts, "rects": struct_rects}


static func _build_trail_spatial_hash(spine: PackedVector2Array, cell_sz: float = 16.0) -> Dictionary:
	var buckets: Dictionary = {}
	for i in range(spine.size()):
		var p := spine[i]
		var key := Vector2i(floori(p.x / cell_sz), floori(p.y / cell_sz))
		if not buckets.has(key):
			buckets[key] = PackedVector2Array()
		var arr: PackedVector2Array = buckets[key]
		arr.append(p)
		buckets[key] = arr
	return buckets


static func _is_near_trail_hashed(px: float, pz: float, buckets: Dictionary, min_dist_sq: float, cell_sz: float = 16.0) -> bool:
	var cx := floori(px / cell_sz)
	var cz := floori(pz / cell_sz)
	var pt := Vector2(px, pz)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not buckets.has(key):
				continue
			var arr: PackedVector2Array = buckets[key]
			for i in range(arr.size()):
				if pt.distance_squared_to(arr[i]) < min_dist_sq:
					return true
	return false


static func _dist_to_trail_sq(px: float, pz: float, spine: PackedVector2Array) -> float:
	var best_d2 := 1.0e12
	var pt := Vector2(px, pz)
	for i in range(spine.size()):
		var d2 := pt.distance_squared_to(spine[i])
		if d2 < best_d2:
			best_d2 = d2
	return best_d2


static func _is_clear_for_undergrowth(px: float, pz: float, py: float, water_level: float,
		excl: Dictionary, trail_spine: PackedVector2Array, min_trail_dist: float,
		trail_buckets: Dictionary = {}) -> bool:
	if absf(px) > 286.0 or absf(pz) > 286.0:
		return false
	if py < water_level + 2.2:
		return false
	if LisWaterMaskScript.distance_to_water_edge(px, pz) < 5.5:
		return false
	var p2 := Vector2(px, pz)
	if p2.distance_squared_to(DEFAULT_SPAWN) < 132.25: # 11.5 m radius
		return false
	var gates: PackedVector2Array = excl["gates"]
	for i in range(gates.size()):
		if p2.distance_squared_to(gates[i]) < 56.25: # 7.5 m radius
			return false
	var rects: Array[Rect2] = excl["rects"]
	for r in rects:
		if r.has_point(p2):
			return false
	if min_trail_dist > 0.0 and not trail_spine.is_empty():
		var d2_lim := min_trail_dist * min_trail_dist
		if not trail_buckets.is_empty():
			if _is_near_trail_hashed(px, pz, trail_buckets, d2_lim):
				return false
		elif _dist_to_trail_sq(px, pz, trail_spine) < d2_lim:
			return false
	return true


static func _ensure_dirt_trail_material(water_level: float) -> ShaderMaterial:
	if _dirt_trail_mat != null:
		return _dirt_trail_mat
	var mat := ShaderMaterial.new()
	mat.resource_name = "LisDirtTrailMat"
	mat.shader = DIRT_TRAIL_SHADER
	var diff_t := _load_tex(DIRT_DIFF_PATH)
	if diff_t != null:
		mat.set_shader_parameter("tex_dirt_diff", diff_t)
	var nor_t := _load_tex(DIRT_NOR_PATH)
	if nor_t != null:
		mat.set_shader_parameter("tex_dirt_nor", nor_t)
	var arm_t := _load_tex(DIRT_ARM_PATH)
	if arm_t != null:
		mat.set_shader_parameter("tex_dirt_arm", arm_t)
	mat.set_shader_parameter("dirt_tint", Color(0.60, 0.45, 0.30))
	mat.set_shader_parameter("rut_tint", Color(0.32, 0.23, 0.16))
	mat.set_shader_parameter("median_tint", Color(0.34, 0.44, 0.22))
	mat.set_shader_parameter("water_level", water_level)
	mat.set_shader_parameter("rain_wetness", 0.0)
	mat.render_priority = 1
	_dirt_trail_mat = mat
	return _dirt_trail_mat


static func _upgrade_dirt_trails(map_root: Node3D, water_level: float, is_low: bool) -> PackedVector2Array:
	var spine := PackedVector2Array()
	var terrain := map_root.get_node_or_null("Terrain")
	if terrain == null:
		return spine
	var zfp := terrain.find_child("zone_flow_paths", true, false) as MeshInstance3D
	if zfp == null or zfp.mesh == null or zfp.mesh.get_surface_count() == 0:
		return spine

	var arr := zfp.mesh.surface_get_arrays(0)
	if arr.is_empty():
		return spine
	var verts: PackedVector3Array = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var xf := zfp.global_transform if zfp.is_inside_tree() else zfp.transform
	var inv_xf := xf.affine_inverse()

	# Conform dry trail vertices tightly onto terrain_playable to prevent sinking or floating ribbons.
	var by_u: Dictionary = {}
	for i in range(verts.size()):
		var wp := xf * verts[i]
		if wp.y > water_level + 0.5:
			var ty := sample_terrain_height(wp.x, wp.z)
			if ty > -900.0:
				wp.y = clampf(wp.y, ty + 0.025, ty + 0.22)
				verts[i] = inv_xf * wp
		if i < uvs.size() and wp.y > water_level + 1.8:
			var ku := roundi(uvs[i].x * 2.0)
			if not by_u.has(ku):
				by_u[ku] = Vector2(wp.x, wp.z)

	var keys := by_u.keys()
	keys.sort()
	for k in keys:
		spine.append(by_u[k] as Vector2)

	arr[Mesh.ARRAY_VERTEX] = verts
	var conformed := ArrayMesh.new()
	conformed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := _ensure_dirt_trail_material(water_level)
	zfp.mesh = conformed
	zfp.material_override = mat
	zfp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zfp.visibility_range_end = 260.0 if is_low else 360.0
	zfp.visibility_range_end_margin = 30.0
	zfp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return spine


static func _basis_aligned_normal(nrm: Vector3, yaw: float, scale_vec: Vector3, tilt_blend: float) -> Basis:
	var up := Vector3.UP.lerp(nrm.normalized(), tilt_blend).normalized()
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := up.cross(fwd)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	fwd = right.cross(up).normalized()
	return Basis(right * scale_vec.x, up * scale_vec.y, fwd * scale_vec.z)


static func _spawn_chunked_mm(parent: Node3D, prefix: String, mesh: Mesh,
		xfs: Array[Transform3D], chunk_size: float, vis_end: float, fade_margin: float) -> void:
	if mesh == null or xfs.is_empty():
		return
	var buckets: Dictionary = {}
	for xf in xfs:
		var key := Vector2i(floori(xf.origin.x / chunk_size), floori(xf.origin.z / chunk_size))
		if not buckets.has(key):
			var empty: Array[Transform3D] = []
			buckets[key] = empty
		(buckets[key] as Array[Transform3D]).append(xf)

	for key in buckets.keys():
		var list: Array[Transform3D] = buckets[key]
		if list.is_empty():
			continue
		var center := Vector3.ZERO
		for xf in list:
			center += xf.origin
		center /= float(list.size())

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			var xf := list[i]
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - center))

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [prefix, key.x, key.y]
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.multimesh = mm
		mmi.position = center
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = fade_margin
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		parent.add_child(mmi)


static func _build_forest_undergrowth(parent: Node3D, map_root: Node3D, water_level: float,
		is_low: bool, trail_spine: PackedVector2Array) -> void:
	var ug_root := Node3D.new()
	ug_root.name = "LisForestUndergrowth"
	parent.add_child(ug_root)

	_load_conifer_points()
	var excl := _collect_exclusions(map_root)
	var trail_buckets := _build_trail_spatial_hash(trail_spine, 16.0)

	var fern_mesh := _load_proto_mesh("fern_02")
	var rock1_mesh := _load_proto_mesh("rock_moss_set_01")
	var rock2_mesh := _load_proto_mesh("rock_moss_set_02")
	var log1_mesh := _load_proto_mesh("dead_tree_trunk")
	var log2_mesh := _load_proto_mesh("dead_tree_trunk_02")
	var shrub_mesh := _load_proto_mesh("shrub_02")

	var dens := clampf(float(QualityManager.get_value("veg_density", 1.0)), 0.55, 1.25)
	var target_ferns := int(roundf(float(1250 if is_low else 2200) * dens))
	var target_rocks := int(roundf(float(460 if is_low else 820) * dens))
	var target_logs := int(roundf(float(120 if is_low else 220) * dens))
	var target_shrubs := int(roundf(float(260 if is_low else 480) * dens))

	var fern_xfs: Array[Transform3D] = []
	var rock1_xfs: Array[Transform3D] = []
	var rock2_xfs: Array[Transform3D] = []
	var log1_xfs: Array[Transform3D] = []
	var log2_xfs: Array[Transform3D] = []
	var shrub_xfs: Array[Transform3D] = []

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026024

	# Helper closure to pick a biased woodland anchor (50% conifer grove, 30% trail shoulder, 20% forest floor)
	var pick_anchor := func() -> Vector2:
		var r := rng.randf()
		if r < 0.50 and not _conifer_points.is_empty():
			var base: Vector2 = _conifer_points[rng.randi_range(0, _conifer_points.size() - 1)]
			var ang := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(2.2, 16.0)
			return base + Vector2(cos(ang), sin(ang)) * dist
		elif r < 0.80 and not trail_spine.is_empty():
			var tb: Vector2 = trail_spine[rng.randi_range(0, trail_spine.size() - 1)]
			var ang2 := rng.randf_range(0.0, TAU)
			var dist2 := rng.randf_range(4.0, 12.5)
			return tb + Vector2(cos(ang2), sin(ang2)) * dist2
		return Vector2(rng.randf_range(-275.0, 275.0), rng.randf_range(-275.0, 275.0))

	# 1. Fallen logs with exact two-endpoint terrain conformance + companion fern tufts
	var log_tries := 0
	while (log1_xfs.size() + log2_xfs.size()) < target_logs and log_tries < target_logs * 16:
		log_tries += 1
		var anc: Vector2 = pick_anchor.call()
		var gy := sample_terrain_height(anc.x, anc.y)
		if gy < -900.0:
			continue
		var nrm := sample_terrain_normal(anc.x, anc.y)
		if nrm.y < 0.84:
			continue
		if not _is_clear_for_undergrowth(anc.x, anc.y, gy, water_level, excl, trail_spine, 3.8, trail_buckets):
			continue
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.85, 1.38)
		var dir := Vector2(cos(yaw), sin(yaw))
		var half_len := 1.45 * sc
		var ya := sample_terrain_height(anc.x - dir.x * half_len, anc.y - dir.y * half_len)
		var yb := sample_terrain_height(anc.x + dir.x * half_len, anc.y + dir.y * half_len)
		if ya < -900.0 or yb < -900.0:
			continue
		if absf(yb - ya) > 1.25 * sc:
			continue
		var p_a := Vector3(anc.x - dir.x * half_len, ya, anc.y - dir.y * half_len)
		var p_b := Vector3(anc.x + dir.x * half_len, yb, anc.y + dir.y * half_len)
		var x_ax := (p_b - p_a).normalized()
		var z_ax := x_ax.cross(Vector3.UP).normalized()
		var y_ax := z_ax.cross(x_ax).normalized()
		var use_log2 := rng.randf() < 0.45
		var sink := 0.03 * sc if use_log2 else 0.07 * sc
		var mid_y := minf(gy, (ya + yb) * 0.5) - sink
		var xf := Transform3D(Basis(x_ax * sc, y_ax * sc, z_ax * sc), Vector3(anc.x, mid_y, anc.y))
		if use_log2:
			log2_xfs.append(xf)
		else:
			log1_xfs.append(xf)

		# 2-3 companion ferns hugging the fallen log
		var f_count := rng.randi_range(2, 3)
		for _fc in range(f_count):
			if fern_xfs.size() >= target_ferns:
				break
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var lat := rng.randf_range(0.55, 1.35) * side
			var along := rng.randf_range(-half_len * 0.9, half_len * 0.9)
			var fx := anc.x + dir.x * along - dir.y * lat
			var fz := anc.y + dir.y * along + dir.x * lat
			var fgy := sample_terrain_height(fx, fz)
			if fgy > -900.0 and _is_clear_for_undergrowth(fx, fz, fgy, water_level, excl, trail_spine, 2.8, trail_buckets):
				var fnrm := sample_terrain_normal(fx, fz)
				var fsc := rng.randf_range(1.15, 2.05)
				fern_xfs.append(Transform3D(
					_basis_aligned_normal(fnrm, rng.randf_range(0.0, TAU), Vector3(fsc, fsc * rng.randf_range(0.9, 1.25), fsc), 0.65),
					Vector3(fx, fgy - 0.03, fz)
				))

	# 2. Clumped forest ferns (3-6 fronds per cluster)
	var fern_tries := 0
	while fern_xfs.size() < target_ferns and fern_tries < target_ferns * 6:
		fern_tries += 1
		var anc: Vector2 = pick_anchor.call()
		var gy := sample_terrain_height(anc.x, anc.y)
		if gy < -900.0 or not _is_clear_for_undergrowth(anc.x, anc.y, gy, water_level, excl, trail_spine, 3.0, trail_buckets):
			continue
		var clump := rng.randi_range(3, 6)
		for _c in range(clump):
			if fern_xfs.size() >= target_ferns:
				break
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(0.45, 2.9)
			var fx := anc.x + cos(ang) * rad
			var fz := anc.y + sin(ang) * rad
			var fgy := sample_terrain_height(fx, fz)
			if fgy < -900.0 or not _is_clear_for_undergrowth(fx, fz, fgy, water_level, excl, trail_spine, 2.8, trail_buckets):
				continue
			var fnrm := sample_terrain_normal(fx, fz)
			if fnrm.y < 0.72:
				continue
			var fsc := rng.randf_range(1.05, 2.05)
			fern_xfs.append(Transform3D(
				_basis_aligned_normal(fnrm, rng.randf_range(0.0, TAU), Vector3(fsc, fsc * rng.randf_range(0.88, 1.28), fsc), 0.65),
				Vector3(fx, fgy - 0.03, fz)
			))

	# 3. Mossy woodland boulders / rocks embedded into ground
	var rock_tries := 0
	while (rock1_xfs.size() + rock2_xfs.size()) < target_rocks and rock_tries < target_rocks * 10:
		rock_tries += 1
		var anc: Vector2 = pick_anchor.call()
		var gy := sample_terrain_height(anc.x, anc.y)
		if gy < -900.0 or not _is_clear_for_undergrowth(anc.x, anc.y, gy, water_level, excl, trail_spine, 3.6, trail_buckets):
			continue
		var nrm := sample_terrain_normal(anc.x, anc.y)
		if nrm.y < 0.66:
			continue
		var sc := rng.randf_range(0.55, 1.28)
		var sy := sc * rng.randf_range(0.75, 1.15)
		var xf := Transform3D(
			_basis_aligned_normal(nrm, rng.randf_range(0.0, TAU), Vector3(sc, sy, sc), 0.55),
			Vector3(anc.x, gy - 0.10 * sc, anc.y)
		)
		if rng.randf() < 0.52:
			rock1_xfs.append(xf)
		else:
			rock2_xfs.append(xf)

	# 4. Woodland shrubs along clearings & trail shoulders
	var shrub_tries := 0
	while shrub_xfs.size() < target_shrubs and shrub_tries < target_shrubs * 10:
		shrub_tries += 1
		var anc: Vector2 = pick_anchor.call()
		var gy := sample_terrain_height(anc.x, anc.y)
		if gy < -900.0 or not _is_clear_for_undergrowth(anc.x, anc.y, gy, water_level, excl, trail_spine, 4.0, trail_buckets):
			continue
		var nrm := sample_terrain_normal(anc.x, anc.y)
		if nrm.y < 0.78:
			continue
		var sc := rng.randf_range(0.75, 1.38)
		shrub_xfs.append(Transform3D(
			_basis_aligned_normal(nrm, rng.randf_range(0.0, TAU), Vector3(sc, sc * rng.randf_range(0.9, 1.2), sc), 0.35),
			Vector3(anc.x, gy - 0.05, anc.y)
		))

	_spawn_chunked_mm(ug_root, "LisUndergrowth_Ferns", fern_mesh, fern_xfs, 115.0, 96.0 if is_low else 132.0, 24.0)
	_spawn_chunked_mm(ug_root, "LisUndergrowth_Rocks1", rock1_mesh, rock1_xfs, 130.0, 148.0 if is_low else 192.0, 28.0)
	_spawn_chunked_mm(ug_root, "LisUndergrowth_Rocks2", rock2_mesh, rock2_xfs, 130.0, 148.0 if is_low else 192.0, 28.0)
	_spawn_chunked_mm(ug_root, "LisUndergrowth_Logs1", log1_mesh, log1_xfs, 145.0, 158.0 if is_low else 205.0, 28.0)
	_spawn_chunked_mm(ug_root, "LisUndergrowth_Logs2", log2_mesh, log2_xfs, 145.0, 158.0 if is_low else 205.0, 28.0)
	_spawn_chunked_mm(ug_root, "LisUndergrowth_Shrubs", shrub_mesh, shrub_xfs, 125.0, 112.0 if is_low else 148.0, 24.0)


static func _compute_sun_ray_dir(sun: DirectionalLight3D) -> Vector3:
	var ray_dir := Vector3(-0.79, -0.40, 0.44).normalized()
	if sun != null and is_instance_valid(sun):
		ray_dir = (-sun.global_transform.basis.z).normalized()
	if ray_dir.y > -0.14:
		ray_dir.y = -0.34
		ray_dir = ray_dir.normalized()
	return ray_dir


static func _basis_for_ray(ray_dir: Vector3) -> Basis:
	var y_ax := -ray_dir.normalized()
	var ref := Vector3.FORWARD if absf(y_ax.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x_ax := y_ax.cross(ref).normalized()
	var z_ax := x_ax.cross(y_ax).normalized()
	return Basis(x_ax, y_ax, z_ax)


static func _ensure_god_ray_mats() -> void:
	if _god_ray_canopy_mat == null:
		var m := ShaderMaterial.new()
		m.shader = LIGHT_SHAFT_SHADER
		m.set_shader_parameter("ray_color", Color(1.0, 0.90, 0.70, 1.0))
		m.set_shader_parameter("intensity", 0.085)
		m.set_shader_parameter("fresnel_power", 2.75)
		m.set_shader_parameter("depth_fade_distance", 2.8)
		m.set_shader_parameter("near_fade_start", 4.0)
		m.set_shader_parameter("near_fade_end", 10.0)
		m.set_shader_parameter("far_fade_start", 85.0)
		m.set_shader_parameter("far_fade_end", 150.0)
		m.set_shader_parameter("streak_strength", 0.55)
		m.set_shader_parameter("drift_speed", 0.05)
		_god_ray_canopy_mat = m
	if _god_ray_clearing_mat == null:
		var mc := ShaderMaterial.new()
		mc.shader = LIGHT_SHAFT_SHADER
		mc.set_shader_parameter("ray_color", Color(1.0, 0.91, 0.74, 1.0))
		mc.set_shader_parameter("intensity", 0.065)
		mc.set_shader_parameter("fresnel_power", 2.85)
		mc.set_shader_parameter("depth_fade_distance", 2.8)
		mc.set_shader_parameter("near_fade_start", 4.0)
		mc.set_shader_parameter("near_fade_end", 10.0)
		mc.set_shader_parameter("far_fade_start", 78.0)
		mc.set_shader_parameter("far_fade_end", 138.0)
		mc.set_shader_parameter("streak_strength", 0.48)
		mc.set_shader_parameter("drift_speed", 0.04)
		_god_ray_clearing_mat = mc


static func _build_canopy_god_rays(parent: Node3D, sun: DirectionalLight3D, is_low: bool) -> void:
	var rays_root := Node3D.new()
	rays_root.name = "LisGodRays"
	parent.add_child(rays_root)
	if OS.has_environment("QA_NO_GODRAY"):
		return
	_ensure_god_ray_mats()
	var ray_dir := _compute_sun_ray_dir(sun)
	var basis := _basis_for_ray(ray_dir)
	var idx := 0
	for spec in CANOPY_GOD_RAY_SPECS:
		var px := float(spec["x"])
		var pz := float(spec["z"])
		var gy := sample_terrain_height(px, pz)
		if gy < -900.0:
			gy = 8.0
		var h_agl := float(spec["h_agl"])
		var top_r := float(spec["top_r"])
		var bot_r := float(spec["bot_r"])
		var kind := String(spec["kind"])
		var hero := bool(spec["hero"])

		var aperture_pos := Vector3(px, gy + h_agl, pz)
		var length := clampf((h_agl + 2.0) / maxf(-ray_dir.y, 0.22), 18.0, 42.0)

		var mesh := CylinderMesh.new()
		mesh.top_radius = top_r
		mesh.bottom_radius = bot_r
		mesh.height = length
		mesh.radial_segments = 12
		mesh.rings = 1
		mesh.cap_top = false
		mesh.cap_bottom = false

		var mi := MeshInstance3D.new()
		mi.name = "LisGodRay_%02d_%s" % [idx, kind]
		mi.mesh = mesh
		mi.material_override = _god_ray_canopy_mat if kind == "canopy" else _god_ray_clearing_mat
		mi.transform = Transform3D(basis, aperture_pos + ray_dir * (length * 0.5))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 185.0
		mi.visibility_range_end_margin = 28.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.visible = (not is_low) or hero
		mi.set_meta("aperture_pos", aperture_pos)
		mi.set_meta("beam_len", length)
		mi.set_meta("hero", hero)
		rays_root.add_child(mi)
		idx += 1


static func _build_reflection_probes(parent: Node3D, is_low: bool) -> void:
	var probes_root := Node3D.new()
	probes_root.name = "LisReflectionProbes"
	parent.add_child(probes_root)

	var p1 := ReflectionProbe.new()
	p1.name = "LisReflectionProbe_RiverValley"
	p1.position = Vector3(0.0, 4.0, -25.0)
	p1.size = Vector3(190.0, 64.0, 260.0)
	p1.intensity = 1.05
	p1.max_distance = 220.0
	p1.interior = false
	p1.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	p1.update_mode = ReflectionProbe.UPDATE_ONCE
	p1.box_projection = true
	p1.enable_shadows = false
	p1.blend_distance = 12.0
	p1.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p1, true)
	probes_root.add_child(p1)

	var p2 := ReflectionProbe.new()
	p2.name = "LisReflectionProbe_WestForest"
	p2.position = Vector3(-145.0, 14.0, 125.0)
	p2.size = Vector3(210.0, 56.0, 210.0)
	p2.intensity = 0.95
	p2.max_distance = 200.0
	p2.interior = false
	p2.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	p2.ambient_color = Color(0.46, 0.64, 0.88, 1.0)
	p2.ambient_color_energy = 0.35
	p2.update_mode = ReflectionProbe.UPDATE_ONCE
	p2.box_projection = true
	p2.enable_shadows = false
	p2.blend_distance = 12.0
	p2.cull_mask = 1
	ReflectionProbeStaggerScript.register_probe(p2, not is_low)
	probes_root.add_child(p2)


static func build_lis_aaa_pass(map_root: Node3D, sun: DirectionalLight3D,
		water_level: float, quality_level: int, eco_mode: bool) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var existing := map_root.get_node_or_null("LisAaaVisuals")
	if existing != null:
		existing.queue_free()

	var root := Node3D.new()
	root.name = "LisAaaVisuals"
	map_root.add_child(root)

	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	_build_terrain_sampler(map_root)
	var trail_spine := _upgrade_dirt_trails(map_root, water_level, is_low)
	_build_forest_undergrowth(root, map_root, water_level, is_low, trail_spine)
	_build_canopy_god_rays(root, sun, is_low)
	_build_reflection_probes(root, is_low)


static func sync_to_sun_and_quality(map_root: Node3D, sun: DirectionalLight3D,
		weather: int, quality_level: int, eco_mode: bool) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var is_low := (quality_level == QualityManager.Level.LOW) or eco_mode
	var rain_wet := 0.85 if (weather == 1 or weather == 2) else 0.0
	var sun_to_sky := Vector3(0.79, 0.40, -0.44).normalized()
	if sun != null and is_instance_valid(sun):
		sun_to_sky = sun.global_transform.basis.z.normalized()

	# Sync shader parameters on terrain, river, and dirt trail materials
	var low_terrain := is_low or QualityManager.pc_profile() == "performance" \
			or (QualityManager.is_mobile_renderer() and quality_level <= QualityManager.Level.MEDIUM)
	if not low_terrain and not QualityManager.is_mobile_renderer() and QualityManager.pc_profile() == "balanced":
		var ad := RenderingServer.get_video_adapter_name().to_lower()
		low_terrain = ad.contains("intel") or ad.contains("uhd") or ad.contains("iris") \
				or ad.contains("vega") or (ad.contains("radeon") and not ad.contains("rx"))
	var terrain := map_root.get_node_or_null("Terrain")
	if terrain != null:
		for tname in ["terrain_playable", "terrain_horizon", "terrain_playable_001"]:
			var tn := terrain.find_child(tname, true, false) as MeshInstance3D
			if tn != null and tn.material_override is ShaderMaterial:
				var tmat := tn.material_override as ShaderMaterial
				tmat.set_shader_parameter("sun_dir", sun_to_sky)
				tmat.set_shader_parameter("rain_wetness", rain_wet)
				tmat.set_shader_parameter("low_cost_mode", low_terrain)
		var rw := terrain.find_child("river_water", true, false) as MeshInstance3D
		if rw != null and rw.material_override is ShaderMaterial:
			var rmat := rw.material_override as ShaderMaterial
			rmat.set_shader_parameter("sun_dir", sun_to_sky)
			rmat.set_shader_parameter("rain_wetness", rain_wet)
		var zfp := terrain.find_child("zone_flow_paths", true, false) as MeshInstance3D
		if zfp != null and zfp.material_override is ShaderMaterial:
			(zfp.material_override as ShaderMaterial).set_shader_parameter("rain_wetness", rain_wet)

	if _dirt_trail_mat != null:
		_dirt_trail_mat.set_shader_parameter("rain_wetness", rain_wet)

	# Re-align god rays to sun direction & modulate by weather/quality
	var allow_rays := (weather != 2 and weather != 3) and not OS.has_environment("QA_NO_GODRAY")
	if _god_ray_canopy_mat != null:
		_god_ray_canopy_mat.set_shader_parameter("intensity", 0.04 if weather == 1 else 0.085)
	if _god_ray_clearing_mat != null:
		_god_ray_clearing_mat.set_shader_parameter("intensity", 0.03 if weather == 1 else 0.065)

	var rays_root := map_root.find_child("LisGodRays", true, false)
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
			mi.visible = allow_rays and ((not is_low) or hero)

	var p2 := map_root.find_child("LisReflectionProbe_WestForest", true, false) as ReflectionProbe
	if p2 != null:
		ReflectionProbeStaggerScript.sync_probe_visibility(p2, not is_low)
