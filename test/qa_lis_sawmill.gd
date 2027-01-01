extends Node
## Regression for the displaced -colonly bodies above the riverside sawmill.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	var deadline := Time.get_ticks_msec() + 90000
	while not level.get("is_level_ready"):
		if Time.get_ticks_msec() > deadline:
			push_error("LisLevel failed to load")
			get_tree().quit(1)
			return
		await get_tree().process_frame
	await get_tree().physics_frame
	var space := level.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 0.35
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = sphere
	sweep.collision_mask = 1
	var failures := 0
	# Metal roof, concrete chimney and timber beams at the old export origin.
	for start in [Vector3(-55, 15, 148), Vector3(-44, 15, 148), Vector3(-56, 21, 148)]:
		sweep.transform = Transform3D(Basis.IDENTITY, start)
		sweep.motion = Vector3(0, 0, -40)
		var fraction := space.cast_motion(sweep)[0]
		if fraction < 1.0:
			push_error("Blocked sawmill flight at %s" % (start + sweep.motion * fraction))
			failures += 1
	# The visible wall must still stop the drone.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-68, 10, 148), Vector3(-68, 10, 130), 1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.collider.name != &"z02_sawmill_concrete_body":
		push_error("Missing sawmill wall collision")
		failures += 1
	print("[LIS-SAWMILL] TAC-12 failures=", failures)
	get_tree().quit(1 if failures else 0)
