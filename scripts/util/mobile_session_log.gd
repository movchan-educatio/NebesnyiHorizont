extends Node

## Opt-in QA only. Intervals measure engine process frames, not GPU presentation.
const DURATION_US := 1800_000_000
const WINDOW_US := 30_000_000
const DEVICE_REPORT := "user://mobile_latest.jsonl"
var device_report := false
var _file: FileAccess
var _start := 0
var _last := 0
var _elapsed := 0
var _window := 0
var _window_peak_bytes := 0
var _frames := PackedInt64Array()
var _suspended := false
var _loading := false
var _window_scene := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start = Time.get_ticks_usec()
	var path := "user://mobile_session_%d_%d.jsonl" % [int(Time.get_unix_time_from_system()), _start]
	if device_report:
		path = DEVICE_REPORT
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("Cannot create mobile QA log")
		queue_free()
		return
	print("[MOBILE_SESSION] ", ProjectSettings.globalize_path(path))
	_write("start", {"platform": OS.get_name(), "version": ProjectSettings.get_setting("application/config/version")})
	# Graphics starts the logger before SceneLoader enters the tree.
	call_deferred("_observe_loads")


func _observe_loads() -> void:
	if _file != null and not SceneLoader.load_finished.is_connected(_on_load_finished):
		SceneLoader.load_finished.connect(_on_load_finished)


func _on_load_finished(map_id: String, success: bool) -> void:
	_flush_window()
	_last = 0
	_loading = false
	var entry := {"map": map_id, "success": success}
	# Aborted loads may leave the previous scene's timing snapshot in the loader.
	if success:
		var metrics := SceneLoader.get_last_load_metrics()
		if metrics.get("map_id") == map_id:
			entry["purge_details"] = metrics.get("purge_details", {})
			for key in ["duration_ms", "purge_ms", "scene_pack_ms", "scene_swap_ms", "level_ready_ms"]:
				entry[key] = metrics.get(key, 0)
	_write("load", entry)


func _write(event: String, values: Dictionary = {}) -> void:
	if _file == null:
		return
	var scene := get_tree().current_scene
	var vp := get_viewport()
	var s3d := vp.scaling_3d_scale if vp != null else 1.0
	var gpu_ms := 0.0
	var cpu_ms := 0.0
	if vp != null and DisplayServer.get_name() != "headless":
		var rid := vp.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var row := {
		"event": event, "wall_ms": (Time.get_ticks_usec() - _start) / 1000,
		"active_ms": _elapsed / 1000, "scene": scene.scene_file_path if scene != null else "",
		"static_bytes": OS.get_static_memory_usage(),
		"texture_bytes": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"buffer_bytes": int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"scale_3d": snappedf(s3d, 0.01),
		"gpu_ms": snappedf(gpu_ms, 0.02),
		"cpu_ms": snappedf(cpu_ms, 0.02),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"quality": QualityManager.get_active_level(),
		"eco_mode": Graphics.is_eco_mode() if Graphics != null else false,
	}
	row.merge(values)
	_file.store_line(JSON.stringify(row))
	_file.flush()


static func summarize(frames: PackedInt64Array, duration: int) -> Dictionary:
	if frames.is_empty() or duration <= 0:
		return {}
	frames.sort()
	var result := {"frames": frames.size(), "process_fps": frames.size() * 1000000.0 / duration}
	for percentile in [50, 95, 99, 100]:
		var index := ceili(float(percentile) * frames.size() / 100.0) - 1
		result["p%d_ms" % percentile] = frames[index] / 1000.0
	return result


func _flush_window() -> void:
	if _frames.is_empty():
		return
	var summary := summarize(_frames, _window)
	summary["phase"] = "loading" if _loading else "active"
	summary["window_scene"] = _window_scene
	summary["sampled_peak_static_bytes"] = _window_peak_bytes
	_write("frames", summary)
	_frames.clear()
	_window = 0
	_window_peak_bytes = 0


func _process(_delta: float) -> void:
	if _suspended or _file == null:
		return
	var now := Time.get_ticks_usec()
	var loading := SceneLoader.is_loading()
	if loading != _loading:
		_flush_window()
		_loading = loading
		_last = 0
	if _last == 0:
		var scene := get_tree().current_scene
		_window_scene = scene.scene_file_path if scene != null else ""
	_window_peak_bytes = maxi(_window_peak_bytes, OS.get_static_memory_usage())
	if _last > 0:
		var interval := now - _last
		_frames.append(interval)
		_elapsed += interval
		_window += interval
	_last = now
	if _window >= WINDOW_US:
		_flush_window()
	if _elapsed >= DURATION_US:
		_finish("complete")
		queue_free()


func _notification(what: int) -> void:
	if _file == null:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not _suspended:
				_suspended = true
				_flush_window()
				_write("background")
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _suspended:
				_last = 0
				_suspended = false
				_write("foreground")
		NOTIFICATION_OS_MEMORY_WARNING:
			_write("memory_warning")


func _finish(event: String) -> void:
	if _file != null:
		if is_instance_valid(SceneLoader) and SceneLoader.load_finished.is_connected(_on_load_finished):
			SceneLoader.load_finished.disconnect(_on_load_finished)
		_flush_window()
		_write(event)
		_file.close()
		_file = null


func stop_recording() -> void:
	_finish("stopped")
	queue_free()


func _exit_tree() -> void:
	_finish("interrupted")
