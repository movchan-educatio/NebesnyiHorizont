class_name RuinsGeometryOverhaul
extends RefCounted
## Comprehensive geometry, grounding, smoke/fire, and architecture overhaul for Ruins.
## Fixes screenshot-verified defects while keeping iOS Metal 60 FPS draw-call budgets tight:
##   - Grounds floating rooftop penthouses (9355-9356) and floating debris/wood chunks (9365).
##   - Flattens sharp polygonal green mounds & dirt pyramids (9357, 9363).
##   - Eliminates the +/-238m ground texture seam with seamless world-space FBM blending (9359).
##   - Seats hovering road/pavement strips to remove ground-level slits (9366).
##   - Replaces detached static EFFECTS_SmokeFire with anchored chimney plumes (9361)
##     and open-top burn barrels with fire originating inside the cavity + continuous smoke (9367-9368).
##   - Dresses plain 12-tri outer cubes & replaces toy outer civic buildings with monumental
##     multi-story weathered architecture (9358) and weathers/fixes freestyle arches (9362).

const GROUND_BLEND_SHADER := preload("res://shaders/ruins_ground_blend.gdshader")
const PLUME_FX_SHADER := preload("res://shaders/ruins_plume_fx.gdshader")
const BARREL_FIRE_SHADER := preload("res://shaders/ruins_barrel_fire.gdshader")

const BURN_BARREL_CENTERS: Array[Vector3] = [
	Vector3(-63.0, 0.10, 35.0),
	Vector3(8.0, 0.10, 6.0),
	Vector3(118.0, 0.10, -30.0),
	Vector3(-198.0, 0.10, 158.0),
]

const CHIMNEY_PLUMES: Array[Dictionary] = [
	{"pos": Vector3(-30.0, 53.6, -48.0), "r0": 2.4, "r1": 10.5, "h": 42.0, "steam": false, "seed": 1.1},
	{"pos": Vector3(-70.0, 40.6, -50.0), "r0": 2.0, "r1": 8.4, "h": 34.0, "steam": false, "seed": 2.4},
	{"pos": Vector3(-414.6, 68.6, 133.1), "r0": 2.5, "r1": 11.2, "h": 46.0, "steam": false, "seed": 3.7},
	{"pos": Vector3(347.6, 50.6, -216.4), "r0": 2.3, "r1": 9.4, "h": 38.0, "steam": false, "seed": 4.9},
	{"pos": Vector3(-275.0, 70.6, 30.0), "r0": 2.7, "r1": 11.4, "h": 44.0, "steam": false, "seed": 6.2},
	{"pos": Vector3(260.0, 56.6, -90.0), "r0": 2.3, "r1": 9.2, "h": 36.0, "steam": false, "seed": 7.5},
	{"pos": Vector3(-215.0, 42.2, 175.0), "r0": 8.2, "r1": 20.5, "h": 48.0, "steam": true, "seed": 9.1},
	{"pos": Vector3(-196.6, 4.45, 111.9), "r0": 0.45, "r1": 3.2, "h": 17.5, "steam": false, "seed": 11.3},
]

static var _ground_dirt_mat: ShaderMaterial = null
static var _ground_grass_mat: ShaderMaterial = null
static var _fs_concrete_mat: StandardMaterial3D = null
static var _fs_glass_mat: StandardMaterial3D = null
static var _fs_yellow_mat: StandardMaterial3D = null
static var _fs_blue_mat: StandardMaterial3D = null


static func clear_static_caches() -> void:
	_ground_dirt_mat = null
	_ground_grass_mat = null
	_fs_concrete_mat = null
	_fs_glass_mat = null
	_fs_yellow_mat = null
	_fs_blue_mat = null


# =========================================================================
# 1. PRE-COLLISION GEOMETRY FIXES (FPV_Ruins_Map.glb)
# =========================================================================
static func _geo_cache_path() -> String:
	return "user://terrain_cache/ruins_geo_overhaul_v1_%d_%d.bin" % [
		FileAccess.get_modified_time("res://maps/ruins/FPV_Ruins_Map.glb"),
		FileAccess.get_modified_time("res://maps/ruins/scripts/ruins_geometry_overhaul.gd"),
	]


static func _node_has_trimesh_collider(mi: MeshInstance3D) -> bool:
	for ch: Node in mi.get_children():
		if ch is StaticBody3D:
			for col: Node in ch.get_children():
				if col is CollisionShape3D and (col as CollisionShape3D).shape is ConcavePolygonShape3D:
					return true
	return false


static func _apply_child_trimesh_faces(mi: MeshInstance3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	for ch: Node in mi.get_children():
		if ch is StaticBody3D:
			for col: Node in ch.get_children():
				if col is CollisionShape3D and (col as CollisionShape3D).shape is ConcavePolygonShape3D:
					((col as CollisionShape3D).shape as ConcavePolygonShape3D).set_faces(faces)


static func fix_map_geometry(map_root: Node3D) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := _geo_cache_path() if use_cache else ""
	if use_cache and FileAccess.file_exists(cache_path):
		var rf := FileAccess.open(cache_path, FileAccess.READ)
		if rf != null:
			var magic := rf.get_buffer(4).get_string_from_ascii()
			if magic == "RGO1":
				var c_pent := rf.get_32()
				var c_deb := rf.get_32()
				var c_mnd := rf.get_32()
				var c_rd := rf.get_32()
				var c_bar := rf.get_32()
				var hide_count := rf.get_32()
				var ok := true
				for _hi in range(hide_count):
					var rpath := rf.get_pascal_string()
					var disable_col := rf.get_8() != 0
					var target := map_root.get_node_or_null(rpath) as MeshInstance3D
					if target == null:
						ok = false
						break
					target.visible = false
					if disable_col:
						for ch: Node in target.get_children():
							if ch is StaticBody3D:
								(ch as StaticBody3D).collision_layer = 0
								(ch as StaticBody3D).collision_mask = 0
				if ok:
					var mod_count := rf.get_32()
					for _mi in range(mod_count):
						var rpath := rf.get_pascal_string()
						var scount := rf.get_32()
						var target := map_root.get_node_or_null(rpath) as MeshInstance3D
						if target == null or not (target.mesh is ArrayMesh):
							ok = false
							break
						var orig_mesh := target.mesh as ArrayMesh
						var new_mesh := ArrayMesh.new()
						for s: int in range(scount):
							var prim := rf.get_32()
							var arrays_v: Variant = rf.get_var(false)
							if not (arrays_v is Array):
								ok = false
								break
							new_mesh.add_surface_from_arrays(prim, arrays_v as Array)
							if s < orig_mesh.get_surface_count():
								var smat: Material = orig_mesh.surface_get_material(s)
								if smat != null:
									new_mesh.surface_set_material(s, smat)
						if not ok:
							break
						var flen := rf.get_32()
						var faces := rf.get_buffer(flen).to_vector3_array() if flen > 0 else PackedVector3Array()
						target.mesh = new_mesh
						if not faces.is_empty():
							_apply_child_trimesh_faces(target, faces)
				rf.close()
				if ok:
					print("[RuinsOverhaul] geometry fixed: penthouses=%d debris=%d mounds=%d roads=%d barrel_tris_cut=%d [cached]" % [
						c_pent, c_deb, c_mnd, c_rd, c_bar
					])
					return
			else:
				rf.close()

	var penthouses_fixed: int = 0
	var debris_fixed: int = 0
	var mounds_fixed: int = 0
	var roads_fixed: int = 0
	var barrel_tris_removed: int = 0
	var hidden_entries: Array = []
	var modified_nodes: Array[MeshInstance3D] = []

	for node: Node in map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm: String = String(mi.name)
		var nl: String = nm.to_lower()

		if nm == "EFFECTS_SmokeFire" or nm == "Train_Smoke":
			mi.visible = false
			if use_cache:
				hidden_entries.append([String(map_root.get_path_to(mi)), false])
			continue

		var arr_mesh := mi.mesh as ArrayMesh
		if arr_mesh == null:
			continue

		if nl.begins_with("grass") or nl.begins_with("dirt"):
			var was_vis := mi.visible
			if _fix_terrain_mound_mesh(mi, arr_mesh, nl.begins_with("grass")):
				mounds_fixed += 1
				if use_cache:
					if was_vis and not mi.visible:
						hidden_entries.append([String(map_root.get_path_to(mi)), nl.begins_with("grass")])
					elif mi.mesh != arr_mesh:
						modified_nodes.append(mi)
			continue

		if nl.begins_with("road_") or nl.begins_with("pavement_"):
			if _fix_hovering_road_mesh(mi, arr_mesh):
				roads_fixed += 1
				if use_cache and mi.mesh != arr_mesh:
					modified_nodes.append(mi)
			continue

		if nm == "PROPS_Barrel_01":
			var stripped: int = _strip_burn_barrel_tris(mi, arr_mesh)
			barrel_tris_removed += stripped
			if use_cache and stripped > 0 and mi.mesh != arr_mesh:
				modified_nodes.append(mi)
			continue

		if nl.begins_with("concrete2_") or nl.begins_with("concrete_") or nl.begins_with("brick_"):
			var fixed_p: int = _ground_floating_penthouses(mi, arr_mesh)
			penthouses_fixed += fixed_p
			if use_cache and fixed_p > 0 and mi.mesh != arr_mesh:
				modified_nodes.append(mi)
			continue

		if nl.begins_with("debris_") or nm == "PROPS_wood" or nm == "PROPS_quiver_tree_01_trunk" \
				or nm == "PROPS_concrete" or nm == "PROPS_rubber":
			var fixed_d: int = _ground_floating_prop_islands(mi, arr_mesh)
			debris_fixed += fixed_d
			if use_cache and fixed_d > 0 and mi.mesh != arr_mesh:
				modified_nodes.append(mi)

	if use_cache and not cache_path.is_empty():
		DirAccess.make_dir_recursive_absolute("user://terrain_cache")
		var wf := FileAccess.open(cache_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("RGO1".to_ascii_buffer())
			wf.store_32(penthouses_fixed)
			wf.store_32(debris_fixed)
			wf.store_32(mounds_fixed)
			wf.store_32(roads_fixed)
			wf.store_32(barrel_tris_removed)
			wf.store_32(hidden_entries.size())
			for he in hidden_entries:
				wf.store_pascal_string(String(he[0]))
				wf.store_8(1 if bool(he[1]) else 0)
			wf.store_32(modified_nodes.size())
			for mi in modified_nodes:
				var am := mi.mesh as ArrayMesh
				wf.store_pascal_string(String(map_root.get_path_to(mi)))
				var scount := am.get_surface_count()
				wf.store_32(scount)
				for s: int in range(scount):
					wf.store_32(am.surface_get_primitive_type(s))
					wf.store_var(am.surface_get_arrays(s))
				var faces_raw := PackedByteArray()
				if _node_has_trimesh_collider(mi):
					faces_raw = am.get_faces().to_byte_array()
				wf.store_32(faces_raw.size())
				if not faces_raw.is_empty():
					wf.store_buffer(faces_raw)
			wf.close()

	print("[RuinsOverhaul] geometry fixed: penthouses=%d debris=%d mounds=%d roads=%d barrel_tris_cut=%d" % [
		penthouses_fixed, debris_fixed, mounds_fixed, roads_fixed, barrel_tris_removed
	])


static func _rebuild_child_trimesh_colliders(mi: MeshInstance3D, new_mesh: ArrayMesh) -> void:
	var faces: PackedVector3Array = PackedVector3Array()
	for ch: Node in mi.get_children():
		if ch is StaticBody3D:
			for col: Node in ch.get_children():
				if col is CollisionShape3D and (col as CollisionShape3D).shape is ConcavePolygonShape3D:
					if faces.is_empty():
						faces = new_mesh.get_faces()
					((col as CollisionShape3D).shape as ConcavePolygonShape3D).set_faces(faces)


static func _recompute_surface_normals(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var nrms := PackedVector3Array()
	nrms.resize(verts.size())
	var tri_n: int = (indices.size() / 3) if not indices.is_empty() else (verts.size() / 3)
	for t: int in range(tri_n):
		var i0: int = indices[t * 3] if not indices.is_empty() else t * 3
		var i1: int = indices[t * 3 + 1] if not indices.is_empty() else t * 3 + 1
		var i2: int = indices[t * 3 + 2] if not indices.is_empty() else t * 3 + 2
		var fn: Vector3 = (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
		nrms[i0] += fn
		nrms[i1] += fn
		nrms[i2] += fn
	for vi: int in range(nrms.size()):
		var v: Vector3 = nrms[vi]
		nrms[vi] = v.normalized() if v.length_squared() > 1e-8 else Vector3.UP
	return nrms


static func _fix_terrain_mound_mesh(mi: MeshInstance3D, arr_mesh: ArrayMesh, is_grass: bool) -> bool:
	var xf: Transform3D = mi.global_transform
	var world_aabb: AABB = xf * arr_mesh.get_aabb()
	if world_aabb.end.y < -0.5:
		mi.visible = false
		return true
	# All inner/mid grass_* meshes are discrete low-poly polygonal green mounds sitting on top of
	# the continuous dirt_0_0 / OuterRuinsGround surface (9357, 9363). Hiding them cleanly removes
	# every sharp triangular ground sliver while our seamless FBM ground shader blends natural dry grass.
	if is_grass:
		mi.visible = false
		for ch: Node in mi.get_children():
			if ch is StaticBody3D:
				(ch as StaticBody3D).collision_layer = 0
				(ch as StaticBody3D).collision_mask = 0
		return true
	var xf_inv: Transform3D = xf.affine_inverse()
	var changed: bool = false
	var scount := arr_mesh.get_surface_count()
	var surf_arrays: Array = []
	surf_arrays.resize(scount)
	for s: int in range(scount):
		var arrays: Array = arr_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var surf_changed: bool = false
		for vi: int in range(verts.size()):
			var wp: Vector3 = xf * verts[vi]
			var r_max: float = maxf(absf(wp.x), absf(wp.z))
			if r_max <= 340.0:
				# Flatten sharp inner dirt pyramids cleanly to ground level (no dark triangular slivers).
				if wp.y > 0.01:
					wp.y = -0.02
					verts[vi] = xf_inv * wp
					surf_changed = true
			elif r_max <= 600.0 and wp.y > 0.25:
				wp.y = 0.08 + minf((wp.y - 0.25) * 0.08, 0.35)
				verts[vi] = xf_inv * wp
				surf_changed = true
		if surf_changed:
			arrays[Mesh.ARRAY_VERTEX] = verts
			var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			arrays[Mesh.ARRAY_NORMAL] = _recompute_surface_normals(verts, idxs)
			changed = true
		surf_arrays[s] = arrays
	if changed:
		var new_mesh := ArrayMesh.new()
		for s: int in range(scount):
			new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), surf_arrays[s])
			var mat: Material = arr_mesh.surface_get_material(s)
			if mat != null:
				new_mesh.surface_set_material(s, mat)
		mi.mesh = new_mesh
		_rebuild_child_trimesh_colliders(mi, new_mesh)
	return changed


static func _fix_hovering_road_mesh(mi: MeshInstance3D, arr_mesh: ArrayMesh) -> bool:
	var xf: Transform3D = mi.global_transform
	var world_aabb: AABB = xf * arr_mesh.get_aabb()
	if world_aabb.position.y < 0.09 or world_aabb.size.y > 0.28:
		return false
	var drop_y: float = world_aabb.position.y - 0.035
	if drop_y <= 0.02:
		return false
	var xf_inv: Transform3D = xf.affine_inverse()
	var new_mesh := ArrayMesh.new()
	for s: int in range(arr_mesh.get_surface_count()):
		var arrays: Array = arr_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vi: int in range(verts.size()):
			var wp: Vector3 = xf * verts[vi]
			wp.y -= drop_y
			verts[vi] = xf_inv * wp
		arrays[Mesh.ARRAY_VERTEX] = verts
		new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), arrays)
		var mat: Material = arr_mesh.surface_get_material(s)
		if mat != null:
			new_mesh.surface_set_material(s, mat)
	mi.mesh = new_mesh
	_rebuild_child_trimesh_colliders(mi, new_mesh)
	return true


static func _strip_burn_barrel_tris(mi: MeshInstance3D, arr_mesh: ArrayMesh) -> int:
	var xf: Transform3D = mi.global_transform
	var removed_total: int = 0
	var new_mesh := ArrayMesh.new()
	for s: int in range(arr_mesh.get_surface_count()):
		var arrays: Array = arr_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var has_idx: bool = arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty()
		var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if has_idx else PackedInt32Array()
		var tri_count: int = (idxs.size() / 3) if has_idx else (verts.size() / 3)
		var kept_idx := PackedInt32Array()
		if has_idx:
			for t: int in range(tri_count):
				var i0: int = idxs[t * 3]
				var i1: int = idxs[t * 3 + 1]
				var i2: int = idxs[t * 3 + 2]
				var c: Vector3 = (xf * verts[i0] + xf * verts[i1] + xf * verts[i2]) / 3.0
				var cut: bool = false
				for bc: Vector3 in BURN_BARREL_CENTERS:
					var dx: float = c.x - bc.x
					var dz: float = c.z - bc.z
					if dx * dx + dz * dz < 0.56 * 0.56:
						cut = true
						break
				if cut:
					removed_total += 1
				else:
					kept_idx.append(i0)
					kept_idx.append(i1)
					kept_idx.append(i2)
			arrays[Mesh.ARRAY_INDEX] = kept_idx
		else:
			var new_verts := PackedVector3Array()
			for t: int in range(tri_count):
				var i0: int = t * 3
				var c: Vector3 = (xf * verts[i0] + xf * verts[i0 + 1] + xf * verts[i0 + 2]) / 3.0
				var cut: bool = false
				for bc: Vector3 in BURN_BARREL_CENTERS:
					var dx: float = c.x - bc.x
					var dz: float = c.z - bc.z
					if dx * dx + dz * dz < 0.56 * 0.56:
						cut = true
						break
				if cut:
					removed_total += 1
				else:
					new_verts.append(verts[i0])
					new_verts.append(verts[i0 + 1])
					new_verts.append(verts[i0 + 2])
			arrays[Mesh.ARRAY_VERTEX] = new_verts
		new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), arrays)
		var mat: Material = arr_mesh.surface_get_material(s)
		if mat != null:
			new_mesh.surface_set_material(s, mat)
	if removed_total > 0:
		mi.mesh = new_mesh
		_rebuild_child_trimesh_colliders(mi, new_mesh)
	return removed_total


static func _find_islands(verts: PackedVector3Array, idxs: PackedInt32Array, xf: Transform3D) -> Array[Dictionary]:
	var has_idx: bool = not idxs.is_empty()
	var tri_n: int = (idxs.size() / 3) if has_idx else (verts.size() / 3)
	if tri_n == 0:
		return []
	var parent_uf := PackedInt32Array()
	parent_uf.resize(tri_n)
	for t: int in range(tri_n):
		parent_uf[t] = t

	var key_to_tri: Dictionary = {}
	for t: int in range(tri_n):
		for k: int in range(3):
			var vi: int = idxs[t * 3 + k] if has_idx else t * 3 + k
			var v: Vector3 = verts[vi]
			var qk := Vector3i(roundi(v.x * 20.0), roundi(v.y * 20.0), roundi(v.z * 20.0))
			if key_to_tri.has(qk):
				var other: int = int(key_to_tri[qk])
				var ra: int = t
				while parent_uf[ra] != ra:
					parent_uf[ra] = parent_uf[parent_uf[ra]]
					ra = parent_uf[ra]
				var rb: int = other
				while parent_uf[rb] != rb:
					parent_uf[rb] = parent_uf[parent_uf[rb]]
					rb = parent_uf[rb]
				if ra != rb:
					parent_uf[rb] = ra
			else:
				key_to_tri[qk] = t

	var groups: Dictionary = {}
	for t: int in range(tri_n):
		var r: int = t
		while parent_uf[r] != r:
			parent_uf[r] = parent_uf[parent_uf[r]]
			r = parent_uf[r]
		if not groups.has(r):
			groups[r] = {"tris": PackedInt32Array(), "vset": {}, "aabb": AABB(), "init": false}
		var g: Dictionary = groups[r]
		(g["tris"] as PackedInt32Array).append(t)
		var vset: Dictionary = g["vset"]
		for k: int in range(3):
			var vi: int = idxs[t * 3 + k] if has_idx else t * 3 + k
			vset[vi] = true
			var wp: Vector3 = xf * verts[vi]
			if not bool(g["init"]):
				g["aabb"] = AABB(wp, Vector3.ZERO)
				g["init"] = true
			else:
				g["aabb"] = (g["aabb"] as AABB).expand(wp)

	var out: Array[Dictionary] = []
	for g_val: Variant in groups.values():
		out.append(g_val as Dictionary)
	return out


static func _ground_floating_penthouses(mi: MeshInstance3D, arr_mesh: ArrayMesh) -> int:
	var xf: Transform3D = mi.global_transform
	var xf_inv: Transform3D = xf.affine_inverse()
	var fixed_count: int = 0
	var changed: bool = false
	var scount := arr_mesh.get_surface_count()
	var surf_arrays: Array = []
	surf_arrays.resize(scount)
	for s: int in range(scount):
		var arrays: Array = arr_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var islands: Array[Dictionary] = _find_islands(verts, idxs, xf)
		var surf_changed: bool = false
		for isl: Dictionary in islands:
			var box: AABB = isl["aabb"] as AABB
			var tcount: int = (isl["tris"] as PackedInt32Array).size()
			# Rooftop elevator/mechanical penthouses sit at y_min >= 14m with a ~0.55m gap above roof floors.
			if box.position.y >= 14.0 and box.size.y >= 2.5 and box.size.x >= 3.5 and box.size.z >= 3.5 and tcount <= 96:
				var vset: Dictionary = isl["vset"] as Dictionary
				var base_cut: float = box.position.y + 0.35
				for vi_key: Variant in vset.keys():
					var vi: int = int(vi_key)
					var wp: Vector3 = xf * verts[vi]
					if wp.y <= base_cut:
						wp.y -= 0.85
						verts[vi] = xf_inv * wp
				surf_changed = true
				fixed_count += 1
		if surf_changed:
			arrays[Mesh.ARRAY_VERTEX] = verts
			changed = true
		surf_arrays[s] = arrays
	if changed:
		var new_mesh := ArrayMesh.new()
		for s: int in range(scount):
			new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), surf_arrays[s])
			var mat: Material = arr_mesh.surface_get_material(s)
			if mat != null:
				new_mesh.surface_set_material(s, mat)
		mi.mesh = new_mesh
		_rebuild_child_trimesh_colliders(mi, new_mesh)
	return fixed_count


static func _ground_floating_prop_islands(mi: MeshInstance3D, arr_mesh: ArrayMesh) -> int:
	var xf: Transform3D = mi.global_transform
	var xf_inv: Transform3D = xf.affine_inverse()
	var fixed_count: int = 0
	var changed: bool = false
	var scount := arr_mesh.get_surface_count()
	var surf_arrays: Array = []
	surf_arrays.resize(scount)
	for s: int in range(scount):
		var arrays: Array = arr_mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var islands: Array[Dictionary] = _find_islands(verts, idxs, xf)
		var surf_changed: bool = false
		for isl: Dictionary in islands:
			var box: AABB = isl["aabb"] as AABB
			# Any ground-level prop/debris/tree stump floating >16cm above ground (below 5.5m roof height).
			if box.position.y > 0.16 and box.position.y < 5.5:
				var drop: float = box.position.y + 0.06
				var vset: Dictionary = isl["vset"] as Dictionary
				for vi_key: Variant in vset.keys():
					var vi: int = int(vi_key)
					var wp: Vector3 = xf * verts[vi]
					wp.y -= drop
					verts[vi] = xf_inv * wp
				surf_changed = true
				fixed_count += 1
		if surf_changed:
			arrays[Mesh.ARRAY_VERTEX] = verts
			changed = true
		surf_arrays[s] = arrays
	if changed:
		var new_mesh := ArrayMesh.new()
		for s: int in range(scount):
			new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), surf_arrays[s])
			var mat: Material = arr_mesh.surface_get_material(s)
			if mat != null:
				new_mesh.surface_set_material(s, mat)
		mi.mesh = new_mesh
		_rebuild_child_trimesh_colliders(mi, new_mesh)
	return fixed_count


# =========================================================================
# 2. SEAMLESS GROUND, BURN BARRELS, ANCHORED CHIMNEYS & OUTER FACADES
# =========================================================================
static func build_ruins_overhaul_visuals(map_root: Node3D, peri_root: Node3D,
		get_tex: Callable, qlevel: int) -> void:
	if map_root == null or not is_instance_valid(map_root):
		return
	_apply_seamless_ground_shader(map_root, peri_root, get_tex)
	_build_open_burn_barrels(map_root, get_tex)
	_build_chimney_smoke_plumes(map_root, qlevel)
	if peri_root != null and is_instance_valid(peri_root):
		_dress_outer_cubic_buildings(map_root, peri_root, get_tex)


static func _ensure_ground_materials(get_tex: Callable) -> void:
	if _ground_dirt_mat != null and _ground_grass_mat != null:
		return
	var dirt_diff: Texture2D = get_tex.call("brown_mud_02", "diff") as Texture2D
	var dirt_nor: Texture2D = get_tex.call("brown_mud_02", "nor") as Texture2D
	var grav_diff: Texture2D = get_tex.call("gravel_floor_02", "diff") as Texture2D
	var grav_nor: Texture2D = get_tex.call("gravel_floor_02", "nor") as Texture2D
	var grass_diff: Texture2D = get_tex.call("grass_ground", "diff") as Texture2D

	var mat := ShaderMaterial.new()
	mat.shader = GROUND_BLEND_SHADER
	mat.resource_name = "RuinsSeamlessGround"
	if dirt_diff != null:
		mat.set_shader_parameter("dirt_tex", dirt_diff)
	if dirt_nor != null:
		mat.set_shader_parameter("dirt_nor", dirt_nor)
	mat.set_shader_parameter("has_dirt_nor", dirt_nor != null)
	if grav_diff != null:
		mat.set_shader_parameter("gravel_tex", grav_diff)
	elif dirt_diff != null:
		mat.set_shader_parameter("gravel_tex", dirt_diff)
	if grav_nor != null:
		mat.set_shader_parameter("gravel_nor", grav_nor)
	mat.set_shader_parameter("has_gravel_nor", grav_nor != null)
	if grass_diff != null:
		mat.set_shader_parameter("grass_tex", grass_diff)
	mat.set_shader_parameter("has_grass_tex", grass_diff != null)
	mat.set_shader_parameter("grass_bias", 0.08)
	_ground_dirt_mat = mat

	var gmat := mat.duplicate() as ShaderMaterial
	gmat.resource_name = "RuinsSeamlessGroundGrass"
	gmat.set_shader_parameter("grass_bias", 0.30)
	_ground_grass_mat = gmat


static func _apply_seamless_ground_shader(map_root: Node3D, peri_root: Node3D, get_tex: Callable) -> void:
	_ensure_ground_materials(get_tex)
	if _ground_dirt_mat == null:
		return
	if peri_root != null and is_instance_valid(peri_root):
		var og := peri_root.get_node_or_null("OuterRuinsGround") as MeshInstance3D
		if og != null:
			og.material_override = _ground_dirt_mat
	for node: Node in map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var nl: String = String(mi.name).to_lower()
		if nl.begins_with("dirt_") or nl.begins_with("gravel_"):
			for s: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, _ground_dirt_mat)
		elif nl.begins_with("grass_"):
			for s: int in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, _ground_grass_mat)


static func _build_tapered_tube_mesh(r_bot: float, r_top: float, height: float,
		radial_segs: int, height_segs: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j: int in range(height_segs):
		var v0: float = float(j) / float(height_segs)
		var v1: float = float(j + 1) / float(height_segs)
		var y0: float = v0 * height
		var y1: float = v1 * height
		var r0: float = lerpf(r_bot, r_top, pow(v0, 0.85))
		var r1: float = lerpf(r_bot, r_top, pow(v1, 0.85))
		for i: int in range(radial_segs):
			var u0: float = float(i) / float(radial_segs)
			var u1: float = float(i + 1) / float(radial_segs)
			var a0: float = u0 * TAU
			var a1: float = u1 * TAU
			var c0: float = cos(a0); var s0: float = sin(a0)
			var c1: float = cos(a1); var s1: float = sin(a1)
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
	return st.commit()


static func _build_open_barrel_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 16
	var h: float = 0.94
	var r_out: float = 0.31
	var r_in: float = 0.285
	var rings: Array[Vector2] = [
		Vector2(r_out, -0.04),
		Vector2(r_out, 0.28),
		Vector2(r_out + 0.018, 0.31),
		Vector2(r_out, 0.34),
		Vector2(r_out, 0.60),
		Vector2(r_out + 0.018, 0.63),
		Vector2(r_out, 0.66),
		Vector2(r_out, h),
		Vector2(r_in, h),
		Vector2(r_in, 0.52),
	]
	for ri: int in range(rings.size() - 1):
		var a_r: float = rings[ri].x; var a_y: float = rings[ri].y
		var b_r: float = rings[ri + 1].x; var b_y: float = rings[ri + 1].y
		var v0: float = clampf((a_y + 0.04) / (h + 0.04), 0.0, 1.0)
		var v1: float = clampf((b_y + 0.04) / (h + 0.04), 0.0, 1.0)
		for i: int in range(segs):
			var u0: float = float(i) / float(segs)
			var u1: float = float(i + 1) / float(segs)
			var ang0: float = u0 * TAU; var ang1: float = u1 * TAU
			var c0: float = cos(ang0); var s0: float = sin(ang0)
			var c1: float = cos(ang1); var s1: float = sin(ang1)
			var p00 := Vector3(c0 * a_r, a_y, s0 * a_r)
			var p10 := Vector3(c1 * a_r, a_y, s1 * a_r)
			var p11 := Vector3(c1 * b_r, b_y, s1 * b_r)
			var p01 := Vector3(c0 * b_r, b_y, s0 * b_r)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


static func _build_crossed_flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = 1.68
	var w_bot: float = 0.25
	var w_top: float = 0.14
	var steps: int = 6
	for sheet: int in range(3):
		var ang: float = float(sheet) * (PI / 3.0)
		var dx: float = cos(ang)
		var dz: float = sin(ang)
		var nrm := Vector3(-dz, 0.0, dx)
		for j: int in range(steps):
			var v0: float = float(j) / float(steps)
			var v1: float = float(j + 1) / float(steps)
			var y0: float = v0 * h
			var y1: float = v1 * h
			var r0: float = lerpf(w_bot, w_top, v0) * (1.0 + 0.18 * sin(v0 * PI))
			var r1: float = lerpf(w_bot, w_top, v1) * (1.0 + 0.18 * sin(v1 * PI))
			var p00 := Vector3(-dx * r0, y0, -dz * r0)
			var p10 := Vector3(dx * r0, y0, dz * r0)
			var p11 := Vector3(dx * r1, y1, dz * r1)
			var p01 := Vector3(-dx * r1, y1, -dz * r1)
			st.set_normal(nrm); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p00)
			st.set_normal(nrm); st.set_uv(Vector2(1.0, v0)); st.add_vertex(p10)
			st.set_normal(nrm); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p11)
			st.set_normal(nrm); st.set_uv(Vector2(0.0, v0)); st.add_vertex(p00)
			st.set_normal(nrm); st.set_uv(Vector2(1.0, v1)); st.add_vertex(p11)
			st.set_normal(nrm); st.set_uv(Vector2(0.0, v1)); st.add_vertex(p01)
	return st.commit()


static func _build_open_burn_barrels(map_root: Node3D, get_tex: Callable) -> void:
	var existing := map_root.get_node_or_null("RuinsBurningBarrels")
	if existing != null:
		return
	var root := Node3D.new()
	root.name = "RuinsBurningBarrels"
	map_root.add_child(root)

	var barrel_mesh: ArrayMesh = _build_open_barrel_mesh()
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_color = Color(0.32, 0.15, 0.11, 1.0)
	var rust_t: Texture2D = get_tex.call("rust_coarse_01", "diff") as Texture2D
	var rust_n: Texture2D = get_tex.call("rust_coarse_01", "nor") as Texture2D
	if rust_t != null:
		barrel_mat.albedo_texture = rust_t
	if rust_n != null:
		barrel_mat.normal_enabled = true
		barrel_mat.normal_texture = rust_n
		barrel_mat.normal_scale = 0.9
	barrel_mat.roughness = 0.84
	barrel_mat.metallic = 0.35
	barrel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var ember_mesh := CylinderMesh.new()
	ember_mesh.top_radius = 0.27
	ember_mesh.bottom_radius = 0.27
	ember_mesh.height = 0.14
	ember_mesh.radial_segments = 12
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.18, 0.06, 0.02, 1.0)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.34, 0.04)
	ember_mat.emission_energy_multiplier = 3.6
	ember_mat.roughness = 0.95

	var flame_mesh: ArrayMesh = _build_crossed_flame_mesh()
	var bsmoke_mesh: ArrayMesh = _build_tapered_tube_mesh(0.24, 1.48, 7.6, 10, 8)
	var col_cyl := CylinderShape3D.new()
	col_cyl.radius = 0.32
	col_cyl.height = 0.96

	var col_body := StaticBody3D.new()
	col_body.name = "BurnBarrelCol"
	col_body.collision_layer = 1
	col_body.collision_mask = 1
	root.add_child(col_body)

	for i: int in range(BURN_BARREL_CENTERS.size()):
		var pos: Vector3 = BURN_BARREL_CENTERS[i]
		var holder := Node3D.new()
		holder.name = "OpenBurnBarrel_%d" % i
		holder.position = pos
		root.add_child(holder)

		var bmi := MeshInstance3D.new()
		bmi.name = "Shell"
		bmi.mesh = barrel_mesh
		bmi.material_override = barrel_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		bmi.visibility_range_end = 260.0
		holder.add_child(bmi)

		var emi := MeshInstance3D.new()
		emi.name = "EmberBed"
		emi.mesh = ember_mesh
		emi.material_override = ember_mat
		emi.position = Vector3(0.0, 0.68, 0.0)
		emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		emi.visibility_range_end = 180.0
		holder.add_child(emi)

		# Flame starts DEEP INSIDE open barrel cavity (y=0.60m), well below rim (0.94m) -> ZERO gap!
		var fmat := ShaderMaterial.new()
		fmat.shader = BARREL_FIRE_SHADER
		fmat.set_shader_parameter("phase_seed", float(i) * 2.37)
		fmat.set_shader_parameter("speed", 3.6 + float(i % 2) * 0.5)
		fmat.set_shader_parameter("intensity", 3.8)
		var fmi := MeshInstance3D.new()
		fmi.name = "Flame"
		fmi.mesh = flame_mesh
		fmi.material_override = fmat
		fmi.position = Vector3(0.0, 0.60, 0.0)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.visibility_range_end = 220.0
		holder.add_child(fmi)

		# Smoke starts inside the upper flame (y=1.42m) so it seamlessly continues the fire!
		var smat := ShaderMaterial.new()
		smat.shader = PLUME_FX_SHADER
		smat.set_shader_parameter("smoke_color_base", Color(0.18, 0.16, 0.15))
		smat.set_shader_parameter("smoke_color_tip", Color(0.42, 0.41, 0.40))
		smat.set_shader_parameter("alpha_max", 0.52)
		smat.set_shader_parameter("scroll_speed", 0.72)
		smat.set_shader_parameter("wind_drift", Vector2(2.4, -1.5))
		smat.set_shader_parameter("sway_amp", 0.35)
		smat.set_shader_parameter("phase_seed", float(i) * 1.91)
		smat.set_shader_parameter("warm_base_glow", 0.90)
		var smi := MeshInstance3D.new()
		smi.name = "Smoke"
		smi.mesh = bsmoke_mesh
		smi.material_override = smat
		smi.position = Vector3(0.0, 1.42, 0.0)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.visibility_range_end = 260.0
		holder.add_child(smi)

		var cs := CollisionShape3D.new()
		cs.shape = col_cyl
		cs.position = pos + Vector3(0.0, 0.46, 0.0)
		col_body.add_child(cs)


static func _build_chimney_smoke_plumes(map_root: Node3D, qlevel: int) -> void:
	var existing := map_root.get_node_or_null("RuinsChimneyPlumes")
	if existing != null:
		return
	var root := Node3D.new()
	root.name = "RuinsChimneyPlumes"
	map_root.add_child(root)
	var rsegs: int = 12 if qlevel == QualityManager.Level.LOW else 16
	var hsegs: int = 12 if qlevel == QualityManager.Level.LOW else 16

	for i: int in range(CHIMNEY_PLUMES.size()):
		var spec: Dictionary = CHIMNEY_PLUMES[i]
		var is_steam: bool = bool(spec["steam"])
		var r0: float = float(spec["r0"])
		var r1: float = float(spec["r1"])
		var h: float = float(spec["h"])
		var mesh: ArrayMesh = _build_tapered_tube_mesh(r0, r1, h, rsegs, hsegs)
		var mat := ShaderMaterial.new()
		mat.shader = PLUME_FX_SHADER
		if is_steam:
			mat.set_shader_parameter("smoke_color_base", Color(0.62, 0.61, 0.59))
			mat.set_shader_parameter("smoke_color_tip", Color(0.74, 0.73, 0.71))
			mat.set_shader_parameter("alpha_max", 0.42)
			mat.set_shader_parameter("scroll_speed", 0.34)
			mat.set_shader_parameter("wind_drift", Vector2(18.0, -11.0))
			mat.set_shader_parameter("sway_amp", 2.4)
		else:
			mat.set_shader_parameter("smoke_color_base", Color(0.24, 0.22, 0.21))
			mat.set_shader_parameter("smoke_color_tip", Color(0.50, 0.48, 0.47))
			mat.set_shader_parameter("alpha_max", 0.58)
			mat.set_shader_parameter("scroll_speed", 0.42)
			mat.set_shader_parameter("wind_drift", Vector2(15.0, -9.5))
			mat.set_shader_parameter("sway_amp", 1.8)
		mat.set_shader_parameter("phase_seed", float(spec["seed"]))

		var mi := MeshInstance3D.new()
		mi.name = "ChimneyPlume_%d" % i
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = spec["pos"] as Vector3
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 1150.0
		mi.custom_aabb = AABB(Vector3(-r1 - 24.0, -2.0, -r1 - 24.0), Vector3((r1 + 24.0) * 2.0, h + 6.0, (r1 + 24.0) * 2.0))
		root.add_child(mi)


# =========================================================================
# 3. DRESS PLAIN OUTER 12-TRI CUBES (PER-ISLAND EXACT OBB!) WITH MONUMENTAL FACADE DEPTH
# =========================================================================
static func _compute_island_obb(verts: PackedVector3Array, idxs: PackedInt32Array,
		isl: Dictionary, xf: Transform3D) -> Dictionary:
	var tris: PackedInt32Array = isl["tris"] as PackedInt32Array
	var has_idx: bool = not idxs.is_empty()
	var best_len2: float = 0.0
	var best_dir := Vector2(1.0, 0.0)
	for t_i: int in range(tris.size()):
		var t: int = tris[t_i]
		var p: Array[Vector3] = []
		for k: int in range(3):
			var vi: int = idxs[t * 3 + k] if has_idx else t * 3 + k
			p.append(xf * verts[vi])
		for e: int in range(3):
			var a: Vector3 = p[e]
			var b: Vector3 = p[(e + 1) % 3]
			if absf(a.y - b.y) < 0.25:
				var d2 := Vector2(b.x - a.x, b.z - a.z)
				var l2: float = d2.length_squared()
				if l2 > best_len2:
					best_len2 = l2
					best_dir = d2.normalized()
	var yaw: float = atan2(best_dir.x, best_dir.y)
	var rot_inv := Basis(Vector3.UP, -yaw)
	var vset: Dictionary = isl["vset"] as Dictionary
	var min_v := Vector3(1e9, 1e9, 1e9)
	var max_v := Vector3(-1e9, -1e9, -1e9)
	for vi_key: Variant in vset.keys():
		var lp: Vector3 = rot_inv * (xf * verts[int(vi_key)])
		min_v.x = minf(min_v.x, lp.x); min_v.y = minf(min_v.y, lp.y); min_v.z = minf(min_v.z, lp.z)
		max_v.x = maxf(max_v.x, lp.x); max_v.y = maxf(max_v.y, lp.y); max_v.z = maxf(max_v.z, lp.z)
	var sz: Vector3 = max_v - min_v
	var local_ctr: Vector3 = (min_v + max_v) * 0.5
	var world_ctr: Vector3 = Basis(Vector3.UP, yaw) * local_ctr
	return {"yaw": yaw, "center": world_ctr, "size": sz, "base_y": min_v.y, "top_y": max_v.y}


static func _dress_outer_cubic_buildings(map_root: Node3D, peri_root: Node3D, get_tex: Callable) -> void:
	if peri_root.get_node_or_null("RuinsOuterFacadeDetail") != null:
		return
	var detail_root := Node3D.new()
	detail_root.name = "RuinsOuterFacadeDetail"
	peri_root.add_child(detail_root)

	var concrete_xfs: Array[Transform3D] = []
	var concrete_cols: Array[Color] = []
	var glass_xfs: Array[Transform3D] = []
	var steel_xfs: Array[Transform3D] = []
	var roof_xfs: Array[Transform3D] = []

	var palette: Array[Color] = [
		Color(0.55, 0.52, 0.47),
		Color(0.60, 0.50, 0.42),
		Color(0.49, 0.51, 0.53),
		Color(0.57, 0.45, 0.39),
		Color(0.52, 0.52, 0.46),
		Color(0.46, 0.44, 0.41),
	]
	var bidx: int = 0
	for node: Node in map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nl: String = String(mi.name).to_lower()
		if not (nl.begins_with("concrete2_") or nl.begins_with("concrete_")):
			continue
		var arr_mesh := mi.mesh as ArrayMesh
		if arr_mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		for s: int in range(arr_mesh.get_surface_count()):
			var arrays: Array = arr_mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var islands: Array[Dictionary] = _find_islands(verts, idxs, xf)
			for isl: Dictionary in islands:
				var tcount: int = (isl["tris"] as PackedInt32Array).size()
				var aabb: AABB = isl["aabb"] as AABB
				# ONLY dress actual plain low-poly outer box buildings (<=36 tris), NEVER multi-building chunks!
				if tcount > 36 or aabb.position.y > 1.2 or aabb.size.y < 8.5:
					continue
				var obb: Dictionary = _compute_island_obb(verts, idxs, isl, xf)
				var sz: Vector3 = obb["size"] as Vector3
				var w: float = sz.x
				var h: float = sz.y
				var d: float = sz.z
				if w < 12.0 or d < 12.0 or w > 110.0 or d > 110.0:
					continue
				var yaw: float = float(obb["yaw"])
				var c: Vector3 = obb["center"] as Vector3
				var base_y: float = float(obb["base_y"])
				var b_rot := Basis(Vector3.UP, yaw)
				var base_xf := Transform3D(b_rot, Vector3(c.x, base_y, c.z))

				var tone: Color = palette[bidx % palette.size()]
				var trim_tone: Color = tone.lightened(0.14)
				var dark_tone: Color = tone.darkened(0.22)
				bidx += 1

				# Solid masonry cladding shell wrapped tightly over the plain cube (prevents pitch-black/see-through look).
				concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(w + 0.10, h, d + 0.10)),
						Vector3(0.0, h * 0.5, 0.0)))
				concrete_cols.append(tone)

				# Dark tar-gravel roof membrane inside parapet so roofs don't look like bright blank white slabs.
				roof_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(w - 0.6, 0.35, d - 0.6)),
						Vector3(0.0, h + 0.08, 0.0)))

				var stories: int = maxi(2, int(round(h / 3.85)))
				var floor_h: float = h / float(stories)

				# Horizontal floor belt ledges + solid plinth + roofline parapet coping.
				concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(w + 0.90, 1.6, d + 0.90)),
						Vector3(0.0, 0.70, 0.0)))
				concrete_cols.append(dark_tone)
				for fl: int in range(1, stories + 1):
					var fy: float = float(fl) * floor_h
					var is_roof: bool = (fl == stories)
					var bh: float = 1.05 if is_roof else 0.44
					var col_use: Color = trim_tone if is_roof else dark_tone
					concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(w + 0.80, bh, d + 0.80)),
							Vector3(0.0, fy + (0.42 if is_roof else 0.0), 0.0)))
					concrete_cols.append(col_use)

				# Vertical structural pilasters on all 4 facades.
				var nx: int = clampi(int(round(w / 6.0)), 3, 12)
				var nz: int = clampi(int(round(d / 6.0)), 3, 12)
				for ix: int in range(nx + 1):
					var px: float = lerpf(-w * 0.5 + 0.4, w * 0.5 - 0.4, float(ix) / float(nx))
					for sgn_z: float in [-1.0, 1.0]:
						var pz: float = sgn_z * (d * 0.5 + 0.28)
						concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.78, h + 0.65, 0.56)),
								Vector3(px, h * 0.5 + 0.15, pz)))
						concrete_cols.append(trim_tone)
				for iz: int in range(nz + 1):
					var pz2: float = lerpf(-d * 0.5 + 0.4, d * 0.5 - 0.4, float(iz) / float(nz))
					for sgn_x: float in [-1.0, 1.0]:
						var px2: float = sgn_x * (w * 0.5 + 0.28)
						concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.56, h + 0.65, 0.78)),
								Vector3(px2, h * 0.5 + 0.15, pz2)))
						concrete_cols.append(trim_tone)

				# Recessed reflective dark windows & concrete sills between pilasters on every story.
				var bay_w: float = (w - 0.8) / float(nx)
				var bay_d: float = (d - 0.8) / float(nz)
				for fl: int in range(stories):
					var wy: float = (float(fl) + 0.54) * floor_h
					var wh: float = clampf(floor_h * 0.52, 1.4, 2.2)
					for ix: int in range(nx):
						var bx: float = -w * 0.5 + 0.4 + (float(ix) + 0.5) * bay_w
						var ww: float = maxf(bay_w - 1.25, 1.4)
						for sgn_z: float in [-1.0, 1.0]:
							var gz: float = sgn_z * (d * 0.5 + 0.12)
							glass_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(ww, wh, 0.16)), Vector3(bx, wy, gz)))
							concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(ww + 0.34, 0.22, 0.48)),
									Vector3(bx, wy - wh * 0.5 - 0.11, gz + sgn_z * 0.12)))
							concrete_cols.append(trim_tone)
					for iz: int in range(nz):
						var bz: float = -d * 0.5 + 0.4 + (float(iz) + 0.5) * bay_d
						var wd: float = maxf(bay_d - 1.25, 1.4)
						for sgn_x: float in [-1.0, 1.0]:
							var gx: float = sgn_x * (w * 0.5 + 0.12)
							glass_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.16, wh, wd)), Vector3(gx, wy, bz)))
							concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.48, 0.22, wd + 0.34)),
									Vector3(gx + sgn_x * 0.12, wy - wh * 0.5 - 0.11, bz)))
							concrete_cols.append(trim_tone)

				# Grounded rooftop elevator penthouse + steel HVAC units & mast (seated -0.4m into roof!).
				var ph_w: float = clampf(w * 0.24, 5.5, 14.0)
				var ph_d: float = clampf(d * 0.24, 5.0, 12.0)
				concrete_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(ph_w, 4.4, ph_d)),
						Vector3(-w * 0.16, h + 1.8, -d * 0.14)))
				concrete_cols.append(dark_tone)
				steel_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(4.4, 2.3, 3.6)),
						Vector3(w * 0.18, h + 1.0, d * 0.16)))
				steel_xfs.append(base_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(0.28, 8.0, 0.28)),
						Vector3(-w * 0.16, h + 7.5, -d * 0.14)))

	print("[RuinsOverhaul] dressed %d plain outer cube buildings with OBB architectural facades" % bidx)

	var cube := BoxMesh.new()
	cube.size = Vector3.ONE

	var cmat := StandardMaterial3D.new()
	var cdiff_shared: Texture2D = get_tex.call("concrete_slab_wall_02", "diff") as Texture2D
	var cnor_shared: Texture2D = get_tex.call("concrete_slab_wall_02", "nor") as Texture2D
	if cdiff_shared != null:
		cmat.albedo_texture = cdiff_shared
	if cnor_shared != null:
		cmat.normal_enabled = true
		cmat.normal_texture = cnor_shared
		cmat.normal_scale = 0.85
	cmat.vertex_color_use_as_albedo = true
	cmat.uv1_triplanar = true
	cmat.uv1_world_triplanar = true
	cmat.uv1_scale = Vector3(0.20, 0.20, 0.20)
	cmat.roughness = 0.90
	cmat.metallic = 0.0
	_spawn_colored_box_mm(detail_root, "OuterFacadesConcrete_MM", cube, concrete_xfs, concrete_cols, cmat, 980.0)

	var rmat := StandardMaterial3D.new()
	var rdiff: Texture2D = get_tex.call("gravel_floor_02", "diff") as Texture2D
	if rdiff != null:
		rmat.albedo_texture = rdiff
	rmat.albedo_color = Color(0.24, 0.24, 0.25, 1.0)
	rmat.uv1_triplanar = true
	rmat.uv1_world_triplanar = true
	rmat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	rmat.roughness = 0.95
	_spawn_plain_box_mm(detail_root, "OuterFacadesRoof_MM", cube, roof_xfs, rmat, 980.0)

	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.045, 0.046, 0.048, 1.0)
	gmat.roughness = 0.96
	gmat.metallic = 0.0
	gmat.metallic_specular = 0.05
	_spawn_plain_box_mm(detail_root, "OuterFacadesAlcoves_MM", cube, glass_xfs, gmat, 920.0)

	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.24, 0.25, 0.26, 1.0)
	smat.roughness = 0.66
	smat.metallic = 0.56
	_spawn_plain_box_mm(detail_root, "OuterFacadesSteel_MM", cube, steel_xfs, smat, 860.0)


# =========================================================================
# 4. MONUMENTAL HOLLOW FLY-THROUGH CIVIC COMPLEXES (NO WINDOWS / NO GLASS — OPEN CUTOUTS!)
# =========================================================================
static func build_monumental_civic_complex(parent: Node3D, pos: Vector2, yaw: float,
		style: String, get_tex: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "RuinsCivicComplex_" + style
	root.position = Vector3(pos.x, 0.0, pos.y)
	root.rotation.y = yaw
	parent.add_child(root)

	var is_hosp: bool = (style == "hospital")
	var w: float = 64.0 if is_hosp else 56.0
	var d: float = 26.0 if is_hosp else 24.0
	var stories: int = 6 if is_hosp else 5
	var floor_h: float = 4.4
	var h: float = float(stories) * floor_h

	var conc_xfs: Array[Transform3D] = []
	var conc_cols: Array[Color] = []
	var steel_xfs: Array[Transform3D] = []

	var body := StaticBody3D.new()
	body.name = "CivicCol"
	body.collision_layer = 1
	body.collision_mask = 1
	root.add_child(body)

	var add_solid := func(ctr: Vector3, sz: Vector3, col: Color, with_col: bool = true) -> void:
		conc_xfs.append(Transform3D(Basis.IDENTITY.scaled(sz), ctr))
		conc_cols.append(col)
		if with_col:
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = sz
			cs.shape = bs
			cs.position = ctr
			body.add_child(cs)

	var main_col := Color(0.62, 0.59, 0.54) if is_hosp else Color(0.56, 0.54, 0.50)
	var trim_col := Color(0.72, 0.70, 0.65)
	var plinth_col := Color(0.42, 0.41, 0.39)
	var accent_col := Color(0.58, 0.42, 0.36) if not is_hosp else Color(0.46, 0.52, 0.54)
	var roof_col := Color(0.28, 0.28, 0.29)

	# Grounded concrete plaza apron + hollow interior floor slab (y=0).
	add_solid.call(Vector3(0.0, -0.08, 0.0), Vector3(w + 18.0, 0.24, d + 18.0), Color(0.46, 0.45, 0.43), true)

	# HOLLOW MULTI-STORY FLOOR SLABS with a central 10x10 m vertical atrium cutout on every interior floor
	# so FPV drones can fly straight in through ANY open window bay, weave around columns, and climb/dive between floors!
	var atr_w: float = 11.0
	var atr_d: float = 10.0
	var wing_span_x: float = (w - atr_w) * 0.5
	var wing_span_z: float = (d - atr_d) * 0.5
	for fl: int in range(1, stories + 1):
		var fy: float = float(fl) * floor_h
		var is_roof: bool = (fl == stories)
		var slab_h: float = 0.65 if is_roof else 0.46
		var slab_c: Color = roof_col if is_roof else plinth_col
		if is_roof:
			# Roof slab with central skylight shaft cutout (open to the sky for vertical dives!).
			for sx: float in [-1.0, 1.0]:
				add_solid.call(Vector3(sx * (atr_w * 0.5 + wing_span_x * 0.5), fy, 0.0),
						Vector3(wing_span_x, slab_h, d), slab_c, true)
			for sz: float in [-1.0, 1.0]:
				add_solid.call(Vector3(0.0, fy, sz * (atr_d * 0.5 + wing_span_z * 0.5)),
						Vector3(atr_w, slab_h, wing_span_z), slab_c, true)
			# Perimeter roof parapet cornice.
			for sz: float in [-1.0, 1.0]:
				add_solid.call(Vector3(0.0, fy + 0.85, sz * (d * 0.5 - 0.35)),
						Vector3(w + 0.8, 1.35, 0.72), trim_col, true)
			for sx: float in [-1.0, 1.0]:
				add_solid.call(Vector3(sx * (w * 0.5 - 0.35), fy + 0.85, 0.0),
						Vector3(0.72, 1.35, d + 0.8), trim_col, true)
		else:
			for sx: float in [-1.0, 1.0]:
				add_solid.call(Vector3(sx * (atr_w * 0.5 + wing_span_x * 0.5), fy, 0.0),
						Vector3(wing_span_x, slab_h, d), slab_c, true)
			for sz: float in [-1.0, 1.0]:
				add_solid.call(Vector3(0.0, fy, sz * (atr_d * 0.5 + wing_span_z * 0.5)),
						Vector3(atr_w, slab_h, wing_span_z), slab_c, true)

	# Perimeter structural piers & low spandrel parapets framing WIDE OPEN window cutouts on every floor!
	# ZERO glass panes, ZERO mullions blocking openings: every cutout is ~4.4 m wide x 3.0 m tall!
	var nx: int = 10 if is_hosp else 8
	var nz: int = 4
	for ix: int in range(nx + 1):
		var px: float = lerpf(-w * 0.5 + 0.55, w * 0.5 - 0.55, float(ix) / float(nx))
		for sgn_z: float in [-1.0, 1.0]:
			add_solid.call(Vector3(px, h * 0.5, sgn_z * (d * 0.5 - 0.45)),
					Vector3(1.10, h, 0.95), trim_col, true)
	for iz: int in range(1, nz):
		var pz: float = lerpf(-d * 0.5 + 0.55, d * 0.5 - 0.55, float(iz) / float(nz))
		for sgn_x: float in [-1.0, 1.0]:
			add_solid.call(Vector3(sgn_x * (w * 0.5 - 0.45), h * 0.5, pz),
					Vector3(0.95, h, 1.10), trim_col, true)

	# Low perimeter spandrel walls (0.95m tall below each open window bay on floors 1..stories-1;
	# ground floor stays open all the way down for low-altitude entry!) + header lintels above openings.
	for fl: int in range(stories):
		var base_f: float = float(fl) * floor_h
		var top_f: float = float(fl + 1) * floor_h
		if fl >= 1:
			for sgn_z: float in [-1.0, 1.0]:
				add_solid.call(Vector3(0.0, base_f + 0.65, sgn_z * (d * 0.5 - 0.38)),
						Vector3(w - 1.2, 0.92, 0.58), main_col, true)
			for sgn_x: float in [-1.0, 1.0]:
				add_solid.call(Vector3(sgn_x * (w * 0.5 - 0.38), base_f + 0.65, 0.0),
						Vector3(0.58, 0.92, d - 1.2), main_col, true)
		# Deep exterior fascia lintel band right under the next floor slab.
		for sgn_z: float in [-1.0, 1.0]:
			add_solid.call(Vector3(0.0, top_f - 0.25, sgn_z * (d * 0.5 + 0.05)),
					Vector3(w + 0.5, 0.55, 0.72), plinth_col, false)
		for sgn_x: float in [-1.0, 1.0]:
			add_solid.call(Vector3(sgn_x * (w * 0.5 + 0.05), top_f - 0.25, 0.0),
					Vector3(0.72, 0.55, d + 0.5), plinth_col, false)

	# Interior structural support columns framing the central open atrium & side halls.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			add_solid.call(Vector3(sx * atr_w * 0.5, h * 0.5, sz * atr_d * 0.5),
					Vector3(0.95, h, 0.95), main_col, true)
		add_solid.call(Vector3(sx * (w * 0.32), h * 0.5, 0.0),
				Vector3(0.90, h, 0.90), main_col, true)

	# Hollow open-bay side annex wing (also flyable inside with open portals on all 4 sides!).
	var wing_w: float = 18.0
	var wing_d: float = 16.0
	var wing_stories: int = stories - 2
	var wing_h: float = float(wing_stories) * floor_h
	var wing_x: float = w * 0.5 + wing_w * 0.5
	for fl: int in range(1, wing_stories + 1):
		var fy: float = float(fl) * floor_h
		add_solid.call(Vector3(wing_x, fy, 0.0), Vector3(wing_w, 0.50, wing_d),
				roof_col if fl == wing_stories else plinth_col, true)
	add_solid.call(Vector3(wing_x, wing_h + 0.65, wing_d * 0.5 - 0.35), Vector3(wing_w + 0.6, 1.0, 0.65), trim_col, true)
	add_solid.call(Vector3(wing_x, wing_h + 0.65, -wing_d * 0.5 + 0.35), Vector3(wing_w + 0.6, 1.0, 0.65), trim_col, true)
	add_solid.call(Vector3(wing_x + wing_w * 0.5 - 0.35, wing_h + 0.65, 0.0), Vector3(0.65, 1.0, wing_d + 0.6), trim_col, true)
	for wx_off: float in [0.0, wing_w * 0.5 - 0.45]:
		for wz_sgn: float in [-1.0, 1.0]:
			add_solid.call(Vector3(wing_x + wx_off, wing_h * 0.5, wz_sgn * (wing_d * 0.5 - 0.45)),
					Vector3(1.05, wing_h, 1.05), accent_col, true)
	for fl: int in range(1, wing_stories):
		var wy: float = float(fl) * floor_h + 0.62
		for wz_sgn: float in [-1.0, 1.0]:
			add_solid.call(Vector3(wing_x, wy, wz_sgn * (wing_d * 0.5 - 0.35)),
					Vector3(wing_w - 0.8, 0.88, 0.55), accent_col, true)
		add_solid.call(Vector3(wing_x + wing_w * 0.5 - 0.35, wy, 0.0),
				Vector3(0.55, 0.88, wing_d - 0.8), accent_col, true)

	# Monumental open colonnaded entrance portico on front (+Z) facade.
	var port_w: float = 18.0
	var port_d: float = 6.2
	var port_z: float = d * 0.5 + port_d * 0.5 - 0.3
	add_solid.call(Vector3(0.0, floor_h + 0.25, port_z), Vector3(port_w, 0.90, port_d), trim_col, true)
	for ci: int in range(5):
		var cx: float = lerpf(-port_w * 0.44, port_w * 0.44, float(ci) / 4.0)
		add_solid.call(Vector3(cx, floor_h * 0.5, d * 0.5 + port_d - 0.8), Vector3(0.85, floor_h + 0.4, 0.85), trim_col, true)

	# Grounded rooftop elevator penthouse, stairwell cap & antenna mast (seated flush on outer roof wing!).
	add_solid.call(Vector3(-w * 0.28, h + 2.2, -2.0), Vector3(11.0, 4.6, 9.0), plinth_col, true)
	add_solid.call(Vector3(w * 0.28, h + 1.6, 2.0), Vector3(8.2, 3.4, 6.8), plinth_col, true)
	steel_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.32, 9.5, 0.32)), Vector3(-w * 0.28, h + 8.9, -2.0)))
	steel_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(3.6, 0.22, 0.22)), Vector3(-w * 0.28, h + 12.3, -2.0)))

	var cube := BoxMesh.new()
	cube.size = Vector3.ONE

	var cmat := StandardMaterial3D.new()
	var cdiff: Texture2D = get_tex.call("concrete_slab_wall_02", "diff") as Texture2D
	var cnor: Texture2D = get_tex.call("concrete_slab_wall_02", "nor") as Texture2D
	if cdiff != null:
		cmat.albedo_texture = cdiff
	if cnor != null:
		cmat.normal_enabled = true
		cmat.normal_texture = cnor
		cmat.normal_scale = 0.85
	cmat.vertex_color_use_as_albedo = true
	cmat.uv1_triplanar = true
	cmat.uv1_world_triplanar = true
	cmat.uv1_scale = Vector3(0.18, 0.18, 0.18)
	cmat.roughness = 0.90
	cmat.metallic = 0.0
	_spawn_colored_box_mm(root, "CivicConcrete_MM", cube, conc_xfs, conc_cols, cmat, 980.0)

	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.22, 0.24, 0.26, 1.0)
	smat.roughness = 0.56
	smat.metallic = 0.62
	_spawn_plain_box_mm(root, "CivicSteel_MM", cube, steel_xfs, smat, 860.0)

	return root


static func _spawn_colored_box_mm(parent: Node3D, node_name: String, cube: BoxMesh,
		xfs: Array[Transform3D], cols: Array[Color], mat: Material, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cube
	mm.instance_count = xfs.size()
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 45.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)


static func _spawn_plain_box_mm(parent: Node3D, node_name: String, cube: BoxMesh,
		xfs: Array[Transform3D], mat: Material, vis_end: float) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cube
	mm.instance_count = xfs.size()
	for i: int in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 45.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)


# =========================================================================
# 5. WEATHER FREESTYLE PROPS & FIX BLANK CYAN PANEL ON SKYBRIDGE (9362)
# =========================================================================
static func _ensure_fs_materials(get_tex: Callable) -> void:
	if _fs_concrete_mat != null:
		return
	_fs_concrete_mat = StandardMaterial3D.new()
	var cdiff: Texture2D = get_tex.call("concrete_slab_wall_02", "diff") as Texture2D
	var cnor: Texture2D = get_tex.call("concrete_slab_wall_02", "nor") as Texture2D
	if cdiff != null:
		_fs_concrete_mat.albedo_texture = cdiff
	if cnor != null:
		_fs_concrete_mat.normal_enabled = true
		_fs_concrete_mat.normal_texture = cnor
		_fs_concrete_mat.normal_scale = 0.90
	_fs_concrete_mat.albedo_color = Color(0.56, 0.54, 0.50, 1.0)
	_fs_concrete_mat.uv1_triplanar = true
	_fs_concrete_mat.uv1_world_triplanar = true
	_fs_concrete_mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	_fs_concrete_mat.roughness = 0.91
	_fs_concrete_mat.metallic = 0.0
	_fs_concrete_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_fs_glass_mat = StandardMaterial3D.new()
	_fs_glass_mat.albedo_color = Color(0.06, 0.09, 0.11, 0.82)
	_fs_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fs_glass_mat.roughness = 0.12
	_fs_glass_mat.metallic = 0.35
	_fs_glass_mat.metallic_specular = 0.72
	_fs_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rdiff: Texture2D = get_tex.call("rust_coarse_01", "diff") as Texture2D
	var rnor: Texture2D = get_tex.call("rust_coarse_01", "nor") as Texture2D
	var cont_diff: Texture2D = get_tex.call("container_side", "diff") as Texture2D

	_fs_yellow_mat = StandardMaterial3D.new()
	if rdiff != null:
		_fs_yellow_mat.albedo_texture = rdiff
	if rnor != null:
		_fs_yellow_mat.normal_enabled = true
		_fs_yellow_mat.normal_texture = rnor
		_fs_yellow_mat.normal_scale = 0.85
	_fs_yellow_mat.albedo_color = Color(0.60, 0.49, 0.24, 1.0)
	_fs_yellow_mat.uv1_triplanar = true
	_fs_yellow_mat.uv1_world_triplanar = true
	_fs_yellow_mat.uv1_scale = Vector3(0.26, 0.26, 0.26)
	_fs_yellow_mat.roughness = 0.76
	_fs_yellow_mat.metallic = 0.24
	_fs_yellow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_fs_blue_mat = StandardMaterial3D.new()
	if cont_diff != null:
		_fs_blue_mat.albedo_texture = cont_diff
	elif rdiff != null:
		_fs_blue_mat.albedo_texture = rdiff
	if rnor != null:
		_fs_blue_mat.normal_enabled = true
		_fs_blue_mat.normal_texture = rnor
		_fs_blue_mat.normal_scale = 0.80
	_fs_blue_mat.albedo_color = Color(0.30, 0.39, 0.44, 1.0)
	_fs_blue_mat.uv1_triplanar = true
	_fs_blue_mat.uv1_world_triplanar = true
	_fs_blue_mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	_fs_blue_mat.roughness = 0.74
	_fs_blue_mat.metallic = 0.28
	_fs_blue_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


static func upgrade_freestyle_props(props_root: Node3D, get_tex: Callable) -> void:
	if props_root == null or not is_instance_valid(props_root):
		return
	_ensure_fs_materials(get_tex)
	var trimmed_glass: int = 0
	for node: Node in props_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			if mat == null:
				continue
			var mlow: String = String(mat.resource_name).to_lower()
			if mlow == "concrete" or mlow == "m_concrete":
				mi.set_surface_override_material(s, _fs_concrete_mat)
			elif mlow == "glass" or mlow == "m_glass" or mlow == "m_glass_dark":
				# User preference: NO window glass panels blocking openings — hide glass panes cleanly
				# (and disable any direct child collider on the glass mesh) so skybridges & props are open fly-through cutouts!
				mi.visible = false
				for ch: Node in mi.get_children():
					if ch is StaticBody3D:
						(ch as StaticBody3D).collision_layer = 0
						(ch as StaticBody3D).collision_mask = 0
				trimmed_glass += 1
			elif mlow == "yellowsteel" or mlow == "m_yellow_steel":
				mi.set_surface_override_material(s, _fs_yellow_mat)
			elif mlow == "m_container_blue" or mlow == "contblue":
				mi.set_surface_override_material(s, _fs_blue_mat)
	if trimmed_glass > 0:
		print("[RuinsOverhaul] weathered FSProps & recessed %d protruding skybridge glass panels" % trimmed_glass)
