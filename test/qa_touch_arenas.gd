extends "res://test/qa_mobile_menu_cards.gd"

const Arenas := preload("res://GUI/mobile/TouchArenas.gd")

func _run() -> void:
	var output := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	var menu := MENU.instantiate()
	add_child(menu)
	menu.call("show_play")
	await get_tree().process_frame
	var open := menu.find_child("OpenTouchArenas", true, false) as Button
	if open == null:
		get_tree().quit(1)
		return
	open.pressed.emit()
	await get_tree().process_frame
	var arena := menu.get("_screens")["arenas"].get_child(0) as Arenas
	arena.profile = "user://qa_arenas_%s.cfg" % Time.get_ticks_usec()
	arena.data = ConfigFile.new()
	arena.skin = 0
	OS.unset_environment("DRONE_NO_RECORD")
	for i in range(3):
		arena.select_course(i)
		await get_tree().process_frame
		arena._hit(Vector2(-10, -10))
		if arena.gate != 0:
			failures += 1
		for j in range(Arenas.TRACKS[i].size()):
			var tap := InputEventScreenTouch.new()
			tap.pressed = true
			tap.position = arena._center(j)
			arena._input_field(tap)
			arena.elapsed += 0.25
			if j == 1 and DisplayServer.get_name() != "headless" and not output.is_empty():
				await _save(output.path_join("arena_%d.png" % i))
		if arena._unlocked() != i + 1 or arena.is_processing():
			failures += 1
		var best := float(arena.data.get_value(str(i), "best", 0))
		arena.retry.pressed.emit()
		arena.elapsed = 90
		for j in range(Arenas.TRACKS[i].size()):
			arena._hit(arena._center(j))
		if float(arena.data.get_value(str(i), "best", 0)) != best:
			failures += 1
	var stored := ConfigFile.new()
	if stored.load(arena.profile) != OK or stored.get_value("style", "color", 0) != 3:
		failures += 1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(arena.profile))
	menu.call("_on_back")
	if menu.get("_current") != "play":
		failures += 1
	menu.queue_free()
	Audio.stop_menu_music()
	await get_tree().create_timer(0.5).timeout
	print("[ARENAS] failures=", failures)
	get_tree().quit(1 if failures else 0)
