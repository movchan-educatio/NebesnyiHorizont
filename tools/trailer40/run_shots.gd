extends RefCounted

## Freestyle flights along the collision-free routes of tools/trailer, a hero
## fly-by on every map, and both launch sequences.

const Flight = preload("res://tools/trailer40/flight.gd")
const Styles = preload("res://workshop/resources/drone_preset_definition.gd")
const Finish = preload("res://workshop/scripts/drone_customization.gd")
const SKINS := {"Airport": "ukraine", "Lis": "aurora_opal", "OilRig": "liquid_mercury",
	"Ruins": "violet_storm"}


static func freestyle(director: Node, map: String) -> void:
	await director.load_level(map.to_lower(), Global.PlayMode.TRAINING, 11)
	var flight = Flight.new(director)
	flight.paint(SKINS[map])
	director.set_ui("game")
	var paths: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://tools/trailer40/paths.json"))
	for clip in paths:
		if paths[clip][0] != map:
			continue
		var keys: Array = paths[clip][1]
		var dir: String = director.shot_dir("run" + clip)
		flight.reset()
		flight.fpv.current = true
		for i in range(-10, (keys.size() - 1) * 6):
			var v := _sample(keys, maxi(i, 0))
			var position := Vector3(v[0], v[1], v[2])
			var forward := Vector3(v[3], v[4], v[5]) - position
			if i < 0:
				position += forward.normalized() * i * 0.7
			flight.place(position, forward, -v[6])
			if i >= 0:
				await director.grab(dir.path_join("%04d.jpg" % i))
			else:
				await director.get_tree().process_frame
	await _hero(director, map, flight)


static func _sample(keys: Array, frame: int) -> PackedFloat32Array:
	var j := frame / 6
	var f := (frame % 6) / 6.0
	var v := PackedFloat32Array()
	for k in 8:
		v.append(cubic_interpolate(keys[j][k], keys[j + 1][k], keys[maxi(j - 1, 0)][k],
				keys[mini(j + 2, keys.size() - 1)][k], f))
	return v


## The painted drone seen from outside, flying across the map.
static func _hero(director: Node, map: String, flight: RefCounted) -> void:
	var idx: int = {"Airport": 11, "Lis": 11, "Ruins": 12, "OilRig": 9}[map]
	var size: float = {"Airport": 0.42, "Lis": 0.42, "Ruins": 0.62, "OilRig": 1.65}[map]
	var start: Vector3 = {"Airport": Vector3(-108, 71, -95), "Lis": Vector3(-176, 74, 168),
		"Ruins": Vector3(80, 72, 163), "OilRig": Vector3(-270, 188, 370)}[map]
	var end: Vector3 = {"Airport": Vector3(18, 60, 38), "Lis": Vector3(-38, 53, 75),
		"Ruins": Vector3(-24, 57, 75), "OilRig": Vector3(-48, 121, 246)}[map]
	director.set_ui("clean")
	flight.drone.visible = false
	var body := Node3D.new()
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	director.level.add_child(body)
	var model: Node3D = DroneCatalog.attach_model(body, idx, true)
	var skin: String = {"Airport": "ukraine", "Lis": "aurora_opal", "Ruins": "royal_gold",
		"OilRig": "lava"}[map]
	Finish.apply_configuration_to_model(model, idx,
			Styles.build_configuration(skin, idx), 2, false, "", true)
	var camera: Camera3D = director.make_camera(46.0)
	var dir: String = director.shot_dir("hero" + map)
	var axis := Basis.looking_at(end - start)
	for i in range(-6, 75):
		var u := clampf(i / 75.0, 0.0, 1.0)
		var orbit := lerpf(2.6, 0.5, u)
		var radius := size * (1.25 + 0.75 * smoothstep(0.0, 0.94, u))
		body.global_position = start.lerp(end, i / 140.0)
		body.look_at(end)
		body.rotate_object_local(Vector3.RIGHT, -0.16 if idx != 9 else 0.02)
		body.rotate_object_local(Vector3.BACK, 0.34 * sin(u * 4.0))
		if idx != 9:
			DroneCatalog.animate_propellers(model, 1.0 / 30.0, [8700.0, 8950.0, 8540.0, 8800.0])
		camera.current = true
		camera.global_position = body.global_position \
				+ axis * Vector3(sin(orbit), 0.28 + u * 0.24, cos(orbit)) * radius
		camera.look_at(body.global_position, Vector3.UP)
		camera.rotate_object_local(Vector3.BACK, 0.09 * sin(4.2 * u))
		if i >= 0:
			await director.grab(dir.path_join("%04d.jpg" % i))
		else:
			await director.get_tree().process_frame
	body.queue_free()


## First-person hand launch: the operator places the drone and it takes off.
static func launch(director: Node) -> void:
	await director.load_level("airport", Global.PlayMode.COMBAT, 0, true)
	var level: Node3D = director.level
	var controller := level.get_node("OperatorLaunchController")
	for model in controller.find_children("DroneModel", "Node3D", true, false):
		Finish.apply_configuration_to_model(model, 0,
				Styles.build_configuration("violet_storm", 0), 2, false, "", true)
	director.set_ui("clean")
	var yaw: float = controller._yaw
	var walker: Node3D = controller._operator_body
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var dir: String = director.shot_dir("hand")
	for i in 195:
		if i < 108:
			controller._target_yaw = yaw + 0.21 * sin(i / 35.0)
			controller._target_pitch = deg_to_rad(-7.0 - 29.0 * smoothstep(42, 91, i))
			if i < 62:
				walker.global_position += forward * 0.034 * sin(PI * i / 62.0)
			if i > 82:
				var spot := walker.global_position + forward * 2.15
				spot.y = controller._sample_ground_y(spot.x, spot.z, spot.y)
				controller.force_set_preview_for_qa(spot, Vector3.UP, true, "")
				if i == 107:
					print("[TRAILER] place ", controller.begin_placement())
		if i > 145:
			var drone := level.get_node("Drone") as RigidBody3D
			drone.freeze = true
			drone.global_position += (Vector3.UP * 0.092 + forward * 0.14) * smoothstep(145, 180, i)
		await director.grab(dir.path_join("%04d.jpg" % i))


static func catapult(director: Node) -> void:
	await director.load_level("ruins", Global.PlayMode.TRAINING, 8, false, true)
	var level: Node3D = director.level
	var controller := level.get_node("FixedWingCatapultController")
	var drone := level.get_node("Drone") as Node3D
	var origin := drone.global_position
	var axis := drone.global_basis.orthonormalized()
	director.set_ui("clean")
	var camera: Camera3D = director.make_camera(46.0)
	var dir: String = director.shot_dir("catapult")
	for i in 144:
		if i == 45:
			print("[TRAILER] catapult ", controller.trigger_launch())
		if i < 87:
			var u := i / 87.0
			camera.current = true
			camera.global_position = origin \
					+ axis * Vector3(3.6 + 1.2 * u, 1.75 - 0.7 * u, -3.8 + 5.0 * u)
			camera.look_at(drone.global_position.lerp(origin + axis * Vector3.FORWARD * 2.0, 0.22))
		else:
			if i == 87:
				director.set_ui("game")
			(drone.get_node("FPVCamera") as Camera3D).current = true
		await director.grab(dir.path_join("%04d.jpg" % i))
