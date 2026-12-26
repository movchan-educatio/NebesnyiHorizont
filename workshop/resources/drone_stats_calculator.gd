class_name DroneStatsCalculator
extends RefCounted

## Real-data Telemetry & Modular Compatibility Engine for DRONE WORKSHOP (Sections 11 & 18).
## Strictly separates:
##   - Cosmetic customization (paint, materials, liveries, stickers, LEDs) -> ZERO physics impact.
##   - Modular parts -> honest transparent spec deltas derived from DroneCatalog.preset()
##     and DronePartDefinition metadata, plus automatic physical compatibility validation.

const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")


## Classifies any DroneCatalog preset into an airframe class for part compatibility checks.
static func get_airframe_class(preset_idx: int) -> String:
	var p := DroneCatalog.preset(preset_idx)
	if bool(p.get("is_jet", false)):
		return "jet"
	if bool(p.get("fixed_wing", false)) or bool(p.get("pusher", false)):
		return "wing"
	if bool(p.get("heavy_bomber", false)):
		return "hex"
	if DroneCatalog.is_aircraft(preset_idx):
		return "vtol"
	return "quad"


## Checks compatibility of a single part against the current drone & current modular build.
## Returns: {
##   "compatible": bool,
##   "warnings": Array[String],
##   "errors": Array[String],
##   "auto_adjustments": Array[Dictionary], # [{category, from_id, to_id, reason_ua, reason_en}]
##   "sticker_warning": bool,
## }
static func check_part_compatibility(preset_idx: int, current_parts: Dictionary,
		part_id: String, active_stickers_count: int = 0) -> Dictionary:
	var out := {
		"compatible": true,
		"warnings": [] as Array[String],
		"errors": [] as Array[String],
		"auto_adjustments": [] as Array[Dictionary],
		"sticker_warning": false,
	}
	var def := PartDefScript.get_part(part_id) as PartDefScript
	if def == null:
		out["compatible"] = false
		(out["errors"] as Array[String]).append("Unknown part: " + part_id)
		return out
	if def.part_style == "stock":
		return out

	var p := DroneCatalog.preset(preset_idx)
	var af_class := get_airframe_class(preset_idx)
	var prop_d := float(p.get("prop_d", 5.0))
	var en := MenuUI.is_english()

	# 1. Airframe class compatibility (quad vs hex vs fixed-wing vs jet)
	if not def.compatible_classes.has("all") and not def.compatible_classes.has(af_class):
		out["compatible"] = false
		(out["errors"] as Array[String]).append(
			("Incompatible with %s airframe class" if en else "Несумісно з типом борту (%s)") % af_class.to_upper()
		)
		return out

	# 2. Prop diameter clearance check
	if prop_d < def.min_prop_inch - 0.05 or prop_d > def.max_prop_inch + 0.05:
		out["compatible"] = false
		(out["errors"] as Array[String]).append(
			("Requires %.0f\"–%.0f\" class airframe (current: %.1f\")" if en else "Потрібна рама класу %.0f\"–%.0f\" (поточна: %.1f\")") % [
				def.min_prop_inch, def.max_prop_inch, prop_d
			]
		)
		return out

	# 3. Frame change cascade checks (battery weight limit, prop guards overlap, stickers notice)
	if def.category == "frame":
		var cur_batt_id := str(current_parts.get("battery", "batt_stock"))
		var batt_def := PartDefScript.get_part(cur_batt_id) as PartDefScript
		if batt_def != null and batt_def.part_style != "stock":
			var bw := float(batt_def.stats.get("weight_g", 200.0))
			if bw > def.max_battery_g:
				(out["warnings"] as Array[String]).append(
					("Battery %s (%.0fg) exceeds frame limit (%.0fg) — will switch to 4S 1300mAh" if en
					else "Батарея %s (%.0f г) заважка для рами (ліміт %.0f г) — автозаміна на 4S 1300mAh") % [
						batt_def.get_label(en), bw, def.max_battery_g
					]
				)
				(out["auto_adjustments"] as Array[Dictionary]).append({
					"category": "battery",
					"from_id": cur_batt_id,
					"to_id": "batt_4s_1300",
					"reason_ua": "Автопідбір легкої батареї під раму",
					"reason_en": "Auto-fit lightweight pack for frame",
				})
		# Cinewhoop frame already integrates ducts -> disable separate prop_guards to avoid double rings!
		var accs: Array = current_parts.get("accessories", [])
		if def.id == "frame_cinewhoop" and accs.has("acc_prop_guards"):
			(out["warnings"] as Array[String]).append(
				"Cinewhoop frame has integrated ducts — separate Prop Guards will be removed" if en
				else "Рама Cinewhoop вже має вбудовані дакти — окремий захист пропелерів буде знято"
			)
			(out["auto_adjustments"] as Array[Dictionary]).append({
				"category": "accessory_remove",
				"from_id": "acc_prop_guards",
				"to_id": "",
				"reason_ua": "Уникнення подвійних кілець захисту",
				"reason_en": "Prevent overlapping duct rings",
			})
		if active_stickers_count > 0 and str(current_parts.get("frame", "frame_stock")) != def.id:
			out["sticker_warning"] = true
			(out["warnings"] as Array[String]).append(
				("Frame geometry changes: %d active sticker(s) will re-project onto the new hull" if en
				else "Зміна геометрії рами: %d активн. наклейок перепроєктуються на нову раму") % active_stickers_count
			)

	# 4. Battery vs active frame check
	if def.category == "battery":
		var cur_frame := PartDefScript.get_part(str(current_parts.get("frame", "frame_stock"))) as PartDefScript
		var limit_g := cur_frame.max_battery_g if (cur_frame != null and cur_frame.part_style != "stock") else (280.0 if prop_d <= 3.5 else 1600.0)
		var bw := float(def.stats.get("weight_g", 180.0))
		if bw > limit_g:
			out["compatible"] = false
			(out["errors"] as Array[String]).append(
				("Too heavy/large (%.0fg) for current frame (max %.0fg)" if en else "Занадто велика/важка (%.0f г) для цієї рами (макс %.0f г)") % [bw, limit_g]
			)
			return out

	# 5. Prop guards vs cinewhoop frame (already ducted)
	if def.id == "acc_prop_guards":
		if str(current_parts.get("frame", "frame_stock")) == "frame_cinewhoop" or str(p.get("id", "")) in ["freestyle_3", "komar"]:
			(out["warnings"] as Array[String]).append(
				"Airframe already has integrated ducts — rings will sit flush as outer bumper trim" if en
				else "Цей дрон уже має кільця — захист стане зовнішнім TPU-бампером"
			)

	return out


## Validates an entire modular parts dictionary, returning clean errors/warnings summary.
static func validate_build(preset_idx: int, parts: Dictionary, active_stickers_count: int = 0) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
		var pid := str(parts.get(cat, PartDefScript.get_default_part_id(cat)))
		var res := check_part_compatibility(preset_idx, parts, pid, 0)
		for e in res["errors"]:
			if not errors.has(e):
				errors.append(str(e))
		for w in res["warnings"]:
			if not warnings.has(w):
				warnings.append(str(w))
	var accs: Array = parts.get("accessories", [])
	for raw_a in accs:
		var res := check_part_compatibility(preset_idx, parts, str(raw_a), 0)
		for e in res["errors"]:
			if not errors.has(e):
				errors.append(str(e))
		for w in res["warnings"]:
			if not warnings.has(w):
				warnings.append(str(w))
	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"stickers_count": active_stickers_count,
	}


## Computes honest physical metrics for a drone + its modular parts dictionary.
static func compute_metrics(preset_idx: int, parts: Dictionary) -> Dictionary:
	var p := DroneCatalog.preset(preset_idx)
	var base_dry_g := float(p.get("dry", 0.38)) * 1000.0
	var base_batt_g := float(p.get("batt", 0.24)) * 1000.0
	var base_pay_g := float(p.get("payload_mass", 0.0)) * 1000.0
	var base_twr := float(p.get("twr", 5.5))
	var base_rate := float(p.get("rate", 800.0))
	var base_mah := float(p.get("battery_mah", 1500.0))
	var base_cells := 4 if float(p.get("prop_d", 5.0)) <= 3.5 else 6
	var base_v := float(base_cells) * 3.7

	var delta_dry_g := 0.0
	var thrust_mult := 1.0
	var speed_bonus := 0.0
	var agility_bonus := 0.0
	var stability_bonus := 0.0
	var durability_bonus := 0.0

	for cat in ["frame", "propellers", "motors", "camera", "antenna"]:
		var pid := str(parts.get(cat, PartDefScript.get_default_part_id(cat)))
		var def := PartDefScript.get_part(pid) as PartDefScript
		if def == null or def.part_style == "stock":
			continue
		var st := def.stats
		delta_dry_g += float(st.get("weight_g", 0.0))
		thrust_mult *= float(st.get("thrust_mult", 1.0))
		speed_bonus += float(st.get("speed_delta", 0.0))
		agility_bonus += float(st.get("agility", 0.0))
		stability_bonus += float(st.get("stability", 0.0))
		durability_bonus += float(st.get("durability", 0.0))

	for raw_acc in parts.get("accessories", []):
		var adef := PartDefScript.get_part(str(raw_acc)) as PartDefScript
		if adef == null:
			continue
		var st := adef.stats
		delta_dry_g += float(st.get("weight_g", 0.0))
		agility_bonus += float(st.get("agility", 0.0))
		stability_bonus += float(st.get("stability", 0.0))
		durability_bonus += float(st.get("durability", 0.0))

	var eff_batt_g := base_batt_g
	var eff_mah := base_mah
	var eff_v := base_v
	var eff_cells := base_cells
	var batt_def := PartDefScript.get_part(str(parts.get("battery", "batt_stock"))) as PartDefScript
	if batt_def != null and not bool(batt_def.stats.get("use_stock", false)):
		eff_batt_g = float(batt_def.stats.get("weight_g", base_batt_g))
		eff_mah = float(batt_def.stats.get("capacity_mah", base_mah))
		eff_v = float(batt_def.stats.get("voltage_v", base_v))
		eff_cells = int(batt_def.stats.get("cells", base_cells))

	var base_total_g := maxf(base_dry_g + base_batt_g + base_pay_g, 50.0)
	var eff_total_g := maxf(base_dry_g + delta_dry_g + eff_batt_g + base_pay_g, 50.0)

	var base_thrust_g := base_total_g * base_twr
	var eff_thrust_g := base_thrust_g * thrust_mult
	var eff_twr := eff_thrust_g / eff_total_g

	var base_top_kmh := clampf(55.0 + base_twr * 16.0, 50.0, 320.0)
	if p.has("max_speed_empty"):
		base_top_kmh = float(p["max_speed_empty"]) * 3.6
	var eff_top_kmh := clampf(base_top_kmh * (eff_twr / maxf(base_twr, 0.5)) * 0.45 + base_top_kmh * 0.55 + speed_bonus, 35.0, 340.0)

	var accel_score := clampf(eff_twr / 8.5 * 100.0, 15.0, 100.0)
	var agility_score := clampf((base_rate / 1100.0) * 84.0 + (base_total_g / eff_total_g - 1.0) * 35.0 + agility_bonus, 12.0, 100.0)
	var stability_score := clampf(62.0 + stability_bonus + clampf((eff_total_g - 250.0) / 80.0, 0.0, 18.0), 15.0, 100.0)
	var durability_score := clampf(58.0 + durability_bonus, 15.0, 100.0)

	var energy_wh := (eff_mah / 1000.0) * eff_v * 0.80
	var hover_w := maxf((eff_total_g / 1000.0) * 168.0, 12.0)
	var flight_min := clampf((energy_wh / hover_w) * 60.0, 2.0, 55.0)

	return {
		"weight_g": eff_total_g,
		"dry_g": maxf(base_dry_g + delta_dry_g, 30.0),
		"battery_g": eff_batt_g,
		"twr": eff_twr,
		"top_speed_kmh": eff_top_kmh,
		"acceleration": accel_score,
		"agility": agility_score,
		"stability": stability_score,
		"flight_time_min": flight_min,
		"durability": durability_score,
		"capacity_mah": eff_mah,
		"voltage_v": eff_v,
		"cells": eff_cells,
	}


## Produces structured comparison rows between saved config parts and working preview parts.
static func build_comparison_rows(preset_idx: int, saved_parts: Dictionary,
		working_parts: Dictionary, english: bool = false) -> Array[Dictionary]:
	var cur := compute_metrics(preset_idx, saved_parts)
	var nxt := compute_metrics(preset_idx, working_parts)
	var rows: Array[Dictionary] = []

	var specs := [
		{
			"key": "weight_g",
			"ua": "Вага (AUW)", "en": "Weight (AUW)",
			"unit_ua": "г", "unit_en": "g", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": true, "max_ref": 1600.0, "invert_bar": true,
		},
		{
			"key": "twr",
			"ua": "Тяга (TWR)", "en": "Power (TWR)",
			"unit_ua": ":1", "unit_en": ":1", "fmt": "%.2f", "dfmt": "%+.2f",
			"lower_better": false, "max_ref": 8.5, "invert_bar": false,
		},
		{
			"key": "top_speed_kmh",
			"ua": "Макс. швидкість", "en": "Top Speed",
			"unit_ua": "км/г", "unit_en": "km/h", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": false, "max_ref": 220.0, "invert_bar": false,
		},
		{
			"key": "acceleration",
			"ua": "Прискорення", "en": "Acceleration",
			"unit_ua": "", "unit_en": "", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": false, "max_ref": 100.0, "invert_bar": false,
		},
		{
			"key": "agility",
			"ua": "Маневреність", "en": "Agility",
			"unit_ua": "", "unit_en": "", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": false, "max_ref": 100.0, "invert_bar": false,
		},
		{
			"key": "stability",
			"ua": "Стабільність", "en": "Stability",
			"unit_ua": "", "unit_en": "", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": false, "max_ref": 100.0, "invert_bar": false,
		},
		{
			"key": "flight_time_min",
			"ua": "Час польоту", "en": "Flight Time",
			"unit_ua": "хв", "unit_en": "min", "fmt": "%.1f", "dfmt": "%+.1f",
			"lower_better": false, "max_ref": 25.0, "invert_bar": false,
		},
		{
			"key": "durability",
			"ua": "Міцність", "en": "Durability",
			"unit_ua": "", "unit_en": "", "fmt": "%.0f", "dfmt": "%+.0f",
			"lower_better": false, "max_ref": 100.0, "invert_bar": false,
		},
	]

	for s in specs:
		var k: String = str(s["key"])
		var cv: float = float(cur[k])
		var nv: float = float(nxt[k])
		var delta := nv - cv
		var lower_better: bool = bool(s["lower_better"])
		var status := "same"
		if absf(delta) > 0.04:
			var is_good := (delta < 0.0) if lower_better else (delta > 0.0)
			status = "improved" if is_good else "degraded"
		var unit := str(s["unit_en" if english else "unit_ua"])
		var fmt := str(s["fmt"])
		var dfmt := str(s["dfmt"])
		var spacer := " " if (not unit.is_empty() and not unit.begins_with(":")) else ""
		var cur_str := (fmt % cv) + spacer + unit
		var new_str := (fmt % nv) + spacer + unit
		var delta_str := "" if status == "same" else ((dfmt % delta) + spacer + unit)
		var ref_m: float = float(s["max_ref"])
		var ratio := clampf(1.0 - nv / ref_m, 0.10, 0.96) if bool(s["invert_bar"]) else clampf(nv / ref_m, 0.10, 1.0)
		rows.append({
			"key": k,
			"label": str(s["en" if english else "ua"]),
			"current_val": cv,
			"new_val": nv,
			"delta": delta,
			"current_str": cur_str,
			"new_str": new_str,
			"delta_str": delta_str,
			"status": status,
			"ratio": ratio,
		})
	return rows
