extends RefCounted

## Shared live camera-tilt preview helper for Desktop & Mobile hangar/menus.
## Draws a small optical-axis/FOV guide at the preset FPV lens position and can
## move the preview viewport camera into the exact in-flight FPV eye pose.
## Use through preload("res://scripts/util/fpv_tilt_preview.gd").


static func _find_model_node(holder: Node3D) -> Node3D:
	if holder == null or not is_instance_valid(holder):
		return null
	var named := holder.get_node_or_null("DroneModel") as Node3D
	if named != null and is_instance_valid(named):
		return named
	for child in holder.get_children():
		if child is Node3D and not String(child.name).begins_with("_Old") \
				and not (child as Node).is_queued_for_deletion():
			return child as Node3D
	return null


## Transform that maps model-local space into drone-body space (the space
## fpv_cam_pos is authored in).  DroneCatalog.attach_model stores it; screens
## that instantiate the GLB directly get the same fit recomputed here.
static func _catalog_xf(model: Node3D, preset_idx: int) -> Transform3D:
	if model.has_meta("catalog_local_xf"):
		return model.get_meta("catalog_local_xf") as Transform3D
	var p := DroneCatalog.preset(preset_idx)
	var rot := Basis.from_euler(Vector3(deg_to_rad(float(p.get("model_pitch", 0.0))),
			float(p.get("model_yaw", 0.0)), 0.0))
	var factor := 1.0
	var center := Vector3.ZERO
	if bool(p.get("model_fit", true)) and model.is_inside_tree():
		var inv := model.global_transform.affine_inverse()
		var box := AABB()
		var first := true
		for n in model.find_children("*", "VisualInstance3D", true, false):
			var vi := n as VisualInstance3D
			if vi == null or String(vi.name) == "FpvTiltGuide":
				continue
			var rel := Transform3D(rot) * (inv * vi.global_transform)
			var b: AABB = rel * vi.get_aabb()
			if first:
				box = b
				first = false
			else:
				box = box.merge(b)
		var max_dim := maxf(box.size.x, maxf(box.size.y, box.size.z))
		if max_dim > 0.0001:
			factor = float(p.get("model_size", 0.3)) / max_dim
			center = box.get_center()
	var xf := Transform3D(rot.scaled(Vector3.ONE * factor), -center * factor)
	model.set_meta("catalog_local_xf", xf)
	return xf


static func _ensure_guide(model: Node3D) -> Node3D:
	var existing := model.get_node_or_null("FpvTiltGuide") as Node3D
	if existing != null and is_instance_valid(existing):
		existing.visible = false
		return existing
	var root := Node3D.new()
	root.name = "FpvTiltGuide"
	root.visible = false
	model.add_child(root)
	return root


static func compute(holder: Node3D, preset_idx: int, tilt_deg: float) -> Dictionary:
	var model := _find_model_node(holder)
	if model == null or not model.is_inside_tree():
		return {"valid": false}
	var p := DroneCatalog.preset(preset_idx)
	var cam_pos: Vector3 = p.get("fpv_cam_pos", Vector3(0.0, 0.056, -0.044))
	var cat := _catalog_xf(model, preset_idx)
	var body_local := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)), cam_pos)
	var guide_local := cat.affine_inverse() * body_local
	var guide := _ensure_guide(model)
	guide.transform = guide_local
	var world := model.global_transform * guide_local
	world.basis = world.basis.orthonormalized()
	return {"valid": true, "model": model, "guide": guide, "cam_pos": cam_pos,
			"world_transform": world}


## fpv_eye_active=false: positions the guide only (cheap, no camera change).
## fpv_eye_active=true: hides the guide and moves viewport_cam to the FPV eye.
static func apply_live_preview(holder: Node3D, preset_idx: int,
		viewport_cam: Camera3D, fpv_eye_active: bool, tilt_deg: float,
		visibility_changed: bool = false) -> void:
	var info := compute(holder, preset_idx, tilt_deg)
	if not bool(info.get("valid", false)):
		return
	var guide: Node3D = info["guide"]
	var model: Node3D = info["model"]
	guide.visible = false
	if visibility_changed:
		var loop := Engine.get_main_loop()
		var gl: Node = loop.root.get_node_or_null("Global") if (loop is SceneTree and loop.root != null) else null
		var has_weapon := DroneCatalog.weapon_allowed(preset_idx) and gl != null \
				and str(gl.menu_settings.get("drone_weapon", "none")) != "none"
		DroneCatalog.apply_ufds_fpv_visibility(model, preset_idx, info["cam_pos"],
				not fpv_eye_active, true, has_weapon)
	if fpv_eye_active and viewport_cam != null and is_instance_valid(viewport_cam) \
			and viewport_cam.is_inside_tree():
		var p := DroneCatalog.preset(preset_idx)
		viewport_cam.cull_mask = 1
		viewport_cam.near = clampf(float(p.get("fpv_cam_near", 0.015)), 0.010, 0.035)
		viewport_cam.far = 150.0
		viewport_cam.fov = 100.0
		viewport_cam.global_transform = info["world_transform"]
