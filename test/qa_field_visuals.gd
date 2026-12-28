extends Node3D
## Run once per QA_FIELD=Lis|Airport|Ruins, with --headless --fixed-fps 60.
var failures := 0
var credits := 0
var level: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("[FIELD] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _credit(_points: int) -> void:
	credits += 1


func _check_breach(tank: Vehicle, which: String) -> void:
	var target: CollisionShape3D
	var neighbour: CollisionShape3D
	var blast_target: CollisionShape3D
	var panels := 0
	var columns := 0
	var racks := 0
	for body in get_tree().get_nodes_in_group(&"field_breakable"):
		var tag := String(body.name)
		if tag.begins_with("Hangar_") and tag.ends_with("_Walls"):
			panels += body.get_child_count()
			for part: CollisionShape3D in body.get_children():
				racks += int(part.has_meta(&"field_trim"))
				if tag == "Hangar_A_Walls" and part.position.z > 0 and absf(part.position.x - 4.69) < 0.1:
					target = part
					neighbour = body.get_child(0) if part.get_index() != 0 else body.get_child(11)
		elif tag.begins_with("Hangar_") and tag.ends_with("_Columns"):
			columns += body.get_child_count()
			if tag == "Hangar_B_Columns":
				blast_target = body.get_child(0)
		elif tag.begins_with("z06_ruins_stone_Section_"):
			panels += 1
			if tag.ends_with("_4"):
				target = body.get_child(0)
			elif tag.ends_with("_5"):
				neighbour = body.get_child(0)
		elif tag.begins_with("z01_basecamp_wood_Section_"):
			columns += 1
			if tag.ends_with("_1"):
				blast_target = body.get_child(0)
		elif tag == "BreakablePiers":
			target = body.get_child(4)
			neighbour = body.get_child(8)
			blast_target = body.get_child(12)
	if which == "Airport":
		_check(panels == 60 and columns == 50 and racks == panels, "five hangars with matched racks %d/%d/%d" % [panels, columns, racks])
	elif which == "Lis":
		_check(panels == 15 and columns == 2, "stone bays and cabins %d/%d" % [panels, columns])
	_check(target != null and neighbour != null, "building sections registered")
	if not target or not neighbour:
		return
	var center := target.global_position
	var outward := target.global_basis.z.normalized()
	if which == "Lis":
		center.y = level._find_ground_y(center.x, center.z)
	else:
		center.y -= target.shape.size.y * 0.5
	var probe := center + Vector3.UP * 1.2
	var ray := PhysicsRayQueryParameters3D.create(probe + outward * 2, probe - outward * 2, 1, [tank.get_rid()])
	var space := get_world_3d().direct_space_state
	var first := space.intersect_ray(ray)
	_check(first.get("collider") == target.get_parent(), "intact building blocks ray " + str(probe))
	var pose := tank.global_transform
	tank.global_basis = target.global_basis.orthonormalized().scaled(pose.basis.get_scale())
	var sensor := tank._front.get_child(0) as CollisionShape3D
	var length := absf((sensor.global_position - tank.global_position).dot(outward))
	tank.global_position = center + outward * (length + 2.0)
	await get_tree().physics_frame
	var blocked := tank._is_path_blocked(-outward, length + 3.0)
	_check(not blocked, "heavy steering permits approach")
	for step in range(ceili((length + 5.0) * 2.0)):
		tank.global_position -= outward * 0.5
		await get_tree().physics_frame
	_check(target.disabled and not neighbour.disabled, "bumper opens only the contacted bay")
	_check(space.intersect_ray(ray).is_empty(), "no residual wall after crossing")
	tank.global_transform = pose
	if blast_target:
		var cabin_ray: PhysicsRayQueryParameters3D
		if which == "Lis":
			var cabin := blast_target.global_position + Vector3.RIGHT * 2.0
			cabin_ray = PhysicsRayQueryParameters3D.create(cabin + Vector3.UP * 5.0, cabin, 1)
			_check(space.intersect_ray(cabin_ray).get("collider") == blast_target.get_parent(), "solid cabin roof")
		var blast := Explosion.new()
		blast.damage = 15.0
		blast.radius = 4.0
		blast.position = blast_target.global_position
		level.add_child(blast)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(blast_target.disabled, "building section destroyed by blast")
		if cabin_ray:
			_check(space.intersect_ray(cabin_ray).is_empty(), "no residual cabin roof")
	else:
		_check(false, "missing blast target")


func _run() -> void:
	var which := OS.get_environment("QA_FIELD")
	if which.is_empty():
		which = "Airport"
	assert(which in ["Airport", "Lis", "Ruins"])
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	OS.set_environment("DRONE_NO_RECORD", "1")
	Global.play_mode = Global.PlayMode.COMBAT
	Global.special_mission = 0
	Global.combat_mission = 1
	Global.drone_preset = 2
	Global.chain_briefing_pending = false
	level = load("res://sceneries/%sLevel.tscn" % which).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for i in 600:
		get_tree().paused = false
		await get_tree().process_frame
		if level.get("is_level_ready") == true:
			break
	_check(level.get("is_level_ready") == true, which + " ready")
	get_tree().paused = false
	await get_tree().physics_frame
	if OS.has_environment("QA_FIELD_SHOTS"):
		print("[FIELD] baseline textures=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
				" buffers=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED))
	var batch: StaticBody3D
	var sections := 0
	var checked_index := false
	for body in get_tree().get_nodes_in_group(&"field_breakable"):
		sections += body.get_child_count()
		if not checked_index and (body.name == &"BreakablePiers" or "TreeCol_" in body.name or "_trunk_col" in body.name):
			checked_index = true
			preload("res://combat/field_breakage.gd").strike(body, 0)
			await get_tree().physics_frame
			await get_tree().physics_frame
			_check(body.get_child(0).disabled, "indexed section " + String(body.name))
		if body.get_child_count() > 1 and (not batch or "crate" in String(body.name).to_lower()):
			batch = body
	_check(checked_index, "tree or facade batch registered")
	_check(batch != null, "breakable map shapes %d" % sections)
	var tank := Vehicle.new()
	tank.kind = Vehicle.Kind.TANK
	level.add_child(tank)
	tank.set_physics_process(false)
	_check(tank._front != null and tank._visuals != null, "heavy front sensor")
	if batch and tank._front:
		var part := batch.get_child(0) as CollisionShape3D
		var other := batch.get_child(1) as CollisionShape3D
		var sensor := tank._front.get_child(0) as CollisionShape3D
		tank.global_position += part.global_position - sensor.global_position
		for i in 5:
			await get_tree().physics_frame

		_check(part.disabled, "real bumper contact " + String(batch.name))
		_check(not other.disabled, "unrelated shape still solid")
		var blast := Explosion.new()
		blast.damage = 15.0
		blast.radius = 2.0
		blast.position = other.global_position
		level.add_child(blast)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_check(other.disabled, "blast disables second shape")
	if tank._front:
		await _check_breach(tank, which)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(180, 1, 90)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, 149.5, 0)
	level.add_child(floor_body)
	tank.global_position = Vector3(-50, 150, 0)
	await get_tree().physics_frame
	var hull := tank._vehicle_model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_check(hull.get_active_material(0) is ShaderMaterial, "PBR hull")
	var shots := OS.has_environment("QA_FIELD_SHOTS") and DisplayServer.get_name() != "headless"
	if shots:
		var view := Camera3D.new()
		level.add_child(view)
		view.global_position = tank.global_position + Vector3(14, 9, -18)
		view.look_at(tank.global_position + Vector3.UP * 3)
		view.make_current()
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.mesh = BoxMesh.new()
		floor_mesh.mesh.size = box.size
		floor_body.add_child(floor_mesh)
		for i in 12:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://.godot/field-hull.png")
	var baseline: int = level.get("_mission_targets_destroyed")
	var before: float = tank._track_mats[0].uv1_offset.y
	tank._update_field_motion(0.15, tank.global_position + Vector3.BACK)
	_check(not is_equal_approx(before, tank._track_mats[0].uv1_offset.y), "distance-driven tracks")
	tank.destroyed.connect(_credit)
	tank.take_damage(1.0)
	_check(is_instance_valid(tank._damage_fx), "nonlethal smoke")
	tank.take_damage(50000)
	tank.take_damage(50000)
	_check(tank.is_destroyed and not tank.is_physics_processing(), "settled tank")
	_check(hull.get_instance_shader_parameter(&"scorch") == 1.0, "charred hull")
	var burning := false
	for fx in get_tree().get_nodes_in_group(&"field_plumes"):
		if fx.has_node("CORE") and fx.has_node("FLAME") and fx.has_node("SMOKE") and fx.has_node("SPARKS"):
			burning = true
	_check(burning, "four GPU burn layers")
	var aircraft: Array[Vehicle] = []
	for variant: String in ["heli", "", "recon_uav", "cruise_missile"]:
		var unit := Vehicle.new()
		unit.kind = Vehicle.Kind.HELI if variant == "heli" else Vehicle.Kind.SHAHED
		unit.variant = "" if variant == "heli" else variant
		level.add_child(unit)
		unit.global_position = Vector3(-14 + 16 * aircraft.size(), 166, 18)
		unit.destroyed.connect(_credit)
		unit.take_damage(50000)
		unit.take_damage(50000)
		_check(unit._crash_falling and unit._sweep != null and unit._vehicle_model.visible,
				"airborne " + (variant if variant else "shahed"))
		aircraft.append(unit)
	var soldier := EnemyRifleman.new()
	level.add_child(soldier)
	soldier.global_position = Vector3(45, 150, 0)
	soldier.destroyed.connect(_credit)
	_check(soldier._shadow != null and soldier._detailed_rig.has_collapse(), "shadow and collapse available")
	soldier._detailed_rig.set_mobile_animation_lod(400.0)
	soldier._detailed_rig.set_process(false)
	soldier.take_damage(50000)
	soldier.take_damage(50000)
	var fpv := EnemyKamikazeDrone.new()
	level.add_child(fpv)
	fpv.global_position = Vector3(60, 158, 0)
	fpv.destroyed.connect(_credit)
	fpv.take_damage(50000)
	fpv.take_damage(50000)
	if shots:
		for i in 125:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://.godot/field-fire.png")
		print("[FIELD] Vulkan reported textures=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
				" buffers=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED))
	for i in 180:
		get_tree().paused = false
		await get_tree().physics_frame
	for unit in aircraft:
		_check(not unit._crash_falling and absf(unit.global_position.y - 150.18) < 0.1,
				"surface impact " + (unit.variant if unit.variant else str(unit.kind)) + " " + str(unit.global_position))
	_check(not is_instance_valid(fpv), "FPV impact")
	_check(soldier._detailed_rig._death_progress == 1.0 and absf(soldier.global_position.y - 150) < 0.05,
			"culled infantry completed collapse")
	_check(credits == 7 and baseline == level.get("_mission_targets_destroyed"),
			"single destroyed signal per unit, independent of impact")
	_check(get_tree().get_node_count_in_group(&"falling_sections") == 0, "temporary debris released")
	print("[FIELD] ", which, " failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)
