extends Node

var failures := 0

func _ready() -> void:
	await get_tree().process_frame
	print("HID devices ", Input.get_connected_joypads())
	var capture := OS.has_environment("RING_SHOTS")
	for id in ["Airport", "Ruins", "Lis", "OilRig"]:
		Global.play_mode = Global.PlayMode.TRAINING
		Global.combat_training = false
		Global.special_mission = 0
		Global.difficulty = int(OS.get_environment("RING_DIFF"))
		Global.menu_settings["selected_map"] = "lis_forest_freestyle" if id == "Lis" else id.to_lower()
		Global.drone_preset = 10
		var level: Node = load("res://sceneries/%sLevel.tscn" % id).instantiate()
		get_tree().root.add_child(level)
		for i in 180:
			await get_tree().physics_frame
			if i >= 6 and (not level._rig_gate_triggers.is_empty() if id == "OilRig" else not level._training_rings.is_empty()):
				break
		await get_tree().physics_frame
		await get_tree().physics_frame
		var gates: Array = level._rig_gate_triggers if id == "OilRig" else level._training_rings
		var drone := level.get_node("Drone") as CollisionObject3D
		print("START ", id, " ", Global.difficulty, " ", gates.size())
		var space := get_viewport().world_3d.direct_space_state
		var exclude: Array[RID] = [drone.get_rid()]
		var sweep := PhysicsShapeQueryParameters3D.new()
		sweep.exclude = exclude
		sweep.collision_mask = 1
		var sphere := SphereShape3D.new()
		sphere.radius = 0.35
		sweep.shape = sphere
		if gates.is_empty() or level._route_guide == null:
			print("NO ROUTE ", id)
			failures += 1
			level.queue_free()
			continue
		level._route_guide.clear_cache()
		var camera := Camera3D.new()
		var sheet: Image
		if capture:
			level.add_child(camera)
			camera.current = true
			sheet = Image.create(1200, 120 * ceili(gates.size() / 5.0), false, Image.FORMAT_RGB8)
		else:
			camera.free()
		var distance := 0.0
		var turns := 0
		var previous := Vector3.ZERO
		if not level._route_guide._mobile_course:
			failures += 1
		for i in gates.size():
			if id == "OilRig":
				level._sync_oilrig_active_gate()
				level._rig_gates_passed[gates[i].get_meta("gate_idx")] = true
			else:
				level._rings_passed = i
				level._update_course_route_guide()
			var guide = level._route_guide
			var path: PackedVector3Array = guide._last_paths[0]
			if path.size() < 2 or path[-1].distance_to(gates[i].global_position) > 0.1:
				failures += 1
				print("BAD END ", i + 1)
			for j in range(1, path.size()):
				sweep.transform = Transform3D(Basis.IDENTITY, path[j-1])
				sweep.motion = path[j] - path[j-1]
				distance += sweep.motion.length()
				if previous.angle_to(sweep.motion) > PI / 3.0:
					turns += 1
				previous = sweep.motion
				if space.cast_motion(sweep)[0] < 1.0 or guide._segment_blocked(path[j-1], path[j], space, exclude):
					print("BLOCK ", id, " ", i+1, " ", path[j-1], " ", path[j])
					failures += 1
					break
			if capture and path.size() >= 2:
				var eye := path[-1].move_toward(path[-2], 12.0)
				camera.look_at_from_position(eye, path[-1], Vector3.RIGHT if absf(previous.normalized().y) > 0.99 else Vector3.UP)
				await RenderingServer.frame_post_draw
				var frame := get_viewport().get_texture().get_image()
				frame.convert(Image.FORMAT_RGB8)
				frame.resize(240, 120)
				sheet.blit_rect(frame, Rect2i(0, 0, 240, 120), Vector2i(i % 5, floori(i / 5.0)) * Vector2i(240, 120))
		print("COURSE ", id, " meters=", roundi(distance), " turns>60=", turns)
		if capture and sheet.save_png("res://qa_shots/%s_%d.png" % [id, Global.difficulty]) != OK:
			failures += 1
		level.queue_free()
		await get_tree().process_frame
	print("ROUTES failures=", failures)
	get_tree().quit(int(failures > 0))
