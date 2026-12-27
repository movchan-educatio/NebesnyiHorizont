## Static definitions of the weapon pods that can be mounted on the player drone.
class_name DroneWeapons
extends RefCounted

const WEAPON_IDS: Array[String] = ["none", "shotgun", "mg", "launcher", "rocket"]

const SPECS := {
	"none": {"id": "none", "pod_name": "", "name": "БЕЗ ЗБРОЇ", "name_en": "NONE", "mass": 0.0,
			"cog": Vector3.ZERO, "model": "", "ammo": 0, "scale": 1.0,
			"mount_pitch": 0.0, "mount_lift": 0.0},
	"shotgun": {"id": "shotgun", "pod_name": "weapon_shotgun", "name": "ДРОБОВИК 12G", "name_en": "12G SHOTGUN",
			"mass": 0.55, "cog": Vector3(0.0, -0.06, -0.04),
			"model": "res://Assets/Models/Weapons/weapon_shotgun.glb", "ammo": 16,
			"cooldown": 0.55, "damage": 34.0, "pellets": 7, "spread": 0.065,
			"speed": 175.0, "recoil": 1.85, "muzzle": Vector3(0.0, -0.087, -0.293),
			"blast_radius": 0.0, "scale": 0.34, "mount_pitch": 0.0, "mount_lift": 0.014,
			"flash_scale": 1.25, "flash_wide": Vector3(1.65, 1.35, 1.15)},
	"mg": {"id": "mg", "pod_name": "weapon_mg", "name": "КУЛЕМЕТ 7.62", "name_en": "7.62 MG POD",
			"mass": 0.78, "cog": Vector3(0.0, -0.065, -0.03),
			"model": "res://Assets/Models/Weapons/weapon_mg.glb", "ammo": 120,
			"cooldown": 0.100, "damage": 28.0, "pellets": 1, "spread": 0.0055,
			"speed": 360.0, "recoil": 0.56, "muzzle": Vector3(0.0, -0.129, -0.389),
			"blast_radius": 0.0, "scale": 0.32, "mount_pitch": 0.0, "mount_lift": 0.018,
			"flash_scale": 0.85, "flash_wide": Vector3(0.80, 0.80, 1.15)},
	"launcher": {"id": "launcher", "pod_name": "weapon_launcher", "name": "ГРАНАТОМЕТ 40MM", "name_en": "40MM LAUNCHER",
			"mass": 0.95, "cog": Vector3(0.0, -0.075, -0.02),
			"model": "res://Assets/Models/Weapons/weapon_launcher.glb", "ammo": 4,
			"cooldown": 1.15, "damage": 360.0, "pellets": 1, "spread": 0.008,
			"speed": 82.0, "recoil": 3.20, "muzzle": Vector3(0.0, -0.145, -0.195),
			"blast_radius": 7.5, "scale": 0.36, "mount_pitch": 14.0, "mount_roll": 0.0, "mount_lift": 0.0,
			"flash_scale": 1.35, "flash_wide": Vector3(1.45, 1.45, 1.25),
			"drum_chambers": 4},
	"rocket": {"id": "rocket", "pod_name": "weapon_rocket", "name": "РАКЕТА", "name_en": "ROCKET POD",
			"mass": 1.15, "cog": Vector3(0.0, -0.07, -0.02),
			"model": "res://Assets/Models/Weapons/weapon_rocket.glb", "ammo": 6,
			"cooldown": 1.30, "damage": 430.0, "pellets": 1, "spread": 0.006,
			"speed": 95.0, "recoil": 3.40, "muzzle": Vector3(0.0, -0.088, -0.286),
			"blast_radius": 8.5, "scale": 0.36, "mount_pitch": 0.0, "mount_roll": 180.0, "mount_lift": 0.0,
			"flash_scale": 1.40, "flash_wide": Vector3(1.50, 1.50, 1.30)},
}


static func ids() -> Array[String]:
	return WEAPON_IDS.duplicate()


static func normalize_id(id: String) -> String:
	var clean := id.strip_edges().to_lower()
	return clean if clean in WEAPON_IDS else "none"


static func get_spec(id: String) -> Dictionary:
	return (SPECS[normalize_id(id)] as Dictionary).duplicate()


## Pod-local correction applied on top of the drone mount point: an X pitch
## (deg) so a tube authored pointing down hangs level under the belly, and a
## small Y lift (m) for pods that touch the pedestal.  Identity for "none".
static func pod_mount_correction(id: String) -> Transform3D:
	var spec: Dictionary = SPECS[normalize_id(id)]
	var pitch_deg := float(spec.get("mount_pitch", 0.0))
	var roll_deg := float(spec.get("mount_roll", 0.0))
	var lift := float(spec.get("mount_lift", 0.0))
	if is_zero_approx(pitch_deg) and is_zero_approx(roll_deg) and is_zero_approx(lift):
		return Transform3D.IDENTITY
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch_deg), 0.0, deg_to_rad(roll_deg))),
			Vector3(0.0, lift, 0.0))


static func display_name(id: String, is_en: bool) -> String:
	var spec: Dictionary = SPECS[normalize_id(id)]
	return String(spec["name_en"] if is_en else spec["name"])
