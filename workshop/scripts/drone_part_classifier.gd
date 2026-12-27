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
	"paint": ["body_primary", "frame", "accent", "motors", "propellers_front", "propellers_rear", "battery", "battery_strap"],
	"materials": ["frame", "body_primary", "motors", "propellers_front", "accent", "battery_strap", "camera_housing", "hardware"],
	"frame": ["frame", "body_primary", "body_secondary"],
	"propellers": ["propellers_front", "propellers_rear", "propellers_tips", "prop_guards"],
	"motors": ["motors"],
	"battery": ["battery", "battery_strap"],
	"camera": ["camera_housing"],
	"antenna": ["antenna"],
	"lighting": ["leds"],
	"accessories": ["accent", "prop_guards", "landing_gear", "hardware"],
}

const PAINTABLE_ZONE_ORDER: Array[String] = [
	"body_primary",
	"body_secondary",
	"frame",
	"accent",
	"motors",
	"propellers_front",
	"propellers_rear",
	"propellers_tips",
	"prop_guards",
	"camera_housing",
	"battery",
	"battery_strap",
	"antenna",
	"landing_gear",
	"hardware",
]

## Authentic per-zone default PBR finish (Section 8: rubber stays rubber, carbon stays carbon, metal stays metal).
const ZONE_DEFAULT_MATERIALS := {
	"frame": "carbon_matte",
	"body_primary": "satin_paint",
	"body_secondary": "abs_plastic",
	"accent": "tpu_rubber",
	"prop_guards": "abs_plastic",
	"motors": "anodized_aluminum",
	"propellers_front": "satin_paint",
	"propellers_rear": "satin_paint",
	"propellers_tips": "gloss_paint",
	"battery": "matte_paint",
	"battery_strap": "fabric",
	"camera_housing": "abs_plastic",
	"antenna": "tpu_rubber",
	"landing_gear": "tpu_rubber",
	"hardware": "brushed_metal",
	"leds": "gloss_paint",
}

const ZONE_DEFAULT_COLORS := {
	"frame": "#16191D",
	"body_primary": "#F5F7F8",
	"body_secondary": "#343B43",
	"accent": "#FF671D",
	"prop_guards": "#25282D",
	"motors": "#89939D",
	"propellers_front": "#FF671D",
	"propellers_rear": "#25282D",
	"propellers_tips": "#F5F7F8",
	"battery": "#25282D",
	"battery_strap": "#16191D",
	"camera_housing": "#25282D",
	"antenna": "#25282D",
	"landing_gear": "#25282D",
	"hardware": "#B9C2CA",
	"leds": "#00E5FF",
}

## Logical Part Groups for "Group" painting mode (Section 6).
const PAINT_GROUPS := {
	"body_frame": {
		"ua": "Корпус і рама",
		"en": "Body & Frame",
		"zones": ["frame", "body_primary", "body_secondary"],
	},
	"propellers_all": {
		"ua": "Усі пропелери",
		"en": "All Propellers",
		"zones": ["propellers_front", "propellers_rear", "propellers_tips", "prop_guards"],
	},
	"motors_hw": {
		"ua": "Мотори та кріплення",
		"en": "Motors & Hardware",
		"zones": ["motors", "hardware"],
	},
	"accents_tpu": {
		"ua": "Акценти, TPU, антена",
		"en": "Accents, TPU & Antenna",
		"zones": ["accent", "antenna", "landing_gear", "camera_housing"],
	},
	"power_pack": {
		"ua": "Батарея та ремінець",
		"en": "Battery & Strap",
		"zones": ["battery", "battery_strap"],
	},
}

const PAINT_GROUP_ORDER: Array[String] = [
	"body_frame", "propellers_all", "motors_hw", "accents_tpu", "power_pack"
]


static func is_protected_zone(zone_id: String) -> bool:
	return zone_id in PROTECTED_ZONES


static func is_paintable_zone(zone_id: String) -> bool:
	return (not is_protected_zone(zone_id)) and zone_id != "leds" and ZONE_META.has(zone_id)


static func get_zone_default_material(zone_id: String) -> String:
	return str(ZONE_DEFAULT_MATERIALS.get(zone_id, "satin_paint"))


static func get_zone_default_color_hex(zone_id: String) -> String:
	return str(ZONE_DEFAULT_COLORS.get(zone_id, "#F5F7F8"))


static func get_paint_group_label(group_id: String, english: bool = false) -> String:
	var g: Dictionary = PAINT_GROUPS.get(group_id, {})
	if g.is_empty():
		return group_id.capitalize()
	return str(g["en" if english else "ua"])


static func get_paint_group_zones(group_id: String) -> Array[String]:
	var out: Array[String] = []
	var g: Dictionary = PAINT_GROUPS.get(group_id, {})
	for z in g.get("zones", []):
		out.append(str(z))
	return out


static func get_mesh_key(mi: MeshInstance3D, root: Node3D) -> String:
	if mi == null or root == null:
		return ""
	if mi.is_inside_tree() and root.is_inside_tree():
		return str(root.get_path_to(mi))
	var parts: Array[String] = []
	var cur: Node = mi
	while cur != null and cur != root:
		parts.push_front(String(cur.name))
		cur = cur.get_parent()
	return "/".join(parts)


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

	# Capture the authored pose once. Never stop or reposition a live rotor.
	# An idle preview must not move the pattern when a new finish is selected.
	if not model.has_meta("workshop_paint_basis"):
		var rest := {}
		for pivot in model.get_meta("prop_pivots", []):
			if is_instance_valid(pivot) and pivot is Node3D:
				rest[pivot.get_instance_id()] = pivot.basis
		model.set_meta("workshop_paint_basis",rest)
	var local_transforms := {}
	var is_uman := (preset_index >= 10 and preset_index <= 12)
	var meshes: Array[MeshInstance3D] = []
	var z_min := INF
	var z_max := -INF

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var lname := String(mi.name).to_lower()
		if DroneCatalog._is_under_mounted_weapon(mi, model) or mi.has_meta("led_zone") or mi.has_meta("workshop_cosmetic"):
			continue
		if lname == "fpvpropblurdisk" or lname == "volumetricmuzzleflash" or lname == "muzzleflashcore":
			continue
		meshes.append(mi)
		var xf := paint_transform(mi,model)
		local_transforms[mi] = xf
		var local_c: Vector3 = xf * mi.get_aabb().get_center()
		z_min = minf(z_min, local_c.z)
		z_max = maxf(z_max, local_c.z)

	var z_mid := (z_min + z_max) * 0.5 if z_min < z_max else 0.0
	var mesh_keys: Dictionary = {} # MeshInstance3D -> String
	var key_to_mesh: Dictionary = {} # String -> MeshInstance3D
	var mesh_sides: Dictionary = {} # MeshInstance3D -> Dictionary {front_rear, left_right, corner}

	for mi in meshes:
		var xf: Transform3D = local_transforms[mi]
		var local_c: Vector3 = xf * mi.get_aabb().get_center()
		var zone := _classify_mesh(mi, preset_index, is_uman, local_c, z_mid, model, xf.basis)
		mesh_to_zone[mi] = zone
		if not zone_to_meshes.has(zone):
			zone_to_meshes[zone] = []
		(zone_to_meshes[zone] as Array).append(mi)
		var mkey := get_mesh_key(mi, model)
		mesh_keys[mi] = mkey
		key_to_mesh[mkey] = mi
		mesh_sides[mi] = _classify_mesh_side(mi, local_c, z_mid, model)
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
		"mesh_keys": mesh_keys,
		"key_to_mesh": key_to_mesh,
		"mesh_sides": mesh_sides,
		"category_counts": category_counts,
		"protected_count": protected_count,
		"customizable_count": customizable_count,
	}


## Local traversal also works in detached menu previews. Preserve current
## translations, including custom part offsets, and only freeze animated axes.
static func paint_transform(node: Node3D, root: Node3D) -> Transform3D:
	var rest: Dictionary = root.get_meta("workshop_paint_basis", {})
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			var local := (cur as Node3D).transform
			var key := cur.get_instance_id()
			if rest.has(key):
				local.basis = rest[key]
			xf = local * xf
		cur = cur.get_parent()
	return xf


static func _classify_mesh_side(mi: MeshInstance3D, local_c: Vector3, z_mid: float, root: Node3D) -> Dictionary:
	var pnode := mi.get_parent()
	var pname := String(pnode.name).to_lower() if (pnode != null and pnode != root) else ""
	var local_key := String(mi.name).to_lower() + " " + pname
	var fr := "center"
	var lr := "center"
	if _has_corner_token(local_key, "fl") or _has_any(local_key, ["frontleft", "front_left"]):
		fr = "front"
		lr = "left"
	elif _has_corner_token(local_key, "fr") or _has_any(local_key, ["frontright", "front_right"]):
		fr = "front"
		lr = "right"
	elif _has_corner_token(local_key, "bl") or _has_any(local_key, ["rearleft", "rear_left", "backleft"]):
		fr = "rear"
		lr = "left"
	elif _has_corner_token(local_key, "br") or _has_any(local_key, ["rearright", "rear_right", "backright"]):
		fr = "rear"
		lr = "right"
	else:
		if local_c.z < z_mid - 0.015:
			fr = "front"
		elif local_c.z > z_mid + 0.015:
			fr = "rear"
		if local_c.x < -0.015:
			lr = "left"
		elif local_c.x > 0.015:
			lr = "right"
	var corner := "%s_%s" % [fr, lr] if (fr != "center" and lr != "center") else (fr if fr != "center" else lr)
	return {"front_rear": fr, "left_right": lr, "corner": corner}


## Delimiter-safe corner token check so "_fr" never falsely matches "uman_freestyle_5".
static func _has_corner_token(text: String, corner: String) -> bool:
	var needle := "_" + corner
	var start := 0
	while true:
		var idx := text.find(needle, start)
		if idx < 0:
			return false
		var after_idx := idx + needle.length()
		if after_idx >= text.length():
			return true
		var ch := text.substr(after_idx, 1)
		if ch == "_" or ch == " " or ch == "." or ch == "-":
			return true
		start = after_idx
	return false


## Paint shaders and LED overrides do not carry the GLB material names.
## Always use the original effective materials when a preview is reused.
static func _collect_material_names(mi: MeshInstance3D, snapshot: Dictionary = {}) -> Dictionary:
	var original: Material = snapshot.get("orig_override",mi.material_override)
	var surfaces: Array = snapshot.get("orig_surfaces",[])
	var names := ""
	var is_emissive_led := false
	if original != null:
		names += " " + String(original.resource_name).to_lower()
		if original is BaseMaterial3D:
			var bm := original as BaseMaterial3D
			if bm.emission_enabled and bm.emission_energy_multiplier > 0.45 and not bm.get_meta("uman_accent", false):
				is_emissive_led = true
	elif mi.mesh != null:
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = surfaces[s] if s < surfaces.size() else mi.get_surface_override_material(s)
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


## Separate face and return materials on the three multi-surface wings.
## Selection, modules and the mesh override key still belong to the whole mesh.
static func surface_zone(mi: MeshInstance3D, slot: int, zone: String) -> String:
	if zone == "body_primary" and mi.name in [&"Leleka_Wing", &"Furia_Wing", &"Wing_Main"]:
		var source := mi.mesh.surface_get_material(slot)
		if source and source.resource_name in ["Composite_Belly", "Composite_Dark", "Plastic_MatteBlack"]:
			return "body_secondary"
	return zone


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
		local_center: Vector3, z_mid: float, root: Node3D, local_basis: Basis) -> String:
	var mname := String(mi.name).to_lower()
	var snapshot: Dictionary = root.get_meta("workshop_mat_snapshot", {})
	var mat_info := _collect_material_names(mi, snapshot.get(mi.get_instance_id(),{}))
	var rnames: String = str(mat_info["names"])
	var pnode := mi.get_parent()
	var pname := String(pnode.name).to_lower() if (pnode != null and pnode != root) else ""
	var anc := _ancestor_names(mi, root)
	var key := mname + " " + rnames
	var local_key := mname + " " + pname
	var full_key := key + " " + anc

	# --- 0. Explicit metadata overrides from modular parts ---
	if mi.has_meta("workshop_protected_zone"):
		return str(mi.get_meta("workshop_protected_zone"))

	# --- 0.5 Suspended ordnance / warheads / bombs (preserve authentic ordnance look,
	#     identical to MountedWeaponVisual, instead of painting with lava cracks / ice / camo) ---
	if _is_payload_warhead_mesh(mname):
		return "protected_tech"

	# --- 1. Protected zones (NEVER painted or stickered) ---
	var is_lens_rim := _has_any(key, [
		"lens_ring", "lensring", "lensrim", "lens_rim",
		"lens_barrel", "lensbarrel", "lens_hood", "lenshood",
		"lens_cap", "lenscap", "bezel", "housing", "mount", "collar",
	])
	var is_irst_glass := _has_any(key, ["irst"]) and _has_any(key, ["lens", "glass", "optic"])
	var is_canopy_glass := (_preset_index == 13 and mname == "canopy")
	var is_grim7m_lens := (_preset_index == 1 and mname == "object_8")
	if _preset_index == 1 and mname == "object_2":
		return "protected_tech"
	if is_canopy_glass or is_grim7m_lens or is_irst_glass \
			or (not is_lens_rim and _has_any(key, ["lens", "glass", "optic", "seeker", "pupil", "sensor_glass"])) \
			or _has_any(key, ["lens_glass", "sensor_glass"]):
		return "protected_lens"
	if _has_any(key, ["copper", "winding", "coil", "stator_wire"]):
		return "protected_copper"
	if _has_any(key, ["protected_tech", "motorbase_tech", "pcb", "chip", "mosfet", "wire", "lead", "xt60", "capacitor", "solder", "board_fc", "esc_board", "batt_conn", "conn_batt", "battery_cable", "battery_plug", "arm_cable", "servo_cable"]):
		return "protected_tech"

	# Explicit names take priority over shared material tokens ("Composite_Belly",
	# "Aluminum_Bell") and the small emissive accents on the micro frames.
	if _preset_index in [2,5] and mname == "camera_low_drone_0":
		return "protected_tech" # Lens baked into the same atlas as the camera body.
	if mname in ["leleka_wing","furia_wing","wing_main","chaklun_wing","upgrade_tac_topshroud"]:
		return "body_primary"
	if mname.ends_with("_cable") or mname.begins_with("provod"):
		return "protected_tech"
	if mname.begins_with("battery_buckle") or mname.begins_with("battery_stencil_mark"):
		return "hardware"
	if mname in ["battery_label","battery_stencil_plate"] or mname.begins_with("battery_cell_"):
		return "body_secondary"
	if mname.begins_with("ductlip_"):
		return "accent"
	if mname.begins_with("duct_"):
		return "prop_guards"
	if _preset_index == 3:
		if mname in ["object_113","object_115","object_119","object_121"]:
			return "body_primary"
		if mname == "object_312":
			return "protected_tech" # Single sealed front optic.
		if mname == "object_310":
			return "camera_housing"
		if rnames.strip_edges() == "gold" or mname in ["object_171","object_173","object_175","object_408"]:
			return "protected_tech"
		if rnames.contains("aluminium_gunmetal"):
			return "hardware"
	if _preset_index == 1 and mname in ["object_4","object_6"]:
		return "body_primary"
	if mname.begins_with("izolenta_"):
		return "battery_strap"
	if _preset_index in [14,15] and mname.begins_with("vtx_antenna_"):
		return "antenna"
	if is_uman and mname.begins_with("motor_") and mname.ends_with("_nut"):
		return "hardware"
	# The mounting plate and lower trim are part of the arm, not a rotating shell.
	if _preset_index == 15 and mname.begins_with("motor_") and (mname.ends_with("_mountplate") or mname.ends_with("_base")):
		return "hardware"
	if _preset_index in [13,14,15] and not rnames.contains("led_") and _has_any(mname,["_tip_","_topring"]):
		return "propellers_tips" if "_tip_" in mname else "accent"

	# --- 2. LEDs ---
	# An emissive PBR map can cover the whole GLB. Only infer unnamed emitters on small parts.
	# Never classify red-insulated cables/wires as LEDs just because they reuse a red material.
	if not _has_any(mname, ["cable", "wire"]) and (
			_has_any(key, ["_led", "led_", "armled", "armglow", "bellyglow", "glowring", "nav_red", "nav_green", "beacon", "status_light"])
			or (bool(mat_info["emissive"]) and (local_basis * mi.get_aabb().size).length() < 0.04)):
		return "leds"

	# --- 2.5 Camera mounts/arms before motors so camera tilt arms using Aluminum_Bell
	#     material (Wraith/Komar/Shmel) never get misclassified as motors and pruned! ---
	if _has_any(mname, ["fpv_camera", "cam_", "camera_", "tiltarm", "gimbal", "chaklun_irst", "furia_lensbarrel", "furia_lensring", "noselensring", "seekerbezel"]):
		return "camera_housing"

	# --- 3. Prop guards / ducts (check before propellers because "propguard" contains "prop") ---
	if _has_any(key, ["_duct", "duct_", "propguard", "prop_guard", "guard_ring", "shroud"]):
		return "prop_guards"

	# --- 4. Propellers (tips, front, rear) ---
	# Keep rotor screws, hubs, and composite spinners opaque (hardware/motors/accent)
	# so translucent propeller presets never turn steel bolts or aircraft nose cones into clear plastic.
	if _has_any(mname, ["hubscrew", "hub_screw"]):
		return "hardware"
	if _has_any(mname, ["hublower", "hubupper", "rotor_hub", "prop_hub"]):
		return "motors"
	if _has_any(mname, ["spinner", "rotor_cap"]):
		return "accent"
	var is_motor_bell := _has_any(mname, ["motor_bell", "motorbell", "newmotorbell", "_bell", "stator", "rotor_korpus", "motor_housing", "rotor_housing", "rotor_in"]) or mname.begins_with("motor_")
	if not is_motor_bell and _has_any(full_key, ["propeller", "newpropmesh", "_blade", "fan_prop", "frontprop", "rearprop", "prop_0", "prop_1", "prop_2", "prop_3", "rotor"]):
		if _has_any(mname, ["_tips", "_tip_", "tipcap"]):
			return "propellers_tips"
		if _has_corner_token(local_key, "fl") or _has_corner_token(local_key, "fr") or _has_any(local_key, ["frontprop"]):
			return "propellers_front"
		if _has_corner_token(local_key, "bl") or _has_corner_token(local_key, "br") or _has_any(local_key, ["rearprop", "propeller_rear"]):
			return "propellers_rear"
		# Geometric front (-Z) vs rear (+Z) fallback — accurate across all GLB conventions (Prop_00..03, hex, etc.)
		return "propellers_front" if local_center.z <= z_mid else "propellers_rear"

	# --- 5. Motors ---
	# Use explicit motor/bell tokens so "Composite_Belly" (Leleka_Wing) never matches "bell"!
	if _has_any(full_key, ["motor", "motorbell", "motor_bell", "_bell", "bell_", "turbine", "nozzle", "stator"]):
		return "motors"

	# The exported Grim-7 pack has a damaged Cyrillic prefix. Its material suffix
	# survives export and is unique within this specific airframe.
	if _preset_index == 0 and mname.ends_with("_material_001_0") and local_center.y > 0.0:
		return "battery"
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

	# --- 12.5 Aircraft/VTOL primary aerodynamic surfaces before generic carbon-frame rule
	#     so Wing_Main (Wraith) and Leleka_Wing stay body_primary, not quadcopter frame arms. ---
	if _has_any(mname, ["wing", "fuselage", "tailplane"]):
		return "body_primary"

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


static func _is_payload_warhead_mesh(lower_name: String) -> bool:
	if lower_name == "bomb_rack_beam" or lower_name == "bomb_rack_plate":
		return false
	if lower_name.contains("morkva") or lower_name.contains("provoloka") \
			or lower_name.contains("detonator") or lower_name.contains("warhead") \
			or lower_name.contains("pg7") or lower_name.contains("payloadmesh") \
			or lower_name.contains("bomb_") or lower_name == "bombbay" \
			or lower_name == "bomb_bay" or lower_name == "bomb bay" \
			or lower_name.begins_with("bombbay_"):
		return true
	return false


static func _has_any(text: String, tokens: Array[String]) -> bool:
	for tok in tokens:
		if text.contains(tok):
			return true
	return false
