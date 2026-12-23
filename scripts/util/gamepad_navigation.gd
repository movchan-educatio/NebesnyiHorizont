extends RefCounted

## Standard game-controller navigation for avatar movement and view rotation.
## No radio-transmitter calibration, drone commands or action buttons.

const DEADZONE := 0.12

static func radial_deadzone(value: Vector2) -> Vector2:
	var length := value.length()
	if length <= DEADZONE:
		return Vector2.ZERO
	return value / length * clampf((length - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)


static func first_standard_gamepad() -> int:
	for device in Input.get_connected_joypads():
		if Input.is_joy_known(device):
			return device
	return -1


static func left_stick(device: int) -> Vector2:
	if device < 0:
		return Vector2.ZERO
	return radial_deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))


static func right_stick(device: int) -> Vector2:
	if device < 0:
		return Vector2.ZERO
	return radial_deadzone(Vector2(Input.get_joy_axis(device, JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)))

## Calibrated HID joystick: in-game avatar walk and camera only.
## The non-centering vertical stick requires a neutral checkpoint on entry.
const RADIO_VERTICAL_DEADZONE := 0.20


static func radio_vertical_centered(value: float) -> bool:
	return not is_nan(value) and absf(value) <= RADIO_VERTICAL_DEADZONE


static func _axis_deadzone(value: float, zone: float) -> float:
	if is_nan(value) or absf(value) <= zone:
		return 0.0
	return signf(value) * clampf((absf(value) - zone) / (1.0 - zone), 0.0, 1.0)


static func calibrated_walk(horizontal: float, vertical: float, vertical_ready: bool) -> Vector2:
	if is_nan(horizontal) or is_nan(vertical):
		return Vector2.ZERO
	var x := _axis_deadzone(horizontal, DEADZONE)
	var y := -_axis_deadzone(vertical, RADIO_VERTICAL_DEADZONE) if vertical_ready else 0.0
	return Vector2(x, y).limit_length(1.0)


static func calibrated_look(horizontal: float, vertical: float) -> Vector2:
	if is_nan(horizontal) or is_nan(vertical):
		return Vector2.ZERO
	return radial_deadzone(Vector2(horizontal, vertical))
