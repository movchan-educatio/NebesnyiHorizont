## Static definitions of the weapon pods that can be mounted on the player drone.
class_name DroneWeapons
extends RefCounted

const WEAPON_IDS: Array[String] = ["none", "shotgun", "mg", "launcher"]

const SPECS := {
	"none": {"id": "none", "name": "БЕЗ ЗБРОЇ", "name_en": "NONE", "mass": 0.0,
			"cog": Vector3.ZERO, "model": "", "ammo": 0, "scale": 1.0},
	"shotgun": {"id": "shotgun", "name": "ДРОБОВИК 12G", "name_en": "12G SHOTGUN",
			"mass": 0.55, "cog": Vector3(0.0, -0.06, -0.04),
			"model": "res://Assets/weapons/drone_shotgun.glb", "ammo": 16,
			"cooldown": 0.55, "damage": 34.0, "pellets": 7, "spread": 0.065,
			"speed": 175.0, "recoil": 1.85, "muzzle": Vector3(0.0, -0.075, -0.47),
			"blast_radius": 0.0, "scale": 0.50},
	"mg": {"id": "mg", "name": "КУЛЕМЕТ 7.62", "name_en": "7.62 MG POD",
			"mass": 0.78, "cog": Vector3(0.0, -0.065, -0.03),
			"model": "res://Assets/weapons/drone_mg.glb", "ammo": 120,
			"cooldown": 0.105, "damage": 22.0, "pellets": 1, "spread": 0.018,
			"speed": 240.0, "recoil": 0.62, "muzzle": Vector3(0.0, -0.08, -0.52),
			"blast_radius": 0.0, "scale": 0.48},
	"launcher": {"id": "launcher", "name": "ГРАНАТОМЕТ 40MM", "name_en": "40MM LAUNCHER",
			"mass": 0.95, "cog": Vector3(0.0, -0.075, -0.02),
			"model": "res://Assets/weapons/drone_launcher.glb", "ammo": 4,
			"cooldown": 1.15, "damage": 360.0, "pellets": 1, "spread": 0.008,
			"speed": 82.0, "recoil": 3.20, "muzzle": Vector3(0.0, -0.08, -0.25),
			"blast_radius": 7.5, "scale": 0.52},
}


static func ids() -> Array[String]:
	return WEAPON_IDS.duplicate()


static func normalize_id(id: String) -> String:
	var clean := id.strip_edges().to_lower()
	return clean if clean in WEAPON_IDS else "none"


static func get_spec(id: String) -> Dictionary:
	return (SPECS[normalize_id(id)] as Dictionary).duplicate()


static func display_name(id: String, is_en: bool) -> String:
	var spec: Dictionary = SPECS[normalize_id(id)]
	return String(spec["name_en"] if is_en else spec["name"])
