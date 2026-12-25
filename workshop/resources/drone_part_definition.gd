class_name DronePartDefinition
extends Resource

## Data-driven Modular Part Definition & Catalog for DRONE WORKSHOP (Stage 5, Sections 11-16).
## Covers:
##   - Frames (7 compatible frame styles with mount-point layout descriptors)
##   - Propellers (5 blade configs: Stock, 2/3/4/5-blade + 7 propeller material presets)
##   - Motors (4 brushless stator/bell designs with strict copper winding isolation)
##   - Batteries (4 FPV packs with real capacity/voltage/weight + 5 SVG factory label themes)
##   - Cameras (4 FPV camera housings with tilt & protected dark optical lens)
##   - Antennas (5 VTX / ELRS antenna rigs)
##   - Accessories (8 toggleable freestyle add-ons: prop guards, TPU bumpers, arm guards,
##     landing gear, action cam mount, aero turtle fin, cable clips, personal nameplate)

@export var id: String = ""
@export var category: String = "frame"
@export var part_style: String = "stock"
@export var name_ua: String = ""
@export var name_en: String = ""
@export var desc_ua: String = ""
@export var desc_en: String = ""
@export var mesh_source: String = "stock"
@export var blade_count: int = 0
@export var diameter_mult: float = 1.0
@export var paint_zones: Array[String] = []
@export var allowed_materials: Array[String] = []
@export var compatible_classes: Array[String] = ["all"]
@export var min_prop_inch: float = 0.0
@export var max_prop_inch: float = 36.0
@export var max_battery_g: float = 2000.0
@export var default_color_hex: String = "#16191D"
@export var default_material_id: String = "carbon_matte"
@export var stats: Dictionary = {}
@export var available: bool = true

const PROP_MATERIAL_ORDER: Array[String] = [
	"solid_plastic",
	"matte_plastic",
	"transparent",
	"smoked_transparent",
	"frosted",
	"gradient",
	"carbon_style",
]

const PROP_MATERIALS := {
	"solid_plastic": {
		"ua": "Глянцевий пластик", "en": "Solid Plastic",
		"mat_id": "gloss_paint", "opacity": 1.0, "rough_off": 0.02, "is_gradient": false,
	},
	"matte_plastic": {
		"ua": "Матовий пластик", "en": "Matte Plastic",
		"mat_id": "abs_plastic", "opacity": 1.0, "rough_off": 0.14, "is_gradient": false,
	},
	"transparent": {
		"ua": "Прозорий PC", "en": "Transparent",
		"mat_id": "translucent_plastic", "opacity": 0.44, "rough_off": -0.04, "is_gradient": false,
	},
	"smoked_transparent": {
		"ua": "Димчастий прозорий", "en": "Smoked Transparent",
		"mat_id": "translucent_plastic", "opacity": 0.60, "rough_off": 0.02, "is_gradient": false,
		"darken_tint": 0.42,
	},
	"frosted": {
		"ua": "Матований прозорий", "en": "Frosted",
		"mat_id": "translucent_plastic", "opacity": 0.68, "rough_off": 0.28, "is_gradient": false,
	},
	"gradient": {
		"ua": "Двоколірний градієнт", "en": "Two-Tone Gradient",
		"mat_id": "gloss_paint", "opacity": 1.0, "rough_off": 0.0, "is_gradient": true,
	},
	"carbon_style": {
		"ua": "Карбонові лопаті", "en": "Carbon Style",
		"mat_id": "carbon_gloss", "opacity": 1.0, "rough_off": -0.02, "is_gradient": false,
	},
}

const BATTERY_LABEL_ORDER: Array[String] = [
	"volt_pro", "acro_cell", "hyper_c", "minimal_spec", "clean_wrap"
]

const BATTERY_LABELS := {
	"volt_pro": {"ua": "VOLT PRO 130C", "en": "VOLT PRO 130C", "accent": "#FFE100", "band": "#16191D"},
	"acro_cell": {"ua": "ACRO CELL FPV", "en": "ACRO CELL FPV", "accent": "#FF671D", "band": "#F5F7F8"},
	"hyper_c": {"ua": "HYPER-C RACE", "en": "HYPER-C RACE", "accent": "#00E5FF", "band": "#16191D"},
	"minimal_spec": {"ua": "Мінімал-спека", "en": "Minimal Spec", "accent": "#B9C2CA", "band": "#25282D"},
	"clean_wrap": {"ua": "Чиста термоусадка", "en": "Clean Heat-Shrink", "accent": "#F5F7F8", "band": "#16191D"},
}

static var _catalog: Dictionary = {}      # id -> DronePartDefinition
static var _by_cat: Dictionary = {}       # category -> Array[DronePartDefinition]
static var _thumb_cache: Dictionary = {}  # "id:hex" -> ImageTexture


func get_label(english: bool = false) -> String:
	return name_en if english else name_ua


func get_description(english: bool = false) -> String:
	return desc_en if english else desc_ua


static func get_prop_material_meta(mat_key: String) -> Dictionary:
	return PROP_MATERIALS.get(mat_key, PROP_MATERIALS["solid_plastic"]) as Dictionary


static func get_prop_material_label(mat_key: String, english: bool = false) -> String:
	var m := get_prop_material_meta(mat_key)
	return str(m.get("en" if english else "ua", mat_key))


static func get_battery_label_name(label_id: String, english: bool = false) -> String:
	var m: Dictionary = BATTERY_LABELS.get(label_id, BATTERY_LABELS["volt_pro"])
	return str(m.get("en" if english else "ua", label_id))


static func get_part(part_id: String) -> Resource:
	_ensure_catalog()
	if _catalog.has(part_id):
		return _catalog[part_id] as Resource
	return null


static func has_part(part_id: String) -> bool:
	_ensure_catalog()
	return _catalog.has(part_id)


static func get_parts_for_category(category_id: String) -> Array:
	_ensure_catalog()
	return (_by_cat.get(category_id, []) as Array).duplicate()


static func get_all_parts() -> Array:
	_ensure_catalog()
	return _catalog.values()


static func get_default_part_id(category_id: String) -> String:
	match category_id:
		"frame": return "frame_stock"
		"propellers": return "prop_stock"
		"motors": return "motor_stock"
		"battery": return "batt_stock"
		"camera": return "cam_stock"
		"antenna": return "ant_stock"
		_: return ""


static func _reg(d: Dictionary) -> void:
	var part = new()
	part.id = str(d["id"])
	part.category = str(d["category"])
	part.part_style = str(d.get("style", "stock"))
	part.name_ua = str(d["ua"])
	part.name_en = str(d["en"])
	part.desc_ua = str(d.get("desc_ua", ""))
	part.desc_en = str(d.get("desc_en", ""))
	part.mesh_source = str(d.get("mesh", "procedural:" + part.id))
	part.blade_count = int(d.get("blades", 0))
	part.diameter_mult = float(d.get("d_mult", 1.0))
	for z in d.get("zones", []):
		part.paint_zones.append(str(z))
	for m in d.get("mats", []):
		part.allowed_materials.append(str(m))
	part.compatible_classes.clear()
	for c in d.get("classes", ["all"]):
		part.compatible_classes.append(str(c))
	part.min_prop_inch = float(d.get("min_prop", 0.0))
	part.max_prop_inch = float(d.get("max_prop", 36.0))
	part.max_battery_g = float(d.get("max_batt_g", 2500.0))
	part.default_color_hex = str(d.get("def_col", "#16191D"))
	part.default_material_id = str(d.get("def_mat", "carbon_matte"))
	part.stats = (d.get("stats", {}) as Dictionary).duplicate(true)
	part.available = bool(d.get("available", true))

	_catalog[part.id] = part
	if not _by_cat.has(part.category):
		_by_cat[part.category] = []
	(_by_cat[part.category] as Array).append(part)


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	# ==========================================================================
	# 1. FRAMES (7 modular airframe kits)
	# ==========================================================================
	_reg({
		"id": "frame_stock", "category": "frame", "style": "stock",
		"ua": "Заводська рама", "en": "Factory Frame",
		"desc_ua": "Оригінальна конструкція та геометрія рами обраного дрона.",
		"desc_en": "Original factory carbon layout and geometry for this drone.",
		"mesh": "stock", "classes": ["all"],
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": 0.0, "agility": 0.0, "stability": 0.0, "durability": 0.0},
	})
	_reg({
		"id": "frame_freestyle_x", "category": "frame", "style": "true_x",
		"ua": "Freestyle True-X", "en": "Freestyle True-X",
		"desc_ua": "Класична симетрична 5 мм карбонова X-рама з алюмінієвими стійками для рівного акро.",
		"desc_en": "Symmetrical 5mm carbon True-X chassis with billet standoffs for balanced acro.",
		"mesh": "procedural:frame_true_x", "classes": ["quad"], "min_prop": 2.5, "max_prop": 10.5, "max_batt_g": 650.0,
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": -6.0, "agility": 6.0, "stability": 4.0, "durability": 8.0},
	})
	_reg({
		"id": "frame_deadcat", "category": "frame", "style": "deadcat",
		"ua": "Deadcat Freestyle", "en": "Deadcat Freestyle",
		"desc_ua": "Розведені назад передні промені — чистий кадр без пропелерів у FPV-камері.",
		"desc_en": "Swept front arms keep propellers clear of the wide-angle FPV camera view.",
		"mesh": "procedural:frame_deadcat", "classes": ["quad"], "min_prop": 3.0, "max_prop": 10.5, "max_batt_g": 700.0,
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": 8.0, "agility": -2.0, "stability": 10.0, "durability": 6.0},
	})
	_reg({
		"id": "frame_racing_ul", "category": "frame", "style": "racing",
		"ua": "Lightweight Racing", "en": "Lightweight Racing",
		"desc_ua": "Ультралегкі вузькі промені та низькопрофільний корпус для максимального прискорення.",
		"desc_en": "Ultra-slim aero arms and low-profile pod built for peak acceleration.",
		"mesh": "procedural:frame_racing", "classes": ["quad"], "min_prop": 2.5, "max_prop": 8.5, "max_batt_g": 320.0,
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": -28.0, "agility": 14.0, "stability": -4.0, "durability": -8.0},
	})
	_reg({
		"id": "frame_reinforced", "category": "frame", "style": "reinforced",
		"ua": "Reinforced Freestyle", "en": "Reinforced Freestyle",
		"desc_ua": "Посилені 6 мм промені з розпірками для жорсткого бандо-фрістайлу та бетонних парків.",
		"desc_en": "Braced 6mm carbon arms and double plates engineered for bando freestyle impacts.",
		"mesh": "procedural:frame_reinforced", "classes": ["quad"], "min_prop": 3.0, "max_prop": 11.0, "max_batt_g": 950.0,
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": 34.0, "agility": -5.0, "stability": 6.0, "durability": 24.0},
	})
	_reg({
		"id": "frame_cinewhoop", "category": "frame", "style": "cinewhoop",
		"ua": "Cinewhoop Ducted", "en": "Cinewhoop Ducted",
		"desc_ua": "Інтегровані аеродинамічні кільця-дакти для близьких кіно-прольотів та приміщень.",
		"desc_en": "Integrated aerodynamic prop ducts for proximity cinematic flying and indoor lines.",
		"mesh": "procedural:frame_cinewhoop", "classes": ["quad"], "min_prop": 2.0, "max_prop": 5.5, "max_batt_g": 300.0,
		"zones": ["frame", "prop_guards", "body_primary"],
		"stats": {"weight_g": 24.0, "agility": -8.0, "stability": 16.0, "durability": 20.0},
	})
	_reg({
		"id": "frame_longrange", "category": "frame", "style": "long_range",
		"ua": "Long Range Stretched-X", "en": "Long Range Stretched-X",
		"desc_ua": "Подовжена база під великі Li-Ion збірки та стабільний крейсерський політ.",
		"desc_en": "Elongated stretched-X bay built for long-range packs and locked-in cruise stability.",
		"mesh": "procedural:frame_longrange", "classes": ["quad"], "min_prop": 4.5, "max_prop": 11.0, "max_batt_g": 1200.0,
		"zones": ["frame", "body_primary", "hardware"],
		"stats": {"weight_g": 18.0, "agility": -4.0, "stability": 14.0, "durability": 10.0},
	})

	# ==========================================================================
	# 2. PROPELLERS (Stock + 2 / 3 / 4 / 5 Blade Airfoils with CW/CCW twist)
	# ==========================================================================
	_reg({
		"id": "prop_stock", "category": "propellers", "style": "stock",
		"ua": "Заводські пропелери", "en": "Factory Propellers",
		"desc_ua": "Рідні лопаті, підібрані під баланс і тягу цього дрона.",
		"desc_en": "Original factory propeller set matched to this airframe.",
		"mesh": "stock", "blades": 0, "classes": ["all"],
		"zones": ["propellers_front", "propellers_rear", "propellers_tips"],
		"stats": {"weight_g": 0.0, "thrust_mult": 1.0, "speed_delta": 0.0, "agility": 0.0, "stability": 0.0},
	})
	_reg({
		"id": "prop_2blade_speed", "category": "propellers", "style": "2blade",
		"ua": "2-лопатеві Speed", "en": "2-Blade Speed",
		"desc_ua": "Мінімальний опір повітря, висока максимальна швидкість та економія заряду.",
		"desc_en": "Low drag bi-blade airfoils for top speed bursts and efficient cruise.",
		"mesh": "procedural:prop_2blade", "blades": 2, "classes": ["quad", "hex", "vtol", "wing"],
		"zones": ["propellers_front", "propellers_rear", "propellers_tips"],
		"stats": {"weight_g": -5.0, "thrust_mult": 0.96, "speed_delta": 10.0, "agility": 4.0, "stability": -4.0},
	})
	_reg({
		"id": "prop_3blade_acro", "category": "propellers", "style": "3blade",
		"ua": "3-лопатеві Acro Freestyle", "en": "3-Blade Acro Freestyle",
		"desc_ua": "Золотий стандарт фрістайлу: чітке гальмування в повітрі та плавний propwash.",
		"desc_en": "Freestyle benchmark tri-blades with crisp mid-throttle authority and clean propwash.",
		"mesh": "procedural:prop_3blade", "blades": 3, "classes": ["quad", "hex", "vtol"],
		"zones": ["propellers_front", "propellers_rear", "propellers_tips"],
		"stats": {"weight_g": 0.0, "thrust_mult": 1.04, "speed_delta": 3.0, "agility": 8.0, "stability": 4.0},
	})
	_reg({
		"id": "prop_4blade_grip", "category": "propellers", "style": "4blade",
		"ua": "4-лопатеві Freestyle Grip", "en": "4-Blade Freestyle Grip",
		"desc_ua": "Максимальне зчеплення на виході з піке та миттєва тяга на малих обертах.",
		"desc_en": "High-grip quad-blades for instant dive recovery and punchy low-end thrust.",
		"mesh": "procedural:prop_4blade", "blades": 4, "classes": ["quad", "hex"],
		"zones": ["propellers_front", "propellers_rear", "propellers_tips"],
		"stats": {"weight_g": 6.0, "thrust_mult": 1.08, "speed_delta": -4.0, "agility": 6.0, "stability": 10.0},
	})
	_reg({
		"id": "prop_5blade_whoop", "category": "propellers", "style": "5blade",
		"ua": "5-лопатеві Stealth Cine", "en": "5-Blade Stealth Cine",
		"desc_ua": "Тихий 5-лопатевий профіль із м'яким крутним моментом для плавного фрістайлу та cinewhoop.",
		"desc_en": "Quiet five-blade swept profile delivering velvety torque for cinematic lines & ducts.",
		"mesh": "procedural:prop_5blade", "blades": 5, "classes": ["quad", "hex"],
		"zones": ["propellers_front", "propellers_rear", "propellers_tips"],
		"stats": {"weight_g": 10.0, "thrust_mult": 1.06, "speed_delta": -7.0, "agility": 2.0, "stability": 14.0},
	})

	# ==========================================================================
	# 3. MOTORS (4 brushless outrunner designs — copper windings ALWAYS protected!)
	# ==========================================================================
	_reg({
		"id": "motor_stock", "category": "motors", "style": "stock",
		"ua": "Заводські мотори", "en": "Factory Motors",
		"desc_ua": "Штатні безщіткові мотори моделі з природними мідними обмотками.",
		"desc_en": "Stock brushless motors with preserved internal copper stator windings.",
		"mesh": "stock", "classes": ["all"],
		"zones": ["motors"], "def_mat": "anodized_aluminum",
		"stats": {"weight_g": 0.0, "thrust_mult": 1.0, "kv_delta": 0, "durability": 0.0},
	})
	_reg({
		"id": "motor_freestyle_2207", "category": "motors", "style": "2207_open",
		"ua": "Apex 2207 Open-Crown", "en": "Apex 2207 Open-Crown",
		"desc_ua": "Фрезерований дзвін із відкритою короною, фланцевою гайкою та видимими мідними обмотками.",
		"desc_en": "CNC open-crown billet bell, flanged locknut, and exposed copper stator core.",
		"mesh": "procedural:motor_2207", "classes": ["quad", "hex"],
		"zones": ["motors"], "def_mat": "anodized_aluminum",
		"stats": {"weight_g": -4.0, "thrust_mult": 1.05, "kv_delta": 120, "durability": 6.0},
	})
	_reg({
		"id": "motor_race_2306", "category": "motors", "style": "2306_aero",
		"ua": "Volt 2306 Aero-Slot", "en": "Volt 2306 Aero-Slot",
		"desc_ua": "Полегшений ротор із вентиляційними вікнами та титановою центральною гайкою.",
		"desc_en": "Lightweight slotted rotor bell with high-flow cooling vents and titanium nut.",
		"mesh": "procedural:motor_2306", "classes": ["quad", "hex"],
		"zones": ["motors"], "def_mat": "anodized_aluminum",
		"stats": {"weight_g": -12.0, "thrust_mult": 1.09, "kv_delta": 260, "durability": -2.0},
	})
	_reg({
		"id": "motor_heavy_2807", "category": "motors", "style": "2807_heavy",
		"ua": "Torque 2807 Heavy Duty", "en": "Torque 2807 Heavy Duty",
		"desc_ua": "Широкий статор із ребрами охолодження для високого моменту та довгих польотів.",
		"desc_en": "Wide finned stator housing built for high torque and sustained long-range flights.",
		"mesh": "procedural:motor_2807", "classes": ["quad", "hex"],
		"zones": ["motors"], "def_mat": "brushed_metal",
		"stats": {"weight_g": 42.0, "thrust_mult": 1.14, "kv_delta": -320, "durability": 14.0},
	})

	# ==========================================================================
	# 4. BATTERIES (Real FPV pack specs + heat-shrink + SVG label + strap)
	# ==========================================================================
	_reg({
		"id": "batt_stock", "category": "battery", "style": "stock",
		"ua": "Заводська батарея", "en": "Factory Battery",
		"desc_ua": "Штатний акумулятор дрона з реальними ігровими параметрами.",
		"desc_en": "Stock battery pack using the drone's real flight catalog specs.",
		"mesh": "stock", "classes": ["all"],
		"zones": ["battery", "battery_strap"],
		"stats": {"use_stock": true},
	})
	_reg({
		"id": "batt_4s_1300", "category": "battery", "style": "4s_1300",
		"ua": "4S 1300mAh 120C Light", "en": "4S 1300mAh 120C Light",
		"desc_ua": "Компактна легка LiPo-збірка для юркого паркового фрістайлу та 3–5\" рам.",
		"desc_en": "Compact high-C LiPo pack for snappy lightweight freestyle on 3-5\" frames.",
		"mesh": "procedural:batt_4s_1300", "classes": ["quad", "vtol"],
		"zones": ["battery", "battery_strap"],
		"stats": {"capacity_mah": 1300.0, "voltage_v": 14.8, "cells": 4, "c_rating": 120, "weight_g": 156.0},
	})
	_reg({
		"id": "batt_6s_1300", "category": "battery", "style": "6s_1300",
		"ua": "6S 1300mAh 130C Freestyle", "en": "6S 1300mAh 130C Freestyle",
		"desc_ua": "Стандартний 6S-блок для 5\" фрістайлу: мінімальна просадка напруги на піке.",
		"desc_en": "Standard 6S 5\" freestyle pack with crisp voltage punch and balanced CG.",
		"mesh": "procedural:batt_6s_1300", "classes": ["quad", "hex", "vtol"],
		"zones": ["battery", "battery_strap"],
		"stats": {"capacity_mah": 1300.0, "voltage_v": 22.2, "cells": 6, "c_rating": 130, "weight_g": 215.0},
	})
	_reg({
		"id": "batt_6s_4500", "category": "battery", "style": "6s_4500",
		"ua": "6S 4500mAh Li-Ion Endurance", "en": "6S 4500mAh Li-Ion Endurance",
		"desc_ua": "Велика збірка 21700 для далеких маршрутів (потрібна рама 5\"+).",
		"desc_en": "High-capacity 21700 endurance pack for long-range cruising (5\"+ frames).",
		"mesh": "procedural:batt_6s_4500", "classes": ["quad", "hex", "vtol", "wing"],
		"min_prop": 4.8,
		"zones": ["battery", "battery_strap"],
		"stats": {"capacity_mah": 4500.0, "voltage_v": 22.2, "cells": 6, "c_rating": 45, "weight_g": 460.0},
	})

	# ==========================================================================
	# 5. CAMERAS (4 FPV housings — optical glass lens NEVER painted!)
	# ==========================================================================
	_reg({
		"id": "cam_stock", "category": "camera", "style": "stock",
		"ua": "Заводська FPV-камера", "en": "Factory FPV Camera",
		"desc_ua": "Штатний модуль камери із захищеною оптикою лінзи.",
		"desc_en": "Stock camera module with protected anti-reflective optical lens.",
		"mesh": "stock", "classes": ["all"],
		"zones": ["camera_housing"],
		"stats": {"weight_g": 0.0, "fov_deg": 0.0},
	})
	_reg({
		"id": "cam_micro_fpv", "category": "camera", "style": "micro_19mm",
		"ua": "Micro 19mm Freestyle", "en": "Micro 19mm Freestyle",
		"desc_ua": "Класична 19 мм фрістайл-камера в легкому алюмінієвому корпусі з ширококутною лінзою.",
		"desc_en": "Classic 19mm freestyle cam in a milled housing with wide-angle glass optics.",
		"mesh": "procedural:cam_micro", "classes": ["quad", "hex", "vtol"],
		"zones": ["camera_housing"],
		"stats": {"weight_g": -2.0, "fov_deg": 112.0},
	})
	_reg({
		"id": "cam_hd_digital", "category": "camera", "style": "hd_digital",
		"ua": "HD Digital O3 Module", "en": "HD Digital O3 Module",
		"desc_ua": "Цифровий HD-модуль із ребрами охолодження, металевим кільцем і великою оптикою.",
		"desc_en": "Digital HD unit with finned heatsink shell, alloy bezel ring, and large lens.",
		"mesh": "procedural:cam_hd", "classes": ["quad", "hex", "vtol"],
		"zones": ["camera_housing"],
		"stats": {"weight_g": 12.0, "fov_deg": 122.0},
	})
	_reg({
		"id": "cam_cine_mini", "category": "camera", "style": "cine_hood",
		"ua": "Cine Hood Pro", "en": "Cine Hood Pro",
		"desc_ua": "Світлосильна камера з блендою від засвітів і посиленою TPU-кліткою.",
		"desc_en": "Low-light freestyle camera with angled sun hood and reinforced TPU guard.",
		"mesh": "procedural:cam_cine", "classes": ["quad", "hex", "vtol"],
		"zones": ["camera_housing"],
		"stats": {"weight_g": 7.0, "fov_deg": 106.0},
	})

	# ==========================================================================
	# 6. ANTENNAS (5 VTX / ELRS antenna rigs)
	# ==========================================================================
	_reg({
		"id": "ant_stock", "category": "antenna", "style": "stock",
		"ua": "Заводська антена", "en": "Factory Antenna",
		"desc_ua": "Оригінальна антена VTX та приймача обраного дрона.",
		"desc_en": "Original factory VTX & receiver antenna assembly.",
		"mesh": "stock", "classes": ["all"],
		"zones": ["antenna"],
		"stats": {"weight_g": 0.0, "stability": 0.0},
	})
	_reg({
		"id": "ant_lollipop", "category": "antenna", "style": "lollipop",
		"ua": "Stubby Lollipop RHCP", "en": "Stubby Lollipop RHCP",
		"desc_ua": "Компактна ударостійка антена-грибок із захисним ковпачком для паркового фрістайлу.",
		"desc_en": "Compact crash-resistant stubby lollipop RHCP for tight freestyle lines.",
		"mesh": "procedural:ant_lollipop", "classes": ["quad", "hex", "vtol"],
		"zones": ["antenna"],
		"stats": {"weight_g": -2.0, "stability": 2.0},
	})
	_reg({
		"id": "ant_long_vtx", "category": "antenna", "style": "long_vtx",
		"ua": "Long-Range Mast VTX", "en": "Long-Range Mast VTX",
		"desc_ua": "Висока винесена щогла VTX із захистом від перекриття батареєю на розворотах.",
		"desc_en": "Elevated high-gain VTX mast preventing battery signal shadowing on rollbacks.",
		"mesh": "procedural:ant_long", "classes": ["quad", "hex", "vtol", "wing"],
		"zones": ["antenna"],
		"stats": {"weight_g": 6.0, "stability": 5.0},
	})
	_reg({
		"id": "ant_dual_diversity", "category": "antenna", "style": "dual_vtx",
		"ua": "Dual Diversity V-Pair", "en": "Dual Diversity V-Pair",
		"desc_ua": "Подвійна V-подібна HD-антена для чистого відео в будь-якому положенні акро.",
		"desc_en": "Twin angled V-diversity HD antennas keeping signal crisp through inverted flips.",
		"mesh": "procedural:ant_dual", "classes": ["quad", "hex", "vtol"],
		"zones": ["antenna"],
		"stats": {"weight_g": 9.0, "stability": 7.0},
	})
	_reg({
		"id": "ant_immortal_t", "category": "antenna", "style": "immortal_t",
		"ua": "ELRS T-Dipole + Stubby", "en": "ELRS T-Dipole + Stubby",
		"desc_ua": "Горизонтальний Т-диполь радіоканалу в парі з коротким VTX-ковпачком.",
		"desc_en": "Horizontal ELRS T-dipole paired with a low-profile stubby VTX cap.",
		"mesh": "procedural:ant_immortal", "classes": ["quad", "hex", "vtol"],
		"zones": ["antenna"],
		"stats": {"weight_g": 3.0, "stability": 4.0},
	})

	# ==========================================================================
	# 7. ACCESSORIES (8 toggleable modular freestyle add-ons)
	# ==========================================================================
	_reg({
		"id": "acc_prop_guards", "category": "accessories", "style": "prop_guards",
		"ua": "Захист пропелерів", "en": "Propeller Guards",
		"desc_ua": "Чотири легкі захисні дуги навколо кожного ротора без перетину з лопатями.",
		"desc_en": "Four lightweight impact rings cleanly cleared around every rotor arc.",
		"mesh": "procedural:acc_prop_guards", "classes": ["quad"], "max_prop": 8.5,
		"zones": ["prop_guards"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 26.0, "agility": -5.0, "stability": 4.0, "durability": 18.0},
	})
	_reg({
		"id": "acc_tpu_bumpers", "category": "accessories", "style": "tpu_bumpers",
		"ua": "TPU-бампери (ніс/хвіст)", "en": "TPU Nose & Tail Bumpers",
		"desc_ua": "Еластичні матові TPU-відбійники спереду та ззаду для захисту стійок і камери.",
		"desc_en": "Flexible matte TPU nose and rear bumpers protecting camera & standoffs.",
		"mesh": "procedural:acc_tpu_bumpers", "classes": ["quad", "hex"],
		"zones": ["accent"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 12.0, "durability": 12.0},
	})
	_reg({
		"id": "acc_arm_guards", "category": "accessories", "style": "arm_guards",
		"ua": "Захист променів і моторів", "en": "Arm & Motor Skids",
		"desc_ua": "Чотири TPU-накладки під моторами, що гасять удари при жорстких посадках.",
		"desc_en": "Four molded TPU arm-tip skids absorbing concrete landings under each motor.",
		"mesh": "procedural:acc_arm_guards", "classes": ["quad", "hex"],
		"zones": ["accent"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 14.0, "durability": 14.0},
	})
	_reg({
		"id": "acc_landing_gear", "category": "accessories", "style": "landing_gear",
		"ua": "Посадкові ніжки", "en": "Landing Feet",
		"desc_ua": "Амортизаційні гумові опори під рамою для м'якої посадки на будь-яку поверхню.",
		"desc_en": "Rubberized shock-absorbing skids raising the belly safely off rough ground.",
		"mesh": "procedural:acc_landing_gear", "classes": ["quad", "hex"],
		"zones": ["landing_gear"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 10.0, "stability": 3.0, "durability": 6.0},
	})
	_reg({
		"id": "acc_action_cam", "category": "accessories", "style": "action_cam",
		"ua": "Екшн-камера + кріплення", "en": "Top Action Cam Mount",
		"desc_ua": "Фрістайлова 4K екшн-камера на похилому TPU-кріпленні зверху (лінза захищена).",
		"desc_en": "Top-mounted 4K freestyle action cam in an angled TPU cradle (optical lens protected).",
		"mesh": "procedural:acc_action_cam", "classes": ["quad", "hex"], "min_prop": 2.8,
		"zones": ["accent", "camera_housing"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 54.0, "agility": -4.0, "stability": 2.0},
	})
	_reg({
		"id": "acc_aero_fin", "category": "accessories", "style": "aero_fin",
		"ua": "Фрістайл-плавник (Turtle Fin)", "en": "Freestyle Turtle Fin",
		"desc_ua": "Верхній аеродинамічний плавник, що допомагає перевертатися в режимі Turtle Mode.",
		"desc_en": "Top aero fin helping the quad flip upright cleanly during Turtle Mode recovery.",
		"mesh": "procedural:acc_aero_fin", "classes": ["quad"],
		"zones": ["accent"], "def_mat": "tpu_rubber",
		"stats": {"weight_g": 7.0, "stability": 2.0, "durability": 4.0},
	})
	_reg({
		"id": "acc_cable_clips", "category": "accessories", "style": "cable_clips",
		"ua": "Кабельні фіксатори", "en": "Arm Cable Clips",
		"desc_ua": "Акуратні кольорові тримачі силових проводів моторів уздовж променів рами.",
		"desc_en": "Sleek color-matched motor wire retention clips snapped cleanly along each arm.",
		"mesh": "procedural:acc_cable_clips", "classes": ["quad", "hex"],
		"zones": ["accent"], "def_mat": "abs_plastic",
		"stats": {"weight_g": 3.0, "durability": 2.0},
	})
	_reg({
		"id": "acc_nameplate", "category": "accessories", "style": "nameplate",
		"ua": "Персональна табличка", "en": "Pilot Nameplate",
		"desc_ua": "Декоративна табличка з позивним пілота на верхній або задній частині рами.",
		"desc_en": "Custom anodized pilot callsign nameplate mounted cleanly on the frame.",
		"mesh": "procedural:acc_nameplate", "classes": ["all"],
		"zones": ["hardware"], "def_mat": "anodized_aluminum",
		"stats": {"weight_g": 4.0},
	})


## Lightweight cached vector thumbnail for every modular part (ZERO SubViewports!).
static func get_part_thumbnail(part_id: String, accent_col: Color = Color("FFE100")) -> ImageTexture:
	_ensure_catalog()
	var hex := accent_col.to_html(false)
	var key := "%s:%s" % [part_id, hex]
	if _thumb_cache.has(key):
		return _thumb_cache[key] as ImageTexture
	var part := get_part(part_id) as DronePartDefinition
	var style := part.part_style if part != null else "stock"
	var cat := part.category if part != null else "frame"
	var acc := "#" + hex
	var svg_inner := _build_thumbnail_svg(cat, style, acc)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">%s</svg>' % svg_inner
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
	img.fix_alpha_edges()
	var tex := ImageTexture.create_from_image(img)
	if _thumb_cache.size() > 96:
		_thumb_cache.clear()
	_thumb_cache[key] = tex
	return tex


static func _build_thumbnail_svg(cat: String, style: String, acc: String) -> String:
	var stroke := "#eae7df"
	match cat:
		"frame":
			match style:
				"deadcat":
					return '<path fill="none" stroke="%s" stroke-width="4.5" stroke-linecap="round" d="M12 18 L32 32 L52 18 M18 52 L32 32 L46 52"/><rect x="25" y="20" width="14" height="24" rx="4" fill="%s"/><circle cx="12" cy="18" r="4" fill="%s"/><circle cx="52" cy="18" r="4" fill="%s"/><circle cx="18" cy="52" r="4" fill="%s"/><circle cx="46" cy="52" r="4" fill="%s"/>' % [stroke, acc, acc, acc, acc, acc]
				"cinewhoop":
					return '<circle cx="18" cy="18" r="11" fill="none" stroke="%s" stroke-width="4"/><circle cx="46" cy="18" r="11" fill="none" stroke="%s" stroke-width="4"/><circle cx="18" cy="46" r="11" fill="none" stroke="%s" stroke-width="4"/><circle cx="46" cy="46" r="11" fill="none" stroke="%s" stroke-width="4"/><rect x="25" y="24" width="14" height="16" rx="3" fill="%s"/>' % [acc, acc, acc, acc, stroke]
				"reinforced":
					return '<path fill="none" stroke="%s" stroke-width="6.5" stroke-linecap="round" d="M14 14 L50 50 M50 14 L14 50"/><rect x="21" y="21" width="22" height="22" rx="4" fill="%s" stroke="%s" stroke-width="2"/>' % [stroke, acc, stroke]
				"long_range":
					return '<path fill="none" stroke="%s" stroke-width="4.5" stroke-linecap="round" d="M10 20 L32 32 L54 20 M14 52 L32 32 L50 52"/><rect x="25" y="14" width="14" height="36" rx="4" fill="%s"/>' % [stroke, acc]
				_:
					return '<path fill="none" stroke="%s" stroke-width="4.5" stroke-linecap="round" d="M14 14 L50 50 M50 14 L14 50"/><rect x="24" y="22" width="16" height="20" rx="4" fill="%s"/><circle cx="14" cy="14" r="4" fill="%s"/><circle cx="50" cy="14" r="4" fill="%s"/><circle cx="14" cy="50" r="4" fill="%s"/><circle cx="50" cy="50" r="4" fill="%s"/>' % [stroke, acc, stroke, stroke, stroke, stroke]
		"propellers":
			var n := 3
			if style == "2blade": n = 2
			elif style == "4blade": n = 4
			elif style == "5blade": n = 5
			var s := ""
			for i in range(n):
				var deg := 360.0 * float(i) / float(n)
				s += '<ellipse cx="32" cy="15" rx="5.5" ry="13" fill="%s" transform="rotate(%.1f 32 32)"/>' % [stroke if i % 2 == 0 else acc, deg]
			s += '<circle cx="32" cy="32" r="6" fill="#101318" stroke="%s" stroke-width="2.5"/>' % acc
			return s
		"motors":
			return '<rect x="16" y="22" width="32" height="26" rx="5" fill="%s" stroke="%s" stroke-width="2.5"/><rect x="22" y="28" width="20" height="10" rx="2" fill="#b66b43"/><rect x="26" y="13" width="12" height="10" rx="2" fill="%s"/><rect x="29" y="8" width="6" height="6" rx="1" fill="%s"/>' % ["#25282d", stroke, acc, stroke]
		"battery":
			return '<rect x="12" y="18" width="40" height="28" rx="5" fill="#1e252e" stroke="%s" stroke-width="2.5"/><rect x="15" y="24" width="34" height="8" fill="%s"/><rect x="22" y="14" width="6" height="36" fill="%s" fill-opacity="0.8"/><rect x="38" y="14" width="6" height="36" fill="%s" fill-opacity="0.8"/>' % [stroke, acc, stroke, stroke]
		"camera":
			return '<rect x="14" y="16" width="36" height="32" rx="6" fill="#1e252e" stroke="%s" stroke-width="2.5"/><circle cx="32" cy="32" r="11" fill="#0d1320" stroke="%s" stroke-width="3"/><circle cx="29" cy="29" r="3" fill="#63d9ff" fill-opacity="0.75"/>' % [stroke, acc]
		"antenna":
			if style == "dual_vtx":
				return '<line x1="28" y1="52" x2="18" y2="20" stroke="%s" stroke-width="3.5" stroke-linecap="round"/><line x1="36" y1="52" x2="46" y2="20" stroke="%s" stroke-width="3.5" stroke-linecap="round"/><circle cx="18" cy="18" r="6" fill="%s"/><circle cx="46" cy="18" r="6" fill="%s"/>' % [stroke, stroke, acc, acc]
			return '<line x1="32" y1="54" x2="32" y2="22" stroke="%s" stroke-width="4" stroke-linecap="round"/><circle cx="32" cy="18" r="9" fill="%s" stroke="%s" stroke-width="2"/>' % [stroke, acc, stroke]
		_:
			return '<polygon fill="none" stroke="%s" stroke-width="3.5" points="32,10 52,22 52,42 32,54 12,42 12,22"/><circle cx="32" cy="32" r="8" fill="%s"/>' % [stroke, acc]


static func clear_cache() -> void:
	_thumb_cache.clear()
