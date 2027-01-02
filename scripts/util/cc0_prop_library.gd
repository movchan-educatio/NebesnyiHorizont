class_name CC0PropLibrary
extends RefCounted

## Unified loader, material normalizer and MultiMesh helper for CC0 Poly Haven
## props exported into res://Assets/cc0_props/<id>.glb.
## Ensures every dielectric material avoids plastic specular sheen, enables
## anisotropic mipmapped filtering, and supports single-draw MultiMesh batches
## as well as single instanced props with layer-1 collisions.

const PROP_DIR := "res://Assets/cc0_props/"
const TEX_DIR := "res://Assets/cc0_textures/"
const MeshLodBuilderScript := preload("res://scripts/util/mesh_lod_builder.gd")

static var _mesh_cache: Dictionary = {}
static var _aabb_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}


static func clear_static_caches() -> void:
	_mesh_cache.clear()
	_aabb_cache.clear()
	_mat_cache.clear()
	_tex_cache.clear()
	_shape_cache.clear()


static func has_prop(prop_id: String) -> bool:
	return ResourceLoader.exists(PROP_DIR + prop_id + ".glb")


static func get_tex(rel_path: String) -> Texture2D:
	if _tex_cache.has(rel_path):
		return _tex_cache[rel_path] as Texture2D
	var full := rel_path if rel_path.begins_with("res://") else (TEX_DIR + rel_path)
	var tex: Texture2D = null
	if ResourceLoader.exists(full):
		tex = load(full) as Texture2D
	_tex_cache[rel_path] = tex
	return tex


static func make_pbr_material(set_name: String, tint: Color = Color.WHITE,
		uv_scale: float = 0.25, rough: float = 0.92, metal: float = 0.0,
		specular: float = 0.14, normal_scale: float = 0.85,
		triplanar: bool = true) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f|%.3f|%.2f|%.2f|%d" % [
		set_name, tint.r, tint.g, tint.b, uv_scale, rough, metal, 1 if triplanar else 0
	]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.resource_name = "CC0_" + set_name
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = specular
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 8.0
		m.uv1_scale = Vector3.ONE * uv_scale

	var diff := get_tex("%s/%s_diff.jpg" % [set_name, set_name])
	var nor := get_tex("%s/%s_nor_gl.jpg" % [set_name, set_name])
	var arm := get_tex("%s/%s_arm.jpg" % [set_name, set_name])
	if diff != null:
		m.albedo_texture = diff
	if nor != null:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = normal_scale
	if arm != null:
		m.ao_enabled = true
		m.ao_texture = arm
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.55
		m.roughness_texture = arm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		if metal > 0.05:
			m.metallic_texture = arm
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_mat_cache[key] = m
	return m


static func _normalize_material(src: Material, prop_id: String, surf_idx: int) -> Material:
	if src == null:
		return null
	var sm := src as StandardMaterial3D
	if sm == null:
		return src
	var cache_key := "%s|%d|%d" % [prop_id, surf_idx, sm.get_instance_id()]
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key] as Material

	var out := sm.duplicate() as StandardMaterial3D
	out.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var is_metal := out.metallic >= 0.25
	if is_metal:
		out.metallic_specular = minf(out.metallic_specular, 0.42)
		out.roughness = maxf(out.roughness, 0.85 if out.roughness_texture != null else 0.55)
	else:
		out.metallic_specular = minf(out.metallic_specular, 0.22)
		out.roughness = maxf(out.roughness, 0.92 if out.roughness_texture != null else 0.78)
	if out.ao_texture != null:
		out.ao_enabled = true
		out.ao_light_affect = maxf(out.ao_light_affect, 0.55)
	if prop_id == "modular_chainlink_fence":
		out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		out.alpha_scissor_threshold = 0.45
		out.cull_mode = BaseMaterial3D.CULL_DISABLED
	if prop_id == "shipping_container_cc0":
		out.albedo_color = Color(0.46, 0.48, 0.47)
		out.metallic = 0.25
		out.metallic_specular = 0.26
		out.roughness = 0.88
		out.normal_scale = 1.25
	elif prop_id == "street_lamp_02":
		if surf_idx == 0:
			# Weathered cast-iron housing: avoid pitch-black metallic=1.0 silhouette
			out.albedo_color = Color(0.56, 0.58, 0.60)
			out.metallic = 0.35
			out.metallic_specular = 0.34
			out.roughness = 0.62
		elif surf_idx == 1:
			# Translucent lantern glass instead of opaque metallic black
			out.albedo_color = Color(0.76, 0.84, 0.90, 0.40)
			out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			out.metallic = 0.08
			out.metallic_specular = 0.70
			out.roughness = 0.14
			out.cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			# Warm frosted lamp bulb
			out.albedo_color = Color(0.96, 0.91, 0.74)
			out.metallic = 0.0
			out.metallic_specular = 0.20
			out.roughness = 0.32
			out.emission_enabled = true
			out.emission = Color(1.0, 0.88, 0.62)
			out.emission_energy_multiplier = 0.90
	_mat_cache[cache_key] = out
	return out


static func _ensure_loaded(prop_id: String) -> void:
	if _mesh_cache.has(prop_id):
		return
	var path := PROP_DIR + prop_id + ".glb"
	if not ResourceLoader.exists(path):
		_mesh_cache[prop_id] = null
		_aabb_cache[prop_id] = AABB()
		return
	var packed := load(path) as PackedScene
	if packed == null:
		_mesh_cache[prop_id] = null
		_aabb_cache[prop_id] = AABB()
		return
	var root := packed.instantiate()
	var found_mi: MeshInstance3D = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found_mi = n as MeshInstance3D
			break
		for c in n.get_children():
			stack.append(c)
	if found_mi == null:
		root.free()
		_mesh_cache[prop_id] = null
		_aabb_cache[prop_id] = AABB()
		return

	var mesh := found_mi.mesh.duplicate() as Mesh
	for s in range(mesh.get_surface_count()):
		var raw_mat := found_mi.get_surface_override_material(s)
		if raw_mat == null:
			raw_mat = mesh.surface_get_material(s)
		var norm := _normalize_material(raw_mat, prop_id, s)
		if norm != null:
			mesh.surface_set_material(s, norm)
	var box := mesh.get_aabb()
	root.free()
	if MeshLodBuilderScript.total_triangle_count(mesh) >= 600:
		var lod_mesh := MeshLodBuilderScript.build_multi_lod_mesh(
				mesh, [[0.035, 16], [0.10, 9]], 600, 0, "cc0_" + prop_id)
		if lod_mesh != null:
			mesh = lod_mesh
	_mesh_cache[prop_id] = mesh
	_aabb_cache[prop_id] = box


static func get_mesh(prop_id: String) -> Mesh:
	_ensure_loaded(prop_id)
	return _mesh_cache.get(prop_id, null) as Mesh


static func get_aabb(prop_id: String) -> AABB:
	_ensure_loaded(prop_id)
	return _aabb_cache.get(prop_id, AABB()) as AABB


static func get_ground_y_offset(prop_id: String, scale_f: float = 1.0) -> float:
	var aabb := get_aabb(prop_id)
	if aabb.size.length_squared() <= 0.0001:
		return 0.0
	return -aabb.position.y * scale_f


static func _is_cylindrical_prop(prop_id: String) -> bool:
	return prop_id in [
		"street_lamp_02",
		"tree_stump_01",
		"tree_stump_02",
		"barrel_01",
		"barrel_02",
		"barrel_03",
		"barrel_stove",
		"propane_tank",
	]


static func add_multimesh_colliders(parent: Node3D, node_name: String, prop_id: String,
		xforms: Array[Transform3D], shrink: float = 0.90) -> StaticBody3D:
	if parent == null or xforms.is_empty():
		return null
	var aabb := get_aabb(prop_id)
	if aabb.size.length_squared() <= 0.0001:
		return null
	var use_cyl := _is_cylindrical_prop(prop_id)
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.collision_mask = 1
	var center := aabb.get_center()
	for xf in xforms:
		if xf.basis.x.length_squared() < 0.0001:
			continue
		var sc := xf.basis.get_scale().abs()
		var sx := maxf(float(roundi(aabb.size.x * sc.x * shrink * 20.0)) / 20.0, 0.25)
		var sy := maxf(float(roundi(aabb.size.y * sc.y * shrink * 20.0)) / 20.0, 0.25)
		var sz := maxf(float(roundi(aabb.size.z * sc.z * shrink * 20.0)) / 20.0, 0.25)
		var shape: Shape3D = null
		if use_cyl:
			var rad := maxf(float(roundi(maxf(sx, sz) * 0.45 * 20.0)) / 20.0, 0.15)
			var skey := "mmcol|%s|cyl|%d|%d|0" % [prop_id, roundi(rad * 20.0), roundi(sy * 20.0)]
			shape = _shape_cache.get(skey, null) as Shape3D
			if shape == null:
				var cyl := CylinderShape3D.new()
				cyl.radius = rad
				cyl.height = sy
				shape = cyl
				_shape_cache[skey] = shape
		else:
			var skey := "mmcol|%s|box|%d|%d|%d" % [prop_id, roundi(sx * 20.0), roundi(sy * 20.0), roundi(sz * 20.0)]
			shape = _shape_cache.get(skey, null) as Shape3D
			if shape == null:
				var bs := BoxShape3D.new()
				bs.size = Vector3(sx, sy, sz)
				shape = bs
				_shape_cache[skey] = shape
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + xf.basis * center)
		sb.add_child(cs)
	if sb.get_child_count() == 0:
		sb.free()
		return null
	parent.add_child(sb)
	preload("res://combat/field_breakage.gd").register_props(sb, prop_id)
	return sb


static func add_mesh_multimesh_box_colliders(parent: Node3D, node_name: String, aabb: AABB,
		xforms: Array[Transform3D], shrink: float = 0.90) -> StaticBody3D:
	if parent == null or xforms.is_empty() or aabb.size.length_squared() <= 0.0001:
		return null
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.collision_layer = 1
	sb.collision_mask = 1
	var center := aabb.get_center()
	for xf in xforms:
		if xf.basis.x.length_squared() < 0.0001:
			continue
		var sc := xf.basis.get_scale().abs()
		var sx := maxf(float(roundi(aabb.size.x * sc.x * shrink * 20.0)) / 20.0, 0.25)
		var sy := maxf(float(roundi(aabb.size.y * sc.y * shrink * 20.0)) / 20.0, 0.25)
		var sz := maxf(float(roundi(aabb.size.z * sc.z * shrink * 20.0)) / 20.0, 0.25)
		var skey := "mmcol_mesh|box|%d|%d|%d" % [roundi(sx * 20.0), roundi(sy * 20.0), roundi(sz * 20.0)]
		var shape: Shape3D = _shape_cache.get(skey, null) as Shape3D
		if shape == null:
			var bs := BoxShape3D.new()
			bs.size = Vector3(sx, sy, sz)
			shape = bs
			_shape_cache[skey] = shape
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf.origin + xf.basis * center)
		sb.add_child(cs)
	if sb.get_child_count() == 0:
		sb.free()
		return null
	parent.add_child(sb)
	return sb


static func spawn_multimesh(parent: Node3D, node_name: String, prop_id: String,
		xforms: Array[Transform3D], vis_end: float = 420.0,
		cast_shadows: bool = false, mat_override: Material = null) -> MultiMeshInstance3D:
	if parent == null or xforms.is_empty():
		return null
	var mesh := get_mesh(prop_id)
	if mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mmi.multimesh = mm
	mmi.set_meta("qa_instance_transforms", xforms)
	if mat_override != null:
		mmi.material_override = mat_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = minf(48.0, vis_end * 0.12)
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return mmi


static func instantiate_prop(parent: Node3D, prop_id: String, pos: Vector3,
		yaw: float = 0.0, scale_f: float = 1.0, with_collision: bool = true,
		vis_end: float = 420.0, cast_shadows: bool = false) -> Node3D:
	if parent == null:
		return null
	var mesh := get_mesh(prop_id)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "CC0_" + prop_id
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scale_f
	mi.visibility_range_end = vis_end
	mi.visibility_range_end_margin = minf(48.0, vis_end * 0.12)
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	if with_collision:
		var use_cyl := prop_id in [
			"street_lamp_02",
			"tree_stump_01",
			"tree_stump_02",
			"barrel_01",
			"barrel_02",
			"barrel_03",
			"barrel_stove",
		]
		var use_convex := prop_id in [
			"boulder_01",
			"rock_07",
			"covered_car",
		]
		var shape_kind := "cyl" if use_cyl else ("cvx" if use_convex else "box")
		var shape_key := "%s|%s" % [prop_id, shape_kind]
		var shape: Shape3D = _shape_cache.get(shape_key, null) as Shape3D
		var aabb := mesh.get_aabb()
		if shape == null:
			if use_cyl:
				var cs_cyl := CylinderShape3D.new()
				cs_cyl.radius = clampf(maxf(aabb.size.x, aabb.size.z) * 0.45, 0.12, 4.0)
				cs_cyl.height = maxf(aabb.size.y, 0.25)
				shape = cs_cyl
			elif use_convex:
				var cvx := mesh.create_convex_shape(true, true)
				if cvx != null:
					shape = cvx
			if shape == null:
				var bs := BoxShape3D.new()
				bs.size = Vector3(maxf(aabb.size.x, 0.2), maxf(aabb.size.y, 0.2), maxf(aabb.size.z, 0.2))
				shape = bs
			_shape_cache[shape_key] = shape
		if shape != null:
			var sb := StaticBody3D.new()
			sb.name = prop_id + "_Col"
			sb.collision_layer = 1
			sb.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.shape = shape
			if not (shape is ConvexPolygonShape3D):
				cs.position = aabb.get_center()
			sb.add_child(cs)
			mi.add_child(sb)
	return mi
