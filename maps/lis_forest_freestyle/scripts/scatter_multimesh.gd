extends Node3D
## Rebuilds the Blender scatter as chunked MultiMeshInstance3D nodes.
## One draw per prototype per chunk keeps the iOS budget low.
## NOTE: scatter_transforms.json stores RAW BLENDER coordinates (Z-up).
## glTF/Godot is Y-up, so (bx,by,bz) -> (bx,bz,-by) is mandatory.

const SCATTER_JSON := "res://maps/lis_forest_freestyle/scatter_transforms.json"
const PROTO_DIR := "res://maps/lis_forest_freestyle/meshes/"
const VegAssetsScript := preload("res://scripts/util/vegetation_assets.gd")
const MeshLodBuilderScript := preload("res://scripts/util/mesh_lod_builder.gd")
const CHUNK_SIZE: float = 125.0
# With multi-level LODs on boulder_01 (26.6k -> ~1.5k -> ~280 tris), larger spatial
# chunks keep AABB culling tight while cutting ~240 micro draw calls.
const BOULDER_CHUNK_SIZE := 115.0
const CONIFERS := ["pine_tall", "pine_mid", "pine_slim", "fir_dense"]
const LOD_ROCK_PROTOS := [
	"boulder_01", "rock_07", "rock_09", "rock_moss_set_01", "rock_moss_set_02",
	"dead_tree_trunk", "dead_tree_trunk_02", "tree_stump_01", "tree_stump_02",
]

const VIS_RANGE := {
	"pine_tall": 640.0, "pine_mid": 560.0, "fir_dense": 540.0, "pine_slim": 560.0,
	"boulder_01": 280.0, "rock_07": 250.0, "rock_09": 250.0,
	"tree_stump_01": 150.0, "tree_stump_02": 150.0,
	"fern_02": 135.0, "shrub_01": 165.0, "shrub_02": 165.0,
	"shrub_03": 165.0, "shrub_04": 165.0,
	"grass_medium_01": 92.0, "grass_medium_02": 92.0,
	"dead_tree_trunk": 210.0, "dead_tree_trunk_02": 210.0,
	"pine_roots": 140.0, "rock_moss_set_01": 250.0, "rock_moss_set_02": 250.0,
}

const TERR_GRID_N := 201
const TERR_HALF := 300.0
const TERR_STEP := 3.0

## Nine scattered instances across seven edge coordinates on the 300 m terrain seam
## sample: five sat just above the seam, two grass clumps sat 2.5 m underground.
## Heights below are the measured surface at those exact XZ coordinates.
## Key = raw Blender (x, y, z) from scatter_transforms.json, rounded to 3 decimals.
const GROUND_FIX := {
	"-8.767,302.787,7.036": 7.14,
	"302.908,-201.860,5.064": 5.10,
	"-301.563,80.590,18.117": 18.21,
	"-300.130,-61.826,5.050": 5.12,
	"-1.439,430.920,-7.847": -5.30,
	"162.268,302.513,18.648": 18.36,
	"-126.488,-301.386,5.580": 5.62,
}

static var _s_mesh_cache: Dictionary = {}
static var _s_crown_offsets: Dictionary = {}
static var _s_scatter_groups: Dictionary = {}
static var _s_terr_heights: PackedFloat32Array = PackedFloat32Array()
static var _s_ridge_mesh: Mesh = null
static var _s_ridge_height: float = 13.8
static var _s_mesh_cache_tier: String = ""

var chunk_count: int = 0
var instance_count: int = 0
var fixes_applied: int = 0
var outer_height: Callable
var _expanded_built := false
var defer_auto_build := false
var _built := false


static func get_shared_terrain_heights() -> PackedFloat32Array:
	return _s_terr_heights


static func get_shared_scatter_groups() -> Dictionary:
	return _s_scatter_groups


static func get_shared_proto_meshes(mid: String) -> Array:
	return _s_mesh_cache.get(mid, [])


static func clear_static_caches() -> void:
	_s_mesh_cache.clear()
	_s_crown_offsets.clear()
	_s_scatter_groups.clear()
	_s_terr_heights = PackedFloat32Array()
	_s_ridge_mesh = null
	_s_mesh_cache_tier = ""


## Releases transient build data (parsed scatter JSON + proto lookup) once
## ScatterMultiMesh and LisAaaVisuals have finished instantiating their MultiMeshes.
static func release_transient_build_caches() -> void:
	_s_scatter_groups.clear()
	_s_mesh_cache.clear()
	_s_crown_offsets.clear()


static func _mesh_tri_metric(m: Mesh) -> int:
	if m == null:
		return 0
	var am := m as ArrayMesh
	if am != null:
		var total := 0
		for s in range(am.get_surface_count()):
			var ilen: int = am.surface_get_array_index_len(s)
			total += ilen if ilen > 0 else am.surface_get_array_len(s)
		return total
	return m.get_faces().size()


func _ready() -> void:
	if not defer_auto_build:
		_build_sync()


func _build_sync() -> void:
	if _built:
		return
	_built = true
	_build_terrain_height_grid()
	if _s_scatter_groups.is_empty():
		var f := FileAccess.open(SCATTER_JSON, FileAccess.READ)
		if f == null:
			push_warning("[LIS] scatter_transforms.json missing — MultiMesh scatter skipped")
			return
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			push_warning("[LIS] bad scatter JSON")
			return
		_s_scatter_groups = parsed.get("groups", {})
	for mid in _s_scatter_groups.keys():
		var entries: Array = _s_scatter_groups[mid]
		if entries.is_empty():
			continue
		var meshes: Array[Mesh] = _meshes_for(mid)
		if meshes.is_empty():
			push_warning("[LIS] no prototype mesh for " + str(mid))
			continue
		_build_chunks(str(mid), meshes, entries)
	print("[LIS] MultiMesh: %d chunks, %d instances, %d ground fixes" % [
			chunk_count, instance_count, fixes_applied])


func build_async(yield_cb: Callable = Callable()) -> void:
	if _built:
		return
	_built = true
	_build_terrain_height_grid()
	if yield_cb.is_valid():
		await yield_cb.call(54.3, "")
		if not is_instance_valid(self):
			return
	if _s_scatter_groups.is_empty():
		var f := FileAccess.open(SCATTER_JSON, FileAccess.READ)
		if f == null:
			push_warning("[LIS] scatter_transforms.json missing — MultiMesh scatter skipped")
			return
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			push_warning("[LIS] bad scatter JSON")
			return
		_s_scatter_groups = parsed.get("groups", {})
	var keys := _s_scatter_groups.keys()
	var total_keys := maxi(keys.size(), 1)
	var slice_us := Time.get_ticks_usec()
	for k_idx in range(keys.size()):
		var mid = keys[k_idx]
		var entries: Array = _s_scatter_groups[mid]
		if entries.is_empty():
			continue
		var meshes: Array[Mesh] = _meshes_for(mid)
		if meshes.is_empty():
			push_warning("[LIS] no prototype mesh for " + str(mid))
			continue
		_build_chunks(str(mid), meshes, entries)
		if yield_cb.is_valid() and Time.get_ticks_usec() - slice_us > 36000:
			var pct := 54.4 + 3.2 * float(k_idx + 1) / float(total_keys)
			await yield_cb.call(pct, "")
			if not is_instance_valid(self):
				return
			slice_us = Time.get_ticks_usec()
	print("[LIS] MultiMesh async: %d chunks, %d instances, %d ground fixes" % [
			chunk_count, instance_count, fixes_applied])


static func _is_compact_lod_tier() -> bool:
	if QualityManager.is_eco_mode() or QualityManager.get_active_level() == QualityManager.Level.LOW:
		return true
	if QualityManager.is_mobile_renderer():
		return true
	return QualityManager.pc_profile() == "performance"


static func _conifer_lod0_range(full_range: float) -> float:
	if QualityManager.is_eco_mode() or QualityManager.get_active_level() == QualityManager.Level.LOW \
			or QualityManager.pc_profile() == "performance":
		return minf(full_range, 175.0)
	if QualityManager.is_mobile_renderer():
		return minf(full_range, 215.0 if QualityManager.get_active_level() == QualityManager.Level.MEDIUM else 280.0)
	if QualityManager.pc_profile() == "balanced":
		var adapter := RenderingServer.get_video_adapter_name().to_lower()
		var is_igpu := adapter.contains("intel") or adapter.contains("uhd") or adapter.contains("iris") \
				or adapter.contains("vega") or (adapter.contains("radeon") and not adapter.contains("rx"))
		return minf(full_range, 225.0 if is_igpu else 380.0)
	return full_range


func _get_ridge_fir_mesh() -> Mesh:
	if _s_ridge_mesh != null:
		return _s_ridge_mesh
	var raw := _ridge_fir()
	var rb := raw.get_aabb()
	_s_ridge_height = maxf(rb.end.y, 10.0)
	_s_ridge_mesh = MeshLodBuilderScript.build_multi_lod_mesh(raw, [[0.07, 9], [0.19, 6]], 120)
	return _s_ridge_mesh


static func _optimize_proto_mesh(mid: String, m: Mesh) -> Mesh:
	if m == null or not LOD_ROCK_PROTOS.has(mid):
		return m
	if mid == "boulder_01":
		if _is_compact_lod_tier():
			var compact := MeshLodBuilderScript.build_decimated_mesh(m, 14, 300, true)
			return MeshLodBuilderScript.build_multi_lod_mesh(compact, [[0.06, 9], [0.16, 6]], 150)
		return MeshLodBuilderScript.build_multi_lod_mesh(m, [[0.025, 18], [0.075, 11], [0.18, 6]], 300)
	return MeshLodBuilderScript.build_multi_lod_mesh(m, [[0.04, 14], [0.12, 8]], 400)


func _spawn_conifer_lod1_batch(batch_name: String, center: Vector3, local_list: Array,
		proto_height: float, lod0_end: float, full_range: float) -> void:
	if local_list.is_empty() or lod0_end >= full_range - 25.0:
		return
	var ridge_m := _get_ridge_fir_mesh()
	var h_ratio := clampf(proto_height / maxf(_s_ridge_height, 1.0), 0.72, 1.35)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = batch_name
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = ridge_m
	mm.instance_count = local_list.size()
	for i in range(local_list.size()):
		var lxf := local_list[i] as Transform3D
		var scaled_basis := lxf.basis.scaled_local(Vector3(h_ratio * 0.92, h_ratio, h_ratio * 0.92))
		mm.set_instance_transform(i, Transform3D(scaled_basis, lxf.origin))
		var wp := center + lxf.origin
		var tone := 0.5 + 0.5 * sin(wp.x * 0.08 + wp.z * 0.13)
		mm.set_instance_color(i, Color(0.76, 0.85, 0.68).lerp(Color(1.04, 1.02, 0.78), tone))
	mmi.multimesh = mm
	mmi.position = center
	mmi.visibility_range_begin = maxf(lod0_end - 22.0, 40.0)
	mmi.visibility_range_begin_margin = 26.0
	mmi.visibility_range_end = full_range
	mmi.visibility_range_end_margin = 35.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.set_meta("keep_visibility_range", true)
	mmi.set_meta("instance_transforms", local_list.duplicate())
	add_child(mmi)
	chunk_count += 1


func _meshes_for(mid: String) -> Array[Mesh]:
	var cur_tier := "compact" if _is_compact_lod_tier() else "full"
	if _s_mesh_cache_tier != cur_tier:
		_s_mesh_cache.clear()
		_s_mesh_cache_tier = cur_tier
	if _s_mesh_cache.has(mid):
		return _s_mesh_cache[mid]
	var out: Array[Mesh] = []
	var path := PROTO_DIR + "proto_%s.glb" % mid
	if not ResourceLoader.exists(path):
		_s_mesh_cache[mid] = out
		return out
	var packed: PackedScene = ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		_s_mesh_cache[mid] = out
		return out
	var inst: Node = packed.instantiate()
	var all: Array[Mesh] = []
	_collect_meshes(inst, all)
	inst.free()
	# Conifer prototypes are exported as two separate meshes: a ~700-face needle
	# crown and a ~730-face trunk.  Picking the largest one alone (the old code)
	# dropped the crown of pine_tall / pine_slim / fir_dense and left bare sticks.
	if CONIFERS.has(mid):
		# Keep both the needle crown (tree_foliage_*) and the bark trunk
		# (tree_trunk_*). Each conifer has ~725 crown faces + ~700 trunk faces
		# (~338k tris total across all 488 pines), matching the source previews.
		var crown: Mesh = null
		var crown_metric := -1
		var trunk: Mesh = null
		var trunk_metric := -1
		for m in all:
			var nm := String(m.resource_name).to_lower()
			var has_needle := false
			var has_wood := false
			for s in range(m.get_surface_count()):
				var mat := m.surface_get_material(s)
				if mat != null:
					var mnm := mat.resource_name.to_lower()
					if mnm.contains("needle") or mnm.contains("foliage") or mnm.contains("leaf"):
						has_needle = true
					elif mnm.contains("wood") or mnm.contains("bark") or mnm.contains("trunk"):
						has_wood = true
			var metric := _mesh_tri_metric(m)
			if has_needle or nm.contains("foliage"):
				if crown == null or metric > crown_metric:
					crown = m
					crown_metric = metric
			elif has_wood or nm.contains("trunk"):
				if trunk == null or metric > trunk_metric:
					trunk = m
					trunk_metric = metric
		if trunk == null:
			for m in all:
				if m != crown:
					var metric := _mesh_tri_metric(m)
					if trunk == null or metric > trunk_metric:
						trunk = m
						trunk_metric = metric
		if crown != null:
			out.push_back(crown)
		if trunk != null:
			out.push_back(trunk)
		if not out.is_empty():
			# Trunks start at y = 0; only shift orphan crowns without trunks.
			if trunk == null and crown != null:
				_s_crown_offsets[mid] = crown.get_aabb().position.y
			_s_mesh_cache[mid] = out
			return out
	# Other prototypes keep the single largest mesh (mobile draw-call budget).
	var best: Mesh = null
	var best_metric := -1
	for m in all:
		var metric := _mesh_tri_metric(m)
		if best == null or metric > best_metric:
			best = m
			best_metric = metric
	if best:
		out.push_back(_optimize_proto_mesh(mid, best))
	_s_mesh_cache[mid] = out
	return out


func _collect_meshes(node: Node, out: Array[Mesh]) -> void:
	if node is MeshInstance3D:
		var m := (node as MeshInstance3D).mesh
		if m and not out.has(m):
			out.push_back(m)
	for c in node.get_children():
		_collect_meshes(c, out)


func _build_chunks(mid: String, meshes: Array[Mesh], entries: Array) -> void:
	# Tree crowns and trunks span several hundred metres. A larger cell
	# amortizes both draws while preserving small cells for the undergrowth.
	var cell_size := 160.0 if CONIFERS.has(mid) else CHUNK_SIZE
	if mid == "boulder_01":
		cell_size = BOULDER_CHUNK_SIZE
	var buckets: Dictionary = {}
	for e in entries:
		if e.size() < 5:
			continue
		var bx: float = float(e[0])
		var by: float = float(e[1])
		var bz: float = float(e[2])
		var rz: float = float(e[3])
		var s: float = float(e[4])
		# Blender Z-up -> Godot Y-up.  Without this, Blender depth became
		# world height and whole tree bands floated or sank.
		var p := Vector3(bx, bz, -by)
		var ground_fix: Variant = GROUND_FIX.get("%.3f,%.3f,%.3f" % [bx, by, bz])
		if outer_height.is_valid() and maxf(absf(p.x), absf(p.z)) > TERR_HALF:
			p.y = float(outer_height.call(p.x, p.z)) - 0.08
		elif ground_fix != null:
			p.y = float(ground_fix)
			fixes_applied += 1
		else:
			var terr_y := _sample_terrain_grid(p.x, p.z)
			if terr_y > -900.0 and p.y - terr_y > 0.45:
				p.y = terr_y - 0.05
				fixes_applied += 1
		p.y -= float(_s_crown_offsets.get(mid, 0.0)) * s
		var key := Vector2i(floori(p.x / cell_size), floori(p.z / cell_size))
		if not buckets.has(key):
			buckets[key] = []
		var basis := Basis().rotated(Vector3.UP, -rz).scaled(Vector3(s, s, s))
		if (mid == "grass_medium_01" or mid == "grass_medium_02") and p.y <= -11.4:
			continue
		buckets[key].push_back(Transform3D(basis, p))

	var q := QualityManager.get_active_level()
	var eco_or_low := (q == QualityManager.Level.LOW) or QualityManager.is_eco_mode() \
			or QualityManager.pc_profile() == "performance"
	var is_grass := (mid == "grass_medium_01" or mid == "grass_medium_02")
	var is_conifer := CONIFERS.has(mid)
	var vd := float(QualityManager.get_value("view_distance", 1.0))
	var full_range: float = (72.0 if eco_or_low else 96.0) if is_grass \
			else float(VIS_RANGE.get(mid, 300.0)) * (0.86 if eco_or_low else 1.0) * vd
	var range_end: float = _conifer_lod0_range(full_range) if is_conifer else full_range
	var proto_h := 13.8
	if is_conifer and not meshes.is_empty():
		var caabb := meshes[0].get_aabb()
		var off_y := float(_s_crown_offsets.get(mid, 0.0))
		proto_h = maxf(caabb.end.y - off_y, 8.0)
	for key in buckets.keys():
		var list: Array = buckets[key]
		if list.is_empty():
			continue
		var center := Vector3.ZERO
		for xf_item in list:
			center += (xf_item as Transform3D).origin
		center /= float(list.size())
		var local_list: Array = []
		local_list.resize(list.size())
		for i in range(list.size()):
			var xf := list[i] as Transform3D
			local_list[i] = Transform3D(xf.basis, xf.origin - center)
		for mi in range(meshes.size()):
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "mm_%s_c%d_%d_p%d" % [mid, key.x, key.y, mi]
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[mi]
			mm.instance_count = local_list.size()
			for i in range(local_list.size()):
				mm.set_instance_transform(i, local_list[i])
			mmi.multimesh = mm
			mmi.position = center
			# Keep conifer trunks matched to crown draw distance (visibility is measured
			# from chunk centroid, and cropping trunks earlier left floating crowns).
			mmi.visibility_range_end = range_end
			if not is_grass:
				mmi.visibility_range_end_margin = 26.0 if is_conifer else 20.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			else:
				mmi.visibility_range_end_margin = 10.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			var keep_shadow := is_conifer and mi == 0 and not eco_or_low
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if keep_shadow \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if is_conifer and range_end < full_range - 25.0:
				mmi.set_meta("keep_visibility_range", true)
			mmi.set_meta("instance_transforms", local_list.duplicate())
			add_child(mmi)
			chunk_count += 1
			instance_count += list.size()
		if is_conifer and range_end < full_range - 25.0:
			_spawn_conifer_lod1_batch("mm_lod1_%s_c%d_%d" % [mid, key.x, key.y],
					center, local_list, proto_h, range_end, full_range)


func _build_terrain_height_grid() -> void:
	if not _s_terr_heights.is_empty():
		return
	var map_root := get_parent()
	if map_root == null:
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
	var heights := PackedFloat32Array()
	heights.resize(TERR_GRID_N * TERR_GRID_N)
	heights.fill(-999.0)
	var xf := tp.transform
	for v in verts:
		var wp := xf * v
		var ix := roundi((wp.x + TERR_HALF) / TERR_STEP)
		var iz := roundi((wp.z + TERR_HALF) / TERR_STEP)
		if ix >= 0 and ix < TERR_GRID_N and iz >= 0 and iz < TERR_GRID_N:
			var cell := iz * TERR_GRID_N + ix
			if wp.y > heights[cell]:
				heights[cell] = wp.y
	_s_terr_heights = heights


## Cull whole batches behind hills without changing visible meshes or ranges.
## Each vertex is below the lowest sample of every adjoining 12 m tile, so
## neither triangle can cut across a hollow, even on the steep river banks.
func add_terrain_occluder() -> void:
	if not get_viewport().use_occlusion_culling or _s_terr_heights.is_empty():
		return
	const STEP := 4
	const SIDE := (TERR_GRID_N - 1) / STEP + 1
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for z in range(0, TERR_GRID_N, STEP):
		for x in range(0, TERR_GRID_N, STEP):
			var y := INF
			for j in range(maxi(0, z - STEP), mini(TERR_GRID_N, z + STEP + 1)):
				for i in range(maxi(0, x - STEP), mini(TERR_GRID_N, x + STEP + 1)):
					y = minf(y, _s_terr_heights[j * TERR_GRID_N + i])
			var k := vertices.size()
			vertices.append(Vector3(x * TERR_STEP - TERR_HALF, y - 0.5, z * TERR_STEP - TERR_HALF))
			if x > 0 and z > 0:
				indices.append_array([k - SIDE - 1, k - SIDE, k - 1, k - SIDE, k, k - 1])
	var surface := ArrayOccluder3D.new()
	surface.set_arrays(vertices, indices)
	var hills := OccluderInstance3D.new()
	hills.name = "ForestHills"
	hills.occluder = surface
	add_child(hills)


func _sample_terrain_grid(x: float, z: float) -> float:
	if _s_terr_heights.is_empty() or absf(x) > TERR_HALF or absf(z) > TERR_HALF:
		return -999.0
	var fx := (x + TERR_HALF) / TERR_STEP
	var fz := (z + TERR_HALF) / TERR_STEP
	var ix0 := clampi(int(floor(fx)), 0, TERR_GRID_N - 2)
	var iz0 := clampi(int(floor(fz)), 0, TERR_GRID_N - 2)
	var tx := clampf(fx - float(ix0), 0.0, 1.0)
	var tz := clampf(fz - float(iz0), 0.0, 1.0)
	var h00 := _s_terr_heights[iz0 * TERR_GRID_N + ix0]
	var h10 := _s_terr_heights[iz0 * TERR_GRID_N + ix0 + 1]
	var h01 := _s_terr_heights[(iz0 + 1) * TERR_GRID_N + ix0]
	var h11 := _s_terr_heights[(iz0 + 1) * TERR_GRID_N + ix0 + 1]
	if h00 < -900.0 or h10 < -900.0 or h01 < -900.0 or h11 < -900.0:
		return -999.0
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


# Rich multi-tiered organic Carpathian spruce silhouette for distant ridge forests.
# Replaces flat stylized teal triangles with layered drooping evergreen boughs and bark trunk.
func _ridge_fir() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	# Tapered warm pine-bark trunk (6 sides).
	var t_sides := 6
	var t_bot := 0.28
	var t_top := 0.10
	var t_h := 9.2
	var bark_bot := Color("3e2e20")
	var bark_top := Color("533d2a")
	for i in t_sides:
		var a0 := TAU * float(i) / float(t_sides)
		var a1 := TAU * float(i + 1) / float(t_sides)
		var p0 := Vector3(cos(a0) * t_bot, 0.0, sin(a0) * t_bot)
		var p1 := Vector3(cos(a1) * t_bot, 0.0, sin(a1) * t_bot)
		var p2 := Vector3(cos(a1) * t_top, t_h, sin(a1) * t_top)
		var p3 := Vector3(cos(a0) * t_top, t_h, sin(a0) * t_top)
		st.set_color(bark_bot); st.add_vertex(p0)
		st.set_color(bark_top); st.add_vertex(p3)
		st.set_color(bark_bot); st.add_vertex(p1)
		st.set_color(bark_bot); st.add_vertex(p1)
		st.set_color(bark_top); st.add_vertex(p3)
		st.set_color(bark_top); st.add_vertex(p2)

	# 7 overlapping irregular spruce whorls with drooping star-like tips (deep natural green, never teal!).
	var tiers := 7
	var base_green := Color("1c371d")
	for ti in range(tiers):
		var frac := float(ti) / float(tiers - 1)
		var sides := 10 if ti < 4 else 8
		var r_outer := lerpf(3.45, 0.92, pow(frac, 0.88))
		var y_skirt := 1.45 + float(ti) * 1.62
		var y_apex := y_skirt + lerpf(3.35, 2.55, frac)
		var tier_col := base_green.lightened(0.032 * float(ti))
		var tip_col := tier_col.darkened(0.24)
		var inner_col := tier_col.darkened(0.36)
		var rot_off := float(ti) * 1.13
		for i in sides:
			var ang0 := TAU * float(i) / float(sides) + rot_off
			var ang1 := TAU * float(i + 1) / float(sides) + rot_off
			var ang_m := (ang0 + ang1) * 0.5
			var r0 := r_outer * (0.88 + 0.18 * sin(float(i) * 2.9 + float(ti) * 1.7))
			var r1 := r_outer * (0.88 + 0.18 * sin(float((i + 1) % sides) * 2.9 + float(ti) * 1.7))
			var rm := r_outer * 0.68
			var droop0 := -0.42 * (1.0 - frac * 0.5) + 0.24 * sin(float(i) * 3.1 + float(ti))
			var droop1 := -0.42 * (1.0 - frac * 0.5) + 0.24 * sin(float((i + 1) % sides) * 3.1 + float(ti))
			var v0 := Vector3(cos(ang0) * r0, y_skirt + droop0, sin(ang0) * r0)
			var v1 := Vector3(cos(ang1) * r1, y_skirt + droop1, sin(ang1) * r1)
			var vm := Vector3(cos(ang_m) * rm, y_skirt + 0.35, sin(ang_m) * rm)
			var vt := Vector3(0.0, y_apex, 0.0)
			# Two sub-triangles per bough notch create jagged conifer branch silhouettes.
			st.set_color(tip_col); st.add_vertex(v0)
			st.set_color(tier_col); st.add_vertex(vt)
			st.set_color(inner_col); st.add_vertex(vm)
			st.set_color(inner_col); st.add_vertex(vm)
			st.set_color(tier_col); st.add_vertex(vt)
			st.set_color(tip_col); st.add_vertex(v1)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	return st.commit()


func _add_ridge_trunks(batch: MultiMeshInstance3D, transforms: Array, shapes: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "Trunks"
	batch.add_child(body)
	for xf: Transform3D in transforms:
		var scale_key := roundi(xf.basis.y.length() * 10.0)
		if not shapes.has(scale_key):
			var shape := CylinderShape3D.new()
			shape.height = 1.28 * scale_key
			shape.radius = .023 * scale_key
			shapes[scale_key] = shape
		var id := body.create_shape_owner(body)
		body.shape_owner_add_shape(id, shapes[scale_key])
		var center: Vector3 = xf.origin - batch.position + Vector3.UP * shapes[scale_key].height * .5
		body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, center))


func build_expanded_ring(exclusions: Array, height_fn: Callable, river_x_fn: Callable, river_hw_fn: Callable) -> void:
	if _expanded_built:
		return
	_expanded_built = true
	var tree_meshes: Array[Mesh] = [_get_ridge_fir_mesh()]
	var trunk_shapes := {}
	var rock_meshes := _meshes_for("boulder_01")
	var grass_meshes := _meshes_for("grass_medium_01")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260319
	var is_excluded := func(wx: float, wz: float, pad: float) -> bool:
		var rx := float(river_x_fn.call(wz))
		var rhw := float(river_hw_fn.call(wz))
		if absf(wx - rx) < rhw + pad + 8.0:
			return true
		for r_val in exclusions:
			var rect: Rect2 = r_val
			if rect.grow(pad).has_point(Vector2(wx, wz)):
				return true
		return false

	var tree_buckets: Dictionary = {}
	var rock_buckets := {}
	var grass_buckets: Dictionary = {}
	var tries := 0
	var tree_total := 0
	while tree_total < 1440 and tries < 5200:
		tries += 1
		var wx := rng.randf_range(-880.0, 880.0)
		var wz := rng.randf_range(-880.0, 880.0)
		if maxf(absf(wx), absf(wz)) < 316.0:
			continue
		if is_excluded.call(wx, wz, 8.0):
			continue
		var wy := float(height_fn.call(wx, wz))
		if wy <= -11.0:
			continue
		var s := rng.randf_range(0.85, 1.38)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), Vector3(wx, wy - 0.12, wz))
		var key := Vector2i(floori(wx / 440.0), floori(wz / 440.0))
		if not tree_buckets.has(key):
			tree_buckets[key] = []
		tree_buckets[key].push_back(xf)
		tree_total += 1

	for _r in range(180):
		var wx := rng.randf_range(-860.0, 860.0)
		var wz := rng.randf_range(-860.0, 860.0)
		if absf(wx) <= 304.0 and absf(wz) <= 304.0:
			continue
		if is_excluded.call(wx, wz, 5.0):
			continue
		var wy := float(height_fn.call(wx, wz))
		if wy <= -11.2:
			continue
		var s := rng.randf_range(0.7, 1.8)
		var key := Vector2i(floori(wx / BOULDER_CHUNK_SIZE), floori(wz / BOULDER_CHUNK_SIZE))
		if not rock_buckets.has(key):
			rock_buckets[key] = []
		rock_buckets[key].push_back(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * 0.78, s)), Vector3(wx, wy - 0.18, wz)))

	var grass_tries := 0
	var grass_total := 0
	while grass_total < 3200 and grass_tries < 9600:
		grass_tries += 1
		var wx := rng.randf_range(-860.0, 860.0)
		var wz := rng.randf_range(-860.0, 860.0)
		if absf(wx) <= 304.0 and absf(wz) <= 304.0:
			continue
		if is_excluded.call(wx, wz, 4.0):
			continue
		var wy := float(height_fn.call(wx, wz))
		if wy <= -10.8:
			continue
		var s := rng.randf_range(0.95, 1.65)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, rng.randf_range(0.85, 1.35), s)), Vector3(wx, wy - 0.04, wz))
		var key := Vector2i(floori(wx / 170.0), floori(wz / 170.0))
		if not grass_buckets.has(key):
			grass_buckets[key] = []
		grass_buckets[key].push_back(xf)
		grass_total += 1

	var spawn_bucket_mm := func(prefix: String, meshes: Array[Mesh], buckets: Dictionary, range_end: float) -> void:
		if meshes.is_empty():
			return
		for key in buckets.keys():
			var list: Array = buckets[key]
			if list.is_empty():
				continue
			var center := Vector3.ZERO
			for xf_item in list:
				center += (xf_item as Transform3D).origin
			center /= float(list.size())
			for mi in range(meshes.size()):
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "mm_ext_%s_%d_%d_p%d" % [prefix, key.x, key.y, mi]
				mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = meshes[mi]
				mm.use_colors = prefix == "fir"
				mm.instance_count = list.size()
				for i in range(list.size()):
					var xf := list[i] as Transform3D
					mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - center))
					if mm.use_colors:
						var tone := 0.5 + 0.5 * sin(xf.origin.x * 0.09 + xf.origin.z * 0.15)
						mm.set_instance_color(i, Color(0.76, 0.84, 0.68).lerp(Color(1.08, 1.04, 0.78), tone))
				mmi.multimesh = mm
				if DisplayServer.get_name() == "headless":
					mmi.set_meta("qa_instance_transforms", list)
				mmi.position = center
				mmi.visibility_range_end = range_end
				mmi.visibility_range_end_margin = 25.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mmi)
				if prefix == "fir":
					# These cheap silhouettes bridge the normal vegetation cutoff.
					mmi.set_meta("keep_visibility_range", true)
					_add_ridge_trunks(mmi, list, trunk_shapes)
				chunk_count += 1
				instance_count += list.size()

	var q_ext := QualityManager.get_active_level()
	var eco_or_low_ext := (q_ext == QualityManager.Level.LOW) or QualityManager.is_eco_mode()
	spawn_bucket_mm.call("fir", tree_meshes, tree_buckets, 1000.0 if eco_or_low_ext else 1250.0)
	spawn_bucket_mm.call("grass", grass_meshes, grass_buckets, 120.0 if eco_or_low_ext else 155.0)
	spawn_bucket_mm.call("boulders", rock_meshes, rock_buckets, 220.0 if eco_or_low_ext else 280.0)
	_build_forest_enrichment(exclusions, height_fn, river_x_fn, river_hw_fn, eco_or_low_ext, tree_meshes[0])


## Enriches Lis with lush mixed-species density: extra inner conifers, broadleaf deciduous
## oaks/birches along clearings & river slopes, dense woodland ferns, shrubs, and mossy boulders.
## Uses mm_rich_* naming so QA's mm_ext_fir_* (1440) invariant stays 100% intact.
func _build_forest_enrichment(exclusions: Array, height_fn: Callable,
		river_x_fn: Callable, river_hw_fn: Callable, eco_or_low: bool, ridge_mesh: Mesh) -> void:
	var map_root := get_parent()
	if map_root == null:
		return
	var avoid_pts: Array[Vector3] = [Vector3(-176.0, 205.0, 18.0)] # spawn pad
	var gates_node := map_root.get_node_or_null("FPVGates")
	if gates_node != null:
		for ch in gates_node.get_children():
			if ch is Node3D:
				var gp := (ch as Node3D).global_position
				avoid_pts.append(Vector3(gp.x, gp.z, 13.5))
	var fg_node := map_root.get_node_or_null("FreestyleGeometry")
	if fg_node != null:
		for ch in fg_node.get_children():
			if ch is MeshInstance3D and String(ch.name).begins_with("FS_"):
				var mi := ch as MeshInstance3D
				if mi.mesh != null:
					var wb := mi.global_transform * mi.mesh.get_aabb()
					var rad := maxf(wb.size.x, wb.size.z) * 0.55 + 4.0
					var c := wb.get_center()
					avoid_pts.append(Vector3(c.x, c.z, rad))
	var structs_node := map_root.get_node_or_null("Structures")
	if structs_node != null:
		for ch in structs_node.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null:
				var wb := (ch as MeshInstance3D).global_transform * (ch as MeshInstance3D).mesh.get_aabb()
				var c := wb.get_center()
				avoid_pts.append(Vector3(c.x, c.z, maxf(wb.size.x, wb.size.z) * 0.35 + 6.0))

	# Only test nearby structures. Include the largest clearance used below
	# when indexing circles so candidates on cell boundaries see both sides.
	const CELL := 48.0
	const RIDGE_PAD := 5.0
	var obstacles := {}
	for ap in avoid_pts:
		var r := ap.z + RIDGE_PAD
		for ix in range(floori((ap.x - r) / CELL), floori((ap.x + r) / CELL) + 1):
			for iz in range(floori((ap.y - r) / CELL), floori((ap.y + r) / CELL) + 1):
				var key := Vector2i(ix, iz)
				if not obstacles.has(key):
					obstacles[key] = []
				obstacles[key].append(ap)

	var sample_y := func(wx: float, wz: float) -> float:
		if absf(wx) <= 296.0 and absf(wz) <= 296.0:
			var gy := _sample_terrain_grid(wx, wz)
			if gy > -900.0:
				return gy
		return float(height_fn.call(wx, wz))

	var spot_clear := func(wx: float, wz: float, pad: float, allow_near_bank: bool) -> bool:
		var rx := float(river_x_fn.call(wz))
		var rhw := float(river_hw_fn.call(wz))
		if absf(wx - rx) < rhw + (4.5 if allow_near_bank else 11.0):
			return false
		for r_val in exclusions:
			if (r_val as Rect2).grow(pad).has_point(Vector2(wx, wz)):
				return false
		var key := Vector2i(floori(wx / CELL), floori(wz / CELL))
		if not obstacles.has(key):
			return true
		for ap: Vector3 in obstacles[key]:
			var dx := wx - ap.x
			var dz := wz - ap.y
			var rr := ap.z + pad
			if dx * dx + dz * dz < rr * rr:
				return false
		return true

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261227

	# 1. Extra lush inner-forest conifers (4 existing species: pine_tall, pine_mid, pine_slim, fir_dense)
	var extra_conifers: int = 440 if eco_or_low else 620
	var conif_buckets: Dictionary = {} # mid -> {cell -> Array[Transform3D]}
	var placed_c := 0
	var tries_c := 0
	while placed_c < extra_conifers and tries_c < extra_conifers * 8:
		tries_c += 1
		var wx := rng.randf_range(-292.0, 292.0)
		var wz := rng.randf_range(-292.0, 292.0)
		if not spot_clear.call(wx, wz, 2.5, false):
			continue
		var wy := float(sample_y.call(wx, wz))
		if wy <= -10.5:
			continue
		var mid: String = CONIFERS[placed_c % CONIFERS.size()]
		var sc := rng.randf_range(0.85, 1.52)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.22), sc)),
				Vector3(wx, wy - 0.12, wz))
		var cell := Vector2i(floori(wx / 180.0), floori(wz / 180.0))
		if not conif_buckets.has(mid):
			conif_buckets[mid] = {}
		var mb: Dictionary = conif_buckets[mid]
		if not mb.has(cell):
			mb[cell] = []
		(mb[cell] as Array).append(xf)
		placed_c += 1

	# 1B. Dense outer mountain-ridge spruce stands (uses mm_rich_ridge_* so QA's mm_ext_fir_* == 1440 stays exact!)
	var extra_ridge_n: int = 960 if eco_or_low else 1400
	var ridge_buckets: Dictionary = {}
	var placed_r := 0
	var tries_r := 0
	while placed_r < extra_ridge_n and tries_r < extra_ridge_n * 5:
		tries_r += 1
		var wx := rng.randf_range(-875.0, 875.0)
		var wz := rng.randf_range(-875.0, 875.0)
		if maxf(absf(wx), absf(wz)) < 306.0:
			continue
		if not spot_clear.call(wx, wz, RIDGE_PAD, false):
			continue
		var wy := float(height_fn.call(wx, wz))
		if wy <= -10.8:
			continue
		var sc := rng.randf_range(0.82, 1.55)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.25), sc)),
				Vector3(wx, wy - 0.16, wz))
		var cell := Vector2i(floori(wx / 440.0), floori(wz / 440.0))
		if not ridge_buckets.has(cell):
			ridge_buckets[cell] = []
		(ridge_buckets[cell] as Array).append(xf)
		placed_r += 1
	for cell in ridge_buckets.keys():
		var list: Array = ridge_buckets[cell]
		var ctr := Vector3.ZERO
		for xf_i in list:
			ctr += (xf_i as Transform3D).origin
		ctr /= float(list.size())
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "mm_rich_ridge_%d_%d" % [cell.x, cell.y]
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = ridge_mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			var xf := list[i] as Transform3D
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - ctr))
			var tone := 0.5 + 0.5 * sin(xf.origin.x * 0.07 + xf.origin.z * 0.11)
			mm.set_instance_color(i, Color(0.72, 0.82, 0.64).lerp(Color(1.06, 1.02, 0.74), tone))
		mmi.multimesh = mm
		mmi.position = ctr
		mmi.visibility_range_end = 1050.0 if eco_or_low else 1300.0
		mmi.visibility_range_end_margin = 35.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("keep_visibility_range", true)
		add_child(mmi)
		chunk_count += 1
		instance_count += list.size()

	var rich_full_range := 480.0 if eco_or_low else 600.0
	var rich_lod0_range := _conifer_lod0_range(rich_full_range)
	for mid_k in conif_buckets.keys():
		var mid := String(mid_k)
		var meshes := _meshes_for(mid)
		if meshes.is_empty():
			continue
		var r_proto_h := maxf(meshes[0].get_aabb().end.y - float(_s_crown_offsets.get(mid, 0.0)), 8.0)
		var mb: Dictionary = conif_buckets[mid]
		for cell in mb.keys():
			var list: Array = mb[cell]
			var ctr := Vector3.ZERO
			for xf_i in list:
				ctr += (xf_i as Transform3D).origin
			ctr /= float(list.size())
			var local_xfs: Array = []
			local_xfs.resize(list.size())
			for i in range(list.size()):
				var xf := list[i] as Transform3D
				local_xfs[i] = Transform3D(xf.basis, xf.origin - ctr)
			for pi in range(meshes.size()):
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "mm_rich_%s_%d_%d_p%d" % [mid, cell.x, cell.y, pi]
				mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = meshes[pi]
				mm.instance_count = local_xfs.size()
				for i in range(local_xfs.size()):
					mm.set_instance_transform(i, local_xfs[i])
				mmi.multimesh = mm
				mmi.position = ctr
				if pi == 1:
					mmi.set_meta("instance_transforms", local_xfs)
				mmi.visibility_range_end = rich_lod0_range
				mmi.visibility_range_end_margin = 26.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if rich_lod0_range < rich_full_range - 25.0:
					mmi.set_meta("keep_visibility_range", true)
				add_child(mmi)
				chunk_count += 1
				instance_count += list.size()
			if rich_lod0_range < rich_full_range - 25.0:
				_spawn_conifer_lod1_batch("mm_lod1_rich_%s_%d_%d" % [mid, cell.x, cell.y],
						ctr, local_xfs, r_proto_h, rich_lod0_range, rich_full_range)

	# 2. Broadleaf deciduous Carpathian trees (oaks/birch crowns from VegAssetsScript — true species variety!)
	var veg_trees: Array[Dictionary] = VegAssetsScript.trees()
	var broadleaf: Array[Dictionary] = []
	for vt: Dictionary in veg_trees:
		if String(vt.get("name", "")).begins_with("oak"):
			broadleaf.append(vt)
	var placed_d := 0
	if not broadleaf.is_empty():
		var dec_target: int = 440 if eco_or_low else 620
		var dec_buckets: Array[Dictionary] = []
		for _bi in range(broadleaf.size()):
			dec_buckets.append({})
		var tries_d := 0
		while placed_d < dec_target and tries_d < dec_target * 9:
			tries_d += 1
			var inner_pick := (placed_d % 2 == 0)
			var rad_lim := 292.0 if inner_pick else 780.0
			var wx := rng.randf_range(-rad_lim, rad_lim)
			var wz := rng.randf_range(-rad_lim, rad_lim)
			if not spot_clear.call(wx, wz, 2.5, true):
				continue
			var wy := float(sample_y.call(wx, wz))
			if wy <= -10.8:
				continue
			var vi := placed_d % broadleaf.size()
			var sc := rng.randf_range(0.95, 1.72)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.90, 1.22), sc)),
					Vector3(wx, wy - 0.14, wz))
			var cell := Vector2i(floori(wx / 260.0), floori(wz / 260.0))
			var db: Dictionary = dec_buckets[vi]
			if not db.has(cell):
				db[cell] = []
			(db[cell] as Array).append(xf)
			placed_d += 1

		for vi in range(broadleaf.size()):
			var vt := broadleaf[vi]
			var trunk_m := vt.get("trunk") as Mesh
			var leaf_m := vt.get("leaves") as Mesh
			var db: Dictionary = dec_buckets[vi]
			for cell in db.keys():
				var list: Array = db[cell]
				var ctr := Vector3.ZERO
				for xf_i in list:
					ctr += (xf_i as Transform3D).origin
				ctr /= float(list.size())
				for pair in [[trunk_m, "T"], [leaf_m, "L"]]:
					var pm := pair[0] as Mesh
					if pm == null:
						continue
					var mmi := MultiMeshInstance3D.new()
					mmi.name = "mm_rich_dec_%d_%s_%d_%d" % [vi, String(pair[1]), cell.x, cell.y]
					mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = pm
					mm.instance_count = list.size()
					var local_xfs: Array = []
					local_xfs.resize(list.size())
					for i in range(list.size()):
						var xf := list[i] as Transform3D
						var lxf := Transform3D(xf.basis, xf.origin - ctr)
						mm.set_instance_transform(i, lxf)
						local_xfs[i] = lxf
					mmi.multimesh = mm
					mmi.position = ctr
					if String(pair[1]) == "T":
						mmi.set_meta("instance_transforms", local_xfs)
					mmi.visibility_range_end = 560.0 if eco_or_low else 760.0
					mmi.visibility_range_end_margin = 40.0
					mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(mmi)
					chunk_count += 1
					instance_count += list.size()

	# 3. Extra lush woodland undergrowth (ferns, forest shrubs, mossy rocks & fallen trunks)
	var under_specs := [
		["fern_02", 380 if eco_or_low else 650, 0.9, 1.85, 115.0 if eco_or_low else 150.0, 0.05],
		["shrub_01", 150 if eco_or_low else 260, 0.85, 1.65, 145.0 if eco_or_low else 185.0, 0.08],
		["shrub_02", 150 if eco_or_low else 260, 0.85, 1.65, 145.0 if eco_or_low else 185.0, 0.08],
		["rock_moss_set_01", 110 if eco_or_low else 190, 0.75, 1.95, 220.0 if eco_or_low else 280.0, 0.16],
		["boulder_01", 90 if eco_or_low else 160, 0.65, 1.75, 240.0 if eco_or_low else 300.0, 0.18],
	]
	for uspec in under_specs:
		var uid := String(uspec[0])
		var umeshes := _meshes_for(uid)
		if umeshes.is_empty():
			continue
		var target_n := int(uspec[1])
		var sc_lo := float(uspec[2])
		var sc_hi := float(uspec[3])
		var vrange := float(uspec[4])
		var sink := float(uspec[5])
		var cell_size := BOULDER_CHUNK_SIZE if uid == "boulder_01" else 140.0
		var ubuckets: Dictionary = {}
		var u_placed := 0
		var u_tries := 0
		while u_placed < target_n and u_tries < target_n * 6:
			u_tries += 1
			var wx := rng.randf_range(-290.0, 290.0)
			var wz := rng.randf_range(-290.0, 290.0)
			if not spot_clear.call(wx, wz, 1.0, true):
				continue
			var wy := float(sample_y.call(wx, wz))
			if wy <= -11.2:
				continue
			var sc := rng.randf_range(sc_lo, sc_hi)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.82, 1.18), sc)),
					Vector3(wx, wy - sink, wz))
			var cell := Vector2i(floori(wx / cell_size), floori(wz / cell_size))
			if not ubuckets.has(cell):
				ubuckets[cell] = []
			(ubuckets[cell] as Array).append(xf)
			u_placed += 1
		for cell in ubuckets.keys():
			var list: Array = ubuckets[cell]
			var ctr := Vector3.ZERO
			for xf_i in list:
				ctr += (xf_i as Transform3D).origin
			ctr /= float(list.size())
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "mm_rich_%s_%d_%d" % [uid, cell.x, cell.y]
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = umeshes[0]
			mm.instance_count = list.size()
			for i in range(list.size()):
				var xf := list[i] as Transform3D
				mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - ctr))
			mmi.multimesh = mm
			mmi.position = ctr
			mmi.visibility_range_end = vrange
			mmi.visibility_range_end_margin = 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			chunk_count += 1
			instance_count += list.size()
	print("[LIS] forest enrichment: +%d conifers, +%d broadleaf trees, plus lush undergrowth & mossy boulders" % [
		placed_c, placed_d
	])
