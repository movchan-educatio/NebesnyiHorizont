class_name DroneMaterialDefinition
extends Resource

## Data-driven PBR coating definition for DRONE WORKSHOP (Section 8 of DRONE_WORKSHOP_PLAN.md).
## Color and material finish are strictly independent: any color from WorkshopPalette or
## custom HSV picker combines cleanly with any of the 15 PBR finishes without muddy dark tinting.

@export var id: String = "satin_paint"
@export var name_ua: String = "Сатин"
@export var name_en: String = "Satin Paint"
@export var short_ua: String = ""
@export var short_en: String = ""
@export var desc_ua: String = "Напівматова преміальна фарба з м'яким шовковим відблиском"
@export var desc_en: String = "Semi-matte premium paint with a silky balanced sheen"
@export var category: String = "paint" # paint | composite | metal | polymer | special

# Core PBR scalars (calibrated baseline, visually tunable)
@export_range(0.0, 1.0) var metallic: float = 0.0
@export_range(0.04, 1.0) var roughness: float = 0.44
@export_range(0.0, 1.0) var specular: float = 0.48
@export_range(0.0, 1.0) var clearcoat: float = 0.12
@export_range(0.02, 1.0) var clearcoat_roughness: float = 0.22

# Neutral detail/normal procedural map selection (from WorkshopTextureLibrary)
# none | micro_grain | carbon_twill | forged_carbon | brushed_metal | abs_grain | tpu_rubber | fabric_weave | metallic_flake
@export var detail_kind: String = "micro_grain"
@export var detail_scale: float = 10.0
@export_range(0.0, 2.0) var detail_normal_strength: float = 0.18
@export_range(0.0, 1.0) var detail_albedo_contrast: float = 0.05
@export_range(0.0, 0.6) var detail_roughness_var: float = 0.06
@export_range(0.0, 1.0) var detail_ao_strength: float = 0.12

# Special surface response flags
@export_range(0.0, 1.0) var weave_aniso_sheen: float = 0.0
@export_range(0.0, 1.0) var flake_strength: float = 0.0
@export_range(0.0, 1.0) var pearl_strength: float = 0.0
@export var default_pearl_hex: String = "#00E5FF"
@export var is_translucent: bool = false
@export_range(0.15, 0.96) var default_opacity: float = 0.56
@export var preserve_source_detail_default: float = 0.28

# Recommended zones (informational badge & smart defaults)
@export var recommended_zones: PackedStringArray = PackedStringArray()

const CATEGORY_ORDER: Array[String] = ["all", "paint", "composite", "metal", "polymer", "special"]
const CATEGORY_META := {
	"all": {"ua": "Усі", "en": "All"},
	"paint": {"ua": "Фарби", "en": "Paint"},
	"composite": {"ua": "Карбон", "en": "Carbon"},
	"metal": {"ua": "Метал", "en": "Metal"},
	"polymer": {"ua": "Пластик / Гума", "en": "Polymer"},
	"special": {"ua": "Спецефекти", "en": "Special"},
}

const MATERIAL_ORDER: Array[String] = [
	"matte_paint",
	"satin_paint",
	"gloss_paint",
	"metallic_paint",
	"pearlescent",
	"carbon_matte",
	"carbon_gloss",
	"forged_carbon",
	"anodized_aluminum",
	"brushed_metal",
	"chrome",
	"abs_plastic",
	"tpu_rubber",
	"translucent_plastic",
	"fabric",
]

# Legacy / shorthand aliases
const ALIASES := {
	"carbon_fiber": "carbon_gloss",
	"carbon": "carbon_matte",
	"matte": "matte_paint",
	"satin": "satin_paint",
	"gloss": "gloss_paint",
	"metallic": "metallic_paint",
	"anodized": "anodized_aluminum",
	"abs": "abs_plastic",
	"tpu": "tpu_rubber",
	"translucent": "translucent_plastic",
	"brushed": "brushed_metal",
}

static var _registry: Dictionary = {}


static func normalize_id(raw_id: String) -> String:
	var key := raw_id.strip_edges().to_lower()
	if ALIASES.has(key):
		key = str(ALIASES[key])
	_ensure_registry()
	if _registry.has(key):
		return key
	return "satin_paint"


static func get_category_label(cat_id: String, english: bool = false) -> String:
	var meta: Dictionary = CATEGORY_META.get(cat_id, {})
	if meta.is_empty():
		return cat_id.capitalize()
	return str(meta["en" if english else "ua"])


static func get_definition(material_id: String) -> Resource:
	_ensure_registry()
	var nid := normalize_id(material_id)
	return _registry[nid] as Resource


static func get_all_definitions() -> Array:
	_ensure_registry()
	var out: Array = []
	for mid in MATERIAL_ORDER:
		out.append(_registry[mid])
	return out


static func get_definitions_by_category(cat_id: String) -> Array:
	_ensure_registry()
	if cat_id == "all" or cat_id.is_empty():
		return get_all_definitions()
	var out: Array = []
	for mid in MATERIAL_ORDER:
		var def = _registry[mid]
		if def.category == cat_id:
			out.append(def)
	return out


func get_label(english: bool = false) -> String:
	return name_en if english else name_ua


func get_short_label(english: bool = false) -> String:
	var s := short_en if english else short_ua
	return s if not s.is_empty() else get_label(english)


func get_description(english: bool = false) -> String:
	return desc_en if english else desc_ua


static func _make(cfg: Dictionary) -> Resource:
	var d = new()
	d.id = str(cfg["id"])
	d.name_ua = str(cfg["name_ua"])
	d.name_en = str(cfg["name_en"])
	d.short_ua = str(cfg.get("short_ua", ""))
	d.short_en = str(cfg.get("short_en", ""))
	d.desc_ua = str(cfg["desc_ua"])
	d.desc_en = str(cfg["desc_en"])
	d.category = str(cfg["category"])
	d.metallic = float(cfg.get("metallic", 0.0))
	d.roughness = float(cfg.get("roughness", 0.45))
	d.specular = float(cfg.get("specular", 0.48))
	d.clearcoat = float(cfg.get("clearcoat", 0.0))
	d.clearcoat_roughness = float(cfg.get("clearcoat_roughness", 0.16))
	d.detail_kind = str(cfg.get("detail_kind", "micro_grain"))
	d.detail_scale = float(cfg.get("detail_scale", 10.0))
	d.detail_normal_strength = float(cfg.get("detail_normal_strength", 0.20))
	d.detail_albedo_contrast = float(cfg.get("detail_albedo_contrast", 0.05))
	d.detail_roughness_var = float(cfg.get("detail_roughness_var", 0.06))
	d.detail_ao_strength = float(cfg.get("detail_ao_strength", 0.14))
	d.weave_aniso_sheen = float(cfg.get("weave_aniso_sheen", 0.0))
	d.flake_strength = float(cfg.get("flake_strength", 0.0))
	d.pearl_strength = float(cfg.get("pearl_strength", 0.0))
	d.default_pearl_hex = str(cfg.get("default_pearl_hex", "#00E5FF"))
	d.is_translucent = bool(cfg.get("is_translucent", false))
	d.default_opacity = float(cfg.get("default_opacity", 0.56))
	d.preserve_source_detail_default = float(cfg.get("preserve_source_detail_default", 0.28))
	var rec: Array = cfg.get("recommended_zones", [])
	var psa := PackedStringArray()
	for z in rec:
		psa.append(str(z))
	d.recommended_zones = psa
	return d


static func _ensure_registry() -> void:
	if not _registry.is_empty():
		return
	var specs: Array[Dictionary] = [
		# 1. MATTE PAINT — Metallic 0.0, Roughness 0.65-0.85, soft highlights
		{
			"id": "matte_paint",
			"name_ua": "Матова фарба",
			"name_en": "Matte Paint",
			"short_ua": "Матова",
			"short_en": "Matte",
			"desc_ua": "Глибока матова емаль без дзеркальних відблисків",
			"desc_en": "Deep flat matte paint with smooth velvety light falloff",
			"category": "paint",
			"metallic": 0.0,
			"roughness": 0.76,
			"specular": 0.34,
			"clearcoat": 0.0,
			"clearcoat_roughness": 0.45,
			"detail_kind": "micro_grain",
			"detail_scale": 14.0,
			"detail_normal_strength": 0.14,
			"detail_albedo_contrast": 0.04,
			"detail_roughness_var": 0.07,
			"detail_ao_strength": 0.10,
			"preserve_source_detail_default": 0.30,
			"recommended_zones": ["body_primary", "body_secondary", "battery", "frame"],
		},
		# 2. SATIN PAINT — Metallic 0.0, Roughness 0.35-0.55, premium silk finish
		{
			"id": "satin_paint",
			"name_ua": "Сатинова фарба",
			"name_en": "Satin Paint",
			"short_ua": "Сатин",
			"short_en": "Satin",
			"desc_ua": "Напівматова автомобільна фарба з преміальним шовковим полиском",
			"desc_en": "Semi-matte automotive finish with a clean silky sheen",
			"category": "paint",
			"metallic": 0.0,
			"roughness": 0.42,
			"specular": 0.50,
			"clearcoat": 0.18,
			"clearcoat_roughness": 0.24,
			"detail_kind": "micro_grain",
			"detail_scale": 16.0,
			"detail_normal_strength": 0.09,
			"detail_albedo_contrast": 0.03,
			"detail_roughness_var": 0.05,
			"detail_ao_strength": 0.08,
			"preserve_source_detail_default": 0.26,
			"recommended_zones": ["body_primary", "body_secondary", "propellers_front", "propellers_rear"],
		},
		# 3. GLOSS PAINT — Metallic 0.0, Roughness 0.12-0.28, crisp IBL reflections
		{
			"id": "gloss_paint",
			"name_ua": "Глянцева фарба",
			"name_en": "Gloss Paint",
			"short_ua": "Глянець",
			"short_en": "Gloss",
			"desc_ua": "Глибокий автомобільний глянець із лаком і чіткими відбиттями студії",
			"desc_en": "Deep high-gloss lacquer with crisp studio reflections",
			"category": "paint",
			"metallic": 0.0,
			"roughness": 0.29,
			"specular": 0.62,
			"clearcoat": 0.92,
			"clearcoat_roughness": 0.06,
			"detail_kind": "micro_grain",
			"detail_scale": 20.0,
			"detail_normal_strength": 0.04,
			"detail_albedo_contrast": 0.015,
			"detail_roughness_var": 0.025,
			"detail_ao_strength": 0.05,
			"preserve_source_detail_default": 0.18,
			"recommended_zones": ["body_primary", "body_secondary", "propellers_tips", "battery"],
		},
		# 4. METALLIC PAINT — Automotive metal flake + clearcoat
		{
			"id": "metallic_paint",
			"name_ua": "Металік",
			"name_en": "Metallic Paint",
			"short_ua": "Металік",
			"short_en": "Metallic",
			"desc_ua": "Автомобільний металік із дрібною металевою іскрою під прозорим лаком",
			"desc_en": "Automotive metallic basecoat with controlled micro-flake sparkle under clearcoat",
			"category": "paint",
			"metallic": 0.56,
			"roughness": 0.26,
			"specular": 0.64,
			"clearcoat": 0.90,
			"clearcoat_roughness": 0.07,
			"detail_kind": "metallic_flake",
			"detail_scale": 24.0,
			"detail_normal_strength": 0.22,
			"detail_albedo_contrast": 0.08,
			"detail_roughness_var": 0.10,
			"detail_ao_strength": 0.08,
			"flake_strength": 0.72,
			"preserve_source_detail_default": 0.20,
			"recommended_zones": ["body_primary", "body_secondary", "motors", "accent"],
		},
		# 5. ANODIZED ALUMINUM — Colored CNC aluminum, Roughness 0.22-0.42
		{
			"id": "anodized_aluminum",
			"name_ua": "Анодований алюміній",
			"name_en": "Anodized Aluminum",
			"short_ua": "Анодований",
			"short_en": "Anodized",
			"desc_ua": "Кольоровий CNC-алюміній з виразними відблисками на гранях",
			"desc_en": "Colored CNC-anodized aluminum with crisp metallic edge highlights",
			"category": "metal",
			"metallic": 0.78,
			"roughness": 0.36,
			"specular": 0.72,
			"clearcoat": 0.22,
			"clearcoat_roughness": 0.14,
			"detail_kind": "brushed_metal",
			"detail_scale": 16.0,
			"detail_normal_strength": 0.18,
			"detail_albedo_contrast": 0.07,
			"detail_roughness_var": 0.09,
			"detail_ao_strength": 0.12,
			"weave_aniso_sheen": 0.22,
			"preserve_source_detail_default": 0.22,
			"recommended_zones": ["motors", "hardware", "camera_housing", "accent"],
		},
		# 6a. MATTE CARBON FIBER — 2x2 twill weave, dry/matte resin finish
		{
			"id": "carbon_matte",
			"name_ua": "Матовий карбон 3K",
			"name_en": "Matte Carbon",
			"short_ua": "Мат. карбон",
			"short_en": "Matte Carbon",
			"desc_ua": "Реалістичне плетіння карбону 2×2 із матовою епоксидною смолою",
			"desc_en": "Authentic 2×2 twill carbon fiber weave with satin-matte epoxy resin",
			"category": "composite",
			"metallic": 0.02,
			"roughness": 0.54,
			"specular": 0.48,
			"clearcoat": 0.12,
			"clearcoat_roughness": 0.30,
			"detail_kind": "carbon_twill",
			"detail_scale": 18.0,
			"detail_normal_strength": 0.34,
			"detail_albedo_contrast": 0.30,
			"detail_roughness_var": 0.18,
			"detail_ao_strength": 0.34,
			"weave_aniso_sheen": 0.52,
			"preserve_source_detail_default": 0.14,
			"recommended_zones": ["frame", "body_primary", "body_secondary"],
		},
		# 6b. GLOSS CARBON FIBER — 2x2 twill weave under high-gloss resin clearcoat
		{
			"id": "carbon_gloss",
			"name_ua": "Глянцевий карбон 3K",
			"name_en": "Gloss Carbon",
			"short_ua": "Глянц. карбон",
			"short_en": "Gloss Carbon",
			"desc_ua": "Плетіння карбону 2×2 під глибоким глянцевим лаком",
			"desc_en": "2×2 twill carbon fiber weave sealed under deep glossy resin clearcoat",
			"category": "composite",
			"metallic": 0.03,
			"roughness": 0.32,
			"specular": 0.62,
			"clearcoat": 0.94,
			"clearcoat_roughness": 0.06,
			"detail_kind": "carbon_twill",
			"detail_scale": 18.0,
			"detail_normal_strength": 0.30,
			"detail_albedo_contrast": 0.34,
			"detail_roughness_var": 0.16,
			"detail_ao_strength": 0.32,
			"weave_aniso_sheen": 0.62,
			"preserve_source_detail_default": 0.12,
			"recommended_zones": ["frame", "body_primary", "propellers_front", "propellers_rear"],
		},
		# 7. FORGED CARBON — Irregular chopped carbon shards with optional color fleck
		{
			"id": "forged_carbon",
			"name_ua": "Кований карбон",
			"name_en": "Forged Carbon",
			"short_ua": "Ков. карбон",
			"short_en": "Forged Carbon",
			"desc_ua": "Преміальний мармуровий композит із хаотичними волокнами карбону",
			"desc_en": "Premium marbled chopped-tow forged composite with directional shard sheen",
			"category": "composite",
			"metallic": 0.04,
			"roughness": 0.37,
			"specular": 0.58,
			"clearcoat": 0.78,
			"clearcoat_roughness": 0.10,
			"detail_kind": "forged_carbon",
			"detail_scale": 11.0,
			"detail_normal_strength": 0.34,
			"detail_albedo_contrast": 0.38,
			"detail_roughness_var": 0.22,
			"detail_ao_strength": 0.36,
			"weave_aniso_sheen": 0.58,
			"flake_strength": 0.16,
			"preserve_source_detail_default": 0.12,
			"recommended_zones": ["frame", "body_primary", "body_secondary"],
		},
		# 8. ABS PLASTIC — Fine micro-texture, Metallic 0.0, Roughness 0.45-0.70
		{
			"id": "abs_plastic",
			"name_ua": "Пластик ABS",
			"name_en": "ABS Plastic",
			"short_ua": "Пластик ABS",
			"short_en": "ABS Plastic",
			"desc_ua": "Ударостійкий інженерний пластик із легкою мікрофактурою",
			"desc_en": "Injection-molded engineering ABS polymer with fine matte-satin grain",
			"category": "polymer",
			"metallic": 0.0,
			"roughness": 0.47,
			"specular": 0.42,
			"clearcoat": 0.0,
			"clearcoat_roughness": 0.40,
			"detail_kind": "abs_grain",
			"detail_scale": 18.0,
			"detail_normal_strength": 0.24,
			"detail_albedo_contrast": 0.06,
			"detail_roughness_var": 0.10,
			"detail_ao_strength": 0.14,
			"preserve_source_detail_default": 0.28,
			"recommended_zones": ["camera_housing", "prop_guards", "propellers_front", "propellers_rear", "body_secondary"],
		},
		# 9. TPU RUBBER — Matte rubber, Metallic 0.0, Roughness 0.75-0.95
		{
			"id": "tpu_rubber",
			"name_ua": "Гума TPU",
			"name_en": "TPU Rubber",
			"short_ua": "Гума TPU",
			"short_en": "TPU Rubber",
			"desc_ua": "Еластична матова гума для бамперів, кріплень, антен та захисту",
			"desc_en": "Matte flexible TPU elastomer for bumpers, mounts, skids, and guards",
			"category": "polymer",
			"metallic": 0.0,
			"roughness": 0.86,
			"specular": 0.22,
			"clearcoat": 0.0,
			"clearcoat_roughness": 0.65,
			"detail_kind": "tpu_rubber",
			"detail_scale": 15.0,
			"detail_normal_strength": 0.38,
			"detail_albedo_contrast": 0.08,
			"detail_roughness_var": 0.12,
			"detail_ao_strength": 0.22,
			"preserve_source_detail_default": 0.24,
			"recommended_zones": ["accent", "antenna", "landing_gear", "prop_guards"],
		},
		# 10. TRANSLUCENT PLASTIC — Semi-transparent polycarbonate props & guards
		{
			"id": "translucent_plastic",
			"name_ua": "Напівпрозорий пластик",
			"name_en": "Translucent Plastic",
			"short_ua": "Напівпрозорий",
			"short_en": "Translucent",
			"desc_ua": "Кольоровий напівпрозорий полікарбонат для пропелерів та захисту",
			"desc_en": "Tinted translucent polycarbonate for propellers and protective ducts",
			"category": "special",
			"metallic": 0.0,
			"roughness": 0.26,
			"specular": 0.72,
			"clearcoat": 0.85,
			"clearcoat_roughness": 0.06,
			"detail_kind": "micro_grain",
			"detail_scale": 16.0,
			"detail_normal_strength": 0.05,
			"detail_albedo_contrast": 0.03,
			"detail_roughness_var": 0.04,
			"detail_ao_strength": 0.05,
			"is_translucent": true,
			"default_opacity": 0.46,
			"preserve_source_detail_default": 0.08,
			"recommended_zones": ["propellers_front", "propellers_rear", "propellers_tips", "prop_guards"],
		},
		# 11. BRUSHED METAL — Directional brushed metal streaks
		{
			"id": "brushed_metal",
			"name_ua": "Шліфований метал",
			"name_en": "Brushed Metal",
			"short_ua": "Шліф. метал",
			"short_en": "Brushed",
			"desc_ua": "Фрезерований метал зі спрямованою шліфованою текстурою",
			"desc_en": "Directional linear brushed alloy with fine machined micro-streaks",
			"category": "metal",
			"metallic": 0.92,
			"roughness": 0.30,
			"specular": 0.74,
			"clearcoat": 0.08,
			"clearcoat_roughness": 0.20,
			"detail_kind": "brushed_metal",
			"detail_scale": 12.0,
			"detail_normal_strength": 0.36,
			"detail_albedo_contrast": 0.14,
			"detail_roughness_var": 0.16,
			"detail_ao_strength": 0.16,
			"weave_aniso_sheen": 0.44,
			"preserve_source_detail_default": 0.18,
			"recommended_zones": ["hardware", "motors", "frame"],
		},
		# 12. CHROME — Metallic ~1.0, Roughness 0.05-0.18, crisp mirror reflections
		{
			"id": "chrome",
			"name_ua": "Хром",
			"name_en": "Chrome",
			"short_ua": "Хром",
			"short_en": "Chrome",
			"desc_ua": "Дзеркальне хромоване покриття з максимальним відбиттям оточення",
			"desc_en": "Mirror-polished chrome finish with crisp studio environment reflections",
			"category": "metal",
			"metallic": 0.99,
			"roughness": 0.08,
			"specular": 0.90,
			"clearcoat": 0.55,
			"clearcoat_roughness": 0.03,
			"detail_kind": "micro_grain",
			"detail_scale": 24.0,
			"detail_normal_strength": 0.03,
			"detail_albedo_contrast": 0.02,
			"detail_roughness_var": 0.02,
			"detail_ao_strength": 0.04,
			"preserve_source_detail_default": 0.08,
			"recommended_zones": ["hardware", "motors", "accent"],
		},
		# 13. PEARLESCENT — Iridescent Fresnel view-angle color shift
		{
			"id": "pearlescent",
			"name_ua": "Перламутр",
			"name_en": "Pearlescent",
			"short_ua": "Перламутр",
			"short_en": "Pearlescent",
			"desc_ua": "Переливчаста фарба-хамелеон зі зміною відтінку під кутом огляду",
			"desc_en": "Iridescent pearl clearcoat shifting hue across grazing viewing angles",
			"category": "special",
			"metallic": 0.34,
			"roughness": 0.18,
			"specular": 0.66,
			"clearcoat": 0.95,
			"clearcoat_roughness": 0.05,
			"detail_kind": "metallic_flake",
			"detail_scale": 22.0,
			"detail_normal_strength": 0.12,
			"detail_albedo_contrast": 0.04,
			"detail_roughness_var": 0.05,
			"detail_ao_strength": 0.06,
			"flake_strength": 0.32,
			"pearl_strength": 0.88,
			"default_pearl_hex": "#00E5FF",
			"preserve_source_detail_default": 0.16,
			"recommended_zones": ["body_primary", "body_secondary", "propellers_front", "propellers_rear"],
		},
		# 14. FABRIC — Woven matte textile for battery straps
		{
			"id": "fabric",
			"name_ua": "Тканина (нейлон)",
			"name_en": "Fabric",
			"short_ua": "Тканина",
			"short_en": "Fabric",
			"desc_ua": "Щільне плетіння балістичного нейлону для ремінців акумулятора",
			"desc_en": "Woven matte ballistic nylon textile designed for battery straps",
			"category": "polymer",
			"metallic": 0.0,
			"roughness": 0.91,
			"specular": 0.14,
			"clearcoat": 0.0,
			"clearcoat_roughness": 0.80,
			"detail_kind": "fabric_weave",
			"detail_scale": 18.0,
			"detail_normal_strength": 0.62,
			"detail_albedo_contrast": 0.22,
			"detail_roughness_var": 0.14,
			"detail_ao_strength": 0.34,
			"preserve_source_detail_default": 0.20,
			"recommended_zones": ["battery_strap"],
		},
	]
	for spec in specs:
		var def = _make(spec)
		_registry[def.id] = def
