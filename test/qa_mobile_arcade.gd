extends "res://sceneries/BigLevel.gd"

## Render the real results panel with synthetic scores, without starting a flight.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	OS.set_environment("MOBILE_UI", "1")
	call_deferred("_review_summary")


func _review_summary() -> void:
	var output := OS.get_environment("MOBILE_MENU_SHOT_DIR")
	var old_language := LocScript.get_language()
	var errors := 0
	var summary := preload("res://GUI/mobile/ArcadeSummary.gd")
	if summary.clock(59.999) != "01:00.00":
		errors += 1
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
	for lang in [LocScript.Language.UA, LocScript.Language.EN]:
		LocScript.set_language(lang, false)
		_build_results()
		_results.show()
		_rings_total = 12
		_rings_passed = 12
		for best in [true, false]:
			_mission_time = 44.52 if best else 60.15
			_refresh_arcade_summary({"new_best": best, "best_time": 44.52, "finishes": 5 if best else 6,
					"milestone_bonus": 50 if best else 0}, 1250, 100 if best else 0)
			await get_tree().process_frame
			await get_tree().process_frame
			if _results_stats.visible or _results_stats.get_parent().get_child_count() != 2:
				errors += 1
			if not output.is_empty() and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				var png := output.path_join("arcade_%d_%s.png" % [lang, str(best)])
				if get_viewport().get_texture().get_image().save_png(png) != OK:
					errors += 1
		_rings_passed = 5
		_refresh_arcade_summary({}, 0, 0)
		if not _results_stats.visible or _results_stats.get_parent().has_node("ArcadeSummary"):
			errors += 1
		_results_canvas_layer.queue_free()
		await get_tree().process_frame
	LocScript.set_language(old_language, false)
	print("[ARCADE] failures=", errors)
	get_tree().quit(1 if errors else 0)
