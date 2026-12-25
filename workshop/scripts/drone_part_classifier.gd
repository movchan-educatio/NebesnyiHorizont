class_name DronePartClassifier
extends RefCounted

## Central semantic classifier mapping every MeshInstance3D of any drone GLB
## to one of the canonical Workshop zones (16 customizable + 3 protected).
##
## Used in Stage 2 for 3D clicking, subtle Fresnel highlighting, and camera autofocus,
## and in Stages 3-8 for PBR painting, materials, liveries, stickers, parts & LEDs.

const PROTECTED_ZONES: Array[String] = [
	"protected_lens",
	"protected_copper",
	"protected_tech",
]

const ZONE_META := {
	"frame": {
		"ua": "Рама",
		"en": "Frame",
		"desc_ua": "Основна карбонова рама, промені та силові пластини",
		"desc_en": "Main carbon frame, arms, and structural plates",
		"category": "frame",
		"protected": false,
	},
	"body_primary": {
		"ua": "Основний корпус",
		"en": "Primary Body",
		"desc_ua": "Верхня оболонка, обтічник, основні панелі фюзеляжу",
		"desc_en": "Upper shell, canopy, and primary fuselage panels",
		"category": "frame",
		"protected": false,
	},
	"body_secondary": {
		"ua": "Додаткові панелі",
		"en": "Secondary Panels",
		"desc_ua": "Нижній корпус та допоміжні композитні панелі",
		"desc_en": "Lower hull and secondary composite panels",
		"category": "frame",
		"protected": false,
	},
	"accent": {
		"ua": "Акценти та TPU-захист",
		"en": "Accents & TPU",
		"desc_ua": "Акцентні накладки, TPU-бампери, демпфери та декоративні смуги",
		"desc_en": "Accent trims, TPU bumpers, dampers, and trim stripes",
		"category": "accessories",
		"protected": false,
	},
	"prop_guards": {
		"ua": "Захист пропелерів",
		"en": "Prop Guards",
		"desc_ua": "Захисні кільця та дакти пропелерів",
		"desc_en": "Propeller guards and cinewhoop ducts",
		"category": "accessories",
		"protected": false,
	},
	"motors": {
		"ua": "Мотори",
		"en": "Motors",
		"desc_ua": "Дзвони та корпуси безщіткових моторів (обмотки захищені)",
		"desc_en": "Brushless motor bells and housings (copper windings protected)",
		"category": "motors",
		"protected": false,
	},
	"propellers_front": {
		"ua": "Передні пропелери",
		"en": "Front Propellers",
		"desc_ua": "Передня пара лопатей (FL / FR)",
		"desc_en": "Front propeller blades (FL / FR)",
		"category": "propellers",
		"protected": false,
	},
	"propellers_rear": {
		"ua": "Задні пропелери",
		"en": "Rear Propellers",
		"desc_ua": "Задня пара лопатей (BL / BR)",
		"desc_en": "Rear propeller blades (BL / BR)",
		"category": "propellers",
		"protected": false,
	},
	"propellers_tips": {
		"ua": "Кінчики лопатей",
		"en": "Propeller Tips",
		"desc_ua": "Контрастні законцівки лопатей",
		"desc_en": "High-visibility propeller blade tips",
		"category": "propellers",
		"protected": false,
	},
	"battery": {
		"ua": "Батарея",
		"en": "Battery",
		"desc_ua": "Акумуляторна збірка та термоусадочна оболонка",
		"desc_en": "Battery pack and heat-shrink wrap",
		"category": "battery",
		"protected": false,
	},
	"battery_strap": {
		"ua": "Ремінець батареї",
		"en": "Battery Strap",
		"desc_ua": "Тканинний ремінь кріплення акумулятора",
		"desc_en": "Woven fabric battery strap",
		"category": "battery",
		"protected": false,
	},
	"camera_housing": {
		"ua": "Корпус камери",
		"en": "Camera Housing",
		"desc_ua": "Корпус, рамка, візор та захисна клітка FPV-камери",
		"desc_en": "FPV camera housing, visor, and protective cage",
		"category": "camera",
		"protected": false,
	},
	"antenna": {
		"ua": "Антена",
		"en": "Antenna",
		"desc_ua": "Відеоантена VTX, приймач ELRS та GPS-модуль",
		"desc_en": "VTX antenna, ELRS receiver, and GPS mount",
		"category": "antenna",
		"protected": false,
	},
	"landing_gear": {
		"ua": "Шасі / Ніжки",
		"en": "Landing Gear",
		"desc_ua": "Опорні ніжки, лижі та елементи шасі",
		"desc_en": "Landing skids, feet, and gear struts",
		"category": "accessories",
		"protected": false,
	},
	"hardware": {
		"ua": "Кріплення та стійки",
		"en": "Hardware & Standoffs",
		"desc_ua": "Алюмінієві стійки, пряжки, сталеві гвинти та кріплення",
		"desc_en": "Aluminum standoffs, buckles, screws, and fasteners",
		"category": "accessories",
		"protected": false,
	},
	"leds": {
		"ua": "LED-підсвічування",
		"en": "LED Lighting",
		"desc_ua": "Світлодіоди на променях, навігаційні вогні та підсвічування",
		"desc_en": "Arm LEDs, navigation lights, and status emitters",
		"category": "lighting",
		"protected": false,
	},
	"protected_lens": {
		"ua": "Оптика камери (захищено)",
		"en": "Camera Optics (Protected)",
		"desc_ua": "Оптичне скло лінзи — захищене від фарбування та наклейок",
		"desc_en": "Optical lens glass — protected from paint and stickers",
		"category": "camera",
		"protected": true,
	},
	"protected_copper": {
		"ua": "Мідні обмотки (захищено)",
		"en": "Copper Windings (Protected)",
		"desc_ua": "Внутрішні мідні обмотки статора — зберігають природний метал",
		"desc_en": "Internal copper stator windings — preserve authentic metal",
		"category": "motors",
		"protected": true,
	},
	"protected_tech": {
		"ua": "Електроніка та дроти (захищено)",
		"en": "Electronics & Wiring (Protected)",
		"desc_ua": "Плата FC/ESC, роз'єм XT60 та силові дроти — заводські",
		"desc_en": "FC/ESC stack, XT60 connector, and power leads — factory",
		"category": "frame",
		"protected": true,
	},
}

const CATEGORY_ZONES := {
	"drones": [],
	"frame": ["frame", "body_primary", "body_secondary"],
	"propellers": ["propellers_front", "propellers_rear", "propellers_tips", "prop_guards"],
	"motors": ["motors"],
	"battery": ["battery", "battery_strap"],
	"camera": ["camera_housing"],
	"antenna": ["antenna"],
	"lighting": ["leds"],
	"accessories": ["accent", "prop_guards", "landing_gear", "hardware"],
}


static func is_protected_zone(zone_id: String) -> bool:
	return zone_id in PROTECTED_ZONES


static func get_zone_label(zone_id: String, english: bool = false) -> String:
	var meta: Dictionary = ZONE_META.get(zone_id, {})
	if meta.is_empty():
		return zone_id.capitalize()
	return str(meta["en" if english else "ua"])


static func get_zone_description(zone_id: String, english: bool = false) -> String:
	var meta: Dictionary = ZONE_META.get(zone_id, {})
	if meta.is_empty():
		return ""
	return str(meta["desc_en" if english else "desc_ua"])


static func get_category_for_zone(zone_id: String) -> String:
	var meta: Dictionary = ZONE_META.get(zone_id, {})
	return str(meta.get("category", "frame"))


static func get_zones_for_category(category_id: String) -> Array[String]:
	var out: Array[String] = []
	var raw: Array = CATEGORY_ZONES.get(category_id, [])
	for z in raw:
		out.append(str(z))
	return out


## Classifies every visible MeshInstance3D under `model` and returns:
## {
##   "mesh_to_zone": Dictionary[MeshInstance3D, String],
##   "zone_to_meshes": Dictionary[String, Array[MeshInstance3D]],
##   "category_counts": Dictionary[String, int],
##   "protected_count": int,
##   "customizable_count": int,
## }
static func classify_model(model: Node3D, preset_index: int) -> Dictionary:
	var mesh_to_zone: Dictionary = {}
	var zone_to_meshes: Dictionary = {}
	var protected_count := 0
	var customizable_count := 0

	if model == null or not is_instance_valid(model):
		return {
			"mesh_to_zone": mesh_to_zone,
			"zone_to_meshes": zone_to_meshes,
			"category_counts": {},
			"protected_count": 0,
			"customizable_count": 0,
		}

	var model_inv := model.global_transform.affine_inverse()
	var is_uman := (preset_index >= 10 and preset_index <= 12)
	var meshes: Array[MeshInstance3D] = []
	var z_min := INF
	var z_max := -INF

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var lname := String(mi.name).to_lower()
		if lname == "fpvpropblurdisk" or lname == "volumetricmuzzleflash" or lname == "muzzleflashcore":
			continue
		meshes.append(mi)
		var local_c: Vector3 = (model_inv * mi.global_transform) * mi.get_aabb().get_center()
		z_min = minf(z_min, local_c.z)
		z_max = maxf(z_max, local_c.z)

	var z_mid := (z_min + z_max) * 0.5 if z_min < z_max else 0.0

	for mi in meshes:
		var local_c: Vector3 = (model_inv * mi.global_transform) * mi.get_aabb().get_center()
		var zone := _classify_mesh(mi, preset_index, is_uman, local_c, z_mid, model)
		mesh_to_zone[mi] = zone
		if not zone_to_meshes.has(zone):
			zone_to_meshes[zone] = []
		(zone_to_meshes[zone] as Array).append(mi)
		if is_protected_zone(zone):
			protected_count += 1
		else:
			customizable_count += 1

	var category_counts: Dictionary = {}
	for cat_id in CATEGORY_ZONES.keys():
		var total := 0
		for z in CATEGORY_ZONES[cat_id]:
			if zone_to_meshes.has(z):
				total += (zone_to_meshes[z] as Array).size()
		category_counts[cat_id] = total

	return {
		"mesh_to_zone": mesh_to_zone,
		"zone_to_meshes": zone_to_meshes,
		"category_counts": category_counts,
		"protected_count": protected_count,
		"customizable_count": customizable_count,
	}


static func _collect_material_names(mi: MeshInstance3D) -> Dictionary:
	var names := ""
	var is_emissive_led := false
	if mi.material_override != null:
		names += " " + String(mi.material_override.resource_name).to_lower()
		if mi.material_override is BaseMaterial3D:
			var bm := mi.material_override as BaseMaterial3D
			if bm.emission_enabled and bm.emission_energy_multiplier > 0.45 and not bm.get_meta("uman_accent", false):
				is_emissive_led = true
	elif mi.mesh != null:
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			names += " " + String(mat.resource_name).to_lower()
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				if bm.emission_enabled and bm.emission_energy_multiplier > 0.45 and not bm.get_meta("uman_accent", false):
					is_emissive_led = true
	return {"names": names, "emissive": is_emissive_led}


static func _ancestor_names(mi: MeshInstance3D, stop_root: Node3D) -> String:
	var out := ""
	var cur: Node = mi.get_parent()
	var depth := 0
	while cur != null and cur != stop_root and depth < 4:
		out += " " + String(cur.name).to_lower()
		cur = cur.get_parent()
		depth += 1
	return out


static func _classify_mesh(mi: MeshInstance3D, _preset_index: int, is_uman: bool,
		local_center: Vector3, z_mid: float, root: Node3D) -> String:
	var mname := String(mi.name).to_lower()
	var mat_info := _collect_material_names(mi)
	var rnames: String = str(mat_info["names"])
	var anc := _ancestor_names(mi, root)
	var key := mname + " " + rnames
	var full_key := key + " " + anc

	# --- 1. Protected zones (NEVER painted or stickered) ---
	if _has_any(key, ["lens", "glass", "optic", "irst", "seeker", "pupil", "sensor_glass"]):
		return "protected_lens"
	if _has_any(key, ["copper", "winding", "coil", "stator_wire"]):
		return "protected_copper"
	if _has_any(key, ["pcb", "chip", "mosfet", "wire", "lead", "xt60", "capacitor", "solder", "board_fc", "esc_board"]):
		return "protected_tech"

	# --- 2. LEDs ---
	if _has_any(key, ["_led", "led_", "armled", "armglow", "bellyglow", "glowring", "nav_red", "nav_green", "beacon", "status_light"]) \
			or bool(mat_info["emissive"]):
		return "leds"

	# --- 3. Prop guards / ducts (check before propellers because "propguard" contains "prop") ---
	if _has_any(key, ["_duct", "duct_", "propguard", "prop_guard", "guard_ring", "shroud"]):
		return "prop_guards"

	# --- 4. Propellers (tips, front, rear) ---
	var is_motor_bell := _has_any(mname, ["motor_bell", "newmotorbell", "_bell", "stator"]) or mname.begins_with("motor_")
	if not is_motor_bell and _has_any(full_key, ["propeller", "newpropmesh", "_blade", "fan_prop", "frontprop", "rearprop", "prop_0", "prop_1", "prop_2", "prop_3", "rotor", "spinner"]):
		if _has_any(mname, ["_tips", "_tip_", "tipcap"]):
			return "propellers_tips"
		if _has_any(full_key, ["_fl", "_fr", "frontprop", "prop_00", "prop_01", "propeller_0", "propeller_1"]):
			return "propellers_front"
		if _has_any(full_key, ["_bl", "_br", "rearprop", "prop_02", "prop_03", "propeller_rear"]):
			return "propellers_rear"
		return "propellers_front" if local_center.z <= z_mid else "propellers_rear"

	# --- 5. Motors ---
	if _has_any(full_key, ["motor", "bell", "turbine", "nozzle", "stator"]):
		return "motors"

	# --- 6. Battery strap & Battery ---
	if _has_any(key, ["strap", "velcro"]) and not key.contains("buckle"):
		return "battery_strap"
	if _has_any(key, ["battery", "batt_", "lipo", "pack_cell"]):
		return "battery"

	# --- 7. Camera housing ---
	if _has_any(key, ["cam", "gopro", "gimbal", "hood", "visor", "thermal", "turret_head"]):
		return "camera_housing"
	if is_uman and mname.ends_with("_dark"):
		return "camera_housing"

	# --- 8. Antenna / VTX / GPS / ELRS ---
	if _has_any(key, ["ant", "vtx", "elrs", "gps", "crossfire", "sma", "mast", "skylink", "starlink", "gnss"]):
		return "antenna"

	# --- 9. Landing gear ---
	if _has_any(key, ["skid", "gearleg", "landing", "wheel", "foot", "feet", "leg_"]):
		return "landing_gear"

	# --- 10. Hardware (standoffs, buckles, screws, machined alloy) ---
	if _has_any(key, ["_metal", "buckle", "standoff", "bolt", "screw", "nut", "machined_alloy", "alloy_panel", "gun_steel", "steel", "titanium", "shaft", "hinge"]):
		return "hardware"

	# --- 11. Uman freestyle primary accent canopy/plates ---
	if is_uman and mname.ends_with("_accent"):
		return "body_primary"

	# --- 12. Accents & TPU ---
	if _has_any(key, ["accent", "safety_orange", "red_anodized", "tpu", "bumper", "damper", "stripe", "trim"]):
		return "accent"

	# --- 13. Carbon frame & arms ---
	if _has_any(key, ["carbon", "frame", "arm_", "topplate", "bottomplate", "top_plate", "bottom_plate", "deck", "boom", "spar"]):
		return "frame"

	# --- 14. Primary & Secondary Body ---
	if _has_any(key, ["fuselage", "wing", "canopy", "shell", "composite_white", "military_green", "armour", "hull", "spine", "tailplane", "body"]):
		return "body_primary"
	if _has_any(key, ["composite_grey", "composite_dark", "olive_drab", "plastic", "belly", "fairing"]):
		return "body_secondary"

	# Fallback to frame for structural meshes without explicit tags
	return "frame"


static func _has_any(text: String, tokens: Array[String]) -> bool:
	for tok in tokens:
		if text.contains(tok):
			return true
	return false
