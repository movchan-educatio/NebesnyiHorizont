extends Node
## Run with the target renderer and preset. Pin QA_FORCE_SCALE to the same
## value for both runs. Use --fixed-fps 60 to hold the simulation step.
## QA_LIS_COMPARE=1 alternates original and tiled shadows on each segment.
## Move the armed drone along a repeatable FPV route
## while the mission, HUD and AI run. The first lap warms up the pipelines.

const ROUTE := [Vector3(-165, 30, 200), Vector3(-60, 31, 100),
		Vector3(12, 35, -30), Vector3(170, 65, -160)]
const SAMPLES := 60


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("DRONE_NO_RECORD", "1")
	call_deferred("_run")


func _run() -> void:
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.special_mission = 0
	Global.combat_mission = 12
	Global.difficulty = Global.Difficulty.RECRUIT
	Global.menu_settings["selected_map"] = "lis_forest_freestyle"
	var level := (load("res://sceneries/LisLevel.tscn") as PackedScene).instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var deadline := Time.get_ticks_msec() + 120000
	while not level.get("is_level_ready"):
		if Time.get_ticks_msec() > deadline:
			push_error("LisLevel failed to load")
			get_tree().quit(1)
			return
		await get_tree().process_frame
	level.force_close_operator_launch()
	get_tree().paused = false
	await get_tree().physics_frame
	var drone := level.get_node("Drone") as Drone
	drone.freeze = true
	level._start_mission()
	drone.flight_controller.state_armed = true
	var camera := drone.get_node("FPVCamera") as Camera3D
	camera.make_current()
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("[LIS-FPS] TAC-12 ", vp.size, " scale=", vp.scaling_3d_scale, " fov=", camera.fov)
	var compare := OS.get_environment("QA_LIS_COMPARE") == "1"
	var map := level.get_node("MapRoot/LisFreestyleMap")
	var original: Array[MeshInstance3D] = []
	var sections: Array[Node3D] = []
	if compare:
		for pair in [["Structures/z02_sawmill_concrete", "MillShadows"], ["Terrain/terrain_playable", "TerrainShadows"]]:
			if not map.has_node(pair[1]):
				push_error("Reimport the Lis terrain and structures before comparing shadows")
				get_tree().quit(1)
				return
			original.append(map.get_node(pair[0]))
			sections.append(map.get_node(pair[1]))
	for lap in range(7 if compare else 3):
		for segment in ROUTE.size() - 1:
			# Reverse order on alternate laps to balance changes in GPU clocks.
			for trial in range(2 if compare else 1):
				var tiled := not compare or (lap + trial) % 2 == 0
				if compare:
					for part in sections:
						part.visible = tiled
					for mesh in original:
						mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tiled else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				var wall: Array[float] = []
				var totals := Vector3.ZERO
				var last := Time.get_ticks_usec()
				var start: Vector3 = ROUTE[segment]
				var finish: Vector3 = ROUTE[segment + 1]
				var heading := (finish - start).normalized()
				heading.y = -0.27
				for i in range(-12, SAMPLES):
					drone.global_position = start.lerp(finish, float(maxi(i, 0)) / SAMPLES)
					drone.look_at(drone.global_position + heading)
					drone.reset_physics_interpolation()
					await get_tree().process_frame
					if not camera.current or get_tree().paused:
						push_error("Lost FPV during benchmark")
						get_tree().quit(1)
						return
					var now := Time.get_ticks_usec()
					if i >= 0:
						wall.append(float(now - last) / 1000.0)
						totals += Vector3(RenderingServer.viewport_get_measured_render_time_gpu(rid),
								Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
								Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
					last = now
				wall.sort()
				totals /= SAMPLES
				print("[LIS-FPS] tiled=%s lap=%d segment=%d fps=%.2f p95_ms=%.2f gpu_ms=%.2f primitives=%d draws=%d scale=%.2f" % [
						str(tiled), lap, segment, 1000.0 * SAMPLES / wall.reduce(func(a, b): return a + b),
						wall[ceili(SAMPLES * 0.95) - 1], totals.x, totals.y, totals.z, vp.scaling_3d_scale])
	get_tree().quit()
