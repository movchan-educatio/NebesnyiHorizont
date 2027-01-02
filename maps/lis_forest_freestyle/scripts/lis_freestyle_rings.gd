class_name LisFreestyleRings
extends RefCounted
## Authored 30-gate FPV freestyle loop for lis_forest_freestyle.
## Extracts the authored chamfered ring mesh from FreestyleGeometry/kit_ring_gate
## (zero procedural TorusMesh/CylinderMesh), builds 30 ordered Marker3D nodes
## under LisFreestyleMap/FPVGates (group "fpv_gates"), and clears interfering
## MultiMesh vegetation instances around each gate opening.

const GROUP_NAME := "fpv_gates"
const WATER_LEVEL := -12.0

## Ordered 30-gate course across all 8 map zones:
##   Z01 Basecamp -> Z02 Sawmill (w/ dive) -> Z03 River & Bridges (under & over)
##   -> Z05 Cableway -> Z06 Ruins (w/ dive) -> Z04 Watchtower (56m dive)
##   -> Z07 Treehouse -> Z08 Trestle -> River return -> Z01 Basecamp Finish.
## Format:
##   pos: [x, y_or_agl, z], abs_y: bool (true = world Y, false = AGL above max(ground, water)),
##   radius: float (m), zone: String, style: String, roll: float (deg), dir: [dx, dy, dz] optional
const GATES_DATA := [
	# Z01 Basecamp launch (ahead of DEFAULT_SPAWN (-176, 9, 205) facing NNW)
	{"pos": [-186.0, 7.5, 162.0], "abs_y": false, "radius": 5.0, "zone": "Z01", "style": "start", "roll": 0.0},
	{"pos": [-156.0, 9.0, 146.0], "abs_y": false, "radius": 4.6, "zone": "Z01", "style": "vertical", "roll": -8.0},
	# Z02 Sawmill Bando (clear perimeter + high roof dive + east exit)
	{"pos": [-116.0, 10.5, 76.0], "abs_y": false, "radius": 4.5, "zone": "Z02", "style": "banked", "roll": 14.0},
	{"pos": [-74.0, 34.0, 124.0], "abs_y": true, "radius": 4.8, "zone": "Z02", "style": "dive", "roll": 0.0, "dir": [0.75, -2.4, -0.55]},
	{"pos": [-38.0, 22.0, 84.0], "abs_y": true, "radius": 4.5, "zone": "Z02", "style": "banked", "roll": -12.0},
	# Z03 River S-curve & Bridges (skimming river cleanly, cresting OVER bridge & north bank)
	{"pos": [-14.0, 6.5, 58.0], "abs_y": false, "radius": 4.4, "zone": "Z03", "style": "banked", "roll": -18.0},
	{"pos": [16.0, 6.0, 12.0], "abs_y": false, "radius": 4.3, "zone": "Z03", "style": "banked", "roll": 20.0},
	{"pos": [34.0, 5.5, -24.0], "abs_y": false, "radius": 4.4, "zone": "Z03", "style": "river_approach", "roll": 0.0, "dir": [-0.28, 0.38, -0.88]},
	{"pos": [20.0, 12.2, -45.0], "abs_y": true, "radius": 4.6, "zone": "Z03", "style": "over_bridge", "roll": 10.0, "dir": [0.35, -0.08, -0.93]},
	{"pos": [52.0, 5.5, -108.0], "abs_y": false, "radius": 4.5, "zone": "Z03", "style": "banked", "roll": -16.0},
	# Z05 Cableway Corridor (canyon cross north-west along valley)
	{"pos": [18.0, 19.0, -135.0], "abs_y": true, "radius": 4.6, "zone": "Z05", "style": "vertical", "roll": 0.0},
	{"pos": [-28.0, 26.0, -182.0], "abs_y": true, "radius": 4.8, "zone": "Z05", "style": "banked", "roll": -14.0},
	{"pos": [-96.0, 32.0, -186.0], "abs_y": true, "radius": 4.6, "zone": "Z05", "style": "banked", "roll": 15.0},
	{"pos": [-166.0, 34.0, -162.0], "abs_y": true, "radius": 4.5, "zone": "Z05", "style": "vertical", "roll": 0.0},
	# Z06 Ruins (slope approach + horizontal dive + south ridge launch)
	{"pos": [-212.0, 46.0, -112.0], "abs_y": true, "radius": 4.6, "zone": "Z06", "style": "dive", "roll": 0.0, "dir": [0.45, -2.6, 0.65]},
	{"pos": [-185.0, 38.0, -44.0], "abs_y": true, "radius": 4.5, "zone": "Z06", "style": "banked", "roll": -12.0},
	{"pos": [-92.0, 22.0, -18.0], "abs_y": true, "radius": 4.8, "zone": "Z06", "style": "vertical", "roll": 0.0},
	# Climb east toward Z04 Watchtower ridge
	{"pos": [6.0, 36.0, -96.0], "abs_y": true, "radius": 5.0, "zone": "Z04", "style": "climb", "roll": 0.0},
	{"pos": [108.0, 62.0, -148.0], "abs_y": true, "radius": 5.0, "zone": "Z04", "style": "climb", "roll": 10.0},
	# Z04 Watchtower Hero Summit (near 58m AGL) & vertical dive along tower east flank
	{"pos": [214.0, 90.0, -162.0], "abs_y": true, "radius": 5.2, "zone": "Z04", "style": "dive", "roll": 0.0, "dir": [0.22, -3.2, 0.92]},
	{"pos": [216.0, 64.0, -124.0], "abs_y": true, "radius": 4.6, "zone": "Z04", "style": "dive", "roll": 0.0, "dir": [-0.25, -2.1, 0.95]},
	{"pos": [196.0, 14.0, -54.0], "abs_y": false, "radius": 4.6, "zone": "Z04", "style": "banked", "roll": -15.0},
	# Z07 Treehouse Canopy Slalom
	{"pos": [172.0, 16.0, 26.0], "abs_y": false, "radius": 4.5, "zone": "Z07", "style": "banked", "roll": 16.0},
	{"pos": [152.0, 44.0, 102.0], "abs_y": true, "radius": 4.6, "zone": "Z07", "style": "vertical", "roll": 0.0},
	{"pos": [188.0, 16.0, 168.0], "abs_y": false, "radius": 4.5, "zone": "Z07", "style": "banked", "roll": -14.0},
	# Z08 Trestle Flyover & River Valley Return
	{"pos": [156.0, 34.0, 235.0], "abs_y": true, "radius": 4.8, "zone": "Z08", "style": "over_trestle", "roll": 0.0, "dir": [-0.98, -0.08, -0.15]},
	{"pos": [76.0, 29.0, 235.0], "abs_y": true, "radius": 4.5, "zone": "Z08", "style": "over_trestle", "roll": 12.0, "dir": [-0.97, -0.18, -0.14]},
	{"pos": [14.0, 12.0, 212.0], "abs_y": false, "radius": 4.6, "zone": "Z08", "style": "banked", "roll": 18.0},
	{"pos": [-56.0, 6.5, 206.0], "abs_y": false, "radius": 4.6, "zone": "Z03", "style": "banked", "roll": -14.0},
	# Z01 Basecamp Finish
	{"pos": [-134.0, 8.5, 205.0], "abs_y": false, "radius": 5.2, "zone": "Z01", "style": "finish", "roll": 0.0},
]

static var _cached_ring_mesh: ArrayMesh = null
static var _ring_outer_radius: float = 1.0
static var _terr_grid_y: PackedFloat32Array = PackedFloat32Array()
static var _terr_grid_source_id: int = 0

const _TERR_GRID_N := 201
const _TERR_HALF := 300.0
const _TERR_STEP := 3.0


static func clear_static_caches() -> void:
	_cached_ring_mesh = null
	_ring_outer_radius = 1.0
	_terr_grid_y = PackedFloat32Array()
	_terr_grid_source_id = 0


static func get_ring_mesh(map_root: Node = null) -> ArrayMesh:
	if _cached_ring_mesh != null:
		return _cached_ring_mesh
	if map_root == null:
		return null
	var proto := map_root.find_child("kit_ring_gate", true, false) as MeshInstance3D
	if proto == null:
		proto = map_root.find_child("kit_ring_gate_v3", true, false) as MeshInstance3D
	if proto == null or proto.mesh == null:
		push_warning("[LIS-RINGS] kit_ring_gate prototype missing under map")
		return null
	var src_mesh: Mesh = proto.mesh
	var aabb: AABB = src_mesh.get_aabb()
	var center := aabb.position + aabb.size * 0.5
	var outer_r := maxf(aabb.size.x * 0.5, aabb.size.y * 0.5)
	if outer_r < 0.1:
		outer_r = 4.52
	_ring_outer_radius = outer_r

	var out := ArrayMesh.new()
	out.resource_name = "LisAuthoredRingGateMesh"
	var inv_r := 1.0 / outer_r
	for s in range(src_mesh.get_surface_count()):
		var arrays := src_mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		if verts.is_empty():
			continue
		var shifted := PackedVector3Array()
		shifted.resize(verts.size())
		for vi in range(verts.size()):
			shifted[vi] = (verts[vi] - center) * inv_r
		arrays[Mesh.ARRAY_VERTEX] = shifted
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if out.get_surface_count() > 0:
		_cached_ring_mesh = out
		print("[LIS-RINGS] extracted authored kit_ring_gate (%d surfs, src_r=%.2fm -> unit mesh)" % [
			out.get_surface_count(), outer_r
		])
	return _cached_ring_mesh


static func build_markers(map_root: Node3D, ground_fn: Callable = Callable()) -> Node3D:
	if map_root == null:
		return null
	get_ring_mesh(map_root)
	var existing := map_root.get_node_or_null("FPVGates") as Node3D
	if existing != null:
		if not existing.is_in_group(GROUP_NAME):
			existing.add_to_group(GROUP_NAME)
		if existing.get_child_count() >= GATES_DATA.size():
			return existing
		for ch in existing.get_children():
			ch.queue_free()
	else:
		existing = Node3D.new()
		existing.name = "FPVGates"
		existing.add_to_group(GROUP_NAME)
		map_root.add_child(existing)

	var positions: Array[Vector3] = []
	for i in range(GATES_DATA.size()):
		var entry: Dictionary = GATES_DATA[i]
		var rp: Array = entry["pos"]
		var gx := float(rp[0])
		var gz := float(rp[2])
		var gy := WATER_LEVEL
		if ground_fn.is_valid():
			gy = float(ground_fn.call(gx, gz))
		else:
			gy = _sample_terrain_mesh_y(map_root, gx, gz)
		var base_y := maxf(gy, WATER_LEVEL)
		var r := float(entry["radius"])
		var world_y := float(rp[1]) if bool(entry["abs_y"]) else (base_y + float(rp[1]))
		if bool(entry["abs_y"]) and String(entry["style"]) != "under_bridge":
			world_y = maxf(world_y, base_y + r + 1.4)
		positions.append(Vector3(gx, world_y, gz))

	for i in range(GATES_DATA.size()):
		var entry: Dictionary = GATES_DATA[i]
		var pos: Vector3 = positions[i]
		var dir: Vector3
		if entry.has("dir"):
			var dv: Array = entry["dir"]
			dir = Vector3(float(dv[0]), float(dv[1]), float(dv[2])).normalized()
		else:
			var next_pos: Vector3 = positions[(i + 1) % positions.size()]
			var prev_pos: Vector3 = positions[(i - 1 + positions.size()) % positions.size()]
			if i == 0:
				dir = next_pos - pos
			elif i == positions.size() - 1:
				dir = pos - prev_pos
			else:
				dir = (next_pos - pos).normalized() + (pos - prev_pos).normalized()
			dir.y = clampf(dir.y, -0.35, 0.35)
			if dir.length_squared() < 0.001:
				dir = Vector3.FORWARD
			dir = dir.normalized()

		var up := Vector3.UP
		if absf(dir.dot(Vector3.UP)) > 0.96:
			up = Vector3.FORWARD
		var basis := Basis.looking_at(dir, up)
		var roll_deg := float(entry.get("roll", 0.0))
		if absf(roll_deg) > 0.01:
			basis = basis.rotated(dir, deg_to_rad(roll_deg))

		var marker := Marker3D.new()
		marker.name = "Gate_%02d" % (i + 1)
		marker.add_to_group(GROUP_NAME)
		marker.transform = Transform3D(basis, pos)
		marker.set_meta("gate_index", i)
		marker.set_meta("radius", float(entry["radius"]))
		marker.set_meta("zone", String(entry["zone"]))
		marker.set_meta("style", String(entry["style"]))
		existing.add_child(marker)
	print("[LIS-RINGS] FPVGates ready: %d authored Marker3D gates" % existing.get_child_count())
	return existing


static func clear_scatter_near_gates(scatter_node: Node3D, gates_node: Node3D,
		clear_radius: float = 8.5) -> int:
	if scatter_node == null or gates_node == null:
		return 0
	const HALF_LENGTH := 12.0
	const CORRIDOR_RADIUS := 5.5
	var gate_list: Array[Dictionary] = []
	for ch in gates_node.get_children():
		if ch is Marker3D:
			var m := ch as Marker3D
			var r := float(m.get_meta("radius", 4.6))
			var fwd := -m.global_transform.basis.z.normalized()
			var p_a := m.global_position - fwd * HALF_LENGTH
			var p_b := m.global_position + fwd * HALF_LENGTH
			var seg_a := Vector2(p_a.x, p_a.z)
			var seg_b := Vector2(p_b.x, p_b.z)
			var center_radius := maxf(clear_radius, r + 3.8)
			var reach := maxf(center_radius, HALF_LENGTH + CORRIDOR_RADIUS)
			gate_list.append({
				"pos": m.global_position,
				"xz": Vector2(m.global_position.x, m.global_position.z),
				"r_clear_sq": center_radius * center_radius,
				"reach_sq": reach * reach,
				"r_gate": r,
				"p_a": p_a,
				"p_b": p_b,
				"seg_a": seg_a,
				"seg_ab": seg_b - seg_a,
			})
	if gate_list.is_empty():
		return 0

	var zero_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	var cleared := 0
	for mmi in scatter_node.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi_node := mmi as MultiMeshInstance3D
		var mm := mmi_node.multimesh
		if mm == null or mm.instance_count <= 0:
			continue
		var is_tree := String(mmi_node.name).contains("pine") or String(mmi_node.name).contains("fir") \
				or String(mmi_node.name).contains("trunk")
		var tree_h := 20.0 if is_tree else 4.0
		var mmi_xf := mmi_node.global_transform
		var cached_meta: Variant = mmi_node.get_meta("instance_transforms") if mmi_node.has_meta("instance_transforms") else null
		var cached_list: Array = cached_meta if cached_meta is Array else []
		var meta_dirty := false
		for idx in range(mm.instance_count):
			var inst_xf: Transform3D = cached_list[idx] if idx < cached_list.size() else mm.get_instance_transform(idx)
			if inst_xf.basis.x.length_squared() < 0.0001:
				continue
			var wpos := mmi_xf * inst_xf.origin
			var wxz := Vector2(wpos.x, wpos.z)
			for g in gate_list:
				# Reject distant gates before projecting onto their approach segments.
				var dist_sq := wxz.distance_squared_to(g["xz"] as Vector2)
				if dist_sq > float(g["reach_sq"]):
					continue
				var gpos: Vector3 = g["pos"]
				var gr: float = float(g["r_gate"])
				var hit_center := false
				if dist_sq < float(g["r_clear_sq"]):
					# Clear ground props near gate and conifers whose trunk/crown overlaps gate elevation
					if gpos.y - gr - 3.8 <= wpos.y + tree_h and wpos.y <= gpos.y + gr + 2.5:
						hit_center = true
				var hit_corridor := false
				if not hit_center:
					var seg_a: Vector2 = g["seg_a"]
					var seg_ab: Vector2 = g["seg_ab"]
					var ab_len_sq := seg_ab.length_squared()
					var t := clampf((wxz - seg_a).dot(seg_ab) / ab_len_sq, 0.0, 1.0) if ab_len_sq > 0.001 else 0.5
					var c3: Vector3 = (g["p_a"] as Vector3).lerp(g["p_b"] as Vector3, t)
					if wxz.distance_to(Vector2(c3.x, c3.z)) < CORRIDOR_RADIUS:
						if c3.y - 3.8 <= wpos.y + tree_h and wpos.y <= c3.y + 3.8:
							hit_corridor = true
				if hit_center or hit_corridor:
					mm.set_instance_transform(idx, zero_xf)
					if idx < cached_list.size():
						cached_list[idx] = zero_xf
						meta_dirty = true
					cleared += 1
					break
		if meta_dirty:
			mmi_node.set_meta("instance_transforms", cached_list)
	if cleared > 0:
		print("[LIS-RINGS] cleared %d interfering scatter instances near gates" % cleared)
	return cleared


static func _ensure_terrain_grid(map_root: Node3D) -> void:
	if map_root == null:
		return
	var tp := map_root.find_child("terrain_playable", true, false) as MeshInstance3D
	if tp == null or tp.mesh == null or tp.mesh.get_surface_count() == 0:
		return
	var tp_id := tp.get_instance_id()
	if not _terr_grid_y.is_empty() and _terr_grid_source_id == tp_id:
		return
	var arr := tp.mesh.surface_get_arrays(0)
	if arr.is_empty():
		return
	var verts := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	if verts.is_empty():
		return
	_terr_grid_y.resize(_TERR_GRID_N * _TERR_GRID_N)
	_terr_grid_y.fill(-999.0)
	var xf := tp.global_transform
	for v in verts:
		var wp := xf * v
		var ix := roundi((wp.x + _TERR_HALF) / _TERR_STEP)
		var iz := roundi((wp.z + _TERR_HALF) / _TERR_STEP)
		if ix >= 0 and ix < _TERR_GRID_N and iz >= 0 and iz < _TERR_GRID_N:
			var cell := iz * _TERR_GRID_N + ix
			if wp.y > _terr_grid_y[cell]:
				_terr_grid_y[cell] = wp.y
	_terr_grid_source_id = tp_id


static func _sample_terrain_mesh_y(map_root: Node3D, x: float, z: float) -> float:
	_ensure_terrain_grid(map_root)
	if _terr_grid_y.is_empty() or absf(x) > _TERR_HALF or absf(z) > _TERR_HALF:
		return 8.0
	var fx := (x + _TERR_HALF) / _TERR_STEP
	var fz := (z + _TERR_HALF) / _TERR_STEP
	var ix0 := clampi(int(floor(fx)), 0, _TERR_GRID_N - 2)
	var iz0 := clampi(int(floor(fz)), 0, _TERR_GRID_N - 2)
	var tx := clampf(fx - float(ix0), 0.0, 1.0)
	var tz := clampf(fz - float(iz0), 0.0, 1.0)
	var idx := iz0 * _TERR_GRID_N + ix0
	var h00 := _terr_grid_y[idx]
	var h10 := _terr_grid_y[idx + 1]
	var h01 := _terr_grid_y[idx + _TERR_GRID_N]
	var h11 := _terr_grid_y[idx + _TERR_GRID_N + 1]
	if h00 < -900.0 or h10 < -900.0 or h01 < -900.0 or h11 < -900.0:
		return 8.0
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
