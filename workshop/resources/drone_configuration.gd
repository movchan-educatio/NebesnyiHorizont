class_name DroneConfiguration
extends Resource

## Versioned customization configuration for a single drone (Stages 3-8).
## Stores independent per-zone colors, PBR materials, fine surface parameters,
## 3-role scheme colors (Primary / Secondary / Accent), and fine-grain per-mesh
## overrides for Single-Part / Symmetric / Front-Rear Split painting.

const SCHEMA_VERSION := 1

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PartClassifierScript = preload("res://workshop/scripts/drone_part_classifier.gd")

@export var schema_version: int = SCHEMA_VERSION
@export var drone_preset_index: int = 11
@export var drone_id: String = "freestyle_5"
@export var build_name: String = "Factory"

# 3-role high-level scheme colors (used in Whole Drone / Scheme mode & Stage 6 generator)
@export var scheme_colors: Dictionary = {
	"primary": "#F5F7F8",
	"secondary": "#16191D",
	"accent": "#FF671D",
}

# zone_id -> ZoneStyle Dictionary:
# {
#   "customized": bool,
#   "color": "#RRGGBB",
#   "material": String (DroneMaterialDefinition.id),
#   "roughness_offset": float (-0.35..+0.35),
#   "clearcoat_offset": float (-0.5..+0.5),
#   "scale": float (0.4..2.5),
#   "opacity": float (0.20..0.95, used when material is translucent),
#   "pearl_color": "#RRGGBB",
#   "preserve_detail": float (0.0..1.0),
# }
@export var zone_styles: Dictionary = {}

# Fine-grain mesh-key overrides for Single-Mesh, Symmetric pair, or Front/Rear split painting
# mesh_key (relative path under DroneModel) -> ZoneStyle Dictionary
@export var mesh_overrides: Dictionary = {}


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
	return cfg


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


func is_factory() -> bool:
	for zid in zone_styles.keys():
		var st: Dictionary = zone_styles[zid]
		if bool(st.get("customized", false)):
			return false
	for mk in mesh_overrides.keys():
		var st: Dictionary = mesh_overrides[mk]
		if bool(st.get("customized", false)):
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


func reset_all() -> void:
	zone_styles.clear()
	mesh_overrides.clear()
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
	c.build_name = build_name
	c.scheme_colors = scheme_colors.duplicate(true)
	c.zone_styles = zone_styles.duplicate(true)
	c.mesh_overrides = mesh_overrides.duplicate(true)
	return c


func to_dict() -> Dictionary:
	return {
		"schema_version": schema_version,
		"drone_preset_index": drone_preset_index,
		"drone_id": drone_id,
		"build_name": build_name,
		"scheme_colors": scheme_colors.duplicate(true),
		"zone_styles": zone_styles.duplicate(true),
		"mesh_overrides": mesh_overrides.duplicate(true),
	}


static func from_dict(data: Dictionary, fallback_preset: int = 11, fallback_id: String = "") -> Resource:
	var cfg = create_default(
		int(data.get("drone_preset_index", fallback_preset)),
		str(data.get("drone_id", fallback_id))
	)
	cfg.schema_version = int(data.get("schema_version", SCHEMA_VERSION))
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
	return cfg


func equals_config(other) -> bool:
	if other == null:
		return false
	return JSON.stringify(to_dict()) == JSON.stringify(other.to_dict())
