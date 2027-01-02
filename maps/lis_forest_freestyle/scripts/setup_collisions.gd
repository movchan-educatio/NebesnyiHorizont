extends Node3D
## Builds collision from the real placed meshes. No proxy pile at world origin,
## no invisible walls between objects. Foliage uses alpha scissor (no shimmer).

const LisRingsScript = preload("res://maps/lis_forest_freestyle/scripts/lis_freestyle_rings.gd")
const MeshLodBuilderScript := preload("res://scripts/util/mesh_lod_builder.gd")
const TERRAIN_SHADER := preload("res://maps/lis_forest_freestyle/shaders/lis_terrain.gdshader")
const RIVER_SHADER := preload("res://maps/lis_forest_freestyle/shaders/lis_river.gdshader")


static func _is_low_cost_lis() -> bool:
	if QualityManager.is_eco_mode() or QualityManager.get_active_level() == QualityManager.Level.LOW:
		return true
	if QualityManager.is_mobile_renderer():
		return QualityManager.get_active_level() <= QualityManager.Level.MEDIUM
	var prof := QualityManager.pc_profile()
	if prof == "performance":
		return true
	if prof == "balanced":
		var adapter := RenderingServer.get_video_adapter_name().to_lower()
		return adapter.contains("intel") or adapter.contains("uhd") or adapter.contains("iris") \
				or adapter.contains("vega") or (adapter.contains("radeon") and not adapter.contains("rx"))
	return false

var bodies_created: int = 0
var _built: bool = false
var defer_auto_build: bool = false

## Existing authored textures, shared by every structure (GLB materials are
## global resources).  Loaded once; no new textures or extra draw calls.
static var _struct_textures := {}
static var _shape_cache := {}
static var _trunk_cyl_cache := {}
static var _convex_disk_cache: Dictionary = {}
static var _convex_cache_loaded := false
static var _convex_cache_dirty := false
static var _convex_cache_path := ""
static var _trimesh_offsets: Dictionary[String, Vector2i] = {}
static var _trimesh_file: FileAccess
static var _trimesh_end := 0
static var _trimesh_cache_loaded := false
static var _trimesh_cache_dirty := false


static func clear_static_caches() -> void:
	_struct_textures.clear()
	_shape_cache.clear()
	_trunk_cyl_cache.clear()
	_clear_disk_buffers()


static func _clear_disk_buffers() -> void:
	_convex_disk_cache.clear()
	_convex_cache_loaded = false
	_convex_cache_dirty = false
	_convex_cache_path = ""
	_trimesh_offsets.clear()
	_trimesh_file = null
	_trimesh_end = 0
	_trimesh_cache_loaded = false
	_trimesh_cache_dirty = false


func _finish_collision_build() -> void:
	_shape_cache.clear()
	_trunk_cyl_cache.clear()
	if DisplayServer.get_name() != "headless":
		for batch in get_node("ScatterMultiMesh").get_children():
			if batch.has_meta("instance_transforms"):
				batch.remove_meta("instance_transforms")


static func _load_trimesh_disk_cache() -> void:
	if _trimesh_cache_loaded:
		return
	_trimesh_cache_loaded = true
	_trimesh_cache_dirty = false
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	var path := "user://terrain_cache/lis_trimesh_v2_%d_%d.bin" % [
		FileAccess.get_modified_time("res://maps/lis_forest_freestyle/meshes/structures.glb"),
		FileAccess.get_modified_time("res://maps/lis_forest_freestyle/meshes/freestyle_protos.glb"),
	]
	# Keep only the index in memory. The existing LTR2 cache is ~68 MiB.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://terrain_cache"))
	var exists := FileAccess.file_exists(path)
	var f := FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE_READ)
	if f == null:
		return
	var length := f.get_length()
	if length >= 8 and f.get_buffer(4).get_string_from_ascii() == "LTR2":
		var count := f.get_32()
		for _i in count:
			if f.get_position() + 8 > length:
				break
			var key := f.get_pascal_string()
			var size := f.get_32()
			if key.is_empty() or size <= 0 or size % 36 != 0 or f.get_position() + size > length:
				break
			_trimesh_offsets[key] = Vector2i(f.get_position(), size)
			f.seek(f.get_position() + size)
		if _trimesh_offsets.size() == count:
			_trimesh_end = f.get_position()
			_trimesh_file = f
			return
		_trimesh_offsets.clear()
	f.seek(0)
	f.store_buffer("LTR2".to_ascii_buffer())
	f.store_32(0)
	_trimesh_end = f.get_position()
	_trimesh_file = f


static func _trimesh_faces(src: MeshInstance3D) -> PackedVector3Array:
	_load_trimesh_disk_cache()
	var f := _trimesh_file
	if f == null:
		return src.mesh.get_faces()
	var key := src.mesh.resource_path if not src.mesh.resource_path.is_empty() \
			else "%s|%d" % [src.name, src.mesh.get_surface_count()]
	if _trimesh_offsets.has(key):
		var entry := _trimesh_offsets[key]
		f.seek(entry.x)
		var raw := f.get_buffer(entry.y)
		if raw.size() == entry.y:
			return raw.to_vector3_array()
		return src.mesh.get_faces()
	var faces := src.mesh.get_faces()
	if not faces.is_empty():
		var raw := faces.to_byte_array()
		f.seek(_trimesh_end)
		f.store_pascal_string(key)
		f.store_32(raw.size())
		var start := f.get_position()
		if f.store_buffer(raw):
			_trimesh_offsets[key] = Vector2i(start, raw.size())
			_trimesh_end = f.get_position()
			_trimesh_cache_dirty = true
	return faces


static func _flush_trimesh_disk_cache() -> void:
	# Publish only completed entries. A cancelled load leaves the old count valid.
	if _trimesh_file and _trimesh_cache_dirty:
		_trimesh_file.seek(4)
		_trimesh_file.store_32(_trimesh_offsets.size())
		_trimesh_cache_dirty = false


static func _load_convex_disk_cache() -> void:
	if _convex_cache_loaded:
		return
	_convex_cache_loaded = true
	_convex_cache_dirty = false
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		return
	_convex_cache_path = "user://terrain_cache/lis_convex_v1_%d_%d.bin" % [
		FileAccess.get_modified_time("res://maps/lis_forest_freestyle/meshes/structures.glb"),
		FileAccess.get_modified_time("res://maps/lis_forest_freestyle/meshes/freestyle_protos.glb"),
	]
	if FileAccess.file_exists(_convex_cache_path):
		var f := FileAccess.open(_convex_cache_path, FileAccess.READ)
		if f != null:
			var loaded: Variant = f.get_var(false)
			f.close()
			if loaded is Dictionary:
				_convex_disk_cache = loaded


static func _flush_convex_disk_cache() -> void:
	if not _convex_cache_dirty or _convex_cache_path.is_empty():
		return
	if OS.has_environment("QA_NO_TERRAIN_CACHE"):
		_convex_cache_dirty = false
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://terrain_cache"))
	var f := FileAccess.open(_convex_cache_path, FileAccess.WRITE)
	if f != null:
		f.store_var(_convex_disk_cache)
		f.close()
	_convex_cache_dirty = false


static func _mesh_cache_key(mesh: Mesh, use_trimesh: bool) -> String:
	var base := mesh.resource_path if not mesh.resource_path.is_empty() else str(mesh.get_instance_id())
	return base + "|" + ("tri" if use_trimesh else "cvx")


static func _stex(path: String) -> Texture2D:
	if not _struct_textures.has(path):
		_struct_textures[path] = load(path) as Texture2D
	return _struct_textures[path] as Texture2D

func _ready() -> void:
	if not defer_auto_build:
		call_deferred("_build")


func build_async(yield_cb: Callable = Callable()) -> void:
	if _built:
		return
	_built = true
	var t_b0 := Time.get_ticks_msec()
	var scatter_node := get_node_or_null("ScatterMultiMesh") as Node3D
	var ground := Callable(scatter_node, "_sample_terrain_grid") if scatter_node else Callable()
	var gates_node := LisRingsScript.build_markers(self, ground)
	if scatter_node and DisplayServer.get_name() != "headless":
		scatter_node.add_terrain_occluder()
	LisRingsScript.clear_scatter_near_gates(scatter_node, gates_node, 8.5)
	_hide_kit_prototypes()
	_batch_bank_rocks()
	_apply_terrain_and_river_shaders()
	if yield_cb.is_valid():
		await yield_cb.call(58.3, "")
		if not is_instance_valid(self):
			return
	var t_b1 := Time.get_ticks_msec()
	_fix_foliage_materials(self)
	_tune_materials(self)
	_ground_floating_freestyle_structures()
	if yield_cb.is_valid():
		await yield_cb.call(59.0, "")
		if not is_instance_valid(self):
			return
	_upgrade_structure_materials(self)
	_optimize_freestyle_lods()
	var t_b2 := Time.get_ticks_msec()
	var existing := _prepare_imported_bodies()
	var mesh_nodes := find_children("*", "MeshInstance3D", true, false)
	var total_meshes := maxi(mesh_nodes.size(), 1)
	var slice_us := Time.get_ticks_usec()
	for idx in range(mesh_nodes.size()):
		var node: Node = mesh_nodes[idx]
		if not is_instance_valid(node):
			continue
		var child := node as MeshInstance3D
		if child == null or child.is_queued_for_deletion():
			continue
		_process_mesh_collider_node(child)
		if yield_cb.is_valid() and Time.get_ticks_usec() - slice_us > 36000:
			var pct := 59.1 + 3.4 * float(idx + 1) / float(total_meshes)
			await yield_cb.call(pct, "")
			if not is_instance_valid(self):
				return
			slice_us = Time.get_ticks_usec()
	var t_walk := Time.get_ticks_msec() - t_b2
	# Flush & release serialized trimesh/convex buffers BEFORE building trunk colliders
	# so both peak allocations do not overlap on 4 GB iPhones.
	_flush_convex_disk_cache()
	_flush_trimesh_disk_cache()
	_clear_disk_buffers()
	var t_t0 := Time.get_ticks_msec()
	_add_scatter_trunk_colliders()
	var t_trunks := Time.get_ticks_msec() - t_t0
	_install_shadow_sections("Structures/z02_sawmill_concrete", "MillShadows", BaseMaterial3D.CULL_DISABLED)
	var skip_terrain_shadows := QualityManager.is_eco_mode() \
			or QualityManager.get_active_level() == QualityManager.Level.LOW \
			or QualityManager.pc_profile() == "performance"
	if skip_terrain_shadows:
		var tp_sh := get_node_or_null("Terrain/terrain_playable") as MeshInstance3D
		if tp_sh != null:
			tp_sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		_install_shadow_sections("Terrain/terrain_playable", "TerrainShadows", BaseMaterial3D.CULL_BACK)
	_inject_structure_and_freestyle_lods()
	_finish_collision_build()
	var t_b3 := Time.get_ticks_msec()
	print("[LIS-TIMING] async total=%dms pre=%dms mats=%dms walk=%dms trunks=%dms cols=%dms" % [
		t_b3 - t_b0, t_b1 - t_b0, t_b2 - t_b1, t_walk, t_trunks, t_b3 - t_b2
	])
	print("[LIS] collisions: %d prebuilt (-colonly) + %d runtime, foliage alpha-scissor" % [existing, bodies_created])


func _install_shadow_sections(path: NodePath, label: String, cull: BaseMaterial3D.CullMode) -> void:
	var source := get_node_or_null(path) as MeshInstance3D
	if source == null or not source.has_meta(&"lis_shadow_sections"):
		return
	var sections: Array = source.get_meta(&"lis_shadow_sections")
	if sections.is_empty() or source.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return
	# Keep shadow casters outside Structures. Its children also define the
	# collision, patrol clearances and vegetation exclusion footprints.
	var root := Node3D.new()
	root.name = label
	add_child(root)
	root.global_transform = source.global_transform
	var material := StandardMaterial3D.new()
	material.cull_mode = cull
	for mesh: ArrayMesh in sections:
		var caster := MeshInstance3D.new()
		caster.mesh = mesh
		caster.layers = source.layers
		caster.material_override = material
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		root.add_child(caster)
	source.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _process_mesh_collider_node(child: MeshInstance3D) -> void:
	var n: String = child.name
	var nl := n.to_lower()
	var is_freestyle: bool = n.begins_with("FS_") and n.ends_with("_geo")
	var is_colonly: bool = "-colonly" in n or "-convcolonly" in n
	var in_structures: bool = _is_under_structures(child)
	var is_foliage_decor: bool = nl.contains("leaf") or nl.contains("foliage") \
			or nl.contains("needle") or nl.contains("fern") \
			or nl.contains("shrub") or nl.contains("grass") \
			or nl.contains("canopy")
	if is_colonly and is_foliage_decor:
		child.visible = false
		child.queue_free()
	elif in_structures and is_colonly:
		child.visible = false
		child.queue_free()
	elif in_structures and child.mesh != null:
		_make_body(child, true, true)
	elif (is_freestyle or is_colonly) and child.mesh != null:
		var concave_struct: bool = ("bridge" in n or "trestle" in n or "sawmill" in n \
				or "watchtower" in n or "ruins" in n or "treehouse" in n \
				or "cliff" in nl \
				or "pier" in nl or "dock" in nl or "bank" in nl \
				or "terrain" in nl)
		_make_body(child, is_freestyle or concave_struct, false)

func _build() -> void:
	# Without a yield callback the preview builds synchronously.
	build_async()


func _hide_kit_prototypes() -> void:
	var fg := get_node_or_null("FreestyleGeometry")
	if fg == null:
		return
	var hidden := 0
	for ch in fg.get_children():
		if String(ch.name).begins_with("kit_"):
			if ch is Node3D:
				(ch as Node3D).visible = false
			ch.queue_free()
			hidden += 1
	print("[LIS] removed %d unused kit_* prototypes at origin" % hidden)


func _batch_bank_rocks() -> void:
	var terrain := get_node_or_null("Terrain") as Node3D
	if terrain == null:
		return
	var rocks: Array[MeshInstance3D] = []
	for ch in terrain.get_children():
		if ch is MeshInstance3D and String(ch.name).begins_with("bank_rock_"):
			rocks.append(ch as MeshInstance3D)
	if rocks.is_empty():
		return
	var sample_mesh: Mesh = rocks[0].mesh
	if sample_mesh == null:
		return
	var existing := terrain.get_node_or_null("BankRocksBatched") as MultiMeshInstance3D
	if existing != null:
		return
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BankRocksBatched"
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = MeshLodBuilderScript.build_multi_lod_mesh(sample_mesh, [[0.04, 14], [0.12, 8]], 350)
	mm.instance_count = rocks.size()
	var inv_t := terrain.global_transform.affine_inverse()
	# Bank rocks are batched into one MultiMesh, so their visuals lose their
	# per-node bodies.  Build one shared convex shape and keep a solid flight
	# collider for every rock before the source nodes are freed.
	var rock_key := _mesh_cache_key(sample_mesh, false)
	var rock_shape: Shape3D = _shape_cache.get(rock_key, null) as Shape3D
	if rock_shape == null:
		rock_shape = sample_mesh.create_convex_shape(true, false)
		if rock_shape != null:
			_shape_cache[rock_key] = rock_shape
	var rock_body: StaticBody3D = null
	if rock_shape != null:
		rock_body = StaticBody3D.new()
		rock_body.name = "BankRockColliders"
		rock_body.collision_layer = 1
		rock_body.collision_mask = 1
		terrain.add_child(rock_body)
	for i in range(rocks.size()):
		var r := rocks[i]
		var xf := inv_t * r.global_transform if r.is_inside_tree() else r.transform
		mm.set_instance_transform(i, xf)
		if rock_body != null:
			var rock_cs := CollisionShape3D.new()
			rock_cs.shape = rock_shape
			rock_cs.transform = xf
			rock_body.add_child(rock_cs)
		r.visible = false
		r.queue_free()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 260.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	var rmat := StandardMaterial3D.new()
	rmat.resource_name = "rock_09"
	rmat.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_diff_1k.jpg")
	rmat.normal_enabled = true
	rmat.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_nor_gl_1k.jpg")
	rmat.roughness_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_arm_1k.jpg")
	rmat.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
	rmat.albedo_color = Color(0.68, 0.66, 0.58, 1.0)
	rmat.roughness = 0.88
	rmat.metallic = 0.0
	mmi.material_override = rmat
	terrain.add_child(mmi)
	print("[LIS] batched %d bank_rock_* nodes into BankRocksBatched (1 draw call)" % rocks.size())


func _apply_terrain_and_river_shaders() -> void:
	var terrain := get_node_or_null("Terrain")
	if terrain == null:
		return
	var t_mat := ShaderMaterial.new()
	t_mat.shader = TERRAIN_SHADER
	t_mat.set_shader_parameter("low_cost_mode", _is_low_cost_lis())
	t_mat.set_shader_parameter("tex_floor", _stex("res://maps/lis_forest_freestyle/meshes/terrain_forest_ground_04_diff.jpg"))
	t_mat.set_shader_parameter("tex_moss", _stex("res://maps/lis_forest_freestyle/meshes/terrain_forest_ground_05_diff.jpg"))
	t_mat.set_shader_parameter("tex_cliff", _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_diff.jpg"))
	var floor_nor := _stex("res://Assets/cc0_textures/brown_mud_leaves_01/brown_mud_leaves_01_nor_gl.jpg")
	if floor_nor != null:
		t_mat.set_shader_parameter("tex_floor_nor", floor_nor)
	var dirt_tex := _stex("res://Assets/cc0_textures/brown_mud_leaves_01/brown_mud_leaves_01_diff.jpg")
	if dirt_tex != null:
		t_mat.set_shader_parameter("tex_dirt", dirt_tex)
		t_mat.set_shader_parameter("has_dirt_tex", true)
	var cliff_nor := _stex("res://Assets/cc0_textures/hangar_concrete_floor/hangar_concrete_floor_nor_gl.jpg")
	if cliff_nor != null:
		t_mat.set_shader_parameter("tex_cliff_nor", cliff_nor)
	for tname in ["terrain_playable", "terrain_horizon", "terrain_playable_001"]:
		var node := terrain.find_child(tname, true, false) as MeshInstance3D
		if node != null:
			node.material_override = t_mat
	var rw := terrain.find_child("river_water", true, false) as MeshInstance3D
	if rw != null:
		var r_mat := ShaderMaterial.new()
		r_mat.shader = RIVER_SHADER
		r_mat.set_shader_parameter("wave_norm", _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_nor_gl_1k.jpg"))
		rw.material_override = r_mat
		rw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rf := terrain.find_child("river_foam", true, false) as MeshInstance3D
	if rf != null:
		rf.visible = false
	var zfp := terrain.find_child("zone_flow_paths", true, false) as MeshInstance3D
	if zfp != null:
		var zmat := StandardMaterial3D.new()
		zmat.resource_name = "mat_flow_path"
		zmat.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_forest_ground_04_diff.jpg")
		zmat.albedo_color = Color(0.48, 0.56, 0.36, 1.0)
		zmat.roughness = 0.96
		zmat.metallic = 0.0
		zmat.uv1_triplanar = true
		zmat.uv1_scale = Vector3(0.08, 0.08, 0.08)
		zfp.material_override = zmat
		zfp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _optimize_freestyle_lods() -> void:
	var fg := get_node_or_null("FreestyleGeometry")
	if fg == null:
		return
	var vd := float(QualityManager.get_value("view_distance", 1.0))
	for ch in fg.find_children("FS_*_geo", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		var nm := String(mi.name)
		mi.visibility_range_end = (350.0 if nm.contains("DIVE") else 270.0) * vd
		mi.visibility_range_end_margin = 28.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if nm.contains("SLALOM") or nm.contains("GAP"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Attaches native Godot 4 per-surface LOD index buffers AFTER trimesh collision
## baking so close-up Sawmill/Freestyle geometry keeps 100% original detail while
## distant views drop triangle load dramatically without pop-in or collision drift.
func _inject_structure_and_freestyle_lods() -> void:
	var mill := get_node_or_null("Structures/z02_sawmill_concrete") as MeshInstance3D
	if mill != null and mill.mesh != null:
		var orig_sh: ArrayMesh = (mill.mesh as ArrayMesh).shadow_mesh if mill.mesh is ArrayMesh else null
		var lod_mill := MeshLodBuilderScript.build_multi_lod_mesh(
				mill.mesh, [[0.03, 28], [0.09, 16], [0.20, 10]], 800, 0, "lis_sawmill_v1")
		if lod_mill != null and lod_mill != mill.mesh:
			if orig_sh != null and lod_mill.shadow_mesh == null:
				lod_mill.shadow_mesh = orig_sh
			mill.mesh = lod_mill
	var fg := get_node_or_null("FreestyleGeometry")
	if fg != null:
		for ch in fg.find_children("FS_*_geo", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			# Only decimate genuinely heavy freestyle landmarks (>=12k tris) and cache on disk
			# so first-time cold load stays fast instead of clustering dozens of medium props.
			if MeshLodBuilderScript.total_triangle_count(mi.mesh) < 12000:
				continue
			var orig_sh: ArrayMesh = (mi.mesh as ArrayMesh).shadow_mesh if mi.mesh is ArrayMesh else null
			var lod_m := MeshLodBuilderScript.build_multi_lod_mesh(
					mi.mesh, [[0.04, 18], [0.12, 10]], 12000, 0, "lis_fs_" + String(mi.name))
			if lod_m != null and lod_m != mi.mesh:
				if orig_sh != null and lod_m.shadow_mesh == null:
					lod_m.shadow_mesh = orig_sh
				mi.mesh = lod_m

func _fix_foliage_materials(node: Node, seen: Dictionary = {}) -> void:
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D:
		var mm := (node as MultiMeshInstance3D).multimesh
		mesh = mm.mesh if mm != null else null
	if mesh != null:
		for i in range(mesh.get_surface_count()):
			var m: Material = mesh.surface_get_material(i)
			if m is BaseMaterial3D:
				var mid := m.get_instance_id()
				if seen.has(mid):
					continue
				seen[mid] = true
				var nm: String = m.resource_name.to_lower()
				var trim_foliage := QualityManager.is_eco_mode() \
						or QualityManager.get_active_level() == QualityManager.Level.LOW \
						or QualityManager.pc_profile() == "performance"
				if nm.contains("needle") or nm.contains("fir") or nm.contains("pine"):
					var card_alb := _stex("res://Assets/cc0_textures/fir_tree_01/lis_fir_branch_card.png")
					if card_alb != null:
						m.albedo_texture = card_alb
					var card_nor := _stex("res://Assets/cc0_textures/fir_tree_01/lis_fir_branch_nor.jpg")
					if card_nor != null:
						m.normal_enabled = not trim_foliage
						if m.normal_enabled:
							m.normal_texture = card_nor
							m.normal_scale = 0.65
					var card_arm := _stex("res://Assets/cc0_textures/fir_tree_01/lis_fir_branch_arm.jpg")
					if card_arm != null:
						m.ao_enabled = not trim_foliage
						if m.ao_enabled:
							m.ao_texture = card_arm
							m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
							m.ao_light_affect = 0.45
						m.roughness_texture = null if trim_foliage else card_arm
						m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.42
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
					m.backlight_enabled = not trim_foliage
					if m.backlight_enabled:
						m.backlight = Color(0.28, 0.38, 0.18)
					m.metallic = 0.0
					m.metallic_specular = 0.12
					m.roughness = 0.92
					m.albedo_color = Color(0.82, 0.90, 0.74, 1.0)
				elif nm.contains("bark") or nm.contains("trunk") or (nm.contains("wood") and node is MultiMeshInstance3D):
					# Deepen bright tan conifer trunk/branch stubs into natural dark weathered Carpathian pine bark!
					m.albedo_color = Color(0.36, 0.28, 0.21, 1.0)
					m.roughness = 0.94
					m.metallic = 0.0
					m.metallic_specular = 0.08
				elif nm.contains("fern") or nm.contains("shrub") \
						or nm.contains("grass") or nm.contains("leaf") or nm.contains("foliage"):
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.48
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
					m.metallic_specular = 0.14
					if nm.contains("fern") or nm.contains("shrub"):
						m.backlight_enabled = not trim_foliage
						if m.backlight_enabled:
							m.backlight = Color(0.24, 0.38, 0.14)
	for c in node.get_children():
		_fix_foliage_materials(c, seen)


## The authored GLB materials are neutral white over a brown gravel texture.
## Under the shared BigLevel sun/sky this reads as bright orange sand instead of
## the olive forest floor of the source previews.  Cheap runtime tint: no new
## textures, no per-instance materials, no extra draw calls (mobile budget).
func _tune_materials(node: Node) -> void:
	var seen: Dictionary = {}
	for mi in node.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if mi is MeshInstance3D:
			mesh = (mi as MeshInstance3D).mesh
		elif mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			mesh = mm.mesh if mm != null else null
		if mesh == null:
			continue
		for i in range(mesh.get_surface_count()):
			var mat := mesh.surface_get_material(i)
			if not (mat is StandardMaterial3D) or seen.has(mat.get_instance_id()):
				continue
			var sm := mat as StandardMaterial3D
			var nm := sm.resource_name.to_lower()
			if nm.contains("terrain_blend"):
				sm.albedo_color = Color(0.58, 0.68, 0.46, 1.0)
			elif nm.contains("flow_path"):
				# Authored as metallic=1, which turns the path orange in the sun.
				sm.metallic = 0.0
				sm.albedo_color = Color(0.60, 0.66, 0.44, 1.0)
			elif nm == "rock_09":
				sm.albedo_color = Color(0.70, 0.68, 0.60, 1.0)
			elif nm.contains("needle") or nm.contains("fir") or nm.contains("pine"):
				sm.albedo_color = Color(0.82, 0.90, 0.74, 1.0)
				sm.metallic_specular = 0.12
			else:
				continue
			seen[mat.get_instance_id()] = true
			print("[LIS] tinted material ", sm.resource_name, " -> ", sm.albedo_color)


func _sample_ground_for_structure(scatter_node: Node, x: float, z: float) -> float:
	if scatter_node == null:
		return -999.0
	if absf(x) <= 299.0 and absf(z) <= 299.0:
		var hy: float = float(scatter_node.call("_sample_terrain_grid", x, z))
		if hy > -900.0:
			return hy
	var oh: Variant = scatter_node.get("outer_height")
	if oh is Callable and (oh as Callable).is_valid():
		return float((oh as Callable).call(x, z))
	return -999.0


## Grounds floating FS_*_geo arches, tunnels, bridges, and wallrides BEFORE collider build
## directly in their vertex buffers (zero detached external boxes!):
##   - If the entire mesh floats above ground, drops the whole node firmly onto the slope.
##   - If individual legs/abutments on a steep slope hang above downhill terrain, extends
##     ONLY those actual bottom-foot vertices straight down into the hillside so every pier,
##     arch leg, and tunnel stilt meets the ground seamlessly with its original silhouette!
func _ground_floating_freestyle_structures() -> void:
	var fg := get_node_or_null("FreestyleGeometry") as Node3D
	var scatter_node := get_node_or_null("ScatterMultiMesh")
	if fg == null or scatter_node == null:
		return
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var gcache_path := ""
	if use_cache:
		gcache_path = "user://terrain_cache/lis_grounded_v2_%d_%d_%d.bin" % [
			FileAccess.get_modified_time("res://maps/lis_forest_freestyle/meshes/freestyle_protos.glb"),
			FileAccess.get_modified_time("res://maps/lis_forest_freestyle/lis_freestyle_map.tscn"),
			FileAccess.get_modified_time("res://maps/lis_forest_freestyle/scripts/setup_collisions.gd"),
		]
	var fs_nodes := fg.find_children("FS_*_geo", "MeshInstance3D", true, false)
	if use_cache and FileAccess.file_exists(gcache_path):
		var rf := FileAccess.open(gcache_path, FileAccess.READ)
		if rf != null:
			var magic := rf.get_buffer(4).get_string_from_ascii()
			if magic == "LGR2":
				var by_name: Dictionary = {}
				for ch in fs_nodes:
					var mi := ch as MeshInstance3D
					if mi != null and mi.mesh is ArrayMesh and mi.visible:
						by_name[String(mi.name)] = mi
				var c_seated := rf.get_32()
				var c_ext_meshes := rf.get_32()
				var c_ext_verts := rf.get_32()
				var entry_count := rf.get_32()
				var applied_ok := true
				for _ei in range(entry_count):
					var mname := rf.get_pascal_string()
					var drop_y := rf.get_float()
					var mod_surf_count := rf.get_32()
					var mod_surfs: Dictionary = {}
					for _si in range(mod_surf_count):
						var s_idx := rf.get_32()
						var ilen := rf.get_32()
						var v_idxs := rf.get_buffer(ilen).to_int32_array()
						var plen := rf.get_32()
						var v_pos := rf.get_buffer(plen).to_vector3_array()
						mod_surfs[s_idx] = [v_idxs, v_pos]
					var mi: MeshInstance3D = by_name.get(mname, null) as MeshInstance3D
					if mi == null:
						applied_ok = false
						break
					if drop_y > 0.0:
						mi.global_position.y -= drop_y
					if not mod_surfs.is_empty():
						var arr_mesh := mi.mesh as ArrayMesh
						var new_mesh := ArrayMesh.new()
						for s: int in range(arr_mesh.get_surface_count()):
							var arrays: Array = arr_mesh.surface_get_arrays(s)
							if mod_surfs.has(s):
								var pair: Array = mod_surfs[s]
								var v_idxs: PackedInt32Array = pair[0]
								var v_pos: PackedVector3Array = pair[1]
								var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
								for di: int in range(v_idxs.size()):
									verts[v_idxs[di]] = v_pos[di]
								arrays[Mesh.ARRAY_VERTEX] = verts
							new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), arrays)
							var smat: Material = arr_mesh.surface_get_material(s)
							if smat != null:
								new_mesh.surface_set_material(s, smat)
						mi.mesh = new_mesh
				rf.close()
				if applied_ok:
					print("[LIS] grounded %d floating FS_*_geo + extended downhill legs on %d meshes (%d foot verts) [cached]" % [
						c_seated, c_ext_meshes, c_ext_verts
					])
					return
			else:
				rf.close()

	var seated_count: int = 0
	var extended_meshes: int = 0
	var extended_verts: int = 0
	var cache_entries: Array = []

	for ch in fs_nodes:
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var arr_mesh := mi.mesh as ArrayMesh
		if arr_mesh == null:
			continue
		var xf: Transform3D = mi.global_transform
		var wb: AABB = xf * arr_mesh.get_aabb()
		var ctr: Vector3 = wb.get_center()
		var sample_pts: Array[Vector2] = [
			Vector2(ctr.x, ctr.z),
			Vector2(wb.position.x + 0.35, wb.position.z + 0.35),
			Vector2(wb.end.x - 0.35, wb.position.z + 0.35),
			Vector2(wb.position.x + 0.35, wb.end.z - 0.35),
			Vector2(wb.end.x - 0.35, wb.end.z - 0.35),
		]
		var min_g: float = 1e9
		var max_g: float = -1e9
		var valid_pts: int = 0
		for p2: Vector2 in sample_pts:
			var gy: float = _sample_ground_for_structure(scatter_node, p2.x, p2.y)
			if gy > -900.0:
				min_g = minf(min_g, gy)
				max_g = maxf(max_g, gy)
				valid_pts += 1
		if valid_pts == 0:
			continue
		# Skip intentional high bridges crossing the river channel (< -10.5m).
		if min_g < -10.5 and wb.position.y > -4.0:
			continue

		# Step 1: If the whole structure hovers in mid-air above the highest point under it, seat it down.
		var drop_y: float = 0.0
		var gap_uphill: float = wb.position.y - max_g
		if gap_uphill > 0.25 and gap_uphill < 18.0:
			drop_y = gap_uphill + 0.14
			mi.global_position.y -= drop_y
			xf = mi.global_transform
			wb.position.y -= drop_y
			wb.end.y -= drop_y
			seated_count += 1

		# Step 2: Check actual mesh bottom vertices against exact ground directly underneath each vertex.
		# Only the bottom 1.25 m can be extended. UV and normal seams share
		# positions, so sample each footprint once per structure.
		var xf_inv: Transform3D = xf.affine_inverse()
		var foot_band_y: float = wb.position.y + clampf(wb.size.y * 0.24, 0.65, 1.85)
		var foot_heights: Dictionary[Vector2, float] = {}
		var mesh_changed: bool = false
		var surf_count := arr_mesh.get_surface_count()
		var surf_arrays: Array = []
		surf_arrays.resize(surf_count)
		var mod_surfs: Dictionary = {}
		for s: int in range(surf_count):
			var arrays: Array = arr_mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var world_verts := xf * verts
			var surf_changed: bool = false
			var mod_idxs := PackedInt32Array()
			var mod_pos := PackedVector3Array()
			for vi: int in range(verts.size()):
				var wp := world_verts[vi]
				if wp.y > foot_band_y or wp.y - wb.position.y > 1.25:
					continue
				var xz := Vector2(wp.x, wp.z)
				if not foot_heights.has(xz):
					foot_heights[xz] = _sample_ground_for_structure(scatter_node, wp.x, wp.z)
				var vg := foot_heights[xz]
				var v_gap := wp.y - vg
				if vg <= -10.8 or v_gap <= 0.12 or v_gap >= 14.0:
					continue
				wp.y = vg - 0.65
				var local_p := xf_inv * wp
				verts[vi] = local_p
				if use_cache:
					mod_idxs.append(vi)
					mod_pos.append(local_p)
				surf_changed = true
				extended_verts += 1
			if surf_changed:
				arrays[Mesh.ARRAY_VERTEX] = verts
				if use_cache:
					mod_surfs[s] = [mod_idxs, mod_pos]
				mesh_changed = true
			surf_arrays[s] = arrays
		if mesh_changed:
			var new_mesh := ArrayMesh.new()
			for s: int in range(surf_count):
				new_mesh.add_surface_from_arrays(arr_mesh.surface_get_primitive_type(s), surf_arrays[s])
				var smat: Material = arr_mesh.surface_get_material(s)
				if smat != null:
					new_mesh.surface_set_material(s, smat)
			mi.mesh = new_mesh
			extended_meshes += 1
		if use_cache and (drop_y > 0.0 or mesh_changed):
			cache_entries.append([String(mi.name), drop_y, mod_surfs])

	if use_cache and not gcache_path.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://terrain_cache"))
		var wf := FileAccess.open(gcache_path, FileAccess.WRITE)
		if wf != null:
			wf.store_buffer("LGR2".to_ascii_buffer())
			wf.store_32(seated_count)
			wf.store_32(extended_meshes)
			wf.store_32(extended_verts)
			wf.store_32(cache_entries.size())
			for entry in cache_entries:
				wf.store_pascal_string(String(entry[0]))
				wf.store_float(float(entry[1]))
				var ms: Dictionary = entry[2] as Dictionary
				wf.store_32(ms.size())
				for s_idx_v in ms.keys():
					var pair: Array = ms[s_idx_v]
					var raw_i: PackedByteArray = (pair[0] as PackedInt32Array).to_byte_array()
					var raw_p: PackedByteArray = (pair[1] as PackedVector3Array).to_byte_array()
					wf.store_32(int(s_idx_v))
					wf.store_32(raw_i.size())
					wf.store_buffer(raw_i)
					wf.store_32(raw_p.size())
					wf.store_buffer(raw_p)
			wf.close()

	print("[LIS] grounded %d floating FS_*_geo + extended downhill legs on %d meshes (%d foot verts)" % [
		seated_count, extended_meshes, extended_verts
	])


func _upgrade_structure_materials(node: Node) -> void:
	# Upgrade BOTH Structures AND FreestyleGeometry (all 315 FS_*_geo arches/tunnels/wallrides)
	# with world-triplanar rich wood, stone, brick, concrete & metal PBR textures + normal relief!
	var roots: Array[Node] = []
	var structures := node.get_node_or_null("Structures")
	var fg := node.get_node_or_null("FreestyleGeometry")
	if structures != null:
		roots.append(structures)
	if fg != null:
		roots.append(fg)
	if roots.is_empty():
		roots.append(node)
	var cache := {}
	var upgraded_meshes := 0
	for rroot: Node in roots:
		for mi in rroot.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null or "-colonly" in String(m.name):
				continue
			var m_lower := String(m.name).to_lower()
			var is_foundation := m_lower.contains("foundation")
			for i in range(m.mesh.get_surface_count()):
				var mat := m.mesh.surface_get_material(i)
				if not (mat is StandardMaterial3D):
					continue
				var src := mat as StandardMaterial3D
				var nm := src.resource_name.to_lower()
				if nm != "mat_concrete" and nm != "mat_wood" and nm != "mat_metal" \
						and nm != "mat_stone" and nm != "mat_brick":
					continue
				var key := nm + ("_found" if is_foundation else "")
				if not cache.has(key):
					var sm := src.duplicate() as StandardMaterial3D
					sm.uv1_triplanar = true
					sm.uv1_world_triplanar = true
					sm.cull_mode = BaseMaterial3D.CULL_DISABLED
					sm.metallic = 0.0
					match key:
						"mat_concrete_found":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_diff_1k.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_nor_gl_1k.jpg")
							sm.normal_scale = 1.25
							var arm_f := _stex("res://maps/lis_forest_freestyle/meshes/terrain_rock_09_arm_1k.jpg")
							sm.roughness_texture = arm_f
							sm.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
							sm.ao_enabled = true
							sm.ao_texture = arm_f
							sm.ao_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_RED
							sm.ao_light_affect = 0.55
							sm.albedo_color = Color(0.46, 0.52, 0.38, 1.0)
							sm.roughness = 0.95
							sm.uv1_scale = Vector3(0.20, 0.20, 0.20)
						"mat_concrete":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_diff.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_nor_gl.jpg")
							sm.normal_scale = 1.15
							var arm_c := _stex("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_arm.jpg")
							sm.roughness_texture = arm_c
							sm.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
							sm.ao_enabled = true
							sm.ao_texture = arm_c
							sm.ao_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_RED
							sm.ao_light_affect = 0.50
							sm.albedo_color = Color(0.68, 0.69, 0.64, 1.0)
							sm.roughness = 0.91
							sm.uv1_scale = Vector3(0.24, 0.24, 0.24)
						"mat_stone", "mat_stone_found":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_diff.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_nor_gl.jpg")
							sm.normal_scale = 1.35
							var arm_s := _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_arm.jpg")
							sm.roughness_texture = arm_s
							sm.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
							sm.ao_enabled = true
							sm.ao_texture = arm_s
							sm.ao_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_RED
							sm.ao_light_affect = 0.62
							sm.albedo_color = Color(0.58, 0.60, 0.53, 1.0)
							sm.roughness = 0.90
							sm.uv1_scale = Vector3(0.22, 0.22, 0.22)
						"mat_brick", "mat_brick_found":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_diff.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_nor_gl.jpg")
							sm.normal_scale = 1.25
							var arm_b := _stex("res://maps/lis_forest_freestyle/meshes/structures_cliff_side_arm.jpg")
							sm.roughness_texture = arm_b
							sm.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
							sm.ao_enabled = true
							sm.ao_texture = arm_b
							sm.ao_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_RED
							sm.ao_light_affect = 0.58
							sm.albedo_color = Color(0.64, 0.42, 0.34, 1.0)
							sm.roughness = 0.89
							sm.uv1_scale = Vector3(0.28, 0.28, 0.28)
						"mat_wood", "mat_wood_found":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/proto_modular_wooden_pier_modular_wooden_pier_planks_diff_1k.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/proto_modular_wooden_pier_modular_wooden_pier_planks_nor_gl_1k.jpg")
							sm.normal_scale = 1.30
							var arm_w := _stex("res://maps/lis_forest_freestyle/meshes/proto_modular_wooden_pier_modular_wooden_pier_planks_arm_1k.jpg")
							sm.roughness_texture = arm_w
							sm.roughness_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_GREEN
							sm.ao_enabled = true
							sm.ao_texture = arm_w
							sm.ao_texture_channel = StandardMaterial3D.TEXTURE_CHANNEL_RED
							sm.ao_light_affect = 0.56
							sm.albedo_color = Color(0.72, 0.64, 0.54, 1.0)
							sm.roughness = 0.84
							sm.uv1_scale = Vector3(0.36, 0.36, 0.36)
						"mat_metal", "mat_metal_found":
							sm.albedo_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_diff.jpg")
							sm.normal_enabled = true
							sm.normal_texture = _stex("res://maps/lis_forest_freestyle/meshes/structures_concrete_floor_worn_001_nor_gl.jpg")
							sm.normal_scale = 0.95
							sm.metallic = 0.42
							sm.roughness = 0.54
							sm.albedo_color = Color(0.56, 0.61, 0.66, 1.0)
							sm.uv1_scale = Vector3(0.28, 0.28, 0.28)
					if _is_low_cost_lis():
						# Skip extra 3-tap triplanar AO & roughness maps on iGPU/Mobile while keeping albedo + normals.
						sm.ao_enabled = false
						sm.ao_texture = null
						sm.roughness_texture = null
					cache[key] = sm
				m.set_surface_override_material(i, cache[key])
				upgraded_meshes += 1
	print("[LIS] upgraded %d structure & freestyle surfaces across %d material variants" % [upgraded_meshes, cache.size()])


func _is_under_structures(node: Node) -> bool:
	var cur := node.get_parent()
	while cur != null and cur != self:
		if cur.name == "Structures":
			return true
		cur = cur.get_parent()
	return false


func _make_body(src: MeshInstance3D, use_trimesh: bool, keep_visible: bool = false) -> void:
	if src == null or src.mesh == null:
		return
	if src.name == &"z06_ruins_stone" or src.name == &"z01_basecamp_wood":
		var count := preload("res://maps/lis_forest_freestyle/scripts/lis_building_sections.gd").build(src)
		if count > 0:
			bodies_created += count
			return
	var key := _mesh_cache_key(src.mesh, use_trimesh)
	var shape: Shape3D = _shape_cache.get(key, null) as Shape3D
	if shape == null:
		if use_trimesh:
			var faces := _trimesh_faces(src)
			if faces.is_empty():
				return
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = true
			tri.set_faces(faces)
			shape = tri
		else:
			_load_convex_disk_cache()
			var cached_pts: Variant = _convex_disk_cache.get(key, null)
			if cached_pts is PackedVector3Array and not (cached_pts as PackedVector3Array).is_empty():
				var cvx := ConvexPolygonShape3D.new()
				cvx.set_points(cached_pts as PackedVector3Array)
				shape = cvx
			else:
				shape = src.mesh.create_convex_shape(true, false)
				if shape is ConvexPolygonShape3D:
					var pts := (shape as ConvexPolygonShape3D).get_points()
					if not pts.is_empty():
						_convex_disk_cache[key] = pts
						_convex_cache_dirty = true
		if shape == null:
			return
		_shape_cache[key] = shape
	var body := StaticBody3D.new()
	body.name = src.name.replace("-", "_") + "_body"
	body.collision_layer = 1
	body.collision_mask = 1
	# Single, fixed shapes need no editable CollisionShape3D node. Register
	# directly to avoid generating a debug wireframe for ~2M triangles.
	body.shape_owner_add_shape(body.create_shape_owner(body), shape)
	body.transform = src.transform
	src.add_sibling(body)
	if not use_trimesh and not keep_visible:
		src.visible = false
	bodies_created += 1


## Scatter conifers are MultiMesh crowns + trunks with no collision.  Give the
## thick trunk instances a solid cylinder collider so the drone cannot fly
## through them; leaf/needle crowns and low foliage stay non-solid.
func _add_scatter_trunk_colliders() -> void:
	var scatter := get_node_or_null("ScatterMultiMesh")
	if scatter == null:
		return
	var trunk_protos: Array[String] = ["pine_tall", "pine_mid", "pine_slim", "fir_dense",
			"dead_tree_trunk", "dead_tree_trunk_02"]
	var added := 0
	for ch in scatter.get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var mmi := ch as MultiMeshInstance3D
		var nm := String(mmi.name)
		if not nm.begins_with("mm_"):
			continue
		if scatter.get_node_or_null(nm + "_trunk_col") != null:
			continue
		var is_rich_dec := nm.begins_with("mm_rich_dec_") and "_T_" in nm
		var is_rich := nm.begins_with("mm_rich_")
		var proto := ""
		if not is_rich_dec:
			for p in trunk_protos:
				if nm.contains("_" + p + "_"):
					proto = p
					break
			if proto.is_empty():
				continue
			# Conifer prototypes export crown (p0) and trunk (p1) meshes separately.
			if proto != "dead_tree_trunk" and proto != "dead_tree_trunk_02" \
					and not nm.ends_with("_p1"):
				continue
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null:
			continue
		var aabb := mm.mesh.get_aabb()
		var body := StaticBody3D.new()
		body.name = nm + "_trunk_col"
		body.collision_layer = 1
		body.collision_mask = 1
		body.transform = mmi.transform
		var indices := PackedInt32Array()
		var cached_meta: Variant = mmi.get_meta("instance_transforms", null)
		var cached_list: Array = cached_meta if cached_meta is Array else []
		for i in range(mm.instance_count):
			var xf: Transform3D = cached_list[i] if i < cached_list.size() else mm.get_instance_transform(i)
			if xf.basis.x.length_squared() < 0.0001:
				continue
			if is_rich:
				var wp := mmi.position + xf.origin
				if absf(wp.x) > 340.0 or absf(wp.z) > 340.0:
					continue
			indices.append(i)
			var s := xf.basis.get_scale().y
			var sx := maxf(xf.basis.get_scale().x, xf.basis.get_scale().z)
			var h: float
			var radius: float
			if is_rich_dec:
				# Broadleaf oak trunk mesh includes spreading upper boughs; keep the
				# solid collider tight to the central stem so branches don't act as invisible walls.
				h = clampf(aabb.size.y * s * 0.62, 2.2, 8.5)
				radius = clampf(0.28 * sx, 0.16, 0.55)
			else:
				h = clampf(aabb.size.y * s, 1.2, 18.0)
				radius = clampf(maxf(aabb.size.x, aabb.size.z) * 0.5 * s * 0.72, 0.12, 1.1)
			var rq := roundi(radius * 20.0)
			var hq := roundi(h * 2.0)
			var q_radius := float(rq) / 20.0
			var q_h := float(hq) / 2.0
			var cyl_key := "%d|%d" % [rq, hq]
			var cyl: CylinderShape3D = _trunk_cyl_cache.get(cyl_key, null) as CylinderShape3D
			if cyl == null:
				cyl = CylinderShape3D.new()
				cyl.radius = q_radius
				cyl.height = q_h
				_trunk_cyl_cache[cyl_key] = cyl
			var cs := CollisionShape3D.new()
			cs.shape = cyl
			cs.position = Vector3(xf.origin.x, xf.origin.y + q_h * 0.5, xf.origin.z)
			body.add_child(cs)
			added += 1
		if is_rich and mmi.has_meta("instance_transforms"):
			mmi.remove_meta("instance_transforms")
		if body.get_child_count() == 0:
			body.free()
		else:
			scatter.add_child(body)
			var crown: MultiMeshInstance3D = null
			if nm.ends_with("_p1"):
				crown = scatter.get_node_or_null(nm.trim_suffix("_p1") + "_p0")
			elif is_rich_dec:
				crown = scatter.get_node_or_null(nm.replace("_T_", "_L_"))
			preload("res://combat/field_breakage.gd").register(body, mmi, crown, indices)
	print("[LIS] solid trunk colliders: %d" % added)


## Godot imports structures.glb's -colonly meshes as anonymous sibling bodies.
## They still use the original coordinates, while the visible mill, bridges and
## towers have moved. Each visible mesh gets its own exact collider below.
func _prepare_imported_bodies() -> int:
	var structures := get_node_or_null("Structures")
	var terrain := get_node_or_null("Terrain")
	var kept := 0
	for node in find_children("*", "StaticBody3D", true, false):
		var body := node as StaticBody3D
		if body.get_parent() == structures and String(body.name).begins_with("@StaticBody3D@") \
				and body.get_index() > 0 and body.get_child_count() == 1:
			var src := structures.get_child(body.get_index() - 1) as MeshInstance3D
			var cs := body.get_child(0) as CollisionShape3D
			if src and src.mesh and cs and cs.shape is ConcavePolygonShape3D:
				body.collision_layer = 0
				body.collision_mask = 0
				body.queue_free()
				continue
		# Only imported shapes need normalization. Runtime trimeshes are already
		# double-sided, and destructible sections manage their own extra layer.
		body.collision_layer = 1
		if terrain != null and terrain.is_ancestor_of(body):
			body.collision_layer |= LisWaterMask.TERRAIN_LAYER
		body.collision_mask = 1
		for child in body.get_children():
			if child is CollisionShape3D and child.shape is ConcavePolygonShape3D:
				child.shape.backface_collision = true
		kept += 1
	return kept
