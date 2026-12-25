class_name DroneCustomization
extends RefCounted

## Single source of truth for active Workshop DroneConfigurations across the entire game:
## Workshop preview, Main Menu, Drone Select / Hangar, Test Flight, and all gameplay maps.
## Persists per-drone active configurations in `user://config_G3/workshop_active_configs.json`
## while preserving full backward compatibility with legacy FreestylePaint saves.

const ACTIVE_CONFIGS_PATH := "user://config_G3/workshop_active_configs.json"

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")

static var _loaded: bool = false
static var _active_by_preset: Dictionary = {} # int preset_index -> DroneConfiguration


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_active_by_preset.clear()
	if not FileAccess.file_exists(ACTIVE_CONFIGS_PATH):
		return
	var f := FileAccess.open(ACTIVE_CONFIGS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var entries: Variant = (parsed as Dictionary).get("drones", {})
	if not (entries is Dictionary):
		return
	for key in (entries as Dictionary).keys():
		var idx := int(str(key))
		var raw: Variant = (entries as Dictionary)[key]
		if raw is Dictionary:
			var cfg := ConfigScript.from_dict(raw as Dictionary, idx) as ConfigScript
			if not cfg.is_factory():
				_active_by_preset[idx] = cfg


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
	_ensure_loaded()
	if not _active_by_preset.has(preset_index):
		return false
	var cfg := _active_by_preset[preset_index] as ConfigScript
	return cfg != null and not cfg.is_factory()


static func get_active_config(preset_index: int, drone_id: String = "") -> ConfigScript:
	_ensure_loaded()
	if _active_by_preset.has(preset_index):
		return (_active_by_preset[preset_index] as ConfigScript).clone_config()
	return ConfigScript.create_default(preset_index, drone_id)


static func save_active_config(preset_index: int, config: ConfigScript) -> Error:
	_ensure_loaded()
	if config == null or config.is_factory():
		_active_by_preset.erase(preset_index)
	else:
		var copy := config.clone_config() as ConfigScript
		copy.drone_preset_index = preset_index
		_active_by_preset[preset_index] = copy
	return _save_to_disk()


static func clear_active_config(preset_index: int) -> Error:
	_ensure_loaded()
	_active_by_preset.erase(preset_index)
	return _save_to_disk()


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()


## Applies the active Workshop configuration (modular parts, LEDs, paint, PBR materials,
## liveries, and cached stickers) to a newly attached drone model.
## Returns true when a custom Workshop configuration was applied.
static func apply_to_model(model: Node3D, preset_index: int,
		config_override: ConfigScript = null, quality_level: int = -1) -> bool:
	if model == null or not is_instance_valid(model):
		return false
	var cfg: ConfigScript = config_override
	if cfg == null:
		if not has_custom_config(preset_index):
			return false
		cfg = _active_by_preset[preset_index] as ConfigScript
	if cfg == null or cfg.is_factory():
		return false
	var q_tier := QualityManager.level() if quality_level < 0 else clampi(quality_level, 0, 2)
	var cls: Dictionary = {}
	if cfg.has_custom_parts() or cfg.has_custom_lighting():
		var res := PartsManager.apply_parts(model, preset_index, cfg.get_parts(), cfg.get_lighting(), q_tier)
		cls = res.get("classification", {})
	if cls.is_empty():
		cls = PartClassifier.classify_model(model, preset_index)
	MaterialManager.apply_configuration(model, cls, cfg, q_tier)
	return true
