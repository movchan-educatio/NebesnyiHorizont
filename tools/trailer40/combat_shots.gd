extends RefCounted

## Strikes on enemy vehicles: FPV dives with the real OSD and signal loss, and
## the same kind of hit filmed from behind a hero drone.

const Flight = preload("res://tools/trailer40/flight.gd")
const VtxLoss = preload("res://combat/vtx_loss.gd")
const LANES := [0.0, 72.0, 143.0, 10.0, -105.0, 212.0]
## Frame of the hit in each kind of shot.
const FPV_HIT := 66
const EXT_HIT := 36
## name, vehicle, view, lane slot, approach bearing relative to the sun
const SHOTS := {
	"combat": [
		["tank_fpv", "TANK", "fpv", 0, 0.5],
		["tank_ext", "TANK", "ext", 1, -0.6],
		["bmp_fpv", "BMP", "fpv", 2, -0.7],
		["apc_ext", "btr8", "ext", 3, 0.7],
		["sam_fpv", "SAM", "fpv", 4, 0.8],
		["mlrs_ext", "mlrs", "ext", 5, -0.5],
	],
	"combat2": [
		["heli_fpv", "HELI", "fpv", 0, 0.9],
		["shahed_fpv", "SHAHED", "fpv", 1, 0.0],
		["launcher_ext", "oreshnik", "ext", 1, 0.6],
		["spaag_fpv", "spaag", "fpv", 4, -0.8],
		["truck_ext", "ural", "ext", 2, -0.7],
		["heli_ext", "HELI", "ext", 3, 0.6],
	],
}


static func run(director: Node, job: String) -> void:
	await director.load_level("airport", Global.PlayMode.COMBAT, 0)
	var level: Node3D = director.level
	var combat := level.get_node_or_null("CombatSystem")
	if combat != null:
		combat.set("drone_health", 1.0e9)
	var kill_cam: Node = level.get("_kill_cam")
	if kill_cam != null:
		kill_cam.set_process(false)
	var sun := _sun_bearing(level)
	var flight = Flight.new(director)
	flight.paint("violet_storm")
	var index := 0
	for shot in SHOTS[job]:
		var target: Node3D = await _spawn(director, shot[1], shot[3], index)
		index += 1
		var bearing: float = sun + shot[4]
		if shot[2] == "fpv":
			await _fpv(director, flight, shot[0], target, bearing)
		else:
			await _external(director, flight, shot[0], target, bearing)
		if is_instance_valid(target):
			target.queue_free()


## Compass bearing towards the sun, so that the cameras see lit faces.
static func _sun_bearing(level: Node3D) -> float:
	var best := 0.0
	var bearing := 0.0
	for node in level.find_children("*", "DirectionalLight3D", true, false):
		var light := node as DirectionalLight3D
		if light.light_energy > best:
			best = light.light_energy
			var towards := light.global_basis.z
			bearing = atan2(towards.x, towards.z)
	return bearing


static func _airborne(target: Node3D) -> bool:
	return target.get("kind") in [Vehicle.Kind.HELI, Vehicle.Kind.SHAHED]


static func _length(target: Node3D) -> float:
	var key: String = target.get("variant")
	if key in Vehicle.VARIANTS:
		return float(Vehicle.VARIANTS[key].size) * 1.8
	return float(Vehicle.MODEL_SIZE[target.get("kind")]) * 1.8


static func _spawn(director: Node, key: String, slot: int, index: int) -> Node3D:
	var x := -700.0 + slot * 244.0
	var origin := Vector3(x, 0.0, -675.0 - x * 0.014 + LANES[slot])
	var vehicle := Vehicle.new()
	if key in Vehicle.VARIANTS:
		vehicle.variant = key
		vehicle.kind = Vehicle.VARIANTS[key].kind
	else:
		vehicle.kind = Vehicle.Kind[key]
	var air := vehicle.kind == Vehicle.Kind.HELI or vehicle.kind == Vehicle.Kind.SHAHED
	if air:
		origin = Vector3(-220.0 + 66.0 * slot, 55.0 + 6.0 * slot, -270.0 + 52.0 * slot)
	vehicle.hostile = false
	vehicle.cruise_height = origin.y
	vehicle.move_speed = 16.0 if air else 4.2
	vehicle.position = origin
	director.level.add_child(vehicle)
	var side := 1.0 if index % 2 == 0 else -1.0
	vehicle.set_waypoints([origin, origin + Vector3.RIGHT * side * 150.0])
	await director.wait_frames(30)
	var beacon := vehicle.get_node_or_null("FriendlyConvoyBeacon")
	if beacon != null:
		beacon.free()
	print("[TRAILER] target ", key, " at ", vehicle.global_position)
	return vehicle


static func _aim(target: Node3D) -> Vector3:
	return target.global_position + Vector3.UP * (0.0 if _airborne(target) else 1.3)


static func _dive(aim: Vector3, dir: Vector3, distance: float, height: float, s: float) -> Vector3:
	var start := aim + dir * distance + Vector3.UP * height
	var control := aim + dir * distance * 0.46 + Vector3.UP * height * 0.92
	return start.lerp(control, s).lerp(control.lerp(aim, s), s)


static func _detonate(director: Node, target: Node3D, point: Vector3, signal_lost: bool) -> void:
	var level: Node3D = director.level
	Explosion.spawn(level, point, 9.0, 99999.0)
	if is_instance_valid(target):
		target.call("take_damage", 99999.0, point)
	if level.has_method("add_camera_trauma"):
		level.call("add_camera_trauma", 0.9)
	if signal_lost:
		VtxLoss.show_hit(level, true)


static func _fpv(director: Node, flight: RefCounted, name: String, target: Node3D,
		bearing: float) -> void:
	var dir: String = director.shot_dir(name)
	var air := _airborne(target)
	var distance := 46.0 if air else 62.0
	var height := 9.0 if air else 25.0
	var approach := Vector3(sin(bearing), 0.0, cos(bearing))
	var previous := _aim(target)
	director.set_ui("game")
	flight.fpv.current = true
	flight.reset()
	for f in range(-14, FPV_HIT):
		var s := pow(clampf(float(f) / FPV_HIT, 0.0, 1.0), 1.35)
		var point := _aim(target)
		if air:
			var motion := point - previous
			motion.y = 0.0
			if motion.length() > 0.01:
				approach = approach.slerp(-motion.normalized(), 0.12).normalized()
		previous = point
		var position := _dive(point, approach, distance, height, s)
		var side := approach.cross(Vector3.UP).normalized()
		var wobble := sin(f * 0.31) * 0.6 + sin(f * 0.77) * 0.3
		position += (side * wobble + Vector3.UP * sin(f * 0.23) * 0.4) * (1.0 - s)
		if f < 0:
			position += approach * (-f * 0.6)
		var roll := deg_to_rad(sin(f * 0.14) * 9.0 * (1.0 - s))
		flight.place(position, point - position, roll)
		if f >= 0:
			await director.grab(dir.path_join("%04d.jpg" % f))
		else:
			await director.get_tree().process_frame
	var hit := _aim(target)
	_detonate(director, target, hit, true)
	for f in range(FPV_HIT, FPV_HIT + 24):
		await director.grab(dir.path_join("%04d.jpg" % f))
	var overlay: Node = director.level.get_node_or_null("VtxLoss")
	if overlay != null:
		overlay.free()


## Chase camera behind a painted drone, then an orbit around the burning wreck.
static func _external(director: Node, flight: RefCounted, name: String, target: Node3D,
		bearing: float) -> void:
	var dir: String = director.shot_dir(name)
	var air := _airborne(target)
	var length := _length(target)
	var radius := maxf(length * 1.75, 9.0)
	director.set_ui("clean")
	var body := Node3D.new()
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	director.level.add_child(body)
	var model: Node3D = DroneCatalog.attach_model(body, 0, true)
	flight.Finish.apply_configuration_to_model(model, 0,
			flight.Styles.build_configuration("violet_storm", 0), 2, false, "", true)
	var camera: Camera3D = director.make_camera(55.0)
	# The player drone waits out of sight while the stand-in performs.
	flight.drone.visible = false
	flight.drone.global_position = Vector3(0.0, -200.0, 0.0)
	var side := 1.0 if int(bearing * 10.0) % 2 == 0 else -1.0
	for f in range(-6, EXT_HIT):
		var u := clampf(float(f) / EXT_HIT, 0.0, 1.0)
		var s := pow(u, 1.25)
		var point := _aim(target)
		var angle := bearing + side * 0.45 * (1.0 - u)
		var away := Vector3(sin(angle), 0.24 + 0.14 * (1.0 - u), cos(angle)).normalized()
		var position := point + away * lerpf(radius * 1.3 + 8.0, length * 0.44, s)
		body.global_position = position
		body.look_at(point)
		body.rotate_object_local(Vector3.BACK, 0.3 * sin(u * TAU) * side)
		body.rotate_object_local(Vector3.RIGHT, -0.14)
		DroneCatalog.animate_propellers(model, 1.0 / 30.0, [8700.0, 8950.0, 8540.0, 8800.0])
		camera.current = true
		camera.global_position = body.global_transform \
				* Vector3(side * 0.3 * (1.0 - u * 1.6), 0.22, 0.58 + 0.36 * u)
		camera.look_at(position + (point - position).limit_length(2.2), Vector3.UP)
		camera.fov = 55.0 + 12.0 * s
		if f >= 0:
			await director.grab(dir.path_join("%04d.jpg" % f))
		else:
			await director.get_tree().process_frame
	var hit := _aim(target)
	body.queue_free()
	_detonate(director, target, hit, false)
	for f in range(EXT_HIT, EXT_HIT + 54):
		var t := (f - EXT_HIT) / 54.0
		var center := _aim(target) if is_instance_valid(target) else hit
		var theta := bearing + side * (0.75 + 0.7 * t)
		var orbit := radius * (1.0 + 0.22 * t)
		var offset := Vector3(sin(theta), (0.05 if air else 0.23) + 0.24 * t, cos(theta)) * orbit
		camera.current = true
		camera.global_position = center + offset
		camera.look_at(center + Vector3.UP * minf(1.4, orbit * 0.07), Vector3.UP)
		camera.rotate_object_local(Vector3.BACK, 0.08 * sin(t * 45.0) * exp(-9.0 * t))
		camera.fov = lerpf(62.0, 48.0, t)
		await director.grab(dir.path_join("%04d.jpg" % f))
	flight.drone.visible = true
	director.set_ui("")
