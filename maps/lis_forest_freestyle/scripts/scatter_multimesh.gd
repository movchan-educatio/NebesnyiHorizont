extends Node3D
## Rebuilds the Blender scatter as chunked MultiMeshInstance3D nodes.
## One draw per prototype per chunk keeps the iOS budget low.
## NOTE: scatter_transforms.json stores RAW BLENDER coordinates (Z-up).
## glTF/Godot is Y-up, so (bx,by,bz) -> (bx,bz,-by) is mandatory.

const SCATTER_JSON := "res://maps/lis_forest_freestyle/scatter_transforms.json"
const PROTO_DIR := "res://maps/lis_forest_freestyle/meshes/"
const CHUNK_SIZE: float = 85.0
const CONIFERS := ["pine_tall", "pine_mid", "pine_slim", "fir_dense"]

const VIS_RANGE := {
	"pine_tall": 540.0, "pine_mid": 480.0, "fir_dense": 460.0, "pine_slim": 480.0,
	"boulder_01": 220.0, "rock_07": 200.0, "rock_09": 200.0,
	"tree_stump_01": 115.0, "tree_stump_02": 115.0,
	"fern_02": 75.0, "shrub_01": 105.0, "shrub_02": 105.0,
	"shrub_03": 105.0, "shrub_04": 105.0,
	"grass_medium_01": 22.0, "grass_medium_02": 22.0,
	"dead_tree_trunk": 170.0, "dead_tree_trunk_02": 170.0,
	"pine_roots": 110.0, "rock_moss_set_01": 200.0, "rock_moss_set_02": 200.0,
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
		await yield_cb.call(-1.0, "")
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
	var slice_us := Time.get_ticks_usec()
	for mid in _s_scatter_groups.keys():
		var entries: Array = _s_scatter_groups[mid]
		if entries.is_empty():
			continue
		var meshes: Array[Mesh] = _meshes_for(mid)
		if meshes.is_empty():
			push_warning("[LIS] no prototype mesh for " + str(mid))
			continue
		_build_chunks(str(mid), meshes, entries)
		if yield_cb.is_valid() and Time.get_ticks_usec() - slice_us > 16000:
			await yield_cb.call(-1.0, "")
			if not is_instance_valid(self):
				return
			slice_us = Time.get_ticks_usec()
	print("[LIS] MultiMesh async: %d chunks, %d instances, %d ground fixes" % [
			chunk_count, instance_count, fixes_applied])


func _meshes_for(mid: String) -> Array[Mesh]:
	if _s_mesh_cache.has(mid):
		return _s_mesh_cache[mid]
	var out: Array[Mesh] = []
	var path := PROTO_DIR + "proto_%s.glb" % mid
	if not ResourceLoader.exists(path):
		_s_mesh_cache[mid] = out
		return out
	var packed: PackedScene = load(path)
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
		out.push_back(best)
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
	var eco_or_low := (q == QualityManager.Level.LOW) or QualityManager.is_eco_mode()
	var is_grass := (mid == "grass_medium_01" or mid == "grass_medium_02")
	var range_end: float = (19.0 if eco_or_low else 22.0) if is_grass \
			else float(VIS_RANGE.get(mid, 300.0)) * (0.78 if eco_or_low else 1.0)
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
			if mid != "grass_medium_01" and mid != "grass_medium_02":
				mmi.visibility_range_end_margin = 35.0 if CONIFERS.has(mid) else 18.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			else:
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			var keep_shadow := CONIFERS.has(mid) and mi == 0 and not eco_or_low
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if keep_shadow \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.set_meta("instance_transforms", local_list.duplicate())
			add_child(mmi)
			chunk_count += 1
			instance_count += list.size()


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


# A single opaque, vertex-coloured surface per distant fir. The authored
# two-part trees still carry the fine detail throughout the original map.
func _ridge_fir() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for layer in 5:
		var trunk := layer == 0
		var sides := 5 if trunk else 9
		var radius := 0.23 if trunk else 3.1 - 0.42 * layer
		var y := 0.0 if trunk else 1.0 + layer * 2.15
		var top := Vector3.UP * (6.0 if trunk else y + 5.9)
		var tint := Color("584433") if trunk else Color("234437").lightened(0.025 * layer)
		for i in sides:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides + layer) * radius
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides + layer) * radius
			# Stagger branch tips without adding vertices or extra surfaces.
			var ya := y if trunk else y + 0.52 * sin(i * 2.7 + layer)
			var yb := y if trunk else y + 0.52 * sin(((i + 1) % sides) * 2.7 + layer)
			st.set_color(tint if trunk else tint.darkened(0.18))
			st.add_vertex(a + Vector3.UP * ya)
			st.set_color(tint)
			st.add_vertex(top + (a if trunk else Vector3.ZERO))
			st.set_color(tint if trunk else tint.darkened(0.18))
			st.add_vertex(b + Vector3.UP * yb)
			if trunk:
				st.add_vertex(b)
				st.add_vertex(top + a)
				st.add_vertex(top + b)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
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
	var tree_meshes: Array[Mesh] = [_ridge_fir()]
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
		var key := Vector2i(floori(wx / 240.0), floori(wz / 240.0))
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
						mm.set_instance_color(i, Color(0.72, 0.84, 0.92).lerp(Color(1.18, 1.10, 0.86), tone))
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
