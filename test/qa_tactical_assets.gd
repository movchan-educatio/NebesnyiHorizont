extends Node
## Run with Godot --headless --path . res://test/qa_tactical_assets.tscn

const CaptureNet := preload("res://combat/capture_net.gd")

class TestDrone extends RigidBody3D:
	signal respawned
	var flight_controller := {"state_armed": true}

class TestCombat extends Node:
	var hits := 0

	func can_take_damage() -> bool:
		return true

	func capture_drone(_target: RigidBody3D) -> bool:
		hits += 1
		return true

var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_net()
	_check_unit_finishes()
	_check_fleet()
	for kind in [Vehicle.Kind.TANK, Vehicle.Kind.BMP, Vehicle.Kind.APC]:
		_check_cage(kind)
	var truck := Vehicle.new()
	truck.kind = Vehicle.Kind.TRUCK
	truck.hostile = true
	truck.variant = "ew_truck"
	add_child(truck)
	_check(truck._radar != null and truck._turret == null, "EW array binding")
	if truck._radar != null:
		var initial := truck._radar.rotation.y
		truck._animate(0.2)
		_check(not is_equal_approx(initial, truck._radar.rotation.y), "EW array rotation")
		truck.take_damage(1.0, truck.to_global(Vector3(0.0, 3.5, -1.5)))
		var stopped := truck._radar.rotation.y
		truck._animate(0.2)
		_check(is_equal_approx(stopped, truck._radar.rotation.y), "EW optics damage")
	truck.free()
	var reb := RebSystem.new()
	add_child(reb)
	reb.add_ew_dome(Vector3.ZERO, 200.0, 0.85, true, PI / 2.0)
	var mast := reb._masts.back() as Node3D
	_check(mast.scene_file_path.ends_with("ew_jammer_mast.glb"), "Field station GLB")
	_check((-mast.basis.z).is_equal_approx(Vector3.RIGHT), "Panel heading")
	reb.free()
	for variant in ["shotgun", "ew_rifle"]:
		var rig := DetailedSoldierRig.new()
		add_child(rig)
		_check(rig.setup_rig(99, variant) and rig.uses_authored_animations(), variant)
		if rig.uses_authored_animations():
			_check(rig.model.scene_file_path.ends_with("infantry_" + variant + ".glb"), variant + " model")
			_check(rig.skeleton.find_bone("WeaponMount") >= 0, variant + " mount")
			for clip in DetailedSoldierRig.AUTHORED_LOOP_ANIMS + DetailedSoldierRig.AUTHORED_ONESHOT_ANIMS:
				_check(rig.preview_clip(clip), variant + " " + clip)
				rig.clip_player.advance(0.1)
				rig.skeleton.force_update_all_bone_transforms()
				if clip == "Fire_Burst":
					_check(rig.to_local(rig.muzzle.global_position).z < -0.4, variant + " forward")
		rig.free()
	print("[TacticalAssets] failures=", failures)
	get_tree().quit(1 if failures else 0)


func _check_unit_finishes() -> void:
	for variant in ["assault", "heavy", "sniper", "shotgun", "ew_rifle"]:
		var rig := DetailedSoldierRig.new()
		add_child(rig)
		_check(rig.setup_rig(0, variant), variant + " rig")
		_check(rig.find_child("TeamPatch", true, false) == null, variant + " neutral vest")
		var cover := false
		var panel := false
		for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
			for i in part.mesh.get_surface_count():
				var mat := part.get_active_material(i) as StandardMaterial3D
				if mat == null:
					continue
				if mat.resource_name == "KnitFaceCover":
					cover = mat.vertex_color_use_as_albedo and mat.albedo_texture != null
				elif mat.resource_name == "StitchedLoopPanel":
					panel = mat.albedo_texture != null
		_check(cover, variant + " baked knit shading")
		_check(panel or variant == "sniper", variant + " neutral stitched panel")
		rig.free()
	for kind in [Vehicle.Kind.TANK, Vehicle.Kind.BMP, Vehicle.Kind.APC, Vehicle.Kind.TRUCK]:
		var vehicle := Vehicle.new()
		vehicle.kind = kind
		vehicle.hostile = true
		add_child(vehicle)
		var painted := false
		for part: MeshInstance3D in vehicle._vehicle_model.find_children("*", "MeshInstance3D", true, false):
			if part.name == &"CopeCage":
				continue
			for i in part.mesh.get_surface_count():
				var mat := part.get_active_material(i) as StandardMaterial3D
				if mat == null or mat.albedo_texture == null or not mat.vertex_color_use_as_albedo:
					continue
				if kind == Vehicle.Kind.BMP and mat.albedo_texture != Vehicle.FieldVisuals.ARMOR_PAINT:
					continue
				if not mat.uv1_triplanar:
					painted = true
		_check(painted, "Baked hull UVs %d" % kind)
		vehicle.free()


func _check_fleet() -> void:
	for variant in ["heli", "shahed", "cruise_missile", "recon_uav", "ural"]:
		var unit := Vehicle.new()
		unit.hostile = true
		if Vehicle.VARIANTS.has(variant):
			unit.variant = variant
			unit.kind = Vehicle.VARIANTS[variant].kind
		else:
			unit.kind = Vehicle.Kind.HELI if variant == "heli" else Vehicle.Kind.SHAHED
		add_child(unit)
		_check(unit._vehicle_model != null, variant + " GLB")
		_check(unit.find_child("WeakSpot_*", true, false) == null, variant + " invisible weak spots")
		_check(unit._weak_spots.size() == 2, variant + " hit regions")
		if variant == "heli":
			_check(unit._rotor != null and unit._tail_rotor != null, "Helicopter rotors")
		if variant == "ural" and unit._weak_spots.size() == 2:
			var engine := unit.to_global(unit._weak_spots[0].pos)
			var ammo := unit.to_global(unit._weak_spots[1].pos)
			_check(is_equal_approx(unit._weak_spot_multiplier(engine), 1.70), "Engine damage")
			_check(is_equal_approx(unit._weak_spot_multiplier(ammo), 1.60), "Ammo damage")
			unit._weak_spot_multiplier(engine)
			_check(unit._bonus_points == 85, "Each module scores only once")
		unit.free()
	for i in 2:
		var drone := EnemyKamikazeDrone.new()
		drone.variant = i
		add_child(drone)
		var rotors := 4 if i == 0 else 6
		_check(drone._props.size() == rotors, "Independent rotors %d" % i)
		_check(drone._model.find_children("*", "MeshInstance3D", true, false).size() == rotors + 3,
				"One body, one mesh per rotor and two lights %d" % i)
		drone.free()


func _check_cage(kind: int) -> void:
	var vehicle := Vehicle.new()
	vehicle.kind = kind
	vehicle.hostile = true
	add_child(vehicle)
	var cage := vehicle._vehicle_model.find_child("CopeCage", true, false) as MeshInstance3D
	_check(cage != null and vehicle._armor_hitbox.has_cope_cage, "Cage binding %d" % kind)
	if cage != null:
		var local := vehicle.global_transform.affine_inverse() * cage.global_transform
		_check(local.origin.is_zero_approx() and local.basis.orthonormalized().is_equal_approx(Basis.IDENTITY),
				"Cage ground frame %d" % kind)
		var hull := AABB()
		for node in vehicle._vehicle_model.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			if part == cage:
				continue
			var xf := cage.global_transform.affine_inverse() * part.global_transform
			for point in part.mesh.get_faces():
				hull = hull.expand(xf * point)
		# The authored span includes the gun. It is now mounted outside Model.
		hull = hull.expand(cage.to_local(vehicle._muzzle_world()))
		print("[TacticalAssets] hull in cage frame ", kind, " ", hull)
		_check(absf(hull.size.z - Vehicle.CAGE_MODULES[kind].length) < 0.04, "Cage fit %d" % kind)
		var wire := cage.get_active_material(1) as StandardMaterial3D
		_check(wire != null and wire.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "Cage cutout")
		var armor := vehicle._armor_hitbox
		_check(not armor.evaluate_hit(Vector3.UP, 1.0).cage_blocked, "Cage clearance")
		var roof := Vector3.UP * armor.hull_box.y
		_check(armor.evaluate_hit(roof, 1.0).cage_blocked and cage.visible, "Cage absorbs")
		_check(armor.evaluate_hit(roof, 300.0).cage_destroyed and not cage.visible, "Cage breach")
		vehicle._apply_visual_lod(1)
		vehicle._apply_visual_lod(0)
		_check(not cage.visible, "Breached cage stays hidden")
	vehicle.free()


func _test_net() -> void:
	var drone := TestDrone.new()
	drone.freeze = true
	add_child(drone)
	var source := StaticBody3D.new()
	add_child(source)
	var combat := TestCombat.new()
	add_child(combat)
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	wall.add_child(col)
	wall.position = Vector3(0, 0, -5)
	add_child(wall)
	for scenario in ["blocked", "dodge", "hit"]:
		drone.position = Vector3(0, 0, -10)
		await get_tree().physics_frame
		_check(CaptureNet.launch(source, drone, Vector3.ZERO, combat), "Launch " + scenario)
		var net := get_node("CaptureNet")
		net.set_physics_process(false)
		if scenario == "dodge":
			# Inside the old radius, just outside the smaller deployed net.
			drone.position.x = 1.3
		for i in 120:
			net._physics_process(1.0 / 60.0)
			if net.is_queued_for_deletion() or net.get_parent() == drone:
				break
		if scenario == "hit":
			_check(net.get_parent() == drone and net.visible, "Net stays on captured drone")
			_check_wrap(net)
			drone.respawned.emit()
		_check(net.is_queued_for_deletion(), "Net expires " + scenario)
		_check(combat.hits == (1 if scenario == "hit" else 0), "Net contact " + scenario)
		if scenario == "blocked":
			wall.queue_free()
		await get_tree().process_frame
	drone.free()
	source.free()
	combat.free()


func _check_wrap(net: CaptureNet) -> void:
	var samples := PackedVector3Array([
		Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN,
		Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0), Vector3(0, 0.5, 0), Vector3(0, -0.5, 0)
	])
	var closed: PackedVector3Array = net._wrap_shape(samples, 1.0, 1.0)[Mesh.ARRAY_VERTEX]
	for i in range(2, 5):
		_check(closed[1].is_equal_approx(closed[i]), "All four edges gather behind the drone")
	for point in closed:
		_check(is_equal_approx(point.distance_to(net.wrap_center), net.wrap_radius), "Spherical wrap")
	for pair in [[0, 1], [5, 6], [7, 8]]:
		_check(is_equal_approx(closed[pair[0]].distance_to(closed[pair[1]]), 2.0 * net.wrap_radius),
				"Net covers opposite sides")
