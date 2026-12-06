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
const LAYER := 8

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
## WeakRefs: the overlay must never keep a drone/camera alive after a reload.
var _drone: WeakRef = null
var _camera: WeakRef = null
var _slide_acc := 0.0


func _init() -> void:
	layer = LAYER


func _ready() -> void:
	var shader := load(SHADER_PATH) as Shader
	if shader == null:
		push_error("[RainLensOverlay] missing shader: %s" % SHADER_PATH)
		return
	var bbc := BackBufferCopy.new()
	bbc.name = "RainLensBBC"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(bbc)

	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("intensity", 0.0)
	_mat.set_shader_parameter("drift_x", 0.0)
	_mat.set_shader_parameter("aspect", 1.7778)
	_mat.set_shader_parameter("slide_offset", 0.0)
	_mat.set_shader_parameter("refract_strength", 0.022)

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
	# Rain = 1, Storm = 2.  Subtle peripheral lens beads that keep the center clear.
	var base_intensity := 0.64 if weather == 2 else 0.42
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

	# Keep lens glass orientation stable (never spin/flip the whole screen grid
	# during inverted acro flips); apply only a gentle lateral airspeed sway and
	# monotonic downward bead slide.
	var right := Vector3.RIGHT
	var fwd := Vector3.FORWARD
	if is_instance_valid(cam):
		var cam_basis := (cam as Camera3D).global_transform.basis
		right = cam_basis.x.normalized()
		fwd = -cam_basis.z.normalized()
	var target_drift := clampf(-velocity.dot(right) * 0.012, -0.16, 0.16)
	var cur_drift := lerpf(float(_mat.get_shader_parameter("drift_x")),
			target_drift, clampf(delta * 2.5, 0.0, 1.0))
	_mat.set_shader_parameter("drift_x", cur_drift)

	var forward_speed := maxf(velocity.dot(fwd), 0.0)
	_slide_acc += delta * clampf(0.14 + forward_speed * 0.012, 0.12, 0.48)
	_mat.set_shader_parameter("slide_offset", _slide_acc)
