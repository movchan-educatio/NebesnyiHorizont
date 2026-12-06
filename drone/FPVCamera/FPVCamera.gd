extends Camera3D
class_name FPVCamera


@export var fov_h := 150.0: set = _set_fov_h
@export var clip_near := 0.012 # (float, 0.01, 1)
@export var clip_far := 2500.0 # (float, 10, 10000)

var viewports := []
var cameras := []
var camera_layer := 11
var num_cameras := 5
var fpv_environment: Environment = load("res://drone/FPVCamera/FPVCameraEnvironment.tres")

var _trauma: float = 0.0
var _shake_phase: float = 0.0
var _shake_applied := Vector3.ZERO

@onready var render_quad: MeshInstance3D = null
var mat: ShaderMaterial = null


func _ready() -> void:
	# 32-bit reversed-Z depth allows 0.012 m near plane so close props/warheads stay unclipped.
	near = clampf(clip_near, 0.01, 0.05)
	far = minf(clip_far, 2500.0)
	set_process(false)


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func reset_shake() -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO
	_trauma = 0.0


func step_shake(delta: float) -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO
	if _trauma <= 0.001:
		_trauma = 0.0
		return
	_trauma = maxf(_trauma - delta * 2.4, 0.0)
	_shake_phase += delta * 42.0
	var s := _trauma * _trauma
	_shake_applied = Vector3(
		sin(_shake_phase * 1.13) * 2.2 * s,
		cos(_shake_phase * 0.97) * 1.8 * s,
		sin(_shake_phase * 1.47 + 1.1) * 3.0 * s
	)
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
		if Graphics.graphics_settings["fisheye_msaa"] == Graphics.FisheyeMSAA.SAME_AS_GAME:
			viewport.msaa = Graphics.graphics_settings["msaa"]
		else:
			viewport.msaa = Graphics.graphics_settings["fisheye_msaa"]


func _exit_tree() -> void:
	viewports.clear()
	cameras.clear()
