extends Node

const Watchdog = preload("res://scripts/util/mobile_build_watchdog.gd")

class StalledLevel extends Node:
	var is_level_ready := false
	var _load_progress_pct := 82.0

var errors := 0
var result: Array = []


func check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		errors += 1
	else:
		print("[WATCHDOG] PASS ", label)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _run() -> void:
	var guard := Watchdog.new()
	guard.begin(0, 82.0)
	check(not guard.expired(30211, 82.0), "slow upload does not force reveal")
	check(not guard.expired(59000, 95.0), "progress refreshes stall deadline")
	guard.suspend(true, 59100)
	check(not guard.expired(300000, 95.0), "suspended time excluded")
	guard.suspend(false, 301000)
	check(not guard.expired(301001, 95.0), "return from background")
	guard.begin(0, 0)
	for i in range(1, 6):
		check(not guard.expired(3000 * i, 0), "not stalled frame %d" % i)
	check(guard.expired(18000, 0), "stalled build detected")
	guard.begin(0, 0)
	check(guard.expired(120000, 90), "absolute active time bound")

	var tree := get_tree()
	tree.current_scene = null
	var level := StalledLevel.new()
	tree.root.add_child(level)
	tree.current_scene = level
	SceneLoader._target_scene = level
	SceneLoader._state = SceneLoader.State.WAIT_LEVEL_BUILD
	SceneLoader._map_id = "stalled_fixture"
	SceneLoader._stage_start_ms = Time.get_ticks_msec() - 121000
	SceneLoader._load_started_ms = SceneLoader._stage_start_ms
	SceneLoader._mobile_watchdog.begin(SceneLoader._stage_start_ms, 82)
	SceneLoader.load_finished.connect(func(mid: String, ok: bool): result.append([mid, ok]))
	check(not SceneLoader.start_menu_load(SceneLoader.MOBILE_MENU), "active load rejects duplicate request")
	SceneLoader._process(0)
	check(not level.is_level_ready, "unbuilt scene stays unready")
	check(result == [["stalled_fixture", false]], "one failure signalled")
	check(SceneLoader.get_last_load_metrics().get("timed_out", false), "failure recorded")
	var end := Time.get_ticks_msec() + 30000
	while SceneLoader.is_loading() and Time.get_ticks_msec() < end:
		await tree.process_frame
	check(tree.current_scene != null and tree.current_scene.scene_file_path == SceneLoader.MOBILE_MENU, "returned to mobile menu")
	check(not is_instance_valid(level), "old scene freed")
	check(result == [["stalled_fixture", false], ["menu", true]], "recovery completed once")
	Audio.stop_menu_music()
	await tree.create_timer(0.5).timeout
	print("[WATCHDOG] failures=", errors)
	tree.quit(1 if errors else 0)
