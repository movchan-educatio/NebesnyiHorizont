## Friendly High-Altitude Relay UAV (Mothership / Repeater) for EW 2.0.
##
## Uses the authored Ukrainian Furia A1-SM fixed-wing UAV GLB model
## (with mobile variant on iOS/mobile) and bridges line-of-sight
## (Home -> Relay -> Player Drone) when terrain or structures occlude
## the direct radio link.
class_name FriendlyRelayDrone
extends Node3D

const MODEL_PATH_PC := "res://Assets/Drones/ua_norm/furia_a1sm.glb"
const MODEL_PATH_MOBILE := "res://Assets/Drones/ua_norm/furia_a1sm_mobile.glb"
const TARGET_WINGSPAN_M := 3.4

@export var orbit_center: Vector3 = Vector3.ZERO
@export var orbit_radius: float = 95.0
@export var orbit_altitude: float = 115.0
@export var orbit_speed_rad: float = 0.22
@export var relay_range_m: float = 780.0
@export var active: bool = true

var _angle: float = 0.0
var _model: Node3D = null
var _strobe_light: OmniLight3D = null
var _strobe_phase: float = 0.0

static var _cached_scene: PackedScene = null
static var _cached_path: String = ""


static func clear_static_caches() -> void:
	_cached_scene = null
	_cached_path = ""


func _ready() -> void:
	add_to_group("friendly_relay_drone")
	_build_airframe()
	_update_orbit_transform(0.0)


func configure_orbit(center: Vector3, radius: float = 95.0, altitude: float = 115.0,
		speed_rad: float = 0.22, range_m: float = 780.0) -> void:
	orbit_center = center
	orbit_radius = maxf(radius, 20.0)
	orbit_altitude = maxf(altitude, 35.0)
	orbit_speed_rad = speed_rad
	relay_range_m = maxf(range_m, 250.0)
	_update_orbit_transform(0.0)


func set_orbit_center(center: Vector3) -> void:
	orbit_center = center


func is_operational() -> bool:
	return active and is_inside_tree() and is_instance_valid(self)


func get_relay_position() -> Vector3:
	return global_position + Vector3.DOWN * 0.6


func get_relay_range_m() -> float:
	return relay_range_m


func has_authored_model() -> bool:
	return _model != null and is_instance_valid(_model)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_angle = wrapf(_angle + orbit_speed_rad * delta, 0.0, TAU)
	_update_orbit_transform(delta)
	if _strobe_light != null and is_instance_valid(_strobe_light):
		_strobe_phase += delta * 5.0
		_strobe_light.light_energy = 2.4 if sin(_strobe_phase) > 0.45 else 0.25


func _update_orbit_transform(_delta: float) -> void:
	var x := orbit_center.x + cos(_angle) * orbit_radius
	var z := orbit_center.z + sin(_angle) * orbit_radius
	var y := orbit_center.y + orbit_altitude + sin(_angle * 2.0) * 2.5
	var pos := Vector3(x, y, z)
	var tangent := Vector3(-sin(_angle), 0.0, cos(_angle)).normalized()
	global_position = pos
	if tangent.length_squared() > 0.01:
		var yaw := atan2(-tangent.x, -tangent.z)
		rotation = Vector3(0.0, yaw, deg_to_rad(-16.0))


func _build_airframe() -> void:
	var is_mobile := OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI")
	var chosen_path := MODEL_PATH_MOBILE if (is_mobile and ResourceLoader.exists(MODEL_PATH_MOBILE)) else MODEL_PATH_PC
	if not ResourceLoader.exists(chosen_path):
		return
	if _cached_scene == null or _cached_path != chosen_path:
		_cached_scene = load(chosen_path) as PackedScene
		_cached_path = chosen_path
	if _cached_scene == null:
		return
	var inst := _cached_scene.instantiate() as Node3D
	if inst == null:
		return
	inst.name = "FuriaRelayModel"
	add_child(inst)
	var bounds := DroneCatalog.model_bounds(inst)
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if longest > 0.001:
		inst.scale = Vector3.ONE * (TARGET_WINGSPAN_M / longest)
	for child in inst.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model = inst

	if DisplayServer.get_name() != "headless":
		_strobe_light = OmniLight3D.new()
		_strobe_light.name = "NavStrobe"
		_strobe_light.light_color = Color(0.22, 1.0, 0.52)
		_strobe_light.light_energy = 2.0
		_strobe_light.omni_range = 6.5
		_strobe_light.position = Vector3(0.0, -0.35, 0.0)
		add_child(_strobe_light)
