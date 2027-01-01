extends VisibleOnScreenNotifier3D
## Presentation only. Never gate simulation, target visibility to AI or scoring.
const SURFACE := preload("res://shaders/combat_surface.gdshader")
const ARMOR_PAINT := preload("res://Assets/vehicles/field_armor.png")
const FLEET_SKIN := preload("res://Assets/vehicles/fleet_skin.png")
const PAINT_GRAIN := preload("res://Assets/vehicles/fleet_grain.png")
const LEVELS := ["res://sceneries/LisLevel.tscn", "res://sceneries/AirportLevel.tscn",
		"res://sceneries/RuinsLevel.tscn"]

var _elapsed := 0.0
var _interval := 0.0
var _check := 0.0
var _headless := DisplayServer.get_name() == "headless"
var _visible := true

static func level_for(node: Node) -> Node:
	if Global.play_mode != Global.PlayMode.COMBAT and not Global.combat_training:
		return null
	while node != null:
		if node.scene_file_path in LEVELS:
			return node
		node = node.get_parent()
	return null


func attach(unit: Node3D, extent: float) -> void:
	name = "VisualBounds"
	aabb = AABB(-Vector3.ONE * extent, Vector3.ONE * extent * 2.0)
	unit.add_child(self)


func tick(dt: float) -> float:
	_check -= dt
	if _check <= 0.0:
		_check = 0.18
		var camera := get_viewport().get_camera_3d()
		var d2 := global_position.distance_squared_to(camera.global_position) if camera else 0.0
		_visible = _headless or camera == null or is_on_screen()
		_interval = 0.0 if d2 < 8100.0 else (0.0667 if d2 < 62500.0 else 0.1333)
	if not _visible:
		return 0.0
	_elapsed += dt
	if _elapsed < _interval:
		return 0.0
	var step := _elapsed
	_elapsed = 0.0
	return step


static func update_hull_y(model: Node3D, hull_height: float) -> void:
	if model == null or not is_instance_valid(model) or hull_height <= 0.01:
		return
	var hull := model if model is CollisionObject3D else (model.get_parent() as Node3D)
	if hull == null or not is_instance_valid(hull):
		return
	hull.force_update_transform()
	var to_hull := hull.global_transform.affine_inverse()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.force_update_transform()
		var xf := to_hull * mi.global_transform
		var hy := Vector4(xf.basis.x.y, xf.basis.y.y, xf.basis.z.y, xf.origin.y) / hull_height
		if is_finite(hy.x) and is_finite(hy.y) and is_finite(hy.z) and is_finite(hy.w):
			mi.set_instance_shader_parameter(&"hull_y", hy)


static func finish_model(level: Node, model: Node3D, tint: Color, hull_height: float,
		soldier := false) -> void:
	# Cache by source material on the level. No texture copies or persistent GLB references.
	if not level.has_meta(&"combat_finishes"):
		level.set_meta(&"combat_finishes", {})
	var cache: Dictionary = level.get_meta(&"combat_finishes")
	var hull := model if model is CollisionObject3D else (model.get_parent() as Node3D)
	if hull != null and is_instance_valid(hull):
		hull.force_update_transform()
	var to_hull := hull.global_transform.affine_inverse() if hull != null else Transform3D.IDENTITY
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.force_update_transform()
		var neg_det := mi.global_transform.basis.determinant() < 0.0
		if hull_height > 0.01:
			var xf := to_hull * mi.global_transform
			var hy := Vector4(xf.basis.x.y, xf.basis.y.y, xf.basis.z.y, xf.origin.y) / hull_height
			if is_finite(hy.x) and is_finite(hy.y) and is_finite(hy.z) and is_finite(hy.w):
				mi.set_instance_shader_parameter(&"hull_y", hy)
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
					or src.emission_enabled or src.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				if src != null and neg_det and src.cull_mode != BaseMaterial3D.CULL_DISABLED:
					var ds_key := "%s/neg_ds" % src.get_instance_id()
					if not cache.has(ds_key):
						var dup := src.duplicate() as StandardMaterial3D
						dup.cull_mode = BaseMaterial3D.CULL_DISABLED
						cache[ds_key] = dup
					if mi.material_override != null:
						mi.material_override = cache[ds_key]
						break
					mi.set_surface_override_material(i, cache[ds_key])
				continue
			var force_double := neg_det or src.cull_mode == BaseMaterial3D.CULL_DISABLED
			var key := "%s/%s/%s/%s/%s" % [src.get_instance_id(), tint, soldier, hull_height > 0.0, force_double]
			if not cache.has(key):
				cache[key] = _finish(src, tint, soldier, hull_height > 0.0, force_double)
			if mi.material_override != null:
				mi.material_override = cache[key]
				break
			else:
				mi.set_surface_override_material(i, cache[key])


static func _finish(src: StandardMaterial3D, tint: Color,
		soldier: bool, ground: bool, force_double := false) -> Material:
	var tag := src.resource_name.to_lower()
	var armor := tag.begins_with("fieldarmor_")
	var skin := tag.begins_with("fleetskin_")
	var lens := tag.contains("optic") or tag.contains("glass") or tag.contains("lamp") \
			or tag.contains("window") or tag.contains("szyby") or tag.contains("light") \
			or (not soldier and src.roughness < 0.1)
	var rubber := tag.contains("rubber") or tag.contains("track") or tag.contains("tire_") \
			or (tag == "tire" and not src.resource_path.contains("btr8_carrier"))
	var fabric := soldier and src.metallic < 0.1 and src.roughness >= 0.85
	var metal := tag.contains("steel") or tag.contains("gunmetal") \
			or (src.metallic > 0.25 and src.metallic_texture == null)
	var color := src.albedo_color
	if lens:
		var glass := src.duplicate() as StandardMaterial3D
		if tag.contains("szyby") or (tag.contains("glass") and src.albedo_color.v > 0.7):
			glass.albedo_color = Color(0.22, 0.32, 0.36)
		glass.roughness = 0.19
		glass.metallic = 0.34
		glass.emission_enabled = true
		glass.emission = Color(0.15, 0.27, 0.33) if not tag.contains("lamp") else Color(1, 0.76, 0.38)
		glass.emission_energy_multiplier = 0.26 if tag.contains("lamp") else 0.06
		if force_double:
			glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		return glass
	if armor or skin:
		color = Color.WHITE
	elif rubber:
		color *= Color(0.76, 0.74, 0.70)
	elif ground and src.albedo_texture != null:
		# Preserve the value range of the baked paint and the neutral tyre sidewalls.
		color *= Color.WHITE.lerp(tint, 0.38)
	elif color.v > 0.15:
		color *= tint
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	var paint := ARMOR_PAINT if armor else src.albedo_texture
	mat.set_shader_parameter(&"paint", FLEET_SKIN if skin else paint)
	mat.set_shader_parameter(&"paint_scale", Vector2(src.uv1_scale.x, src.uv1_scale.y))
	mat.set_shader_parameter(&"use_vertex_color", src.vertex_color_use_as_albedo)
	mat.set_shader_parameter(&"grain", PAINT_GRAIN)
	mat.set_shader_parameter(&"relief", src.normal_texture)
	mat.set_shader_parameter(&"normal_strength", src.normal_scale if src.normal_enabled else 0.0)
	mat.set_shader_parameter(&"orm", src.roughness_texture)
	mat.set_shader_parameter(&"tint", color)
	mat.set_shader_parameter(&"fabric", fabric)
	mat.set_shader_parameter(&"projected", not soldier and not armor and not skin and src.albedo_texture == null)
	mat.set_shader_parameter(&"dust", 0.24 if ground else 0.0)
	var rough := clampf(src.roughness, 0.24, 0.86)
	if rubber:
		rough = 0.91
	elif metal:
		rough = clampf(rough, 0.38, 0.63)
	mat.set_shader_parameter(&"rough", rough)
	mat.set_shader_parameter(&"metal", 0.0 if rubber else minf(src.metallic, 0.76))
	return mat


static func sweep(unit: CollisionObject3D) -> RayCast3D:
	var ray := RayCast3D.new()
	ray.enabled = false
	ray.top_level = true
	ray.collision_mask = 1
	ray.add_exception(unit)
	unit.add_child(ray)
	ray.global_basis = Basis.IDENTITY
	return ray


static func contact(ray: RayCast3D, origin: Vector3, drift: Vector3, pad: float) -> bool:
	ray.global_position = origin
	ray.target_position = drift - Vector3.UP * pad
	ray.force_raycast_update()
	return ray.is_colliding()


static var _footprint: PlaneMesh


static func hull_shadow(unit: Node3D, box: Vector3, center_z := 0.0) -> void:
	if _footprint == null:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = preload("res://Assets/vehicles/fleet_contact.png")
		mat.albedo_color = Color(0.04, 0.03, 0.02, 0.77)
		_footprint = PlaneMesh.new()
		_footprint.size = Vector2.ONE
		_footprint.material = mat
	var contact_mesh := MeshInstance3D.new()
	contact_mesh.name = "HullShadow"
	contact_mesh.mesh = _footprint
	contact_mesh.position = Vector3(0.0, 0.035, center_z)
	contact_mesh.scale = Vector3(box.x * 1.39, 1.0, box.z * 1.24)
	contact_mesh.visibility_range_end = 85.0
	contact_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	unit.add_child(contact_mesh)


static func shadow(unit: Node3D) -> MeshInstance3D:
	var shadow_mesh := MeshInstance3D.new()
	shadow_mesh.name = "ContactShadow"
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.96, 0.74)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = DestructionFx._texture("smoke")
	mat.albedo_color = Color(0.025, 0.018, 0.012, 0.84)
	plane.material = mat
	shadow_mesh.mesh = plane
	shadow_mesh.position.y = 0.026
	shadow_mesh.visibility_range_end = 95.0
	shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	unit.add_child(shadow_mesh)
	return shadow_mesh
