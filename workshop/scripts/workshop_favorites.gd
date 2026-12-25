class_name WorkshopFavorites
extends RefCounted

## Unified Favorites Manager for DRONE WORKSHOP (Stage 8-E).
## Persists player favorites for PBR materials, modular parts, and design presets in
## `user://config_G3/workshop_favorites.json` (atomic .tmp -> .bak -> target save with recovery),
## and bridges seamlessly with WorkshopPalette (favorite colors) and DroneBuildManager (favorite builds).

const FAVORITES_PATH := "user://config_G3/workshop_favorites.json"
const STORAGE_VERSION := 1
const MAX_ITEMS_PER_BUCKET := 64

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")

static var _loaded: bool = false
static var _materials: Array[String] = []
static var _parts: Array[String] = []
static var _presets: Array[String] = []


static func _try_parse_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	if txt.strip_edges().is_empty():
		return {}
	var jp := JSON.new()
	if jp.parse(txt) == OK and jp.data is Dictionary:
		return jp.data as Dictionary
	return {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_materials.clear()
	_parts.clear()
	_presets.clear()

	var parsed := _try_parse_json(FAVORITES_PATH)
	var recovered := false
	if parsed.is_empty():
		var bak := FAVORITES_PATH + ".bak"
		if FileAccess.file_exists(bak):
			parsed = _try_parse_json(bak)
			recovered = not parsed.is_empty()
	if parsed.is_empty():
		return

	var raw_mats: Variant = parsed.get("materials", [])
	if raw_mats is Array:
		for item in (raw_mats as Array):
			var mid := MaterialDefScript.normalize_id(str(item))
			if not _materials.has(mid) and _materials.size() < MAX_ITEMS_PER_BUCKET:
				_materials.append(mid)

	var raw_parts: Variant = parsed.get("parts", [])
	if raw_parts is Array:
		for item in (raw_parts as Array):
			var pid := str(item).strip_edges()
			if PartDefScript.has_part(pid) and not _parts.has(pid) and _parts.size() < MAX_ITEMS_PER_BUCKET:
				_parts.append(pid)

	var raw_presets: Variant = parsed.get("presets", [])
	if raw_presets is Array:
		for item in (raw_presets as Array):
			var pr := str(item).strip_edges().to_lower()
			if PresetDefScript.has_preset(pr) and not _presets.has(pr) and _presets.size() < MAX_ITEMS_PER_BUCKET:
				_presets.append(pr)

	if recovered:
		_save_to_disk()


static func _save_to_disk() -> Error:
	var dir_path := FAVORITES_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var payload := {
		"version": STORAGE_VERSION,
		"materials": _materials,
		"parts": _parts,
		"presets": _presets,
	}
	var text := JSON.stringify(payload, "\t")
	var tmp := FAVORITES_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(FAVORITES_PATH):
		DirAccess.copy_absolute(FAVORITES_PATH, FAVORITES_PATH + ".bak")
	var err := DirAccess.rename_absolute(tmp, FAVORITES_PATH)
	if err != OK:
		var fw := FileAccess.open(FAVORITES_PATH, FileAccess.WRITE)
		if fw == null:
			return FileAccess.get_open_error()
		fw.store_string(text)
		fw.close()
		DirAccess.remove_absolute(tmp)
	return OK


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()


static func clear_all() -> void:
	_ensure_loaded()
	_materials.clear()
	_parts.clear()
	_presets.clear()
	_save_to_disk()


# ------------------------------------------------------------------ Materials
static func is_material_favorite(mat_id: String) -> bool:
	_ensure_loaded()
	return _materials.has(MaterialDefScript.normalize_id(mat_id))


static func toggle_material(mat_id: String) -> bool:
	_ensure_loaded()
	var nid := MaterialDefScript.normalize_id(mat_id)
	var idx := _materials.find(nid)
	var added := false
	if idx >= 0:
		_materials.remove_at(idx)
	else:
		_materials.push_front(nid)
		while _materials.size() > MAX_ITEMS_PER_BUCKET:
			_materials.pop_back()
		added = true
	_save_to_disk()
	return added


static func get_favorite_materials() -> Array[String]:
	_ensure_loaded()
	return _materials.duplicate()


# ------------------------------------------------------------------ Modular Parts
static func is_part_favorite(part_id: String) -> bool:
	_ensure_loaded()
	return _parts.has(part_id.strip_edges())


static func toggle_part(part_id: String) -> bool:
	_ensure_loaded()
	var pid := part_id.strip_edges()
	if not PartDefScript.has_part(pid):
		return false
	var idx := _parts.find(pid)
	var added := false
	if idx >= 0:
		_parts.remove_at(idx)
	else:
		_parts.push_front(pid)
		while _parts.size() > MAX_ITEMS_PER_BUCKET:
			_parts.pop_back()
		added = true
	_save_to_disk()
	return added


static func get_favorite_parts(category_id: String = "") -> Array[String]:
	_ensure_loaded()
	if category_id.is_empty():
		return _parts.duplicate()
	var out: Array[String] = []
	for pid in _parts:
		var def := PartDefScript.get_part(pid) as PartDefScript
		if def != null and def.category == category_id:
			out.append(pid)
	return out


# ------------------------------------------------------------------ Design Presets
static func is_preset_favorite(preset_id: String) -> bool:
	_ensure_loaded()
	return _presets.has(preset_id.strip_edges().to_lower())


static func toggle_preset(preset_id: String) -> bool:
	_ensure_loaded()
	var pid := preset_id.strip_edges().to_lower()
	if not PresetDefScript.has_preset(pid):
		return false
	var idx := _presets.find(pid)
	var added := false
	if idx >= 0:
		_presets.remove_at(idx)
	else:
		_presets.push_front(pid)
		while _presets.size() > MAX_ITEMS_PER_BUCKET:
			_presets.pop_back()
		added = true
	_save_to_disk()
	return added


static func get_favorite_presets() -> Array[String]:
	_ensure_loaded()
	return _presets.duplicate()


# ------------------------------------------------------------------ Unified Summary
static func get_all_favorites_summary() -> Dictionary:
	_ensure_loaded()
	return {
		"colors": PaletteScript.get_favorite_colors(),
		"materials": _materials.duplicate(),
		"parts": _parts.duplicate(),
		"presets": _presets.duplicate(),
		"builds": BuildManagerScript.list_builds(-1, true),
	}


static func get_total_count() -> int:
	_ensure_loaded()
	return PaletteScript.get_favorite_colors().size() \
			+ _materials.size() \
			+ _parts.size() \
			+ _presets.size() \
			+ BuildManagerScript.list_builds(-1, true).size()
