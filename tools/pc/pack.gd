extends SceneTree

## Build directly from imported Windows assets. Never run an editor scan over
## this checkout: the shared imports and iOS preset must remain byte-identical.
const ROOTS := ["addons", "Assets", "autoloads", "combat", "drone", "fpv", "GUI", "HUD",
	"maps", "sceneries", "scripts", "shaders", "Telemetry", "tracks", "workshop"]
const TYPES := ["gd", "tscn", "tres", "scn", "res", "gdshader", "gdshaderinc", "json",
	"translation", "theme", "material", "mesh", "ogv", "fnt", "cfg"]
const PC := "tools/pc/"
var source: String
var work: String
var files := {}
var failed := false
var uid_paths := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	source = args[0].replace("\\", "/")
	work = source.path_join("qa_shots/pc_build")
	for folder in ROOTS:
		_scan(folder)
	_import("icon.png.import")
	for path in ["icon.png", "default_env.tres", ".godot/global_script_class_cache.cfg",
			PC + "desktop.tscn", PC + "desktop.gd", PC + "interface.gd", PC + "forest.gd",
			PC + "gallery.gd", PC + "perf.gd", PC + "pc_graphics_ui.gd", PC + "pc_perf_overlay.gd"]:
		files[path] = source.path_join(path)
	var mlod_dir := work.path_join("mlod")
	if DirAccess.dir_exists_absolute(mlod_dir):
		for file in DirAccess.get_files_at(mlod_dir):
			if file.ends_with(".bin"):
				files[PC + "mlod/" + file] = mlod_dir.path_join(file)
	files[PC + "forest.res"] = work.path_join("ground/forest.res")
	var textures := work.path_join("bake/textures")
	for file in DirAccess.get_files_at(textures):
		if file.ends_with(".raw"):
			files[PC + "textures/" + file] = textures.path_join(file)
	if not files.has(PC + "textures/finish_256.raw"):
		_error("Missing workshop surface maps")
	for tier in 3:
		var rel := "portraits/%d/" % tier
		var dir := work.path_join("bake/" + rel)
		var count := 0
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".png"):
				files[PC + rel + file] = dir.path_join(file)
				count += 1
		if count != 304:
			_error("Incomplete portrait bake: " + rel)
	_windows_variants()
	_uids()
	if failed:
		quit(1)
		return
	var pack := PCKPacker.new()
	var output := source.path_join("exports/SkyHorizon/SkyHorizon.pck")
	if pack.pck_start(output) != OK:
		_error(output)
	else:
		for path: String in files:
			if pack.add_file("res://" + path, files[path]) != OK:
				_error(path)
		if not failed and pack.flush() != OK:
			_error("PCK flush")
	print("PACK files=", files.size(), " failed=", failed)
	quit(1 if failed else 0)


func _error(path: String) -> void:
	printerr("PACK ERROR ", path)
	failed = true


func _scan(folder: String) -> void:
	var dir := source.path_join(folder)
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with("."):
			_scan(folder.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		var rel := folder.path_join(file)
		if file.ends_with(".import"):
			_import(rel)
		elif file.get_extension() in TYPES and not file.contains(".bak"):
			files[rel] = source.path_join(rel)


func _import(rel: String) -> void:
	var asset := rel.trim_suffix(".import")
	if not FileAccess.file_exists(source.path_join(asset)):
		return # Orphaned editor sidecar.
	var cfg := ConfigFile.new()
	if cfg.load(source.path_join(rel)) != OK:
		_error(rel)
		return
	if cfg.get_value("remap", "importer", "") == "keep":
		files[asset] = source.path_join(asset)
		return
	var found := false
	for key in ["path", "path.s3tc", "path.bptc"]:
		if not cfg.has_section_key("remap", key):
			continue
		var path := str(cfg.get_value("remap", key)).trim_prefix("res://")
		files[path] = source.path_join(path)
		found = true
	if not found:
		_error("No Windows import " + rel)
		return
	files[rel] = source.path_join(rel)
	var uid := str(cfg.get_value("remap", "uid", ""))
	if uid != "":
		uid_paths[ResourceUID.text_to_id(uid)] = "res://" + asset


func _uids() -> void:
	# Retain script/scene UIDs and prefer current imports over stale editor entries.
	var cache := ".godot/uid_cache.bin"
	var original := FileAccess.open(source.path_join(cache), FileAccess.READ)
	for i in original.get_32():
		var uid := original.get_64()
		var path := original.get_pascal_string()
		if files.has(path.trim_prefix("res://")) and not uid_paths.has(uid):
			uid_paths[uid] = path
	var target := work.path_join("uid_cache.bin")
	var writer := FileAccess.open(target, FileAccess.WRITE)
	writer.store_32(uid_paths.size())
	for uid: int in uid_paths:
		writer.store_64(uid)
		writer.store_pascal_string(uid_paths[uid])
	writer.close()
	files[cache] = target


func _variant(path: String, changes: Dictionary) -> void:
	var content := FileAccess.get_file_as_string(source.path_join(path)).replace("\r\n", "\n")
	for token: String in changes:
		if content.count(token) != 1:
			_error("Review Windows adaptation for " + path + " / " + token)
			return
		content = content.replace(token, changes[token])
	var target := work.path_join(path.get_file() + ".windows")
	var writer := FileAccess.open(target, FileAccess.WRITE)
	writer.store_string(content)
	writer.close()
	files[path] = target


func _windows_variants() -> void:
	# Opt into the authored laps, records and summary only. Do not spoof
	# OS features: input, drone physics, decoration and rendering stay desktop.
	_variant("project.godot", {
		'run/main_scene="res://GUI/StartScreen.tscn"': 'run/main_scene="res://tools/pc/desktop.tscn"\nconfig/desktop_courses=true',
		'config/features=PackedStringArray("4.8", "Mobile")': 'config/features=PackedStringArray("4.8", "Forward Plus")',
		'pointing/emulate_touch_from_mouse=true': 'pointing/emulate_touch_from_mouse=false',
		'lights_and_shadows/contact_shadow/enabled=true': 'lights_and_shadows/contact_shadow/enabled=false',
		'lights_and_shadows/multi_bounce_occlusion/enabled=true': 'lights_and_shadows/multi_bounce_occlusion/enabled=false',
	})
	_variant("scripts/util/freestyle_course.gd", {
		"if not is_mobile() or Global.difficulty == Global.Difficulty.ACE:": "if not MOBILE_LINES.has(map_id) or Global.difficulty == Global.Difficulty.ACE:",
		"if is_mobile():\n\t\tmatch Global.difficulty:": "if Global.difficulty != Global.Difficulty.ACE:\n\t\tmatch Global.difficulty:",
	})
	_variant("scripts/util/course_route_guide.gd", {
		"var _mobile_course := FreestyleCourse.is_mobile()": "var _mobile_course := true",
	})
	_variant("autoloads/Global.gd", {
		'_course_section(base, OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"))': "_course_section(base, true)",
	})
	_variant("autoloads/SceneLoader.gd", {
		"const READY_STALL_TIMEOUT_MS := 18000": "const READY_STALL_TIMEOUT_MS := 45000",
		"const READY_HARD_CAP_MS := 35000": "const READY_HARD_CAP_MS := 90000",
	})
	_variant("sceneries/OilRigLevel.gd", {
		"var mobile := _is_mobile_runtime()\n\t\tvar result := Global.record_training_result": 'var mobile := bool(ProjectSettings.get_setting("application/config/desktop_courses", false))\n\t\tvar result := Global.record_training_result',
	})
	_variant("workshop/scripts/workshop_texture_library.gd", {
		"var path := DISK_CACHE_DIR.path_join(filename)\n\tif not FileAccess.file_exists(path):": 'var path := "res://tools/pc/textures/".path_join(filename)\n\tif not FileAccess.file_exists(path):\n\t\tpath = DISK_CACHE_DIR.path_join(filename)\n\tif not FileAccess.file_exists(path):',
	})
	_variant("sceneries/BigLevel.gd", {
		"_is_mobile_runtime() and not Global.combat_training)": "not Global.combat_training)",
		"if _is_mobile_runtime() and Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:": "if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training:",
		"func _apply_flight_hud_defaults() -> void:\n\tif _is_mobile_runtime():": 'func _apply_flight_hud_defaults() -> void:\n\tif ProjectSettings.get_setting("application/config/desktop_courses", false):',
	})
