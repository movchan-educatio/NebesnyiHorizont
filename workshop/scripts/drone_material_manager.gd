class_name DroneMaterialManager
extends RefCounted

## Central PBR Material & Paint Engine for DRONE WORKSHOP (Stages 3-8).
## Guarantees:
##   - Zero shared ArrayMesh mutation: all changes apply via instance-local overrides only.
##   - Zero muddy multiply / double gamma: uses calibrated linear shaders with neutral detail extraction.
##   - Strict protection of `protected_lens`, `protected_copper`, and `protected_tech`.
##   - Zero shader recompilation during interactive color/material dragging (reuses ShaderMaterials).
##   - Automatic FpvPropBlurDisk tint synchronization when propeller colors change.
##   - Seamless support across all 16 drone models (including 0-UV meshes via triplanar projection)
##     and all 3 QualityManager levels (LOW / MEDIUM / HIGH).

const OPAQUE_SHADER: Shader = preload("res://workshop/shaders/customizable_surface.gdshader")
const OPAQUE_2SIDED_SHADER: Shader = preload("res://workshop/shaders/customizable_surface_2sided.gdshader")
const TRANSLUCENT_SHADER: Shader = preload("res://workshop/shaders/translucent_surface.gdshader")
const LENS_OPTICS_SHADER: Shader = preload("res://workshop/shaders/workshop_lens_optics.gdshader")

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")

const TWO_SIDED_ZONES: Array[String] = [
	"propellers_front",
	"propellers_rear",
	"propellers_tips",
	"battery_strap",
]

static var _texture_luma_cache: Dictionary = {} # instance_id/path -> float linear mean luminance
static var _shared_lens_mat: ShaderMaterial = null


static func _get_lens_optics_material() -> ShaderMaterial:
	if _shared_lens_mat == null:
		_shared_lens_mat = ShaderMaterial.new()
		_shared_lens_mat.shader = LENS_OPTICS_SHADER
	return _shared_lens_mat


## Captures every mesh's pristine factory materials and normalized metric scale once.
## Safe to call repeatedly; idempotent per model instance.
static func ensure_model_snapshot(model: Node3D, classification: Dictionary) -> void:
	if model == null or not is_instance_valid(model):
		return
	if model.has_meta("workshop_mat_snapshot"):
		return

	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})
	var model_inv := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY

	# Measure unscaled model span so triplanar weave density matches across 3" to 2.8m drones
	var full_box := AABB()
	var first := true
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var rel_xf := (model_inv * mi.global_transform) if (model.is_inside_tree() and mi.is_inside_tree()) else mi.transform
		var wb := rel_xf * mi.get_aabb()
		full_box = wb if first else full_box.merge(wb)
		first = false
	var model_span := maxf(maxf(full_box.size.x, full_box.size.z), 0.14)
	# Reference span ~0.26m (5" quad) -> metric_scale maps model extents cleanly into ~1.0 unit
	var norm_factor := 1.0 / maxf(model_span, 0.10)

	var snapshot: Dictionary = {} # instance_id -> Dictionary
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var s_count := mi.mesh.get_surface_count()
		var surf_overrides: Array = []
		var surf_sources: Array = []
		for s in range(s_count):
			var ov := mi.get_surface_override_material(s)
			surf_overrides.append(ov)
			var eff := mi.material_override if mi.material_override != null else (ov if ov != null else mi.mesh.surface_get_material(s))
			surf_sources.append(_extract_source_info(eff))

		var rel_xf := (model_inv * mi.global_transform) if (model.is_inside_tree() and mi.is_inside_tree()) else mi.transform
		var b_scale := rel_xf.basis.get_scale()
		var metric_scale := Vector3(
			absf(b_scale.x) * norm_factor,
			absf(b_scale.y) * norm_factor,
			absf(b_scale.z) * norm_factor
		)
		# Clamp extreme non-uniform sub-mesh scales to safe values
		metric_scale.x = clampf(metric_scale.x, 0.05, 80.0)
		metric_scale.y = clampf(metric_scale.y, 0.05, 80.0)
		metric_scale.z = clampf(metric_scale.z, 0.05, 80.0)

		var lname := String(mi.name).to_lower()
		snapshot[mi.get_instance_id()] = {
			"mesh": mi,
			"orig_override": mi.material_override,
			"orig_surfaces": surf_overrides,
			"surf_sources": surf_sources,
			"metric_scale": metric_scale,
			"is_vent": lname.ends_with("_vents") or lname.contains("_vent"),
		}

	# Also snapshot FpvPropBlurDisk base tint colors so reset_all restores factory blur tint
	var blur_snap: Dictionary = {}
	for node in model.find_children("FpvPropBlurDisk", "MeshInstance3D", true, false):
		var bd := node as MeshInstance3D
		if bd != null and bd.material_override is ShaderMaterial:
			var sm := bd.material_override as ShaderMaterial
			blur_snap[bd.get_instance_id()] = {
				"prop_color": sm.get_shader_parameter("prop_color"),
				"tip_color": sm.get_shader_parameter("tip_color"),
			}

	model.set_meta("workshop_mat_snapshot", snapshot)
	model.set_meta("workshop_blur_snapshot", blur_snap)
	model.set_meta("workshop_live_mats", {}) # "mesh_iid:surf" -> ShaderMaterial

	# Immediately upgrade protected lenses to clean dark anti-reflective optical glass
	_apply_protected_optics(model, classification)


static func _extract_source_info(mat: Material) -> Dictionary:
	var info := {
		"albedo_tex": null,
		"mean_luma": 0.5,
		"normal_tex": null,
		"rough_tex": null,
		"base_color": Color(0.5, 0.5, 0.5, 1.0),
		"two_sided": false,
	}
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		info["albedo_tex"] = sm.albedo_texture
		info["normal_tex"] = sm.normal_texture if sm.normal_enabled else null
		info["rough_tex"] = sm.roughness_texture
		info["base_color"] = sm.albedo_color
		info["two_sided"] = (sm.cull_mode == BaseMaterial3D.CULL_DISABLED)
		if sm.albedo_texture != null:
			info["mean_luma"] = _measure_texture_linear_luma(sm.albedo_texture)
	return info


static func _measure_texture_linear_luma(tex: Texture2D) -> float:
	if tex == null:
		return 0.5
	var cache_key := tex.resource_path if not tex.resource_path.is_empty() else str(tex.get_instance_id())
	if _texture_luma_cache.has(cache_key):
		return float(_texture_luma_cache[cache_key])
	var img := tex.get_image()
	if img == null or img.is_empty():
		_texture_luma_cache[cache_key] = 0.5
		return 0.5
	if img.is_compressed():
		img = img.duplicate() as Image
		if img.decompress() != OK:
			_texture_luma_cache[cache_key] = 0.5
			return 0.5
	var w := img.get_width()
	var h := img.get_height()
	var step_x := maxi(1, w / 16)
	var step_y := maxi(1, h / 16)
	var sum_lin := 0.0
	var cnt := 0
	for y in range(0, h, step_y):
		for x in range(0, w, step_x):
			var c := img.get_pixel(x, y)
			# Convert sRGB pixel channels to linear luminance matching GPU texture(source_color)
			var lr := pow(clampf(c.r, 0.0, 1.0), 2.2)
			var lg := pow(clampf(c.g, 0.0, 1.0), 2.2)
			var lb := pow(clampf(c.b, 0.0, 1.0), 2.2)
			sum_lin += lr * 0.2126 + lg * 0.7152 + lb * 0.0722
			cnt += 1
	var avg := clampf(sum_lin / maxf(float(cnt), 1.0), 0.04, 0.95)
	_texture_luma_cache[cache_key] = avg
	return avg


static func _apply_protected_optics(model: Node3D, classification: Dictionary) -> void:
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	if not zmap.has("protected_lens"):
		return
	var lens_mat := _get_lens_optics_material()
	for raw_mi in zmap["protected_lens"]:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		mi.material_override = lens_mat


## Applies the full DroneConfiguration (zones + per-mesh overrides) to the live 3D drone model.
## Reuses ShaderMaterial instances in-place for zero stutter during live Color Picker / slider interaction.
static func apply_configuration(model: Node3D, classification: Dictionary,
		config: ConfigScript, quality_level: int = -1) -> void:
	if model == null or not is_instance_valid(model) or config == null:
		return
	ensure_model_snapshot(model, classification)
	var q_tier := QualityManager.level() if quality_level < 0 else clampi(quality_level, 0, 2)

	var snapshot: Dictionary = model.get_meta("workshop_mat_snapshot", {})
	var live_mats: Dictionary = model.get_meta("workshop_live_mats", {})
	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})

	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var zone_id: String = str(mesh_to_zone[mi])

		# Protected zones are NEVER painted or restyled by user configuration
		if PartClassifier.is_protected_zone(zone_id):
			if zone_id == "protected_lens":
				mi.material_override = _get_lens_optics_material()
			continue
		if zone_id == "leds":
			continue

		var mkey: String = str(mesh_keys.get(mi, ""))
		var style: Dictionary = {}
		var is_custom := false

		if not mkey.is_empty() and config.mesh_overrides.has(mkey):
			var mo := config.mesh_overrides[mkey] as Dictionary
			if bool(mo.get("customized", false)):
				style = mo
				is_custom = true
		if not is_custom and config.zone_styles.has(zone_id):
			var zs := config.zone_styles[zone_id] as Dictionary
			if bool(zs.get("customized", false)):
				style = zs
				is_custom = true

		var iid := mi.get_instance_id()
		var snap: Dictionary = snapshot.get(iid, {})
		if not is_custom:
			_restore_mesh_factory(mi, snap)
		else:
			_apply_style_to_mesh(mi, zone_id, style, snap, live_mats, q_tier)

	_sync_propeller_blur_disks(model, classification, config)


static func _restore_mesh_factory(mi: MeshInstance3D, snap: Dictionary) -> void:
	if snap.is_empty():
		return
	mi.material_override = snap.get("orig_override", null) as Material
	var orig_surfs: Array = snap.get("orig_surfaces", [])
	for s in range(mini(orig_surfs.size(), mi.mesh.get_surface_count())):
		mi.set_surface_override_material(s, orig_surfs[s] as Material)


static func _apply_style_to_mesh(mi: MeshInstance3D, zone_id: String, style: Dictionary,
		snap: Dictionary, live_mats: Dictionary, q_tier: int) -> void:
	var mat_id := MaterialDefScript.normalize_id(str(style.get("material", PartClassifier.get_zone_default_material(zone_id))))
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	var base_col := PaletteScript.parse_hex(str(style.get("color", "#F5F7F8")))
	var pearl_col := PaletteScript.parse_hex(str(style.get("pearl_color", def.default_pearl_hex)), Color("00E5FF"))
	var rough_off := clampf(float(style.get("roughness_offset", 0.0)), -0.35, 0.35)
	var coat_off := clampf(float(style.get("clearcoat_offset", 0.0)), -0.50, 0.50)
	var scale_mult := clampf(float(style.get("scale", 1.0)), 0.40, 2.50)
	var opacity := clampf(float(style.get("opacity", def.default_opacity)), 0.20, 0.95)
	var preserve_detail := clampf(float(style.get("preserve_detail", def.preserve_source_detail_default)), 0.0, 1.0)

	var surf_sources: Array = snap.get("surf_sources", [])
	var metric_scale: Vector3 = snap.get("metric_scale", Vector3(4.5, 4.5, 4.5))
	var is_vent: bool = bool(snap.get("is_vent", false))
	var surf_count := mi.mesh.get_surface_count()
	var zone_needs_2sided := (zone_id in TWO_SIDED_ZONES)
	var maps := TexLibScript.get_detail_maps(def.detail_kind, q_tier)
	var mask_tex: Texture2D = maps["mask"] as Texture2D
	var norm_tex: Texture2D = maps["normal"] as Texture2D
	var white_tex := TexLibScript.get_neutral_white()
	var flat_norm := TexLibScript.get_neutral_normal()

	# Clear material_override when assigning per-surface materials on multi-surface meshes,
	# or set material_override cleanly for single-surface meshes (matches DroneCatalog conventions)
	if surf_count > 1:
		mi.material_override = null

	for s in range(surf_count):
		var src_info: Dictionary = surf_sources[s] if s < surf_sources.size() else {}
		var needs_2sided := zone_needs_2sided or bool(src_info.get("two_sided", false))
		var target_shader: Shader = TRANSLUCENT_SHADER if def.is_translucent else (
			OPAQUE_2SIDED_SHADER if needs_2sided else OPAQUE_SHADER
		)

		var cache_k := "%d:%d" % [mi.get_instance_id(), s]
		var smat := live_mats.get(cache_k, null) as ShaderMaterial
		if smat == null or smat.shader != target_shader:
			smat = ShaderMaterial.new()
			smat.shader = target_shader
			live_mats[cache_k] = smat

		var eff_rough := clampf(def.roughness + rough_off, 0.04, 0.98)
		var eff_coat := clampf(def.clearcoat + coat_off, 0.0, 1.0)

		smat.set_shader_parameter("base_color", base_col)
		smat.set_shader_parameter("secondary_color", pearl_col)
		smat.set_shader_parameter("roughness_val", eff_rough)
		smat.set_shader_parameter("specular_val", def.specular)
		smat.set_shader_parameter("clearcoat_val", eff_coat)
		smat.set_shader_parameter("clearcoat_rough_val", def.clearcoat_roughness)
		smat.set_shader_parameter("quality_tier", q_tier)

		if def.is_translucent:
			smat.set_shader_parameter("opacity_val", opacity)
		else:
			smat.set_shader_parameter("metallic_val", def.metallic)
			smat.set_shader_parameter("detail_mask_tex", mask_tex)
			smat.set_shader_parameter("detail_normal_tex", norm_tex)
			smat.set_shader_parameter("detail_scale", def.detail_scale * scale_mult)
			smat.set_shader_parameter("detail_normal_strength", def.detail_normal_strength)
			smat.set_shader_parameter("detail_albedo_contrast", def.detail_albedo_contrast)
			smat.set_shader_parameter("detail_roughness_var", def.detail_roughness_var)
			smat.set_shader_parameter("detail_ao_strength", def.detail_ao_strength)
			smat.set_shader_parameter("weave_aniso_sheen", def.weave_aniso_sheen)
			smat.set_shader_parameter("flake_strength", def.flake_strength)
			smat.set_shader_parameter("pearl_strength", def.pearl_strength)
			smat.set_shader_parameter("vent_darken", 0.76 if is_vent else 0.0)
			smat.set_shader_parameter("mesh_metric_scale", metric_scale)

			var src_albedo: Texture2D = src_info.get("albedo_tex", null) as Texture2D
			var src_norm: Texture2D = src_info.get("normal_tex", null) as Texture2D
			var src_rough: Texture2D = src_info.get("rough_tex", null) as Texture2D

			smat.set_shader_parameter("source_albedo_tex", src_albedo if src_albedo != null else white_tex)
			smat.set_shader_parameter("has_source_albedo", 1.0 if src_albedo != null else 0.0)
			smat.set_shader_parameter("source_mean_luma", float(src_info.get("mean_luma", 0.5)))
			smat.set_shader_parameter("source_detail_strength", preserve_detail)

			smat.set_shader_parameter("source_normal_tex", src_norm if src_norm != null else flat_norm)
			smat.set_shader_parameter("has_source_normal", 1.0 if src_norm != null else 0.0)
			smat.set_shader_parameter("source_normal_strength", 0.65 if def.detail_kind == "micro_grain" else 0.35)

			smat.set_shader_parameter("source_roughness_tex", src_rough if src_rough != null else white_tex)
			smat.set_shader_parameter("has_source_roughness", 1.0 if src_rough != null else 0.0)

		if surf_count == 1:
			mi.material_override = smat
			mi.set_surface_override_material(0, null)
		else:
			mi.set_surface_override_material(s, smat)


static func _sync_propeller_blur_disks(model: Node3D, classification: Dictionary, config: ConfigScript) -> void:
	var blur_snap: Dictionary = model.get_meta("workshop_blur_snapshot", {})
	var model_inv := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY
	var front_has := config.has_zone_style("propellers_front")
	var rear_has := config.has_zone_style("propellers_rear")
	var tips_has := config.has_zone_style("propellers_tips")
	var front_col := PaletteScript.parse_hex(str(config.get_zone_style("propellers_front")["color"])) if front_has else Color.WHITE
	var rear_col := PaletteScript.parse_hex(str(config.get_zone_style("propellers_rear")["color"])) if rear_has else Color.WHITE
	var tips_col := PaletteScript.parse_hex(str(config.get_zone_style("propellers_tips")["color"])) if tips_has else Color.WHITE

	for node in model.find_children("FpvPropBlurDisk", "MeshInstance3D", true, false):
		var bd := node as MeshInstance3D
		if bd == null or not (bd.material_override is ShaderMaterial):
			continue
		var sm := bd.material_override as ShaderMaterial
		var pname := String(bd.get_parent().name).to_lower() if bd.get_parent() != null else ""
		var is_front := pname.contains("_fl") or pname.contains("_fr") or pname.contains("front")
		if not is_front and not (pname.contains("_bl") or pname.contains("_br") or pname.contains("rear")):
			var lp := (model_inv * bd.global_transform).origin if (model.is_inside_tree() and bd.is_inside_tree()) else bd.position
			is_front = lp.z <= 0.0
		var use_custom := front_has if is_front else rear_has
		if use_custom:
			var pcol := front_col if is_front else rear_col
			var tcol := tips_col if tips_has else pcol.lightened(0.35)
			sm.set_shader_parameter("prop_color", pcol)
			sm.set_shader_parameter("tip_color", tcol)
		else:
			var orig: Dictionary = blur_snap.get(bd.get_instance_id(), {})
			if not orig.is_empty():
				sm.set_shader_parameter("prop_color", orig["prop_color"])
				sm.set_shader_parameter("tip_color", orig["tip_color"])


## Helper: applies a 3-role scheme or unified color across the whole drone while
## preserving material authenticity (Carbon stays Carbon, TPU stays Rubber, Motors stay Metal!).
static func apply_whole_drone_color(config: ConfigScript, role: String, color: Color,
		classification: Dictionary) -> void:
	if config == null:
		return
	var hex_str := PaletteScript.to_hex(color)
	config.scheme_colors[role] = hex_str
	var zmap: Dictionary = classification.get("zone_to_meshes", {})

	var target_zones: Array[String] = []
	match role:
		"primary":
			target_zones = ["body_primary", "camera_housing"]
			# If this airframe has no dedicated body_primary (e.g. pure carbon frame), tint frame gently
			if not zmap.has("body_primary") or (zmap["body_primary"] as Array).is_empty():
				target_zones.append("frame")
		"secondary":
			target_zones = ["frame", "body_secondary", "battery", "prop_guards", "landing_gear"]
		"accent":
			target_zones = ["accent", "motors", "propellers_front", "propellers_tips", "battery_strap", "antenna"]
		_:
			# "all": apply chosen color across all customizable paintable zones while keeping each zone's authentic PBR finish!
			for z in PartClassifier.PAINTABLE_ZONE_ORDER:
				if zmap.has(z):
					target_zones.append(z)

	for zid in target_zones:
		if PartClassifier.is_protected_zone(zid):
			continue
		if not zmap.has(zid) or (zmap[zid] as Array).is_empty():
			continue
		config.set_zone_color(zid, color)
		# Clear stale fine mesh overrides in this zone so the new scheme color takes effect cleanly
		_clear_zone_mesh_overrides(config, classification, zid)


static func apply_group_color(config: ConfigScript, group_id: String, color: Color,
		classification: Dictionary) -> void:
	if config == null:
		return
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	for zid in PartClassifier.get_paint_group_zones(group_id):
		if PartClassifier.is_protected_zone(zid) or not zmap.has(zid):
			continue
		config.set_zone_color(zid, color)
		_clear_zone_mesh_overrides(config, classification, zid)


static func apply_group_material(config: ConfigScript, group_id: String, material_id: String,
		classification: Dictionary) -> void:
	if config == null:
		return
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	for zid in PartClassifier.get_paint_group_zones(group_id):
		if PartClassifier.is_protected_zone(zid) or not zmap.has(zid):
			continue
		config.set_zone_material(zid, material_id)
		_clear_zone_mesh_overrides(config, classification, zid)


## Applies color or material to either Front meshes or Rear meshes of the chosen zone (or across front/rear rotors).
static func apply_front_rear_style(config: ConfigScript, classification: Dictionary,
		zone_id: String, half: String, color: Color, material_id: String = "") -> void:
	if config == null or PartClassifier.is_protected_zone(zone_id):
		return
	# Propellers already have dedicated front/rear zones!
	if zone_id == "propellers_front" or zone_id == "propellers_rear":
		var target_z := "propellers_front" if half == "front" else "propellers_rear"
		if not material_id.is_empty():
			config.set_zone_material(target_z, material_id)
		else:
			config.set_zone_color(target_z, color)
		_clear_zone_mesh_overrides(config, classification, target_z)
		return

	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})
	var mesh_sides: Dictionary = classification.get("mesh_sides", {})
	var meshes: Array = zmap.get(zone_id, [])
	var matched := 0
	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi == null:
			continue
		var side: Dictionary = mesh_sides.get(mi, {})
		if str(side.get("front_rear", "center")) != half:
			continue
		var mkey := str(mesh_keys.get(mi, ""))
		if mkey.is_empty():
			continue
		var st := _get_effective_mesh_style_dict(config, zone_id, mkey)
		if not material_id.is_empty():
			st["material"] = MaterialDefScript.normalize_id(material_id)
		else:
			st["color"] = PaletteScript.to_hex(color)
		config.set_mesh_override(mkey, zone_id, st)
		matched += 1
	# Fallback if zone is a single centered mesh (e.g. battery): apply to the zone itself
	if matched == 0:
		if not material_id.is_empty():
			config.set_zone_material(zone_id, material_id)
		else:
			config.set_zone_color(zone_id, color)


## Applies color or material symmetrically to the clicked mesh AND its left/right mirrored counterpart.
static func apply_symmetric_style(config: ConfigScript, classification: Dictionary,
		zone_id: String, picked_mesh_name: String, color: Color, material_id: String = "") -> void:
	if config == null or PartClassifier.is_protected_zone(zone_id):
		return
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})
	var mesh_sides: Dictionary = classification.get("mesh_sides", {})
	var meshes: Array = zmap.get(zone_id, [])
	if meshes.is_empty():
		return

	# Find picked mesh's front/rear tier so Left+Right pair at same front/rear gets painted together
	var target_fr := ""
	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi != null and String(mi.name) == picked_mesh_name:
			target_fr = str((mesh_sides.get(mi, {}) as Dictionary).get("front_rear", "center"))
			break

	if target_fr.is_empty() or target_fr == "center":
		# Symmetric across entire zone (e.g. all 4 motor bells or full frame)
		if not material_id.is_empty():
			config.set_zone_material(zone_id, material_id)
		else:
			config.set_zone_color(zone_id, color)
		_clear_zone_mesh_overrides(config, classification, zone_id)
		return

	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi == null:
			continue
		var fr := str((mesh_sides.get(mi, {}) as Dictionary).get("front_rear", "center"))
		if fr != target_fr:
			continue
		var mkey := str(mesh_keys.get(mi, ""))
		if mkey.is_empty():
			continue
		var st := _get_effective_mesh_style_dict(config, zone_id, mkey)
		if not material_id.is_empty():
			st["material"] = MaterialDefScript.normalize_id(material_id)
		else:
			st["color"] = PaletteScript.to_hex(color)
		config.set_mesh_override(mkey, zone_id, st)


static func _get_effective_mesh_style_dict(config: ConfigScript, zone_id: String, mesh_key: String) -> Dictionary:
	if not mesh_key.is_empty() and config.mesh_overrides.has(mesh_key):
		return (config.mesh_overrides[mesh_key] as Dictionary).duplicate()
	return config.get_zone_style(zone_id)


static func _clear_zone_mesh_overrides(config: ConfigScript, classification: Dictionary, zone_id: String) -> void:
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})
	var keys: Array[String] = []
	for raw_mi in zmap.get(zone_id, []):
		var k := str(mesh_keys.get(raw_mi, ""))
		if not k.is_empty():
			keys.append(k)
	config.clear_mesh_overrides_for_keys(keys)


## Returns the color currently rendered on a specific zone/mesh (used for 3D Eyedropper).
static func sample_effective_color(model: Node3D, classification: Dictionary,
		config: ConfigScript, zone_id: String, mesh_name: String = "") -> Color:
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	if not mesh_name.is_empty():
		for raw_mi in zmap.get(zone_id, []):
			var mi := raw_mi as MeshInstance3D
			if mi != null and String(mi.name) == mesh_name:
				var mk := str(mesh_keys.get(mi, ""))
				if config != null and config.mesh_overrides.has(mk):
					return PaletteScript.parse_hex(str((config.mesh_overrides[mk] as Dictionary).get("color", "#F5F7F8")))
				break
	if config != null and config.has_zone_style(zone_id):
		return PaletteScript.parse_hex(str(config.get_zone_style(zone_id).get("color", "#F5F7F8")))
	# Fallback to original factory material base color if zone wasn't customized yet
	if model != null and model.has_meta("workshop_mat_snapshot"):
		var snap: Dictionary = model.get_meta("workshop_mat_snapshot", {})
		for raw_mi in zmap.get(zone_id, []):
			var mi := raw_mi as MeshInstance3D
			if mi != null and snap.has(mi.get_instance_id()):
				var srcs: Array = (snap[mi.get_instance_id()] as Dictionary).get("surf_sources", [])
				if not srcs.is_empty():
					return (srcs[0] as Dictionary).get("base_color", Color("F5F7F8")) as Color
	return PaletteScript.parse_hex(PartClassifier.get_zone_default_color_hex(zone_id))


static func clear_caches() -> void:
	_texture_luma_cache.clear()
	_shared_lens_mat = null
