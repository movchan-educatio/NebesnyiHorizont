class_name TerrainHeightQuery
extends RefCounted

## Lightweight terrain & water query facade decoupled from the 10,300-line
## legacy procedural frontline_terrain.gd script.
##
## Active authored GLB maps (ruins, airport, lis_forest_freestyle, oilrig) are
## answered with zero preload of frontline_terrain.gd. Legacy procedural maps
## lazy-load frontline_terrain.gd on demand only if actually running.

const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const MountainDamBuilderScript := preload("res://maps/mountain_dam/scripts/mountain_dam_builder.gd")
const FRONTLINE_SCRIPT_PATH := "res://scripts/util/frontline_terrain.gd"

const FOREST_WATER_Y := -12.0
const FOREST_RIVER_POINTS: Array[Vector2] = [
	Vector2(-500.0, -25.0), Vector2(-400.0, 20.5), Vector2(-300.0, 78.9),
	Vector2(-200.0, 66.1), Vector2(-100.0, 51.9), Vector2(0.0, 33.3),
	Vector2(100.0, -31.8), Vector2(200.0, -45.5), Vector2(300.0, -11.4),
	Vector2(400.0, -0.5), Vector2(500.0, 46.0),
]
const FOREST_RIVER_HALF_WIDTH := 36.0

static var _legacy_terrain: GDScript = null
static var _empty_exclusions: Array[Dictionary] = []


static func _get_legacy() -> GDScript:
	if _legacy_terrain == null and ResourceLoader.exists(FRONTLINE_SCRIPT_PATH):
		_legacy_terrain = load(FRONTLINE_SCRIPT_PATH) as GDScript
	return _legacy_terrain


static func _get_legacy_if_cached() -> GDScript:
	if _legacy_terrain != null:
		return _legacy_terrain
	if ResourceLoader.has_cached(FRONTLINE_SCRIPT_PATH):
		_legacy_terrain = ResourceLoader.load(FRONTLINE_SCRIPT_PATH) as GDScript
		return _legacy_terrain
	return null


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


static func water_level(map_name: String) -> float:
	var cid := MapRegistryScript.normalize_id(map_name)
	match cid:
		"lis_forest_freestyle":
			return FOREST_WATER_Y
		"oilrig":
			return 0.0
		"mountain_dam":
			return MountainDamBuilderScript.TAILRACE_WATER_Y
		"airport", "ruins":
			return -999.0
		"village":
			return -1.8
		"wetlands", "promzona_plavni":
			return -1.2
	return -999.0


static func height_at(map_name: String, x: float, z: float) -> float:
	var cid := MapRegistryScript.normalize_id(map_name)
	if cid == "mountain_dam":
		return MountainDamBuilderScript.terrain_height_at(x, z)
	if cid.is_empty() or MapRegistryScript.is_authored_map(cid):
		# Authored GLB maps resolve surface elevation via scene physics / terrain grid;
		# analytic height_at fallback is 0.0 (or 0.12 for Airport tarmac).
		return 0.12 if cid == "airport" else 0.0
	var legacy := _get_legacy()
	if legacy != null and legacy.has_method("height_at"):
		return float(legacy.call("height_at", cid, x, z))
	return 0.0


static func structure_exclusions() -> Array[Dictionary]:
	var legacy := _get_legacy_if_cached()
	if legacy != null and legacy.has_method("structure_exclusions"):
		return legacy.call("structure_exclusions") as Array[Dictionary]
	return _empty_exclusions


static func hall_site(map_name: String) -> Dictionary:
	var cid := MapRegistryScript.normalize_id(map_name)
	if cid.is_empty() or MapRegistryScript.is_authored_map(cid):
		return {}
	var legacy := _get_legacy_if_cached()
	if legacy != null:
		var sites: Variant = legacy.get("HALL_SITES")
		if sites is Dictionary:
			return (sites as Dictionary).get(cid, {}) as Dictionary
	return {}


static func current_legacy_map() -> String:
	var legacy := _get_legacy_if_cached()
	if legacy != null:
		var cur: Variant = legacy.get("_current_map")
		if cur != null:
			return str(cur)
	return ""
