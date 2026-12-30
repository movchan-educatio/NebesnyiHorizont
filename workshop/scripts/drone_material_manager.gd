class_name DroneMaterialManager
extends RefCounted

## Central PBR Material, Paint, Livery & Sticker Engine for DRONE WORKSHOP (Stages 3-8).
## Guarantees:
##   - Zero shared ArrayMesh mutation: all changes apply via instance-local overrides only.
##   - Zero muddy multiply / double gamma: calibrated linear shaders + neutral detail extraction.
##   - Protected optics and payloads. Only curated finishes may style specific electronics.
##   - Unified Normalized Drone Space for seamless multi-mesh Liveries & pre-composited Stickers.
##   - O(1) single-pass sticker evaluation in flight + 60 FPS live preview slot in Workshop.
##   - Seamless support across all 16 drone models (including 0-UV meshes) and LOW/MEDIUM/HIGH tiers.

const OPAQUE_SHADER: Shader = preload("res://workshop/shaders/customizable_surface.gdshader")
const OPAQUE_2SIDED_SHADER: Shader = preload("res://workshop/shaders/customizable_surface_2sided.gdshader")
const TRANSLUCENT_SHADER: Shader = preload("res://workshop/shaders/translucent_surface.gdshader")
const LENS_OPTICS_SHADER: Shader = preload("res://workshop/shaders/workshop_lens_optics.gdshader")

const Parts = preload("res://workshop/scripts/drone_parts_manager.gd")
const Fittings = preload("res://workshop/scripts/collection_fittings.gd")
const Mythic = preload("res://workshop/scripts/mythic_finish.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")

const TWO_SIDED_ZONES: Array[String] = [
	"propellers_front",
	"propellers_rear",
	"propellers_tips",
	"battery_strap",
]

# In fractions of the span: lateral offset, sweep, elbow station, inlay half-width.
# The vertical VTOL, ducted frames and swept wings use different projections.
const LAYOUTS := [
	Vector4(0.127, 0.72, 0.064, 0.013), # Grim
	Vector4(0.097, 0.45, 0.108, 0.021), # Grim M
	Vector4(0.155, 0.86, 0.094, 0.016), # Strila
	Vector4(0.172, 0.45, 0.051, 0.022), # Quad
	Vector4(0.273, 0.31, 0.064, 0.021), # VTOL
	Vector4(0.128,-0.39, 0.075, 0.019), # Tactical
	Vector4(0.221, 0.32, 0.115, 0.017), # Atlant
	Vector4(0.328, 0.66, 0.014, 0.021), # Albatros
	Vector4(0.386,-0.37, 0.036, 0.020), # Krechet
	Vector4(0.199, 0.57, 0.025, 0.016), # Jet
	Vector4(0.174,-0.36, 0.068, 0.022), # Dzhmil 3
	Vector4(0.138, 0.62, 0.085, 0.018), # Sokil 5
	Vector4(0.171, 0.28, 0.044, 0.014), # Burevii
	Vector4(0.155, 0.49, 0.077, 0.016), # Wraith
	Vector4(0.255,-0.58, 0.036, 0.017), # Komar
	Vector4(0.184, 0.71, 0.121, 0.027), # Dzhmil 5
]

static var _texture_luma_cache: Dictionary = {}
static var _shared_lens_mat: ShaderMaterial = null


static func _get_lens_optics_material() -> ShaderMaterial:
	if _shared_lens_mat == null:
		_shared_lens_mat = ShaderMaterial.new()
		_shared_lens_mat.shader = LENS_OPTICS_SHADER
	return _shared_lens_mat


## Captures every mesh's pristine factory materials, metric scale, and Unified Drone Space
## transform once per model instance. Safe to call repeatedly — preserves native snapshots
## forever while smoothly adding any newly spawned Stage 5 modular meshes!
static func ensure_model_snapshot(model: Node3D, classification: Dictionary, apply_optics: bool = true) -> void:
	if model == null or not is_instance_valid(model):
		return
	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})
	var snapshot: Dictionary = model.get_meta("workshop_mat_snapshot", {})
	var hp_sig := str((model.get_meta("workshop_hardpoints", {}) as Dictionary).get("frame_sig", "frame_stock"))
	var ds_sig := str(model.get_meta("workshop_drone_space_frame_sig", ""))

	var missing_any := false
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi != null and is_instance_valid(mi) and mi.mesh != null and not snapshot.has(mi.get_instance_id()):
			missing_any = true
			break
	if not snapshot.is_empty() and not missing_any and ds_sig == hp_sig:
		if apply_optics:
			_apply_protected_optics(model, classification)
		return

	var full_box := AABB()
	var first := true
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null or not mi.visible:
			continue
		# Exclude detachable warheads/ordnance from Drone Space bounds so liveries,
		# stickers, and procedural finishes stay identical whether a weapon pod or
		# warhead is mounted or dropped.
		if DroneCatalog.is_warhead_mesh_name(String(mi.name).to_lower()):
			continue
		var rel_xf := PartClassifier.paint_transform(mi, model)
		var wb := rel_xf * mi.get_aabb()
		full_box = wb if first else full_box.merge(wb)
		first = false

	var model_center := full_box.get_center() if not first else Vector3.ZERO
	var model_span := maxf(maxf(full_box.size.x, full_box.size.z), maxf(full_box.size.y, 0.14))
	var norm_factor := 1.0 / maxf(model_span, 0.10)

	# Unified Normalized Drone Space: maps any point in model-local space into [-0.5..+0.5]
	var norm_from_model := Transform3D(
		Basis.from_scale(Vector3.ONE * norm_factor),
		-model_center * norm_factor
	)

	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var rel_xf := PartClassifier.paint_transform(mi, model)
		var b_scale := rel_xf.basis.get_scale()
		var metric_scale := Vector3(
			maxf(absf(b_scale.x) * norm_factor, 0.000001),
			maxf(absf(b_scale.y) * norm_factor, 0.000001),
			maxf(absf(b_scale.z) * norm_factor, 0.000001)
		)
		var drone_space_xf := norm_from_model * rel_xf
		var iid := mi.get_instance_id()
		if snapshot.has(iid):
			# Keep pristine original materials intact; refresh space transform if frame changed
			var ex: Dictionary = snapshot[iid]
			ex["metric_scale"] = metric_scale
			ex["drone_space_xf"] = drone_space_xf
			continue

		var s_count := mi.mesh.get_surface_count()
		var surf_overrides: Array = []
		var surf_sources: Array = []
		for s in range(s_count):
			var ov := mi.get_surface_override_material(s)
			surf_overrides.append(ov)
			var eff := mi.material_override if mi.material_override != null else (ov if ov != null else mi.mesh.surface_get_material(s))
			# Ignore a missing UV channel rather than sampling one texel across a plate.
			# Procedural detail and collection graphics use metric coordinates.
			var has_uv := true
			if mi.mesh is ArrayMesh:
				has_uv = (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
			# Keep the GLB maps for sticker, wear and paint composition. The
			# Factory override itself is restored from orig_override.
			if eff is ShaderMaterial and eff.shader == preload("res://workshop/shaders/freestyle_stock.gdshader"):
				eff = mi.mesh.surface_get_material(s)
			surf_sources.append(_extract_source_info(eff, has_uv))

		var lname := String(mi.name).to_lower()
		snapshot[iid] = {
			"mesh": mi,
			"orig_override": mi.material_override,
			"orig_surfaces": surf_overrides,
			"surf_sources": surf_sources,
			"metric_scale": metric_scale,
			"drone_space_xf": drone_space_xf,
			"is_vent": lname.ends_with("_vents") or lname.contains("_vent"),
			"is_modular": bool(mi.get_meta("workshop_is_modular", false)),
		}

	if not model.has_meta("workshop_blur_snapshot"):
		var blur_snap: Dictionary = {}
		for node in model.find_children("FpvPropBlurDisk", "MeshInstance3D", true, false):
			var bd := node as MeshInstance3D
			if bd != null and bd.material_override is ShaderMaterial:
				var sm := bd.material_override as ShaderMaterial
				blur_snap[bd.get_instance_id()] = {
					"prop_color": sm.get_shader_parameter("prop_color"),
					"tip_color": sm.get_shader_parameter("tip_color"),
					"blade_count": sm.get_shader_parameter("blade_count"),
				}
		model.set_meta("workshop_blur_snapshot", blur_snap)

	model.set_meta("workshop_mat_snapshot", snapshot)
	if not model.has_meta("workshop_live_mats"):
		model.set_meta("workshop_live_mats", {})
	model.set_meta("workshop_drone_space_frame_sig", hp_sig)
	model.set_meta("workshop_drone_space", {
		"center": model_center,
		"span": model_span,
		"inv_span": norm_factor,
		"norm_from_model": norm_from_model,
	})

	if apply_optics:
		_apply_protected_optics(model, classification)


static func _channel(index: int) -> Vector4:
	var weights := Vector4.ZERO
	if index >= 0 and index < 4:
		weights[index] = 1.0
	else:
		weights = Vector4(0.2126,0.7152,0.0722,0.0)
	return weights


static func _extract_source_info(mat: Material, has_uv: bool = true) -> Dictionary:
	var info := {
		"albedo_tex": null,
		"mean_luma": 0.5,
		"normal_tex": null,
		"rough_tex": null,
		"base_color": Color(0.5, 0.5, 0.5, 1.0),
		"metallic": 0.0,
		"roughness": 0.55,
		"specular": 0.50,
		"two_sided": false,
	}
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		info["base_color"] = sm.albedo_color
		info["metallic"] = sm.metallic
		info["roughness"] = sm.roughness
		info["specular"] = sm.metallic_specular
		info["two_sided"] = (sm.cull_mode == BaseMaterial3D.CULL_DISABLED)
		if not has_uv:
			return info
		info["albedo_tex"] = sm.albedo_texture
		info["normal_tex"] = sm.normal_texture if sm.normal_enabled else null
		info["rough_tex"] = sm.roughness_texture
		info["rough_channel"] = _channel(sm.roughness_texture_channel)
		if sm.ao_enabled and sm.ao_texture != null and not sm.ao_on_uv2:
			info["ao_tex"] = sm.ao_texture
			info["ao_channel"] = _channel(sm.ao_texture_channel)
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
			var lr := pow(clampf(c.r, 0.0, 1.0), 2.2)
			var lg := pow(clampf(c.g, 0.0, 1.0), 2.2)
			var lb := pow(clampf(c.b, 0.0, 1.0), 2.2)
			sum_lin += lr * 0.2126 + lg * 0.7152 + lb * 0.0722
			cnt += 1
	var avg := clampf(sum_lin / maxf(float(cnt), 1.0), 0.04, 0.95)
	_texture_luma_cache[cache_key] = avg
	return avg


static func _should_preserve_native_glass(mi: MeshInstance3D) -> bool:
	var ln := String(mi.name).to_lower()
	# Canopies (e.g. Wraith gloss-black cockpit canopy), red IR filters (Baba Yaga IR_Lens),
	# and micro transparent elements (Grim7M Object_8) keep their natural authored glass look
	# instead of receiving a circular camera-objective AR ring.
	if ln == "canopy" or ln == "ir_lens" or ln == "object_8":
		return true
	return false


static var _lens_optics_cache: Dictionary = {}       # quantized box -> immutable ShaderMaterial
static var _factory_lens_names_cache: Dictionary = {} # preset_index -> Array[String]


static func _ensure_mesh_lens_optics(mi: MeshInstance3D) -> void:
	if mi == null or not is_instance_valid(mi) or mi.mesh == null:
		return
	if _should_preserve_native_glass(mi):
		return
	if mi.material_override is ShaderMaterial and bool(mi.get_meta("workshop_lens_bound", false)):
		return
	var box := mi.get_aabb()
	var c := box.get_center()
	var h := (box.size * 0.5).max(Vector3.ONE * 0.000001)
	var lkey := "%.4f,%.4f,%.4f|%.4f,%.4f,%.4f" % [c.x, c.y, c.z, h.x, h.y, h.z]
	var optics := _lens_optics_cache.get(lkey, null) as ShaderMaterial
	if optics == null:
		optics = _get_lens_optics_material().duplicate() as ShaderMaterial
		optics.set_shader_parameter("lens_center", c)
		optics.set_shader_parameter("lens_half", h)
		_lens_optics_cache[lkey] = optics
	mi.material_override = optics
	mi.set_meta("workshop_lens_bound", true)


static func _apply_protected_optics(model: Node3D, classification: Dictionary) -> void:
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	if not zmap.has("protected_lens"):
		return
	for raw_mi in zmap["protected_lens"]:
		_ensure_mesh_lens_optics(raw_mi as MeshInstance3D)


## Applies unified optical glass shader to protected camera lenses on Factory models
## so Workshop, Gallery, Menu, Hangar, and Gameplay render identical camera optics.
static func apply_factory_optics(model: Node3D, preset_index: int) -> void:
	if model == null or not is_instance_valid(model):
		return
	if preset_index >= 0 and _factory_lens_names_cache.has(preset_index):
		var names: Array = _factory_lens_names_cache[preset_index]
		for raw_nm in names:
			var mi := model.find_child(String(raw_nm), true, false) as MeshInstance3D
			if mi != null:
				_ensure_mesh_lens_optics(mi)
		return
	var cls := PartClassifier.classify_model(model, preset_index)
	var zmap: Dictionary = cls.get("zone_to_meshes", {})
	var found_names: Array[String] = []
	if zmap.has("protected_lens"):
		for raw_mi in zmap["protected_lens"]:
			var mi := raw_mi as MeshInstance3D
			if mi != null:
				_ensure_mesh_lens_optics(mi)
				if not _should_preserve_native_glass(mi):
					var nm := String(mi.name)
					if not found_names.has(nm):
						found_names.append(nm)
	if preset_index >= 0:
		_factory_lens_names_cache[preset_index] = found_names


## Applies the full DroneConfiguration (paint, PBR materials, 18-style liveries,
## and pre-composited / live preview stickers) to the 3D drone model.
static func apply_configuration(model: Node3D, classification: Dictionary,
		config: ConfigScript, quality_level: int = -1,
		live_sticker_uid: String = "") -> void:
	if model == null or not is_instance_valid(model) or config == null:
		return
	var is_factory := config.is_factory()
	ensure_model_snapshot(model, classification, true)
	var q_tier := QualityManager.level() if quality_level < 0 else clampi(quality_level, 0, 2)

	var snapshot: Dictionary = model.get_meta("workshop_mat_snapshot", {})
	var live_mats: Dictionary = model.get_meta("workshop_live_mats", {})
	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})

	if is_factory:
		for raw_mi in mesh_to_zone.keys():
			var mi := raw_mi as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or mi.mesh == null:
				continue
			if mi.has_meta("workshop_lens_bound"):
				mi.remove_meta("workshop_lens_bound")
			_restore_mesh_factory(mi, snapshot.get(mi.get_instance_id(), {}))
			if str(mesh_to_zone[mi]) == "protected_lens":
				_ensure_mesh_lens_optics(mi)
		live_mats.clear()
		Parts.clear_rime(model)
		Fittings.clear(model)
		_sync_propeller_blur_disks(model, classification, config)
		return

	# Prepare shared Livery uniforms once per call
	var livery_cfg := config.get_livery()
	var livery_active := config.has_livery()
	var livery_pack := _build_livery_uniform_pack(livery_cfg, q_tier) if livery_active else {}

	# Prepare pre-composited 6-face Sticker Atlas ONCE for the entire drone
	var has_any_stickers := config.has_stickers()
	var live_sticker_dict: Dictionary = {}
	if not live_sticker_uid.is_empty():
		live_sticker_dict = config.get_sticker_by_uid(live_sticker_uid)
	var effective_live_uid := live_sticker_uid if not live_sticker_dict.is_empty() else ""

	var atlas_data: Dictionary = StickerManager.get_composited_atlas(
		config.stickers, q_tier, effective_live_uid
	) if has_any_stickers else {
		"albedo": StickerManager.get_empty_albedo_array(),
		"props": StickerManager.get_empty_props_array(),
		"has_any": false,
	}
	var live_params: Dictionary = StickerManager.build_live_sticker_params(
		live_sticker_dict, q_tier
	) if not live_sticker_dict.is_empty() else {"active": false}

	# Prepare Stage 8 Wear & Dirt uniforms once per call
	var wear_cfg := config.get_wear()
	var wear_active := config.has_wear()
	var wear_pack := {
		"active": wear_active,
		"tex": TexLibScript.get_wear_mask_texture(q_tier) if wear_active else TexLibScript.get_neutral_mask(),
		"params": Vector4(
			float(wear_cfg.get("wear_amount", 0.0)),
			float(wear_cfg.get("dirt_amount", 0.0)),
			float(wear_cfg.get("scratch_amount", 0.0)),
			float(wear_cfg.get("flight_grime", 0.0))
		),
		"dirt_color": PaletteScript.parse_hex(str(wear_cfg.get("dirt_tint", "#74624E")), Color("74624E")),
	}

	var mythic := config.finish_id in Mythic.IDS
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var zone_id: String = str(mesh_to_zone[mi])

		# Protected zones NEVER accept paint, liveries, or stickers!
		if PartClassifier.is_protected_zone(zone_id):
			var original: Dictionary = snapshot.get(mi.get_instance_id(), {})
			if mythic and Mythic.bind_electronics(mi, zone_id, config.finish_id, live_mats):
				original["mythic_trim"] = true
				continue
			if original.erase("mythic_trim"):
				_restore_mesh_factory(mi, original)
			# These separate GLB meshes contain insulation or accent-borrowed XT60 plugs only.
			# Never recolour combined harnesses, boards or motor windings.
			if zone_id == "protected_tech" and String(mi.name) in [
				"Uman_Freestyle_3_wire", "Uman_Freestyle_5_wire", "Uman_Freestyle_7_wire",
				"Upgrade_U3_XT60", "Upgrade_U5_XT60", "Upgrade_U7_XT60",
				"Upgrade_Grim7_LeadR",
			]:
				if config.finish_id.is_empty():
					_restore_mesh_factory(mi,snapshot.get(mi.get_instance_id(),{}))
				else:
					var sleeve := live_mats.get("sleeve") as StandardMaterial3D
					if sleeve == null:
						sleeve = StandardMaterial3D.new()
						sleeve.albedo_color = Color("222326")
						sleeve.roughness = 0.68
						live_mats["sleeve"] = sleeve
					mi.material_override = sleeve
			if zone_id == "protected_lens":
				_ensure_mesh_lens_optics(mi)
			continue
		if zone_id == "leds":
			continue
		if bool(mi.get_meta("workshop_preserve_material", false)):
			# Keep the saved assembly/stats intact. The shared decorative bumper
			# obscures the graphic or floats in front of the shorter shells.
			if mi.name == &"ModAcc_TPUBumpers" and config.finish_id == "cyberpunk":
				if not mi.has_meta("workshop_bumper_material"):
					mi.set_meta("workshop_bumper_material",mi.material_override)
					var mask := StandardMaterial3D.new()
					mask.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mask.albedo_color = Color.TRANSPARENT
					mi.material_override = mask
				continue
			if mi.has_meta("workshop_bumper_material"):
				mi.material_override = mi.get_meta("workshop_bumper_material")
				mi.remove_meta("workshop_bumper_material")
			_bind_modular_finish(mi, config.finish_id, q_tier, wear_pack)
			continue

		var mkey: String = str(mesh_keys.get(mi, ""))
		var style: Dictionary = {}
		var is_custom := false

		if bool(mi.get_meta("workshop_mod_force_base", false)) and mi.has_meta("workshop_mod_base_style"):
			var mb: Dictionary = mi.get_meta("workshop_mod_base_style")
			style = ConfigScript.make_zone_style(str(mb.get("color", "#16191D")), str(mb.get("material", "carbon_matte")), true)
			is_custom = true
		else:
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
			if not is_custom and mi.has_meta("workshop_mod_base_style"):
				var mb2: Dictionary = mi.get_meta("workshop_mod_base_style")
				style = ConfigScript.make_zone_style(str(mb2.get("color", "#16191D")), str(mb2.get("material", "carbon_matte")), true)
				is_custom = true

		var mesh_livery := livery_active and LiveryManager.is_zone_in_livery_scope(zone_id, livery_cfg)
		var mesh_stk_eligible := StickerManager.is_zone_sticker_eligible(zone_id)
		var mesh_needs_stickers := mesh_stk_eligible and has_any_stickers

		var iid := mi.get_instance_id()
		var snap: Dictionary = snapshot.get(iid, {})
		if not is_custom and not mesh_livery and not mesh_needs_stickers and not wear_active:
			_restore_mesh_factory(mi, snap)
		else:
			var prop_root_col := Color.TRANSPARENT
			if zone_id == "propellers_tips":
				if config.has_zone_style("propellers_front"):
					prop_root_col = PaletteScript.parse_hex(str(config.get_zone_style("propellers_front").get("color", "#16191D")))
				elif config.has_zone_style("propellers_rear"):
					prop_root_col = PaletteScript.parse_hex(str(config.get_zone_style("propellers_rear").get("color", "#16191D")))
			for slot in mi.mesh.get_surface_count():
				var surface_zone := PartClassifier.surface_zone(mi, slot, zone_id)
				var surface_style := style
				if surface_zone != zone_id and not config.finish_id.is_empty() and not config.mesh_overrides.has(mkey) and config.has_zone_style(surface_zone):
					surface_style = config.get_zone_style(surface_zone)
				if mythic and not mesh_livery and not mesh_needs_stickers and is_custom:
					Mythic.bind_surface(mi, slot, surface_zone, surface_style, config.finish_id, snap, live_mats)
					continue
				_apply_surface(mi, slot, config.drone_preset_index, surface_zone, surface_style,
					is_custom, snap, live_mats, q_tier, mesh_livery, livery_pack,
					mesh_stk_eligible, atlas_data, live_params, wear_pack, config.finish_id, prop_root_col)

	if config.finish_id == "ice":
		Parts.sync_rime(model, classification, config.drone_preset_index, config.get_parts(), q_tier)
	else:
		Parts.clear_rime(model)
	Fittings.sync(model,classification,model.get_meta("workshop_hardpoints",{}),config.finish_id,q_tier,config.get_parts())
	_sync_propeller_blur_disks(model, classification, config)


static func _bind_modular_finish(mi: MeshInstance3D, finish: String, tier: int, wear: Dictionary) -> void:
	var mat := mi.material_override as ShaderMaterial
	if mat == null:
		return
	var name := String(mi.name).to_lower()
	var blade := name.ends_with("_blades") or name.ends_with("_tips") or name == "newpropmesh" or name.contains("_blade")
	var bell := name.ends_with("_bell") or name == "newmotorbell"
	var cap := name == "modant_cap"
	if not (blade or bell or cap):
		return
	# Duplicate shared modular ShaderMaterials per mesh before binding mesh-specific bounds
	# so 4 motor bells or propellers never overwrite each other's part_center/part_extent.
	if not bool(mi.get_meta("workshop_mat_unique", false)):
		mat = mat.duplicate() as ShaderMaterial
		mi.material_override = mat
		mi.set_meta("workshop_mat_unique", true)
	var box := mi.get_aabb()
	mat.set_shader_parameter("part_center", box.get_center())
	mat.set_shader_parameter("part_extent", (box.size * 0.5).max(Vector3.ONE * 0.000001))
	var idx := ConfigScript.FINISHES.find(finish)
	mat.set_shader_parameter("finish_id", idx)
	mat.set_shader_parameter("quality_tier", tier)
	mat.set_shader_parameter("wear_params", wear.params)
	mat.set_shader_parameter("wear_mask_tex", wear.tex)
	mat.set_shader_parameter("wear_dirt_color", wear.dirt_color)
	if idx <= 0:
		return
	mat.set_shader_parameter("finish_zone", 8 if blade else (7 if cap else 4))
	if idx in [1,6,7,8,9,11,13,14,15,16]:
		mat.set_shader_parameter("finish_mask", TexLibScript.get_finish_mask())


## Ultra-fast 60 FPS uniform-only update for the currently dragged live sticker.
## Updates ONLY the live sticker uniforms on existing ShaderMaterials (< 0.1 ms).
static func update_live_sticker_fast(model: Node3D, sticker: Dictionary, quality_level: int = -1) -> void:
	if model == null or not is_instance_valid(model):
		return
	var live_mats: Dictionary = model.get_meta("workshop_live_mats", {})
	if live_mats.is_empty():
		return
	var q_tier := QualityManager.level() if quality_level < 0 else clampi(quality_level, 0, 2)
	var lp := StickerManager.build_live_sticker_params(sticker, q_tier)
	for raw_mat in live_mats.values():
		var smat := raw_mat as ShaderMaterial
		if smat == null or (smat.shader != OPAQUE_SHADER and smat.shader != OPAQUE_2SIDED_SHADER):
			continue
		_bind_live_sticker_uniforms(smat, lp)


## Ultra-fast uniform-only color update while dragging HSV/RGB sliders in Color Picker.
## Returns true when all targeted meshes already have live ShaderMaterials and were
## updated in-place (< 0.15 ms, zero shader/material allocation, zero atlas rebuild).
static func update_zone_colors_fast(model: Node3D, classification: Dictionary,
		config: ConfigScript) -> bool:
	if model == null or not is_instance_valid(model) or config == null:
		return false
	var live_mats: Dictionary = model.get_meta("workshop_live_mats", {})
	if live_mats.is_empty():
		return false
	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})
	var mesh_keys: Dictionary = classification.get("mesh_keys", {})
	var updated_any := false
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		var zone_id: String = str(mesh_to_zone[mi])
		if PartClassifier.is_protected_zone(zone_id) or zone_id == "leds":
			continue
		if bool(mi.get_meta("workshop_preserve_material", false)) or bool(mi.get_meta("workshop_mod_force_base", false)):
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
		if not is_custom:
			continue
		var col := PaletteScript.parse_hex(str(style.get("color", "#F5F7F8")))
		var surf_count := mi.mesh.get_surface_count()
		if surf_count > 1 and not config.finish_id.is_empty():
			return false
		for s in range(surf_count):
			var cache_k := "%d:%d" % [mi.get_instance_id(), s]
			var smat := live_mats.get(cache_k, null) as ShaderMaterial
			if smat == null:
				return false
			if smat.shader == OPAQUE_SHADER or smat.shader == OPAQUE_2SIDED_SHADER:
				if float(smat.get_shader_parameter("use_factory_albedo")) > 0.5:
					return false
				smat.set_shader_parameter("base_color", col)
				updated_any = true
			elif smat.shader == TRANSLUCENT_SHADER:
				smat.set_shader_parameter("base_color", col)
				updated_any = true
			else:
				return false
	if updated_any:
		_sync_propeller_blur_disks(model, classification, config)
	return updated_any


static func _build_livery_uniform_pack(livery_cfg: Dictionary, q_tier: int) -> Dictionary:
	var sid := LiveryManager.normalize_style_id(str(livery_cfg.get("style_id", "solid")))
	var rot_rad := deg_to_rad(float(livery_cfg.get("rotation_deg", 0.0)))
	return {
		"mask_tex": LiveryManager.get_livery_mask_texture(sid, q_tier),
		"primary": PaletteScript.parse_hex(str(livery_cfg.get("primary_color", "#F5F7F8")), Color.WHITE),
		"secondary": PaletteScript.parse_hex(str(livery_cfg.get("secondary_color", "#16191D")), Color("16191D")),
		"accent": PaletteScript.parse_hex(str(livery_cfg.get("accent_color", "#FF671D")), Color("FF671D")),
		"scale": clampf(float(livery_cfg.get("scale", 1.0)), 0.35, 3.0),
		"rot_cs": Vector2(cos(rot_rad), sin(rot_rad)),
		"offset": Vector2(float(livery_cfg.get("offset_x", 0.0)), float(livery_cfg.get("offset_y", 0.0))),
		"intensity": clampf(float(livery_cfg.get("intensity", 0.92)), 0.0, 1.0),
		"symmetry": 1.0 if bool(livery_cfg.get("symmetry", true)) else 0.0,
	}


static func _bind_live_sticker_uniforms(smat: ShaderMaterial, lp: Dictionary) -> void:
	if bool(lp.get("active", false)):
		smat.set_shader_parameter("live_sticker_active", 1.0)
		smat.set_shader_parameter("live_sticker_tex", lp["texture"])
		smat.set_shader_parameter("live_sticker_face", int(lp["face"]))
		smat.set_shader_parameter("live_sticker_uv_params", lp["uv_params"])
		smat.set_shader_parameter("live_sticker_rot_flip", lp["rot_flip"])
		smat.set_shader_parameter("live_sticker_depth_params", lp["depth_params"])
		smat.set_shader_parameter("live_sticker_color", lp["color"])
		smat.set_shader_parameter("live_sticker_style", lp["style"])
	else:
		smat.set_shader_parameter("live_sticker_active", 0.0)


static func _restore_mesh_factory(mi: MeshInstance3D, snap: Dictionary) -> void:
	if snap.is_empty():
		return
	mi.material_override = snap.get("orig_override", null) as Material
	var orig_surfs: Array = snap.get("orig_surfaces", [])
	for s in range(mini(orig_surfs.size(), mi.mesh.get_surface_count())):
		mi.set_surface_override_material(s, orig_surfs[s] as Material)


static func _apply_surface(mi: MeshInstance3D, s: int, airframe: int, zone_id: String, style: Dictionary,
		is_custom_paint: bool, snap: Dictionary, live_mats: Dictionary, q_tier: int,
		mesh_livery: bool, livery_pack: Dictionary, mesh_stk_eligible: bool,
		atlas_data: Dictionary, live_params: Dictionary, wear_pack: Dictionary, finish: String,
		prop_root_col: Color = Color.TRANSPARENT) -> void:
	var mat_id := MaterialDefScript.normalize_id(str(style.get("material", PartClassifier.get_zone_default_material(zone_id))))
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	var cap := finish == "ice" and zone_id == "antenna" and String(mi.name).to_lower().ends_with("cap")
	# Keep the full sticker/livery compositor when editing a clear shell.
	var decals: bool = mesh_stk_eligible and (atlas_data.get("has_any", false) or live_params.get("active", false))
	var crystal_shell := finish == "crystal" and airframe in [10, 11, 12] and not mesh_livery \
			and not decals and zone_id in ["battery", "body_primary", "prop_guards"]
	var use_translucent := crystal_shell or cap or (is_custom_paint and def.is_translucent)
	var base_col := PaletteScript.parse_hex(str(style.get("color", "#F5F7F8")))
	if cap:
		base_col = Color("68BCDF")
	var pearl_col := PaletteScript.parse_hex(str(style.get("pearl_color", def.default_pearl_hex)), Color("00E5FF"))
	var rough_off := clampf(float(style.get("roughness_offset", 0.0)), -0.35, 0.35)
	var coat_off := clampf(float(style.get("clearcoat_offset", 0.0)), -0.50, 0.50)
	var scale_mult := clampf(float(style.get("scale", 1.0)), 0.40, 2.50)
	var opacity := clampf(float(style.get("opacity", def.default_opacity)), 0.20, 0.95)
	var preserve_detail := clampf(float(style.get("preserve_detail", def.preserve_source_detail_default)), 0.0, 1.0)

	var surf_sources: Array = snap.get("surf_sources", [])
	var metric_scale: Vector3 = snap.get("metric_scale", Vector3(4.5, 4.5, 4.5))
	var drone_space_xf: Transform3D = snap.get("drone_space_xf", Transform3D.IDENTITY)
	var is_vent: bool = bool(snap.get("is_vent", false))
	var surf_count := mi.mesh.get_surface_count()
	var zone_needs_2sided := (zone_id in TWO_SIDED_ZONES)
	var maps := TexLibScript.get_detail_maps(def.detail_kind, q_tier)
	var mask_tex: Texture2D = maps["mask"] as Texture2D
	var norm_tex: Texture2D = maps["normal"] as Texture2D
	var white_tex := TexLibScript.get_neutral_white()
	var flat_norm := TexLibScript.get_neutral_normal()
	var empty_liv := LiveryManager.get_empty_mask_texture()

	if surf_count > 1:
		mi.material_override = null

	var src_info: Dictionary = surf_sources[s] if s < surf_sources.size() else {}
	var needs_2sided := zone_needs_2sided or bool(src_info.get("two_sided", false))
	var target_shader: Shader = TRANSLUCENT_SHADER if use_translucent else (
		OPAQUE_2SIDED_SHADER if needs_2sided else OPAQUE_SHADER
	)

	var cache_k := "%d:%d" % [mi.get_instance_id(), s]
	var smat := live_mats.get(cache_k, null) as ShaderMaterial
	if smat == null or smat.shader != target_shader:
		smat = ShaderMaterial.new()
		smat.shader = target_shader
		live_mats[cache_k] = smat

	smat.set_shader_parameter("quality_tier", q_tier)

	var finish_idx := ConfigScript.FINISHES.find(finish)
	smat.set_shader_parameter("finish_id", finish_idx)
	var part_name := String(mi.name).to_lower()
	var role := int({"battery":1,"battery_strap":2,"frame":3,"motors":4,
		"camera_housing":5,"body_primary":6,"body_secondary":6,"accent":6,"prop_guards":9,
		"propellers_front":8,"propellers_rear":8,"propellers_tips":8}.get(zone_id,0))
	if airframe in [13,14,15] and part_name == "fpv_camera_hood":
		role = 10
	if zone_id == "antenna" and part_name.ends_with("cap"):
		role = 7
	if zone_id == "battery" and ("buckle" in part_name or "stencil" in part_name or "label" in part_name or "pad" in part_name):
		role = 0
	smat.set_shader_parameter("finish_zone",role)
	if not use_translucent and finish_idx > 0:
		smat.set_shader_parameter("art_layout",LAYOUTS[airframe] if airframe >= 0 and airframe < LAYOUTS.size() else LAYOUTS[11])
		smat.set_shader_parameter("airframe_id",airframe)
		var metric_box := drone_space_xf * mi.get_aabb()
		smat.set_shader_parameter("part_span",metric_box.size)
		smat.set_shader_parameter("part_origin",metric_box.get_center())
	if finish_idx > 0 or use_translucent:
		var bounds := mi.get_aabb()
		smat.set_shader_parameter("part_center", bounds.get_center())
		smat.set_shader_parameter("part_extent", (bounds.size*0.5).max(Vector3.ONE*0.000001))
		if finish_idx in [1,6,7,8,9,11,13,14,15,16]:
			smat.set_shader_parameter("finish_mask", TexLibScript.get_finish_mask())
	if use_translucent:
		var freestyle := airframe in [10, 11, 12]
		smat.set_shader_parameter("freestyle", freestyle)
		smat.set_shader_parameter("clear_shell", crystal_shell)
		smat.render_priority = (2 if role == 8 else 1) if freestyle else 0
		var eff_rough_t := clampf(def.roughness + rough_off, 0.04, 0.98)
		var eff_coat_t := clampf(def.clearcoat + coat_off, 0.0, 1.0)
		# Translucent propellers use secondary_color as the inner-blade root tint for tip
		# transitions (finish_id 7/8/11); avoid defaulting to pearlescent cyan (#00E5FF).
		var trans_sec_col := base_col
		if zone_id == "propellers_tips" and prop_root_col.a > 0.5:
			trans_sec_col = prop_root_col
		elif zone_id != "propellers_front" and zone_id != "propellers_rear" and zone_id != "propellers_tips":
			trans_sec_col = base_col.lightened(0.25)
		smat.set_shader_parameter("base_color", base_col)
		smat.set_shader_parameter("secondary_color", trans_sec_col)
		smat.set_shader_parameter("roughness_val", eff_rough_t)
		smat.set_shader_parameter("specular_val", def.specular)
		smat.set_shader_parameter("clearcoat_val", eff_coat_t)
		smat.set_shader_parameter("clearcoat_rough_val", def.clearcoat_roughness)
		smat.set_shader_parameter("opacity_val", opacity)
		if bool(wear_pack.get("active", false)):
			smat.set_shader_parameter("wear_mask_tex", wear_pack["tex"])
			smat.set_shader_parameter("wear_params", wear_pack["params"])
			smat.set_shader_parameter("wear_zone_mult", WearDefScript.get_zone_wear_mult(zone_id))
			smat.set_shader_parameter("wear_dirt_color", wear_pack["dirt_color"])
		else:
			smat.set_shader_parameter("wear_params", Vector4.ZERO)
	else:
		var src_albedo: Texture2D = src_info.get("albedo_tex", null) as Texture2D
		var src_norm: Texture2D = src_info.get("normal_tex", null) as Texture2D
		var src_rough: Texture2D = src_info.get("rough_tex", null) as Texture2D

		if is_custom_paint:
			var eff_rough := clampf(def.roughness + rough_off, 0.04, 0.98)
			var eff_coat := clampf(def.clearcoat + coat_off, 0.0, 1.0)
			smat.set_shader_parameter("use_factory_albedo", 0.0)
			smat.set_shader_parameter("base_color", base_col)
			smat.set_shader_parameter("secondary_color", pearl_col)
			smat.set_shader_parameter("metallic_val", def.metallic)
			smat.set_shader_parameter("roughness_val", eff_rough)
			smat.set_shader_parameter("specular_val", def.specular)
			smat.set_shader_parameter("clearcoat_val", eff_coat)
			smat.set_shader_parameter("clearcoat_rough_val", def.clearcoat_roughness)
			smat.set_shader_parameter("detail_mask_tex", mask_tex)
			smat.set_shader_parameter("detail_normal_tex", norm_tex)
			smat.set_shader_parameter("detail_scale", def.detail_scale * scale_mult)
			var relief := 0.28 if mat_id == "brushed_metal" else 1.0
			if finish_idx>0 and zone_id == "frame":
				relief *= 0.46
			smat.set_shader_parameter("detail_normal_strength",def.detail_normal_strength * relief)
			smat.set_shader_parameter("detail_albedo_contrast", def.detail_albedo_contrast)
			smat.set_shader_parameter("detail_roughness_var", def.detail_roughness_var)
			smat.set_shader_parameter("detail_ao_strength", def.detail_ao_strength)
			smat.set_shader_parameter("weave_aniso_sheen", def.weave_aniso_sheen)
			smat.set_shader_parameter("flake_strength", def.flake_strength)
			smat.set_shader_parameter("pearl_strength", def.pearl_strength)
			smat.set_shader_parameter("vent_darken", 0.76 if is_vent else 0.0)
			smat.set_shader_parameter("source_detail_strength", preserve_detail)
		else:
			# Unpainted factory mesh carrying a Livery and/or Stickers -> preserve authentic GLB look!
			smat.set_shader_parameter("use_factory_albedo", 1.0)
			smat.set_shader_parameter("base_color", src_info.get("base_color", Color.WHITE))
			smat.set_shader_parameter("secondary_color", Color.WHITE)
			smat.set_shader_parameter("metallic_val", float(src_info.get("metallic", 0.0)))
			smat.set_shader_parameter("roughness_val", clampf(float(src_info.get("roughness", 0.55)), 0.06, 0.96))
			smat.set_shader_parameter("specular_val", float(src_info.get("specular", 0.50)))
			smat.set_shader_parameter("clearcoat_val", 0.08)
			smat.set_shader_parameter("clearcoat_rough_val", 0.25)
			smat.set_shader_parameter("detail_mask_tex", TexLibScript.get_neutral_mask())
			smat.set_shader_parameter("detail_normal_tex", flat_norm)
			smat.set_shader_parameter("detail_scale", 10.0)
			smat.set_shader_parameter("detail_normal_strength", 0.0)
			smat.set_shader_parameter("detail_albedo_contrast", 0.0)
			smat.set_shader_parameter("detail_roughness_var", 0.0)
			smat.set_shader_parameter("detail_ao_strength", 0.0)
			smat.set_shader_parameter("weave_aniso_sheen", 0.0)
			smat.set_shader_parameter("flake_strength", 0.0)
			smat.set_shader_parameter("pearl_strength", 0.0)
			smat.set_shader_parameter("vent_darken", 0.0)
			smat.set_shader_parameter("source_detail_strength", 0.0)

		smat.set_shader_parameter("source_ao_channel",src_info.get("ao_channel",Vector4.ZERO))
		smat.set_shader_parameter("source_ao_tex",src_info.get("ao_tex",white_tex))
		smat.set_shader_parameter("source_rough_channel",src_info.get("rough_channel",Vector4(0,1,0,0)))
		smat.set_shader_parameter("mesh_metric_scale", metric_scale)
		smat.set_shader_parameter("drone_space_xf", drone_space_xf)

		smat.set_shader_parameter("source_albedo_tex", src_albedo if src_albedo != null else white_tex)
		smat.set_shader_parameter("has_source_albedo", 1.0 if src_albedo != null else 0.0)
		smat.set_shader_parameter("source_mean_luma", float(src_info.get("mean_luma", 0.5)))

		smat.set_shader_parameter("source_normal_tex", src_norm if src_norm != null else flat_norm)
		smat.set_shader_parameter("has_source_normal", 1.0 if src_norm != null else 0.0)
		smat.set_shader_parameter("source_normal_strength", 0.85 if not is_custom_paint else (0.65 if def.detail_kind == "micro_grain" else 0.35))

		smat.set_shader_parameter("source_roughness_tex", src_rough if src_rough != null else white_tex)
		smat.set_shader_parameter("has_source_roughness", 1.0 if src_rough != null else 0.0)

		# Livery layer uniforms
		if mesh_livery and not livery_pack.is_empty():
			smat.set_shader_parameter("has_livery", 1.0)
			smat.set_shader_parameter("livery_mask_tex", livery_pack["mask_tex"])
			smat.set_shader_parameter("livery_primary", livery_pack["primary"])
			smat.set_shader_parameter("livery_secondary", livery_pack["secondary"])
			smat.set_shader_parameter("livery_accent", livery_pack["accent"])
			smat.set_shader_parameter("livery_scale", livery_pack["scale"])
			smat.set_shader_parameter("livery_rot_cs", livery_pack["rot_cs"])
			smat.set_shader_parameter("livery_offset", livery_pack["offset"])
			smat.set_shader_parameter("livery_intensity", livery_pack["intensity"])
			smat.set_shader_parameter("livery_symmetry", livery_pack["symmetry"])
		else:
			smat.set_shader_parameter("has_livery", 0.0)
			smat.set_shader_parameter("livery_mask_tex", empty_liv)

		# Sticker Atlas + Live Preview uniforms
		smat.set_shader_parameter("sticker_eligible", 1.0 if mesh_stk_eligible else 0.0)
		var atlas_has := bool(atlas_data.get("has_any", false))
		smat.set_shader_parameter("has_stickers", 1.0 if (mesh_stk_eligible and atlas_has) else 0.0)
		smat.set_shader_parameter("sticker_albedo_arr", atlas_data.get("albedo", StickerManager.get_empty_albedo_array()))
		smat.set_shader_parameter("sticker_props_arr", atlas_data.get("props", StickerManager.get_empty_props_array()))
		if mesh_stk_eligible:
			_bind_live_sticker_uniforms(smat, live_params)
		else:
			smat.set_shader_parameter("live_sticker_active", 0.0)

		# Stage 8 Wear & Dirt uniforms
		if bool(wear_pack.get("active", false)):
			smat.set_shader_parameter("wear_mask_tex", wear_pack["tex"])
			smat.set_shader_parameter("wear_params", wear_pack["params"])
			smat.set_shader_parameter("wear_zone_mult", WearDefScript.get_zone_wear_mult(zone_id))
			smat.set_shader_parameter("wear_dirt_color", wear_pack["dirt_color"])
		else:
			smat.set_shader_parameter("wear_params", Vector4.ZERO)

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
		if bool(bd.get_meta("workshop_mod_blur_styled", false)):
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
				if orig.has("blade_count") and orig["blade_count"] != null:
					sm.set_shader_parameter("blade_count", orig["blade_count"])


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
			if not zmap.has("body_primary") or (zmap["body_primary"] as Array).is_empty():
				target_zones.append("frame")
		"secondary":
			target_zones = ["frame", "body_secondary", "battery", "prop_guards", "landing_gear"]
		"accent":
			target_zones = ["accent", "motors", "propellers_front", "propellers_tips", "battery_strap", "antenna"]
		_:
			for z in PartClassifier.PAINTABLE_ZONE_ORDER:
				if zmap.has(z):
					target_zones.append(z)

	for zid in target_zones:
		if PartClassifier.is_protected_zone(zid):
			continue
		if not zmap.has(zid) or (zmap[zid] as Array).is_empty():
			continue
		config.set_zone_color(zid, color)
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


static func apply_front_rear_style(config: ConfigScript, classification: Dictionary,
		zone_id: String, half: String, color: Color, material_id: String = "") -> void:
	if config == null or PartClassifier.is_protected_zone(zone_id):
		return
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
	if matched == 0:
		if not material_id.is_empty():
			config.set_zone_material(zone_id, material_id)
		else:
			config.set_zone_color(zone_id, color)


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

	var target_fr := ""
	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi != null and String(mi.name) == picked_mesh_name:
			target_fr = str((mesh_sides.get(mi, {}) as Dictionary).get("front_rear", "center"))
			break

	if target_fr.is_empty() or target_fr == "center":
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
	_lens_optics_cache.clear()
	_factory_lens_names_cache.clear()
	LiveryManager.clear_cache()
	StickerManager.clear_memory_cache()
