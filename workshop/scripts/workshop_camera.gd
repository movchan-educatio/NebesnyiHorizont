class_name WorkshopCamera
extends Camera3D

## Professional orbital camera for DRONE WORKSHOP.
## Supports:
##   - 360-degree yaw + vertical pitch with smooth inertia damping
##   - Mouse drag (orbit), wheel zoom, right/middle drag pan, double-click reset
##   - Multi-touch: 1-finger orbit, 2-finger pinch-to-zoom
##   - 8 quick angles (Isometric, Front, Back, Left, Right, Top, Bottom, FPV Camera View)
##   - Smooth autofocus framing to any 3D AABB (350-550 ms ease-out)
##   - Auto-centering and automatic framing to arbitrary drone dimensions
##   - Gentle showcase turntable auto-rotation

signal view_changed(view_id: String)
signal auto_rotate_changed(enabled: bool)
signal camera_activity()

const VIEW_ORDER: Array[String] = [
	"ISOMETRIC", "FRONT", "BACK", "LEFT", "RIGHT", "TOP", "BOTTOM", "FPV"
]

const VIEW_LABELS := {
	"ISOMETRIC": {"ua": "3D Ізо", "en": "Isometric"},
	"FRONT": {"ua": "Спереду", "en": "Front"},
	"BACK": {"ua": "Ззаду", "en": "Back"},
	"LEFT": {"ua": "Зліва", "en": "Left"},
	"RIGHT": {"ua": "Справа", "en": "Right"},
	"TOP": {"ua": "Зверху", "en": "Top"},
	"BOTTOM": {"ua": "Знизу", "en": "Bottom"},
	"FPV": {"ua": "FPV Камера", "en": "FPV Cam"},
}

const MIN_PITCH := -1.32   # ~ -75.6 deg (allows inspecting bottom plate & belly)
const MAX_PITCH := 1.46    # ~ +83.6 deg (clean top-down inspection)
const DEFAULT_FOV := 28.0
# Vertical lens, distance multiplier, yaw from nose, elevation. Allow the
# guarded 3" its full disc width and bring the long, open 7" frame closer.
const PORTRAITS := {
	10: Vector4(30.0, 0.962, 0.40, 0.43),
	11: Vector4(32.0, 0.712, 0.55, 0.405),
	12: Vector4(33.0, 0.679, 0.62, 0.44),
}
var portrait := Vector4(DEFAULT_FOV, 1.0, 0.58, 0.445)
const ORBIT_SENSITIVITY := 0.0072
const ZOOM_STEP_FACTOR := 0.88
const INERTIA_DAMPING := 8.5
const TRANSITION_SMOOTHNESS := 9.2
const AUTO_ROTATE_SPEED := 0.24

# Current smoothed orbital state
var _yaw: float = PI - 0.58
var _pitch: float = 0.34
var _dist: float = 1.65
var _focus: Vector3 = Vector3(0.0, 0.14, 0.0)
var _cur_fov: float = DEFAULT_FOV

# Target orbital state (driven by quick views, autofocus, wheel, or direct drag)
var _target_yaw: float = PI - 0.58
var _target_pitch: float = 0.34
var _target_dist: float = 1.65
var _target_focus: Vector3 = Vector3(0.0, 0.14, 0.0)
var _target_fov: float = DEFAULT_FOV

# Angular inertia velocities (rad/s)
var _vel_yaw: float = 0.0
var _vel_pitch: float = 0.0

# Model baseline bounds for reset & adaptive zoom limits
var _stage := Rect2(0,0,1,1)
var _model_bounds: AABB = AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 0.25, 0.8))
var _default_focus: Vector3 = Vector3(0.0, 0.14, 0.0)
var _default_dist: float = 1.65
var _min_dist: float = 0.24
var _max_dist: float = 4.2

# FPV camera pose in workshop space (set by WorkshopPreview when drone loads)
var _fpv_origin: Vector3 = Vector3(0.0, 0.16, -0.18)
var _fpv_pitch_deg: float = 12.0
var _fpv_fov: float = 96.0
var _fpv_mode: bool = false
var _fpv_blend: float = 0.0

# Interaction flags
var _auto_rotate: bool = true
var _is_orbiting: bool = false
var _is_panning: bool = false
var _active_view: String = "ISOMETRIC"
var _touches: Dictionary = {}
var _prev_pinch_dist: float = -1.0
var _custom_fov_enabled: bool = false
var _custom_fov_deg: float = DEFAULT_FOV


func _ready() -> void:
	fov = DEFAULT_FOV
	near = 0.015
	far = 120.0
	current = true
	_apply_transform()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# Gently orbit when showcase auto-rotate is enabled and user is not interacting
	if _auto_rotate and not _is_orbiting and not _is_panning and not _fpv_mode and _touches.is_empty():
		_target_yaw += AUTO_ROTATE_SPEED * dt

	# Apply release inertia when not actively dragging
	if not _is_orbiting and _touches.is_empty() and not _fpv_mode:
		if absf(_vel_yaw) > 0.0004 or absf(_vel_pitch) > 0.0004:
			_target_yaw += _vel_yaw * dt
			_target_pitch = clampf(_target_pitch + _vel_pitch * dt, MIN_PITCH, MAX_PITCH)
			var decay := exp(-INERTIA_DAMPING * dt)
			_vel_yaw *= decay
			_vel_pitch *= decay
		else:
			_vel_yaw = 0.0
			_vel_pitch = 0.0

	# Smooth exponential interpolation toward target pose (gives crisp ~350-500 ms ease-out)
	var k := 1.0 - exp(-TRANSITION_SMOOTHNESS * dt)
	_yaw = _lerp_angle_unwrapped(_yaw, _target_yaw, k)
	_pitch = lerpf(_pitch, _target_pitch, k)
	_dist = lerpf(_dist, _target_dist, k)
	_focus = _focus.lerp(_target_focus, k)
	_cur_fov = lerpf(_cur_fov, _target_fov, k)
	_fpv_blend = lerpf(_fpv_blend, 1.0 if _fpv_mode else 0.0, k)

	# Snap final sub-pixel epsilon so idle render throttling can cleanly settle
	if not _auto_rotate and not _is_orbiting and not _is_panning and _touches.is_empty() \
			and absf(_vel_yaw) < 0.0005 and absf(_vel_pitch) < 0.0005:
		if absf(_yaw - _target_yaw) < 0.0004:
			_yaw = _target_yaw
		if absf(_pitch - _target_pitch) < 0.0004:
			_pitch = _target_pitch
		if absf(_dist - _target_dist) < 0.0004:
			_dist = _target_dist
		if _focus.distance_squared_to(_target_focus) < 0.00000025:
			_focus = _target_focus
		if absf(_cur_fov - _target_fov) < 0.005:
			_cur_fov = _target_fov
		var fpv_t := 1.0 if _fpv_mode else 0.0
		if absf(_fpv_blend - fpv_t) < 0.0008:
			_fpv_blend = fpv_t

	fov = clampf(_cur_fov, 18.0, 115.0)
	_apply_transform()


## Returns true when the camera is completely stationary (no user drag, inertia,
## auto-rotate, or easing transition active). Used by WorkshopPreview for zero-cost idle sleep.
func is_settled() -> bool:
	if _is_orbiting or _is_panning or not _touches.is_empty():
		return false
	if _auto_rotate and not _fpv_mode:
		return false
	if absf(_vel_yaw) > 0.0005 or absf(_vel_pitch) > 0.0005:
		return false
	if absf(_yaw - _target_yaw) > 0.0005 or absf(_pitch - _target_pitch) > 0.0005:
		return false
	if absf(_dist - _target_dist) > 0.0005 or _focus.distance_squared_to(_target_focus) > 0.0000003:
		return false
	if absf(_cur_fov - _target_fov) > 0.01:
		return false
	var fpv_t := 1.0 if _fpv_mode else 0.0
	if absf(_fpv_blend - fpv_t) > 0.001:
		return false
	return true


func has_active_motion() -> bool:
	return not is_settled()


static func _lerp_angle_unwrapped(a: float, b: float, t: float) -> float:
	return lerpf(a, b, t)


func _apply_transform() -> void:
	var cos_p := cos(_pitch)
	var offset := Vector3(
		sin(_yaw) * cos_p,
		sin(_pitch),
		cos(_yaw) * cos_p
	) * maxf(_dist, 0.08)
	var orbit_pos := _focus + offset
	var orbit_basis := Transform3D(Basis.IDENTITY, orbit_pos).looking_at(_focus, Vector3.UP).basis

	# Center the orbit in the unobscured HUD region. Keep the full viewport for picking.
	var shift := _stage.get_center() - Vector2(0.5,0.5)
	var size := get_viewport().get_visible_rect().size
	var height := 2.0*_dist*tan(deg_to_rad(_cur_fov)*0.5)
	orbit_pos += height*(orbit_basis.y*shift.y-orbit_basis.x*shift.x*size.x/maxf(size.y,1.0))

	if _fpv_blend > 0.001:
		# Drone nose faces -Z in workshop space
		var fpv_basis := Basis(Vector3.RIGHT, deg_to_rad(_fpv_pitch_deg))
		if _fpv_blend >= 0.999:
			global_position = _fpv_origin
			global_basis = fpv_basis
		else:
			global_position = orbit_pos.lerp(_fpv_origin, _fpv_blend)
			global_basis = orbit_basis.slerp(fpv_basis, _fpv_blend)
	else:
		global_position = orbit_pos
		global_basis = orbit_basis


static func get_view_label(view_id: String, english: bool = false) -> String:
	var data: Dictionary = VIEW_LABELS.get(view_id, {})
	if data.is_empty():
		return view_id
	return str(data["en" if english else "ua"])


func get_active_view() -> String:
	return _active_view


func is_auto_rotate() -> bool:
	return _auto_rotate


func set_auto_rotate(enabled: bool) -> void:
	if _auto_rotate == enabled:
		return
	_auto_rotate = enabled
	camera_activity.emit()
	auto_rotate_changed.emit(_auto_rotate)


func toggle_auto_rotate() -> bool:
	set_auto_rotate(not _auto_rotate)
	return _auto_rotate


## Custom Photo Mode FOV override (20..82 deg) preserved across quick view changes until cleared.
func set_custom_fov(fov_deg: float, snap_immediately: bool = false) -> void:
	_custom_fov_enabled = true
	_custom_fov_deg = clampf(fov_deg, 20.0, 82.0)
	if not _fpv_mode:
		_target_fov = _custom_fov_deg
		if snap_immediately:
			_cur_fov = _target_fov
			fov = _cur_fov
	camera_activity.emit()


func clear_custom_fov() -> void:
	_custom_fov_enabled = false
	_custom_fov_deg = DEFAULT_FOV
	if not _fpv_mode:
		_target_fov = portrait.x
	camera_activity.emit()


func get_effective_fov() -> float:
	return _custom_fov_deg if _custom_fov_enabled else _target_fov


func set_fpv_pose(origin_world: Vector3, pitch_deg: float, fpv_fov_deg: float = 96.0) -> void:
	_fpv_origin = origin_world
	_fpv_pitch_deg = clampf(pitch_deg, -35.0, 55.0)
	_fpv_fov = clampf(fpv_fov_deg, 70.0, 112.0)
	if _fpv_mode:
		_target_fov = _fpv_fov


## Automatically centers and scales camera distance/limits to the loaded drone AABB.
static func studio_distance(bounds: AABB, fov_deg: float, viewport: Vector2, stage: Vector2) -> float:
	var span := maxf(bounds.size.x,bounds.size.z)
	var horizontal := span*(1.14 if stage == Vector2.ONE else 1.025)/(0.84*stage.x*viewport.x/maxf(viewport.y,1.0))
	var vertical := (bounds.size.y*0.73+span*0.52)/(0.92*stage.y)
	return clampf(maxf(horizontal,vertical)/(2.0*tan(deg_to_rad(fov_deg)*0.5)),0.25,8.0)


func set_stage(area: Rect2) -> void:
	if _stage.is_equal_approx(area) or area.size.x < 0.1 or area.size.y < 0.1:
		return
	_stage = area
	update_bounds(_model_bounds)
	camera_activity.emit()


func update_bounds(bounds: AABB) -> void:
	_model_bounds = bounds
	_default_focus = studio_focus(bounds)
	_default_dist = studio_distance(bounds,DEFAULT_FOV,get_viewport().get_visible_rect().size,_stage.size)
	if portrait.x != DEFAULT_FOV:
		_default_focus.y += bounds.size.x * 0.02
		# Leave margin for the orbit and side controls of the interactive preview.
		_default_dist *= maxf(portrait.y, 0.84)
	if _active_view == "ISOMETRIC" and not _custom_fov_enabled:
		_target_dist = _default_dist
		_target_focus = _default_focus


static func studio_focus(bounds: AABB) -> Vector3:
	return bounds.get_center() - Vector3.UP*maxf(bounds.size.x,bounds.size.z)*0.083


func fit_to_bounds(bounds: AABB, snap_immediately: bool = false) -> void:
	if bounds.size.length_squared() < 0.0001:
		return
	update_bounds(bounds)
	_min_dist = clampf(_default_dist * 0.22, 0.16, 0.60)
	_max_dist = clampf(_default_dist * 2.65, 1.8, 7.5)

	_fpv_mode = false
	_target_focus = _default_focus
	_target_dist = _default_dist
	_target_fov = _custom_fov_deg if _custom_fov_enabled else portrait.x
	_target_yaw = _closest_yaw_target(_yaw, PI - portrait.z)
	_target_pitch = portrait.w
	_active_view = "ISOMETRIC"
	camera_activity.emit()

	if snap_immediately:
		_yaw = _target_yaw
		_pitch = _target_pitch
		_dist = _target_dist
		_focus = _target_focus
		_cur_fov = _target_fov
		_fpv_blend = 0.0
		_vel_yaw = 0.0
		_vel_pitch = 0.0
		fov = _cur_fov
		_apply_transform()

	view_changed.emit(_active_view)


func _compute_fit_distance(box: AABB, fov_deg: float, margin_mult: float = 1.50) -> float:
	var aspect := 16.0 / 9.0
	var vp := get_viewport()
	if vp != null:
		var sz := vp.get_visible_rect().size
		if sz.y > 4.0:
			aspect = maxf(sz.x / sz.y, 0.4)
	var vfov := deg_to_rad(fov_deg)
	var hfov := 2.0 * atan(tan(vfov * 0.5) * aspect)
	var radius := box.size.length() * 0.5
	var horiz_r := maxf(box.size.x, box.size.z) * 0.52
	var vert_r := maxf(box.size.y * 0.58, radius * 0.35)
	var d_h := horiz_r / maxf(tan(hfov * 0.5), 0.12)
	var d_v := vert_r / maxf(tan(vfov * 0.5), 0.12)
	var d_sph := radius / maxf(sin(minf(vfov, hfov) * 0.5), 0.14)
	return clampf(maxf(maxf(d_h, d_v), d_sph * 0.72) * margin_mult, 0.25, 6.5)


static func _closest_yaw_target(current_yaw: float, desired_mod: float) -> float:
	var diff := wrapf(desired_mod - current_yaw, -PI, PI)
	return current_yaw + diff


## Moves smoothly to one of the 8 quick angles.
func set_quick_view(view_id: String) -> void:
	var id := view_id.to_upper()
	_vel_yaw = 0.0
	_vel_pitch = 0.0
	_active_view = id
	camera_activity.emit()

	if id == "FPV":
		_fpv_mode = true
		_target_fov = _fpv_fov
		view_changed.emit(_active_view)
		return

	_fpv_mode = false
	_target_focus = _default_focus
	_target_dist = _default_dist
	_target_fov = _custom_fov_deg if _custom_fov_enabled else portrait.x

	# Drone nose faces -Z in workshop space:
	# yaw = PI places camera at -Z looking toward +Z (Front view of nose/camera).
	match id:
		"FRONT":
			_target_yaw = _closest_yaw_target(_yaw, PI)
			_target_pitch = 0.08
			_target_dist = _default_dist * 0.92
		"BACK":
			_target_yaw = _closest_yaw_target(_yaw, 0.0)
			_target_pitch = 0.14
			_target_dist = _default_dist * 0.94
		"LEFT":
			_target_yaw = _closest_yaw_target(_yaw, -PI * 0.5)
			_target_pitch = 0.10
			_target_dist = _default_dist * 0.95
		"RIGHT":
			_target_yaw = _closest_yaw_target(_yaw, PI * 0.5)
			_target_pitch = 0.10
			_target_dist = _default_dist * 0.95
		"TOP":
			_target_yaw = _closest_yaw_target(_yaw, PI)
			_target_pitch = 1.42
			_target_dist = maxf(_default_dist, _top_distance())
		"BOTTOM":
			_target_yaw = _closest_yaw_target(_yaw, PI)
			_target_pitch = -1.24
			_target_dist = maxf(_default_dist, _top_distance())
		_:
			_active_view = "ISOMETRIC"
			_target_yaw = _closest_yaw_target(_yaw, PI - portrait.z)
			_target_pitch = portrait.w
			_target_dist = _default_dist

	view_changed.emit(_active_view)


func _top_distance() -> float:
	return _model_bounds.size.z / (1.7 * _stage.size.y * tan(deg_to_rad(DEFAULT_FOV)*0.5))


func reset_view() -> void:
	set_quick_view("ISOMETRIC")


## Smoothly focuses camera onto a specific component/zone AABB with an optional preferred angle.
func focus_on_bounds(part_bounds: AABB, preferred_yaw: float = NAN,
		preferred_pitch: float = 0.32, zoom_mult: float = 1.65) -> void:
	if part_bounds.size.length_squared() < 0.000001:
		reset_view()
		return
	_fpv_mode = false
	_vel_yaw = 0.0
	_vel_pitch = 0.0
	_target_focus = part_bounds.get_center()
	_target_fov = _custom_fov_deg if _custom_fov_enabled else DEFAULT_FOV
	var fit_d := _compute_fit_distance(part_bounds, DEFAULT_FOV, zoom_mult)
	_target_dist = clampf(fit_d, _min_dist, _default_dist * 1.15)
	if not is_nan(preferred_yaw):
		_target_yaw = _closest_yaw_target(_yaw, preferred_yaw)
	_target_pitch = clampf(preferred_pitch, MIN_PITCH, MAX_PITCH)
	_active_view = "FOCUS"
	camera_activity.emit()
	view_changed.emit(_active_view)


## Handles mouse orbit, wheel zoom, pan, double-click reset, and multi-touch pinch/orbit.
## Returns true when the camera consumed a drag/zoom gesture (so caller skips click picking).
func handle_viewport_input(event: InputEvent) -> bool:
	camera_activity.emit()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_exit_fpv_if_needed()
			_target_dist = clampf(_target_dist * ZOOM_STEP_FACTOR, _min_dist, _max_dist)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_exit_fpv_if_needed()
			_target_dist = clampf(_target_dist / ZOOM_STEP_FACTOR, _min_dist, _max_dist)
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and mb.double_click:
				reset_view()
				return true
			_is_orbiting = mb.pressed
			if mb.pressed:
				_vel_yaw = 0.0
				_vel_pitch = 0.0
			return false
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
			return true

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_orbiting and _touches.size() <= 1:
			_exit_fpv_if_needed()
			var dyaw := -mm.relative.x * ORBIT_SENSITIVITY
			var dpitch := mm.relative.y * ORBIT_SENSITIVITY
			_target_yaw += dyaw
			_target_pitch = clampf(_target_pitch + dpitch, MIN_PITCH, MAX_PITCH)
			_vel_yaw = dyaw * 34.0
			_vel_pitch = dpitch * 34.0
			return true
		if _is_panning:
			_exit_fpv_if_needed()
			_pan_by_screen_delta(mm.relative)
			return true

	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		if mg.factor > 0.01:
			_exit_fpv_if_needed()
			_target_dist = clampf(_target_dist / mg.factor, _min_dist, _max_dist)
			return true

	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			_vel_yaw = 0.0
			_vel_pitch = 0.0
			if _touches.size() == 2:
				_prev_pinch_dist = _current_pinch_distance()
				_is_orbiting = false
		else:
			_touches.erase(st.index)
			if _touches.size() < 2:
				_prev_pinch_dist = -1.0
		return false

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			_exit_fpv_if_needed()
			var cur_d := _current_pinch_distance()
			if _prev_pinch_dist > 8.0 and cur_d > 8.0:
				var ratio := _prev_pinch_dist / cur_d
				_target_dist = clampf(_target_dist * ratio, _min_dist, _max_dist)
			_prev_pinch_dist = cur_d
			return true
		if _touches.size() == 1:
			_exit_fpv_if_needed()
			var dyaw := -sd.relative.x * ORBIT_SENSITIVITY * 1.15
			var dpitch := sd.relative.y * ORBIT_SENSITIVITY * 1.15
			_target_yaw += dyaw
			_target_pitch = clampf(_target_pitch + dpitch, MIN_PITCH, MAX_PITCH)
			_vel_yaw = dyaw * 30.0
			_vel_pitch = dpitch * 30.0
			return true

	return false


func _exit_fpv_if_needed() -> void:
	if _active_view != "CUSTOM":
		_fpv_mode = false
		_target_fov = _custom_fov_deg if _custom_fov_enabled else portrait.x
		_active_view = "CUSTOM"
		view_changed.emit(_active_view)


func _current_pinch_distance() -> float:
	var vals := _touches.values()
	if vals.size() < 2:
		return -1.0
	var p0: Vector2 = vals[0]
	var p1: Vector2 = vals[1]
	return p0.distance_to(p1)


func _pan_by_screen_delta(rel: Vector2) -> void:
	var pan_scale := _dist * 0.0014
	var right_vec := global_basis.x
	var up_vec := global_basis.y
	var next_focus := _target_focus - right_vec * (rel.x * pan_scale) + up_vec * (rel.y * pan_scale)
	# Clamp pan within a sensible bubble around the drone center so it can never be lost
	var max_offset := maxf(_model_bounds.size.length() * 0.75, 0.6)
	var delta_f := next_focus - _default_focus
	if delta_f.length() > max_offset:
		delta_f = delta_f.normalized() * max_offset
	_target_focus = _default_focus + delta_f
