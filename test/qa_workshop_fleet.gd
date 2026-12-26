extends Node3D

const Presets = preload("res://workshop/resources/drone_preset_definition.gd")
const Parts = preload("res://workshop/resources/drone_part_definition.gd")
const Stats = preload("res://workshop/resources/drone_stats_calculator.gd")
const Assembly = preload("res://workshop/scripts/drone_parts_manager.gd")
const Custom = preload("res://workshop/scripts/drone_customization.gd")
const Classifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const Weapons = preload("res://combat/drone_weapons.gd")
const Exploded = preload("res://workshop/scripts/workshop_exploded_view.gd")

var failures := 0
var assemblies := 0
var shafts := 0
var loadouts := 0
var context := ""


func check(valid: bool, message: String) -> void:
	if not valid:
		failures += 1
		if failures <= 30:
			printerr("FAIL ", context, " ", message)


func _ready() -> void:
	if Global.startup:
		Global.initialize()
	var old_weapon := Global.get_drone_weapon()
	Global.menu_settings["drone_weapon"] = "none"
	Custom.suppress_auto_apply = true
	var camera := Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(0.9, 0.9, 1.55), Vector3(0, 0.1, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	for index in DroneCatalog.count():
		for design in Presets.get_all_presets():
			var cfg := Presets.build_configuration(design.id, index)
			run_assembly(index, cfg, design.id, camera)
			await get_tree().process_frame
		for part in Parts.get_parts_for_category("frame"):
			var cfg := Presets.build_configuration("cyberpunk", index)
			var components := cfg.get_parts()
			if part.part_style == "stock" or not Stats.check_part_compatibility(index, components, part.id).compatible:
				continue
			components.frame = part.id
			cfg.set_parts(components)
			run_assembly(index, cfg, part.id, camera)
			await get_tree().process_frame
		print("[FLEET] ", DroneCatalog.preset(index).id, " assemblies=", assemblies, " failures=", failures)
	Global.menu_settings["drone_weapon"] = old_weapon
	Custom.suppress_auto_apply = false
	print("[FLEET] drones=", DroneCatalog.count(), " presets=", Presets.get_all_presets().size(),
			" assemblies=", assemblies, " shafts=", shafts, " loadouts=", loadouts, " failures=", failures)
	get_tree().quit(1 if failures else 0)


func run_assembly(index: int, cfg: Resource, design: String, camera: Camera3D) -> void:
	context = "%s/%s" % [DroneCatalog.preset(index).id, design]
	var model := DroneCatalog.attach_model(self, index, true)
	check(model != null, "missing model")
	if model == null:
		return
	assemblies += 1
	if not cfg.is_factory():
		check(Custom.apply_to_model(model, index, cfg, 0, true), "configuration rejected")
	var cls := Classifier.classify_model(model, index)
	for mi: MeshInstance3D in cls.mesh_to_zone:
		var zone: String = cls.mesh_to_zone[mi]
		check(mi.global_transform.is_finite(), str(mi.name))
		if cfg.is_factory() or Classifier.is_protected_zone(zone) or zone == "leds" or mi.get_meta("workshop_preserve_material", false):
			continue
		for s in mi.mesh.get_surface_count():
			check(mi.get_active_material(s) is ShaderMaterial, "stock material %s/%s" % [mi.name, zone])
	var hp := Assembly.measure_hardpoints(model, index)
	var base := model.transform
	for wid in Weapons.ids():
		var allowed := DroneCatalog.weapon_allowed(index)
		if wid != "none" and not allowed:
			continue
		loadouts += 1
		model.transform = base
		var pod := DroneCatalog.attach_mounted_weapon(model, wid)
		check((pod != null) == (wid != "none"), "mount " + wid)
		var pos: Vector3 = DroneCatalog.preset(index).get("fpv_cam_pos", Vector3.ZERO)
		DroneCatalog.apply_ufds_fpv_visibility(model, index, pos, false, pod == null, pod != null)
		if pod != null:
			check(hp.has("mounts") and hp.mounts.has("belly"), "no surface for " + wid)
			if hp.has("mounts") and hp.mounts.has("belly"):
				var top := -INF
				for mesh in pod.find_children("*", "MeshInstance3D", true, false):
					if mesh.visible and mesh.mesh != null:
						var bounds: AABB = (model.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
						top = maxf(top, bounds.end.y)
				check(absf(top - hp.mounts.belly.y) < 0.0015, "pod gap " + wid)
			var rest := pod.transform
			DroneCatalog.apply_fpv_weapon_framing(pod, model, wid, pos, 20.0, true)
			check(pod.transform.is_finite(), "FPV " + wid)
			DroneCatalog.apply_fpv_weapon_framing(pod, model, wid, pos, 20.0, false)
			check(pod.transform.is_equal_approx(rest), "chase restore " + wid)
		DroneCatalog.apply_ufds_fpv_visibility(model, index, pos, true, pod == null, pod != null)
		var bounds := MenuUI.fit_preview_model(model, 0.52, -0.177)
		check(absf(bounds.position.y + 0.177) < 0.0001, "floor " + wid)
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			if mi.visible:
				check(not mi.get_meta("workshop_replaced_hidden", false), "revived stock mesh")
				if pod != null:
					check(not DroneCatalog.is_warhead_mesh_name(String(mi.name).to_lower()), "duplicate payload " + mi.name)
	DroneCatalog.attach_mounted_weapon(model, "none")
	for motor in hp.motors:
		shafts += 1
		var pv: Node3D = motor.pivot
		var axis: Vector3 = (pv.global_basis * motor.spin_axis).normalized()
		var rotor := pv.get_node_or_null(Assembly.MOD_MOTOR_ROTOR_NAME) as Node3D
		var prop := pv.find_child(Assembly.MOD_PROP_ROTOR_NAME, true, false) as Node3D
		var stock := motor.prop_node as Node3D
		if stock != null and prop == null:
			check((stock.global_position - pv.global_position).cross(axis).length() < 0.0001, "stock offset")
		for part in [rotor, prop]:
			if part != null:
				check((part.global_position - pv.global_position).cross(axis).length() < 0.0001, "off axis " + part.name)
				check(absf(part.global_basis.y.normalized().dot(axis)) > 0.9999, "tilted " + part.name)
		if rotor != null:
			var matched := false
			for stator in model.find_children("Stator_*", "Node3D", true, false):
				if stator.global_position.distance_to(rotor.global_position) < 0.0001:
					matched = stator.global_basis.get_scale().is_equal_approx(rotor.global_basis.get_scale())
					break
			check(matched, "unmatched stator " + pv.name)
	var exploded := Exploded.new()
	exploded.capture_model(model, cls)
	exploded.set_enabled(true, true)
	var before := anchor(exploded, camera)
	if not hp.motors.is_empty() and hp.airframe_class != "jet":
		check(before != Vector2.ZERO, "missing propeller callout")
	DroneCatalog.animate_propellers(model, 0.013, [1800.0, 1800.0, 1800.0, 1800.0])
	var after := anchor(exploded, camera)
	check(before.distance_to(after) < 0.1, "callout drift")
	exploded.clear()
	model.free()


func anchor(view: RefCounted, camera: Camera3D) -> Vector2:
	var size := get_viewport().get_visible_rect().size
	for item in view.get_callout_anchors(camera, size, size):
		if item.id == "propellers":
			return item.anchor_2d
	return Vector2.ZERO
