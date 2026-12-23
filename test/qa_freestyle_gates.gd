extends Node

## Regression audit for the non-combat freestyle checkpoint objects only.
## Run one level at a time: --headless res://test/qa_freestyle_gates.tscn -- RuinsLevel
const COUNTS := {"RuinsLevel": 29, "AirportLevel": 24}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_name: String = args[0] if not args.is_empty() else "RuinsLevel"
	if not COUNTS.has(scene_name):
		push_error("[GATE_QA] Unknown freestyle level")
		get_tree().quit(2)
		return
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.special_mission = 0
	var packed := load("res://sceneries/%s.tscn" % scene_name) as PackedScene
	if packed == null:
		get_tree().quit(2)
		return
	var level := packed.instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	var deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < deadline:
		var rings: Array = level.get("_training_rings")
		if rings.size() == int(COUNTS[scene_name]):
			break
		await get_tree().create_timer(0.25, true).timeout
	var rings: Array = level.get("_training_rings")
	var specs: Array = level.get("_freestyle_ring_specs")
	if rings.size() != int(COUNTS[scene_name]) or specs.size() != rings.size():
		push_error("[GATE_QA] %s incomplete: rings=%s specs=%s" % [scene_name, rings.size(), specs.size()])
		get_tree().quit(2)
		return
	get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := level.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	query.shape = sphere
	query.collision_mask = 1
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var player := level.get_node_or_null("Drone") as CollisionObject3D
	if player != null:
		query.exclude = [player.get_rid()]
	var failures := 0
	var neighborhood_warnings := 0
	for i in range(rings.size()):
		var ring := rings[i] as Area3D
		var spec: Dictionary = specs[i]
		var label := str(spec.get("tag", i + 1))
		if ring == null or not is_instance_valid(ring):
			failures += 1
			print("[GATE_QA] FAIL ", label, " missing")
			continue
		var dir: Vector3 = spec["dir"]
		if int(ring.get_meta("ring_shape")) == 1:
			dir.y = 0.0
		dir = dir.normalized()
		var normal := -ring.global_transform.basis.z.normalized()
		var aligned := dir.dot(normal) > 0.98
		# Test the visible hole, not the solid frame or nearby scene decorations.
		var radius := float(ring.get_meta("ring_radius"))
		var basis := ring.global_transform.basis.orthonormalized()
		var colliders: Array[String] = []
		for offset in [Vector3.ZERO, Vector3.RIGHT * radius * 0.4,
				Vector3.LEFT * radius * 0.4, Vector3.UP * radius * 0.4,
				Vector3.DOWN * radius * 0.4]:
			query.transform = Transform3D(Basis.IDENTITY, ring.global_position + basis * offset)
			for hit in space.intersect_shape(query, 16):
				var collider := hit.get("collider") as Node
				if collider != null and not colliders.has(str(collider.get_path())):
					colliders.append(str(collider.get_path()))
		var ok := aligned and colliders.is_empty()
		if not ok:
			failures += 1
		# Inspect neighboring gameplay space as an advisory, independently of
		# the checkpoint's opening. A bend in a course may legitimately
		# prevent a straight-line sweep without blocking the checkpoint.
		query.transform = Transform3D(Basis.IDENTITY, ring.global_position)
		var blocked := false
		for sign_dir in [-1.0, 1.0]:
			query.motion = normal * float(sign_dir) * 8.0
			var fractions := space.cast_motion(query)
			if fractions.size() != 2 or fractions[0] < 0.999:
				blocked = true
		query.motion = Vector3.ZERO
		if blocked:
			neighborhood_warnings += 1
		print("[GATE_QA] ", "PASS" if ok else "FAIL", " ", scene_name, " #", i + 1, " visual_aligned=", aligned, " opening_overlap=", colliders.size(), " straight_neighborhood_warning=", blocked)
	print("[GATE_QA] ", scene_name, " total=", rings.size(), " failures=", failures, " neighborhood_warnings=", neighborhood_warnings)
	if args.has("--render-check"):
		var rendered := await _capture_game_view(scene_name)
		if not rendered:
			failures += 1
	get_tree().quit(0 if failures == 0 else 1)


func _capture_game_view(scene_name: String) -> bool:
	if DisplayServer.get_name() == "headless":
		push_error("[GATE_QA] Render check requires a real viewport")
		return false
	for i in range(3):
		await RenderingServer.frame_post_draw
	var viewport := get_viewport()
	if viewport.get_camera_3d() == null:
		push_error("[GATE_QA] Active game camera not found")
		return false
	var frame := viewport.get_texture().get_image()
	if frame == null or frame.is_empty():
		push_error("[GATE_QA] Empty game frame")
		return false
	var save_path := "res://.godot/qa_freestyle_view_%s.png" % scene_name
	var result := frame.save_png(save_path)
	print("[GATE_QA] rendered=", result == OK, " view=", frame.get_size(), " file=", save_path)
	return result == OK
