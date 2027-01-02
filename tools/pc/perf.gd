extends RefCounted

## Windows PC-only GPU-tier helper.
## Never loaded by iOS/Mobile builds (excluded from iOS export via tools/**).
## Works cleanly WITH Graphics, QualityManager and the unified PerformanceGovernor
## instead of fighting or silently overriding user settings.
##
## Responsibilities:
##   - Adapt Menu / Hangar / Workshop SubViewport scale to actual physical window
##     pixels (eliminates 2.25x 1080p->720p supersampling waste on iGPUs while
##     keeping crisp native sharpness on 1080p / 1440p / 4K displays).
##   - Disable mobile touch controls on PC and flush all configs on clean exit.
##   - Ensure static MultiMeshes disable physics interpolation and occlusion culling
##     is active without using destructive 70m/175m hard pop-in hacks.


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


## Computes the true physical-to-logical pixel ratio for a SubViewport stretched
## inside a canvas_items root window (e.g. 1280x720 window over 1920x1080 canvas
## -> 0.667, so rendering SubViewport at 0.67 gives 1:1 physical pixels without
## wasting 2.25x GPU fillrate!).
static func compute_physical_subviewport_scale(vp: SubViewport, quality_mult: float = 1.0) -> float:
	if vp == null or not is_instance_valid(vp):
		return 1.0
	var tree := vp.get_tree()
	if tree == null or tree.root == null:
		return clampf(quality_mult, 0.5, 1.0)
	var win := tree.root
	var phys_sz := Vector2(win.size)
	var vp_sz := Vector2(vp.size)
	if vp_sz.x < 100.0 or vp_sz.y < 100.0:
		vp_sz = win.get_visible_rect().size
	if phys_sz.x < 100.0 or vp_sz.x < 100.0:
		return clampf(quality_mult, 0.5, 1.0)
	var phys_ratio := clampf(minf(phys_sz.x / vp_sz.x, phys_sz.y / vp_sz.y), 0.50, 1.0)
	return clampf(phys_ratio * quality_mult, 0.50, 1.0)


static func tune_menu_viewport(vp: SubViewport) -> void:
	if vp == null or not is_instance_valid(vp):
		return
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for mmi in vp.find_children("*", "MultiMeshInstance3D", true, false):
		(mmi as Node).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var igpu := is_integrated_gpu()
	var q := QualityManager.level()
	var q_mult := 0.90 if (igpu and q == QualityManager.Level.LOW) else 1.0
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = compute_physical_subviewport_scale(vp, q_mult)
	if not igpu:
		return
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= QualityManager.Level.MEDIUM \
			else Viewport.SCREEN_SPACE_AA_DISABLED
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


static func tune_workshop_preview(preview: Node) -> void:
	if preview == null or not is_instance_valid(preview):
		return
	var vp := preview.get("_sub_viewport") as SubViewport
	if vp == null or not is_instance_valid(vp):
		vp = preview.get_node_or_null("SubViewport") as SubViewport
	if vp == null:
		return
	vp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var igpu := is_integrated_gpu()
	var q := QualityManager.level()
	# Match SubViewport internal resolution to actual visible physical pixels so
	# 720p windows never supersample 1920x1080 (2.25x wasted shading on Violet Storm).
	var q_mult := 0.88 if (igpu and q == QualityManager.Level.LOW) else (0.96 if igpu else 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = compute_physical_subviewport_scale(vp, q_mult)
	if not igpu:
		return
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q >= QualityManager.Level.MEDIUM \
			else Viewport.SCREEN_SPACE_AA_DISABLED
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


static func tune_flight_level(level: Node, _map_id: String = "") -> void:
	disable_pc_touch_controls()
	if level == null or not is_instance_valid(level):
		return
	var vp := level.get_viewport()
	if vp != null:
		vp.use_occlusion_culling = true
	# Ensure every static MultiMesh disables physics interpolation (clean logs, zero overhead).
	for node in level.find_children("*", "MultiMeshInstance3D", true, false):
		(node as Node).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Re-apply authoritative QualityManager settings (which respect every PC profile
	# and custom Graphics UI option, plus configure the unified PerformanceGovernor).
	QualityManager.apply_to_scene(level)
