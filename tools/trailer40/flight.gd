extends RefCounted

## Scripted flight for the player drone, so that the real FPV camera, OSD and
## airframe follow a cinematic path.

const Styles = preload("res://workshop/resources/drone_preset_definition.gd")
const Finish = preload("res://workshop/scripts/drone_customization.gd")

var director: Node
var level: Node3D
var drone: RigidBody3D
var fpv: Camera3D
var rest := Transform3D()
var previous := Vector3.INF


func _init(owner: Node) -> void:
	director = owner
	level = owner.level
	drone = owner.drone()
	fpv = level.get_node("Drone/FPVCamera") as Camera3D
	rest = fpv.transform
	drone.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	drone.freeze = true
	drone.collision_layer = 0
	drone.collision_mask = 0
	drone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	drone.set("_was_airborne", true)


func paint(preset_id: String) -> void:
	var model := drone.get_node_or_null("DroneModel") as Node3D
	if model == null:
		return
	var idx: int = Global.drone_preset
	Finish.apply_configuration_to_model(model, idx,
			Styles.build_configuration(preset_id, idx), 2, false, "", true)


func reset() -> void:
	previous = Vector3.INF


func place(position: Vector3, forward: Vector3, roll := 0.0) -> void:
	var velocity := Vector3.ZERO if previous == Vector3.INF else (position - previous) * 30.0
	previous = position
	var direction := forward.normalized()
	var up := Vector3.UP if absf(direction.y) < 0.995 else Vector3.FORWARD
	var aim := Basis(direction, roll) * Basis.looking_at(direction, up)
	var body := (aim * rest.basis.orthonormalized().inverse()).orthonormalized()
	drone.freeze = true
	drone.global_transform = Transform3D(body, position - body * rest.origin)
	drone.linear_velocity = velocity
	drone.flight_controller.state_armed = true
	director.speed = velocity.length()
