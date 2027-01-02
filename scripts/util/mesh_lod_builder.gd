class_name MeshLodBuilder
extends RefCounted

## Fast deterministic runtime mesh LOD & shadow-proxy generator.
## Uses spatial vertex clustering over each surface's AABB, picking one
## original representative vertex per cell (preserving exact UVs, normals,
## tangents and vertex colors without texture-seam smearing).
##
## Supports three workflows:
##   1. build_multi_lod_mesh()  - Injects native Godot 4 per-surface LOD index
##      buffers (LOD0 full detail + LOD1/LOD2/LOD3) on a single ArrayMesh with
##      zero extra draw calls and zero visibility pop-in.
##   2. build_decimated_mesh()  - Builds a compacted lower-poly ArrayMesh (for
##      explicit LOD1/LOD2 MultiMesh rings or Performance/Mobile tiers).
##   3. build_shadow_mesh()     - Builds a compact position-only shadow_mesh.

static var _decimated_cache: Dictionary = {}
static var _multi_lod_cache: Dictionary = {}


static func clear_caches() -> void:
	_decimated_cache.clear()
	_multi_lod_cache.clear()


static func _cache_key(src: Mesh, tag: String) -> String:
	var base := src.resource_path if not src.resource_path.is_empty() else str(src.get_instance_id())
	return "%s|%s" % [base, tag]


static func surface_triangle_count(mesh: Mesh, surface: int) -> int:
	if mesh == null or surface < 0 or surface >= mesh.get_surface_count():
		return 0
	var am := mesh as ArrayMesh
	if am != null:
		var ilen := am.surface_get_array_index_len(surface)
		var cnt := ilen if ilen > 0 else am.surface_get_array_len(surface)
		return cnt / 3
	return mesh.get_faces().size() / 3


static func total_triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total := 0
	for s in range(mesh.get_surface_count()):
		total += surface_triangle_count(mesh, s)
	return total


## Clusters triangle indices of one surface onto a grid_div^3 grid.
## Returns a remapped PackedInt32Array referencing the original vertex array.
static func _cluster_indices(verts: PackedVector3Array, indices: PackedInt32Array,
		grid_div: int, keep_seams_uvs: PackedVector2Array = PackedVector2Array()) -> PackedInt32Array:
	var vcount := verts.size()
	if vcount < 4 or indices.size() < 9 or grid_div < 2:
		return indices
	var bmin := verts[0]
	var bmax := verts[0]
	for i in range(1, vcount):
		var v := verts[i]
		if v.x < bmin.x: bmin.x = v.x
		elif v.x > bmax.x: bmax.x = v.x
		if v.y < bmin.y: bmin.y = v.y
		elif v.y > bmax.y: bmax.y = v.y
		if v.z < bmin.z: bmin.z = v.z
		elif v.z > bmax.z: bmax.z = v.z
	var span := bmax - bmin
	var max_span := maxf(span.x, maxf(span.y, span.z))
	if max_span <= 0.00001:
		return indices
	# Keep isotropic cell size based on the longest axis so thin/flat meshes
	# don't collapse disproportionately along their thin axis.
	var inv_cell := float(grid_div) / max_span
	var cell_rep: Dictionary = {}
	var remap := PackedInt32Array()
	remap.resize(vcount)
	var has_uv := keep_seams_uvs.size() == vcount
	for i in range(vcount):
		var p := (verts[i] - bmin) * inv_cell
		var cx := int(floor(p.x))
		var cy := int(floor(p.y))
		var cz := int(floor(p.z))
		var key: int = (cx & 0x3FF) | ((cy & 0x3FF) << 10) | ((cz & 0x3FF) << 20)
		if has_uv:
			var uv := keep_seams_uvs[i]
			var uq := int(floor(uv.x * 2.0)) & 0x7
			var vq := int(floor(uv.y * 2.0)) & 0x7
			key |= ((uq | (vq << 3)) << 30)
		if cell_rep.has(key):
			remap[i] = int(cell_rep[key])
		else:
			cell_rep[key] = i
			remap[i] = i

	var out := PackedInt32Array()
	var seen_tris: Dictionary = {}
	var icount := indices.size()
	var ti := 0
	while ti + 2 < icount:
		var a := remap[indices[ti]]
		var b := remap[indices[ti + 1]]
		var c := remap[indices[ti + 2]]
		ti += 3
		if a == b or b == c or a == c:
			continue
		# Canonical rotation-preserving key to drop exact duplicate triangles.
		var k0 := a
		var k1 := b
		var k2 := c
		if b < k0 and b < c:
			k0 = b; k1 = c; k2 = a
		elif c < k0 and c < b:
			k0 = c; k1 = a; k2 = b
		var tkey := (k0 & 0xFFFFF) | ((k1 & 0xFFFFF) << 20) | ((k2 & 0xFFFFF) << 40)
		if seen_tris.has(tkey):
			continue
		seen_tris[tkey] = true
		out.append(a)
		out.append(b)
		out.append(c)
	return out if out.size() >= 3 else indices


static func _ensure_indices(arrays: Array) -> PackedInt32Array:
	var idx_v: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx_v is PackedInt32Array and not (idx_v as PackedInt32Array).is_empty():
		return idx_v as PackedInt32Array
	var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var seq := PackedInt32Array()
	seq.resize(verts.size())
	for i in range(verts.size()):
		seq[i] = i
	return seq


## Builds a new ArrayMesh that keeps the original LOD0 geometry and attaches
## native Godot 4 per-surface LOD index buffers + optional decimated shadow_mesh.
## `lod_specs` is an Array of [threshold_float, grid_div_int] pairs, ordered
## from finest to coarsest (e.g. [[0.03, 18], [0.09, 10], [0.22, 6]]).
## Optional `disk_cache_key` persists computed LOD index arrays under
## user://terrain_cache/ so heavy meshes (>50k tris) load in <15 ms on repeat.
static func build_multi_lod_mesh(src: Mesh, lod_specs: Array,
		min_tris: int = 300, attach_shadow_grid: int = 0,
		disk_cache_key: String = "") -> ArrayMesh:
	if src == null:
		return null
	var tag := "mlod_%d_%d" % [lod_specs.size(), attach_shadow_grid]
	for sp in lod_specs:
		tag += "_%.2f_%d" % [float(sp[0]), int(sp[1])]
	var ckey := _cache_key(src, tag)
	if _multi_lod_cache.has(ckey):
		return _multi_lod_cache[ckey] as ArrayMesh

	if total_triangle_count(src) < min_tris:
		return src as ArrayMesh

	var disk_lods: Dictionary = {}
	var disk_path := ""
	var use_disk := (not disk_cache_key.is_empty()) and (not OS.has_environment("QA_NO_TERRAIN_CACHE"))
	if use_disk:
		var safe_key := disk_cache_key.replace("/", "_").replace("\\", "_").replace(":", "_")
		var fname := "mlod_%s_%s.bin" % [safe_key, tag]
		var prebaked_path := "res://tools/pc/mlod/" + fname
		disk_path = "user://terrain_cache/" + fname
		var load_path := prebaked_path if FileAccess.file_exists(prebaked_path) else (disk_path if FileAccess.file_exists(disk_path) else "")
		if not load_path.is_empty():
			var rf := FileAccess.open(load_path, FileAccess.READ)
			if rf != null:
				if rf.get_buffer(4).get_string_from_ascii() == "MLD1":
					var loaded: Variant = rf.get_var(false)
					if loaded is Dictionary:
						disk_lods = loaded
				rf.close()
	var disk_dirty := false

	var dst := ArrayMesh.new()
	dst.resource_name = src.resource_name
	var shadow_mesh: ArrayMesh = ArrayMesh.new() if attach_shadow_grid > 0 else null
	var added_any := false

	for s in range(src.get_surface_count()):
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if src is ArrayMesh:
			prim = (src as ArrayMesh).surface_get_primitive_type(s)
		var arrays := src.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if verts.is_empty():
			continue
		var base_idx := _ensure_indices(arrays)
		arrays[Mesh.ARRAY_INDEX] = base_idx
		var base_tris := base_idx.size() / 3
		var uvs := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array \
				if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array \
				else PackedVector2Array()

		var lods: Dictionary = {}
		if prim == Mesh.PRIMITIVE_TRIANGLES and base_tris >= min_tris:
			var skey := "%d|%d" % [s, verts.size()]
			var cached_s: Variant = disk_lods.get(skey, null)
			if cached_s is Dictionary:
				lods = cached_s as Dictionary
			else:
				var prev_tris := base_tris
				for sp in lod_specs:
					var thresh := float(sp[0])
					var gdiv := int(sp[1])
					var lod_idx := _cluster_indices(verts, base_idx, gdiv, uvs if gdiv >= 10 else PackedVector2Array())
					var ltris := lod_idx.size() / 3
					if ltris >= 4 and ltris < int(float(prev_tris) * 0.85):
						lods[thresh] = lod_idx
						prev_tris = ltris
				if use_disk:
					disk_lods[skey] = lods
					disk_dirty = true

		dst.add_surface_from_arrays(prim, arrays, [], lods)
		var mat := src.surface_get_material(s)
		if mat != null:
			dst.surface_set_material(dst.get_surface_count() - 1, mat)
		added_any = true

		if shadow_mesh != null and prim == Mesh.PRIMITIVE_TRIANGLES:
			var sh_idx := _cluster_indices(verts, base_idx, attach_shadow_grid) if base_tris >= min_tris else base_idx
			var compacted := _compact_position_only(verts, sh_idx)
			shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, compacted)

	if use_disk and disk_dirty and not disk_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://terrain_cache"))
		var wf := FileAccess.open(disk_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("MLD1".to_ascii_buffer())
			wf.store_var(disk_lods)
			wf.close()

	if not added_any:
		return src as ArrayMesh
	if shadow_mesh != null and shadow_mesh.get_surface_count() > 0:
		dst.shadow_mesh = shadow_mesh
	_multi_lod_cache[ckey] = dst
	return dst


## Builds a compacted lower-poly ArrayMesh (vertex buffer is also compacted,
## reducing both GPU vertex processing and VRAM buffer usage).
static func build_decimated_mesh(src: Mesh, grid_div: int,
		min_tris: int = 200, preserve_uv_seams: bool = true) -> ArrayMesh:
	if src == null:
		return null
	var ckey := _cache_key(src, "dec_%d_%d" % [grid_div, 1 if preserve_uv_seams else 0])
	if _decimated_cache.has(ckey):
		return _decimated_cache[ckey] as ArrayMesh
	if total_triangle_count(src) < min_tris:
		return src as ArrayMesh

	var dst := ArrayMesh.new()
	dst.resource_name = "%s_lod%d" % [src.resource_name, grid_div]
	for s in range(src.get_surface_count()):
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if src is ArrayMesh:
			prim = (src as ArrayMesh).surface_get_primitive_type(s)
		var arrays := src.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if verts.is_empty():
			continue
		var base_idx := _ensure_indices(arrays)
		var uvs := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array \
				if preserve_uv_seams and arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array \
				else PackedVector2Array()
		var new_idx := _cluster_indices(verts, base_idx, grid_div, uvs) \
				if (prim == Mesh.PRIMITIVE_TRIANGLES and base_idx.size() / 3 >= min_tris) else base_idx
		var out_arrays := _compact_surface_arrays(arrays, new_idx)
		dst.add_surface_from_arrays(prim, out_arrays)
		var mat := src.surface_get_material(s)
		if mat != null:
			dst.surface_set_material(dst.get_surface_count() - 1, mat)

	if dst.get_surface_count() == 0:
		return src as ArrayMesh
	_decimated_cache[ckey] = dst
	return dst


static func _compact_position_only(verts: PackedVector3Array, indices: PackedInt32Array) -> Array:
	var old_to_new: Dictionary = {}
	var new_verts := PackedVector3Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(indices.size())
	for i in range(indices.size()):
		var oi := indices[i]
		var ni: int
		if old_to_new.has(oi):
			ni = int(old_to_new[oi])
		else:
			ni = new_verts.size()
			old_to_new[oi] = ni
			new_verts.append(verts[oi])
		new_idx[i] = ni
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = new_verts
	out[Mesh.ARRAY_INDEX] = new_idx
	return out


static func _compact_surface_arrays(src_arrays: Array, indices: PackedInt32Array) -> Array:
	var src_verts := src_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var src_norms: PackedVector3Array = src_arrays[Mesh.ARRAY_NORMAL] \
			if src_arrays.size() > Mesh.ARRAY_NORMAL and src_arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array \
			else PackedVector3Array()
	var src_tans: PackedFloat32Array = src_arrays[Mesh.ARRAY_TANGENT] \
			if src_arrays.size() > Mesh.ARRAY_TANGENT and src_arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array \
			else PackedFloat32Array()
	var src_cols: PackedColorArray = src_arrays[Mesh.ARRAY_COLOR] \
			if src_arrays.size() > Mesh.ARRAY_COLOR and src_arrays[Mesh.ARRAY_COLOR] is PackedColorArray \
			else PackedColorArray()
	var src_uv1: PackedVector2Array = src_arrays[Mesh.ARRAY_TEX_UV] \
			if src_arrays.size() > Mesh.ARRAY_TEX_UV and src_arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array \
			else PackedVector2Array()
	var src_uv2: PackedVector2Array = src_arrays[Mesh.ARRAY_TEX_UV2] \
			if src_arrays.size() > Mesh.ARRAY_TEX_UV2 and src_arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array \
			else PackedVector2Array()

	var has_n := src_norms.size() == src_verts.size()
	var has_t := src_tans.size() == src_verts.size() * 4
	var has_c := src_cols.size() == src_verts.size()
	var has_u1 := src_uv1.size() == src_verts.size()
	var has_u2 := src_uv2.size() == src_verts.size()

	var old_to_new: Dictionary = {}
	var dst_verts := PackedVector3Array()
	var dst_norms := PackedVector3Array()
	var dst_tans := PackedFloat32Array()
	var dst_cols := PackedColorArray()
	var dst_uv1 := PackedVector2Array()
	var dst_uv2 := PackedVector2Array()
	var dst_idx := PackedInt32Array()
	dst_idx.resize(indices.size())

	for i in range(indices.size()):
		var oi := indices[i]
		var ni: int
		if old_to_new.has(oi):
			ni = int(old_to_new[oi])
		else:
			ni = dst_verts.size()
			old_to_new[oi] = ni
			dst_verts.append(src_verts[oi])
			if has_n: dst_norms.append(src_norms[oi])
			if has_t:
				var base := oi * 4
				dst_tans.append(src_tans[base])
				dst_tans.append(src_tans[base + 1])
				dst_tans.append(src_tans[base + 2])
				dst_tans.append(src_tans[base + 3])
			if has_c: dst_cols.append(src_cols[oi])
			if has_u1: dst_uv1.append(src_uv1[oi])
			if has_u2: dst_uv2.append(src_uv2[oi])
		dst_idx[i] = ni

	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = dst_verts
	if has_n: out[Mesh.ARRAY_NORMAL] = dst_norms
	if has_t: out[Mesh.ARRAY_TANGENT] = dst_tans
	if has_c: out[Mesh.ARRAY_COLOR] = dst_cols
	if has_u1: out[Mesh.ARRAY_TEX_UV] = dst_uv1
	if has_u2: out[Mesh.ARRAY_TEX_UV2] = dst_uv2
	out[Mesh.ARRAY_INDEX] = dst_idx
	return out
