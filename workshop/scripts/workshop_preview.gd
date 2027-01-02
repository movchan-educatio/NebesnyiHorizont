class_name WorkshopPreview
extends SubViewportContainer

## Isolated 3D preview container (`WorkshopPreview`) for DRONE WORKSHOP.
## Runs zero flight physics, AI, or combat logic while rendering a real-time
## studio turntable with:
##   - Orbital camera (360° + inertia + pinch-zoom + 8 quick angles + zone autofocus)
##   - 5 lighting presets via WorkshopEnvironment (STUDIO/DAYLIGHT/SUNSET/NIGHT/OUTDOOR)
##   - Accurate ray-vs-mesh 3D part clicking without PhysicsBody overhead
##   - Subtle Fresnel rim highlighting that preserves the real color/PBR finish
##   - 4 propeller spin preview modes (Stopped / Slow / Idle / High Speed)
##   - QualityManager LOW/MEDIUM/HIGH scaling and full VRAM cleanup on exit

signal drone_loaded(preset_index: int, classification: Dictionary)
signal part_clicked(zone_id: String, mesh_name: String, is_protected: bool)
signal surface_clicked(hit: Dictionary)
signal spin_mode_changed(spin_mode: int)
signal exploded_view_changed(enabled: bool)

enum SpinMode {
	STOPPED = 0,
	SLOW = 1,
	IDLE = 2,
	HIGH_SPEED = 3,
}

const SPIN_RPMS := {
	SpinMode.STOPPED: 0.0,
	SpinMode.SLOW: 85.0,
	SpinMode.IDLE: 260.0,
	SpinMode.HIGH_SPEED: 780.0,
}

const TARGET_DISPLAY_SIZE := 1.05
const CLICK_MAX_DRAG_PX := 9.0
const CLICK_MAX_TIME_MS := 380

const HIGHLIGHT_SHADER: Shader = preload("res://workshop/shaders/workshop_highlight.gdshader")
const WorkshopEnvScene: PackedScene = preload("res://workshop/scenes/workshop_environment.tscn")
const WorkshopEnvironmentScript = preload("res://workshop/scripts/workshop_environment.gd")
const WorkshopCameraScript = preload("res://workshop/scripts/workshop_camera.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const ExplodedViewScript = preload("res://workshop/scripts/workshop_exploded_view.gd")

var _sub_viewport: SubViewport = null
var _studio_env: WorkshopEnvironmentScript = null
var _camera: WorkshopCameraScript = null
var _drone_root: Node3D = null
var _current_model: Node3D = null

var _preset_index: int = -1
var _classification: Dictionary = {}
var _model_bounds: AABB = AABB()
var _active_config: ConfigScript = null
var _live_sticker_uid: String = ""
var _applied_parts_sig: String = ""
var _tuning_spec: Dictionary = {}
var _applied_led_sig: String = ""
var _quality_level: int = -1
var _surface_pick_no_focus: bool = false

# Highlight state (preserves original material_overlay on every mesh)
var _highlight_mat_normal: ShaderMaterial = null
var _highlight_mat_protected: ShaderMaterial = null
var _highlighted_overlays: Dictionary = {} # MeshInstance3D -> original Material (or null)
var _highlight_enabled: bool = true
var _active_highlight_zones: Array[String] = []

# Propeller spin state (smooth brushless spool-up & aerodynamic coast-down)
var _spin_mode: int = SpinMode.IDLE
var _current_rpm: float = 260.0
var _blur_disks: Array[MeshInstance3D] = []
var _exploded_view: ExplodedViewScript = ExplodedViewScript.new()

# Smart idle render throttling (Section 24: never re-render static 3D preview unnecessarily)
var _idle_sleep_enabled: bool = true
var _dirty_frames: int = 12
var _preview_sleeping: bool = false
var _animated_leds_active: bool = false
var _swap_tween: Tween = null
var _model_base_scale: Vector3 = Vector3.ONE

# Mesh triangle cache for instant 3D click picking (cleared when model switches)
var _mesh_faces_cache: Dictionary = {} # instance_id -> PackedVector3Array

# Pointer tracking to distinguish a click/tap from an orbit drag
var _press_pos: Vector2 = Vector2.ZERO
var _press_time_ms: int = 0
var _press_dragged: bool = false
var _pointer_down: bool = false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK
	_ensure_scene_rig()
	apply_quality_settings()
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)
	if not resized.is_connected(_on_container_resized):
		resized.connect(_on_container_resized)


func _ensure_scene_rig() -> void:
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		return

	_sub_viewport = get_node_or_null("SubViewport") as SubViewport
	if _sub_viewport == null:
		_sub_viewport = SubViewport.new()
		_sub_viewport.name = "SubViewport"
		add_child(_sub_viewport)

	_sub_viewport.own_world_3d = true
	_sub_viewport.transparent_bg = false
	_sub_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_sub_viewport.handle_input_locally = false
	_sub_viewport.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE

	_studio_env = _sub_viewport.get_node_or_null("WorkshopEnvironment") as WorkshopEnvironmentScript
	if _studio_env == null:
		_studio_env = WorkshopEnvScene.instantiate() as WorkshopEnvironmentScript
		_studio_env.name = "WorkshopEnvironment"
		_sub_viewport.add_child(_studio_env)

	_camera = _sub_viewport.get_node_or_null("WorkshopCamera") as WorkshopCameraScript
	if _camera == null:
		_camera = WorkshopCameraScript.new()
		_camera.name = "WorkshopCamera"
		_sub_viewport.add_child(_camera)

	if not _camera.camera_activity.is_connected(_on_camera_activity):
		_camera.camera_activity.connect(_on_camera_activity)
	if not _studio_env.lighting_mode_changed.is_connected(_on_env_lighting_changed):
		_studio_env.lighting_mode_changed.connect(_on_env_lighting_changed)
	if not _studio_env.environment_style_changed.is_connected(_on_env_lighting_changed):
		_studio_env.environment_style_changed.connect(_on_env_lighting_changed)

	_drone_root = _sub_viewport.get_node_or_null("DroneRoot") as Node3D
	if _drone_root == null:
		_drone_root = Node3D.new()
		_drone_root.name = "DroneRoot"
		_sub_viewport.add_child(_drone_root)

	_highlight_mat_normal = ShaderMaterial.new()
	_highlight_mat_normal.shader = HIGHLIGHT_SHADER
	_highlight_mat_normal.set_shader_parameter("highlight_color", ThemeTokens.accent())
	_highlight_mat_normal.set_shader_parameter("rim_power", 2.5)
	_highlight_mat_normal.set_shader_parameter("intensity", 0.62)

	_highlight_mat_protected = ShaderMaterial.new()
	_highlight_mat_protected.shader = HIGHLIGHT_SHADER
	_highlight_mat_protected.set_shader_parameter("highlight_color", ThemeTokens.warning())
	_highlight_mat_protected.set_shader_parameter("rim_power", 2.4)
	_highlight_mat_protected.set_shader_parameter("intensity", 0.58)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _sub_viewport != null and is_instance_valid(_sub_viewport):
		if is_visible_in_tree():
			mark_dirty(8)
		else:
			_preview_sleeping = true
			_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_camera_activity() -> void:
	mark_dirty(6)


func _on_env_lighting_changed(_mode_id: String) -> void:
	mark_dirty(10)


## Wakes the 3D SubViewport for at least `frames` render ticks whenever visual state changes.
func mark_dirty(frames: int = 8) -> void:
	_dirty_frames = maxi(_dirty_frames, frames)
	_preview_sleeping = false
	if _sub_viewport != null and is_instance_valid(_sub_viewport) and is_visible_in_tree():
		if _sub_viewport.render_target_update_mode != SubViewport.UPDATE_WHEN_VISIBLE:
			_sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func set_idle_sleep_enabled(enabled: bool) -> void:
	_idle_sleep_enabled = enabled
	if not enabled:
		mark_dirty(8)


func is_preview_sleeping() -> bool:
	return _preview_sleeping


func get_current_rpm() -> float:
	return _current_rpm


func get_normalized_rpm() -> float:
	return clampf(_current_rpm / maxf(float(SPIN_RPMS[SpinMode.HIGH_SPEED]), 1.0), 0.0, 1.0)


func get_preview_stats() -> Dictionary:
	return {
		"quality_level": _quality_level,
		"scaling_3d_scale": _sub_viewport.scaling_3d_scale if _sub_viewport != null else 1.0,
		"msaa_3d": _sub_viewport.msaa_3d if _sub_viewport != null else Viewport.MSAA_DISABLED,
		"active_lights": _studio_env.get_active_light_count() if _studio_env != null else 0,
		"preview_sleeping": _preview_sleeping,
		"current_rpm": _current_rpm,
		"animated_leds": _animated_leds_active,
	}


func _exit_tree() -> void:
	release_resources()


func release_resources() -> void:
	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()
	_swap_tween = null
	_exploded_view.clear()
	clear_highlight()
	_mesh_faces_cache.clear()
	_blur_disks.clear()
	_classification.clear()
	_active_config = null
	if _current_model != null and is_instance_valid(_current_model):
		_clear_model_meta_refs(_current_model)
		_current_model.queue_free()
	_current_model = null
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_preview_sleeping = true
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


static func _clear_model_meta_refs(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	for mk in ["workshop_mat_snapshot", "workshop_paint_basis", "workshop_live_mats", "workshop_blur_snapshot",
			"workshop_native_led_orig", "workshop_hardpoints", "workshop_drone_space"]:
		if model.has_meta(mk):
			model.remove_meta(mk)


func get_studio_environment() -> WorkshopEnvironmentScript:
	_ensure_scene_rig()
	return _studio_env


func get_workshop_camera() -> WorkshopCameraScript:
	_ensure_scene_rig()
	return _camera


func get_current_model() -> Node3D:
	return _current_model


func get_preset_index() -> int:
	return _preset_index


func get_classification() -> Dictionary:
	return _classification


func get_hardpoints() -> Dictionary:
	if _current_model == null or not is_instance_valid(_current_model):
		return {}
	return PartsManager.measure_hardpoints(_current_model, _preset_index)


func _is_integrated_gpu() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if adapter.is_empty():
		return false
	return adapter.contains("intel") or adapter.contains("uhd") or adapter.contains("hd graphics") \
			or adapter.contains("iris") or adapter.contains("vega") or adapter.contains("llvmpipe") \
			or adapter.contains("swiftshader") or adapter.contains("microsoft basic") \
			or (adapter.contains("radeon") and not adapter.contains("rx"))


func _compute_physical_scale(base_scale: float) -> float:
	if _sub_viewport == null or not is_instance_valid(_sub_viewport):
		return base_scale
	var tree := get_tree()
	if tree == null or tree.root == null:
		return base_scale
	var win_sz := Vector2(tree.root.size)
	var vp_sz := Vector2(_sub_viewport.size)
	if vp_sz.x < 100.0 or vp_sz.y < 100.0:
		vp_sz = tree.root.get_visible_rect().size
	if win_sz.x < 100.0 or vp_sz.x < 100.0:
		return base_scale
	# Avoid 2.25x supersampling when a 1920x1080 logical SubViewport is shown inside a 1280x720 window.
	var phys_ratio := clampf(minf(win_sz.x / vp_sz.x, win_sz.y / vp_sz.y), 0.50, 1.0)
	return clampf(phys_ratio * base_scale, 0.50, 1.0)


func apply_quality_settings(level_override: int = -1) -> void:
	_ensure_scene_rig()
	var lvl := QualityManager.level() if level_override < 0 else clampi(level_override, QualityManager.Level.LOW, QualityManager.Level.HIGH)
	_quality_level = lvl
	var mobile := QualityManager.is_mobile_renderer()
	var eco := QualityManager.is_eco_mode()
	var igpu := (not mobile) and _is_integrated_gpu()

	if _studio_env != null:
		_studio_env.apply_quality_level(lvl)

	match lvl:
		QualityManager.Level.LOW:
			_sub_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			_sub_viewport.scaling_3d_scale = _compute_physical_scale(0.67 if (mobile or eco) else 0.85)
			_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
			_sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			_sub_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_2X
			_sub_viewport.mesh_lod_threshold = 1.6
			_sub_viewport.positional_shadow_atlas_size = 0
		QualityManager.Level.MEDIUM:
			_sub_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if (mobile or igpu) else QualityManager.scaling_mode()
			_sub_viewport.scaling_3d_scale = _compute_physical_scale(0.85 if mobile else (0.94 if igpu else 1.0))
			_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED if (mobile or igpu) else Viewport.MSAA_2X
			_sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if not mobile else Viewport.SCREEN_SPACE_AA_DISABLED
			_sub_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if (mobile or igpu) else Viewport.ANISOTROPY_8X
			_sub_viewport.mesh_lod_threshold = 1.0
			_sub_viewport.positional_shadow_atlas_size = 0 if igpu else 1024
		_:
			_sub_viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			_sub_viewport.scaling_3d_scale = _compute_physical_scale(0.94 if mobile else 1.0)
			_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED if igpu else (Viewport.MSAA_2X if mobile else Viewport.MSAA_4X)
			_sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if not mobile else Viewport.SCREEN_SPACE_AA_DISABLED
			_sub_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_8X if (mobile or igpu) else Viewport.ANISOTROPY_16X
			_sub_viewport.mesh_lod_threshold = 0.75
			_sub_viewport.positional_shadow_atlas_size = 1024 if igpu else 2048

	mark_dirty(10)
	if _current_model != null and is_instance_valid(_current_model) and _active_config != null:
		_applied_parts_sig = ""
		_applied_led_sig = ""
		apply_configuration(_active_config, _live_sticker_uid)


func load_drone(preset_index: int, snap_camera: bool = true) -> bool:
	_tuning_spec = {}
	_ensure_scene_rig()
	var idx := clampi(preset_index, 0, maxi(DroneCatalog.count() - 1, 0))
	_exploded_view.clear()
	clear_highlight()
	_mesh_faces_cache.clear()
	_blur_disks.clear()

	if _swap_tween != null and _swap_tween.is_valid():
		_swap_tween.kill()
	_swap_tween = null

	if _current_model != null and is_instance_valid(_current_model):
		_clear_model_meta_refs(_current_model)
		_drone_root.remove_child(_current_model)
		_current_model.queue_free()
		_current_model = null

	var prefer_hq := true
	var prev_suppress := CustomizationScript.suppress_auto_apply
	CustomizationScript.suppress_auto_apply = true
	var model := DroneCatalog.attach_model(_drone_root, idx, prefer_hq)
	CustomizationScript.suppress_auto_apply = prev_suppress
	if model == null:
		return false

	_current_model = model
	_preset_index = idx
	_current_model.set_meta("preset_index", idx)

	var mounted := model.has_node("MountedWeaponVisual")
	DroneCatalog.apply_ufds_fpv_visibility(model, idx, Vector3.ZERO, true, not mounted, mounted)

	# Normalize scale so every drone (3" whoop to 2.8m hex) centers cleanly at y=0
	_model_bounds = MenuUI.fit_preview_model(_current_model, TARGET_DISPLAY_SIZE, 0.0)
	_current_model.force_update_transform()
	if _model_bounds.size.length_squared() < 0.0001:
		_model_bounds = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 0.25, 0.8))
	_model_base_scale = _current_model.scale

	_collect_blur_disks()
	_update_blur_disks_visibility()
	_classification = PartClassifier.classify_model(_current_model, idx)
	MaterialManager.ensure_model_snapshot(_current_model, _classification, true)
	PartsManager.measure_hardpoints(_current_model, idx)
	_exploded_view.capture_model(_current_model, _classification)
	_active_config = null
	_applied_parts_sig = ""
	_applied_led_sig = ""
	_animated_leds_active = false

	# Smooth non-blocking 180ms model swap settle when switching drones interactively
	if not snap_camera and is_inside_tree() and DisplayServer.get_name() != "headless":
		_current_model.scale = _model_base_scale * 0.94
		_swap_tween = create_tween()
		_swap_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_swap_tween.tween_property(_current_model, "scale", _model_base_scale, 0.18)

	if _studio_env != null:
		_studio_env.fit_floor_to_bounds(_model_bounds)
	if _camera != null:
		_update_fpv_camera_pose()
		_camera.portrait = WorkshopCameraScript.PORTRAITS.get(idx, Vector4(WorkshopCameraScript.DEFAULT_FOV, 1.0, 0.58, 0.445))
		_camera.fit_to_bounds(_model_bounds, snap_camera)

	mark_dirty(12)
	drone_loaded.emit(_preset_index, _classification)
	return true


## Keep the engineering overlay separate from cosmetic edits and undo history.
func preview_tuning(spec: Dictionary) -> void:
	var active := spec if spec.get("enabled", false) else {}
	if _tuning_spec == active:
		return
	_tuning_spec = active.duplicate()
	apply_configuration(_active_config, _live_sticker_uid)


## Applies a live DroneConfiguration (modular parts, LEDs, paint, PBR materials,
## liveries & stickers) to the previewed drone.
func apply_configuration(config: ConfigScript, live_sticker_uid: String = "") -> void:
	_active_config = config
	_live_sticker_uid = live_sticker_uid
	if _current_model == null or not is_instance_valid(_current_model) or config == null:
		return

	var q_tier := QualityManager.level() if _quality_level < 0 else _quality_level
	var parts_dict := config.get_parts()
	var led_dict := config.get_lighting()
	var parts_sig := JSON.stringify([parts_dict, _tuning_spec])
	var led_sig := JSON.stringify(led_dict)

	var need_parts_rebuild := (parts_sig != _applied_parts_sig or (config.has_custom_lighting() and not get_hardpoints().has("mounts"))) and (
		not _applied_parts_sig.is_empty() or not _tuning_spec.is_empty() or config.has_custom_parts() or config.has_custom_lighting()
	)
	var restore_explosion := need_parts_rebuild and _exploded_view.is_enabled()
	if need_parts_rebuild:
		var saved_hl := _active_highlight_zones.duplicate()
		_exploded_view.restore_rest_pose()
		clear_highlight()
		var res := PartsManager.apply_parts(_current_model, _preset_index, parts_dict, led_dict, q_tier, _tuning_spec)
		PartsManager.update_camera_tilt(_current_model, float(GameSettings.get_camera_tilt(_preset_index)))
		# Move the studio floor, preserving the airframe's fixed scale and rotation center.
		var current_scale := _current_model.scale
		_current_model.scale = _model_base_scale
		_current_model.force_update_transform()
		_model_bounds = MenuUI.preview_world_bounds(_current_model)
		_current_model.scale = current_scale
		if _studio_env != null:
			_studio_env.fit_floor_to_bounds(_model_bounds)
		if not restore_explosion:
			_camera.update_bounds(_model_bounds)
		if res.has("classification"):
			_classification = res["classification"] as Dictionary
		_mesh_faces_cache.clear()
		_collect_blur_disks()
		_update_blur_disks_visibility()
		_exploded_view.capture_model(_current_model, _classification)
		_applied_parts_sig = parts_sig
		_applied_led_sig = led_sig
		if not saved_hl.is_empty():
			highlight_zones(saved_hl)
	elif led_sig != _applied_led_sig and (not _applied_led_sig.is_empty() or config.has_custom_lighting()):
		var hp := PartsManager.measure_hardpoints(_current_model, _preset_index)
		LEDController.apply_lighting(_current_model, _classification, hp, led_dict, q_tier)
		_applied_led_sig = led_sig
	else:
		if _applied_parts_sig.is_empty():
			_applied_parts_sig = parts_sig
		if _applied_led_sig.is_empty():
			_applied_led_sig = led_sig

	MaterialManager.apply_configuration(_current_model, _classification, config, q_tier, live_sticker_uid)
	var animated_scale := _current_model.scale
	_current_model.scale = _model_base_scale
	_studio_env.set_design(config,_current_model)
	_current_model.scale = animated_scale
	if restore_explosion:
		_exploded_view.set_enabled(true, true)
	_animated_leds_active = bool(led_dict.get("customized", false)) \
			and bool(led_dict.get("enabled", false)) \
			and (str(led_dict.get("mode", "static")) in ["breathing", "pulse", "wave", "rainbow", "alternating"])
	mark_dirty(8)


## Fast uniform-only paint update while dragging Color Picker sliders (< 0.15 ms).
## Automatically falls back to full `apply_configuration` if a mesh lacks a live ShaderMaterial.
func update_zone_colors_fast(config: ConfigScript) -> void:
	_active_config = config
	if _current_model == null or not is_instance_valid(_current_model) or config == null:
		return
	if MaterialManager.update_zone_colors_fast(_current_model, _classification, config):
		mark_dirty(4)
	else:
		apply_configuration(config, _live_sticker_uid)


## Ultra-fast uniform-only live update while dragging a sticker in the Sticker Editor.
func update_live_sticker_fast(sticker: Dictionary) -> void:
	if _current_model == null or not is_instance_valid(_current_model):
		return
	MaterialManager.update_live_sticker_fast(_current_model, sticker, _quality_level)
	mark_dirty(4)


func set_surface_pick_no_focus(enabled: bool) -> void:
	_surface_pick_no_focus = enabled


func focus_sticker_face(face_id: int) -> void:
	if _camera == null:
		return
	clear_highlight()
	_camera.set_quick_view(StickerManager.get_camera_view_for_face(face_id))


func sample_zone_color(zone_id: String, mesh_name: String = "") -> Color:
	return MaterialManager.sample_effective_color(_current_model, _classification, _active_config, zone_id, mesh_name)


func _collect_blur_disks() -> void:
	_blur_disks.clear()
	if _current_model == null or not is_instance_valid(_current_model):
		return
	for node in _current_model.find_children("FpvPropBlurDisk", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null:
			_blur_disks.append(mi)


func _update_blur_disks_visibility() -> void:
	var high_rpm := maxf(float(SPIN_RPMS[SpinMode.HIGH_SPEED]), 1.0)
	var blur_t := clampf((_current_rpm - 260.0) / (high_rpm - 260.0), 0.0, 1.0)
	var show_blur := (_spin_mode == SpinMode.HIGH_SPEED) or (blur_t > 0.14)
	var alpha_val := lerpf(0.14, 0.58, blur_t) if _spin_mode == SpinMode.HIGH_SPEED else lerpf(0.04, 0.58, blur_t)
	for disk in _blur_disks:
		if disk == null or not is_instance_valid(disk):
			continue
		disk.visible = show_blur
		if show_blur and disk.material_override is ShaderMaterial:
			var sm := disk.material_override as ShaderMaterial
			sm.set_shader_parameter("blur_alpha", alpha_val)
			sm.set_shader_parameter("rpm_norm", clampf(maxf(_current_rpm / high_rpm, 0.35 if _spin_mode == SpinMode.HIGH_SPEED else 0.0), 0.0, 1.0))


func _update_fpv_camera_pose() -> void:
	if _camera == null or _current_model == null or not is_instance_valid(_current_model):
		return
	var p := DroneCatalog.preset(_preset_index)
	var cam_local: Vector3 = p.get("fpv_cam_pos", Vector3(0.0, 0.05, -0.06))
	var tilt_deg := float(GameSettings.get_camera_tilt(_preset_index))
	var fpv_fov := float(p.get("fpv_fov", 104.0))
	# Place camera cleanly at the authored FPV lens position in workshop space
	# (slightly behind nose edge so spinning front props & frame corners stay visible in FPV view)
	var cam_world: Vector3 = _current_model.global_transform * cam_local
	var model_scale := _current_model.scale.length() / sqrt(3.0)
	var nudge := Vector3(0.0, 0.008 * model_scale, -0.012 * model_scale)
	_camera.set_fpv_pose(cam_world + nudge, tilt_deg, maxf(fpv_fov, 100.0))


func refresh_fpv_camera_tilt() -> void:
	if _current_model != null and is_instance_valid(_current_model):
		PartsManager.update_camera_tilt(_current_model, float(GameSettings.get_camera_tilt(_preset_index)))
	_update_fpv_camera_pose()


# ----------------------------------------------------------------- Propeller Spin
func get_spin_mode() -> int:
	return _spin_mode


# ----------------------------------------------------------------- Stage 8 Exploded View (ASSEMBLY)
func is_exploded_view() -> bool:
	return _exploded_view.is_enabled()


func get_exploded_factor() -> float:
	return _exploded_view.get_factor()


func set_exploded_view(enabled: bool, instant: bool = false) -> void:
	if _current_model == null or not is_instance_valid(_current_model):
		return
	var prev := _exploded_view.is_enabled()
	_exploded_view.set_enabled(enabled, instant)
	mark_dirty(16)
	if enabled and _camera != null:
		# Slightly pull back isometric view so the entire expanded assembly fits comfortably
		_camera.fit_to_bounds(_model_bounds.grow(_model_bounds.size.length() * 0.28), false)
	elif not enabled and prev and _camera != null:
		_camera.fit_to_bounds(_model_bounds, false)
	if prev != enabled or instant:
		exploded_view_changed.emit(enabled)


func toggle_exploded_view(instant: bool = false) -> bool:
	set_exploded_view(not _exploded_view.is_enabled(), instant)
	return _exploded_view.is_enabled()


func get_exploded_callouts(english: bool = false) -> Array[Dictionary]:
	if _camera == null or _sub_viewport == null:
		return []
	return _exploded_view.get_callout_anchors(_camera, size, Vector2(_sub_viewport.size), english)


## Captures a crisp clean 3D studio PNG directly from the SubViewport (zero HUD overlays!).
func capture_studio_image() -> Image:
	if DisplayServer.get_name() == "headless" or _sub_viewport == null or not is_instance_valid(_sub_viewport):
		return null
	mark_dirty(6)
	var tex := _sub_viewport.get_texture()
	if tex == null:
		return null
	return tex.get_image()


func set_spin_mode(mode: int, instant: bool = false) -> void:
	_spin_mode = clampi(mode, SpinMode.STOPPED, SpinMode.HIGH_SPEED)
	if instant:
		_current_rpm = float(SPIN_RPMS.get(_spin_mode, 0.0))
	_update_blur_disks_visibility()
	mark_dirty(10)
	spin_mode_changed.emit(_spin_mode)


func cycle_spin_mode() -> int:
	set_spin_mode((_spin_mode + 1) % 4)
	return _spin_mode


static func get_spin_mode_label(mode: int, english: bool = false) -> String:
	match mode:
		SpinMode.STOPPED:
			return "Stopped" if english else "Стоп"
		SpinMode.SLOW:
			return "Slow" if english else "Повільно"
		SpinMode.IDLE:
			return "Idle" if english else "Холостий"
		SpinMode.HIGH_SPEED:
			return "High RPM" if english else "Макс. оберти"
		_:
			return "Idle" if english else "Холостий"


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var target_rpm: float = float(SPIN_RPMS.get(_spin_mode, 0.0))
	var spinning := false
	if _current_model != null and is_instance_valid(_current_model):
		if absf(_current_rpm - target_rpm) > 0.35:
			# Brushless ESC spools up faster than aerodynamic coast-down
			var rate := 5.4 if target_rpm > _current_rpm else 2.8
			_current_rpm = lerpf(_current_rpm, target_rpm, 1.0 - exp(-rate * dt))
			if absf(_current_rpm - target_rpm) <= 0.45:
				_current_rpm = target_rpm
			_update_blur_disks_visibility()
		if _current_rpm > 0.4:
			spinning = true
			var rpms: Array = [_current_rpm, _current_rpm, _current_rpm, _current_rpm, _current_rpm, _current_rpm]
			DroneCatalog.animate_propellers(_current_model, dt, rpms)

	var explode_anim := _exploded_view.step(dt)

	# Smart Idle Render Throttling: freeze SubViewport when completely static to save mobile GPU/battery
	if _sub_viewport != null and is_instance_valid(_sub_viewport) and is_visible_in_tree():
		var swap_active := (_swap_tween != null and _swap_tween.is_valid() and _swap_tween.is_running())
		var cam_moving := (_camera != null and not _camera.is_settled())
		var need_render := (not _idle_sleep_enabled) or (_dirty_frames > 0) \
				or spinning or _animated_leds_active or swap_active or cam_moving or explode_anim
		if _dirty_frames > 0:
			_dirty_frames -= 1
		if need_render:
			_preview_sleeping = false
			if _sub_viewport.render_target_update_mode != SubViewport.UPDATE_WHEN_VISIBLE:
				_sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		else:
			if not _preview_sleeping:
				_preview_sleeping = true
				_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


# ----------------------------------------------------------------- Highlighting
func is_highlight_enabled() -> bool:
	return _highlight_enabled


func set_highlight_enabled(enabled: bool) -> void:
	_highlight_enabled = enabled
	if not _highlight_enabled:
		_restore_overlays()
	elif not _active_highlight_zones.is_empty():
		_apply_highlight_to_zones(_active_highlight_zones)


func highlight_zones(zone_ids: Array[String]) -> void:
	_active_highlight_zones = zone_ids.duplicate()
	_restore_overlays()
	if not _highlight_enabled or _active_highlight_zones.is_empty():
		mark_dirty(4)
		return
	_apply_highlight_to_zones(_active_highlight_zones)
	mark_dirty(4)


func highlight_category(category_id: String) -> void:
	if category_id in ["drones", "paint", "materials", "liveries", "stickers", "presets"] or category_id.is_empty():
		clear_highlight()
		return
	highlight_zones(PartClassifier.get_zones_for_category(category_id))


func clear_highlight() -> void:
	_active_highlight_zones.clear()
	_restore_overlays()
	mark_dirty(4)


func _apply_highlight_to_zones(zone_ids: Array[String]) -> void:
	var zmap: Dictionary = _classification.get("zone_to_meshes", {})
	for zid in zone_ids:
		if not zmap.has(zid):
			continue
		var mat := _highlight_mat_protected if PartClassifier.is_protected_zone(zid) else _highlight_mat_normal
		var list: Array = zmap[zid]
		for raw_mi in list:
			var mi := raw_mi as MeshInstance3D
			if mi == null or not is_instance_valid(mi):
				continue
			if not _highlighted_overlays.has(mi):
				_highlighted_overlays[mi] = mi.material_overlay
			mi.material_overlay = mat
			for child in mi.get_children():
				if child is MeshInstance3D and child.has_meta("workshop_cosmetic"):
					if not _highlighted_overlays.has(child):
						_highlighted_overlays[child] = null
					child.material_overlay = mat


func _restore_overlays() -> void:
	for raw_mi in _highlighted_overlays.keys():
		var mi := raw_mi as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			mi.material_overlay = _highlighted_overlays[raw_mi] as Material
	_highlighted_overlays.clear()


# ----------------------------------------------------------------- Category / Zone Autofocus
func get_zones_bounds(zone_ids: Array[String]) -> AABB:
	var zmap: Dictionary = _classification.get("zone_to_meshes", {})
	var box := AABB()
	var first := true
	for zid in zone_ids:
		if not zmap.has(zid):
			continue
		for raw_mi in zmap[zid]:
			var mi := raw_mi as MeshInstance3D
			if mi == null or not is_instance_valid(mi) or not mi.visible:
				continue
			var wb: AABB = mi.global_transform * mi.get_aabb()
			if first:
				box = wb
				first = false
			else:
				box = box.merge(wb)
	return box


func focus_category(category_id: String) -> bool:
	if _camera == null:
		return false
	if category_id in ["drones", "paint", "materials", "liveries", "presets"]:
		clear_highlight()
		_camera.set_quick_view("ISOMETRIC")
		return true
	if category_id == "stickers":
		clear_highlight()
		# Gently frame top-3/4 view so player can immediately inspect & place stickers
		_camera.focus_on_bounds(_model_bounds, PI - 0.35, 0.78, 1.42)
		return true

	if category_id == "lighting":
		clear_highlight()
		_camera.focus_on_bounds(_model_bounds, PI - 0.58, 0.24, 1.56)
		return true

	var zones := PartClassifier.get_zones_for_category(category_id)
	highlight_zones(zones)

	# Special focus angle per category (Section 4 of DRONE_WORKSHOP_PLAN.md)
	var box := get_zones_bounds(zones)
	if box.size.length_squared() < 0.00001:
		_camera.set_quick_view("ISOMETRIC")
		return false

	match category_id:
		"battery":
			_camera.focus_on_bounds(box, PI * 0.28, 0.52, 1.85)
		"motors":
			# Focus cleanly on a single front-right motor bell rather than all four at once
			var motor_box := _pick_single_motor_bounds()
			if motor_box.size.length_squared() > 0.00001:
				_camera.focus_on_bounds(motor_box, PI - 0.65, 0.36, 2.35)
			else:
				_camera.focus_on_bounds(box, PI - 0.55, 0.36, 1.65)
		"camera":
			var cam_box := _pick_camera_focus_bounds(box)
			_camera.focus_on_bounds(cam_box, PI - 0.28, 0.16, 2.05)
		"propellers":
			_camera.focus_on_bounds(box, PI - 0.42, 0.88, 1.55)
		"antenna":
			_camera.focus_on_bounds(box, 0.42, 0.44, 2.15)
		"lighting":
			_camera.focus_on_bounds(box, PI - 0.58, 0.22, 1.62)
		"frame":
			_camera.focus_on_bounds(box, PI - 0.55, 0.56, 1.58)
		"accessories":
			_camera.focus_on_bounds(box, PI - 0.72, 0.26, 1.68)
		_:
			_camera.focus_on_bounds(box, PI - 0.58, 0.34, 1.65)
	return true


func focus_zone(zone_id: String) -> bool:
	if _camera == null:
		return false
	var zones: Array[String] = [zone_id]
	highlight_zones(zones)
	var box := get_zones_bounds(zones)
	if box.size.length_squared() < 0.00001:
		return false
	var pref_yaw := PI - 0.52
	var pref_pitch := 0.34
	var zoom_m := 1.95
	if zone_id == "camera_housing" or zone_id == "protected_lens":
		box = _pick_camera_focus_bounds(box)
		pref_yaw = PI - 0.28
		pref_pitch = 0.16
		zoom_m = 2.05
	elif zone_id == "antenna":
		pref_yaw = 0.38
		pref_pitch = 0.44
		zoom_m = 2.25
	elif zone_id == "battery" or zone_id == "battery_strap":
		pref_yaw = 0.48
		pref_pitch = 0.52
		zoom_m = 1.95
	elif zone_id == "motors" or zone_id == "protected_copper":
		var single_box := _pick_single_motor_bounds()
		if single_box.size.length_squared() > 0.00001 and zone_id == "motors":
			box = single_box
		pref_yaw = PI - 0.65
		pref_pitch = 0.34
		zoom_m = 2.40
	elif zone_id.begins_with("propellers"):
		pref_yaw = PI - 0.42
		pref_pitch = 0.84
		zoom_m = 1.60
	_camera.focus_on_bounds(box, pref_yaw, pref_pitch, zoom_m)
	return true


func _pick_camera_focus_bounds(fallback_box: AABB) -> AABB:
	if _current_model == null or not is_instance_valid(_current_model):
		return fallback_box
	# Prefer dedicated lens bounds if present (always tight around the actual FPV camera)
	var lens_box := get_zones_bounds(["protected_lens"])
	if lens_box.size.length_squared() > 0.00001 and lens_box.size.length() < _model_bounds.size.length() * 0.45:
		return lens_box.grow(maxf(lens_box.size.length() * 0.75, 0.075))
	# If camera_housing is a combined dark-plastic mesh spanning the whole frame, focus around authored fpv_cam_pos
	if fallback_box.size.length() > _model_bounds.size.length() * 0.48:
		var p := DroneCatalog.preset(_preset_index)
		var cam_local: Vector3 = p.get("fpv_cam_pos", Vector3(0.0, 0.05, -0.06))
		var cam_world: Vector3 = _current_model.global_transform * cam_local
		var half := Vector3.ONE * maxf(_model_bounds.size.length() * 0.12, 0.09)
		return AABB(cam_world - half, half * 2.0)
	return fallback_box


func _pick_single_motor_bounds() -> AABB:
	var zmap: Dictionary = _classification.get("zone_to_meshes", {})
	if not zmap.has("motors"):
		return AABB()
	var best_mi: MeshInstance3D = null
	var best_score := -INF
	for raw_mi in zmap["motors"]:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or not mi.visible:
			continue
		var wb: AABB = mi.global_transform * mi.get_aabb()
		var c := wb.get_center()
		# Prefer front-right motor (+X, -Z) so camera smoothly zooms to an unobstructed corner
		var score := c.x * 1.4 - c.z * 1.6 + wb.size.length() * 2.5
		if score > best_score:
			best_score = score
			best_mi = mi
	if best_mi == null:
		return AABB()
	return best_mi.global_transform * best_mi.get_aabb()


# ----------------------------------------------------------------- Input & 3D Part Picking
func _on_container_resized() -> void:
	if _sub_viewport != null and is_instance_valid(_sub_viewport) and _quality_level >= 0:
		var mobile := QualityManager.is_mobile_renderer()
		var eco := QualityManager.is_eco_mode()
		var igpu := (not mobile) and _is_integrated_gpu()
		var base_s := (0.67 if (mobile or eco) else 0.85) if _quality_level == QualityManager.Level.LOW \
				else ((0.85 if mobile else (0.94 if igpu else 1.0)) if _quality_level == QualityManager.Level.MEDIUM \
				else (0.94 if mobile else 1.0))
		_sub_viewport.scaling_3d_scale = _compute_physical_scale(base_s)
	mark_dirty(6)
	if _camera != null and _model_bounds.size.length_squared() > 0.0001:
		# Keep baseline framing synced if aspect ratio changed significantly
		var was_iso := (_camera.get_active_view() == "ISOMETRIC")
		if was_iso:
			_camera.fit_to_bounds(_model_bounds, false)


var _studio_touches: Dictionary = {}


func _on_gui_input(event: InputEvent) -> void:
	# A drag crossing the studio belongs to the Control that received its press.
	if event is InputEventScreenTouch:
		if event.pressed:
			_studio_touches[event.index] = true
		elif not _studio_touches.erase(event.index):
			return
	elif event is InputEventScreenDrag and not _studio_touches.has(event.index):
		return
	if _camera == null:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down = true
				_press_pos = mb.position
				_press_time_ms = Time.get_ticks_msec()
				_press_dragged = false
			else:
				var was_click := _pointer_down and not _press_dragged \
						and (Time.get_ticks_msec() - _press_time_ms) <= CLICK_MAX_TIME_MS \
						and mb.position.distance_to(_press_pos) <= CLICK_MAX_DRAG_PX
				_pointer_down = false
				_camera.handle_viewport_input(event)
				if was_click:
					_handle_part_pick(mb.position)
				accept_event()
				return

	elif event is InputEventMouseMotion and _pointer_down:
		var mm := event as InputEventMouseMotion
		if mm.position.distance_to(_press_pos) > CLICK_MAX_DRAG_PX:
			_press_dragged = true

	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.index == 0:
			if st.pressed:
				_pointer_down = true
				_press_pos = st.position
				_press_time_ms = Time.get_ticks_msec()
				_press_dragged = false
			else:
				var was_tap := _pointer_down and not _press_dragged \
						and (Time.get_ticks_msec() - _press_time_ms) <= CLICK_MAX_TIME_MS \
						and st.position.distance_to(_press_pos) <= CLICK_MAX_DRAG_PX * 1.4
				_pointer_down = false
				_camera.handle_viewport_input(event)
				if was_tap:
					_handle_part_pick(st.position)
				accept_event()
				return

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index > 0 or sd.position.distance_to(_press_pos) > CLICK_MAX_DRAG_PX * 1.4:
			_press_dragged = true

	_camera.handle_viewport_input(event)
	accept_event()


func _handle_part_pick(container_pos: Vector2) -> void:
	var hit := pick_part_at(container_pos)
	if hit.is_empty():
		return
	var zone_id: String = str(hit["zone"])
	var mesh_name: String = str(hit["mesh_name"])
	var is_prot: bool = PartClassifier.is_protected_zone(zone_id)
	if not _surface_pick_no_focus:
		focus_zone(zone_id)
	surface_clicked.emit(hit)
	part_clicked.emit(zone_id, mesh_name, is_prot)


## Accurate physics-free 3D picking against all visible drone meshes.
## Returns exact world hit point, triangle surface normal, and Unified Drone Space coordinates
## for direct 3D sticker placement.
func pick_part_at(container_pos: Vector2) -> Dictionary:
	if _camera == null or _sub_viewport == null or _current_model == null or not is_instance_valid(_current_model):
		return {}
	var c_size := size
	if c_size.x < 4.0 or c_size.y < 4.0:
		return {}

	var vp_size := Vector2(_sub_viewport.size)
	var vp_pos := Vector2(
		container_pos.x * (vp_size.x / c_size.x),
		container_pos.y * (vp_size.y / c_size.y)
	)
	var ray_origin := _camera.project_ray_origin(vp_pos)
	var ray_dir := _camera.project_ray_normal(vp_pos)

	var mesh_to_zone: Dictionary = _classification.get("mesh_to_zone", {})
	var best_dist := INF
	var best_mi: MeshInstance3D = null
	var best_zone := ""
	var best_hit_world := Vector3.ZERO
	var best_nrm_world := Vector3.UP

	# Include raised hardware in the hit test without making it a new editable zone.
	var targets := mesh_to_zone.keys()
	var fittings: Dictionary = _current_model.get_meta("workshop_fittings",{})
	targets.append_array(fittings.get("nodes",[]))
	for raw_mi in targets:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var inv_xf := mi.global_transform.affine_inverse()
		var local_orig := inv_xf * ray_origin
		var local_dir := (inv_xf.basis * ray_dir).normalized()
		if local_dir.length_squared() < 0.0001:
			continue

		var aabb := mi.get_aabb()
		var aabb_hit = aabb.intersects_ray(local_orig, local_dir)
		if aabb_hit == null:
			continue

		var hit_world := Vector3.ZERO
		var nrm_world := Vector3.UP
		var found_hit := false
		var faces := _get_cached_faces(mi)
		if faces.size() > 0 and faces.size() <= 24000:
			var best_local_t := INF
			var best_local_pt := Vector3.ZERO
			var best_local_nrm := Vector3.UP
			for i in range(0, faces.size() - 2, 3):
				var v0 := faces[i]
				var v1 := faces[i + 1]
				var v2 := faces[i + 2]
				var res = Geometry3D.ray_intersects_triangle(local_orig, local_dir, v0, v1, v2)
				if res != null:
					var pt := res as Vector3
					var t := (pt - local_orig).dot(local_dir)
					if t > 0.0 and t < best_local_t:
						best_local_t = t
						best_local_pt = pt
						var fn := (v1 - v0).cross(v2 - v0)
						if fn.length_squared() > 1e-18:
							fn = fn.normalized()
							# Flip normal toward incoming ray so double-sided faces always orient outward
							if fn.dot(local_dir) > 0.0:
								fn = -fn
							best_local_nrm = fn
						found_hit = true
			if found_hit:
				hit_world = mi.global_transform * best_local_pt
				nrm_world = (mi.global_transform.basis.inverse().transposed() * best_local_nrm).normalized()
		else:
			found_hit = true
			var hit_l := aabb_hit as Vector3
			hit_world = mi.global_transform * hit_l
			var rel_c := hit_l - aabb.get_center()
			var half_e := aabb.size * 0.5
			var nx := rel_c.x / maxf(half_e.x, 0.001)
			var ny := rel_c.y / maxf(half_e.y, 0.001)
			var nz := rel_c.z / maxf(half_e.z, 0.001)
			var local_n := Vector3.UP
			if absf(ny) >= absf(nx) and absf(ny) >= absf(nz):
				local_n = Vector3(0.0, signf(ny), 0.0)
			elif absf(nx) >= absf(nz):
				local_n = Vector3(signf(nx), 0.0, 0.0)
			else:
				local_n = Vector3(0.0, 0.0, signf(nz))
			nrm_world = (mi.global_transform.basis.inverse().transposed() * local_n).normalized()

		if found_hit:
			var world_d := ray_origin.distance_to(hit_world)
			if world_d < best_dist:
				best_dist = world_d
				best_mi = mi if mesh_to_zone.has(mi) else mi.get_parent() as MeshInstance3D
				best_zone = str(mesh_to_zone[best_mi])
				best_hit_world = hit_world
				best_nrm_world = nrm_world

	if best_mi == null:
		return {}

	var ds: Dictionary = _current_model.get_meta("workshop_drone_space", {})
	var model_inv := _current_model.global_transform.affine_inverse()
	var model_local_pt := model_inv * best_hit_world
	var model_local_nrm := (model_inv.basis.inverse().transposed() * best_nrm_world).normalized()
	var center: Vector3 = ds.get("center", Vector3.ZERO)
	var inv_span: float = float(ds.get("inv_span", 1.0))
	var hit_drone_pos := (model_local_pt - center) * inv_span

	return {
		"mesh": best_mi,
		"mesh_name": String(best_mi.name),
		"zone": best_zone,
		"distance": best_dist,
		"hit_world": best_hit_world,
		"hit_normal_world": best_nrm_world,
		"hit_drone_pos": hit_drone_pos,
		"hit_drone_normal": model_local_nrm,
	}


func _get_cached_faces(mi: MeshInstance3D) -> PackedVector3Array:
	var iid := mi.get_instance_id()
	if _mesh_faces_cache.has(iid):
		return _mesh_faces_cache[iid] as PackedVector3Array
	var faces := mi.mesh.get_faces() if mi.mesh != null else PackedVector3Array()
	_mesh_faces_cache[iid] = faces
	return faces
