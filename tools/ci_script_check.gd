extends Node

## Headless CI validator: loads and verifies every gameplay/UI/autoload GDScript
## under Godot 4.7+ strict type inference before Xcode archiving begins.
func _ready() -> void:
	var errors: Array[String] = []
	var checked: int = 0
	var queue: Array[String] = ["res://"]
	var skip_dirs: Array[String] = [".git", ".godot", "addons", "test", "tools", "qa_shots", "docs", "build"]
	if "--all-scripts" in OS.get_cmdline_user_args():
		for folder in ["addons", "test", "tools"]:
			skip_dirs.erase(folder)
	var gd_files: Array[String] = []

	while not queue.is_empty():
		var dir_path: String = queue.pop_back()
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		d.list_dir_begin()
		var fn: String = d.get_next()
		while fn != "":
			if not fn.begins_with("."):
				var full: String = dir_path + fn if dir_path.ends_with("/") else dir_path + "/" + fn
				if d.current_is_dir():
					if not skip_dirs.has(fn):
						queue.append(full)
				elif fn.ends_with(".gd"):
					gd_files.append(full)
			fn = d.get_next()
		d.list_dir_end()

	gd_files.sort()
	for p in gd_files:
		checked += 1
		var res := ResourceLoader.load(p)
		if res == null:
			errors.append("LOAD_FAIL: " + p)
		elif res is Script:
			var s := res as Script
			if not s.can_instantiate() and not s.is_abstract():
				var err := s.reload(true)
				if err != OK:
					errors.append("PARSE_OR_COMPILE_FAIL (%d): %s" % [err, p])

	print("[CI] GDScript check complete: %d scripts checked, %d errors." % [checked, errors.size()])
	for e in errors:
		push_error("[CI] " + e)
		print("[CI] ERROR: " + e)
	get_tree().quit(1 if not errors.is_empty() else 0)
