class_name DroneConfiguration
extends Resource

## Versioned customization configuration for a single drone (Stages 3-8).
## Stores:
##   - Independent per-zone colors, PBR materials, fine surface parameters
##   - 3-role scheme colors (Primary / Secondary / Accent)
##   - Fine-grain per-mesh overrides (Single-Part / Symmetric / Front-Rear Split)
##   - Stage 4 Livery (18 patterns/camouflages with colors, scale, rotation, offset, intensity, symmetry)
##   - Stage 4 Sticker layer stack (15 graphic categories + UA/EN Custom Text, 3D surface anchors,
##     flip/rotate/scale/symmetry/opacity/tint/4 vinyl finishes)
##   - Stage 5 Modular Parts (frame, propellers, motors, battery, camera, antenna, accessories)
##   - Stage 5 6-Zone / 7-Mode Emission LED Lighting
##
## Design data is stored strictly separate from cached composited sticker textures.

const SCHEMA_VERSION := 4

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PartClassifierScript = preload("res://workshop/scripts/drone_part_classifier.gd")
const PartsManagerScript = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDControllerScript = preload("res://workshop/scripts/drone_led_controller.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")

const VALID_VINYL_FINISHES: Array[String] = [
	"matte_vinyl", "gloss_vinyl", "metallic_vinyl", "reflective"
]

const VALID_LIVERY_SCOPES: Array[String] = [
	"body_frame", "body_battery", "all_paintable", "custom"
]

const VALID_TEXT_FONTS: Array[String] = [
	"unbounded", "manrope", "jetbrains", "noto_sans", "noto_serif"
]

const MAX_STICKERS := 32

@export var schema_version: int = SCHEMA_VERSION
@export var drone_preset_index: int = 11
@export var drone_id: String = "freestyle_5"
# Optional v4 cosmetic layer. Stable keys are independent of display names and gallery order.
const FINISHES := ["", "ice", "stealth", "cyberpunk", "racing_red", "arctic", "forest",
		"desert", "toxic", "royal_gold", "electric_blue", "lava", "ukraine",
		"galaxy", "abyss", "violet_storm", "crystal", "liquid_mercury", "aurora_opal"]
@export var finish_id: String = "":
	set(value):
		finish_id = value if value in FINISHES else ""

@export var build_name: String = "Factory"

# 3-role high-level scheme colors (used in Whole Drone / Scheme mode & Stage 6 generator)
@export var scheme_colors: Dictionary = {
	"primary": "#F5F7F8",
	"secondary": "#16191D",
	"accent": "#FF671D",
}

# zone_id -> ZoneStyle Dictionary
@export var zone_styles: Dictionary = {}

# mesh_key (relative path under DroneModel) -> ZoneStyle Dictionary
@export var mesh_overrides: Dictionary = {}

# Stage 4 Livery settings
@export var livery: Dictionary = {}

# Stage 4 Ordered sticker layer stack (index 0 = bottom layer, last = top layer)
@export var stickers: Array = []

# Stage 5 Modular parts configuration (frame, props, motors, battery, camera, antenna, accessories)
@export var parts: Dictionary = {}

# Stage 5 6-Zone / 7-Mode Emission LED lighting configuration
@export var lighting: Dictionary = {}

# Stage 8 Wear, Dirt & Flight Grime configuration
@export var wear: Dictionary = {}


static func create_default(preset_idx: int, id_str: String = "") -> Resource:
	var cfg = new()
	cfg.schema_version = SCHEMA_VERSION
	cfg.drone_preset_index = preset_idx
	cfg.drone_id = id_str
	cfg.build_name = "Factory"
	cfg.scheme_colors = {
		"primary": "#F5F7F8",
		"secondary": "#16191D",
		"accent": "#FF671D",
	}
	cfg.zone_styles = {}
	cfg.mesh_overrides = {}
	cfg.livery = make_default_livery()
	cfg.stickers = []
	cfg.parts = PartsManagerScript.make_default_parts_config()
	cfg.lighting = LEDControllerScript.make_default_led_config()
	cfg.wear = WearDefScript.make_default_wear()
	return cfg


static func make_default_livery() -> Dictionary:
	return {
		"style_id": "solid",
		"primary_color": "#F5F7F8",
		"secondary_color": "#16191D",
		"accent_color": "#FF671D",
		"scale": 1.0,
		"rotation_deg": 0.0,
		"offset_x": 0.0,
		"offset_y": 0.0,
		"intensity": 0.92,
		"symmetry": true,
		"scope": "body_frame",
		"custom_zones": [],
	}


static func sanitize_livery(raw: Variant) -> Dictionary:
	var base := make_default_livery()
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	var sid := str(d.get("style_id", "solid")).strip_edges().to_lower()
	if sid.is_empty():
		sid = "solid"
	var p_hex := PaletteScript.normalize_hex(str(d.get("primary_color", base["primary_color"])))
	var s_hex := PaletteScript.normalize_hex(str(d.get("secondary_color", base["secondary_color"])))
	var a_hex := PaletteScript.normalize_hex(str(d.get("accent_color", base["accent_color"])))
	var sc := str(d.get("scope", "body_frame")).strip_edges().to_lower()
	if not (sc in VALID_LIVERY_SCOPES):
		sc = "body_frame"
	var cz: Array = []
	var raw_cz: Variant = d.get("custom_zones", [])
	if raw_cz is Array:
		for item in (raw_cz as Array):
			var z := str(item)
			if PartClassifierScript.is_paintable_zone(z) and not cz.has(z):
				cz.append(z)
	return {
		"style_id": sid,
		"primary_color": p_hex if not p_hex.is_empty() else str(base["primary_color"]),
		"secondary_color": s_hex if not s_hex.is_empty() else str(base["secondary_color"]),
		"accent_color": a_hex if not a_hex.is_empty() else str(base["accent_color"]),
		"scale": clampf(float(d.get("scale", 1.0)), 0.35, 3.0),
		"rotation_deg": clampf(float(d.get("rotation_deg", 0.0)), -180.0, 180.0),
		"offset_x": clampf(float(d.get("offset_x", 0.0)), -1.0, 1.0),
		"offset_y": clampf(float(d.get("offset_y", 0.0)), -1.0, 1.0),
		"intensity": clampf(float(d.get("intensity", 0.92)), 0.0, 1.0),
		"symmetry": bool(d.get("symmetry", true)),
		"scope": sc,
		"custom_zones": cz,
	}


static func make_sticker_layer(params: Dictionary = {}) -> Dictionary:
	var uid := str(params.get("uid", ""))
	if uid.is_empty():
		uid = "stk_%d_%04x" % [Time.get_ticks_usec(), randi() & 0xFFFF]
	var stype := str(params.get("type", "decal")).strip_edges().to_lower()
	if stype != "text":
		stype = "decal"
	var finish := str(params.get("finish", "gloss_vinyl")).strip_edges().to_lower()
	if not (finish in VALID_VINYL_FINISHES):
		finish = "gloss_vinyl"
	var font_id := str(params.get("font_id", "unbounded")).strip_edges().to_lower()
	if not (font_id in VALID_TEXT_FONTS):
		font_id = "unbounded"
	var align := str(params.get("align", "center")).strip_edges().to_lower()
	if not (align in ["left", "center", "right"]):
		align = "center"
	var col_hex := PaletteScript.normalize_hex(str(params.get("color", "#F5F7F8")))
	if col_hex.is_empty():
		col_hex = "#F5F7F8"
	var out_hex := PaletteScript.normalize_hex(str(params.get("outline_color", "#101318")))
	if out_hex.is_empty():
		out_hex = "#101318"
	var bg_hex := PaletteScript.normalize_hex(str(params.get("badge_color", "#16191D")))
	if bg_hex.is_empty():
		bg_hex = "#16191D"
	var txt := str(params.get("text", "FREESTYLE")).strip_edges()
	if txt.length() > 28:
		txt = txt.substr(0, 28)

	return {
		"uid": uid,
		"type": stype,
		"sticker_id": str(params.get("sticker_id", "fs_powerloop")),
		"category": str(params.get("category", "custom_text" if stype == "text" else "freestyle")),
		"face": clampi(int(params.get("face", 0)), 0, 5),
		"pos_u": clampf(float(params.get("pos_u", 0.0)), -0.48, 0.48),
		"pos_v": clampf(float(params.get("pos_v", 0.0)), -0.48, 0.48),
		"depth": clampf(float(params.get("depth", 0.56)), 0.0, 1.0),
		"depth_tol": clampf(float(params.get("depth_tol", 0.24)), 0.08, 0.65),
		"scale": clampf(float(params.get("scale", 0.22)), 0.05, 0.68),
		"rotation_deg": clampf(float(params.get("rotation_deg", 0.0)), -180.0, 180.0),
		"flip_h": bool(params.get("flip_h", false)),
		"flip_v": bool(params.get("flip_v", false)),
		"symmetry": bool(params.get("symmetry", false)),
		"color": col_hex,
		"use_tint": bool(params.get("use_tint", stype == "text")),
		"opacity": clampf(float(params.get("opacity", 1.0)), 0.10, 1.0),
		"finish": finish,
		"target_zone": str(params.get("target_zone", "body_primary")),
		"text": txt,
		"font_id": font_id,
		"outline_enabled": bool(params.get("outline_enabled", true)),
		"outline_color": out_hex,
		"outline_width": clampi(int(params.get("outline_width", 5)), 1, 12),
		"align": align,
		"badge_bg": bool(params.get("badge_bg", false)),
		"badge_color": bg_hex,
	}


static func make_zone_style(color_hex: String, material_id: String,
		customized: bool = true) -> Dictionary:
	var norm_hex := PaletteScript.normalize_hex(color_hex)
	if norm_hex.is_empty():
		norm_hex = "#F5F7F8"
	var norm_mat := MaterialDefScript.normalize_id(material_id)
	var def := MaterialDefScript.get_definition(norm_mat) as MaterialDefScript
	return {
		"customized": customized,
		"color": norm_hex,
		"material": norm_mat,
		"roughness_offset": 0.0,
		"clearcoat_offset": 0.0,
		"scale": 1.0,
		"opacity": def.default_opacity,
		"pearl_color": def.default_pearl_hex,
		"preserve_detail": def.preserve_source_detail_default,
	}


static func sanitize_zone_style(raw: Variant, fallback_zone: String = "body_primary") -> Dictionary:
	var default_mat := PartClassifierScript.get_zone_default_material(fallback_zone)
	var base := make_zone_style("#F5F7F8", default_mat, false)
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	var mat_id := MaterialDefScript.normalize_id(str(d.get("material", default_mat)))
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	var col_hex := PaletteScript.normalize_hex(str(d.get("color", base["color"])))
	if col_hex.is_empty():
		col_hex = str(base["color"])
	var pearl_hex := PaletteScript.normalize_hex(str(d.get("pearl_color", def.default_pearl_hex)))
	if pearl_hex.is_empty():
		pearl_hex = def.default_pearl_hex
	return {
		"customized": bool(d.get("customized", true)),
		"color": col_hex,
		"material": mat_id,
		"roughness_offset": clampf(float(d.get("roughness_offset", 0.0)), -0.35, 0.35),
		"clearcoat_offset": clampf(float(d.get("clearcoat_offset", 0.0)), -0.50, 0.50),
		"scale": clampf(float(d.get("scale", 1.0)), 0.40, 2.50),
		"opacity": clampf(float(d.get("opacity", def.default_opacity)), 0.20, 0.95),
		"pearl_color": pearl_hex,
		"preserve_detail": clampf(float(d.get("preserve_detail", def.preserve_source_detail_default)), 0.0, 1.0),
	}


func has_livery() -> bool:
	if livery.is_empty():
		return false
	var sid := str(livery.get("style_id", "solid"))
	return sid != "solid" and not sid.is_empty() and float(livery.get("intensity", 0.0)) > 0.005


func has_stickers() -> bool:
	return not stickers.is_empty()


func has_custom_parts() -> bool:
	if parts.is_empty():
		return false
	return not PartsManagerScript.is_parts_stock(parts)


func has_custom_lighting() -> bool:
	if lighting.is_empty():
		return false
	return bool(lighting.get("customized", false))


func has_wear() -> bool:
	return WearDefScript.has_active_wear(wear)


func is_factory() -> bool:
	if not finish_id.is_empty():
		return false
	for zid in zone_styles.keys():
		var st: Dictionary = zone_styles[zid]
		if bool(st.get("customized", false)):
			return false
	for mk in mesh_overrides.keys():
		var st: Dictionary = mesh_overrides[mk]
		if bool(st.get("customized", false)):
			return false
	if has_livery():
		return false
	if has_stickers():
		return false
	if has_custom_parts():
		return false
	if has_custom_lighting():
		return false
	if has_wear():
		return false
	return true


func has_zone_style(zone_id: String) -> bool:
	if not zone_styles.has(zone_id):
		return false
	return bool((zone_styles[zone_id] as Dictionary).get("customized", false))


func get_zone_style(zone_id: String) -> Dictionary:
	if zone_styles.has(zone_id):
		return (zone_styles[zone_id] as Dictionary).duplicate()
	return make_zone_style(
		PartClassifierScript.get_zone_default_color_hex(zone_id),
		PartClassifierScript.get_zone_default_material(zone_id),
		false
	)


func set_zone_style(zone_id: String, style: Dictionary) -> void:
	if PartClassifierScript.is_protected_zone(zone_id):
		return
	var clean := sanitize_zone_style(style, zone_id)
	clean["customized"] = true
	zone_styles[zone_id] = clean


func set_zone_color(zone_id: String, color: Color) -> void:
	if PartClassifierScript.is_protected_zone(zone_id):
		return
	var st := get_zone_style(zone_id)
	st["color"] = PaletteScript.to_hex(color)
	st["customized"] = true
	zone_styles[zone_id] = st


func set_zone_material(zone_id: String, material_id: String) -> void:
	if PartClassifierScript.is_protected_zone(zone_id):
		return
	var st := get_zone_style(zone_id)
	var nid := MaterialDefScript.normalize_id(material_id)
	var def := MaterialDefScript.get_definition(nid) as MaterialDefScript
	st["material"] = nid
	st["roughness_offset"] = 0.0
	st["clearcoat_offset"] = 0.0
	st["opacity"] = def.default_opacity
	st["preserve_detail"] = def.preserve_source_detail_default
	if not PaletteScript.is_valid_hex(str(st.get("pearl_color", ""))):
		st["pearl_color"] = def.default_pearl_hex
	st["customized"] = true
	zone_styles[zone_id] = st


func set_mesh_override(mesh_key: String, zone_id: String, style: Dictionary) -> void:
	if PartClassifierScript.is_protected_zone(zone_id) or mesh_key.is_empty():
		return
	var clean := sanitize_zone_style(style, zone_id)
	clean["customized"] = true
	mesh_overrides[mesh_key] = clean


func clear_mesh_overrides_for_keys(mesh_keys: Array[String]) -> void:
	for k in mesh_keys:
		mesh_overrides.erase(k)


func reset_zone(zone_id: String, mesh_keys: Array[String] = []) -> void:
	zone_styles.erase(zone_id)
	clear_mesh_overrides_for_keys(mesh_keys)


# ----------------------------------------------------------------- Livery Helpers
func get_livery() -> Dictionary:
	if livery.is_empty():
		livery = make_default_livery()
	return livery.duplicate(true)


func set_livery(data: Dictionary) -> void:
	livery = sanitize_livery(data)


func reset_livery() -> void:
	livery = make_default_livery()


# ----------------------------------------------------------------- Sticker Layer Helpers
func find_sticker_index(uid: String) -> int:
	for i in range(stickers.size()):
		if str((stickers[i] as Dictionary).get("uid", "")) == uid:
			return i
	return -1


func get_sticker_by_uid(uid: String) -> Dictionary:
	var idx := find_sticker_index(uid)
	if idx < 0:
		return {}
	return (stickers[idx] as Dictionary).duplicate(true)


func add_sticker(params: Dictionary) -> Dictionary:
	if stickers.size() >= MAX_STICKERS:
		return {}
	var layer := make_sticker_layer(params)
	# Ensure unique UID
	while find_sticker_index(str(layer["uid"])) >= 0:
		layer["uid"] = "stk_%d_%04x" % [Time.get_ticks_usec(), randi() & 0xFFFF]
	stickers.append(layer)
	return layer.duplicate(true)


func update_sticker(uid: String, patch: Dictionary) -> bool:
	var idx := find_sticker_index(uid)
	if idx < 0:
		return false
	var merged: Dictionary = (stickers[idx] as Dictionary).duplicate(true)
	for k in patch.keys():
		if k != "uid":
			merged[k] = patch[k]
	merged["uid"] = uid
	stickers[idx] = make_sticker_layer(merged)
	return true


func remove_sticker(uid: String) -> bool:
	var idx := find_sticker_index(uid)
	if idx < 0:
		return false
	stickers.remove_at(idx)
	return true


func duplicate_sticker(uid: String, offset_u: float = 0.04, offset_v: float = 0.04) -> Dictionary:
	var idx := find_sticker_index(uid)
	if idx < 0 or stickers.size() >= MAX_STICKERS:
		return {}
	var copy: Dictionary = (stickers[idx] as Dictionary).duplicate(true)
	copy["uid"] = ""
	copy["pos_u"] = clampf(float(copy.get("pos_u", 0.0)) + offset_u, -0.46, 0.46)
	copy["pos_v"] = clampf(float(copy.get("pos_v", 0.0)) + offset_v, -0.46, 0.46)
	var clean := make_sticker_layer(copy)
	while find_sticker_index(str(clean["uid"])) >= 0:
		clean["uid"] = "stk_%d_%04x" % [Time.get_ticks_usec(), randi() & 0xFFFF]
	stickers.insert(idx + 1, clean)
	return clean.duplicate(true)


func move_sticker_layer(uid: String, delta: int) -> bool:
	var idx := find_sticker_index(uid)
	if idx < 0:
		return false
	var target := clampi(idx + delta, 0, stickers.size() - 1)
	if target == idx:
		return false
	var item: Dictionary = stickers[idx]
	stickers.remove_at(idx)
	stickers.insert(target, item)
	return true


func clear_stickers() -> void:
	stickers.clear()


# ----------------------------------------------------------------- Stage 5 Modular Parts & LED Helpers
func get_parts() -> Dictionary:
	if parts.is_empty():
		parts = PartsManagerScript.make_default_parts_config()
	return parts.duplicate(true)


func set_parts(data: Dictionary) -> void:
	parts = PartsManagerScript.sanitize_parts_config(data)


func set_part_field(key: String, value: Variant) -> void:
	var cur := get_parts()
	cur[key] = value
	parts = PartsManagerScript.sanitize_parts_config(cur)


func set_installed_part(category: String, part_id: String) -> void:
	var cur := get_parts()
	cur[category] = part_id
	parts = PartsManagerScript.sanitize_parts_config(cur)


func toggle_accessory(accessory_id: String, enabled: bool) -> void:
	var cur := get_parts()
	var accs: Array = (cur.get("accessories", []) as Array).duplicate()
	if enabled:
		if not accs.has(accessory_id):
			accs.append(accessory_id)
	else:
		accs.erase(accessory_id)
	cur["accessories"] = accs
	parts = PartsManagerScript.sanitize_parts_config(cur)


func reset_parts() -> void:
	parts = PartsManagerScript.make_default_parts_config()


func get_lighting() -> Dictionary:
	if lighting.is_empty():
		lighting = LEDControllerScript.make_default_led_config()
	return lighting.duplicate(true)


func set_lighting(data: Dictionary) -> void:
	lighting = LEDControllerScript.sanitize_led_config(data)


func reset_lighting() -> void:
	lighting = LEDControllerScript.make_default_led_config()


# ----------------------------------------------------------------- Stage 8 Wear & Dirt Helpers
func get_wear() -> Dictionary:
	if wear.is_empty():
		wear = WearDefScript.make_default_wear()
	return wear.duplicate(true)


func set_wear(data: Dictionary) -> void:
	wear = WearDefScript.sanitize_wear(data)


func set_wear_preset(preset_id: String) -> void:
	var cur := get_wear()
	wear = WearDefScript.make_preset_wear(
		preset_id,
		str(cur.get("dirt_tint", "#74624E")),
		float(cur.get("flight_grime", 0.0))
	)


func clean_drone() -> void:
	var cur_tint := str(wear.get("dirt_tint", "#74624E"))
	wear = WearDefScript.make_preset_wear("factory_new", cur_tint, 0.0)


func add_flight_grime(delta_grime: float) -> void:
	if delta_grime <= 0.0:
		return
	var cur := get_wear()
	cur["flight_grime"] = clampf(float(cur.get("flight_grime", 0.0)) + delta_grime, 0.0, 1.0)
	if str(cur.get("preset", "factory_new")) == "factory_new":
		cur["preset"] = "custom"
	wear = WearDefScript.sanitize_wear(cur)


func reset_all() -> void:
	finish_id = ""
	zone_styles.clear()
	mesh_overrides.clear()
	livery = make_default_livery()
	stickers.clear()
	parts = PartsManagerScript.make_default_parts_config()
	lighting = LEDControllerScript.make_default_led_config()
	wear = WearDefScript.make_default_wear()
	build_name = "Factory"


## Returns all unique HEX colors currently active in this drone configuration (for Eyedropper).
func get_used_colors() -> Array[String]:
	var out: Array[String] = []
	for zid in zone_styles.keys():
		var st := zone_styles[zid] as Dictionary
		if not bool(st.get("customized", false)):
			continue
		var h := PaletteScript.normalize_hex(str(st.get("color", "")))
		if not h.is_empty() and not out.has(h):
			out.append(h)
	for mk in mesh_overrides.keys():
		var st := mesh_overrides[mk] as Dictionary
		if not bool(st.get("customized", false)):
			continue
		var h := PaletteScript.normalize_hex(str(st.get("color", "")))
		if not h.is_empty() and not out.has(h):
			out.append(h)
	if has_livery():
		for lk in ["primary_color", "secondary_color", "accent_color"]:
			var lh := PaletteScript.normalize_hex(str(livery.get(lk, "")))
			if not lh.is_empty() and not out.has(lh):
				out.append(lh)
	for raw_stk in stickers:
		var sd := raw_stk as Dictionary
		var sh := PaletteScript.normalize_hex(str(sd.get("color", "")))
		if not sh.is_empty() and not out.has(sh):
			out.append(sh)
	if has_custom_parts():
		var p_d := get_parts()
		for pk in ["prop_all_color", "prop_front_color", "motor_bell_color", "batt_wrap_color", "acc_color"]:
			var ph := PaletteScript.normalize_hex(str(p_d.get(pk, "")))
			if not ph.is_empty() and not out.has(ph):
				out.append(ph)
	if has_custom_lighting():
		var l_d := get_lighting()
		for lk2 in ["primary_color", "secondary_color"]:
			var lh2 := PaletteScript.normalize_hex(str(l_d.get(lk2, "")))
			if not lh2.is_empty() and not out.has(lh2):
				out.append(lh2)
	for role in ["primary", "secondary", "accent"]:
		var h := PaletteScript.normalize_hex(str(scheme_colors.get(role, "")))
		if not h.is_empty() and not out.has(h):
			out.append(h)
	return out


func clone_config() -> Resource:
	var c = new()
	c.schema_version = schema_version
	c.drone_preset_index = drone_preset_index
	c.drone_id = drone_id
	c.finish_id = finish_id
	c.build_name = build_name
	c.scheme_colors = scheme_colors.duplicate(true)
	c.zone_styles = zone_styles.duplicate(true)
	c.mesh_overrides = mesh_overrides.duplicate(true)
	c.livery = get_livery()
	c.stickers = stickers.duplicate(true)
	c.parts = get_parts()
	c.lighting = get_lighting()
	c.wear = get_wear()
	return c


func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"drone_preset_index": drone_preset_index,
		"drone_id": drone_id,
		"build_name": build_name,
		"finish_id": finish_id,
		"scheme_colors": scheme_colors.duplicate(true),
		"zone_styles": zone_styles.duplicate(true),
		"mesh_overrides": mesh_overrides.duplicate(true),
		"livery": get_livery(),
		"stickers": stickers.duplicate(true),
		"parts": get_parts(),
		"lighting": get_lighting(),
		"wear": get_wear(),
	}


static func from_dict(data: Dictionary, fallback_preset: int = 11, fallback_id: String = "") -> Resource:
	var cfg = create_default(
		int(data.get("drone_preset_index", fallback_preset)),
		str(data.get("drone_id", fallback_id))
	)
	cfg.schema_version = SCHEMA_VERSION
	cfg.finish_id = str(data.get("finish_id", ""))
	cfg.build_name = str(data.get("build_name", "Custom"))
	var sc: Variant = data.get("scheme_colors", {})
	if sc is Dictionary:
		for role in ["primary", "secondary", "accent"]:
			var nh := PaletteScript.normalize_hex(str((sc as Dictionary).get(role, cfg.scheme_colors[role])))
			if not nh.is_empty():
				cfg.scheme_colors[role] = nh
	var zs: Variant = data.get("zone_styles", {})
	if zs is Dictionary:
		for zid in (zs as Dictionary).keys():
			var zkey := str(zid)
			if PartClassifierScript.is_protected_zone(zkey):
				continue
			var st := sanitize_zone_style((zs as Dictionary)[zid], zkey)
			if bool(st.get("customized", false)):
				cfg.zone_styles[zkey] = st
	var mo: Variant = data.get("mesh_overrides", {})
	if mo is Dictionary:
		for mk in (mo as Dictionary).keys():
			var st := sanitize_zone_style((mo as Dictionary)[mk], "body_primary")
			if bool(st.get("customized", false)):
				cfg.mesh_overrides[str(mk)] = st
	if data.has("livery"):
		cfg.livery = sanitize_livery(data.get("livery", {}))
	var raw_stks: Variant = data.get("stickers", [])
	if raw_stks is Array:
		cfg.stickers = []
		for item in (raw_stks as Array):
			if cfg.stickers.size() >= MAX_STICKERS:
				break
			if item is Dictionary:
				cfg.stickers.append(make_sticker_layer(item as Dictionary))
	if data.has("parts"):
		cfg.parts = PartsManagerScript.sanitize_parts_config(data.get("parts", {}))
	if data.has("lighting"):
		cfg.lighting = LEDControllerScript.sanitize_led_config(data.get("lighting", {}))
	if data.has("wear"):
		cfg.wear = WearDefScript.sanitize_wear(data.get("wear", {}))
	return cfg


func equals_config(other) -> bool:
	if other == null:
		return false
	return JSON.stringify(to_dict()) == JSON.stringify(other.to_dict())
