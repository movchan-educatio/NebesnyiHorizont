class_name DronePartsManager
extends RefCounted

## Central Modular Parts Assembly & Hardpoint Engine for DRONE WORKSHOP (Stage 5).
## Supports:
##   - Hardpoint discovery on all 16 drone models (quad, hex, VTOL, fixed-wing, jet)
##   - Modular Frames (7 styles) with dynamic motor-mount repositioning & prop-clearance clamping
##   - Modular Propellers (Stock + 2/3/4/5-blade CW/CCW) + 7 prop materials + All/Front-Rear/Per-Prop/Hub/Tip coloring
##   - Modular Motors (4 styles) with stationary protected copper stator + rotating slotted bell/crown/band/nut
##   - Modular Batteries (4 packs) with wrap color/finish, 5 SVG factory labels, serial number, strap lettering & TPU pad
##   - Modular Cameras (4 models) with live visual pitch tilt, housing/bezel/guard & strictly protected lens optics
##   - Modular Antennas (5 styles) + 8 toggleable freestyle Accessories (with engraved pilot nameplate)
##   - Clean reversible factory restore + seamless integration with Spin Preview & FpvPropBlurDisk

const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PartMeshes = preload("res://workshop/scripts/workshop_part_meshes.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")

const OPAQUE_SHADER: Shader = preload("res://workshop/shaders/customizable_surface.gdshader")
const OPAQUE_2SIDED_SHADER: Shader = preload("res://workshop/shaders/customizable_surface_2sided.gdshader")
const TRANSLUCENT_SHADER: Shader = preload("res://workshop/shaders/translucent_surface.gdshader")
const LENS_OPTICS_SHADER: Shader = preload("res://workshop/shaders/workshop_lens_optics.gdshader")

const MOD_ROOT_NAME := "WorkshopModularParts"
const MOD_MOTOR_ROTOR_NAME := "WorkshopModMotorRotor"
const MOD_PROP_ROTOR_NAME := "WorkshopModPropRotor"
const TuningMeshes := preload("res://workshop/scripts/tuning_meshes.gd")

# Engineering tiers reuse the workshop's existing, airframe-aware mounting points.
const TUNING_PARTS := {
	"race_high_kv": ["motors", "motor_freestyle_2207"],
	"freestyle_2306": ["motors", "motor_race_2306"],
	"longrange_2807": ["motors", "motor_heavy_2807"],
	"bi_blade_eco": ["propellers", "prop_2blade_speed"],
	"tri_blade_race": ["propellers", "prop_3blade_acro"],
	"quad_blade_grip": ["propellers", "prop_4blade_grip"],
	"five_blade_cine": ["propellers", "prop_5blade_whoop"],
}

static var _shared_copper_mat: StandardMaterial3D = null
static var _shared_steel_mat: StandardMaterial3D = null
static var _shared_xt60_mat: StandardMaterial3D = null
static var _shared_lens_mat: ShaderMaterial = null


static func _get_copper_mat() -> StandardMaterial3D:
	if _shared_copper_mat == null:
		_shared_copper_mat = StandardMaterial3D.new()
		_shared_copper_mat.resource_name = "protected_copper_windings"
		_shared_copper_mat.albedo_color = Color("B86A38")
		_shared_copper_mat.metallic = 0.94
		_shared_copper_mat.roughness = 0.30
		_shared_copper_mat.metallic_specular = 0.72
	return _shared_copper_mat


static func _get_steel_mat() -> StandardMaterial3D:
	if _shared_steel_mat == null:
		_shared_steel_mat = StandardMaterial3D.new()
		_shared_steel_mat.resource_name = "protected_tech_shaft"
		_shared_steel_mat.albedo_color = Color("8A949E")
		_shared_steel_mat.metallic = 0.92
		_shared_steel_mat.roughness = 0.24
	return _shared_steel_mat


static func _get_xt60_mat() -> StandardMaterial3D:
	if _shared_xt60_mat == null:
		_shared_xt60_mat = StandardMaterial3D.new()
		_shared_xt60_mat.resource_name = "protected_tech_xt60"
		_shared_xt60_mat.albedo_color = Color("E6B422")
		_shared_xt60_mat.metallic = 0.0
		_shared_xt60_mat.roughness = 0.50
	return _shared_xt60_mat


static func _get_lens_mat() -> ShaderMaterial:
	if _shared_lens_mat == null:
		_shared_lens_mat = ShaderMaterial.new()
		_shared_lens_mat.shader = LENS_OPTICS_SHADER
	return _shared_lens_mat


static func _make_lens_mat_for_mesh(mi: MeshInstance3D) -> ShaderMaterial:
	var mat := _get_lens_mat().duplicate() as ShaderMaterial
	if mi != null and mi.mesh != null:
		var box := mi.get_aabb()
		mat.set_shader_parameter("lens_center", box.get_center())
		mat.set_shader_parameter("lens_half", (box.size * 0.5).max(Vector3.ONE * 0.000001))
		mi.set_meta("workshop_lens_bound", true)
	return mat


static func clear_shared_materials() -> void:
	TuningMeshes.clear_cache()
	_shared_copper_mat = null
	_shared_steel_mat = null
	_shared_xt60_mat = null
	_shared_lens_mat = null


# ==============================================================================
# DEFAULT & SANITIZED MODULAR PARTS CONFIG DICTIONARY
# ==============================================================================
static func make_default_parts_config() -> Dictionary:
	return {
		"frame": "frame_stock",
		"propellers": "prop_stock",
		"motors": "motor_stock",
		"battery": "batt_stock",
		"camera": "cam_stock",
		"antenna": "ant_stock",
		"accessories": [],
		# Fine per-category modular styling (independent of base paint zones)
		"prop_material": "solid_plastic",
		"prop_color_mode": "all", # "all", "front_rear", "individual"
		"prop_all_color": "#FFE100",
		"prop_front_color": "#FFE100",
		"prop_rear_color": "#25282D",
		"prop_corner_colors": {
			"FL": "#FFE100", "FR": "#FFE100", "BL": "#25282D", "BR": "#25282D"
		},
		"prop_hub_color": "#16191D",
		"prop_tip_color": "#F5F7F8",
		"prop_opacity": 0.50,
		"prop_customized": false,

		"motor_bell_color": "#C7AA72",
		"motor_bell_material": "anodized_aluminum",
		"motor_crown_color": "#16191D",
		"motor_nut_color": "#B9C2CA",
		"motor_band_enabled": true,
		"motor_band_color": "#FFE100",
		"motor_customized": false,
		"motor_vented_cover": false,

		"batt_wrap_color": "#16191D",
		"batt_wrap_gloss": false,
		"batt_label_style": "volt_pro",
		"batt_stripe_color": "#FFE100",
		"batt_serial": "FS-6S-01",
		"batt_strap_color": "#16191D",
		"batt_strap_text": "FREESTYLE",
		"batt_cap_color": "#25282D",
		"batt_customized": false,

		"frame_top_color": "#16191D",
		"frame_bottom_color": "#16191D",
		"frame_carbon_material": "carbon_matte",
		"frame_standoff_color": "#FFE100",
		"frame_customized": false,

		"cam_housing_color": "#25282D",
		"cam_bezel_color": "#FFE100",
		"cam_guard_enabled": true,
		"cam_guard_color": "#16191D",
		"cam_customized": false,

		"ant_color": "#16191D",
		"ant_cap_color": "#FFE100",
		"ant_mount_material": "tpu_rubber",
		"ant_band_color": "#F5F7F8",
		"ant_customized": false,

		"acc_color": "#FFE100",
		"acc_material": "tpu_rubber",
		"nameplate_text": "ACRO-01",
	}


static func sanitize_parts_config(raw: Variant) -> Dictionary:
	var base := make_default_parts_config()
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	var out := base.duplicate(true)

	for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
		var pid := str(d.get(cat, base[cat])).strip_edges()
		if PartDefScript.has_part(pid):
			out[cat] = pid

	var accs: Array = []
	var raw_accs: Variant = d.get("accessories", [])
	if raw_accs is Array:
		for item in (raw_accs as Array):
			var aid := str(item).strip_edges()
			if PartDefScript.has_part(aid) and not accs.has(aid):
				accs.append(aid)
	out["accessories"] = accs

	var pm := str(d.get("prop_material", "solid_plastic"))
	if PartDefScript.PROP_MATERIALS.has(pm):
		out["prop_material"] = pm
	var pcm := str(d.get("prop_color_mode", "all"))
	if pcm in ["all", "front_rear", "individual"]:
		out["prop_color_mode"] = pcm
	out["prop_opacity"] = clampf(float(d.get("prop_opacity", 0.50)), 0.22, 0.92)
	out["prop_customized"] = bool(d.get("prop_customized", false))

	var hex_keys := [
		"prop_all_color", "prop_front_color", "prop_rear_color", "prop_hub_color", "prop_tip_color",
		"motor_bell_color", "motor_crown_color", "motor_nut_color", "motor_band_color",
		"batt_wrap_color", "batt_stripe_color", "batt_strap_color", "batt_cap_color",
		"frame_top_color", "frame_bottom_color", "frame_standoff_color",
		"cam_housing_color", "cam_bezel_color", "cam_guard_color",
		"ant_color", "ant_cap_color", "ant_band_color", "acc_color",
	]
	for hk in hex_keys:
		var nh := PaletteScript.normalize_hex(str(d.get(hk, base[hk])))
		if not nh.is_empty():
			out[hk] = nh

	var raw_corners: Variant = d.get("prop_corner_colors", {})
	if raw_corners is Dictionary:
		for c in ["FL", "FR", "BL", "BR"]:
			var ch := PaletteScript.normalize_hex(str((raw_corners as Dictionary).get(c, (base["prop_corner_colors"] as Dictionary)[c])))
			if not ch.is_empty():
				(out["prop_corner_colors"] as Dictionary)[c] = ch

	out["motor_bell_material"] = MaterialDefScript.normalize_id(str(d.get("motor_bell_material", "anodized_aluminum")))
	out["motor_band_enabled"] = bool(d.get("motor_band_enabled", true))
	out["motor_customized"] = bool(d.get("motor_customized", false))
	out["motor_vented_cover"] = out["motor_customized"] and bool(d.get("motor_vented_cover",false))

	out["batt_wrap_gloss"] = bool(d.get("batt_wrap_gloss", false))
	var bl := str(d.get("batt_label_style", "volt_pro"))
	if PartDefScript.BATTERY_LABELS.has(bl):
		out["batt_label_style"] = bl
	out["batt_serial"] = str(d.get("batt_serial", "FS-6S-01")).strip_edges().substr(0, 16)
	out["batt_strap_text"] = str(d.get("batt_strap_text", "FREESTYLE")).strip_edges().substr(0, 16)
	out["batt_customized"] = bool(d.get("batt_customized", false))

	out["frame_carbon_material"] = MaterialDefScript.normalize_id(str(d.get("frame_carbon_material", "carbon_matte")))
	out["frame_customized"] = bool(d.get("frame_customized", false))

	out["cam_guard_enabled"] = bool(d.get("cam_guard_enabled", true))
	out["cam_customized"] = bool(d.get("cam_customized", false))

	out["ant_mount_material"] = MaterialDefScript.normalize_id(str(d.get("ant_mount_material", "tpu_rubber")))
	out["ant_customized"] = bool(d.get("ant_customized", false))

	out["acc_material"] = MaterialDefScript.normalize_id(str(d.get("acc_material", "tpu_rubber")))
	out["nameplate_text"] = str(d.get("nameplate_text", "ACRO-01")).strip_edges().substr(0, 16)
	return out


static func is_parts_stock(parts_cfg: Dictionary) -> bool:
	if parts_cfg.is_empty():
		return true
	for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
		if str(parts_cfg.get(cat, PartDefScript.get_default_part_id(cat))) != PartDefScript.get_default_part_id(cat):
			return false
	if not (parts_cfg.get("accessories", []) as Array).is_empty():
		return false
	for flag in ["prop_customized", "motor_customized", "batt_customized",
			"frame_customized", "cam_customized", "ant_customized"]:
		if bool(parts_cfg.get(flag, false)):
			return false
	return true


# ==============================================================================
# HARDPOINT DISCOVERY (once per freshly attached model, cached in model meta)
# ==============================================================================
static func measure_hardpoints(model: Node3D, preset_idx: int) -> Dictionary:
	if model == null or not is_instance_valid(model):
		return {}
	if model.has_meta("workshop_hardpoints"):
		return model.get_meta("workshop_hardpoints") as Dictionary

	var cls := PartClassifier.classify_model(model, preset_idx)
	var zmap: Dictionary = cls.get("zone_to_meshes", {})
	var model_inv := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY
	var yaw_offset := model.rotation.y if absf(model.rotation.y) > 0.01 else 0.0
	var yaw_xf := Transform3D(Basis(Vector3.UP, yaw_offset), Vector3.ZERO) if absf(yaw_offset) > 0.01 else Transform3D.IDENTITY
	var src_glb := str(model.get_meta("source_glb")) if model.has_meta("source_glb") else ""
	var p := DroneCatalog.preset(preset_idx)
	var prop_d_m := float(p.get("prop_d", 5.0)) * 0.0254 * 0.72

	# Overall model AABB in forward-aligned (-Z nose) model space
	var full_box := AABB()
	var first_b := true
	for raw_mi in (cls.get("mesh_to_zone", {}) as Dictionary).keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null or not mi.visible:
			continue
		if _is_warhead_node(mi, model, src_glb):
			continue
		var xf := yaw_xf * _rel_xf(mi, model, model_inv)
		var b := xf * mi.get_aabb()
		full_box = b if first_b else full_box.merge(b)
		first_b = false
	if first_b:
		full_box = AABB(Vector3(-0.1, 0.0, -0.1), Vector3(0.2, 0.06, 0.2))

	var span := maxf(maxf(full_box.size.x, full_box.size.z), 0.12)

	# Collect motor/propeller pivots from DronePropellerSystem metadata
	var motors_info: Array = []
	var pivots: Array = model.get_meta("prop_pivots", []) if model.has_meta("prop_pivots") else []
	var z_mid := full_box.get_center().z
	var min_motor_y := INF

	for pi in range(pivots.size()):
		var pv := pivots[pi] as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		var pv_rel := yaw_xf * _rel_xf(pv, model, model_inv)
		var orig_pos := pv_rel.origin
		var shaft: Vector3 = pv.get_meta("spin_axis", Vector3.UP)
		var axis := (pv_rel.basis * shaft).normalized()
		min_motor_y = minf(min_motor_y, orig_pos.y)

		var p_name := String(pv.name)
		var prop_node: Node3D = null
		for ch in pv.get_children():
			if ch is Node3D and String(ch.name).to_lower().begins_with("propeller_"):
				prop_node = ch as Node3D
				break
		if prop_node == null:
			prop_node = pv

		var orig_prop_meshes: Array = []
		var orig_bell_meshes: Array = []
		var bell_r := 0.014
		var bell_h := 0.020
		var prop_r := prop_d_m * 0.5
		var prop_y := prop_node.position.y if prop_node != pv else 0.0

		for sub in pv.find_children("*", "MeshInstance3D", true, false):
			var mi := sub as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var ln := String(mi.name).to_lower()
			if ln == "fpvpropblurdisk":
				continue
			var is_prop_child := (prop_node == pv and not ln.contains("motor")) or (prop_node != pv and (mi == prop_node or prop_node.is_ancestor_of(mi))) \
					or ln.contains("prop") or ln.contains("blade") or ln.contains("tip")
			if is_prop_child:
				orig_prop_meshes.append(mi)
				var pb := mi.get_aabb()
				var d_max := maxf(pb.size.x, pb.size.z) * maxf(mi.scale.x, 0.01) * maxf(prop_node.scale.x, 0.01)
				if d_max > 0.02:
					prop_r = maxf(prop_r, d_max * 0.5)
			else:
				orig_bell_meshes.append(mi)
				var mb := mi.get_aabb()
				var mr := maxf(mb.size.x, mb.size.z) * 0.5 * maxf(mi.scale.x, 0.01)
				if mr > 0.004:
					bell_r = mr
				var actual_h := mb.size.y * absf(mi.scale.y)
				if actual_h > 0.004:
					bell_h = actual_h

		# Some airframes (e.g. heavy hexacopter Atlant-6) place motor cans/bells/mounts
		# as siblings of the rotor pivot rather than children. Measure them by XZ proximity
		# so replacement motors keep authentic diameter and seat flush on the arms.
		var motor_span_y := 0.0
		if orig_bell_meshes.is_empty():
			var prox_r := span * 0.14
			var motor_box := AABB()
			var has_motor_box := false
			var sib_bell_r := 0.0
			for raw_mmi in zmap.get("motors", []):
				var mmi := raw_mmi as MeshInstance3D
				if mmi == null or not is_instance_valid(mmi) or mmi.mesh == null or not mmi.visible:
					continue
				var mxf := yaw_xf * _rel_xf(mmi, model, model_inv)
				var mbb := mxf * mmi.get_aabb()
				var mc := mbb.get_center()
				var d_xz := Vector2(mc.x - orig_pos.x, mc.z - orig_pos.z).length()
				if d_xz > prox_r:
					continue
				motor_box = mbb if not has_motor_box else motor_box.merge(mbb)
				has_motor_box = true
				var mln := String(mmi.name).to_lower()
				if mln.contains("bell") or mln.contains("can") or mln.contains("housing"):
					var mr2 := maxf(mbb.size.x, mbb.size.z) * 0.5
					if mr2 > sib_bell_r:
						sib_bell_r = mr2
			if has_motor_box:
				if sib_bell_r > 0.004:
					bell_r = sib_bell_r
				else:
					bell_r = maxf(motor_box.size.x, motor_box.size.z) * 0.42
				var seat_gap := orig_pos.y - motor_box.position.y
				if seat_gap > 0.004:
					motor_span_y = seat_gap
					bell_h = maxf(bell_h, seat_gap * 0.72)

		var is_front := orig_pos.z <= z_mid + 0.005
		var is_left := orig_pos.x <= 0.0
		var corner := "FL" if (is_front and is_left) else ("FR" if is_front else ("BL" if is_left else "BR"))
		if absf(yaw_offset) <= 0.01:
			if p_name.ends_with("_FL"): corner = "FL"
			elif p_name.ends_with("_FR"): corner = "FR"
			elif p_name.ends_with("_BL"): corner = "BL"
			elif p_name.ends_with("_BR"): corner = "BR"

		motors_info.append({
			"pivot": pv,
			"prop_node": prop_node,
			"corner": corner,
			"orig_pos": orig_pos,
			"orig_local_pos": pv.position,
			"active_pos": orig_pos,
			"orig_prop_y": prop_y,
			"motor_span_y": motor_span_y,
			"axis": axis,
			"prop_origin": prop_node.position,
			"seat": orig_pos,
			"bell_radius": clampf(bell_r, 0.008, span * 0.14),
			"bell_height": clampf(bell_h, 0.010, span * 0.16),
			"prop_radius": clampf(prop_r, 0.022, span * 0.42),
			"spin_dir": float(pv.get_meta("spin_dir", 1.0 if pi % 2 == 0 else -1.0)),
			"spin_axis": pv.get_meta("spin_axis", Vector3.UP) as Vector3,
			"is_front": is_front,
			"is_left": is_left,
			"orig_prop_meshes": orig_prop_meshes,
			"orig_bell_meshes": orig_bell_meshes,
		})

	# Compute minimum distance between adjacent motors (critical for anti-intersection check!)
	var min_motor_dist := span
	for i in range(motors_info.size()):
		var pi_pos: Vector3 = (motors_info[i] as Dictionary)["orig_pos"]
		for j in range(i + 1, motors_info.size()):
			var pj_pos: Vector3 = (motors_info[j] as Dictionary)["orig_pos"]
			var d := Vector2(pi_pos.x - pj_pos.x, pi_pos.z - pj_pos.z).length()
			if d > 0.01:
				min_motor_dist = minf(min_motor_dist, d)

	# Measure Zone Bounding Boxes in forward-aligned (-Z nose) model space
	var frame_box := _zone_local_aabb(zmap.get("frame", []), model, model_inv, yaw_xf)
	var batt_box := _zone_local_aabb(zmap.get("battery", []), model, model_inv, yaw_xf)
	var lens_box := _zone_local_aabb(zmap.get("protected_lens", []), model, model_inv, yaw_xf)
	var cam_box := _zone_local_aabb(zmap.get("camera_housing", []), model, model_inv, yaw_xf)
	var ant_box := _zone_local_aabb(zmap.get("antenna", []), model, model_inv, yaw_xf)

	var belly_y := frame_box.position.y if frame_box.size.length_squared() > 0.00001 else full_box.position.y
	var deck_top_y := batt_box.position.y if batt_box.size.length_squared() > 0.00001 else (
		frame_box.end.y if frame_box.size.length_squared() > 0.00001 else full_box.position.y + full_box.size.y * 0.48
	)
	var frame_mid_y := (belly_y + deck_top_y) * 0.5

	var batt_center := batt_box.get_center() if batt_box.size.length_squared() > 0.00001 else Vector3(0.0, deck_top_y + span * 0.08, span * 0.02)
	var batt_size := batt_box.size if batt_box.size.length_squared() > 0.00001 else Vector3(span * 0.19, span * 0.15, span * 0.36)

	var cam_pos := lens_box.get_center() + Vector3(0.0, 0.0, span * 0.04) if lens_box.size.length_squared() > 0.00001 else (
		p.get("fpv_cam_pos", Vector3(0.0, deck_top_y, -span * 0.28)) as Vector3
	)
	var ant_pos := Vector3(ant_box.get_center().x, maxf(ant_box.position.y, frame_mid_y), ant_box.get_center().z) if ant_box.size.length_squared() > 0.00001 else Vector3(0.0, deck_top_y, span * 0.24)

	var front_z := minf(cam_pos.z, -span * 0.26)
	var rear_z := maxf(ant_pos.z, span * 0.24)

	# Collect native replaceable meshes (excluding warhead/payload mounts so combat drop/detonation stay intact!)
	var native_frame: Array = []
	for zid in ["frame", "body_primary", "body_secondary", "hardware", "prop_guards", "accent", "landing_gear"]:
		for raw_mi in zmap.get(zid, []):
			if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
				native_frame.append(raw_mi)

	var native_frame_aux: Array = []
	for zid in ["protected_tech", "leds"]:
		for raw_mi in zmap.get(zid, []):
			if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
				native_frame_aux.append(raw_mi)

	var native_battery: Array = []
	for zid in ["battery", "battery_strap"]:
		for raw_mi in zmap.get(zid, []):
			if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
				native_battery.append(raw_mi)
	for raw_hw in zmap.get("hardware", []):
		if raw_hw is MeshInstance3D and not _is_warhead_node(raw_hw as Node, model, src_glb) \
				and String((raw_hw as MeshInstance3D).name).to_lower().contains("buckle"):
			native_battery.append(raw_hw)

	var native_camera: Array = []
	var native_dark_merged: Array = []
	for raw_mi in zmap.get("camera_housing", []):
		if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
			var b := (yaw_xf * _rel_xf(raw_mi as MeshInstance3D, model, model_inv)) * (raw_mi as MeshInstance3D).get_aabb()
			# Separate dedicated camera housing vs whole-drone merged "_dark" (motor bases + camera pod)
			if b.size.length() < span * 0.42:
				native_camera.append(raw_mi)
			else:
				native_dark_merged.append(raw_mi)
	for raw_mi in zmap.get("protected_lens", []):
		if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
			native_camera.append(raw_mi)

	var native_motors_all: Array = []
	for raw_mi in zmap.get("motors", []):
		if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
			native_motors_all.append(raw_mi)

	var native_antenna: Array = []
	for raw_mi in zmap.get("antenna", []):
		if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
			native_antenna.append(raw_mi)

	var native_copper: Array = []
	for raw_mi in zmap.get("protected_copper", []):
		if raw_mi is MeshInstance3D and not _is_warhead_node(raw_mi as Node, model, src_glb):
			native_copper.append(raw_mi)

	var af_class_hp := StatsCalc.get_airframe_class(preset_idx)
	var conventional := (af_class_hp == "quad" or af_class_hp == "hex") and motors_info.size() in [4, 6]
	for m in motors_info:
		if (m.axis as Vector3).dot(Vector3.UP) < 0.99:
			conventional = false
	var hp := {
		"conventional": conventional,
		"preset_index": preset_idx,
		"airframe_class": af_class_hp,
		"yaw_offset": yaw_offset,
		"full_bounds": full_box,
		"span": span,
		"belly_y": belly_y,
		"deck_top_y": deck_top_y,
		"frame_mid_y": frame_mid_y,
		"front_z": front_z,
		"rear_z": rear_z,
		"min_motor_dist": min_motor_dist,
		"motors": motors_info,
		"batt_center": batt_center,
		"batt_size": batt_size,
		"cam_pos": cam_pos,
		"cam_size": cam_box.size if cam_box.size.length_squared() > 0.00001 else Vector3(0.022, 0.022, 0.022),
		"ant_pos": ant_pos,
		"native_frame": native_frame,
		"native_frame_aux": native_frame_aux,
		"native_dark_merged": native_dark_merged,
		"native_motors_all": native_motors_all,
		"native_battery": native_battery,
		"native_camera": native_camera,
		"native_antenna": native_antenna,
		"native_copper": native_copper,
		"frame_sig": "frame_stock",
	}
	model.set_meta("workshop_hardpoints", hp)
	return hp


# ==============================================================================
# APPLY FULL MODULAR PARTS + LEDS TO A DRONE MODEL
# ==============================================================================
static func apply_parts(model: Node3D, preset_idx: int, parts_raw: Dictionary,
		led_raw: Dictionary, quality_level: int = 1, tuning: Dictionary = {}) -> Dictionary:
	if model == null or not is_instance_valid(model):
		return {}

	var hp := measure_hardpoints(model, preset_idx)
	var parts := sanitize_parts_config(parts_raw)
	for tier in tuning.values():
		if TUNING_PARTS.has(tier):
			var part: Array = TUNING_PARTS[tier]
			parts[part[0]] = part[1]
	var af_class := str(hp.get("airframe_class", "quad"))

	# Clear previous modular assembly nodes cleanly
	_clear_modular_nodes(model, hp)

	var mod_root := Node3D.new()
	mod_root.name = MOD_ROOT_NAME
	var yaw_off := float(hp.get("yaw_offset", 0.0))
	if absf(yaw_off) > 0.001:
		mod_root.rotation.y = -yaw_off
	model.add_child(mod_root)

	# 1. FRAME (and motor pivot positioning + prop clearance!)
	var frame_id := str(parts["frame"])
	var frame_def := PartDefScript.get_part(frame_id) as PartDefScript
	var use_custom_frame: bool = (frame_def != null and frame_def.part_style != "stock" and af_class == "quad" and hp.conventional)
	hp["frame_sig"] = frame_id if use_custom_frame else "frame_stock"
	_apply_frame_module(mod_root, hp, frame_def if use_custom_frame else null, parts, quality_level)
	_measure_surface_mounts(model, mod_root, hp, use_custom_frame)

	# 2. MOTORS (stationary exposed copper stator + rotating slotted bell/crown/band/nut)
	var motor_id := str(parts["motors"])
	hp["led_sig"] = str(hp.frame_sig) + "/" + motor_id
	var motor_def := PartDefScript.get_part(motor_id) as PartDefScript
	var use_custom_motor := (motor_def != null and motor_def.part_style != "stock" and (af_class == "quad" or af_class == "hex"))
	var tuned_motor := str(tuning.get("motors", "stock"))
	if tuned_motor != "stock":
		parts.motor_bell_color = "#343C48"
		parts.motor_band_color = {"race_high_kv":"#FF5336", "freestyle_2306":"#47C5BE", "longrange_2807":"#E4AD50"}[tuned_motor]
	_apply_motors_module(mod_root, hp, motor_def if use_custom_motor else null, parts, quality_level, tuned_motor != "stock")

	# 3. PROPELLERS (2/3/4/5-blade CW/CCW + 7 materials + All/Front-Rear/Individual/Hub/Tips + Blur Disks!)
	var prop_id := str(parts["propellers"])
	var prop_def := PartDefScript.get_part(prop_id) as PartDefScript
	var use_custom_prop := (prop_def != null and prop_def.part_style != "stock" and af_class != "jet")
	_apply_propellers_module(model, hp, prop_def if use_custom_prop else null, parts, quality_level)

	# 4. BATTERY (pack size + heat-shrink + SVG factory label + strap text + TPU caps)
	var batt_id := str(parts["battery"])
	var batt_def := PartDefScript.get_part(batt_id) as PartDefScript
	var use_custom_batt: bool = (batt_def != null and batt_def.part_style != "stock" and hp.conventional == true)
	if hp.conventional:
		_apply_battery_module(mod_root, hp, batt_def if use_custom_batt else null, parts, quality_level, str(tuning.get("battery", "")))

	# 5. CAMERA (housing + bezel + guard + real visual tilt + protected optical lens!)
	var cam_id := str(parts["camera"])
	var cam_def := PartDefScript.get_part(cam_id) as PartDefScript
	var use_custom_cam := (cam_def != null and cam_def.part_style != "stock" and af_class != "jet")
	# If custom frame hid a merged whole-drone `_dark` mesh (e.g. Uman_Freestyle_5), seat a clean
	# stock-styled micro FPV camera automatically inside the new carbon camera plates!
	var force_frame_cam := use_custom_frame and not (hp.get("native_dark_merged", []) as Array).is_empty()
	var link := str(tuning.get("vtx_link", "stock"))
	if link == "thermal_flir" and hp.conventional:
		_apply_link_module(mod_root, hp, link)
	else:
		_apply_camera_module(mod_root, hp, preset_idx, cam_def if use_custom_cam else null, parts, quality_level, force_frame_cam)

	# 6. ANTENNA (mount + mast + cap + decorative band)
	var ant_id := str(parts["antenna"])
	var ant_def := PartDefScript.get_part(ant_id) as PartDefScript
	var use_custom_ant := (ant_def != null and ant_def.part_style != "stock" and af_class != "jet")
	if link in ["analog_lr", "digital_o3", "fiber_spool"] and hp.conventional:
		_apply_link_module(mod_root, hp, link)
	else:
		_apply_antenna_module(mod_root, hp, ant_def if use_custom_ant else null, parts, quality_level)
	if hp.conventional and preset_idx in [10, 11, 12]:
		_sync_freestyle_trim(model, hp, link in ["analog_lr", "digital_o3", "fiber_spool"],
				tuning.get("battery", "stock") != "stock")

	# 7. ACCESSORIES (8 toggleable freestyle add-ons)
	if hp.conventional:
		_apply_accessories_module(mod_root, hp, parts, quality_level)

	# Remove old modular-only snapshot entries so native factory snapshots stay 100% pristine
	# while newly spawned modular meshes get freshly snapshotted in DroneMaterialManager!
	if model.has_meta("workshop_mat_snapshot"):
		var cur_snap: Dictionary = model.get_meta("workshop_mat_snapshot", {})
		var cleaned_snap: Dictionary = {}
		for iid_k in cur_snap.keys():
			var entry: Dictionary = cur_snap[iid_k]
			var emi = entry.get("mesh", null)
			if emi is MeshInstance3D and is_instance_valid(emi) and not bool(entry.get("is_modular", false)):
				cleaned_snap[iid_k] = entry
		model.set_meta("workshop_mat_snapshot", cleaned_snap)
	# Removed rotors have new instance IDs on every rebuild.
	model.set_meta("workshop_live_mats", {})
	if model.has_meta("workshop_drone_space_frame_sig"):
		model.remove_meta("workshop_drone_space_frame_sig")

	# Re-classify full drone including all modular parts
	var classification := PartClassifier.classify_model(model, preset_idx)
	DroneCatalog.refresh_workshop_mount(model)

	# 8. LED LIGHTING (6 zones, 7 modes — emission only, zero dynamic lights!)
	LEDController.apply_lighting(model, classification, hp, led_raw, quality_level)

	return {
		"classification": classification,
		"hardpoints": hp,
	}


## Physically frees all stock meshes that were replaced by Workshop modular parts
## on flight / hangar / multiplayer models so they can never resurface under custom geometry.
static func prune_replaced_stock_meshes(model: Node3D) -> int:
	if model == null or not is_instance_valid(model):
		return 0
	var candidates: Array[MeshInstance3D] = []
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi != null and is_instance_valid(mi) and mi.get_meta("workshop_replaced_hidden", false):
			candidates.append(mi)
	if candidates.is_empty():
		return 0
	# Process deepest nodes first so parent containers become childless if all children were replaced.
	candidates.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return a.get_path().get_name_count() > b.get_path().get_name_count()
	)
	var pruned_count := 0
	var freed_ids: Dictionary = {}
	for mi in candidates:
		if not is_instance_valid(mi):
			continue
		if _has_non_replaced_children(mi):
			# Node serves as a transform container for an active modular rotor or blur disk:
			# strip its stock mesh data cleanly while preserving its active children.
			mi.mesh = null
			mi.material_override = null
			if mi.has_meta("workshop_replaced_hidden"):
				mi.remove_meta("workshop_replaced_hidden")
			pruned_count += 1
		else:
			freed_ids[mi.get_instance_id()] = true
			var parent := mi.get_parent()
			if parent != null:
				parent.remove_child(mi)
			mi.queue_free()
			pruned_count += 1
	if not freed_ids.is_empty() and model.has_meta("workshop_mat_snapshot"):
		var snap: Dictionary = model.get_meta("workshop_mat_snapshot", {})
		for fid in freed_ids.keys():
			snap.erase(fid)
		model.set_meta("workshop_mat_snapshot", snap)
	if not freed_ids.is_empty() and model.has_meta("workshop_hardpoints"):
		var hp: Dictionary = model.get_meta("workshop_hardpoints", {})
		for key in ["native_frame", "native_frame_aux", "native_dark_merged", "native_motors_all",
				"native_battery", "native_camera", "native_antenna", "native_copper"]:
			var arr: Variant = hp.get(key, null)
			if arr is Array:
				var kept: Array = []
				for item in (arr as Array):
					if item is Object and is_instance_valid(item) and not freed_ids.has((item as Object).get_instance_id()):
						kept.append(item)
				hp[key] = kept
		for raw_m in hp.get("motors", []):
			var m := raw_m as Dictionary
			for mkey in ["orig_prop_meshes", "orig_bell_meshes"]:
				var marr: Variant = m.get(mkey, null)
				if marr is Array:
					var mkept: Array = []
					for item in (marr as Array):
						if item is Object and is_instance_valid(item) and not freed_ids.has((item as Object).get_instance_id()):
							mkept.append(item)
					m[mkey] = mkept
	return pruned_count


static func _has_non_replaced_children(node: Node) -> bool:
	for ch in node.get_children():
		if not is_instance_valid(ch):
			continue
		if ch is MeshInstance3D and (ch as MeshInstance3D).get_meta("workshop_replaced_hidden", false):
			if _has_non_replaced_children(ch):
				return true
		else:
			return true
	return false


static func _is_warhead_node(node: Node, model: Node3D, src_glb: String) -> bool:
	var cur: Node = node
	while cur != null and cur != model:
		var ln := String(cur.name).to_lower()
		if DroneCatalog.is_warhead_mesh_name(ln, src_glb):
			return true
		cur = cur.get_parent()
	return false


## Live visual camera pitch update when player drags FPV Camera Tilt slider.
static func update_camera_tilt(model: Node3D, tilt_deg: float) -> void:
	if model == null or not is_instance_valid(model):
		return
	var mod_root := model.get_node_or_null(MOD_ROOT_NAME)
	if mod_root == null:
		return
	var cam_pivot := mod_root.get_node_or_null("ModCameraTiltPivot") as Node3D
	if cam_pivot != null:
		cam_pivot.rotation_degrees.x = clampf(tilt_deg, -20.0, 60.0)


# ==============================================================================
# MODULE IMPLEMENTATIONS
# ==============================================================================
static func _clear_modular_nodes(model: Node3D, hp: Dictionary) -> void:
	preload("res://workshop/scripts/collection_fittings.gd").clear(model)
	clear_rime(model)
	var old := model.get_node_or_null(MOD_ROOT_NAME)
	if old != null:
		model.remove_child(old)
		old.queue_free()

	# Remove attached modular motor/prop rotors and restore pivot transforms & native visibility
	for raw_m in hp.get("motors", []):
		var m := raw_m as Dictionary
		var pv := m.get("pivot") as Node3D
		var pn := m.get("prop_node") as Node3D
		if pv != null and is_instance_valid(pv):
			pv.position = m.get("orig_local_pos", pv.position) as Vector3
			m["active_pos"] = m.get("orig_pos", Vector3.ZERO)
			m.seat = m.active_pos
			m.hub_offset = m.orig_prop_y
			if is_instance_valid(pn) and pn != pv:
				pn.position = m.prop_origin
			var old_mr := pv.get_node_or_null(MOD_MOTOR_ROTOR_NAME)
			if old_mr != null:
				pv.remove_child(old_mr)
				old_mr.queue_free()
			var bd := pv.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D
			if bd != null:
				if bd.has_meta("workshop_orig_scale"):
					bd.scale = bd.get_meta("workshop_orig_scale") as Vector3
				if bd.has_meta("workshop_mod_blur_styled"):
					bd.remove_meta("workshop_mod_blur_styled")
		if pn != null and is_instance_valid(pn):
			var old_pr := pn.get_node_or_null(MOD_PROP_ROTOR_NAME)
			if old_pr != null:
				pn.remove_child(old_pr)
				old_pr.queue_free()
		for bm in m.get("orig_bell_meshes", []):
			if bm is MeshInstance3D and is_instance_valid(bm):
				var bmi := bm as MeshInstance3D
				bmi.visible = true
				if bmi.has_meta("workshop_replaced_hidden"):
					bmi.remove_meta("workshop_replaced_hidden")
				if bmi.has_meta("workshop_preserve_material"):
					bmi.remove_meta("workshop_preserve_material")
		for pm in m.get("orig_prop_meshes", []):
			if pm is MeshInstance3D and is_instance_valid(pm):
				var pmi := pm as MeshInstance3D
				pmi.visible = true
				if pmi.has_meta("workshop_replaced_hidden"):
					pmi.remove_meta("workshop_replaced_hidden")
				if pmi.has_meta("workshop_preserve_material"):
					pmi.remove_meta("workshop_preserve_material")

	for key in ["native_frame", "native_frame_aux", "native_dark_merged", "native_motors_all",
			"native_battery", "native_camera", "native_antenna", "native_copper"]:
		for raw_mi in hp.get(key, []):
			if raw_mi is MeshInstance3D and is_instance_valid(raw_mi):
				var nmi := raw_mi as MeshInstance3D
				nmi.visible = true
				if nmi.has_meta("workshop_replaced_hidden"):
					nmi.remove_meta("workshop_replaced_hidden")


static func ensure_stock_mounts(model: Node3D, preset_idx: int) -> void:
	var hp := measure_hardpoints(model, preset_idx)
	if not hp.has("mounts"):
		_measure_surface_mounts(model, null, hp, false)


static func _measure_surface_mounts(model: Node3D, mod_root: Node3D, hp: Dictionary, modular: bool) -> void:
	var signature := str(hp.frame_sig)
	if hp.get("measured_frame", "") == signature:
		return
	var structure: Array = hp.native_frame + hp.native_dark_merged
	if modular:
		structure = [mod_root.get_node("ModFrame_CarbonArms"), mod_root.get_node("ModFrame_TopPlate")]
	var aligned := Transform3D(Basis(Vector3.UP, float(hp.yaw_offset)), Vector3.ZERO)
	var surface := preload("res://workshop/scripts/airframe_surface.gd").new(model, structure, aligned)
	hp.mounts = surface.mounts(hp.span, Vector3(0, hp.frame_mid_y, 0), hp.motors)
	hp.measured_frame = signature
	if model.has_meta("weapon_mount"):
		model.remove_meta("weapon_mount")


static func _apply_frame_module(mod_root: Node3D, hp: Dictionary, frame_def: PartDefScript,
		parts: Dictionary, quality_level: int) -> void:
	var motors: Array = hp.get("motors", [])
	if not hp.has("factory_dimensions"):
		hp.factory_dimensions = {}
		for key in ["belly_y", "deck_top_y", "frame_mid_y", "cam_pos", "ant_pos"]:
			hp.factory_dimensions[key] = hp[key]
	for key in hp.factory_dimensions:
		hp[key] = hp.factory_dimensions[key]
	if frame_def == null:
		return

	# Reposition quad motor pivots according to frame geometry (True-X / Deadcat / Racing / Long-Range)
	var style := frame_def.part_style
	var active_positions: Array[Vector3] = []
	for raw_m in motors:
		var m := raw_m as Dictionary
		var orig: Vector3 = m["orig_pos"]
		var target := orig
		var is_front: bool = bool(m["is_front"])
		match style:
			"deadcat":
				# Swept-back wide front arms keep props cleanly out of FPV sightlines
				if is_front:
					target = Vector3(orig.x * 1.14, orig.y, orig.z * 0.88)
				else:
					target = Vector3(orig.x * 0.94, orig.y, orig.z * 1.06)
			"racing":
				target = Vector3(orig.x * 0.94, orig.y, orig.z * 0.94)
			"long_range":
				target = Vector3(orig.x * 1.08, orig.y, orig.z * 1.14)
			"reinforced":
				target = Vector3(orig.x * 1.05, orig.y, orig.z * 1.05)
			"cinewhoop":
				target = Vector3(orig.x * 1.06, orig.y, orig.z * 1.06)
			_:
				target = orig

		var pv := m.get("pivot") as Node3D
		if pv != null and is_instance_valid(pv):
			var yaw_off := float(hp.get("yaw_offset", 0.0))
			var yaw_inv := Basis(Vector3.UP, -yaw_off) if absf(yaw_off) > 0.001 else Basis.IDENTITY
			var target_model := yaw_inv * target
			var p_node := pv.get_parent() as Node3D
			var model_node := mod_root.get_parent() as Node3D
			if p_node != null and model_node != null and p_node != model_node:
				var model_inv := model_node.global_transform.affine_inverse() if model_node.is_inside_tree() else Transform3D.IDENTITY
				var parent_rel := _rel_xf(p_node, model_node, model_inv)
				pv.position = parent_rel.affine_inverse() * target_model
			else:
				var delta_model := yaw_inv * (target - orig)
				pv.position = (m["orig_local_pos"] as Vector3) + delta_model
		m["active_pos"] = target
		active_positions.append(target)

	# Hide native frame plates/arms/ducts + old arm wires, arm LEDs & merged static motor pods
	# so nothing ever floats at the old factory arm positions when geometry changes!
	for fkey in ["native_frame", "native_frame_aux", "native_dark_merged"]:
		for raw_mi in hp.get(fkey, []):
			if raw_mi is MeshInstance3D and is_instance_valid(raw_mi):
				var hmi := raw_mi as MeshInstance3D
				hmi.visible = false
				hmi.set_meta("workshop_replaced_hidden", true)

	# Recompute safe prop radius from new motor spacing
	var safe_prop_r := _compute_safe_prop_radius(motors)
	# The stock bounds may include a payload, skids or a camera below the arms.
	var pad_y := INF
	for m in motors:
		var pos: Vector3 = m.active_pos
		pad_y = minf(pad_y, pos.y + minf(0.0, float(m.orig_prop_y) - float(m.bell_height)))
	var base_y := pad_y - float(hp.span) * 0.016
	var deck_h := clampf(float(hp.deck_top_y) - base_y, hp.span * 0.075, hp.span * 0.16)
	var f_meshes := PartMeshes.build_frame_meshes(style, active_positions, safe_prop_r, deck_h, base_y)
	hp.belly_y = base_y
	hp.deck_top_y = f_meshes.top_y
	hp.frame_mid_y = (base_y + float(hp.deck_top_y)) * 0.5
	hp.cam_pos = Vector3(0, hp.frame_mid_y, f_meshes.cam_z)
	hp.ant_pos = Vector3(0, hp.deck_top_y, -float(f_meshes.cam_z))

	var frame_custom := bool(parts.get("frame_customized", false))
	var carbon_mat_id := str(parts.get("frame_carbon_material", "carbon_matte"))
	var bot_col := PaletteScript.parse_hex(str(parts.get("frame_bottom_color", "#16191D")), Color("16191D"))
	var top_col := PaletteScript.parse_hex(str(parts.get("frame_top_color", "#16191D")), Color("16191D"))
	var so_col := PaletteScript.parse_hex(str(parts.get("frame_standoff_color", "#FFE100")), Color("FFE100"))

	var arms_mi := _spawn_mesh(mod_root, "ModFrame_CarbonArms", f_meshes["arms"] as ArrayMesh, Vector3.ZERO)
	arms_mi.material_override = _make_pbr_shader_mat(bot_col, carbon_mat_id, quality_level)
	arms_mi.set_meta("workshop_mod_base_style", {"color": PaletteScript.to_hex(bot_col), "material": carbon_mat_id})
	if frame_custom:
		arms_mi.set_meta("workshop_mod_force_base", true)

	var top_mi := _spawn_mesh(mod_root, "ModFrame_TopPlate", f_meshes["top_plate"] as ArrayMesh, Vector3.ZERO)
	top_mi.material_override = _make_pbr_shader_mat(top_col, carbon_mat_id, quality_level)
	top_mi.set_meta("workshop_mod_base_style", {"color": PaletteScript.to_hex(top_col), "material": carbon_mat_id})
	if frame_custom:
		top_mi.set_meta("workshop_mod_force_base", true)

	var hw_mi := _spawn_mesh(mod_root, "ModFrame_Standoffs", f_meshes["standoffs"] as ArrayMesh, Vector3.ZERO)
	hw_mi.material_override = _make_pbr_shader_mat(so_col, "anodized_aluminum", quality_level)
	if frame_custom:
		hw_mi.set_meta("workshop_preserve_material", true)

	if f_meshes["ducts"] != null:
		var duct_col := top_col if frame_custom else Color("25282D")
		var duct_mi := _spawn_mesh(mod_root, "ModFrame_CinewhoopDucts", f_meshes["ducts"] as ArrayMesh, Vector3.ZERO)
		duct_mi.material_override = _make_pbr_shader_mat(duct_col, "tpu_rubber", quality_level)
		duct_mi.set_meta("workshop_mod_base_style", {"color": PaletteScript.to_hex(duct_col), "material": "tpu_rubber"})
		if frame_custom:
			duct_mi.set_meta("workshop_mod_force_base", true)


static func _apply_motors_module(mod_root: Node3D, hp: Dictionary, motor_def: PartDefScript,
		parts: Dictionary, quality_level: int, tuned := false) -> void:
	var motors: Array = hp.get("motors", [])
	var motor_custom := bool(parts.get("motor_customized", false))
	if motor_def == null and not motor_custom:
		return

	var bell_col := PaletteScript.parse_hex(str(parts.get("motor_bell_color", "#C7AA72")), Color("C7AA72"))
	var bell_mat_id := str(parts.get("motor_bell_material", "anodized_aluminum"))
	var crown_col := PaletteScript.parse_hex(str(parts.get("motor_crown_color", "#16191D")), Color("16191D"))
	var nut_col := PaletteScript.parse_hex(str(parts.get("motor_nut_color", "#B9C2CA")), Color("B9C2CA"))
	var band_on := bool(parts.get("motor_band_enabled", true))
	var band_col := PaletteScript.parse_hex(str(parts.get("motor_band_color", "#FFE100")), Color("FFE100"))

	var vented: bool = parts.motor_vented_cover and hp.conventional and hp.preset_index in [0,11,12]
	if motor_def == null and not vented:
		# Keep native motor bells, just tint/finish them cleanly without touching copper windings!
		var bell_mat := _make_pbr_shader_mat(bell_col, bell_mat_id, quality_level)
		for raw_m in motors:
			var m := raw_m as Dictionary
			for bm in m.get("orig_bell_meshes", []):
				if bm is MeshInstance3D and is_instance_valid(bm):
					var bmi := bm as MeshInstance3D
					var ln := String(bmi.name).to_lower()
					if not ln.contains("vent") and not ln.contains("copper"):
						bmi.material_override = bell_mat
						bmi.set_meta("workshop_preserve_material", true)
		return

	# Replace with engineered multi-part brushless outrunners (exposed copper stator stays stationary!)
	for ckey in ["native_copper", "native_motors_all"]:
		for raw_c in hp.get(ckey, []):
			if raw_c is MeshInstance3D and is_instance_valid(raw_c):
				var hmi := raw_c as MeshInstance3D
				hmi.visible = false
				hmi.set_meta("workshop_replaced_hidden", true)

	var style := motor_def.part_style if motor_def != null else "2207_open"
	var m_meshes := TuningMeshes.motor(style) if tuned else PartMeshes.get_motor_meshes(style)
	var bell_mat := _make_pbr_shader_mat(bell_col, bell_mat_id, quality_level)
	var crown_mat := _make_pbr_shader_mat(crown_col, "anodized_aluminum", quality_level)
	var nut_mat := _make_pbr_shader_mat(nut_col, "brushed_metal", quality_level)
	var band_mat := _make_pbr_shader_mat(band_col, "anodized_aluminum", quality_level)

	if vented:
		bell_mat.set_shader_parameter("finish_id",1)
		bell_mat.set_shader_parameter("finish_zone",4)
		bell_mat.set_shader_parameter("finish_mask",TexLibScript.get_finish_mask())
		var box := (m_meshes["bell"] as ArrayMesh).get_aabb()
		bell_mat.set_shader_parameter("part_center",box.get_center())
		bell_mat.set_shader_parameter("part_extent",box.size*0.5)
	var stator_group := Node3D.new()
	stator_group.name = "ModMotorStators"
	mod_root.add_child(stator_group)

	for raw_m in motors:
		var m := raw_m as Dictionary
		var pv := m.get("pivot") as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		for bm in m.get("orig_bell_meshes", []):
			if bm is MeshInstance3D and is_instance_valid(bm):
				var hbm := bm as MeshInstance3D
				hbm.visible = false
				hbm.set_meta("workshop_replaced_hidden", true)

		var bell_d := float(m["bell_radius"]) * 2.0
		var bell_s := Vector3(bell_d, clampf(float(m["bell_height"]) / 0.72, bell_d * 0.80, bell_d * 1.25), bell_d)
		var axis: Vector3 = m.axis
		var crown_height := (m_meshes["crown"] as ArrayMesh).get_aabb().end.y
		var prop_plane := crown_height + 0.07
		var hub_y := float(m.orig_prop_y)
		var sib_span := float(m.get("motor_span_y", 0.0))
		if hub_y > 0.001:
			bell_s.y = hub_y / prop_plane
		elif sib_span > 0.004:
			bell_s.y = clampf(sib_span / prop_plane, bell_d * 0.45, bell_d * 1.45)
		var mount_offset := hub_y - bell_s.y * prop_plane
		var mpos: Vector3 = m.active_pos + axis * mount_offset
		if hp.frame_sig != "frame_stock":
			mpos.y = float(hp.belly_y) + float(hp.span) * 0.014
			mount_offset = mpos.y - (m.active_pos as Vector3).y
			m.hub_offset = mount_offset + bell_s.y * prop_plane
			var pn := m.prop_node as Node3D
			if pn != pv:
				pn.position = Vector3.UP * float(m.hub_offset)
		m.seat = mpos
		var corner: String = str(m["corner"])

		# Stationary base + gleaming exposed copper stator windings (NEVER painted!)
		var st_holder := Node3D.new()
		st_holder.name = "Stator_%s_%d" % [corner, stator_group.get_child_count()]
		st_holder.position = mpos
		st_holder.basis = Basis(Quaternion(Vector3.UP, axis)) * Basis.from_scale(bell_s)
		stator_group.add_child(st_holder)

		var sb_mi := _spawn_mesh(st_holder, "MotorBase_tech_" + corner, m_meshes["stator"] as ArrayMesh, Vector3.ZERO)
		sb_mi.material_override = _get_steel_mat()
		sb_mi.set_meta("workshop_protected_zone", "protected_tech")
		var cop_mi := _spawn_mesh(st_holder, "MotorWindings_copper_" + corner, m_meshes["copper"] as ArrayMesh, Vector3.ZERO)
		sb_mi.set_meta("workshop_shaft", pv)
		cop_mi.set_meta("workshop_shaft", pv)
		cop_mi.material_override = _get_copper_mat()
		cop_mi.set_meta("workshop_protected_zone", "protected_copper")

		# Rotating outrunner bell + crown + accent band + prop locknut attached directly to pivot!
		var rotor := Node3D.new()
		rotor.name = MOD_MOTOR_ROTOR_NAME
		var local_axis: Vector3 = m.spin_axis
		rotor.position = local_axis * mount_offset
		rotor.basis = Basis(Quaternion(Vector3.UP, local_axis)) * Basis.from_scale(bell_s)
		pv.add_child(rotor)

		var b_mi := _spawn_mesh(rotor, "motor_" + corner + "_bell", m_meshes["bell"] as ArrayMesh, Vector3.ZERO)
		b_mi.material_override = bell_mat
		b_mi.set_meta("workshop_preserve_material", true)
		var c_mi := _spawn_mesh(rotor, "motor_" + corner + "_crown", m_meshes["crown"] as ArrayMesh, Vector3.ZERO)
		c_mi.material_override = crown_mat
		c_mi.set_meta("workshop_preserve_material", true)
		var n_mi := _spawn_mesh(rotor, "motor_" + corner + "_nut", m_meshes["nut"] as ArrayMesh, Vector3.ZERO)
		n_mi.material_override = nut_mat
		n_mi.set_meta("workshop_preserve_material", true)
		if band_on:
			var r_mi := _spawn_mesh(rotor, "motor_" + corner + "_band", m_meshes["band"] as ArrayMesh, Vector3.ZERO)
			r_mi.material_override = band_mat
			r_mi.set_meta("workshop_preserve_material", true)


static func _apply_propellers_module(model: Node3D, hp: Dictionary, prop_def: PartDefScript,
		parts: Dictionary, quality_level: int) -> void:
	var motors: Array = hp.get("motors", [])
	var prop_custom := bool(parts.get("prop_customized", false))
	var safe_prop_r := _compute_safe_prop_radius(motors)

	var pmat_key := str(parts.get("prop_material", "solid_plastic"))
	var pmat_meta := PartDefScript.get_prop_material_meta(pmat_key)
	var color_mode := str(parts.get("prop_color_mode", "all"))
	var opacity := clampf(float(parts.get("prop_opacity", pmat_meta.get("opacity", 0.50))), 0.22, 0.92)
	var hub_col := PaletteScript.parse_hex(str(parts.get("prop_hub_color", "#16191D")), Color("16191D"))
	var tip_col := PaletteScript.parse_hex(str(parts.get("prop_tip_color", "#F5F7F8")), Color("F5F7F8"))

	var blades_cnt := prop_def.blade_count if (prop_def != null and prop_def.blade_count >= 2) else 0

	for raw_m in motors:
		var m := raw_m as Dictionary
		var pv := m.get("pivot") as Node3D
		var pn := m.get("prop_node") as Node3D
		if pv == null or not is_instance_valid(pv) or pn == null or not is_instance_valid(pn):
			continue
		var corner: String = str(m["corner"])
		var is_front: bool = bool(m["is_front"])
		var spin_dir: float = float(m.get("spin_dir", 1.0))

		var blade_col := _resolve_prop_corner_color(parts, corner, is_front)
		var eff_tip_col := tip_col
		if bool(pmat_meta.get("is_gradient", false)):
			eff_tip_col = tip_col
		if pmat_meta.has("darken_tint"):
			blade_col = blade_col.darkened(float(pmat_meta["darken_tint"]))

		# Update FpvPropBlurDisk cleanly to match new blade count, diameter & colors
		var orig_r := maxf(float(m["prop_radius"]), 0.015)
		var target_r := minf(orig_r, safe_prop_r)
		var blur_disk := pv.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D
		if blur_disk != null:
			if not blur_disk.has_meta("workshop_orig_scale"):
				blur_disk.set_meta("workshop_orig_scale", blur_disk.scale)
			if not blur_disk.has_meta("factory_center"):
				blur_disk.set_meta("factory_center", blur_disk.position)
			blur_disk.position = blur_disk.get_meta("factory_center")
			if hp.frame_sig != "frame_stock":
				blur_disk.position = (m.spin_axis as Vector3) * float(m.hub_offset)
			var base_bs := blur_disk.get_meta("workshop_orig_scale") as Vector3
			var r_ratio := clampf(target_r / orig_r, 0.55, 1.0)
			blur_disk.scale = Vector3(base_bs.x * r_ratio, base_bs.y, base_bs.z * r_ratio)
			if blur_disk.material_override is ShaderMaterial:
				var bsm := blur_disk.material_override as ShaderMaterial
				if blades_cnt >= 2:
					bsm.set_shader_parameter("blade_count", float(blades_cnt))
				if prop_custom or prop_def != null:
					bsm.set_shader_parameter("prop_color", blade_col)
					bsm.set_shader_parameter("tip_color", eff_tip_col)
					blur_disk.set_meta("workshop_mod_blur_styled", true)
				elif blur_disk.has_meta("workshop_mod_blur_styled"):
					blur_disk.remove_meta("workshop_mod_blur_styled")

		if prop_def == null:
			# Stock geometry — apply modular prop color/material if customized in Propellers tab
			if prop_custom:
				for pm in m.get("orig_prop_meshes", []):
					if pm is MeshInstance3D and is_instance_valid(pm):
						var pmi := pm as MeshInstance3D
						var ln := String(pmi.name).to_lower()
						var pmat := _make_prop_shader_mat(eff_tip_col if ln.contains("tip") else blade_col, pmat_meta, opacity, quality_level)
						var pb := pmi.get_aabb()
						pmat.set_shader_parameter("part_center", pb.get_center())
						pmat.set_shader_parameter("part_extent", (pb.size * 0.5).max(Vector3.ONE * 0.000001))
						pmi.material_override = pmat
						pmi.set_meta("workshop_preserve_material", true)
						pmi.set_meta("workshop_mat_unique", true)
			continue

		# Swap to engineered 2/3/4/5-blade lofted airfoil meshes with authentic CW/CCW mirror!
		for pm in m.get("orig_prop_meshes", []):
			if pm is MeshInstance3D and is_instance_valid(pm):
				var hpm := pm as MeshInstance3D
				hpm.visible = false
				hpm.set_meta("workshop_replaced_hidden", true)

		var diam := target_r * 2.0
		# Cancel the imported prop holder transform, retaining the shaft's own spin.
		var rotor := Node3D.new()
		rotor.name = MOD_PROP_ROTOR_NAME
		var axis: Vector3 = m.spin_axis
		var p_meshes := PartMeshes.get_propeller_meshes(blades_cnt,spin_dir < 0.0)
		var spin_basis := Basis(Quaternion(Vector3.UP, axis))
		var in_shaft := Transform3D(spin_basis * Basis.from_scale(Vector3.ONE * diam),
				axis * float(m.hub_offset))
		rotor.transform = in_shaft if pn == pv else pn.transform.affine_inverse() * in_shaft
		pn.add_child(rotor)

		var hub_mi := _spawn_mesh(rotor, "propeller_" + corner + "_hub", p_meshes["hub"] as ArrayMesh, Vector3.ZERO)
		hub_mi.material_override = _make_pbr_shader_mat(hub_col, "abs_plastic", quality_level)
		hub_mi.set_meta("workshop_preserve_material", true)

		var blades_mi := _spawn_mesh(rotor, "propeller_" + corner + "_blades", p_meshes["blades"] as ArrayMesh, Vector3.ZERO)
		var blades_mat := _make_prop_shader_mat(blade_col, pmat_meta, opacity, quality_level)
		var b_box := blades_mi.get_aabb()
		blades_mat.set_shader_parameter("part_center", b_box.get_center())
		blades_mat.set_shader_parameter("part_extent", (b_box.size * 0.5).max(Vector3.ONE * 0.000001))
		blades_mi.material_override = blades_mat
		blades_mi.set_meta("workshop_preserve_material", true)

		var tips_mi := _spawn_mesh(rotor, "propeller_" + corner + "_tips", p_meshes["tips"] as ArrayMesh, Vector3.ZERO)
		var tips_mat := _make_prop_shader_mat(eff_tip_col, pmat_meta, opacity, quality_level)
		var t_box := tips_mi.get_aabb()
		tips_mat.set_shader_parameter("part_center", t_box.get_center())
		tips_mat.set_shader_parameter("part_extent", (t_box.size * 0.5).max(Vector3.ONE * 0.000001))
		tips_mat.set_shader_parameter("secondary_color", blade_col)
		tips_mi.material_override = tips_mat
		tips_mi.set_meta("workshop_preserve_material", true)


static func _resolve_prop_corner_color(parts: Dictionary, corner: String, is_front: bool) -> Color:
	var mode := str(parts.get("prop_color_mode", "all"))
	if mode == "individual":
		var cc: Dictionary = parts.get("prop_corner_colors", {})
		return PaletteScript.parse_hex(str(cc.get(corner, "#FFE100")), Color("FFE100"))
	if mode == "front_rear":
		var hx := str(parts.get("prop_front_color" if is_front else "prop_rear_color", "#FFE100"))
		return PaletteScript.parse_hex(hx, Color("FFE100"))
	return PaletteScript.parse_hex(str(parts.get("prop_all_color", "#FFE100")), Color("FFE100"))


static func _apply_battery_module(mod_root: Node3D, hp: Dictionary, batt_def: PartDefScript,
		parts: Dictionary, quality_level: int, tier: String = "") -> void:
	var batt_custom := bool(parts.get("batt_customized", false))
	var tuned := tier != "" and tier != "stock"
	if batt_def == null and not batt_custom and not tuned:
		return

	var base_sz: Vector3 = hp.get("batt_size", Vector3(0.042, 0.034, 0.082))
	var base_ctr: Vector3 = hp.get("batt_center", Vector3(0.0, 0.043, 0.005))
	var deck_y: float = float(hp.get("deck_top_y", 0.025))
	var pack_sz := base_sz

	var title_line := "VOLT PRO"
	var spec_line := "6S 1300mAh"
	if batt_def != null:
		match batt_def.part_style:
			"4s_1300":
				pack_sz = Vector3(base_sz.x * 0.90, base_sz.y * 0.80, base_sz.z * 0.88)
				title_line = "FREESTYLE 4S"
				spec_line = "4S 1300mAh 120C"
			"6s_1300":
				pack_sz = Vector3(base_sz.x * 1.02, base_sz.y * 1.04, base_sz.z * 1.02)
				title_line = "ACRO PRO 6S"
				spec_line = "6S 1300mAh 130C"
			"6s_4500":
				pack_sz = Vector3(base_sz.x * 1.18, base_sz.y * 1.24, base_sz.z * 1.32)
				title_line = "ENDURANCE 6S"
				spec_line = "6S 4500mAh Li-Ion"
	else:
		var p := DroneCatalog.preset(int(hp.get("preset_index", 11)))
		var mah := int(p.get("battery_mah", 1500))
		var cells := 4 if float(p.get("prop_d", 5.0)) <= 3.5 else 6
		title_line = "FPV PACK"
		spec_line = "%dS %dmAh" % [cells, mah]

	match tier:
		"lipo_4s_1500":
			pack_sz = base_sz * Vector3(.94,.82,.92)
			title_line = "AGILE 4S"
			spec_line = "4S 1500mAh LiPo"
		"lipo_6s_1300":
			pack_sz = base_sz * Vector3(1.02,1.04,1.02)
			title_line = "RACE 6S"
			spec_line = "6S 1300mAh 130C"
		"lipo_6s_2200":
			pack_sz = base_sz * Vector3(1.08, 1.16, 1.15)
			title_line = "FREESTYLE+"
			spec_line = "6S 2200mAh LiPo"
		"liion_6s2p_8400":
			pack_sz = base_sz * Vector3(1.3,1.25,1.32)
			title_line = "ENDURANCE"
			spec_line = "6S2P 8400mAh Li-Ion"

	# Hide native battery & straps to prevent z-fighting
	for raw_mi in hp.get("native_battery", []):
		if raw_mi is MeshInstance3D and is_instance_valid(raw_mi):
			var hmi := raw_mi as MeshInstance3D
			hmi.visible = false
			hmi.set_meta("workshop_replaced_hidden", true)

	var b_meshes := TuningMeshes.battery(pack_sz, tier) if tuned else PartMeshes.build_battery_meshes(pack_sz)
	var holder := Node3D.new()
	holder.name = "ModBatteryAssembly"
	# Seat bottom of pack cleanly on top of deck_top_y (zero floating!)
	holder.position = Vector3(base_ctr.x, deck_y + 0.001, base_ctr.z)
	mod_root.add_child(holder)

	var wrap_col := PaletteScript.parse_hex(str(parts.get("batt_wrap_color", "#16191D")), Color("16191D"))
	var wrap_mat_id := "gloss_paint" if bool(parts.get("batt_wrap_gloss", false)) else "matte_paint"
	var strap_col := PaletteScript.parse_hex(str(parts.get("batt_strap_color", "#16191D")), Color("16191D"))
	var cap_col := PaletteScript.parse_hex(str(parts.get("batt_cap_color", "#25282D")), Color("25282D"))

	var pack_mi := _spawn_mesh(holder, "ModBattery_Pack", b_meshes["pack"] as ArrayMesh, Vector3.ZERO)
	pack_mi.material_override = _make_pbr_shader_mat(wrap_col, wrap_mat_id, quality_level)
	pack_mi.set_meta("workshop_mod_base_style", {"color": PaletteScript.to_hex(wrap_col), "material": wrap_mat_id})
	if batt_custom:
		pack_mi.set_meta("workshop_mod_force_base", true)

	var lbl_style := str(parts.get("batt_label_style", "volt_pro"))
	if lbl_style != "clean_wrap":
		var lbl_tex := PartMeshes.get_battery_label_texture(
			lbl_style, title_line, spec_line,
			str(parts.get("batt_serial", "FS-6S-01")),
			str(parts.get("batt_stripe_color", "#FFE100"))
		)
		var lbl_mat := StandardMaterial3D.new()
		lbl_mat.albedo_texture = lbl_tex
		lbl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lbl_mat.roughness = 0.22 if bool(parts.get("batt_wrap_gloss", false)) else 0.52
		lbl_mat.metallic = 0.05
		var lbl_mi := _spawn_mesh(holder, "ModBattery_Label", b_meshes["label"] as ArrayMesh, Vector3.ZERO)
		lbl_mi.material_override = lbl_mat
		lbl_mi.set_meta("workshop_preserve_material", true)

	var caps_mi := _spawn_mesh(holder, "ModBattery_Caps", b_meshes["caps"] as ArrayMesh, Vector3.ZERO)
	caps_mi.material_override = _make_pbr_shader_mat(cap_col, "tpu_rubber", quality_level)
	caps_mi.set_meta("workshop_preserve_material", true)

	var strap_mi := _spawn_mesh(holder, "ModBattery_Strap", b_meshes["strap"] as ArrayMesh, Vector3.ZERO)
	strap_mi.material_override = _make_pbr_shader_mat(strap_col, "fabric", quality_level)
	strap_mi.set_meta("workshop_preserve_material", true)

	var stext := str(parts.get("batt_strap_text", "")).strip_edges()
	if not stext.is_empty():
		var st_tex := PartMeshes.get_strap_or_plate_texture(stext, str(parts.get("batt_stripe_color", "#FFE100")), "", true)
		var st_mat := StandardMaterial3D.new()
		st_mat.albedo_texture = st_tex
		st_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		st_mat.roughness = 0.78
		var st_mi := _spawn_mesh(holder, "ModBattery_StrapText", b_meshes["strap_text"] as ArrayMesh, Vector3.ZERO)
		st_mi.material_override = st_mat
		st_mi.set_meta("workshop_preserve_material", true)

	var buck_mi := _spawn_mesh(holder, "ModBattery_Buckle", b_meshes["buckle"] as ArrayMesh, Vector3.ZERO)
	buck_mi.material_override = _make_pbr_shader_mat(Color("B9C2CA"), "brushed_metal", quality_level)
	buck_mi.set_meta("workshop_preserve_material", true)

	var xt_mi := _spawn_mesh(holder, "ModBattery_xt60", b_meshes["xt60"] as ArrayMesh, Vector3.ZERO)
	xt_mi.material_override = _get_xt60_mat()
	xt_mi.set_meta("workshop_protected_zone", "protected_tech")
	if tuned:
		for key in ["positive", "negative"]:
			var lead := _spawn_mesh(holder, "ModBattery_" + key, b_meshes[key], Vector3.ZERO)
			lead.material_override = _make_pbr_shader_mat(Color("C52D23") if key == "positive" else Color("1B2025"), "tpu_rubber", quality_level)
			lead.set_meta("workshop_preserve_material", true)


static func _apply_camera_module(mod_root: Node3D, hp: Dictionary, preset_idx: int,
		cam_def: PartDefScript, parts: Dictionary, quality_level: int,
		force_frame_cam: bool = false) -> void:
	var cam_custom := bool(parts.get("cam_customized", false))
	if cam_def == null and not cam_custom and not force_frame_cam:
		return

	# Hide native lens/dedicated camera meshes when installing modular camera
	for raw_mi in hp.get("native_camera", []):
		if raw_mi is MeshInstance3D and is_instance_valid(raw_mi):
			var hmi := raw_mi as MeshInstance3D
			hmi.visible = false
			hmi.set_meta("workshop_replaced_hidden", true)

	var style := cam_def.part_style if cam_def != null else "micro_19mm"
	var c_meshes := PartMeshes.get_camera_meshes(style)
	var span := maxf(float(hp.get("span", 0.22)), 0.12)
	var cam_scale := clampf(span / 0.31, 0.52, 1.55)

	var base_cam_p := hp.get("cam_pos", Vector3(0.0, 0.032, -0.068)) as Vector3
	var cam_pivot := Node3D.new()
	cam_pivot.name = "ModCameraTiltPivot"
	# Seat camera neatly between front carbon camera plates (never jutting awkwardly past nose)
	cam_pivot.position = Vector3(base_cam_p.x, clampf(base_cam_p.y, float(hp.get("frame_mid_y", 0.014)), float(hp.get("deck_top_y", 0.030))), base_cam_p.z + span * 0.025)
	cam_pivot.scale = Vector3.ONE * cam_scale
	cam_pivot.rotation_degrees.x = float(GameSettings.get_camera_tilt(preset_idx))
	mod_root.add_child(cam_pivot)

	var body_col := PaletteScript.parse_hex(str(parts.get("cam_housing_color", "#25282D")), Color("25282D"))
	var bezel_col := PaletteScript.parse_hex(str(parts.get("cam_bezel_color", "#FFE100")), Color("FFE100"))
	var guard_on := bool(parts.get("cam_guard_enabled", true))
	var guard_col := PaletteScript.parse_hex(str(parts.get("cam_guard_color", "#16191D")), Color("16191D"))

	var b_mi := _spawn_mesh(cam_pivot, "ModCam_Body", c_meshes["body"] as ArrayMesh, Vector3.ZERO)
	b_mi.material_override = _make_pbr_shader_mat(body_col, "abs_plastic", quality_level)
	b_mi.set_meta("workshop_preserve_material", true)

	var r_mi := _spawn_mesh(cam_pivot, "ModCam_BezelRing", c_meshes["bezel"] as ArrayMesh, Vector3.ZERO)
	r_mi.material_override = _make_pbr_shader_mat(bezel_col, "anodized_aluminum", quality_level)
	r_mi.set_meta("workshop_preserve_material", true)

	if guard_on:
		var g_mi := _spawn_mesh(cam_pivot, "ModCam_Guard", c_meshes["guard"] as ArrayMesh, Vector3.ZERO)
		g_mi.material_override = _make_pbr_shader_mat(guard_col, "tpu_rubber", quality_level)
		g_mi.set_meta("workshop_preserve_material", true)

	# Optical glass lens — ALWAYS protected dark optical shader, NEVER painted!
	var l_mi := _spawn_mesh(cam_pivot, "ModCam_lens", c_meshes["lens"] as ArrayMesh, Vector3.ZERO)
	l_mi.material_override = _make_lens_mat_for_mesh(l_mi)
	l_mi.set_meta("workshop_protected_zone", "protected_lens")


## The Freestyle GLBs batch the stock buckles and radome rings with chassis
## hardware, and the receiver crossbar with the video masts. Swap only the
## index buffers for these two meshes. Never edit the shared imported resource.
static func _sync_freestyle_trim(model: Node3D, hp: Dictionary, video: bool, pack: bool) -> void:
	if not video and not pack and not hp.has("trim_nodes"):
		return
	if not hp.has("trim_nodes"):
		hp.trim_nodes = []
		for node in model.find_children("Uman_Freestyle_*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			var mast := str(mi.name).ends_with("_antenna_mast")
			if not mast and not str(mi.name).ends_with("_metal"):
				continue
			if mi.mesh != null and mi.mesh.get_surface_count() == 1:
				hp.trim_nodes.append({"node": mi, "mast": mast, "variants": {0: mi.mesh}})
	for part in hp.trim_nodes:
		var mi := part.node as MeshInstance3D
		var key := int(video) + (2 if pack and not part.mast else 0)
		if not part.variants.has(key):
			var source := part.variants[0] as Mesh
			var arrays := source.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			var xf := _rel_xf(mi, model, Transform3D.IDENTITY)
			var top: float = hp.batt_center.y + hp.batt_size.y * .5
			for i in range(0, indices.size(), 3):
				var p := xf * ((verts[indices[i]] + verts[indices[i+1]] + verts[indices[i+2]]) / 3.0)
				if part.mast:
					# Retain the low receiver bar and the GPS base on the 7-inch frame.
					if p.y > hp.frame_mid_y * .85 and not (hp.preset_index == 12 and p.z < hp.rear_z * .79):
						continue
				elif video and p.y > top and p.z > hp.batt_size.z * .55:
					continue
				elif pack and p.y > hp.deck_top_y + .001 and p.y < top and absf(p.z - hp.batt_center.z) < hp.batt_size.z * .45:
					continue
				keep.append(indices[i])
				keep.append(indices[i+1])
				keep.append(indices[i+2])
			if keep.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = keep
			var trim := ArrayMesh.new()
			trim.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			trim.surface_set_material(0, source.surface_get_material(0))
			part.variants[key] = trim
		mi.mesh = part.variants[key]
		if part.mast and video:
			mi.visible = true
			mi.remove_meta("workshop_replaced_hidden")


static func _apply_link_module(mod_root: Node3D, hp: Dictionary, link: String) -> void:
	var thermal := link == "thermal_flir"
	for mi in hp.native_camera if thermal else hp.native_antenna:
		if is_instance_valid(mi):
			mi.visible = false
			mi.set_meta("workshop_replaced_hidden", true)
	var holder := Node3D.new()
	var scale_factor := clampf(float(hp.span) / .302, .6, 1.8)
	if thermal:
		holder.name = "ModCameraTiltPivot"
		holder.position = hp.cam_pos
		holder.position.y = float(hp.frame_mid_y)
		holder.rotation_degrees.x = GameSettings.get_camera_tilt(int(hp.preset_index))
	else:
		holder.name = "ModFiberSpool" if link == "fiber_spool" else "ModAntennaAssembly"
		holder.position = hp.ant_pos
		holder.position.y = hp.frame_mid_y
		if link == "fiber_spool":
			holder.position.z += .006 * scale_factor
	holder.scale = Vector3.ONE * scale_factor * .001
	mod_root.add_child(holder)
	var meshes := TuningMeshes.link(link)
	var colors := {"graphite":"222B36", "alloy":"8593A5", "fiber":"D49239", "brass":"E2A858",
			"accent":"54DECF" if link == "digital_o3" else "FF702C", "glass":"272039"}
	for key in meshes:
		var mi := _spawn_mesh(holder, ("ModCam_" if thermal else "ModAnt_") + key, meshes[key], Vector3.ZERO)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(colors[key])
		mat.metallic = .8 if key in ["alloy", "brass"] else .38
		mat.roughness = .44 if key == "graphite" else .26
		mi.material_override = _make_lens_mat_for_mesh(mi) if key == "glass" else mat
		mi.set_meta("workshop_protected_zone", "protected_lens" if key == "glass" else ("camera_housing" if thermal else "antenna"))
		mi.set_meta("workshop_preserve_material", true)


static func _apply_antenna_module(mod_root: Node3D, hp: Dictionary, ant_def: PartDefScript,
		parts: Dictionary, quality_level: int) -> void:
	var ant_custom := bool(parts.get("ant_customized", false))
	if ant_def == null and not ant_custom:
		return

	for raw_mi in hp.get("native_antenna", []):
		if raw_mi is MeshInstance3D and is_instance_valid(raw_mi):
			var hmi := raw_mi as MeshInstance3D
			hmi.visible = false
			hmi.set_meta("workshop_replaced_hidden", true)

	var style := ant_def.part_style if ant_def != null else "lollipop"
	var a_meshes := PartMeshes.get_antenna_meshes(style)
	var span := maxf(float(hp.get("span", 0.22)), 0.12)
	var ant_scale := clampf(span / 0.22, 0.72, 2.4)

	var holder := Node3D.new()
	holder.name = "ModAntennaAssembly"
	holder.position = hp.get("ant_pos", Vector3(0.0, 0.025, 0.055)) as Vector3
	holder.scale = Vector3.ONE * ant_scale
	mod_root.add_child(holder)

	var ant_col := PaletteScript.parse_hex(str(parts.get("ant_color", "#16191D")), Color("16191D"))
	var cap_col := PaletteScript.parse_hex(str(parts.get("ant_cap_color", "#FFE100")), Color("FFE100"))
	var m_mat := str(parts.get("ant_mount_material", "tpu_rubber"))
	var band_col := PaletteScript.parse_hex(str(parts.get("ant_band_color", "#F5F7F8")), Color("F5F7F8"))

	var mt_mi := _spawn_mesh(holder, "ModAnt_Mount", a_meshes["mount"] as ArrayMesh, Vector3.ZERO)
	mt_mi.material_override = _make_pbr_shader_mat(ant_col, m_mat, quality_level)
	mt_mi.set_meta("workshop_preserve_material", true)
	var ms_mi := _spawn_mesh(holder, "ModAnt_Mast", a_meshes["mast"] as ArrayMesh, Vector3.ZERO)
	ms_mi.material_override = _make_pbr_shader_mat(ant_col, "abs_plastic", quality_level)
	ms_mi.set_meta("workshop_preserve_material", true)
	var cp_mi := _spawn_mesh(holder, "ModAnt_Cap", a_meshes["cap"] as ArrayMesh, Vector3.ZERO)
	cp_mi.material_override = _make_pbr_shader_mat(cap_col, "satin_paint", quality_level)
	cp_mi.set_meta("workshop_preserve_material", true)
	var bd_mi := _spawn_mesh(holder, "ModAnt_Band", a_meshes["band"] as ArrayMesh, Vector3.ZERO)
	bd_mi.material_override = _make_pbr_shader_mat(band_col, "gloss_paint", quality_level)
	bd_mi.set_meta("workshop_preserve_material", true)


static func _apply_accessories_module(mod_root: Node3D, hp: Dictionary,
		parts: Dictionary, quality_level: int) -> void:
	var accs: Array = parts.get("accessories", [])
	if accs.is_empty():
		return

	var acc_col := PaletteScript.parse_hex(str(parts.get("acc_color", "#FFE100")), Color("FFE100"))
	var acc_mat_id := str(parts.get("acc_material", "tpu_rubber"))
	var acc_mat := _make_pbr_shader_mat(acc_col, acc_mat_id, quality_level)

	var motors: Array = hp.get("motors", [])
	var motor_positions: Array[Vector3] = []
	var avg_bell_r := 0.014
	for raw_m in motors:
		var m := raw_m as Dictionary
		motor_positions.append(m.seat as Vector3)
		avg_bell_r = maxf(avg_bell_r, float(m.get("bell_radius", 0.014)))

	var safe_prop_r := _compute_safe_prop_radius(motors)
	var span := maxf(float(hp.get("span", 0.22)), 0.12)

	for raw_aid in accs:
		var aid := str(raw_aid)
		var mounts: Dictionary = hp.mounts
		match aid:
			"acc_prop_guards":
				if not motor_positions.is_empty():
					var pg_mi := _spawn_mesh(mod_root, "ModAcc_PropGuards",
							PartMeshes.build_prop_guards_mesh(motor_positions, safe_prop_r), Vector3.ZERO)
					pg_mi.material_override = acc_mat
					pg_mi.set_meta("workshop_preserve_material", true)
			"acc_tpu_bumpers":
				if not mounts.has("front"):
					continue
				var b_mi := _spawn_mesh(mod_root, "ModAcc_TPUBumpers",
						PartMeshes.build_tpu_bumpers_mesh(mounts.front.z, mounts.rear.z, mounts.front.y - span * 0.019, span), Vector3.ZERO)
				b_mi.material_override = acc_mat
				b_mi.set_meta("workshop_preserve_material", true)
			"acc_arm_guards":
				if not motor_positions.is_empty():
					var ag_mi := _spawn_mesh(mod_root, "ModAcc_ArmGuards",
							PartMeshes.build_arm_guards_mesh(motor_positions, avg_bell_r), Vector3.ZERO)
					ag_mi.material_override = acc_mat
					ag_mi.set_meta("workshop_preserve_material", true)
			"acc_landing_gear":
				if not motor_positions.is_empty():
					var lg_mi := _spawn_mesh(mod_root, "ModAcc_LandingGear",
							PartMeshes.build_landing_gear_mesh(motor_positions, span), Vector3.ZERO)
					lg_mi.material_override = _make_pbr_shader_mat(acc_col, "tpu_rubber", quality_level)
					lg_mi.set_meta("workshop_preserve_material", true)
			"acc_action_cam":
				var ac_meshes := PartMeshes.get_action_cam_meshes()
				var holder := Node3D.new()
				holder.name = "ModAcc_ActionCam"
				var s_ac := clampf(span / 0.30, 0.52, 1.45)
				if not (mounts.action as Vector3).is_finite():
					holder.free()
					continue
				holder.position = mounts.action
				holder.scale = Vector3.ONE * s_ac
				mod_root.add_child(holder)
				var mt := _spawn_mesh(holder, "ModAcc_ActionCam_TPU", ac_meshes["mount"] as ArrayMesh, Vector3.ZERO)
				mt.material_override = acc_mat
				mt.set_meta("workshop_preserve_material", true)
				var bd := _spawn_mesh(holder, "ModAcc_ActionCam_Body", ac_meshes["body"] as ArrayMesh, Vector3.ZERO)
				bd.material_override = _make_pbr_shader_mat(Color("1E2228"), "abs_plastic", quality_level)
				bd.set_meta("workshop_preserve_material", true)
				var ln := _spawn_mesh(holder, "ModAcc_ActionCam_lens", ac_meshes["lens"] as ArrayMesh, Vector3.ZERO)
				ln.material_override = _make_lens_mat_for_mesh(ln)
				ln.set_meta("workshop_protected_zone", "protected_lens")
			"acc_aero_fin":
				var fin_pos: Vector3 = mounts.fin
				if not fin_pos.is_finite():
					continue
				var fin_mi := _spawn_mesh(mod_root, "ModAcc_AeroFin", PartMeshes.build_aero_fin_mesh(span), fin_pos)
				fin_mi.material_override = acc_mat
				fin_mi.set_meta("workshop_preserve_material", true)
			"acc_cable_clips":
				if motors.any(func(m: Dictionary) -> bool: return (m[0.46] as Vector3).is_finite() or (m[0.68] as Vector3).is_finite()):
					var cc_mi := _spawn_mesh(mod_root, "ModAcc_CableClips",
							PartMeshes.build_cable_clips_mesh(motors, span), Vector3.ZERO)
					cc_mi.material_override = acc_mat
					cc_mi.set_meta("workshop_preserve_material", true)
			"acc_nameplate":
				if not (mounts.plate as Vector3).is_finite():
					continue
				var np_meshes := PartMeshes.build_nameplate_meshes(span)
				var np_holder := Node3D.new()
				np_holder.name = "ModAcc_Nameplate"
				np_holder.position = mounts.plate
				mod_root.add_child(np_holder)
				var np_b := _spawn_mesh(np_holder, "ModAcc_Nameplate_Base", np_meshes["base"] as ArrayMesh, Vector3.ZERO)
				np_b.material_override = _make_pbr_shader_mat(Color("16191D"), "anodized_aluminum", quality_level)
				np_b.set_meta("workshop_preserve_material", true)
				var np_tex := PartMeshes.get_strap_or_plate_texture(
					str(parts.get("nameplate_text", "ACRO-01")),
					PaletteScript.to_hex(acc_col), "#16191D", false
				)
				var np_mat := StandardMaterial3D.new()
				np_mat.albedo_texture = np_tex
				np_mat.roughness = 0.28
				np_mat.metallic = 0.65
				var np_f := _spawn_mesh(np_holder, "ModAcc_Nameplate_Face", np_meshes["face"] as ArrayMesh, Vector3.ZERO)
				np_f.material_override = np_mat
				np_f.set_meta("workshop_preserve_material", true)


# ==============================================================================
# HELPERS (PBR Material Builders + Clearance Math)
# ==============================================================================
static func _compute_safe_prop_radius(motors: Array) -> float:
	if motors.size() < 2:
		return float((motors[0] as Dictionary).get("prop_radius", 0.055)) if motors.size() == 1 else 0.055
	var min_d := INF
	var max_orig_r := 0.025
	for i in range(motors.size()):
		var mi := motors[i] as Dictionary
		max_orig_r = maxf(max_orig_r, float(mi.get("prop_radius", 0.055)))
		var pi: Vector3 = mi.get("active_pos", mi["orig_pos"])
		for j in range(i + 1, motors.size()):
			var mj := motors[j] as Dictionary
			var pj: Vector3 = mj.get("active_pos", mj["orig_pos"])
			var d := Vector2(pi.x - pj.x, pi.z - pj.z).length()
			if d > 0.01:
				min_d = minf(min_d, d)
	# Strictly prevent adjacent propeller blade overlap!
	return minf(max_orig_r, min_d * 0.465)


static func _spawn_mesh(parent: Node3D, node_name: String, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("workshop_is_modular", true)
	parent.add_child(mi)
	return mi


static func _make_pbr_shader_mat(color: Color, mat_id: String, quality_level: int,
		two_sided: bool = false) -> ShaderMaterial:
	var def := MaterialDefScript.get_definition(MaterialDefScript.normalize_id(mat_id)) as MaterialDefScript
	var smat := ShaderMaterial.new()
	smat.shader = OPAQUE_2SIDED_SHADER if two_sided else OPAQUE_SHADER
	var maps := TexLibScript.get_detail_maps(def.detail_kind, quality_level)
	smat.set_shader_parameter("quality_tier", clampi(quality_level, 0, 2))
	smat.set_shader_parameter("use_factory_albedo", 0.0)
	smat.set_shader_parameter("base_color", color)
	smat.set_shader_parameter("secondary_color", Color.WHITE)
	smat.set_shader_parameter("metallic_val", def.metallic)
	smat.set_shader_parameter("roughness_val", def.roughness)
	smat.set_shader_parameter("specular_val", def.specular)
	smat.set_shader_parameter("clearcoat_val", def.clearcoat)
	smat.set_shader_parameter("clearcoat_rough_val", def.clearcoat_roughness)
	smat.set_shader_parameter("detail_mask_tex", maps["mask"])
	smat.set_shader_parameter("detail_normal_tex", maps["normal"])
	smat.set_shader_parameter("detail_scale", def.detail_scale)
	smat.set_shader_parameter("detail_normal_strength", def.detail_normal_strength)
	smat.set_shader_parameter("detail_albedo_contrast", def.detail_albedo_contrast)
	smat.set_shader_parameter("detail_roughness_var", def.detail_roughness_var)
	smat.set_shader_parameter("detail_ao_strength", def.detail_ao_strength)
	smat.set_shader_parameter("weave_aniso_sheen", def.weave_aniso_sheen)
	smat.set_shader_parameter("flake_strength", def.flake_strength)
	smat.set_shader_parameter("pearl_strength", 0.0)
	smat.set_shader_parameter("mesh_metric_scale", Vector3(4.5, 4.5, 4.5))
	smat.set_shader_parameter("has_source_albedo", 0.0)
	smat.set_shader_parameter("has_source_normal", 0.0)
	smat.set_shader_parameter("has_source_roughness", 0.0)
	smat.set_shader_parameter("has_livery", 0.0)
	smat.set_shader_parameter("has_stickers", 0.0)
	smat.set_shader_parameter("live_sticker_active", 0.0)
	return smat


static func _make_prop_shader_mat(color: Color, pmat_meta: Dictionary,
		opacity: float, quality_level: int) -> ShaderMaterial:
	var mat_id := str(pmat_meta.get("mat_id", "gloss_paint"))
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	var rough_off := float(pmat_meta.get("rough_off", 0.0))
	if def.is_translucent:
		var smat := ShaderMaterial.new()
		smat.shader = TRANSLUCENT_SHADER
		smat.set_shader_parameter("quality_tier", clampi(quality_level, 0, 2))
		smat.set_shader_parameter("base_color", color)
		smat.set_shader_parameter("secondary_color", color.lightened(0.25))
		smat.set_shader_parameter("roughness_val", clampf(def.roughness + rough_off, 0.04, 0.85))
		smat.set_shader_parameter("specular_val", def.specular)
		smat.set_shader_parameter("clearcoat_val", def.clearcoat)
		smat.set_shader_parameter("clearcoat_rough_val", def.clearcoat_roughness)
		smat.set_shader_parameter("opacity_val", clampf(opacity, 0.22, 0.92))
		return smat
	var op := _make_pbr_shader_mat(color, mat_id, quality_level, true)
	op.set_shader_parameter("roughness_val", clampf(def.roughness + rough_off, 0.04, 0.96))
	return op


static func _rel_xf(node: Node3D, root: Node3D, _root_inv: Transform3D) -> Transform3D:
	# Walk local transforms strictly inside model space so measurements are 100%
	# identical regardless of preview scale or same-frame global_transform settle.
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _zone_local_aabb(meshes: Array, root: Node3D, root_inv: Transform3D,
		yaw_xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var box := AABB()
	var first := true
	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null or not mi.visible:
			continue
		var b := (yaw_xf * _rel_xf(mi, root, root_inv)) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

static func clear_rime(model: Node3D) -> void:
	if model.has_meta("workshop_rime"):
		for child in model.get_meta("workshop_rime"):
			if is_instance_valid(child):
				child.get_parent().remove_child(child)
				child.queue_free()
		model.remove_meta("workshop_rime")


static func sync_rime(model: Node3D, cls: Dictionary, preset: int, parts: Dictionary, tier: int) -> void:
	var accs_arr: Array = parts.get("accessories", []) as Array
	var rime_sig := "%d|%s|%s|%s|%s|%s|%s" % [
		tier, str(parts.get("frame", "")), str(parts.get("camera", "")),
		str(bool(parts.get("cam_customized", false))),
		str(parts.get("battery", "")), str(bool(parts.get("batt_customized", false))),
		",".join(PackedStringArray(accs_arr))
	]
	if model.has_meta("workshop_rime"):
		if str(model.get_meta("rime_sig", "")) == rime_sig:
			return
		clear_rime(model)
	var hp := measure_hardpoints(model,preset)
	if not hp.conventional or hp.airframe_class != "quad" or preset not in [0,11,12]:
		return
	var aligned := Transform3D(Basis(Vector3.UP,hp.yaw_offset),Vector3.ZERO)
	var mounts: Array = []
	var mat := ShaderMaterial.new()
	mat.shader = TRANSLUCENT_SHADER
	mat.set_shader_parameter("base_color",Color("7BBADA"))
	mat.set_shader_parameter("is_crystal",true)
	mat.set_shader_parameter("part_extent",Vector3.ONE*0.065)
	mat.set_shader_parameter("finish_id",1)
	mat.set_shader_parameter("finish_mask",TexLibScript.get_finish_mask())
	mat.set_shader_parameter("opacity_val",0.72)
	mat.set_shader_parameter("quality_tier",tier)
	var bare: bool = (parts.accessories as Array).is_empty() and parts.frame == "frame_stock" and not parts.cam_customized
	var center := Vector3.ZERO
	for m in hp.motors:
		center += m.active_pos as Vector3
	center /= float(hp.motors.size())
	var span: float = hp.span
	var up := Vector3.UP*span
	var candidates: Array = cls.zone_to_meshes.get("frame",[]).duplicate()
	if preset == 11 and bare and parts.camera == "cam_stock" and not parts.cam_customized:
		candidates.append_array(cls.zone_to_meshes.get("body_primary",[]))
	for frame: MeshInstance3D in candidates:
		var cage := String(frame.name).ends_with("_5_accent")
		if not frame.visible or (not cage and not String(frame.name).to_lower().contains("carbon")):
			continue
		var surface := preload("res://workshop/scripts/airframe_surface.gd").new(model,[frame],aligned)
		var plates := []
		var clusters := []
		if cage:
			for side: float in [-1.0,1.0]:
				var sample := Vector3(side*0.012,0,-0.053+0.002*side)
				var spot := surface.probe(sample+up,-up*2)
				if spot.is_finite() and spot.y > 0.041:
					clusters.append({"point":spot,"size":0.013+side*0.002,"down":false,"phase":side})
		for m in ([] if cage else hp.motors):
			var motor: Vector3 = m.active_pos
			var dir := (motor-center)*Vector3(1,0,1)
			var width := minf(span*0.046,dir.length()*0.139)
			for t: float in [0.45,0.595,0.74]:
				var sample := center+dir*t
				var top := surface.probe(sample+up,-up*2)
				var bottom := surface.probe(sample-up,up*2)
				if not top.is_finite() or not bottom.is_finite() or top.y-bottom.y > width:
					continue
				var gap := motor.y + float(m.hub_offset) - top.y
				if bare and gap > width*0.78:
					plates.append({"point":top,"width":width,"rotation":Basis(Vector3.UP,atan2(dir.x,dir.z))})
				var clearance := bottom.y - float(hp.full_bounds.position.y)
				if bare and t != 0.595 and clearance > width*0.36:
					clusters.append({"point":bottom,"size":minf(clearance*0.87,width*t),"down":true,"phase":t})
		# Omit growth near the pack when the envelope changes or an accessory occupies the deck.
		if not cage and bare and parts.battery == "batt_stock" and not parts.batt_customized and parts.camera == "cam_stock":
			for side: float in [-1.0,1.0]:
				var at: Vector3 = hp.batt_center
				at.x += side * hp.batt_size.x*0.59
				at.z -= hp.batt_size.z*(0.46 if side > 0.0 else 0.33)
				var hit := surface.probe(at+up,-up*2)
				if not hit.is_finite():
					continue
				var unit := span*(0.046 if side > 0.0 else 0.032)
				for m in hp.motors:
					if ((hit-(m.active_pos as Vector3))*Vector3(1,0,1)).length() < m.prop_radius+unit*0.65:
						unit = 0.0
				if unit > 0.0:
					clusters.append({"point":hit,"size":unit,"down":false,"phase":side})
		if not cage and bare and parts.camera == "cam_stock" and parts.battery == "batt_stock" and not parts.batt_customized:
			var front: Vector3 = hp.batt_center
			front.z -= hp.batt_size.z*0.56
			front.x -= hp.batt_size.x*0.27
			var edge := surface.probe(front+up,-up*2)
			if edge.is_finite() and edge.y >= hp.deck_top_y - span*0.025:
				clusters.append({"point":edge,"size":span*0.042,"down":false,"phase":0.3})
		var mesh := PartMeshes.build_rime(plates,clusters,tier)
		if mesh == null:
			continue
		var ice := MeshInstance3D.new()
		ice.name = "WorkshopRime"
		ice.set_meta("workshop_cosmetic",true)
		ice.mesh = mesh
		ice.material_override = mat
		ice.transform = (aligned * _rel_xf(frame, model, Transform3D.IDENTITY)).affine_inverse()
		frame.add_child(ice)
		mounts.append(ice)
	model.set_meta("workshop_rime",mounts)
	model.set_meta("rime_tier",tier)
	model.set_meta("rime_sig",rime_sig)
