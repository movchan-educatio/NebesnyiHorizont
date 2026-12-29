class_name MapRegistry
extends RefCounted

## Canonical registry of active playable maps in Sky Horizon.
## Single source of truth for map IDs, legacy alias normalization, scenes,
## localized titles, unlock IDs, and gameplay capabilities.

const ACTIVE_MAP_IDS: Array[String] = [
	"ruins",
	"airport",
	"lis_forest_freestyle",
	"oilrig",
	"mountain_dam",
]

const ALIASES: Dictionary = {
	"lis": "lis_forest_freestyle",
	"forest": "lis_forest_freestyle",
	"lis_forest": "lis_forest_freestyle",
	"oil_rig": "oilrig",
	"oilrig_freestyle": "oilrig",
	"airport_new": "airport",
	"dap": "airport",
	"dam": "mountain_dam",
	"ges": "mountain_dam",
	"hydro_dam": "mountain_dam",
	"canyon": "mountain_dam",
}

const MAPS: Dictionary = {
	"ruins": {
		"id": "ruins",
		"scene": "res://sceneries/RuinsLevel.tscn",
		"name_ua": "РУЇНИ",
		"name_en": "RUINS",
		"combat": true,
		"freestyle": true,
		"is_authored_glb": true,
		"wind_profile": "urban_canyon",
	},
	"airport": {
		"id": "airport",
		"scene": "res://sceneries/AirportLevel.tscn",
		"name_ua": "АЕРОПОРТ",
		"name_en": "AIRPORT",
		"combat": true,
		"freestyle": true,
		"is_authored_glb": true,
		"wind_profile": "hangar_wake",
	},
	"lis_forest_freestyle": {
		"id": "lis_forest_freestyle",
		"scene": "res://sceneries/LisLevel.tscn",
		"name_ua": "ЛІС (ФРІСТАЙЛ)",
		"name_en": "FOREST FREESTYLE",
		"combat": true,
		"freestyle": true,
		"is_authored_glb": true,
		"wind_profile": "forest_valley",
	},
	"oilrig": {
		"id": "oilrig",
		"scene": "res://sceneries/OilRigLevel.tscn",
		"name_ua": "НАФТОВА ПЛАТФОРМА",
		"name_en": "OIL RIG",
		"combat": false,
		"freestyle": true,
		"is_authored_glb": true,
		"wind_profile": "offshore_gusts",
	},
	"mountain_dam": {
		"id": "mountain_dam",
		"scene": "res://sceneries/MountainDamLevel.tscn",
		"name_ua": "ГІРСЬКА ГЕС",
		"name_en": "MOUNTAIN DAM",
		"combat": true,
		"freestyle": true,
		"is_authored_glb": true,
		"wind_profile": "canyon_dam",
	},
}


static func normalize_id(raw_id: String) -> String:
	var key := raw_id.strip_edges().to_lower()
	if MAPS.has(key):
		return key
	if ALIASES.has(key):
		return str(ALIASES[key])
	return key


static func is_active_map(raw_id: String) -> bool:
	return MAPS.has(normalize_id(raw_id))


static func is_authored_map(raw_id: String) -> bool:
	var cid := normalize_id(raw_id)
	return MAPS.has(cid) and bool((MAPS[cid] as Dictionary).get("is_authored_glb", false))


static func get_entry(raw_id: String) -> Dictionary:
	var cid := normalize_id(raw_id)
	if MAPS.has(cid):
		return MAPS[cid] as Dictionary
	return MAPS["ruins"] as Dictionary


static func get_scene_path(raw_id: String) -> String:
	return str(get_entry(raw_id).get("scene", "res://sceneries/RuinsLevel.tscn"))


static func get_label(raw_id: String, is_en: bool) -> String:
	var entry := get_entry(raw_id)
	return str(entry.get("name_en" if is_en else "name_ua", raw_id.to_upper()))


static func get_unlock_id(raw_id: String) -> String:
	return "map_" + normalize_id(raw_id)


static func supports_combat(raw_id: String) -> bool:
	return bool(get_entry(raw_id).get("combat", true))


static func get_wind_profile(raw_id: String) -> String:
	return str(get_entry(raw_id).get("wind_profile", "open"))


static func map_id_from_scene_path(scene_path: String) -> String:
	var low := scene_path.to_lower()
	for cid in ACTIVE_MAP_IDS:
		var sp := str((MAPS[cid] as Dictionary).get("scene", "")).to_lower()
		if not sp.is_empty() and low == sp:
			return cid
	if low.contains("lislevel"):
		return "lis_forest_freestyle"
	if low.contains("oilrig"):
		return "oilrig"
	if low.contains("airport"):
		return "airport"
	if low.contains("ruins"):
		return "ruins"
	if low.contains("mountaindam") or low.contains("mountain_dam"):
		return "mountain_dam"
	return ""
