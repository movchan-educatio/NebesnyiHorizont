extends RefCounted

## Windows PC-only GPU-tier performance optimization helper.
## Never loaded by iOS/Mobile builds (excluded from iOS export via tools/**).
## Keeps dedicated GPUs (NVIDIA RTX/GTX, AMD RX, Intel Arc) at full desktop
## visual fidelity while tuning Forward+ on integrated GPUs (Intel UHD/HD/Iris,
## integrated Radeon/Vega) to sustain stable 60 FPS across Menu, Workshop and
## all four maps.

const PerfGovernorScript := preload("res://scripts/util/performance_governor.gd")
const MERGE_CELL_SIZE := 160.0


class BilinearGovernor extends PerformanceGovernor:
	func _apply_scale() -> void:
		var vp := get_viewport()
		if vp == null:
			return
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = _scale if _scale < 0.999 else 1.0


static func is_integrated_gpu() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if Graphics != null and Graphics.has_method("_is_dedicated_gpu") and bool(Graphics.call("_is_dedicated_gpu")):
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if adapter.is_empty():
		return false
	return adapter.contains("intel") or adapter.contains("uhd") or adapter.contains("hd graphics") \
			or adapter.contains("iris") or adapter.contains("vega") or adapter.contains("llvmpipe") \
			or adapter.contains("swiftshader") or adapter.contains("microsoft basic") \
			or (adapter.contains("radeon") and not adapter.contains("rx"))


static func disable_pc_touch_controls() -> void:
	if OS.has_environment("TOUCH_CONTROLS") or OS.has_environment("MOBILE_UI"):
		return
	if TouchControls != null:
		TouchControls.touch_mode = false
		TouchControls.set_enabled(false)


static func flush_all_settings() -> void:
	if Global != null:
		if not DirAccess.dir_exists_absolute(Global.config_dir):
			DirAccess.make_dir_recursive_absolute(Global.config_dir)
		Global.save_menu_settings()
	if QuadSettings != null:
		QuadSettings.save_quad_settings()
	if Graphics != null:
		Graphics.save_graphics_settings()
	if GameSettings != null:
		GameSettings.save_hud_config()
	if Audio != null:
		Audio.save_audio_settings()


static func tune_menu_viewport(vp: SubViewport) -> void:
	if vp == null or not is_instance_valid(vp):
		return
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not is_integrated_gpu():
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.65
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_2X
	vp.positional_shadow_atlas_size = 0
	for light in vp.find_children("*", "Light3D", true, false):
		(light as Light3D).shadow_enabled = false
	for we in vp.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env != null:
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.glow_enabled = false
			env.volumetric_fog_enabled = false
			env.ssr_enabled = false


static func tune_workshop_preview(preview: Node) -> void:
	if preview == null or not is_instance_valid(preview):
		return
	var vp := preview.get("_sub_viewport") as SubViewport
	if vp == null or not is_instance_valid(vp):
		vp = preview.get_node_or_null("SubViewport") as SubViewport
	if vp == null:
		return
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not is_integrated_gpu():
		return
	var q := QualityManager.level()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.58 if q == QualityManager.Level.LOW else (0.64 if q == QualityManager.Level.MEDIUM else 0.75)
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = false
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X
	vp.positional_shadow_atlas_size = 0
	for light in vp.find_children("*", "Light3D", true, false):
		(light as Light3D).shadow_enabled = false
	for we in vp.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env != null:
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.glow_enabled = false
			env.volumetric_fog_enabled = false
			env.ssr_enabled = false
	if preview.has_method("mark_dirty"):
		preview.call("mark_dirty", 6)


static func tune_flight_level(level: Node, map_id: String = "") -> void:
	disable_pc_touch_controls()
	if level == null or not is_instance_valid(level):
		return
	var resolved_id := map_id
	if resolved_id.is_empty():
		resolved_id = MapRegistry.map_id_from_scene_path(level.scene_file_path)
	var vp := level.get_viewport()
	if vp != null:
		vp.use_occlusion_culling = true
	if not is_integrated_gpu():
		return
	var q := QualityManager.level()
	var eco := QualityManager.is_eco_mode()
	var res_mult := clampf(float(Graphics.graphics_settings.get("resolution", "100")) / 100.0, 0.5, 1.0)

	var base_scale := 0.70
	var min_scale := 0.50
	var max_scale := 0.80
	var mesh_lod := 2.4
	var shadow_dist := 85.0
	var use_single_split := false
	match resolved_id:
		"lis_forest_freestyle":
			base_scale = 0.54 if q <= QualityManager.Level.MEDIUM else 0.62
			min_scale = 0.45
			max_scale = 0.72
			mesh_lod = 2.2
			shadow_dist = 52.0
			use_single_split = true
		"ruins":
			base_scale = 0.64 if q <= QualityManager.Level.MEDIUM else 0.72
			min_scale = 0.50
			max_scale = 0.78
			mesh_lod = 2.6
			shadow_dist = 82.0
		"airport":
			base_scale = 0.68 if q <= QualityManager.Level.MEDIUM else 0.76
			min_scale = 0.52
			max_scale = 0.80
			mesh_lod = 2.2
			shadow_dist = 88.0
		"oilrig":
			base_scale = 0.76 if q <= QualityManager.Level.MEDIUM else 0.85
			min_scale = 0.56
			max_scale = 0.88
			mesh_lod = 1.8
			shadow_dist = 105.0
	if eco:
		base_scale = minf(base_scale, 0.62)
		max_scale = minf(max_scale, 0.70)
	var init_scale := clampf(base_scale * res_mult, min_scale, max_scale)

	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = init_scale
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.msaa_2d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.use_taa = false
		vp.mesh_lod_threshold = mesh_lod
		vp.positional_shadow_atlas_size = 0 if (resolved_id == "lis_forest_freestyle" or q == QualityManager.Level.LOW) else 512

	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)

	# Disable expensive Forward+ screen-space compute passes on integrated GPUs.
	var envs: Array[Environment] = []
	for node in level.find_children("*", "WorldEnvironment", true, false):
		var we := node as WorldEnvironment
		if we != null and we.environment != null and not (we.get_parent() is SubViewport):
			envs.append(we.environment)
	if vp != null and vp.world_3d != null and vp.world_3d.environment != null:
		envs.append(vp.world_3d.environment)
	for env in envs:
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
		env.ssr_enabled = false
		env.sdfgi_enabled = false

	# Trim directional shadow cascades on integrated GPU (saves 2-4x scene passes).
	var primary_sun := level.get_node_or_null("Sun") as DirectionalLight3D
	for node in level.find_children("*", "DirectionalLight3D", true, false):
		var dl := node as DirectionalLight3D
		if dl == null or dl.get_parent() is SubViewport:
			continue
		if primary_sun == null:
			primary_sun = dl
		if dl == primary_sun:
			if not OS.has_environment("QA_NO_SHADOW"):
				dl.shadow_enabled = true
				dl.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if use_single_split \
						else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				dl.directional_shadow_max_distance = shadow_dist
				dl.directional_shadow_split_1 = 0.25
				dl.directional_shadow_fade_start = 0.80
				dl.directional_shadow_blend_splits = false
				dl.shadow_blur = 0.75
		else:
			dl.shadow_enabled = false

	match resolved_id:
		"lis_forest_freestyle":
			optimize_lis_scene(level)
		"ruins":
			_optimize_ruins_scene(level)
		"airport":
			_optimize_airport_scene(level)

	# Keep HUD native and crisp while adapting 3D scale to sustain 60 FPS
	# using Bilinear upscaling (avoids FSR1 compute pass overhead on Intel UHD).
	var existing_gov := level.find_child("PerformanceGovernor", true, false) as PerformanceGovernor
	if existing_gov != null and existing_gov.name != "PcPerfGovernor":
		existing_gov.set_process(false)
		existing_gov.adaptive = false
	var gov := level.get_node_or_null("PcPerfGovernor") as PerformanceGovernor
	if gov == null:
		gov = BilinearGovernor.new()
		gov.name = "PcPerfGovernor"
		level.add_child(gov)
	gov.configure({
		"target_fps": 45.0 if eco else 60.0,
		"scale_3d": init_scale,
		"min_scale": min_scale,
		"max_scale": max_scale,
		"adaptive": true,
		"mobile_profile": true,
		"scaling": "bilinear",
		"fsr_sharpness": 0.25,
	})
	gov.set("_warmup", 0.8)


static func optimize_lis_scene(root: Node) -> void:
	if root == null or not is_instance_valid(root) or not is_integrated_gpu():
		return
	var map_node := root if root.name == "LisFreestyleMap" else root.find_child("LisFreestyleMap", true, false)
	if map_node == null:
		return
	var scatter := map_node.get_node_or_null("ScatterMultiMesh") as Node3D
	var cur_scatter_count := scatter.get_child_count() if scatter != null else 0
	if int(map_node.get_meta("pc_lis_opt_count", -1)) == cur_scatter_count and cur_scatter_count > 0:
		return

	if scatter != null:
		_compact_lis_scatter(scatter)
		for ch in scatter.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			var mmi := ch as MultiMeshInstance3D
			var nm := String(mmi.name).to_lower()
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Trim costly foliage backlight lighting pass on integrated GPUs.
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				var msh := mmi.multimesh.mesh
				for si in range(msh.get_surface_count()):
					var smat := msh.surface_get_material(si) as BaseMaterial3D
					if smat != null and smat.backlight_enabled:
						smat.backlight_enabled = false
			if nm.begins_with("mm_ext_fir"):
				mmi.visibility_range_end = minf(mmi.visibility_range_end, 640.0)
				continue
			if nm.contains("boulder"):
				# boulder_01 has ~26k triangles per rock; tight range saves millions of tris.
				mmi.visibility_range_end = 70.0
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			elif nm.contains("rock_07") or nm.contains("rock_09") or nm.contains("rock_moss") or nm.begins_with("mm_pc_rock"):
				mmi.visibility_range_end = 85.0
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			elif nm.contains("grass"):
				mmi.visibility_range_end = 36.0
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			elif nm.contains("fern") or nm.contains("shrub") or nm.contains("stump") or nm.contains("root"):
				mmi.visibility_range_end = 58.0
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			elif nm.contains("dead_tree"):
				mmi.visibility_range_end = 105.0
				mmi.visibility_range_end_margin = 0.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			elif nm.contains("pine_") or nm.contains("fir_dense") or nm.contains("rich_dec") or nm.contains("rich_"):
				mmi.visibility_range_end = minf(mmi.visibility_range_end, 195.0)
				mmi.visibility_range_end_margin = 16.0
		map_node.set_meta("pc_lis_opt_count", scatter.get_child_count())

	# Drop full-terrain shadow proxy on integrated GPU (hills still shade from directional normal).
	var terr_shadows := map_node.get_node_or_null("TerrainShadows") as Node3D
	if terr_shadows != null:
		terr_shadows.visible = false

	var fg := map_node.get_node_or_null("FreestyleGeometry")
	if fg != null:
		for ch in fg.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var nm := String(mi.name)
			mi.visibility_range_end = 240.0 if nm.contains("DIVE") else 175.0
			mi.visibility_range_end_margin = 0.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var structs := map_node.get_node_or_null("Structures")
	if structs != null:
		for ch in structs.find_children("*", "MeshInstance3D", true, false):
			var mi := ch as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var ab := mi.mesh.get_aabb()
			if ab.size.length() < 16.0:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 260.0
			else:
				mi.visibility_range_end = 520.0


static func _compact_lis_scatter(scatter: Node3D) -> void:
	# Merge hundreds of tiny non-destructible clutter chunks (boulders, rocks,
	# grass, ferns, shrubs, stumps, roots) into compact 160 m spatial cells.
	# Leaves mm_ext_fir_* and destructible tree trunk/crown pairs untouched.
	var groups: Dictionary = {}
	var to_free: Array[MultiMeshInstance3D] = []
	for ch in scatter.get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var mmi := ch as MultiMeshInstance3D
		if mmi.get_child_count() > 0 or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mm := mmi.multimesh
		if mm.instance_count <= 0 or mm.use_colors or mm.use_custom_data:
			continue
		var nm := String(mmi.name).to_lower()
		var is_clutter := nm.contains("boulder") or nm.contains("rock_07") or nm.contains("rock_09") \
				or nm.contains("rock_moss") or nm.contains("grass") or nm.contains("fern") \
				or nm.contains("shrub") or nm.contains("stump") or nm.contains("pine_roots")
		if not is_clutter:
			continue
		var tag := "boulder" if nm.contains("boulder") else (
			"grass" if nm.contains("grass") else (
			"rock" if nm.contains("rock") else "fern"))
		var cell := Vector2i(floori(mmi.position.x / MERGE_CELL_SIZE), floori(mmi.position.z / MERGE_CELL_SIZE))
		var gkey := "%s|%d|%d|%d|%d" % [
			tag, mm.mesh.get_instance_id(),
			mmi.material_override.get_instance_id() if mmi.material_override != null else 0,
			cell.x, cell.y
		]
		if not groups.has(gkey):
			groups[gkey] = {
				"tag": tag,
				"mesh": mm.mesh,
				"mat": mmi.material_override,
				"cell": cell,
				"xfs": [] as Array[Transform3D],
			}
		var xfs: Array[Transform3D] = groups[gkey]["xfs"]
		for i in range(mm.instance_count):
			var xf := mm.get_instance_transform(i)
			xfs.append(Transform3D(xf.basis, mmi.position + xf.origin))
		to_free.append(mmi)

	if to_free.size() <= groups.size():
		return
	for mmi in to_free:
		mmi.queue_free()
	var idx := 0
	for gkey in groups.keys():
		var g: Dictionary = groups[gkey]
		var xfs: Array[Transform3D] = g["xfs"]
		if xfs.is_empty():
			continue
		var center := Vector3.ZERO
		for xf in xfs:
			center += xf.origin
		center /= float(xfs.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = g["mesh"] as Mesh
		mm.instance_count = xfs.size()
		for i in range(xfs.size()):
			var xf := xfs[i]
			mm.set_instance_transform(i, Transform3D(xf.basis, xf.origin - center))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "mm_pc_%s_%d" % [String(g["tag"]), idx]
		idx += 1
		mmi.multimesh = mm
		if g["mat"] != null:
			mmi.material_override = g["mat"] as Material
		mmi.position = center
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scatter.add_child(mmi)


static func _optimize_ruins_scene(level: Node) -> void:
	for node in level.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null:
			continue
		var nm := String(mmi.name).to_lower()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm.contains("grass") or nm.contains("tuft") or nm.contains("weed"):
			mmi.visibility_range_end = minf(mmi.visibility_range_end, 55.0) if mmi.visibility_range_end > 0.0 else 55.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		elif nm.contains("rubble") or nm.contains("debris") or nm.contains("tyre") or nm.contains("barrel") or nm.contains("crate"):
			mmi.visibility_range_end = minf(mmi.visibility_range_end, 160.0) if mmi.visibility_range_end > 0.0 else 160.0
	for node in level.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.get_parent() is SubViewport:
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


static func _optimize_airport_scene(level: Node) -> void:
	for node in level.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		if mmi == null:
			continue
		var nm := String(mmi.name).to_lower()
		if nm.begins_with("airportsteppegrass"):
			mmi.visibility_range_end = 58.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		elif nm.begins_with("airportapron_") and not nm.contains("container") and not nm.contains("mast"):
			mmi.visibility_range_end = minf(mmi.visibility_range_end, 220.0) if mmi.visibility_range_end > 0.0 else 220.0
		if nm.begins_with("airporttree_") or nm.begins_with("airportapron_") or nm.begins_with("airportperimeter"):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
