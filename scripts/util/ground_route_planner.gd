class_name GroundRoutePlanner
extends RefCounted
## A* ground route planner shared across all combat maps (Ruins, Airport, Lis).
##
## Samples the live physics world at true terrain elevation (respecting building
## footprints, water channels, steep slopes, and solid props/structures while
## ignoring flat walkable ground) and splices smooth obstacle-free detours
## whenever a direct waypoint segment is blocked.

const CELL := 16.0
const SAMPLE_STEP := 6.0
const FLAT_SURFACES := [
	"COL__M_Ground", "COL__M_Tarmac", "DEC__M_Tarmac", "DEC__M_FarConc",
	"COL__M_Paint", "DEC__M_Paint", "COL__M_Yellow", "COL__M_Glass",
	"ApronAndRunway", "AirportBasePlane", "AirportSpawnPadCol", "BedrockFloor",
	"OuterRuinsGround", "OuterPerimeterRoadsCol",
]

var _level: Node = null
var _map_id := ""
var _space: PhysicsDirectSpaceState3D
var _exclude: Array[RID] = []
var _radius := 6.0
var _size := 0
var _limit := 420.0
var _cache: Dictionary = {}
var _cyl_shape: CylinderShape3D = null
var _shape_query: PhysicsShapeQueryParameters3D = null
var _deadline := 0


static func plan(level: Node, from: Vector3, to: Vector3,
		clearance: float = 6.5, arena_limit: float = 420.0) -> Array[Vector3]:
	var planner := GroundRoutePlanner.new()
	return planner._plan(level, from, to, clearance, arena_limit)


static func is_point_clear(level: Node, pos: Vector3, radius: float = 6.0) -> bool:
	var planner := GroundRoutePlanner.new()
	var lim := float(level.get("MAP_GROUND_SAFE")) if (level != null and level.get("MAP_GROUND_SAFE") != null) else 420.0
	planner._setup(level, radius, maxf(lim, 420.0))
	return planner._point_clear(pos)


static func is_segment_clear(level: Node, from: Vector3, to: Vector3,
		clearance: float = 5.5, arena_limit: float = 420.0) -> bool:
	var planner := GroundRoutePlanner.new()
	planner._setup(level, clearance, arena_limit)
	return planner._segment_clear(Vector2(from.x, from.z), Vector2(to.x, to.z))


## Validates every leg of `waypoints` and only runs A* on legs that actually
## intersect an obstacle, building, steep slope, or water channel.
static func plan_polyline(level: Node, waypoints: Array,
		clearance: float = 5.5, arena_limit: float = 420.0,
		closed_loop: bool = true) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if waypoints.is_empty():
		return out
	var planner := GroundRoutePlanner.new()
	planner._setup(level, clearance, arena_limit)
	planner._deadline = Time.get_ticks_usec() + 900_000
	var clean_pts: Array[Vector3] = []
	for wp in waypoints:
		var v: Vector3 = wp as Vector3
		var snapped := planner._snap_clear_point(v)
		if clean_pts.is_empty() or Vector2(snapped.x - clean_pts[clean_pts.size() - 1].x,
				snapped.z - clean_pts[clean_pts.size() - 1].z).length() >= 8.0:
			clean_pts.append(snapped)
	if clean_pts.size() <= 1:
		return clean_pts
	var count := clean_pts.size()
	var seg_count := count if closed_loop else (count - 1)
	for i in range(seg_count):
		var a: Vector3 = clean_pts[i]
		var b: Vector3 = clean_pts[(i + 1) % count]
		if out.is_empty():
			out.append(a)
		if planner._segment_clear(Vector2(a.x, a.z), Vector2(b.x, b.z)):
			out.append(b)
		else:
			var leg := planner._plan_internal(a, b)
			if leg.size() >= 2:
				for k in range(1, leg.size()):
					out.append(leg[k])
			else:
				out.append(b)
	# For closed loops remove trailing copy of the start point.
	if closed_loop and out.size() > 2:
		if Vector2(out[0].x - out[out.size() - 1].x, out[0].z - out[out.size() - 1].z).length() < 10.0:
			out.remove_at(out.size() - 1)
	var dedup: Array[Vector3] = []
	for p in out:
		if dedup.is_empty() or Vector2(p.x - dedup[dedup.size() - 1].x,
				p.z - dedup[dedup.size() - 1].z).length() >= 8.0:
			dedup.append(p)
	return dedup if dedup.size() >= 2 else clean_pts


func _setup(level: Node, clearance: float, arena_limit: float) -> void:
	_level = level
	_map_id = String(level.get("frontline_map")) if (level != null and level.get("frontline_map") != null) else ""
	_radius = clampf(clearance, 2.5, 11.0)
	_limit = maxf(arena_limit, 120.0)
	_size = maxi(3, int(floor(2.0 * _limit / CELL)) + 1)
	var world: World3D = level.get_world_3d() if level != null else null
	_space = world.direct_space_state if world != null else null
	_exclude.clear()
	_cyl_shape = CylinderShape3D.new()
	_cyl_shape.radius = minf(_radius, 6.2)
	_cyl_shape.height = 2.5
	_shape_query = PhysicsShapeQueryParameters3D.new()
	_shape_query.shape = _cyl_shape
	_shape_query.collision_mask = 1
	_shape_query.collide_with_areas = false
	var tree := level.get_tree() if level != null else null
	if tree != null:
		var drone := level.get_node_or_null("Drone")
		if drone is CollisionObject3D:
			_exclude.append((drone as CollisionObject3D).get_rid())
		for grp in ["vehicle", "enemy_infantry"]:
			for node in tree.get_nodes_in_group(grp):
				if node is CollisionObject3D:
					_exclude.append((node as CollisionObject3D).get_rid())
	# On hilly Lis forest, slope & water are verified analytically via LisWaterMask
	# and terrain height probes; excluding pure terrain ground triangles prevents
	# gentle hills from tripping the horizontal cylinder bottom while keeping all
	# trees, rocks, ruins, camps, and freestyle structures solid.
	if _map_id == "lis_forest_freestyle" and level != null:
		var map_inst: Node = level.get("_map_instance") as Node
		var terrain_root := map_inst.get_node_or_null("Terrain") if map_inst != null else null
		if terrain_root != null:
			var stack: Array[Node] = [terrain_root]
			while not stack.is_empty():
				var cur: Node = stack.pop_back()
				if cur is CollisionObject3D and String(cur.name) != "BankRockColliders":
					_exclude.append((cur as CollisionObject3D).get_rid())
				for ch in cur.get_children():
					stack.append(ch)
	_shape_query.exclude = _exclude
	# Reuse per-level cell cache bucketed by clearance radius so multi-vehicle
	# route planning on the same map shares static obstacle queries.
	var bucket_key := "_ground_planner_cache_%d" % int(round(_radius * 2.0))
	if level != null:
		if level.has_meta(bucket_key):
			_cache = level.get_meta(bucket_key) as Dictionary
		else:
			_cache = {}
			level.set_meta(bucket_key, _cache)


func _ground_y(x: float, z: float) -> float:
	if _level == null:
		return 0.0
	if _map_id == "lis_forest_freestyle":
		var wm = _level.get("_water_mask")
		if wm != null and bool(wm.get("ready_ok")):
			var t: Dictionary = wm.call("sample_terrain", x, z)
			if not t.is_empty():
				return float(t["y"])
	if _level.has_method("_find_ground_y"):
		return float(_level.call("_find_ground_y", x, z))
	if _level.has_method("_surface_h"):
		return float(_level.call("_surface_h", x, z))
	return 0.0


func _snap_clear_point(p: Vector3) -> Vector3:
	var clamped := Vector3(clampf(p.x, -_limit, _limit), p.y, clampf(p.z, -_limit, _limit))
	if _point_clear(clamped):
		return Vector3(clamped.x, _ground_y(clamped.x, clamped.z), clamped.z)
	var idx := _nearest_free(clamped)
	if idx >= 0:
		var c := _cell_pos(idx)
		return Vector3(c.x, _ground_y(c.x, c.y), c.y)
	return Vector3(clamped.x, _ground_y(clamped.x, clamped.z), clamped.z)


func _plan(level: Node, from: Vector3, to: Vector3,
		clearance: float, arena_limit: float) -> Array[Vector3]:
	_setup(level, clearance, arena_limit)
	var started := Time.get_ticks_usec()
	_deadline = started + 1_200_000
	var result := _plan_internal(from, to)
	if not result.is_empty():
		print("[RoutePlanner] %d cells, %d waypoints, %.1f ms" % [
			_size * _size, result.size(), (Time.get_ticks_usec() - started) / 1000.0])
	return result


func _plan_internal(from: Vector3, to: Vector3) -> Array[Vector3]:
	var start_cell := _nearest_free(from)
	var goal_cell := _nearest_free(to)
	var result: Array[Vector3] = []
	if start_cell < 0 or goal_cell < 0:
		return result
	var path := _astar(start_cell, goal_cell)
	if path.is_empty():
		return result
	var smoothed := _smooth(path)
	for cell in smoothed:
		var p := _cell_pos(cell)
		result.append(Vector3(p.x, _ground_y(p.x, p.y), p.y))
	if not result.is_empty():
		# Only keep exact endpoints if they themselves are obstacle-free;
		# otherwise keep the snapped clear cell so the vehicle never drives into a wall.
		if _point_clear(from):
			result[0] = Vector3(from.x, _ground_y(from.x, from.z), from.z)
		if _point_clear(to):
			result[result.size() - 1] = Vector3(to.x, _ground_y(to.x, to.z), to.z)
	return result


func _is_flat(collider: Object) -> bool:
	if collider == null or not (collider is CollisionObject3D):
		return false
	var cnode := collider as Node
	var cname := String(cnode.name) if cnode != null else ""
	var pname := String(cnode.get_parent().name) if (cnode != null and cnode.get_parent() != null) else ""
	for suffix in FLAT_SURFACES:
		if cname.contains(suffix) or pname.contains(suffix):
			return true
	return false


func _point_clear(p: Vector3) -> bool:
	if absf(p.x) > _limit or absf(p.z) > _limit:
		return false
	var key := Vector2i(int(round(p.x / 3.0)), int(round(p.z / 3.0)))
	if _cache.has(key):
		return bool(_cache[key])
	var clear := true
	if _level != null:
		if _map_id == "ruins" and _level.has_method("_in_train_corridor") \
				and bool(_level.call("_in_train_corridor", p.x, p.z, 9.0)):
			clear = false
		if clear and _level.has_method("_in_building_footprint"):
			var bpad := clampf(_radius * 0.55, 2.8, 5.2)
			if bool(_level.call("_in_building_footprint", p.x, p.z, bpad)):
				clear = false
		if clear and _map_id == "lis_forest_freestyle":
			var wm = _level.get("_water_mask")
			if wm != null and bool(wm.get("ready_ok")):
				if not bool(wm.call("is_spot_valid", p.x, p.z, true, true)):
					clear = false
			else:
				var gy_w := _ground_y(p.x, p.z)
				if TerrainHeightQuery.forest_is_water(p.x, p.z, gy_w):
					clear = false
	if clear and _space != null:
		var gy := _ground_y(p.x, p.z)
		# Reject raised slabs, foundations, rock ledges, or rubble platforms where
		# surface height sits significantly above true terrain (otherwise the
		# clearance cylinder floats above the obstacle).
		if _map_id == "lis_forest_freestyle":
			if _level != null and _level.has_method("_find_ground_y"):
				var surf_y := float(_level.call("_find_ground_y", p.x, p.z))
				if surf_y - gy > 0.65:
					clear = false
		elif _map_id == "ruins":
			if gy > 0.75:
				clear = false
		# Verify slope is drivable on hilly terrain.
		if clear and _map_id == "lis_forest_freestyle":
			var h_px := _ground_y(p.x + 3.5, p.z)
			var h_nx := _ground_y(p.x - 3.5, p.z)
			var h_pz := _ground_y(p.x, p.z + 3.5)
			var h_nz := _ground_y(p.x, p.z - 3.5)
			if absf(h_px - h_nx) > 3.2 or absf(h_pz - h_nz) > 3.2:
				clear = false
		if clear:
			# Cylinder height=2.5 centered at gy+2.15 spans [gy+0.90 .. gy+3.40],
			# cleanly above flat ground/curbs and below high bridge decks.
			_shape_query.transform = Transform3D(Basis(), Vector3(p.x, gy + 2.15, p.z))
			var hits := _space.intersect_shape(_shape_query, 12)
			for hit in hits:
				if not _is_flat(hit.get("collider")):
					clear = false
					break
	_cache[key] = clear
	return clear


func _cell_pos(index: int) -> Vector2:
	var gx := index % _size
	var gz := index / _size
	return Vector2(gx * CELL - _limit, gz * CELL - _limit)


func _cell_index(gx: int, gz: int) -> int:
	if gx < 0 or gz < 0 or gx >= _size or gz >= _size:
		return -1
	return gz * _size + gx


func _nearest_free(p: Vector3) -> int:
	var cx := clampi(int(round((p.x + _limit) / CELL)), 0, _size - 1)
	var cz := clampi(int(round((p.z + _limit) / CELL)), 0, _size - 1)
	for ring in range(0, mini(_size, 18)):
		if ring > 0 and ring % 6 == 0 and Time.get_ticks_usec() > _deadline:
			return -1
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if ring > 0 and absi(dx) != ring and absi(dz) != ring:
					continue
				var idx := _cell_index(cx + dx, cz + dz)
				if idx < 0:
					continue
				var c := _cell_pos(idx)
				if _point_clear(Vector3(c.x, 0.0, c.y)):
					return idx
	return -1


func _segment_clear(a: Vector2, b: Vector2) -> bool:
	var dist := a.distance_to(b)
	var steps := maxi(1, int(ceil(dist / SAMPLE_STEP)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		if not _point_clear(Vector3(p.x, 0.0, p.y)):
			return false
	return true


func _heap_push(heap: Array[int], f_score: Dictionary, node: int) -> void:
	heap.append(node)
	var idx := heap.size() - 1
	var nf := float(f_score.get(node, 1.0e12))
	while idx > 0:
		var parent := (idx - 1) >> 1
		var pf := float(f_score.get(heap[parent], 1.0e12))
		if nf >= pf:
			break
		heap[idx] = heap[parent]
		heap[parent] = node
		idx = parent


func _heap_pop(heap: Array[int], f_score: Dictionary) -> int:
	var top := heap[0]
	var last: int = int(heap.pop_back())
	if not heap.is_empty():
		heap[0] = last
		var n := heap.size()
		var idx := 0
		var lf := float(f_score.get(last, 1.0e12))
		while true:
			var left := (idx << 1) + 1
			var right := left + 1
			var smallest := idx
			var sf := lf
			if left < n:
				var f_l := float(f_score.get(heap[left], 1.0e12))
				if f_l < sf:
					smallest = left
					sf = f_l
			if right < n:
				var f_r := float(f_score.get(heap[right], 1.0e12))
				if f_r < sf:
					smallest = right
			if smallest == idx:
				break
			heap[idx] = heap[smallest]
			heap[smallest] = last
			idx = smallest
	return top


func _astar(start: int, goal: int) -> Array[int]:
	var open_heap: Array[int] = []
	var closed := {}
	var came_from := {}
	var g_score := {}
	var f_score := {}
	var goal_pos := _cell_pos(goal)
	g_score[start] = 0.0
	f_score[start] = _cell_pos(start).distance_to(goal_pos) / CELL
	_heap_push(open_heap, f_score, start)
	var guard := 0
	while not open_heap.is_empty() and guard < 8000:
		guard += 1
		if guard % 64 == 0 and Time.get_ticks_usec() > _deadline:
			return []
		var current := _heap_pop(open_heap, f_score)
		if closed.has(current):
			continue
		closed[current] = true
		if current == goal:
			var path: Array[int] = [current]
			while came_from.has(current):
				current = int(came_from[current])
				path.push_front(current)
			return path
		var cgx := current % _size
		var cgz := current / _size
		var cur_g := float(g_score.get(current, 1.0e12))
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var nx := _cell_index(cgx + dx, cgz + dz)
				if nx < 0 or closed.has(nx):
					continue
				var np := _cell_pos(nx)
				if not _point_clear(Vector3(np.x, 0.0, np.y)):
					continue
				if dx != 0 and dz != 0:
					var ix := _cell_index(cgx + dx, cgz)
					var iz := _cell_index(cgx, cgz + dz)
					if ix >= 0:
						var px := _cell_pos(ix)
						if not _point_clear(Vector3(px.x, 0.0, px.y)):
							continue
					if iz >= 0:
						var pz := _cell_pos(iz)
						if not _point_clear(Vector3(pz.x, 0.0, pz.y)):
							continue
				var step := 1.0 if (dx == 0 or dz == 0) else 1.41421
				var tentative := cur_g + step
				if tentative < float(g_score.get(nx, 1.0e12)):
					came_from[nx] = current
					g_score[nx] = tentative
					f_score[nx] = tentative + np.distance_to(goal_pos) / CELL
					_heap_push(open_heap, f_score, nx)
	return []


func _smooth(path: Array[int]) -> Array[int]:
	if path.size() <= 2:
		return path
	var out: Array[int] = [path[0]]
	var i := 0
	while i < path.size() - 1:
		var j := path.size() - 1
		while j > i + 1:
			var a := _cell_pos(path[i])
			var b := _cell_pos(path[j])
			if _segment_clear(a, b):
				break
			j -= 1
		out.append(path[j])
		i = j
	return out
