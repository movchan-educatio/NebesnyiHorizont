class_name DroneWearDefinition
extends RefCounted

## Data-driven Wear, Dirt & Flight Grime presets and zone multipliers for DRONE WORKSHOP (Stage 8-D).
## Supports 5 canonical wear presets (Factory New, Light Wear, Used, Dusty, Scratched),
## 4 realistic dust/dirt tints, per-zone physical sensitivity (props scratch more, belly gets
## dustier, TPU scuffs, protected optics & copper stay spotless), and CLEAN DRONE reset.

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

const PRESET_ORDER: Array[String] = [
	"factory_new",
	"light_wear",
	"used",
	"dusty",
	"scratched",
]

const PRESET_META := {
	"factory_new": {
		"ua": "Як новий",
		"en": "Factory New",
		"desc_ua": "Ідеально чистий заводський стан без пилу й подряпин.",
		"desc_en": "Spotless showroom finish with zero wear or dust.",
		"wear": 0.0,
		"dirt": 0.0,
		"scratch": 0.0,
	},
	"light_wear": {
		"ua": "Легкий знос",
		"en": "Light Wear",
		"desc_ua": "Легкі сліди кількох тренувальних батарей на гранях і кінчиках гвинтів.",
		"desc_en": "Subtle marks from a few packs on exposed edges and prop tips.",
		"wear": 0.28,
		"dirt": 0.16,
		"scratch": 0.24,
	},
	"used": {
		"ua": "Польовий",
		"en": "Used",
		"desc_ua": "Реалістичні потертості рами, наклейок, батареї та помірний пил.",
		"desc_en": "Lived-in freestyle wear across frame edges, stickers, battery & light dust.",
		"wear": 0.58,
		"dirt": 0.44,
		"scratch": 0.54,
	},
	"dusty": {
		"ua": "Запилений",
		"en": "Dusty",
		"desc_ua": "Щільний шар пилу та бруду на рамі й днищі після низьких польотів біля землі.",
		"desc_en": "Heavy ground dust & field grime across arms, underside and battery pack.",
		"wear": 0.34,
		"dirt": 0.86,
		"scratch": 0.28,
	},
	"scratched": {
		"ua": "Подряпаний",
		"en": "Scratched",
		"desc_ua": "Інтенсивні подряпини на пропелерах, захисті, TPU-бамперах і променях.",
		"desc_en": "Heavy freestyle scuffs and fine scratches on props, guards, TPU & arms.",
		"wear": 0.82,
		"dirt": 0.26,
		"scratch": 0.92,
	},
}

const DIRT_TINT_ORDER: Array[String] = ["earth_dust", "desert_sand", "urban_soot", "mud_clay"]

const DIRT_TINTS := {
	"earth_dust": {"ua": "Польовий пил", "en": "Field Dust", "hex": "#74624E"},
	"desert_sand": {"ua": "Пісок", "en": "Dry Sand", "hex": "#B59C73"},
	"urban_soot": {"ua": "Міський пил", "en": "Urban Grit", "hex": "#4A4E54"},
	"mud_clay": {"ua": "Бруд / глина", "en": "Wet Mud", "hex": "#4D3928"},
}

## Per-zone physical sensitivity: Vector3(edge_wear_mult, dirt_mult, scratch_mult)
## Reflects authentic FPV wear: propellers & guards scratch heavily, belly & landing gear catch
## the most dust, TPU bumpers scuff on impacts, battery shows strap/pack handling wear.
const ZONE_WEAR_MULT := {
	"frame": Vector3(1.15, 1.15, 1.00),
	"body_primary": Vector3(1.10, 0.92, 0.95),
	"body_secondary": Vector3(1.05, 1.35, 1.05),
	"accent": Vector3(1.25, 1.05, 1.28),
	"prop_guards": Vector3(1.30, 1.10, 1.50),
	"motors": Vector3(0.95, 0.72, 0.85),
	"propellers_front": Vector3(1.15, 0.65, 1.65),
	"propellers_rear": Vector3(1.15, 0.65, 1.65),
	"propellers_tips": Vector3(1.35, 0.55, 1.80),
	"battery": Vector3(1.10, 1.05, 0.90),
	"battery_strap": Vector3(0.90, 1.25, 0.45),
	"camera_housing": Vector3(1.05, 0.85, 0.95),
	"antenna": Vector3(0.95, 0.75, 0.90),
	"landing_gear": Vector3(1.25, 1.55, 1.35),
	"hardware": Vector3(0.75, 0.65, 0.80),
}


static func make_default_wear() -> Dictionary:
	return {
		"preset": "factory_new",
		"wear_amount": 0.0,
		"dirt_amount": 0.0,
		"scratch_amount": 0.0,
		"flight_grime": 0.0,
		"dirt_tint": "#74624E",
	}


static func make_preset_wear(preset_id: String, current_tint: String = "#74624E",
		keep_flight_grime: float = 0.0) -> Dictionary:
	var pid := preset_id.strip_edges().to_lower()
	if not PRESET_META.has(pid):
		pid = "factory_new"
	var m: Dictionary = PRESET_META[pid]
	var tint := PaletteScript.normalize_hex(current_tint)
	if tint.is_empty():
		tint = "#74624E"
	return {
		"preset": pid,
		"wear_amount": float(m["wear"]),
		"dirt_amount": float(m["dirt"]),
		"scratch_amount": float(m["scratch"]),
		"flight_grime": 0.0 if pid == "factory_new" else clampf(keep_flight_grime, 0.0, 1.0),
		"dirt_tint": tint,
	}


static func sanitize_wear(raw: Variant) -> Dictionary:
	var base := make_default_wear()
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	var pid := str(d.get("preset", "factory_new")).strip_edges().to_lower()
	if not PRESET_META.has(pid) and pid != "custom":
		pid = "custom"
	var w := clampf(float(d.get("wear_amount", 0.0)), 0.0, 1.0)
	var dr := clampf(float(d.get("dirt_amount", 0.0)), 0.0, 1.0)
	var sc := clampf(float(d.get("scratch_amount", 0.0)), 0.0, 1.0)
	var fg := clampf(float(d.get("flight_grime", 0.0)), 0.0, 1.0)
	var tint := PaletteScript.normalize_hex(str(d.get("dirt_tint", base["dirt_tint"])))
	if tint.is_empty():
		tint = str(base["dirt_tint"])
	if w < 0.005 and dr < 0.005 and sc < 0.005 and fg < 0.005:
		pid = "factory_new"
		w = 0.0
		dr = 0.0
		sc = 0.0
		fg = 0.0
	return {
		"preset": pid,
		"wear_amount": w,
		"dirt_amount": dr,
		"scratch_amount": sc,
		"flight_grime": fg,
		"dirt_tint": tint,
	}


static func has_active_wear(wear_dict: Dictionary) -> bool:
	if wear_dict.is_empty():
		return false
	var total := float(wear_dict.get("wear_amount", 0.0)) \
			+ float(wear_dict.get("dirt_amount", 0.0)) \
			+ float(wear_dict.get("scratch_amount", 0.0)) \
			+ float(wear_dict.get("flight_grime", 0.0))
	return total > 0.005


static func get_preset_label(preset_id: String, english: bool = false) -> String:
	var key := preset_id.strip_edges().to_lower()
	if key == "custom":
		return "Custom" if english else "Власний"
	var meta: Dictionary = PRESET_META.get(key, PRESET_META["factory_new"])
	return str(meta["en" if english else "ua"])


static func get_preset_description(preset_id: String, english: bool = false) -> String:
	var key := preset_id.strip_edges().to_lower()
	if key == "custom":
		return "Custom wear, dirt & scratch balance." if english else "Індивідуальний баланс потертостей, пилу й подряпин."
	var meta: Dictionary = PRESET_META.get(key, PRESET_META["factory_new"])
	return str(meta["desc_en" if english else "desc_ua"])


static func get_dirt_tint_label(tint_id: String, english: bool = false) -> String:
	var meta: Dictionary = DIRT_TINTS.get(tint_id, DIRT_TINTS["earth_dust"])
	return str(meta["en" if english else "ua"])


static func get_zone_wear_mult(zone_id: String) -> Vector3:
	if ZONE_WEAR_MULT.has(zone_id):
		return ZONE_WEAR_MULT[zone_id] as Vector3
	return Vector3.ONE
