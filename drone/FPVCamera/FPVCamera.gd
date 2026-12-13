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
var _hf_phase: float = 0.0
var _shake_applied := Vector3.ZERO
var _recoil_pitch_deg := 0.0
var _recoil_yaw_deg := 0.0
var _recoil_roll_deg := 0.0
var _recoil_fov_punch := 0.0
var _speed_fov_offset := 0.0
var _blast_fov_punch := 0.0
var _prev_parent_speed := 0.0

@onready var render_quad: MeshInstance3D = null
var mat: ShaderMaterial = null


func _ready() -> void:
	# 32-bit reversed-Z depth allows 0.015-0.025 m near plane (>= 0.01 for Metal) so close props/warheads stay unclipped.
	near = clampf(clip_near, 0.015, 0.025)
	far = minf(clip_far, 2500.0)
	_collect_fisheye_nodes()
	if not Graphics.fisheye_mode_changed.is_connected(_on_fisheye_mode_changed):
		Graphics.fisheye_mode_changed.connect(_on_fisheye_mode_changed)
	if not Graphics.fisheye_resolution_changed.is_connected(_on_fisheye_resolution_changed):
		Graphics.fisheye_resolution_changed.connect(_on_fisheye_resolution_changed)
	if not Graphics.fisheye_msaa_changed.is_connected(_on_fisheye_msaa_changed):
		Graphics.fisheye_msaa_changed.connect(_on_fisheye_msaa_changed)
	_sync_fisheye_process()


## The five UFDS viewports are optional: BigLevel defines a bare FPV camera, so
## the arrays stay empty and every fisheye path below must stay a no-op.
func _collect_fisheye_nodes() -> void:
	viewports.clear()
	cameras.clear()
	render_quad = get_node_or_null("RenderQuad") as MeshInstance3D
	for i in range(num_cameras):
		var vp := get_node_or_null("Viewport%d" % i) as SubViewport
		var cam := get_node_or_null("Viewport%d/Camera%d" % [i, i]) as Camera3D
		if vp == null or cam == null:
			break
		viewports.append(vp)
		cameras.append(cam)


func _fisheye_ready() -> bool:
	return cameras.size() >= num_cameras and viewports.size() >= num_cameras


func _sync_fisheye_process() -> void:
	var mode := int(Graphics.graphics_settings.get("fisheye_mode", 0))
	set_process(mode != Graphics.FisheyeMode.OFF and _fisheye_ready())


func _on_fisheye_mode_changed() -> void:
	_sync_fisheye_process()
	if render_quad != null and is_instance_valid(render_quad):
		render_quad.visible = int(Graphics.graphics_settings.get("fisheye_mode", 0)) \
				!= Graphics.FisheyeMode.OFF and _fisheye_ready()


func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
	if amount >= 0.12:
		_blast_fov_punch = clampf(_blast_fov_punch + amount * 3.6, 0.0, 4.5)


func add_weapon_kick(pitch_deg: float, yaw_jitter: float = 0.0,
		fov_punch: float = 0.0, trauma: float = 0.0) -> void:
	_recoil_pitch_deg = minf(_recoil_pitch_deg + pitch_deg, 7.5)
	_recoil_yaw_deg = clampf(_recoil_yaw_deg + yaw_jitter, -2.8, 2.8)
	_recoil_roll_deg = clampf(_recoil_roll_deg + yaw_jitter * 1.45, -3.8, 3.8)
	_recoil_fov_punch = clampf(_recoil_fov_punch + fov_punch, -4.0, 5.5)
	add_trauma(trauma)


func get_fov_offset() -> float:
	return _recoil_fov_punch + _blast_fov_punch + _speed_fov_offset


func reset_shake() -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO
	_trauma = 0.0
	_recoil_pitch_deg = 0.0
	_recoil_yaw_deg = 0.0
	_recoil_roll_deg = 0.0
	_recoil_fov_punch = 0.0
	_speed_fov_offset = 0.0
	_blast_fov_punch = 0.0
	_prev_parent_speed = 0.0


func step_shake(delta: float) -> void:
	if _shake_applied != Vector3.ZERO:
		rotation_degrees -= _shake_applied
		_shake_applied = Vector3.ZERO

	# Dynamic speed-based FOV expansion + acceleration surge (zero allocations).
	var p := get_parent()
	if p is RigidBody3D:
		var speed := (p as RigidBody3D).linear_velocity.length()
		var accel := (speed - _prev_parent_speed) / maxf(delta, 0.008)
		_prev_parent_speed = speed
		var spd_t := smoothstep(4.0, 38.0, speed)
		var target_spd_fov := clampf(spd_t * 5.2 + clampf(accel * 0.06, -0.8, 1.8), 0.0, 6.5)
		_speed_fov_offset = lerpf(_speed_fov_offset, target_spd_fov, 1.0 - exp(-maxf(delta, 0.001) / 0.15))

	var rec_decay := clampf(delta * 16.0, 0.0, 1.0)
	_recoil_pitch_deg = lerpf(_recoil_pitch_deg, 0.0, rec_decay)
	_recoil_yaw_deg = lerpf(_recoil_yaw_deg, 0.0, rec_decay)
	_recoil_roll_deg = lerpf(_recoil_roll_deg, 0.0, rec_decay)
	_recoil_fov_punch = lerpf(_recoil_fov_punch, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	_blast_fov_punch = lerpf(_blast_fov_punch, 0.0, clampf(delta * 11.0, 0.0, 1.0))

	var shake_rot := Vector3.ZERO
	if _trauma > 0.001:
		_trauma = maxf(_trauma - delta * 2.4, 0.0)
		_shake_phase += delta * 46.0
		_hf_phase += delta * 98.0
		var s := _trauma * _trauma
		var hf := s * _trauma
		shake_rot = Vector3(
			sin(_shake_phase * 1.13) * 2.6 * s + sin(_hf_phase * 1.31) * 0.78 * hf,
			cos(_shake_phase * 0.97) * 2.0 * s + cos(_hf_phase * 1.17) * 0.68 * hf,
			sin(_shake_phase * 1.47 + 1.1) * 3.4 * s + sin(_hf_phase * 1.63 + 0.5) * 0.95 * hf
		)
	else:
		_trauma = 0.0

	var rec_rot := Vector3(_recoil_pitch_deg, _recoil_yaw_deg, _recoil_roll_deg)
	_shake_applied = shake_rot + rec_rot
	if _shake_applied != Vector3.ZERO:
		rotation_degrees += _shake_applied


func _process(_delta: float) -> void:
	var fisheye_mode: int = int(Graphics.graphics_settings.get("fisheye_mode", 0))
	if fisheye_mode == Graphics.FisheyeMode.OFF or not _fisheye_ready():
		set_process(false)
		return
	for camera in cameras:
		(camera as Camera3D).global_transform = global_transform
	if fisheye_mode == Graphics.FisheyeMode.FULL:
		(cameras[1] as Camera3D).rotate_object_local(Vector3.UP, PI/2)
		(cameras[2] as Camera3D).rotate_object_local(Vector3.UP, -PI/2)
		(cameras[3] as Camera3D).rotate_object_local(Vector3.RIGHT, -PI/2)
		(cameras[4] as Camera3D).rotate_object_local(Vector3.RIGHT, PI/2)


func _set_fov_h(angle: float) -> void:
	fov_h = angle
	if mat:
		mat.set_shader_parameter("hfov", fov_h)


func show_fisheye(show: bool) -> void:
	if render_quad != null and is_instance_valid(render_quad):
		render_quad.visible = show and _fisheye_ready()
	if show:
		_sync_fisheye_process()


func _on_fisheye_resolution_changed() -> void:
	for viewport in viewports:
		if viewport == null or not is_instance_valid(viewport):
			continue
		(viewport as SubViewport).size = Vector2i(
				Graphics.fisheye_resolution, Graphics.fisheye_resolution)


func _on_fisheye_msaa_changed() -> void:
	for viewport in viewports:
		if viewport == null or not is_instance_valid(viewport):
			continue
		if Graphics.graphics_settings["fisheye_msaa"] == Graphics.FisheyeMSAA.SAME_AS_GAME:
			(viewport as SubViewport).msaa_3d = Graphics.graphics_settings["msaa"]
		else:
			(viewport as SubViewport).msaa_3d = Graphics.graphics_settings["fisheye_msaa"]


func _exit_tree() -> void:
	if Graphics.fisheye_mode_changed.is_connected(_on_fisheye_mode_changed):
		Graphics.fisheye_mode_changed.disconnect(_on_fisheye_mode_changed)
	if Graphics.fisheye_resolution_changed.is_connected(_on_fisheye_resolution_changed):
		Graphics.fisheye_resolution_changed.disconnect(_on_fisheye_resolution_changed)
	if Graphics.fisheye_msaa_changed.is_connected(_on_fisheye_msaa_changed):
		Graphics.fisheye_msaa_changed.disconnect(_on_fisheye_msaa_changed)
	viewports.clear()
	cameras.clear()
