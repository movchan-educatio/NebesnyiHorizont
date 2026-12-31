extends Node
## Run with the mobile renderer to verify actual recorded pixels, or headless for timing.
var failures := 0
var physics_ticks := 0


func _physics_process(_delta: float) -> void:
	physics_ticks += 1


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("[REPLAY] ", "PASS " if ok else "FAIL ", message)


func _ready() -> void:
	_run.call_deferred()


func _check_loadouts(replay: ReconKillCamDirector) -> void:
	# Exercise the level's impact handler without loading a map or spawning AI.
	var level := preload("res://sceneries/BigLevel.gd").new()
	var controller := DroneWeaponController.new()
	level._kill_cam = replay
	level._weapon_controller = controller
	for target in [EnemyRifleman.new(), Vehicle.new()]:
		var kind := "infantry" if target is EnemyRifleman else "vehicle"
		for weapon in ["shotgun", "mg", "launcher", "rocket", "none"]:
			controller.weapon_id = weapon
			level.notify_player_impact(target, false)
			var hit := replay.is_active()
			level.notify_player_impact(target, true)
			var expected: bool = weapon == "none"
			check(hit == expected and replay.is_active() == expected and replay.has_destruction() == expected,
					"%s %s hit and destruction" % [weapon, kind])
			replay.cancel()
		target.free()
	controller.free()
	level.free()


func _run() -> void:
	var tree := get_tree()
	var live := ColorRect.new()
	live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(live)
	live.color = Color.RED
	var replay := ReconKillCamDirector.new()
	add_child(replay)
	replay.start_recording()
	if DisplayServer.get_name() == "headless":
		_check_loadouts(replay)
	await tree.create_timer(3.2).timeout
	live.color = Color.GREEN
	await tree.create_timer(1.5).timeout
	replay.trigger(false)
	check(replay.is_active() and not replay.has_destruction(), "nonlethal hit")
	live.color = Color.BLUE
	replay.trigger(true)
	check(replay.has_destruction(), "one clip upgraded to destruction")
	while not replay._playing:
		await tree.process_frame
	var start := Time.get_ticks_usec()
	var ticks := physics_ticks
	check(tree.paused, "world paused")
	live.color = Color.MAGENTA
	var colors: Array[Color] = []
	while replay.is_active():
		if DisplayServer.get_name() != "headless" and colors.size() < 3:
			var offsets := [0.4, 1.9, 3.85]
			if replay._elapsed >= offsets[colors.size()]:
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				colors.append(image.get_pixel(image.get_width() >> 1, image.get_height() >> 1))
		await tree.process_frame
	var elapsed := (Time.get_ticks_usec() - start) / 1000000.0
	check(absf(elapsed - 4.0) < 0.15, "automatic duration %.3fs" % elapsed)
	check(not tree.paused and physics_ticks - ticks <= 2, "physics suspended and resumed")
	if DisplayServer.get_name() != "headless":
		check(colors.size() == 3 and colors[0].r > 0.95 and colors[0].b < 0.05 and colors[1].g > 0.95 \
				and colors[2].b > 0.95 and colors[2].r < 0.05, "past frames and aftermath %s" % [colors])
		check(replay._pages.size() <= replay.CAPACITY / replay.PAGE_SIZE, "bounded GPU storage")
	replay.reset_history()
	check(replay._count == 0, "fresh history on respawn")
	replay.trigger(false)
	while not replay._playing:
		await tree.process_frame
	replay.queue_free()
	await tree.process_frame
	check(not tree.paused, "scene exit releases pause")
	tree.quit(0 if failures == 0 else 1)
