extends "res://test/qa_ios_stability_suite.gd"

const ACTIVE := ["airport", "ruins", "lis_forest_freestyle", "oilrig"]
const MENU := "res://GUI/mobile/MobileMenu.tscn"
const OUTPUT := "res://qa_shots/mobile_cycles/"
const LIMITS := {"static_bytes": 8388608, "resources": 3, "orphans": 0, "timers": 0, "viewports": 0}


func _sample() -> Dictionary:
	return {
		"static_bytes": OS.get_static_memory_usage(),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"timers": get_tree().root.find_children("*", "Timer", true, false).size(),
		"viewports": get_tree().root.find_children("*", "SubViewport", true, false).size(),
		"texture_bytes": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
	}


func _growing(rows: Array, key: String) -> bool:
	# Compare like-for-like menu samples. Ignore the first two warm-up rounds.
	var rises := 0
	for i in range(3, rows.size()):
		if rows[i][key] > rows[i - 1][key]:
			rises += 1
	return rises >= 5 and rows.back()[key] - rows[2][key] > LIMITS[key]


func _run_suite() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.unset_environment("QA_TEST_IOS_PAUSE") # Inject directly, ignore desktop focus changes.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var log_file := FileAccess.open(OUTPUT + "samples.jsonl", FileAccess.WRITE)
	if log_file == null:
		_assert(false, "Cannot create sample log")
		return
	var history := {}
	for mid in ACTIVE:
		history[mid] = []
	for cycle in range(1, 11):
		for mid in ACTIVE:
			Global.play_mode = Global.PlayMode.TRAINING
			var row := {"cycle": cycle, "map": mid}
			for retry in [false, true]:
				if retry and cycle > 1:
					break
				var start := Time.get_ticks_msec()
				await AsyncSceneLoaderScript.load_level_async(get_tree(), LEVEL_SCENES[mid], mid, Global.play_mode, 1, "RECRUIT", retry)
				row["restart_ms" if retry else "load_ms"] = Time.get_ticks_msec() - start
				await _wait_frames(12)
				var level := get_tree().current_scene
				if level == null or level.scene_file_path != LEVEL_SCENES[mid]:
					_assert(false, "Wrong level " + mid)
					return
				if cycle == 1 and not retry:
					if DisplayServer.get_name() != "headless":
						await RenderingServer.frame_post_draw
						_assert(get_viewport().get_texture().get_image().save_png(OUTPUT + mid + ".png") == OK, mid)
					var muted := AudioServer.is_bus_mute(0)
					level.call("handle_app_backgrounded", true)
					await _wait_frames(3)
					_assert(get_tree().paused and AudioServer.is_bus_mute(0), mid + " background")
					level.call("handle_app_resumed")
					await _wait_frames(3)
					_assert(get_tree().paused and AudioServer.is_bus_mute(0) == muted, mid + " resume paused=%s mute=%s before=%s" % [get_tree().paused, AudioServer.is_bus_mute(0), muted])
					get_tree().paused = false
			row["level"] = _sample()
			await AsyncSceneLoaderScript.load_menu_async(get_tree(), MENU)
			await _wait_frames(30)
			var menu := get_tree().current_scene
			if menu == null or menu.scene_file_path != MENU or get_tree().paused:
				_assert(false, "Mobile menu unavailable after " + mid)
				return
			row.merge(_sample())
			history[mid].append(row)
			log_file.store_line(JSON.stringify(row))
			log_file.flush()
			print("[MOBILE_CYCLE] ", row)
	for mid in ACTIVE:
		for key in LIMITS:
			_assert(not _growing(history[mid], key), mid + " no sustained growth in " + key)
