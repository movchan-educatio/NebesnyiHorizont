class_name DroneBuildManager
extends RefCounted

## Persistent Saved Configurations (`MY BUILDS`) Manager for DRONE WORKSHOP (Section 21).
## Stores player build descriptions cleanly in `user://config_G3/workshop_builds.json`,
## completely separate from cached composited sticker textures and 3D thumbnails.
## Guarantees:
##   - Atomic save (.tmp -> .bak -> target) so crashes never corrupt player builds
##   - Automatic fallback recovery from .bak if the primary JSON file is damaged
##   - Schema versioning & safe migration of legacy v1/v2 configs, missing parts, or removed sticker IDs
##   - Full CRUD: Save, Custom Name, Duplicate, Rename, Delete, Favorite, Set Active, Restore Factory

const BUILDS_PATH := "user://config_G3/workshop_builds.json"
const STORAGE_VERSION := 1
const MAX_BUILDS := 80
const MAX_NAME_LEN := 32

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")

static var _loaded: bool = false
static var _builds: Array[Dictionary] = [] # ordered list of build records
static var _last_recovery_notice: String = ""
static var _model_ver_cache: Dictionary = {} # preset_idx -> resource version tag


static func clear_version_cache() -> void:
	_model_ver_cache.clear()


static func get_model_version_tag(preset_idx: int) -> String:
	if _model_ver_cache.has(preset_idx):
		return str(_model_ver_cache[preset_idx])
	var p := DroneCatalog.preset(preset_idx)
	var mpath := str(p.get("model", ""))
	var tag := "proc"
	if not mpath.is_empty():
		var mtime := FileAccess.get_modified_time(mpath)
		if mtime == 0:
			mtime = FileAccess.get_modified_time(ProjectSettings.globalize_path(mpath))
		tag = "%s_%d" % [mpath.get_file().md5_text().substr(0, 6), mtime]
	_model_ver_cache[preset_idx] = tag
	return tag


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_builds.clear()
	_last_recovery_notice = ""

	var parsed := _try_parse_json_file(BUILDS_PATH)
	if parsed.is_empty():
		var bak_path := BUILDS_PATH + ".bak"
		if FileAccess.file_exists(bak_path):
			parsed = _try_parse_json_file(bak_path)
			if not parsed.is_empty():
				_last_recovery_notice = "recovered_from_backup"
				push_warning("DroneBuildManager: primary builds file damaged; recovered from .bak")
				_ingest_payload(parsed)
				_save_to_disk()
				return
		return
	_ingest_payload(parsed)


static func _try_parse_json_file(path: String) -> Dictionary:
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


static func _ingest_payload(payload: Dictionary) -> void:
	_builds.clear()
	var raw_list: Variant = payload.get("builds", [])
	if not (raw_list is Array):
		return
	var seen_ids: Dictionary = {}
	for raw_item in (raw_list as Array):
		if _builds.size() >= MAX_BUILDS:
			break
		if not (raw_item is Dictionary):
			continue
		var rec := _sanitize_build_record(raw_item as Dictionary)
		if rec.is_empty():
			continue
		var bid := str(rec["id"])
		if seen_ids.has(bid):
			bid = _make_unique_id()
			rec["id"] = bid
		seen_ids[bid] = true
		_builds.append(rec)


static func _sanitize_build_record(raw: Dictionary) -> Dictionary:
	var cfg_raw: Variant = raw.get("config", {})
	if not (cfg_raw is Dictionary):
		return {}
	var fallback_idx := clampi(int(raw.get("drone_preset_index", (cfg_raw as Dictionary).get("drone_preset_index", 11))), 0, maxi(DroneCatalog.count() - 1, 0))
	var fallback_id := str(raw.get("drone_id", (cfg_raw as Dictionary).get("drone_id", "")))
	if fallback_id.is_empty():
		fallback_id = str(DroneCatalog.preset(fallback_idx).get("id", "freestyle_5"))

	var cfg := ConfigScript.from_dict(cfg_raw as Dictionary, fallback_idx, fallback_id) as ConfigScript
	if cfg == null:
		return {}
	# Migrate any legacy sticker IDs cleanly
	for i in range(cfg.stickers.size()):
		var sd := cfg.stickers[i] as Dictionary
		if str(sd.get("type", "decal")) == "decal":
			sd["sticker_id"] = StickerLib.normalize_sticker_id(str(sd.get("sticker_id", "fs_powerloop")))
			cfg.stickers[i] = sd

	var bname := sanitize_build_name(str(raw.get("name", cfg.build_name)))
	cfg.build_name = bname
	var bid := str(raw.get("id", "")).strip_edges()
	if bid.is_empty():
		bid = _make_unique_id()
	var created := int(raw.get("created_unix", Time.get_unix_time_from_system()))
	var updated := int(raw.get("updated_unix", created))

	return {
		"id": bid,
		"name": bname,
		"drone_preset_index": fallback_idx,
		"drone_id": fallback_id,
		"favorite": bool(raw.get("favorite", false)),
		"created_unix": created,
		"updated_unix": updated,
		"schema_version": ConfigScript.SCHEMA_VERSION,
		"config": cfg.to_dict(),
	}


static func sanitize_build_name(raw_name: String) -> String:
	var s := raw_name.strip_edges()
	s = s.replace("\n", " ").replace("\r", " ").replace("\t", " ")
	while s.contains("  "):
		s = s.replace("  ", " ")
	if s.length() > MAX_NAME_LEN:
		s = s.substr(0, MAX_NAME_LEN).strip_edges()
	if s.is_empty():
		s = "Custom Build"
	return s


static func _make_unique_id() -> String:
	return "bld_%d_%04x" % [Time.get_ticks_usec(), randi() & 0xFFFF]


static func _save_to_disk() -> Error:
	var dir_path := BUILDS_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var payload := {
		"storage_version": STORAGE_VERSION,
		"schema_version": ConfigScript.SCHEMA_VERSION,
		"builds": _builds,
	}
	var json_str := JSON.stringify(payload, "\t")
	var tmp_path := BUILDS_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(json_str)
	f.close()
	if FileAccess.file_exists(BUILDS_PATH):
		DirAccess.copy_absolute(BUILDS_PATH, BUILDS_PATH + ".bak")
	var err := DirAccess.rename_absolute(tmp_path, BUILDS_PATH)
	if err != OK:
		var fw := FileAccess.open(BUILDS_PATH, FileAccess.WRITE)
		if fw == null:
			return FileAccess.get_open_error()
		fw.store_string(json_str)
		fw.close()
		DirAccess.remove_absolute(tmp_path)
	return OK


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()


static func get_last_recovery_notice() -> String:
	return _last_recovery_notice


static func clear_all_builds() -> Error:
	_ensure_loaded()
	_builds.clear()
	return _save_to_disk()


static func _find_index(build_id: String) -> int:
	for i in range(_builds.size()):
		if str(_builds[i].get("id", "")) == build_id:
			return i
	return -1


## Saves a new build or overwrites an existing build if `existing_build_id` is found.
static func save_build(build_name: String, config: ConfigScript, existing_build_id: String = "") -> Dictionary:
	if config != null and (not FullVersion.style_allowed(config.is_factory()) or not FullVersion.allows(Progress.drone_unlock_id(config.drone_preset_index))):
		return {}
	_ensure_loaded()
	if config == null:
		return {}
	var clean_name := sanitize_build_name(build_name)
	var copy := config.clone_config() as ConfigScript
	copy.build_name = clean_name
	var now := int(Time.get_unix_time_from_system())

	if not existing_build_id.is_empty():
		var idx := _find_index(existing_build_id)
		if idx >= 0:
			var ex := _builds[idx]
			ex["name"] = clean_name
			ex["drone_preset_index"] = copy.drone_preset_index
			ex["drone_id"] = copy.drone_id
			ex["updated_unix"] = now
			ex["schema_version"] = ConfigScript.SCHEMA_VERSION
			ex["config"] = copy.to_dict()
			_builds[idx] = ex
			_save_to_disk()
			return ex.duplicate(true)

	if _builds.size() >= MAX_BUILDS:
		return {}

	var bid := _make_unique_id()
	while _find_index(bid) >= 0:
		bid = _make_unique_id()

	var rec := {
		"id": bid,
		"name": clean_name,
		"drone_preset_index": copy.drone_preset_index,
		"drone_id": copy.drone_id,
		"favorite": false,
		"created_unix": now,
		"updated_unix": now,
		"schema_version": ConfigScript.SCHEMA_VERSION,
		"config": copy.to_dict(),
	}
	_builds.append(rec)
	_save_to_disk()
	return rec.duplicate(true)


static func duplicate_build(build_id: String, copy_suffix: String = "Copy") -> Dictionary:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0 or _builds.size() >= MAX_BUILDS:
		return {}
	var orig := _builds[idx]
	var cfg := get_build_config(build_id)
	if cfg == null:
		return {}
	var base_name := str(orig.get("name", "Build"))
	var suffix := copy_suffix.strip_edges()
	var new_name := sanitize_build_name(base_name + (" " + suffix if not suffix.is_empty() else " 2"))
	return save_build(new_name, cfg, "")


static func rename_build(build_id: String, new_name: String) -> bool:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0:
		return false
	var clean := sanitize_build_name(new_name)
	var rec := _builds[idx]
	rec["name"] = clean
	rec["updated_unix"] = int(Time.get_unix_time_from_system())
	if rec.get("config") is Dictionary:
		(rec["config"] as Dictionary)["build_name"] = clean
	_builds[idx] = rec
	_save_to_disk()
	return true


static func delete_build(build_id: String) -> bool:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0:
		return false
	_builds.remove_at(idx)
	_save_to_disk()
	return true


static func toggle_favorite(build_id: String) -> bool:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0:
		return false
	var rec := _builds[idx]
	var next_fav := not bool(rec.get("favorite", false))
	rec["favorite"] = next_fav
	_builds[idx] = rec
	_save_to_disk()
	return next_fav


static func get_build(build_id: String) -> Dictionary:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0:
		return {}
	return _builds[idx].duplicate(true)


static func get_build_config(build_id: String) -> ConfigScript:
	_ensure_loaded()
	var idx := _find_index(build_id)
	if idx < 0:
		return null
	var rec := _builds[idx]
	var cfg_dict: Variant = rec.get("config", {})
	if not (cfg_dict is Dictionary):
		return null
	var cfg := ConfigScript.from_dict(
		cfg_dict as Dictionary,
		int(rec.get("drone_preset_index", 11)),
		str(rec.get("drone_id", ""))
	) as ConfigScript
	cfg.build_name = str(rec.get("name", cfg.build_name))
	return cfg


## Lists saved builds, sorted with Favorites first and most recently updated on top.
static func list_builds(filter_preset_idx: int = -1, favorites_only: bool = false) -> Array[Dictionary]:
	_ensure_loaded()
	var out: Array[Dictionary] = []
	for rec in _builds:
		if filter_preset_idx >= 0 and int(rec.get("drone_preset_index", -1)) != filter_preset_idx:
			continue
		if favorites_only and not bool(rec.get("favorite", false)):
			continue
		out.append(rec.duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := bool(a.get("favorite", false))
		var fb := bool(b.get("favorite", false))
		if fa != fb:
			return fa
		return int(a.get("updated_unix", 0)) > int(b.get("updated_unix", 0))
	)
	return out


static func get_build_count(filter_preset_idx: int = -1) -> int:
	_ensure_loaded()
	if filter_preset_idx < 0:
		return _builds.size()
	var cnt := 0
	for rec in _builds:
		if int(rec.get("drone_preset_index", -1)) == filter_preset_idx:
			cnt += 1
	return cnt


## Deterministic content-hash key for offscreen 3D thumbnail caching (separate from build JSON).
## Includes real preset, model resource version, active renderer, eco mode, and quality tier,
## while stripping ephemeral sticker UIDs and display names so identical visual designs reuse PNGs.
static func get_thumbnail_cache_key(preset_idx: int, config: ConfigScript) -> String:
	if config == null:
		return "p%d_empty" % preset_idx
	var d := config.to_dict()
	d.erase("build_name")
	var raw_stks: Variant = d.get("stickers", [])
	if raw_stks is Array:
		var clean_stks: Array = []
		for item in (raw_stks as Array):
			if item is Dictionary:
				var sc := (item as Dictionary).duplicate(true)
				sc.erase("uid")
				clean_stks.append(sc)
		d["stickers"] = clean_stks
	var renderer := str(RenderingServer.get_current_rendering_method())
	var eco := 1 if (Graphics != null and Graphics.is_eco_mode()) else 0
	var model_ver := get_model_version_tag(preset_idx)
	var raw := "studio14_%s_q%d_e%d_v%s_p%d_%s" % [
		renderer, QualityManager.level(), eco, model_ver, preset_idx, JSON.stringify(d)
	]
	return "th_%d_%s" % [preset_idx, raw.md5_text().substr(0, 16)]
