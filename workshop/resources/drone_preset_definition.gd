class_name DronePresetDefinition
extends Resource

## Data-driven library of 13 curated Design Presets for DRONE WORKSHOP (Section 19).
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
		"desc_ua": "Темний карбон, льодові прожилки під інеєм, синя сталь і напівпрозорі лопаті.",
		"desc_en": "Deep carbon, fractures beneath rime, blue steel and translucent blades.",
		"primary": "#10384F", "secondary": "#79CDE9", "accent": "#D9EFF6",
	})
	_reg({
		"id": "stealth", "cat": "dark",
		"ua": "STEALTH", "en": "STEALTH",
		"desc_ua": "Матовий 3K карбон, графітовий чорний, темно-сірі мотори, димчасті пропелери та мінімалістичне маркування.",
		"desc_en": "Matte 3K carbon, graphite black, dark anodized motors, smoked props & minimal stencil.",
		"primary": "#16191D", "secondary": "#25282D", "accent": "#626C76",
	})
	_reg({
		"id": "cyberpunk", "cat": "neon",
		"ua": "CYBERPUNK", "en": "CYBERPUNK",
		"desc_ua": "Чорний карбон, Electric Cyan, Hot Pink, кібер-схема, неонові наклейки та двоколірне LED-підсвічування.",
		"desc_en": "Black carbon, Electric Cyan & Hot Pink cyber circuit, neon decals & dual-color LEDs.",
		"primary": "#16191D", "secondary": "#00E5FF", "accent": "#FF2E91",
	})
	_reg({
		"id": "racing_red", "cat": "racing",
		"ua": "RACING RED", "en": "RACING RED",
		"desc_ua": "Глянцевий червоний, арктичний білий, глянцевий карбон, діагональні смуги та гоночний номер 77.",
		"desc_en": "Gloss Racing Red, Arctic White, gloss carbon, diagonal racing stripes & #77 decal.",
		"primary": "#D92332", "secondary": "#F5F7F8", "accent": "#16191D",
	})
	_reg({
		"id": "arctic", "cat": "luxury",
		"ua": "ARCTIC", "en": "ARCTIC",
		"desc_ua": "Перлинний білий, крижаний блакитний, сріблясті мотори, прозорі пропелери та холодне LED-сяйво.",
		"desc_en": "Pearl White gloss, Ice Blue, silver motors, translucent blue props & cool ice LEDs.",
		"primary": "#E9E9E5", "secondary": "#A2CFE8", "accent": "#B9C2CA",
	})
	_reg({
		"id": "forest", "cat": "camo",
		"ua": "FOREST", "en": "FOREST",
		"desc_ua": "Матова олива, хвойний зелений, чорний матовий карбон і реалістичний лісовий камуфляж.",
		"desc_en": "Olive Matte, Pine Green, stealth matte black hardware & organic forest camo.",
		"primary": "#555D3D", "secondary": "#495449", "accent": "#16191D",
	})
	_reg({
		"id": "desert", "cat": "camo",
		"ua": "DESERT", "en": "DESERT",
		"desc_ua": "Пустельний пісок, койот коричневий, темна земля (FDE), пустельний камуфляж і темні тех-мітки.",
		"desc_en": "Desert Sand, Coyote Brown, Flat Dark Earth camo & dark technical spec plates.",
		"primary": "#C2AB83", "secondary": "#8C7353", "accent": "#967B59",
	})
	_reg({
		"id": "toxic", "cat": "neon",
		"ua": "TOXIC", "en": "TOXIC",
		"desc_ua": "Карбоновий чорний, неоновий лайм, кислотно-зелений, контрастні 4-лопатеві пропелери та геометрія.",
		"desc_en": "Carbon Black, Neon Lime & Acid Green geometry, contrast 4-blade props & pulse LEDs.",
		"primary": "#16191D", "secondary": "#B7FF21", "accent": "#42F568",
	})
	_reg({
		"id": "royal_gold", "cat": "luxury",
		"ua": "ROYAL GOLD", "en": "ROYAL GOLD",
		"desc_ua": "Глянцевий чорний карбон, золото шампань, анодовані золоті мотори та золоті контурні лінії.",
		"desc_en": "Gloss Black carbon, Champagne Gold anodized motors, gold topographic lines & luxury accents.",
		"primary": "#16191D", "secondary": "#25282D", "accent": "#C7AA72",
	})
	_reg({
		"id": "electric_blue", "cat": "racing",
		"ua": "ELECTRIC BLUE", "en": "ELECTRIC BLUE",
		"desc_ua": "Опівнічний металік, електричний синій, білий, сині прозорі пропелери та хвильове LED-світло.",
		"desc_en": "Midnight Blue metallic, Electric Blue gradient, white trim, transparent blue props & wave LEDs.",
		"primary": "#112844", "secondary": "#168AFF", "accent": "#F5F7F8",
	})
	_reg({
		"id": "lava", "cat": "dark",
		"ua": "LAVA", "en": "LAVA",
		"desc_ua": "Кований карбон, криваво-оранжевий, гоночний червоний, темні мотори та вогняні акценти.",
		"desc_en": "Forged Carbon, Blood Orange & Racing Red magma flow, dark alloy motors & warm ember LEDs.",
		"primary": "#16191D", "secondary": "#F04423", "accent": "#D92332",
	})
	_reg({
		"id": "ukraine", "cat": "racing",
		"ua": "UKRAINE", "en": "UKRAINE",
		"desc_ua": "Насичений синій, золотисто-жовтий, чорний карбон, геометричний орнамент і чиста фрістайл-естетика.",
		"desc_en": "Deep Royal Blue, Golden Yellow, carbon black & crisp geometric freestyle trim.",
		"primary": "#1556D8", "secondary": "#16191D", "accent": "#FFCA28",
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

	match pid:
		"ice":
			_set_zones(cfg, {
				"frame": ["#101B25", "carbon_matte"],
				"body_primary": ["#31546C", "satin_paint"],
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
			if drone_preset_idx in [0,11,12]:
				# Visual shell on the stock shafts. No motor or prop upgrade.
				parts["motor_customized"] = true
				parts["motor_vented_cover"] = true
				parts["motor_bell_color"] = "#176389"
				parts["motor_crown_color"] = "#749BB1"
				parts["motor_nut_color"] = "#B1BCC6"
				parts["motor_band_color"] = "#284559"
			led["customized"] = true
			led["enabled"] = false
		"stealth":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#25282D", "matte_paint"],
				"body_secondary": ["#16191D", "carbon_matte"],
				"accent": ["#343B43", "tpu_rubber"],
				"motors": ["#343B43", "anodized_aluminum"],
				"propellers_front": ["#25282D", "translucent_plastic"],
				"propellers_rear": ["#16191D", "translucent_plastic"],
				"propellers_tips": ["#626C76", "matte_paint"],
				"prop_guards": ["#16191D", "tpu_rubber"],
				"battery": ["#26303B", "satin_paint"],
				"battery_strap": ["#16191D", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#16191D", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#343B43", "brushed_metal"],
			})
			cfg.set_livery({
				"style_id": "carbon_pattern",
				"primary_color": "#16191D",
				"secondary_color": "#25282D",
				"accent_color": "#626C76",
				"scale": 1.35, "intensity": 0.43, "symmetry": true, "scope": "body_frame",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "min_wing", "category": "minimal",
				"face": 0, "pos_u": 0.0, "pos_v": -0.04, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "color": "#89939D", "use_tint": true, "opacity": 0.85, "finish": "matte_vinyl",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "tech_serial", "category": "technical",
				"face": 0, "pos_u": 0.0, "pos_v": 0.12, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.10, "opacity": 0.82, "finish": "matte_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "smoked_transparent"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#343B43"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#626C76"
				parts["prop_opacity"] = 0.62
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#343B43"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#626C76"
				parts["motor_band_enabled"] = false
				parts["motor_customized"] = true
			if is_quad:
				parts["accessories"] = ["acc_cable_clips"]
				parts["acc_color"] = "#25282D"
				parts["acc_material"] = "tpu_rubber"
			led["customized"] = true
			led["enabled"] = false
			led["sync_zones"] = true
			led["mode"] = "breathing"
			led["brightness"] = 0.65
			led["primary_color"] = "#626C76"
			led["secondary_color"] = "#343B43"
			_set_led_zones(led, {"front": false, "rear": true, "arms": false, "motors": false, "underglow": false, "status": true})

		"cyberpunk":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#16191D", "satin_paint"],
				"body_secondary": ["#171B20", "carbon_gloss"],
				"accent": ["#FF2E91", "tpu_rubber"],
				"motors": ["#00B8BE", "anodized_aluminum"],
				"propellers_front": ["#00B8BE", "translucent_plastic"],
				"propellers_rear": ["#FF2E91", "translucent_plastic"],
				"propellers_tips": ["#F5F7F8", "gloss_paint"],
				"prop_guards": ["#16191D", "abs_plastic"],
				"battery": ["#16191D", "gloss_paint"],
				"battery_strap": ["#293A49", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#00B8BE", "tpu_rubber"],
				"landing_gear": ["#FF2E91", "tpu_rubber"],
				"hardware": ["#00B8BE", "anodized_aluminum"],
			})
			cfg.set_livery({
				"style_id": "cyber_tech",
				"primary_color": "#16191D",
				"secondary_color": "#00B8BE",
				"accent_color": "#FF2E91",
				"scale": 1.35, "intensity": 0.46, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "cyber_core", "category": "cyberpunk",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "finish": "reflective",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "cyber_glitch", "category": "cyberpunk",
				"face": 0, "pos_u": 0.0, "pos_v": 0.14, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.13, "finish": "gloss_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "front_rear"
				parts["prop_front_color"] = "#00B8BE"
				parts["prop_rear_color"] = "#FF2E91"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#F5F7F8"
				parts["prop_opacity"] = 0.54
				parts["prop_customized"] = true
				parts["motors"] = "motor_race_2306"
				parts["motor_bell_color"] = "#00B8BE"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#FF2E91"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#FF2E91"
				parts["motor_customized"] = true
			if is_quad:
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
			led["brightness"] = 1.65
			led["primary_color"] = "#00B8BE"
			led["secondary_color"] = "#FF2E91"
			led["front_color"] = "#00B8BE"
			led["rear_color"] = "#FF2E91"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": true, "status": true})

		"racing_red":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#AE1020", "gloss_paint"],
				"body_secondary": ["#F5F7F8", "gloss_paint"],
				"accent": ["#AE1020", "tpu_rubber"],
				"motors": ["#AE1020", "anodized_aluminum"],
				"propellers_front": ["#AE1020", "gloss_paint"],
				"propellers_rear": ["#F5F7F8", "gloss_paint"],
				"propellers_tips": ["#F5F7F8", "gloss_paint"],
				"prop_guards": ["#AE1020", "abs_plastic"],
				"battery": ["#A30F21", "gloss_paint"],
				"battery_strap": ["#AE1020", "fabric"],
				"camera_housing": ["#16191D", "abs_plastic"],
				"antenna": ["#AE1020", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#424D56", "brushed_metal"],
			})
			cfg.set_livery({
				"style_id": "diagonal_stripes",
				"primary_color": "#AE1020",
				"secondary_color": "#F5F7F8",
				"accent_color": "#16191D",
				"scale": 1.15, "intensity": 0.38, "symmetry": false, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "num_77", "category": "numbers",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "color": "#F5F7F8", "use_tint": true, "finish": "gloss_vinyl",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "racing_apex", "category": "racing",
				"face": 0, "pos_u": 0.0, "pos_v": 0.15, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.12, "finish": "gloss_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "solid_plastic"
				parts["prop_color_mode"] = "front_rear"
				parts["prop_front_color"] = "#AE1020"
				parts["prop_rear_color"] = "#F5F7F8"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#F5F7F8"
				parts["prop_customized"] = true
				parts["motors"] = "motor_race_2306"
				parts["motor_bell_color"] = "#AE1020"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#F5F7F8"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#F5F7F8"
				parts["motor_customized"] = true
			if is_quad:
				parts["accessories"] = ["acc_aero_fin"]
				parts["acc_color"] = "#AE1020"
				parts["acc_material"] = "tpu_rubber"
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = false
			led["front_rear_split"] = true
			led["mode"] = "static"
			led["brightness"] = 1.35
			led["front_color"] = "#F5F7F8"
			led["rear_color"] = "#AE1020"
			led["primary_color"] = "#AE1020"
			led["secondary_color"] = "#F5F7F8"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": false, "status": true})

		"arctic":
			_set_zones(cfg, {
				"frame": ["#666D74", "satin_paint"],
				"body_primary": ["#E0DDD1", "satin_paint"],
				"body_secondary": ["#8B99A5", "satin_paint"],
				"accent": ["#8B99A5", "tpu_rubber"],
				"motors": ["#B9C2CA", "brushed_metal"],
				"propellers_front": ["#8B99A5", "translucent_plastic"],
				"propellers_rear": ["#E9E9E5", "translucent_plastic"],
				"propellers_tips": ["#E0DDD1", "satin_paint"],
				"prop_guards": ["#E9E9E5", "abs_plastic"],
				"battery": ["#E9E9E5", "satin_paint"],
				"battery_strap": ["#626C76", "fabric"],
				"camera_housing": ["#323940", "abs_plastic"],
				"antenna": ["#8B99A5", "tpu_rubber"],
				"landing_gear": ["#89939D", "tpu_rubber"],
				"hardware": ["#B9C2CA", "chrome"],
			})
			cfg.set_livery({
				"style_id": "arctic_camo",
				"primary_color": "#E0DDD1",
				"secondary_color": "#8B99A5",
				"accent_color": "#89939D",
				"scale": 1.25, "intensity": 0.63, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "min_horizon", "category": "minimal",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "color": "#168AFF", "use_tint": true, "finish": "gloss_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "matte_plastic"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#8B99A5"
				parts["prop_hub_color"] = "#E9E9E5"
				parts["prop_tip_color"] = "#E0DDD1"
				parts["prop_opacity"] = 0.48
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#B9C2CA"
				parts["motor_bell_material"] = "brushed_metal"
				parts["motor_crown_color"] = "#E9E9E5"
				parts["motor_nut_color"] = "#8B99A5"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#8B99A5"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "breathing"
			led["brightness"] = 1.40
			led["primary_color"] = "#8B99A5"
			led["secondary_color"] = "#00E5FF"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": false, "status": true})

		"forest":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#555D3D", "matte_paint"],
				"body_secondary": ["#495449", "matte_paint"],
				"accent": ["#254438", "tpu_rubber"],
				"motors": ["#25282D", "matte_paint"],
				"propellers_front": ["#807956", "abs_plastic"],
				"propellers_rear": ["#25282D", "abs_plastic"],
				"propellers_tips": ["#A39976", "matte_paint"],
				"prop_guards": ["#25282D", "tpu_rubber"],
				"battery": ["#254438", "matte_paint"],
				"battery_strap": ["#807956", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#25282D", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#343B43", "brushed_metal"],
			})
			cfg.set_livery({
				"style_id": "forest_camo",
				"primary_color": "#254438",
				"secondary_color": "#555D3D",
				"accent_color": "#495449",
				"scale": 2.05, "intensity": 0.71, "symmetry": false, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "tech_cg_mark", "category": "technical",
				"face": 0, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.13, "color": "#A39976", "use_tint": true, "opacity": 0.86, "finish": "matte_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "matte_plastic"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#25282D"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#555D3D"
				parts["prop_customized"] = true
			if is_quad:
				parts["accessories"] = ["acc_arm_guards"]
				parts["acc_color"] = "#25282D"
				parts["acc_material"] = "tpu_rubber"

		"desert":
			_set_zones(cfg, {
				"frame": ["#25282D", "carbon_matte"],
				"body_primary": ["#C2AB83", "matte_paint"],
				"body_secondary": ["#9B573D", "matte_paint"],
				"accent": ["#967B59", "tpu_rubber"],
				"motors": ["#AE7344", "brushed_metal"],
				"propellers_front": ["#967B59", "abs_plastic"],
				"propellers_rear": ["#25282D", "abs_plastic"],
				"propellers_tips": ["#C2AB83", "matte_paint"],
				"prop_guards": ["#9B573D", "tpu_rubber"],
				"battery": ["#9B573D", "matte_paint"],
				"battery_strap": ["#543727", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#25282D", "tpu_rubber"],
				"landing_gear": ["#25282D", "tpu_rubber"],
				"hardware": ["#343B43", "brushed_metal"],
			})
			cfg.set_livery({
				"style_id": "desert_camo",
				"primary_color": "#C2AB83",
				"secondary_color": "#9B573D",
				"accent_color": "#967B59",
				"scale": 1.25, "intensity": 0.42, "symmetry": false, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "tech_barcode", "category": "technical",
				"face": 0, "pos_u": 0.0, "pos_v": 0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.11, "opacity": 0.90, "finish": "matte_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "matte_plastic"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#25282D"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#C2AB83"
				parts["prop_customized"] = true
			if is_quad:
				parts["accessories"] = ["acc_tpu_bumpers"]
				parts["acc_color"] = "#9B573D"
				parts["acc_material"] = "tpu_rubber"

		"toxic":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_matte"],
				"body_primary": ["#16191D", "satin_paint"],
				"body_secondary": ["#25282D", "carbon_matte"],
				"accent": ["#B7FF21", "tpu_rubber"],
				"motors": ["#42F568", "anodized_aluminum"],
				"propellers_front": ["#B7FF21", "gloss_paint"],
				"propellers_rear": ["#16191D", "gloss_paint"],
				"propellers_tips": ["#42F568", "gloss_paint"],
				"prop_guards": ["#B7FF21", "tpu_rubber"],
				"battery": ["#16191D", "matte_paint"],
				"battery_strap": ["#323938", "fabric"],
				"camera_housing": ["#16191D", "abs_plastic"],
				"antenna": ["#B7FF21", "tpu_rubber"],
				"landing_gear": ["#42F568", "tpu_rubber"],
				"hardware": ["#66713C", "anodized_aluminum"],
			})
			cfg.set_livery({
				"style_id": "geometric",
				"primary_color": "#16191D",
				"secondary_color": "#25282D",
				"accent_color": "#B7FF21",
				"scale": 1.25, "intensity": 0.51, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "ani_viper", "category": "animals",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "finish": "gloss_vinyl",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "geo_shard", "category": "geometric",
				"face": 0, "pos_u": 0.0, "pos_v": 0.14, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.12, "color": "#42F568", "use_tint": true, "finish": "gloss_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_4blade_grip"
				parts["prop_material"] = "transparent"
				parts["prop_color_mode"] = "front_rear"
				parts["prop_front_color"] = "#B7FF21"
				parts["prop_rear_color"] = "#16191D"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#42F568"
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#16191D"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#B7FF21"
				parts["motor_nut_color"] = "#42F568"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#B7FF21"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "pulse"
			led["brightness"] = 1.60
			led["primary_color"] = "#B7FF21"
			led["secondary_color"] = "#42F568"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": true, "status": true})

		"royal_gold":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#16191D", "satin_paint"],
				"body_secondary": ["#25282D", "carbon_gloss"],
				"accent": ["#DE993E", "brushed_metal"],
				"motors": ["#DE993E", "brushed_metal"],
				"propellers_front": ["#16191D", "carbon_gloss"],
				"propellers_rear": ["#16191D", "carbon_gloss"],
				"propellers_tips": ["#DE993E", "metallic_paint"],
				"prop_guards": ["#16191D", "satin_paint"],
				"battery": ["#16191D", "satin_paint"],
				"battery_strap": ["#16191D", "fabric"],
				"camera_housing": ["#16191D", "brushed_metal"],
				"antenna": ["#DE993E", "brushed_metal"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#DE993E", "brushed_metal"],
			})
			cfg.set_livery({
				"style_id": "topographic",
				"primary_color": "#16191D",
				"secondary_color": "#25282D",
				"accent_color": "#DE993E",
				"scale": 1.30, "intensity": 0.28, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "brand_apex_carbon", "category": "brands",
				"face": 0, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.13, "finish": "metallic_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "carbon_style"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#16191D"
				parts["prop_hub_color"] = "#DE993E"
				parts["prop_tip_color"] = "#DE993E"
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#DE993E"
				parts["motor_bell_material"] = "brushed_metal"
				parts["motor_crown_color"] = "#16191D"
				parts["motor_nut_color"] = "#DE993E"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#DE993E"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "static"
			led["brightness"] = 1.25
			led["primary_color"] = "#DE993E"
			led["secondary_color"] = "#FFCA28"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": false, "status": true})

		"electric_blue":
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#154FAE", "anodized_aluminum"],
				"body_secondary": ["#245EDD", "gloss_paint"],
				"accent": ["#00E5FF", "tpu_rubber"],
				"motors": ["#245EDD", "anodized_aluminum"],
				"propellers_front": ["#245EDD", "translucent_plastic"],
				"propellers_rear": ["#00E5FF", "translucent_plastic"],
				"propellers_tips": ["#F5F7F8", "gloss_paint"],
				"prop_guards": ["#112844", "abs_plastic"],
				"battery": ["#164DB6", "anodized_aluminum"],
				"battery_strap": ["#245EDD", "fabric"],
				"camera_housing": ["#112844", "abs_plastic"],
				"antenna": ["#245EDD", "tpu_rubber"],
				"landing_gear": ["#112844", "tpu_rubber"],
				"hardware": ["#B9C2CA", "chrome"],
			})
			cfg.set_livery({
				"style_id": "gradient",
				"primary_color": "#112844",
				"secondary_color": "#245EDD",
				"accent_color": "#F5F7F8",
				"scale": 1.0, "intensity": 0.23, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "brand_volt", "category": "brands",
				"face": 0, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.13, "finish": "gloss_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "solid_plastic"
				parts["prop_color_mode"] = "all"
				parts["prop_all_color"] = "#DAE5F3"
				parts["prop_hub_color"] = "#112844"
				parts["prop_tip_color"] = "#F5F7F8"
				parts["prop_opacity"] = 0.50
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
			led["brightness"] = 1.55
			led["primary_color"] = "#00E5FF"
			led["secondary_color"] = "#245EDD"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": true, "status": true})

		"lava":
			_set_zones(cfg, {
				"frame": ["#16191D", "forged_carbon"],
				"body_primary": ["#16191D", "forged_carbon"],
				"body_secondary": ["#D92332", "metallic_paint"],
				"accent": ["#FF671D", "tpu_rubber"],
				"motors": ["#25282D", "anodized_aluminum"],
				"propellers_front": ["#AA2916", "gloss_paint"],
				"propellers_rear": ["#25282D", "matte_paint"],
				"propellers_tips": ["#FF671D", "gloss_paint"],
				"prop_guards": ["#16191D", "tpu_rubber"],
				"battery": ["#16191D", "matte_paint"],
				"battery_strap": ["#672621", "fabric"],
				"camera_housing": ["#25282D", "abs_plastic"],
				"antenna": ["#AA2916", "tpu_rubber"],
				"landing_gear": ["#25282D", "tpu_rubber"],
				"hardware": ["#432623", "anodized_aluminum"],
			})
			cfg.set_livery({
				"style_id": "abstract",
				"primary_color": "#16191D",
				"secondary_color": "#D92332",
				"accent_color": "#AA2916",
				"scale": 1.20, "intensity": 0.095, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "fs_propwash", "category": "freestyle",
				"face": 0, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "color": "#FF671D", "use_tint": true, "finish": "metallic_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_4blade_grip"
				parts["prop_material"] = "gradient"
				parts["prop_color_mode"] = "front_rear"
				parts["prop_front_color"] = "#AA2916"
				parts["prop_rear_color"] = "#25282D"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#FFCA28"
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#25282D"
				parts["motor_bell_material"] = "anodized_aluminum"
				parts["motor_crown_color"] = "#AA2916"
				parts["motor_nut_color"] = "#FF671D"
				parts["motor_band_enabled"] = true
				parts["motor_band_color"] = "#AA2916"
				parts["motor_customized"] = true
			led["customized"] = true
			led["enabled"] = true
			led["sync_zones"] = true
			led["mode"] = "pulse"
			led["brightness"] = 1.55
			led["primary_color"] = "#FF5B17"
			led["secondary_color"] = "#D92332"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": true, "underglow": true, "status": true})

		"ukraine":
			# Clean geometric blue-gold-carbon freestyle aesthetic (zero flags or military symbols)
			_set_zones(cfg, {
				"frame": ["#16191D", "carbon_gloss"],
				"body_primary": ["#113DAA", "anodized_aluminum"],
				"body_secondary": ["#16191D", "carbon_matte"],
				"accent": ["#FFCA28", "tpu_rubber"],
				"motors": ["#FFCA28", "anodized_aluminum"],
				"propellers_front": ["#113DAA", "anodized_aluminum"],
				"propellers_rear": ["#FFCA28", "gloss_paint"],
				"propellers_tips": ["#FFCA28", "gloss_paint"],
				"prop_guards": ["#1556D8", "abs_plastic"],
				"battery": ["#153887", "anodized_aluminum"],
				"battery_strap": ["#1556D8", "fabric"],
				"camera_housing": ["#16191D", "abs_plastic"],
				"antenna": ["#FFCA28", "tpu_rubber"],
				"landing_gear": ["#16191D", "tpu_rubber"],
				"hardware": ["#546073", "anodized_aluminum"],
			})
			cfg.set_livery({
				"style_id": "geometric",
				"primary_color": "#1556D8",
				"secondary_color": "#16191D",
				"accent_color": "#FFCA28",
				"scale": 1.20, "intensity": 0.41, "symmetry": true, "scope": "body_battery",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "ani_falcon", "category": "animals",
				"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.16, "finish": "gloss_vinyl",
			})
			cfg.add_sticker({
				"type": "decal", "sticker_id": "geo_prism", "category": "geometric",
				"face": 0, "pos_u": 0.0, "pos_v": 0.15, "depth": 0.62, "depth_tol": 0.28,
				"scale": 0.10, "color": "#FFCA28", "use_tint": true, "finish": "metallic_vinyl",
			})
			if is_rotary:
				parts["propellers"] = "prop_3blade_acro"
				parts["prop_material"] = "solid_plastic"
				parts["prop_color_mode"] = "front_rear"
				parts["prop_front_color"] = "#1556D8"
				parts["prop_rear_color"] = "#FFCA28"
				parts["prop_hub_color"] = "#16191D"
				parts["prop_tip_color"] = "#F5F7F8"
				parts["prop_customized"] = true
				parts["motors"] = "motor_freestyle_2207"
				parts["motor_bell_color"] = "#FFCA28"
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
			led["brightness"] = 1.45
			led["front_color"] = "#168AFF"
			led["rear_color"] = "#FFCA28"
			led["primary_color"] = "#168AFF"
			led["secondary_color"] = "#FFCA28"
			_set_led_zones(led, {"front": true, "rear": true, "arms": true, "motors": false, "underglow": true, "status": true})

	# Validate every modular part against the target airframe class before attaching
	parts = _filter_compatible_parts(drone_preset_idx, parts)
	cfg.set_parts(parts)
	if pid in ["royal_gold","arctic","electric_blue","racing_red"]:
		_set_led_zones(led, {"motors": false, "underglow": false, "arms": false})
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
