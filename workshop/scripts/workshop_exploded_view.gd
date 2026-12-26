class_name WorkshopExplodedView
extends RefCounted

## Smooth Exploded View (`ASSEMBLY`) controller for DRONE WORKSHOP (Stage 8-B).
## Gracefully separates all drone assemblies in 3D space (Battery ↑, Strap ↑, Top Plate ↑,
## Propellers ↖↗↙↘ + ↑, Motors ←→, Camera ←, Antenna →, Bottom Plate ↓, TPU/Gear ↓)
## while preserving lossless reassembly, active propeller spin without wobble,
## accurate ray picking at exploded positions, and 3D->2D callout anchors.

const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")

const CALLOUT_GROUPS := [
	{"id": "battery", "category": "battery", "zones": ["battery", "battery_strap"], "ua": "БАТАРЕЯ", "en": "BATTERY", "nudge": Vector2(0.0, -76.0)},
	{"id": "frame", "category": "frame", "zones": ["frame", "body_primary", "body_secondary"], "ua": "РАМА", "en": "FRAME", "nudge": Vector2(-132.0, 4.0)},
	{"id": "propellers", "category": "propellers", "zones": ["propellers_front", "propellers_rear", "propellers_tips"], "ua": "ПРОПЕЛЕРИ", "en": "PROPELLERS", "nudge": Vector2(-128.0, -54.0)},
	{"id": "motors", "category": "motors", "zones": ["motors"], "ua": "МОТОРИ", "en": "MOTORS", "nudge": Vector2(132.0, -18.0)},
	{"id": "camera", "category": "camera", "zones": ["camera_housing", "protected_lens"], "ua": "КАМЕРА", "en": "CAMERA", "nudge": Vector2(-154.0, 14.0)},
	{"id": "antenna", "category": "antenna", "zones": ["antenna"], "ua": "АНТЕНА", "en": "ANTENNA", "nudge": Vector2(132.0, -72.0)},
	{"id": "accessories", "category": "accessories", "zones": ["accent", "prop_guards", "landing_gear", "hardware"], "ua": "ЗАХИСТ / TPU", "en": "TPU / GEAR", "nudge": Vector2(146.0, 26.0)},
	{"id": "lighting", "category": "lighting", "zones": ["leds"], "ua": "LED", "en": "LED", "nudge": Vector2(148.0, -14.0)},
]

var _model: Node3D = null
var _classification: Dictionary = {}
var _enabled: bool = false
var _factor: float = 0.0
var _target_factor: float = 0.0
var _span: float = 0.35

# Each entry: {node: Node3D, rest_pos: Vector3, local_delta: Vector3, zone: String}
var _targets: Array[Dictionary] = []


func is_enabled() -> bool:
	return _enabled


func get_factor() -> float:
	return _factor


func is_animating() -> bool:
	return absf(_factor - _target_factor) > 0.0015


func clear() -> void:
	restore_rest_pose()
	_targets.clear()
	_model = null
	_classification = {}
	_enabled = false
	_target_factor = 0.0
	_factor = 0.0


func restore_rest_pose() -> void:
	for entry in _targets:
		var nd := entry["node"] as Node3D
		if nd != null and is_instance_valid(nd):
			nd.position = entry["rest_pos"] as Vector3


func set_enabled(enabled: bool, instant: bool = false) -> void:
	_enabled = enabled
	_target_factor = 1.0 if enabled else 0.0
	if instant:
		_factor = _target_factor
		_apply_factor()


func toggle(instant: bool = false) -> bool:
	set_enabled(not _enabled, instant)
	return _enabled


func step(delta: float) -> bool:
	if absf(_factor - _target_factor) <= 0.001:
		if _factor != _target_factor:
			_factor = _target_factor
			_apply_factor()
			return true
		return false
	var dt := minf(delta, 0.05)
	var k := 1.0 - exp(-9.5 * dt)
	_factor = lerpf(_factor, _target_factor, k)
	if absf(_factor - _target_factor) <= 0.002:
		_factor = _target_factor
	_apply_factor()
	return true


## Captures lossless resting local positions for every movable assembly on the current drone.
## Safe to invoke after any drone swap or Stage 5 modular part rebuild.
func capture_model(model: Node3D, classification: Dictionary) -> void:
	var prev_factor := _factor
	restore_rest_pose()
	_targets.clear()
	_model = model
	_classification = classification
	if model == null or not is_instance_valid(model):
		return

	var model_inv := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY
	var mesh_to_zone: Dictionary = classification.get("mesh_to_zone", {})

	# Measure bounding box in model-local space
	var full_box := AABB()
	var first := true
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or not mi.visible or mi.mesh == null:
			continue
		var rel_xf := (model_inv * mi.global_transform) if (model.is_inside_tree() and mi.is_inside_tree()) else mi.transform
		var wb := rel_xf * mi.get_aabb()
		full_box = wb if first else full_box.merge(wb)
		first = false
	var center := full_box.get_center() if not first else Vector3.ZERO
	_span = maxf(maxf(full_box.size.x, full_box.size.z), maxf(full_box.size.y, 0.16))

	var registered_nodes: Dictionary = {} # instance_id -> true
	var shaft_offsets := {}
	var pivot_owned_meshes: Dictionary = {} # instance_id -> true

	# 1. Handle motor & propeller pivots FIRST so spinning blades stay coaxial (zero wobble!)
	var pivots: Array = model.get_meta("prop_pivots", []) if model.has_meta("prop_pivots") else []
	for raw_pv in pivots:
		var pv := raw_pv as Node3D
		if pv == null or not is_instance_valid(pv):
			continue
		var pv_rel := (model_inv * pv.global_transform) if (model.is_inside_tree() and pv.is_inside_tree()) else pv.transform
		var rad_xz := Vector3(pv_rel.origin.x - center.x, 0.0, pv_rel.origin.z - center.z)
		var arm_dir := rad_xz.normalized() if rad_xz.length_squared() > 0.00001 else Vector3(1.0, 0.0, 0.0)
		var motor_delta_model := arm_dir * (_span * 0.25) + Vector3(0.0, _span * 0.02, 0.0)
		shaft_offsets[pv] = motor_delta_model
		_add_target(pv, motor_delta_model, "motors", model, model_inv, registered_nodes)

		# Find dedicated propeller sub-node (stock or modular) to lift straight UP along spin axis
		var spin_axis: Vector3 = (pv.get_meta("spin_axis", Vector3.UP) as Vector3).normalized()
		if spin_axis.length_squared() < 0.01:
			spin_axis = Vector3.UP
		var prop_lift_model := (pv_rel.basis * spin_axis).normalized() * (_span * 0.24)
		var lifted_sub := false
		for ch in pv.get_children():
			var ch3d := ch as Node3D
			if ch3d == null or not is_instance_valid(ch3d):
				continue
			var ln := String(ch3d.name).to_lower()
			if ln.begins_with("propeller_") or ln == "workshopmodproprotor" or ln == "fpvpropblurdisk":
				_add_target(ch3d, prop_lift_model, "propellers_front", model, model_inv, registered_nodes)
				lifted_sub = lifted_sub or ln != "fpvpropblurdisk"
		# Mark all meshes inside this pivot so we don't double-offset rotating motor/prop sub-meshes
		for sub in pv.find_children("*", "MeshInstance3D", true, false):
			var smi := sub as MeshInstance3D
			if smi == null:
				continue
			pivot_owned_meshes[smi.get_instance_id()] = true
			if not lifted_sub:
				var sz := str(mesh_to_zone.get(smi, ""))
				if sz.begins_with("propellers"):
					_add_target(smi, prop_lift_model, sz, model, model_inv, registered_nodes)

	# 2. Handle all remaining non-rotor meshes cleanly by semantic zone
	for raw_mi in mesh_to_zone.keys():
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null:
			continue
		if mi.has_meta("workshop_shaft") and shaft_offsets.has(mi.get_meta("workshop_shaft")):
			_add_target(mi.get_parent_node_3d(), shaft_offsets[mi.get_meta("workshop_shaft")],
					"motors", model, model_inv, registered_nodes)
			continue
		if pivot_owned_meshes.has(mi.get_instance_id()):
			continue
		if _has_registered_ancestor(mi, model, registered_nodes):
			continue
		var zone_id: String = str(mesh_to_zone[mi])
		var rel_xf := (model_inv * mi.global_transform) if (model.is_inside_tree() and mi.is_inside_tree()) else mi.transform
		var mi_center := (rel_xf * mi.get_aabb()).get_center()
		var delta_model := _compute_zone_explosion_delta(zone_id, mi_center, center, _span)
		if delta_model.length_squared() > 0.0000001:
			_add_target(mi, delta_model, zone_id, model, model_inv, registered_nodes)

	_factor = prev_factor if _enabled else 0.0
	_apply_factor()


func _has_registered_ancestor(node: Node, stop_at: Node, reg: Dictionary) -> bool:
	var cur := node.get_parent()
	while cur != null and cur != stop_at:
		if reg.has(cur.get_instance_id()):
			return true
		cur = cur.get_parent()
	return false


func _add_target(node: Node3D, model_delta: Vector3, zone_id: String,
		model: Node3D, model_inv: Transform3D, reg: Dictionary) -> void:
	if node == null or reg.has(node.get_instance_id()):
		return
	# Convert desired model-local displacement vector into node's parent-local coordinate space
	var parent_3d := node.get_parent() as Node3D
	var local_delta := model_delta
	if parent_3d != null and parent_3d != model and model.is_inside_tree() and parent_3d.is_inside_tree():
		var parent_in_model := model_inv * parent_3d.global_transform
		var inv_basis := parent_in_model.basis.inverse()
		local_delta = inv_basis * model_delta
	reg[node.get_instance_id()] = true
	_targets.append({
		"node": node,
		"rest_pos": node.position,
		"local_delta": local_delta,
		"zone": zone_id,
	})


static func _compute_zone_explosion_delta(zone_id: String, part_center: Vector3,
		drone_center: Vector3, span: float) -> Vector3:
	var rel := part_center - drone_center
	var rad_xz := Vector3(rel.x, 0.0, rel.z)
	var rad_dir := rad_xz.normalized() if rad_xz.length_squared() > 0.00005 else Vector3.ZERO

	match zone_id:
		"frame", "protected_tech":
			return Vector3.ZERO # Structural core stays anchored at center
		"battery":
			return Vector3(0.0, span * 0.42, span * 0.02)
		"battery_strap":
			return Vector3(0.0, span * 0.28, span * 0.02)
		"body_primary":
			return Vector3(0.0, span * 0.17, 0.0)
		"body_secondary":
			return Vector3(0.0, -span * 0.17, 0.0)
		"camera_housing", "protected_lens":
			return Vector3(0.0, span * 0.02, -span * 0.34)
		"antenna":
			return Vector3(0.0, span * 0.14, span * 0.34)
		"prop_guards":
			return rad_dir * (span * 0.22) + Vector3(0.0, -span * 0.10, 0.0)
		"landing_gear":
			return rad_dir * (span * 0.10) + Vector3(0.0, -span * 0.28, 0.0)
		"accent":
			var y_sign := 1.0 if rel.y >= 0.0 else -1.0
			return rad_dir * (span * 0.16) + Vector3(0.0, y_sign * span * 0.16, 0.0)
		"hardware":
			return rad_dir * (span * 0.08) + Vector3(0.0, span * 0.09, 0.0)
		"leds":
			return rad_dir * (span * 0.15) + Vector3(0.0, -span * 0.11, 0.0)
		"motors", "protected_copper":
			return rad_dir * (span * 0.25) + Vector3(0.0, span * 0.02, 0.0)
		"propellers_front", "propellers_rear", "propellers_tips":
			return rad_dir * (span * 0.25) + Vector3(0.0, span * 0.26, 0.0)
		_:
			return Vector3.ZERO


func _apply_factor() -> void:
	# Smooth cubic easing curve applied to the displacement factor
	var t := clampf(_factor, 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	for entry in _targets:
		var nd := entry["node"] as Node3D
		if nd == null or not is_instance_valid(nd):
			continue
		var rest := entry["rest_pos"] as Vector3
		var delta := entry["local_delta"] as Vector3
		nd.position = rest + delta * eased


## Projects every active assembly group's current 3D center into 2D container coordinates
## for crisp interactive component callout labels (with automatic anti-overlap spreading).
func get_callout_anchors(camera: Camera3D, container_size: Vector2,
		subviewport_size: Vector2, english: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _model == null or not is_instance_valid(_model) or camera == null or _factor < 0.20:
		return out
	if subviewport_size.x < 4.0 or subviewport_size.y < 4.0 or container_size.x < 4.0 or container_size.y < 4.0:
		return out

	var zmap: Dictionary = _classification.get("zone_to_meshes", {})
	var scale_x := container_size.x / subviewport_size.x
	var scale_y := container_size.y / subviewport_size.y
	var ui_s := ThemeTokens.ui_scale()
	var pad_x := maxf(120.0, 130.0 * ui_s)
	var pad_y_top := maxf(96.0, 108.0 * ui_s)
	var pad_y_bot := maxf(235.0, 295.0 * ui_s)
	if pad_y_top + pad_y_bot > container_size.y - 100.0:
		pad_y_top = container_size.y * 0.15
		pad_y_bot = container_size.y * 0.36

	for grp in CALLOUT_GROUPS:
		var gid: String = str(grp["id"])
		var box := AABB()
		var first := true
		var rep_zone := ""
		for zid in (grp["zones"] as Array):
			var zstr := str(zid)
			if not zmap.has(zstr):
				continue
			for raw_mi in (zmap[zstr] as Array):
				var mi := raw_mi as MeshInstance3D
				if mi == null or not is_instance_valid(mi) or not mi.visible or mi.mesh == null:
					continue
				var wb := mi.global_transform * mi.get_aabb()
				if gid == "motors" or gid == "propellers":
					# Project the fixed shaft origin, never an asymmetric blade's rotating AABB.
					var shaft := mi as Node3D
					while shaft != null and shaft != _model and not shaft.has_meta("spin_axis"):
						shaft = shaft.get_parent() as Node3D
					if shaft != null and shaft != _model:
						var point := shaft.global_position
						if gid == "propellers":
							var axis: Vector3 = shaft.get_meta("spin_axis")
							point += (shaft.global_basis * axis) * (_span * 0.24 * _factor)
						wb = AABB(point, Vector3.ZERO)
					elif gid == "propellers":
						continue
					var c := wb.get_center()
					if first or (gid == "motors" and c.x > box.get_center().x) or (gid == "propellers" and c.x < box.get_center().x):
						box = wb
						first = false
						rep_zone = zstr
				else:
					box = wb if first else box.merge(wb)
					if first:
						rep_zone = zstr
					first = false
		if first:
			continue

		var world_pt := box.get_center()
		if camera.is_position_behind(world_pt):
			continue
		var vp_2d := camera.unproject_position(world_pt)
		var anchor_2d := Vector2(vp_2d.x * scale_x, vp_2d.y * scale_y)
		if anchor_2d.x < 10.0 or anchor_2d.x > container_size.x - 10.0 or anchor_2d.y < 10.0 or anchor_2d.y > container_size.y - 10.0:
			continue

		var nudge: Vector2 = (grp["nudge"] as Vector2) * maxf(0.95, ui_s * 1.18)
		var pill_pos := Vector2(
			clampf(anchor_2d.x + nudge.x, pad_x, container_size.x - pad_x),
			clampf(anchor_2d.y + nudge.y, pad_y_top, container_size.y - pad_y_bot)
		)
		out.append({
			"id": gid,
			"category": str(grp["category"]),
			"zone": rep_zone,
			"label": str(grp["en" if english else "ua"]),
			"anchor_2d": anchor_2d,
			"pill_pos": pill_pos,
		})

	# Vertical + horizontal de-confliction pass scaled to enlarged callout pills so labels never overlap
	var sep_x := maxf(185.0, 200.0 * ui_s)
	var sep_y := maxf(54.0, 58.0 * ui_s)
	for _pass in range(6):
		for i in range(out.size()):
			for j in range(i + 1, out.size()):
				var pi: Vector2 = out[i]["pill_pos"]
				var pj: Vector2 = out[j]["pill_pos"]
				if absf(pi.x - pj.x) < sep_x and absf(pi.y - pj.y) < sep_y:
					var push := (sep_y + 6.0 - absf(pi.y - pj.y)) * 0.55
					if pi.y <= pj.y:
						pi.y = clampf(pi.y - push, pad_y_top, container_size.y - pad_y_bot)
						pj.y = clampf(pj.y + push, pad_y_top, container_size.y - pad_y_bot)
					else:
						pi.y = clampf(pi.y + push, pad_y_top, container_size.y - pad_y_bot)
						pj.y = clampf(pj.y - push, pad_y_top, container_size.y - pad_y_bot)
					out[i]["pill_pos"] = pi
					out[j]["pill_pos"] = pj

	return out
