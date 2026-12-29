## Friendly High-Altitude Relay UAV (Mothership / Repeater) for EW 2.0.
##
## Orbits above the tactical sector at high altitude and bridges line-of-sight
## (Home -> Relay -> Player Drone) when terrain, canyon walls, hills, or dam
## concrete occlude the direct radio link.
class_name FriendlyRelayDrone
extends Node3D

@export var orbit_center: Vector3 = Vector3.ZERO
@export var orbit_radius: float = 95.0
@export var orbit_altitude: float = 115.0
@export var orbit_speed_rad: float = 0.22
@export var relay_range_m: float = 780.0
@export var active: bool = true

var _angle: float = 0.0
var _strobe: MeshInstance3D = null
var _strobe_mat: StandardMaterial3D = null
var _strobe_phase: float = 0.0

static var _shared_body_mat: StandardMaterial3D = null
static var _shared_wing_mat: StandardMaterial3D = null
static var _shared_pod_mat: StandardMaterial3D = null


static func clear_static_caches() -> void:
	_shared_body_mat = null
	_shared_wing_mat = null
	_shared_pod_mat = null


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


func _physics_process(delta: float) -> void:
	if not active:
		return
	_angle = wrapf(_angle + orbit_speed_rad * delta, 0.0, TAU)
	_update_orbit_transform(delta)
	if _strobe_mat != null:
		_strobe_phase += delta * 5.0
		var blink := 1.0 if sin(_strobe_phase) > 0.35 else 0.15
		_strobe_mat.emission_energy_multiplier = 4.5 * blink


func _update_orbit_transform(_delta: float) -> void:
	var x := orbit_center.x + cos(_angle) * orbit_radius
	var z := orbit_center.z + sin(_angle) * orbit_radius
	var y := orbit_center.y + orbit_altitude + sin(_angle * 2.0) * 2.5
	var pos := Vector3(x, y, z)
	# Tangent vector along CCW orbit
	var tangent := Vector3(-sin(_angle), 0.0, cos(_angle)).normalized()
	global_position = pos
	if tangent.length_squared() > 0.01:
		var yaw := atan2(-tangent.x, -tangent.z)
		rotation = Vector3(0.0, yaw, deg_to_rad(-16.0))


func _build_airframe() -> void:
	if _shared_body_mat == null:
		_shared_body_mat = StandardMaterial3D.new()
		_shared_body_mat.albedo_color = Color(0.82, 0.86, 0.88)
		_shared_body_mat.roughness = 0.45
		_shared_body_mat.metallic = 0.25
	if _shared_wing_mat == null:
		_shared_wing_mat = StandardMaterial3D.new()
		_shared_wing_mat.albedo_color = Color(0.24, 0.56, 0.36)
		_shared_wing_mat.roughness = 0.55
	if _shared_pod_mat == null:
		_shared_pod_mat = StandardMaterial3D.new()
		_shared_pod_mat.albedo_color = Color(0.14, 0.16, 0.18)
		_shared_pod_mat.metallic = 0.6
		_shared_pod_mat.roughness = 0.4

	# Fuselage
	var fuse := MeshInstance3D.new()
	var fuse_m := BoxMesh.new()
	fuse_m.size = Vector3(0.55, 0.42, 3.4)
	fuse.mesh = fuse_m
	fuse.material_override = _shared_body_mat
	fuse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuse)

	# High-aspect-ratio relay wings
	var wing := MeshInstance3D.new()
	var wing_m := BoxMesh.new()
	wing_m.size = Vector3(6.8, 0.10, 0.72)
	wing.mesh = wing_m
	wing.material_override = _shared_wing_mat
	wing.position = Vector3(0.0, 0.12, -0.15)
	wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wing)

	# V-tail
	for s in [-1.0, 1.0]:
		var tail := MeshInstance3D.new()
		var tail_m := BoxMesh.new()
		tail_m.size = Vector3(1.1, 0.08, 0.45)
		tail.mesh = tail_m
		tail.material_override = _shared_body_mat
		tail.position = Vector3(s * 0.45, 0.36, 1.55)
		tail.rotation.z = s * deg_to_rad(32.0)
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tail)

	# Belly directional relay antenna dome
	var pod := MeshInstance3D.new()
	var pod_m := CylinderMesh.new()
	pod_m.top_radius = 0.28
	pod_m.bottom_radius = 0.18
	pod_m.height = 0.45
	pod.mesh = pod_m
	pod.material_override = _shared_pod_mat
	pod.position = Vector3(0.0, -0.35, 0.1)
	pod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pod)

	# Friendly emerald beacon strobe visible from below
	_strobe = MeshInstance3D.new()
	var st_m := SphereMesh.new()
	st_m.radius = 0.28
	st_m.height = 0.56
	_strobe.mesh = st_m
	_strobe_mat = StandardMaterial3D.new()
	_strobe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_strobe_mat.albedo_color = Color(0.24, 1.0, 0.52)
	_strobe_mat.emission_enabled = true
	_strobe_mat.emission = Color(0.18, 1.0, 0.48)
	_strobe_mat.emission_energy_multiplier = 4.5
	_strobe.material_override = _strobe_mat
	_strobe.position = Vector3(0.0, -0.62, 0.1)
	_strobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_strobe)
