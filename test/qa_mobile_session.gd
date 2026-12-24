extends Node

const Session := preload("res://scripts/util/mobile_session_log.gd")

func _ready() -> void:
	var sample := PackedInt64Array()
	for n in range(100, 0, -1):
		sample.append(n * 1000)
	var report := Session.summarize(sample, 5050000)
	var ok: bool = report.p50_ms == 50 and report.p95_ms == 95 and report.p99_ms == 99 and report.p100_ms == 100
	ok = ok and is_equal_approx(report.process_fps, 100.0 / 5.05)
	var session := Session.new()
	add_child(session)
	if session._file == null:
		get_tree().quit(1)
		return
	var path := session._file.get_path()
	session._observe_loads()
	session._observe_loads()
	var old_metrics := SceneLoader.get_last_load_metrics()
	SceneLoader._last_load_metrics = {"map_id": "airport", "duration_ms": 420, "purge_ms": 37,
		"purge_details": {"cleanup_ms": 5, "before_static_bytes": 123456}}
	SceneLoader.load_finished.emit("airport", true)
	SceneLoader.load_finished.emit("airport", false)
	SceneLoader._last_load_metrics = old_metrics
	session._last = Time.get_ticks_usec() - 5000
	session._process(0.0)
	session._notification(NOTIFICATION_APPLICATION_PAUSED)
	ok = ok and session._window_peak_bytes == 0
	session._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	session._notification(NOTIFICATION_OS_MEMORY_WARNING)
	var previous := session._elapsed
	session._notification(NOTIFICATION_APPLICATION_RESUMED)
	session._process(0.0)
	ok = ok and previous == session._elapsed
	session._elapsed = Session.DURATION_US
	session._process(0.0)
	var events := []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var row: Dictionary = JSON.parse_string(line)
		events.append(row.event)
		ok = ok and row.has("texture_bytes") and row.has("buffer_bytes")
		if row.event == "frames":
			ok = ok and row.sampled_peak_static_bytes > 0
			ok = ok and row.phase == "active" and row.has("window_scene")
		if row.event == "load":
			ok = ok and row.map == "airport"
			if row.success:
				ok = ok and row.duration_ms == 420 and row.purge_ms == 37
				ok = ok and row.purge_details.cleanup_ms == 5 and row.purge_details.before_static_bytes == 123456
			else:
				ok = ok and not row.has("duration_ms") and not row.has("purge_details")
	ok = ok and events == ["start", "load", "load", "frames", "background", "memory_warning", "foreground", "frames", "complete"]
	ok = ok and not SceneLoader.load_finished.is_connected(session._on_load_finished)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("[SESSION] ", events, " ok=", ok)
	get_tree().quit(0 if ok else 1)
