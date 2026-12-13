extends Camera3D
class_name FPVCamera


@export var fov_h := 150.0: set = _set_fov_h
@export var clip_near := 0.015 # (float, 0.01, 1)
@export var clip_far := 2500.0 # (float, 10, 10000)

var viewports := []
var cameras := []
var camera_layer := 11
var num_cameras := 5
var fpv_environment: Environment = load("res://drone/FPVCamera/FPVCameraEnvironment.tres")

var _trauma: float = 0.0
var _shake_phase: float = 0.0
var _shake_applied := Vector3.ZERO
var _recoil_pitch_deg := 0.0
var _recoil_yaw_deg := 0.0
var _recoil_roll_deg := 0.0
var _recoil_fov_punch := 0.0

@onready var render_quad: MeshInstance3D = null
var mat: ShaderMaterial = null


func _ready() -> void:
	# 32-bit reversed-Z depth allows 0.015-0.025 m near plane (>= 0.01 for Metal) so close props/warheads stay unclipped.
	near = clampf(clip_near, 0.015, 0.025)
	far = minf(clip_far, 2500.0)
	set_process(false)


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func add_weapon_kick(pitch_deg: float, yaw_jitter: float = 0.0,
		fov_punch: float = 0.0, trauma: float = 0.0) -> void:
	_recoil_pitch_deg = minf(_recoil_pitch_deg + pitch_deg, 6.5)
	_recoil_yaw_deg = clampf(_recoil_yaw_deg + yaw_jitter, -2.5, 2.5)
	_recoil_roll_deg = clampf(_recoil_roll_deg + yaw_jitter * 1.4, -3.5, 3.5)
	_recoil_fov_punch = clampf(_recoil_fov_punch + fov_punch, -4.0, 5.0)
	add_trauma(trauma)


func get_fov_offset() -> float:
	return _recoil_fov_punch


func reset_shake() -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO
	_trauma = 0.0
	_recoil_pitch_deg = 0.0
	_recoil_yaw_deg = 0.0
	_recoil_roll_deg = 0.0
	_recoil_fov_punch = 0.0


func step_shake(delta: float) -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO
	var rec_decay := clampf(delta * 16.0, 0.0, 1.0)
	_recoil_pitch_deg = lerpf(_recoil_pitch_deg, 0.0, rec_decay)
	_recoil_yaw_deg = lerpf(_recoil_yaw_deg, 0.0, rec_decay)
	_recoil_roll_deg = lerpf(_recoil_roll_deg, 0.0, rec_decay)
	_recoil_fov_punch = lerpf(_recoil_fov_punch, 0.0, clampf(delta * 14.0, 0.0, 1.0))

	var shake_rot := Vector3.ZERO
	if _trauma > 0.001:
		_trauma = maxf(_trauma - delta * 2.4, 0.0)
		_shake_phase += delta * 42.0
		var s := _trauma * _trauma
		shake_rot = Vector3(
			sin(_shake_phase * 1.13) * 2.2 * s,
			cos(_shake_phase * 0.97) * 1.8 * s,
			sin(_shake_phase * 1.47 + 1.1) * 3.0 * s
		)
	else:
		_trauma = 0.0

	var rec_rot := Vector3(_recoil_pitch_deg, _recoil_yaw_deg, _recoil_roll_deg)
	_shake_applied = shake_rot + rec_rot
	if _shake_applied != Vector3.ZERO:
		rotation_degrees += _shake_applied


func _process(_delta: float) -> void:
	var fisheye_mode: int = Graphics.graphics_settings["fisheye_mode"]
	if fisheye_mode != Graphics.FisheyeMode.OFF:
		for camera in cameras:
			camera.global_transform = global_transform
		if fisheye_mode == Graphics.FisheyeMode.FULL:
			cameras[1].rotate_object_local(Vector3.UP, PI/2)
			cameras[2].rotate_object_local(Vector3.UP, -PI/2)
			cameras[3].rotate_object_local(Vector3.RIGHT, -PI/2)
			cameras[4].rotate_object_local(Vector3.RIGHT, PI/2)


func _set_fov_h(angle: float) -> void:
	fov_h = angle
	if mat:
		mat.set_shader_parameter("hfov", fov_h)


func show_fisheye(show: bool) -> void:
	if render_quad != null and is_instance_valid(render_quad):
		render_quad.visible = show


func _on_fisheye_resolution_changed() -> void:
	for viewport in viewports:
		viewport.size = Vector2i(Graphics.fisheye_resolution, Graphics.fisheye_resolution)


func _on_fisheye_msaa_changed() -> void:
	for viewport in viewports:
		if viewport == null or not is_instance_valid(viewport):
			continue
		if Graphics.graphics_settings["fisheye_msaa"] == Graphics.FisheyeMSAA.SAME_AS_GAME:
			viewport.msaa_3d = Graphics.graphics_settings["msaa"]
		else:
			viewport.msaa_3d = Graphics.graphics_settings["fisheye_msaa"]


func _exit_tree() -> void:
	viewports.clear()
	cameras.clear()
