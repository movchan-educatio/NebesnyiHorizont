extends "res://test/qa_ios_stability_suite.gd"

const ACTIVE := ["airport", "ruins", "lis_forest_freestyle", "oilrig"]
const MENU := "res://GUI/mobile/MobileMenu.tscn"
const OUTPUT := "res://qa_shots/mobile_cycles/"
const Materials := preload("res://scripts/util/material_upgrader.gd")
const GlbMaterials := preload("res://scripts/util/glb_material_utils.gd")
const Diorama := preload("res://scripts/util/MenuDioramaStage.gd")
const LIMITS := {
	"static_bytes": 8388608, "resources": 3, "orphans": 0, "timers": 0, "viewports": 0,
	"materials": 0, "weather": 0, "textures": 0, "glb_materials": 0, "dioramas": 0,
	"texture_bytes": 8388608,
}


func _sample() -> Dictionary:
	return {
		"static_bytes": OS.get_static_memory_usage(),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"buffers": int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),
		"variants": SceneLoader._mobile_variants._variants.size(),
		"programs": SceneLoader._mobile_variants._programs.size(),
		"sky_cache": QualityManager._static_sky_materials.size(),
		"gate_texture": FreestyleCourse._cached_gate_tex != null,
		"pipelines": int(
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
		),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"pending_tweens": get_tree().get_processed_tweens().size(),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"timers": get_tree().root.find_children("*", "Timer", true, false).size(),
		"viewports": get_tree().root.find_children("*", "SubViewport", true, false).size(),
		"texture_bytes": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"materials": Materials._cache.size(),
		"weather": Materials._weather_cache.size(),
		"textures": Materials._tex_cache.size(),
		"glb_materials": GlbMaterials._cache.size(),
		"dioramas": Diorama._scene_cache.size(),
	}


func _growing(rows: Array, key: String) -> bool:
	# Compare like-for-like menu samples. Ignore the first two warm-up rounds.
	var rises := 0
	for i in range(3, rows.size()):
		if rows[i][key] > rows[i - 1][key]:
			rises += 1
	return rises * 3 >= 2 * (rows.size() - 3) and rows.back()[key] - rows[2][key] > LIMITS[key]


func _record_transition(row: Dictionary, key: String, expected: String) -> void:
	var metrics := AsyncSceneLoaderScript.get_last_load_metrics()
	var details: Dictionary = metrics.get("purge_details", {})
	var total := 0
	for phase in ["overlay_ms", "unload_ms", "wait_frames_ms", "cleanup_ms"]:
		var duration := int(details.get(phase, -1))
		if duration < 0:
			_assert(false, expected + " invalid " + phase)
			return
		total += duration
	_assert(metrics.map_id == expected and total == metrics.purge_ms
		and details.before_static_bytes > 0 and details.after_static_bytes > 0,
		expected + " purge breakdown")
	row[key] = metrics


func _run_suite() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.unset_environment("QA_TEST_IOS_PAUSE") # Inject directly, ignore desktop focus changes.
	var output := OS.get_environment("MOBILE_CYCLE_DIR")
	if output.is_empty():
		output = OUTPUT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var log_file := FileAccess.open(output.path_join("samples.jsonl"), FileAccess.WRITE)
	if log_file == null:
		_assert(false, "Cannot create sample log")
		return
	var maps := ACTIVE.duplicate()
	var only := OS.get_environment("QA_CYCLE_MAP")
	if not only.is_empty():
		if only != "menu" and not ACTIVE.has(only):
			_assert(false, "Unknown test map " + only)
			return
		maps = [only]
	var rounds := clampi(OS.get_environment("QA_CYCLE_COUNT").to_int(), 10, 100)
	for cycle in range(1, rounds + 1):
		for mid in maps:
			Global.play_mode = Global.PlayMode.TRAINING
			Global.combat_training = false
			var row := {"cycle": cycle, "map": mid}
			var outgoing: WeakRef = weakref(get_tree().current_scene) if get_tree().current_scene != null else null
			for retry in [false, true]:
				if mid == "menu" or (retry and cycle > 1):
					break
				var start := Time.get_ticks_msec()
				await AsyncSceneLoaderScript.load_level_async(get_tree(), LEVEL_SCENES[mid], mid, Global.play_mode, 1, "RECRUIT", retry)
				row["restart_ms" if retry else "load_ms"] = Time.get_ticks_msec() - start
				await _wait_frames(12)
				var timing_key := "restart_metrics" if retry else "load_metrics"
				_record_transition(row, timing_key, mid)
				var metrics: Dictionary = row.get(timing_key, {})
				_assert(metrics.get("level_ready") == true and metrics.get("timed_out") == false, mid + " ready")
				if outgoing != null:
					_assert(outgoing.get_ref() == null, mid + " previous scene released")
				var level := get_tree().current_scene
				if level == null or level.scene_file_path != LEVEL_SCENES[mid]:
					_assert(false, "Wrong level " + mid)
					return
				outgoing = weakref(level)
				if cycle == 1 and not retry:
					if DisplayServer.get_name() != "headless":
						await RenderingServer.frame_post_draw
						_assert(get_viewport().get_texture().get_image().save_png(output.path_join(mid + ".png")) == OK, mid)
					var muted := AudioServer.is_bus_mute(0)
					level.call("handle_app_backgrounded", true)
					await _wait_frames(3)
					_assert(get_tree().paused and AudioServer.is_bus_mute(0), mid + " background")
					level.call("handle_app_resumed")
					await _wait_frames(3)
					_assert(get_tree().paused and AudioServer.is_bus_mute(0) == muted, mid + " resume paused=%s mute=%s before=%s" % [get_tree().paused, AudioServer.is_bus_mute(0), muted])
					get_tree().paused = false
			if mid != "menu":
				row["level"] = _sample()
			var menu_start := Time.get_ticks_msec()
			await AsyncSceneLoaderScript.load_menu_async(get_tree(), MENU)
			row["menu_ms"] = Time.get_ticks_msec() - menu_start
			_record_transition(row, "menu_metrics", "menu")
			await _wait_frames(30)
			if outgoing != null:
				_assert(outgoing.get_ref() == null, mid + " released after deferred work")
			var menu := get_tree().current_scene
			if menu == null or menu.scene_file_path != MENU or get_tree().paused:
				_assert(false, "Mobile menu unavailable after " + mid)
				return
			row.merge(_sample())
			_assert(row.variants <= SceneLoader._mobile_variants.LIMIT, mid + " shader cache bounded")
			_assert(row.programs <= SceneLoader._mobile_variants.RIG_PROGRAMS.size(), mid + " shader programs bounded")
			if SceneLoader._mobile_load():
				_assert(row.sky_cache == 0 and not row.gate_texture, mid + " no flight textures cached in menu")
			row["elapsed_ms"] = Time.get_ticks_msec()
			_assert(row.orphans == 0, mid + " no orphan nodes")
			log_file.store_line(JSON.stringify(row))
			log_file.flush()
			print("[MOBILE_CYCLE] ", row)
	# Avoid counting the test's own growing history as retained game memory.
	log_file.close()
	var history := {}
	for mid in maps:
		history[mid] = []
	var input := FileAccess.open(output.path_join("samples.jsonl"), FileAccess.READ)
	if input == null:
		_assert(false, "Cannot reopen sample log")
		return
	while input.get_position() < input.get_length():
		var sample = JSON.parse_string(input.get_line())
		if not sample is Dictionary or not history.has(sample.get("map", "")):
			_assert(false, "Invalid sample")
			return
		history[sample.map].append(sample)
	for mid in maps:
		if history[mid].size() != rounds:
			_assert(false, mid + " missing samples")
			continue
		for key in LIMITS:
			if key == "static_bytes":
				var delta_bytes := int(history[mid].back()[key]) - int(history[mid][2][key])
				print("[MOBILE_CYCLE] ", mid, " warm delta bytes=", delta_bytes)
				if delta_bytes > 0:
					var rising := 0
					for i in range(3, rounds):
						if history[mid][i][key] > history[mid][i - 1][key]:
							rising += 1
					if rising * 4 >= (rounds - 3) * 3:
						push_warning("Investigate repeat growth: %s, %d bytes across %d intervals" % [mid, delta_bytes, rounds - 3])
			_assert(not _growing(history[mid], key), mid + " within drift threshold for " + key)
	Audio.stop_menu_music()
	await get_tree().create_timer(0.5).timeout
