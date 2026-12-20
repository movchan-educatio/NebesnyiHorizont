extends RefCounted

const ASSETS := preload("res://scripts/util/frontline_assets.gd")
const FOLIAGE := preload("res://scripts/util/foliage_system.gd")
const VEGETATION := preload("res://scripts/util/vegetation_assets.gd")
const DESTRUCTIBLE_LANDMARK := preload("res://combat/destructible_landmark.gd")
const PROP_ASSETS := preload("res://scripts/util/prop_assets.gd")
const OPEN_TOWER := preload("res://scripts/util/open_tower.gd")
const MOVING_CRANE := preload("res://scripts/util/moving_crane.gd")
const MOVING_WINDMILL := preload("res://scripts/util/MovingWindmill.gd")
const MOVING_RADAR := preload("res://scripts/util/MovingRadar.gd")
const MOVING_PATROL_BOAT := preload("res://scripts/util/MovingPatrolBoat.gd")
const WATER_SHADER := preload("res://Assets/water.gdshader")
const GRASS_SHADER := preload("res://Assets/grass_wind.gdshader")
const GOD_RAY_SHADER := preload("res://shaders/god_ray.gdshader")
const PROP_DETAIL_SHADER := preload("res://shaders/prop_detail.gdshader")
const PROMZONA_AAA := preload("res://scripts/util/promzona_aaa_visuals.gd")

## Procedural Ukrainian front-line terrain.
##
## Four maps share one height field generator and one set of builders:
##   * "steppe"     - «Посадки та Окопи»: rolling plain, trench networks,
##                    windbreaks, shell craters, burnt armour;
##   * "village"    - «Зруйноване село»: river valley, ruined houses, church,
##                    orchards and PHYSICAL power lines (poles have collision);
##   * "industrial" - «Промзона»: flat yard, factory halls, chimneys, tanks,
##                    spoil heaps and a rail spur;
##   * "wetlands"   - «Водний плацдарм»: marsh, channels, dikes, reeds,
##                    sunken barges - the FPV / Magura battlefield.
##
## The mesh is a two-ring clipmap: a 256 m high-resolution centre (2 m cells)
## Terrain & backdrop layout for all four frontline battlegrounds.
## Outer grid is 384.0 m (8x8 x 48.0 m chunks, ±192 m) with a 96.0 m inner
## high-detail patch (1.5 m cells), surrounded by a seamless horizon ring and
## misty mountain silhouette so there are no bare outskirts.

const OUTER_SIZE := 384.0
const OUTER_HALF := 192.0
const PLAYABLE_HALF_BOUND := 178.0
const SAFE_STRUCTURE_BOUND := 162.0
const MAX_KEY_STRUCTURES := 16
const OUTER_CHUNKS := 8
const OUTER_CELLS := 32          # 3.0 m outer cell (half = 16)
const INNER_SIZE := 96.0
const INNER_CHUNKS := 2
const INNER_CELLS := 32          # 1.5 m inner cell (exact 1:2 subdivision)


static func _outer_size(map_name: String) -> float:
	return 2304.0 if map_name == "promzona_plavni" else OUTER_SIZE


static func _outer_half(map_name: String) -> float:
	return 1152.0 if map_name == "promzona_plavni" else OUTER_HALF


static func _inner_size(map_name: String) -> float:
	return 576.0 if map_name == "promzona_plavni" else INNER_SIZE


static func _safe_structure_bound(map_name: String) -> float:
	return 980.0 if map_name == "promzona_plavni" else SAFE_STRUCTURE_BOUND


## Authored hero interiors.  Every frontline map sits cleanly within ±162 m.
const HALL_SITES := {
	"industrial": {
		"center": Vector2(46.0, 68.0), "scale": 1.0, "yaw": 0.0,
		"sink": 0.0, "interior": true, "half": Vector2(68.0, 42.0),
		"asset": "industrial_hall.glb", "theme": "industrial",
		"spawn": Vector2(46.0, 130.0), "spawn_yaw": PI,
		"roof_height": 22.0,
	},
	"village": {
		"center": Vector2(88.0, 52.0), "scale": 1.0, "yaw": 0.0,
		"sink": 0.0, "interior": true, "half": Vector2(56.0, 36.0),
		"asset": "village_hall.glb", "theme": "village",
		"spawn": Vector2(88.0, 108.0), "spawn_yaw": PI,
		"roof_height": 16.0,
	},
	"steppe": {
		"center": Vector2(88.0, 84.0), "scale": 1.0, "yaw": 0.0,
		"sink": 0.0, "interior": true, "half": Vector2(63.0, 38.0),
		"asset": "steppe_hall.glb", "theme": "steppe",
		"spawn": Vector2(88.0, 142.0), "spawn_yaw": PI,
		"roof_height": 20.5,
	},
	"wetlands": {
		"center": Vector2(72.0, 52.0), "scale": 1.0, "yaw": 0.0,
		"sink": 0.0, "interior": true, "half": Vector2(59.0, 38.0),
		"asset": "wetlands_hall.glb", "theme": "wetlands",
		"spawn": Vector2(72.0, 110.0), "spawn_yaw": PI,
		"roof_height": 19.5,
	},
	"promzona_plavni": {
		"center": Vector2(52.0, -180.0), "scale": 1.0, "yaw": 0.0,
		"sink": 0.0, "interior": true, "half": Vector2(68.0, 42.0),
		"asset": "industrial_hall.glb", "theme": "industrial",
		"spawn": Vector2(52.0, -118.0), "spawn_yaw": PI,
		"roof_height": 22.0,
	},
}

## River on lis_forest_freestyle.  Water surface y=-12 (from terrain.glb
## river_water), centreline sampled from the authored mesh every 100 m.
const FOREST_WATER_Y := -12.0
const FOREST_RIVER_POINTS := [
	Vector2(-500.0, -25.0), Vector2(-400.0, 20.5), Vector2(-300.0, 78.9),
	Vector2(-200.0, 66.1), Vector2(-100.0, 51.9), Vector2(0.0, 33.3),
	Vector2(100.0, -31.8), Vector2(200.0, -45.5), Vector2(300.0, -11.4),
	Vector2(400.0, -0.5), Vector2(500.0, 46.0),
]
const FOREST_RIVER_HALF_WIDTH := 36.0


static func forest_river_x(z: float) -> float:
	var pts := FOREST_RIVER_POINTS
	if z <= pts[0].x:
		return pts[0].y
	if z >= pts[pts.size() - 1].x:
		return pts[pts.size() - 1].y
	for i in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if z >= a.x and z <= b.x:
			var t := (z - a.x) / maxf(b.x - a.x, 0.001)
			return lerpf(a.y, b.y, t)
	return pts[0].y


static func forest_is_water(x: float, z: float, ground: float) -> bool:
	if ground >= FOREST_WATER_Y + 0.42:
		return false
	return absf(x - forest_river_x(z)) < FOREST_RIVER_HALF_WIDTH


static var _trench_cache := {}
static var _crater_cache := {}
static var _hero_tree_slots := {"oak": [], "pine": []}
static var _placed_tree_positions: Array[Vector2] = []
static var _poi_positions: Array[Vector2] = []
static var _reserved_zones: Array[Dictionary] = []
## Cheap analytic AABBs of large structures, registered once at map build.
## Vehicle AI reads plain numbers here — no per-frame raycasts, so this stays
## affordable even with many air targets on low-spec iOS.
static var _structure_exclusions: Array[Dictionary] = []
static var _hard_surface_zones: Array[Dictionary] = []


static func clear_structure_exclusions() -> void:
	_structure_exclusions.clear()
	_hard_surface_zones.clear()


static func clear_hard_surface_zones() -> void:
	_hard_surface_zones.clear()


static func register_hard_surface_box(center: Vector2, half: Vector2,
		yaw: float = 0.0) -> void:
	_hard_surface_zones.append({
		"center": center,
		"half": half,
		"cos_yaw": cos(-yaw),
		"sin_yaw": sin(-yaw),
	})


static func register_structure_exclusion(center: Vector2, half: Vector2,
		top_y: float) -> void:
	_structure_exclusions.append({
		"center": center, "half": half, "top": top_y,
	})


static func structure_exclusions() -> Array[Dictionary]:
	return _structure_exclusions
static var _structure_registry: Dictionary = {}
static var _contact_shadow_tex_cache: GradientTexture2D = null
static var _contact_shadow_mat_cache: StandardMaterial3D = null
static var _contact_shadow_quad_cache: QuadMesh = null
static var _contact_shadow_queues: Dictionary = {}
static var _height_tex_cache: Dictionary = {}
static var _prop_detail_cache: Dictionary = {}
static var _qa_no_relief_cached := -1


const TERRAIN_CACHE_VERSION := 4
const TERRAIN_CACHE_DIR := "user://terrain_cache"
static var _geo_mem_cache: Dictionary = {}   # cache_file_path -> Dictionary(key -> Dictionary of arrays)
static var _geo_active_path := ""
static var _geo_active: Dictionary = {}
static var _geo_dirty := false
static var _geo_build_in_progress := false
static var _hall_pad_cache: Dictionary = {}
static var _trench_bounds_cache: Dictionary = {}
static var _crater_bounds_cache: Dictionary = {}
static var _height_grid_cache: Dictionary = {}
static var _trimesh_cache: Dictionary = {}


## Stable source/engine stamp used to invalidate stale terrain geometry caches.
static func _geo_source_stamp() -> String:
	var src := "res://scripts/util/frontline_terrain.gd"
	var modified := FileAccess.get_modified_time(src)
	var stamp := ""
	if modified != 0:
		stamp = str(modified)
	else:
		stamp = str(ProjectSettings.get_setting("application/config/version", "0")).validate_filename()
	return stamp + "_" + str(hash(Engine.get_version_info().get("string", "")))


## Prepares the active geometry cache for one terrain build.
static func _geo_cache_begin(map_name: String) -> void:
	var path := TERRAIN_CACHE_DIR + "/%s_t%d_m%d_r%d_v%d_%s.bin" % [
		map_name,
		int(_is_tutorial_mode()),
		int(_is_mobile_platform()),
		int(OS.has_environment("QA_NO_RELIEF")),
		TERRAIN_CACHE_VERSION,
		_geo_source_stamp(),
	]
	_geo_active_path = path
	_geo_active = {}
	_geo_dirty = false
	_geo_build_in_progress = true
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	if _geo_mem_cache.has(path):
		_geo_active = _geo_mem_cache[path]
		return
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var loaded: Variant = f.get_var(false)
			f.close()
			if loaded is Dictionary:
				_geo_active = loaded
	_geo_mem_cache[path] = _geo_active


## Flushes dirty geometry arrays and removes stale cache files.
static func _geo_cache_end() -> void:
	_geo_build_in_progress = false
	if _geo_active_path == "":
		print("[FrontlineTerrain] geo cache skipped: active_path empty")
		return
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		_geo_active = {}
		_geo_active_path = ""
		_geo_dirty = false
		return
	if _geo_dirty:
		var mk_err := DirAccess.make_dir_recursive_absolute(TERRAIN_CACHE_DIR)
		if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
			push_warning("[FrontlineTerrain] terrain cache mkdir failed (%d): %s" % [mk_err, TERRAIN_CACHE_DIR])
		var f := FileAccess.open(_geo_active_path, FileAccess.WRITE)
		if f != null:
			f.store_var(_geo_active)
			var werr := f.get_error()
			f.close()
			if werr != OK:
				push_warning("[FrontlineTerrain] terrain cache write error (%d): %s" % [werr, _geo_active_path])
			else:
				print("[FrontlineTerrain] saved terrain cache: ", _geo_active_path.get_file(), " keys=", _geo_active.size())
		else:
			push_warning("[FrontlineTerrain] terrain cache write failed (%d): %s" % [FileAccess.get_open_error(), _geo_active_path])
		_geo_dirty = false
	var dir := DirAccess.open(TERRAIN_CACHE_DIR)
	if dir != null:
		var active_file := _geo_active_path.get_file()
		var prefix := _current_map + "_"
		for file_name in dir.get_files():
			if not file_name.ends_with(".bin") or file_name == active_file \
					or not file_name.begins_with(prefix):
				continue
			dir.remove(file_name)
	while _geo_mem_cache.size() > 3:
		_geo_mem_cache.erase(_geo_mem_cache.keys()[0])
	_geo_active = {}
	_geo_active_path = ""


## Returns cached geometry arrays for a key, or an empty Dictionary.
static func _geo_get(key: String) -> Dictionary:
	var data: Dictionary = _geo_active.get(key, {})
	return data


## Stores geometry arrays for a key and marks the active cache dirty.
static func _geo_put(key: String, data: Dictionary) -> void:
	_geo_active[key] = data
	_geo_dirty = true


static func _is_mobile_platform() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")


const STRUCT_AO_CIRCLES := {
	"village": [Vector3(18.0, -68.0, 15.0), Vector3(-34.0, 56.0, 12.0), Vector3(-95.0, 118.0, 11.0), Vector3(54.0, -96.0, 14.0)],
	"steppe": [Vector3(-128.0, 38.0, 12.0), Vector3(-132.0, -132.0, 12.0), Vector3(36.0, 128.0, 14.0)],
	"industrial": [Vector3(-105.0, -98.0, 28.0), Vector3(-92.0, 56.0, 14.0), Vector3(-48.0, -142.0, 12.0)],
	"wetlands": [Vector3(-56.0, -118.0, 15.0), Vector3(10.0, 60.0, 12.0)],
	"promzona_plavni": [Vector3(-105.0, -245.0, 28.0), Vector3(52.0, -180.0, 22.0),
			Vector3(42.0, 165.0, 18.0), Vector3(-56.0, 145.0, 15.0)],
}


static func reserve_area(p: Vector2, radius: float) -> void:
	_reserved_zones.append({"pos": p, "radius": radius})


## Public snapshot for systems that must place routes away from authored props.
static func get_reserved_areas() -> Array:
	return _reserved_zones.duplicate(true)


static func reset_structure_registry(terrain_root: Node) -> void:
	if terrain_root == null or not is_instance_valid(terrain_root):
		_structure_registry.clear()
		_contact_shadow_queues.clear()
		return
	var key := terrain_root.get_instance_id()
	_structure_registry[key] = []
	var exit_cb := _on_registry_root_tree_exiting.bind(key)
	if not terrain_root.tree_exiting.is_connected(exit_cb):
		terrain_root.tree_exiting.connect(exit_cb, CONNECT_ONE_SHOT)


static func _on_registry_root_tree_exiting(key: int) -> void:
	_structure_registry.erase(key)
	_contact_shadow_queues.erase(key)


static func get_reserved_structures(terrain_root: Node) -> Array:
	if terrain_root == null:
		return []
	return (_structure_registry.get(terrain_root.get_instance_id(), []) as Array).duplicate()


static func _local_transform_to_root(node: Node3D, root_node: Node = null) -> Transform3D:
	if node == null:
		return Transform3D.IDENTITY
	if root_node == null and node.is_inside_tree():
		return node.global_transform
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _apply_look_at(node: Node3D, target: Vector3, up: Vector3 = Vector3.UP) -> void:
	if node == null:
		return
	var dir := target - node.position
	if dir.length_squared() < 1e-8:
		return
	var fwd := dir.normalized()
	var ref_up := up if absf(fwd.dot(up)) < 0.995 else Vector3.FORWARD
	node.transform = Transform3D(Basis.looking_at(fwd, ref_up), node.position)


static func _reparent_keep_local_to(node: Node3D, new_parent: Node3D) -> void:
	if node == null or new_parent == null:
		return
	if node.is_inside_tree() and new_parent.is_inside_tree():
		node.reparent(new_parent, true)
		return
	var xf := _local_transform_to_root(node, new_parent)
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	new_parent.add_child(node)
	node.transform = xf


static func _road_factor(map_name: String, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var min_d := 9999.0
	for line in _road_points(map_name):
		var pts: PackedVector2Array = line
		for i in range(pts.size() - 1):
			var closest := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			min_d = minf(min_d, p.distance_to(closest))
	if map_name == "village":
		var lane := Geometry2D.get_closest_point_to_segment(p, Vector2(8.0, 58.0), Vector2(138.0, 58.0))
		min_d = minf(min_d, p.distance_to(lane))
	return clampf(1.0 - smoothstep(4.5, 16.0, min_d), 0.0, 1.0)


static func try_reserve_structure(terrain_root: Node, map_name: String,
		pos_xz: Vector2, footprint_radius: float,
		min_corridor: float = 28.0, allow_on_road: bool = false) -> bool:
	var structure_bound := _safe_structure_bound(map_name)
	if absf(pos_xz.x) > structure_bound or absf(pos_xz.y) > structure_bound:
		return false
	if not allow_on_road and _road_factor(map_name, pos_xz.x, pos_xz.y) >= 0.22:
		return false
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if not site.is_empty():
		var spawn := Vector2(site.get("spawn", Vector2.ZERO))
		if pos_xz.distance_to(spawn) < footprint_radius + 18.0:
			return false
	var key := terrain_root.get_instance_id() if terrain_root != null else 0
	var list: Array = _structure_registry.get(key, [])
	var max_structures := 56 if map_name == "promzona_plavni" else MAX_KEY_STRUCTURES
	if list.size() >= max_structures:
		return false
	for prev in list:
		var prev_pos: Vector2 = prev["pos"]
		var prev_r: float = float(prev["radius"])
		if pos_xz.distance_to(prev_pos) < prev_r + footprint_radius + min_corridor:
			return false
	list.append({"pos": pos_xz, "radius": footprint_radius, "allow_on_road": allow_on_road})
	_structure_registry[key] = list
	reserve_area(pos_xz, footprint_radius + 8.0)
	return true


static func _reserve_near_site(terrain_root: Node, map_name: String,
		base_xz: Vector2, footprint_radius: float,
		min_corridor: float = 28.0, allow_on_road: bool = false) -> Vector2:
	var clamp_bound := 960.0 if map_name == "promzona_plavni" else 152.0
	var candidate_bound := 960.0 if map_name == "promzona_plavni" else 158.0
	var clamped_base := Vector2(
			clampf(base_xz.x, -clamp_bound, clamp_bound),
			clampf(base_xz.y, -clamp_bound, clamp_bound))
	var wl := water_level(map_name)
	for ring in range(0, 10):
		var rad := 16.0 * float(ring)
		var steps := 1 if ring == 0 else 16
		for i in range(steps):
			var a := TAU * float(i) / float(steps) + float(ring) * 0.37
			var cand := clamped_base + Vector2(cos(a), sin(a)) * rad
			if absf(cand.x) > candidate_bound or absf(cand.y) > candidate_bound:
				continue
			if _height(map_name, cand.x, cand.y) <= wl + 0.6:
				continue
			if try_reserve_structure(terrain_root, map_name, cand,
					footprint_radius, min_corridor, allow_on_road):
				return cand
	return Vector2.INF


static func _contact_shadow_material() -> StandardMaterial3D:
	if _contact_shadow_mat_cache != null:
		return _contact_shadow_mat_cache
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.025, 0.02, 0.46))
	grad.set_color(1, Color(0.02, 0.025, 0.02, 0.0))
	grad.add_point(0.35, Color(0.02, 0.025, 0.02, 0.35))
	grad.add_point(0.72, Color(0.02, 0.025, 0.02, 0.12))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	_contact_shadow_tex_cache = tex
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.disable_receive_shadows = true
	_contact_shadow_mat_cache = mat
	return mat


static func _contact_shadow_quad() -> QuadMesh:
	if _contact_shadow_quad_cache == null:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		_contact_shadow_quad_cache = q
	return _contact_shadow_quad_cache


static func _contact_shadow_transform(map_name: String, pos_xz: Vector2,
		size_xz: Vector2, yaw: float) -> Transform3D:
	var h_c := mesh_surface_height(map_name, pos_xz.x, pos_xz.y)
	var h_l := _height(map_name, pos_xz.x - 1.0, pos_xz.y)
	var h_r := _height(map_name, pos_xz.x + 1.0, pos_xz.y)
	var h_d := _height(map_name, pos_xz.x, pos_xz.y - 1.0)
	var h_u := _height(map_name, pos_xz.x, pos_xz.y + 1.0)
	var n := Vector3(h_l - h_r, 2.0, h_d - h_u).normalized()
	var right_flat := Vector3(cos(yaw), 0.0, -sin(yaw))
	var z_axis := n
	var y_axis := z_axis.cross(right_flat)
	if y_axis.length_squared() < 0.0001:
		y_axis = z_axis.cross(Vector3.RIGHT)
	y_axis = y_axis.normalized()
	var x_axis := y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis * size_xz.x, y_axis * size_xz.y, z_axis)
	return Transform3D(basis, Vector3(pos_xz.x, h_c, pos_xz.y) + n * 0.05)


static func _enqueue_contact_shadow(root: Node3D, xf: Transform3D,
		alpha_scale: float) -> void:
	if root == null:
		return
	var col := Color(1.0, 1.0, 1.0, clampf(alpha_scale, 0.05, 1.0))
	var key := root.get_instance_id()
	if not _contact_shadow_queues.has(key):
		_contact_shadow_queues[key] = []
	(_contact_shadow_queues[key] as Array).append({"xf": xf, "col": col})
	if root.get_meta("_contact_shadows_flushed", false):
		flush_contact_shadows(root)


static func _is_wet_contact(map_name: String, pos_xz: Vector2, margin: float = 0.05) -> bool:
	var wl := water_level(map_name)
	return wl > -100.0 and mesh_surface_height(map_name, pos_xz.x, pos_xz.y) < wl + margin


static func add_contact_shadow(root: Node3D, map_name: String, pos_xz: Vector2,
		radius: float, _tag: String = "", alpha_scale: float = 1.0) -> void:
	if root == null or _is_wet_contact(map_name, pos_xz, 0.05):
		return
	var span := maxf(radius * 2.25, 3.6)
	var xf := _contact_shadow_transform(map_name, pos_xz, Vector2(span, span), 0.0)
	_enqueue_contact_shadow(root, xf, alpha_scale)


static func add_contact_shadow_rect(root: Node3D, map_name: String, pos_xz: Vector2,
		size_xz: Vector2, yaw: float = 0.0, alpha_scale: float = 0.65) -> void:
	if root == null or _is_wet_contact(map_name, pos_xz, 0.05):
		return
	var xf := _contact_shadow_transform(map_name, pos_xz, size_xz, yaw)
	_enqueue_contact_shadow(root, xf, alpha_scale)


static func flush_contact_shadows(root: Node3D) -> void:
	if root == null:
		return
	var key := root.get_instance_id()
	var pending: Array = _contact_shadow_queues.get(key, []) as Array
	if pending.is_empty():
		root.set_meta("_contact_shadows_flushed", true)
		return
	var existing := root.get_node_or_null("ContactShadows") as MultiMeshInstance3D
	var all_entries: Array = []
	if existing != null and existing.multimesh != null:
		var old_mm := existing.multimesh
		for i in range(old_mm.instance_count):
			all_entries.append({
				"xf": old_mm.get_instance_transform(i),
				"col": old_mm.get_instance_color(i),
			})
	all_entries.append_array(pending)
	pending.clear()
	_contact_shadow_queues.erase(key)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _contact_shadow_quad()
	mm.instance_count = all_entries.size()
	for i in range(all_entries.size()):
		var entry: Dictionary = all_entries[i]
		mm.set_instance_transform(i, entry["xf"])
		mm.set_instance_color(i, entry["col"])

	if existing != null:
		existing.multimesh = mm
	else:
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "ContactShadows"
		mmi.multimesh = mm
		mmi.material_override = _contact_shadow_material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("no_batch", true)
		var veg_range := float(QualityManager.get_value("veg_range", 560.0))
		mmi.visibility_range_end = minf(veg_range, 560.0)
		mmi.visibility_range_end_margin = 55.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mmi)
	root.set_meta("_contact_shadows_flushed", true)


## Slow drift for the battle-smoke billboards: a vertical bob, a lateral sway
## and a tiny breathing scale.  The quads stay billboarded, so this reads as
## rising smoke without a particle system or a per-frame material update.
class SmokePlume:
	extends Node3D
	var _t := 0.0
	var _tick := 0.0
	var _seed := 0.0
	var _quads: Array[MeshInstance3D] = []

	func setup(seed_value: float) -> void:
		_seed = seed_value

	func register_quad(q: MeshInstance3D, base_y: float, base_x: float = 0.0,
			base_z: float = 0.0) -> void:
		q.set_meta("base_x", base_x)
		q.set_meta("base_y", base_y)
		q.set_meta("base_z", base_z)
		_quads.append(q)

	func _process(delta: float) -> void:
		# Distant plumes are visually irrelevant from FPV altitude; skip their
		# transforms entirely beyond 180 m and throttle the rest to 20 Hz.
		if not is_inside_tree():
			return
		var vp := get_viewport()
		if vp == null:
			return
		var cam := vp.get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(global_position) > 32400.0:
			return
		_tick += delta
		if _tick < 0.05:
			return
		_t += _tick
		_tick = 0.0
		for i in range(_quads.size()):
			var q := _quads[i]
			if not is_instance_valid(q):
				continue
			var bx := float(q.get_meta("base_x", 0.0))
			var by := float(q.get_meta("base_y", 0.0))
			var bz := float(q.get_meta("base_z", 0.0))
			var ph := _seed + float(i) * 1.7
			q.position = Vector3(
					bx + sin(_t * 0.23 + ph * 0.7) * 1.4,
					by + sin(_t * 0.45 + ph) * 1.2,
					bz + cos(_t * 0.19 + ph * 1.1) * 1.2)
			var s := 1.0 + sin(_t * 0.33 + ph) * 0.06
			q.scale = Vector3(s, s, s)


# ===========================================================================
#  Public entry points
# ===========================================================================
static func build_terrain(level: Node3D, map_name: String, base_y: float) -> void:
	if map_name == "":
		return
	_current_map = map_name
	_geo_cache_begin(map_name)
	_ensure_height_grids(map_name)
	_hero_tree_slots["oak"].clear()
	_hero_tree_slots["pine"].clear()
	_placed_tree_positions.clear()
	_reserved_zones.clear()
	_poi_positions.clear()
	clear_structure_exclusions()
	var root := Node3D.new()
	root.name = "FrontlineTerrain"
	level.add_child(root)
	root.position = Vector3(0.0, base_y, 0.0)
	reset_structure_registry(root)
	_contact_shadow_queues[root.get_instance_id()] = []
	if _is_tutorial_mode():
		# Keep the entire FlightSchool corridor (spawn -> window -> brake -> landing)
		# free of POIs, hero structures, freestyle props and vegetation.
		if map_name == "promzona_plavni":
			for rz in [200.0, 140.0, 80.0, 20.0, -40.0, -100.0, -155.0]:
				reserve_area(Vector2(-225.0, float(rz)), 34.0)
		else:
			for rz in [120.0, 80.0, 40.0, 0.0, -15.0, -38.0]:
				reserve_area(Vector2(-48.0, float(rz)), 28.0)

	var ground_mat := _ground_material(map_name)
	var outer_size := _outer_size(map_name)
	var outer_half := _outer_half(map_name)
	var inner_size := _inner_size(map_name)
	var inner_chunks := 4 if map_name == "promzona_plavni" else INNER_CHUNKS
	var outer_cells := 32 if map_name == "promzona_plavni" \
			else maxi(16, OUTER_CELLS / 2)

	# Outer ring: 8x8 chunks, skip the central 2x2 that the inner ring fills.
	var outer_chunk := outer_size / float(OUTER_CHUNKS)
	var outer_meshes: Array = []
	for cz in range(OUTER_CHUNKS):
		for cx in range(OUTER_CHUNKS):
			if cx >= 3 and cx <= 4 and cz >= 3 and cz <= 4:
				continue
			var ox := -outer_size * 0.5 + float(cx) * outer_chunk
			var oz := -outer_size * 0.5 + float(cz) * outer_chunk
			outer_meshes.append(_build_chunk(root, map_name, ox, oz, outer_chunk,
					outer_cells, ground_mat, false))

	# Inner high-resolution patch.
	var inner_chunk := inner_size / float(inner_chunks)
	var inner_meshes: Array = []
	for cz in range(inner_chunks):
		for cx in range(inner_chunks):
			var ox := -inner_size * 0.5 + float(cx) * inner_chunk
			var oz := -inner_size * 0.5 + float(cz) * inner_chunk
			inner_meshes.append(_build_chunk(root, map_name, ox, oz, inner_chunk,
					INNER_CELLS, ground_mat, false))

	# One visual mesh for the whole outer ring and one for the inner patch.
	_merge_visual_chunks(root, outer_meshes, ground_mat, "merged_outer")
	_merge_visual_chunks(root, inner_meshes, ground_mat, "merged_inner")

	_build_horizon_ring(root, map_name, ground_mat)
	_build_mountain_backdrop(root, map_name)
	_build_themed_horizon_props(root, map_name)
	_build_water(root, map_name)
	_build_roads(root, map_name)
	_build_trenches(root, map_name)
	_build_crater_marks(root, map_name)
	# Core authored sites register first so landmarks, POIs and military props
	# maintain clean flight corridors around them.
	_build_hall_sites(root, map_name)
	if not OS.has_environment("QA_NO_OCCLUDERS"):
		_build_hall_occluders(root, map_name)
	_spawn_handcrafted_assets(root, map_name)
	_build_unique_pois(root, map_name)
	_build_mobile_hero_landmarks(root, map_name)
	_build_landmarks(root, map_name)
	_build_blender_landmarks(root, map_name)
	_add_war_wear(root, map_name)
	if (OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")) \
			and not OS.has_environment("QA_NO_MOBILE_BEACONS"):
		_build_mobile_beacons(root, map_name)
	if map_name == "industrial":
		_build_industrial_river(root)
	else:
		_build_freight_train(root, map_name)
	_build_crop_fields(root, map_name)
	_dress_handcrafted_sites(root, map_name)
	_add_wall_decals(root, map_name)
	_add_map_mist(root, map_name)
	if _is_mobile_platform() and not OS.has_environment("QA_NO_MOBILE_PATCHES"):
		_add_mobile_ground_patches(root, map_name)
	if _is_mobile_platform() \
			and not OS.has_environment("QA_NO_MOBILE_PACK"):
		var pack = load("res://scripts/util/mobile_prop_pack.gd")
		if pack != null:
			pack.build(root, map_name)
	if not OS.has_environment("QA_NO_ENRICH"):
		var enricher = load("res://scripts/util/map_enricher.gd")
		if enricher != null:
			enricher.build(root, map_name, QualityManager.get_active_level())
	_build_debris(root, map_name)
	if not OS.has_environment("QA_NO_PROPS"):
		_build_props(root, map_name)
	if not OS.has_environment("QA_NO_WORLD_DETAIL"):
		var detail = load("res://scripts/util/world_detail.gd")
		if detail != null:
			detail.build(root, map_name, 0.0)
		else:
			push_warning("[FrontlineTerrain] world_detail.gd missing")
	_build_far_impostors(root, map_name)
	_flush_library_trees(root)
	_build_treelines(root, map_name)
	_build_ground_detail(root, map_name)
	_trim_small_shadow_casters(root)
	if OS.has_environment("DRONE_QA_SCAN") or OS.has_environment("QA_STRICT") \
			or OS.has_environment("DRONE_FLOAT_AUDIT"):
		var qa_scanner = load("res://scripts/qa/qa_floating_scanner.gd")
		if qa_scanner != null:
			qa_scanner.scan(root, map_name,
					OS.has_environment("QA_STRICT") or OS.has_environment("DRONE_FLOAT_AUDIT"))
	if not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var upgrader = load("res://scripts/util/material_upgrader.gd")
		if upgrader != null:
			upgrader.upgrade(root, map_name, QualityManager.get_active_level())
		_fix_untextured_white(root)
	if map_name == "promzona_plavni":
		PROMZONA_AAA.upgrade_industrial_slabs(root, base_y, QualityManager.get_active_level())
	_batch_static_props(root)
	if not OS.has_environment("QA_NO_STATIC_MERGE"):
		_batch_static_meshes(root)
		_batch_multisurface_meshes(root)
	_texture_flat_large_meshes(root)
	if not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var arch_upgrader = load("res://scripts/util/material_upgrader.gd")
		if arch_upgrader != null:
			arch_upgrader.apply_arch_weathering(root, map_name,
					height_map_tex(map_name), outer_half, base_y, true)
		_apply_prop_detail_weathering(root, map_name, base_y)
	if map_name == "promzona_plavni":
		PROMZONA_AAA.apply_to_terrain(
				root, level, base_y,
				func(x: float, z: float) -> float: return _height(map_name, x, z),
				func(x: float, z: float) -> float: return mesh_surface_height(map_name, x, z),
				func(x: float, z: float) -> float: return _road_factor(map_name, x, z),
				func(x: float, z: float, pad: float) -> bool: return _structure_clear_zone(map_name, x, z, pad))
	_add_smoke_plumes(root, map_name, base_y)
	flush_contact_shadows(root)

	_geo_cache_end()
	print("[FrontlineTerrain] built ", map_name, " (", outer_size, " m clipmap, reserved=",
			get_reserved_structures(root).size(), ")")


static func _yield_step(yield_cb: Callable, pct: float, stage: String) -> void:
	if yield_cb.is_valid():
		await yield_cb.call(pct, stage)


static func build_terrain_async(level: Node3D, map_name: String, base_y: float,
		yield_cb: Callable = Callable()) -> void:
	if map_name == "":
		return
	var t_ft_start := Time.get_ticks_msec()
	var t_ft := t_ft_start
	var en := MenuUI.is_english()
	_current_map = map_name
	_geo_cache_begin(map_name)
	_ensure_height_grids(map_name)
	var t_hgrids := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	_hero_tree_slots["oak"].clear()
	_hero_tree_slots["pine"].clear()
	_placed_tree_positions.clear()
	_reserved_zones.clear()
	_poi_positions.clear()
	clear_structure_exclusions()
	var root := Node3D.new()
	root.name = "FrontlineTerrain"
	level.add_child(root)
	root.position = Vector3(0.0, base_y, 0.0)
	reset_structure_registry(root)
	_contact_shadow_queues[root.get_instance_id()] = []
	if _is_tutorial_mode():
		if map_name == "promzona_plavni":
			for rz in [200.0, 140.0, 80.0, 20.0, -40.0, -100.0, -155.0]:
				reserve_area(Vector2(-225.0, float(rz)), 34.0)
		else:
			for rz in [120.0, 80.0, 40.0, 0.0, -15.0, -38.0]:
				reserve_area(Vector2(-48.0, float(rz)), 28.0)

	var ground_mat := _ground_material(map_name)
	var outer_size := _outer_size(map_name)
	var outer_half := _outer_half(map_name)
	var inner_size := _inner_size(map_name)
	var inner_chunks := 4 if map_name == "promzona_plavni" else INNER_CHUNKS
	var outer_cells := 32 if map_name == "promzona_plavni" \
			else maxi(16, OUTER_CELLS / 2)

	await _yield_step(yield_cb, 53.0,
			"STREAMS TERRAIN CHUNKS…" if en else "ПОБУДОВА ЧАНКІВ РЕЛЬЄФУ…")
	var need_outer_merge := not _has_merged_cache("merged_outer")
	var need_inner_merge := not _has_merged_cache("merged_inner")
	var outer_chunk := outer_size / float(OUTER_CHUNKS)
	var outer_meshes: Array = []
	for cz in range(OUTER_CHUNKS):
		for cx in range(OUTER_CHUNKS):
			if cx >= 3 and cx <= 4 and cz >= 3 and cz <= 4:
				continue
			var ox := -outer_size * 0.5 + float(cx) * outer_chunk
			var oz := -outer_size * 0.5 + float(cz) * outer_chunk
			outer_meshes.append(_build_chunk(root, map_name, ox, oz, outer_chunk,
					outer_cells, ground_mat, false, need_outer_merge))
		await _yield_step(yield_cb, 54.0 + float(cz) * 0.8,
				"BUILDING TERRAIN…" if en else "ГЕНЕРАЦІЯ РЕЛЬЄФУ…")

	var inner_chunk := inner_size / float(inner_chunks)
	var inner_meshes: Array = []
	for cz in range(inner_chunks):
		for cx in range(inner_chunks):
			var ox := -inner_size * 0.5 + float(cx) * inner_chunk
			var oz := -inner_size * 0.5 + float(cz) * inner_chunk
			inner_meshes.append(_build_chunk(root, map_name, ox, oz, inner_chunk,
					INNER_CELLS, ground_mat, false, need_inner_merge))
		await _yield_step(yield_cb, 61.0 + float(cz) * 0.8,
				"TERRAIN COLLIDERS…" if en else "КОЛІЗІЇ РЕЛЬЄФУ…")
	var t_chunks := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()

	_merge_visual_chunks(root, outer_meshes, ground_mat, "merged_outer")
	_merge_visual_chunks(root, inner_meshes, ground_mat, "merged_inner")
	var t_merge := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 65.0,
			"WATER, ROADS & TRENCHES…" if en else "ВОДА, ДОРОГИ Й ОКОПИ…")

	_build_horizon_ring(root, map_name, ground_mat)
	_build_mountain_backdrop(root, map_name)
	_build_themed_horizon_props(root, map_name)
	_build_water(root, map_name)
	_build_roads(root, map_name)
	_build_trenches(root, map_name)
	_build_crater_marks(root, map_name)
	var t_wr := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 68.0,
			"PLACING BUILDINGS & LANDMARKS…" if en else "РОЗМІЩЕННЯ БУДІВЕЛЬ…")

	_build_hall_sites(root, map_name)
	if not OS.has_environment("QA_NO_OCCLUDERS"):
		_build_hall_occluders(root, map_name)
	_spawn_handcrafted_assets(root, map_name)
	_build_unique_pois(root, map_name)
	_build_mobile_hero_landmarks(root, map_name)
	var t_bld := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 71.0,
			"LANDMARKS & FORTIFICATIONS…" if en else "УКРІПЛЕННЯ Й ОРІЄНТИРИ…")

	_build_landmarks(root, map_name)
	_build_blender_landmarks(root, map_name)
	_add_war_wear(root, map_name)
	if (OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")) \
			and not OS.has_environment("QA_NO_MOBILE_BEACONS"):
		_build_mobile_beacons(root, map_name)
	if map_name == "industrial":
		_build_industrial_river(root)
	else:
		_build_freight_train(root, map_name)
	_build_crop_fields(root, map_name)
	_dress_handcrafted_sites(root, map_name)
	_add_wall_decals(root, map_name)
	_add_map_mist(root, map_name)
	var t_lm := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 74.0,
			"SCATTERING PROPS & VEGETATION…" if en else "РОСЛИННІСТЬ І ДЕТАЛІ…")

	if _is_mobile_platform() and not OS.has_environment("QA_NO_MOBILE_PATCHES"):
		_add_mobile_ground_patches(root, map_name)
	if _is_mobile_platform() \
			and not OS.has_environment("QA_NO_MOBILE_PACK"):
		var pack = load("res://scripts/util/mobile_prop_pack.gd")
		if pack != null:
			pack.build(root, map_name)
	await _yield_step(yield_cb, 74.5, "")
	if not OS.has_environment("QA_NO_ENRICH"):
		var enricher = load("res://scripts/util/map_enricher.gd")
		if enricher != null:
			enricher.build(root, map_name, QualityManager.get_active_level())
	await _yield_step(yield_cb, 75.0, "")
	_build_debris(root, map_name)
	if not OS.has_environment("QA_NO_PROPS"):
		_build_props(root, map_name)
	await _yield_step(yield_cb, 75.8, "")
	if not OS.has_environment("QA_NO_WORLD_DETAIL"):
		var detail = load("res://scripts/util/world_detail.gd")
		if detail != null:
			detail.build(root, map_name, 0.0)
	var t_props := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 77.0,
			"TREELINES & BATCHING…" if en else "ЛІСОСМУГИ Й БАТЧІНГ…")

	_build_far_impostors(root, map_name)
	_flush_library_trees(root)
	_build_treelines(root, map_name)
	_build_ground_detail(root, map_name)
	_trim_small_shadow_casters(root)
	await _yield_step(yield_cb, 77.8, "")
	if OS.has_environment("DRONE_QA_SCAN") or OS.has_environment("QA_STRICT") \
			or OS.has_environment("DRONE_FLOAT_AUDIT"):
		var qa_scanner = load("res://scripts/qa/qa_floating_scanner.gd")
		if qa_scanner != null:
			qa_scanner.scan(root, map_name,
					OS.has_environment("QA_STRICT") or OS.has_environment("DRONE_FLOAT_AUDIT"))
	if not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var upgrader = load("res://scripts/util/material_upgrader.gd")
		if upgrader != null:
			upgrader.upgrade(root, map_name, QualityManager.get_active_level())
		_fix_untextured_white(root)
	await _yield_step(yield_cb, 78.4, "")
	if map_name == "promzona_plavni":
		PROMZONA_AAA.upgrade_industrial_slabs(root, base_y, QualityManager.get_active_level())
	_batch_static_props(root)
	if not OS.has_environment("QA_NO_STATIC_MERGE"):
		_batch_static_meshes(root)
		await _yield_step(yield_cb, 78.8, "")
		_batch_multisurface_meshes(root)
	_texture_flat_large_meshes(root)
	await _yield_step(yield_cb, 79.2, "")
	if not OS.has_environment("QA_NO_MATERIAL_UPGRADE"):
		var arch_upgrader = load("res://scripts/util/material_upgrader.gd")
		if arch_upgrader != null:
			arch_upgrader.apply_arch_weathering(root, map_name,
					height_map_tex(map_name), outer_half, base_y, true)
		_apply_prop_detail_weathering(root, map_name, base_y)
	var t_batch := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	await _yield_step(yield_cb, 79.6, "")
	if map_name == "promzona_plavni":
		PROMZONA_AAA.apply_to_terrain(
				root, level, base_y,
				func(x: float, z: float) -> float: return _height(map_name, x, z),
				func(x: float, z: float) -> float: return mesh_surface_height(map_name, x, z),
				func(x: float, z: float) -> float: return _road_factor(map_name, x, z),
				func(x: float, z: float, pad: float) -> bool: return _structure_clear_zone(map_name, x, z, pad))
	_add_smoke_plumes(root, map_name, base_y)
	flush_contact_shadows(root)
	var t_aaa := Time.get_ticks_msec() - t_ft
	t_ft = Time.get_ticks_msec()
	_geo_cache_end()
	var t_csave := Time.get_ticks_msec() - t_ft
	await _yield_step(yield_cb, 80.0,
			"FINALIZING TERRAIN…" if en else "ФІНАЛІЗАЦІЯ ЛАНДШАФТУ…")
	print("[LOAD_TIMING] FrontlineTerrain map=%s total=%dms hgrids=%dms chunks=%dms merge=%dms water_roads=%dms buildings=%dms landmarks=%dms props=%dms batch=%dms aaa=%dms cache_save=%dms" % [
		map_name, Time.get_ticks_msec() - t_ft_start, t_hgrids, t_chunks, t_merge, t_wr, t_bld, t_lm, t_props, t_batch, t_aaa, t_csave
	])
	print("[FrontlineTerrain] built async ", map_name, " (", outer_size, " m clipmap, reserved=",
			get_reserved_structures(root).size(), ")")


## Props that can be placed after the drone has been positioned on the ground.
static func build(level: Node3D, map_name: String, _base_y: float) -> void:
	if map_name == "" or level == null:
		return


# ===========================================================================
#  Height field
# ===========================================================================
static func height_at(map_name: String, x: float, z: float) -> float:
	if map_name == "airport":
		return 0.12
	return _height(map_name, x, z)


## Cached 128x128 baked height texture covering [-OUTER_HALF, +OUTER_HALF] for
## building plinth weathering (normalized [-16 m, +48 m] -> [0, 1] in FORMAT_R8
## so linear filtering works with zero extension requirements on iOS Metal).
static func height_map_tex(map_name: String) -> ImageTexture:
	if _height_tex_cache.has(map_name):
		return _height_tex_cache[map_name]
	const RES := 128
	var outer_size := _outer_size(map_name)
	var outer_half := _outer_half(map_name)
	var bytes := PackedByteArray()
	bytes.resize(RES * RES)
	for j in range(RES):
		var wz := -outer_half + outer_size * (float(j) + 0.5) / float(RES)
		for i in range(RES):
			var wx := -outer_half + outer_size * (float(i) + 0.5) / float(RES)
			var hn := clampf((mesh_surface_height(map_name, wx, wz) + 16.0) / 64.0, 0.0, 1.0)
			# Image.set_pixel(FORMAT_R8) truncates r * 255, so do the same here.
			bytes[j * RES + i] = int(clampf(hn * 255.0, 0.0, 255.0))
	var img := Image.create_from_data(RES, RES, false, Image.FORMAT_R8, bytes)
	var tex := ImageTexture.create_from_image(img)
	_height_tex_cache[map_name] = tex
	return tex


## Grid variants are keyed by everything that can change the height field.
static func _height_grid_key(map_name: String) -> String:
	return "%s|%d|%d" % [
		map_name,
		int(_is_tutorial_mode()),
		int(OS.has_environment("QA_NO_RELIEF")),
	]


## Precomputes whole-map height grids once per build.  Chunk generation and
## mesh_surface_height then read them instead of recomputing _height thousands
## of times, and the arrays are persisted with the rest of the terrain cache.
static func _ensure_height_grids(map_name: String) -> Dictionary:
	if map_name == "" or map_name == "airport":
		return {}
	var gkey := _height_grid_key(map_name)
	if _height_grid_cache.has(gkey):
		return _height_grid_cache[gkey]
	var cached: Dictionary = _geo_get("hgrids")
	if cached.has("outer") and cached.has("inner") \
			and cached["outer"] is PackedFloat32Array \
			and cached["inner"] is PackedFloat32Array:
		_height_grid_cache[gkey] = cached
		return cached
	var outer_size := _outer_size(map_name)
	var outer_half := _outer_half(map_name)
	var outer_cells := 32 if map_name == "promzona_plavni" else maxi(16, OUTER_CELLS / 2)
	var outer_n := OUTER_CHUNKS * outer_cells + 1
	var outer_step := outer_size / float(outer_n - 1)
	var outer_stride := outer_n + 2
	var outer_arr := PackedFloat32Array()
	outer_arr.resize(outer_stride * outer_stride)
	for gz in range(outer_stride):
		for gx in range(outer_stride):
			var wx := -outer_half + (float(gx) - 1.0) * outer_step
			var wz := -outer_half + (float(gz) - 1.0) * outer_step
			outer_arr[gz * outer_stride + gx] = _height(map_name, wx, wz)
	var inner_size := _inner_size(map_name)
	var inner_half := inner_size * 0.5
	var inner_chunks := 4 if map_name == "promzona_plavni" else INNER_CHUNKS
	var inner_n := inner_chunks * INNER_CELLS + 1
	var inner_step := inner_size / float(inner_n - 1)
	var inner_stride := inner_n + 2
	var inner_arr := PackedFloat32Array()
	inner_arr.resize(inner_stride * inner_stride)
	for gz in range(inner_stride):
		for gx in range(inner_stride):
			var wx := -inner_half + (float(gx) - 1.0) * inner_step
			var wz := -inner_half + (float(gz) - 1.0) * inner_step
			inner_arr[gz * inner_stride + gx] = _height(map_name, wx, wz)
	var grids := {
		"outer_half": outer_half, "outer_n": outer_n,
		"outer_step": outer_step, "outer_stride": outer_stride, "outer": outer_arr,
		"inner_half": inner_half, "inner_n": inner_n,
		"inner_step": inner_step, "inner_stride": inner_stride, "inner": inner_arr,
	}
	_geo_put("hgrids", grids)
	_height_grid_cache[gkey] = grids
	return grids


## Height of the *rendered* terrain surface, not the analytic noise field.
## The clipmap only evaluates _height at 2 m (inner) / 8 m (outer) grid
## vertices and linearly interpolates between them.  On the outer ring the
## polygon can be several metres below the analytic value, which buried the
## decorative ring of farmhouses (only their chimneys poked out of the hill).
## This reproduces the exact triangle split used by _build_chunk.
static func mesh_surface_height(map_name: String, x: float, z: float) -> float:
	if map_name == "airport":
		return 0.12
	var hgrids: Dictionary = _height_grid_cache.get(_height_grid_key(map_name), {})
	if not hgrids.is_empty():
		var ih := float(hgrids["inner_half"])
		if absf(x) <= ih and absf(z) <= ih:
			var istep := float(hgrids["inner_step"])
			var in_n := int(hgrids["inner_n"])
			var istr := int(hgrids["inner_stride"])
			var iarr: PackedFloat32Array = hgrids["inner"]
			var ix := clampi(int(floor((x + ih) / istep)), 0, in_n - 2)
			var iz := clampi(int(floor((z + ih) / istep)), 0, in_n - 2)
			var ix0 := -ih + float(ix) * istep
			var iz0 := -ih + float(iz) * istep
			var iu := clampf((x - ix0) / istep, 0.0, 1.0)
			var iv := clampf((z - iz0) / istep, 0.0, 1.0)
			var ii00 := (iz + 1) * istr + (ix + 1)
			var ih00 := iarr[ii00]
			var ih10 := iarr[ii00 + 1]
			var ih01 := iarr[ii00 + istr]
			var ih11 := iarr[ii00 + istr + 1]
			if iu + iv <= 1.0:
				return ih00 + iu * (ih10 - ih00) + iv * (ih01 - ih00)
			return ih11 + (1.0 - iu) * (ih01 - ih11) + (1.0 - iv) * (ih10 - ih11)
		var oh := float(hgrids["outer_half"])
		if absf(x) <= oh and absf(z) <= oh:
			var ostep := float(hgrids["outer_step"])
			var on_n := int(hgrids["outer_n"])
			var ostr := int(hgrids["outer_stride"])
			var oarr: PackedFloat32Array = hgrids["outer"]
			var ox := clampi(int(floor((x + oh) / ostep)), 0, on_n - 2)
			var oz := clampi(int(floor((z + oh) / ostep)), 0, on_n - 2)
			var ox0 := -oh + float(ox) * ostep
			var oz0 := -oh + float(oz) * ostep
			var ou := clampf((x - ox0) / ostep, 0.0, 1.0)
			var ov := clampf((z - oz0) / ostep, 0.0, 1.0)
			var oi00 := (oz + 1) * ostr + (ox + 1)
			var oh00 := oarr[oi00]
			var oh10 := oarr[oi00 + 1]
			var oh01 := oarr[oi00 + ostr]
			var oh11 := oarr[oi00 + ostr + 1]
			if ou + ov <= 1.0:
				return oh00 + ou * (oh10 - oh00) + ov * (oh01 - oh00)
			return oh11 + (1.0 - ou) * (oh01 - oh11) + (1.0 - ov) * (oh10 - oh11)
	var outer_size := _outer_size(map_name)
	var inner_size := _inner_size(map_name)
	var inner_chunks := 4 if map_name == "promzona_plavni" else INNER_CHUNKS
	var outer_cells := 32 if map_name == "promzona_plavni" \
			else maxi(16, OUTER_CELLS / 2)
	var step := outer_size / float(OUTER_CHUNKS * outer_cells)
	if absf(x) <= inner_size * 0.5 and absf(z) <= inner_size * 0.5:
		step = inner_size / float(inner_chunks * INNER_CELLS)
	var x0 := floorf(x / step) * step
	var z0 := floorf(z / step) * step
	var h00 := _height(map_name, x0, z0)
	var h10 := _height(map_name, x0 + step, z0)
	var h01 := _height(map_name, x0, z0 + step)
	var h11 := _height(map_name, x0 + step, z0 + step)
	var u := clampf((x - x0) / step, 0.0, 1.0)
	var v := clampf((z - z0) / step, 0.0, 1.0)
	# _build_chunk splits the quad as (a,b,c) + (b,d,c): the diagonal runs
	# from (x0+step, z0) to (x0, z0+step), i.e. u + v = 1.
	if u + v <= 1.0:
		return h00 + u * (h10 - h00) + v * (h01 - h00)
	return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


## Highest rendered-surface sample under a rotated rectangular footprint.
## Placing a building at this height guarantees it is never buried by the
## coarse outer terrain mesh; the foundation skirt hides the downhill gap.
static func footprint_surface_height(map_name: String, p: Vector2,
		w: float, d: float, yaw: float) -> float:
	var basis := Basis(Vector3.UP, yaw)
	var h := mesh_surface_height(map_name, p.x, p.y)
	for sx in [-0.5, 0.0, 0.5]:
		for sz in [-0.5, 0.0, 0.5]:
			if sx == 0.0 and sz == 0.0:
				continue
			var off := basis * Vector3(w * sx, 0.0, d * sz)
			h = maxf(h, mesh_surface_height(map_name, p.x + off.x, p.y + off.z))
	return h


## Lowest rendered-surface sample under a rotated rectangular footprint.
## Ensures open-legged structures and skirtless props seat every corner firmly.
static func footprint_min_height(map_name: String, p: Vector2,
		w: float, d: float, yaw: float) -> float:
	var basis := Basis(Vector3.UP, yaw)
	var h := mesh_surface_height(map_name, p.x, p.y)
	for sx in [-0.5, 0.0, 0.5]:
		for sz in [-0.5, 0.0, 0.5]:
			if sx == 0.0 and sz == 0.0:
				continue
			var off := basis * Vector3(w * sx, 0.0, d * sz)
			h = minf(h, mesh_surface_height(map_name, p.x + off.x, p.y + off.z))
	return h


static func _node_world_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var has_box := false
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root as MeshInstance3D)
	meshes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for mi in meshes:
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var world_bb := mi.global_transform * mi.get_aabb()
		if not has_box:
			box = world_bb
			has_box = true
		else:
			box = box.merge(world_bb)
	return box


static func ground_node_to_terrain(node: Node3D, map_name: String, sink: float = 0.16) -> void:
	if node == null:
		return
	if node.is_inside_tree():
		node.force_update_transform()
	var bb := _node_world_aabb(node)
	if bb.size.y < 0.05:
		return
	var cen := bb.get_center()
	var min_y := footprint_min_height(map_name, Vector2(cen.x, cen.z),
			clampf(bb.size.x, 0.5, 28.0), clampf(bb.size.z, 0.5, 28.0), node.rotation.y)
	node.position.y += (min_y - sink) - bb.position.y
	if node.is_inside_tree():
		node.force_update_transform()


static func water_level(map_name: String) -> float:
	match map_name:
		"village":
			return -1.8
		"wetlands":
			return -1.2
		"promzona_plavni":
			return -1.2
	return -999.0


static func _cached_base_height(key: String, map_name: String, x: float, z: float) -> float:
	if _hall_pad_cache.has(key):
		return float(_hall_pad_cache[key])
	var v := _base_height(map_name, x, z)
	_hall_pad_cache[key] = v
	return v


static func _height(map_name: String, x: float, z: float) -> float:
	if map_name == "airport":
		return 0.12
	var h := _base_height(map_name, x, z)
	h += _relief_offset(map_name, x, z)
	h += _trench_offset(map_name, x, z)
	h += _crater_offset(map_name, x, z)
	# Level a pad under each authored hall so the floor slab does not float or
	# sink into the rolling terrain.
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if not site.is_empty():
		var c: Vector2 = site["center"]
		var half: Vector2 = site["half"]
		var dx := maxf(absf(x - c.x) - half.x, 0.0)
		var dz := maxf(absf(z - c.y) - half.y, 0.0)
		if dx < 10.0 and dz < 10.0:
			var pad := _cached_base_height("hall|" + map_name, map_name, c.x, c.y)
			var d := sqrt(dx * dx + dz * dz)
			h = lerpf(h, pad, 1.0 - smoothstep(0.0, 10.0, d))
	# Handcrafted industrial valley: flat pads inside ±162 m so authored GLBs sit level.
	if map_name == "industrial":
		h = _flatten_pad(h, x, z, Vector2(-105.0, -98.0), Vector2(56.0, 40.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(-48.0, -142.0), Vector2(16.0, 16.0), 1.6)
		if absf(z + 15.0) < 11.0 and absf(x) < 105.0:
			h = lerpf(h, 1.2, 1.0 - smoothstep(7.0, 11.0, absf(z + 15.0)))
	elif map_name == "village":
		h = _flatten_pad(h, x, z, Vector2(54.0, -96.0),
				Vector2(34.0, 26.0), 1.0)
	elif map_name == "steppe":
		if absf(x - 36.0) < 48.0 and absf(z - 128.0) < 38.0:
			h = _flatten_pad(h, x, z, Vector2(36.0, 128.0),
					Vector2(36.0, 26.0), _cached_base_height("steppe_pad", map_name, 36.0, 128.0))
	elif map_name == "wetlands":
		h = _flatten_pad(h, x, z, Vector2(-56.0, -118.0),
				Vector2(26.0, 20.0), -1.0)
	elif map_name == "promzona_plavni":
		h = _flatten_pad(h, x, z, Vector2(-105.0, -245.0),
				Vector2(56.0, 40.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(52.0, -180.0),
				Vector2(68.0, 42.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(-48.0, -285.0),
				Vector2(28.0, 20.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(-157.0, -302.0),
				Vector2(38.0, 24.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(-90.0, -293.0),
				Vector2(12.0, 12.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(-68.0, -273.0),
				Vector2(20.0, 20.0), 1.6)
		h = _flatten_pad(h, x, z, Vector2(42.0, 165.0),
				Vector2(62.0, 42.0), 0.4)
		h = _flatten_pad(h, x, z, Vector2(-56.0, 145.0),
				Vector2(26.0, 20.0), -0.8)
		var pdx := x
		var pdz := z - 275.0
		if absf(pdx) < 58.0 and absf(pdz) < 58.0:
			var plateau_d := sqrt(pdx * pdx + pdz * pdz)
			h = lerpf(h, 0.8, 1.0 - smoothstep(40.0, 58.0, plateau_d))
		# Flat, dry training strip for FlightSchool / CombatTraining.
		if absf(x + 225.0) < 40.0 and z > -178.0 and z < 238.0:
			var strip_x := 1.0 - smoothstep(26.0, 40.0, absf(x + 225.0))
			var strip_z := smoothstep(-178.0, -165.0, z) \
					* (1.0 - smoothstep(225.0, 238.0, z))
			h = lerpf(h, 1.2, strip_x * strip_z)
	if _is_tutorial_mode() and map_name != "promzona_plavni":
		var wl_tut := water_level(map_name)
		var tut_dx := maxf(absf(x + 48.0) - 10.0, 0.0)
		var tut_dz := 0.0
		if z < -58.0:
			tut_dz = -58.0 - z
		elif z > 152.0:
			tut_dz = z - 152.0
		var tut_d := sqrt(tut_dx * tut_dx + tut_dz * tut_dz)
		if tut_d < 14.0:
			var blend := 1.0 - smoothstep(0.0, 14.0, tut_d)
			var clean_h := _base_height(map_name, x, z) + _relief_offset(map_name, x, z) * 0.25
			if wl_tut > -100.0:
				clean_h = maxf(clean_h, wl_tut + 0.95)
			h = lerpf(h, clean_h, blend)
		if absf(x + 48.0) < 22.0 and absf(z + 38.0) < 32.0:
			var pad_lvl := _cached_base_height("tut|" + map_name, map_name, -48.0, -38.0)
			if wl_tut > -100.0:
				pad_lvl = maxf(pad_lvl, wl_tut + 1.0)
			h = _flatten_pad(h, x, z, Vector2(-48.0, -38.0), Vector2(10.0, 20.0), pad_lvl)
	return h


static func _flatten_pad(h: float, x: float, z: float, c: Vector2,
		half: Vector2, level: float) -> float:
	var dx := absf(x - c.x) - half.x
	if dx >= 12.0:
		return h
	var dz := absf(z - c.y) - half.y
	if dz >= 12.0:
		return h
	if dx < 0.0:
		dx = 0.0
	if dz < 0.0:
		dz = 0.0
	var d := sqrt(dx * dx + dz * dz)
	return lerpf(h, level, 1.0 - smoothstep(0.0, 12.0, d))


## Rolling mounds and shallow gullies on top of the base field so the maps are
## not billiard tables.  Faded out near the spawn area (origin) and in water
## so launch pads, rivers and swamps keep their authored shape.
static func _relief_offset(map_name: String, x: float, z: float) -> float:
	var amp := 2.0
	match map_name:
		"village":
			amp = 3.2
		"industrial":
			amp = 2.2
		"wetlands":
			amp = 0.0
		"promzona_plavni":
			amp = 1.0
		_:
			amp = 2.4
	if _qa_no_relief_cached < 0:
		_qa_no_relief_cached = 1 if OS.has_environment("QA_NO_RELIEF") else 0
	if amp <= 0.0 or _qa_no_relief_cached == 1:
		return 0.0
	# Two plain noise taps: the grass carpet samples the height field thousands
	# of times per rebuild, and a 5-octave version caused 50-100 ms spikes.
	var mounds := _noise2(x * 0.012 + 31.0, z * 0.012 - 17.0)
	var ridges := _noise2(x * 0.03 - 9.0, z * 0.03 + 5.0)
	if map_name == "promzona_plavni":
		var canal_z := 10.0 + 12.0 * sin(x * 0.012)
		var canal_fade := smoothstep(26.0, 70.0, absf(z - canal_z))
		var strip_fade := 1.0 - smoothstep(26.0, 44.0, absf(x + 225.0))
		var marsh_scale := 0.55 if z > 35.0 else 0.95
		return (mounds * marsh_scale + ridges * marsh_scale * 0.30) \
				* canal_fade * (1.0 - strip_fade * 0.92)
	var d2 := x * x + z * z
	if d2 < 900.0:
		return 0.0
	var spawn_fade := smoothstep(30.0, 110.0, sqrt(d2))
	return (mounds * amp + ridges * amp * 0.35) * spawn_fade


static func _base_height(map_name: String, x: float, z: float) -> float:
	if map_name == "airport":
		return 0.12
	if map_name == "promzona_plavni":
		return _promzona_plavni_base(x, z)
	match map_name:
		"village":
			var h := 1.2 + _fbm(x * 0.005, z * 0.005, 3) * 3.6
			var rq := absf(x + 140.0 - 18.0 * sin(z * 0.011)) / 22.0
			h -= 7.2 * exp(-(rq * rq))
			return h
		"industrial":
			var h := 0.8 + _fbm(x * 0.006, z * 0.006, 2) * 1.6
			var ax := (x + 145.0) / 55.0; var az := (z + 90.0) / 48.0
			h += 13.0 * exp(-(ax * ax) - (az * az))
			var bx := (x - 155.0) / 52.0; var bz := (z - 125.0) / 52.0
			h += 10.0 * exp(-(bx * bx) - (bz * bz))
			var cx := (x + 45.0) / 40.0; var cz := (z + 150.0) / 30.0
			h += 9.0 * exp(-(cx * cx) - (cz * cz))
			var dx := (x + 160.0) / 34.0; var dz := (z - 25.0) / 50.0
			h += 7.0 * exp(-(dx * dx) - (dz * dz))
			var ex := (x - 160.0) / 38.0; var ez := (z + 45.0) / 36.0
			h += 6.0 * exp(-(ex * ex) - (ez * ez))
			# Handcrafted river valley along the northern edge inside ±192 m.
			var river_z := -170.0 + 10.0 * sin(x * 0.015)
			var rz := (z - river_z) / 18.0
			h -= 5.8 * exp(-(rz * rz))
			return h
		"wetlands":
			var h := -0.4 + _fbm(x * 0.007, z * 0.007, 3) * 2.0
			for i in range(3):
				var cz := -135.0 + float(i) * 95.0 + 20.0 * sin(x * 0.009 + float(i) * 1.7)
				var wq := (z - cz) / 15.0
				h -= 2.6 * exp(-(wq * wq))
			# Keep the southern launch approach dry.
			h += 2.2 * smoothstep(105.0, 165.0, z)
			return h
		_:
			# steppe
			var h := 1.4 + _fbm(x * 0.004, z * 0.004, 3) * 7.0
			h += _fbm(x * 0.02, z * 0.02, 2) * 0.8
			var sz := (z + 115.0) / 68.0
			h += 11.0 * exp(-(sz * sz)) * (0.7 + 0.3 * _noise2(x * 0.008, 0.0))
			var sx := (x - 85.0) / 55.0
			var sz2 := (z - 35.0) / 120.0
			h -= 3.5 * exp(-(sx * sx)) * exp(-(sz2 * sz2))
			return h


static func _promzona_north_h(x: float, z: float) -> float:
	var north_h := 1.0 + _fbm(x * 0.006, z * 0.006, 3) * 1.6
	north_h = _flatten_pad(north_h, x, z, Vector2(-105.0, -245.0), Vector2(56.0, 40.0), 1.6)
	north_h = _flatten_pad(north_h, x, z, Vector2(52.0, -180.0), Vector2(68.0, 42.0), 1.6)
	north_h = _flatten_pad(north_h, x, z, Vector2(-48.0, -285.0), Vector2(28.0, 20.0), 1.6)
	north_h = _flatten_pad(north_h, x, z, Vector2(-157.0, -302.0), Vector2(38.0, 24.0), 1.6)
	north_h = _flatten_pad(north_h, x, z, Vector2(-90.0, -293.0), Vector2(12.0, 12.0), 1.6)
	north_h = _flatten_pad(north_h, x, z, Vector2(-68.0, -273.0), Vector2(20.0, 20.0), 1.6)
	return north_h


static func _promzona_south_h(x: float, z: float) -> float:
	var south_h := -0.35 + _fbm(x * 0.007, z * 0.007, 3) * 1.8
	for i in range(4):
		var cz := 95.0 + float(i) * 52.0 + 16.0 * sin(x * 0.011 + float(i) * 1.9)
		var cq := (z - cz) / 13.0
		south_h -= 2.5 * exp(-(cq * cq))
	# Western barge pool: a broad, permanently wet pocket at (-155, 110).
	var px := (x + 155.0) / 42.0
	var pz := (z - 110.0) / 18.0
	south_h -= 3.0 * exp(-(px * px) - (pz * pz))
	for i in range(3):
		var dike_x := -110.0 + float(i) * 110.0
		if is_equal_approx(dike_x, 0.0) and (z < 210.0 or z > 340.0):
			continue
		var dq := (x - dike_x) / 6.0
		south_h += 1.35 * exp(-(dq * dq))
	south_h = _flatten_pad(south_h, x, z, Vector2(42.0, 165.0), Vector2(30.0, 22.0), 0.4)
	south_h = _flatten_pad(south_h, x, z, Vector2(-56.0, 145.0), Vector2(26.0, 20.0), -0.8)
	var pdx := x
	var pdz := z - 275.0
	if absf(pdx) < 58.0 and absf(pdz) < 58.0:
		var plateau_d := sqrt(pdx * pdx + pdz * pdz)
		south_h = lerpf(south_h, 0.8, 1.0 - smoothstep(40.0, 58.0, plateau_d))
	return south_h


## Merged 768 m Promzona/Plavni battlefield.  North of the canal is the
## industrial yard; south of it is the marsh.  The two biomes blend through
## the canal band so there is no hard seam in the height field.
static func _promzona_plavni_base(x: float, z: float) -> float:
	var canal_z := 10.0 + 12.0 * sin(x * 0.012)
	var h := 0.0
	if z <= -10.0:
		h = _promzona_north_h(x, z)
	elif z >= 35.0:
		h = _promzona_south_h(x, z)
	else:
		h = lerpf(_promzona_north_h(x, z), _promzona_south_h(x, z),
				smoothstep(-10.0, 35.0, z))
	# Central canal across the full X range.
	var czq := (z - canal_z) / 16.0
	h -= 4.4 * exp(-(czq * czq))
	# Dry bridge approach causeways rising to the abutments at ±110 m.
	for bx in [-110.0, 110.0]:
		var dx := absf(x - bx)
		if dx >= 25.0:
			continue
		var dz := absf(z - canal_z)
		if dz <= 14.0 or dz >= 110.0:
			continue
		var strip_x := 1.0 - smoothstep(11.0, 25.0, dx)
		var approach := smoothstep(14.0, 34.0, dz)
		var near_canal := 1.0 - smoothstep(70.0, 110.0, dz)
		h = lerpf(h, 1.0, strip_x * approach * near_canal)
	return h


# --------------------------------------------------------------------- noise
static func _hash2(ix: int, iz: int) -> float:
	var h: int = ix * 374761393 + iz * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0x7FFFFFFF) / 2147483647.0


static func _noise2(x: float, z: float) -> float:
	var x0 := int(floor(x))
	var z0 := int(floor(z))
	var fx := x - float(x0)
	var fz := z - float(z0)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(x0, z0)
	var b := _hash2(x0 + 1, z0)
	var c := _hash2(x0, z0 + 1)
	var d := _hash2(x0 + 1, z0 + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz) * 2.0 - 1.0


static func _fbm(x: float, z: float, octaves: int) -> float:
	var amp := 1.0
	var freq := 1.0
	var total := 0.0
	var norm := 0.0
	for i in range(octaves):
		total += _noise2(x * freq, z * freq) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.03
	return total / maxf(norm, 0.001)


# ------------------------------------------------------------------- trenches
static func _trenches(map_name: String) -> Array:
	if _trench_cache.has(map_name):
		return _trench_cache[map_name]
	var lines: Array = []
	match map_name:
		"steppe":
			lines.append(PackedVector2Array([
				Vector2(-165, -35), Vector2(-115, -58), Vector2(-65, -34),
				Vector2(-15, -56), Vector2(35, -32), Vector2(85, -54),
				Vector2(130, -30), Vector2(165, -46)]))
			lines.append(PackedVector2Array([
				Vector2(-155, -138), Vector2(-95, -118), Vector2(-30, -142),
				Vector2(35, -116), Vector2(95, -138), Vector2(155, -112)]))
			lines.append(PackedVector2Array([
				Vector2(-90, -56), Vector2(-80, 10), Vector2(-52, 72)]))
			lines.append(PackedVector2Array([
				Vector2(110, -52), Vector2(105, 16), Vector2(132, 72)]))
		"village":
			lines.append(PackedVector2Array([
				Vector2(-108, -62), Vector2(-82, -70), Vector2(-55, -48),
				Vector2(8, -72), Vector2(70, -48), Vector2(125, -74), Vector2(165, -54)]))
			lines.append(PackedVector2Array([
				Vector2(-145, -132), Vector2(-70, -114), Vector2(16, -136),
				Vector2(90, -112), Vector2(155, -132)]))
			lines.append(PackedVector2Array([
				Vector2(-34, 24), Vector2(-26, -34), Vector2(-58, -88)]))
		"industrial":
			lines.append(PackedVector2Array([
				Vector2(-165, -132), Vector2(-115, -116), Vector2(-60, -136),
				Vector2(8, -114), Vector2(70, -134), Vector2(125, -114), Vector2(165, -128)]))
			lines.append(PackedVector2Array([
				Vector2(-48, -124), Vector2(-32, -52), Vector2(-72, 18)]))
			lines.append(PackedVector2Array([
				Vector2(115, -124), Vector2(130, -60), Vector2(110, 8)]))
		"wetlands":
			lines.append(PackedVector2Array([
				Vector2(-165, 32), Vector2(-105, 10), Vector2(-52, 34),
				Vector2(16, 8), Vector2(82, 32), Vector2(132, 8), Vector2(165, 24)]))
			lines.append(PackedVector2Array([
				Vector2(-152, -108), Vector2(-76, -86), Vector2(0, -112),
				Vector2(78, -84), Vector2(152, -106)]))
		"promzona_plavni":
			pass
		_:
			lines.append(PackedVector2Array([
				Vector2(-162, -36), Vector2(-80, -36), Vector2(0, -36), Vector2(96, -36)]))
	_trench_cache[map_name] = lines
	return lines


static func _trench_bounds(map_name: String) -> Array:
	if _trench_bounds_cache.has(map_name):
		return _trench_bounds_cache[map_name]
	var min_x := 1e9
	var max_x := -1e9
	var min_z := 1e9
	var max_z := -1e9
	for line in _trenches(map_name):
		var pl: PackedVector2Array = line
		for pt in pl:
			min_x = minf(min_x, pt.x)
			max_x = maxf(max_x, pt.x)
			min_z = minf(min_z, pt.y)
			max_z = maxf(max_z, pt.y)
	var bounds := [min_x - 6.0, max_x + 6.0, min_z - 6.0, max_z + 6.0]
	_trench_bounds_cache[map_name] = bounds
	return bounds


static func _trench_offset(map_name: String, x: float, z: float) -> float:
	var tb := _trench_bounds(map_name)
	if x < float(tb[0]) or x > float(tb[1]) or z < float(tb[2]) or z > float(tb[3]):
		return 0.0
	var p := Vector2(x, z)
	var cut := 0.0
	var wall := 0.0
	for line in _trenches(map_name):
		var pl: PackedVector2Array = line
		for i in range(pl.size() - 1):
			var a := pl[i]
			var b := pl[i + 1]
			# Cheap bounding-box reject before the segment maths.
			if x < minf(a.x, b.x) - 6.0 or x > maxf(a.x, b.x) + 6.0:
				continue
			if z < minf(a.y, b.y) - 6.0 or z > maxf(a.y, b.y) + 6.0:
				continue
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			var d := p.distance_to(a + ab * t)
			if d < 2.4:
				var k := 1.0 - d / 2.4
				cut = minf(cut, -1.9 * k * k * (3.0 - 2.0 * k))
			if d < 5.2:
				var wq := (d - 3.2) / 0.9
				wall = maxf(wall, exp(-(wq * wq)) * 0.85)
	return cut + wall


# -------------------------------------------------------------------- craters
static func _craters(map_name: String) -> Array:
	if _crater_cache.has(map_name):
		return _crater_cache[map_name]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) * 31 + 7
	var list: Array = []
	var count := 22 if map_name != "wetlands" else 14
	for i in range(count):
		var px := rng.randf_range(-168.0, 168.0)
		var pz := rng.randf_range(-168.0, 168.0)
		# Keep the launch pad clear.
		if Vector2(px, pz).distance_to(Vector2(0, 128)) < 32.0:
			continue
		list.append({
			"pos": Vector2(px, pz),
			"r": rng.randf_range(2.2, 7.5),
			"d": rng.randf_range(0.7, 2.1),
		})
	_crater_cache[map_name] = list
	return list


static func _crater_bounds(map_name: String) -> Array:
	if _crater_bounds_cache.has(map_name):
		return _crater_bounds_cache[map_name]
	var list := _craters(map_name)
	if list.is_empty():
		var empty_b := [1.0, -1.0, 1.0, -1.0]
		_crater_bounds_cache[map_name] = empty_b
		return empty_b
	var min_x := 1e9
	var max_x := -1e9
	var min_z := 1e9
	var max_z := -1e9
	for c in list:
		var pos: Vector2 = c["pos"]
		var m := float(c["r"]) * 1.6
		min_x = minf(min_x, pos.x - m)
		max_x = maxf(max_x, pos.x + m)
		min_z = minf(min_z, pos.y - m)
		max_z = maxf(max_z, pos.y + m)
	var bounds := [min_x, max_x, min_z, max_z]
	_crater_bounds_cache[map_name] = bounds
	return bounds


static func _crater_offset(map_name: String, x: float, z: float) -> float:
	var cb := _crater_bounds(map_name)
	if x < float(cb[0]) or x > float(cb[1]) or z < float(cb[2]) or z > float(cb[3]):
		return 0.0
	var h := 0.0
	for c in _craters(map_name):
		var pos: Vector2 = c["pos"]
		var r: float = c["r"]
		var dx := x - pos.x
		var dz := z - pos.y
		var m := r * 1.6
		if absf(dx) > m or absf(dz) > m:
			continue
		if _is_tutorial_corridor(pos.x, pos.y):
			continue
		var d2 := dx * dx + dz * dz
		var r_outer := r * 1.55
		if d2 >= r_outer * r_outer:
			continue
		var d := sqrt(d2)
		if d < r:
			var t := 1.0 - d / r
			h -= float(c["d"]) * t * t
		else:
			h += float(c["d"]) * 0.22 * sin((d - r) / (r * 0.55) * PI)
	return h


# ===========================================================================
#  Ground mesh + collision
# ===========================================================================
static func _has_merged_cache(cache_key: String) -> bool:
	if cache_key.is_empty():
		return false
	var cached: Dictionary = _geo_get(cache_key)
	return cached.has("verts") and cached["verts"] is PackedVector3Array \
			and cached.has("normals") and cached["normals"] is PackedVector3Array \
			and cached.has("uvs") and cached["uvs"] is PackedVector2Array \
			and cached.has("colors") and cached["colors"] is PackedColorArray \
			and cached.has("indices") and cached["indices"] is PackedInt32Array


static func _build_chunk(root: Node3D, map_name: String, ox: float, oz: float,
		size: float, cells: int, mat: Material, create_visual: bool = true,
		include_visual_data: bool = true) -> Variant:
	var step := size / float(cells)
	var stride := cells + 3
	var key := "chunk|%.3f|%.3f|%.3f|%d" % [ox, oz, size, cells]
	var cached: Dictionary = _geo_get(key)
	var has_cached := cached.has("verts") and cached["verts"] is PackedVector3Array \
			and cached["normals"] is PackedVector3Array \
			and cached["uvs"] is PackedVector2Array \
			and cached["colors"] is PackedColorArray \
			and cached["indices"] is PackedInt32Array \
			and cached["faces"] is PackedVector3Array
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	if has_cached:
		verts = cached["verts"]
		normals = cached["normals"]
		uvs = cached["uvs"]
		colors = cached["colors"]
		indices = cached["indices"]
		faces = cached["faces"]
	else:
		var hs := PackedFloat32Array()
		hs.resize(stride * stride)
		var hs_filled := false
		var hgrids: Dictionary = _height_grid_cache.get(_height_grid_key(map_name), {})
		if not hgrids.is_empty():
			var grid_arr := PackedFloat32Array()
			var grid_half := 0.0
			var grid_n := 0
			var grid_stride := 0
			if is_equal_approx(step, float(hgrids["outer_step"])):
				grid_arr = hgrids["outer"]
				grid_half = float(hgrids["outer_half"])
				grid_n = int(hgrids["outer_n"])
				grid_stride = int(hgrids["outer_stride"])
			elif is_equal_approx(step, float(hgrids["inner_step"])):
				grid_arr = hgrids["inner"]
				grid_half = float(hgrids["inner_half"])
				grid_n = int(hgrids["inner_n"])
				grid_stride = int(hgrids["inner_stride"])
			if grid_n > 0:
				var base_gx := roundi((ox + grid_half) / step)
				var base_gz := roundi((oz + grid_half) / step)
				if base_gx >= 0 and base_gz >= 0 \
						and base_gx + cells < grid_n and base_gz + cells < grid_n:
					for gz in range(stride):
						var src_row := (base_gz + gz) * grid_stride + base_gx
						var dst_row := gz * stride
						for gx in range(stride):
							hs[dst_row + gx] = grid_arr[src_row + gx]
					hs_filled = true
		if not hs_filled:
			for gz in range(stride):
				for gx in range(stride):
					var wx := ox + (float(gx) - 1.0) * step
					var wz := oz + (float(gz) - 1.0) * step
					hs[gz * stride + gx] = _height(map_name, wx, wz)

		var vert_count := (cells + 1) * (cells + 1)
		verts.resize(vert_count)
		normals.resize(vert_count)
		uvs.resize(vert_count)
		colors.resize(vert_count)

		var wl := water_level(map_name)
		var hall_site: Dictionary = HALL_SITES.get(map_name, {})
		var struct_circles: Array = STRUCT_AO_CIRCLES.get(map_name, [])
		for j in range(cells + 1):
			for i in range(cells + 1):
				var vi := j * (cells + 1) + i
				var h := hs[(j + 1) * stride + (i + 1)]
				var wx := ox + float(i) * step
				var wz := oz + float(j) * step
				verts[vi] = Vector3(float(i) * step, h, float(j) * step)

				var hL := hs[(j + 1) * stride + i]
				var hR := hs[(j + 1) * stride + (i + 2)]
				var hD := hs[j * stride + (i + 1)]
				var hU := hs[(j + 2) * stride + (i + 1)]
				var dx := hR - hL
				var dz := hU - hD
				var n := Vector3(-dx, 2.0 * step, -dz).normalized()
				normals[vi] = n

				uvs[vi] = Vector2(wx, wz) * 0.08
				# Vertex colour is a per-vertex mask consumed by terrain_pbr shaders:
				# R = broad 22 m patches, G = 3 m grain, B = local slope,
				# A = baked static AO (trenches, craters, roadside ditches, banks & curvature).
				var slope := clampf((1.0 - n.y) * 2.6, 0.0, 1.0)
				var patch := _noise2(wx * 0.045 + 11.0, wz * 0.045 - 7.0) * 0.5 + 0.5
				var grain := _noise2(wx * 0.33, wz * 0.33) * 0.5 + 0.5
				var h_avg := (hL + hR + hD + hU) * 0.25
				var concav := clampf((h_avg - h) / maxf(step * 0.45, 0.4), -1.0, 1.0)
				var tr_off := _trench_offset(map_name, wx, wz)
				var cr_off := _crater_offset(map_name, wx, wz)
				var rf := _road_factor(map_name, wx, wz)
				var trench_ao := clampf(-tr_off / 2.2, 0.0, 1.0) * 0.10
				var crater_ao := clampf(-cr_off / 1.9, 0.0, 1.0) * 0.09
				var verge_ao := 0.0 if map_name == "promzona_plavni" else clampf(rf * (1.0 - rf * 0.65) * 2.1, 0.0, 1.0) * 0.04
				var bank_ao := clampf((wl + 1.2 - h) / 2.4, 0.0, 1.0) * 0.07 if (wl > -50.0 and h < wl + 1.2) else 0.0
				var concav_ao := clampf(concav, 0.0, 1.0) * 0.06
				var struct_ao := _structure_footprint_ao(hall_site, struct_circles, wx, wz)
				var ridge_lift := clampf(-concav, 0.0, 1.0) * 0.03 + clampf(tr_off, 0.0, 0.85) * 0.02
				var ao := clampf(0.96 - trench_ao - crater_ao - verge_ao - bank_ao - concav_ao - struct_ao + ridge_lift, 0.85, 1.0)
				colors[vi] = Color(patch, grain, slope, ao)

		indices.resize(cells * cells * 6)
		var k := 0
		for j in range(cells):
			for i in range(cells):
				var a := j * (cells + 1) + i
				var b := a + 1
				var c := a + (cells + 1)
				var d := c + 1
				indices[k] = a
				indices[k + 1] = b
				indices[k + 2] = c
				indices[k + 3] = b
				indices[k + 4] = d
				indices[k + 5] = c
				k += 6

		faces.resize(indices.size())
		for i in range(indices.size()):
			faces[i] = verts[indices[i]]
		_geo_put(key, {
			"verts": verts, "normals": normals, "uvs": uvs,
			"colors": colors, "indices": indices, "faces": faces,
		})

	var body := StaticBody3D.new()
	body.position = Vector3(ox, 0.0, oz)
	body.collision_layer = 1
	body.collision_mask = 1
	body.add_to_group("terrain_collision")
	var mi: MeshInstance3D = null
	if create_visual:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		mi = MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(mi)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = false
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	if create_visual:
		return mi
	if not include_visual_data:
		return {}
	return {
		"offset": Vector3(ox, 0.0, oz),
		"verts": verts, "normals": normals, "uvs": uvs,
		"colors": colors, "indices": indices,
	}


## Merges the visual meshes of several terrain chunks into one draw call.
## Collision bodies stay per chunk, so physics culling is unchanged.
static func _merge_visual_chunks(root: Node3D, meshes: Array, mat: Material,
		cache_key: String = "") -> void:
	if not cache_key.is_empty() and _has_merged_cache(cache_key):
		var cached: Dictionary = _geo_get(cache_key)
		var c_arrays := []
		c_arrays.resize(Mesh.ARRAY_MAX)
		c_arrays[Mesh.ARRAY_VERTEX] = cached["verts"]
		c_arrays[Mesh.ARRAY_NORMAL] = cached["normals"]
		c_arrays[Mesh.ARRAY_TEX_UV] = cached["uvs"]
		c_arrays[Mesh.ARRAY_COLOR] = cached["colors"]
		c_arrays[Mesh.ARRAY_INDEX] = cached["indices"]
		var c_mesh := ArrayMesh.new()
		c_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c_arrays)
		c_mesh.surface_set_material(0, mat)
		var c_node := MeshInstance3D.new()
		c_node.name = "MergedTerrain"
		c_node.mesh = c_mesh
		c_node.material_override = mat
		c_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(c_node)
		return
	if meshes.size() < 2:
		return
	if meshes[0] is Dictionary:
		var total_v := 0
		var total_i := 0
		for item in meshes:
			if item is Dictionary and (item as Dictionary).has("verts"):
				total_v += ((item as Dictionary)["verts"] as PackedVector3Array).size()
				total_i += ((item as Dictionary)["indices"] as PackedInt32Array).size()
		if total_v == 0 or total_i == 0:
			return
		var mv := PackedVector3Array(); mv.resize(total_v)
		var mn := PackedVector3Array(); mn.resize(total_v)
		var mu := PackedVector2Array(); mu.resize(total_v)
		var mc := PackedColorArray(); mc.resize(total_v)
		var mi_idx := PackedInt32Array(); mi_idx.resize(total_i)
		var v_off := 0
		var i_off := 0
		for item in meshes:
			if not (item is Dictionary) or not (item as Dictionary).has("verts"):
				continue
			var d: Dictionary = item
			var off: Vector3 = d["offset"]
			var cv: PackedVector3Array = d["verts"]
			var cn: PackedVector3Array = d["normals"]
			var cu: PackedVector2Array = d["uvs"]
			var cc: PackedColorArray = d["colors"]
			var ci: PackedInt32Array = d["indices"]
			var vn := cv.size()
			for k in range(vn):
				mv[v_off + k] = cv[k] + off
				mn[v_off + k] = cn[k]
				mu[v_off + k] = cu[k]
				mc[v_off + k] = cc[k]
			var in_n := ci.size()
			for k in range(in_n):
				mi_idx[i_off + k] = v_off + ci[k]
			v_off += vn
			i_off += in_n
		if not cache_key.is_empty():
			_geo_put(cache_key, {
				"verts": mv, "normals": mn, "uvs": mu,
				"colors": mc, "indices": mi_idx,
			})
		var m_arrays := []
		m_arrays.resize(Mesh.ARRAY_MAX)
		m_arrays[Mesh.ARRAY_VERTEX] = mv
		m_arrays[Mesh.ARRAY_NORMAL] = mn
		m_arrays[Mesh.ARRAY_TEX_UV] = mu
		m_arrays[Mesh.ARRAY_COLOR] = mc
		m_arrays[Mesh.ARRAY_INDEX] = mi_idx
		var m_mesh := ArrayMesh.new()
		m_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m_arrays)
		m_mesh.surface_set_material(0, mat)
		var m_node := MeshInstance3D.new()
		m_node.name = "MergedTerrain"
		m_node.mesh = m_mesh
		m_node.material_override = mat
		m_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(m_node)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in meshes:
		if mi == null or mi.mesh == null:
			continue
		st.append_from(mi.mesh, 0, (mi.get_parent() as Node3D).transform)
	var merged := st.commit()
	if merged == null:
		return
	var node := MeshInstance3D.new()
	node.name = "MergedTerrain"
	node.mesh = merged
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(node)
	for mi in meshes:
		if mi != null:
			mi.visible = false


## Distant mountain backdrop: two cheap unshaded rings around the map.  This is
## the scenic horizon from the mobile FPV references and costs two draw calls
## instead of relying on the sky texture alone.
static func _build_mountain_backdrop(root: Node3D, map_name: String) -> void:
	var segments := 256
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 7717
	var ph := [rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU),
			rng.randf_range(0.0, TAU)]
	var h_inner0 := 26.0
	var h_inner1 := 62.0
	var h_outer0 := 52.0
	var h_outer1 := 108.0
	var col_low := Color(0.24, 0.30, 0.22)
	var col_high := Color(0.45, 0.49, 0.44)
	var col_haze := Color(0.68, 0.69, 0.65)
	match map_name:
		"steppe":
			h_inner0 = 20.0
			h_inner1 = 48.0
			h_outer0 = 40.0
			h_outer1 = 86.0
			col_low = Color(0.34, 0.34, 0.24)
			col_high = Color(0.54, 0.53, 0.44)
			col_haze = Color(0.75, 0.72, 0.63)
		"village":
			h_inner0 = 26.0
			h_inner1 = 60.0
			h_outer0 = 50.0
			h_outer1 = 104.0
			col_low = Color(0.24, 0.30, 0.22)
			col_high = Color(0.45, 0.49, 0.44)
			col_haze = Color(0.69, 0.70, 0.66)
		"industrial":
			h_inner0 = 28.0
			h_inner1 = 66.0
			h_outer0 = 56.0
			h_outer1 = 116.0
			col_low = Color(0.26, 0.29, 0.32)
			col_high = Color(0.44, 0.48, 0.52)
			col_haze = Color(0.60, 0.65, 0.70)
		"wetlands":
			h_inner0 = 14.0
			h_inner1 = 34.0
			h_outer0 = 28.0
			h_outer1 = 64.0
			col_low = Color(0.22, 0.29, 0.25)
			col_high = Color(0.39, 0.46, 0.45)
			col_haze = Color(0.61, 0.69, 0.71)
		"promzona_plavni":
			h_inner0 = 20.0
			h_inner1 = 50.0
			h_outer0 = 40.0
			h_outer1 = 88.0
			col_low = Color(0.23, 0.28, 0.27)
			col_high = Color(0.42, 0.47, 0.48)
			col_haze = Color(0.58, 0.65, 0.68)

	# Keep every mountain vertex strictly outside the HorizonRing skirt
	# so distant rings never intersect the playable area or outer terrain collar.
	var skirt_half := 2520.0 if map_name == "promzona_plavni" else 960.0
	var rings := [
		{"radius": skirt_half + 30.0, "edge_pad": 18.0, "base": -18.0, "h0": h_inner0 * 0.44, "h1": h_inner1 * 0.46,
			"bot": col_low.darkened(0.18).lerp(col_haze, 0.14),
			"mid": col_low.lerp(col_high, 0.35).lerp(col_haze, 0.22),
			"top": col_low.lerp(col_high, 0.65).lerp(col_haze, 0.28), "shift": -1.4, "snow": 9999.0,
			"haze": 0.26},
		{"radius": skirt_half + 125.0, "edge_pad": 40.0, "base": -22.0, "h0": h_inner0, "h1": h_inner1,
			"bot": col_low.lerp(col_haze, 0.22),
			"mid": col_low.lerp(col_high, 0.55).lerp(col_haze, 0.30),
			"top": col_high.lerp(col_haze, 0.38), "shift": 0.0, "snow": 9999.0,
			"haze": 0.40},
		{"radius": skirt_half + 255.0, "edge_pad": 72.0, "base": -28.0, "h0": h_outer0, "h1": h_outer1,
			"bot": col_low.lerp(col_haze, 0.36),
			"mid": col_high.lerp(col_haze, 0.44),
			"top": col_high.lerp(col_haze, 0.58), "shift": 1.7, "snow": 9999.0,
			"haze": 0.56},
	]
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var rows := 4
	var row_t := [0.0, 0.40, 0.72, 1.0]
	for ring in rings:
		var start := verts.size()
		var bot: Color = ring["bot"]
		var middle: Color = ring["mid"]
		var top: Color = ring["top"]
		var haze := float(ring["haze"])
		var min_rad := float(ring["radius"])
		var edge_pad := float(ring["edge_pad"])
		for i in range(segments + 1):
			var a := TAU * float(i % segments) / float(segments)
			var ca := cos(a)
			var sa := sin(a)
			var edge_r := skirt_half / maxf(absf(ca), absf(sa))
			var rad := clampf(maxf(min_rad, edge_r + edge_pad), skirt_half + 20.0, skirt_half * 1.50)
			var x := ca * rad
			var z := sa * rad
			var ridge := 0.34 * absf(sin(a * 2.5 + ph[0] + float(ring["shift"])))
			ridge += 0.28 * absf(sin(a * 6.0 + ph[1]))
			ridge += 0.22 * absf(sin(a * 12.0 + ph[2]))
			ridge += 0.16 * absf(sin(a * 21.0 + ph[0] * 1.7 + 0.9))
			var h: float = float(ring["h0"]) + float(ring["h1"]) * pow(ridge, 1.45)
			h = maxf(10.0, h * (rad / maxf(skirt_half, 1000.0)))
			for k in range(rows):
				var t: float = row_t[k]
				var y: float = float(ring["base"]) + (h - float(ring["base"])) * t
				var c: Color
				if t <= 0.40:
					c = bot.lerp(middle, t / 0.40)
				else:
					c = middle.lerp(top, (t - 0.40) / 0.60)
				c = c.lerp(col_haze, haze * (0.35 + 0.65 * t))
				verts.append(Vector3(x, y, z))
				colors.append(c)
		for i in range(segments):
			var b := start + i * rows
			var n := start + (i + 1) * rows
			for k in range(rows - 1):
				indices.append_array([b + k, n + k, b + k + 1,
						b + k + 1, n + k, n + k + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/mountain_backdrop.gdshader")
	mat.set_shader_parameter("color_low", col_low)
	mat.set_shader_parameter("color_high", col_high)
	mat.set_shader_parameter("color_haze", col_haze)
	mat.set_shader_parameter("haze_amount", 0.46)
	mat.set_shader_parameter("base_y", -26.0)
	mat.set_shader_parameter("top_y", (h_outer0 + h_outer1) * 1.35)
	var sun_euler := Vector3(-25.0, 48.0, 0.0)
	var sun_warm := Color(1.0, 0.86, 0.68)
	match map_name:
		"industrial":
			sun_euler = Vector3(-24.0, 68.0, 0.0)
			sun_warm = Color(1.0, 0.84, 0.68)
		"village":
			sun_euler = Vector3(-27.0, 42.0, 0.0)
			sun_warm = Color(1.0, 0.87, 0.68)
		"wetlands":
			sun_euler = Vector3(-20.0, 30.0, 0.0)
			sun_warm = Color(0.96, 0.87, 0.70)
		"promzona_plavni":
			sun_euler = Vector3(-22.0, 54.0, 0.0)
			sun_warm = Color(0.98, 0.85, 0.69)
	var sun_basis := Basis.from_euler(Vector3(deg_to_rad(sun_euler.x),
			deg_to_rad(sun_euler.y), 0.0))
	mat.set_shader_parameter("sun_dir", sun_basis.z.normalized())
	mat.set_shader_parameter("scatter_strength", 0.56)
	mat.set_shader_parameter("sun_scatter_color", sun_warm)
	var mi := MeshInstance3D.new()
	mi.name = "MountainBackdrop"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var mtn_faces := mesh.get_faces()
	if not mtn_faces.is_empty():
		var mtn_body := StaticBody3D.new()
		mtn_body.name = "MountainBackdropCollision"
		mtn_body.collision_layer = 1
		mtn_body.collision_mask = 1
		var mtn_cs := CollisionShape3D.new()
		var mtn_tri := ConcavePolygonShape3D.new()
		mtn_tri.backface_collision = true
		mtn_tri.set_faces(mtn_faces)
		mtn_cs.shape = mtn_tri
		mtn_body.add_child(mtn_cs)
		root.add_child(mtn_body)


static func _pick_outer_horizon_point(rng: RandomNumberGenerator,
		min_r: float, max_r: float, outer_margin: float) -> Vector2:
	for _t in range(32):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(min_r, max_r)
		var pt := Vector2(cos(ang) * rad, sin(ang) * rad)
		if pt.length() >= min_r and (absf(pt.x) > outer_margin or absf(pt.y) > outer_margin):
			return pt
	return Vector2(min_r + 36.0, 0.0)


## Soft distant rolling treeline & hill silhouettes outside ±192 m, tinted into
## atmospheric horizon fog with zero harsh dark blocks or untextured boxes.
static func _build_themed_horizon_props(root: Node3D, map_name: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 9941
	var half_edge := _outer_half(map_name)
	var outer_margin := maxf(_safe_structure_bound(map_name) + 98.0, half_edge + 88.0)
	var min_r := 360.0 if map_name != "promzona_plavni" else half_edge + 180.0
	var max_r := 540.0 if map_name != "promzona_plavni" else half_edge + 360.0
	var canopy := FOLIAGE.make_canopy_mesh(7, 4, 0.24, 1.0, 1.0)
	var hill_mesh := FOLIAGE.make_canopy_mesh(8, 4, 0.08, 1.0, 1.0)
	var base_tree := Color(0.18, 0.25, 0.13)
	var base_hill := Color(0.28, 0.30, 0.16)
	match map_name:
		"steppe":
			base_tree = Color(0.24, 0.26, 0.15)
			base_hill = Color(0.35, 0.32, 0.18)
		"village":
			base_tree = Color(0.18, 0.26, 0.13)
			base_hill = Color(0.27, 0.30, 0.16)
		"industrial":
			base_tree = Color(0.19, 0.23, 0.16)
			base_hill = Color(0.25, 0.27, 0.21)
		"wetlands":
			base_tree = Color(0.15, 0.23, 0.14)
			base_hill = Color(0.19, 0.24, 0.15)
		"promzona_plavni":
			base_tree = Color(0.17, 0.24, 0.14)
			base_hill = Color(0.22, 0.26, 0.18)

	var tree_xfs: Array = []
	var tree_cols: Array = []
	var hill_xfs: Array = []
	var hill_cols: Array = []
	for i in range(24):
		var p := _pick_outer_horizon_point(rng, min_r, max_r, outer_margin)
		var yaw := rng.randf_range(0.0, TAU)
		var dir := Vector2(cos(yaw), sin(yaw))
		var perp := Vector2(-dir.y, dir.x)
		var count := rng.randi_range(3, 6)
		for j in range(count):
			var q := p + dir * (float(j) * 11.0) + perp * rng.randf_range(-5.5, 5.5)
			if q.length() < min_r or (absf(q.x) <= outer_margin and absf(q.y) <= outer_margin):
				continue
			var y := _height(map_name, q.x, q.y)
			var s := rng.randf_range(0.6, 1.2)
			tree_xfs.append(Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.6, 0.6))
					.scaled(Vector3(s, s, s)), Vector3(q.x, y - 10.0, q.y)))
			var shade := rng.randf_range(0.90, 1.10)
			tree_cols.append(Color(base_tree.r * shade, base_tree.g * shade, base_tree.b * shade))
	for i in range(18):
		var p := _pick_outer_horizon_point(rng, min_r + 30.0, max_r, outer_margin + 20.0)
		if absf(p.x) <= outer_margin + 35.0 and absf(p.y) <= outer_margin + 35.0:
			continue
		var y := _height(map_name, p.x, p.y)
		var w := rng.randf_range(1.2, 2.0)
		var h := rng.randf_range(0.4, 0.8)
		hill_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(w, h, w)),
				Vector3(p.x, y - 10.0, p.y)))
		var h_shade := rng.randf_range(0.94, 1.06)
		hill_cols.append(Color(base_hill.r * h_shade, base_hill.g * h_shade, base_hill.b * h_shade))
	for spec in [
		["BgHorizonTreeline", canopy, tree_xfs, tree_cols],
		["BgHorizonHills", hill_mesh, hill_xfs, hill_cols],
	]:
		var mesh_ref: Mesh = spec[1]
		var xfs: Array = spec[2]
		var cols: Array = spec[3]
		if xfs.is_empty():
			continue
		# Lit ground/treeline colors that stay far out in the horizon and fade
		# before overhead views so zero pale-blue unshaded blobs ever appear.
		var mat := _mat(Color.WHITE, 0.96, 0.0)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.metallic_specular = 0.18
		mat.disable_receive_shadows = true
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		var mmi := _multimesh(root, spec[0], mesh_ref, mat, xfs, false, cols)
		if mmi != null:
			mmi.visibility_range_begin = 60.0
			mmi.visibility_range_begin_margin = 20.0
			mmi.visibility_range_end = 190.0 if map_name != "promzona_plavni" else 430.0
			mmi.visibility_range_end_margin = 35.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Static freight train + rails: the strongest composition anchor from the
## mobile FPV references.  Boxes share a handful of materials, so the static
## batching pass merges the whole train into ~5 draw calls.
static func _build_freight_train(root: Node3D, map_name: String) -> void:
	if map_name != "industrial" and map_name != "village":
		return
	var z := -15.0
	var start_x := -14.0
	var car_len := 13.0
	var gap := 2.0
	var palette := {
		"loco": Color(0.72, 0.58, 0.15),
		"blue": Color(0.16, 0.30, 0.44),
		"red": Color(0.55, 0.16, 0.12),
		"green": Color(0.18, 0.34, 0.20),
		"dark": Color(0.09, 0.09, 0.09),
		"rail": Color(0.30, 0.29, 0.27),
	}
	var groups := {}
	for key in palette.keys():
		groups[key] = []
	var order := ["loco", "blue", "red", "green", "blue", "red"]
	for i in range(order.size()):
		var x := start_x + float(i) * (car_len + gap)
		var y := _height(map_name, x, z) + 2.2
		var key: String = order[i]
		groups[key].append(Transform3D(Basis().scaled(
				Vector3(car_len, 2.8, 2.6)), Vector3(x, y, z)))
		# Solid collision for each train car
		var car_body := StaticBody3D.new()
		car_body.name = "TrainCarCol_%d" % i
		car_body.position = Vector3(x, y, z)
		car_body.collision_layer = 1
		car_body.collision_mask = 1
		var car_cs := CollisionShape3D.new()
		var car_shape := BoxShape3D.new()
		car_shape.size = Vector3(car_len, 2.8, 2.6)
		car_cs.shape = car_shape
		car_body.add_child(car_cs)
		root.add_child(car_body)
		if i == 0:
			groups[key].append(Transform3D(Basis().scaled(
					Vector3(4.6, 2.2, 2.3)), Vector3(x - 2.0, y + 2.3, z)))
			groups["dark"].append(Transform3D(Basis().scaled(
					Vector3(1.1, 1.4, 1.1)), Vector3(x + 3.6, y + 2.0, z)))
			groups["dark"].append(Transform3D(Basis().scaled(
					Vector3(1.8, 1.8, 2.2)),
					Vector3(x + car_len * 0.5 - 0.7, y - 0.2, z)))
		groups["dark"].append(Transform3D(Basis().scaled(
				Vector3(car_len + 0.4, 0.25, 2.7)), Vector3(x, y + 1.55, z)))
		for wx in [-car_len * 0.33, car_len * 0.33]:
			for wz in [-0.85, 0.85]:
				groups["dark"].append(Transform3D(Basis().scaled(
						Vector3(0.9, 0.9, 0.32)),
						Vector3(x + wx, y - 1.55, z + wz)))
	# Rails and sleepers follow the terrain height in 4 m pieces.
	var total := float(order.size()) * (car_len + gap) + 26.0
	var x0 := start_x - 13.0
	for i in range(int(total / 4.0)):
		var x := x0 + float(i) * 4.0
		var y := _height(map_name, x + 2.0, z)
		for rz in [-0.78, 0.78]:
			groups["rail"].append(Transform3D(Basis().scaled(
					Vector3(4.05, 0.10, 0.12)),
					Vector3(x + 2.0, y + 0.10, z + rz)))
		if i % 2 == 0:
			groups["dark"].append(Transform3D(Basis().scaled(
					Vector3(0.24, 0.10, 2.1)),
					Vector3(x + 2.0, y + 0.03, z)))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	for key in groups.keys():
		if groups[key].is_empty():
			continue
		_multimesh(root, "FreightTrain_" + key, unit, _mat(palette[key], 0.85),
				groups[key], true)


## Hand-placed industrial skyline for the factory map: a second hall, brick
## chimney, cooling tower, silos, warehouses and container stacks.  All boxes
## share cached PBR materials, so the static batching pass collapses them into
## a handful of draw calls.
static func _build_industrial_complex(root: Node3D) -> void:
	var concrete := _pbr("concrete", Color(0.78, 0.76, 0.71), 0.30)
	var brick := _pbr("brick", Color(0.62, 0.42, 0.34), 0.35)
	var steel := _mat(Color(0.42, 0.45, 0.47), 0.78, 0.10)
	var rust := _mat(Color(0.40, 0.24, 0.16), 0.84, 0.06)
	var roof := _mat(Color(0.20, 0.17, 0.15), 0.88, 0.0)
	var glass := _mat(Color(0.045, 0.055, 0.07), 0.25, 0.12)
	glass.metallic_specular = 0.30
	var h := func(x: float, z: float) -> float: return _height("industrial", x, z)

	# Secondary factory hall to the west, with a window strip.
	var hx := -125.0
	var hz := 80.0
	var hy: float = h.call(hx, hz)
	_add_box(root, Vector3(hx, hy + 9.0, hz), Vector3(70.0, 18.0, 26.0),
			concrete, 0.0, true)
	_add_box(root, Vector3(hx, hy + 18.5, hz), Vector3(71.0, 0.7, 27.0),
			roof, 0.0, true)
	for i in range(6):
		var wz := hz - 10.0 + float(i) * 4.0
		# Large panoramic industrial windows with dark steel frames
		_add_box(root, Vector3(hx + 35.2, hy + 11.0, wz),
				Vector3(0.25, 2.6, 3.2), steel, 0.0, true)
		_add_box(root, Vector3(hx + 35.2, hy + 6.0, wz),
				Vector3(0.25, 2.6, 3.2), steel, 0.0, true)

	# Brick chimney: hollow, open top + a base arch (two fly-through openings).
	var cx := -55.0
	var cz := 35.0
	var cy: float = h.call(cx, cz)
	var chimney_inner := _pbr("brick", Color(0.42, 0.26, 0.20), 0.45)
	_open_tower(root, Vector3(cx, cy, cz), 3.4, 0.55, 36.0, brick, chimney_inner,
			{"deg": 62.0, "min_h": 0.0, "max_h": 5.0, "count": 2},
			"IndustrialChimney")
	for bh in [6.0, 30.0, 35.0]:
		_add_ring(root, Vector3(cx, cy + bh, cz), 3.55, 0.15, rust)

	# Cooling tower: hyperboloid profile, wide open top and a base bay.
	var tx := 155.0
	var tz := 30.0
	var ty: float = h.call(tx, tz)
	var cooling: Array[Vector2] = [
		Vector2(13.0, 0.0), Vector2(12.2, 3.0), Vector2(10.4, 10.0),
		Vector2(10.0, 16.0), Vector2(10.6, 21.0), Vector2(11.5, 26.0),
	]
	var tower_inner := _pbr("concrete", Color(0.56, 0.54, 0.50), 0.40)
	_open_tower_profile(root, Vector3(tx, ty, tz), cooling, 0.8,
			concrete, tower_inner,
			{"deg": 65.0, "min_h": 0.0, "max_h": 8.0, "count": 2},
			"IndustrialCoolingTower")

	# Storage silos: standalone individual placement (поодиноко) with open dive top & base bays.
	var silo_outer := _pbr("steel", Color(0.70, 0.72, 0.74), 0.22)
	var silo_inner := _pbr("concrete", Color(0.62, 0.60, 0.56), 0.38)
	var ind_silo_coords: Array[Vector2] = [
		Vector2(26.0, -32.0),
		Vector2(-50.0, 0.0),
	]
	for idx in range(ind_silo_coords.size()):
		var sp := ind_silo_coords[idx]
		var sy: float = h.call(sp.x, sp.y)
		_open_tower(root, Vector3(sp.x, sy, sp.y), 4.2, 0.5, 16.0, silo_outer, silo_inner,
				{"deg": 72.0, "min_h": 0.0, "max_h": 3.5, "count": 2},
				"IndustrialSilo%d" % idx)
		_add_ring(root, Vector3(sp.x, sy + 15.6, sp.y), 4.25, 0.25, rust)
		_add_ring(root, Vector3(sp.x, sy + 8.0, sp.y), 4.25, 0.15, steel)

	# Warehouse row north of the main hall (clear of the west tutorial lane).
	for i in range(2):
		var wx := 36.0 + float(i) * 46.0
		var wz := 165.0
		var wy: float = h.call(wx, wz)
		_add_box(root, Vector3(wx, wy + 5.0, wz), Vector3(40.0, 10.0, 18.0),
				steel, 0.0, true)
		_add_box(root, Vector3(wx, wy + 10.4, wz), Vector3(40.8, 0.5, 18.8),
				rust, 0.0, true)
		for j in range(5):
			_add_box(root, Vector3(wx - 14.0 + float(j) * 7.0, wy + 5.0, wz + 9.2),
					Vector3(4.0, 5.0, 0.2), roof, 0.0, true)

	# Container stacks near the rails.
	var palette := [Color(0.16, 0.30, 0.44), Color(0.55, 0.16, 0.12),
			Color(0.18, 0.34, 0.20), Color(0.62, 0.52, 0.18)]
	for i in range(8):
		var bx := -38.0 + float(i % 4) * 7.0
		var bz := 22.0 + float(i / 4) * 3.4
		var by: float = h.call(bx, bz)
		var mat := _mat(palette[i % palette.size()], 0.75)
		if i >= 4:
			by += 2.7
		_add_box(root, Vector3(bx, by + 1.4, bz), Vector3(6.4, 2.7, 2.6),
				mat, 0.0, true)


## Handcrafted river + bridge for the industrial valley.  The terrain height
## carves the channel; this adds the water ribbon and a concrete road bridge.
static var _water_normal_cache: NoiseTexture2D = null


static func _water_normal_tex() -> NoiseTexture2D:
	if _water_normal_cache != null:
		return _water_normal_cache
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.55
	var normal_tex := NoiseTexture2D.new()
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 7.0
	normal_tex.noise = noise
	_water_normal_cache = normal_tex
	return _water_normal_cache


static func _build_industrial_river(root: Node3D) -> void:
	var steps := 64
	var cols := 5
	var half_w := 14.0
	var y := -2.2
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(steps + 1):
		var x := -OUTER_HALF + OUTER_SIZE * float(i) / float(steps)
		var zc := -170.0 + 10.0 * sin(x * 0.015)
		for c in range(cols):
			var u_frac := float(c) / float(cols - 1)
			var s := -1.0 + 2.0 * u_frac
			var wz := zc + half_w * s
			var bed_h := _height("industrial", x, wz)
			var depth_m := clampf(y - bed_h, 0.0, 3.0)
			var edge_cap := clampf((1.0 - absf(s)) * 2.5, 0.0, 1.0) * 3.0
			var d_norm := clampf(minf(depth_m, edge_cap) / 3.0, 0.0, 1.0)
			verts.append(Vector3(x, y, wz))
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(i) * 0.5, u_frac))
			colors.append(Color(d_norm, clampf(depth_m / 3.0, 0.0, 1.0), 0.0, 1.0))
	for i in range(steps):
		var row0 := i * cols
		var row1 := (i + 1) * cols
		for c in range(cols - 1):
			var a := row0 + c
			var b := row1 + c
			var d := row0 + c + 1
			var e := row1 + c + 1
			indices.append_array(PackedInt32Array([a, b, d, d, b, e]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var water := ShaderMaterial.new()
	water.shader = WATER_SHADER
	water.set_shader_parameter("deep_color", Color(0.015, 0.055, 0.088))
	water.set_shader_parameter("shallow_color", Color(0.045, 0.145, 0.195))
	water.set_shader_parameter("opacity", 0.94)
	water.set_shader_parameter("ripple_scale", 0.03)
	water.set_shader_parameter("ripple_strength", 0.42)
	water.set_shader_parameter("ripple_speed", 0.75)
	water.set_shader_parameter("wave_height", 0.035)
	water.set_shader_parameter("sky_reflect", Color(0.36, 0.54, 0.80))
	water.set_shader_parameter("sky_amount", 0.65)
	water.set_shader_parameter("shore_fade", 1.1)
	water.set_shader_parameter("ripple_normal", _water_normal_tex())
	var mi := MeshInstance3D.new()
	mi.name = "RiverWater"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = mesh
	mi.material_override = water
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	# Detailed concrete & steel girder bridge across the northern industrial channel.
	var conc := _pbr("hall_concrete", Color(0.68, 0.66, 0.62), 0.18)
	var asphalt := _pbr("asphalt", Color(0.46, 0.46, 0.48), 0.24)
	var steel := _pbr("hall_metal", Color(0.44, 0.47, 0.50), 0.26)
	var rust_girder := _pbr("hall_rust", Color(0.56, 0.36, 0.24), 0.28)
	var zc0 := -170.0
	# Structural deck slab + asphalt roadway + raised side pedestrian curbs
	_add_box(root, Vector3(0.0, 1.32, zc0), Vector3(36.4, 0.95, 17.2), conc, 0.0, true)
	_add_box(root, Vector3(0.0, 1.84, zc0), Vector3(36.2, 0.12, 13.6), asphalt, 0.0, false)
	for side_z in [-7.6, 7.6]:
		_add_box(root, Vector3(0.0, 1.96, zc0 + side_z), Vector3(36.4, 0.32, 1.75), conc, 0.0, true)
	# Under-deck longitudinal steel I-beam girders & transverse cross-beams
	for gz in [-6.2, -2.1, 2.1, 6.2]:
		_add_box(root, Vector3(0.0, 0.55, zc0 + gz), Vector3(35.8, 0.65, 0.38), rust_girder, 0.0, true)
	for gx in [-14.0, -7.0, 0.0, 7.0, 14.0]:
		_add_box(root, Vector3(gx, 0.62, zc0), Vector3(0.45, 0.55, 15.8), steel, 0.0, true)
	# Flared concrete river piers with pier caps & cutwater noses
	for px in [-14.0, 14.0]:
		_add_box(root, Vector3(px, 0.10, zc0), Vector3(2.2, 0.65, 16.2), conc, 0.0, true)
		for pz in [-6.5, 6.5]:
			_add_cylinder(root, Vector3(px, -2.4, zc0 + pz), 1.25, 9.0, conc, 0.0, true)
			_add_cylinder(root, Vector3(px, 0.0, zc0 + pz), 1.45, 0.55, rust_girder, 0.0, true)
	# Bank abutment walls & wing walls
	for px in [-16.6, 16.6]:
		_add_box(root, Vector3(px, -0.8, zc0), Vector3(1.5, 3.4, 17.4), conc, 0.0, true)
	# Steel bridge parapets with vertical stanchions and double rails
	for side_z in [-8.25, 8.25]:
		_add_box(root, Vector3(0.0, 2.85, zc0 + side_z), Vector3(36.4, 0.16, 0.18), steel, 0.0, true)
		_add_box(root, Vector3(0.0, 2.42, zc0 + side_z), Vector3(36.4, 0.12, 0.14), rust_girder, 0.0, true)
		for post_x in range(-16, 17, 4):
			_add_box(root, Vector3(float(post_x), 2.48, zc0 + side_z), Vector3(0.22, 0.92, 0.24), steel, 0.0, true)


static func spawn_handcrafted_on_ground(level: Node3D, path: String,
		x: float, z: float, yaw: float = 0.0) -> Node3D:
	if level == null or not is_instance_valid(level):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var space := level.get_world_3d().direct_space_state
	var y := 0.0
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z),
				Vector3(x, -200.0, z))
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			y = (hit["position"] as Vector3).y
	var n := ps.instantiate()
	level.add_child(n)
	n.position = Vector3(x, y, z)
	n.rotation.y = yaw
	_apply_triplanar(n)
	return n


## Handcrafted industrial assets exported from Blender (PBR factory kit and a
## detailed freight train).  They replace the box-based placeholder complex.
static func _spawn_handcrafted_assets(root: Node3D, map_name: String) -> void:
	var specs := {
		"industrial": [
			["res://Assets/handcrafted/factory_complex.glb",
				Vector3(-105.0, _height("industrial", -105.0, -98.0) - 0.15, -98.0), 28.0, true],
			["res://Assets/handcrafted/freight_train.glb",
				Vector3(0.0, _height("industrial", 0.0, -15.0) - 0.10, -15.0), 16.0, false],
		],
		"village": [
			["res://Assets/handcrafted/village_house.glb",
				Vector3(54.0, _height("village", 54.0, -96.0) - 0.15, -96.0), 18.0, true],
		],
		"steppe": [
			["res://Assets/handcrafted/farm_complex.glb",
				Vector3(-28.0, _height("steppe", -28.0, 124.0) - 0.15, 124.0), 18.0, true],
		],
		"wetlands": [
			["res://Assets/handcrafted/wetlands_dock.glb",
				Vector3(-56.0, _height("wetlands", -56.0, -118.0) - 0.10, -118.0), 18.0, true],
		],
		"promzona_plavni": [
			["res://Assets/handcrafted/factory_complex.glb",
				Vector3(-105.0, _height("promzona_plavni", -105.0, -245.0) - 0.15, -245.0),
				34.0, true],
			["res://Assets/handcrafted/freight_train.glb",
				Vector3(-48.0, _height("promzona_plavni", -48.0, -285.0) - 0.10, -285.0),
				18.0, false],
			["res://Assets/handcrafted/wetlands_dock.glb",
				Vector3(-56.0, _height("promzona_plavni", -56.0, 145.0) - 0.10, 145.0),
				18.0, true],
		],
	}
	for spec in specs.get(map_name, []):
		var path: String = spec[0]
		if _is_tutorial_mode() and map_name == "steppe" and path.ends_with("farm_complex.glb"):
			continue
		if not ResourceLoader.exists(path):
			continue
		var ps := load(path) as PackedScene
		if ps == null:
			continue
		var pos: Vector3 = spec[1]
		var rad: float = float(spec[2])
		var reserve_slot: bool = bool(spec[3])
		if reserve_slot:
			try_reserve_structure(root, map_name, Vector2(pos.x, pos.z), rad, 26.0, true)
		else:
			reserve_area(Vector2(pos.x, pos.z), rad)
		var n := ps.instantiate()
		n.name = "Handcrafted_" + path.get_file().get_basename()
		root.add_child(n)
		n.position = pos
		_apply_triplanar(n)
		if path.ends_with("factory_complex.glb") \
				and (map_name == "industrial" or map_name == "promzona_plavni"):
			_replace_factory_chimney(root, n, map_name)
		elif path.ends_with("farm_complex.glb"):
			_replace_farm_silos(root, n)
		_hide_handcrafted_windows(n)
		_add_handcrafted_collision(n)
		if reserve_slot:
			register_structure_exclusion(Vector2(pos.x, pos.z),
					Vector2(rad, rad), pos.y + rad * 0.9)
		add_contact_shadow(root, map_name, Vector2(pos.x, pos.z), rad,
				path.get_file().get_basename())


## The authored factory chimney is a closed square stack with no openings; a
## Boolean tunnel did not survive the glTF round-trip reliably.  Replace the
## visual mesh with a segmented shell that has two large opposite openings
## (about 4.6 x 8 m) and matching trimesh collision, so the pilot can fly
## through the tower.  The rest of the factory GLB is untouched.
static func _replace_factory_chimney(root: Node3D, factory: Node3D,
		map_name: String = "industrial") -> void:
	for child in factory.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and (String(mi.name).to_lower().begins_with("chim") \
				or String(mi.name).to_lower() == "factory_facade_detail"):
			mi.visible = false
	# The old solid stack was cut out of hall_main (Blender).  The open-top
	# replacement stands just east of the hall, clear of its wall and roof, so
	# both the top and the base arches are open to the outside air.
	var is_promzona := map_name == "promzona_plavni"
	var height_map := "promzona_plavni" if is_promzona else "industrial"
	var factory_origin := factory.global_position
	# The merged Promzona map moves the whole factory.  Keep every replacement
	# structure at the same authored offset from the factory instead of the old
	# industrial world coordinates, so nothing lands over the containers or hall.
	var center := Vector3(-90.0, 0.0, -146.0)
	if is_promzona:
		center = Vector3(factory_origin.x + 15.0, 0.0, factory_origin.z - 48.0)
	reserve_area(Vector2(center.x, center.z), 9.0)
	center.y = _height(height_map, center.x, center.z)
	var root_inv := root.transform.affine_inverse()
	var local_base := root_inv * center
	var tower_root := Node3D.new()
	tower_root.name = "FactoryTower_" + map_name
	root.add_child(tower_root)
	var height := 32.0
	var radius := 4.0
	var mat := _pbr("brick", Color(0.50, 0.23, 0.15), 0.38)
	var chimney_inner := _pbr("brick", Color(0.42, 0.26, 0.20), 0.45)
	_open_tower(tower_root, local_base, radius, 0.72, height, mat, chimney_inner,
			{"deg": 70.0, "min_h": 0.0, "max_h": 6.0, "count": 2},
			"FactoryChimneyTop")
	for h in [7.6, 19.5, 31.2]:
		var ring := _add_ring(tower_root, local_base + Vector3(0.0, h, 0.0),
				radius + 0.05, 0.15, mat)
		ring.set_meta("qa_attached_subpart", true)
	# Hyperboloid open-top cooling tower near the factory yard (inside ±150 m).
	var concrete := _pbr("concrete", Color(0.76, 0.74, 0.69), 0.30)
	var steel := _pbr("steel", Color(0.70, 0.72, 0.74), 0.22)
	var rust := _pbr("steel", Color(0.48, 0.28, 0.18), 0.34)
	var tower_inner := _pbr("concrete", Color(0.56, 0.54, 0.50), 0.40)
	var ct_pos := Vector3(-68.0, 0.0, -126.0)
	if is_promzona:
		ct_pos = Vector3(factory_origin.x + 37.0, 0.0, factory_origin.z - 28.0)
	ct_pos.y = _height(height_map, ct_pos.x, ct_pos.z)
	reserve_area(Vector2(ct_pos.x, ct_pos.z), 18.0)
	var ct_profile: Array[Vector2] = [
		Vector2(14.5, 0.0), Vector2(13.5, 4.0), Vector2(11.2, 12.0),
		Vector2(10.5, 19.0), Vector2(11.3, 25.0), Vector2(12.2, 30.0),
	]
	_open_tower_profile(tower_root, root_inv * ct_pos, ct_profile, 0.80,
			concrete, tower_inner,
			{"deg": 65.0, "min_h": 0.0, "max_h": 7.5, "count": 2},
			"FactoryCoolingTower")
	# Standalone open-top cylindrical silos clustered near the factory yard inside ±150 m.
	var silo_inner := _pbr("concrete", Color(0.62, 0.60, 0.56), 0.38)
	var fac_silos: Array[Vector2] = [
		Vector2(-128.0, -56.0),
		Vector2(-68.0, -74.0),
	]
	if is_promzona:
		fac_silos = [
			Vector2(factory_origin.x - 23.0, factory_origin.z + 42.0),
			Vector2(factory_origin.x + 37.0, factory_origin.z + 24.0),
		]
	for i in range(fac_silos.size()):
		var fsp := fac_silos[i]
		reserve_area(fsp, 9.0)
		var spos := Vector3(fsp.x, _height(height_map, fsp.x, fsp.y), fsp.y)
		_open_tower(tower_root, root_inv * spos, 4.5, 0.72, 19.0, steel, silo_inner,
				{"deg": 70.0, "min_h": 0.0, "max_h": 4.2, "count": 2},
				"FactorySilo%d" % i)
		for sh in [6.2, 12.5, 18.4]:
			var silo_ring := _add_ring(tower_root,
					root_inv * spos + Vector3(0.0, sh, 0.0), 4.56, 0.12, rust)
			silo_ring.set_meta("qa_attached_subpart", true)


static func _replace_farm_silos(root: Node3D, farm: Node3D) -> void:
	for child in farm.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and (String(mi.name).to_lower().begins_with("silo") \
				or String(mi.name).to_lower().begins_with("wind") \
				or String(mi.name).to_lower().begins_with("head")):
			mi.visible = false
	var steel := _pbr("steel", Color(0.72, 0.74, 0.75), 0.20)
	var rust := _pbr("steel", Color(0.48, 0.30, 0.19), 0.34)
	var silo_inner := _pbr("concrete", Color(0.62, 0.60, 0.56), 0.38)
	var root_inv := root.transform.affine_inverse()
	var farm_silo_coords: Array[Vector2] = [
		Vector2(-52.0, 124.0),
	]
	for i in range(farm_silo_coords.size()):
		var fsp := farm_silo_coords[i]
		reserve_area(fsp, 9.5)
		var spos := Vector3(fsp.x, _height("steppe", fsp.x, fsp.y), fsp.y)
		_open_tower(root, root_inv * spos, 4.6, 0.72, 20.5, steel, silo_inner,
				{"deg": 70.0, "min_h": 0.0, "max_h": 4.2, "count": 2},
				"SteppeFarmSilo%d" % i)
		for sh in [6.5, 13.5, 19.8]:
			_add_ring(root, root_inv * spos + Vector3(0.0, sh, 0.0),
					4.66, 0.15, rust)


## Shared hook used by the procedural map decoration as well.
static func _open_tower(root: Node3D, base: Vector3, radius: float, wall: float,
		height: float, outer_mat: Material, inner_mat: Material, opening := {},
		node_name := "OpenTower") -> MeshInstance3D:
	return OPEN_TOWER.build_cylinder(root, base, radius, wall, height,
			outer_mat, inner_mat, opening, 32, node_name)


static func _open_tower_profile(root: Node3D, base: Vector3,
		profile: Array[Vector2], wall: float, outer_mat: Material,
		inner_mat: Material, opening := {},
		node_name := "OpenTower") -> MeshInstance3D:
	return OPEN_TOWER.build_profile(root, base, profile, wall, outer_mat,
			inner_mat, opening, 32, node_name)


## The authored kit uses glass panes and window cards on otherwise solid walls.
## The player asked for real openings, not windows, so remove the window cards;
## the Boolean-cut door/tunnel openings are the way in and out.
static func _hide_handcrafted_windows(node: Node) -> void:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		var nm := String(mi.name).to_lower()
		if nm.contains("win") or nm.contains("glass"):
			mi.visible = false


## Static trimesh collision for the authored handcrafted kit.  The GLBs were
## visual-only; the factory, cottages, barn and train could be flown through.
## Boolean-cut door openings are part of the same mesh, so they stay flyable.
## Adds collision for every surface of a mesh.  A multi-surface GLB mesh gave
## only one collidable surface with `create_trimesh_shape()`, which let the
## player fly through some walls/roofs (the village fly-through report).
static func _get_or_build_surface_trimesh(mesh: Mesh, surface_idx: int) -> ConcavePolygonShape3D:
	if mesh == null:
		return null
	var base_id := mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())
	var key := base_id + "|" + str(surface_idx)
	if _trimesh_cache.has(key):
		return _trimesh_cache[key] as ConcavePolygonShape3D
	var shape: ConcavePolygonShape3D = null
	if mesh.get_surface_count() == 1 and surface_idx == 0:
		shape = mesh.create_trimesh_shape() as ConcavePolygonShape3D
	else:
		var arrays := mesh.surface_get_arrays(surface_idx)
		if arrays == null or arrays.size() == 0 or arrays[Mesh.ARRAY_VERTEX] == null:
			return null
		var sm := ArrayMesh.new()
		sm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		shape = sm.create_trimesh_shape() as ConcavePolygonShape3D
	if shape == null:
		return null
	# Two-sided trimesh prevents drones clipping through single-sided building walls/roofs
	shape.backface_collision = true
	_trimesh_cache[key] = shape
	return shape


static func _add_mesh_collision(body: StaticBody3D, mi: MeshInstance3D) -> void:
	if body == null or mi == null or mi.mesh == null:
		return
	for s in range(mi.mesh.get_surface_count()):
		var shape := _get_or_build_surface_trimesh(mi.mesh, s)
		if shape == null:
			continue
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = mi.transform
		body.add_child(cs)


static func _add_handcrafted_collision(node: Node3D) -> void:
	# One small StaticBody per visual mesh, parented to the mesh itself.  The
	# shape is therefore in mesh-local space and inherits every parent transform
	# without relying on global transforms being up to date during map build.
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		mi.set_meta("no_batch", true)
		var body := StaticBody3D.new()
		body.name = "HandcraftedCol_" + String(mi.name)
		body.collision_layer = 1
		body.collision_mask = 1
		for s in range(mi.mesh.get_surface_count()):
			var shape := _get_or_build_surface_trimesh(mi.mesh, s)
			if shape == null:
				continue
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
		mi.add_child(body)
	# Explicit thick roof safety slabs (1.2 m thick) for hollow handcrafted buildings
	# so high-speed FPV dives cannot tunnel into attics/halls.
	var roof_slabs: Array = []
	var nname := String(node.name)
	if nname == "Handcrafted_factory_complex":
		roof_slabs = [
			[Vector3(0.0, 20.1, 0.0), Vector3(64.4, 1.2, 26.4)],
			[Vector3(-92.0, 15.1, -24.0), Vector3(48.4, 1.2, 20.4)],
			[Vector3(96.0, 13.1, 18.0), Vector3(42.4, 1.2, 18.4)],
			[Vector3(-34.0, 10.1, -96.0), Vector3(40.4, 1.2, 18.4)],
			[Vector3(18.0, 10.1, -96.0), Vector3(40.4, 1.2, 18.4)],
		]
	elif nname == "Handcrafted_farm_complex":
		roof_slabs = [
			[Vector3(-25.0, 6.4, -2.0), Vector3(40.4, 1.2, 16.4)],
			[Vector3(10.0, 5.2, 28.0), Vector3(32.4, 1.2, 13.4)],
		]
	elif nname == "Handcrafted_village_house":
		roof_slabs = [
			[Vector3(-18.0, 4.1, 0.0), Vector3(12.4, 1.2, 8.4)],
			[Vector3(2.0, 3.7, -2.0), Vector3(9.4, 1.2, 7.4)],
			[Vector3(20.0, 3.9, 3.0), Vector3(10.4, 1.2, 7.4)],
			[Vector3(34.0, 5.8, -12.0), Vector3(16.4, 1.2, 12.4)],
			[Vector3(-34.0, 6.2, -8.0), Vector3(8.4, 1.2, 8.4)],
		]
	elif nname == "Handcrafted_wetlands_dock":
		roof_slabs = [
			[Vector3(0.0, 4.6, 2.0), Vector3(18.4, 1.2, 10.4)],
			[Vector3(22.0, 4.0, -4.0), Vector3(14.4, 1.2, 8.4)],
		]
	if not roof_slabs.is_empty():
		var rbody := StaticBody3D.new()
		rbody.name = "HandcraftedRoofSafety"
		rbody.collision_layer = 1
		rbody.collision_mask = 1
		for slab in roof_slabs:
			var cs := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			bshape.size = slab[1]
			cs.shape = bshape
			cs.position = slab[0]
			rbody.add_child(cs)
		node.add_child(rbody)


## World-space triplanar texturing for the Blender kit: box faces no longer
## stretch the albedo/normal maps, so concrete/brick keep a constant texel
## density on every building.
static func _apply_triplanar(node: Node) -> void:
	var seen := {}
	for mi_node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := mi_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m_low := String(mi.name).to_lower()
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var sm := mat as StandardMaterial3D
			if sm == null:
				continue
			var id := sm.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			if sm.albedo_texture == null:
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled:
					continue
				var rname := sm.resource_name.to_lower()
				var base_c := sm.albedo_color
				var pbr_kind := "hall_concrete"
				var u_scale := 0.28
				var is_met := false
				if rname.contains("wood") or m_low.contains("wood") or m_low.contains("dock") or m_low.contains("pier"):
					pbr_kind = "wood"
					u_scale = 0.35
				elif rname.contains("rust") or m_low.contains("barge") or rname.contains("wagon_red") or rname.contains("cont0"):
					pbr_kind = "hall_rust"
					u_scale = 0.30
					is_met = true
				elif rname.contains("wagon") or rname.contains("cont") or m_low.contains("cont") or m_low.contains("wagon"):
					pbr_kind = "corrugated_metal"
					u_scale = 0.34
					is_met = true
				elif rname.contains("dark") or rname.contains("metal") or rname.contains("steel") or m_low.contains("rail") or m_low.contains("loco"):
					pbr_kind = "hall_metal"
					u_scale = 0.32
					is_met = true
				var ref_pbr := _pbr(pbr_kind, Color.WHITE, u_scale)
				if ref_pbr != null and ref_pbr.albedo_texture != null:
					sm.albedo_texture = ref_pbr.albedo_texture
					sm.normal_enabled = ref_pbr.normal_enabled
					sm.normal_texture = ref_pbr.normal_texture
					sm.normal_scale = ref_pbr.normal_scale
					sm.roughness_texture = ref_pbr.roughness_texture
					sm.ao_enabled = ref_pbr.ao_enabled
					sm.ao_texture = ref_pbr.ao_texture
					sm.uv1_triplanar = true
					sm.uv1_world_triplanar = true
					sm.uv1_scale = Vector3(u_scale, u_scale, u_scale)
					sm.albedo_color = Color(
						clampf(base_c.r * 1.42 + 0.10, 0.22, 1.15),
						clampf(base_c.g * 1.42 + 0.10, 0.22, 1.15),
						clampf(base_c.b * 1.42 + 0.10, 0.22, 1.15),
						1.0
					)
					sm.metallic = 0.18 if is_met else 0.0
					sm.roughness = 0.76 if is_met else 0.88
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				continue
			sm.uv1_triplanar = true
			sm.uv1_world_triplanar = true
			# Per-family world scale: brick and roof tiles need a much tighter
			# tile than 4.5 m concrete panels or they read as painted-on noise.
			var tex_path := ""
			if sm.albedo_texture != null:
				tex_path = sm.albedo_texture.resource_path.to_lower()
			var tri_scale := 0.22
			var tint := Color(1.0, 1.0, 1.0)
			if tex_path.contains("brick"):
				tri_scale = 0.55
				tint = Color(0.54, 0.31, 0.24)
			elif tex_path.contains("roof"):
				tri_scale = 0.45
				tint = Color(0.62, 0.58, 0.54)
			elif tex_path.contains("metal"):
				tri_scale = 0.30
				tint = Color(0.48, 0.51, 0.54)
			elif tex_path.contains("concrete"):
				tint = Color(0.66, 0.64, 0.60)
			sm.albedo_color = tint
			sm.uv1_scale = Vector3(tri_scale, tri_scale, tri_scale)
			var is_metal := tex_path.contains("metal") or tex_path.contains("steel") or tex_path.contains("rust")
			sm.metallic = minf(sm.metallic, 0.135 if is_metal else 0.0)
			sm.metallic_specular = minf(sm.metallic_specular, 0.29 if is_metal else 0.24)
			sm.roughness = maxf(sm.roughness, 0.74 if is_metal else 0.86)
			# Authored shells are open; from inside/inverted FPV the backfaces
			# used to disappear and the player saw the sky through the roof.
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED


## Farmland patches: a textured, terrain-conforming grid of crop rows.  This is
## the cheap density that makes the open maps read as working farmland instead
## of an empty green field.
static func _build_crop_fields(root: Node3D, map_name: String) -> void:
	if map_name == "industrial" or map_name == "wetlands" \
			or map_name == "promzona_plavni":
		return
	var mobile := OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")
	var tex := load("res://Assets/handcrafted/textures/crop_rows.png") as Texture2D
	if tex == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mat.metallic_specular = 0.18 if mobile else 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if mobile:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 5150
	# Muted earthy fallow/stubble tints on mobile with alpha-feathered borders so
	# plots melt naturally into terrain instead of reading as neon rectangles.
	var field_tints := [
		Color(0.56, 0.52, 0.36), Color(0.50, 0.46, 0.30),
		Color(0.44, 0.46, 0.28), Color(0.48, 0.44, 0.28),
	] if mobile else [
		Color(0.78, 0.80, 0.58), Color(0.86, 0.80, 0.52),
		Color(0.66, 0.76, 0.50), Color(0.72, 0.70, 0.46),
	]
	var wl := water_level(map_name)
	var max_fields := 4 if mobile else 8
	var placed := 0
	var fields: Array = []
	var placed_rects: Array[Rect2] = []
	for _i in range(22):
		var x := rng.randf_range(-155.0, 155.0)
		var z := rng.randf_range(-155.0, 155.0)
		if _hall_clear_zone(map_name, x, z):
			continue
		if mobile and (_structure_clear_zone(map_name, x, z, 22.0) \
				or _road_factor(map_name, x, z) > 0.18):
			continue
		if map_name == "industrial" \
				and Vector2(x, z).distance_to(Vector2(-105.0, -98.0)) < 75.0:
			continue
		if map_name == "village" \
				and Vector2(x, z).distance_to(Vector2(54.0, -96.0)) < 55.0:
			continue
		if map_name == "steppe" \
				and Vector2(x, z).distance_to(Vector2(36.0, 128.0)) < 60.0:
			continue
		if map_name == "wetlands" \
				and Vector2(x, z).distance_to(Vector2(-56.0, -118.0)) < 55.0:
			continue
		var w := rng.randf_range(34.0, 54.0) if mobile else rng.randf_range(38.0, 68.0)
		var d := rng.randf_range(28.0, 44.0) if mobile else rng.randf_range(30.0, 52.0)
		var cand_rect := Rect2(x - w * 0.5 - 4.0, z - d * 0.5 - 4.0, w + 8.0, d + 8.0)
		var overlaps_field := false
		for prev_rect in placed_rects:
			if cand_rect.intersects(prev_rect):
				overlaps_field = true
				break
		if overlaps_field:
			continue
		if mobile:
			var min_h := 9999.0
			var max_h := -9999.0
			for sgn_z in [-0.5, 0.0, 0.5]:
				for sgn_x in [-0.5, 0.0, 0.5]:
					var sh := mesh_surface_height(map_name, x + w * float(sgn_x), z + d * float(sgn_z))
					min_h = minf(min_h, sh)
					max_h = maxf(max_h, sh)
			if min_h < wl + 0.65 or max_h - min_h > 1.85:
				continue
		var cells := 8
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var idx := PackedInt32Array()
		var tint: Color = field_tints[placed % field_tints.size()]
		var y_lift := 0.055 + float(placed) * 0.003
		for cz in range(cells + 1):
			var v := float(cz) / float(cells)
			for cx in range(cells + 1):
				var u := float(cx) / float(cells)
				var px := x - w * 0.5 + w * u
				var pz := z - d * 0.5 + d * v
				# Use the rendered terrain triangle height, not the analytic
				# field, so the crop plane cannot hover over a slope.
				verts.append(Vector3(px, mesh_surface_height(map_name, px, pz) + y_lift, pz))
				norms.append(Vector3.UP)
				uvs.append(Vector2(u * w / 10.0, v * d / 10.0))
				var col := tint
				if mobile:
					var edge_a := smoothstep(0.0, 0.22, u) * smoothstep(1.0, 0.78, u) \
							* smoothstep(0.0, 0.22, v) * smoothstep(1.0, 0.78, v)
					col.a = edge_a * 0.86
				colors.append(col)
		for cz in range(cells):
			for cx in range(cells):
				var a := cz * (cells + 1) + cx
				idx.append_array([a, a + 1, a + cells + 1,
						a + 1, a + cells + 2, a + cells + 1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "CropField%d" % placed
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		fields.append(mi)
		placed_rects.append(cand_rect)
		placed += 1
		if placed >= max_fields:
			break
	if fields.size() > 1:
		_merge_visual_chunks(root, fields, mat)


## Foreground dressing around the handcrafted sites: bushes and rocks break the
## empty lawn around the factory/farm/village and frame the first frame.
static func _dress_handcrafted_sites(root: Node3D, map_name: String) -> void:
	var centers: Array = []
	match map_name:
		"industrial":
			centers = [Vector2(-105.0, -98.0), Vector2(46.0, 68.0)]
		"village":
			centers = [Vector2(54.0, -96.0), Vector2(88.0, 52.0)]
		"steppe":
			centers = [Vector2(36.0, 128.0)]
		"wetlands":
			centers = [Vector2(-56.0, -118.0)]
		_:
			return
	var rock_mesh := FOLIAGE.make_canopy_mesh(5, 3, 0.30, 1.0, 1.2)
	var rock_mat := _mat(Color(0.44, 0.42, 0.38), 0.95)
	var rng := RandomNumberGenerator.new()
	for c in centers:
		var cc: Vector2 = c
		rng.seed = hash(map_name) + int(cc.x) * 31 + int(cc.y) * 17
		var rx: Array = []
		for _i in range(14):
			var a := rng.randf_range(0.0, TAU)
			var r := rng.randf_range(22.0, 56.0)
			var x: float = clampf(cc.x + cos(a) * r, -162.0, 162.0)
			var z: float = clampf(cc.y + sin(a) * r, -162.0, 162.0)
			if _hall_clear_zone(map_name, x, z) or _structure_clear_zone(map_name, x, z):
				continue
			var y := _height(map_name, x, z)
			var s := rng.randf_range(0.25, 0.65)
			rx.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU))
					.scaled(Vector3(s, s * 0.6, s)), Vector3(x, y + 0.05, z)))
		_multimesh(root, "SiteRocks_%d_%d" % [int(cc.x), int(cc.y)],
				rock_mesh, rock_mat, rx, false)


## Ground tint patches laid softly over the terrain on LOW+ presets to break
## grass/soil repetition without texture cost or batch merging.
static func _add_mobile_ground_patches(root: Node3D, map_name: String) -> void:
	var plans := {
		"steppe": [
			Vector2(-75.0, -95.0), Vector2(115.0, -110.0), Vector2(142.0, 35.0),
			Vector2(-135.0, -25.0), Vector2(30.0, 138.0), Vector2(-135.0, -135.0),
			Vector2(-35.0, 62.0), Vector2(140.0, -42.0), Vector2(-95.0, 118.0),
			Vector2(18.0, -48.0), Vector2(138.0, 132.0), Vector2(-148.0, 48.0),
		],
		"village": [
			Vector2(-52.0, -110.0), Vector2(95.0, 135.0), Vector2(142.0, 88.0),
			Vector2(-108.0, 118.0), Vector2(68.0, -138.0), Vector2(-95.0, -42.0),
			Vector2(-24.0, 28.0), Vector2(132.0, -24.0), Vector2(22.0, 138.0),
			Vector2(-68.0, 145.0), Vector2(148.0, 140.0), Vector2(-88.0, -135.0),
		],
		"industrial": [
			Vector2(-92.0, 132.0), Vector2(105.0, -118.0), Vector2(145.0, -38.0),
			Vector2(-145.0, -35.0), Vector2(-32.0, -132.0), Vector2(132.0, 128.0),
			Vector2(-18.0, 42.0), Vector2(118.0, 18.0), Vector2(-138.0, 88.0),
			Vector2(34.0, -82.0), Vector2(-68.0, -132.0), Vector2(148.0, -110.0),
		],
		"wetlands": [
			Vector2(-88.0, 132.0), Vector2(128.0, 135.0), Vector2(144.0, -28.0),
			Vector2(-142.0, -92.0), Vector2(24.0, -135.0), Vector2(-128.0, -22.0),
			Vector2(-32.0, 68.0), Vector2(132.0, -98.0), Vector2(18.0, 136.0),
			Vector2(-145.0, 86.0), Vector2(98.0, -24.0), Vector2(-62.0, -142.0),
		],
	}
	var tints := {
		"steppe": [Color(0.52, 0.46, 0.30, 0.14), Color(0.40, 0.42, 0.24, 0.12)],
		"village": [Color(0.44, 0.50, 0.26, 0.13), Color(0.52, 0.46, 0.30, 0.12)],
		"industrial": [Color(0.42, 0.40, 0.32, 0.14), Color(0.32, 0.36, 0.26, 0.12)],
		"wetlands": [Color(0.26, 0.38, 0.28, 0.14), Color(0.36, 0.34, 0.24, 0.12)],
	}
	var patch_tints: Array = tints.get(map_name, [Color(0.4, 0.4, 0.3, 0.12)])
	var wl := water_level(map_name)
	var placed := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 8821
	for i in range(plans.get(map_name, []).size()):
		var base: Vector2 = plans[map_name][i]
		var site := _patch_site(map_name, base)
		if site == Vector2.INF:
			continue
		var pw := rng.randf_range(26.0, 44.0)
		var pd := rng.randf_range(22.0, 38.0)
		var yaw := rng.randf_range(0.0, TAU)
		var ca := cos(yaw)
		var sa := sin(yaw)
		var tint: Color = patch_tints[i % patch_tints.size()]
		var cells := 4
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var colors := PackedColorArray()
		var idx := PackedInt32Array()
		var wet_hit := false
		for gz in range(cells + 1):
			var nz := float(gz) / float(cells) * 2.0 - 1.0
			for gx in range(cells + 1):
				var nx := float(gx) / float(cells) * 2.0 - 1.0
				var lx := nx * pw * 0.5
				var lz := nz * pd * 0.5
				var wx := site.x + lx * ca - lz * sa
				var wz := site.y + lx * sa + lz * ca
				var wy := mesh_surface_height(map_name, wx, wz)
				if wy < wl + 0.35:
					wet_hit = true
				verts.append(Vector3(wx, wy + 0.05, wz))
				norms.append(Vector3.UP)
				var radial := clampf(1.0 - (nx * nx + nz * nz), 0.0, 1.0)
				colors.append(Color(tint.r, tint.g, tint.b, tint.a * radial * radial))
		if wet_hit and placed >= 4:
			continue
		for gz in range(cells):
			for gx in range(cells):
				var a := gz * (cells + 1) + gx
				idx.append_array([a, a + 1, a + cells + 1,
						a + 1, a + cells + 2, a + cells + 1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		mat.roughness = 0.98
		mat.metallic = 0.0
		mat.metallic_specular = 0.14
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.disable_receive_shadows = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.name = "MobileGroundPatch%d" % placed
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("no_batch", true)
		root.add_child(mi)
		placed += 1
	print("[MobilePatches] ", map_name, " placed=", placed)


static func _patch_site(map_name: String, base: Vector2) -> Vector2:
	var water := water_level(map_name)
	for ring in range(0, 8):
		var ring_r := 14.0 * float(ring)
		var steps := 1 if ring == 0 else 10
		for i in range(steps):
			var a := TAU * float(i) / float(steps) + float(ring) * 0.6
			var c := base + Vector2(cos(a), sin(a)) * ring_r
			if absf(c.x) > 155.0 or absf(c.y) > 155.0:
				continue
			if _hall_clear_zone(map_name, c.x, c.y) \
					or _structure_clear_zone(map_name, c.x, c.y):
				continue
			if mesh_surface_height(map_name, c.x, c.y) <= water + 0.20:
				continue
			return c
	# Deterministic fallback so >= 8 patches always spawn inside compact bounds.
	var fb := Vector2(clampf(base.x, -155.0, 155.0), clampf(base.y, -155.0, 155.0))
	if not _hall_clear_zone(map_name, fb.x, fb.y) and mesh_surface_height(map_name, fb.x, fb.y) > water - 0.1:
		return fb
	return Vector2.INF


static func _add_wall_decals(root: Node3D, map_name: String) -> void:
	if map_name == "promzona_plavni":
		return
	# Procedural smooth gradients, not the low-res decal bitmaps: the PNGs read
	# as blocky pixels once stretched over a wide facade.
	var rust := _rust_streak_tex()
	var crack := _crack_streak_tex()
	if rust == null:
		return
	var spots: Array = []
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if site.is_empty():
		return
	var hc: Vector2 = site["center"]
	var hz_front: float = hc.y - float((site["half"] as Vector2).y) * 0.68
	var base_gy: float = _height(map_name, hc.x, hc.y)
	spots = [
		Vector3(hc.x - 28.0, base_gy + 3.5, hz_front),
		Vector3(hc.x, base_gy + 7.5, hz_front),
		Vector3(hc.x + 28.0, base_gy + 3.5, hz_front),
	]
	if map_name == "industrial":
		var fy := _height("industrial", -105.0, -98.0)
		spots.append_array([
			Vector3(-122.0, fy + 3.8, -84.0),
			Vector3(-105.0, fy + 8.0, -84.0),
			Vector3(-88.0, fy + 3.0, -84.0),
		])
	for i in range(spots.size()):
		var q := QuadMesh.new()
		q.size = Vector2(7.0, 4.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = rust if i % 2 == 0 else crack
		mat.albedo_color = Color(0.85, 0.85, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.disable_receive_shadows = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var mi := MeshInstance3D.new()
		mi.name = "Decal%d" % i
		mi.mesh = q
		mi.material_override = mat
		mi.position = spots[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


# ===========================================================================
#  Materials
static func _ground_material(map_name: String) -> ShaderMaterial:
	# Photoreal four-layer PBR terrain.  The shader blends grass / dirt / rock /
	# mud by slope, height above water and the per-vertex macro mask, so every
	# map shares one draw call per chunk instead of a stack of overlay decals.
	#
	# The low-end presets use a cut-down variant: four texture fetches instead
	# of fourteen and no fBm.  Fragment cost, not geometry, is what limits the
	# integrated Intel GPUs, and the difference is invisible from FPV altitude.
	var mat := ShaderMaterial.new()
	var flat := false
	var use_lite := false
	var qa_shader := OS.get_environment("QA_TERRAIN_SHADER").to_lower()
	if qa_shader == "flat":
		flat = true
		use_lite = false
	elif qa_shader == "lite":
		flat = false
		use_lite = true
	elif qa_shader == "full":
		flat = false
		use_lite = false
	else:
		# Use full rich PBR terrain on Medium/High; use lite on Low preset
		var quality := QualityManager.get_active_level()
		use_lite = (quality == QualityManager.Level.LOW)
	if flat:
		mat.shader = load("res://shaders/terrain_flat.gdshader")
	else:
		mat.shader = load("res://shaders/terrain_pbr_lite.gdshader" if use_lite
				else "res://shaders/terrain_pbr.gdshader")
	# All variants share the public parameter names but some omit the normal
	# maps, so only set uniforms that actually exist.
	var uniforms := {}
	for entry in mat.shader.get_shader_uniform_list():
		uniforms[String(entry["name"])] = true
	if flat and uniforms.has("ground_albedo"):
		var flat_tex := load("res://Assets/textures/terrain/grass_albedo.png") as Texture2D
		if flat_tex != null:
			mat.set_shader_parameter("ground_albedo", flat_tex)
	for layer in ["grass", "dirt", "rock", "mud"]:
		for suffix in ["albedo", "normal"]:
			var path := "res://Assets/textures/terrain/%s_%s.png" % [layer, suffix]
			var tex := load(path) as Texture2D
			if tex != null:
				var param := "%s_%s" % [layer, suffix]
				if uniforms.has(param):
					mat.set_shader_parameter(param, tex)
			else:
				push_warning("[FrontlineTerrain] missing terrain texture: " + path)

	var cfg := {
		"steppe": {
			"grass_tint": Color(0.74, 0.80, 0.48),
			"dirt_tint": Color(0.88, 0.74, 0.56),
			"rock_tint": Color(0.92, 0.88, 0.80),
			"mud_tint": Color(0.72, 0.66, 0.52),
			"map_edge_tint": Color(0.36, 0.33, 0.17),
			"detail_scale": 0.26,
			"macro_scale": 0.014,
			"grass_bias": 0.12,
			"macro_contrast": 0.28,
			"normal_strength": 1.05,
		},
		"village": {
			"grass_tint": Color(0.72, 0.86, 0.46),
			"dirt_tint": Color(0.82, 0.70, 0.54),
			"rock_tint": Color(0.90, 0.87, 0.80),
			"mud_tint": Color(0.60, 0.56, 0.42),
			"map_edge_tint": Color(0.275, 0.31, 0.155),
			"detail_scale": 0.28,
			"macro_scale": 0.02,
			"grass_bias": 0.30,
			"macro_contrast": 0.30,
			"normal_strength": 1.1,
		},
		"industrial": {
			"grass_tint": Color(0.56, 0.72, 0.38),
			"dirt_tint": Color(0.76, 0.68, 0.52),
			"rock_tint": Color(0.92, 0.90, 0.84),
			"mud_tint": Color(0.70, 0.68, 0.58),
			"map_edge_tint": Color(0.25, 0.265, 0.20),
			"detail_scale": 0.30,
			"macro_scale": 0.016,
			"grass_bias": 0.35,
			"macro_contrast": 0.26,
			"normal_strength": 1.0,
		},
		"wetlands": {
			"grass_tint": Color(0.56, 0.76, 0.40),
			"dirt_tint": Color(0.70, 0.66, 0.50),
			"rock_tint": Color(0.82, 0.84, 0.76),
			"mud_tint": Color(0.56, 0.60, 0.42),
			"map_edge_tint": Color(0.185, 0.23, 0.13),
			"detail_scale": 0.26,
			"macro_scale": 0.018,
			"grass_bias": 0.20,
			"macro_contrast": 0.36,
			"normal_strength": 1.0,
		},
		"promzona_plavni": {
			"grass_tint": Color(0.42, 0.58, 0.30),
			"dirt_tint": Color(0.72, 0.65, 0.52),
			"rock_tint": Color(0.84, 0.85, 0.78),
			"mud_tint": Color(0.54, 0.57, 0.42),
			"map_edge_tint": Color(0.20, 0.25, 0.15),
			"detail_scale": 0.34,
			"macro_scale": 0.018,
			"grass_bias": 0.24,
			"macro_contrast": 0.38,
			"normal_strength": 1.15,
		},
	}
	var conf: Dictionary = cfg.get(map_name, cfg["steppe"])
	if (OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")) \
			and not OS.has_environment("QA_NO_MOBILE_PALETTE"):
		conf = _mobile_ground_palette(map_name, conf)
	for key in conf:
		if uniforms.has(key):
			mat.set_shader_parameter(key, conf[key])
	if uniforms.has("map_edge_start"):
		var edge_start := 920.0 if map_name == "promzona_plavni" else 176.0
		mat.set_shader_parameter("map_edge_start",
				edge_start if _is_mobile_platform() else 1000.0)
	if uniforms.has("map_edge_end"):
		var edge_end := 1120.0 if map_name == "promzona_plavni" else _outer_half(map_name)
		mat.set_shader_parameter("map_edge_end",
				edge_end if _is_mobile_platform() else 1100.0)

	var wl := water_level(map_name)
	mat.set_shader_parameter("wet_height", wl)
	mat.set_shader_parameter("mud_amount", 0.0)
	if map_name == "village":
		mat.set_shader_parameter("mud_amount", 0.26)
		mat.set_shader_parameter("wet_falloff", 2.2)
	elif map_name == "wetlands":
		mat.set_shader_parameter("mud_amount", 0.92)
		mat.set_shader_parameter("wet_falloff", 5.5)
	elif map_name == "promzona_plavni":
		mat.set_shader_parameter("mud_amount", 0.68)
		mat.set_shader_parameter("wet_falloff", 4.8)
	else:
		mat.set_shader_parameter("wet_falloff", 4.0)
	# Procedural puddles on flat soil / road, wet shoreline band width and the
	# far (~210 m) macro variation that hides texture repeat from altitude.
	var puddles := {"steppe": 0.14, "village": 0.24, "industrial": 0.32,
			"wetlands": 0.36, "promzona_plavni": 0.40}
	var shores := {"village": 0.60, "wetlands": 0.95, "promzona_plavni": 1.25}
	if uniforms.has("puddle_amount"):
		mat.set_shader_parameter("puddle_amount", float(puddles.get(map_name, 0.18)))
	if uniforms.has("shore_width"):
		mat.set_shader_parameter("shore_width", float(shores.get(map_name, 0.65)))
	if uniforms.has("shore_wetness_boost"):
		mat.set_shader_parameter("shore_wetness_boost", 1.0 if map_name == "promzona_plavni" else 0.0)
	if uniforms.has("far_macro_strength"):
		mat.set_shader_parameter("far_macro_strength",
				0.62 if map_name == "promzona_plavni" else 0.55)
	if uniforms.has("cloud_shadow_strength"):
		# The drifting cloud term is pure arithmetic in the fragment shader: no
		# texture reads and no extra draw calls.  Desktop presets previously
		# left it at zero, which made the open maps look flat and static under
		# the baked sky; a light, per-map amount restores large-scale motion
		# without touching frame time.  Phones keep the denser values.
		var cs := 0.0
		if _is_mobile_platform():
			cs = 0.16
			match map_name:
				"steppe", "village":
					cs = 0.18
				"industrial":
					cs = 0.10
				"wetlands":
					cs = 0.09
		else:
			match map_name:
				"steppe":
					cs = 0.14
				"village":
					cs = 0.12
				"industrial":
					cs = 0.08
				"wetlands":
					cs = 0.11
		mat.set_shader_parameter("cloud_shadow_strength", cs)
	return mat


## Mobile-only colour grading of existing terrain textures. No new texture or
## shader samples are introduced; each map keeps its authored surface layers.
static func _mobile_ground_palette(map_name: String, source: Dictionary) -> Dictionary:
	var conf := source.duplicate(true)
	match map_name:
		"steppe":
			conf["grass_tint"] = Color(0.78, 0.76, 0.51)
			conf["macro_contrast"] = 0.34
		"village":
			conf["grass_tint"] = Color(0.67, 0.80, 0.45)
			conf["macro_contrast"] = 0.34
		"industrial":
			conf["grass_tint"] = Color(0.58, 0.65, 0.44)
			conf["dirt_tint"] = Color(0.70, 0.64, 0.56)
			conf["macro_contrast"] = 0.32
		"wetlands":
			conf["grass_tint"] = Color(0.49, 0.68, 0.44)
			conf["mud_tint"] = Color(0.49, 0.56, 0.45)
			conf["macro_contrast"] = 0.38
		"promzona_plavni":
			conf["grass_tint"] = Color(0.42, 0.58, 0.30)
			conf["macro_contrast"] = 0.38
			conf["dirt_tint"] = Color(0.68, 0.64, 0.53)
			conf["mud_tint"] = Color(0.47, 0.54, 0.42)
			conf["macro_contrast"] = 0.36
	return conf


## Mobile-only colour-coded navigation masts. Three per frontline map, placed
## on clear ground between the authored landmarks. Each mast is collidable, cheap
## (a handful of boxes plus one unshaded beacon light) and reserves its ground so
## later scatter passes keep it readable.
static func _build_mobile_beacons(root: Node3D, map_name: String) -> void:
	var specs := {
		"steppe": [
			Vector2(125.0, 145.0), Vector2(142.0, -55.0), Vector2(-135.0, 62.0),
		],
		"village": [
			Vector2(138.0, 138.0), Vector2(-108.0, -125.0), Vector2(18.0, -142.0),
		],
		"industrial": [
			Vector2(138.0, 132.0), Vector2(-135.0, -132.0), Vector2(138.0, -132.0),
		],
		"wetlands": [
			Vector2(138.0, 132.0), Vector2(-138.0, 28.0), Vector2(-28.0, 142.0),
		],
	}
	var lights := [Color(0.95, 0.26, 0.18), Color(1.0, 0.62, 0.16),
			Color(0.24, 0.85, 0.46)]
	var placed := 0
	for i in range(specs.get(map_name, []).size()):
		var site: Vector2 = _resolve_mobile_beacon_site(map_name,
				specs[map_name][i])
		if site.x < -900.0:
			if OS.has_environment("DRONE_BEACON_DEBUG"):
				print("[MobileBeacons] ", map_name, " rejected ",
						specs[map_name][i])
			continue
		_add_mobile_beacon(root, map_name, site, lights[i % lights.size()])
		placed += 1
	print("[MobileBeacons] ", map_name, " placed=", placed)


static func _resolve_mobile_beacon_site(map_name: String, base: Vector2) -> Vector2:
	for ring in range(0, 10):
		var radius := 0.0 if ring == 0 else 16.0 * float(ring)
		var steps := 1 if ring == 0 else 16
		for i in range(steps):
			var a := TAU * float(i) / float(steps) + float(ring) * 0.31
			var p := base + Vector2(cos(a), sin(a)) * radius
			if _is_clear_beacon_site(map_name, p.x, p.y):
				return p
	return Vector2(-9999.0, -9999.0)


static func _is_clear_beacon_site(map_name: String, x: float, z: float) -> bool:
	if absf(x) > 158.0 or absf(z) > 158.0:
		return false
	if _hall_clear_zone(map_name, x, z) or _structure_clear_zone(map_name, x, z) \
			or _farm_clear_zone(map_name, x, z):
		return false
	var water := float(water_level(map_name))
	var ground := float(mesh_surface_height(map_name, x, z))
	if ground < water + 1.2:
		return false
	var e := 6.0
	var h0 := float(mesh_surface_height(map_name, x - e, z))
	var h1 := float(mesh_surface_height(map_name, x + e, z))
	var h2 := float(mesh_surface_height(map_name, x, z - e))
	var h3 := float(mesh_surface_height(map_name, x, z + e))
	if maxf(maxf(h0, h1), maxf(h2, h3)) - minf(minf(h0, h1), minf(h2, h3)) > 7.5:
		return false
	if _road_factor(map_name, x, z) >= 0.22:
		return false
	return true


static func _tag_signature_landmark(node: Node3D, id: String) -> void:
	if node == null:
		return
	node.add_to_group("map_signature_landmark")
	node.set_meta("landmark_id", id)


## Three unique signature hero landmarks per map, reserved through the shared
## structure registry so they maintain wide flight corridors and sit inside ±158 m.
static func _build_mobile_hero_landmarks(root: Node3D, map_name: String) -> void:
	var specs := {
		"steppe": [
			["wind_turbine", Vector2(-110.0, 95.0)],
			["fuel_depot", Vector2(132.0, -110.0)],
			["silo_bank", Vector2(-128.0, -28.0)],
		],
		"village": [
			["grain_elevator", Vector2(-72.0, -125.0)],
			["church", Vector2(-75.0, -45.0)],
			["market_stalls", Vector2(138.0, -115.0)],
		],
		"industrial": [
			["flare_stack", Vector2(138.0, -95.0)],
			["pipe_rack", Vector2(-118.0, 118.0)],
			["water_cistern", Vector2(-128.0, 32.0)],
		],
		"wetlands": [
			["lighthouse", Vector2(135.0, 115.0)],
			["boathouse", Vector2(-122.0, 112.0)],
			["pier_house", Vector2(-95.0, -45.0)],
		],
		"promzona_plavni": [
			["flare_stack", Vector2(138.0, -120.0)],
			["pipe_rack", Vector2(-150.0, -300.0)],
			["boathouse", Vector2(-120.0, 200.0)],
			["lighthouse", Vector2(155.0, 230.0)],
		],
	}
	var list: Array = specs.get(map_name, [])
	for entry in list:
		var site := _reserve_near_site(root, map_name, entry[1], 14.0, 28.0, false)
		if site == Vector2.INF:
			site = _reserve_near_site(root, map_name, entry[1], 12.0, 25.0, false)
		if site == Vector2.INF:
			site = _poi_site(map_name, entry[1])
		match String(entry[0]):
			"wind_turbine":
				_add_mobile_wind_turbine(root, map_name, site)
			"fuel_depot":
				_add_mobile_fuel_depot(root, map_name, site)
			"grain_elevator":
				_add_mobile_grain_elevator(root, map_name, site)
			"church":
				_add_mobile_church(root, map_name, site)
			"flare_stack":
				_add_mobile_flare_stack(root, map_name, site)
			"pipe_rack":
				_add_mobile_pipe_rack(root, map_name, site)
			"lighthouse":
				_add_mobile_lighthouse(root, map_name, site)
			"boathouse":
				_add_mobile_boathouse(root, map_name, site)
			"silo_bank":
				_add_mobile_silo_bank(root, map_name, site)
			"market_stalls":
				_add_mobile_market_stalls(root, map_name, site)
			"water_cistern":
				_add_mobile_water_cistern(root, map_name, site)
			"pier_house":
				_add_mobile_pier_house(root, map_name, site)
		if root.get_child_count() > 0:
			var hero_node := root.get_child(root.get_child_count() - 1) as Node3D
			_tag_signature_landmark(hero_node, "hero_" + String(entry[0]))
		_poi_positions.append(site)
		add_contact_shadow(root, map_name, site, 14.0, "MobileHero_" + String(entry[0]))
		print("[MobileHero] ", map_name, " ", entry[0], " at ", site)


static func _add_mobile_fuel_depot(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := _height(map_name, p.x, p.y)
	var node := Node3D.new()
	node.name = "MobileHero2_FuelDepot"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var concrete := _pbr("hall_concrete", Color(0.54, 0.53, 0.50), 0.24)
	var tank := _pbr("hall_rust", Color(0.66, 0.50, 0.38), 0.28)
	var pipe := _pbr("steel", Color(0.60, 0.62, 0.60), 0.3)
	_add_box(node, Vector3(0.0, 0.16, 0.0), Vector3(12.0, 0.32, 9.0), concrete)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_cylinder(node, Vector3(sx * 4.0, 3.8, sz * 2.8), 1.7, 7.2, tank)
	_add_cylinder(node, Vector3(0.0, 1.6, 0.0), 0.35, 10.0, pipe, PI * 0.5, true)
	_add_box(node, Vector3(4.4, 2.0, 0.0), Vector3(0.9, 0.5, 6.0), pipe, 0.0, true)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_church(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := _height(map_name, p.x, p.y)
	var node := Node3D.new()
	node.name = "MobileHero2_Church"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var white := _pbr("hall_concrete", Color(0.86, 0.86, 0.82), 0.2)
	var roof := _pbr("hall_rust", Color(0.62, 0.30, 0.22), 0.3)
	var stone := _pbr("hall_concrete", Color(0.70, 0.68, 0.62), 0.26)
	_add_box(node, Vector3(0.0, 4.0, 0.0), Vector3(8.0, 7.6, 5.6), white)
	_add_prism(node, Vector3(0.0, 8.2, 0.0), Vector3(9.4, 3.6, 7.0), roof)
	_add_box(node, Vector3(0.0, 10.4, -3.0), Vector3(3.0, 4.2, 2.6), white)
	_add_prism(node, Vector3(0.0, 13.0, -3.0), Vector3(4.4, 2.4, 4.0), roof)
	_add_box(node, Vector3(0.0, 12.2, -4.6), Vector3(0.16, 2.6, 0.16), stone, 0.0, true)
	_add_box(node, Vector3(0.0, 11.6, -4.6), Vector3(1.2, 0.16, 0.16), stone, 0.0, true)
	_keep_poi_detail(node, 1200.0)


static var _shared_landmarks_cache: Dictionary = {}
static var _forge_scene_cache: Dictionary = {}


static func _get_shared_landmark_mesh(mesh_name: String) -> Mesh:
	if _shared_landmarks_cache.is_empty():
		var path := "res://Assets/maps/airport_landmarks.glb"
		if ResourceLoader.exists(path):
			var packed := load(path) as PackedScene
			if packed != null:
				var inst := packed.instantiate()
				if inst != null:
					for child in inst.find_children("*", "MeshInstance3D", true, false):
						var mi := child as MeshInstance3D
						if mi != null and mi.mesh != null:
							_shared_landmarks_cache[String(mi.name)] = mi.mesh.duplicate()
					inst.free()
	return _shared_landmarks_cache.get(mesh_name) as Mesh


static func _instantiate_sculpted_glb(parent: Node3D, glb_path: String,
		pbr_kind: String = "hall_metal", tint: Color = Color(1.12, 1.10, 1.06),
		local_pos: Vector3 = Vector3.ZERO, yaw: float = 0.0,
		scale_vec: Vector3 = Vector3.ONE, add_col: bool = true) -> Node3D:
	if not _forge_scene_cache.has(glb_path):
		_forge_scene_cache[glb_path] = load(glb_path) as PackedScene if ResourceLoader.exists(glb_path) else null
	var packed := _forge_scene_cache.get(glb_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = local_pos
	inst.rotation.y = yaw
	inst.scale = scale_vec
	parent.add_child(inst)
	var ref_pbr := _pbr(pbr_kind, Color.WHITE, 0.28)
	var has_body := not inst.find_children("*", "StaticBody3D", true, false).is_empty()
	var meshes: Array[MeshInstance3D] = []
	if inst is MeshInstance3D:
		meshes.append(inst as MeshInstance3D)
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		meshes.append(c as MeshInstance3D)
	for mi in meshes:
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name).to_lower()
		if nm.contains("-col") or nm.contains("-convcol"):
			mi.visible = false
			continue
		mi.set_meta("no_batch", true)
		for s in range(mi.mesh.get_surface_count()):
			var src_mat := mi.get_surface_override_material(s)
			if src_mat == null:
				src_mat = mi.mesh.surface_get_material(s)
			var sm := src_mat as StandardMaterial3D
			if sm != null and sm.albedo_texture != null:
				# Forge GLBs carry baked albedo textures (and no vertex colors): preserve their
				# baked albedo and enhance with triplanar normal/roughness relief.
				var ench := sm.duplicate() as StandardMaterial3D
				ench.cull_mode = BaseMaterial3D.CULL_DISABLED
				if ref_pbr != null:
					if ref_pbr.normal_enabled and ref_pbr.normal_texture != null and not ench.normal_enabled:
						ench.normal_enabled = true
						ench.normal_texture = ref_pbr.normal_texture
						ench.normal_scale = 0.85
					if ref_pbr.roughness_texture != null and ench.roughness_texture == null:
						ench.roughness_texture = ref_pbr.roughness_texture
				mi.set_surface_override_material(s, ench)
			elif ref_pbr != null:
				mi.set_surface_override_material(s, ref_pbr)
		if add_col and not has_body:
			var shape := mi.mesh.create_trimesh_shape()
			if shape != null:
				var body := StaticBody3D.new()
				body.name = "SculptedCol"
				body.collision_layer = 1
				body.collision_mask = 1
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
				mi.add_child(body)
	for b in inst.find_children("*", "StaticBody3D", true, false):
		var sb := b as StaticBody3D
		if sb != null:
			sb.collision_layer = 1
			sb.collision_mask = 1
	return inst


static func _add_mobile_pipe_rack(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 20.0, 8.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero2_PipeRack"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var forged := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/industrial_10_pipe_rack_overpass.glb",
			"hall_metal", Color(1.14, 1.12, 1.08))
	if forged == null:
		var steel := _pbr("hall_metal", Color(0.62, 0.64, 0.62), 0.24)
		var rust := _pbr("hall_rust", Color(0.60, 0.44, 0.32), 0.3)
		_add_box(node, Vector3(0.0, 0.12, 0.0), Vector3(20.0, 0.24, 6.0), steel)
		_add_cylinder(node, Vector3(0.0, 8.4, 0.0), 0.5, 20.6, rust, PI * 0.5)
	ground_node_to_terrain(node, map_name, 0.18)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_boathouse(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 10.0, 8.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero2_Boathouse"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var forged := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/swamp_07_flooded_bunker_stilts.glb",
			"wood", Color(1.12, 1.08, 1.02))
	if forged == null:
		var wood := _pbr("wood", Color(0.62, 0.50, 0.36), 0.3)
		_add_box(node, Vector3(0.0, 2.0, 0.0), Vector3(8.0, 0.24, 5.4), wood)
	ground_node_to_terrain(node, map_name, 0.20)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_silo_bank(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 14.0, 8.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero3_SiloBank"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var concrete := _pbr("hall_concrete", Color(0.66, 0.64, 0.58), 0.22)
	var silo := _pbr("hall_metal", Color(0.72, 0.70, 0.62), 0.2)
	var rust := _pbr("hall_rust", Color(0.70, 0.52, 0.40), 0.26)
	_add_box(node, Vector3(0.0, 0.16, 0.0), Vector3(13.0, 0.32, 6.0), concrete)
	for i in range(4):
		_add_cylinder(node, Vector3(-4.5 + float(i) * 3.0, 6.2, 0.0), 1.5, 11.6, silo)
		_add_cylinder(node, Vector3(-4.5 + float(i) * 3.0, 12.1, 0.0), 1.56, 0.5, rust, 0.0, true)
	_add_cylinder(node, Vector3(0.0, 4.6, 0.0), 0.3, 10.0, rust, PI * 0.5, true)
	ground_node_to_terrain(node, map_name, 0.18)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_market_stalls(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 14.0, 10.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero3_MarketStalls"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var wood := _pbr("wood", Color(0.58, 0.46, 0.32), 0.3)
	var awning := _pbr("hall_paint", Color(0.70, 0.26, 0.22), 0.3)
	var awning2 := _pbr("hall_paint", Color(0.24, 0.44, 0.62), 0.3)
	for row in range(2):
		for i in range(3):
			var bx := -5.0 + float(i) * 5.0
			var bz := -2.5 + float(row) * 5.0
			_add_box(node, Vector3(bx, 0.15, bz), Vector3(3.8, 0.3, 3.8), wood)
			for side in [-1.0, 1.0]:
				_add_box(node, Vector3(bx + side * 1.7, 1.15, bz), Vector3(0.15, 2.0, 3.8), wood)
			_add_prism(node, Vector3(bx, 1.8, bz), Vector3(4.2, 0.8, 4.2),
					awning if (i + row) % 2 == 0 else awning2)
	ground_node_to_terrain(node, map_name, 0.16)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_water_cistern(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 9.0, 9.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero3_WaterCistern"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var forged := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/steppe_23_rozhnovsky_tower_standing.glb",
			"hall_metal", Color(1.12, 1.12, 1.10))
	if forged == null:
		var steel := _pbr("hall_metal", Color(0.62, 0.64, 0.64), 0.2)
		_add_cylinder(node, Vector3(0.0, 7.0, 0.0), 3.0, 13.0, steel)
	ground_node_to_terrain(node, map_name, 0.20)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_pier_house(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 14.0, 10.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero3_PierHouse"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var forged := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/swamp_15_abandoned_hydro_lock.glb",
			"hall_concrete", Color(1.12, 1.10, 1.06))
	if forged == null:
		var wood := _pbr("wood", Color(0.52, 0.42, 0.28), 0.3)
		_add_box(node, Vector3(0.0, 1.9, 0.0), Vector3(13.0, 0.3, 6.2), wood)
	ground_node_to_terrain(node, map_name, 0.20)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_wind_turbine(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 8.0, 8.0, 0.0) - 0.20
	var node := Node3D.new()
	node.name = "MobileHero_WindTurbine"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var concrete := _pbr("hall_concrete", Color(0.52, 0.52, 0.48), 0.22)
	var steel := _pbr("hall_metal", Color(0.72, 0.76, 0.78), 0.18)
	_add_box(node, Vector3(0.0, 0.35, 0.0), Vector3(6.0, 0.7, 6.0), concrete)
	_add_cylinder(node, Vector3(0.0, 14.5, 0.0), 0.9, 27.6, steel)
	var nacelle := _add_box(node, Vector3(0.0, 29.2, 0.6), Vector3(1.6, 1.7, 4.6), steel)
	_keep_poi_detail(nacelle)
	var blade_mat := _pbr("steel", Color(0.82, 0.85, 0.84), 0.24)
	for i in range(3):
		var yaw := TAU * float(i) / 3.0
		var blade := _add_box(node, Vector3(cos(yaw) * 7.4, 29.2, 0.6 + sin(yaw) * 7.4),
				Vector3(0.5, 0.34, 13.6), blade_mat, 0.0, true)
		blade.rotation.y = -yaw
		_keep_poi_detail(blade, 900.0)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_grain_elevator(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 12.0, 8.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero_GrainElevator"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	var concrete := _pbr("hall_concrete", Color(0.62, 0.60, 0.55), 0.24)
	var rust := _pbr("hall_rust", Color(0.72, 0.55, 0.42), 0.26)
	var silo := _pbr("hall_metal", Color(0.58, 0.62, 0.60), 0.2)
	for i in range(3):
		_add_cylinder(node, Vector3(-3.4 + float(i) * 3.4, 7.6, 0.0), 2.1, 14.2, silo)
		var cap := _add_cylinder(node, Vector3(-3.4 + float(i) * 3.4, 14.9, 0.0),
				2.15, 0.6, rust, 0.0, true)
		_keep_poi_detail(cap)
	_add_box(node, Vector3(0.0, 15.4, 0.0), Vector3(11.6, 3.6, 5.4), concrete)
	_add_box(node, Vector3(0.0, 15.4, 3.2), Vector3(1.0, 2.6, 1.0), rust, 0.0, true)
	_add_cylinder(node, Vector3(0.0, 9.2, 0.0), 0.5, 8.0, rust, 0.0, true)
	ground_node_to_terrain(node, map_name, 0.20)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_flare_stack(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 8.0, 8.0, 0.0)
	var node := Node3D.new()
	node.name = "MobileHero_FlareStack"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	# Sculpted industrial smokestack + lattice derrick tower + burner shroud
	var stack_inst := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/industrial_03_smokestack_breached_flue.glb",
			"hall_concrete", Color(1.12, 1.10, 1.06))
	ground_node_to_terrain(node, map_name, 0.22)
	var stack_top_y := 33.4
	if stack_inst != null:
		var stack_bb := _node_world_aabb(stack_inst)
		if stack_bb.size.y > 1.0:
			stack_top_y = stack_bb.end.y - node.global_position.y
	var steel := _pbr("hall_metal", Color(0.48, 0.50, 0.52), 0.28)
	var rust := _pbr("hall_rust", Color(0.62, 0.38, 0.24), 0.30)
	# Burner tip assembly & wind shroud crown seated flush onto smokestack mouth
	_add_cylinder(node, Vector3(0.0, stack_top_y - 0.15, 0.0), 1.05, 1.4, steel, 0.0, true)
	_add_cylinder(node, Vector3(0.0, stack_top_y + 0.85, 0.0), 0.52, 1.2, rust, 0.0, true)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.58, 0.18)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.46, 0.10)
	flame_mat.emission_energy_multiplier = 2.6
	var flame := MeshInstance3D.new()
	flame.name = "FlareFlame"
	var flame_cone := CylinderMesh.new()
	flame_cone.top_radius = 0.08
	flame_cone.bottom_radius = 0.65
	flame_cone.height = 1.65
	flame_cone.radial_segments = 10
	flame.mesh = flame_cone
	flame.material_override = flame_mat
	flame.position = Vector3(0.0, stack_top_y + 1.85, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.set_meta("no_batch", true)
	node.add_child(flame)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_lighthouse(root: Node3D, map_name: String, p: Vector2) -> void:
	var gy := footprint_min_height(map_name, p, 8.0, 8.0, 0.0) - 0.22
	var node := Node3D.new()
	node.name = "MobileHero_Lighthouse"
	node.position = Vector3(p.x, gy, p.y)
	root.add_child(node)
	# Adjacent marsh boardwalk keeper pavilion, grounded cleanly at its own terrain spot
	var pav_site := p + Vector2(20.5, 5.0)
	var pav_y := footprint_min_height(map_name, pav_site, 10.0, 8.0, 0.15) - 0.22
	var pav := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/swamp_22_marsh_boardwalk_tower.glb",
			"wood", Color(1.06, 1.04, 1.00), Vector3(20.5, pav_y - gy, 5.0), 0.15,
			Vector3.ONE * 0.85)
	ground_node_to_terrain(pav, map_name, 0.22)
	register_structure_exclusion(pav_site, Vector2(10.0, 8.0), 12.0)
	var tower_mesh := _get_shared_landmark_mesh("NavBeaconTower")
	var tower_mat := _pbr("hall_metal", Color.WHITE, 0.26)
	if tower_mesh != null and tower_mat != null:
		var t_mat := tower_mat.duplicate() as StandardMaterial3D
		t_mat.albedo_texture = null
		t_mat.albedo_color = Color(1.08, 1.07, 1.04)
		t_mat.uv1_triplanar = true
		t_mat.uv1_world_triplanar = true
		t_mat.vertex_color_use_as_albedo = true
		var t_mi := MeshInstance3D.new()
		t_mi.name = "LighthouseLatticeMast"
		t_mi.mesh = tower_mesh
		t_mi.material_override = t_mat
		t_mi.scale = Vector3(1.15, 0.85, 1.15)
		t_mi.set_meta("no_batch", true)
		node.add_child(t_mi)
		# Solid lattice-mast collider (multi-surface authored mesh).
		var mast_body := StaticBody3D.new()
		mast_body.name = "LighthouseMastCollision"
		mast_body.collision_layer = 1
		mast_body.collision_mask = 1
		_add_mesh_collision(mast_body, t_mi)
		node.add_child(mast_body)
	var band := _pbr("hall_rust", Color(0.68, 0.24, 0.18), 0.24)
	var dark_steel := _pbr("hall_metal", Color(0.28, 0.30, 0.32), 0.28)
	# Lantern cupola gallery, mullions & conical copper roof cap at y = 21.6..23.6 m
	_add_cylinder(node, Vector3(0.0, 21.5, 0.0), 1.65, 0.35, band, 0.0, true)
	for i in range(6):
		var ang := TAU * float(i) / 6.0
		_add_box(node, Vector3(cos(ang) * 0.95, 22.35, sin(ang) * 0.95),
				Vector3(0.10, 1.35, 0.10), dark_steel, ang, true)
	var cupola := CylinderMesh.new()
	cupola.top_radius = 0.08
	cupola.bottom_radius = 1.45
	cupola.height = 0.95
	cupola.radial_segments = 12
	var cup_mi := MeshInstance3D.new()
	cup_mi.name = "LighthouseCupolaRoof"
	cup_mi.mesh = cupola
	cup_mi.material_override = band
	cup_mi.position = Vector3(0.0, 23.45, 0.0)
	cup_mi.set_meta("no_batch", true)
	node.add_child(cup_mi)
	var cupola_body := StaticBody3D.new()
	cupola_body.name = "LighthouseCupolaCollision"
	cupola_body.collision_layer = 1
	cupola_body.collision_mask = 1
	_add_mesh_collision(cupola_body, cup_mi)
	node.add_child(cupola_body)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color(0.20, 0.95, 0.55)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.16, 0.90, 0.50)
	lamp_mat.emission_energy_multiplier = 2.4
	var lamp := MeshInstance3D.new()
	lamp.name = "LighthouseLamp"
	var lamp_mesh := CylinderMesh.new()
	lamp_mesh.top_radius = 0.48
	lamp_mesh.bottom_radius = 0.48
	lamp_mesh.height = 0.95
	lamp_mesh.radial_segments = 12
	lamp.mesh = lamp_mesh
	lamp.material_override = lamp_mat
	lamp.position = Vector3(0.0, 22.35, 0.0)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.set_meta("no_batch", true)
	node.add_child(lamp)
	_keep_poi_detail(node, 1200.0)


static func _add_mobile_beacon(root: Node3D, map_name: String, p: Vector2,
		light_color: Color) -> void:
	var gy := _height(map_name, p.x, p.y)
	var node := Node3D.new()
	node.name = "MobileBeacon_%s_%d_%d" % [map_name, int(p.x), int(p.y)]
	root.add_child(node)
	var mast_mesh := _get_shared_landmark_mesh("NavBeaconTower")
	var base_pbr := _pbr("hall_metal", Color.WHITE, 0.28)
	if mast_mesh != null and base_pbr != null:
		var mast_mat := base_pbr.duplicate() as StandardMaterial3D
		mast_mat.albedo_texture = null
		mast_mat.albedo_color = Color(1.08, 1.07, 1.04)
		mast_mat.uv1_triplanar = true
		mast_mat.uv1_world_triplanar = true
		mast_mat.vertex_color_use_as_albedo = true
		var mast_mi := MeshInstance3D.new()
		mast_mi.name = "BeaconLatticeTower"
		mast_mi.mesh = mast_mesh
		mast_mi.material_override = mast_mat
		mast_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mast_mi.visibility_range_end = 1100.0
		mast_mi.set_meta("no_batch", true)
		node.add_child(mast_mi)
		_add_collision_box(node, Vector3(0.0, 13.0, 0.0), Vector3(1.6, 26.0, 1.6))
	else:
		var pole_mat := _pbr("hall_metal", Color(0.55, 0.57, 0.55), 0.32)
		_add_box(node, Vector3(0.0, 13.4, 0.0), Vector3(0.5, 26.0, 0.5), pole_mat)
	var light_mat := StandardMaterial3D.new()
	light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light_mat.albedo_color = light_color
	light_mat.emission_enabled = true
	light_mat.emission = light_color
	light_mat.emission_energy_multiplier = 2.0
	var sphere := MeshInstance3D.new()
	sphere.name = "BeaconLight"
	var lens_mesh := CylinderMesh.new()
	lens_mesh.top_radius = 0.42
	lens_mesh.bottom_radius = 0.42
	lens_mesh.height = 0.85
	lens_mesh.radial_segments = 12
	sphere.mesh = lens_mesh
	sphere.material_override = light_mat
	sphere.position = Vector3(0.0, 26.65, 0.0)
	sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sphere.set_meta("no_batch", true)
	node.add_child(sphere)
	node.position = Vector3(p.x, gy, p.y)
	reserve_area(p, 26.0)


static func _mat(color: Color, rough: float = 0.9, metal: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var clamped_metal := clampf(metal, 0.0, 0.135)
	mat.metallic = clamped_metal
	if rough <= 0.35:
		mat.roughness = rough
		mat.metallic_specular = 0.24 if clamped_metal > 0.001 else 0.15
	else:
		mat.roughness = maxf(rough, 0.78 if clamped_metal > 0.001 else 0.88)
		mat.metallic_specular = 0.22 if clamped_metal > 0.001 else 0.14
	return mat


static var _pbr_cache := {}
static var _village_kit: PackedScene = null
## Reuse the authored PBR texture sets that already ship with the landmark GLBs
## (plaster / brick / wood / concrete / steel).  Triplanar UVs keep the texture
## density consistent on boxes, roofs and MultiMesh-batched walls.
static func _pbr(kind: String, tint: Color = Color.WHITE, uv_scale: float = 0.22) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f|%.3f" % [kind, tint.r, tint.g, tint.b, uv_scale]
	if _pbr_cache.has(key):
		return _pbr_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var is_metallic_kind := kind in ["steel", "metal", "rust", "hall_rust", "hall_metal"]
	mat.metallic = 0.10 if is_metallic_kind else 0.0
	mat.metallic_specular = 0.22 if is_metallic_kind else 0.15
	mat.roughness = 0.82 if is_metallic_kind else 0.93
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var base := ""
	match kind:
		"plaster", "plaster_wall", "wall":
			base = "res://Assets/frontline/village_textures/plaster"
		"brick":
			base = "res://Assets/frontline/village_textures/brick"
		"roof":
			base = "res://Assets/frontline/village_textures/roof"
		"wood":
			base = "res://Assets/frontline/village_textures/wood"
		"concrete":
			base = "res://Assets/frontline/admin_building_concrete"
		"steel", "corrugated_metal":
			base = "res://Assets/frontline/factory_hall_steel"
		"asphalt":
			base = "res://Assets/frontline/admin_building_asphalt"
		"dirt":
			base = "res://Assets/textures/terrain/dirt"
		"sandbag":
			base = "res://Assets/frontline/sandbag_wall_sandbag"
		"hall_concrete":
			base = "res://Assets/frontline/industrial_hall/concrete_slab_wall"
		"hall_floor":
			base = "res://Assets/frontline/industrial_hall/concrete_floor_damaged_01"
		"hall_floor_seamless":
			# Mirror-tiled derivative of the Poly Haven floor set: removes the
			# visible 3.5 m tile seams in the long hero-hall nave.
			base = "res://Assets/frontline/industrial_hall/concrete_floor_seamless"
		"hall_moss":
			base = "res://Assets/frontline/industrial_hall/concrete_moss"
		"hall_rust":
			base = "res://Assets/frontline/industrial_hall/rusty_metal_02"
		"hall_metal":
			base = "res://Assets/frontline/industrial_hall/metal_plate_02"
		"hall_paint":
			base = "res://Assets/frontline/village_textures/plaster"
		_:
			base = ""
	if base != "":
		var is_hall := base.find("industrial_hall") >= 0
		var albedo := load(base + ("_diff.jpg" if is_hall else "_albedo.png")) as Texture2D
		var normal := load(base + ("_nor_gl.jpg" if is_hall else "_normal.png")) as Texture2D
		var rough := load(base + "_rough.jpg" if is_hall else base + "_rough.png") as Texture2D
		var ao_path := base + ("_ao.jpg" if is_hall else "_ao.png")
		if albedo != null:
			mat.albedo_texture = albedo
		if albedo != null or normal != null:
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_triplanar_sharpness = 8.0
			mat.uv1_scale = Vector3.ONE * uv_scale
		if normal != null:
			mat.normal_enabled = true
			mat.normal_texture = normal
			mat.normal_scale = 1.05
		if rough != null:
			mat.roughness_texture = rough
		if ResourceLoader.exists(ao_path):
			var ao := load(ao_path) as Texture2D
			if ao != null:
				mat.ao_enabled = true
				mat.ao_texture = ao
				mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		mat.roughness = 0.9
	_pbr_cache[key] = mat
	return mat


## Load and place the authored cottage/barn kit.  The GLB contains three
## joined meshes (`cottage_a`, `cottage_b`, `barn_a`); each mesh has material
## slots named plaster/brick/roof/wood/stone/glass, which are replaced with the
## village PBR materials here.
static func _load_village_kit() -> PackedScene:
	if _village_kit == null and ResourceLoader.exists("res://Assets/frontline/village_cottage.glb"):
		_village_kit = load("res://Assets/frontline/village_cottage.glb") as PackedScene
	return _village_kit


static func _clear_owners(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_owners(child)


static func _spawn_cottage(root: Node3D, variant: String, p: Vector2, y: float,
		yaw: float = 0.0, style: int = 0) -> Node3D:
	var kit := _load_village_kit()
	if kit == null:
		return null
	var library := kit.instantiate()
	var node := library.find_child(variant, true, false) as Node3D
	if node == null:
		library.queue_free()
		return null
	library.remove_child(node)
	# The kit nodes still carry the library as their scene owner; clear it so
	# adding them to the terrain does not print "inconsistent owner" warnings.
	_clear_owners(node)
	root.add_child(node)
	node.position = Vector3(p.x, y, p.y)
	node.rotation.y = yaw
	# The kit is authored at 1.0; a slight scale-down keeps the lane readable
	# from a 1 m FPV camera and prevents a two-storey brick wall from filling
	# the whole frame.
	node.scale = Vector3.ONE * (0.86 if variant.begins_with("cottage") else 0.90)
	_apply_cottage_materials(node, style)
	var body := StaticBody3D.new()
	body.name = "HouseCollision_" + variant
	body.collision_layer = 1
	body.collision_mask = 1
	node.add_child(body)
	var cottage_meshes: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		cottage_meshes.append(node as MeshInstance3D)
	for mesh_node in node.find_children("*", "MeshInstance3D", true, false):
		cottage_meshes.append(mesh_node as MeshInstance3D)
	var stone_mat := _pbr("stone", Color(0.42, 0.40, 0.38), 0.85)
	var bb_box := AABB(Vector3(-4.5, -4.0, -4.5), Vector3(9.0, 4.2, 9.0))
	for mi in cottage_meshes:
		if mi.mesh != null:
			var mb: AABB = mi.get_aabb()
			if mb.size.x > 3.0:
				bb_box = mb
				break
	var f_box := MeshInstance3D.new()
	var f_mesh := BoxMesh.new()
	f_mesh.size = Vector3(bb_box.size.x + 0.4, 7.0, bb_box.size.z + 0.4)
	f_box.mesh = f_mesh
	f_box.position = Vector3(bb_box.get_center().x, -3.4, bb_box.get_center().z)
	f_box.material_override = stone_mat
	node.add_child(f_box)

	var f_cs := CollisionShape3D.new()
	var f_shape := BoxShape3D.new()
	f_shape.size = f_mesh.size
	f_cs.shape = f_shape
	f_cs.position = f_box.position
	body.add_child(f_cs)
	for mi in cottage_meshes:
		if mi.mesh == null:
			continue
		var col_mi := mi
		if mi == node:
			for s in range(mi.mesh.get_surface_count()):
				var shape := _get_or_build_surface_trimesh(mi.mesh, s)
				if shape == null:
					continue
				var cs := CollisionShape3D.new()
				cs.shape = shape
				body.add_child(cs)
		else:
			_add_mesh_collision(body, col_mi)
		var bb: AABB = mi.get_aabb()
		if bb.size.y > 2.0:
			body.set_meta("roof_aabb", _local_transform_to_root(mi, null) * bb)
			var rcs := CollisionShape3D.new()
			var rshape := BoxShape3D.new()
			rshape.size = Vector3(maxf(bb.size.x - 0.4, 2.0), 0.7, maxf(bb.size.z - 0.4, 2.0))
			rcs.shape = rshape
			var c := bb.get_center()
			rcs.position = Vector3(c.x, bb.position.y + bb.size.y * 0.68, c.z)
			body.add_child(rcs)

	# Bold architectural framing around large fly-through window openings
	if variant.begins_with("cottage"):
		var frame_wood := _pbr("wood", Color(0.24, 0.17, 0.12), 0.45)
		for fz in [-3.15, 3.15]:
			for fx in [-2.35, 2.35]:
				# Top lintel
				var lintel := MeshInstance3D.new()
				var lm := BoxMesh.new()
				lm.size = Vector3(2.4, 0.22, 0.15)
				lintel.mesh = lm
				lintel.position = Vector3(fx, 3.25, fz)
				lintel.material_override = frame_wood
				node.add_child(lintel)
				# Bottom sill
				var sill := MeshInstance3D.new()
				var sm := BoxMesh.new()
				sm.size = Vector3(2.4, 0.18, 0.22)
				sill.mesh = sm
				sill.position = Vector3(fx, 1.45, fz)
				sill.material_override = frame_wood
				node.add_child(sill)
				# Side jambs
				for jx in [-1.15, 1.15]:
					var jamb := MeshInstance3D.new()
					var jm := BoxMesh.new()
					jm.size = Vector3(0.16, 1.7, 0.15)
					jamb.mesh = jm
					jamb.position = Vector3(fx + jx, 2.35, fz)
					jamb.material_override = frame_wood
					node.add_child(jamb)

	library.queue_free()
	return node


static var _cottage_mesh_cache := {}


## The authored cottage kit uses a glass surface for every pane.  Those panes
## are flush with solid walls on some sides and cover real openings on the long
## facades.  Remove the glass surface from the visual mesh BEFORE the trimesh
## collider is built: the long-facade windows then become genuinely flyable,
## and no transparent pane is left looking like a barrier.
static func _strip_glass_mesh(mesh: Mesh) -> Mesh:
	if mesh == null or mesh.get_surface_count() == 0:
		return mesh
	var cache_key := mesh.get_instance_id()
	if _cottage_mesh_cache.has(cache_key):
		return _cottage_mesh_cache[cache_key]
	var keep: Array[int] = []
	var removed := false
	for s in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(s)
		var mat_name := ""
		if mat != null:
			mat_name = String(mat.resource_name).to_lower()
		if mat_name.contains("glass"):
			removed = true
		else:
			keep.append(s)
	if not removed or keep.is_empty():
		_cottage_mesh_cache[cache_key] = mesh
		return mesh
	var out := ArrayMesh.new()
	for s in keep:
		var arrays := mesh.surface_get_arrays(s)
		if arrays.is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := mesh.surface_get_material(s)
		if mat != null:
			out.surface_set_material(out.get_surface_count() - 1, mat)
	_cottage_mesh_cache[cache_key] = out
	return out


static func _apply_cottage_materials(node: Node, style: int = 0) -> void:
	# Four plaster/roof combinations break the "clone army" look of a street
	# built from one kit; _pbr caches each tint, so this costs a handful of
	# material variants, not one per house.
	var plaster_tones := [
		Color(0.96, 0.92, 0.86),
		Color(0.88, 0.91, 0.93),
		Color(0.95, 0.89, 0.76),
		Color(0.90, 0.88, 0.84),
	]
	var brick_tones := [
		Color(0.94, 0.88, 0.82),
		Color(0.90, 0.83, 0.76),
		Color(0.86, 0.80, 0.72),
	]
	var roof_tones := [
		Color(0.96, 0.91, 0.86),
		Color(0.80, 0.79, 0.76),
		Color(0.88, 0.80, 0.70),
		Color(0.72, 0.74, 0.72),
	]
	var plaster_tint: Color = plaster_tones[style % plaster_tones.size()]
	var brick_tint: Color = brick_tones[style % brick_tones.size()]
	var roof_tint: Color = roof_tones[style % roof_tones.size()]
	var meshes: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		meshes.append(node as MeshInstance3D)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		meshes.append(child as MeshInstance3D)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var stripped := _strip_glass_mesh(mi.mesh)
		if stripped != mi.mesh:
			mi.mesh = stripped
		for s in range(mi.mesh.get_surface_count()):
			var source := mi.mesh.surface_get_material(s)
			var key := source.resource_name.to_lower() if source != null else ""
			var mat: Material
			match key:
				"plaster", "trim":
					mat = _pbr("plaster", plaster_tint, 0.34)
				"brick":
					mat = _pbr("brick", brick_tint, 0.36)
				"roof":
					mat = _pbr("roof", roof_tint, 0.32)
				"roof_metal", "metal":
					mat = _pbr("steel", Color(0.48, 0.50, 0.48), 0.18)
				"wood":
					mat = _pbr("wood", Color(0.86, 0.78, 0.66), 0.34)
				"stone":
					mat = _pbr("concrete", Color(0.84, 0.82, 0.76), 0.26)
				"glass":
					mat = _mat(Color(0.035, 0.055, 0.070), 0.10, 0.35)
				_:
					mat = _mat(Color(0.55, 0.48, 0.36), 0.9)
			mi.set_surface_override_material(s, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


# ===========================================================================
#  Water
# ===========================================================================
## Low-detail continuation of the height field from the edge of the playable
## clipmap out to 3 km.  Without it the 1 km map reads as a square island
## floating in the sky when viewed from the air.
static func _build_horizon_ring(root: Node3D, map_name: String,
		ground_mat: ShaderMaterial) -> void:
	const COLLAR_DIVS := 8                # exact edge stitch match
	var mobile := _is_mobile_platform()
	var map_outer_half := _outer_half(map_name)
	var map_outer_size := _outer_size(map_name)
	var horizon_extent := 2496.0 if map_outer_half > 900.0 else 960.0
	var horizon_step := 64.0 if map_outer_half > 900.0 else 24.0
	var hole_grid := map_outer_half + horizon_step if mobile else map_outer_half - 4.0
	var cells := int(horizon_extent * 2.0 / horizon_step)
	var stride := cells + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var base := -horizon_extent
	var wl := water_level(map_name)
	var haze_col := Color(0.38, 0.42, 0.35)
	var grass := Color(0.24, 0.30, 0.14)
	var dry := Color(0.36, 0.34, 0.21)
	var rock := Color(0.32, 0.30, 0.25)
	match map_name:
		"steppe":
			grass = Color(0.29, 0.30, 0.14)
			dry = Color(0.42, 0.36, 0.20)
			rock = Color(0.36, 0.32, 0.24)
			haze_col = Color(0.45, 0.44, 0.34)
		"village":
			grass = Color(0.21, 0.30, 0.13)
			dry = Color(0.34, 0.32, 0.18)
			rock = Color(0.30, 0.28, 0.24)
			haze_col = Color(0.37, 0.41, 0.34)
		"industrial":
			grass = Color(0.20, 0.24, 0.15)
			dry = Color(0.30, 0.29, 0.25)
			rock = Color(0.28, 0.28, 0.26)
			haze_col = Color(0.34, 0.38, 0.42)
		"wetlands":
			grass = Color(0.15, 0.22, 0.11)
			dry = Color(0.22, 0.24, 0.15)
			rock = Color(0.10, 0.19, 0.20)
			haze_col = Color(0.32, 0.39, 0.39)
		"promzona_plavni":
			grass = Color(0.19, 0.24, 0.13)
			dry = Color(0.31, 0.30, 0.20)
			rock = Color(0.20, 0.26, 0.24)
			haze_col = Color(0.36, 0.42, 0.43)
	if not mobile:
		match map_name:
			"steppe":
				haze_col = Color(0.66, 0.67, 0.62)
			"village":
				haze_col = Color(0.58, 0.65, 0.72)
			"industrial":
				haze_col = Color(0.56, 0.62, 0.68)
			"wetlands":
				haze_col = Color(0.56, 0.64, 0.64)
			"promzona_plavni":
				haze_col = Color(0.56, 0.63, 0.66)
			_:
				haze_col = Color(0.58, 0.65, 0.72)

	var cached: Dictionary = _geo_get("horizon")
	var has_cached := cached.has("verts") and cached["verts"] is PackedVector3Array \
			and cached["normals"] is PackedVector3Array \
			and cached["uvs"] is PackedVector2Array \
			and cached["colors"] is PackedColorArray \
			and cached["indices"] is PackedInt32Array
	if has_cached:
		verts = cached["verts"]
		normals = cached["normals"]
		uvs = cached["uvs"]
		colors = cached["colors"]
		indices = cached["indices"]
	else:
		var append_horizon_vert := func(wx: float, wz: float, n_step: float) -> int:
			var vi := verts.size()
			var h := _height(map_name, wx, wz)
			if not mobile and absf(wx) <= map_outer_half - 3.5 \
					and absf(wz) <= map_outer_half - 3.5:
				h -= 0.06
			verts.append(Vector3(wx, h, wz))
			var dx := _height(map_name, wx + n_step, wz) - _height(map_name, wx - n_step, wz)
			var dz := _height(map_name, wx, wz + n_step) - _height(map_name, wx, wz - n_step)
			var n := Vector3(-dx, 2.0 * n_step, -dz).normalized()
			normals.append(n)
			uvs.append(Vector2(wx, wz) * 0.08)
			var slope := clampf((1.0 - n.y) * 2.6, 0.0, 1.0)
			var patch_scale := 0.008 if mobile else 0.045
			var patch := _noise2(wx * patch_scale + 11.0, wz * patch_scale - 7.0) * 0.5 + 0.5
			var mix_t := 0.25 + patch * 0.50 if mobile else clampf(patch * 0.58, 0.0, 1.0)
			if not mobile:
				var grain := _noise2(wx * 0.33, wz * 0.33) * 0.5 + 0.5
				mix_t = clampf(mix_t + grain * 0.16, 0.0, 1.0)
			if map_name == "steppe" or map_name == "village":
				var field_wave := 0.5 + 0.5 * sin(wx * 0.011) * cos(wz * 0.011)
				mix_t = clampf(mix_t * (0.75 if mobile else 0.65)
						+ field_wave * (0.25 if mobile else 0.35),
						0.2 if mobile else 0.0, 0.8 if mobile else 1.0)
			var col := grass.lerp(dry, mix_t)
			if map_name == "wetlands" and h < wl + 0.35:
				col = col.lerp(rock, 0.55 if mobile else 0.70)
			else:
				col = col.lerp(rock, slope * (0.45 if mobile else 0.52))
			var edge_metric := maxf(absf(wx), absf(wz))
			var edge_blend := smoothstep(_safe_structure_bound(map_name), map_outer_half,
					edge_metric) if mobile else 0.0
			var edge_tint := grass.lerp(dry, 0.5)
			col = col.lerp(edge_tint, edge_blend * 0.35)
			var dist := Vector2(wx, wz).length()
			var haze_start := (760.0 if mobile else 640.0) if map_outer_half > 900.0 else (320.0 if mobile else 260.0)
			var haze_strength := 0.28 if mobile else 0.72
			var world_haze := smoothstep(haze_start, horizon_extent * 0.92, dist) * haze_strength
			col = col.lerp(haze_col, world_haze)
			colors.append(col.srgb_to_linear())
			return vi

		for j in range(stride):
			var wz := base + float(j) * horizon_step
			for i in range(stride):
				var wx := base + float(i) * horizon_step
				append_horizon_vert.call(wx, wz, horizon_step)

		for j in range(cells):
			for i in range(cells):
				var x0 := base + float(i) * horizon_step
				var z0 := base + float(j) * horizon_step
				if x0 >= -hole_grid and x0 + horizon_step <= hole_grid \
						and z0 >= -hole_grid and z0 + horizon_step <= hole_grid:
					continue
				var a := j * stride + i
				var b := a + 1
				var c := a + stride
				var d := c + 1
				indices.append_array([a, b, c, b, d, c])

		# Four outer corners just outside the playable terrain edge.
		var c_low := int(round((-map_outer_half - base) / horizon_step)) - 1
		var c_high := int(round((map_outer_half - base) / horizon_step))
		var corner_specs: Array = [[c_low, c_low], [c_high, c_low],
				[c_low, c_high], [c_high, c_high]] if mobile else []
		for corner in corner_specs:
			var ci := int(corner[0])
			var cj := int(corner[1])
			var a := cj * stride + ci
			var b := a + 1
			var c := a + stride
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])

		# Watertight stitched collar along all four terrain sides.
		var side_cells := int(round(map_outer_size / horizon_step))
		var g_start := int(round((-map_outer_half - base) / horizon_step))
		var g_end := int(round((map_outer_half - base) / horizon_step))
		var c_step := horizon_step / float(COLLAR_DIVS)
		var in_count := side_cells * COLLAR_DIVS + 1
		var collar_sides: Array = [0, 1, 2, 3] if mobile else []
		for side in collar_sides:
			var v_in := PackedInt32Array()
			v_in.resize(in_count)
			for k in range(in_count):
				var p := -map_outer_half + float(k) * c_step
				match side:
					0: v_in[k] = append_horizon_vert.call(map_outer_half, p, c_step)
					1: v_in[k] = append_horizon_vert.call(-map_outer_half, p, c_step)
					2: v_in[k] = append_horizon_vert.call(p, map_outer_half, c_step)
					_: v_in[k] = append_horizon_vert.call(p, -map_outer_half, c_step)
			var mid := COLLAR_DIVS / 2
			for m in range(side_cells):
				var k0 := m * COLLAR_DIVS
				var out0 := 0
				var out1 := 0
				var flip_cw := false
				match side:
					0:  # +X: x = +192 -> +216
						out0 = (g_start + m) * stride + (g_end + 1)
						out1 = (g_start + m + 1) * stride + (g_end + 1)
						flip_cw = true
					1:  # -X: x = -192 -> -216
						out0 = (g_start + m) * stride + c_low
						out1 = (g_start + m + 1) * stride + c_low
						flip_cw = false
					2:  # +Z: z = +192 -> +216
						out0 = (g_end + 1) * stride + (g_start + m)
						out1 = (g_end + 1) * stride + (g_start + m + 1)
						flip_cw = false
					_:  # -Z: z = -192 -> -216
						out0 = c_low * stride + (g_start + m)
						out1 = c_low * stride + (g_start + m + 1)
						flip_cw = true
				for s in range(0, mid):
					if flip_cw:
						indices.append_array([v_in[k0 + s], out0, v_in[k0 + s + 1]])
					else:
						indices.append_array([v_in[k0 + s], v_in[k0 + s + 1], out0])
				if flip_cw:
					indices.append_array([v_in[k0 + mid], out0, out1])
				else:
					indices.append_array([v_in[k0 + mid], out1, out0])
				for s in range(mid, COLLAR_DIVS):
					if flip_cw:
						indices.append_array([v_in[k0 + s], out1, v_in[k0 + s + 1]])
					else:
						indices.append_array([v_in[k0 + s], v_in[k0 + s + 1], out1])
		_geo_put("horizon", {
			"verts": verts, "normals": normals, "uvs": uvs,
			"colors": colors, "indices": indices,
		})
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "HorizonRing"
	mi.mesh = mesh
	var ring_shader := load("res://shaders/horizon_ring.gdshader") as Shader
	if mobile and ring_shader != null and ground_mat != null:
		var rmat := ShaderMaterial.new()
		rmat.shader = ring_shader
		for key in ["grass_albedo", "dirt_albedo", "grass_tint", "dirt_tint",
				"map_edge_tint", "detail_scale", "grass_bias", "macro_contrast",
				"grass_roughness", "dirt_roughness"]:
			var val: Variant = ground_mat.get_shader_parameter(key)
			if val != null:
				rmat.set_shader_parameter(key, val)
		rmat.set_shader_parameter("haze_color", haze_col)
		mi.material_override = rmat
	else:
		var flat := StandardMaterial3D.new()
		flat.albedo_color = Color.WHITE
		flat.vertex_color_use_as_albedo = true
		flat.vertex_color_is_srgb = true
		flat.roughness = 1.0
		flat.metallic = 0.0
		flat.disable_receive_shadows = true
		mi.material_override = flat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "HorizonCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var h_faces := mesh.get_faces()
	if not h_faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(h_faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	root.add_child(body)


static func _build_water(root: Node3D, map_name: String) -> void:
	var level := water_level(map_name)
	if level < -100.0:
		return
	var mat: ShaderMaterial
	if map_name == "promzona_plavni":
		mat = PROMZONA_AAA.create_river_water_material(_water_normal_tex(), null)
	else:
		mat = ShaderMaterial.new()
		mat.shader = WATER_SHADER
		mat.set_shader_parameter("deep_color", Color(0.012, 0.045, 0.080))
		mat.set_shader_parameter("shallow_color", Color(0.035, 0.135, 0.185))
		mat.set_shader_parameter("opacity", 0.95)
		mat.set_shader_parameter("ripple_scale", 0.025)
		mat.set_shader_parameter("ripple_strength", 0.48)
		mat.set_shader_parameter("ripple_speed", 0.85)
		mat.set_shader_parameter("wave_height", 0.045)
		mat.set_shader_parameter("sky_reflect", Color(0.36, 0.55, 0.80))
		mat.set_shader_parameter("sky_amount", 0.68)
		mat.set_shader_parameter("shore_fade", 1.15)
		if map_name == "wetlands":
			mat.set_shader_parameter("deep_color", Color(0.014, 0.036, 0.042))
			mat.set_shader_parameter("shallow_color", Color(0.036, 0.088, 0.082))
			mat.set_shader_parameter("sky_reflect", Color(0.32, 0.46, 0.58))
			mat.set_shader_parameter("sky_amount", 0.44)
			mat.set_shader_parameter("ripple_strength", 0.36)
			mat.set_shader_parameter("shore_fade", 0.90)
		mat.set_shader_parameter("ripple_normal", _water_normal_tex())

	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	if map_name == "village":
		var steps := 96
		var cols := 7
		var outer_size := _outer_size(map_name)
		var outer_half := _outer_half(map_name)
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()
		for i in range(steps + 1):
			var z := -outer_half + float(i) * (outer_size / float(steps))
			var x := -140.0 + 18.0 * sin(z * 0.011)
			var dir := Vector2(18.0 * 0.011 * cos(z * 0.011), 1.0).normalized()
			var n := Vector2(-dir.y, dir.x)
			for c in range(cols):
				var u_frac := float(c) / float(cols - 1)
				var s := 1.0 - 2.0 * u_frac
				var wp := Vector2(x, z) + n * (24.0 * s)
				var bed_h := _height(map_name, wp.x, wp.y)
				var depth_m := clampf(level - bed_h, 0.0, 3.0)
				var edge_cap := clampf((1.0 - absf(s)) * 2.5, 0.0, 1.0) * 3.0
				var d_norm := clampf(minf(depth_m, edge_cap) / 3.0, 0.0, 1.0)
				verts.append(Vector3(wp.x, level, wp.y))
				normals.append(Vector3.UP)
				uvs.append(Vector2(u_frac, float(i) * 0.5))
				colors.append(Color(d_norm, clampf(depth_m / 3.0, 0.0, 1.0), 0.0, 1.0))
			if i > 0:
				var r0 := (i - 1) * cols
				var r1 := i * cols
				for c in range(cols - 1):
					var a := r0 + c
					var b := r0 + c + 1
					var d := r1 + c
					var e := r1 + c + 1
					indices.append_array(PackedInt32Array([a, b, d, b, e, d]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		mi.mesh = mesh
	else:
		# Subdivided water sheet with per-vertex bed depth in COLOR.r, dry
		# upland quads tightly culled and compacted so shore seams never poke
		# through dry ground on mobile TBDR.
		var cells := 288 if map_name == "promzona_plavni" else 96
		var outer_size := _outer_size(map_name)
		var outer_half := _outer_half(map_name)
		var stride := cells + 1
		var step := outer_size / float(cells)
		var v_count := stride * stride
		var bed_hs := PackedFloat32Array()
		bed_hs.resize(v_count)
		for j in range(stride):
			var wz := -outer_half + float(j) * step
			for i in range(stride):
				var wx := -outer_half + float(i) * step
				bed_hs[j * stride + i] = mesh_surface_height(map_name, wx, wz)

		var thresh := level + 0.08
		var remap := PackedInt32Array()
		remap.resize(v_count)
		remap.fill(-1)
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var indices := PackedInt32Array()

		for j in range(cells):
			var wz0 := -outer_half + float(j) * step
			for i in range(cells):
				var a := j * stride + i
				var b := a + 1
				var c := a + stride
				var d := c + 1
				var ha := bed_hs[a]
				var hb := bed_hs[b]
				var hc := bed_hs[c]
				var hd := bed_hs[d]
				var wet_corners := int(ha < thresh) + int(hb < thresh) + int(hc < thresh) + int(hd < thresh)
				if wet_corners == 0:
					continue
				if wet_corners == 1:
					var cx := -outer_half + (float(i) + 0.5) * step
					var cz := wz0 + 0.5 * step
					# Keep shoreline quads whose centre is anywhere near the
					# waterline; culling at level+0.02 left jagged holes and
					# visible seams along the Promzona banks.
					if mesh_surface_height(map_name, cx, cz) >= level + 0.30:
						continue
				var quad_indices: Array[int] = [a, b, c, b, d, c]
				for idx in quad_indices:
					var out_idx := remap[idx]
					if out_idx < 0:
						out_idx = verts.size()
						remap[idx] = out_idx
						var gi: int = idx % stride
						var gj: int = idx / stride
						var wx := -outer_half + float(gi) * step
						var wz := -outer_half + float(gj) * step
						var bed_h := bed_hs[idx]
						var wy := level if bed_h <= level - 0.04 else minf(level - 0.06, bed_h - 0.22)
						var depth_m := clampf(level - bed_h, 0.0, 3.0)
						verts.append(Vector3(wx, wy, wz))
						normals.append(Vector3.UP)
						uvs.append(Vector2(float(gi) / float(cells), float(gj) / float(cells)) * 16.0)
						colors.append(Color(depth_m / 3.0, 0.0, 0.0, 1.0))
					indices.append(out_idx)
		if indices.is_empty():
			mi.queue_free()
			return
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, mat)
		mi.mesh = mesh


# ===========================================================================
#  Roads / tracks / dikes
# ===========================================================================
static func _road_points(map_name: String) -> Array:
	match map_name:
		"village":
			return [
				PackedVector2Array([Vector2(-180, 178), Vector2(-120, 155), Vector2(-45, 132),
						Vector2(10, 108), Vector2(28, 46), Vector2(12, -32), Vector2(-32, -108),
						Vector2(-58, -182)]),
				PackedVector2Array([Vector2(-182, -12), Vector2(-110, -24), Vector2(-20, -10),
						Vector2(95, -22), Vector2(182, -14)]),
			]
		"industrial":
			return [
				PackedVector2Array([Vector2(-182, 160), Vector2(-128, 144), Vector2(-68, 126),
						Vector2(-22, 84), Vector2(-24, 16), Vector2(44, -88), Vector2(28, -182)]),
				PackedVector2Array([Vector2(-182, -32), Vector2(-118, -24), Vector2(-16, -34),
						Vector2(108, -24), Vector2(182, -36)]),
			]
		"wetlands":
			return [
				PackedVector2Array([Vector2(-182, 156), Vector2(-148, 118), Vector2(-132, 74),
						Vector2(-108, 12), Vector2(-42, -18), Vector2(54, -8),
						Vector2(132, 22), Vector2(182, 62)]),
				PackedVector2Array([Vector2(-164, -166), Vector2(-138, -88), Vector2(-124, 14),
						Vector2(-86, 102), Vector2(-30, 172)]),
			]
		"promzona_plavni":
			return [
				PackedVector2Array([Vector2(-110, 880), Vector2(-110, 560), Vector2(-110, 310),
						Vector2(-110, 240), Vector2(-110, 140), Vector2(-110, 40), Vector2(-110, -60),
						Vector2(-110, -160), Vector2(-110, -260), Vector2(-110, -560), Vector2(-110, -880)]),
				PackedVector2Array([Vector2(110, 880), Vector2(110, 560), Vector2(110, 310),
						Vector2(110, 240), Vector2(110, 140), Vector2(110, 40), Vector2(110, -60),
						Vector2(110, -160), Vector2(110, -260), Vector2(110, -560), Vector2(110, -880)]),
				PackedVector2Array([Vector2(-860, -140), Vector2(-460, -140), Vector2(-200, -140),
						Vector2(-80, -140), Vector2(40, -140), Vector2(160, -140), Vector2(460, -140), Vector2(860, -140)]),
				PackedVector2Array([Vector2(-820, -240), Vector2(-420, -240), Vector2(-200, -240),
						Vector2(-80, -240), Vector2(40, -240), Vector2(160, -240), Vector2(420, -240), Vector2(820, -240)]),
				PackedVector2Array([Vector2(-820, -560), Vector2(-460, -560), Vector2(-110, -560),
						Vector2(110, -560), Vector2(460, -560), Vector2(820, -560)]),
				PackedVector2Array([Vector2(-680, 540), Vector2(-360, 540), Vector2(-110, 540),
						Vector2(110, 540), Vector2(360, 540), Vector2(680, 540)]),
				PackedVector2Array([Vector2(-620, -780), Vector2(-620, -560), Vector2(-620, -240),
						Vector2(-620, -140)]),
				PackedVector2Array([Vector2(620, -780), Vector2(620, -560), Vector2(620, -240),
						Vector2(620, -140)]),
				PackedVector2Array([Vector2(0, 275), Vector2(-110, 240)]),
				PackedVector2Array([Vector2(0, 275), Vector2(110, 240)]),
			]
		_:
			return [
				PackedVector2Array([Vector2(-182, 166), Vector2(-142, 142), Vector2(-95, 122),
						Vector2(-40, 96), Vector2(22, 42), Vector2(56, -28), Vector2(64, -112),
						Vector2(46, -182)]),
			]


static func _build_roads(root: Node3D, map_name: String) -> void:
	# Larger texture scale: the old 0.28 UV repeat made the dirt tracks read as
	# a conveyor-belt pattern from the air on the owner's recording.
	var mat := _pbr("dirt", Color(0.70, 0.60, 0.43), 0.12)
	if map_name == "industrial" or map_name == "promzona_plavni":
		mat = _pbr("asphalt", Color(0.58, 0.58, 0.57), 0.10)
	var width := 7.0
	if map_name == "wetlands":
		width = 5.0
	elif map_name == "promzona_plavni":
		width = 7.5
	# All road segments on a map share one material, so they go into a single
	# ArrayMesh.  Building one MeshInstance per ribbon cost 2-4 draws per map
	# and pushed Village over the 250-draw budget; the merged road is one draw.
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var cached_roads := _geo_get("roads")
	if cached_roads.has("verts") and cached_roads["verts"] is PackedVector3Array \
			and cached_roads["normals"] is PackedVector3Array \
			and cached_roads["uvs"] is PackedVector2Array \
			and cached_roads["indices"] is PackedInt32Array:
		verts = cached_roads["verts"]
		normals = cached_roads["normals"]
		uvs = cached_roads["uvs"]
		indices = cached_roads["indices"]
	else:
		for pts in _road_points(map_name):
			# Resample the coarse control points before clipping.  The old two-point
			# road segments could pass straight through the hero hall because only
			# the endpoints were tested against the clear zone.  A 2 m step gives
			# the clip pass enough vertices to split exactly on the hall footprint.
			var dense := _resample_polyline(pts, 2.0)
			var current := PackedVector2Array()
			for p in dense:
				if _hall_clear_zone(map_name, p.x, p.y):
					if current.size() >= 2:
						_ribbon_append(current, width, 0.045, verts, normals, uvs, indices)
					current = PackedVector2Array()
				else:
					current.append(p)
			if current.size() >= 2:
				_ribbon_append(current, width, 0.045, verts, normals, uvs, indices)
		if not verts.is_empty():
			_geo_put("roads", {
				"verts": verts, "normals": normals, "uvs": uvs, "indices": indices,
			})
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Roads_" + map_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Densify a coarse control polyline so height sampling, clipping and slope
## following happen at ~2 m intervals instead of once per authored waypoint.
static func _resample_polyline(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	if pts.size() < 2:
		return pts
	var out := PackedVector2Array()
	var stride := maxf(step, 0.5)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := b - a
		var length := seg.length()
		if length < 0.001:
			continue
		var count := maxi(1, int(ceil(length / stride)))
		for k in range(count):
			if i > 0 and k == 0:
				continue  # avoid duplicating the shared waypoint
			out.append(a + seg * (float(k) / float(count)))
	if out.is_empty():
		out.append(pts[0])
	out.append(pts[pts.size() - 1])
	return out


## Normal of the rendered terrain surface.  Road ribbons previously used a
## hard-coded Vector3.UP normal, so a road on a slope was lit like a billiard
## table and read as a floating strip.
static func _surface_normal(map_name: String, x: float, z: float) -> Vector3:
	const E := 0.75
	var dx := mesh_surface_height(map_name, x + E, z) \
			- mesh_surface_height(map_name, x - E, z)
	var dz := mesh_surface_height(map_name, x, z + E) \
			- mesh_surface_height(map_name, x, z - E)
	return Vector3(-dx / (2.0 * E), 1.0, -dz / (2.0 * E)).normalized()


static func _ribbon_append(pts: PackedVector2Array, width: float, lift: float,
		verts: PackedVector3Array, normals: PackedVector3Array,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	if pts.size() < 2:
		return
	var base := verts.size()
	var travelled := 0.0
	for i in range(pts.size()):
		var p := pts[i]
		var dir: Vector2
		if i == 0:
			dir = pts[1] - pts[0]
		elif i == pts.size() - 1:
			dir = pts[i] - pts[i - 1]
		else:
			dir = pts[i + 1] - pts[i - 1]
		dir = dir.normalized()
		var n := Vector2(-dir.y, dir.x)
		var left := p + n * width * 0.5
		var right := p - n * width * 0.5
		# Sample the *rendered* clipmap height at both ribbon edges.  The
		# analytic field and the actual triangle mesh differ by up to several
		# metres on the coarse outer ring; sampling only the centreline was the
		# cause of the brown ribbons hanging above the ground.
		var yl := mesh_surface_height(_current_map, left.x, left.y) + lift
		var yr := mesh_surface_height(_current_map, right.x, right.y) + lift
		verts.append(Vector3(left.x, yl, left.y))
		verts.append(Vector3(right.x, yr, right.y))
		var normal := _surface_normal(_current_map, p.x, p.y)
		normals.append(normal)
		normals.append(normal)
		uvs.append(Vector2(0.0, travelled * 0.25))
		uvs.append(Vector2(1.0, travelled * 0.25))
		if i > 0:
			var a := base + (i - 1) * 2
			indices.append_array(PackedInt32Array([
				a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		if i < pts.size() - 1:
			travelled += p.distance_to(pts[i + 1])


static func _ribbon(root: Node3D, pts: PackedVector2Array, width: float,
		mat: Material, lift: float) -> void:
	if pts.size() < 2:
		return
	pts = _resample_polyline(pts, 2.0)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var travelled := 0.0
	for i in range(pts.size()):
		var p := pts[i]
		var dir: Vector2
		if i == 0:
			dir = pts[1] - pts[0]
		elif i == pts.size() - 1:
			dir = pts[i] - pts[i - 1]
		else:
			dir = pts[i + 1] - pts[i - 1]
		dir = dir.normalized()
		var n := Vector2(-dir.y, dir.x)
		var left := p + n * width * 0.5
		var right := p - n * width * 0.5
		var yl := mesh_surface_height(_current_map, left.x, left.y) + lift
		var yr := mesh_surface_height(_current_map, right.x, right.y) + lift
		verts.append(Vector3(left.x, yl, left.y))
		verts.append(Vector3(right.x, yr, right.y))
		var normal := _surface_normal(_current_map, p.x, p.y)
		normals.append(normal)
		normals.append(normal)
		uvs.append(Vector2(0.0, travelled * 0.25))
		uvs.append(Vector2(1.0, travelled * 0.25))
		if i > 0:
			var a := (i - 1) * 2
			indices.append_array(PackedInt32Array([
				a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		if i < pts.size() - 1:
			travelled += p.distance_to(pts[i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## Set by build_terrain so the ribbon helper can sample the right height field.
static var _current_map := "steppe"


# ===========================================================================
#  Trenches: sandbags + duckboards
# ===========================================================================
static func _build_trenches(root: Node3D, map_name: String) -> void:
	var sandbag_mesh := BoxMesh.new()
	sandbag_mesh.size = Vector3(1.05, 0.34, 0.52)
	var sandbag_mat := _pbr("sandbag", Color(0.94, 0.86, 0.66), 0.45)
	var transforms: Array = []
	var duck_transforms: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 91

	for line in _trenches(map_name):
		var pl: PackedVector2Array = line
		for i in range(pl.size() - 1):
			var a := pl[i]
			var b := pl[i + 1]
			var seg := b - a
			var length := seg.length()
			if length < 0.01:
				continue
			var dir := seg / length
			var yaw := atan2(dir.x, dir.y)
			var n := Vector2(-dir.y, dir.x)
			var cs := 0.0
			while cs < length:
				var seg_step := minf(4.8, length - cs)
				if seg_step > 1.2:
					var mid_p := a + dir * (cs + seg_step * 0.5)
					for side in [-1.0, 1.0]:
						var cpos: Vector2 = mid_p + n * (2.65 * side)
						if not _is_tutorial_corridor(cpos.x, cpos.y) and not _is_wet_contact(map_name, cpos, 0.65):
							add_contact_shadow_rect(root, map_name, cpos,
									Vector2(1.85, seg_step + 0.55), yaw, 0.56)
				cs += 4.8
			var t := 0.0
			while t < length:
				var p := a + dir * t
				for side in [-1.0, 1.0]:
					var test_pos: Vector2 = p + n * 2.65 * side
					if _is_tutorial_corridor(test_pos.x, test_pos.y) or _is_wet_contact(map_name, test_pos, 0.65):
						continue
					for layer in range(2):
						var off: Vector2 = n * 2.65 * side + dir * rng.randf_range(-0.12, 0.12)
						var pos := p + off
						if _is_wet_contact(map_name, pos, 0.65):
							continue
						# Follow the rendered clipmap, not the analytic field:
						# on the outer 8 m ring the two differ by over a metre and
						# the sandbag rows visibly hovered over the grass.
						var support := minf(
								mesh_surface_height(map_name, pos.x, pos.y),
								minf(mesh_surface_height(map_name, pos.x - 0.45, pos.y),
										mesh_surface_height(map_name, pos.x + 0.45, pos.y)))
						var y := support + (0.13 if layer == 0 else 0.34)
						var basis := Basis(Vector3.UP, atan2(dir.x, dir.y) + rng.randf_range(-0.09, 0.09))
						transforms.append(Transform3D(basis, Vector3(pos.x, y, pos.y)))
				if fmod(t, 3.0) < 1.2 and not _is_tutorial_corridor(p.x, p.y) and not _is_wet_contact(map_name, p, 0.65):
					var cy := mesh_surface_height(map_name, p.x, p.y) + 0.06
					var cb := Basis(Vector3.UP, atan2(dir.x, dir.y))
					duck_transforms.append(Transform3D(cb, Vector3(p.x, cy, p.y)))
				t += 1.55

	_multimesh(root, "Sandbags", sandbag_mesh, sandbag_mat, transforms, false)
	var duck_mesh := BoxMesh.new()
	duck_mesh.size = Vector3(2.4, 0.08, 1.5)
	_multimesh(root, "Duckboards", duck_mesh, _mat(Color(0.30, 0.24, 0.15), 1.0),
			duck_transforms, false)


# ===========================================================================
#  Craters: dark scorch discs
# ===========================================================================
static func _build_crater_marks(root: Node3D, map_name: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.06
	mesh.radial_segments = 10
	var mat := _pbr("dirt", Color(0.26, 0.20, 0.15), 0.38)
	var transforms: Array = []
	for c in _craters(map_name):
		var pos: Vector2 = c["pos"]
		if _is_tutorial_corridor(pos.x, pos.y):
			continue
		var r: float = c["r"]
		var y := _height(map_name, pos.x, pos.y) + 0.02
		var basis := Basis(Vector3.UP, float(hash(pos)) * 0.0001).scaled(
				Vector3(r * 0.92, 1.0, r * 0.92))
		transforms.append(Transform3D(basis, Vector3(pos.x, y, pos.y)))
	_multimesh(root, "CraterScorch", mesh, mat, transforms, false)


# ===========================================================================
#  Physical power lines
# ===========================================================================
static func _power_lines(map_name: String) -> Array:
	match map_name:
		"village":
			return [
				[Vector2(-245, 150), Vector2(-160, 140), Vector2(-60, 150),
						Vector2(50, 130), Vector2(150, 145), Vector2(245, 130)],
				[Vector2(-120, -230), Vector2(-110, -120), Vector2(-100, 10),
						Vector2(-90, 140)],
			]
		"industrial":
			return [
				[Vector2(-250, 60), Vector2(-170, 40), Vector2(-80, 55),
						Vector2(40, 35), Vector2(145, 50), Vector2(245, 30)],
				[Vector2(235, -230), Vector2(228, -120), Vector2(220, 20), Vector2(210, 150)],
			]
		"steppe":
			return [
				[Vector2(-245, 210), Vector2(-150, 200), Vector2(-40, 215),
						Vector2(70, 195), Vector2(170, 210), Vector2(248, 195)],
			]
	return []


static func _build_power_lines(root: Node3D, map_name: String) -> void:
	var lines := _power_lines(map_name)
	if lines.is_empty():
		return
	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = Color(0.09, 0.09, 0.09)
	wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	for line in lines:
		var pts: Array = line
		var tops: Array = []
		# One static body per line carries all catenary segments, so the wires
		# are physical without creating one body per 1 m cable segment.
		var wire_body := StaticBody3D.new()
		wire_body.name = "PowerLineWires"
		# Keep thin overhead cables out of flight layer 1 so fast FPV passes cannot snag.
		wire_body.collision_layer = 0
		wire_body.collision_mask = 0
		root.add_child(wire_body)
		for i in range(pts.size()):
			var p: Vector2 = pts[i]
			var y := _height(map_name, p.x, p.y)
			var dir2: Vector2
			if i == 0:
				dir2 = pts[1] - pts[0]
			elif i == pts.size() - 1:
				dir2 = pts[i] - pts[i - 1]
			else:
				dir2 = pts[i + 1] - pts[i - 1]
			dir2 = dir2.normalized()
			# Local Z of the pylon follows the line, local X matches the
			# crossarm; this keeps all three conductors over the insulators.
			var yaw := atan2(dir2.x, dir2.y)
			ASSETS.spawn(root, "pylon", Vector3(p.x, y, p.y), yaw)
			add_contact_shadow(root, map_name, p, 5.2, "Pylon", 0.78)
			tops.append(Vector3(p.x, y + 20.2, p.y))

		var immediate := ImmediateMesh.new()
		immediate.surface_begin(Mesh.PRIMITIVE_LINES, wire_mat)
		for i in range(tops.size() - 1):
			var a: Vector3 = tops[i]
			var b: Vector3 = tops[i + 1]
			var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
			if flat.length_squared() < 0.001:
				continue
			flat = flat.normalized()
			var normal := Vector3(-flat.z, 0.0, flat.x)
			for offset in [-4.0, 0.0, 4.0]:
				var shifted := normal * float(offset)
				var prev := a + shifted
				var points: Array[Vector3] = [prev]
				for s in range(1, 7):
					var f := float(s) / 6.0
					var p := a.lerp(b, f) + shifted
					p.y -= sin(f * PI) * 1.6
					immediate.surface_add_vertex(prev)
					immediate.surface_add_vertex(p)
					prev = p
					points.append(p)
				for k in range(points.size() - 1):
					var a3: Vector3 = points[k]
					var b3: Vector3 = points[k + 1]
					var delta := b3 - a3
					var seg_len := delta.length()
					if seg_len < 0.001:
						continue
					var dir := delta / seg_len
					var seg := CylinderShape3D.new()
					seg.radius = 0.11
					seg.height = seg_len
					var basis := Basis.IDENTITY
					if dir.dot(Vector3.UP) < -0.9999:
						basis = Basis(Vector3.RIGHT, PI)
					elif dir.dot(Vector3.UP) < 0.9999:
						basis = Basis(Quaternion(Vector3.UP, dir))
					var cs := CollisionShape3D.new()
					cs.shape = seg
					cs.transform = Transform3D(basis, (a3 + b3) * 0.5)
					wire_body.add_child(cs)
		immediate.surface_end()
		var mi := MeshInstance3D.new()
		mi.mesh = immediate
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


# ===========================================================================
#  Landmarks per map
# ===========================================================================
static func _build_landmarks(root: Node3D, map_name: String) -> void:
	match map_name:
		"village":
			_build_village(root, map_name)
		"industrial":
			# The handcrafted factory GLB replaces the procedural hall grid.
			pass
		"wetlands":
			_build_wetlands(root, map_name)
		"promzona_plavni":
			_build_promzona_north(root, map_name)
			_build_wetlands(root, map_name)
		_:
			_build_steppe(root, map_name)


## North Promzona ground dressing on top of the handcrafted factory GLB.
static func _build_promzona_north(root: Node3D, map_name: String) -> void:
	var concrete := _pbr("concrete", Color(0.80, 0.79, 0.75), 0.17)
	var brick := _pbr("brick", Color(0.76, 0.60, 0.50), 0.22)
	var metal := _pbr("steel", Color(0.50, 0.53, 0.55), 0.15)
	var rust := _pbr("steel", Color(0.50, 0.29, 0.17), 0.22)
	for spec in [
		[Vector2(-160.0, -120.0), 40.0, 11.0, 22.0, 0.14, brick],
		[Vector2(150.0, -250.0), 46.0, 12.0, 24.0, -0.18, concrete],
		[Vector2(210.0, -90.0), 36.0, 10.0, 20.0, 0.30, concrete],
	]:
		_add_hall(root, map_name, spec[0], spec[1], spec[2], spec[3], spec[4],
				spec[5], metal)
		reserve_area(spec[0], 34.0)
	var tank_root := Node3D.new()
	tank_root.name = "TankCluster_North"
	root.add_child(tank_root)
	for centre in [Vector2(-50.0, -220.0), Vector2(140.0, -45.0)]:
		for i in range(3):
			var tp: Vector2 = centre + Vector2(float(i) * 15.0, 0.0)
			var ty := _height(map_name, tp.x, tp.y)
			_add_cylinder(tank_root, Vector3(tp.x, ty + 4.5, tp.y),
					5.6, 9.0, metal, 0.0, true)
			var tank_ring := _add_cylinder(tank_root,
					Vector3(tp.x, ty + 9.3, tp.y), 5.7, 0.35, rust, 0.0, true)
			tank_ring.set_meta("qa_attached_subpart", true)
		reserve_area(centre + Vector2(15.0, 0.0), 30.0)
		register_hard_surface_box(centre + Vector2(15.0, 0.0), Vector2(26.0, 12.0), 0.0)
	var stack_root := Node3D.new()
	stack_root.name = "FactoryTower_Smokestack"
	root.add_child(stack_root)
	_add_cylinder(stack_root,
			Vector3(-150.0, _height(map_name, -150.0, -190.0) + 16.0, -190.0),
			2.2, 32.0, brick, 0.0, true)
	reserve_area(Vector2(-150.0, -190.0), 12.0)
	register_hard_surface_box(Vector2(-150.0, -190.0), Vector2(8.0, 8.0), 0.0)
	for band in range(3):
		var band_node := _add_cylinder(stack_root,
				Vector3(-150.0, _height(map_name, -150.0, -190.0) + 8.0
						+ float(band) * 7.0, -190.0),
				2.3, 0.8, concrete, 0.0, true)
		band_node.set_meta("qa_attached_subpart", true)
	# Container stacks and pipe runs around the north factory pads.
	if CC0PropLibrary.has_prop("shipping_container_cc0"):
		var north_xfs: Array[Transform3D] = []
		var cbody := StaticBody3D.new()
		cbody.name = "PromzonaNorthContainersCol"
		cbody.collision_layer = 1
		cbody.collision_mask = 1
		root.add_child(cbody)
		var cbox := BoxShape3D.new()
		cbox.size = Vector3(6.08, 2.59, 2.44)
		for i in range(9):
			var cp := Vector2(-40.0 + float(i % 3) * 7.0, -120.0 - float(i / 3) * 3.4)
			var cy := _height(map_name, cp.x, cp.y)
			if i >= 6:
				cy += 2.59
			north_xfs.append(Transform3D(Basis.IDENTITY, Vector3(cp.x, cy, cp.y)))
			var cs := CollisionShape3D.new()
			cs.shape = cbox
			cs.position = Vector3(cp.x, cy + 1.295, cp.y)
			cbody.add_child(cs)
		CC0PropLibrary.spawn_multimesh(root, "PromzonaNorthContainers",
				"shipping_container_cc0", north_xfs, 520.0, true)
	else:
		var container_mats := [
			_pbr("steel", Color(0.55, 0.24, 0.16), 0.28),
			_pbr("steel", Color(0.18, 0.33, 0.44), 0.28),
			_pbr("steel", Color(0.22, 0.36, 0.23), 0.28),
		]
		for i in range(9):
			var cp := Vector2(-40.0 + float(i % 3) * 7.0, -120.0 - float(i / 3) * 3.4)
			var cy := _height(map_name, cp.x, cp.y) + 1.3
			if i >= 6:
				cy += 2.50
			_add_box(root, Vector3(cp.x, cy, cp.y), Vector3(6.4, 2.5, 2.6),
					container_mats[i % container_mats.size()], 0.0, true)
	var pipe_root := Node3D.new()
	pipe_root.name = "PipeBridge_North"
	root.add_child(pipe_root)
	for i in range(5):
		_add_box(pipe_root, Vector3(-180.0 + float(i) * 18.0,
				_height(map_name, -180.0 + float(i) * 18.0, -70.0) + 2.5, -70.0),
				Vector3(0.4, 5.0, 0.4), rust, 0.0, true)
	for i in range(2):
		_add_box(pipe_root, Vector3(-145.0,
				_height(map_name, -145.0, -70.0) + 5.0 + float(i) * 0.9, -70.0),
				Vector3(74.0, 0.35, 0.35), rust, 0.0, true)
	reserve_area(Vector2(-40.0, -124.0), 22.0)
	reserve_area(Vector2(-145.0, -70.0), 45.0)
	register_hard_surface_box(Vector2(-33.0, -124.0), Vector2(16.0, 11.0), 0.0)
	register_hard_surface_box(Vector2(-145.0, -70.0), Vector2(40.0, 6.0), 0.0)
	_build_promzona_outer_sectors(root, map_name)


static func _build_promzona_outer_sectors(root: Node3D, map_name: String) -> void:
	var outer_root := Node3D.new()
	outer_root.name = "PromzonaOuterSectors"
	root.add_child(outer_root)
	var specs := [
		["res://Assets/handcrafted/forge/industrial_17_workshop_truss_roof.glb", Vector2(-560.0, -560.0), 0.15, Vector2(28.0, 20.0), 1.0],
		["res://Assets/handcrafted/forge/industrial_23_hangar_rib_tunnel.glb", Vector2(560.0, -560.0), -0.25, Vector2(28.0, 20.0), 1.0],
		["res://Assets/handcrafted/forge/industrial_13_cooling_tower_breached.glb", Vector2(-740.0, -360.0), 0.5, Vector2(22.0, 22.0), 1.0],
		["res://Assets/handcrafted/forge/industrial_24_blast_furnace_shell.glb", Vector2(740.0, -360.0), -0.4, Vector2(22.0, 22.0), 1.0],
		["res://Assets/handcrafted/forge/industrial_07_unfinished_workshop_3f.glb", Vector2(0.0, -680.0), 0.0, Vector2(24.0, 20.0), 1.0],
		["res://Assets/handcrafted/forge/industrial_03_smokestack_breached_flue.glb", Vector2(-380.0, -760.0), 0.3, Vector2(14.0, 14.0), 1.0],
		["res://Assets/handcrafted/forge/swamp_01_flooded_pumping_station.glb", Vector2(-560.0, 520.0), 0.2, Vector2(20.0, 20.0), 1.0],
		["res://Assets/handcrafted/forge/swamp_22_marsh_boardwalk_tower.glb", Vector2(560.0, 520.0), -0.3, Vector2(18.0, 18.0), 1.0],
		["res://Assets/handcrafted/forge/swamp_03_half_sunk_river_barge.glb", Vector2(-280.0, 720.0), 0.6, Vector2(20.0, 10.0), 1.0],
		["res://Assets/handcrafted/forge/swamp_09_rotting_watchtower_marsh.glb", Vector2(320.0, 720.0), -0.4, Vector2(14.0, 14.0), 1.0],
	]
	for sp in specs:
		var path := String(sp[0])
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		var pos2: Vector2 = sp[1]
		var yaw := float(sp[2])
		var half2: Vector2 = sp[3]
		var scl := float(sp[4])
		var gy := _height(map_name, pos2.x, pos2.y)
		inst.position = Vector3(pos2.x, gy - 0.15, pos2.y)
		inst.rotation.y = yaw
		inst.scale = Vector3.ONE * scl
		outer_root.add_child(inst)
		for mi_node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_node as MeshInstance3D
			if mi != null:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 580.0
				mi.visibility_range_end_margin = 40.0
		var col_body := StaticBody3D.new()
		col_body.collision_layer = 1
		col_body.collision_mask = 1
		inst.add_child(col_body)
		for mi_node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_node as MeshInstance3D
			if mi != null and mi.mesh != null:
				_add_mesh_collision(col_body, mi)
		register_hard_surface_box(pos2, half2, yaw)
		register_structure_exclusion(pos2, half2, gy + 24.0)
		reserve_area(pos2, maxf(half2.x, half2.y) + 8.0)

	# Outer storage containers in one lightweight MultiMesh (1 draw call).
	if CC0PropLibrary.has_prop("shipping_container_cc0"):
		var cc0_xfs: Array[Transform3D] = []
		for yard in [Vector2(-560.0, -520.0), Vector2(560.0, -520.0), Vector2(0.0, -640.0)]:
			var yc: Vector2 = yard
			register_hard_surface_box(yc, Vector2(24.0, 14.0), 0.0)
			for k in range(6):
				var cx := yc.x - 10.0 + float(k % 3) * 8.5
				var cz := yc.y - 4.0 + float(k / 3) * 4.5
				var cy := _height(map_name, cx, cz)
				cc0_xfs.append(Transform3D(Basis(Vector3.UP, 0.05 * float(k)), Vector3(cx, cy, cz)))
		CC0PropLibrary.spawn_multimesh(outer_root, "PromzonaOuterContainers",
				"shipping_container_cc0", cc0_xfs, 520.0, false)
	else:
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3(6.4, 2.5, 2.6)
		var cmat := _pbr("steel", Color(0.32, 0.38, 0.34), 0.28)
		var xfs: Array = []
		for yard in [Vector2(-560.0, -520.0), Vector2(560.0, -520.0), Vector2(0.0, -640.0)]:
			var yc: Vector2 = yard
			register_hard_surface_box(yc, Vector2(24.0, 14.0), 0.0)
			for k in range(6):
				var cx := yc.x - 10.0 + float(k % 3) * 8.5
				var cz := yc.y - 4.0 + float(k / 3) * 4.5
				var cy := _height(map_name, cx, cz) + 1.25
				xfs.append(Transform3D(Basis(Vector3.UP, 0.05 * float(k)), Vector3(cx, cy, cz)))
		var c_mmi := _multimesh(outer_root, "PromzonaOuterContainers", box_mesh, cmat, xfs, false)
		if c_mmi != null:
			c_mmi.visibility_range_end = 520.0
			c_mmi.visibility_range_end_margin = 35.0


# ===========================================================================
#  Authored Blender landmark pass
# ===========================================================================
## Adds the detailed GLB landmarks on top of the procedural terrain.  Positions
## are chosen to reinforce existing roads, river crossings, trench lines and
## industrial yards rather than replacing the map layout.
static func _build_blender_landmarks(root: Node3D, map_name: String) -> void:
	match map_name:
		"village":
			var river_x := -140.0 + 18.0 * sin(40.0 * 0.011)
			var bridge_y := _bank_height(map_name, river_x, 40.0, 23.0) - 3.85 + 0.15
			var concrete_bridge := ASSETS.spawn(root, "concrete_bridge",
					Vector3(river_x, bridge_y, 40.0), 0.0)
			_wrap_landmark(root, concrete_bridge, 1900.0, 550)
			reserve_area(Vector2(river_x, 40.0), 24.0)
			var river_x2 := -140.0 + 18.0 * sin(140.0 * 0.011)
			var bridge_y2 := _bank_height(map_name, river_x2, 140.0, 12.5) - 3.08 + 0.12
			var wooden_bridge := ASSETS.spawn(root, "wooden_bridge",
					Vector3(river_x2, bridge_y2, 140.0), 0.0)
			_wrap_landmark(root, wooden_bridge, 1200.0, 400)
			reserve_area(Vector2(river_x2, 140.0), 16.0)
			var cp_site := _reserve_near_site(root, map_name, Vector2(18.0, 136.0), 10.0, 28.0, true)
			if cp_site != Vector2.INF:
				_destructible_on(root, map_name, "checkpoint", cp_site, -0.2, 900.0, 300)
				add_contact_shadow(root, map_name, cp_site, 10.0, "VillageCheckpoint")
			var bk_site := _reserve_near_site(root, map_name, Vector2(-72.0, 24.0), 10.0, 28.0, false)
			if bk_site != Vector2.INF:
				_destructible_on(root, map_name, "bunker", bk_site, 0.1, 1200.0, 400)
				add_contact_shadow(root, map_name, bk_site, 10.0, "VillageBunker")
			for p in [Vector2(-12.0, 124.0), Vector2(-115.0, 62.0), Vector2(-110.0, 24.0)]:
				if not _hall_clear_zone(map_name, p.x, p.y):
					_asset_on(root, map_name, "hedgehog", p, float(p.x) * 0.01)
			_asset_on(root, map_name, "sandbag_wall", Vector2(-95.0, 88.0), 0.08)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(36.0, -48.0), 0.7)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(-112.0, 74.0), 1.4)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(142.0, 138.0), 0.3)

			var MS = load("res://scripts/util/military_structures.gd")
			if MS != null:
				MS.spawn_map_military_objects(root, map_name)

		"industrial":
			var arch_site := _reserve_near_site(root, map_name, Vector2(-42.0, 128.0), 12.0, 28.0, true)
			if arch_site != Vector2.INF:
				_destructible_on(root, map_name, "arch", arch_site, 0.55, 900.0, 300)
				add_contact_shadow(root, map_name, arch_site, 12.0, "IndArch")
			for p in [Vector2(-68.0, 135.0), Vector2(128.0, 48.0), Vector2(-118.0, 96.0)]:
				_asset_on(root, map_name, "hedgehog", p, float(p.y) * 0.01)
			_asset_on(root, map_name, "sandbag_wall", Vector2(-92.0, 128.0), 0.35)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(-142.0, 132.0), 0.4)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(18.0, 146.0), 1.0)

			var MC_ind = load("res://scripts/util/moving_crane.gd")
			if MC_ind != null:
				var c1 := _reserve_near_site(root, map_name, Vector2(78.0, -48.0), 14.0, 28.0, false)
				if c1 != Vector2.INF:
					var cy1 := _height(map_name, c1.x, c1.y)
					root.add_child(MC_ind.create_gantry_crane(Vector3(c1.x, cy1, c1.y), 0.0, 44.0))
					add_contact_shadow(root, map_name, c1, 16.0, "GantryCrane")
				var c2 := _reserve_near_site(root, map_name, Vector2(-118.0, 18.0), 14.0, 28.0, false)
				if c2 != Vector2.INF:
					var cy2 := _height(map_name, c2.x, c2.y)
					root.add_child(MC_ind.create_rotating_tower_crane(Vector3(c2.x, cy2, c2.y), 0.25))
					add_contact_shadow(root, map_name, c2, 14.0, "TowerCrane")

			var MS_ind = load("res://scripts/util/military_structures.gd")
			if MS_ind != null:
				MS_ind.spawn_map_military_objects(root, map_name)

		"wetlands":
			ASSETS.spawn(root, "destroyed_bridge", Vector3(0.0, water_level(map_name), -82.0), 0.0)
			ASSETS.spawn(root, "wooden_bridge", Vector3(102.0, water_level(map_name) - 0.15, -82.0), PI * 0.5)
			ASSETS.spawn(root, "destroyed_bridge", Vector3(14.0, water_level(map_name), 18.0), 0.0)
			reserve_area(Vector2(0.0, -82.0), 16.0)
			reserve_area(Vector2(102.0, -82.0), 16.0)
			reserve_area(Vector2(14.0, 18.0), 16.0)
			var wb1 := _reserve_near_site(root, map_name, Vector2(-12.0, 48.0), 10.0, 28.0, false)
			if wb1 != Vector2.INF:
				_destructible_on(root, map_name, "bunker", wb1, 0.18, 1200.0, 400)
				add_contact_shadow(root, map_name, wb1, 10.0, "WetBunker1")
			var wb2 := _reserve_near_site(root, map_name, Vector2(138.0, -32.0), 10.0, 28.0, false)
			if wb2 != Vector2.INF:
				_destructible_on(root, map_name, "observation_post", wb2, -0.4, 800.0, 250)
				add_contact_shadow(root, map_name, wb2, 10.0, "WetObs")
			for p in [Vector2(-32.0, 82.0), Vector2(0.0, 76.0), Vector2(124.0, 78.0), Vector2(-118.0, 56.0)]:
				_asset_on(root, map_name, "hedgehog", p, float(p.x) * 0.012)
			_asset_on(root, map_name, "sandbag_wall", Vector2(-22.0, 54.0), 0.12)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(142.0, 140.0), 0.8)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(-138.0, 142.0), 1.8)

			var MS_wet = load("res://scripts/util/military_structures.gd")
			if MS_wet != null:
				MS_wet.spawn_map_military_objects(root, map_name)

		"promzona_plavni":
			_build_promzona_bridges(root, map_name)
			var MC_prom = load("res://scripts/util/moving_crane.gd")
			if MC_prom != null:
				var g1 := _reserve_near_site(root, map_name, Vector2(105.0, -105.0),
						14.0, 28.0, false)
				if g1 != Vector2.INF:
					root.add_child(MC_prom.create_gantry_crane(
							Vector3(g1.x, _height(map_name, g1.x, g1.y), g1.y), 0.0, 46.0))
					add_contact_shadow(root, map_name, g1, 16.0, "PromGantryCrane")
				var g2 := _reserve_near_site(root, map_name, Vector2(-150.0, -210.0),
						14.0, 28.0, false)
				if g2 != Vector2.INF:
					root.add_child(MC_prom.create_rotating_tower_crane(
							Vector3(g2.x, _height(map_name, g2.x, g2.y), g2.y), 0.25))
					add_contact_shadow(root, map_name, g2, 14.0, "PromTowerCrane")
			for p in [Vector2(-200.0, -260.0), Vector2(190.0, -180.0),
					Vector2(-180.0, -60.0)]:
				_asset_on(root, map_name, "hedgehog", p, float(p.x) * 0.01)
			_asset_on(root, map_name, "sandbag_wall", Vector2(-60.0, -100.0), 0.20)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(-250.0, -300.0), 0.4)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(-300.0, 120.0), 1.1)
			var MS_prom = load("res://scripts/util/military_structures.gd")
			if MS_prom != null:
				MS_prom.spawn_map_military_objects(root, map_name)

		_:
			var sb1 := _reserve_near_site(root, map_name, Vector2(-95.0, -108.0), 11.0, 28.0, false)
			if sb1 != Vector2.INF:
				_destructible_on(root, map_name, "bunker", sb1, -0.2, 1200.0, 400)
				add_contact_shadow(root, map_name, sb1, 11.0, "SteppeBunker")
			var sb2 := _reserve_near_site(root, map_name, Vector2(-42.0, -135.0), 10.0, 28.0, false)
			if sb2 != Vector2.INF:
				_destructible_on(root, map_name, "observation_post", sb2, 0.4, 800.0, 250)
				add_contact_shadow(root, map_name, sb2, 10.0, "SteppeObs")
			for p in [Vector2(-145.0, -10.0), Vector2(-95.0, -12.0), Vector2(72.0, -12.0), Vector2(128.0, -10.0)]:
				_asset_on(root, map_name, "hedgehog", p, float(p.x) * 0.01)
			_asset_on(root, map_name, "sandbag_wall", Vector2(-128.0, -62.0), 0.2)
			_asset_on(root, map_name, "vegetation/oak_hero", Vector2(-148.0, 96.0), 0.6)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(142.0, 128.0), 0.3)
			_asset_on(root, map_name, "vegetation/pine_hero", Vector2(20.0, -148.0), 2.4)

			var MS_stp = load("res://scripts/util/military_structures.gd")
			if MS_stp != null:
				MS_stp.spawn_map_military_objects(root, map_name)


## Two solid canal crossings at the ±110 m corridors.  The west span is a
## concrete girder bridge; the east span is a timber/bailey deck.  Both have
## continuous box-collision decks flush with the dry approach causeways.
static func _build_promzona_bridges(root: Node3D, map_name: String) -> void:
	var concrete := _pbr("hall_concrete", Color(0.68, 0.66, 0.62), 0.18)
	var asphalt := _pbr("asphalt", Color(0.44, 0.44, 0.46), 0.22)
	var steel := _pbr("hall_metal", Color(0.44, 0.47, 0.50), 0.24)
	var rust := _pbr("hall_rust", Color(0.56, 0.36, 0.24), 0.26)
	var timber := _pbr("wood", Color(0.56, 0.44, 0.30), 0.30)
	for west in [true, false]:
		var bx := -110.0 if west else 110.0
		var cz := 10.0 + 12.0 * sin(bx * 0.012)
		var bridge_root := Node3D.new()
		bridge_root.name = "CanalBridgeWest" if west else "CanalBridgeEast"
		root.add_child(bridge_root)
		var deck_top := 1.15
		var deck_len := 46.0
		var deck_width := 22.0
		# Structural slab + flush wearing surface.
		_add_box(bridge_root, Vector3(bx, deck_top - 0.32, cz),
				Vector3(deck_width, 0.64, deck_len), concrete, 0.0, true)
		_add_box(bridge_root, Vector3(bx, deck_top + 0.02, cz),
				Vector3(deck_width - 2.4, 0.08, deck_len - 1.0),
				asphalt if west else timber, 0.0, false)
		# Parapets / timber rails with solid collision.
		for sx in [-1.0, 1.0]:
			_add_box(bridge_root, Vector3(bx + sx * (deck_width * 0.5 - 0.35),
					deck_top + 0.60, cz), Vector3(0.55, 1.20, deck_len),
					concrete if west else timber, 0.0, true)
			if not west:
				for post_z in range(-20, 21, 4):
					_add_box(bridge_root,
							Vector3(bx + sx * (deck_width * 0.5 - 0.35),
									deck_top + 1.32, cz + float(post_z)),
							Vector3(0.22, 0.88, 0.22), timber, 0.0, true)
		# Under-deck girders / timber bailey chords.
		for gx in [-7.2, -2.4, 2.4, 7.2]:
			_add_box(bridge_root, Vector3(bx + gx, deck_top - 0.80, cz),
					Vector3(0.45, 0.72, deck_len - 2.0),
					rust if west else steel, 0.0, true)
		for gz in [-16.0, -8.0, 0.0, 8.0, 16.0]:
			_add_box(bridge_root, Vector3(bx, deck_top - 0.92, cz + gz),
					Vector3(deck_width - 2.0, 0.45, 0.42), steel, 0.0, true)
		# Piers standing in the canal + abutment blocks on both banks.
		for px in [-7.0, 7.0]:
			for pz in [-9.0, 9.0]:
				_add_cylinder(bridge_root, Vector3(bx + px, -1.55, cz + pz),
						1.15, 5.6, concrete, 0.0, true)
				_add_cylinder(bridge_root,
						Vector3(bx + px, deck_top - 0.72, cz + pz),
						1.35, 0.50, rust, 0.0, true)
		for sz in [-1.0, 1.0]:
			_add_box(bridge_root,
					Vector3(bx, 0.45, cz + sz * (deck_len * 0.5 - 1.5)),
					Vector3(deck_width + 2.0, 3.0, 3.0), concrete, 0.0, true)
		# Diagonal braces read as a bailey truss on the timber span.
		if not west:
			for k in range(-5, 6):
				var brace := _add_box(bridge_root,
						Vector3(bx + 10.4, deck_top + 0.40,
								cz + float(k) * 4.0),
						Vector3(0.16, 1.7, 0.16), timber)
				if brace != null:
					brace.rotation.x = 0.55
					brace.position.x = bx - 10.4 if k % 2 == 0 else bx + 10.4
		reserve_area(Vector2(bx, cz), 30.0)
		register_structure_exclusion(Vector2(bx, cz),
				Vector2(deck_width * 0.5, deck_len * 0.5), deck_top + 1.6)
		register_hard_surface_box(Vector2(bx, cz),
				Vector2(deck_width * 0.5 + 2.5, deck_len * 0.5 + 4.5), 0.0)
		add_contact_shadow_rect(root, map_name, Vector2(bx, cz),
				Vector2(deck_width, deck_len), 0.0, 0.7)


## Low-lying fog volumes: the atmospheric layer that makes the low sun read
## through the scene (morning mist over the river and marsh, dust over the
## steppe, cool air in the village lane).
static func _add_map_mist(root: Node3D, map_name: String) -> void:
	var specs: Array = []
	match map_name:
		"village":
			var rx := -140.0 + 18.0 * sin(60.0 * 0.011)
			specs = [
				[Vector2(rx, 20.0), Vector3(64.0, 8.0, 190.0), 0.018],
			]
		"wetlands":
			specs = [
				[Vector2(20.0, -50.0), Vector3(210.0, 6.0, 110.0), 0.020],
				[Vector2(-95.0, 75.0), Vector3(130.0, 5.0, 90.0), 0.014],
			]
		"steppe":
			specs = [
				[Vector2(30.0, 35.0), Vector3(220.0, 7.0, 120.0), 0.012],
				[Vector2(36.0, 128.0), Vector3(110.0, 6.0, 65.0), 0.008],
			]
	for spec in specs:
		var p: Vector2 = spec[0]
		var size: Vector3 = spec[1]
		var gy := _height(map_name, p.x, p.y)
		var fog := FogVolume.new()
		fog.position = Vector3(p.x, gy + size.y * 0.35, p.y)
		fog.size = size
		var fm := FogMaterial.new()
		fm.density = float(spec[2])
		fm.albedo = Color(0.84, 0.87, 0.90)
		fm.edge_fade = 0.8
		fm.height_falloff = 0.3
		fog.material = fm
		root.add_child(fog)
	if _is_mobile_platform():
		_add_mobile_mist_ribbons(root, map_name)


static func _asset_on(root: Node3D, map_name: String, asset_name: String,
		p: Vector2, yaw: float = 0.0, sink: float = 0.0,
		scale_f: float = 1.0) -> Node3D:
	# Hero oak/pine GLBs had a different silhouette and material set from the
	# MultiMesh forest.  Route them through the same authored library so every
	# tree on every map uses one style.
	if asset_name == "vegetation/oak_hero":
		return _spawn_library_tree(root, map_name, p, false, yaw, scale_f)
	if asset_name == "vegetation/pine_hero":
		return _spawn_library_tree(root, map_name, p, true, yaw, scale_f)
	var y := _height(map_name, p.x, p.y) - sink
	return ASSETS.spawn(root, asset_name, Vector3(p.x, y, p.y), yaw, scale_f)


## A single large tree from the shared Blender vegetation library.  Same trunk
## and leaf-card materials as the MultiMesh belts, just scaled for hero trees.
static func _spawn_library_tree(root: Node3D, map_name: String, p: Vector2,
		_pine: bool, yaw: float, scale_f: float) -> Node3D:
	if _tree_clear_zone(map_name, p.x, p.y) or _hall_clear_zone(map_name, p.x, p.y) \
			or _farm_clear_zone(map_name, p.x, p.y):
		return null
	var variants := VEGETATION.trees()
	if variants.is_empty():
		return null
	var variant: Dictionary = {}
	for v in variants:
		if not bool(v.get("pine", false)):
			variant = v
			break
	if variant.is_empty():
		return null
	var s := clampf(1.25 * maxf(scale_f, 0.5), 1.15, 1.65)
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s),
			Vector3(p.x, _height(map_name, p.x, p.y), p.y))
	(_hero_tree_slots["oak"] as Array).append(xf)
	return null


## Turn all collected hero-tree transforms into two MultiMesh draws (one oak
## trunk, one oak leaf card).  Using a single hero variant also keeps the
## 60 FPS draw budget intact while every tree still comes from the same library.
static func _flush_library_trees(root: Node3D) -> void:
	var variants := VEGETATION.trees()
	if variants.is_empty():
		return
	var raw_xfs: Array = []
	raw_xfs.append_array(_hero_tree_slots["oak"] as Array)
	raw_xfs.append_array(_hero_tree_slots["pine"] as Array)
	(_hero_tree_slots["oak"] as Array).clear()
	(_hero_tree_slots["pine"] as Array).clear()
	if raw_xfs.is_empty():
		return
	var wl := water_level(_current_map)
	var xfs: Array = []
	for item in raw_xfs:
		var xf: Transform3D = item
		var px := xf.origin.x
		var pz := xf.origin.z
		if absf(px) > 168.0 or absf(pz) > 168.0:
			continue
		if _road_factor(_current_map, px, pz) >= 0.16:
			continue
		if _height(_current_map, px, pz) < wl + 0.45:
			continue
		if _tutorial_clear_zone(px, pz) or _hall_clear_zone(_current_map, px, pz) \
				or _farm_clear_zone(_current_map, px, pz) \
				or _tree_clear_zone(_current_map, px, pz):
			continue
		var p2 := Vector2(px, pz)
		var too_close := false
		for prev in _placed_tree_positions:
			if p2.distance_to(prev) < 10.5:
				too_close = true
				break
		if too_close:
			continue
		_placed_tree_positions.append(p2)
		xfs.append(xf)
	if xfs.is_empty():
		return
	var variant: Dictionary = {}
	for v in variants:
		if not bool(v.get("pine", false)):
			variant = v
			break
	if variant.is_empty():
		return
	var veg_range := float(QualityManager.get_value("veg_range", 560.0))
	var q_lvl := QualityManager.get_active_level()
	var detail_lvl := 0.34 if q_lvl == QualityManager.Level.HIGH else \
			(0.28 if q_lvl == QualityManager.Level.MEDIUM else 0.20)
	var leaf_mesh_ref: Mesh = variant["leaves"]
	if leaf_mesh_ref is ArrayMesh:
		var lmat := (leaf_mesh_ref as ArrayMesh).surface_get_material(0) as ShaderMaterial
		if lmat != null:
			lmat.set_shader_parameter("leaf_detail", detail_lvl)
			lmat.set_shader_parameter("crown_ao", 0.62)
			lmat.set_shader_parameter("backlight_strength", 0.38)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_current_map) + 3391
	for part in ["trunk", "leaves"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = variant[part]
		mm.use_custom_data = (part == "leaves")
		mm.instance_count = xfs.size()
		for i in range(xfs.size()):
			var txf: Transform3D = xfs[i]
			mm.set_instance_transform(i, txf)
			if part == "trunk":
				add_contact_shadow(root, _current_map, Vector2(txf.origin.x, txf.origin.z),
						3.4 * txf.basis.get_scale().x, "HeroTree", 0.76)
			else:
				mm.set_instance_custom_data(i, _tree_crown_tint(rng, _current_map))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "HeroTrees_" + part
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				if part == "trunk" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = veg_range
		mmi.visibility_range_end_margin = 60.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mmi)

	# Trunk collision for hero trees so drones collide with tree trunks
	for xf in xfs:
		var t: Transform3D = xf
		var s: float = t.basis.get_scale().x
		var t_body := StaticBody3D.new()
		t_body.name = "HeroTreeTrunkCol"
		t_body.position = t.origin + Vector3(0.0, 3.2 * s, 0.0)
		t_body.collision_layer = 1
		t_body.collision_mask = 1
		var t_cs := CollisionShape3D.new()
		var t_shape := CylinderShape3D.new()
		t_shape.radius = 0.38 * s
		t_shape.height = 6.4 * s
		t_cs.shape = t_shape
		t_body.add_child(t_cs)
		root.add_child(t_body)


## Spawns a landmark and attaches a destructible proxy.  The proxy does not add
## geometry: it hides the GLB and replaces it with rubble when its HP reaches 0.
static func _destructible_on(root: Node3D, map_name: String, asset_name: String,
		p: Vector2, yaw: float = 0.0, hp: float = 1600.0, pts: int = 500,
		sink: float = 0.0) -> Node3D:
	var inst := _asset_on(root, map_name, asset_name, p, yaw, sink)
	_wrap_landmark(root, inst, hp, pts)
	return inst


static func _wrap_landmark(root: Node3D, inst: Node3D, hp: float, pts: int) -> void:
	if inst == null or OS.has_environment("QA_NO_DESTRUCTIBLES"):
		return
	var dl := DESTRUCTIBLE_LANDMARK.new()
	dl.name = "Destructible_" + String(inst.name)
	root.add_child(dl)
	dl.position = _local_transform_to_root(inst, root).origin
	dl.setup(inst, hp, pts)
	var level := root.get_parent()
	if level != null and level.has_method("_on_building_destroyed"):
		dl.destroyed.connect(Callable(level, "_on_building_destroyed"))


static func _bank_height(map_name: String, x: float, z: float, half_span: float) -> float:
	return maxf(_height(map_name, x - half_span, z),
			_height(map_name, x + half_span, z))


static func _build_steppe(root: Node3D, map_name: String) -> void:
	# Compact farmstead inside ±155 m with clear flight corridor around all buildings.
	var farm_site := _reserve_near_site(root, map_name, Vector2(-128.0, 38.0), 18.0, 28.0, false)
	if farm_site != Vector2.INF:
		var fy := footprint_surface_height(map_name, farm_site, 12.0, 10.0, 0.4) - 0.15
		_spawn_cottage(root, "cottage_a", farm_site, fy, 0.4, 0)
		ASSETS.spawn_prop(root, "prop_hay",
				Vector3(farm_site.x + 8.0, _height(map_name, farm_site.x + 8.0, farm_site.y - 6.0), farm_site.y - 6.0), 0.0, 1.0)
		ASSETS.spawn_prop(root, "prop_fence",
				Vector3(farm_site.x + 12.0, _height(map_name, farm_site.x + 12.0, farm_site.y - 6.0), farm_site.y - 6.0), 0.0, 1.0)
		add_contact_shadow(root, map_name, farm_site, 16.0, "SteppeFarmstead")
	# Farm track from the field into the compacted farm yard.
	_ribbon(root, PackedVector2Array([Vector2(54, 168), Vector2(46, 148),
			Vector2(36, 128)]), 3.0, _pbr("dirt", Color(0.80, 0.66, 0.50), 0.30), 0.06)
	for off in [-1.1, 1.1]:
		_ribbon(root, PackedVector2Array([Vector2(54.0 + off, 168), Vector2(46.0 + off, 148),
				Vector2(36.0 + off, 128)]), 0.42,
				_pbr("dirt", Color(0.45, 0.36, 0.27), 0.40), 0.075)
	# Burnt armour strictly inside ±150 m along the trench line.
	for p in [Vector2(-132, -98), Vector2(-58, -28), Vector2(88, -96),
			Vector2(142, -52), Vector2(-148, -18)]:
		_add_burnt_tank(root, map_name, p, 0.6)

	# Windbreak shelterbelt compacted inside playable grass bounds.
	_add_windbreak(root, map_name, Vector2(-158, 108), Vector2(156, 126))

	# Active Military Early Warning Radar Station inside ±152 m.
	var radar_site := _reserve_near_site(root, map_name, Vector2(-132.0, -132.0), 14.0, 28.0, false)
	if radar_site != Vector2.INF:
		var radar_pos := Vector3(radar_site.x, _height(map_name, radar_site.x, radar_site.y), radar_site.y)
		var radar := MOVING_RADAR.create_radar(radar_pos, 0.4)
		root.add_child(radar)
		add_contact_shadow(root, map_name, radar_site, 12.0, "SteppeRadar")
		for off in [Vector2(-9.0, 7.0), Vector2(9.0, -8.0)]:
			var tp: Vector2 = radar_site + (off as Vector2)
			_asset_on(root, map_name, "vegetation/pine_hero", tp, tp.x * 0.02)
		for off in [Vector2(-7.0, -6.0), Vector2(7.0, 6.0)]:
			var hp: Vector2 = radar_site + (off as Vector2)
			_asset_on(root, map_name, "hedgehog", hp, hp.y * 0.01)
		ASSETS.spawn_prop(root, "prop_crate",
				Vector3(radar_site.x + 5.0, _height(map_name, radar_site.x + 5.0, radar_site.y - 4.0), radar_site.y - 4.0), 0.3)


static func _build_village(root: Node3D, map_name: String) -> void:
	# PBR village palette for the curated village landmarks.
	var wall_plaster := _pbr("plaster", Color(0.96, 0.92, 0.86), 0.20)
	var wall_brick := _pbr("brick", Color(0.94, 0.88, 0.82), 0.24)
	var roof_tile := _pbr("roof", Color(0.96, 0.91, 0.86), 0.26)
	var roof_metal := _pbr("steel", Color(0.46, 0.48, 0.46), 0.24)
	var stone := _pbr("concrete", Color(0.84, 0.82, 0.76), 0.22)
	var wood := _pbr("wood", Color(0.86, 0.78, 0.66), 0.30)
	var dark := _mat(Color(0.08, 0.08, 0.07), 0.85)
	var glass := _mat(Color(0.035, 0.055, 0.070), 0.10, 0.35)
	var wl := water_level(map_name)

	# Church with bell tower - reserved with clear flight corridor.
	var cp := _reserve_near_site(root, map_name, Vector2(18.0, -68.0), 15.0, 28.0, false)
	if cp != Vector2.INF:
		var cy := _height(map_name, cp.x, cp.y)
		_add_box(root, Vector3(cp.x, cy + 0.35, cp.y), Vector3(14.2, 0.7, 23.2), stone, 0.0, true)
		_add_box(root, Vector3(cp.x, cy + 5.0, cp.y), Vector3(13.0, 10.0, 22.0), wall_brick, 0.0, true)
		_add_prism(root, Vector3(cp.x, cy + 11.2, cp.y), Vector3(14.4, 3.4, 23.4), roof_tile, 0.0)
		_add_box(root, Vector3(cp.x, cy + 11.0, cp.y - 12.0), Vector3(7.0, 22.0, 7.0), wall_brick, 0.0, true)
		_add_prism(root, Vector3(cp.x, cy + 23.5, cp.y - 12.0), Vector3(8.0, 4.0, 8.0), roof_metal, 0.0)
		_add_box(root, Vector3(cp.x, cy + 26.0, cp.y - 12.0), Vector3(0.16, 2.6, 0.16), dark, 0.0, true)
		_add_box(root, Vector3(cp.x, cy + 26.4, cp.y - 12.0), Vector3(1.4, 0.16, 0.16), dark, 0.0, true)
		for z in [-8.0, -2.0, 4.0, 9.0]:
			for sx in [-1.0, 1.0]:
				_add_box(root, Vector3(cp.x + sx * 6.85, cy + 3.4, cp.y + z),
						Vector3(0.55, 6.8, 1.1), stone, 0.0, true)
				_add_box(root, Vector3(cp.x + sx * 6.53, cy + 5.0, cp.y + z),
						Vector3(0.08, 2.5, 0.95), glass, 0.0, false)
		_add_box(root, Vector3(cp.x, cy + 1.35, cp.y + 11.05), Vector3(1.8, 2.7, 0.22),
				wood, 0.0, true)
		_add_box(root, Vector3(cp.x, cy + 2.8, cp.y + 11.12), Vector3(2.2, 0.18, 0.34),
				roof_tile, 0.0, true)
		add_contact_shadow(root, map_name, cp, 15.0, "VillageChurch")

	# Dynamic Scenic Windmill atop the west bluff inside ±152 m.
	var wm_site := _reserve_near_site(root, map_name, Vector2(-95.0, 118.0), 12.0, 28.0, false)
	if wm_site != Vector2.INF:
		var windmill_pos := Vector3(wm_site.x, _height(map_name, wm_site.x, wm_site.y), wm_site.y)
		var windmill := MOVING_WINDMILL.create_windmill(windmill_pos, -0.2)
		root.add_child(windmill)
		add_contact_shadow(root, map_name, wm_site, 12.0, "VillageWindmill")

	# Dynamic River Patrol Boat cruising the real village river channel (x ≈ -140 + 18*sin(z*0.011)).
	var village_river_wps: Array[Vector3] = []
	for rz in [-145.0, -70.0, 0.0, 75.0, 145.0, 75.0, 0.0, -70.0]:
		var rx := -140.0 + 18.0 * sin(rz * 0.011)
		village_river_wps.append(Vector3(rx, wl, rz))
	var v_boat := MOVING_PATROL_BOAT.create_patrol_boat(village_river_wps, wl, 0.0)
	root.add_child(v_boat)
	if _is_mobile_platform():
		_build_village_river_reeds(root, map_name, wl)

	# One curated cottage + barn homestead cleanly outside HeroHall and road bounds.
	var farm_site := _reserve_near_site(root, map_name, Vector2(-34.0, 56.0), 14.0, 28.0, false)
	if farm_site != Vector2.INF:
		var fy := footprint_surface_height(map_name, farm_site, 10.0, 9.0, 0.15) - 0.15
		_spawn_cottage(root, "cottage_a", farm_site, fy, 0.15, 0)
		_add_cottage_yard(root, farm_site, fy, 9.5, 8.0, 0.15, stone, wood)
		add_contact_shadow(root, map_name, farm_site, 14.0, "VillageCottage")
		var well_p := farm_site + Vector2(10.0, -6.0)
		_add_well(root, well_p, _height(map_name, well_p.x, well_p.y), stone, wood, roof_tile)
		for entry in [
			["prop_hay", Vector2(11.0, 5.0), 0.3, 1.0],
			["prop_logs", Vector2(-8.0, -7.0), 0.9, 0.9],
			["prop_barrel", Vector2(8.0, 8.0), 0.2, 1.0],
			["prop_fence", Vector2(5.0, -10.0), 0.0, 1.0],
		]:
			var pp: Vector2 = farm_site + (entry[1] as Vector2)
			if _height(map_name, pp.x, pp.y) > wl + 0.6:
				ASSETS.spawn_prop(root, String(entry[0]),
						Vector3(pp.x, _height(map_name, pp.x, pp.y), pp.y),
						float(entry[2]), float(entry[3]))

	for p in [Vector2(-64, 4), Vector2(-112, -88)]:
		_add_power_pole(root, p, _height(map_name, p.x, p.y), wood, stone)

	# Dirt track linking the village homestead to the southern approach inside ±155 m.
	_ribbon(root, PackedVector2Array([Vector2(-48, 134), Vector2(-36, 94),
			Vector2(-24, 58)]), 3.4, _pbr("dirt", Color(0.56, 0.46, 0.36), 0.30), 0.06)
	for off in [-1.2, 1.2]:
		_ribbon(root, PackedVector2Array([Vector2(-48 + off, 134), Vector2(-36 + off, 94),
				Vector2(-24 + off, 58)]), 0.45,
				_pbr("dirt", Color(0.36, 0.29, 0.23), 0.40), 0.075)

	for p in [Vector2(18, 128), Vector2(-14, 108), Vector2(142, 138)]:
		if not _hall_clear_zone(map_name, p.x, p.y) and not _structure_clear_zone(map_name, p.x, p.y):
			_asset_on(root, map_name, "vegetation/oak_hero", p, float(p.x) * 0.02, 0.0, 0.65)
	for p in [Vector2(-118, 132), Vector2(126, 124), Vector2(138, -112)]:
		if not _hall_clear_zone(map_name, p.x, p.y) and not _structure_clear_zone(map_name, p.x, p.y):
			_asset_on(root, map_name, "vegetation/pine_hero", p, float(p.y) * 0.03, 0.0, 0.68)

	# Burnt vehicles inside compact road corridor.
	for p in [Vector2(-28, 136), Vector2(-92, 18)]:
		_add_burnt_tank(root, map_name, p, 1.1)


## Facade trim, porch, shutters, chimney, foundation and front fence.  This is
## deliberately simple geometry, but PBR materials and the layered silhouette
## (plinth -> wall -> windows -> eaves -> roof -> chimney) break the box look.
static func _dress_house(root: Node3D, p: Vector2, y: float, w: float, d: float,
		h: float, yaw: float, wall: Material, roof: Material, stone: Material,
		wood: Material, glass: Material) -> void:
	var base := Vector3(p.x, y, p.y)
	var basis := Basis(Vector3.UP, yaw)
	# Stone plinth.
	_add_box(root, base + Vector3(0, 0.22, 0), Vector3(w + 0.55, 0.44, d + 0.55),
			stone, yaw, true)
	# Chimney.
	var chimney := base + basis * Vector3(w * 0.28, h + 2.65, d * 0.18)
	_add_box(root, chimney, Vector3(0.72, 3.1, 0.72), stone, yaw, true)
	_add_box(root, chimney + Vector3(0, 1.6, 0), Vector3(0.9, 0.16, 0.9), roof, yaw, true)
	# Front door + frame + porch.
	var door := base + basis * Vector3(0.0, 1.35, d * 0.5 + 0.02)
	_add_box(root, door, Vector3(1.3, 2.35, 0.12), wood, yaw, true)
	for sx in [-0.72, 0.72]:
		_add_box(root, base + basis * Vector3(sx, 1.35, d * 0.5 + 0.04),
				Vector3(0.14, 2.55, 0.18), stone, yaw, true)
	_add_box(root, base + basis * Vector3(0.0, 2.62, d * 0.5 + 0.04),
			Vector3(1.68, 0.16, 0.20), stone, yaw, true)
	var porch := base + basis * Vector3(0.0, 2.75, d * 0.5 + 0.85)
	_add_box(root, porch, Vector3(2.2, 0.16, 1.55), roof, yaw, true)
	for sx in [-0.92, 0.92]:
		_add_box(root, base + basis * Vector3(sx, 1.35, d * 0.5 + 1.45),
				Vector3(0.13, 2.7, 0.13), wood, yaw, true)
	# Window frames and shutters on both long facades.
	for sz in [-1.0, 1.0]:
		for cx in [-0.28 * w, 0.0, 0.28 * w]:
			var c := base + basis * Vector3(cx, 1.95, sz * (d * 0.5 + 0.06))
			_add_box(root, c + Vector3(0, 0.67, 0), Vector3(1.24, 0.12, 0.18), stone, yaw, true)
			_add_box(root, c - Vector3(0, 0.67, 0), Vector3(1.24, 0.12, 0.18), stone, yaw, true)
			for sx in [-0.59, 0.59]:
				_add_box(root, c + basis * Vector3(sx, 0, 0), Vector3(0.12, 1.46, 0.18),
						stone, yaw, true)
				# Open wooden shutters beside the opening.
				_add_box(root, base + basis * Vector3(cx + sx * 1.75, 1.95, sz * (d * 0.5 + 0.10)),
						Vector3(0.42, 1.18, 0.07), wood, yaw, true)
	# A small front garden and fence; posts collide, rails don't.
	var garden := base + basis * Vector3(w * 0.58, 0.06, d * 0.12)
	_add_box(root, garden, Vector3(w * 0.52, 0.12, d * 0.52),
			_mat(Color(0.14, 0.105, 0.065), 1.0), yaw, false)
	_add_fence_line(root, base + basis * Vector3(0.0, 0.0, d * 0.5 + 3.1),
			w + 3.8, yaw, wood)


static func _add_cottage_yard(root: Node3D, p: Vector2, y: float, w: float, d: float,
		yaw: float, stone: Material, wood: Material) -> void:
	var base := Vector3(p.x, y, p.y)
	var basis := Basis(Vector3.UP, yaw)
	# Front garden strip, pushed to the side so the porch remains readable.
	_add_box(root, base + basis * Vector3(w * 0.52, 0.06, d * 0.12),
			Vector3(w * 0.44, 0.12, d * 0.42),
			_mat(Color(0.085, 0.095, 0.048), 1.0), yaw, false)
	_add_fence_line(root, base + basis * Vector3(0.0, 0.0, d * 0.5 + 3.2),
			w + 4.0, yaw, wood)
	# A small woodpile beside every fourth cottage.
	_add_box(root, base + basis * Vector3(-w * 0.55, 0.35, d * 0.15),
			Vector3(1.0, 0.7, 1.6), _mat(Color(0.19, 0.13, 0.08), 1.0), yaw, true)


## Cheap batched farmhouse for the outskirts: hollow walls with real windows
## and a front door, a pitched roof and a chimney.
static func _add_simple_house(root: Node3D, map_name: String, p: Vector2,
		yaw: float, w: float, d: float, h: float, wall: Material,
		roof: Material, stone: Material) -> void:
	var y := footprint_surface_height(map_name, p, w, d, yaw) + 0.12
	var basis := Basis(Vector3.UP, yaw)
	var base := Vector3(p.x, y, p.y)
	# The outskirts ring sits on the coarse outer terrain mesh (8 m cells).
	# Placing the house at the analytic height buried it on uphill slopes, so
	# only the chimney/roof edge poked out of the ground.  The footprint max
	# puts the walls on the rendered surface; the buried stone skirt reaches
	# the downhill corners without any visible gap.
	_add_box(root, base + Vector3(0.0, -6.0, 0.0),
			Vector3(w + 0.7, 12.4, d + 0.7), stone, yaw, true)
	_add_house_shell(root, p, y, w, d, h, yaw, wall)
	_add_prism(root, base + Vector3(0, h + 1.1, 0), Vector3(w + 1.2, 2.2, d + 1.2),
			roof, yaw)
	_add_box(root, base + basis * Vector3(w * 0.32, h + 0.9, d * 0.2),
			Vector3(0.6, 1.8, 0.6), stone, yaw, true)
	# Prominent large stone/wood frames around real fly-through openings.
	var win_w := 2.4
	var win_bottom := 0.85
	var win_top := minf(h - 0.45, 2.75)
	var win_h := win_top - win_bottom
	var off := maxf(minf(w * 0.30, w * 0.5 - win_w * 0.5 - 0.20), 0.20)
	var front := base + basis * Vector3(0.0, 0.0, d * 0.5)
	var back := base + basis * Vector3(0.0, 0.0, -d * 0.5)
	for sx in [-1.0, 1.0]:
		_add_opening_frame(root, front, basis, yaw,
				Rect2(sx * off - win_w * 0.5, win_bottom, win_w, win_h),
				0.35, stone)
	_add_opening_frame(root, front, basis, yaw,
			Rect2(-win_w * 0.5, 0.0, win_w, minf(h - 0.30, 2.30)), 0.35, stone)
	for cx in [-off, 0.0, off]:
		_add_opening_frame(root, back, basis, yaw,
				Rect2(cx - win_w * 0.5, win_bottom, win_w, win_h), 0.35, stone)
	for sx in [-1.0, 1.0]:
		var side_basis := Basis(Vector3.UP, yaw + PI * 0.5)
		var side := base + basis * Vector3(sx * w * 0.5, 0.0, 0.0)
		_add_opening_frame(root, side, side_basis, yaw + PI * 0.5,
				Rect2(-win_w * 0.5, win_bottom, win_w, win_h), 0.35, stone)
	# Eave and chimney cap.
	_add_box(root, base + basis * Vector3(0.0, h + 0.06, -d * 0.5 - 0.10),
			Vector3(w + 0.9, 0.14, 0.45), roof, yaw, true)
	_add_box(root, base + basis * Vector3(w * 0.32, h + 2.05, d * 0.2),
			Vector3(0.85, 0.14, 0.85), stone, yaw, true)


static func _add_fence_line(root: Node3D, center: Vector3, length: float, yaw: float,
		wood: Material) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var distant := Vector2(center.x, center.z).distance_to(Vector2(0.0, 128.0)) > 36.0
	if _current_map != "":
		if length > 3.5:
			var wing_len := (length - 2.1) * 0.5
			var off := wing_len * 0.5 + 1.05
			for s in [-1.0, 1.0]:
				var wp := center + basis * Vector3(s * off, 0.0, 0.0)
				add_contact_shadow_rect(root, _current_map, Vector2(wp.x, wp.z),
						Vector2(wing_len, 1.8), yaw, 0.54)
		else:
			add_contact_shadow_rect(root, _current_map, Vector2(center.x, center.z),
					Vector2(length, 1.8), yaw, 0.54)
	var count := maxi(2, int(length / 2.1))
	for i in range(count):
		var x := -length * 0.5 + (float(i) + 0.5) * (length / float(count))
		# Leave a two-metre gate opening in the middle.
		if absf(x) < 1.05:
			continue
		var post := center + basis * Vector3(x, 0.62, 0)
		for rail_y in [0.48, 0.98]:
			var rail := _add_box(root, post + basis * Vector3(0, rail_y - 0.62, 0),
					Vector3(length / float(count) - 0.08, 0.10, 0.09), wood, yaw, false)
			if distant and rail is MeshInstance3D:
				(rail as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var post_node := _add_box(root, post, Vector3(0.12, 1.28, 0.12), wood, yaw, true)
		if distant:
			for c in post_node.get_children():
				if c is MeshInstance3D:
					(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _add_well(root: Node3D, p: Vector2, y: float, stone: Material,
		wood: Material, roof: Material) -> void:
	var base := Vector3(p.x, y, p.y)
	_add_cylinder(root, base + Vector3(0, 0.55, 0), 0.95, 1.1, stone, 0.0, true)
	_add_cylinder(root, base + Vector3(0, 1.08, 0), 0.72, 0.08,
			_mat(Color(0.035, 0.055, 0.045), 0.25, 0.2), 0.0, false)
	for sx in [-0.82, 0.82]:
		_add_box(root, base + Vector3(sx, 1.45, 0), Vector3(0.12, 1.8, 0.12),
				wood, 0.0, true)
	_add_box(root, base + Vector3(0, 2.32, 0), Vector3(2.1, 0.14, 1.15), roof, 0.0, true)


static func _add_power_pole(root: Node3D, p: Vector2, y: float, wood: Material,
		stone: Material) -> void:
	var base := Vector3(p.x, y, p.y)
	_add_cylinder(root, base + Vector3(0, 4.0, 0), 0.17, 8.0, wood, 0.0, true)
	_add_box(root, base + Vector3(0, 7.35, 0), Vector3(2.5, 0.13, 0.13), wood, 0.0, true)
	for sx in [-1.05, 1.05]:
		_add_box(root, base + Vector3(sx, 7.55, 0), Vector3(0.12, 0.26, 0.12),
				stone, 0.0, true)
	if _current_map != "":
		add_contact_shadow(root, _current_map, p, 1.3, "PowerPole", 0.62)


static func _build_industrial(root: Node3D, map_name: String) -> void:
	var q_low := QualityManager.get_active_level() == QualityManager.Level.LOW
	var concrete := _pbr("concrete", Color(0.84, 0.83, 0.79), 0.18)
	var brick := _pbr("brick", Color(0.82, 0.68, 0.58), 0.22)
	var metal := _pbr("steel", Color(0.52, 0.55, 0.57), 0.14)
	var rust := _pbr("steel", Color(0.52, 0.29, 0.17), 0.20)
	var dark := _mat(Color(0.07, 0.07, 0.07), 1.0)

	# Dynamic Industrial Rotating Tower Crane (zero FPS cost, full collision)
	var tower_crane_pos := Vector3(85.0, _height(map_name, 85.0, -95.0), -95.0)
	var tower_crane := MOVING_CRANE.create_rotating_tower_crane(tower_crane_pos, 0.2)
	root.add_child(tower_crane)

	# Dynamic Heavy Gantry Crane traveling on rails (zero FPS cost, full collision)
	var gantry_pos := Vector3(45.0, _height(map_name, 45.0, -40.0), -40.0)
	var gantry_crane := MOVING_CRANE.create_gantry_crane(gantry_pos, PI * 0.5, 60.0)
	root.add_child(gantry_crane)

	# Main halls.
	_add_hall(root, map_name, Vector2(-120, -40), 58.0, 14.0, 28.0, 0.0, brick, metal)
	_add_hall(root, map_name, Vector2(-30, -120), 42.0, 11.0, 22.0, 0.12, concrete, metal)
	_add_hall(root, map_name, Vector2(-210, 20), 34.0, 9.0, 20.0, -0.2, brick, metal)
	# Additional warehouses across the yard so the industrial zone reads as a
	# full complex from the air and from the far combat spawn.
	_add_hall(root, map_name, Vector2(225, -135), 42.0, 12.0, 22.0, 0.18, brick, metal)
	_add_hall(root, map_name, Vector2(-240, 115), 36.0, 10.0, 20.0, -0.14, concrete, metal)
	# Outer industrial belt inside ±260 m (clear of the southern river channel):
	for spec in [
		[Vector2(235, -210), 46.0, 12.0, 24.0, 0.20],
		[Vector2(-245, -215), 40.0, 10.0, 22.0, -0.10],
		[Vector2(240, 130), 38.0, 9.0, 20.0, 0.35],
		[Vector2(-235, 190), 42.0, 11.0, 22.0, -0.25],
		[Vector2(175, 195), 34.0, 9.0, 18.0, 0.15],
		[Vector2(-180, -240), 40.0, 10.0, 20.0, -0.05],
	]:
		if q_low and spec[0].length() > 245.0:
			continue
		_add_hall(root, map_name, spec[0], spec[1], spec[2], spec[3], spec[4],
				brick, metal)
	# Tank farms with bund walls.
	for centre in [Vector2(-80, -235), Vector2(235, 40), Vector2(-235, 165)]:
		for i in range(3):
			var tp: Vector2 = centre + Vector2(float(i) * 15.0, 0.0)
			var ty := _height(map_name, tp.x, tp.y)
			_add_cylinder(root, Vector3(tp.x, ty + 5.0, tp.y), 6.0, 10.0, metal, 0.0, true)
			_add_cylinder(root, Vector3(tp.x, ty + 10.2, tp.y), 6.1, 0.35, rust, 0.0, true)
	# Procedural outer yards: warehouse grid, container stacks and perimeter road.
	var yard_mat := _pbr("asphalt", Color(0.55, 0.55, 0.53), 0.18)
	var container_mats := [
		_pbr("steel", Color(0.58, 0.24, 0.16), 0.28),
		_pbr("steel", Color(0.18, 0.33, 0.44), 0.28),
		_pbr("steel", Color(0.20, 0.36, 0.24), 0.28),
		_pbr("steel", Color(0.46, 0.38, 0.20), 0.28),
	]
	var irng := RandomNumberGenerator.new()
	irng.seed = 9182
	var yards := 0
	for ix in range(-3, 4):
		for iz in range(-3, 4):
			var p := Vector2(float(ix) * 80.0, float(iz) * 80.0)
			if p.length() < 165.0 or absf(p.x) > 250.0 or p.y < -250.0 or p.y > 205.0:
				continue
			if p.distance_to(Vector2(168, 86)) < 85.0:
				continue
			if p.distance_to(Vector2(24, 176)) < 75.0:
				continue
			if q_low and p.length() > 225.0:
				continue
			if irng.randf() < 0.42:
				continue
			var w := irng.randf_range(24.0, 34.0)
			var d := irng.randf_range(15.0, 22.0)
			var h := irng.randf_range(8.0, 11.0)
			var yaw := 0.0 if irng.randf() < 0.5 else PI * 0.5
			_add_hall(root, map_name, p, w, h, d, yaw,
					brick if irng.randf() < 0.5 else concrete, metal)
			var gy := _height(map_name, p.x, p.y)
			_add_box(root, Vector3(p.x, gy + 0.04, p.y),
					Vector3(w + 18.0, 0.10, d + 18.0), yard_mat, yaw, false)
			for k in range(irng.randi_range(3, 5)):
				var off := Vector2(irng.randf_range(-1.0, 1.0) * (w * 0.5 + 8.0),
						irng.randf_range(-1.0, 1.0) * (d * 0.5 + 6.0))
				var cp := p + off
				var cy := _height(map_name, cp.x, cp.y) + 1.3
				if irng.randf() < 0.3:
					cy += 2.50
				_add_box(root, Vector3(cp.x, cy, cp.y),
						Vector3(6.0, 2.5, 2.4),
						container_mats[irng.randi_range(0, 3)],
						irng.randf_range(0.0, TAU), true)
			yards += 1
			if yards >= (7 if q_low else 14):
				break
		if yards >= (7 if q_low else 14):
			break
	# Perimeter road grid (north of southern river).
	for line in [
		[Vector2(-235, -245), Vector2(-235, 210)],
		[Vector2(235, -245), Vector2(235, 210)],
		[Vector2(-255, -235), Vector2(255, -235)],
		[Vector2(-255, 200), Vector2(255, 200)],
	]:
		_ribbon(root, PackedVector2Array(line), 8.0, yard_mat, 0.07)
	# Ruined workshop - collapsed roof beams.
	var rp := Vector2(60, -80)
	var ry := _height(map_name, rp.x, rp.y)
	_add_box(root, Vector3(rp.x, ry + 2.0, rp.y), Vector3(26.0, 4.0, 16.0), concrete, 0.0, true)
	for i in range(6):
		_add_box(root, Vector3(rp.x - 10.0 + float(i) * 4.0, ry + 4.3, rp.y),
				Vector3(0.35, 0.35, 17.0), rust, 0.0, true)

	# Chimneys.
	for p in [Vector2(-170, -75), Vector2(-100, -95)]:
		var y := _height(map_name, p.x, p.y)
		_add_cylinder(root, Vector3(p.x, y + 15.0, p.y), 1.7, 30.0, brick, 0.0, true)
		_add_cylinder(root, Vector3(p.x, y + 30.5, p.y), 1.55, 1.0, dark, 0.0, true)
		for band in range(3):
			_add_cylinder(root, Vector3(p.x, y + 22.0 + float(band) * 3.0, p.y),
					1.78, 0.8, concrete, 0.0, true)

	# Storage tanks.
	for i in range(4):
		var p := Vector2(120.0 + float(i) * 26.0, -30.0)
		var y := _height(map_name, p.x, p.y)
		_add_cylinder(root, Vector3(p.x, y + 6.0, p.y), 8.0, 12.0, metal, 0.0, true)
		_add_cylinder(root, Vector3(p.x, y + 12.2, p.y), 8.1, 0.4, rust, 0.0, true)

	# Pipe rack.
	for i in range(5):
		var p := Vector2(-250.0 + float(i) * 18.0, -10.0)
		var y := _height(map_name, p.x, p.y)
		_add_box(root, Vector3(p.x, y + 2.5, p.y), Vector3(0.4, 5.0, 0.4), rust, 0.0, true)
	for i in range(2):
		_add_box(root, Vector3(-210.0, _height(map_name, -210.0, -10.0) + 5.0 + float(i) * 0.9, -10.0),
				Vector3(74.0, 0.35, 0.35), rust, 0.0, true)

	# Rail spur embankment.
	_ribbon(root, PackedVector2Array([Vector2(-265, -220), Vector2(-130, -210),
			Vector2(0, -220), Vector2(130, -210), Vector2(265, -225)]),
			6.0, _mat(Color(0.30, 0.28, 0.25), 1.0), 0.12)

	# Spoil heap bunkers and burnt trucks.
	for p in [Vector2(-225, -145), Vector2(225, 145)]:
		_add_burnt_tank(root, map_name, p, 0.3)
	_add_burnt_tank(root, map_name, Vector2(40, 40), 1.9)
	# Training-spawn outpost: fill the foreground with detailed authored props
	# instead of a bare dirt field.
	_asset_on(root, map_name, "observation_post", Vector2(-45, 55), 0.4)
	_asset_on(root, map_name, "sandbag_wall", Vector2(-30, 48), 0.2)
	_asset_on(root, map_name, "checkpoint", Vector2(-78, 62), -0.3)
	for p in [Vector2(-92, 18), Vector2(-36, 12), Vector2(-10, 70), Vector2(-110, 72)]:
		_asset_on(root, map_name, "vegetation/pine_hero", p, float(p.x) * 0.02)
	for p in [Vector2(-24, 82), Vector2(-96, 92)]:
		_asset_on(root, map_name, "vegetation/oak_hero", p, float(p.y) * 0.02)
	for p in [Vector2(-100, 8), Vector2(-12, 84)]:
		_asset_on(root, map_name, "hedgehog", p, float(p.x) * 0.01)
	for p in [Vector2(-52, 34), Vector2(-42, 30), Vector2(-62, 48)]:
		ASSETS.spawn_prop(root, "prop_barrel", Vector3(p.x, _height(map_name, p.x, p.y), p.y), float(p.x) * 0.02)


# ===========================================================================
#  Map signature POIs (one distinct landmark per frontline map)
# ===========================================================================
static func _poi_site(map_name: String, p: Vector2) -> Vector2:
	var wl := water_level(map_name)
	var poi_bound := 325.0 if map_name == "promzona_plavni" else 158.0
	for ring in range(0, 9):
		var radius := 9.0 * float(ring)
		var steps := 1 if ring == 0 else 12
		for i in range(steps):
			var a := TAU * float(i) / float(steps)
			var c := p + Vector2(cos(a), sin(a)) * radius
			if absf(c.x) > poi_bound or absf(c.y) > poi_bound:
				continue
			if _road_factor(map_name, c.x, c.y) >= 0.22:
				continue
			if _height(map_name, c.x, c.y) <= wl + 0.6:
				continue
			if _hall_clear_zone(map_name, c.x, c.y):
				continue
			if _structure_clear_zone(map_name, c.x, c.y, 10.0):
				continue
			return c
	if map_name == "promzona_plavni":
		return Vector2(clampf(p.x, -325.0, 325.0), clampf(p.y, -325.0, 325.0))
	return Vector2(clampf(p.x, -152.0, 152.0), clampf(p.y, -152.0, 152.0))


static func _add_collision_box(parent: Node3D, pos: Vector3, size: Vector3,
		yaw: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


static func _keep_poi_detail(node: Node3D, lod: float = 1500.0) -> void:
	if node is MeshInstance3D:
		node.set_meta("no_batch", true)
		(node as MeshInstance3D).visibility_range_end = lod
		(node as MeshInstance3D).visibility_range_end_margin = 90.0
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		mi.set_meta("no_batch", true)
		mi.visibility_range_end = lod
		mi.visibility_range_end_margin = 90.0


static func _build_unique_pois(root: Node3D, map_name: String) -> void:
	_poi_positions.clear()
	match map_name:
		"industrial":
			_poi_water_tower(root, map_name, Vector2(138.0, 134.0))
		"village":
			_poi_transformer_yard(root, map_name, Vector2(134.0, -48.0))
		"steppe":
			_poi_burnt_armour(root, map_name, Vector2(-132.0, 118.0))
		"wetlands":
			_poi_watchtower(root, map_name, Vector2(132.0, 68.0))
		"promzona_plavni":
			_poi_watchtower(root, map_name, Vector2(128.0, 225.0))
		_:
			return


## Industrial: a tall riveted water tower - the map's navigation landmark.
static func _poi_water_tower(root: Node3D, map_name: String, p: Vector2) -> Node3D:
	var site := _reserve_near_site(root, map_name, p, 12.0, 28.0, false)
	if site == Vector2.INF:
		site = _poi_site(map_name, p)
	var gy := footprint_surface_height(map_name, site, 9.0, 9.0, 0.0)
	var node := Node3D.new()
	node.name = "POI_WaterTower_" + map_name
	node.position = Vector3(site.x, gy, site.y)
	root.add_child(node)
	_tag_signature_landmark(node, node.name)
	_poi_positions.append(site)
	add_contact_shadow(root, map_name, site, 11.0, "POI_WaterTower")
	var forged := _instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/steppe_23_rozhnovsky_tower_standing.glb",
			"hall_metal", Color(1.12, 1.12, 1.10), Vector3.ZERO, 0.0, Vector3(1.18, 1.18, 1.18))
	_instantiate_sculpted_glb(node,
			"res://Assets/handcrafted/forge/industrial_07_unfinished_workshop_3f.glb",
			"hall_concrete", Color(1.06, 1.05, 1.02), Vector3(9.5, 0.0, 0.0), 0.35, Vector3(0.85, 0.85, 0.85))
	if forged == null:
		var steel := _pbr("hall_metal", Color(0.58, 0.62, 0.64), 0.14)
		_add_cylinder(node, Vector3(0.0, 10.0, 0.0), 3.6, 18.0, steel)
	_keep_poi_detail(node, 1200.0)
	print("[FrontlineTerrain] POI water tower at ", site)
	return node


## Village: fenced transformer substation with a pole line.
static func _poi_transformer_yard(root: Node3D, map_name: String, p: Vector2) -> Node3D:
	var site := _reserve_near_site(root, map_name, p, 13.0, 28.0, false)
	if site == Vector2.INF:
		site = _poi_site(map_name, p)
	var gy := footprint_surface_height(map_name, site, 16.0, 12.0, 0.0)
	var node := Node3D.new()
	node.name = "POI_TransformerYard_" + map_name
	node.position = Vector3(site.x, gy, site.y)
	node.rotation.y = 0.35
	root.add_child(node)
	_tag_signature_landmark(node, node.name)
	_poi_positions.append(site)
	add_contact_shadow(root, map_name, site, 13.0, "POI_TransformerYard")
	var concrete := _pbr("hall_concrete", Color(0.74, 0.72, 0.68), 0.16)
	var steel := _pbr("hall_metal", Color(0.50, 0.55, 0.57), 0.16)
	var rust := _pbr("hall_rust", Color(0.66, 0.52, 0.42), 0.18)
	var ceramic := _mat(Color(0.84, 0.82, 0.72), 0.32)
	var wood := _pbr("wood", Color(0.38, 0.28, 0.20), 0.35)

	# Concrete pad, 0.35 m proud of the grass and buried 0.4 m.
	var pad := _add_box(node, Vector3(0.0, -0.02, 0.0),
			Vector3(17.0, 0.75, 12.5), concrete)
	_keep_poi_detail(pad)
	# Chain-link fence posts + two rails; collision is a thin invisible wall.
	var post_h := 2.4
	for x in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		for z in [-6.0, 6.0]:
			_add_box(node, Vector3(x, post_h * 0.5, z),
					Vector3(0.10, post_h, 0.10), steel, 0.0, true)
	for z in [-4.0, 0.0, 4.0]:
		for x in [-8.0, 8.0]:
			_add_box(node, Vector3(x, post_h * 0.5, z),
					Vector3(0.10, post_h, 0.10), steel, 0.0, true)
	for y in [0.85, 1.95]:
		_add_box(node, Vector3(0.0, y, -6.0), Vector3(16.4, 0.07, 0.07),
				steel, 0.0, false)
		_add_box(node, Vector3(0.0, y, 6.0), Vector3(16.4, 0.07, 0.07),
				steel, 0.0, false)
		_add_box(node, Vector3(-8.0, y, 0.0), Vector3(0.07, 0.07, 12.4),
				steel, 0.0, false)
		_add_box(node, Vector3(8.0, y, 0.0), Vector3(0.07, 0.07, 12.4),
				steel, 0.0, false)
	_add_collision_box(node, Vector3(0.0, 1.2, -6.0), Vector3(16.4, 2.4, 0.16))
	_add_collision_box(node, Vector3(0.0, 1.2, 6.0), Vector3(16.4, 2.4, 0.16))
	_add_collision_box(node, Vector3(-8.0, 1.2, 0.0), Vector3(0.16, 2.4, 12.4))
	_add_collision_box(node, Vector3(8.0, 1.2, 0.0), Vector3(0.16, 2.4, 12.4))

	# Two oil-filled transformers with radiator fins and ceramic bushings.
	var bodies := [[Vector3(-3.2, 0.36, -2.2), 3.8, 2.6, 2.6],
			[Vector3(2.8, 0.36, 2.0), 2.8, 2.1, 2.0]]
	for spec in bodies:
		var cp: Vector3 = spec[0]
		var bw := float(spec[1])
		var bh := float(spec[2])
		var bd := float(spec[3])
		var body := _add_box(node, cp + Vector3(0.0, bh * 0.5, 0.0),
				Vector3(bw, bh, bd), steel)
		_keep_poi_detail(body)
		var lid := _add_box(node, cp + Vector3(0.0, bh + 0.12, 0.0),
				Vector3(bw + 0.3, 0.22, bd + 0.3), rust, 0.0, true)
		_keep_poi_detail(lid)
		for side in [-1.0, 1.0]:
			for k in range(4):
				_add_box(node, cp + Vector3(
						side * (bw * 0.5 + 0.16), bh * 0.55,
						-bd * 0.30 + float(k) * bd * 0.20),
						Vector3(0.28, bh * 0.58, 0.10),
						rust, 0.0, true)
		for k in range(3):
			var bx := -bw * 0.28 + float(k) * bw * 0.28
			var bush := _add_cylinder(node,
					cp + Vector3(bx, bh + 0.68, 0.0),
					0.11, 0.92, ceramic, 0.0, true)
			_keep_poi_detail(bush, 900.0)

	# Pole line feeding the yard.
	var pole := _add_cylinder(node, Vector3(7.2, 5.4, -4.0), 0.16, 10.8, wood)
	_keep_poi_detail(pole, 1200.0)
	_add_box(node, Vector3(7.2, 9.6, -4.0), Vector3(3.2, 0.16, 0.16), wood,
			0.0, true)
	for xo in [-1.4, 0.0, 1.4]:
		_add_cylinder(node, Vector3(7.2 + xo, 10.0, -4.0), 0.10, 0.8, ceramic,
				0.0, true)
	# Hazard placard on the fence.
	_add_box(node, Vector3(-3.0, 1.5, -6.12), Vector3(1.15, 0.72, 0.05),
			_pbr("hall_rust", Color(0.88, 0.72, 0.10), 0.28), 0.0, false)
	print("[FrontlineTerrain] POI transformer yard at ", site)
	return node


## Steppe: a knocked-out armour pair beside the road - a readable POI and
## hard cover at the same time.
static func _poi_burnt_armour(root: Node3D, map_name: String, p: Vector2) -> void:
	var site := _reserve_near_site(root, map_name, p, 13.0, 28.0, false)
	if site == Vector2.INF:
		site = _poi_site(map_name, p)
	var MS = load("res://scripts/util/military_structures.gd")
	if MS == null:
		return
	var gy := footprint_surface_height(map_name, site, 12.0, 12.0, 0.0)
	# Sink the builder's earth-anchor pad below the grass; only the hull and
	# tracks should break the surface.
	var tank = MS.build_burnt_tank_hull(root,
			Vector3(site.x, gy - 0.45, site.y), 0.55)
	if tank != null:
		tank.name = "POI_BurntTank_" + map_name
		_tag_signature_landmark(tank as Node3D, tank.name)
		_poi_positions.append(site)
		add_contact_shadow(root, map_name, site, 11.0, "POI_BurntTank")
	var btr_target := Vector2(clampf(site.x + 11.0, -154.0, 154.0),
			clampf(site.y + 7.0, -154.0, 154.0))
	var btr_site := _poi_site(map_name, btr_target)
	var gy2 := footprint_surface_height(map_name, btr_site, 10.0, 10.0, 0.0)
	var btr = MS.build_burnt_btr_hull(root,
			Vector3(btr_site.x, gy2 - 0.45, btr_site.y), 1.65)
	if btr != null:
		btr.name = "POI_BurntBTR_" + map_name
		_poi_positions.append(btr_site)
		reserve_area(btr_site, 15.0)
	# Scorch ring ties the pair together as one scene event.
	var scorch := Decal.new()
	scorch.name = "POI_Scorch"
	var tex := GradientTexture2D.new()
	var grad := Gradient.new()
	# Softer, brighter scorch: the old near-black alpha-0.9 disc read as a
	# hard black hole from the air on the owner's device recording.
	grad.colors = PackedColorArray([Color(0.12, 0.10, 0.08, 0.55),
			Color(0.10, 0.09, 0.08, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	scorch.texture_albedo = tex
	scorch.size = Vector3(18.0, 7.0, 18.0)
	scorch.albedo_mix = 0.55
	scorch.cull_mask = 1
	scorch.position = Vector3(site.x + 5.0, gy + 3.0, site.y + 3.0)
	root.add_child(scorch)
	print("[FrontlineTerrain] POI burnt armour at ", site)


## Wetlands: a wooden watch tower on the dry bank plus a half-sunk BTR in the
## channel.  Gives the marsh map a vertical silhouette and a story.
static func _poi_watchtower(root: Node3D, map_name: String, p: Vector2) -> void:
	var site := _reserve_near_site(root, map_name, p, 12.0, 28.0, false)
	if site == Vector2.INF:
		site = _poi_site(map_name, p)
	var gy := footprint_min_height(map_name, site, 12.0, 12.0, 0.25)
	var tower := Node3D.new()
	tower.name = "POI_Watchtower_" + map_name
	tower.position = Vector3(site.x, gy - 0.16, site.y)
	tower.rotation.y = 0.25
	root.add_child(tower)
	_tag_signature_landmark(tower, tower.name)
	_poi_positions.append(site)
	add_contact_shadow(root, map_name, site, 11.0, "POI_Watchtower")
	_instantiate_sculpted_glb(tower,
			"res://Assets/handcrafted/forge/swamp_09_rotting_watchtower_marsh.glb",
			"wood", Color(1.12, 1.08, 1.02))
	ground_node_to_terrain(tower, map_name, 0.24)
	_keep_poi_detail(tower, 1200.0)

	var wreck_target := Vector2(clampf(site.x - 24.0, -154.0, 154.0),
			clampf(site.y + 18.0, -154.0, 154.0))
	var wreck_site := _poi_site(map_name, wreck_target)
	var wreck_y := water_level(map_name) - 0.25
	var wreck := ASSETS.spawn_prop(root, "prop_apc",
			Vector3(wreck_site.x, wreck_y, wreck_site.y), 2.35, 1.15)
	if wreck != null:
		wreck.name = "POI_SunkenBTR_" + map_name
		_poi_positions.append(wreck_site)
		reserve_area(wreck_site, 15.0)
	print("[FrontlineTerrain] POI watchtower at ", site)


## Interior occluder volume for the hero hall.  A single box inside the hall
## hides the whole interior/far side while the camera is outside; the box is
## backface-culled when the player is inside, so the exterior stays visible.
static func _build_hall_occluders(root: Node3D, map_name: String) -> void:
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if site.is_empty():
		return
	var c: Vector2 = site["center"]
	var wall_half := Vector2(60.0, 27.0)
	match map_name:
		"village":
			wall_half = Vector2(48.0, 23.0)
		"steppe":
			wall_half = Vector2(56.0, 25.0)
		"wetlands":
			wall_half = Vector2(52.0, 24.0)
	var roof := float(site.get("roof_height", 18.0))
	var gy := _height(map_name, c.x, c.y)
	var box := BoxOccluder3D.new()
	box.size = Vector3(wall_half.x * 1.88, roof * 0.90, wall_half.y * 1.88)
	var occ := OccluderInstance3D.new()
	occ.name = "HallOccluder_" + map_name
	occ.occluder = box
	occ.position = Vector3(c.x, gy + roof * 0.45, c.y)
	root.add_child(occ)


## Small clutter, grass, decorative bushes, debris and distant thin fences cast
## shadows that eat directional texels without visual payoff at FPV speed.
static func _trim_small_shadow_casters(root: Node3D) -> void:
	var qlevel := QualityManager.get_active_level()
	var eco_or_low := (qlevel == QualityManager.Level.LOW) or QualityManager.is_eco_mode()
	var size_thresh := 2.2 if eco_or_low else (1.25 if qlevel == QualityManager.Level.HIGH else 1.65)
	var trimmed := 0
	var ranged := 0
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if gi == null or _is_batch_excluded(gi):
			continue
		var nm := gi.name.to_lower()
		var pname := gi.get_parent().name.to_lower() if gi.get_parent() != null else ""
		var combined := nm + " " + pname
		var is_clutter_name := combined.contains("scrub") or combined.contains("bush") \
				or combined.contains("shrub") or combined.contains("grass") \
				or combined.contains("weed") or combined.contains("tuft") \
				or combined.contains("flower") or combined.contains("debris") \
				or combined.contains("rebar") or combined.contains("plank") \
				or combined.contains("reed") or combined.contains("moss")
		if eco_or_low and is_clutter_name and gi.visibility_range_end <= 0.0:
			gi.visibility_range_end = 150.0 if (combined.contains("grass") or combined.contains("reed") or combined.contains("weed")) else 240.0
			gi.visibility_range_end_margin = 20.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			ranged += 1
		if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var force_off := is_clutter_name
		if not force_off and gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			if mi.mesh != null:
				var box: AABB = _local_transform_to_root(mi, root) * mi.get_aabb()
				var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
				if longest < size_thresh:
					force_off = true
				elif combined.contains("fence"):
					var pos2 := Vector2(box.get_center().x, box.get_center().z)
					if pos2.distance_to(Vector2(0.0, 128.0)) > 36.0:
						force_off = true
		if force_off:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			trimmed += 1
	if trimmed > 0 or ranged > 0:
		print("[FrontlineTerrain] shadow casters trimmed=%d clutter_lod=%d" % [trimmed, ranged])


## One authored ruined concrete hall per map.  Geometry is authored in Blender
## (tools/blender_industrial_hall.py); the same CC0 Poly Haven PBR maps and the
## same material recipe are applied everywhere.  The Industrial hall gets the
## full interior rig (shafts, dust, fog); the other maps use a dim fill because
## their halls are background landmarks seen from outside.
## War-wear dressing: charred ground, rust streaks and rubble on every large
## building so the frontline reads as fought-over, not pristine.  Visual only
## (no collision); cheap unshaded/opaque quads and small boxes.
static func _add_war_wear(root: Node3D, map_name: String) -> void:
	# Procedural smooth rust streak, not the low-res bitmap: the authored
	# decal_rust.png reads as blocky pixels when stretched over a wide wall.
	var rust_tex := _rust_streak_tex()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 7717
	var worn := 0
	for node in root.get_children():
		if not (node is Node3D):
			continue
		var nname := String(node.name)
		# Only weather solid authored halls/handcrafted buildings — never slap flat
		# shell-hole / rust-streak quads across open lattice towers or wooden piers.
		if not (nname.begins_with("HeroHall") or nname.begins_with("Handcrafted_")):
			continue
		var aabb := _wear_aabb(node as Node3D)
		# Only the big halls/landmarks: dressing every shed and post (68 nodes)
		# blew up the load on the device and its draw budget for no visual gain.
		if aabb.size.y < 12.0 or maxf(aabb.size.x, aabb.size.z) < 10.0:
			continue
		if aabb.size.y > 70.0 or maxf(aabb.size.x, aabb.size.z) > 150.0:
			continue  # not a building
		_wear_building(node as Node3D, aabb, rust_tex, rng)
		worn += 1
	print("[WarWear] ", map_name, " buildings=", worn)


static func _wear_aabb(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := m.transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _wear_building(node: Node3D, aabb: AABB, rust_tex: Texture2D,
		rng: RandomNumberGenerator) -> void:
	var base := aabb.position.y
	var hw := aabb.size.x * 0.5
	var hd := aabb.size.z * 0.5
	# Damage scales with the building so it reads from the air on the big halls
	# without overwhelming the small sheds.
	var wear := clampf(aabb.size.y / 12.0, 0.85, 1.8)
	_add_wear_char(node, Vector3(hw * 0.55, base + 0.05, hd * 0.55),
			rng.randf_range(13.0, 20.0) * wear)
	for sx in [-1.0, 1.0]:
		_add_wear_rubble(node, Vector3(sx * (hw + 2.0), base, hd * 0.6), rng, wear)
	# Shell damage on the front face: two dark impact holes with rubble beneath.
	var hole_tex := _shell_hole_tex()
	for i in range(3):
		var hx := rng.randf_range(-hw * 0.4, hw * 0.4)
		_add_shell_hole(node, Vector3(hx, base + rng.randf_range(3.0, 7.0) * wear,
				hd + 0.04), rng.randf_range(4.0, 7.0) * wear, hole_tex)
		_add_wear_rubble(node, Vector3(hx, base, hd + 1.6), rng, wear)
	if rust_tex != null:
		_add_wear_rust(node, Vector3(0.0, base + 2.0, hd + 0.04),
				Vector2(minf(aabb.size.x * 0.5, 20.0), 6.0 * wear), 0.0, rust_tex)
		_add_wear_rust(node, Vector3(0.0, base + 2.2, -hd - 0.04),
				Vector2(minf(aabb.size.x * 0.5, 20.0), 6.0 * wear), PI, rust_tex)


static var _shell_hole_tex_cache: Texture2D = null


static var _rust_streak_tex_cache: Texture2D = null


static var _crack_streak_tex_cache: Texture2D = null


static func _crack_streak_tex() -> Texture2D:
	if _crack_streak_tex_cache == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		grad.colors = PackedColorArray([
			Color(0.05, 0.05, 0.05, 0.0),
			Color(0.10, 0.10, 0.10, 0.7),
			Color(0.06, 0.06, 0.06, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_LINEAR
		tex.fill_from = Vector2(0.5, 0.0)
		tex.fill_to = Vector2(0.5, 1.0)
		_crack_streak_tex_cache = tex
	return _crack_streak_tex_cache


static func _rust_streak_tex() -> Texture2D:
	if _rust_streak_tex_cache == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		grad.colors = PackedColorArray([
			Color(0.34, 0.18, 0.08, 0.0),
			Color(0.40, 0.22, 0.10, 0.55),
			Color(0.30, 0.16, 0.07, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_LINEAR
		tex.fill_from = Vector2(0.5, 0.0)
		tex.fill_to = Vector2(0.5, 1.0)
		_rust_streak_tex_cache = tex
	return _rust_streak_tex_cache


static func _shell_hole_tex() -> Texture2D:
	if _shell_hole_tex_cache == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		grad.colors = PackedColorArray([
			Color(0.05, 0.045, 0.04, 0.95),
			Color(0.08, 0.07, 0.06, 0.6),
			Color(0.1, 0.09, 0.08, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 64
		tex.height = 64
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_shell_hole_tex_cache = tex
	return _shell_hole_tex_cache


static func _add_shell_hole(node: Node3D, pos: Vector3, size: float,
		tex: Texture2D) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 1.15)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(1.0, 1.0, 1.0)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	node.add_child(mi)


static func _add_wear_char(node: Node3D, pos: Vector3, size: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 0.7)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.055, 0.05, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.x = -PI * 0.5
	node.add_child(mi)


static func _add_wear_rubble(node: Node3D, pos: Vector3,
		rng: RandomNumberGenerator, wear: float = 1.0) -> void:
	for i in range(10):
		var w := rng.randf_range(0.5, 1.8) * wear
		var d := rng.randf_range(0.5, 1.5) * wear
		var h := rng.randf_range(0.25, 0.9) * wear
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.24, 0.12) if i % 3 == 0 \
				else Color(0.34, 0.33, 0.29)
		mat.roughness = 0.9
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = pos + Vector3(rng.randf_range(-2.8, 2.8) * wear, h * 0.5,
				rng.randf_range(-2.8, 2.8) * wear)
		mi.rotation = Vector3(rng.randf_range(-0.4, 0.4),
				rng.randf_range(0.0, TAU), 0.0)
		node.add_child(mi)


static func _add_wear_rust(node: Node3D, pos: Vector3, size: Vector2,
		yaw: float, tex: Texture2D) -> void:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(0.9, 0.85, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = yaw
	node.add_child(mi)


static func _build_hall_sites(root: Node3D, map_name: String) -> void:
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if site.is_empty():
		return
	var asset_name := String(site.get("asset", "industrial_hall.glb"))
	var path := "res://Assets/frontline/" + asset_name
	if not ResourceLoader.exists(path):
		push_warning("[FrontlineTerrain] missing hero hall: " + path)
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var hall := packed.instantiate() as Node3D
	if hall == null:
		return
	var theme := String(site.get("theme", map_name))
	var center: Vector2 = site["center"]
	var scale_f: float = site["scale"]
	var sink: float = float(site.get("sink", 0.0))
	var gy := _height(map_name, center.x, center.y)
	# The floor slab is 0.70 m thick before scaling.  Put its finished surface
	# 2 cm above the levelled pad, with an optional extra sink/raise for ruins.
	var floor_top := gy + 0.02 - sink
	hall.name = "HeroHall_" + map_name
	hall.position = Vector3(center.x, floor_top - 0.70 * scale_f, center.y)
	hall.rotation.y = float(site["yaw"])
	hall.scale = Vector3.ONE * scale_f
	try_reserve_structure(root, map_name, center, 34.0, 26.0, true)
	root.add_child(hall)
	_tag_signature_landmark(hall, hall.name)
	# Large solid footprint: AI vehicles must steer around it instead of
	# crossing the visible walls/roof.  The flyable openings are narrow and the
	# AABB is a deliberate over-approximation for gameplay safety.
	register_structure_exclusion(center, Vector2(site["half"]),
			gy + float(site.get("roof_height", 20.0)))
	register_hard_surface_box(center, Vector2(site["half"]) + Vector2(3.0, 3.0),
			float(site["yaw"]))
	var site_spawn := Vector2(site.get("spawn", center + Vector2(0.0, Vector2(site["half"]).y + 20.0)))
	register_hard_surface_box(site_spawn, Vector2(16.0, 16.0), 0.0)
	_apply_hall_materials(hall, theme)
	add_contact_shadow(root, map_name, center, 44.0, "HeroHall_" + map_name)

	# The authored glass sheet closes every window bay with a transparent
	# surface.  It never had collision, but it reads as a barrier; hide it so
	# the real openings can be seen (and flown through).
	for mesh_node in hall.find_children("*", "MeshInstance3D", true, false):
		var glass_mi := mesh_node as MeshInstance3D
		if glass_mi == null or glass_mi.mesh == null \
				or glass_mi.mesh.get_surface_count() == 0:
			continue
		var glass_mat := glass_mi.mesh.surface_get_material(0)
		var glass_key := glass_mat.resource_name.to_lower() if glass_mat != null else ""
		if glass_key == "hall_glass":
			glass_mi.visible = false

	# Collision: one trimesh per material mesh, skipping only glass and water.
	# Dark/moss roof and trim surfaces used to be skipped too, which left the
	# roof without a collider; every opaque surface must stop the drone.
	var body := StaticBody3D.new()
	body.name = "HallCollision_" + map_name
	body.collision_layer = 1
	body.collision_mask = 1
	hall.add_child(body)
	for mesh_node in hall.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var src := mi.mesh.surface_get_material(0)
		var key := src.resource_name.to_lower() if src != null else ""
		if key in ["hall_glass", "hall_water"]:
			continue
		_add_mesh_collision(body, mi)

	# (The arched roof trimesh already has backface collision enabled via _add_mesh_collision,
	# matching the exact curved geometry and allowing close flight near the roof and through openings).

	# Flat interior deck.  The authored floor has holes and the terrain/road
	# poked through as green/brown patches; this slab gives the interior one
	# clean concrete surface under the spawn/barrel.
	var hall_len := 120.0
	var hall_hw := 27.0
	match map_name:
		"village":
			hall_len = 96.0
			hall_hw = 23.0
		"steppe":
			hall_len = 112.0
			hall_hw = 25.0
		"wetlands":
			hall_len = 104.0
			hall_hw = 24.0
	# Small mobile-only facade signs make otherwise similar hall silhouettes
	# navigable from FPV without moving collision, spawn, or authored geometry.
	if (OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")) \
			and not OS.has_environment("QA_NO_MOBILE_HALL_SIGNS"):
		_add_mobile_hall_wayfinding(hall, map_name, hall_hw,
				float(site.get("roof_height", 18.0)))
	var deck := MeshInstance3D.new()
	deck.name = "HallFloor_" + map_name
	var deck_mesh := PlaneMesh.new()
	deck_mesh.size = Vector2(hall_len, hall_hw * 2.0)
	deck.mesh = deck_mesh
	var deck_mat := _pbr("hall_floor_seamless", Color(0.72, 0.69, 0.62), 0.12)
	deck_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Keep the floor close to the reference exposure and stop the old
	# mirror-sharp tiling from drawing dark plank-like bands down the nave.
	deck_mat.normal_scale = 0.75
	deck_mat.roughness = 0.62
	deck.material_override = deck_mat
	deck.position = Vector3(center.x, floor_top + 0.08, center.y)
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(deck)

	# Solid floor slab collider matching HallFloor_'s dimensions/transform so a
	# fast drone can neither clip under the hall nor fall through the deck.
	var floor_body := StaticBody3D.new()
	floor_body.name = "HallFloorCollision_" + map_name
	floor_body.collision_layer = 1
	floor_body.collision_mask = 1
	floor_body.position = Vector3(center.x, floor_top + 0.08 - 0.20, center.y)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(hall_len, 0.40, hall_hw * 2.0)
	var floor_cs := CollisionShape3D.new()
	floor_cs.shape = floor_shape
	floor_body.add_child(floor_cs)
	root.add_child(floor_body)

	# Render both sides of the hall shell.  The authored roof/walls are single
	# sided; from an inverted FPV view the backfaces vanished and the player saw
	# the sky through the roof.
	for mesh_node in hall.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat == null:
				mat = mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_add_hall_lighting(root, hall, site, map_name, floor_top)
	_add_hall_foliage(root, hall, site, map_name)
	_add_hall_props(root, hall, site, map_name)


static func _add_hall_lighting(root: Node3D, hall: Node3D, site: Dictionary,
		map_name: String, floor_y: float) -> void:
	if OS.has_environment("QA_NO_HALL_LIGHTS"):
		return
	var center: Vector2 = site["center"]
	var half: Vector2 = site["half"]
	var lights := Node3D.new()
	lights.name = "HallLights_" + map_name
	root.add_child(lights)
	var warm := Color(1.0, 0.83, 0.60)
	if map_name == "village":
		warm = Color(1.0, 0.78, 0.50)
	elif map_name == "wetlands":
		warm = Color(0.92, 0.88, 0.74)
	var qa_no_spots := OS.has_environment("QA_NO_HALL_SPOTS")
	var qa_no_spot_shadow := OS.has_environment("QA_NO_HALL_SPOT_SHADOW")
	var made := 0
	var markers := hall.find_children("skylight_*", "Node3D", true, false)
	var stride := maxi(1, int(ceil(float(markers.size()) / 9.0)))
	for i in range(0, markers.size(), stride):
		if made >= 9 or qa_no_spots:
			break
		var marker := markers[i] as Node3D
		if marker == null:
			continue
		var p := _local_transform_to_root(marker, root).origin
		if p.y < floor_y + 4.0:
			continue
		var target := Vector3(p.x + 2.4, floor_y, p.z + 1.2)
		var spot := SpotLight3D.new()
		spot.position = p
		spot.spot_range = 58.0
		spot.spot_angle = 22.0
		spot.spot_attenuation = 1.3
		spot.light_energy = 4.2
		spot.light_color = warm
		spot.light_volumetric_fog_energy = 4.0
		spot.shadow_enabled = false
		spot.shadow_bias = 0.035
		lights.add_child(spot)
		_apply_look_at(spot, target, Vector3.UP)
		made += 1
	# Fallback for the older hall asset: five shafts down the nave.
	if made == 0 and not qa_no_spots:
		for xoff in [-half.x * 0.42, -half.x * 0.20, 0.0,
				half.x * 0.20, half.x * 0.42]:
			var p := Vector3(center.x + xoff, floor_y + 18.5, center.y)
			var target := Vector3(p.x + 2.0, floor_y, p.z + 1.0)
			var spot := SpotLight3D.new()
			spot.position = p
			spot.spot_range = 58.0
			spot.spot_angle = 22.0
			spot.light_energy = 4.0
			spot.light_color = warm
			spot.light_volumetric_fog_energy = 4.0
			spot.shadow_enabled = false
			lights.add_child(spot)
			_apply_look_at(spot, target, Vector3.UP)
			made += 1

	# Guaranteed hero shafts in the first half of the nave.
	var hall_xf := _local_transform_to_root(hall, root)
	var roof_h := float(site.get("roof_height", 18.0))
	for lx in [-half.x * 0.35, half.x * 0.12]:
		for lz in [-half.y * 0.24, half.y * 0.24]:
			var src := hall_xf * Vector3(lx, roof_h, lz)
			var dst := hall_xf * Vector3(lx + 7.0, 1.0, lz + 4.0)
			var shaft := SpotLight3D.new()
			shaft.position = src
			shaft.spot_range = 62.0
			shaft.spot_angle = 19.0
			shaft.spot_attenuation = 1.25
			shaft.light_energy = 6.0
			shaft.light_color = warm
			shaft.light_volumetric_fog_energy = 4.0
			shaft.shadow_enabled = false
			shaft.shadow_bias = 0.03
			lights.add_child(shaft)
			_apply_look_at(shaft, dst, Vector3.UP)
			if qa_no_spots:
				continue
			var pool := OmniLight3D.new()
			pool.position = dst + Vector3.UP * 1.8
			pool.omni_range = 18.0
			pool.light_energy = 1.1
			pool.light_color = warm
			pool.shadow_enabled = false
			lights.add_child(pool)
			made += 1
	# One unmistakable central shaft: the reference's hero beam.
	var hero_x := half.x * 0.44
	var hero_src := hall_xf * Vector3(hero_x, roof_h, 0.0)
	var hero_dst := hall_xf * Vector3(hero_x + 8.0, 1.0, 2.0)
	var hero := SpotLight3D.new()
	hero.position = hero_src
	hero.spot_range = 64.0
	hero.spot_angle = 18.0
	hero.spot_attenuation = 1.2
	hero.light_energy = 6.0
	hero.light_color = warm
	hero.light_volumetric_fog_energy = 4.0
	hero.shadow_enabled = not qa_no_spot_shadow
	hero.shadow_bias = 0.03
	lights.add_child(hero)
	_apply_look_at(hero, hero_dst, Vector3.UP)
	# The old solid god-ray cylinder is intentionally removed: it read as a
	# white pillar hanging in the nave and the user asked to take it out.
	# The spotlights still carve light pools on the floor without a visible beam.

	# Local haze: the reference's depth comes from layered air, not just fog.
	if not OS.has_environment("QA_NO_HALL_FOG"):
		var fog := FogVolume.new()
		fog.name = "HallFog"
		fog.position = Vector3(center.x, floor_y + 8.5, center.y)
		fog.size = Vector3(half.x * 2.0 - 8.0, 19.0, half.y * 2.0 - 6.0)
		var fog_mat := FogMaterial.new()
		fog_mat.density = 0.032 if map_name != "wetlands" else 0.042
		fog_mat.albedo = Color(0.80, 0.82, 0.84)
		fog_mat.edge_fade = 0.78
		fog_mat.height_falloff = 0.18
		fog.material = fog_mat
		lights.add_child(fog)
		var low_fog := FogVolume.new()
		low_fog.name = "HallFloorHaze"
		low_fog.position = Vector3(center.x, floor_y + 1.4, center.y)
		low_fog.size = Vector3(half.x * 2.0 - 12.0, 3.2, half.y * 2.0 - 8.0)
		var low_mat := FogMaterial.new()
		low_mat.density = 0.016
		low_mat.albedo = Color(0.78, 0.80, 0.80)
		low_mat.edge_fade = 0.88
		low_fog.material = low_mat
		lights.add_child(low_fog)

	# Dust motes in the shafts.
	if OS.has_environment("QA_NO_HALL_DUST"):
		return
	var dust := GPUParticles3D.new()
	dust.name = "HallDust"
	dust.position = Vector3(center.x, floor_y + 7.0, center.y)
	dust.amount = 260
	dust.lifetime = 14.0
	dust.preprocess = 0.0 if (OS.get_name() in ["iOS", "Android"]) else 8.0
	dust.visibility_aabb = AABB(Vector3(-half.x, -8.0, -half.y),
			Vector3(half.x * 2.0, 18.0, half.y * 2.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(half.x * 0.82, 7.0, half.y * 0.75)
	pm.direction = Vector3(0.22, 0.05, 0.12)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.18
	pm.gravity = Vector3(0.0, -0.012, 0.0)
	pm.scale_min = 0.62
	pm.scale_max = 2.2
	pm.color = Color(1.0, 0.9, 0.72, 0.55)
	dust.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.075)
	var dg := Gradient.new()
	dg.offsets = PackedFloat32Array([0.0, 0.45, 0.90, 1.0])
	dg.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)])
	var dtex := GradientTexture2D.new()
	dtex.width = 32
	dtex.height = 32
	dtex.fill = GradientTexture2D.FILL_RADIAL
	dtex.fill_from = Vector2(0.5, 0.5)
	dtex.fill_to = Vector2(0.95, 0.5)
	dtex.gradient = dg
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.billboard_keep_scale = true
	dm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dm.albedo_texture = dtex
	dm.albedo_color = Color(1.0, 0.9, 0.72, 0.38)
	dm.emission_enabled = true
	dm.emission = Color(1.0, 0.86, 0.62)
	dm.emission_energy_multiplier = 0.65
	dm.vertex_color_use_as_albedo = true
	quad.material = dm
	dust.draw_pass_1 = quad
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lights.add_child(dust)

	# Failing sodium / mercury fixtures authored in Blender.
	for lamp_node in hall.find_children("lamp_*", "Node3D", true, false):
		var lamp := lamp_node as Node3D
		if lamp == null:
			continue
		var lamp_pos := _local_transform_to_root(lamp, root).origin
		var omni := OmniLight3D.new()
		omni.position = lamp_pos
		omni.omni_range = 18.0
		omni.light_energy = 0.9
		omni.light_color = Color(1.0, 0.66, 0.34)
		omni.light_volumetric_fog_energy = 0.4
		omni.shadow_enabled = false
		lights.add_child(omni)
		var bulb_mesh := SphereMesh.new()
		bulb_mesh.radius = 0.18
		bulb_mesh.height = 0.36
		var bulb := MeshInstance3D.new()
		bulb.mesh = bulb_mesh
		var bulb_mat := _mat(Color(1.0, 0.62, 0.30), 0.3)
		bulb_mat.emission_enabled = true
		bulb_mat.emission = Color(1.0, 0.55, 0.22)
		bulb_mat.emission_energy_multiplier = 3.0
		bulb.material_override = bulb_mat
		bulb.position = lamp_pos
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lights.add_child(bulb)

	# Cool fills at the doors keep the near catwalk silhouettes readable.
	for xoff in [-half.x * 0.72, half.x * 0.72]:
		var fill := OmniLight3D.new()
		fill.position = Vector3(center.x + xoff, floor_y + 4.8, center.y)
		fill.omni_range = 34.0
		fill.light_energy = 0.5
		fill.light_color = Color(0.56, 0.70, 0.88)
		fill.shadow_enabled = false
		lights.add_child(fill)


static func _add_god_ray(parent: Node3D, from: Vector3, to: Vector3,
		color: Color, strength: float = 0.20) -> void:
	if OS.has_environment("QA_NO_GODRAY"):
		return
	var direction := to - from
	var dist := direction.length()
	if dist < 2.0:
		return
	var holder := Node3D.new()
	holder.name = "GodRay"
	holder.position = (from + to) * 0.5
	parent.add_child(holder)
	_apply_look_at(holder, to, Vector3.UP)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.58
	mesh.bottom_radius = 2.4
	mesh.height = dist
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation_degrees.x = -90.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = GOD_RAY_SHADER
	mat.set_shader_parameter("ray_color", Color(1.0, 0.86, 0.66))
	mat.set_shader_parameter("intensity", strength)
	mat.set_shader_parameter("edge_softness", 0.64)
	mat.set_shader_parameter("dust_strength", 0.32)
	mi.material_override = mat
	holder.add_child(mi)


static func _add_hall_foliage(root: Node3D, hall: Node3D, site: Dictionary,
		map_name: String) -> void:
	var half: Vector2 = site["half"]
	var spawn: Vector2 = site.get("spawn", site["center"])
	var center: Vector2 = site["center"]
	var local_spawn := spawn - center
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) * 131 + 41
	var x_span := half.x - 5.0
	var z_span := half.y - 4.0
	# The wetlands floor is deliberately below the water table, so its grass
	# must stand on the shallow bed instead of being hidden by the water plane.
	var floor_local := 0.705 if map_name != "wetlands" else 0.90
	var base := Color(0.115, 0.150, 0.050)
	var tip := Color(0.330, 0.405, 0.150)
	if map_name == "village":
		base = Color(0.095, 0.155, 0.045)
		tip = Color(0.290, 0.385, 0.145)
	elif map_name == "steppe":
		base = Color(0.165, 0.155, 0.065)
		tip = Color(0.420, 0.380, 0.155)
	elif map_name == "wetlands":
		base = Color(0.060, 0.110, 0.034)
		tip = Color(0.180, 0.285, 0.100)
	var tuft_mesh: Mesh = VEGETATION.grass_mesh()
	if tuft_mesh == null:
		tuft_mesh = FOLIAGE.create_grass_mesh(14)
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	mat.set_shader_parameter("grass_base_color", Vector3(base.r, base.g, base.b))
	mat.set_shader_parameter("grass_tip_color", Vector3(tip.r, tip.g, tip.b))
	mat.set_shader_parameter("wind_strength", 0.14)
	mat.set_shader_parameter("wind_speed", 0.75)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft_mesh
	var xforms: Array[Transform3D] = []
	for i in range(1900):
		var lx := rng.randf_range(-x_span, x_span)
		var lz := rng.randf_range(-z_span, z_span)
		if absf(lx - local_spawn.x) < 9.0 and absf(lz - local_spawn.y) < 4.8:
			continue
		var s := rng.randf_range(0.8, 1.85)
		var yaw := rng.randf() * TAU
		var basis := Basis(Vector3.UP, yaw).scaled(
				Vector3(s, rng.randf_range(0.9, 1.6), s))
		var hall_xf := _local_transform_to_root(hall, root)
		var p := hall_xf * Vector3(lx, floor_local, lz)
		xforms.append(Transform3D(basis, p))
	# Guaranteed foreground overgrowth on both sides of the spawn lane.
	var hall_xf_fg := _local_transform_to_root(hall, root)
	for side in [-1, 1]:
		for i in range(16):
			var lx := local_spawn.x - rng.randf_range(8.0, 22.0)
			var lz: float = float(side) * rng.randf_range(5.8, 13.0)
			var s := rng.randf_range(1.0, 1.9)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
					Vector3(s, rng.randf_range(1.0, 1.7), s))
			xforms.append(Transform3D(b, hall_xf_fg * Vector3(lx, floor_local, lz)))
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var grass := MultiMeshInstance3D.new()
	grass.name = "HallGrass_" + map_name
	grass.multimesh = mm
	grass.material_override = mat
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.visibility_range_end = 85.0
	grass.visibility_range_end_margin = 12.0
	grass.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(grass)

	if map_name == "wetlands":
		# Tall emergent reeds rising out of the shallow flood.  The marsh
		# scatter outside is too sparse to read through the hall windows.
		var reed_mat := ShaderMaterial.new()
		reed_mat.shader = GRASS_SHADER
		reed_mat.set_shader_parameter("grass_base_color", Vector3(0.035, 0.070, 0.020))
		reed_mat.set_shader_parameter("grass_tip_color", Vector3(0.120, 0.200, 0.070))
		reed_mat.set_shader_parameter("wind_strength", 0.08)
		reed_mat.set_shader_parameter("wind_speed", 0.8)
		var reed_mm := MultiMesh.new()
		reed_mm.transform_format = MultiMesh.TRANSFORM_3D
		reed_mm.mesh = VEGETATION.grass_mesh() if VEGETATION.grass_mesh() != null \
				else FOLIAGE.create_grass_mesh(6, 2.8)
		var reed_xf: Array[Transform3D] = []
		for i in range(150):
			var lx := rng.randf_range(-x_span, x_span)
			var lz := rng.randf_range(-z_span, z_span)
			if absf(lx - local_spawn.x) < 12.0 and absf(lz - local_spawn.y) < 6.0:
				continue
			var s := rng.randf_range(0.9, 1.5)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
					Vector3(s, rng.randf_range(3.0, 6.5), s))
			reed_xf.append(Transform3D(b, hall_xf_fg * Vector3(lx, 0.88, lz)))
		reed_mm.instance_count = reed_xf.size()
		for i in reed_xf.size():
			reed_mm.set_instance_transform(i, reed_xf[i])
		var reeds := MultiMeshInstance3D.new()
		reeds.name = "HallReeds"
		reeds.multimesh = reed_mm
		reeds.material_override = reed_mat
		reeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(reeds)

	# A deliberate rubble island in the near nave.  The authored Blender debris
	# frames the edges, but the reference needs a broken, layered middle ground
	# between the spawn lane and the collapsed bay.
	var rubble_mat := _pbr("hall_floor", Color(0.78, 0.78, 0.80), 0.22)
	for i in range(18):
		var lx := local_spawn.x - rng.randf_range(16.0, 27.0)
		var lz := rng.randf_range(-5.2, 5.2)
		var sx := rng.randf_range(0.8, 3.2)
		var sy := rng.randf_range(0.25, 1.05)
		var sz := rng.randf_range(0.8, 2.6)
		var chunk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(sx, sy, sz)
		chunk.mesh = bm
		chunk.material_override = rubble_mat
		chunk.position = hall_xf_fg * Vector3(lx, 0.72 + sy * 0.5, lz)
		chunk.rotation = Vector3(rng.randf_range(-0.5, 0.5),
				rng.randf_range(0, TAU), rng.randf_range(-0.5, 0.5))
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(chunk)
		# Solid debris block collider: the drone must not clip inside the rubble.
		var chunk_body := StaticBody3D.new()
		chunk_body.name = "HallDebrisCollision"
		chunk_body.collision_layer = 1
		chunk_body.collision_mask = 1
		chunk_body.position = chunk.position
		chunk_body.rotation = chunk.rotation
		var chunk_shape := BoxShape3D.new()
		chunk_shape.size = bm.size
		var chunk_cs := CollisionShape3D.new()
		chunk_cs.shape = chunk_shape
		chunk_body.add_child(chunk_cs)
		root.add_child(chunk_body)
	for i in range(2):
		var beam := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.35, 0.35, rng.randf_range(6.0, 9.0))
		beam.mesh = bm2
		beam.material_override = _pbr("hall_rust", Color(0.9, 0.78, 0.68), 0.4)
		beam.position = hall_xf_fg * Vector3(
				local_spawn.x - 19.0 - i * 3.0, 1.0, -2.5 + i * 5.0)
		beam.rotation = Vector3(rng.randf_range(-0.4, 0.4),
				rng.randf_range(-0.8, 0.8), rng.randf_range(-0.5, 0.5))
		root.add_child(beam)
		# Collapsed roof beam: same box footprint as the visible steel.
		var beam_body := StaticBody3D.new()
		beam_body.name = "HallBeamCollision"
		beam_body.collision_layer = 1
		beam_body.collision_mask = 1
		beam_body.position = beam.position
		beam_body.rotation = beam.rotation
		var beam_shape := BoxShape3D.new()
		beam_shape.size = bm2.size
		var beam_cs := CollisionShape3D.new()
		beam_cs.shape = beam_shape
		beam_body.add_child(beam_cs)
		root.add_child(beam_body)

	# Moss decals on the wet concrete.  The 2K Poly Haven moss albedo is reused
	# as a projected stain, so it follows broken slabs and walls without more
	# geometry.
	var moss_path := "res://Assets/frontline/industrial_hall/concrete_moss_diff.jpg"
	if ResourceLoader.exists(moss_path):
		var moss_tex := load(moss_path) as Texture2D
		if moss_tex != null:
			for i in range(11):
				var lx := rng.randf_range(-x_span, x_span)
				var lz := rng.randf_range(-z_span, z_span)
				if absf(lx - local_spawn.x) < 8.0 and absf(lz - local_spawn.y) < 4.0:
					continue
				var r := rng.randf_range(1.2, 3.8)
				var decal := Decal.new()
				decal.name = "HallMoss"
				decal.texture_albedo = moss_tex
				decal.size = Vector3(r, 3.2, r)
				decal.position = hall_xf_fg * Vector3(lx, 1.65, lz)
				decal.albedo_mix = 0.74
				decal.modulate = Color(0.56, 0.76, 0.42, 1.0)
				decal.upper_fade = 0.55
				decal.lower_fade = 0.05
				decal.normal_fade = 0.35
				decal.cull_mask = 1
				root.add_child(decal)
			# A few guaranteed patches framing the spawn doorway.
			for side in [-1, 1]:
				for i in range(2):
					var lx := local_spawn.x - rng.randf_range(9.0, 18.0)
					var lz: float = float(side) * rng.randf_range(6.0, 11.0)
					var r := rng.randf_range(2.0, 4.2)
					var decal2 := Decal.new()
					decal2.name = "HallSpawnMoss"
					decal2.texture_albedo = moss_tex
					decal2.size = Vector3(r, 3.2, r)
					decal2.position = hall_xf_fg * Vector3(lx, 1.65, lz)
					decal2.albedo_mix = 0.70
					decal2.modulate = Color(0.58, 0.78, 0.44, 1.0)
					decal2.upper_fade = 0.55
					decal2.lower_fade = 0.05
					decal2.normal_fade = 0.35
					decal2.cull_mask = 1
					root.add_child(decal2)
			# One broad moss island in the centre of the near floor.
			for i in range(3):
				var mx := local_spawn.x - rng.randf_range(17.0, 23.0)
				var mz := (float(i) - 1.0) * 4.0
				var mr := rng.randf_range(3.2, 5.4)
				var md := Decal.new()
				md.texture_albedo = moss_tex
				md.size = Vector3(mr, 3.6, mr)
				md.position = hall_xf_fg * Vector3(mx, 1.75, mz)
				md.albedo_mix = 0.72
				md.modulate = Color(0.60, 0.80, 0.46, 1.0)
				md.upper_fade = 0.55
				md.lower_fade = 0.02
				md.normal_fade = 0.35
				md.cull_mask = 1
				root.add_child(md)

	# A handful of young trees have rooted in the debris.  Reuse the authored
	# wind-tree meshes at sapling scale instead of a second vegetation library.
	var trees := VEGETATION.trees()
	var broadleaf := trees.filter(func(v): return not bool(v.get("pine", false)))
	if broadleaf.is_empty():
		broadleaf = trees
	if not broadleaf.is_empty():
		var spots := [
			Vector2(-half.x * 0.42, -half.y * 0.48),
			Vector2(half.x * 0.34, half.y * 0.46),
			Vector2(-half.x * 0.16, half.y * 0.52),
			Vector2(half.x * 0.46, -half.y * 0.40),
		]
		for i in spots.size():
			var local: Vector2 = spots[i]
			var variant: Dictionary = broadleaf[i % broadleaf.size()]
			var tree := Node3D.new()
			tree.name = "HallSapling"
			var trunk := MeshInstance3D.new()
			trunk.mesh = variant["trunk"]
			tree.add_child(trunk)
			var leaves := MeshInstance3D.new()
			leaves.mesh = variant["leaves"]
			tree.add_child(leaves)
			var s := rng.randf_range(0.26, 0.42)
			tree.scale = Vector3.ONE * s
			tree.position = hall_xf_fg * Vector3(local.x, floor_local - 0.35, local.y)
			tree.rotation.y = rng.randf() * TAU
			root.add_child(tree)

	# Low scrub around the columns and rubble: a single MultiMesh gives the
	# concrete floor the "nature is taking it back" layer without hundreds of
	# draw calls.
	var bush_mesh: Mesh = FOLIAGE.make_canopy_mesh(5, 3, 0.34, 1.0, 1.6)
	var bush_mat := _mat(Color(0.055, 0.095, 0.028), 1.0)
	var bush_mm := MultiMesh.new()
	bush_mm.transform_format = MultiMesh.TRANSFORM_3D
	bush_mm.mesh = bush_mesh
	var bush_xf: Array[Transform3D] = []
	for i in range(24):
		var lx := rng.randf_range(-x_span, x_span)
		var lz := rng.randf_range(-z_span, z_span)
		if absf(lx - local_spawn.x) < 10.0 and absf(lz - local_spawn.y) < 5.0:
			continue
		var s := rng.randf_range(0.22, 0.62)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(s, s * rng.randf_range(0.7, 1.2), s))
		bush_xf.append(Transform3D(b, hall_xf_fg * Vector3(lx, floor_local + 0.25, lz)))
	bush_mm.instance_count = bush_xf.size()
	for i in bush_xf.size():
		bush_mm.set_instance_transform(i, bush_xf[i])
	var bushes := MultiMeshInstance3D.new()
	bushes.name = "HallScrub_" + map_name
	bushes.multimesh = bush_mm
	bushes.material_override = bush_mat
	bushes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bushes.visibility_range_end = 140.0
	bushes.visibility_range_end_margin = 20.0
	bushes.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(bushes)


static func _add_hall_props(root: Node3D, hall: Node3D, site: Dictionary,
		map_name: String) -> void:
	var sets := {
		"industrial": [
			["prop_car_wreck", Vector2(18.0, -18.0), 0.7, 1.0],
			["prop_generator", Vector2(29.0, 14.0), 0.2, 1.0],
			["prop_pallet", Vector2(22.0, 17.0), 0.4, 1.0],
			["prop_oil_drum", Vector2(13.0, 19.0), 0.0, 1.0],
			["prop_tires", Vector2(31.0, -21.0), 0.3, 1.0],
			["prop_crate", Vector2(16.0, 15.0), 0.8, 1.0],
			["prop_barrier", Vector2(-28.0, 20.0), 1.4, 1.0],
			["prop_barrel", Vector2(43.0, -7.5), 0.2, 1.0],
			["prop_crate", Vector2(39.0, 7.0), 0.7, 1.0],
			["prop_oil_drum", Vector2(46.0, 9.0), 1.2, 1.0],
			["prop_car_wreck", Vector2(40.0, -14.0), 0.8, 1.2],
			["prop_fuel_tank", Vector2(44.0, 14.0), 0.3, 1.0],
			["prop_generator", Vector2(34.0, 13.0), 0.2, 1.0],
		],
		"village": [
			["prop_crate", Vector2(22.0, 15.0), 0.5, 1.0],
			["prop_barrel", Vector2(28.0, 17.0), 1.1, 1.0],
			["prop_tires", Vector2(12.0, -17.0), 0.3, 1.0],
			["prop_hay", Vector2(-24.0, 16.0), 0.0, 1.0],
			["prop_logs", Vector2(30.0, -18.0), 0.8, 1.0],
			["prop_pallet", Vector2(-15.0, -18.0), 0.2, 1.0],
			["prop_barrel", Vector2(36.0, -7.0), 1.1, 1.0],
			["prop_crate", Vector2(33.0, 8.0), 0.5, 1.0],
			["prop_tires", Vector2(40.0, 10.0), 0.3, 1.0],
			["prop_car_wreck", Vector2(37.0, 14.0), 0.6, 1.0],
			["prop_hay", Vector2(35.0, -14.0), 0.0, 1.0],
			["prop_logs", Vector2(30.0, 11.0), 0.8, 1.0],
		],
		"steppe": [
			["prop_barrel", Vector2(24.0, 17.0), 1.1, 1.0],
			["prop_crate", Vector2(19.0, 18.0), 0.5, 1.0],
			["prop_tires", Vector2(31.0, -18.0), 0.3, 1.0],
			["prop_generator", Vector2(-14.0, -18.0), 0.2, 1.0],
			["prop_oil_drum", Vector2(8.0, 18.0), 0.0, 1.0],
			["prop_barrel", Vector2(41.0, -8.0), 1.0, 1.0],
			["prop_crate", Vector2(38.0, 8.0), 0.4, 1.0],
			["prop_generator", Vector2(35.0, 14.0), 0.2, 1.0],
			["prop_crate", Vector2(42.0, 13.0), 0.6, 1.0],
		],
		"wetlands": [
			["prop_barrel", Vector2(22.0, 16.0), 1.1, 1.0],
			["prop_crate", Vector2(28.0, 18.0), 0.5, 1.0],
			["prop_pallet", Vector2(15.0, -17.0), 0.2, 1.0],
			["prop_tires", Vector2(31.0, -19.0), 0.3, 1.0],
			["prop_oil_drum", Vector2(-13.0, -18.0), 0.0, 1.0],
			["prop_barrel", Vector2(37.0, -8.0), 1.0, 1.0],
			["prop_crate", Vector2(34.0, 8.0), 0.4, 1.0],
			["prop_tires", Vector2(42.0, 10.0), 0.3, 1.0],
			["prop_oil_drum", Vector2(34.0, -13.0), 0.0, 1.0],
		],
	}
	var hall_xf_props := _local_transform_to_root(hall, root)
	for entry in sets.get(map_name, []):
		var name := String(entry[0])
		var local: Vector2 = entry[1]
		var pos := hall_xf_props * Vector3(local.x, 0.70, local.y)
		ASSETS.spawn_prop(root, name, pos, float(entry[2]) + hall.rotation.y,
				float(entry[3]))


## A single contextual sign on the existing hall, rather than a new obstacle.
## It is attached to the facade and uses one background quad and one text draw.
static func _add_mobile_hall_wayfinding(hall: Node3D, map_name: String,
		half_width: float, roof_height: float) -> void:
	if hall == null or hall.get_node_or_null("MobileHallWayfinding") != null:
		return
	var names := {
		"steppe": "АГРОСКЛАД",
		"village": "СІЛЬСЬКИЙ СКЛАД",
		"industrial": "ЦЕХ 01",
		"wetlands": "ПРИЧАЛ",
	}
	if not names.has(map_name):
		return
	var sign := Node3D.new()
	sign.name = "MobileHallWayfinding"
	sign.position = Vector3(0.0, clampf(roof_height * 0.62, 7.0, 12.0),
			half_width + 3.1)
	hall.add_child(sign)
	var panel := MeshInstance3D.new()
	panel.name = "SignPanel"
	var quad := QuadMesh.new()
	quad.size = Vector2(18.0, 2.8)
	panel.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.12, 0.16, 0.13)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	panel.material_override = material
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.visibility_range_end = 300.0
	sign.add_child(panel)
	var label := Label3D.new()
	label.name = "SignText"
	label.text = String(names[map_name])
	label.font_size = 100
	label.pixel_size = 0.014
	label.modulate = Color(0.87, 0.85, 0.72)
	label.outline_size = 3
	label.position.z = 0.025
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 300.0
	sign.add_child(label)


static func _apply_hall_materials(node: Node, theme: String = "industrial") -> void:
	var meshes: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		meshes.append(node as MeshInstance3D)
	for child in node.find_children("*", "MeshInstance3D", true, false):
		meshes.append(child as MeshInstance3D)
	var concrete_tint := Color(0.82, 0.84, 0.86)
	var floor_tint := Color(0.80, 0.82, 0.85)
	var moss_tint := Color(0.52, 0.58, 0.40)
	var rust_tint := Color(0.68, 0.52, 0.40)
	var metal_tint := Color(0.56, 0.58, 0.60)
	var brick_tint := Color(0.90, 0.74, 0.64)
	var wood_tint := Color(0.80, 0.66, 0.50)
	match theme:
		"village":
			concrete_tint = Color(0.88, 0.84, 0.76)
			floor_tint = Color(0.82, 0.79, 0.72)
			brick_tint = Color(0.92, 0.70, 0.58)
			wood_tint = Color(0.78, 0.60, 0.42)
		"steppe":
			concrete_tint = Color(0.88, 0.87, 0.80)
			floor_tint = Color(0.84, 0.83, 0.76)
			moss_tint = Color(0.58, 0.56, 0.36)
		"wetlands":
			concrete_tint = Color(0.72, 0.78, 0.74)
			floor_tint = Color(0.66, 0.72, 0.68)
			moss_tint = Color(0.40, 0.52, 0.32)
			rust_tint = Color(0.84, 0.70, 0.56)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var key := ""
		for s in range(mi.mesh.get_surface_count()):
			var source := mi.mesh.surface_get_material(s)
			key = source.resource_name.to_lower() if source != null else ""
			var mat: Material
			match key:
				"hall_concrete", "concrete_slab_wall":
					mat = _pbr("hall_concrete", concrete_tint, 0.26)
				"hall_floor", "concrete_floor_damaged_01":
					mat = _pbr("hall_floor", floor_tint, 0.20)
				"hall_moss", "concrete_moss":
					mat = _pbr("hall_moss", moss_tint, 0.40)
				"hall_rust", "rusty_metal_02":
					mat = _pbr("hall_rust", rust_tint, 0.34)
				"hall_metal", "metal_plate_02":
					mat = _pbr("hall_metal", metal_tint, 0.28)
				"hall_brick":
					mat = _pbr("brick", brick_tint, 0.22)
				"hall_wood":
					mat = _pbr("wood", wood_tint, 0.28)
				"hall_paint":
					mat = _pbr("steel", Color(0.38, 0.48, 0.42), 0.16)
				"hall_gravel":
					mat = _pbr("dirt", Color(0.62, 0.58, 0.48), 0.26)
				"hall_glass":
					mat = _mat(Color(0.72, 0.80, 0.86, 0.38), 0.06, 0.15)
					(mat as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					(mat as StandardMaterial3D).emission_enabled = true
					(mat as StandardMaterial3D).emission = Color(0.78, 0.86, 0.94)
					(mat as StandardMaterial3D).emission_energy_multiplier = 0.55
				"hall_dark":
					mat = _pbr("hall_rust", Color(0.28, 0.30, 0.32), 0.28)
				"hall_water":
					mat = _mat(Color(0.05, 0.06, 0.055), 0.04, 0.12)
				_:
					mat = _pbr("concrete", Color(0.68, 0.67, 0.64), 0.24)
			mi.set_surface_override_material(s, mat)
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if key in ["hall_glass", "hall_water", "hall_moss"]:
			cast = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.cast_shadow = cast


static func _build_wetlands(root: Node3D, map_name: String) -> void:
	if map_name == "promzona_plavni":
		_build_plavni_south(root, map_name)
		return
	var concrete := _pbr("concrete", Color(0.82, 0.80, 0.74), 0.18)
	var rust := _pbr("steel", Color(0.48, 0.27, 0.16), 0.22)
	var wood := _pbr("wood", Color(0.52, 0.50, 0.46), 0.46)
	var dark := _mat(Color(0.10, 0.10, 0.09), 1.0)
	var wl := water_level(map_name)

	# Dynamic Combat River Patrol Boat cruising the wetlands channel inside ±145 m.
	var wet_boat_wps: Array[Vector3] = [
		Vector3(-130.0, wl, 42.0),
		Vector3(-40.0, wl, 80.0),
		Vector3(55.0, wl, 68.0),
		Vector3(140.0, wl, 34.0),
		Vector3(55.0, wl, 16.0),
		Vector3(-40.0, wl, 20.0),
	]
	var wet_patrol_boat := MOVING_PATROL_BOAT.create_patrol_boat(wet_boat_wps, wl, 0.0)
	root.add_child(wet_patrol_boat)

	# Sculpted timber trestle causeway leading into the flooded pump-station door (single clean span).
	var cy := maxf(_height(map_name, 24.0, 60.0), wl)
	_instantiate_sculpted_glb(root,
			"res://Assets/handcrafted/forge/swamp_04_wooden_trestle_causeway.glb",
			"wood", Color(1.12, 1.08, 1.02), Vector3(24.0, cy, 60.0), 0.0,
			Vector3.ONE * 0.88)
	register_structure_exclusion(Vector2(24.0, 60.0), Vector2(14.5, 4.5), 4.5)

	# One curated sculpted sunken river barge inside ±150 m reserved cleanly.
	var barge_p := Vector2(-115.0, -38.0)
	for cand in [Vector2(-115.0, -38.0), Vector2(-132.0, -20.0), Vector2(120.0, -118.0)]:
		if try_reserve_structure(root, map_name, cand, 13.0, 28.0, false):
			barge_p = cand
			break
	var by := _height(map_name, barge_p.x, barge_p.y)
	var barge_node := _instantiate_sculpted_glb(root,
			"res://Assets/handcrafted/forge/swamp_03_half_sunk_river_barge.glb",
			"hall_rust", Color(1.14, 1.08, 1.04),
			Vector3(barge_p.x, maxf(by, wl) - 0.15, barge_p.y), 0.25)
	if barge_node != null:
		barge_node.name = "WetlandsBarge"
	add_contact_shadow(root, map_name, barge_p, 13.0, "WetlandsBarge")
	ASSETS.spawn_prop(root, "prop_apc",
			Vector3(16.0, _height(map_name, 16.0, 70.0), 70.0), 1.15, 1.0)

	# Reeds: emergent marsh clumps strictly inside ±176 m.
	var reed_mesh := FOLIAGE.create_grass_mesh(6, 2.8)
	var reed_mat := ShaderMaterial.new()
	reed_mat.shader = GRASS_SHADER
	reed_mat.set_shader_parameter("grass_base_color", Vector3(0.042, 0.062, 0.024))
	reed_mat.set_shader_parameter("grass_tip_color", Vector3(0.110, 0.140, 0.058))
	reed_mat.set_shader_parameter("backlight_strength", 0.10)
	reed_mat.set_shader_parameter("wind_strength", 0.055)
	reed_mat.set_shader_parameter("wind_speed", 1.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	var transforms: Array = []
	var colors: Array = []
	for i in range(2800):
		var p := Vector2(rng.randf_range(-176.0, 176.0), rng.randf_range(-176.0, 176.0))
		var h := _height(map_name, p.x, p.y)
		if h > wl + 0.40 or h < wl - 0.55:
			continue
		if _hall_clear_zone(map_name, p.x, p.y) and absf(p.y - 60.0) < 9.5:
			continue
		if p.distance_to(Vector2(38.0, 60.0)) < 10.0:
			continue
		var clumps := rng.randi_range(2, 3)
		for k in range(clumps):
			var q := p + Vector2(rng.randf_range(-1.3, 1.3), rng.randf_range(-1.3, 1.3))
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
					Vector3(rng.randf_range(0.85, 1.35), rng.randf_range(6.0, 9.5),
							rng.randf_range(0.85, 1.35)))
			transforms.append(Transform3D(basis, Vector3(q.x, h, q.y)))
			var warm := rng.randf_range(0.86, 1.02)
			colors.append(Color(warm * 0.94, warm, warm * rng.randf_range(0.80, 0.94)))
	for i in range(180):
		var q := Vector2(rng.randf_range(20.0, 44.0), rng.randf_range(38.0, 52.0))
		if absf(q.x - 30.0) < 1.6 and q.y > 46.0:
			continue
		var rb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
				Vector3(rng.randf_range(0.85, 1.35), rng.randf_range(6.0, 9.5),
						rng.randf_range(0.85, 1.35)))
		transforms.append(Transform3D(rb, Vector3(q.x, wl - 0.1, q.y)))
		var rwarm := rng.randf_range(0.86, 1.02)
		colors.append(Color(rwarm * 0.94, rwarm, rwarm * rng.randf_range(0.80, 0.94)))
	_multimesh(root, "Reeds", reed_mesh, reed_mat, transforms, false, colors)

	# Dry-bank outpost near the southern edge inside ±158 m.
	var op_site := _reserve_near_site(root, map_name, Vector2(8.0, 146.0), 10.0, 28.0, false)
	if op_site != Vector2.INF:
		_asset_on(root, map_name, "observation_post", op_site, 0.2)
		add_contact_shadow(root, map_name, op_site, 10.0, "WetlandsOutpost")
		_asset_on(root, map_name, "sandbag_wall", op_site + Vector2(14.0, 4.0), -0.1)
		for off in [Vector2(-14.0, 8.0), Vector2(20.0, -6.0)]:
			var tp: Vector2 = op_site + (off as Vector2)
			_asset_on(root, map_name, "vegetation/oak_hero", tp, tp.x * 0.02)
		for off in [Vector2(8.0, 10.0), Vector2(-8.0, -8.0)]:
			var hp: Vector2 = op_site + (off as Vector2)
			_asset_on(root, map_name, "hedgehog", hp, hp.y * 0.01)
		ASSETS.spawn_prop(root, "prop_crate",
				Vector3(op_site.x + 6.0, _height(map_name, op_site.x + 6.0, op_site.y - 5.0), op_site.y - 5.0), 0.3)


## Southern Plavni marsh: patrol channel, Plavni hall, timber causeway,
## half-sunk barge, reed banks and the observation outpost.
static func _build_plavni_south(root: Node3D, map_name: String) -> void:
	var wl := water_level(map_name)
	var boat_wps: Array[Vector3] = []
	for i in range(7):
		var bx := -280.0 + float(i) * 93.0
		var bz := 95.0 + 16.0 * sin(bx * 0.011)
		boat_wps.append(Vector3(bx, wl, bz))
	root.add_child(MOVING_PATROL_BOAT.create_patrol_boat(boat_wps, wl, 0.0))

	# Plavni Hall / pump-station outpost at the southern dry pad.
	var hall_path := "res://Assets/frontline/wetlands_hall.glb"
	if ResourceLoader.exists(hall_path):
		var packed := load(hall_path) as PackedScene
		if packed != null:
			var hall := packed.instantiate() as Node3D
			if hall != null:
				var hall_c := Vector2(42.0, 165.0)
				var hall_gy := _height(map_name, hall_c.x, hall_c.y)
				hall.name = "PlavniHall"
				hall.position = Vector3(hall_c.x, hall_gy + 0.02 - 0.70, hall_c.y)
				root.add_child(hall)
				_apply_hall_materials(hall, "wetlands")
				var hall_body := StaticBody3D.new()
				hall_body.name = "PlavniHallCollision"
				hall_body.collision_layer = 1
				hall_body.collision_mask = 1
				hall.add_child(hall_body)
				for mesh_node in hall.find_children("*", "MeshInstance3D", true, false):
					var hall_mi := mesh_node as MeshInstance3D
					if hall_mi == null or hall_mi.mesh == null or not hall_mi.visible:
						continue
					var src := hall_mi.mesh.surface_get_material(0)
					var key := src.resource_name.to_lower() if src != null else ""
					if key in ["hall_glass", "hall_water"]:
						continue
					_add_mesh_collision(hall_body, hall_mi)
				try_reserve_structure(root, map_name, hall_c, 34.0, 26.0, true)
				reserve_area(hall_c, 42.0)
				register_structure_exclusion(hall_c, Vector2(59.0, 38.0), hall_gy + 19.5)
				add_contact_shadow(root, map_name, hall_c, 42.0, "PlavniHall")

	# Timber causeway into the pump-station / Plavni hall approach.
	var causeway_p := Vector2(18.0, 125.0)
	var cy := maxf(_height(map_name, causeway_p.x, causeway_p.y), wl)
	var causeway := _instantiate_sculpted_glb(root,
			"res://Assets/handcrafted/forge/swamp_04_wooden_trestle_causeway.glb",
			"wood", Color(1.12, 1.08, 1.02),
			Vector3(causeway_p.x, cy, causeway_p.y), 0.0, Vector3.ONE * 0.92)
	if causeway != null:
		causeway.name = "PlavniTimberCauseway"
	register_structure_exclusion(causeway_p, Vector2(15.0, 5.0), wl + 4.8)
	reserve_area(causeway_p, 18.0)

	# Half-sunk barge in the western marsh pool.
	var barge_p := Vector2(-155.0, 110.0)
	var by := _height(map_name, barge_p.x, barge_p.y)
	var barge := _instantiate_sculpted_glb(root,
			"res://Assets/handcrafted/forge/swamp_03_half_sunk_river_barge.glb",
			"hall_rust", Color(1.14, 1.08, 1.04),
			Vector3(barge_p.x, maxf(by, wl) - 0.15, barge_p.y), 0.2)
	if barge != null:
		barge.name = "PlavniBarge"
	reserve_area(barge_p, 16.0)
	add_contact_shadow(root, map_name, barge_p, 14.0, "PlavniBarge")

	# Dense shoreline reeds & dry grass are built by PromzonaAaaVisuals in apply_to_terrain().

	# Observation outpost on the dry southern launch plateau.
	var op_site := _reserve_near_site(root, map_name, Vector2(128.0, 225.0),
			10.0, 28.0, false)
	if op_site != Vector2.INF:
		_asset_on(root, map_name, "observation_post", op_site, 0.2)
		add_contact_shadow(root, map_name, op_site, 10.0, "PlavniOutpost")
		_asset_on(root, map_name, "sandbag_wall", op_site + Vector2(14.0, 4.0), -0.1)
		for off in [Vector2(-14.0, 8.0), Vector2(20.0, -6.0)]:
			var tp: Vector2 = op_site + (off as Vector2)
			_asset_on(root, map_name, "vegetation/oak_hero", tp, tp.x * 0.02)
		for off in [Vector2(8.0, 10.0), Vector2(-8.0, -8.0)]:
			var hp: Vector2 = op_site + (off as Vector2)
			_asset_on(root, map_name, "hedgehog", hp, hp.y * 0.01)
		ASSETS.spawn_prop(root, "prop_crate",
				Vector3(op_site.x + 6.0,
						_height(map_name, op_site.x + 6.0, op_site.y - 5.0),
						op_site.y - 5.0), 0.3)


static func _add_hall(root: Node3D, map_name: String, p: Vector2, w: float, h: float,
		d: float, yaw: float, wall: Material, roof: Material) -> void:
	var y := _height(map_name, p.x, p.y)
	var base := Vector3(p.x, y, p.y)
	var basis := Basis(Vector3.UP, yaw)
	var trim := _pbr("steel", Color(0.42, 0.44, 0.43), 0.34)
	var rust := _pbr("steel", Color(0.45, 0.27, 0.17), 0.38)
	var grime := _mat(Color(0.16, 0.14, 0.11), 0.95)
	var roof_light := _mat(Color(0.14, 0.17, 0.18), 0.3, 0.2)
	var concrete_skirt := _pbr("concrete", Color(0.70, 0.68, 0.65), 0.35)
	# 6.4m thick concrete foundation skirt below base so hall never floats on uneven ground
	_add_box(root, base + Vector3(0.0, -3.2, 0.0), Vector3(w + 0.8, 6.4, d + 0.8), concrete_skirt, yaw, true)
	register_hard_surface_box(p, Vector2(w * 0.5 + 2.5, d * 0.5 + 2.5), yaw)
	register_structure_exclusion(p, Vector2(w * 0.5 + 1.5, d * 0.5 + 1.5), y + h + 1.5)
	# Real openings.  The old hall was a solid box with painted-on windows,
	# which is exactly what made a convincing facade feel like an invisible
	# wall up close.
	var win_w := clampf(w * 0.075, 2.4, 3.4)
	var win_bottom := clampf(h * 0.34, 3.4, 5.0)
	var win_h := minf(clampf(h * 0.16, 2.0, 2.4),
			maxf(1.2, h - win_bottom - 0.6))
	var door_w := clampf(w * 0.055, 2.2, 3.0)
	var door_h := minf(h * 0.30, 3.6)
	var long_open: Array[Rect2] = []
	for k in range(4):
		var cx := (-0.42 + 0.28 * float(k)) * w
		long_open.append(Rect2(cx - win_w * 0.5, win_bottom, win_w, win_h))
	for sx in [-1.0, 1.0]:
		var dx: float = sx * 0.27 * w
		long_open.append(Rect2(dx - door_w * 0.5, 0.0, door_w, door_h))
	for side in [-1.0, 1.0]:
		_add_wall_with_openings(root, base + basis * Vector3(0.0, 0.0, side * d * 0.5),
				yaw, w, h, 0.5, wall, long_open, trim)
	var short_w := clampf(d * 0.09, 2.4, 3.4)
	var short_open: Array[Rect2] = []
	for k in range(2):
		var cx := (-0.25 + 0.5 * float(k)) * d
		short_open.append(Rect2(cx - short_w * 0.5, win_bottom, short_w, win_h))
	short_open.append(Rect2(-door_w * 0.5, 0.0, door_w, door_h))
	for sx in [-1.0, 1.0]:
		_add_wall_with_openings(root, base + basis * Vector3(sx * w * 0.5, 0.0, 0.0),
				yaw + PI * 0.5, d, h, 0.5, wall, short_open, trim)
	# Roof: solid, exact box collider.  Its visual overhang is the collider.
	_add_box(root, base + Vector3(0.0, h + 0.3, 0.0),
			Vector3(w + 1.0, 0.6, d + 1.0), roof, yaw, true)
	# Saw-tooth roof lights.
	for i in range(5):
		var off: Vector3 = basis * Vector3(-w * 0.36 + float(i) * w * 0.18, h + 0.9, 0.0)
		_add_box(root, base + off, Vector3(w * 0.12, 0.7, d * 0.7),
				roof_light, yaw, true)
	# Downpipes.
	for side in [-1.0, 1.0]:
		for k in range(3):
			var dp := base + basis * Vector3(-w * 0.44 + float(k) * w * 0.44, 0.0,
					side * (d * 0.5 + 0.16))
			_add_cylinder(root, Vector3(dp.x, y + h * 0.45, dp.z), 0.09,
					h * 0.9, rust, 0.0, true)
	# Grime band at the base and roof-edge trim.
	for side in [-1.0, 1.0]:
		var fz: float = side * (d * 0.5 + 0.13)
		_add_box(root, base + basis * Vector3(0.0, 0.35, fz),
				Vector3(w * 0.98, 0.7, 0.08), grime, yaw, false)
		_add_box(root, base + basis * Vector3(0.0, h + 0.62, fz),
				Vector3(w + 1.0, 0.20, 0.22), trim, yaw, true)
	# Roof vents.
	for i in range(3):
		var vo: Vector3 = basis * Vector3(-w * 0.28 + float(i) * w * 0.28, h + 1.05, 0.0)
		_add_cylinder(root, base + vo, 0.55, 1.1, trim, 0.0, true)


static func _add_burnt_tank(root: Node3D, map_name: String, p: Vector2, yaw: float) -> void:
	var y := footprint_surface_height(map_name, p, 5.8, 2.6, yaw) - 0.12
	var hull_node := Node3D.new()
	hull_node.position = Vector3(p.x, y, p.y)
	hull_node.rotation = Vector3(0.0, yaw, 0.045)
	root.add_child(hull_node)
	add_contact_shadow(root, map_name, p, 3.6, "BurntTank", 0.85)

	var tank_mesh := _get_shared_landmark_mesh("BurntTankWreck")
	var base_pbr := _pbr("hall_rust", Color.WHITE, 0.30)
	if tank_mesh != null and base_pbr != null:
		var t_mat := base_pbr.duplicate() as StandardMaterial3D
		t_mat.albedo_texture = null
		t_mat.albedo_color = Color(1.08, 1.06, 1.04)
		t_mat.uv1_triplanar = true
		t_mat.uv1_world_triplanar = true
		t_mat.vertex_color_use_as_albedo = true
		var mi := MeshInstance3D.new()
		mi.name = "BurntTankMesh"
		mi.mesh = tank_mesh
		mi.material_override = t_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 950.0
		mi.set_meta("no_batch", true)
		hull_node.add_child(mi)
		_add_collision_box(hull_node, Vector3(0.0, 1.05, 0.0), Vector3(6.0, 2.1, 3.3))
		return

	var soot := _pbr("hall_rust", Color(0.24, 0.22, 0.20), 0.32)
	_add_box(hull_node, Vector3(0.0, 0.70, 0.0), Vector3(5.8, 0.88, 2.62), soot, 0.0, true)


static func _add_local_box(parent: Node3D, pos: Vector3, size: Vector3,
		mat: Material, rot: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static var _windbreak_positions: Dictionary = {}


## Windbreak shelterbelts are folded into the main Blender tree instancing:
## this only collects the belt positions, `_build_treelines` places the trees.
static func _add_windbreak(_root: Node3D, map_name: String, a: Vector2,
		b: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(a.x * 7.0 + a.y * 13.0 + b.x * 3.0 + b.y * 17.0))
	var positions: Array = []
	var seg := b - a
	var length := seg.length()
	var dir := seg / maxf(length, 0.001)
	var n := Vector2(-dir.y, dir.x)
	var wl := water_level(map_name)
	var t := 0.0
	while t < length:
		for row_v in [0.0]:
			if rng.randf() < 0.12:
				continue
			var row := float(row_v)
			var p := a + dir * (t + rng.randf_range(-1.8, 1.8)) \
					+ n * (row + rng.randf_range(-2.2, 2.2))
			var h := _height(map_name, p.x, p.y)
			if h < wl + 0.4:
				continue
			positions.append(Vector3(p.x, h, p.y))
		t += rng.randf_range(15.0, 20.0)
	# The belt has to survive the instance cap, so it goes first.
	_windbreak_positions[map_name] = positions


## Four long, slightly wavy hedgerows per map: they divide the open fields into
## farmland and give the aerial view structure without unique assets.
static func _hedgerows(map_name: String) -> Array:
	var lines: Array = []
	var zlines := [-148.0, 148.0]
	match map_name:
		"village":
			zlines = [-144.0, 152.0]
		"wetlands":
			zlines = [-142.0, 142.0]
		"promzona_plavni":
			zlines = [-300.0, -210.0, 205.0, 300.0]
	var line_half := 318.0 if map_name == "promzona_plavni" else 166.0
	var step := 20.0 if map_name != "promzona_plavni" else 28.0
	for z in zlines:
		var pts := PackedVector2Array()
		var x := -line_half
		while x <= line_half:
			pts.append(Vector2(x, z + 5.0 * sin(x * 0.025)))
			x += step
		lines.append(pts)
	for xline in ([-300.0, 300.0] if map_name == "promzona_plavni" \
			else [-156.0, 156.0]):
		var pts := PackedVector2Array()
		var z := -line_half
		while z <= line_half:
			pts.append(Vector2(xline + 5.0 * sin(z * 0.025), z))
			z += step
		lines.append(pts)
	return lines


# ===========================================================================
#  Trees: near multi-mesh + far octahedral impostors
# ===========================================================================
static func _treelines(map_name: String) -> Array:
	match map_name:
		"village":
			return [
				PackedVector2Array([Vector2(-168, -38), Vector2(-122, -74), Vector2(-74, -52),
						Vector2(-26, -84), Vector2(36, -62), Vector2(104, -88), Vector2(166, -70)]),
				PackedVector2Array([Vector2(-168, 138), Vector2(-95, 156), Vector2(-20, 146),
						Vector2(76, 158), Vector2(164, 142)]),
				PackedVector2Array([Vector2(-86, -158), Vector2(-42, -120), Vector2(8, -88)]),
			]
		"industrial":
			return [
				PackedVector2Array([Vector2(-170, -162), Vector2(-88, -152), Vector2(0, -162),
						Vector2(88, -152), Vector2(170, -160)]),
				PackedVector2Array([Vector2(-168, 142), Vector2(-86, 152), Vector2(0, 142),
						Vector2(86, 152), Vector2(168, 142)]),
			]
		"wetlands":
			return [
				PackedVector2Array([Vector2(-170, 132), Vector2(-96, 148), Vector2(-24, 138),
						Vector2(76, 152), Vector2(166, 140)]),
				PackedVector2Array([Vector2(-168, -152), Vector2(-84, -142), Vector2(0, -158),
						Vector2(84, -144), Vector2(168, -154)]),
			]
		"promzona_plavni":
			return [
				PackedVector2Array([Vector2(-330, -330), Vector2(-220, -310),
						Vector2(-100, -326), Vector2(20, -306), Vector2(150, -324),
						Vector2(270, -308), Vector2(330, -326)]),
				PackedVector2Array([Vector2(-330, -60), Vector2(-210, -46),
						Vector2(-80, -62), Vector2(60, -44), Vector2(190, -60),
						Vector2(330, -48)]),
				PackedVector2Array([Vector2(-330, 170), Vector2(-220, 190),
						Vector2(-90, 174), Vector2(60, 196), Vector2(190, 178),
						Vector2(330, 194)]),
				PackedVector2Array([Vector2(-330, 292), Vector2(-220, 306),
						Vector2(-90, 294), Vector2(60, 310), Vector2(190, 296),
						Vector2(330, 306)]),
			]
		_:
			return [
				PackedVector2Array([Vector2(-170, 116), Vector2(-104, 134), Vector2(-38, 120),
						Vector2(45, 138), Vector2(115, 124), Vector2(170, 134)]),
				PackedVector2Array([Vector2(-168, -150), Vector2(-92, -140), Vector2(-15, -156),
						Vector2(85, -144), Vector2(168, -152)]),
				PackedVector2Array([Vector2(-132, -38), Vector2(-140, 48), Vector2(-154, 132)]),
			]


static func _is_tutorial_mode() -> bool:
	var st := Engine.get_main_loop() as SceneTree
	if st != null and st.root != null:
		var g := st.root.get_node_or_null("Global")
		if g != null and ((int(g.get("play_mode")) if g.get("play_mode") != null else 0) == 3 or (g.get("combat_training") == true)):
			return true
	return false


static func _is_tutorial_corridor(x: float, z: float) -> bool:
	return _is_tutorial_mode() and absf(x + 48.0) < 20.0 and z >= -68.0 and z <= 162.0


## The flight-school strip must stay free of trees and props: the student flies
## a fixed 180 m course there.
static func _tutorial_clear_zone(x: float, z: float) -> bool:
	if not _is_tutorial_mode():
		return false
	if _current_map == "promzona_plavni":
		return absf(x + 225.0) < 40.0 and z >= -165.0 and z <= 230.0
	if absf(x + 48.0) < 42.0 and z > 20.0 and z < 176.0:
		return true
	return absf(x + 48.0) < 22.0 and z >= -70.0 and z <= 20.0


## Returns true if (x, z) falls on a road/shoulder, concrete pad, bridge deck,
## hall/building footprint, reserved structure, or underwater — ensuring grass
## and reeds appear strictly on bare natural terrain.
static func is_grass_forbidden(map_name: String, x: float, z: float,
		road_margin_threshold: float = 0.06) -> bool:
	if _road_factor(map_name, x, z) > road_margin_threshold:
		return true
	if map_name == "promzona_plavni" and _tutorial_clear_zone(x, z):
		return true
	if _hall_clear_zone(map_name, x, z) or _farm_clear_zone(map_name, x, z):
		return true
	for hs in _hard_surface_zones:
		var c: Vector2 = hs["center"]
		var h: Vector2 = hs["half"]
		var dx := x - c.x
		var dz := z - c.y
		var cy := float(hs["cos_yaw"])
		var sy := float(hs["sin_yaw"])
		var lx := dx * cy - dz * sy
		var lz := dx * sy + dz * cy
		if absf(lx) < h.x + 1.5 and absf(lz) < h.y + 1.5:
			return true
	for se in _structure_exclusions:
		var sc: Vector2 = se["center"]
		var sh: Vector2 = se["half"]
		if absf(x - sc.x) < sh.x + 2.0 and absf(z - sc.y) < sh.y + 2.0:
			return true
	if _structure_clear_zone(map_name, x, z, 1.5):
		return true
	if mesh_surface_height(map_name, x, z) < water_level(map_name) + 0.18:
		return true
	return false


## Keep every authored hall interior and apron free of scattered trees and
## random prop clusters.
static func _hall_clear_zone(map_name: String, x: float, z: float) -> bool:
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if site.is_empty():
		return false
	var c: Vector2 = site["center"]
	var half: Vector2 = site["half"]
	if absf(x - c.x) < half.x + 6.0 and absf(z - c.y) < half.y + 6.0:
		return true
	# The take-off apron sits just south of the hall.  Keep fences, power poles,
	# boom barriers and scattered props out of it: a low rail across the pad was
	# blocking the first climb-out on Steppe.  Use the authored spawn point for
	# the map rather than a hard-coded offset so the 18 m pad stays clear even
	# when a hall is resized.
	var spawn := Vector2(site.get("spawn", Vector2(c.x, c.y + half.y + 20.0)))
	return Vector2(x, z).distance_to(spawn) < 22.0


## The steppe farmstead is authored: no scattered tree may grow through a
## cottage wall or block the spawn view.
static func _farm_clear_zone(map_name: String, x: float, z: float) -> bool:
	if map_name == "steppe":
		if Vector2(x, z).distance_to(Vector2(36.0, 128.0)) < 30.0:
			return true
		if Vector2(x, z).distance_to(Vector2(76.0, -78.0)) < 24.0:
			return true
		return false
	if map_name == "wetlands":
		return Vector2(x, z).distance_to(Vector2(8.0, 146.0)) < 16.0
	if map_name == "village":
		if absf(z - 58.0) < 16.0 and x > 14.0 and x < 156.0:
			return true
		for c in [Vector2(-98, 42), Vector2(-128, -96), Vector2(118, 92),
				Vector2(112, -118), Vector2(-118, 124)]:
			if Vector2(x, z).distance_to(c) < 17.0:
				return true
		return false
	return false


## Dedicated clear zones around all silos, cooling towers, chimneys, radar, and military structures
## so no tree, bush, fence or clutter can clip into or spawn inside them.
static func _structure_clear_zone(map_name: String, x: float, z: float,
		extra_pad: float = 0.0) -> bool:
	var p := Vector2(x, z)
	for poi in _poi_positions:
		if p.distance_to(poi) < 20.0 + extra_pad:
			return true
	for zone in _reserved_zones:
		if p.distance_to(zone["pos"]) < float(zone["radius"]) + extra_pad:
			return true
	for reg_list in _structure_registry.values():
		for entry in reg_list:
			if p.distance_to(entry["pos"]) < float(entry["radius"]) + 4.0 + extra_pad:
				return true
	var mil_script = load("res://scripts/util/military_structures.gd")
	if mil_script != null and mil_script.spawned_positions.has(map_name):
		var mil_list: Array = mil_script.spawned_positions[map_name]
		for mp in mil_list:
			if p.distance_to(mp) < 18.0 + extra_pad:
				return true
	var site: Dictionary = HALL_SITES.get(map_name, {})
	if not site.is_empty():
		var c: Vector2 = site["center"]
		var half: Vector2 = site["half"]
		if absf(x - c.x) < half.x + 8.0 + extra_pad and absf(z - c.y) < half.y + 8.0 + extra_pad:
			return true
		var spawn := Vector2(site.get("spawn", Vector2(c.x, c.y + half.y + 20.0)))
		if p.distance_to(spawn) < 24.0 + extra_pad:
			return true

	match map_name:
		"industrial":
			if p.distance_to(Vector2(-105.0, -98.0)) < 26.0 + extra_pad:
				return true
			if p.distance_to(Vector2(-90.0, -146.0)) < 15.0 + extra_pad:
				return true
			if p.distance_to(Vector2(26.0, -32.0)) < 18.0 + extra_pad:
				return true
			if p.distance_to(Vector2(-50.0, 0.0)) < 18.0 + extra_pad:
				return true
		"steppe":
			if p.distance_to(Vector2(-28.0, 124.0)) < 22.0 + extra_pad:
				return true
			if p.distance_to(Vector2(76.0, -78.0)) < 24.0 + extra_pad:
				return true
		"village":
			if p.distance_to(Vector2(-92.0, 102.0)) < 24.0 + extra_pad:
				return true
	return false


static func _tree_clear_zone(map_name: String, x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for poi in _poi_positions:
		if p.distance_to(poi) < 14.0:
			return true
	for zone in _reserved_zones:
		if p.distance_to(zone["pos"]) < float(zone["radius"]) + 1.0:
			return true
	for reg_list in _structure_registry.values():
		for entry in reg_list:
			if p.distance_to(entry["pos"]) < float(entry["radius"]) + 4.5:
				return true
	var mil_script = load("res://scripts/util/military_structures.gd")
	if mil_script != null and mil_script.spawned_positions.has(map_name):
		var mil_list: Array = mil_script.spawned_positions[map_name]
		for mp in mil_list:
			if p.distance_to(mp) < 15.0:
				return true
	match map_name:
		"industrial":
			if p.distance_to(Vector2(-105.0, -98.0)) < 24.0 \
					or p.distance_to(Vector2(-90.0, -146.0)) < 11.0 \
					or p.distance_to(Vector2(26.0, -32.0)) < 11.0 \
					or p.distance_to(Vector2(-50.0, 0.0)) < 11.0:
				return true
		"steppe":
			if p.distance_to(Vector2(-28.0, 124.0)) < 20.0 \
					or p.distance_to(Vector2(-52.0, 124.0)) < 10.0:
				return true
		"village":
			if p.distance_to(Vector2(54.0, -96.0)) < 18.0 \
					or p.distance_to(Vector2(-34.0, 56.0)) < 13.0:
				return true
		"wetlands":
			if p.distance_to(Vector2(-56.0, -118.0)) < 18.0:
				return true
	return false


static var _low_canopy_cache: Dictionary = {}


static func _append_canopy_lobe(st: SurfaceTool, center: Vector3, radii: Vector3,
		dark_col: Color, bright_col: Color, lon_segs: int = 8, lat_segs: int = 5) -> void:
	for lat in range(lat_segs):
		var v0 := float(lat) / float(lat_segs)
		var v1 := float(lat + 1) / float(lat_segs)
		var phi0 := (v0 - 0.5) * PI
		var phi1 := (v1 - 0.5) * PI
		for lon in range(lon_segs):
			var u0 := float(lon) / float(lon_segs)
			var u1 := float(lon + 1) / float(lon_segs)
			var th0 := u0 * TAU
			var th1 := u1 * TAU
			var dirs := [
				Vector3(cos(phi0) * cos(th0), sin(phi0), cos(phi0) * sin(th0)),
				Vector3(cos(phi0) * cos(th1), sin(phi0), cos(phi0) * sin(th1)),
				Vector3(cos(phi1) * cos(th1), sin(phi1), cos(phi1) * sin(th1)),
				Vector3(cos(phi1) * cos(th0), sin(phi1), cos(phi1) * sin(th0)),
			]
			var tris := [0, 1, 2, 0, 2, 3]
			for idx in tris:
				var d: Vector3 = dirs[idx]
				var pos := center + Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z)
				var top_w := clampf((d.y + 1.0) * 0.5, 0.0, 1.0)
				st.set_normal(d.normalized())
				st.set_color(dark_col.lerp(bright_col, top_w))
				st.add_vertex(pos)


static func _make_low_canopy_mesh(ref_leaves: Mesh, is_pine: bool) -> ArrayMesh:
	var key := "%s|%d" % [str(ref_leaves.get_rid()), 1 if is_pine else 0]
	if _low_canopy_cache.has(key):
		return _low_canopy_cache[key]
	var aabb := ref_leaves.get_aabb()
	var center := aabb.position + aabb.size * 0.5
	var ext := aabb.size * 0.5
	var dark_c := Color(0.11, 0.19, 0.08) if is_pine else Color(0.14, 0.23, 0.09)
	var bright_c := Color(0.22, 0.34, 0.15) if is_pine else Color(0.32, 0.43, 0.17)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if is_pine:
		_append_canopy_lobe(st, center + Vector3(0.0, -ext.y * 0.32, 0.0),
				Vector3(ext.x * 0.92, ext.y * 0.48, ext.z * 0.92), dark_c, bright_c)
		_append_canopy_lobe(st, center + Vector3(0.0, ext.y * 0.12, 0.0),
				Vector3(ext.x * 0.72, ext.y * 0.44, ext.z * 0.72), dark_c, bright_c)
		_append_canopy_lobe(st, center + Vector3(0.0, ext.y * 0.52, 0.0),
				Vector3(ext.x * 0.46, ext.y * 0.38, ext.z * 0.46), dark_c, bright_c)
	else:
		_append_canopy_lobe(st, center + Vector3(-ext.x * 0.22, -ext.y * 0.08, -ext.z * 0.12),
				Vector3(ext.x * 0.78, ext.y * 0.76, ext.z * 0.78), dark_c, bright_c)
		_append_canopy_lobe(st, center + Vector3(ext.x * 0.24, ext.y * 0.05, ext.z * 0.18),
				Vector3(ext.x * 0.72, ext.y * 0.72, ext.z * 0.72), dark_c, bright_c)
		_append_canopy_lobe(st, center + Vector3(0.0, ext.y * 0.28, 0.0),
				Vector3(ext.x * 0.68, ext.y * 0.66, ext.z * 0.68), dark_c, bright_c)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.surface_set_material(0, mat)
	_low_canopy_cache[key] = mesh
	return mesh


static func _build_treelines(root: Node3D, map_name: String) -> void:
	if OS.has_environment("QA_NO_TREES"):
		return
	var variants := VEGETATION.trees()
	if variants.is_empty():
		_build_treelines_procedural(root, map_name)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 137
	var positions: Array = []
	var wl := water_level(map_name)
	var tree_bound := 325.0 if map_name == "promzona_plavni" else 168.0
	var tree_grid_steps := 11 if map_name == "promzona_plavni" else 5
	var scatter_bound := 318.0 if map_name == "promzona_plavni" else 160.0

	# Windbreak belts first so they survive the instance cap.
	positions.append_array(_windbreak_positions.get(map_name, []))
	# Field hedgerows: long, slightly wavy tree lines that break the open
	# fields into farmland and give the aerial view structure.
	for line in _hedgerows(map_name):
		for point in line:
			var hp: Vector2 = point
			var hy := _height(map_name, hp.x, hp.y)
			if hy < wl + 0.4:
				continue
			positions.append(Vector3(hp.x, hy, hp.y))
	# Frame the northern approach field with two rows of proper Blender trees.
	# They sit outside the flight-school strip (x �70) but fill the otherwise
	# empty foreground at the combat spawn.  Added before the cap so they are
	# never truncated on UFDS.
	var edge_z := [130.0, 148.0, 164.0]
	for z in edge_z:
		for x in [-92.0, 92.0]:
			var edge_h := _height(map_name, x, z)
			if edge_h < wl + 0.4:
				continue
			positions.append(Vector3(x, edge_h, z))
	# A few proper Blender copses frame the open approach without touching the
	# x �70 training strip.  They give the foreground depth that the retired
	# procedural lollipops used to fake.
	var copse_centres := [Vector2(-78, 134), Vector2(78, 142), Vector2(-88, 154),
			Vector2(84, 160), Vector2(-72, 166), Vector2(96, 126)]
	for centre in copse_centres:
		var centre_v: Vector2 = centre
		for j in range(2):
			var cx: float = centre_v.x + rng.randf_range(-11.0, 11.0)
			var cz: float = centre_v.y + rng.randf_range(-11.0, 11.0)
			var ch := _height(map_name, cx, cz)
			if ch < wl + 0.45:
				continue
			positions.append(Vector3(cx, ch, cz))

	for line in _treelines(map_name):
		var pl: PackedVector2Array = line
		for i in range(pl.size() - 1):
			var a := pl[i]
			var b := pl[i + 1]
			var seg := b - a
			var length := seg.length()
			var dir := seg / maxf(length, 0.001)
			var n := Vector2(-dir.y, dir.x)
			var t := 0.0
			while t < length:
				for band in [0.0]:
					if rng.randf() < 0.15:
						continue
					var band_off := float(band) + rng.randf_range(-3.0, 3.0)
					var p := a + dir * t + n * band_off
					var h := _height(map_name, p.x, p.y)
					if h < wl + 0.45:
						continue
					positions.append(Vector3(p.x, h, p.y))
				t += rng.randf_range(16.0, 22.0)

	# Scattered orchard / copse clumps inside compact grass perimeter.
	var clumps := 12 if map_name in ["village", "wetlands"] else 10
	if map_name == "promzona_plavni":
		clumps = 18
	for i in range(clumps):
		var c := Vector2(rng.randf_range(-scatter_bound, scatter_bound),
				rng.randf_range(-scatter_bound, scatter_bound))
		if Vector2(c.x, c.y).distance_to(Vector2(0, 152)) < 32.0:
			continue
		for j in range(rng.randi_range(4, 6)):
			var p := c + Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-24.0, 24.0))
			if absf(p.x) > tree_bound - 2.0 or absf(p.y) > tree_bound - 2.0:
				continue
			var h := _height(map_name, p.x, p.y)
			if h < wl + 0.45:
				continue
			positions.append(Vector3(p.x, h, p.y))
	# Evenly distributed single trees across the green arena so no quadrant looks bare.
	for gx in range(-tree_grid_steps, tree_grid_steps + 1):
		for gz in range(-tree_grid_steps, tree_grid_steps + 1):
			var px := float(gx) * 28.0 + rng.randf_range(-10.0, 10.0)
			var pz := float(gz) * 28.0 + rng.randf_range(-10.0, 10.0)
			if absf(px) > tree_bound - 4.0 or absf(pz) > tree_bound - 4.0:
				continue
			var gh := _height(map_name, px, pz)
			if gh < wl + 0.45:
				continue
			positions.append(Vector3(px, gh, pz))

	# Keep the flight-school runway clear of trees (visual + trunk collision).
	var is_tut := false
	var st := Engine.get_main_loop() as SceneTree
	if st != null and st.root != null:
		var g := st.root.get_node_or_null("Global")
		if g != null and (int(g.get("play_mode")) if g.get("play_mode") != null else 0) == 3:
			is_tut = true
	if is_tut:
		positions = positions.filter(func(p):
			return not _tutorial_clear_zone(p.x, p.z))
	# Clear halls, farmsteads, silos, chimneys, cooling towers, roads, and out-of-bounds edges
	positions = positions.filter(func(p):
		return absf(p.x) <= tree_bound and absf(p.z) <= tree_bound \
			and p.y >= wl + 0.45 \
			and _road_factor(map_name, p.x, p.z) < 0.16 \
			and not _hall_clear_zone(map_name, p.x, p.z) \
			and not _farm_clear_zone(map_name, p.x, p.z) \
			and not _tree_clear_zone(map_name, p.x, p.z))
	var spaced_positions: Array = []
	for cand_v in positions:
		var cand: Vector3 = cand_v
		var c2 := Vector2(cand.x, cand.z)
		var ok := true
		for prev in _placed_tree_positions:
			if c2.distance_to(prev) < 10.5:
				ok = false
				break
		if ok:
			_placed_tree_positions.append(c2)
			spaced_positions.append(cand)
	positions = spaced_positions
	var q_lvl := QualityManager.get_active_level()
	var tree_cap := 260
	if q_lvl == QualityManager.Level.LOW:
		tree_cap = 160
	elif q_lvl == QualityManager.Level.MEDIUM:
		tree_cap = 200
	if map_name == "promzona_plavni":
		tree_cap = 420 if q_lvl == QualityManager.Level.HIGH else \
				(340 if q_lvl == QualityManager.Level.MEDIUM else 260)
	if positions.size() > tree_cap:
		positions.resize(tree_cap)
	var tree_shadows := q_lvl == QualityManager.Level.HIGH
	if OS.has_environment("QA_NO_TREE_SHADOW"):
		tree_shadows = false
	var canopy_shadows := tree_shadows
	var veg_range := float(QualityManager.get_value("veg_range", 560.0))

	# Single unified high-quality broadleaf foliage style across all maps & presets.
	var broadleaf := variants.filter(func(v): return not bool(v.get("pine", false)))
	if broadleaf.is_empty():
		broadleaf = variants
	var buckets: Dictionary = {}
	var tint_buckets: Dictionary = {}
	for v in broadleaf:
		buckets[v["name"]] = []
		tint_buckets[v["name"]] = []
	for pos in positions:
		var v: Dictionary = broadleaf[rng.randi_range(0, broadleaf.size() - 1)]
		var scale := rng.randf_range(1.05, 1.55)
		var yaw := rng.randf_range(0.0, TAU)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(
				Vector3(scale, scale, scale)), pos)
		buckets[v["name"]].append(xf)
		tint_buckets[v["name"]].append(_tree_crown_tint(rng, map_name))
		add_contact_shadow(root, map_name, Vector2(pos.x, pos.z), 2.7 * scale, "Tree", 0.74)

	for v in broadleaf:
		var xfs: Array = buckets[v["name"]]
		if xfs.is_empty():
			continue
		var tints: Array = tint_buckets[v["name"]]
		var leaf_mesh: Mesh = v["leaves"]
		var leaf_mat := (leaf_mesh as ArrayMesh).surface_get_material(0) as ShaderMaterial
		if leaf_mat != null:
			var detail_lvl := 0.34 if q_lvl == QualityManager.Level.HIGH else \
					(0.28 if q_lvl == QualityManager.Level.MEDIUM else 0.20)
			leaf_mat.set_shader_parameter("leaf_detail", detail_lvl)
			leaf_mat.set_shader_parameter("crown_ao", 0.62)
			leaf_mat.set_shader_parameter("backlight_strength", 0.38)
		var trunk_node := _multimesh(root, v["name"] + "_Trunks",
				v["trunk"], null, xfs, tree_shadows)
		var leaf_node: MultiMeshInstance3D = null
		if not OS.has_environment("QA_NO_LEAVES"):
			leaf_node = _multimesh(root, v["name"] + "_Leaves",
					leaf_mesh, null, xfs, canopy_shadows, [], tints)
		for node in [trunk_node, leaf_node]:
			if node != null:
				node.visibility_range_end = veg_range
				node.visibility_range_end_margin = 60.0
				node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_add_tree_colliders(root, buckets, map_name)


## Trunk collision for the instanced forest.  The crowns stay pass-through (the
## pilot flies through leaves), but the wooden trunks are solid so the drone
## cannot ghost through a tree.  The boxes are grouped into ~96 m tiles so the
## physics broadphase (and the drone's CCD cast) only tests the nearby forest,
## not one map-sized concave shape.
static func _add_tree_colliders(root: Node3D, buckets: Dictionary,
		map_name: String = "") -> void:
	if root.get_node_or_null("TreeCollision") != null:
		return
	if OS.has_environment("QA_NO_TREE_COLLISION"):
		return
	var collision_bound := 335.0 if map_name == "promzona_plavni" \
			else PLAYABLE_HALF_BOUND
	var cells: Dictionary = {}
	for key in buckets.keys():
		var xfs: Array = buckets[key]
		for xf in xfs:
			var t: Transform3D = xf
			var s: float = t.basis.get_scale().x
			if absf(t.origin.x) > collision_bound or absf(t.origin.z) > collision_bound:
				continue
			var cell := Vector2i(int(floor(t.origin.x / 96.0)),
					int(floor(t.origin.z / 96.0)))
			if not cells.has(cell):
				cells[cell] = [] as Array[Vector3]
			_append_box_faces(cells[cell], t.origin + Vector3(0.0, 2.2 * s, 0.0),
					Vector3(0.22 * s, 2.2 * s, 0.22 * s))
	for cell in cells.keys():
		var faces: Array[Vector3] = cells[cell]
		if faces.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(PackedVector3Array(faces))
		var body := StaticBody3D.new()
		body.name = "TreeCollision_%d_%d" % [cell.x, cell.y]
		body.collision_layer = 1
		body.collision_mask = 1
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		root.add_child(body)


static func _append_box_faces(faces: Array[Vector3], centre: Vector3,
		half: Vector3) -> void:
	var p := [
		centre + Vector3(-half.x, -half.y, -half.z),
		centre + Vector3(half.x, -half.y, -half.z),
		centre + Vector3(half.x, half.y, -half.z),
		centre + Vector3(-half.x, half.y, -half.z),
		centre + Vector3(-half.x, -half.y, half.z),
		centre + Vector3(half.x, -half.y, half.z),
		centre + Vector3(half.x, half.y, half.z),
		centre + Vector3(-half.x, half.y, half.z),
	]
	var quads := [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1],
			[1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
	for q in quads:
		var a: Vector3 = p[q[0]]
		var b: Vector3 = p[q[1]]
		var c: Vector3 = p[q[2]]
		var d: Vector3 = p[q[3]]
		faces.append(a)
		faces.append(b)
		faces.append(c)
		faces.append(a)
		faces.append(c)
		faces.append(d)


## Fallback used when the Blender vegetation library is missing: the old
## procedural trunk + canopy-lobe tree lines.
static func _build_treelines_procedural(root: Node3D, map_name: String) -> void:
	# Legacy cylinder-and-ellipsoid trees are no longer used; if the Blender
	# library is missing, an empty forest is preferable to wrong-looking trees.
	return
	@warning_ignore("unreachable_code")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 137
	var positions: Array = []
	var wl := water_level(map_name)

	for line in _treelines(map_name):
		var pl: PackedVector2Array = line
		for i in range(pl.size() - 1):
			var a := pl[i]
			var b := pl[i + 1]
			var seg := b - a
			var length := seg.length()
			var dir := seg / maxf(length, 0.001)
			var n := Vector2(-dir.y, dir.x)
			var t := 0.0
			while t < length:
				for band in [-4.0, 4.0, 9.0]:
					if rng.randf() < 0.35:
						continue
					var band_off := float(band) + rng.randf_range(-2.0, 2.0)
					var p := a + dir * t + n * band_off
					var h := _height(map_name, p.x, p.y)
					if h < wl + 0.4:
						continue
					positions.append(Vector3(p.x, h, p.y))
				t += rng.randf_range(4.0, 8.0)

	var clumps := 26 if map_name == "village" else 14
	for i in range(clumps):
		var c := Vector2(rng.randf_range(-430.0, 430.0), rng.randf_range(-430.0, 430.0))
		if Vector2(c.x, c.y).distance_to(Vector2(0, 220)) < 55.0:
			continue
		for j in range(rng.randi_range(8, 26)):
			var p := c + Vector2(rng.randf_range(-26.0, 26.0), rng.randf_range(-26.0, 26.0))
			var h := _height(map_name, p.x, p.y)
			if h < wl + 0.4:
				continue
			positions.append(Vector3(p.x, h, p.y))

	var q_lvl := QualityManager.get_active_level()
	var tree_cap := 650
	if q_lvl == QualityManager.Level.LOW:
		tree_cap = 260
	elif q_lvl == QualityManager.Level.MEDIUM:
		tree_cap = 400
	if positions.size() > tree_cap:
		positions.resize(tree_cap)
	var canopy_shadows := q_lvl == QualityManager.Level.HIGH

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.09
	trunk_mesh.bottom_radius = 0.20
	trunk_mesh.height = 4.2
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var leaf_mesh: ArrayMesh
	if q_lvl == QualityManager.Level.HIGH:
		leaf_mesh = FOLIAGE.make_canopy_mesh(7, 4, 0.27)
	else:
		leaf_mesh = FOLIAGE.make_canopy_mesh(6, 3, 0.22)
	var cone_mesh := FOLIAGE.make_cone_mesh(1.0, 1.0, 10, 0.16)

	var trunk_transforms: Array = []
	var leaf_transforms: Array = []
	var cone_transforms: Array = []
	var leaf_colors: Array = []
	var cone_colors: Array = []
	var trunk_colors: Array = []
	for pos in positions:
		var base: Vector3 = pos
		var scale := rng.randf_range(0.70, 1.55)
		var yaw := rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		trunk_transforms.append(Transform3D(basis, base + Vector3(0.0, 2.1 * scale, 0.0)))
		trunk_colors.append(Color(0.20, 0.15, 0.10).darkened(rng.randf_range(0.0, 0.25)))

		var tint := rng.randf_range(0.66, 1.18)
		if rng.randf() < 0.34:
			var pine_tint := tint * rng.randf_range(0.85, 1.0)
			for i in range(3):
				var s := scale * (1.0 - float(i) * 0.2)
				var h := scale * (2.5 - float(i) * 0.25)
				var y: float = base.y + scale * (3.1 + float(i) * 2.15)
				var b := Basis(Vector3.UP, yaw + float(i) * 0.6).scaled(
						Vector3(s * 2.05, h, s * 2.05))
				cone_transforms.append(Transform3D(b, Vector3(base.x, y, base.z)))
				cone_colors.append(Color(0.045 * pine_tint, 0.092 * pine_tint,
						0.038 * pine_tint))
		else:
			var leaf_tint := tint
			var crown_w := rng.randf_range(0.84, 1.16)
			var crown_h := rng.randf_range(0.90, 1.18)
			var lobes := [
				{"off": Vector3(0.0, 5.00, 0.0), "s": Vector3(1.55, 1.35, 1.55)},
				{"off": Vector3(-1.05, 4.60, 0.35), "s": Vector3(1.20, 1.05, 1.20)},
				{"off": Vector3(1.05, 4.75, -0.30), "s": Vector3(1.15, 1.00, 1.15)},
				{"off": Vector3(0.20, 6.05, 0.25), "s": Vector3(1.15, 1.00, 1.15)},
				{"off": Vector3(-0.75, 5.75, -0.65), "s": Vector3(0.95, 0.85, 0.95)},
				{"off": Vector3(0.95, 4.15, 0.75), "s": Vector3(0.90, 0.78, 0.90)},
				{"off": Vector3(-0.55, 4.05, -0.85), "s": Vector3(0.85, 0.75, 0.85)},
			]
			var lobe_order := [0, 1, 2, 3, 5, 4, 6]
			var lobe_count := 7
			if q_lvl == 0:
				lobe_count = 5
			elif q_lvl == 1:
				lobe_count = 6
			for li in range(lobe_count):
				var l: Dictionary = lobes[lobe_order[li]]
				var jitter := rng.randf_range(0.88, 1.12)
				var off := (l["off"] as Vector3) * scale
				off += Vector3(rng.randf_range(-0.30, 0.30),
						rng.randf_range(-0.20, 0.26),
						rng.randf_range(-0.30, 0.30)) * scale
				var lobe_scale := (l["s"] as Vector3) * scale * jitter
				lobe_scale.x *= crown_w
				lobe_scale.z *= crown_w
				lobe_scale.y *= crown_h
				var b := Basis(Vector3.UP, yaw + rng.randf_range(-0.55, 0.55)).scaled(
						lobe_scale)
				leaf_transforms.append(Transform3D(b, base + off))
				var ct := leaf_tint * rng.randf_range(0.86, 1.08)
				leaf_colors.append(Color(0.070 * ct, 0.118 * ct, 0.045 * ct))

	_multimesh(root, "TreeTrunks", trunk_mesh, _mat(Color(0.21, 0.16, 0.11), 1.0),
			trunk_transforms, true, trunk_colors)
	var canopy_mat := FOLIAGE.make_wind_material(Color(1.0, 1.0, 1.0))
	canopy_mat.set_shader_parameter("mottle_strength", 0.30)
	if q_lvl == QualityManager.Level.HIGH:
		canopy_mat.set_shader_parameter("leaf_detail", 0.32)
	_multimesh(root, "TreeCanopies", leaf_mesh, canopy_mat, leaf_transforms,
			canopy_shadows, leaf_colors)
	var pine_mat := FOLIAGE.make_wind_material(Color(0.92, 0.98, 0.86))
	if q_lvl == QualityManager.Level.HIGH:
		pine_mat.set_shader_parameter("leaf_detail", 0.16)
	_multimesh(root, "PineCanopies", cone_mesh, pine_mat, cone_transforms,
			canopy_shadows, cone_colors)


## Small ground detail that sells scale at FPV altitude: weathered stones and
## meadow flowers scattered over the fields.  Both are MultiMeshes (two draw
## calls) with per-instance colours, and the count is halved on the 120 FPS
## presets.  Placement uses the same analytic height field as the mesh, so the
## stones sit on the ground instead of floating.
static func _build_ground_detail(root: Node3D, map_name: String) -> void:
	if OS.has_environment("QA_NO_GROUND_DETAIL"):
		return
	var q_lvl := QualityManager.get_active_level()
	var high_detail := q_lvl == QualityManager.Level.HIGH
	var mobile := _is_mobile_platform()
	var tuft_mult := float(QualityManager.get_value("grass_tuft_mult", 0.55 if high_detail else 0.35))
	var detail_lvl := int(QualityManager.get_value("ground_detail_level", 1 if q_lvl != QualityManager.Level.LOW else 0))
	var rock_target := 220 if high_detail else (150 if detail_lvl > 0 else 100)
	var flower_target := 420 if high_detail else (260 if detail_lvl > 0 else 160)
	if map_name == "promzona_plavni":
		rock_target = int(round(float(rock_target) * 1.45))
		flower_target = int(round(float(flower_target) * 1.45))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 4242
	var wl := water_level(map_name)

	# A lumpy 5x3 sphere reads as a weathered boulder at 20-300 m; one unit
	# mesh with per-instance non-uniform scale covers every stone size.
	var rock_mesh := FOLIAGE.make_canopy_mesh(5, 3, 0.30, 1.0, 1.2)
	var rock_xf: Array = []
	var rock_col: Array = []
	var tries := rock_target * 6
	var rock_radius := 162.0 if high_detail else (148.0 if detail_lvl > 0 else 120.0)
	if map_name == "promzona_plavni":
		rock_radius = 680.0 if high_detail else (620.0 if detail_lvl > 0 else 560.0)
	while rock_xf.size() < rock_target and tries > 0:
		tries -= 1
		var x := rng.randf_range(-rock_radius, rock_radius)
		var z := rng.randf_range(-rock_radius, rock_radius)
		if is_grass_forbidden(map_name, x, z, 0.12):
			continue
		var y := mesh_surface_height(map_name, x, z)
		if y < wl + 0.9:
			continue
		var s := rng.randf_range(0.10, 0.55)
		var fp := footprint_surface_height(map_name, Vector2(x, z),
				maxf(s * 1.6, 1.5), maxf(s * 1.6, 1.5), 0.0)
		if absf(fp - y) > 0.45:
			continue
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
				Vector3(s * rng.randf_range(1.0, 1.6), s * rng.randf_range(0.45, 0.75),
						s * rng.randf_range(0.9, 1.4)))
		rock_xf.append(Transform3D(b, Vector3(x, minf(y, fp) - 0.03, z)))
		var g := rng.randf_range(0.38, 0.64)
		rock_col.append(Color(g * 1.04, g * 0.99, g * 0.90))

	# Flower heads: tiny bright dots that break the uniform green carpet.
	var flower_mesh := FOLIAGE.make_canopy_mesh(4, 2, 0.25, 1.0, 1.0)
	var flower_xf: Array = []
	var flower_col: Array = []
	var flower_radius := 160.0 if high_detail else (144.0 if detail_lvl > 0 else 115.0)
	if map_name == "promzona_plavni":
		flower_radius = 640.0 if high_detail else (580.0 if detail_lvl > 0 else 520.0)
	tries = flower_target * 5
	while flower_xf.size() < flower_target and tries > 0:
		tries -= 1
		var x := rng.randf_range(-flower_radius, flower_radius)
		var z := rng.randf_range(-flower_radius, flower_radius)
		if is_grass_forbidden(map_name, x, z, 0.06):
			continue
		var y := mesh_surface_height(map_name, x, z)
		if y < wl + 0.30:
			continue
		var s := rng.randf_range(0.018, 0.042)
		flower_xf.append(Transform3D(Basis().scaled(Vector3(s, s * 1.5, s)),
				Vector3(x, y + rng.randf_range(0.16, 0.42), z)))
		var kind := rng.randf()
		if kind < 0.62:
			flower_col.append(Color(0.92, 0.88, 0.62))
		elif kind < 0.86:
			flower_col.append(Color(0.86, 0.78, 0.36))
		else:
			flower_col.append(Color(0.72, 0.58, 0.62))

	var bush_target := (270 if high_detail else (160 if detail_lvl > 0 else 75)) if mobile \
			else (240 if high_detail else (130 if detail_lvl > 0 else 55))
	var bush_radius := (174.0 if high_detail else (164.0 if detail_lvl > 0 else 148.0)) if mobile \
			else (162.0 if high_detail else (146.0 if detail_lvl > 0 else 108.0))
	if map_name == "promzona_plavni":
		bush_target = int(round(float(bush_target) * 1.45))
		bush_radius = 660.0 if high_detail else (600.0 if detail_lvl > 0 else 540.0)
	var bush_mesh := FOLIAGE.make_canopy_mesh(5, 2, 0.42, 0.55, 0.65)
	var bush_mat := FOLIAGE.make_wind_material(
			Color(0.11, 0.16, 0.055) if map_name == "wetlands" \
			else Color(0.14, 0.16, 0.065))
	var bush_xf: Array = []
	var tries_bush := bush_target * 5
	while bush_xf.size() < bush_target and tries_bush > 0:
		tries_bush -= 1
		var bx := rng.randf_range(-bush_radius, bush_radius)
		var bz := rng.randf_range(-bush_radius, bush_radius)
		if is_grass_forbidden(map_name, bx, bz, 0.06):
			continue
		var by := mesh_surface_height(map_name, bx, bz)
		if by < wl + 0.35:
			continue
		var bs := rng.randf_range(0.18, 0.45)
		bush_xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU))
				.scaled(Vector3(bs * 1.4, bs * rng.randf_range(0.45, 0.65),
						bs * 1.4)), Vector3(bx, by + bs * 0.12, bz)))
	var scrub_node := _multimesh(root, "GroundScrub", bush_mesh, bush_mat, bush_xf, false)
	if scrub_node != null:
		scrub_node.visibility_range_end = bush_radius + 40.0
		scrub_node.visibility_range_end_margin = 28.0
		scrub_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

	var rock_mat := _mat(Color(0.52, 0.50, 0.45), 1.0)
	rock_mat.vertex_color_use_as_albedo = true
	var stone_node := _multimesh(root, "GroundStones", rock_mesh, rock_mat, rock_xf, false, rock_col)
	if stone_node != null:
		stone_node.visibility_range_end = rock_radius + 25.0
		stone_node.visibility_range_end_margin = 20.0
		stone_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	var flower_mat := _mat(Color(1.0, 1.0, 1.0), 0.9)
	flower_mat.vertex_color_use_as_albedo = true
	flower_mat.emission_enabled = true
	flower_mat.emission = Color(1.0, 1.0, 0.55)
	flower_mat.emission_energy_multiplier = 0.12
	var flower_node := _multimesh(root, "Wildflowers", flower_mesh, flower_mat, flower_xf, false,
			flower_col)
	if flower_node != null:
		flower_node.visibility_range_end = flower_radius + 25.0
		flower_node.visibility_range_end_margin = 20.0
		flower_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

	var tuft_target := maxi(1050, int(round(5400.0 * tuft_mult))) if mobile \
			else maxi(700, int(round(4200.0 * tuft_mult)))
	var tuft_radius := (176.0 if high_detail else (172.0 if detail_lvl > 0 else 168.0)) if mobile \
			else (166.0 if high_detail else (152.0 if detail_lvl > 0 else 132.0))
	if map_name == "promzona_plavni":
		tuft_target = int(round(float(tuft_target) * 1.45))
		tuft_radius = 660.0 if high_detail else (600.0 if detail_lvl > 0 else 540.0)
	var tuft_base := Color(0.15, 0.20, 0.08)
	var tuft_tip := Color(0.36, 0.42, 0.18)
	match map_name:
		"steppe":
			tuft_base = Color(0.30, 0.27, 0.13)
			tuft_tip = Color(0.60, 0.52, 0.25)
		"industrial":
			tuft_base = Color(0.20, 0.22, 0.10)
			tuft_tip = Color(0.44, 0.42, 0.20)
		"wetlands":
			tuft_base = Color(0.12, 0.17, 0.07)
			tuft_tip = Color(0.30, 0.38, 0.15)
	var tuft_mesh: ArrayMesh = VEGETATION.tuft_mesh()
	if tuft_mesh == null:
		tuft_mesh = FOLIAGE.create_grass_mesh(4)
	var tuft_mat := ShaderMaterial.new()
	tuft_mat.shader = GRASS_SHADER
	tuft_mat.set_shader_parameter("grass_base_color",
			Vector3(tuft_base.r, tuft_base.g, tuft_base.b))
	tuft_mat.set_shader_parameter("grass_tip_color",
			Vector3(tuft_tip.r, tuft_tip.g, tuft_tip.b))
	tuft_mat.set_shader_parameter("wind_strength", 0.18)
	var tuft_xf: Array = []
	var tuft_col: Array = []
	var wl_tuft := wl + (0.40 if map_name == "wetlands" else 0.15)
	var straw_prob := 0.34 if map_name == "steppe" else 0.22
	var add_tuft := func(tx: float, tz: float, max_rf: float) -> void:
		if absf(tx) > tuft_radius or absf(tz) > tuft_radius:
			return
		if is_grass_forbidden(map_name, tx, tz, max_rf):
			return
		var ty := mesh_surface_height(map_name, tx, tz)
		if ty < wl_tuft:
			return
		var ts := rng.randf_range(0.85, 1.95)
		tuft_xf.append(Transform3D(
				Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
						Vector3(ts, rng.randf_range(0.90, 1.65), ts)),
				Vector3(tx, ty, tz)))
		var is_straw := rng.randf() < straw_prob
		var c_var := rng.randf_range(0.88, 1.12)
		tuft_col.append(Color(c_var * 1.12, c_var * 0.98, c_var * 0.74) if is_straw
				else Color(c_var * 0.92, c_var, c_var * 0.88))

	if mobile:
		var verge_target := int(tuft_target * 0.20)
		var roads := _road_points(map_name)
		if not roads.is_empty():
			var verge_tries := verge_target * 5
			while tuft_xf.size() < verge_target and verge_tries > 0:
				verge_tries -= 1
				var pl: PackedVector2Array = roads[rng.randi() % roads.size()]
				if pl.size() < 2:
					continue
				var si := rng.randi() % (pl.size() - 1)
				var seg_a := pl[si]
				var seg_b := pl[si + 1]
				var pt := seg_a.lerp(seg_b, rng.randf())
				var seg_dir := (seg_b - seg_a).normalized()
				var side_n := Vector2(-seg_dir.y, seg_dir.x)
				var side := -1.0 if rng.randf() < 0.5 else 1.0
				var vp := pt + side_n * (side * rng.randf_range(15.5, 22.0))
				add_tuft.call(vp.x, vp.y, 0.06)
		tries = tuft_target * 4
		while tuft_xf.size() < tuft_target and tries > 0:
			tries -= 1
			add_tuft.call(rng.randf_range(-tuft_radius, tuft_radius),
					rng.randf_range(-tuft_radius, tuft_radius), 0.06)
	else:
		# Desktop keeps field scatter strictly outside roads, concrete and buildings.
		tries = tuft_target * 4
		while tuft_xf.size() < tuft_target and tries > 0:
			tries -= 1
			var x := rng.randf_range(-tuft_radius, tuft_radius)
			var z := rng.randf_range(-tuft_radius, tuft_radius)
			if is_grass_forbidden(map_name, x, z, 0.06):
				continue
			var y := mesh_surface_height(map_name, x, z)
			if y < wl + 0.15:
				continue
			var s := rng.randf_range(0.8, 1.9)
			tuft_xf.append(Transform3D(
					Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
							Vector3(s, rng.randf_range(0.9, 1.6), s)),
					Vector3(x, y, z)))
	var tuft_node := _multimesh(root, "FieldTufts", tuft_mesh, tuft_mat,
			tuft_xf, false, tuft_col if mobile else [])
	if tuft_node != null:
		tuft_node.visibility_range_end = tuft_radius + 20.0
		tuft_node.visibility_range_end_margin = 20.0
		tuft_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	print("[GroundDetail] lvl=", q_lvl, " rocks=", rock_xf.size(),
			" flowers=", flower_xf.size(), " scrub=", bush_xf.size(),
			" tufts=", tuft_xf.size(), " radii=", rock_radius, "/",
			flower_radius, "/", bush_radius, "/", tuft_radius)


## Small-scale war debris across the whole map: broken concrete, splintered
## planks and bent rebar.  Three MultiMeshes (one draw call each) and no
## collision - it is ground clutter that sells scale without costing physics.
static func _build_debris(root: Node3D, map_name: String) -> void:
	if OS.has_environment("QA_NO_PROPS"):
		return
	var q_lvl := QualityManager.get_active_level()
	var per_site := 8 if q_lvl == QualityManager.Level.HIGH else \
			(5 if q_lvl == QualityManager.Level.MEDIUM else 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 5150
	var wl := water_level(map_name)
	var centers: Array = []
	match map_name:
		"industrial":
			centers = [Vector2(48, 76), Vector2(-115, -36), Vector2(-28, -116),
					Vector2(60, -80), Vector2(138, 82), Vector2(24, 146),
					Vector2(-148, 18), Vector2(116, -30)]
		"village":
			centers = [Vector2(20, -68), Vector2(-142, 84), Vector2(-108, 144),
					Vector2(66, 70), Vector2(104, 46), Vector2(138, 70),
					Vector2(-60, 136), Vector2(-132, -132)]
		"wetlands":
			centers = [Vector2(10, 54), Vector2(30, 36), Vector2(0, -90),
					Vector2(-60, 142), Vector2(-148, 20), Vector2(146, 15),
					Vector2(116, -90), Vector2(-118, -38)]
		_:
			centers = [Vector2(36, 128), Vector2(-136, -104), Vector2(-58, -28),
					Vector2(88, -96), Vector2(148, -52), Vector2(-142, -18),
					Vector2(-128, 114), Vector2(40, -90)]
	for i in range(4):
		centers.append(Vector2(rng.randf_range(-152.0, 152.0),
				rng.randf_range(-152.0, 152.0)))

	var chunk_xf: Array = []
	var chunk_col: Array = []
	var plank_xf: Array = []
	var plank_col: Array = []
	var rebar_xf: Array = []
	for c in centers:
		var cp: Vector2 = c
		for i in range(per_site):
			var a := rng.randf_range(0.0, TAU)
			var r := sqrt(rng.randf()) * 9.0
			var p := cp + Vector2(cos(a) * r, sin(a) * r)
			var y := _height(map_name, p.x, p.y)
			if y < wl + 0.05:
				continue
			var roll := rng.randf()
			if roll < 0.62:
				var s := Vector3(rng.randf_range(0.15, 0.65),
						rng.randf_range(0.06, 0.24), rng.randf_range(0.15, 0.55))
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(s)
				chunk_xf.append(Transform3D(b, Vector3(p.x, y + s.y * 0.5, p.y)))
				var g := rng.randf_range(0.42, 0.66)
				chunk_col.append(Color(g * 1.03, g, g * 0.94))
			elif roll < 0.86:
				var s := Vector3(rng.randf_range(1.4, 3.2),
						rng.randf_range(0.05, 0.11), rng.randf_range(0.12, 0.28))
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(s)
				plank_xf.append(Transform3D(b, Vector3(p.x, y + 0.08, p.y)))
				var w := rng.randf_range(0.34, 0.54)
				plank_col.append(Color(w * 1.05, w * 0.92, w * 0.80))
			else:
				var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) \
						* Basis(Vector3.RIGHT, PI * 0.5) \
						* Basis().scaled(Vector3(0.025, rng.randf_range(1.0, 3.0), 0.025))
				rebar_xf.append(Transform3D(b, Vector3(p.x, y + 0.05, p.y)))

	var chunk_mesh := BoxMesh.new()
	chunk_mesh.size = Vector3.ONE
	var chunk_mat: StandardMaterial3D = (_pbr("concrete", Color(0.92, 0.92, 0.90), 0.55) as StandardMaterial3D).duplicate() as StandardMaterial3D
	chunk_mat.vertex_color_use_as_albedo = true
	_multimesh(root, "RubbleChunks", chunk_mesh, chunk_mat, chunk_xf, false, chunk_col)

	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3.ONE
	var plank_mat: StandardMaterial3D = (_pbr("wood", Color(0.82, 0.72, 0.58), 0.50) as StandardMaterial3D).duplicate() as StandardMaterial3D
	plank_mat.vertex_color_use_as_albedo = true
	_multimesh(root, "BrokenPlanks", plank_mesh, plank_mat, plank_xf, false, plank_col)

	var rebar_mesh := CylinderMesh.new()
	rebar_mesh.top_radius = 1.0
	rebar_mesh.bottom_radius = 1.0
	rebar_mesh.height = 1.0
	rebar_mesh.radial_segments = 6
	rebar_mesh.rings = 1
	_multimesh(root, "Rebar", rebar_mesh, _mat(Color(0.32, 0.19, 0.12), 0.7, 0.2),
			rebar_xf, false)


## Blender-authored set dressing: 20 prop types scattered per map, one
## MultiMesh per type (20 draw calls) and a single concave collider built from
## their approximate boxes.
static func _build_props(root: Node3D, map_name: String) -> void:
	if OS.has_environment("QA_NO_PROPS"):
		return
	var meshes := PROP_ASSETS.meshes()
	if meshes.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 2027
	var water := water_level(map_name)
	var q := QualityManager.get_active_level()
	var per_type := 3 if q == QualityManager.Level.HIGH else \
			(2 if q == QualityManager.Level.MEDIUM else 1)
	var is_combat := false
	var st_p := Engine.get_main_loop() as SceneTree
	if st_p != null and st_p.root != null:
		var gp := st_p.root.get_node_or_null("Global")
		if gp != null:
			is_combat = (gp.get("play_mode") == 1)
	if not is_combat:
		per_type = 1
	var boxes: Array = []
	# Thin / hollow props get exact per-instance trimesh bodies instead of a
	# solid AABB that would plug the bore and create invisible walls.
	var hollow_xfs: Array = []
	var prop_base_pbr := _pbr("hall_metal", Color.WHITE, 0.30)
	var prop_mat: StandardMaterial3D = null
	if prop_base_pbr != null:
		prop_mat = prop_base_pbr.duplicate() as StandardMaterial3D
		prop_mat.albedo_texture = null
		prop_mat.albedo_color = Color(1.06, 1.05, 1.02)
		prop_mat.uv1_triplanar = true
		prop_mat.uv1_world_triplanar = true
		prop_mat.vertex_color_use_as_albedo = true
		prop_mat.roughness = 0.84
		prop_mat.metallic = 0.12
		prop_mat.metallic_specular = 0.26
	else:
		prop_mat = StandardMaterial3D.new()
		prop_mat.vertex_color_use_as_albedo = true
		prop_mat.roughness = 0.86
		prop_mat.metallic = 0.10
		prop_mat.metallic_specular = 0.25
	var prop_names: Array = meshes.keys()
	if q == QualityManager.Level.LOW and prop_names.size() > 10:
		prop_names = prop_names.slice(0, 10)
	var prop_half := 325.0 if map_name == "promzona_plavni" else 155.0
	for prop_name in prop_names:
		var mesh: Mesh = meshes[prop_name]
		var xfs: Array = []
		var half: Vector3 = PROP_ASSETS.half_extents(prop_name)
		var tries := 0
		while xfs.size() < per_type and tries < 120:
			tries += 1
			var x := rng.randf_range(-prop_half, prop_half)
			var z := rng.randf_range(-prop_half, prop_half)
			if _road_factor(map_name, x, z) >= 0.25:
				continue
			if _tutorial_clear_zone(x, z):
				continue
			if _hall_clear_zone(map_name, x, z) or _structure_clear_zone(map_name, x, z):
				continue
			var h := _height(map_name, x, z)
			if h < water + 0.9:
				continue
			var spawn_pad := Vector2(0.0, 275.0) if map_name == "promzona_plavni" \
					else Vector2(0.0, 220.0)
			if Vector2(x, z).distance_to(spawn_pad) < 22.0:
				continue
			var hx := _height(map_name, x + 2.0, z) - _height(map_name, x - 2.0, z)
			var hz := _height(map_name, x, z + 2.0) - _height(map_name, x, z - 2.0)
			if absf(hx) + absf(hz) > 2.4:
				continue
			var s := rng.randf_range(0.85, 1.15)
			var yaw := rng.randf_range(0.0, TAU)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)),
					Vector3(x, h, z))
			xfs.append(xf)
			if prop_name == "prop_pipe":
				hollow_xfs.append({"xf": xf, "mesh": mesh})
				continue
			var box_size := Vector3(half.x * 2.0 * s, half.y * 2.0 * s,
					half.z * 2.0 * s)
			if prop_name == "prop_antenna":
				# A mast is ~0.5 m wide, not the 1.1 m generic envelope.
				box_size = Vector3(0.45, half.y * 2.0 * s, 0.45)
			boxes.append({
				"pos": Vector3(x, h + half.y * s, z),
				"size": box_size,
				"yaw": yaw,
			})
		if xfs.is_empty():
			continue
		var node := _multimesh(root, "Prop_" + prop_name, mesh, prop_mat, xfs, false)
		if node != null:
			node.visibility_range_end = 600.0
			node.visibility_range_end_margin = 60.0
	if boxes.is_empty() and hollow_xfs.is_empty():
		return
	# Hollow pipe props: one exact trimesh body per instance.  The bore stays
	# genuinely pass-through and the mesh's own scale/yaw are reused verbatim.
	if not hollow_xfs.is_empty():
		var first_item: Dictionary = hollow_xfs[0]
		var pipe_mesh := first_item["mesh"] as Mesh
		var tri_shape := pipe_mesh.create_trimesh_shape() if pipe_mesh != null else null
		if tri_shape != null:
			tri_shape.backface_collision = true
			for item in hollow_xfs:
				var item_data: Dictionary = item
				var pipe_body := StaticBody3D.new()
				pipe_body.name = "PropPipeCollision"
				pipe_body.collision_layer = 1
				pipe_body.collision_mask = 1
				pipe_body.transform = item_data["xf"]
				var pipe_col := CollisionShape3D.new()
				pipe_col.shape = tri_shape
				pipe_body.add_child(pipe_col)
				root.add_child(pipe_body)
	if boxes.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "PropCollision"
	body.collision_layer = 1
	body.collision_mask = 1
	var unit := BoxShape3D.new()
	unit.size = Vector3.ONE
	for b in boxes:
		var data: Dictionary = b
		var col := CollisionShape3D.new()
		col.shape = unit
		col.position = data["pos"]
		col.scale = data["size"]
		col.rotation.y = float(data.get("yaw", 0.0))
		body.add_child(col)
	root.add_child(body)


static func _build_far_impostors(root: Node3D, map_name: String) -> void:
	# The dark octahedral impostors read as floating shards on the horizon.
	# Detailed Blender trees already cover the playable field; keep the horizon
	# clean instead of adding geometric blobs.
	return
	@warning_ignore("unreachable_code")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_name) + 907
	var mesh := _octahedron_mesh()
	var mat := _mat(Color(0.16, 0.23, 0.12), 1.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var transforms: Array = []
	for i in range(1500):
		# Annulus from 400 m to 2500 m, weighted towards the near band.
		var angle := rng.randf_range(0.0, TAU)
		var radius := 400.0 + pow(rng.randf(), 1.6) * 2100.0
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var h := _height(map_name, clampf(x, -512.0, 512.0), clampf(z, -512.0, 512.0))
		# Outside the playable terrain, keep the horizon line believable.
		if absf(x) > 500.0 or absf(z) > 500.0:
			h = 0.0 + _fbm(x * 0.002, z * 0.002, 2) * 9.0
		# Small, hazy silhouettes: the old 30-60 m octahedra read as dark
		# shards floating over the midground once the camera looked south.
		var s := rng.randf_range(3.5, 6.5)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(
				Vector3(s, s * rng.randf_range(1.2, 1.9), s))
		transforms.append(Transform3D(basis, Vector3(x, h + s * 0.9, z)))
	var mmi := _multimesh(root, "FarTreeLine", mesh, mat, transforms, false)
	if mmi != null:
		mmi.visibility_range_begin = 650.0
		mmi.visibility_range_begin_margin = 40.0
		mmi.visibility_range_end = 2500.0
		mmi.visibility_range_end_margin = 200.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _octahedron_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1),
	])
	var indices := PackedInt32Array([
		0, 2, 4, 0, 4, 3, 0, 3, 5, 0, 5, 2,
		1, 4, 2, 1, 3, 4, 1, 5, 3, 1, 2, 5,
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ===========================================================================
#  Small helpers
# ===========================================================================
static func _tree_crown_tint(rng: RandomNumberGenerator, map_name: String) -> Color:
	var val := rng.randf_range(0.84, 1.14)
	var warm := rng.randf_range(0.0, 1.0)
	var r := val * (0.94 + warm * 0.22)
	var g := val * (0.97 + (1.0 - absf(warm - 0.5)) * 0.08)
	var b := val * (0.88 - warm * 0.12)
	if map_name == "steppe":
		r *= 1.08
		b *= 0.92
	elif map_name == "wetlands":
		g *= 1.06
		b *= 1.04
	return Color(clampf(r, 0.72, 1.24), clampf(g, 0.76, 1.22),
			clampf(b, 0.68, 1.12), warm)


static func _multimesh(root: Node3D, node_name: String, mesh: Mesh, mat: Material,
		transforms: Array, shadows: bool, colors: Array = [],
		custom_data: Array = []) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not custom_data.is_empty()
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors and i < colors.size():
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data and i < custom_data.size():
			mm.set_instance_custom_data(i, custom_data[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.set_meta("qa_instance_transforms", transforms)
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	return mmi


static func _add_box(root: Node3D, pos: Vector3, size: Vector3, mat: Material,
		yaw: float = 0.0, collide: bool = true) -> Node3D:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_meta("batch_box", size)
	if not collide:
		mi.position = pos
		mi.rotation.y = yaw
		root.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	return body


static func _add_ring(root: Node3D, pos: Vector3, radius: float, tube: float,
		mat: Material) -> MeshInstance3D:
	# A torus leaves the tower bore open; a CylinderMesh would cap it and block
	# the dive opening that the player specifically requested.
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(radius - tube, 0.05)
	torus.outer_radius = radius + tube
	torus.rings = 24
	torus.ring_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return mi


static func _add_cylinder(root: Node3D, pos: Vector3, radius: float, height: float,
		mat: Material, yaw: float = 0.0, collide: bool = true) -> Node3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_meta("batch_cyl", Vector3(radius, height, radius))
	if not collide:
		mi.position = pos
		mi.rotation.y = yaw
		root.add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)
	return body


static func _add_prism(root: Node3D, pos: Vector3, size: Vector3, mat: Material,
		yaw: float = 0.0) -> void:
	var prism := PrismMesh.new()
	prism.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = prism
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_meta("batch_prism", size)
	root.add_child(mi)
	# Roofs used to be pure decoration: the drone flew straight through them.
	# A prism is convex, so its own convex hull is an exact collider.  The old
	# box shape matched the full bounds and left invisible wedges of collision
	# over the eaves, which stopped drones well above the visible roof.
	if OS.has_environment("QA_NO_ROOF_COLLISION"):
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	var col := CollisionShape3D.new()
	col.shape = prism.create_convex_shape()
	body.add_child(col)
	root.add_child(body)


## Hollow house shell with real door and window openings.  Every facade is
## split around the openings, so a small FPV drone can fly in through a window
## or the front door; the old box shell advertised windows but its collision
## was a solid block.
static func _add_house_shell(root: Node3D, p: Vector2, y: float, w: float,
		d: float, h: float, yaw: float, mat: Material) -> void:
	var t := 0.35
	var win_w := 2.4
	var win_bottom := 0.85
	var win_top := minf(h - 0.45, 2.75)
	if win_top <= win_bottom + 0.35:
		_add_box(root, Vector3(p.x, y + h * 0.5, p.y), Vector3(w, h, d), mat, yaw, true)
		return
	var base := Vector3(p.x, y, p.y)
	var basis := Basis(Vector3.UP, yaw)
	var win_h := win_top - win_bottom
	var off := maxf(minf(w * 0.30, w * 0.5 - win_w * 0.5 - 0.20), 0.20)
	# Front long facade (+Z): two windows and a real door in the middle.
	var front: Array[Rect2] = [Rect2(-win_w * 0.5, 0.0, win_w,
			minf(h - 0.30, 2.30))]
	for sx in [-1.0, 1.0]:
		front.append(Rect2(sx * off - win_w * 0.5, win_bottom, win_w, win_h))
	_add_wall_with_openings(root, base + basis * Vector3(0.0, 0.0, d * 0.5),
			yaw, w, h, t, mat, front)
	# Back long facade (-Z): three windows.
	var back: Array[Rect2] = []
	for cx in [-off, 0.0, off]:
		back.append(Rect2(cx - win_w * 0.5, win_bottom, win_w, win_h))
	_add_wall_with_openings(root, base + basis * Vector3(0.0, 0.0, -d * 0.5),
			yaw, w, h, t, mat, back)
	# Short facades (+/- X): one centred window each.
	for sx in [-1.0, 1.0]:
		var side: Array[Rect2] = [Rect2(-win_w * 0.5, win_bottom, win_w, win_h)]
		_add_wall_with_openings(root, base + basis * Vector3(sx * w * 0.5, 0.0, 0.0),
				yaw + PI * 0.5, d, h, t, mat, side)


## Generic solid-wall decomposition.  `openings` are Rect2s in wall-local
## coordinates: x is measured from the wall centre, y from its base.  The
## remaining wall is emitted as boxes on ONE StaticBody3D, so a building costs
## four bodies instead of dozens while the openings stay genuinely passable.
static func _add_wall_with_openings(root: Node3D, origin: Vector3, yaw: float,
		width: float, height: float, thickness: float, mat: Material,
		openings: Array, frame_mat: Material = null) -> void:
	var clean: Array[Rect2] = []
	for o in openings:
		var r := o as Rect2
		var x0: float = clampf(r.position.x, -width * 0.5, width * 0.5)
		var x1: float = clampf(r.position.x + r.size.x, -width * 0.5, width * 0.5)
		var y0: float = clampf(r.position.y, 0.0, height)
		var y1: float = clampf(r.position.y + r.size.y, 0.0, height)
		if x1 - x0 > 0.05 and y1 - y0 > 0.05:
			clean.append(Rect2(x0, y0, x1 - x0, y1 - y0))
	var xs: Array[float] = [-width * 0.5, width * 0.5]
	for r in clean:
		xs.append(r.position.x)
		xs.append(r.position.x + r.size.x)
	xs.sort()
	var body := StaticBody3D.new()
	body.position = origin
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 1
	root.add_child(body)
	var basis := Basis(Vector3.UP, yaw)
	for i in range(xs.size() - 1):
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		if x1 - x0 < 0.04:
			continue
		var mid := (x0 + x1) * 0.5
		var bands: Array[Vector2] = []
		for r in clean:
			if mid <= r.position.x + 0.001 or mid >= r.position.x + r.size.x - 0.001:
				continue
			bands.append(Vector2(r.position.y, r.position.y + r.size.y))
		bands.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var y := 0.0
		for band in bands:
			if band.x > y + 0.02:
				_add_wall_box(body, Vector3(mid, (y + band.x) * 0.5, 0.0),
						Vector3(x1 - x0, band.x - y, thickness), mat)
			y = maxf(y, band.y)
		if height > y + 0.02:
			_add_wall_box(body, Vector3(mid, (y + height) * 0.5, 0.0),
					Vector3(x1 - x0, height - y, thickness), mat)
	if frame_mat == null:
		return
	for r in clean:
		_add_opening_frame(root, origin, basis, yaw, r, thickness, frame_mat)


static func _add_wall_box(body: StaticBody3D, center: Vector3, size: Vector3,
		mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.position = center
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.set_meta("batch_box", size)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	body.add_child(cs)


static func _add_opening_frame(root: Node3D, origin: Vector3, basis: Basis,
		yaw: float, r: Rect2, thickness: float, mat: Material) -> void:
	var depth := thickness + 0.10
	var edge := 0.10
	var cx := r.position.x + r.size.x * 0.5
	var top := r.position.y + r.size.y
	_add_box(root, origin + basis * Vector3(cx, top + edge * 0.5, 0.0),
			Vector3(r.size.x + edge * 2.0, edge, depth), mat, yaw, true)
	if r.position.y > 0.15:
		_add_box(root, origin + basis * Vector3(cx, r.position.y - edge * 0.5, 0.0),
				Vector3(r.size.x + edge * 2.0, edge, depth), mat, yaw, true)
	for sx in [-1.0, 1.0]:
		_add_box(root, origin + basis * Vector3(
				cx + sx * (r.size.x * 0.5 + edge * 0.5),
				r.position.y + r.size.y * 0.5, 0.0),
				Vector3(edge, r.size.y, depth), mat, yaw, true)


## Merge the hundreds of individual prop boxes, cylinders and roof prisms into
## a handful of MultiMeshes: one per material and primitive type.
##
## Every building, wall, pipe and container used to be its own MeshInstance3D;
## the village alone issued ~540 draw calls.  These props are static and are
## never referenced individually after creation, so they can be rendered from a
## single MultiMesh per material.  Collision is untouched: the StaticBody3D
## nodes and their shapes stay exactly where they were.
static func _fix_untextured_white(root: Node3D) -> void:
	# Scan all visual meshes across the map.  Replace any missing, untextured,
	# or pure-white/light-grey placeholder materials with proper textured PBR
	# materials so no building or prop reads as plain white.
	var conc_alb := load("res://Assets/frontline/textures/concrete_albedo.png") as Texture2D
	var conc_nrm := load("res://Assets/frontline/textures/concrete_normal.png") as Texture2D
	var conc_rgh := load("res://Assets/frontline/textures/concrete_rough.png") as Texture2D
	var steel_alb := load("res://Assets/frontline/textures/steel_albedo.png") as Texture2D
	var steel_nrm := load("res://Assets/frontline/textures/steel_normal.png") as Texture2D
	var steel_rgh := load("res://Assets/frontline/textures/steel_rough.png") as Texture2D
	var wood_alb := load("res://Assets/frontline/textures/wood_albedo.png") as Texture2D
	var wood_nrm := load("res://Assets/frontline/textures/wood_normal.png") as Texture2D

	var cached_conc := StandardMaterial3D.new()
	cached_conc.albedo_color = Color(0.74, 0.72, 0.68)
	cached_conc.albedo_texture = conc_alb
	cached_conc.normal_enabled = true
	cached_conc.normal_texture = conc_nrm
	cached_conc.roughness_texture = conc_rgh
	cached_conc.roughness = 0.90
	cached_conc.metallic = 0.0
	cached_conc.metallic_specular = 0.22
	cached_conc.uv1_triplanar = true
	cached_conc.uv1_world_triplanar = true
	cached_conc.uv1_scale = Vector3(0.22, 0.22, 0.22)
	cached_conc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var cached_steel := StandardMaterial3D.new()
	cached_steel.albedo_color = Color(0.42, 0.44, 0.46)
	cached_steel.albedo_texture = steel_alb
	cached_steel.normal_enabled = true
	cached_steel.normal_texture = steel_nrm
	cached_steel.roughness_texture = steel_rgh
	cached_steel.roughness = 0.78
	cached_steel.metallic = 0.12
	cached_steel.metallic_specular = 0.28
	cached_steel.uv1_triplanar = true
	cached_steel.uv1_world_triplanar = true
	cached_steel.uv1_scale = Vector3(0.25, 0.25, 0.25)
	cached_steel.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var cached_wood := StandardMaterial3D.new()
	cached_wood.albedo_color = Color(0.55, 0.46, 0.35)
	cached_wood.albedo_texture = wood_alb
	cached_wood.normal_enabled = true
	cached_wood.normal_texture = wood_nrm
	cached_wood.roughness = 0.86
	cached_wood.metallic = 0.0
	cached_wood.metallic_specular = 0.22
	cached_wood.uv1_triplanar = true
	cached_wood.uv1_world_triplanar = true
	cached_wood.uv1_scale = Vector3(0.30, 0.30, 0.30)
	cached_wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or _is_batch_excluded(mi):
			continue
		var n_low := (String(mi.name) + " " + String(mi.get_parent().name)).to_lower()
		# Skip natural terrain/foliage/sky/water elements
		if n_low.contains("grass") or n_low.contains("leaf") or n_low.contains("pine") \
				or n_low.contains("water") or n_low.contains("horizon") or n_low.contains("sky") \
				or n_low.contains("decal") or n_low.contains("cloud") or n_low.contains("mist"):
			continue

		for s in range(mi.mesh.get_surface_count()):
			var m: Material = mi.get_surface_override_material(s)
			if m == null:
				m = mi.mesh.surface_get_material(s)

			var needs_fix := false
			if m == null:
				needs_fix = true
			elif m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled:
					continue
				if sm.albedo_texture == null:
					var c := sm.albedo_color
					var bright := (c.r + c.g + c.b) / 3.0
					var rname := sm.resource_name.to_lower()
					if bright > 0.65 or c.r > 0.75 or rname.contains("white") \
							or rname.contains("default") or rname.contains("material"):
						needs_fix = true

			if needs_fix:
				var target_mat := cached_conc
				if n_low.contains("steel") or n_low.contains("metal") or n_low.contains("iron") \
						or n_low.contains("roof") or n_low.contains("pipe") or n_low.contains("rail") \
						or n_low.contains("tank") or n_low.contains("crane"):
					target_mat = cached_steel
				elif n_low.contains("wood") or n_low.contains("timber") or n_low.contains("fence") \
						or n_low.contains("hay") or n_low.contains("log") or n_low.contains("pallet"):
					target_mat = cached_wood
				mi.set_surface_override_material(s, target_mat)


static func _batch_static_props(root: Node3D) -> void:
	var groups := {}
	var victims: Array[Node] = []
	_collect_batchable(root, root, groups, victims)
	if victims.is_empty():
		return
	for node in victims:
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.queue_free()

	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var unit_cyl := CylinderMesh.new()
	unit_cyl.top_radius = 1.0
	unit_cyl.bottom_radius = 1.0
	unit_cyl.height = 1.0
	unit_cyl.radial_segments = 10
	var unit_prism := PrismMesh.new()
	unit_prism.size = Vector3.ONE
	var meshes := {"box": unit_box, "cyl": unit_cyl, "prism": unit_prism}

	var index := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var xforms: Array = g["xforms"]
		if xforms.is_empty():
			continue
		var use_color := bool(g.get("use_color", false))
		var out_mat: Material = g["mat"]
		if use_color:
			# Many props share one texture/roughness but differ only by a flat
			# albedo tint.  Bake the tint into the instance colour so all of
			# them fit in one MultiMesh instead of one material batch each.
			var tinted := (out_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			tinted.albedo_color = Color.WHITE
			tinted.vertex_color_use_as_albedo = true
			out_mat = tinted
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[g["kind"]]
		mm.use_colors = use_color
		mm.instance_count = xforms.size()
		var colors: Array = g.get("colors", [])
		for j in range(xforms.size()):
			mm.set_instance_transform(j, xforms[j])
			if use_color and j < colors.size():
				mm.set_instance_color(j, colors[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "BatchedProps%d" % index
		mmi.multimesh = mm
		var attached_indices: Array = g.get("attached_indices", [])
		mmi.set_meta("qa_instance_transforms", xforms)
		if not attached_indices.is_empty():
			mmi.set_meta("qa_attached_subpart_indices", attached_indices)
		mmi.material_override = out_mat
		mmi.cast_shadow = int(g.get("shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
		root.add_child(mmi)
		index += 1
	print("[FrontlineTerrain] batched ", victims.size(), " props into ",
			index, " draw calls")


## Merge the leftover single-surface decoration created directly under the
## terrain root.  These are opaque StandardMaterial3D meshes (pipes, yard
## clutter, rail parts, puddles, wire meshes) that used to cost one draw call
## each.  They are grouped by material, shadow mode and a 128 m spatial cell,
## so frustum culling still drops whole cells while the visible set needs only
## a handful of draws.  Animated, transparent, multi-surface and collision-only
## meshes are deliberately left alone.
## Fast SurfaceTool batcher for authored static scenes (the city block, course
## gates and track furniture).  Unlike the per-vertex merge above, this copies
## every surface through SurfaceTool.append_from, which stays in C++ and turns a
## multi-minute city rebuild into a fraction of a second.  All surfaces that
## share a StandardMaterial3D, shadow mode and vertex format are combined.
## Last-chance material pass for large flat-coloured buildings/roofs that the
## source kit shipped without an albedo map.  Small props and everything that
## already has a texture are left untouched.
static func _texture_flat_large_meshes(root: Node3D) -> void:
	var albedo := load("res://Assets/handcrafted/textures/concrete_albedo.png") as Texture2D
	var normal := load("res://Assets/handcrafted/textures/concrete_normal.png") as Texture2D
	var rough := load("res://Assets/handcrafted/textures/concrete_rough.png") as Texture2D
	var steel_albedo := load("res://Assets/frontline/factory_hall_steel_albedo.png") as Texture2D
	var steel_normal := load("res://Assets/frontline/factory_hall_steel_normal.png") as Texture2D
	var steel_rough := load("res://Assets/frontline/factory_hall_steel_rough.png") as Texture2D
	if albedo == null:
		return
	var seen := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or _is_batch_excluded(mi):
			continue
		var nm := String(mi.name).to_lower()
		if nm.contains("horizon") or nm.contains("mountain") or nm.contains("terrain") \
				or nm.contains("water") or nm.contains("sky") or nm.contains("tree") \
				or nm.contains("leaf") or nm.contains("grass") or nm.contains("crop") \
				or nm.contains("field") or nm.contains("road") or nm.contains("decal"):
			continue
		# The authored industrial yard ships its shipping containers as flat
		# coloured boxes named cont0..cont8.  They are only ~6 m long, so the
		# large-mesh pass used to skip them and they read as plastic blocks.
		var is_container := nm.begins_with("cont") and steel_albedo != null
		var box: AABB = _local_transform_to_root(mi, root) * mi.get_aabb()
		if not is_container and maxf(box.size.x, maxf(box.size.y, box.size.z)) < 8.0:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat == null:
				mat = mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or mat.albedo_texture != null:
				continue
			if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.emission_enabled:
				continue
			var id := mat.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			if is_container:
				mat.albedo_texture = steel_albedo
				mat.normal_texture = steel_normal
				mat.roughness_texture = steel_rough
				mat.uv1_triplanar = true
				mat.uv1_world_triplanar = true
				mat.uv1_scale = Vector3(0.30, 0.30, 0.30)
				mat.roughness = 0.78
				mat.metallic = 0.12
				mat.metallic_specular = 0.28
				continue
			mat.albedo_texture = albedo
			mat.normal_texture = normal
			mat.roughness_texture = rough
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3(0.16, 0.16, 0.16)
			mat.albedo_color = mat.albedo_color.lerp(Color(0.72, 0.68, 0.60), 0.7)
## alive when batch_static_fast frees the visual meshes, and render the shells
## two-sided so the Boolean-cut openings are visible from inside.
static func prepare_city(city: Node3D) -> void:
	var moved := 0
	for child in city.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat == null:
				mat = mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null:
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				# The compact fpv_city kit ships with a golden baked facade that
				# reads as a desert town when scaled up.  Keep the white-city
				# language of the original City map: flat light concrete.
				var tex_path := ""
				if mat.albedo_texture != null:
					tex_path = mat.albedo_texture.resource_path.to_lower()
				# Some kit surfaces (roof caps, door reveals, the far block) ship
				# with no albedo map at all.  Every building mesh gets the same
				# concrete set so no roof reads as a flat white slab.
				var is_building := String(mi.name).begins_with("Bld")
				if mat.resource_name.to_lower().contains("build") \
						or tex_path.contains("build") \
						or (is_building and mat.albedo_texture == null):
					var albedo := load("res://Assets/handcrafted/textures/concrete_albedo.png") as Texture2D
					var normal := load("res://Assets/handcrafted/textures/concrete_normal.png") as Texture2D
					var rough := load("res://Assets/handcrafted/textures/concrete_rough.png") as Texture2D
					mat.albedo_texture = albedo
					mat.normal_texture = normal
					mat.roughness_texture = rough
					mat.uv1_triplanar = true
					mat.uv1_world_triplanar = true
					mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
					mat.albedo_color = Color(0.80, 0.81, 0.83)
					mat.roughness = 0.9
					mat.metallic = 0.0
				# The kit also ships large flat lawn slabs and roof/deck caps with
				# no albedo map.  Texture the green slabs as grass and the neutral
				# ones as concrete; coloured glass/metal details are left alone.
				var span := maxf(mi.get_aabb().size.x, maxf(mi.get_aabb().size.y,
						mi.get_aabb().size.z))
				var col := mat.albedo_color
				var is_green := col.g > col.r * 1.25 and col.g > col.b * 1.15 \
						and col.g > 0.10
				if mat.albedo_texture == null and (is_green or span > 8.0):
					var neutral := maxf(col.r, maxf(col.g, col.b)) - \
							minf(col.r, minf(col.g, col.b)) < 0.13
					if is_green:
						var ga := load("res://Assets/textures/terrain/grass_albedo.png") as Texture2D
						var gn := load("res://Assets/textures/terrain/grass_normal.png") as Texture2D
						var gr := load("res://Assets/textures/terrain/grass_rough.png") as Texture2D
						if ga != null:
							mat.albedo_texture = ga
							mat.normal_texture = gn
							mat.roughness_texture = gr
							mat.uv1_triplanar = true
							mat.uv1_world_triplanar = true
							mat.uv1_scale = Vector3(0.09, 0.09, 0.09)
							mat.albedo_color = col.lerp(Color(0.42, 0.52, 0.32), 0.35)
							mat.roughness = 0.95
					elif neutral:
						var ca := load("res://Assets/handcrafted/textures/concrete_albedo.png") as Texture2D
						var cn := load("res://Assets/handcrafted/textures/concrete_normal.png") as Texture2D
						var cr := load("res://Assets/handcrafted/textures/concrete_rough.png") as Texture2D
						if ca != null:
							mat.albedo_texture = ca
							mat.normal_texture = cn
							mat.roughness_texture = cr
							mat.uv1_triplanar = true
							mat.uv1_world_triplanar = true
							mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
							mat.albedo_color = col.lerp(Color(0.76, 0.76, 0.77), 0.5)
							mat.roughness = 0.9
		# city_environment built one trimesh/box body per mesh; reparent it to
		# the city root (keeping its world transform) before the visual merge.
		var col := mi.get_node_or_null("__city_collision") as Node3D
		if col != null:
			_reparent_keep_local_to(col, city)
			moved += 1
	print("[CityPrep] collision moved=", moved)


static func _is_batch_excluded(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.has_meta("no_batch") or cur is AnimatableBody3D:
			return true
		var n := str(cur.name)
		if n.begins_with("MobileGroundPatch") or n.begins_with("SmokePlume") \
				or n.begins_with("ContactShadow") or n == "MobilePropPack" \
				or n.begins_with("Moving") or n.begins_with("Rotating") \
				or n in ["SlewingJib", "GantryCarrier", "CrabTrolley", "HoistRig",
						"TowerTrolley", "TowerHoist", "RotorMount",
						"RadarBaseBody", "WindmillTowerBody"]:
			return true
		cur = cur.get_parent()
	return false


static func batch_static_fast(root: Node3D) -> void:
	var groups := {}
	var victims: Array[Node] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible or _is_batch_excluded(mi):
			continue
		if not mi.skeleton.is_empty():
			continue
		if mi.mesh is ImmediateMesh:
			continue
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
			continue
		var xf := _local_transform_to_root(mi, root)
		var appended := false
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var sm := mat as StandardMaterial3D
			if sm == null or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays == null or arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var flags := "%d%d%d" % [
				1 if arrays[Mesh.ARRAY_TEX_UV] != null else 0,
				1 if arrays[Mesh.ARRAY_COLOR] != null else 0,
				1 if arrays[Mesh.ARRAY_TANGENT] != null else 0]
			var key := "%s|%d|%.1f|%s" % [_material_key(sm), mi.cast_shadow,
					mi.visibility_range_end, flags]
			if not groups.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[key] = {"mat": sm, "shadow": mi.cast_shadow,
						"end": mi.visibility_range_end, "st": st, "n": 0}
			var st: SurfaceTool = groups[key]["st"]
			st.append_from(mi.mesh, s, xf)
			groups[key]["n"] = int(groups[key]["n"]) + 1
			appended = true
		if appended:
			victims.append(mi)
	var batches := 0
	for key in groups:
		var g: Dictionary = groups[key]
		if int(g["n"]) == 0:
			continue
		var st: SurfaceTool = g["st"]
		var mesh := st.commit()
		if mesh == null:
			continue
		mesh.surface_set_material(0, g["mat"])
		var node := MeshInstance3D.new()
		node.name = "FastBatch%d" % batches
		node.mesh = mesh
		node.cast_shadow = int(g["shadow"])
		node.visibility_range_end = float(g["end"])
		root.add_child(node)
		batches += 1
	for v in victims:
		if is_instance_valid(v):
			v.queue_free()
	print("[FrontlineTerrain] fast-merged ", victims.size(),
			" static meshes into ", batches, " draw calls")


static func _batch_static_meshes(root: Node3D, unbounded := false) -> void:
	var groups := {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		if mi.mesh is ImmediateMesh:
			continue
		if not mi.visible or mi.has_meta("batch_box") or mi.has_meta("batch_cyl") \
				or mi.has_meta("batch_prism") or _is_batch_excluded(mi):
			continue
		if mi.mesh is ArrayMesh \
				and (mi.mesh as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		if not mi.skeleton.is_empty():
			continue
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
			continue
		var xf := _local_transform_to_root(mi, root)
		var box: AABB = xf * mi.get_aabb()
		if not unbounded and maxf(box.size.x, maxf(box.size.y, box.size.z)) > 1200.0:
			continue
		var arrays := mi.mesh.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_NORMAL] == null:
			continue
		if arrays[Mesh.ARRAY_TEX_UV2] != null or arrays[Mesh.ARRAY_CUSTOM0] != null:
			continue
		var mat: Material = mi.material_override
		if mat == null:
			mat = mi.mesh.surface_get_material(0)
		var sm := mat as StandardMaterial3D
		if sm == null or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var cell := Vector2i(0, 0)
		if not unbounded:
			# Coarser 512 m merge cells: the map is compact, so cell culling
			# still bounds batches cleanly without requiring scene-tree status.
			cell = Vector2i(int(floor(xf.origin.x / 307.2)),
					int(floor(xf.origin.z / 307.2)))
		var flags := "%d%d%d" % [
			1 if arrays[Mesh.ARRAY_TEX_UV] != null else 0,
			1 if arrays[Mesh.ARRAY_COLOR] != null else 0,
			1 if arrays[Mesh.ARRAY_TANGENT] != null else 0]
		var key := "%d,%d|%s|%d|%s|%s|%.1f|%.1f" % [
			cell.x, cell.y, _material_key(sm), mi.cast_shadow, flags,
			str(mi.visibility_range_begin), mi.visibility_range_end,
			mi.visibility_range_end_margin]
		var det := xf.basis.determinant()
		# A handful of authored Village decorations carry a zero scale on one
		# axis (invisible helper meshes).  Inverting that basis spams
		# "Condition det == 0" six times per load; skip them instead.
		if absf(det) < 1e-7:
			# Zero-scale helper meshes are invisible anyway, but the renderer
			# still issued a draw call for each one.
			mi.visible = false
			continue
		if not groups.has(key):
			var st_init := SurfaceTool.new()
			st_init.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = {
				"mat": sm, "shadow": mi.cast_shadow,
				"st": st_init,
				"begin": mi.visibility_range_begin,
				"end": mi.visibility_range_end,
				"margin": mi.visibility_range_end_margin,
				"fade": mi.visibility_range_fade_mode,
				"src": [],
			}
		var g: Dictionary = groups[key]
		(g["st"] as SurfaceTool).append_from(mi.mesh, 0, xf)
		(g["src"] as Array).append(mi)

	var merged := 0
	var batches := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var srcs: Array = g["src"]
		if srcs.size() < 2:
			continue
		var mesh := (g["st"] as SurfaceTool).commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, g["mat"])
		var node := MeshInstance3D.new()
		node.name = "BatchedMesh%d" % batches
		node.mesh = mesh
		node.cast_shadow = int(g["shadow"])
		node.visibility_range_begin = float(g["begin"])
		node.visibility_range_end = float(g["end"])
		node.visibility_range_end_margin = float(g["margin"])
		node.visibility_range_fade_mode = int(g["fade"])
		root.add_child(node)
		batches += 1
		for source in srcs:
			if is_instance_valid(source):
				for child in source.get_children():
					if child is StaticBody3D:
						_reparent_keep_local_to(child as Node3D, root)
				source.queue_free()
				merged += 1
	print("[FrontlineTerrain] merged ", merged, " decoration meshes into ",
			batches, " draw calls")


## Multi-surface GLB landmarks (cottages, warehouses, the factory kit) used to
## cost one draw call per surface and were skipped by the single-surface
## batcher.  This pass merges every surface by material into one mesh per
## material/cell and frees the source nodes.
static func _batch_multisurface_meshes(root: Node3D) -> void:
	var groups := {}
	var victims: Array[Node] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.mesh.get_surface_count() < 2:
			continue
		if mi.mesh is ImmediateMesh:
			continue
		if not mi.visible or mi.has_meta("batch_box") or mi.has_meta("batch_cyl") \
				or mi.has_meta("batch_prism") or _is_batch_excluded(mi):
			continue
		if not mi.skeleton.is_empty():
			continue
		if mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0:
			continue
		var xf := _local_transform_to_root(mi, root)
		var box: AABB = xf * mi.get_aabb()
		if maxf(box.size.x, maxf(box.size.y, box.size.z)) > 80.0:
			continue
		var surfaces := []
		var ok := true
		for s in range(mi.mesh.get_surface_count()):
			if mi.mesh is ArrayMesh \
					and (mi.mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				ok = false
				break
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays == null or arrays.is_empty() \
					or arrays[Mesh.ARRAY_VERTEX] == null \
					or arrays[Mesh.ARRAY_NORMAL] == null:
				ok = false
				break
			if arrays[Mesh.ARRAY_TEX_UV2] != null or arrays[Mesh.ARRAY_CUSTOM0] != null:
				ok = false
				break
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var sm := mat as StandardMaterial3D
			if sm == null or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				ok = false
				break
			surfaces.append({"arrays": arrays, "mat": sm})
		if not ok or surfaces.is_empty():
			continue
		var nb := xf.basis.inverse().transposed()
		var cell := Vector2i(int(floor(xf.origin.x / 128.0)),
				int(floor(xf.origin.z / 128.0)))
		for entry in surfaces:
			var arrays: Array = entry["arrays"]
			var sm: StandardMaterial3D = entry["mat"]
			var flags := "%d%d%d" % [
				1 if arrays[Mesh.ARRAY_TEX_UV] != null else 0,
				1 if arrays[Mesh.ARRAY_COLOR] != null else 0,
				1 if arrays[Mesh.ARRAY_TANGENT] != null else 0]
			var key := "%s|%d|%s|%s|%.1f|%.1f" % [
				_material_key(sm), mi.cast_shadow, flags,
				str(mi.visibility_range_begin), mi.visibility_range_end,
				mi.visibility_range_end_margin]
			if not groups.has(key):
				groups[key] = {
					"mat": sm, "shadow": mi.cast_shadow,
					"verts": PackedVector3Array(), "norms": PackedVector3Array(),
					"uvs": PackedVector2Array(), "colors": PackedColorArray(),
					"tangents": PackedFloat32Array(),
					"indices": PackedInt32Array(),
					"has_uv": arrays[Mesh.ARRAY_TEX_UV] != null,
					"has_color": arrays[Mesh.ARRAY_COLOR] != null,
					"has_tangent": arrays[Mesh.ARRAY_TANGENT] != null,
					"begin": mi.visibility_range_begin,
					"end": mi.visibility_range_end,
					"margin": mi.visibility_range_end_margin,
					"fade": mi.visibility_range_fade_mode,
				}
			var g: Dictionary = groups[key]
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uvs = arrays[Mesh.ARRAY_TEX_UV]
			var colors = arrays[Mesh.ARRAY_COLOR]
			var tangents = arrays[Mesh.ARRAY_TANGENT]
			var idx = arrays[Mesh.ARRAY_INDEX]
			var gv: PackedVector3Array = g["verts"]
			var gn: PackedVector3Array = g["norms"]
			var gu: PackedVector2Array = g["uvs"]
			var gc: PackedColorArray = g["colors"]
			var gt: PackedFloat32Array = g["tangents"]
			var gi: PackedInt32Array = g["indices"]
			var base := gv.size()
			for i in range(verts.size()):
				gv.append(xf * verts[i])
				gn.append((nb * norms[i]).normalized())
				if g["has_uv"]:
					gu.append(uvs[i])
				if g["has_color"]:
					gc.append(colors[i])
				if g["has_tangent"]:
					var t := Vector3(tangents[i * 4], tangents[i * 4 + 1],
							tangents[i * 4 + 2])
					t = (xf.basis * t).normalized()
					gt.append(t.x)
					gt.append(t.y)
					gt.append(t.z)
					gt.append(tangents[i * 4 + 3])
			if idx == null:
				for i in range(verts.size()):
					gi.append(base + i)
			else:
				for i in range(idx.size()):
					gi.append(base + int(idx[i]))
			g["verts"] = gv
			g["norms"] = gn
			g["uvs"] = gu
			g["colors"] = gc
			g["tangents"] = gt
			g["indices"] = gi
		victims.append(mi)
	var batches := 0
	for key in groups:
		var g: Dictionary = groups[key]
		var gv: PackedVector3Array = g["verts"]
		if gv.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["verts"]
		arrays[Mesh.ARRAY_NORMAL] = g["norms"]
		if g["has_uv"]:
			arrays[Mesh.ARRAY_TEX_UV] = g["uvs"]
		if g["has_color"]:
			arrays[Mesh.ARRAY_COLOR] = g["colors"]
		if g["has_tangent"]:
			arrays[Mesh.ARRAY_TANGENT] = g["tangents"]
		arrays[Mesh.ARRAY_INDEX] = g["indices"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, g["mat"])
		var node := MeshInstance3D.new()
		node.name = "BatchedLandmark%d" % batches
		node.mesh = mesh
		node.cast_shadow = int(g["shadow"])
		node.visibility_range_begin = float(g["begin"])
		node.visibility_range_end = float(g["end"])
		node.visibility_range_end_margin = float(g["margin"])
		node.visibility_range_fade_mode = int(g["fade"])
		root.add_child(node)
		batches += 1
	for v in victims:
		if is_instance_valid(v):
			for child in v.get_children():
				if child is StaticBody3D:
					_reparent_keep_local_to(child as Node3D, root)
			v.queue_free()
	print("[FrontlineTerrain] merged ", victims.size(),
			" multi-surface landmarks into ", batches, " draw calls")


## Composite landmark assemblies stay grouped for the floating scanner even
## when their parts are merged into a shared MultiMesh batch.
static func _is_attached_subpart(node: Node, root: Node) -> bool:
	if node == null:
		return false
	if node.has_meta("qa_attached_subpart") \
			or (node.get_parent() != null and node.get_parent().has_meta("qa_attached_subpart")):
		return true
	var tokens: PackedStringArray = [
		"herohall_", "herohalltrim", "plavnihall", "canalbridge", "pipebridge",
		"factorytower", "opentower", "tankcluster", "watertower",
		"movinggantrycrane", "rotatingtowercrane", "radarrelaystation",
		"observationwatchtower", "constructionskeletonrubik",
		"scaffoldingfreestylecube", "pipelineoverpass",
		"pipelinepowerlooparch", "shippingcontainercomplex",
	]
	var cur := node.get_parent()
	while cur != null:
		var lower := String(cur.name).to_lower()
		for token in tokens:
			if lower.contains(token):
				return true
		if cur == root:
			break
		cur = cur.get_parent()
	return false


static func _collect_batchable(node: Node, root: Node3D, groups: Dictionary,
		victims: Array[Node]) -> void:
	for child in node.get_children():
		if _is_batch_excluded(child):
			continue
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var kind := ""
			var size := Vector3.ONE
			if mi.has_meta("batch_box"):
				kind = "box"
				size = mi.get_meta("batch_box")
			elif mi.has_meta("batch_cyl"):
				kind = "cyl"
				size = mi.get_meta("batch_cyl")
			elif mi.has_meta("batch_prism"):
				kind = "prism"
				size = mi.get_meta("batch_prism")
			if kind != "":
				var attached := _is_attached_subpart(mi, root)
				var mat := mi.material_override
				# Keep shadowed and non-shadowed instances in separate batches:
				# the detail pass marks its thousands of small trims/rails as
				# no-shadow, which removes an entire shadow pass for them.
				var shadow := mi.cast_shadow
				var sm := mat as StandardMaterial3D
				var use_color := sm != null \
						and sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
						and not OS.has_environment("QA_NO_PROP_COLOR_BATCH")
				var tint := sm.albedo_color if sm != null else Color.WHITE
				var key := kind + "|" + _material_key(mat, not use_color) \
						+ "|" + str(shadow)
				if not groups.has(key):
					groups[key] = {"kind": kind, "mat": mat, "xforms": [],
							"colors": [], "shadow": shadow,
							"use_color": use_color, "attached_indices": []}
				var xf := _local_transform_to_root(mi, root)
				xf.basis = xf.basis * Basis.from_scale(size)
				(groups[key]["xforms"] as Array).append(xf)
				var idx := (groups[key]["xforms"] as Array).size() - 1
				if attached:
					(groups[key]["attached_indices"] as Array).append(idx)
				if use_color:
					(groups[key]["colors"] as Array).append(tint)
				victims.append(mi)
				continue
		_collect_batchable(child, root, groups, victims)


static func _material_key(mat: Material, include_color := true) -> String:
	var sm := mat as StandardMaterial3D
	if sm == null:
		return str(mat.get_instance_id())
	var key := "%.3f|%.3f|%.2f|%s|%d|%d|%d|%s" % [
		sm.roughness, sm.metallic, sm.metallic_specular,
		sm.emission.to_html(), int(sm.emission_enabled),
		int(sm.transparency), int(sm.cull_mode),
		str(sm.albedo_texture.get_rid()) if sm.albedo_texture else ""]
	if include_color:
		key = sm.albedo_color.to_html() + "|" + key
	return key


static func _add_smoke_plumes(root: Node3D, map_name: String, _base_y: float) -> void:
	var tex := _soft_smoke_texture()
	var layer_count := 8
	var smoke_mats: Array[StandardMaterial3D] = []
	var smoke_quads: Array[QuadMesh] = []
	for i in range(layer_count):
		var frac := float(i) / float(layer_count - 1)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.22, 0.23, 0.26, 0.22).lerp(
				Color(0.58, 0.60, 0.64, 0.04), frac)
		sm.albedo_texture = tex
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.disable_receive_shadows = true
		smoke_mats.append(sm)
		var qm := QuadMesh.new()
		var w := lerpf(8.5, 25.0, frac)
		qm.size = Vector2(w, w * 1.05)
		smoke_quads.append(qm)

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.85, 0.40, 0.14, 0.14)
	ember_mat.albedo_texture = tex
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	ember_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ember_mat.disable_receive_shadows = true
	var ember_quad := QuadMesh.new()
	ember_quad.size = Vector2(3.2, 2.0)

	var spots: Array = []
	match map_name:
		"village":
			spots = [Vector2(18.0, -68.0), Vector2(-92.0, 18.0), Vector2(124.0, 96.0)]
		"industrial":
			spots = [Vector2(-105.0, -98.0), Vector2(60.0, -80.0), Vector2(-118.0, 18.0)]
		"wetlands":
			spots = [Vector2(-115.0, -38.0), Vector2(132.0, 68.0), Vector2(-42.0, 48.0)]
		_:
			spots = [Vector2(-128.0, 114.0), Vector2(88.0, -96.0), Vector2(-58.0, -28.0)]

	for idx in range(spots.size()):
		var p: Vector2 = spots[idx]
		var y := _height(map_name, p.x, p.y)
		var plume := SmokePlume.new()
		plume.name = "SmokePlume%d" % idx
		plume.set_meta("no_batch", true)
		plume.position = Vector3(p.x, y + 0.5, p.y)
		plume.setup(float(p.x) * 0.11 + float(p.y) * 0.07)
		root.add_child(plume)
		for i in range(layer_count):
			var frac := float(i) / float(layer_count - 1)
			var h := 3.5 + frac * 35.0
			var x_drift := lerpf(0.0, 11.0, frac * frac)
			var z_drift := lerpf(0.0, 5.0, frac * frac)
			var mi := MeshInstance3D.new()
			mi.mesh = smoke_quads[i]
			mi.material_override = smoke_mats[i]
			mi.position = Vector3(x_drift, h, z_drift)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("no_batch", true)
			plume.add_child(mi)
			plume.register_quad(mi, h, x_drift, z_drift)
		var ember := MeshInstance3D.new()
		ember.mesh = ember_quad
		ember.material_override = ember_mat
		ember.position = Vector3(0.0, 0.55, 0.0)
		ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ember.set_meta("no_batch", true)
		plume.add_child(ember)
		plume.register_quad(ember, 0.55, 0.0, 0.0)


static func _soft_smoke_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var inv_half := 2.0 / float(size - 1)
	for py in range(size):
		var dy := float(py) * inv_half - 1.0
		for px in range(size):
			var dx := float(px) * inv_half - 1.0
			var r2 := dx * dx + dy * dy
			var alpha := 0.0 if r2 >= 1.0 else exp(-r2 * 4.5) * (1.0 - r2)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func _structure_footprint_ao(hall_site: Dictionary, struct_circles: Array,
		wx: float, wz: float) -> float:
	var ao := 0.0
	if not hall_site.is_empty():
		var hc: Vector2 = hall_site["center"]
		var hhalf: Vector2 = hall_site["half"]
		var dx := maxf(absf(wx - hc.x) - (hhalf.x + 2.5), 0.0)
		var dz := maxf(absf(wz - hc.y) - (hhalf.y + 2.5), 0.0)
		var d := sqrt(dx * dx + dz * dz)
		if d < 14.0:
			ao = maxf(ao, (1.0 - smoothstep(0.0, 14.0, d)) * 0.05)
	for entry in struct_circles:
		var c: Vector3 = entry
		var dx := wx - c.x
		var dz := wz - c.y
		var r := c.z
		# Wider, gentler falloff: the old r+9 edge sampled on coarse terrain
		# vertices rendered as a hard dark ring ("circle artifact").
		var r_max := r + 18.0
		var d2 := dx * dx + dz * dz
		if d2 < r_max * r_max:
			var d := sqrt(d2)
			ao = maxf(ao, (1.0 - smoothstep(r * 0.65, r_max, d)) * 0.032)
	return ao


static func _prop_grime_tint(map_name: String) -> Color:
	match map_name:
		"steppe":
			return Color(0.28, 0.24, 0.16)
		"industrial":
			return Color(0.18, 0.18, 0.18)
		"wetlands":
			return Color(0.16, 0.20, 0.14)
		_:
			return Color(0.22, 0.20, 0.15)


static func _get_prop_detail_material(map_name: String, base_y: float,
			smat: StandardMaterial3D) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f|%.2f" % [map_name, base_y,
			snappedf(smat.roughness, 0.05), snappedf(smat.metallic, 0.05)]
	if _prop_detail_cache.has(key):
		return _prop_detail_cache[key]
	var m := ShaderMaterial.new()
	m.shader = PROP_DETAIL_SHADER
	m.set_shader_parameter("roughness_base", clampf(smat.roughness, 0.20, 0.96))
	m.set_shader_parameter("metallic_base", clampf(smat.metallic, 0.0, 0.90))
	m.set_shader_parameter("specular_base", smat.metallic_specular)
	m.set_shader_parameter("grain_strength", 0.17 if smat.metallic > 0.2 else 0.13)
	m.set_shader_parameter("grime_height", 0.75)
	m.set_shader_parameter("grime_strength", 0.16 if smat.roughness < 0.35 else 0.42)
	m.set_shader_parameter("grime_tint", _prop_grime_tint(map_name))
	m.set_shader_parameter("use_heightmap", true)
	m.set_shader_parameter("terrain_height_tex", height_map_tex(map_name))
	m.set_shader_parameter("terrain_half_extent", _outer_half(map_name))
	m.set_shader_parameter("flat_ground_y", base_y)
	_prop_detail_cache[key] = m
	return m


static func _is_flat_vertex_prop_mat(mat: Material) -> bool:
	if not (mat is StandardMaterial3D):
		return false
	var s := mat as StandardMaterial3D
	return s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED 			and s.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL 			and s.vertex_color_use_as_albedo 			and s.albedo_texture == null 			and not s.emission_enabled


static func _apply_prop_detail_weathering(root: Node3D, map_name: String, base_y: float) -> void:
	if root == null:
		return
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.has_meta("no_batch"):
			continue
		var n := mi.name
		if n.begins_with("Terrain") or n.begins_with("Horizon") or n.begins_with("Mountain") 				or n.begins_with("Bg") or n.begins_with("Mist") or n == "Water":
			continue
		if _is_flat_vertex_prop_mat(mi.material_override):
			mi.material_override = _get_prop_detail_material(map_name, base_y,
					mi.material_override as StandardMaterial3D)
			continue
		for s in range(mi.mesh.get_surface_count()):
			var sm := mi.get_active_material(s)
			if _is_flat_vertex_prop_mat(sm):
				mi.set_surface_override_material(s, _get_prop_detail_material(map_name, base_y,
						sm as StandardMaterial3D))


static func _add_mobile_mist_ribbons(root: Node3D, map_name: String) -> void:
	var tex := _soft_smoke_texture()
	var mm_mat := StandardMaterial3D.new()
	mm_mat.albedo_texture = tex
	mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mm_mat.disable_receive_shadows = true
	mm_mat.vertex_color_use_as_albedo = true
	mm_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mm_mat.distance_fade_min_distance = 36.0
	mm_mat.distance_fade_max_distance = 112.0
	var mist_tint := Color(0.84, 0.88, 0.92, 0.085)
	var spots: Array = []
	match map_name:
		"village":
			mist_tint = Color(0.82, 0.88, 0.92, 0.095)
			for z in [-145.0, -90.0, -30.0, 25.0, 85.0, 145.0]:
				var rx := -140.0 + 18.0 * sin(z * 0.011)
				spots.append([Vector2(rx, z), Vector2(56.0, 44.0), 2.4])
		"wetlands":
			mist_tint = Color(0.78, 0.88, 0.88, 0.11)
			spots = [
				[Vector2(20.0, -52.0), Vector2(115.0, 75.0), 2.2],
				[Vector2(-95.0, 76.0), Vector2(90.0, 65.0), 2.0],
				[Vector2(-52.0, -110.0), Vector2(78.0, 56.0), 2.4],
				[Vector2(115.0, 45.0), Vector2(82.0, 58.0), 2.2],
			]
		"steppe":
			mist_tint = Color(0.90, 0.84, 0.72, 0.070)
			spots = [
				[Vector2(30.0, 35.0), Vector2(120.0, 74.0), 2.6],
				[Vector2(-85.0, -68.0), Vector2(95.0, 62.0), 2.4],
			]
		"industrial":
			mist_tint = Color(0.76, 0.80, 0.86, 0.080)
			spots = [
				[Vector2(-105.0, -98.0), Vector2(96.0, 64.0), 3.0],
				[Vector2(62.0, -78.0), Vector2(82.0, 56.0), 2.8],
			]
	if spots.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var xfs: Array = []
	var cols: Array = []
	var tilt_x := Basis(Vector3.RIGHT, -PI * 0.5)
	for s in spots:
		var p: Vector2 = s[0]
		var sz: Vector2 = s[1]
		var h_off := float(s[2])
		var y := maxf(_height(map_name, p.x, p.y), water_level(map_name)) + h_off
		for layer in [0.0, 1.4]:
			var b := tilt_x.scaled_local(Vector3(sz.x * (1.0 + layer * 0.14), sz.y * (1.0 + layer * 0.14), 1.0))
			xfs.append(Transform3D(b, Vector3(p.x, y + layer, p.y)))
			cols.append(Color(mist_tint.r, mist_tint.g, mist_tint.b, mist_tint.a * (1.0 if layer < 0.5 else 0.7)))
	var mmi := _multimesh(root, "MistRibbons", q, mm_mat, xfs, false, cols)
	if mmi != null:
		mmi.set_meta("no_batch", true)
		mmi.visibility_range_end = 420.0
		mmi.visibility_range_end_margin = 40.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _build_village_river_reeds(root: Node3D, map_name: String, wl: float) -> void:
	if map_name != "village" or wl < -100.0:
		return
	var reed_mesh := VEGETATION.tuft_mesh()
	if reed_mesh == null:
		reed_mesh = FOLIAGE.create_grass_mesh(5, 2.2)
	var reed_mat := ShaderMaterial.new()
	reed_mat.shader = GRASS_SHADER
	reed_mat.set_shader_parameter("grass_base_color", Vector3(0.11, 0.16, 0.06))
	reed_mat.set_shader_parameter("grass_tip_color", Vector3(0.30, 0.36, 0.15))
	reed_mat.set_shader_parameter("backlight_strength", 0.24)
	reed_mat.set_shader_parameter("wind_strength", 0.14)
	reed_mat.set_shader_parameter("wind_speed", 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4817
	var xfs: Array = []
	var cols: Array = []
	var target := 1100
	var tries := target * 8
	while xfs.size() < target and tries > 0:
		tries -= 1
		var z := rng.randf_range(-174.0, 174.0)
		if absf(z - 40.0) < 16.0 or absf(z - 140.0) < 15.0:
			continue
		var rx := -140.0 + 18.0 * sin(z * 0.011)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var x := rx + side * rng.randf_range(13.0, 34.0)
		if is_grass_forbidden(map_name, x, z, 0.06):
			continue
		var y := mesh_surface_height(map_name, x, z)
		if y < wl - 0.50 or y > wl + 1.25:
			continue
		var s := rng.randf_range(1.20, 1.85)
		var h_scl := rng.randf_range(1.60, 2.65)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, h_scl, s)),
				Vector3(x, y - 0.05, z)))
		var shade := rng.randf_range(0.86, 1.12)
		cols.append(Color(shade * 1.04, shade, shade * 0.84))
	var mmi := _multimesh(root, "RiverReeds", reed_mesh, reed_mat, xfs, false, cols)
	if mmi != null:
		mmi.visibility_range_end = 185.0
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## Drops only the mutable state owned by one level.  Shared resource, texture
## and geometry caches stay alive so the next level can reuse them.
static func clear_level_state() -> void:
	if _hero_tree_slots.has("oak"):
		_hero_tree_slots["oak"].clear()
	if _hero_tree_slots.has("pine"):
		_hero_tree_slots["pine"].clear()
	_placed_tree_positions.clear()
	_poi_positions.clear()
	_reserved_zones.clear()
	_structure_exclusions.clear()
	_hard_surface_zones.clear()
	_structure_registry.clear()
	_contact_shadow_queues.clear()
	_windbreak_positions.clear()
	if not _geo_build_in_progress:
		_geo_active = {}
		_geo_active_path = ""
		_geo_dirty = false


## QA-only: drop static resource caches so headless tests that load several
## maps can exit without "resources still in use at exit" noise.  Never called
## during normal play (level transitions reuse these caches on purpose).
static func clear_caches() -> void:
	qa_clear_caches()


static func qa_clear_caches() -> void:
	_trench_cache.clear()
	_crater_cache.clear()
	if _hero_tree_slots.has("oak"):
		_hero_tree_slots["oak"].clear()
	if _hero_tree_slots.has("pine"):
		_hero_tree_slots["pine"].clear()
	_placed_tree_positions.clear()
	_poi_positions.clear()
	_reserved_zones.clear()
	_structure_exclusions.clear()
	_hard_surface_zones.clear()
	_structure_registry.clear()
	_contact_shadow_tex_cache = null
	_contact_shadow_mat_cache = null
	_contact_shadow_quad_cache = null
	_contact_shadow_queues.clear()
	_height_tex_cache.clear()
	_prop_detail_cache.clear()
	_water_normal_cache = null
	_shared_landmarks_cache.clear()
	_forge_scene_cache.clear()
	_pbr_cache.clear()
	_village_kit = null
	_cottage_mesh_cache.clear()
	_shell_hole_tex_cache = null
	_rust_streak_tex_cache = null
	_crack_streak_tex_cache = null
	_windbreak_positions.clear()
	_low_canopy_cache.clear()
	_geo_mem_cache.clear()
	if not _geo_build_in_progress:
		_geo_active = {}
		_geo_active_path = ""
		_geo_dirty = false
	_height_grid_cache.clear()
	_hall_pad_cache.clear()
	_trimesh_cache.clear()
	_trench_bounds_cache.clear()
	_crater_bounds_cache.clear()
