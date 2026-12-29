class_name DroneEngineeringSpec
extends RefCounted

## Functional drone hardware engineering layer ("Workshop Pro").
## Unifies modular hardware component tuning (motors, propellers, batteries,
## video/link modules) with Drone Workshop while preserving a clean STOCK vs
## CUSTOM physics switch so default airframe balance stays intact.

const SAVE_PATH := "user://config_G3/workshop_engineering.json"
const BACKUP_PATH := "user://config_G3/workshop_engineering.json.bak"
const SCHEMA_VERSION := 1

const MOTOR_TIERS: Array[Dictionary] = [
	{
		"id": "stock",
		"ua": "Заводські мотори",
		"en": "Factory Motors",
		"desc_ua": "Штатний баланс тяги, моменту та споживання струму.",
		"desc_en": "Stock balance of thrust, torque, and current draw.",
		"mass_delta_g": 0.0,
		"thrust_mult": 1.00,
		"rpm_accel_mult": 1.00,
		"current_mult": 1.00,
		"esc_brake_mult": 1.00,
	},
	{
		"id": "race_high_kv",
		"ua": "2207 2750KV Race",
		"en": "2207 2750KV Race",
		"desc_ua": "Вибуховий підрив та максимальний TWR (+18% тяги, +16% струму).",
		"desc_en": "Explosive punch-out and peak TWR (+18% thrust, +16% current).",
		"mass_delta_g": 12.0,
		"thrust_mult": 1.18,
		"rpm_accel_mult": 1.25,
		"current_mult": 1.16,
		"esc_brake_mult": 1.12,
	},
	{
		"id": "freestyle_2306",
		"ua": "2306 1950KV Juicy",
		"en": "2306 1950KV Juicy",
		"desc_ua": "Лінійний газ у середньому діапазоні та чітке гальмування ротора.",
		"desc_en": "Linear mid-throttle authority and crisp ESC braking.",
		"mass_delta_g": 18.0,
		"thrust_mult": 1.10,
		"rpm_accel_mult": 1.14,
		"current_mult": 1.06,
		"esc_brake_mult": 1.18,
	},
	{
		"id": "longrange_2807",
		"ua": "2807 1300KV Long-Range",
		"en": "2807 1300KV Long-Range",
		"desc_ua": "Економічні високоефективні мотори (-18% струму, більший ресурс польоту).",
		"desc_en": "High-efficiency cruisers (-18% current draw, longer endurance).",
		"mass_delta_g": 56.0,
		"thrust_mult": 0.94,
		"rpm_accel_mult": 0.88,
		"current_mult": 0.82,
		"esc_brake_mult": 0.95,
	},
]

const PROP_TIERS: Array[Dictionary] = [
	{
		"id": "stock",
		"ua": "Заводські пропелери",
		"en": "Factory Propellers",
		"desc_ua": "Штатний крок та кількість лопатей для цієї рами.",
		"desc_en": "Factory pitch and blade count matched to this airframe.",
		"mass_delta_g": 0.0,
		"thrust_mult": 1.00,
		"drag_mult": 1.00,
		"current_mult": 1.00,
		"propwash_mult": 1.00,
	},
	{
		"id": "bi_blade_eco",
		"ua": "2-лопатеві Eco LR",
		"en": "2-Blade Eco LR",
		"desc_ua": "Мінімальний опір і економія батареї (-14% струму, м'якший хват).",
		"desc_en": "Low drag and high efficiency (-14% current, softer corner bite).",
		"mass_delta_g": -4.0,
		"thrust_mult": 0.92,
		"drag_mult": 0.92,
		"current_mult": 0.86,
		"propwash_mult": 0.92,
	},
	{
		"id": "tri_blade_race",
		"ua": "3-лопатеві High-Pitch Race",
		"en": "3-Blade High-Pitch Race",
		"desc_ua": "Агресивний крок: швидший розгін і висока крейсерська швидкість.",
		"desc_en": "Aggressive pitch for high top speed and crisp turn-in.",
		"mass_delta_g": 2.0,
		"thrust_mult": 1.08,
		"drag_mult": 1.03,
		"current_mult": 1.07,
		"propwash_mult": 0.96,
	},
	{
		"id": "quad_blade_grip",
		"ua": "4-лопатеві High-Grip",
		"en": "4-Blade High-Grip",
		"desc_ua": "Максимальний хват у пікіруванні та виході з powerloop.",
		"desc_en": "Maximum bite in dive recoveries and tight powerloops.",
		"mass_delta_g": 8.0,
		"thrust_mult": 1.13,
		"drag_mult": 1.10,
		"current_mult": 1.12,
		"propwash_mult": 0.84,
	},
	{
		"id": "five_blade_cine",
		"ua": "5-лопатеві Cinewhoop",
		"en": "5-Blade Cinewhoop",
		"desc_ua": "Надстабільне зависання й тихий проліт біля перешкод.",
		"desc_en": "Ultra-smooth hover stability for close proximity flying.",
		"mass_delta_g": 12.0,
		"thrust_mult": 1.06,
		"drag_mult": 1.16,
		"current_mult": 1.15,
		"propwash_mult": 0.78,
	},
]

const BATTERY_TIERS: Array[Dictionary] = [
	{
		"id": "stock",
		"ua": "Заводська батарея",
		"en": "Factory Battery",
		"desc_ua": "Штатний акумулятор, розрахований під цей борт.",
		"desc_en": "Factory pack calibrated for this airframe.",
		"override": false,
	},
	{
		"id": "lipo_4s_1500",
		"ua": "4S 1500mAh LiPo Agile",
		"en": "4S 1500mAh LiPo Agile",
		"desc_ua": "Легка 170 г батарея для максимальної маневреності 3–5\".",
		"desc_en": "Lightweight 170 g pack for maximum 3-5\" agility.",
		"override": true,
		"mass_g": 170.0,
		"cells": 4,
		"mah": 1500.0,
		"chemistry": 0,
		"resistance": 0.017,
		"max_current": 115.0,
		"cog_y_mm": 0.0,
	},
	{
		"id": "lipo_6s_1300",
		"ua": "6S 1300mAh 130C Race",
		"en": "6S 1300mAh 130C Race",
		"desc_ua": "Мінімальна просадка напруги (0.014Ω) на повній тязі.",
		"desc_en": "Minimal voltage sag (0.014Ω) under full-throttle punches.",
		"override": true,
		"mass_g": 210.0,
		"cells": 6,
		"mah": 1300.0,
		"chemistry": 0,
		"resistance": 0.014,
		"max_current": 150.0,
		"cog_y_mm": -3.0,
	},
	{
		"id": "lipo_6s_2200",
		"ua": "6S 2200mAh Freestyle+",
		"en": "6S 2200mAh Freestyle+",
		"desc_ua": "Збільшений час фрістайлу із впевненим струмом розряду.",
		"desc_en": "Extended freestyle runtime with strong burst output.",
		"override": true,
		"mass_g": 345.0,
		"cells": 6,
		"mah": 2200.0,
		"chemistry": 0,
		"resistance": 0.018,
		"max_current": 135.0,
		"cog_y_mm": -8.0,
	},
	{
		"id": "liion_6s2p_8400",
		"ua": "6S2P 8400mAh Li-Ion LR",
		"en": "6S2P 8400mAh Li-Ion LR",
		"desc_ua": "Рекордний запас ходу (×3), але відчутний voltage sag та +маса.",
		"desc_en": "Marathon endurance (3x), with noticeable sag and heavier mass.",
		"override": true,
		"mass_g": 590.0,
		"cells": 6,
		"mah": 8400.0,
		"chemistry": 1,
		"resistance": 0.062,
		"max_current": 90.0,
		"cog_y_mm": -16.0,
	},
]

const VTX_TIERS: Array[Dictionary] = [
	{
		"id": "stock",
		"ua": "Штатний VTX / Зв'язок",
		"en": "Factory VTX / Link",
		"desc_ua": "Стандартна дальність радіозв'язку для обраного дрона.",
		"desc_en": "Standard radio range for the selected airframe.",
		"mass_delta_g": 0.0,
		"range_mult": 1.00,
		"ew_immune": false,
		"thermal_capable": false,
	},
	{
		"id": "analog_lr",
		"ua": "Analog 5.8G 1.6W LR",
		"en": "Analog 5.8G 1.6W LR",
		"desc_ua": "+35% дальності радіоканалу з м'якою деградацією сигналу.",
		"desc_en": "+35% radio range with gradual signal falloff.",
		"mass_delta_g": 18.0,
		"range_mult": 1.35,
		"ew_immune": false,
		"thermal_capable": false,
	},
	{
		"id": "digital_o3",
		"ua": "Digital O3 HD Unit",
		"en": "Digital O3 HD Unit",
		"desc_ua": "Чітка картинка та +15% дальності зв'язку (+36 г).",
		"desc_en": "Crisp HD link and +15% range (+36 g).",
		"mass_delta_g": 36.0,
		"range_mult": 1.15,
		"ew_immune": false,
		"thermal_capable": false,
	},
	{
		"id": "thermal_flir",
		"ua": "FLIR Boson Thermal",
		"en": "FLIR Boson Thermal",
		"desc_ua": "Тепловізійний модуль для нічних вильотів і диму (+55 г).",
		"desc_en": "Thermal camera pod for night sorties and smoke (+55 g).",
		"mass_delta_g": 55.0,
		"range_mult": 1.05,
		"ew_immune": false,
		"thermal_capable": true,
	},
	{
		"id": "fiber_spool",
		"ua": "Котушка оптоволокна 2.5 км",
		"en": "Fiber-Optic Spool 2.5 km",
		"desc_ua": "Повний імунітет до куполів РЕБ, але +160 г та ризик обриву.",
		"desc_en": "Immune to EW jamming domes, with +160 g mass and snag risk.",
		"mass_delta_g": 160.0,
		"range_mult": 1.00,
		"ew_immune": true,
		"thermal_capable": false,
	},
]

static var _loaded: bool = false
static var _specs_by_preset: Dictionary = {}


static func make_default_spec() -> Dictionary:
	return {
		"enabled": false,
		"motors": "stock",
		"props": "stock",
		"battery": "stock",
		"vtx_link": "stock",
	}


static func _find_tier(table: Array[Dictionary], tier_id: String) -> Dictionary:
	for row in table:
		if str(row.get("id", "")) == tier_id:
			return row
	return table[0]


static func sanitize_spec(raw: Variant) -> Dictionary:
	var out := make_default_spec()
	if not (raw is Dictionary):
		return out
	var d := raw as Dictionary
	out["enabled"] = bool(d.get("enabled", false))
	out["motors"] = str(_find_tier(MOTOR_TIERS, str(d.get("motors", "stock"))).get("id", "stock"))
	out["props"] = str(_find_tier(PROP_TIERS, str(d.get("props", "stock"))).get("id", "stock"))
	out["battery"] = str(_find_tier(BATTERY_TIERS, str(d.get("battery", "stock"))).get("id", "stock"))
	out["vtx_link"] = str(_find_tier(VTX_TIERS, str(d.get("vtx_link", "stock"))).get("id", "stock"))
	return out


static func is_stock_spec(spec: Dictionary) -> bool:
	if not bool(spec.get("enabled", false)):
		return true
	return str(spec.get("motors", "stock")) == "stock" \
			and str(spec.get("props", "stock")) == "stock" \
			and str(spec.get("battery", "stock")) == "stock" \
			and str(spec.get("vtx_link", "stock")) == "stock"


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_specs_by_preset.clear()
	var parsed := _try_load_json(SAVE_PATH)
	if parsed.is_empty() and FileAccess.file_exists(BACKUP_PATH):
		parsed = _try_load_json(BACKUP_PATH)
	var entries: Variant = parsed.get("drones", {})
	if entries is Dictionary:
		for k in (entries as Dictionary).keys():
			_specs_by_preset[int(str(k))] = sanitize_spec((entries as Dictionary)[k])


static func _try_load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var jp := JSON.new()
	if jp.parse(txt) == OK and jp.data is Dictionary:
		return jp.data as Dictionary
	return {}


static func _save_to_disk() -> Error:
	var dir_abs := ProjectSettings.globalize_path(SAVE_PATH.get_base_dir())
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var drones_dict: Dictionary = {}
	for idx in _specs_by_preset.keys():
		var s: Dictionary = sanitize_spec(_specs_by_preset[idx])
		if not is_stock_spec(s):
			drones_dict[str(idx)] = s
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"drones": drones_dict,
	}
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_PATH))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(SAVE_PATH))
	if err != OK:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(SAVE_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return OK


static func get_spec(preset_index: int) -> Dictionary:
	_ensure_loaded()
	if _specs_by_preset.has(preset_index):
		return sanitize_spec(_specs_by_preset[preset_index])
	return make_default_spec()


static func can_save_custom() -> bool:
	return not FullVersion.enabled or FullVersion.owned


static func save_spec(preset_index: int, spec: Dictionary) -> Error:
	var clean := sanitize_spec(spec)
	if not is_stock_spec(clean) and not can_save_custom():
		return ERR_UNAUTHORIZED
	_ensure_loaded()
	if is_stock_spec(clean):
		_specs_by_preset.erase(preset_index)
	else:
		_specs_by_preset[preset_index] = clean
	return _save_to_disk()


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()


## Computes concrete flight engineering metrics for either Stock or Custom spec.
static func compute_metrics(preset_index: int, spec: Dictionary = {}) -> Dictionary:
	var p: Dictionary = DroneCatalog.preset(preset_index)
	var clean := sanitize_spec(spec)
	var active := bool(clean.get("enabled", false))
	var mot := _find_tier(MOTOR_TIERS, str(clean["motors"]) if active else "stock")
	var prop := _find_tier(PROP_TIERS, str(clean["props"]) if active else "stock")
	var batt := _find_tier(BATTERY_TIERS, str(clean["battery"]) if active else "stock")
	var vtx := _find_tier(VTX_TIERS, str(clean["vtx_link"]) if active else "stock")

	var base_dry_g := float(p.get("dry", 0.42)) * 1000.0
	var base_batt_g := float(p.get("batt", 0.18)) * 1000.0
	var payload_g := float(p.get("payload_mass", 0.0)) * 1000.0
	var base_twr := float(p.get("twr", 6.5))
	var base_mah := float(p.get("battery_mah", 1500.0)) * 1.45
	var base_max_a := float(p.get("battery_max_current", 95.0))
	var base_cells := int(p.get("battery_cells", 6))
	var base_chem := int(p.get("battery_chemistry", 0))
	var base_res := float(p.get("battery_resistance", 0.065 if base_chem == 1 else 0.018))

	var dry_g := maxf(80.0, base_dry_g + float(mot["mass_delta_g"]) + float(prop["mass_delta_g"]) + float(vtx["mass_delta_g"]))
	var batt_g := float(batt.get("mass_g", base_batt_g)) if bool(batt.get("override", false)) else base_batt_g
	var mah := float(batt.get("mah", base_mah)) * 1.45 if bool(batt.get("override", false)) else base_mah
	var cells := int(batt.get("cells", base_cells)) if bool(batt.get("override", false)) else base_cells
	var chem := int(batt.get("chemistry", base_chem)) if bool(batt.get("override", false)) else base_chem
	var resistance := float(batt.get("resistance", base_res)) if bool(batt.get("override", false)) else base_res
	var max_current := float(batt.get("max_current", base_max_a)) if bool(batt.get("override", false)) else base_max_a

	var base_total_g := maxf(100.0, base_dry_g + base_batt_g + payload_g)
	var total_g := maxf(100.0, dry_g + batt_g + payload_g)
	var base_max_thrust_g := base_total_g * base_twr
	var voltage_ratio := clampf(float(cells) / float(maxi(base_cells, 1)), 0.72, 1.30)
	var thrust_mult := float(mot["thrust_mult"]) * float(prop["thrust_mult"]) * lerpf(1.0, voltage_ratio, 0.45)
	var max_thrust_g := base_max_thrust_g * thrust_mult
	var twr := max_thrust_g / total_g
	var hover_pct := clampf((1.0 / maxf(twr, 1.05)) * 100.0, 8.0, 95.0)

	var current_mult := float(mot["current_mult"]) * float(prop["current_mult"])
	var hover_draw_a := maxf(4.0, (total_g / 1000.0) * 18.5 * current_mult * (6.0 / float(maxi(cells, 1))))
	var flight_time_min := clampf((mah / 1000.0) / hover_draw_a * 60.0 * 0.78, 1.5, 48.0)

	var drag_mult := float(prop["drag_mult"])
	var base_top_kmh := clampf(sqrt(maxf(base_twr, 1.5)) * 52.0, 45.0, 240.0)
	var top_speed_kmh := clampf(base_top_kmh * sqrt(maxf(twr / maxf(base_twr, 0.5), 0.35)) / sqrt(drag_mult), 35.0, 260.0)

	var vtx_range_m := 680.0 * float(vtx["range_mult"])
	var cog_y_mm := float(batt.get("cog_y_mm", 0.0)) if bool(batt.get("override", false)) else 0.0
	if bool(vtx.get("ew_immune", false)):
		cog_y_mm -= 6.0

	return {
		"enabled": active,
		"dry_g": dry_g,
		"battery_g": batt_g,
		"payload_g": payload_g,
		"total_g": total_g,
		"max_thrust_g": max_thrust_g,
		"twr": twr,
		"hover_pct": hover_pct,
		"flight_time_min": flight_time_min,
		"top_speed_kmh": top_speed_kmh,
		"vtx_range_m": vtx_range_m,
		"cog_y_mm": cog_y_mm,
		"battery_cells": cells,
		"battery_mah": mah,
		"battery_chemistry": chem,
		"battery_resistance": resistance,
		"battery_max_current": max_current * current_mult,
		"thrust_mult": thrust_mult,
		"rpm_accel_mult": float(mot["rpm_accel_mult"]),
		"esc_brake_mult": float(mot["esc_brake_mult"]),
		"drag_mult": drag_mult,
		"propwash_mult": float(prop["propwash_mult"]),
		"ew_immune": bool(vtx.get("ew_immune", false)),
		"thermal_capable": bool(vtx.get("thermal_capable", false)),
	}


static func get_active_flight_patch(preset_index: int) -> Dictionary:
	if not can_save_custom():
		return {}
	var spec := get_spec(preset_index)
	if is_stock_spec(spec):
		return {}
	return compute_metrics(preset_index, spec)
