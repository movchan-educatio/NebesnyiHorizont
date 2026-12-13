## Static definitions of the weapon pods that can be mounted on the player drone.
class_name DroneWeapons
extends RefCounted

const WEAPON_IDS: Array[String] = ["none", "shotgun", "mg", "launcher"]

const SPECS := {
	"none": {"id": "none", "pod_name": "", "name": "БЕЗ ЗБРОЇ", "name_en": "NONE", "mass": 0.0,
			"cog": Vector3.ZERO, "model": "", "ammo": 0, "scale": 1.0},
	"shotgun": {"id": "shotgun", "pod_name": "weapon_shotgun", "name": "ДРОБОВИК 12G", "name_en": "12G SHOTGUN",
			"mass": 0.55, "cog": Vector3(0.0, -0.06, -0.04),
			"model": "res://Assets/Models/Weapons/weapon_shotgun.glb", "ammo": 16,
			"cooldown": 0.55, "damage": 34.0, "pellets": 7, "spread": 0.065,
			"speed": 175.0, "recoil": 1.85, "muzzle": Vector3(0.0, -0.018, -0.42),
			"blast_radius": 0.0, "scale": 0.50,
			"flash_scale": 1.25, "flash_wide": Vector3(1.65, 1.35, 1.15)},
	"mg": {"id": "mg", "pod_name": "weapon_mg", "name": "КУЛЕМЕТ 7.62", "name_en": "7.62 MG POD",
			"mass": 0.78, "cog": Vector3(0.0, -0.065, -0.03),
			"model": "res://Assets/Models/Weapons/weapon_mg.glb", "ammo": 120,
			"cooldown": 0.105, "damage": 22.0, "pellets": 1, "spread": 0.018,
			"speed": 240.0, "recoil": 0.62, "muzzle": Vector3(0.0, -0.049, -0.48),
			"blast_radius": 0.0, "scale": 0.48,
			"flash_scale": 0.85, "flash_wide": Vector3(0.80, 0.80, 1.15)},
	"launcher": {"id": "launcher", "pod_name": "weapon_gl40", "name": "ГРАНАТОМЕТ 40MM", "name_en": "40MM LAUNCHER",
			"mass": 0.95, "cog": Vector3(0.0, -0.075, -0.02),
			"model": "res://Assets/Models/Weapons/weapon_gl40.glb", "ammo": 4,
			"cooldown": 1.15, "damage": 360.0, "pellets": 1, "spread": 0.008,
			"speed": 82.0, "recoil": 3.20, "muzzle": Vector3(0.0, -0.044, -0.278),
			"blast_radius": 7.5, "scale": 0.52,
			"flash_scale": 1.35, "flash_wide": Vector3(1.45, 1.45, 1.25),
			"drum_chambers": 4},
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
