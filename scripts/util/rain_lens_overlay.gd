class_name RainLensOverlay
extends CanvasLayer

## Mobile-safe rain-on-lens post-process for the FPV camera.
##
## Layer 8 puts the wet glass over the 3D view but UNDER the tactical vision
## overlay (10), the flight HUD (12) and TouchControls (30).  The shader uses a
## single screen texture fetch and no depth/normal hints, and this whole layer
## is hidden plus set_process(false) outside Rain/Storm - zero GPU/CPU cost in
## Clear, Night and Dust weather or when the player turns the effect off.

const SHADER_PATH := "res://shaders/rain_lens.gdshader"
const LAYER := 11

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
## WeakRefs: the overlay must never keep a drone/camera alive after a reload.
var _drone: WeakRef = null
var _camera: WeakRef = null
var _time_acc := 0.0


func _init() -> void:
	layer = LAYER


func _ready() -> void:
	var shader := load(SHADER_PATH) as Shader
	if shader == null:
		push_error("[RainLensOverlay] missing shader: %s" % SHADER_PATH)
		return
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("intensity", 0.0)
	_mat.set_shader_parameter("speed_factor", 1.0)
	_mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
	_mat.set_shader_parameter("aspect", 1.7778)
	_mat.set_shader_parameter("time_offset", 0.0)
	_mat.set_shader_parameter("refract_strength", 0.075)

	_rect = ColorRect.new()
	_rect.name = "RainLensRect"
	_rect.material = _mat
	_rect.color = Color(1, 1, 1, 1)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.focus_mode = Control.FOCUS_NONE
	# Add first, then anchor: the full-rect preset then resolves against the
	# CanvasLayer viewport even if the layer is resized later (rotation).
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	visible = false
	_rect.visible = false
	set_process(false)


func setup(p_drone: Node3D) -> void:
	_drone = weakref(p_drone) if p_drone != null else null
	var cam: Camera3D = null
	if p_drone != null:
		cam = p_drone.get_node_or_null("FPVCamera") as Camera3D
	_camera = weakref(cam) if cam != null else null


func set_weather_state(weather: int, enabled_fx: bool) -> void:
	var active := enabled_fx and (weather == 1 or weather == 2)
	if not active:
		visible = false
		if _rect != null:
			_rect.visible = false
		if _mat != null:
			_mat.set_shader_parameter("intensity", 0.0)
		set_process(false)
		return
	# Rain = 1, Storm = 2.  Both deliver crisp droplets with stronger storm density.
	var base_intensity := 1.0 if weather == 2 else 0.78
	visible = true
	if _rect != null:
		_rect.visible = true
	if _mat != null:
		_mat.set_shader_parameter("intensity", base_intensity)
	set_process(true)


func _process(delta: float) -> void:
	if _mat == null or _rect == null or not visible:
		return
	var vp := get_viewport()
	if vp != null:
		var vp_size := vp.get_visible_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			_mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)

	var velocity := Vector3.ZERO
	if _drone != null:
		var drone := _drone.get_ref() as Node3D
		if is_instance_valid(drone) and drone is RigidBody3D:
			velocity = (drone as RigidBody3D).linear_velocity

	var cam: Camera3D = null
	if _camera != null:
		cam = _camera.get_ref() as Camera3D
	if cam == null and vp != null:
		cam = vp.get_camera_3d()

	# Gravity projected onto the camera axes is the screen-space flow:
	#   right.dot(DOWN)  -> sideways lean from camera roll
	#   -up.dot(DOWN)    -> downward component (upright = +1)
	# Slipstream from airspeed adds a small lateral/vertical drift so drops
	# stream outward/downward instead of falling in a perfectly straight line.
	var right := Vector3.RIGHT
	var up := Vector3.UP
	if is_instance_valid(cam):
		var cam_basis := (cam as Camera3D).global_transform.basis
		right = cam_basis.x.normalized()
		up = cam_basis.y.normalized()
	var flow := Vector2(right.dot(Vector3.DOWN), -up.dot(Vector3.DOWN))
	flow.x += clampf(velocity.dot(right) * 0.035, -0.55, 0.55)
	flow.y += clampf(-velocity.dot(up) * 0.020, -0.25, 0.25)
	if flow.length_squared() > 0.0001:
		flow = flow.normalized()
	else:
		flow = Vector2(0.0, 1.0)
	var cur_flow := Vector2(_mat.get_shader_parameter("flow_dir"))
	if cur_flow.length_squared() < 0.0001:
		cur_flow = flow
	cur_flow = cur_flow.lerp(flow, clampf(delta * 3.0, 0.0, 1.0)).normalized()
	_mat.set_shader_parameter("flow_dir", cur_flow)

	var airspeed := velocity.length()
	var target_speed := clampf(0.65 + airspeed * 0.05, 0.65, 2.1)
	var speed_factor := lerpf(float(_mat.get_shader_parameter("speed_factor")),
			target_speed, clampf(delta * 2.0, 0.0, 1.0))
	_mat.set_shader_parameter("speed_factor", speed_factor)
	_time_acc += delta * clampf(0.75 + speed_factor * 0.65, 0.75, 2.4)
	_mat.set_shader_parameter("time_offset", _time_acc)
