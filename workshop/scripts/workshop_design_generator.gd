class_name WorkshopDesignGenerator
extends RefCounted

## Smart Harmonious Design Generator (`RANDOM DESIGN`) for DRONE WORKSHOP (Section 20).
## Features:
##   - 9 curated harmony & style modes:
##     Monochromatic, Complementary, Analogous, Triadic, Dark Premium, Racing, Tactical, Neon, Minimal
##   - 60% Primary / 30% Secondary / 10% Accent automotive design color balance
##   - Independent parameter locks: Frame, Materials, Livery, Parts, Stickers, Lighting
##   - Strict material realism rules (never chrome fabric straps, never painted lenses/copper)
##   - Strict airframe compatibility check via DroneStatsCalculator across all 16 drones

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")

const MODE_ORDER: Array[String] = [
	"dark_premium",
	"racing",
	"neon",
	"minimal",
	"tactical",
	"monochromatic",
	"complementary",
	"analogous",
	"triadic",
]

const MODE_META := {
	"monochromatic": {"ua": "Монохром", "en": "Monochromatic"},
	"complementary": {"ua": "Контрастний", "en": "Complementary"},
	"analogous": {"ua": "Аналоговий", "en": "Analogous"},
	"triadic": {"ua": "Тріада", "en": "Triadic"},
	"dark_premium": {"ua": "Темний Преміум", "en": "Dark Premium"},
	"racing": {"ua": "Гоночний", "en": "Racing"},
	"tactical": {"ua": "Природний", "en": "Tactical"},
	"neon": {"ua": "Неон", "en": "Neon"},
	"minimal": {"ua": "Мінімал", "en": "Minimal"},
}

const LOCK_ORDER: Array[String] = [
	"frame", "materials", "livery", "parts", "stickers", "lighting"
]

const LOCK_LABELS := {
	"frame": {"ua": "Рама (карбон)", "en": "Frame"},
	"materials": {"ua": "Матеріали PBR", "en": "Materials"},
	"livery": {"ua": "Ліврея", "en": "Livery"},
	"parts": {"ua": "Деталі / Гвинти", "en": "Parts & Props"},
	"stickers": {"ua": "Наклейки", "en": "Stickers"},
	"lighting": {"ua": "LED-світло", "en": "Lighting"},
}

const VALID_FRAME_MATS: Array[String] = ["carbon_matte", "carbon_gloss", "forged_carbon", "matte_paint", "satin_paint"]
const VALID_BODY_MATS: Array[String] = ["matte_paint", "satin_paint", "gloss_paint", "metallic_paint", "pearlescent", "carbon_gloss"]
const VALID_MOTOR_MATS: Array[String] = ["anodized_aluminum", "brushed_metal", "chrome", "matte_paint"]
const VALID_TPU_MATS: Array[String] = ["tpu_rubber", "abs_plastic"]

const MODE_LIVERIES := {
	"dark_premium": ["topographic", "carbon_pattern", "hexagon", "solid", "honeycomb"],
	"racing": ["racing_stripes", "diagonal_stripes", "dual_tone", "geometric", "carbon_pattern"],
	"neon": ["cyber_tech", "abstract", "splatter", "geometric", "hexagon"],
	"minimal": ["solid", "dual_tone", "topographic", "gradient"],
	"tactical": ["forest_camo", "desert_camo", "urban_camo", "digital_camo", "arctic_camo"],
	"monochromatic": ["gradient", "topographic", "hexagon", "dual_tone", "solid"],
	"complementary": ["racing_stripes", "diagonal_stripes", "geometric", "dual_tone"],
	"analogous": ["gradient", "abstract", "honeycomb", "topographic"],
	"triadic": ["geometric", "splatter", "diagonal_stripes", "abstract"],
}

const MODE_STICKERS := {
	"dark_premium": ["min_wing", "brand_apex_carbon", "tech_serial", "min_ring", "geo_prism"],
	"racing": ["num_07", "num_24", "num_42", "num_77", "racing_apex", "racing_gate", "typo_pro", "brand_nova"],
	"neon": ["cyber_core", "cyber_glitch", "cyber_pulse", "fs_powerloop", "street_spray", "brand_volt"],
	"minimal": ["min_wing", "min_horizon", "min_ring", "tech_cg_mark"],
	"tactical": ["tech_barcode", "tech_cg_mark", "tech_serial", "warn_prop"],
	"monochromatic": ["min_wing", "geo_hex", "tech_grid", "fs_propwash"],
	"complementary": ["fs_powerloop", "racing_turbo", "street_bolt", "brand_sokil"],
	"analogous": ["fs_mattyflip", "geo_target", "ani_falcon", "brand_kinetic"],
	"triadic": ["fs_drip_tag", "street_spray", "geo_shard", "typo_fpv"],
}


static func get_mode_label(mode_id: String, english: bool = false) -> String:
	var m: Dictionary = MODE_META.get(mode_id, MODE_META["dark_premium"])
	return str(m["en" if english else "ua"])


static func get_lock_label(lock_id: String, english: bool = false) -> String:
	var m: Dictionary = LOCK_LABELS.get(lock_id, {})
	if m.is_empty():
		return lock_id.capitalize()
	return str(m["en" if english else "ua"])


static func make_default_locks() -> Dictionary:
	return {
		"frame": false,
		"materials": false,
		"livery": false,
		"parts": false,
		"stickers": false,
		"lighting": false,
	}


## Generates a harmonious, airframe-compatible DroneConfiguration preserving any locked subsystems.
## Returns {"config": DroneConfiguration, "mode_id": String, "primary": String,
##          "secondary": String, "accent": String, "build_name": String}.
static func generate(base_config: ConfigScript, drone_preset_idx: int,
		mode_id: String = "dark_premium", locks: Dictionary = {},
		seed_val: int = -1) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if seed_val >= 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var m_id := mode_id.strip_edges().to_lower()
	if not MODE_META.has(m_id):
		m_id = "dark_premium"

	var did := base_config.drone_id if base_config != null else str(DroneCatalog.preset(drone_preset_idx).get("id", "freestyle_5"))
	var cfg: ConfigScript = base_config.clone_config() as ConfigScript if base_config != null \
			else ConfigScript.create_default(drone_preset_idx, did) as ConfigScript
	cfg.drone_preset_index = drone_preset_idx
	cfg.drone_id = did

	var lock_frame := bool(locks.get("frame", false))
	var lock_mats := bool(locks.get("materials", false))
	var lock_livery := bool(locks.get("livery", false))
	var lock_parts := bool(locks.get("parts", false))
	var lock_stickers := bool(locks.get("stickers", false))
	var lock_lighting := bool(locks.get("lighting", false))

	if not lock_mats:
		cfg.finish_id = ""

	# 1. Generate harmonious 60% Primary / 30% Secondary / 10% Accent palette
	var trio := _generate_60_30_10_palette(m_id, rng)
	var p_hex: String = str(trio["primary"])
	var s_hex: String = str(trio["secondary"])
	var a_hex: String = str(trio["accent"])

	cfg.scheme_colors = {
		"primary": p_hex,
		"secondary": s_hex,
		"accent": a_hex,
	}
	cfg.mesh_overrides.clear()

	# 2. Choose physically authentic PBR finishes per zone (respecting locks!)
	var chosen_mats := _pick_realistic_materials(m_id, rng)
	var zone_assignments := {
		"frame": {"color": p_hex if (m_id in ["dark_premium", "minimal", "tactical", "neon"]) else "#16191D", "mat": str(chosen_mats["frame"])},
		"body_primary": {"color": p_hex, "mat": str(chosen_mats["body"])},
		"body_secondary": {"color": s_hex, "mat": str(chosen_mats["body_sec"])},
		"accent": {"color": a_hex, "mat": "tpu_rubber"},
		"motors": {"color": a_hex if rng.randf() < 0.65 else s_hex, "mat": str(chosen_mats["motor"])},
		"propellers_front": {"color": a_hex, "mat": str(chosen_mats["prop"])},
		"propellers_rear": {"color": s_hex if rng.randf() < 0.55 else "#16191D", "mat": str(chosen_mats["prop"])},
		"propellers_tips": {"color": a_hex if m_id != "minimal" else "#F5F7F8", "mat": "gloss_paint"},
		"prop_guards": {"color": s_hex, "mat": "tpu_rubber"},
		"battery": {"color": "#16191D" if rng.randf() < 0.6 else s_hex, "mat": "matte_paint"},
		"battery_strap": {"color": a_hex if rng.randf() < 0.5 else "#16191D", "mat": "fabric"},
		"camera_housing": {"color": "#25282D" if rng.randf() < 0.7 else s_hex, "mat": "abs_plastic"},
		"antenna": {"color": a_hex if rng.randf() < 0.55 else "#25282D", "mat": "tpu_rubber"},
		"landing_gear": {"color": "#16191D" if rng.randf() < 0.7 else s_hex, "mat": "tpu_rubber"},
		"hardware": {"color": a_hex if m_id in ["dark_premium", "neon"] else "#B9C2CA", "mat": "anodized_aluminum" if m_id in ["dark_premium", "neon"] else "brushed_metal"},
	}

	# Apply color & material rules per zone (NEVER touching protected_lens/copper/tech!)
	for zid in zone_assignments.keys():
		if PartClassifier.is_protected_zone(zid):
			continue
		if lock_frame and zid == "frame":
			continue
		var spec: Dictionary = zone_assignments[zid]
		var target_mat := str(spec["mat"])
		if lock_mats and base_config != null:
			target_mat = str(base_config.get_zone_style(zid).get("material", target_mat))
		var st := ConfigScript.make_zone_style(str(spec["color"]), target_mat, true)
		if target_mat == "pearlescent":
			st["pearl_color"] = a_hex
		elif target_mat == "translucent_plastic":
			st["opacity"] = 0.50
		cfg.set_zone_style(zid, st)

	# 3. Harmonious Livery (unless locked)
	if not lock_livery:
		var liv_pool: Array = MODE_LIVERIES.get(m_id, ["dual_tone", "geometric"])
		var liv_id: String = str(liv_pool[rng.randi_range(0, liv_pool.size() - 1)])
		if liv_id == "solid":
			cfg.reset_livery()
		else:
			cfg.set_livery({
				"style_id": liv_id,
				"primary_color": p_hex,
				"secondary_color": s_hex,
				"accent_color": a_hex,
				"scale": snappedf(rng.randf_range(0.95, 1.45), 0.05),
				"rotation_deg": 0.0,
				"offset_x": 0.0,
				"offset_y": 0.0,
				"intensity": 0.92 if m_id != "minimal" else 0.72,
				"symmetry": not liv_id.ends_with("_camo"),
				"scope": "body_battery",
			})

	# 4. Compatible Modular Parts (unless locked)
	if not lock_parts:
		var cur_parts := cfg.get_parts()
		var new_parts := _generate_compatible_parts(drone_preset_idx, cur_parts, m_id, p_hex, s_hex, a_hex, lock_frame, rng)
		cfg.set_parts(new_parts)

	# 5. Curated Freestyle Stickers (unless locked — zero flags/military)
	if not lock_stickers:
		cfg.clear_stickers()
		var stk_pool: Array = MODE_STICKERS.get(m_id, ["fs_powerloop", "min_wing"])
		var count := 1 if (m_id in ["minimal", "dark_premium", "tactical"]) else rng.randi_range(1, 2)
		var used_ids: Array[String] = []
		var finish := "matte_vinyl" if m_id in ["tactical", "minimal"] else (
			"metallic_vinyl" if m_id == "dark_premium" else ("reflective" if m_id == "neon" else "gloss_vinyl")
		)
		for i in range(count):
			var sid := str(stk_pool[rng.randi_range(0, stk_pool.size() - 1)])
			if used_ids.has(sid) and stk_pool.size() > 1:
				sid = str(stk_pool[(stk_pool.find(sid) + 1) % stk_pool.size()])
			used_ids.append(sid)
			cfg.add_sticker({
				"type": "decal",
				"sticker_id": sid,
				"face": 0,
				"pos_u": 0.0,
				"pos_v": -0.03 if i == 0 else 0.14,
				"depth": 0.62,
				"depth_tol": 0.28,
				"scale": 0.15 if i == 0 else 0.11,
				"color": a_hex,
				"use_tint": true,
				"opacity": 0.94,
				"finish": finish,
			})

	# 6. Accent LED Lighting (unless locked)
	if not lock_lighting:
		var led := LEDController.make_default_led_config()
		if m_id == "tactical":
			led["customized"] = false
		else:
			led["customized"] = true
			led["enabled"] = true
			led["primary_color"] = a_hex
			led["secondary_color"] = s_hex if _color_luma(s_hex) > 0.22 else p_hex
			led["front_color"] = a_hex
			led["rear_color"] = s_hex if _color_luma(s_hex) > 0.25 else "#FF2E91"
			led["sync_zones"] = (m_id != "neon")
			led["front_rear_split"] = (m_id == "neon" or m_id == "racing")
			led["brightness"] = 1.55 if m_id == "neon" else (0.95 if m_id == "minimal" else 1.30)
			var mode_choices := ["static", "breathing", "pulse", "wave", "custom_two"]
			led["mode"] = "custom_two" if m_id == "neon" else ("static" if m_id == "minimal" else str(mode_choices[rng.randi_range(0, 3)]))
			var zdict: Dictionary = led["zones"]
			(zdict["front"] as Dictionary)["enabled"] = true
			(zdict["rear"] as Dictionary)["enabled"] = true
			(zdict["arms"] as Dictionary)["enabled"] = (m_id != "minimal")
			(zdict["motors"] as Dictionary)["enabled"] = (m_id in ["neon", "dark_premium"])
			(zdict["underglow"] as Dictionary)["enabled"] = (m_id in ["neon", "racing"])
			(zdict["status"] as Dictionary)["enabled"] = true
		cfg.set_lighting(led)

	var label := "Gen %s #%02d" % [get_mode_label(m_id, true), rng.randi_range(1, 99)]
	cfg.build_name = label

	return {
		"config": cfg,
		"mode_id": m_id,
		"primary": p_hex,
		"secondary": s_hex,
		"accent": a_hex,
		"build_name": label,
	}


# ==============================================================================
# 60 / 30 / 10 COLOR HARMONY ENGINE
# ==============================================================================
static func _generate_60_30_10_palette(mode_id: String, rng: RandomNumberGenerator) -> Dictionary:
	match mode_id:
		"dark_premium":
			var bases := ["#16191D", "#171B20", "#112844", "#123F32", "#25282D"]
			var secs := ["#25282D", "#343B43", "#626C76"]
			var accs := ["#C7AA72", "#BC8179", "#B66B43", "#00E5FF", "#FF671D", "#B9C2CA", "#D92332"]
			return {
				"primary": bases[rng.randi_range(0, bases.size() - 1)],
				"secondary": secs[rng.randi_range(0, secs.size() - 1)],
				"accent": accs[rng.randi_range(0, accs.size() - 1)],
			}
		"racing":
			var racing_sets := [
				["#D92332", "#16191D", "#F5F7F8"],
				["#1556D8", "#F5F7F8", "#FF671D"],
				["#F5F7F8", "#16191D", "#FF671D"],
				["#16191D", "#FF671D", "#168AFF"],
				["#08A66C", "#16191D", "#FFCA28"],
				["#F04423", "#25282D", "#FFCA28"],
				["#112844", "#E9E9E5", "#D92332"],
			]
			var pick: Array = racing_sets[rng.randi_range(0, racing_sets.size() - 1)]
			return {"primary": pick[0], "secondary": pick[1], "accent": pick[2]}
		"tactical":
			var tac_sets := [
				["#555D3D", "#454F3B", "#A39976"],
				["#254438", "#495449", "#C2AB83"],
				["#C2AB83", "#8C7353", "#25282D"],
				["#967B59", "#5D6468", "#171B20"],
				["#5D6468", "#25282D", "#B9C2CA"],
				["#495449", "#171B20", "#967B59"],
			]
			var pick: Array = tac_sets[rng.randi_range(0, tac_sets.size() - 1)]
			return {"primary": pick[0], "secondary": pick[1], "accent": pick[2]}
		"neon":
			var neon_accs := ["#00E5FF", "#B7FF21", "#FF2E91", "#983DFF", "#FF5B17", "#E8FF26", "#42F568"]
			var a_idx := rng.randi_range(0, neon_accs.size() - 1)
			var s_idx := (a_idx + rng.randi_range(2, neon_accs.size() - 2)) % neon_accs.size()
			return {
				"primary": "#16191D" if rng.randf() < 0.75 else "#171B20",
				"secondary": neon_accs[s_idx],
				"accent": neon_accs[a_idx],
			}
		"minimal":
			var min_sets := [
				["#F5F7F8", "#343B43", "#FF671D"],
				["#16191D", "#343B43", "#F5F7F8"],
				["#E9E9E5", "#89939D", "#168AFF"],
				["#25282D", "#626C76", "#C7AA72"],
				["#F5F7F8", "#B9C2CA", "#08A66C"],
			]
			var pick: Array = min_sets[rng.randi_range(0, min_sets.size() - 1)]
			return {"primary": pick[0], "secondary": pick[1], "accent": pick[2]}
		"monochromatic":
			var h := rng.randf()
			var sat := rng.randf_range(0.32, 0.72)
			var p_c := Color.from_hsv(h, sat * 0.65, rng.randf_range(0.16, 0.34))
			var s_c := Color.from_hsv(h, sat * 0.85, rng.randf_range(0.45, 0.66))
			var a_c := Color.from_hsv(h, clampf(sat * 1.15, 0.40, 0.92), rng.randf_range(0.84, 0.96))
			return {
				"primary": PaletteScript.to_hex(p_c),
				"secondary": PaletteScript.to_hex(s_c),
				"accent": PaletteScript.to_hex(a_c),
			}
		"complementary":
			var h := rng.randf()
			var comp_h := fposmod(h + 0.50, 1.0)
			var p_c := Color.from_hsv(h, rng.randf_range(0.50, 0.78), rng.randf_range(0.24, 0.48))
			var s_c := Color.from_hsv(h, rng.randf_range(0.12, 0.25), rng.randf_range(0.14, 0.24))
			var a_c := Color.from_hsv(comp_h, rng.randf_range(0.76, 0.94), rng.randf_range(0.86, 0.98))
			return {
				"primary": PaletteScript.to_hex(p_c),
				"secondary": PaletteScript.to_hex(s_c),
				"accent": PaletteScript.to_hex(a_c),
			}
		"analogous":
			var h := rng.randf()
			var step := rng.randf_range(0.065, 0.11) * (1.0 if rng.randf() < 0.5 else -1.0)
			var p_c := Color.from_hsv(h, rng.randf_range(0.42, 0.70), rng.randf_range(0.22, 0.44))
			var s_c := Color.from_hsv(fposmod(h + step, 1.0), rng.randf_range(0.55, 0.80), rng.randf_range(0.52, 0.72))
			var a_c := Color.from_hsv(fposmod(h + step * 2.0, 1.0), rng.randf_range(0.72, 0.92), rng.randf_range(0.86, 0.98))
			return {
				"primary": PaletteScript.to_hex(p_c),
				"secondary": PaletteScript.to_hex(s_c),
				"accent": PaletteScript.to_hex(a_c),
			}
		_: # triadic
			var h := rng.randf()
			var p_c := Color.from_hsv(h, rng.randf_range(0.45, 0.74), rng.randf_range(0.20, 0.40))
			var s_c := Color.from_hsv(fposmod(h + 0.333, 1.0), rng.randf_range(0.55, 0.78), rng.randf_range(0.52, 0.74))
			var a_c := Color.from_hsv(fposmod(h + 0.666, 1.0), rng.randf_range(0.76, 0.94), rng.randf_range(0.86, 0.98))
			return {
				"primary": PaletteScript.to_hex(p_c),
				"secondary": PaletteScript.to_hex(s_c),
				"accent": PaletteScript.to_hex(a_c),
			}


static func _pick_realistic_materials(mode_id: String, rng: RandomNumberGenerator) -> Dictionary:
	match mode_id:
		"dark_premium":
			return {
				"frame": "forged_carbon" if rng.randf() < 0.45 else "carbon_gloss",
				"body": "gloss_paint" if rng.randf() < 0.5 else "metallic_paint",
				"body_sec": "carbon_matte",
				"motor": "anodized_aluminum",
				"prop": "carbon_gloss" if rng.randf() < 0.5 else "translucent_plastic",
			}
		"tactical":
			return {
				"frame": "carbon_matte",
				"body": "matte_paint",
				"body_sec": "matte_paint",
				"motor": "matte_paint",
				"prop": "abs_plastic",
			}
		"neon":
			return {
				"frame": "carbon_matte",
				"body": "satin_paint",
				"body_sec": "gloss_paint",
				"motor": "anodized_aluminum",
				"prop": "translucent_plastic",
			}
		"minimal":
			return {
				"frame": "carbon_matte",
				"body": "satin_paint" if rng.randf() < 0.5 else "gloss_paint",
				"body_sec": "matte_paint",
				"motor": "brushed_metal",
				"prop": "satin_paint",
			}
		_:
			var body_pool := ["gloss_paint", "satin_paint", "metallic_paint", "pearlescent"]
			return {
				"frame": "carbon_gloss" if rng.randf() < 0.5 else "carbon_matte",
				"body": str(body_pool[rng.randi_range(0, body_pool.size() - 1)]),
				"body_sec": "satin_paint",
				"motor": "anodized_aluminum",
				"prop": "translucent_plastic" if rng.randf() < 0.45 else "gloss_paint",
			}


static func _generate_compatible_parts(drone_preset_idx: int, cur_parts: Dictionary,
		mode_id: String, p_hex: String, s_hex: String, a_hex: String,
		lock_frame: bool, rng: RandomNumberGenerator) -> Dictionary:
	var out := cur_parts.duplicate(true)
	var af_class := StatsCalc.get_airframe_class(drone_preset_idx)

	# Frame (only if not locked and quad supports modular frames)
	if not lock_frame and af_class == "quad":
		var f_pool := ["frame_stock", "frame_freestyle_x", "frame_deadcat", "frame_racing_ul"]
		if mode_id == "tactical":
			f_pool = ["frame_stock", "frame_reinforced", "frame_longrange"]
		var chosen_f := str(f_pool[rng.randi_range(0, f_pool.size() - 1)])
		var f_chk := StatsCalc.check_part_compatibility(drone_preset_idx, out, chosen_f, 0)
		if bool(f_chk.get("compatible", false)):
			out["frame"] = chosen_f
			out["frame_carbon_material"] = "forged_carbon" if mode_id == "dark_premium" else ("carbon_gloss" if mode_id == "racing" else "carbon_matte")
			out["frame_top_color"] = "#16191D"
			out["frame_bottom_color"] = "#16191D"
			out["frame_standoff_color"] = a_hex
			out["frame_customized"] = (chosen_f != "frame_stock")

	# Propellers (compatible on rotary / wing / vtol; never jet)
	if af_class != "jet":
		var prop_pool := ["prop_3blade_acro", "prop_4blade_grip", "prop_2blade_speed"]
		var chosen_p := str(prop_pool[rng.randi_range(0, prop_pool.size() - 1)])
		var p_chk := StatsCalc.check_part_compatibility(drone_preset_idx, out, chosen_p, 0)
		if bool(p_chk.get("compatible", false)):
			out["propellers"] = chosen_p
			out["prop_material"] = "transparent" if mode_id in ["neon", "analogous"] else (
				"smoked_transparent" if mode_id == "dark_premium" else (
					"matte_plastic" if mode_id == "tactical" else "solid_plastic"
				)
			)
			out["prop_color_mode"] = "front_rear"
			out["prop_front_color"] = a_hex
			out["prop_rear_color"] = "#16191D" if mode_id in ["dark_premium", "neon", "tactical"] else s_hex
			out["prop_all_color"] = a_hex
			out["prop_hub_color"] = "#16191D"
			out["prop_tip_color"] = "#F5F7F8" if mode_id != "tactical" else s_hex
			out["prop_opacity"] = 0.52
			out["prop_customized"] = true

	# Motors (quad / hex only)
	if af_class == "quad" or af_class == "hex":
		var m_pool := ["motor_freestyle_2207", "motor_race_2306"]
		var chosen_m := str(m_pool[rng.randi_range(0, m_pool.size() - 1)])
		var m_chk := StatsCalc.check_part_compatibility(drone_preset_idx, out, chosen_m, 0)
		if bool(m_chk.get("compatible", false)):
			out["motors"] = chosen_m
			out["motor_bell_color"] = a_hex if mode_id in ["dark_premium", "racing", "neon"] else "#343B43"
			out["motor_bell_material"] = "matte_paint" if mode_id == "tactical" else "anodized_aluminum"
			out["motor_crown_color"] = "#16191D"
			out["motor_nut_color"] = "#B9C2CA"
			out["motor_band_enabled"] = (mode_id != "tactical")
			out["motor_band_color"] = a_hex
			out["motor_customized"] = true

	# Subtle compatible accessories on quads
	if af_class == "quad":
		var acc_choices: Array = []
		if mode_id in ["racing", "neon"] and rng.randf() < 0.65:
			acc_choices.append("acc_tpu_bumpers")
		if mode_id == "racing" and rng.randf() < 0.50:
			acc_choices.append("acc_aero_fin")
		if mode_id == "tactical" and rng.randf() < 0.65:
			acc_choices.append("acc_arm_guards")
		var valid_accs: Array = []
		for aid in acc_choices:
			var achk := StatsCalc.check_part_compatibility(drone_preset_idx, out, str(aid), 0)
			if bool(achk.get("compatible", false)):
				valid_accs.append(str(aid))
		out["accessories"] = valid_accs
		out["acc_color"] = a_hex if mode_id != "tactical" else s_hex
		out["acc_material"] = "tpu_rubber"

	return PartsManager.sanitize_parts_config(out)


static func _color_luma(hex_s: String) -> float:
	var c := PaletteScript.parse_hex(hex_s, Color("16191D"))
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
