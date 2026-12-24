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
	session._last = Time.get_ticks_usec() - 5000
	session._process(0.0)
	session._notification(NOTIFICATION_APPLICATION_PAUSED)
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
		events.append(JSON.parse_string(line).event)
	ok = ok and events == ["start", "frames", "background", "memory_warning", "foreground", "frames", "complete"]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("[SESSION] ", events, " ok=", ok)
	get_tree().quit(0 if ok else 1)
