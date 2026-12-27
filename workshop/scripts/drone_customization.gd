class_name DroneCustomization
extends RefCounted

## Single source of truth for active Workshop DroneConfigurations across the entire game:
## Workshop preview, Main Menu, Drone Select / Hangar, Test Flight, and all gameplay maps.
## Persists per-drone active configurations in `user://config_G3/workshop_active_configs.json`
## while preserving full backward compatibility with legacy FreestylePaint saves.

const ACTIVE_CONFIGS_PATH := "user://config_G3/workshop_active_configs.json"
const LEGACY_HULL_SHADER_PATH := "res://shaders/hull_graphics.gdshader"

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const TexLib = preload("res://workshop/scripts/workshop_texture_library.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const TextRenderer = preload("res://workshop/scripts/workshop_text_renderer.gd")
const PartDef = preload("res://workshop/resources/drone_part_definition.gd")
const PresetDef = preload("res://workshop/resources/drone_preset_definition.gd")
const PartMeshes = preload("res://workshop/scripts/workshop_part_meshes.gd")
const ThumbRenderer = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const WorkshopAudioScript = preload("res://workshop/scripts/workshop_audio.gd")
const WorkshopIconsScript = preload("res://workshop/scripts/workshop_icons.gd")

static var _loaded: bool = false
static var _active_by_preset: Dictionary = {} # int preset_index -> DroneConfiguration
static var _last_recovery_notice: String = ""
static var _config_revision: int = 0
## Temporarily set true by WorkshopPreview / WorkshopThumbnailRenderer when attaching
## a pristine factory model before taking its initial material & hardpoint snapshot.
static var suppress_auto_apply: bool = false


static func get_config_revision() -> int:
	return _config_revision


static func _try_parse_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	if text.strip_edges().is_empty():
		return {}
	var jp := JSON.new()
	if jp.parse(text) == OK and jp.data is Dictionary:
		return jp.data as Dictionary
	return {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_active_by_preset.clear()
	_last_recovery_notice = ""
	var parsed := _try_parse_json(ACTIVE_CONFIGS_PATH)
	if parsed.is_empty():
		var bak_path := ACTIVE_CONFIGS_PATH + ".bak"
		if FileAccess.file_exists(bak_path):
			parsed = _try_parse_json(bak_path)
			if not parsed.is_empty():
				_last_recovery_notice = "recovered_from_backup"
				push_warning("DroneCustomization: active configs damaged; recovered from .bak")
	if parsed.is_empty():
		return
	var entries: Variant = parsed.get("drones", {})
	if not (entries is Dictionary):
		return
	for key in (entries as Dictionary).keys():
		var idx := int(str(key))
		var raw: Variant = (entries as Dictionary)[key]
		if raw is Dictionary:
			var cfg := ConfigScript.from_dict(raw as Dictionary, idx) as ConfigScript
			for i in range(cfg.stickers.size()):
				var sd := cfg.stickers[i] as Dictionary
				if str(sd.get("type", "decal")) == "decal":
					sd["sticker_id"] = StickerLib.normalize_sticker_id(str(sd.get("sticker_id", "fs_powerloop")))
					cfg.stickers[i] = sd
			if not cfg.is_factory():
				_active_by_preset[idx] = cfg
	if _last_recovery_notice == "recovered_from_backup":
		_save_to_disk()


static func _save_to_disk() -> Error:
	var dir_path := ACTIVE_CONFIGS_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var drones_dict: Dictionary = {}
	for idx_key in _active_by_preset.keys():
		var cfg := _active_by_preset[idx_key] as ConfigScript
		if cfg != null and not cfg.is_factory():
			drones_dict[str(idx_key)] = cfg.to_dict()
	var payload := {
		"schema_version": ConfigScript.SCHEMA_VERSION,
		"drones": drones_dict,
	}
	var tmp_path := ACTIVE_CONFIGS_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	if FileAccess.file_exists(ACTIVE_CONFIGS_PATH):
		DirAccess.copy_absolute(ACTIVE_CONFIGS_PATH, ACTIVE_CONFIGS_PATH + ".bak")
	var err := DirAccess.rename_absolute(tmp_path, ACTIVE_CONFIGS_PATH)
	if err != OK:
		# Fallback direct write if rename across filesystems fails
		var fw := FileAccess.open(ACTIVE_CONFIGS_PATH, FileAccess.WRITE)
		if fw == null:
			return FileAccess.get_open_error()
		fw.store_string(JSON.stringify(payload, "\t"))
		fw.close()
		DirAccess.remove_absolute(tmp_path)
	return OK


static func has_custom_config(preset_index: int) -> bool:
	if not FullVersion.style_allowed(false):
		return false
	_ensure_loaded()
	if not _active_by_preset.has(preset_index):
		return false
	var cfg := _active_by_preset[preset_index] as ConfigScript
	return cfg != null and not cfg.is_factory()


static func get_active_config(preset_index: int, drone_id: String = "") -> ConfigScript:
	if not FullVersion.style_allowed(false):
		return ConfigScript.create_default(preset_index, drone_id)
	_ensure_loaded()
	if _active_by_preset.has(preset_index):
		return (_active_by_preset[preset_index] as ConfigScript).clone_config()
	return ConfigScript.create_default(preset_index, drone_id)


static func _clear_legacy_freestyle_entry(preset_index: int) -> void:
	var ml := Engine.get_main_loop()
	if not (ml is SceneTree):
		return
	var g := (ml as SceneTree).root.get_node_or_null("Global")
	if g == null:
		return
	var ms: Variant = g.get("menu_settings")
	if not (ms is Dictionary):
		return
	var fp: Variant = (ms as Dictionary).get("freestyle_paint", null)
	if fp is Dictionary and (fp as Dictionary).has(str(preset_index)):
		(fp as Dictionary).erase(str(preset_index))
		if g.has_method("save_menu_settings"):
			g.call("save_menu_settings")


static func save_active_config(preset_index: int, config: ConfigScript) -> Error:
	if not FullVersion.allows(Progress.drone_unlock_id(preset_index)) or not FullVersion.style_allowed(config == null or config.is_factory()):
		return ERR_UNAUTHORIZED
	_ensure_loaded()
	if config == null or config.is_factory():
		_active_by_preset.erase(preset_index)
	else:
		var copy := config.clone_config() as ConfigScript
		copy.drone_preset_index = preset_index
		_active_by_preset[preset_index] = copy
	# Workshop is the single source of truth: clear any conflicting legacy FreestylePaint
	# override for this airframe so Factory and custom presets render identically everywhere.
	_clear_legacy_freestyle_entry(preset_index)
	_config_revision += 1
	return _save_to_disk()


static func clear_active_config(preset_index: int) -> Error:
	_ensure_loaded()
	_active_by_preset.erase(preset_index)
	_clear_legacy_freestyle_entry(preset_index)
	_config_revision += 1
	return _save_to_disk()


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()
	_config_revision += 1


static func get_last_recovery_notice() -> String:
	_ensure_loaded()
	return _last_recovery_notice


static func get_active_build_name(preset_index: int) -> String:
	if not FullVersion.style_allowed(false):
		return ""
	_ensure_loaded()
	if not _active_by_preset.has(preset_index):
		return ""
	var cfg := _active_by_preset[preset_index] as ConfigScript
	if cfg == null or cfg.is_factory():
		return ""
	return cfg.build_name.strip_edges()


## Gently accumulates post-flight dust/grime after real flights (Section 26-D / CLEAN DRONE).
## Never modifies physics or unlocks; players can wash off accumulated grime anytime in Workshop.
static func record_flight_wear(preset_index: int, flight_seconds: float, low_alt_ratio: float = 0.4) -> float:
	if not FullVersion.style_allowed(false):
		return 0.0
	if flight_seconds < 15.0:
		return 0.0
	_ensure_loaded()
	var did := str(DroneCatalog.preset(preset_index).get("id", ""))
	var cfg := get_active_config(preset_index, did)
	var delta_grime := clampf((flight_seconds / 180.0) * lerpf(0.06, 0.16, clampf(low_alt_ratio, 0.0, 1.0)), 0.02, 0.18)
	cfg.add_flight_grime(delta_grime)
	save_active_config(preset_index, cfg)
	return float(cfg.get_wear().get("flight_grime", 0.0))


## Resets wear, dirt, scratches, and accumulated flight grime to spotless Factory New.
static func clean_drone_active(preset_index: int) -> Error:
	if not FullVersion.style_allowed(false):
		return ERR_UNAUTHORIZED
	_ensure_loaded()
	if not _active_by_preset.has(preset_index):
		return OK
	var cfg := _active_by_preset[preset_index] as ConfigScript
	if cfg == null:
		return OK
	cfg.clean_drone()
	return save_active_config(preset_index, cfg)


static func _clear_legacy_paint_overlays(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi != null and mi.material_overlay is ShaderMaterial:
			var sm := mi.material_overlay as ShaderMaterial
			if sm.shader != null and sm.shader.resource_path == LEGACY_HULL_SHADER_PATH:
				mi.material_overlay = null


## Canonical single-pipeline entry point for applying any Workshop DroneConfiguration
## (including Factory restore on reused preview/thumbnail models) identically across
## Workshop, Gallery thumbnails, Main Menu, Hangar, Operator Launch, and Gameplay.
## Returns true when a custom (non-Factory) Workshop configuration was applied.
static func apply_configuration_to_model(model: Node3D, preset_index: int,
		config_override: ConfigScript = null, quality_level: int = -1,
		prune_replaced: bool = true, live_sticker_uid: String = "",
		restore_factory_if_default: bool = false) -> bool:
	if model == null or not is_instance_valid(model):
		return false
	if config_override == null and suppress_auto_apply:
		return false
	var cfg: ConfigScript = config_override
	if cfg == null:
		if not has_custom_config(preset_index):
			if not restore_factory_if_default:
				return false
			cfg = ConfigScript.create_default(preset_index) as ConfigScript
		else:
			cfg = _active_by_preset[preset_index] as ConfigScript
	if cfg == null:
		return false
	var q_tier := QualityManager.level() if quality_level < 0 else clampi(quality_level, 0, 2)
	if cfg.is_factory():
		if not restore_factory_if_default:
			return false
		_clear_legacy_paint_overlays(model)
		PartsManager.measure_hardpoints(model, preset_index)
		var res_f := PartsManager.apply_parts(model, preset_index, cfg.get_parts(), cfg.get_lighting(), q_tier)
		var cls_f: Dictionary = res_f.get("classification", {})
		if cls_f.is_empty():
			cls_f = PartClassifier.classify_model(model, preset_index)
		MaterialManager.apply_configuration(model, cls_f, cfg, q_tier, "")
		return false
	_clear_legacy_paint_overlays(model)
	# Always measure hardpoints so fittings, rime, mounts, and Drone Space stay
	# identical across Workshop, Menu, Gallery, and Gameplay even for paint-only presets.
	PartsManager.measure_hardpoints(model, preset_index)
	var cls: Dictionary = {}
	if cfg.has_custom_parts() or cfg.has_custom_lighting() or restore_factory_if_default:
		var res := PartsManager.apply_parts(model, preset_index, cfg.get_parts(), cfg.get_lighting(), q_tier)
		cls = res.get("classification", {})
		PartsManager.update_camera_tilt(model, float(GameSettings.get_camera_tilt(preset_index)))
	if cls.is_empty():
		cls = PartClassifier.classify_model(model, preset_index)
	MaterialManager.apply_configuration(model, cls, cfg, q_tier, live_sticker_uid)
	if prune_replaced:
		PartsManager.prune_replaced_stock_meshes(model)
	return true


## Applies the active Workshop configuration (modular parts, LEDs, paint, PBR materials,
## liveries, and cached stickers) to a newly attached drone model.
## When `prune_replaced` is true (default for flight/hangar/multiplayer models),
## stock meshes replaced by Workshop modules are physically removed (`queue_free()`)
## so they can never resurface or render under custom geometry.
## Returns true when a custom Workshop configuration was applied.
static func apply_to_model(model: Node3D, preset_index: int,
		config_override: ConfigScript = null, quality_level: int = -1,
		prune_replaced: bool = true) -> bool:
	return apply_configuration_to_model(model, preset_index, config_override, quality_level, prune_replaced, "", false)


## Applies unified AR camera lens optics to Factory models so camera lenses render
## identically across Workshop, Gallery, Menu, Hangar, and Gameplay.
static func apply_factory_optics(model: Node3D, preset_index: int) -> void:
	MaterialManager.apply_factory_optics(model, preset_index)


## Releases Workshop UI-only RAM/VRAM caches on exit (Section 24 LOWSPEC lifecycle).
## When `full_purge` is false, retains flight-essential PBR maps & active sticker atlases
## so launching Test Flight or entering a mission stays instantaneous.
## When `full_purge` is true (MemoryManager cross-map purge / shutdown), frees everything.
static func release_workshop_ui_caches(full_purge: bool = false) -> void:
	ThumbRenderer.clear_memory_cache()
	TexLib.clear_swatch_cache()
	LiveryManager.clear_ui_caches()
	PartDef.clear_cache()
	PresetDef.clear_cache()
	StickerLib.clear_ui_caches()
	TextRenderer.clear_cache()
	WorkshopIconsScript.clear_cache()
	preload("res://workshop/scripts/workshop_presets_editor.gd").clear_caches()
	if full_purge:
		MaterialManager.clear_caches()
		PartsManager.clear_shared_materials()
		TexLib.clear_cache()
		PartMeshes.clear_caches()
		WorkshopAudioScript.clear_cache()
		preload("res://workshop/scripts/freestyle_display.gd").clear_caches()
		preload("res://workshop/scripts/drone_build_manager.gd").clear_version_cache()
		preload("res://scripts/util/DronePropellerSystem.gd").clear_caches()
	else:
		StickerManager.trim_memory_cache(3)
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var dc := (ml as SceneTree).root.get_node_or_null("DroneCatalog")
		if dc != null and dc.has_method("trim_model_cache"):
			dc.call("trim_model_cache", 2)
