class_name WorkshopThumbnailRenderer
extends Node

## Single-SubViewport On-Demand 3D Studio Thumbnail Renderer & Disk/RAM Cache
## for DRONE WORKSHOP (Sections 19, 21 & 24).
##
## Strictly obeys Section 24 LOWSPEC rules:
##   - Uses ONE shared offscreen SubViewport (never 1 SubViewport per card!)
##   - Stays UPDATE_DISABLED when idle (zero per-frame GPU cost)
##   - Reuses a single loaded drone model across sequential preset renders for the same drone
##   - Caches rendered PNGs in `user://cache/workshop_thumbs/` (strictly separate from build JSON)
##   - Automatically rebuilds missing thumbnails on demand and releases all VRAM on exit

signal thumbnail_ready(cache_key: String, texture: ImageTexture)

const THUMB_CACHE_DIR := "user://cache/workshop_thumbs"
const MAX_DISK_THUMBS := 96
const MAX_RAM_THUMBS := 64
const TARGET_DISPLAY_SIZE := 1.05

const CameraScript = preload("res://workshop/scripts/workshop_camera.gd")
const WorkshopEnvScene: PackedScene = preload("res://workshop/scenes/workshop_environment.tscn")
const WorkshopEnvScript = preload("res://workshop/scripts/workshop_environment.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")

static var _ram_cache: Dictionary = {} # cache_key -> ImageTexture
static var _ram_order: Array[String] = []

var _viewport: SubViewport = null
var _studio_env: WorkshopEnvScript = null
var _camera: Camera3D = null
var _drone_root: Node3D = null
var _current_model: Node3D = null
var _loaded_preset_idx: int = -1
var _model_bounds: AABB = AABB()

var _queue: Array[Dictionary] = [] # {key, preset_idx, config}
var _queued_keys: Dictionary = {}
var _rendering: bool = false
var _disposed: bool = false


func _exit_tree() -> void:
	release_resources()


func release_resources() -> void:
	_disposed = true
	_queue.clear()
	_queued_keys.clear()
	_rendering = false
	if _current_model != null and is_instance_valid(_current_model):
		_current_model.queue_free()
	_current_model = null
	_loaded_preset_idx = -1
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_viewport.queue_free()
	_viewport = null
	_studio_env = null
	_camera = null
	_drone_root = null


func get_cached_thumbnail(cache_key: String) -> ImageTexture:
	if cache_key.is_empty():
		return null
	if _ram_cache.has(cache_key):
		return _ram_cache[cache_key] as ImageTexture
	var disk_tex := _try_load_disk(cache_key)
	if disk_tex != null:
		_store_ram(cache_key, disk_tex)
		return disk_tex
	return null


## Requests a real 3D studio thumbnail. Returns an immediate cached ImageTexture if available,
## otherwise queues asynchronous offscreen rendering and emits `thumbnail_ready(cache_key, tex)`.
func request_thumbnail(cache_key: String, preset_idx: int, config: ConfigScript) -> ImageTexture:
	var cached := get_cached_thumbnail(cache_key)
	if cached != null:
		return cached
	if _disposed or config == null or DisplayServer.get_name() == "headless":
		return null
	if not _queued_keys.has(cache_key):
		_queued_keys[cache_key] = true
		_queue.append({
			"key": cache_key,
			"preset_idx": preset_idx,
			"config": config.clone_config(),
		})
	if not _rendering and is_inside_tree():
		_process_queue()
	return null


func cancel_pending() -> void:
	_queue.clear()
	_queued_keys.clear()


func is_busy() -> bool:
	return _rendering or not _queue.is_empty()


func apply_quality_level(lvl: int) -> void:
	# Discard work queued for the old quality before the gallery repopulates.
	_queue.clear()
	_queued_keys.clear()
	if _viewport == null or not is_instance_valid(_viewport):
		return
	var clamped := clampi(lvl, QualityManager.Level.LOW, QualityManager.Level.HIGH)
	_viewport.size = Vector2i(320, 200) if clamped == QualityManager.Level.LOW else Vector2i(448, 280)
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if (QualityManager.is_mobile_renderer() or clamped == QualityManager.Level.LOW) else Viewport.MSAA_2X
	if _studio_env != null and is_instance_valid(_studio_env):
		_studio_env.apply_quality_level(clamped)


func _ensure_rig() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		return
	var q_lvl := QualityManager.level()
	var sz := Vector2i(320, 200) if q_lvl == QualityManager.Level.LOW else Vector2i(448, 280)

	_viewport = SubViewport.new()
	_viewport.name = "WorkshopThumbSubViewport"
	_viewport.size = sz
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if (QualityManager.is_mobile_renderer() or q_lvl == QualityManager.Level.LOW) else Viewport.MSAA_2X
	_viewport.positional_shadow_atlas_size = 0
	add_child(_viewport)

	_studio_env = WorkshopEnvScene.instantiate() as WorkshopEnvScript
	_studio_env.name = "ThumbStudioEnv"
	_viewport.add_child(_studio_env)
	_studio_env.apply_quality_level(q_lvl)
	_studio_env.set_environment_style("studio",false,false)
	_studio_env.set_lighting_mode("STUDIO")

	_camera = Camera3D.new()
	_camera.name = "ThumbCamera"
	_camera.fov = CameraScript.DEFAULT_FOV
	_camera.near = 0.02
	_camera.far = 40.0
	_camera.current = true
	_viewport.add_child(_camera)

	_drone_root = Node3D.new()
	_drone_root.name = "ThumbDroneRoot"
	_viewport.add_child(_drone_root)


func _ensure_model_loaded(preset_idx: int) -> bool:
	if _current_model != null and is_instance_valid(_current_model) and _loaded_preset_idx == preset_idx:
		return true
	if _current_model != null and is_instance_valid(_current_model):
		_drone_root.remove_child(_current_model)
		_current_model.queue_free()
		_current_model = null
	_loaded_preset_idx = -1

	var prev_suppress := CustomizationScript.suppress_auto_apply
	CustomizationScript.suppress_auto_apply = true
	var model := DroneCatalog.attach_model(_drone_root, preset_idx, true)
	CustomizationScript.suppress_auto_apply = prev_suppress
	if model == null:
		return false
	_current_model = model
	_loaded_preset_idx = preset_idx
	_current_model.set_meta("preset_index", preset_idx)

	var weapon_node := _current_model.get_node_or_null("MountedWeaponVisual") as Node3D
	if weapon_node != null:
		weapon_node.visible = false
	DroneCatalog.apply_ufds_fpv_visibility(_current_model, preset_idx, Vector3.ZERO, true, false, false)

	_model_bounds = MenuUI.fit_preview_model(_current_model, TARGET_DISPLAY_SIZE, 0.0)
	_current_model.force_update_transform()
	if _model_bounds.size.length_squared() < 0.0001:
		_model_bounds = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 0.25, 0.8))

	# Snapshot pristine factory state after stripping any active config
	var cls := PartClassifier.classify_model(_current_model, preset_idx)
	MaterialManager.ensure_model_snapshot(_current_model, cls)
	PartsManager.measure_hardpoints(_current_model, preset_idx)

	if _studio_env != null:
		_studio_env.fit_floor_to_bounds(_model_bounds)
	_frame_camera_isometric()
	return true


func _frame_camera_isometric() -> void:
	if _camera == null:
		return
	_camera.fov = CameraScript.DEFAULT_FOV
	var center := CameraScript.studio_focus(_model_bounds)
	var dist := CameraScript.studio_distance(_model_bounds,_camera.fov,Vector2(_viewport.size),Vector2.ONE)
	var yaw := PI - 0.56
	var pitch := 0.445
	if CameraScript.PORTRAITS.has(_loaded_preset_idx):
		var portrait: Vector4 = CameraScript.PORTRAITS[_loaded_preset_idx]
		_camera.fov = portrait.x
		dist *= portrait.y
		pitch = portrait.w
		yaw = PI - portrait.z
		center.y += _model_bounds.size.x * 0.02
	var offset := Vector3(
		sin(yaw) * cos(pitch),
		sin(pitch),
		cos(yaw) * cos(pitch)
	) * dist
	_camera.global_position = center + offset
	_camera.look_at(center, Vector3.UP)


func _process_queue() -> void:
	if _rendering or _disposed:
		return
	_rendering = true
	_ensure_rig()

	while not _queue.is_empty() and not _disposed and is_inside_tree():
		var item: Dictionary = _queue.pop_front()
		var key: String = str(item["key"])
		_queued_keys.erase(key)

		# Skip if populated meanwhile
		var already := get_cached_thumbnail(key)
		if already != null:
			thumbnail_ready.emit(key, already)
			continue

		var pidx: int = int(item["preset_idx"])
		var cfg := item["config"] as ConfigScript
		if cfg == null or not _ensure_model_loaded(pidx):
			continue

		# Apply exact target configuration via the canonical unified pipeline
		# (cleanly restoring Factory or applying custom modular parts/LEDs/paint/fittings)
		var q_tier := QualityManager.level()
		CustomizationScript.apply_configuration_to_model(_current_model, pidx, cfg, q_tier, false, "", true)
		_model_bounds = MenuUI.preview_world_bounds(_current_model)
		_studio_env.fit_floor_to_bounds(_model_bounds)
		_studio_env.set_design(cfg,_current_model)
		_frame_camera_isometric()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

		await RenderingServer.frame_post_draw
		if _disposed or not is_inside_tree() or _viewport == null:
			break
		if q_tier != QualityManager.level():
			continue
		var img := _viewport.get_texture().get_image()
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if img != null and not img.is_empty():
			# Downsample once per cache miss to retain fine blades without persistent MSAA.
			img.resize(img.get_width()/2,img.get_height()/2,Image.INTERPOLATE_BILINEAR)
			var tex := ImageTexture.create_from_image(img)
			_store_ram(key, tex)
			_save_disk(key, img)
			thumbnail_ready.emit(key, tex)

		# Yield 1 process frame between thumbnails so UI remains 100% responsive
		if is_inside_tree():
			await get_tree().process_frame

	if _viewport != null and is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_rendering = false


static func _store_ram(key: String, tex: ImageTexture) -> void:
	if not _ram_cache.has(key):
		_ram_order.append(key)
	_ram_cache[key] = tex
	while _ram_order.size() > MAX_RAM_THUMBS:
		var old_k: String = str(_ram_order.pop_front())
		_ram_cache.erase(old_k)


static func _save_disk(key: String, img: Image) -> void:
	if not DirAccess.dir_exists_absolute(THUMB_CACHE_DIR):
		DirAccess.make_dir_recursive_absolute(THUMB_CACHE_DIR)
	img.save_png(THUMB_CACHE_DIR.path_join(key + ".png"))
	_prune_disk()


static func _try_load_disk(key: String) -> ImageTexture:
	var path := THUMB_CACHE_DIR.path_join(key + ".png")
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load(path) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


static func _prune_disk() -> void:
	var da := DirAccess.open(THUMB_CACHE_DIR)
	if da == null:
		return
	var files: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with(".png"):
			files.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	if files.size() <= MAX_DISK_THUMBS:
		return
	files.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(THUMB_CACHE_DIR.path_join(a)) < FileAccess.get_modified_time(THUMB_CACHE_DIR.path_join(b))
	)
	for i in range(files.size() - MAX_DISK_THUMBS):
		DirAccess.remove_absolute(THUMB_CACHE_DIR.path_join(files[i]))


static func clear_memory_cache() -> void:
	_ram_cache.clear()
	_ram_order.clear()


static func clear_disk_cache() -> void:
	if not DirAccess.dir_exists_absolute(THUMB_CACHE_DIR):
		return
	var da := DirAccess.open(THUMB_CACHE_DIR)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with(".png"):
			DirAccess.remove_absolute(THUMB_CACHE_DIR.path_join(fn))
		fn = da.get_next()
	da.list_dir_end()
