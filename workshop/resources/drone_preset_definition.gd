class_name DronePresetDefinition
extends Resource

## Data-driven library of curated Design Presets for DRONE WORKSHOP (Section 19).
## Every preset is a cohesive, visually balanced design (paint + PBR materials + livery +
## stickers + compatible modular parts + LEDs) verified for color harmony and airframe safety.
## Pure freestyle/motorsport artwork: zero flags or military emblems.

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")

@export var id: String = ""
@export var name_ua: String = ""
@export var name_en: String = ""
@export var desc_ua: String = ""
@export var desc_en: String = ""
@export var category: String = "dark" # dark | racing | camo | neon | luxury | factory
@export var primary_hex: String = "#16191D"
@export var secondary_hex: String = "#25282D"
@export var accent_hex: String = "#89939D"

const PRESET_ORDER: Array[String] = [
	"ice",
	"stealth",
	"cyberpunk",
	"racing_red",
	"arctic",
	"forest",
	"desert",
	"toxic",
	"royal_gold",
	"electric_blue",
	"lava",
	"ukraine",
	"galaxy",
	"abyss",
	"violet_storm",
	"crystal",
	"liquid_mercury",
	"aurora_opal",
	"factory",
]

static var _registry: Dictionary = {} # id -> DronePresetDefinition
static var _fallback_icon_cache: Dictionary = {} # id -> ImageTexture


func get_label(english: bool = false) -> String:
	return name_en if english else name_ua


func get_description(english: bool = false) -> String:
	return desc_en if english else desc_ua


func get_swatch_colors() -> Array[Color]:
	return [
		PaletteScript.parse_hex(primary_hex, Color("16191D")),
		PaletteScript.parse_hex(secondary_hex, Color("25282D")),
		PaletteScript.parse_hex(accent_hex, Color("89939D")),
	]


static func get_preset(preset_id: String) -> Resource:
	_ensure_registry()
	var key := preset_id.strip_edges().to_lower()
	if _registry.has(key):
		return _registry[key] as Resource
	return _registry["factory"] as Resource


static func has_preset(preset_id: String) -> bool:
	_ensure_registry()
	return _registry.has(preset_id.strip_edges().to_lower())


static func get_all_presets() -> Array:
	_ensure_registry()
	var out: Array = []
	for pid in PRESET_ORDER:
		out.append(_registry[pid])
	return out


static func _reg(d: Dictionary) -> void:
	var p = new()
	p.id = str(d["id"])
	p.name_ua = str(d["ua"])
	p.name_en = str(d["en"])
	p.desc_ua = str(d["desc_ua"])
	p.desc_en = str(d["desc_en"])
	p.category = str(d.get("cat", "dark"))
	p.primary_hex = str(d["primary"])
	p.secondary_hex = str(d["secondary"])
	p.accent_hex = str(d["accent"])
	_registry[p.id] = p


static func _ensure_registry() -> void:
	if not _registry.is_empty():
		return

	_reg({
		"id": "ice", "cat": "luxury", "ua": "Лід", "en": "Ice",
		"desc_ua": "Льодові прожилки під інеєм, сталева оправа та прозорі лопаті.",
		"desc_en": "Deep blue ice, frosted edges, cold steel and clear blades.",
		"primary": "#10384F", "secondary": "#79CDE9", "accent": "#D9EFF6",
	})
	_reg({
		"id": "stealth", "cat": "dark",
		"ua": "STEALTH", "en": "STEALTH",
		"desc_ua": "Графітовий сатин, матові стропи й димчасті лопаті.",
		"desc_en": "Graphite satin, woven straps and smoke polycarbonate.",
		"primary": "#101215", "secondary": "#24282C", "accent": "#555C62",
	})
	_reg({
		"id": "cyberpunk", "cat": "neon",
		"ua": "CYBERPUNK", "en": "CYBERPUNK",
		"desc_ua": "Бірюзові світловоди, малиновий індикатор і димчасті лопаті.",
		"desc_en": "Cyan light guides, magenta readout and smoke blades.",
		"primary": "#16191D", "secondary": "#00E5FF", "accent": "#FF2E91",
	})
	_reg({
		"id": "racing_red", "cat": "racing",
		"ua": "RACING RED", "en": "RACING RED",
		"desc_ua": "Червоний лак із номером 77, білі діагоналі та відкритий карбон.",
		"desc_en": "Number 77 in red lacquer with white slashes and exposed carbon.",
		"primary": "#A30819", "secondary": "#16191D", "accent": "#F5F7F8",
	})
	_reg({
		"id": "arctic", "cat": "luxury",
		"ua": "ARCTIC", "en": "ARCTIC",
		"desc_ua": "Біла кераміка, чорні шви й переливи анодованого титану.",
		"desc_en": "Pearl white ceramic, graphite seams and iridescent titanium.",
		"primary": "#C9D4DB", "secondary": "#889AA9", "accent": "#20242A",
	})
	_reg({
		"id": "forest", "cat": "camo",
		"ua": "FOREST", "en": "FOREST",
		"desc_ua": "Оливковий полімер, хвойний орнамент, чорнені мотори й ткані стропи.",
		"desc_en": "Olive polymer, pine motif, blackened motors and woven webbing.",
		"primary": "#555D3D", "secondary": "#495449", "accent": "#16191D",
	})
	_reg({
		"id": "desert", "cat": "camo",
		"ua": "DESERT", "en": "DESERT",
		"desc_ua": "Матова піщана оболонка, бронза й бурштинові кінці лопатей.",
		"desc_en": "Sand shell, bronze motors and amber blade tips.",
		"primary": "#C2AB83", "secondary": "#8C7353", "accent": "#967B59",
	})
	_reg({
		"id": "toxic", "cat": "neon",
		"ua": "TOXIC", "en": "TOXIC",
		"desc_ua": "Зелена капсула в сталевому каркасі, сигнальні смуги на затискачах.",
		"desc_en": "Luminous green capsule in a steel cage with hazard-striped clamps.",
		"primary": "#161C19", "secondary": "#505854", "accent": "#38DA41",
	})
	_reg({
		"id": "royal_gold", "cat": "luxury",
		"ua": "ROYAL GOLD", "en": "ROYAL GOLD",
		"desc_ua": "Чорний лак, тонкі золоті проточки й топографічне гравіювання.",
		"desc_en": "Black lacquer, fine champagne gold grooves and engraved contours.",
		"primary": "#16191D", "secondary": "#25282D", "accent": "#C7AA72",
	})
	_reg({
		"id": "electric_blue", "cat": "racing",
		"ua": "ELECTRIC BLUE", "en": "ELECTRIC BLUE",
		"desc_ua": "Глибокий синій металік, срібний кант і кобальтові мотори.",
		"desc_en": "Deep blue metallic, silver edging and cobalt motors.",
		"primary": "#1247AF", "secondary": "#112844", "accent": "#BCC8D0",
	})
	_reg({
		"id": "lava", "cat": "dark",
		"ua": "LAVA", "en": "LAVA",
		"desc_ua": "Жар під ребрами обпаленої сталі, бронза й розпечені краї лопатей.",
		"desc_en": "A furnace behind steel ribs, oxidised bronze and ember tips.",
		"primary": "#262322", "secondary": "#70412D", "accent": "#FF701F",
	})
	_reg({
		"id": "ukraine", "cat": "racing",
		"ua": "UKRAINE", "en": "UKRAINE",
		"desc_ua": "Синій сатин, золотистий ромбічний орнамент і сині анодовані мотори.",
		"desc_en": "Blue satin, woven gold lozenges and blue anodised motors.",
		"primary": "#1556D8", "secondary": "#16191D", "accent": "#FFCA28",
	})
	_reg({
		"id": "galaxy", "cat": "luxury", "ua": "GALAXY", "en": "GALAXY",
		"desc_ua": "Синьо-фіолетова туманність під прозорим лаком, темний карбон і шліфовані ободи.",
		"desc_en": "Indigo nebulae under clear lacquer, dark carbon and brushed metal rims.",
		"primary": "#192341", "secondary": "#533976", "accent": "#98ABFF",
	})
	_reg({
		"id": "abyss", "cat": "neon", "ua": "ABYSS", "en": "ABYSS",
		"desc_ua": "Медузи в бірюзовому світлі, морські відблиски й анодований метал.",
		"desc_en": "Luminous jellyfish, deep teal reflections and anodized metal.",
		"primary": "#093D49", "secondary": "#137281", "accent": "#47ECED",
	})
	_reg({
		"id": "violet_storm", "cat": "neon", "ua": "VIOLET STORM", "en": "VIOLET STORM",
		"desc_ua": "Тонкі фіолетові блискавки на темній емалі та аметистові краї лопатей.",
		"desc_en": "Fine violet lightning on dark enamel with amethyst blade tips.",
		"primary": "#251733", "secondary": "#553083", "accent": "#966CE8",
	})
	_reg({
		"id": "crystal", "cat": "luxury", "ua": "CRYSTAL", "en": "CRYSTAL",
		"desc_ua": "Прозорі лопаті, сріблясті пластини та мідні доріжки під захисним лаком.",
		"desc_en": "Clear blades, silver plates and copper traces under a protective finish.",
		"primary": "#909EAE", "secondary": "#404958", "accent": "#E8EEFF",
	})
	_reg({
		"id": "liquid_mercury", "cat": "mythic", "ua": "РІДКА РТУТЬ", "en": "LIQUID MERCURY",
		"desc_ua": "Хвилі дзеркального хрому й тонкі крижані розряди на рамі та лопатях.",
		"desc_en": "Rippling mirror chrome with ice-blue veins across the frame and blades.",
		"primary": "#DCE6F1", "secondary": "#354258", "accent": "#6EC8FF",
	})
	_reg({
		"id": "aurora_opal", "cat": "mythic", "ua": "ПОЛЯРНЕ СЯЙВО", "en": "AURORA OPAL",
		"desc_ua": "Бірюзові й фіолетові стрічки під зоряним опалом, перламутровий титан.",
		"desc_en": "Turquoise and violet curtains under starlit opal with pearlescent titanium.",
		"primary": "#0D1230", "secondary": "#9D4EDD", "accent": "#2EFFB5",
	})
	_reg({
		"id": "factory", "cat": "factory",
		"ua": "FACTORY", "en": "FACTORY",
		"desc_ua": "Оригінальний заводський вигляд, матеріали та комплектація обраної моделі дрона.",
		"desc_en": "Original factory finish, materials, and stock hardware for this drone.",
		"primary": "#343B43", "secondary": "#89939D", "accent": "#E9E9E5",
	})


## Builds a complete, airframe-safe DroneConfiguration for the given preset ID and drone index.
static func build_configuration(preset_id: String, drone_preset_idx: int, drone_id: String = "") -> ConfigScript:
	_ensure_registry()
	var pid := preset_id.strip_edges().to_lower()
	var did := drone_id
	if did.is_empty():
		did = str(DroneCatalog.preset(drone_preset_idx).get("id", "freestyle_5"))
	var cfg := ConfigScript.create_default(drone_preset_idx, did) as ConfigScript
	if pid == "factory" or not _registry.has(pid):
		cfg.build_name = "Factory"
		return cfg

	var pdef := _registry[pid] as DronePresetDefinition
	cfg.build_name = pdef.name_en
	cfg.finish_id = pid
	cfg.scheme_colors = {
		"primary": pdef.primary_hex,
		"secondary": pdef.secondary_hex,
		"accent": pdef.accent_hex,
	}

	var parts := PartsManager.make_default_parts_config()
	var led := LEDController.make_default_led_config()
	var af_class := StatsCalc.get_airframe_class(drone_preset_idx)
	var is_quad := (af_class == "quad")
	var is_rotary := (af_class == "quad" or af_class == "hex")
	# Uman v3 stock models (10, 11, 12) ship with sculpted 3-blade twisted airfoil props,
	# seamless contoured tip sleeves, open-crown 6-spoke anodized bells & 12-pole copper stators.
	# Preserve those authentic Blender rotors across design presets (zone_styles still tint & shade them!).
	var has_sculpted_rotors := drone_preset_idx in [10, 11, 12]
	var swap_rotors := is_rotary and not has_sculpted_rotors

	match pid:
		"liquid_mercury", "aurora_opal":
			# Keep native blades, bells and aerials, including non-quad airframes.
			var opal := pid == "aurora_opal"
			var shell := [pdef.primary_hex, "gloss_paint" if opal else "brushed_metal"]
			var blade := ["#101633" if opal else "#939FAA", "gloss_paint" if opal else "brushed_metal"]
			_set_zones(cfg, {
				"frame": shell, "battery": shell, "body_primary": shell, "body_secondary": shell,
				"prop_guards": shell, "antenna": shell, "accent": shell,
				"camera_housing": shell,
				"motors": ["#888BA6" if opal else "#414D5D", "anodized_aluminum"],
				"hardware": ["#9BA8C8" if opal else "#BECAD8", "brushed_metal"],
				"propellers_front": blade, "propellers_rear": blade,
				"propellers_tips": blade,
				"battery_strap": ["#111318", "fabric"], "landing_gear": ["#151823", "tpu_rubber"],
			})
			led["customized"] = true
			led["enabled"] = true
			led["mode"] = "static"
			led["primary_color"] = pdef.accent_hex
			led["secondary_color"] = pdef.secondary_hex if opal else "#CFEFFF"
			_set_led_zones(led, {"motors": false, "underglow": false})
		"galaxy", "abyss", "violet_storm", "crystal":
			var silver := pid == "crystal"
			var blade := "#DCE4EC" if silver else ("#0E5B68" if pid == "abyss" else ("#1C122E" if pid == "violet_storm" else "#162048"))
			var tip_col := "#F0F6FF" if silver else ("#47ECED" if pid == "abyss" else ("#7954C2" if pid == "violet_storm" else "#88A8FF"))
			var motor_bell := "#8B95A2" if silver else ("#163742" if pid == "abyss" else ("#2A1940" if pid == "violet_storm" else "#262D42"))
			var motor_crown := "#B9C2CC" if silver else ("#1F4E5C" if pid == "abyss" else ("#3F235C" if pid == "violet_storm" else "#38415C"))
			var motor_nut := "#DDE4EC" if silver else pdef.accent_hex
			_set_zones(cfg, {
				"frame": ["#151A24" if silver else "#0E121B", "carbon_matte"],
				"body_primary": [pdef.primary_hex, "gloss_paint"],
				"body_secondary": [pdef.secondary_hex, "satin_paint"],
				"accent": [pdef.accent_hex, "gloss_paint"],
				"motors": [motor_bell, "brushed_metal" if silver else "anodized_aluminum"],
				"propellers_front": [blade, "translucent_plastic"],
				"propellers_rear": [blade, "translucent_plastic"],
				"propellers_tips": [tip_col, "translucent_plastic"],
				"prop_guards": [pdef.primary_hex, "gloss_paint"],
				"battery": [pdef.primary_hex, "gloss_paint"],
				"battery_strap": ["#20232C", "fabric"],
				"camera_housing": ["#242A34" if silver else "#181D26", "anodized_aluminum"],
				"antenna": ["#202630", "satin_paint"],
				"landing_gear": ["#141820", "tpu_rubber"],
				"hardware": ["#CBD4DF" if silver else "#B6C0CE", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = blade
				parts["prop_hub_color"] = "#8F99A6" if silver else "#1A1F28"
				parts["prop_tip_color"] = tip_col
				parts["prop_opacity"] = 0.42 if silver else (0.64 if pid == "abyss" else 0.72)
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = motor_bell
				parts["motor_bell_material"] = "brushed_metal" if silver else "anodized_aluminum"
				parts["motor_crown_color"] = motor_crown
				parts["motor_nut_color"] = motor_nut
				parts["motor_band_enabled"] = not silver
				parts["motor_band_color"] = pdef.accent_hex
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = not silver
			led["mode"] = "static"
			led["primary_color"] = pdef.accent_hex
			led["secondary_color"] = pdef.secondary_hex
			led["brightness"] = 0.78
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})
		"ice":
			_set_zones(cfg, {
				"frame": ["#101B25", "carbon_matte"],
				"body_primary": ["#175777", "gloss_paint"],
				"body_secondary": ["#16334A", "carbon_matte"],
				"accent": ["#79CDE9", "satin_paint"],
				"motors": ["#176389", "anodized_aluminum"],
				"propellers_front": ["#428DB5", "translucent_plastic"],
				"propellers_rear": ["#477EA0", "translucent_plastic"],
				"propellers_tips": ["#D9EFF6", "translucent_plastic"],
				"prop_guards": ["#244C62", "tpu_rubber"],
				"battery": ["#10384F", "gloss_paint"],
				"battery_strap": ["#344558", "fabric"],
				"camera_housing": ["#192E41", "carbon_matte"],
				"antenna": ["#172535", "tpu_rubber"],
				"landing_gear": ["#152532", "tpu_rubber"],
				"hardware": ["#394E64", "satin_paint"],
			})
			if drone_preset_idx == 0:
				# Visual shell on the stock shafts. No motor or prop upgrade.
				parts["motor_customized"] = true
				parts["motor_vented_cover"] = true
				parts["motor_bell_color"] = "#176389"
				parts["motor_crown_color"] = "#749BB1"
				parts["motor_nut_color"] = "#B1BCC6"
				parts["motor_band_color"] = "#284559"
			var ice_p := DroneCatalog.preset(drone_preset_idx)
			var uses_generic_props := is_quad and not bool(ice_p.get("keep_native_props", false)) and not bool(ice_p.get("native_blade_pivots", false))
			if uses_generic_props:
				# Replace thick generic drone_parts paddles with crisp sculpted translucent blades
				# so tactical/FPV quads get clean crystalline ice blades instead of bulky blobs.
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#428DB5"
				parts["prop_hub_color"] = "#244C62"
				parts["prop_tip_color"] = "#D9EFF6"
				parts["prop_opacity"] = 0.68
				parts["prop_customized"] = true
			led["customized"] = true
			led["enabled"] = false
		"stealth":
			_set_zones(cfg, {
				"frame": ["#1B2026", "carbon_matte"],
				"body_primary": ["#24282C", "satin_paint"],
				"body_secondary": ["#101215", "satin_paint"],
				"accent": ["#24282C", "satin_paint"],
				"motors": ["#303438", "anodized_aluminum"],
				"propellers_front": ["#33383D", "translucent_plastic"],
				"propellers_rear": ["#33383D", "translucent_plastic"],
				"propellers_tips": ["#33383D", "translucent_plastic"],
				"prop_guards": ["#101215", "tpu_rubber"],
				"battery": ["#20262E", "satin_paint"],
				"battery_strap": ["#202226", "fabric"],
				"camera_housing": ["#33383F", "satin_paint"],
				"antenna": ["#24282C", "satin_paint"],
				"landing_gear": ["#101215", "tpu_rubber"],
				"hardware": ["#373D42", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#33383D"
				parts["prop_hub_color"] = "#24272A"
				parts["prop_tip_color"] = "#33383D"
				parts["prop_opacity"] = 0.78
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#303438"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#373D42"
				parts["motor_nut_color"] = "#788086"
				parts["motor_band_enabled"] = false
				parts["motor_band_color"] = "#555C62"
				parts["motor_customized"] = true
			if is_quad and not has_sculpted_rotors:
				parts["accessories"] = ["acc_cable_clips"]
				parts["acc_color"] = "#25282D"
				parts["acc_material"] = "tpu_rubber"
			led["customized"] = true
			led["enabled"] = false
			led["sync_zones"] = true
			led["mode"] = "breathing"
			led["brightness"] = 0.65
			led["primary_color"] = "#555C62"
			led["secondary_color"] = "#343B43"
			_set_led_zones(led, {"front": false, "rear": true, "arms": false, "motors": false, "underglow": false, "status": true})

		"cyberpunk":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#16191D", "satin_paint"],
				"body_secondary": ["#171B20", "carbon_gloss"],
				"accent": ["#FF2E91", "tpu_rubber"],
				"motors": ["#4A5964", "anodized_aluminum"],
				"propellers_front": ["#252936", "translucent_plastic"],
				"propellers_rear": ["#252936", "translucent_plastic"],
				"propellers_tips": ["#FF2E91", "translucent_plastic"],
				"prop_guards": ["#16191D", "abs_plastic"],
				"battery": ["#16191D", "gloss_paint"],
				"battery_strap": ["#293A49", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#00B8BE", "tpu_rubber"],
				"landing_gear": ["#303541", "tpu_rubber"],
				"hardware": ["#496272", "anodized_aluminum"],
			})
			cfg.set_livery({
				"style_id": "cyber_tech", "primary_color": "#182330",
				"secondary_color": "#164653", "accent_color": "#923061",
				"scale": 0.74, "intensity": 0.08, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "cyber_core", "category": "cyberpunk",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.08, "finish": "reflective",
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#252936"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#FF2E91"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
				parts["motors"] = "motor_race_2306"
				parts["motor_bell_color"] = "#4A5964"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#FF2E91"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#FF2E91"
				parts["motor_customized"] = true
			if is_quad and not has_sculpted_rotors:
				parts["antenna"] = "ant_dual_diversity"
				parts["ant_color"] = "#16191D"
				parts["ant_cap_color"] = "#00B8BE"
				parts["ant_band_color"] = "#FF2E91"
				parts["ant_customized"] = true
				parts["accessories"] = ["acc_tpu_bumpers", "acc_cable_clips"]
				parts["acc_color"] = "#17334B"
				parts["acc_material"] = "tpu_rubber"
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = false
			led["front_rear_split"] = true
			led["mode"] = "custom_two"
			led["brightness"] = 0.84
			led["primary_color"] = "#00B8BE"
			led["secondary_color"] = "#FF2E91"
			led["front_color"] = "#00B8BE"
			led["rear_color"] = "#FF2E91"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"racing_red":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#A30819", "gloss_paint"],
				"body_secondary": ["#282B30", "carbon_matte"],
				"accent": ["#AE1020", "tpu_rubber"],
				"motors": ["#AE1020", "anodized_aluminum"],
				"propellers_front": ["#A41623", "translucent_plastic"],
				"propellers_rear": ["#A41623", "translucent_plastic"],
				"propellers_tips": ["#F5F7F8", "translucent_plastic"],
				"prop_guards": ["#AE1020", "abs_plastic"],
				"battery": ["#A30F21", "gloss_paint"],
				"battery_strap": ["#2D3037", "fabric"],
				"camera_housing": ["#16191D", "abs_plastic"],
				"antenna": ["#AE1020", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#424D56", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#A41623"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#F5F7F8"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
				parts["motors"] = "motor_race_2306"
				parts["motor_bell_color"] = "#AE1020"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#F5F7F8"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#F5F7F8"
				parts["motor_customized"] = true
			if is_quad and not has_sculpted_rotors:
				parts["accessories"] = ["acc_aero_fin"]
				parts["acc_color"] = "#AE1020"
				parts["acc_material"] = "tpu_rubber"
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = false
			led["front_rear_split"] = true
			led["mode"] = "static"
			led["brightness"] = 0.84
			led["front_color"] = "#F5F7F8"
			led["rear_color"] = "#AE1020"
			led["primary_color"] = "#AE1020"
			led["secondary_color"] = "#F5F7F8"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"arctic":
			_set_zones(cfg, {
				"frame": ["#B4C1CB", "satin_paint"],
				"body_primary": ["#C9D4DB", "satin_paint"],
				"body_secondary": ["#889AA9", "satin_paint"],
				"accent": ["#72C9D9", "satin_paint"],
				"motors": ["#708DA6", "anodized_aluminum"],
				"propellers_front": ["#BBCCD3", "translucent_plastic"],
				"propellers_rear": ["#BBCCD3", "translucent_plastic"],
				"propellers_tips": ["#BBCCD3", "translucent_plastic"],
				"prop_guards": ["#D1D7DB", "tpu_rubber"],
				"battery": ["#D0D8DE", "satin_paint"],
				"battery_strap": ["#20242A", "fabric"],
				"camera_housing": ["#60839D", "satin_paint"],
				"antenna": ["#CED6DC", "satin_paint"],
				"landing_gear": ["#D1D7DB", "tpu_rubber"],
				"hardware": ["#BCC8D0", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#BBCCD3"
				parts["prop_hub_color"] = "#24272A"
				parts["prop_tip_color"] = "#BBCCD3"
				parts["prop_opacity"] = 0.62
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#708DA6"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#989CB3"
				parts["motor_nut_color"] = "#788086"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#6EA2B3"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = false
			led["sync_zones"] = true
			led["mode"] = "breathing"
			led["brightness"] = 1.40
			led["primary_color"] = "#927DBD"
			led["secondary_color"] = "#00E5FF"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"forest":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#555D3D", "matte_paint"],
				"body_secondary": ["#495449", "matte_paint"],
				"accent": ["#254438", "tpu_rubber"],
				"motors": ["#232925", "anodized_aluminum"],
				"propellers_front": ["#2B3431", "translucent_plastic"],
				"propellers_rear": ["#2B3431", "translucent_plastic"],
				"propellers_tips": ["#3A4137", "translucent_plastic"],
				"prop_guards": ["#424C32", "tpu_rubber"],
				"battery": ["#555D3D", "matte_paint"],
				"battery_strap": ["#807956", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#25282D", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#343B43", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#2B3431"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#3A4137"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
			if is_quad and not has_sculpted_rotors:
				parts["accessories"] = ["acc_arm_guards"]
				parts["acc_color"] = "#25282D"
				parts["acc_material"] = "tpu_rubber"

		"desert":
			_set_zones(cfg, {
				"frame": ["#25282D", "carbon_matte"],
				"body_primary": ["#C2AB83", "matte_paint"],
				"body_secondary": ["#876747", "matte_paint"],
				"accent": ["#967B59", "tpu_rubber"],
				"motors": ["#80624A", "anodized_aluminum"],
				"propellers_front": ["#36302C", "translucent_plastic"],
				"propellers_rear": ["#36302C", "translucent_plastic"],
				"propellers_tips": ["#D48532", "translucent_plastic"],
				"prop_guards": ["#A28A67", "tpu_rubber"],
				"battery": ["#C2AB83", "matte_paint"],
				"battery_strap": ["#543727", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#25282D", "tpu_rubber"],
				"landing_gear": ["#25282D", "tpu_rubber"],
				"hardware": ["#343B43", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#36302C"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#D48532"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
			if is_quad:
				parts["acc_color"] = "#9B573D"
				parts["acc_material"] = "tpu_rubber"

		"toxic":
			_set_zones(cfg, {
				"frame": ["#161C19", "carbon_matte"],
				"body_primary": ["#262F2B", "satin_paint"],
				"body_secondary": ["#161C19", "satin_paint"],
				"accent": ["#505854", "satin_paint"],
				"motors": ["#29302C", "anodized_aluminum"],
				"propellers_front": ["#2A3831", "translucent_plastic"],
				"propellers_rear": ["#2A3831", "translucent_plastic"],
				"propellers_tips": ["#67D94B", "translucent_plastic"],
				"prop_guards": ["#29322F", "satin_paint"],
				"battery": ["#38DA41", "satin_paint"],
				"battery_strap": ["#222724", "fabric"],
				"camera_housing": ["#2E3732", "satin_paint"],
				"antenna": ["#262F2B", "satin_paint"],
				"landing_gear": ["#161C19", "tpu_rubber"],
				"hardware": ["#69746C", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_4blade_grip"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#2A3831"
				parts["prop_hub_color"] = "#24272A"
				parts["prop_tip_color"] = "#67D94B"
				parts["prop_opacity"] = 0.78
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#29302C"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#69746C"
				parts["motor_nut_color"] = "#788086"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#2E3935"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = false
			led["sync_zones"] = true
			led["mode"] = "pulse"
			led["brightness"] = 1.60
			led["primary_color"] = "#38DA41"
			led["secondary_color"] = "#42F568"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"royal_gold":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#16191D", "satin_paint"],
				"body_secondary": ["#25282D", "carbon_gloss"],
				"accent": ["#C7AA72", "brushed_metal"],
				"motors": ["#282729", "anodized_aluminum"],
				"propellers_front": ["#27272A", "translucent_plastic"],
				"propellers_rear": ["#27272A", "translucent_plastic"],
				"propellers_tips": ["#474239", "translucent_plastic"],
				"prop_guards": ["#16191D", "satin_paint"],
				"battery": ["#101215", "gloss_paint"],
				"battery_strap": ["#16191D", "fabric"],
				"camera_housing": ["#16191D", "brushed_metal"],
				"antenna": ["#C7AA72", "brushed_metal"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#C7AA72", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#27272A"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#474239"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#282729"
				parts["motor_bell_material"] = "brushed_metal"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#C7AA72"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#C7AA72"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "static"
			led["brightness"] = 0.84
			led["primary_color"] = "#C7AA72"
			led["secondary_color"] = "#FFCA28"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"electric_blue":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#1247AF", "metallic_paint"],
				"body_secondary": ["#245EDD", "gloss_paint"],
				"accent": ["#00E5FF", "tpu_rubber"],
				"motors": ["#245EDD", "anodized_aluminum"],
				"propellers_front": ["#3562B2", "translucent_plastic"],
				"propellers_rear": ["#3562B2", "translucent_plastic"],
				"propellers_tips": ["#86B3EA", "translucent_plastic"],
				"prop_guards": ["#163F91", "metallic_paint"],
				"battery": ["#164DB6", "metallic_paint"],
				"battery_strap": ["#245EDD", "fabric"],
				"camera_housing": ["#112844", "abs_plastic"],
				"antenna": ["#245EDD", "tpu_rubber"],
				"landing_gear": ["#112844", "tpu_rubber"],
				"hardware": ["#B9C2CA", "chrome"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#3562B2"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#86B3EA"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
				parts["motors"] = "motor_race_2306"
				parts["motor_bell_color"] = "#245EDD"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#112844"
				parts["motor_nut_color"] = "#F5F7F8"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#00E5FF"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "wave"
			led["brightness"] = 0.84
			led["primary_color"] = "#00E5FF"
			led["secondary_color"] = "#245EDD"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"lava":
			_set_zones(cfg, {
				"frame": ["#262322", "carbon_matte"],
				"body_primary": ["#302826", "satin_paint"],
				"body_secondary": ["#262322", "satin_paint"],
				"accent": ["#70412D", "satin_paint"],
				"motors": ["#382F2B", "anodized_aluminum"],
				"propellers_front": ["#352C29", "translucent_plastic"],
				"propellers_rear": ["#352C29", "translucent_plastic"],
				"propellers_tips": ["#FF701F", "translucent_plastic"],
				"prop_guards": ["#262322", "tpu_rubber"],
				"battery": ["#FF701F", "satin_paint"],
				"battery_strap": ["#362825", "fabric"],
				"camera_housing": ["#473630", "satin_paint"],
				"antenna": ["#403330", "satin_paint"],
				"landing_gear": ["#262322", "tpu_rubber"],
				"hardware": ["#795240", "brushed_metal"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_4blade_grip"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#352C29"
				parts["prop_hub_color"] = "#24272A"
				parts["prop_tip_color"] = "#FF701F"
				parts["prop_opacity"] = 0.78
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#382F2B"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#795240"
				parts["motor_nut_color"] = "#788086"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#512F24"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = false
			led["sync_zones"] = true
			led["mode"] = "pulse"
			led["brightness"] = 1.55
			led["primary_color"] = "#FF701F"
			led["secondary_color"] = "#D92332"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"ukraine":
			# Clean geometric blue-gold-carbon freestyle aesthetic (zero flags or military symbols)
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#1549A9", "satin_paint"],
				"body_secondary": ["#16191D", "carbon_matte"],
				"accent": ["#E6B526", "satin_paint"],
				"motors": ["#1856B2", "anodized_aluminum"],
				"propellers_front": ["#253D67", "translucent_plastic"],
				"propellers_rear": ["#253D67", "translucent_plastic"],
				"propellers_tips": ["#EFBD36", "translucent_plastic"],
				"prop_guards": ["#1556D8", "abs_plastic"],
				"battery": ["#153887", "anodized_aluminum"],
				"battery_strap": ["#1556D8", "fabric"],
				"camera_housing": ["#16191D", "abs_plastic"],
				"antenna": ["#153887", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#546073", "anodized_aluminum"],
			})
			if swap_rotors:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#253D67"
				parts["prop_hub_color"] = "#24282C"
				parts["prop_tip_color"] = "#EFBD36"
				parts["prop_opacity"] = 0.73
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#1856B2"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#1556D8"
				parts["motor_nut_color"] = "#F5F7F8"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#1556D8"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = false
			led["front_rear_split"] = true
			led["mode"] = "static"
			led["brightness"] = 0.84
			led["front_color"] = "#168AFF"
			led["rear_color"] = "#FFCA28"
			led["primary_color"] = "#168AFF"
			led["secondary_color"] = "#FFCA28"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

	# Validate every modular part against the target airframe class before attaching
	parts = _filter_compatible_parts(drone_preset_idx, parts)
	cfg.set_parts(parts)
	if pid in ["royal_gold","arctic","electric_blue","racing_red"]:
		_set_led_zones(led, {"motors": false, "underglow": false, "arms": false})
	# Generic light bars can float beyond the nose or across a native lens.
	# Keep embedded lights without a generic box on top of every shell.
	_set_led_zones(led, {"front": false, "rear": false, "arms": false, "status": false})
	led["brightness"] = clampf(float(led["brightness"]) * 0.46, 0.28, 0.79)
	cfg.set_lighting(led)
	return cfg


static func _set_zones(cfg: ConfigScript, zone_map: Dictionary) -> void:
	# Include zones absent from the original reference model (ducts, straps, skids).
	for zid in ["frame", "body_primary", "body_secondary", "accent", "motors", "propellers_front",
			"propellers_rear", "propellers_tips", "prop_guards", "battery", "battery_strap",
			"camera_housing", "antenna", "landing_gear", "hardware"]:
		var pair: Array = zone_map.get(zid, zone_map["frame"])
		var pigment := Color.from_string(str(pair[0]), Color.WHITE)
		pigment.s *= 0.90
		pigment.v = minf(pigment.v, 0.91)
		cfg.set_zone_style(zid, ConfigScript.make_zone_style("#" + pigment.to_html(false), str(pair[1]), true))


static func _set_led_zones(led: Dictionary, flags: Dictionary) -> void:
	var zdict: Dictionary = led["zones"]
	for zid in flags.keys():
		if zdict.has(zid):
			(zdict[zid] as Dictionary)["enabled"] = bool(flags[zid])


static func _filter_compatible_parts(drone_preset_idx: int, parts: Dictionary) -> Dictionary:
	var out := PartsManager.sanitize_parts_config(parts)
	for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
		var pid := str(out.get(cat, PartDefScript.get_default_part_id(cat)))
		if pid != PartDefScript.get_default_part_id(cat):
			var chk := StatsCalc.check_part_compatibility(drone_preset_idx, out, pid, 0)
			if not bool(chk.get("compatible", false)):
				out[cat] = PartDefScript.get_default_part_id(cat)
	var valid_accs: Array = []
	for aid in out.get("accessories", []):
		var chk := StatsCalc.check_part_compatibility(drone_preset_idx, out, str(aid), 0)
		if bool(chk.get("compatible", false)):
			valid_accs.append(str(aid))
	out["accessories"] = valid_accs
	return out


## Instant studio-styled schematic fallback thumbnail shown until the real 3D render completes.
static func get_fallback_thumbnail(preset_id: String, width: int = 160, height: int = 100) -> ImageTexture:
	_ensure_registry()
	var key := "%s:%dx%d" % [preset_id, width, height]
	if _fallback_icon_cache.has(key):
		return _fallback_icon_cache[key] as ImageTexture
	var pdef := get_preset(preset_id) as DronePresetDefinition
	var tex := build_swatch_card_thumbnail(pdef.primary_hex, pdef.secondary_hex, pdef.accent_hex, width, height)
	_fallback_icon_cache[key] = tex
	return tex


static func build_swatch_card_thumbnail(p_hex: String, s_hex: String, a_hex: String,
		width: int = 160, height: int = 100) -> ImageTexture:
	var p := PaletteScript.normalize_hex(p_hex)
	var s := PaletteScript.normalize_hex(s_hex)
	var a := PaletteScript.normalize_hex(a_hex)
	if p.is_empty(): p = "#16191D"
	if s.is_empty(): s = "#25282D"
	if a.is_empty(): a = "#79A58A"
	var svg := (
		'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 160 100">' % [width, height] +
		'<defs><linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">' +
		'<stop offset="0%%" stop-color="#14191f"/><stop offset="100%%" stop-color="#0b0e12"/></linearGradient></defs>' +
		'<rect width="160" height="100" fill="url(#bg)"/>' +
		'<ellipse cx="80" cy="80" rx="46" ry="9" fill="#000000" fill-opacity="0.48"/>' +
		# Stylized X-quad studio silhouette colored with the exact 60/30/10 trio
		'<line x1="38" y1="30" x2="122" y2="70" stroke="%s" stroke-width="6" stroke-linecap="round"/>' % s +
		'<line x1="122" y1="30" x2="38" y2="70" stroke="%s" stroke-width="6" stroke-linecap="round"/>' % s +
		'<circle cx="38" cy="30" r="15" fill="none" stroke="%s" stroke-width="3.5" stroke-opacity="0.88"/>' % a +
		'<circle cx="122" cy="30" r="15" fill="none" stroke="%s" stroke-width="3.5" stroke-opacity="0.88"/>' % a +
		'<circle cx="38" cy="70" r="14" fill="none" stroke="%s" stroke-width="3" stroke-opacity="0.72"/>' % s +
		'<circle cx="122" cy="70" r="14" fill="none" stroke="%s" stroke-width="3" stroke-opacity="0.72"/>' % s +
		'<circle cx="38" cy="30" r="5" fill="%s"/><circle cx="122" cy="30" r="5" fill="%s"/>' % [a, a] +
		'<circle cx="38" cy="70" r="5" fill="%s"/><circle cx="122" cy="70" r="5" fill="%s"/>' % [a, a] +
		'<rect x="64" y="34" width="32" height="32" rx="7" fill="%s" stroke="%s" stroke-width="2.5"/>' % [p, a] +
		'<rect x="72" y="42" width="16" height="16" rx="3" fill="%s" fill-opacity="0.88"/>' % s +
		'<rect x="6" y="88" width="90" height="5" rx="2" fill="%s"/>' % p +
		'<rect x="98" y="88" width="38" height="5" rx="2" fill="%s"/>' % s +
		'<rect x="138" y="88" width="16" height="5" rx="2" fill="%s"/>' % a +
		'</svg>'
	)
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		img = Image.create(width, height, false, Image.FORMAT_RGBA8)
		img.fill(Color("14191F"))
	return ImageTexture.create_from_image(img)


static func clear_cache() -> void:
	_fallback_icon_cache.clear()
