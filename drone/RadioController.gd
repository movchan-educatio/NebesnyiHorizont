extends Node
class_name RadioController

const ASSIST_HOVER_THROTTLE := 0.45
const FLIGHT_MODE_SWITCHES := [
	"mode_turtle", "mode_launch", "mode_position", "mode_speed",
	"mode_angle", "mode_horizon",
]

signal reset_requested
signal mode_changed
signal arm_input
signal disarm_input


@export var target_path: NodePath
var target: Node3D = null

var input := [0.0, 0.0, 0.0, 0.0]
var hover_assist := false
## Optional REB/link model (combat/reb_system.gd).  When set, it injects
## stick jitter, input latency and a failsafe cut.
var link_provider: Node = null
var input_latency_frames := 0
var _input_history: Array = []
## Test hook: when >= 0, forces throttle power (used by DRONE_AUTOTEST).
var test_throttle := -1.0
## Test hook: when set, overrides yaw stick (used by DRONE_AUTOTEST_PAN).
var test_yaw := 2.0
## Test hook: when set, overrides pitch stick (used by gate fly-through test).
var test_pitch := 2.0
## Test hook: when set, overrides roll stick (used by the LEVEL stability test).
var test_roll := 2.0

var axis_bindings := []
## Last in-range state per axis-bound action, so a switch or trigger produces
## one press and one release instead of firing on every axis sample.
var _axis_action_state := {}

## Active joypad and throttle calibration for radios whose throttle stick rests
## at an extreme (not centred like a gamepad).
var _device := -1
var _throttle_axis := 1
var _throttle_rest := 0.0
var _throttle_sign := 1.0
## True for self-centering throttles (gamepads and spring-centred radios):
## centre is idle and only the upward half of the axis adds power.  A real
## radio throttle rests at an extreme, so the full -1..+1 travel is used.
var _throttle_centered := false
var _was_armed := false
var _since_arm := 0.0
## Throttle low-pass + slew limiter.  Raw radio ADC noise and keyboard steps
## were fed straight to the mixer and produced visible vertical jitter.
var _throttle_filtered := 0.0
var _throttle_filter_ready := false
## Roll/pitch/yaw low-pass for digital keyboard steps and raw touch sticks.
## Its time constant comes from Controls.stick_smoothing; analog gamepad/ELRS
## channels are already filtered in Controls.channel_value/apply_stick_filter.
var _stick_filtered := Vector3.ZERO
var _stick_filter_ready := false
var _wifi: Node = null
var _bt: Node = null
var _touch: Node = null
var _mobile: Node = null


func _ready() -> void:
	_wifi = get_node_or_null("/root/ElrsWifiInput")
	_bt = get_node_or_null("/root/BluetoothControllerInput")
	_touch = get_node_or_null("/root/TouchControls")
	_mobile = get_node_or_null("/root/MobileInput")
	# Run before Drone._physics_process so the sticks sampled here are the ones
	# the airframe integrates in the same physics step.
	process_physics_priority = -100
	target = get_node_or_null(target_path)
	if target == null and get_tree().current_scene != null:
		target = get_tree().current_scene.get_node_or_null("Drone")
	
	var action_list := Controls.action_list
	for controller_action in action_list:
		if controller_action.type == ControllerAction.Type.AXIS:
			axis_bindings.append(controller_action)
	
	_connect_target()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	call_deferred("_setup_radio")


func _on_joy_connection_changed(_device_id: int, _connected: bool) -> void:
	_setup_radio()
	refresh_bindings()


func _connect_target() -> void:
	if target == null:
		return
	if target.has_method("_on_reset") and not is_connected("reset_requested", Callable(target, "_on_reset")):
		connect("reset_requested", Callable(target, "_on_reset"))
	var fc = target.get("flight_controller")
	if fc != null:
		if fc.has_method("_on_cycle_flight_modes") and not is_connected("mode_changed", Callable(fc, "_on_cycle_flight_modes")):
			connect("mode_changed", Callable(fc, "_on_cycle_flight_modes"))
		if fc.has_method("_on_arm_input") and not is_connected("arm_input", Callable(fc, "_on_arm_input")):
			connect("arm_input", Callable(fc, "_on_arm_input"))
		if fc.has_method("_on_disarm_input") and not is_connected("disarm_input", Callable(fc, "_on_disarm_input")):
			connect("disarm_input", Callable(fc, "_on_disarm_input"))


func _setup_radio() -> void:
	_device = Controls.ensure_active_joypad()
	refresh_bindings()
	if _device < 0:
		return
	# Let the sticks settle, then log where the throttle rests. The throttle
	# curve itself is absolute (down end = 0, up end = 1), so the mapping does
	# not depend on the rest point - this is only a diagnostic.
	await get_tree().create_timer(0.4).timeout
	# The saved map may have been loaded after this node's _ready; re-read it
	# before sampling the throttle so the switch bindings are live.
	refresh_bindings()
	if _device < 0 or not Input.get_connected_joypads().has(_device):
		_device = Controls.ensure_active_joypad()
		if _device < 0:
			return
	var sample := Input.get_joy_axis(_device, _throttle_axis)
	_throttle_rest = sample
	var joy_name := Input.get_joy_name(_device).to_lower()
	var is_gamepad := joy_name.contains("xbox") or joy_name.contains("playstation") \
			or joy_name.contains("dualshock") or joy_name.contains("dualsense") \
			or joy_name.contains("gamepad") or (joy_name.contains("controller") and not joy_name.contains("radio"))
	_throttle_centered = is_gamepad or absf(_throttle_rest) < 0.35
	var direction := _throttle_direction()
	_throttle_sign = direction
	if absf(_throttle_rest) > 0.6:
		print("[RadioController] device=", _device, " name=", Input.get_joy_name(_device),
				" throttle_axis=", _throttle_axis, " rest=", _throttle_rest,
				" dir=", _throttle_sign)
	else:
		print("[RadioController] device=", _device, " name=", Input.get_joy_name(_device),
				" throttle_axis=", _throttle_axis, " rest=", _throttle_rest,
				" dir=", _throttle_sign, " (centred)")


## Re-read the saved stick/action map. BigLevel calls this after
## Controls.load_input_map(); without it the radio's switches stay unbound
## until the level is restarted.
func refresh_bindings() -> void:
	axis_bindings.clear()
	_axis_action_state.clear()
	for controller_action in Controls.action_list:
		if controller_action.type == ControllerAction.Type.AXIS:
			axis_bindings.append(controller_action)
	var binding: Dictionary = Controls.stick_bindings.get("throttle", {})
	if not binding.is_empty():
		_throttle_axis = int(binding["axis"])


## +1 when a positive raw axis value means "throttle up".
func _throttle_direction() -> float:
	var binding: Dictionary = Controls.stick_bindings.get("throttle", {})
	if binding.is_empty():
		return -1.0
	return 1.0 if bool(binding.get("inverted", false)) else -1.0


func _is_operator_launch_locked() -> bool:
	if target != null and is_instance_valid(target) \
			and target.has_method("is_operator_launch_locked") \
			and bool(target.call("is_operator_launch_locked")):
		return true
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene != null and scene.has_method("is_operator_launch_active") \
			and bool(scene.call("is_operator_launch_active")):
		return true
	return false


func _input(event: InputEvent) -> void:
	if _bt != null and is_instance_valid(_bt) and _bt.has_method("consumes_raw_event") \
			and bool(_bt.call("consumes_raw_event", event)):
		return
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if _device >= 0 and motion.device != _device:
			return
		for i in range(axis_bindings.size()):
			if motion.axis != axis_bindings[i].axis:
				continue
			var controller_action = axis_bindings[i]
			var action: String = controller_action.action_name
			var in_range: bool = motion.axis_value >= controller_action.axis_min \
					and motion.axis_value <= controller_action.axis_max
			var state_key := "%d_%s" % [motion.device, action]
			if in_range == bool(_axis_action_state.get(state_key, false)):
				continue
			_axis_action_state[state_key] = in_range
			# `Input.action_press()` updates polling state but does not send an
			# InputEvent through the scene tree. Parse a synthetic action event so
			# level handlers receive every axis-bound switch (arm, camera, payload,
			# pause, and flight mode), including the release edge.
			var action_event := InputEventAction.new()
			action_event.action = action
			action_event.pressed = in_range
			action_event.strength = 1.0 if in_range else 0.0
			if in_range:
				Input.action_press(action)
			else:
				Input.action_release(action)
			Input.parse_input_event(action_event)
	elif _is_operator_launch_locked():
		return
	elif Controls.is_action_edge(event, "cycle_flight_modes"):
		emit_signal("mode_changed")
	elif _is_flight_mode_switch_event(event):
		_sync_flight_mode_switches()
	elif event.is_action("altitude_hold") and not event.is_echo():
		hover_assist = event.is_action_pressed("altitude_hold")


func _is_flight_mode_switch_event(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	for action in FLIGHT_MODE_SWITCHES:
		if event.is_action(action):
			return true
	return false


func _is_mode_action_pressed(action: String) -> bool:
	if _bt != null and is_instance_valid(_bt) and _bt.has_method("is_gameplay_action_pressed"):
		return bool(_bt.call("is_gameplay_action_pressed", action))
	return Input.is_action_pressed(action)


func _sync_flight_mode_switches() -> void:
	if target == null or not is_instance_valid(target):
		return
	var fc := target.get("flight_controller") as FlightController
	if fc == null:
		return

	var desired_mode := FlightController.FlightMode.RATE
	if _is_mode_action_pressed("mode_turtle"):
		desired_mode = FlightController.FlightMode.TURTLE
	elif _is_mode_action_pressed("mode_launch"):
		desired_mode = FlightController.FlightMode.LAUNCH
	elif _is_mode_action_pressed("mode_position"):
		desired_mode = FlightController.FlightMode.TRACK
	elif _is_mode_action_pressed("mode_speed"):
		desired_mode = FlightController.FlightMode.SPEED
	elif _is_mode_action_pressed("mode_angle"):
		desired_mode = FlightController.FlightMode.LEVEL
	elif _is_mode_action_pressed("mode_horizon"):
		desired_mode = FlightController.FlightMode.HORIZON

	if fc.flight_mode != desired_mode:
		fc.select_flight_mode(desired_mode)


func _physics_process(_delta: float) -> void:
	if target == null or not is_instance_valid(target):
		target = get_tree().current_scene.get_node_or_null("Drone") if get_tree().current_scene != null else null
		_connect_target()
	if _is_operator_launch_locked():
		input = [0.0, 0.0, 0.0, 0.0]
		if target is Drone and (target as Drone).flight_controller != null:
			(target as Drone).flight_controller.input = [0.0, 0.0, 0.0, 0.0]
		return
	read_input()
	
	if target is Drone:
		target.flight_controller.input = input


## The calibration wizard can store an ELRS/touch trim in MobileInput.  The
## default is an empty table, so this is a no-op until the pilot calibrates.
func _calibrated_stick(mobile: Node, source: String, channel: String, value: float) -> float:
	if mobile == null:
		return value
	return float(mobile.call("calibrate", source, channel, value))


func _calibrated_power(mobile: Node, source: String, value: float) -> float:
	if mobile == null:
		return value
	var normalised := value * 2.0 - 1.0
	normalised = float(mobile.call("calibrate", source, "throttle", normalised))
	return clampf((normalised + 1.0) * 0.5, 0.0, 1.0)


func read_input() -> void:
	# Keyboard sticks: W/S throttle, A/D yaw, arrows pitch/roll.
	var kb_yaw: float = (1.0 if Input.is_key_pressed(KEY_D) else 0.0) \
			- (1.0 if Input.is_key_pressed(KEY_A) else 0.0)
	var kb_roll: float = (1.0 if Input.is_key_pressed(KEY_RIGHT) else 0.0) \
			- (1.0 if Input.is_key_pressed(KEY_LEFT) else 0.0)
	var kb_pitch: float = (1.0 if Input.is_key_pressed(KEY_DOWN) else 0.0) \
			- (1.0 if Input.is_key_pressed(KEY_UP) else 0.0)
	# Keyboard keys are digital steps.  Track which axes they drive so only
	# those (plus raw touch) get the RadioController low-pass: ELRS and gamepad
	# channels already carry the same smoothing slider via Controls.
	var kb_used_yaw := absf(kb_yaw) > 0.01
	var kb_used_roll := absf(kb_roll) > 0.01
	var kb_used_pitch := absf(kb_pitch) > 0.01

	# Radio/gamepad sticks come from the saved per-channel bindings, not from
	# the InputMap actions.  This keeps one physical axis from driving two
	# channels when an old config has duplicate bindings.  On a phone the
	# on-screen twin sticks are a deliberate mode switch and take precedence;
	# otherwise a live WiFi ELRS stream overrides the physical gamepad.
	var wifi := _wifi if (_wifi != null and is_instance_valid(_wifi)) else get_node_or_null("/root/ElrsWifiInput")
	var bt := _bt if (_bt != null and is_instance_valid(_bt)) else get_node_or_null("/root/BluetoothControllerInput")
	var touch := _touch if (_touch != null and is_instance_valid(_touch)) else get_node_or_null("/root/TouchControls")
	var mobile := _mobile if (_mobile != null and is_instance_valid(_mobile)) else get_node_or_null("/root/MobileInput")
	# Drain queued ELRS packets before sampling the channels so this physics
	# tick uses the newest frame instead of one buffered several frames ago.
	# poll_now() is effectively free when the queue is empty.
	if wifi != null and wifi.has_method("poll_now"):
		wifi.poll_now()
	var touch_active: bool = touch != null and (touch.get("enabled") == true) \
			and (touch.get("touch_mode") == true)
	var wifi_active: bool = wifi != null and (
			bool(wifi.call("is_stream_active")) if wifi.has_method("is_stream_active")
			else (wifi.get("valid") == true))
	var bt_active: bool = bt != null and bt.is_active()
	var pad_yaw := 0.0
	var pad_roll := 0.0
	var pad_pitch := 0.0
	if touch_active:
		# TouchControls._apply_axis_curve already applies the user deadband, expo
		# and sensitivity once; avoid double-filtering through Controls here.
		pad_yaw = _calibrated_stick(mobile, "touch", "yaw", (float(touch.get("yaw")) if touch.get("yaw") != null else 0.0))
		pad_roll = _calibrated_stick(mobile, "touch", "roll", (float(touch.get("roll")) if touch.get("roll") != null else 0.0))
		pad_pitch = _calibrated_stick(mobile, "touch", "pitch", (float(touch.get("pitch")) if touch.get("pitch") != null else 0.0))
	elif wifi_active:
		pad_yaw = Controls.apply_stick_filter("yaw", _calibrated_stick(mobile, "elrs", "yaw", float(wifi.yaw())))
		pad_roll = Controls.apply_stick_filter("roll", _calibrated_stick(mobile, "elrs", "roll", float(wifi.roll())))
		pad_pitch = Controls.apply_stick_filter("pitch", _calibrated_stick(mobile, "elrs", "pitch", float(wifi.pitch())))
	elif bt_active:
		pad_yaw = Controls.apply_stick_filter("yaw", float(bt.yaw()))
		pad_roll = Controls.apply_stick_filter("roll", float(bt.roll()))
		pad_pitch = Controls.apply_stick_filter("pitch", float(bt.pitch()))
	else:
		pad_yaw = Controls.channel_value("yaw")
		pad_roll = Controls.channel_value("roll")
		pad_pitch = Controls.channel_value("pitch")
	var yaw := kb_yaw if kb_used_yaw else (0.0 if is_nan(pad_yaw) else pad_yaw)
	var roll := kb_roll if kb_used_roll else (0.0 if is_nan(pad_roll) else pad_roll)
	var pitch := kb_pitch if kb_used_pitch else (0.0 if is_nan(pad_pitch) else pad_pitch)

	# Touch smoothing is owned by TouchControls (touch_mode only), so touch input
	# must not be filtered again here; ELRS and gamepad are smoothed in Controls.
	var filter_yaw := kb_used_yaw
	var filter_roll := kb_used_roll
	var filter_pitch := kb_used_pitch

	if test_yaw <= 1.0:
		yaw = test_yaw
	if test_pitch <= 1.0:
		pitch = test_pitch
	if test_roll <= 1.0:
		roll = test_roll
	if test_throttle >= 0.0:
		input = [test_throttle, yaw, roll, pitch]
		return

	# Keyboard throttle is W/S only.  Up/Down are pitch and must never change
	# throttle: with a radio connected, pressing an arrow used to slam the
	# throttle to 0 or 1 and made the drone unflyable.
	var key_up: bool = Input.is_key_pressed(KEY_W)
	var key_down: bool = Input.is_key_pressed(KEY_S)

	if _device < 0 or not Input.get_connected_joypads().has(_device):
		_device = Controls.ensure_active_joypad()
	var pad_power := -1.0
	if touch_active:
		pad_power = _calibrated_power(mobile, "touch", (float(touch.get("throttle")) if touch.get("throttle") != null else 0.0))
	elif wifi_active:
		pad_power = _calibrated_power(mobile, "elrs", float(wifi.throttle()))
	elif bt_active:
		var bt_drone := target as Drone
		var bt_armed: bool = bt_drone != null and bt_drone.flight_controller != null \
				and bt_drone.flight_controller.state_armed
		pad_power = float(bt.throttle(bt_armed))
		if bt_armed and bt.is_throttle_centered() \
				and absf(float(bt.throttle_signed())) < maxf(0.05, float(bt.deadzone)) \
				and bt_drone != null:
			pad_power = clampf(pad_power - bt_drone.linear_velocity.y * 0.008, 0.40, 0.50)
	else:
		pad_power = _radio_throttle()
	# Gamepad/radio throttle came through Controls.channel_value(), which has
	# already applied the deadband and smoothing slider.  Keyboard, touch, ELRS,
	# Bluetooth and hover assist supply raw power and still need the low-pass below.
	var throttle_from_controls := not touch_active and not wifi_active and not bt_active \
			and pad_power >= 0.0 and not key_up and not key_down

	var power := 0.0
	if key_up:
		power = 1.0
	elif key_down:
		power = 0.0
	elif pad_power >= 0.0:
		power = pad_power
	elif hover_assist:
		power = ASSIST_HOVER_THROTTLE

	# A short "soft start" caps the throttle at the calibrated hover point if
	# "arm" is pressed with the stick high. This avoids a launch without forcing
	# the drone below hover while the controller comes online.
	var armed: bool = target is Drone and (target as Drone).flight_controller.state_armed
	if not armed:
		_was_armed = false
		_since_arm = 0.0
	else:
		if not _was_armed:
			_was_armed = true
			_since_arm = 0.0
		_since_arm += get_physics_process_delta_time()
		if _since_arm < 0.6:
			power = minf(power, ASSIST_HOVER_THROTTLE)
	# Throttle smoothing: keyboard steps and touch/ELRS noise are low-passed
	# with the same slider as the sticks.  Zero smoothing means zero lag, and
	# the slew caps scale with the slider so a high setting never stalls climb
	# response.  Cuts use a shorter tau and a larger cap so power drops fast.
	var dt := maxf(get_physics_process_delta_time(), 0.0001)
	var sm := clampf(float(Controls.stick_smoothing), 0.0, 0.5)
	if sm <= 0.005 or throttle_from_controls or not _throttle_filter_ready or not armed:
		_throttle_filtered = power
		_throttle_filter_ready = true
	else:
		var mobile_feel := MenuUI.is_mobile_ui()
		var throttle_tau := (0.015 if mobile_feel else 0.020) + sm * 0.35
		var throttle_slew_up := maxf(1.0 / maxf(throttle_tau, 0.03), 6.0)
		var throttle_slew_down := maxf(throttle_slew_up * 2.0, 20.0)
		var tau := throttle_tau if power >= _throttle_filtered \
				else minf(throttle_tau, 0.05)
		var prev_thr := _throttle_filtered
		var next_thr := lerpf(prev_thr, power, 1.0 - exp(-dt / tau))
		var slew := throttle_slew_up if power > prev_thr \
				else throttle_slew_down
		_throttle_filtered = move_toward(prev_thr, next_thr, slew * dt)

	# Roll/pitch/yaw smoothing.  The test hooks and the first armed frame must
	# pass through untouched, otherwise the scripted QA probes see a ramp.
	var test_sticks := test_yaw <= 1.0 or test_pitch <= 1.0 or test_roll <= 1.0
	var target_sticks := Vector3(yaw, roll, pitch)
	if test_sticks or not _stick_filter_ready or not armed:
		_stick_filtered = target_sticks
		_stick_filter_ready = true
	elif sm <= 0.005:
		_stick_filtered = target_sticks
	else:
		# Same time constant on PC and mobile: 0..0.5 on the slider predicts
		# the exact lag.  Analog channels are already filtered by Controls,
		# so only keyboard / raw touch axes are low-passed here.
		var filter_tau := maxf(sm * 0.30, 0.005)
		var slew_cap := lerpf(30.0, 2.2, clampf(sm / 0.5, 0.0, 1.0))
		var blend := 1.0 - exp(-dt / filter_tau)
		var max_step := slew_cap * dt
		if filter_yaw:
			_stick_filtered.x = move_toward(_stick_filtered.x,
					lerpf(_stick_filtered.x, target_sticks.x, blend), max_step)
		else:
			_stick_filtered.x = target_sticks.x
		if filter_roll:
			_stick_filtered.y = move_toward(_stick_filtered.y,
					lerpf(_stick_filtered.y, target_sticks.y, blend), max_step)
		else:
			_stick_filtered.y = target_sticks.y
		if filter_pitch:
			_stick_filtered.z = move_toward(_stick_filtered.z,
					lerpf(_stick_filtered.z, target_sticks.z, blend), max_step)
		else:
			_stick_filtered.z = target_sticks.z
	input[0] = _throttle_filtered
	input[1] = _stick_filtered.x
	input[2] = _stick_filtered.y
	input[3] = _stick_filtered.z
	_apply_link_effects()


## REB effects: noisy sticks, a short control delay and the failsafe cut.
func _apply_link_effects() -> void:
	if link_provider == null or not is_instance_valid(link_provider):
		link_provider = null
		return
	var jitter = link_provider.get("stick_jitter")
	if jitter is Vector2:
		input[1] = clampf(float(input[1]) + jitter.x, -1.0, 1.0)
		input[2] = clampf(float(input[2]) + jitter.y * 0.6, -1.0, 1.0)
		input[3] = clampf(float(input[3]) + jitter.y, -1.0, 1.0)

	# Control latency: replay a short history ring (0 frames = no delay).
	if input_latency_frames > 0:
		_input_history.append(input.duplicate())
		if _input_history.size() > input_latency_frames:
			input = _input_history.pop_front()
		else:
			input = _input_history[0].duplicate()
	elif not _input_history.is_empty():
		_input_history.clear()

	if (link_provider.get("failsafe") == true):
		input[0] = 0.0
		input[1] = 0.0
		input[2] = 0.0
		input[3] = 0.0


## Throttle from the calibrated radio axis, or -1 when there is no radio
## throttle. The stick's down end is zero and its up end is full power, so the
## result never depends on where the stick happened to rest at start-up.
func _radio_throttle() -> float:
	if _device < 0:
		return -1.0
	var binding: Dictionary = Controls.stick_bindings.get("throttle", {})
	if binding.is_empty():
		return -1.0
	var axis := int(binding["axis"])
	if axis != _throttle_axis:
		_throttle_axis = axis
		_throttle_rest = Input.get_joy_axis(_device, axis)
		_throttle_centered = absf(_throttle_rest) < 0.25
	var value := Controls.channel_value("throttle")
	if is_nan(value):
		return -1.0
	# Channel value already includes calibrated endpoint normalisation, the
	# deadband/smoothing filter and the manual throttle inversion.  Mapping it
	# to 0..1 here means full physical down is exactly 0 and full up exactly 1,
	# so the HUD marker and the motor curve agree on what "full travel" means.
	var target_drone = target as Drone
	var is_armed: bool = target_drone != null and target_drone.flight_controller != null and target_drone.flight_controller.state_armed
	if _throttle_centered:
		var power := centered_throttle_power(value, is_armed)
		# Centred stick = altitude hold, not just a fixed hover throttle.  A
		# small vertical-speed trim compensates for battery sag and preset mass
		# differences, so releasing the stick settles instead of slowly
		# climbing or sinking.  The correction is capped at ±5% throttle.
		if is_armed and absf(value) < maxf(0.05, Controls.stick_deadzone) and target_drone != null:
			power = clampf(power - target_drone.linear_velocity.y * 0.008,
					0.40, 0.50)
		return power
	# Real radio throttle: down end is zero, up end is full power.
	return clampf((value + 1.0) * 0.5, 0.0, 1.0)


## Map a self-centering throttle axis to motor power.  Unarmed (and before
## take-off) centre is idle.  Once armed, centre is HOVER: releasing the left
## stick after a climb settles into a hover instead of cutting the motors and
## dropping the drone.  The lower half descends, the upper half climbs.
static func centered_throttle_power(value: float, armed: bool) -> float:
	if not armed:
		return clampf(value, 0.0, 1.0)
	var deadzone := 0.05
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		var ctrl: Node = (loop as SceneTree).root.get_node_or_null("Controls")
		if ctrl != null:
			deadzone = maxf(0.05, float(ctrl.stick_deadzone))
	if absf(value) < deadzone:
		value = 0.0
	if value < 0.0:
		return clampf((value + 1.0) * ASSIST_HOVER_THROTTLE, 0.0,
				ASSIST_HOVER_THROTTLE)
	return clampf(ASSIST_HOVER_THROTTLE + value * (1.0 - ASSIST_HOVER_THROTTLE),
			ASSIST_HOVER_THROTTLE, 1.0)


func simulate_action_event(action_name: String, action_pressed: bool) -> InputEventAction:
	var event = InputEventAction.new()
	event.action = action_name
	event.pressed = action_pressed
	return event
