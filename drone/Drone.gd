extends RigidBody3D
class_name Drone


signal respawned
signal transform_updated(transform)

const DOWNWASH_RIPPLE_SHADER: Shader = preload("res://shaders/downwash_ripple.gdshader")
const ExplosionScript = preload("res://combat/explosion.gd")
const EngineeringSpecScript = preload("res://workshop/scripts/drone_engineering_spec.gd")
const BetaflightTuningScript = preload("res://workshop/scripts/betaflight_tuning.gd")
const DOWNWASH_MAX_ALT := 4.0
const DOWNWASH_RIPPLE_POOL_SIZE := 4


var motors := []
@onready var flight_controller := $FlightController
var hud := preload("res://HUD/HUD.tscn").instantiate()

var control_profile := ControlProfile.new()
@export var rate_pitch := 667.0 # (float, 1.0, 1800.0)
@export var rate_roll := 667.0 # (float, 1.0, 1800.0)
@export var rate_yaw := 667.0 # (float, 1.0, 1800.0)
@export var expo_pitch := 0.2 # (float, 0.0, 1.0)
@export var expo_roll := 0.2 # (float, 0.0, 1.0)
@export var expo_yaw := 0.2 # (float, 0.0, 1.0)

signal crashed(reason: String)
## Emitted just before a hard-contact crash.  Armed strike airframes listen to
## this to initiate their integrated warhead; gentle touchdowns never reach it.
signal hard_impact(impact_speed: float)
signal propeller_damaged(motor_idx: int, new_state: int, world_pos: Vector3)

var drone_transform := Transform3D.IDENTITY
var drone_pos := Vector3.ZERO
var drone_basis := Basis.IDENTITY
var wind_velocity := Vector3.ZERO
var _inverted_ground_timer := 0.0
var _landing_timer := 0.0
var _was_airborne := false
var _parked := false
var _crash_emitted := false
var _prev_lin_vel := Vector3.ZERO
var _arm_diag_frames := 0
var sim_thrust_mode := true
var _prop_states: Array[int] = [0, 0, 0, 0]
var _prop_hit_cd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _prop_fail_timer := 0.0
var _prop_vib_phase := 0.0

func set_wind(wind: Vector3) -> void:
	wind_velocity = wind

@export var projected_area := Vector3(0.1, 0.1, 0.1)
@export var cd := Vector3(0.3, 1.3, 0.3)

## RigidBody mass & CoG distribution
var dry_mass: float = 0.42
var battery_mass: float = 0.18
var payload_mass: float = 0.0
var has_payload: bool = false
## Heavy bombers have a mission limit: ~40 km/h loaded and up to 80 km/h
## after release.  Four-rotor racers leave this at zero (no artificial cap).
var speed_limit_ms: float = 0.0
var base_cog_offset: Vector3 = Vector3.ZERO
var payload_cog_offset: Vector3 = Vector3.ZERO
## Optional weapon module: extra mass, its body-space CoG and parasitic drag.
var weapon_mass: float = 0.0
var weapon_cog_offset: Vector3 = Vector3(0.0, -0.05, -0.04)
var frame_dimensions: Vector3 = Vector3(0.22, 0.06, 0.22)
var current_preset_index: int = 0
var payload_count: int = 0
var max_payload_count: int = 0
var is_fixed_wing: bool = false
var is_pusher: bool = false
var is_jet: bool = false
var is_vtol_frame: bool = false
var catapult_locked: bool = false
var catapult_visual_rpm: float = 0.0
var _catapult_boost_timer: float = 0.0
var _catapult_boost_duration: float = 1.8
var _catapult_boost_thrust: float = 0.0
var _base_motor_origins: Array[Vector3] = []
var _yaw_torque_scale: float = 1.0
var _battery_cutoff: float = 1.0

## Battery Voltage Sag Simulation
var battery_cells: int = 6
var battery_cell_voltage_rest: float = 4.2
var battery_cell_voltage: float = 4.2
var battery_sag_factor: float = 1.0
var sustained_sag_accum: float = 0.0
## 0 = LiPo (low resistance, high burst), 1 = Li-ion 6S2P 21700 (huge sag).
var battery_chemistry: int = 0
var battery_internal_resistance: float = 0.020
var battery_max_current: float = 120.0
var battery_capacity_mah: float = 1300.0
var battery_used_mah: float = 0.0
var battery_current_draw: float = 0.0
var battery_voltage: float = 25.2
var low_voltage_warn: bool = false

## All airframes get a larger usable pack in this build.  Capacity is now part
## of the flight model (voltage falls as the pack is used), so this is a real
## endurance increase rather than a cosmetic number.
const BATTERY_CAPACITY_SCALE := 1.45

## Propwash phase accumulates inside the 960 Hz substep loop so the
## turbulence is continuous instead of being quantised to the 120 Hz frame.
var _propwash_phase: float = 0.0
var _prev_throttle_cmd: float = 0.0
## Flight-controller sub-iterations per physics tick.  8 at 120 Hz = 960 Hz
## control loop.  Weak-PC presets may lower this (QA: QA_FC_SUBSTEPS).
var _fc_substeps := 8

var _fpv_camera_cached: Camera3D = null
var target_max_twr: float = 8.5
## True static thrust-to-weight at full RPM on a fresh battery, measured from
## the blade-element model.  The throttle curve is normalised against this so
## the hover stick actually hovers; target_max_twr stays the design figure used
## by the HUD and the analytic (non-sim) thrust path.
var physical_max_twr: float = 0.0
var current_total_thrust: float = 0.0
var _debug_print_timer: float = 0.0

## Atmospheric Motor Audio Synthesis & Doppler
var _motor_audio: AudioStreamPlayer3D = null
var _motor_audio_pitch: float = 0.70
var _motor_audio_vol: float = -45.0
## Motor haptics are throttled to 20 Hz: the texture pulses at 4-12 Hz anyway,
## and polling the Android vibrator every physics tick wastes battery.
var _haptics_update_accum: float = 0.0
var _prev_armed_sfx := false
var _flight_mode_sfx_ready := false
## Aerodynamic wash bed. Deliberately owned by Drone (never a Motor) so the
## engine-audio regression keeps its exact one-owner / eight-player contract.
var _propwash_audio: AudioStreamPlayer3D = null
var _prev_audio_throttle: float = 0.0
var _throttle_punch_env: float = 0.0
var _prev_audio_ang_vel: Vector3 = Vector3.ZERO
var _propwash_env: float = 0.0
var _propwash_flutter_phase: float = 0.0
var _pending_impulse := Vector3.ZERO
var _pending_ang_impulse := Vector3.ZERO


func is_operator_launch_locked() -> bool:
	var p := get_parent()
	if p != null and p.has_method("is_operator_launch_active") \
			and bool(p.call("is_operator_launch_active")):
		return true
	if is_inside_tree():
		var tree := get_tree()
		var scene := tree.current_scene if tree != null else null
		if scene != null and scene != p and scene.has_method("is_operator_launch_active") \
				and bool(scene.call("is_operator_launch_active")):
			return true
	return false


func is_catapult_locked() -> bool:
	return catapult_locked


func begin_catapult_lock() -> void:
	catapult_locked = true
	catapult_visual_rpm = 0.0
	_catapult_boost_timer = 0.0
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_motion_history()
	_was_airborne = false
	_landing_timer = 0.0
	_inverted_ground_timer = 0.0
	if flight_controller != null:
		flight_controller.reset()


func release_from_catapult(launch_vel: Vector3, boost_duration: float = 2.2) -> void:
	catapult_locked = false
	catapult_visual_rpm = 0.0
	_catapult_boost_duration = maxf(boost_duration, 0.25)
	_catapult_boost_timer = _catapult_boost_duration
	# Gentle sustain thrust to hold slow, steady climb airspeed without supersonic surge
	_catapult_boost_thrust = mass * 9.81 * (0.36 if is_jet else 0.30)
	for m in motors:
		if m != null:
			m.powered = true
			m.set_rpm(float(m.MAX_RPM) * 0.62)
	if flight_controller != null and not flight_controller.state_armed:
		flight_controller.request_arm(true)
	freeze = false
	linear_velocity = launch_vel
	angular_velocity = Vector3.ZERO
	reset_motion_history()
	_was_airborne = true
	_landing_timer = 0.0
	_inverted_ground_timer = 0.0


func apply_weapon_recoil(world_linear_impulse: Vector3, local_pitch_kick_rad: float,
		local_roll_kick_rad: float = 0.0) -> void:
	if is_operator_launch_locked() or catapult_locked:
		return
	_pending_impulse += world_linear_impulse
	_pending_ang_impulse += Vector3(local_pitch_kick_rad, 0.0, local_roll_kick_rad)

## Mass the propeller model was tuned for. Thrust is scaled by the actual mass
## divided by this, so heavy presets (combat bomber) can still hover and climb.
const THRUST_REFERENCE_MASS := 0.73
var thrust_scale := 1.0

## Per-airframe-class motor/airframe response.  RPM_ACCELERATION is multiplied
## by the motor torque to get the RPM/s spool rate, so a 5" racer with 1.3 Nm
## needs a much larger number than a 10" heavy-lift motor with 5.5 Nm.
## Target 0->90% spool: micro ~0.06 s, 5" ~0.08 s, 7" ~0.12 s,
## 8" ~0.15 s, 10" ~0.20 s.  The old single 16k value made the 5" slower
## than the 10" and was the main reason punch-outs felt like a bus.
const PHYSICS_PROFILES := {
	"micro": {"rpm_accel": 500000.0, "esc_brake": 2.2, "propwash": 0.85},
	"5inch": {"rpm_accel": 300000.0, "esc_brake": 2.0, "propwash": 1.00},
	"7inch": {"rpm_accel": 80000.0, "esc_brake": 1.9, "propwash": 1.12},
	"8inch": {"rpm_accel": 40000.0, "esc_brake": 1.7, "propwash": 1.22},
	"10inch": {"rpm_accel": 14000.0, "esc_brake": 1.5, "propwash": 1.30},
}
var physics_class := "5inch"
var propwash_gain := 1.0
## Aerodynamics 2.0: live Vortex Ring State intensity (0..1) on rapid vertical descent.
var vrs_intensity: float = 0.0
var _vrs_phase: float = 0.0
## Workshop Pro active custom engineering telemetry flags.
var engineering_custom_active: bool = false
var engineering_ew_immune: bool = false
var engineering_thermal_capable: bool = false
var engineering_vtx_range_m: float = 680.0
var _engineering_drag_mult: float = 1.0

## World-space force collected from outside the flight model (rotor wash,
## explosions). The custom integrator consumes and clears it every step, so
## regular RigidBody3D forces would have no effect here.
var external_force := Vector3.ZERO


## Queue a world-space force for the next physics step.
func apply_external_force(force: Vector3) -> void:
	if is_operator_launch_locked():
		return
	external_force += force

var ray : RayCast3D

## Reused query shapes for the anti-tunnel sweep and the FPV lens clearance
## cast.  Allocating these per physics step created needless GC churn.
var _anticlip_sphere := SphereShape3D.new()
var _sweep_sphere := SphereShape3D.new()

## Environment flags are sampled once at startup: environment variables cannot
## change during a running game, so probing them every frame was pure overhead.
var _env_autotest := false
var _env_kamikaze_test := false

## Cached scene nodes / per-frame scratch storage (allocated once, never per frame).
var _drone_model: Node3D = null
var _rpms := [0.0, 0.0, 0.0, 0.0]
var _drag_force := Vector3.ZERO
var _drag_torque := Vector3.ZERO
var _step_force := Vector3.ZERO
var _step_torque := Vector3.ZERO
var _corner_offsets := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _landing_support_dist := 999.0
var _landing_assist := false

## Reused physics queries.  The sphere shapes, masks and self-exclusion are
## configured once in _ready(); only from/to/transform/motion change per query.
var _sweep_query := PhysicsShapeQueryParameters3D.new()
var _anticlip_query := PhysicsShapeQueryParameters3D.new()
var _centre_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _corner_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _ground_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _wall_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _floor_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _downwash_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _ray_result := PhysicsIntersectRayResult3D.new()
var _downwash_root: Node3D = null
var _downwash_dust_gp: GPUParticles3D = null
var _downwash_spray_gp: GPUParticles3D = null
var _downwash_ripples: Array[Dictionary] = []
var _downwash_probe_timer := 0.0
var _downwash_ripple_timer := 0.0
var _downwash_over_water := false
var _downwash_surface_pos := Vector3.ZERO
var _downwash_agl := 999.0
var _downwash_strength := 0.0
var _downwash_preview_active := false
var _downwash_preview_throttle := 0.75
var _sun_ref: WeakRef = null

## Scratch axes for the FPV lens sweep, plus the last settled camera pose so a
## stationary view can skip the extra wall/floor rays without losing clearance.
var _anticlip_axes := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _anticlip_rest_sphere := SphereShape3D.new()
var _anticlip_rest_query := PhysicsShapeQueryParameters3D.new()
var _anticlip_near_wall := false
var _sweep_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _anticlip_prev_world := Vector3.ZERO
var _anticlip_prev_desired := Vector3.ZERO
var _anticlip_prev_basis := Basis.IDENTITY
var _anticlip_has_prev := false

@onready var debug_geom := get_tree().root.get_node_or_null("Level/DebugGeometry")
var b_debug := false


func _ready() -> void:
	# QA/docs: let a benchmark isolate the flight-controller costs from the
	# rest of the world physics.
	var qa_substeps := OS.get_environment("QA_FC_SUBSTEPS")
	if not qa_substeps.is_empty():
		_fc_substeps = clampi(int(qa_substeps), 1, 8)
	_env_autotest = OS.has_environment("DRONE_AUTOTEST")
	_env_kamikaze_test = OS.has_environment("DRONE_KAMIKAZE_TEST")
	# Query objects are long-lived; set their immutable state once instead of
	# rebuilding a PhysicsShape/RayQueryParameters3D for every cast.
	_sweep_query.shape = _sweep_sphere
	_sweep_query.collision_mask = 1
	_sweep_query.collide_with_areas = false
	_sweep_query.exclude = [get_rid()]
	_anticlip_query.shape = _anticlip_sphere
	_anticlip_query.collision_mask = 1
	_anticlip_query.collide_with_areas = false
	_anticlip_query.exclude = [get_rid()]
	_anticlip_rest_query.shape = _anticlip_rest_sphere
	_anticlip_rest_query.collision_mask = 1
	_anticlip_rest_query.collide_with_areas = false
	_anticlip_rest_query.exclude = [get_rid()]
	for q in [_centre_ray_q, _corner_ray_q, _ground_ray_q, _wall_ray_q, _floor_ray_q, _sweep_ray_q, _downwash_ray_q]:
		q.exclude = [get_rid()]
		q.collide_with_areas = false
	# Landing-assist rays keep the default "all layers" mask; the ground, wall
	# and floor rays stay restricted to layer 1 exactly as before.
	_ground_ray_q.collision_mask = 1
	_wall_ray_q.collision_mask = 1
	_floor_ray_q.collision_mask = 1
	_sweep_ray_q.collision_mask = 1
	_downwash_ray_q.collision_mask = 1
	# Never let the body fall asleep: a sleeping rigid body stops receiving
	# _integrate_forces, so the motors would compute no thrust and the drone
	# would ignore the sticks.
	can_sleep = false
	# Continuous collision detection against static scenery at high FPV speeds (120+ km/h)
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	
	# Low-snag contact material so walls/frames deflect smoothly instead of grabbing skids
	var pmat := PhysicsMaterial.new()
	pmat.bounce = 0.16
	pmat.friction = 0.16
	pmat.absorbent = false
	physics_material_override = pmat
	linear_damp = 0.25
	angular_damp = 0.50
	var frame := get_node_or_null("Frame")
	if frame != null and frame.has_method("update_collision_shapes"):
		for shape in frame.collision_shapes:
			frame.remove_child(shape)
			add_child(shape)
	motors = [$Motor1, $Motor2, $Motor3, $Motor4]
	_drone_model = get_node_or_null("DroneModel") as Node3D
	_rpms.resize(motors.size())
	# Permanently remove/disable legacy prototype visuals (Frame1, Motor1, Propeller1, LEDMode)
	clear_legacy_stock_visuals()

	flight_controller.set_motors(motors)
#	var prop = motors[0].propeller
#	var hover_rpm = sqrt(mass / 4 * 9.81 * 1000 / prop.LIFT_RATIO / pow(PI / 30.0, 2) / pow(prop.radius, 2))
#	flight_controller.set_hover_rpm(hover_rpm)
	flight_controller.set_hover_thrust(mass / 4 * 9.81)
	
	# Ground effect parameters
	var rad: float = motors[0].propeller.diameter * 0.0254 * 0.5
	var d: float = min((motors[0].transform.origin - motors[1].transform.origin).length(),
			(motors[0].transform.origin - motors[3].transform.origin).length())
	var b: float = (motors[0].transform.origin - motors[2].transform.origin).length()
	for motor in motors:
		motor.propeller.set_ground_effect_parameters(rad, d, b, 1)
	
	add_child(hud)
	var _discard = flight_controller.connect("armed", Callable(hud.status, "_on_armed"))
	_discard = flight_controller.connect("disarmed", Callable(hud.status, "_on_disarmed"))
	_discard = flight_controller.connect("armed", _on_armed_signal)
	_discard = flight_controller.connect("disarmed", _on_disarmed_signal)
	_discard = flight_controller.connect("flight_mode_changed", Callable(hud.status, "_on_mode_changed"))
	if not flight_controller.flight_mode_changed.is_connected(_on_flight_mode_changed):
		_discard = flight_controller.connect("flight_mode_changed", _on_flight_mode_changed)
	_discard = flight_controller.connect("arm_failed", Callable(hud.status, "_on_arm_failed"))
	
	add_child(control_profile)
	control_profile.set_rates(rate_pitch, rate_roll, rate_yaw)
	control_profile.set_expo(expo_pitch, expo_roll, expo_yaw)
	flight_controller.set_control_profile(control_profile)
	
	QuadSettings.load_quad_settings()
	if not QuadSettings.settings_updated.is_connected(_on_quad_settings_updated):
		QuadSettings.connect("settings_updated", Callable(self, "_on_quad_settings_updated"))
	var tc_node := get_node_or_null("/root/TouchControls")
	if tc_node != null and tc_node.has_signal("mode_changed") \
			and not tc_node.is_connected("mode_changed", _on_touch_mode_changed):
		tc_node.connect("mode_changed", _on_touch_mode_changed)
	_on_quad_settings_updated()
	if Global.should_use_gentle_angle_assist() and flight_controller != null:
		flight_controller.select_flight_mode(FlightController.FlightMode.LEVEL)
	# FlightController defaults to LEVEL before the drone connects to its HUD
	# signal; push the current mode once so the on-screen badge matches.
	_on_flight_mode_changed(flight_controller.flight_mode)
	
	if not GameSettings.hud_config_updated.is_connected(_on_hud_config_updated):
		GameSettings.connect("hud_config_updated", Callable(self, "_on_hud_config_updated"))
	_on_hud_config_updated()
	
	# Add anti-checkpoint ghosting raycast
	ray = RayCast3D.new()
	ray.collide_with_areas = true
	ray.collide_with_bodies = false
	for motor in motors:
		for child in motor.get_children():
			if child is Area3D:
				ray.add_exception(child)
			else:
				for great_child in child.get_children():
					if great_child is Area3D:
						ray.add_exception(great_child)
	add_child(ray)
	ray.enabled = true
	_setup_motor_audio()
	_flight_mode_sfx_ready = true
	


func _process(delta: float) -> void:
	if is_operator_launch_locked():
		_update_motor_audio(delta)
		if _downwash_dust_gp != null and is_instance_valid(_downwash_dust_gp):
			_downwash_dust_gp.emitting = false
		if _downwash_spray_gp != null and is_instance_valid(_downwash_spray_gp):
			_downwash_spray_gp.emitting = false
		return
	_update_motor_audio(delta)
	update_hud_data(delta)
	
	# Animate the authentic 3D drone model propellers
	# DroneCatalog can swap DroneModel when a preset changes; re-cache only then.
	if _drone_model == null or not is_instance_valid(_drone_model) \
			or _drone_model.get_parent() != self:
		_drone_model = get_node_or_null("DroneModel") as Node3D
	if _drone_model != null:
		if catapult_locked:
			for i in range(motors.size()):
				_rpms[i] = catapult_visual_rpm
		else:
			for i in range(motors.size()):
				_rpms[i] = float(motors[i].rpm)
		DroneCatalog.animate_propellers(_drone_model, delta, _rpms)
		if _fpv_camera_cached == null or not is_instance_valid(_fpv_camera_cached) or _fpv_camera_cached.get_parent() != self:
			_fpv_camera_cached = get_node_or_null("FPVCamera") as Camera3D
		var is_fpv_view := _fpv_camera_cached != null and _fpv_camera_cached.current and not bool(_fpv_camera_cached.get_meta("bomb_view_active", false))
		_update_fpv_prop_blur(_drone_model, _rpms, is_fpv_view, delta)
		if is_fpv_view and _fpv_camera_cached != null and is_instance_valid(_fpv_camera_cached):
			if not _fpv_camera_cached.has_meta("_dyn_base_fov"):
				_fpv_camera_cached.set_meta("_dyn_base_fov", _fpv_camera_cached.fov)
			var base_fov := float(_fpv_camera_cached.get_meta("_dyn_base_fov", 110.0))
			var spd := linear_velocity.length()
			var boost := clampf((spd - 9.0) / 30.0, 0.0, 1.0) * 12.5
			_fpv_camera_cached.fov = lerpf(_fpv_camera_cached.fov, clampf(base_fov + boost, 60.0, 134.0), clampf(delta * 5.5, 0.0, 1.0))
	
	if b_debug and debug_geom != null and is_instance_valid(debug_geom):
		for motor in motors:
			var prop = motor.propeller
			var vec_force: Vector3 = prop.global_transform.basis.y * prop.get_thrust()
			var vec_pos: Vector3 = prop.global_transform.origin - global_transform.origin
			debug_geom.draw_debug_arrow(delta, global_transform.origin + vec_pos, vec_force, vec_force.length() / 50,
					Color(5, 1, 0))
		
		var global_xform := global_transform
		var global_basis := global_xform.basis
		debug_geom.draw_debug_grid(0.02, global_xform * (Vector3(0, 0, 0)), 1.5, 1.5, 1, 1,
				Vector3.UP, global_basis * (Vector3.RIGHT))
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3.UP),
				linear_velocity, linear_velocity.length() / 10)
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3.UP),
				Vector3.RIGHT, linear_velocity.x / 10, Color(10, 0, 0))
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3.UP),
				Vector3.UP, linear_velocity.y / 10, Color(0, 10, 0))
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3.UP),
				Vector3.BACK, linear_velocity.z / 10, Color(0, 0, 10))
		
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3(0.2, 0, 0.5)),
				global_basis * (Vector3.RIGHT), (linear_velocity) * global_basis.x / 10,
				Color(10, 0, 0))
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3(-0.2, 0, 0.5)),
				global_basis * (Vector3.UP), linear_velocity.y / 10,
				Color(0, 10, 0))
		debug_geom.draw_debug_arrow(0.02, global_xform * (Vector3(0.2, 0, 0.5)),
				global_basis * (Vector3.DOWN), (linear_velocity) * global_basis.z / 10,
				Color(0, 0, 10))

	_update_downwash_vfx(delta)
	_update_fpv_camera_anticlip()


func _physics_process(delta: float) -> void:
	if is_operator_launch_locked():
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_prev_lin_vel = Vector3.ZERO
		_was_airborne = false
		_landing_timer = 0.0
		_inverted_ground_timer = 0.0
		_crash_emitted = false
		current_total_thrust = 0.0
		if flight_controller != null:
			if flight_controller.state_armed:
				flight_controller.set_armed(false)
			flight_controller.input = [0.0, 0.0, 0.0, 0.0]
		for m in motors:
			if m != null:
				m.powered = false
				m.set_pwm(0.0)
				m.set_rpm_target(0.0)
				m.set_rpm(0.0)
		return
	if catapult_locked:
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_prev_lin_vel = Vector3.ZERO
		_was_airborne = false
		_landing_timer = 0.0
		_inverted_ground_timer = 0.0
		_crash_emitted = false
		current_total_thrust = 0.0
		return
	var throttle_input: float = 0.0
	if flight_controller != null and not flight_controller.input.is_empty():
		throttle_input = float(flight_controller.input[0])
	var total_thrust: float = current_total_thrust
	_debug_print_timer -= delta
	# Debug throttle print disabled for clean console output
	# if _debug_print_timer <= 0.0:
	# 	_debug_print_timer = 0.25
	# 	print("Вхід газу: ", snappedf(throttle_input, 0.01), " | Тяга: ", snappedf(total_thrust, 0.1))

	drone_transform = global_transform
	drone_pos = drone_transform.origin
	drone_basis = drone_transform.basis
	
	# Replay string formatting + the high-speed checkpoint sweep are race-mode
	# only.  Combat/freestyle/training no longer pay for both every physics tick.
	if Global.game_mode == Global.GameMode.RACE:
		var replay_transform := "%s, %s, %s, %s" % [drone_basis.x, drone_basis.y, drone_basis.z, drone_pos]
		replay_transform = replay_transform.replace("(", "").replace(")", "").replace(" ", "")
		emit_signal("transform_updated", replay_transform)

		# Cast a ray 1 meter in the direction of the drone's velocity vector
		# This is used as a backup check for checkpoints at high speeds
		var cast_vector := (linear_velocity) * drone_transform.basis
		if cast_vector.length_squared() > 1:
			cast_vector = cast_vector.normalized()
		if is_instance_valid(ray):
			ray.target_position = cast_vector
			ray.force_raycast_update()
			if ray.is_colliding():
				var collider := ray.get_collider()
				if collider is Area3D and collider.has_method("_on_drone_raycast_hit"):
					collider.call("_on_drone_raycast_hit", self)
	
	if b_debug and debug_geom != null and is_instance_valid(debug_geom):
		_compute_drag(linear_velocity, angular_velocity, drone_basis)
		var drag: Vector3 = _drag_force
		debug_geom.draw_debug_arrow(0.01, drone_pos, drag.normalized(), drag.length() / 10)
	var motors_armed: bool = flight_controller != null and flight_controller.state_armed \
			and visible and not freeze
	var avg_rpm := 0.0
	var max_rpm := 1.0
	if not motors.is_empty():
		for m in motors:
			if m != null:
				avg_rpm += absf(float(m.rpm))
				max_rpm = maxf(max_rpm, float(m.MAX_RPM))
		avg_rpm /= float(motors.size())
	_haptics_update_accum += delta
	if _haptics_update_accum >= 0.05:
		Haptics.update_motor_feedback(motors_armed, throttle_input, avg_rpm, max_rpm,
				_haptics_update_accum)
		_haptics_update_accum = 0.0


func _setup_motor_audio() -> void:
	var listener := get_node_or_null("AudioListener3D") as AudioListener3D
	if listener == null:
		listener = AudioListener3D.new()
		listener.name = "AudioListener3D"
		add_child(listener)
	if DisplayServer.get_name() != "headless":
		listener.make_current()

	if _motor_audio == null:
		_motor_audio = AudioStreamPlayer3D.new()
		_motor_audio.name = "MotorAudio3D"
		_motor_audio.bus = "Engine"
		_motor_audio.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		_motor_audio.unit_size = 14.0
		_motor_audio.max_distance = 350.0
		_motor_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_motor_audio.max_db = -2.0
		_motor_audio.attenuation_filter_cutoff_hz = 12000.0
		_motor_audio.attenuation_filter_db = -18.0
		_motor_audio.pitch_scale = _motor_audio_pitch
		_motor_audio.volume_db = _motor_audio_vol
		add_child(_motor_audio)

	if _propwash_audio == null:
		_propwash_audio = AudioStreamPlayer3D.new()
		_propwash_audio.name = "PropwashAudio3D"
		_propwash_audio.bus = "Wind"
		_propwash_audio.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		_propwash_audio.unit_size = 14.0
		_propwash_audio.max_distance = 350.0
		_propwash_audio.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		_propwash_audio.max_db = -4.5
		_propwash_audio.attenuation_filter_cutoff_hz = 12000.0
		_propwash_audio.attenuation_filter_db = -18.0
		_propwash_audio.volume_db = -80.0
		_propwash_audio.stream = CombatSfx.drone_propwash_stream()
		add_child(_propwash_audio)
	refresh_motor_audio()


func refresh_motor_audio() -> void:
	if _motor_audio == null:
		return
	var preset := int(Global.drone_preset)
	var p := DroneCatalog.preset(preset)
	var kind := int(p.get("audio_kind", 1 if mass >= 1.5 else 0))
	var propwash_on := Audio.is_propwash_audio_enabled() if Audio != null and Audio.has_method("is_propwash_audio_enabled") else true
	var stream := CombatSfx.drone_motor_stream(kind, propwash_on)
	if _motor_audio.stream != stream:
		_motor_audio.stream = stream
	# Reassert the current ramp state without jumping pitch or gain. A refresh
	# may change the sample or propwash preference, but it must not reset an
	# in-flight crossfade to its initial values.
	_motor_audio.pitch_scale = _motor_audio_pitch
	_motor_audio.volume_db = _motor_audio_vol
	if flight_controller != null and flight_controller.state_armed and not _motor_audio.playing:
		_motor_audio.play()


func _update_motor_audio(delta: float) -> void:
	if _motor_audio == null:
		return
	var step_k := 1.0 - exp(-delta / 0.055)
	var armed: bool = flight_controller != null and flight_controller.state_armed
	if not armed:
		_throttle_punch_env = 0.0
		_prev_audio_throttle = 0.0
		_update_propwash_audio(delta, armed)
		_motor_audio_pitch = lerpf(_motor_audio_pitch, 0.64, step_k)
		_motor_audio_vol = lerpf(_motor_audio_vol, -65.0, step_k)
		_motor_audio.pitch_scale = clampf(_motor_audio_pitch, 0.45, 2.75)
		_motor_audio.volume_db = clampf(_motor_audio_vol, -80.0, -2.5)
		if _motor_audio_vol <= -64.0 and _motor_audio.playing:
			_motor_audio.stop()
		return

	if not _motor_audio.playing:
		_motor_audio.volume_db = clampf(_motor_audio_vol, -80.0, -2.5)
		_motor_audio.play()

	var throttle: float = 0.0
	var stick_load: float = 0.0
	if flight_controller != null and not flight_controller.input.is_empty():
		throttle = clampf(float(flight_controller.input[0]), 0.0, 1.0)
		var r: float = absf(float(flight_controller.input[1])) if flight_controller.input.size() > 1 else 0.0
		var p: float = absf(float(flight_controller.input[2])) if flight_controller.input.size() > 2 else 0.0
		var y: float = absf(float(flight_controller.input[3])) if flight_controller.input.size() > 3 else 0.0
		stick_load = clampf((r + p + y) * 0.35, 0.0, 0.40)

	# Read live blade RPM & differential motor spread so fast flips and punch-outs breathe.
	var rpm_norm := throttle
	var rpm_spread := 0.0
	if not motors.is_empty():
		var rpm_sum := 0.0
		var rpm_min := 1.0e9
		var rpm_max := 0.0
		var ref_max := 1.0
		for m in motors:
			if m != null:
				var rv := absf(float(m.rpm))
				var rmax := maxf(float(m.MAX_RPM), 1.0)
				ref_max = maxf(ref_max, rmax)
				rpm_sum += rv
				rpm_min = minf(rpm_min, rv)
				rpm_max = maxf(rpm_max, rv)
		rpm_norm = clampf((rpm_sum / float(motors.size())) / ref_max, 0.0, 1.0)
		rpm_spread = clampf((rpm_max - rpm_min) / ref_max, 0.0, 0.45)

	var th_rise := maxf(throttle - _prev_audio_throttle, 0.0) / maxf(delta, 0.008)
	_throttle_punch_env = clampf(lerpf(_throttle_punch_env,
			clampf(th_rise * 0.08, 0.0, 0.35), 1.0 - exp(-delta / 0.035)), 0.0, 0.35)
	_throttle_punch_env = maxf(_throttle_punch_env - delta * 0.65, 0.0)
	_prev_audio_throttle = throttle
	_update_propwash_audio(delta, armed)

	var drive := clampf(lerpf(throttle, rpm_norm, 0.50), 0.0, 1.0)
	var target_pitch: float = lerpf(0.64, 2.34, pow(drive, 0.92)) \
			+ stick_load * 0.78 + rpm_spread * 0.24 + _throttle_punch_env * 0.40
	var target_vol: float = lerpf(-25.5, -5.5, pow(drive, 0.85)) \
			+ stick_load * 3.2 + rpm_spread * 2.8 + _throttle_punch_env * 2.4

	# Subtle acoustic roughness/loss when any propeller is chipped or shattered.
	var chipped_cnt := 0
	var broken_cnt := 0
	for ps in _prop_states:
		if ps == 1:
			chipped_cnt += 1
		elif ps >= 2:
			broken_cnt += 1
	if chipped_cnt > 0 or broken_cnt > 0:
		var rattle := sin(Time.get_ticks_msec() * 0.055) * 0.045 * float(chipped_cnt)
		target_pitch = maxf(0.45, target_pitch * (1.0 - float(broken_cnt) * 0.06) + rattle)
		target_vol -= float(broken_cnt) * 2.2

	var tau := 0.032 if target_pitch > _motor_audio_pitch else 0.072
	var k := 1.0 - exp(-maxf(delta, 0.001) / tau)
	_motor_audio_pitch = lerpf(_motor_audio_pitch, target_pitch, k)
	_motor_audio_vol = lerpf(_motor_audio_vol, target_vol, k)

	_motor_audio.pitch_scale = clampf(_motor_audio_pitch, 0.45, 2.75)
	_motor_audio.volume_db = clampf(_motor_audio_vol, -80.0, -2.5)


## Airflow layer: idle hiss to fast-flight roar and maneuver prop-wash.
## Kept separate from _motor_audio and routed through the Wind bus filter.
func _update_propwash_audio(delta: float, armed: bool) -> void:
	if _propwash_audio == null:
		return
	var step_k := 1.0 - exp(-delta / 0.055)
	var propwash_on := Audio.is_propwash_audio_enabled() if Audio != null and Audio.has_method("is_propwash_audio_enabled") else true
	if not armed or not propwash_on:
		_propwash_env = lerpf(_propwash_env, 0.0, step_k)
		_prev_audio_ang_vel = angular_velocity
		_propwash_audio.volume_db = lerpf(_propwash_audio.volume_db, -80.0, step_k)
		_propwash_audio.pitch_scale = lerpf(_propwash_audio.pitch_scale, 0.72, step_k)
		if _propwash_audio.volume_db <= -78.0 and _propwash_audio.playing:
			_propwash_audio.stop()
		if Audio != null and Audio.has_method("update_wind_bus_filter"):
			Audio.call("update_wind_bus_filter", 0.0, 0.0, delta)
		return
	if not _propwash_audio.playing:
		_propwash_audio.play()
	var airspeed := (linear_velocity - wind_velocity).length()
	var descent := maxf(-linear_velocity.y, 0.0)
	var throttle_load := clampf(_prev_audio_throttle, 0.0, 1.0)
	var descent_wake := clampf((descent - 2.2) / 9.0, 0.0, 1.0) * lerpf(0.45, 1.0, throttle_load)
	var ang_spd := angular_velocity.length()
	var ang_jerk := (angular_velocity - _prev_audio_ang_vel).length() / maxf(delta, 0.008)
	_prev_audio_ang_vel = angular_velocity
	var maneuver_load := clampf(maxf((ang_spd - 2.4) / 6.5, (ang_jerk - 8.0) / 28.0), 0.0, 1.0)
	var up_axis := global_transform.basis.y
	var slip := clampf((linear_velocity - up_axis * linear_velocity.dot(up_axis)).length() / 24.0, 0.0, 1.0)
	var target_env := clampf(descent_wake * 0.90 + maneuver_load * 0.78 + slip * 0.35, 0.0, 1.0)
	var env_tau := 0.04 if target_env > _propwash_env else 0.14
	_propwash_env = lerpf(_propwash_env, target_env, 1.0 - exp(-maxf(delta, 0.001) / env_tau))
	var speed_wash := clampf(airspeed / 26.0, 0.0, 1.0)
	var activity := clampf(maxf(speed_wash * 0.82, _propwash_env) + speed_wash * _propwash_env * 0.32, 0.0, 1.0)
	_propwash_flutter_phase += delta * (18.0 + _propwash_env * 22.0)
	var flutter := sin(_propwash_flutter_phase) * 0.065 * descent_wake
	var target_db := lerpf(-54.0, -7.5, activity)
	var target_pitch := lerpf(0.72, 1.68, speed_wash) \
			+ clampf(_propwash_env * 0.22 + ang_spd * 0.03, 0.0, 0.28) + flutter
	_propwash_audio.volume_db = lerpf(_propwash_audio.volume_db, target_db, step_k)
	_propwash_audio.pitch_scale = clampf(lerpf(_propwash_audio.pitch_scale,
			target_pitch, step_k), 0.68, 1.82)
	if Audio != null and Audio.has_method("update_wind_bus_filter"):
		Audio.call("update_wind_bus_filter", speed_wash, _propwash_env, delta)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if is_operator_launch_locked() or catapult_locked:
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_pending_impulse = Vector3.ZERO
		_pending_ang_impulse = Vector3.ZERO
		external_force = Vector3.ZERO
		_prev_lin_vel = Vector3.ZERO
		_was_airborne = false
		_landing_timer = 0.0
		_inverted_ground_timer = 0.0
		_crash_emitted = false
		current_total_thrust = 0.0
		if is_operator_launch_locked() and flight_controller != null:
			if flight_controller.state_armed:
				flight_controller.set_armed(false)
			flight_controller.input = [0.0, 0.0, 0.0, 0.0]
		return
	sleeping = false
	# 8 substeps at 120 Hz physics = 960 Hz flight-controller loop, inside the
	# 500-1000 Hz band used by Betaflight 4.4/4.5 on real FPV hardware.
	var steps := _fc_substeps
	if !flight_controller.state_armed:
		steps = 1
	var dt := state.step / (steps as float)
	
	var xform := state.transform.orthonormalized()
	var pos := xform.origin
	var basis := xform.basis
	var lin_vel := state.linear_velocity
	var ang_vel := state.angular_velocity
	if _pending_impulse.length_squared() > 0.0:
		lin_vel += _pending_impulse / maxf(mass, 0.35)
		_pending_impulse = Vector3.ZERO
	if _pending_ang_impulse.length_squared() > 0.0:
		ang_vel += basis * _pending_ang_impulse
		_pending_ang_impulse = Vector3.ZERO
	
	var throttle_cmd: float = 0.0
	if flight_controller != null and not flight_controller.input.is_empty():
		throttle_cmd = float(flight_controller.input[0])
	for pi in range(4):
		if _prop_hit_cd[pi] > 0.0:
			_prop_hit_cd[pi] = maxf(_prop_hit_cd[pi] - state.step, 0.0)
	var contact_count := state.get_contact_count()
	var on_ground := false
	var wall_contact := false
	var wall_normal_sum := Vector3.ZERO
	var prop_dmg_on := is_prop_damage_enabled()
	for ci in range(contact_count):
		var cn := state.get_contact_local_normal(ci)
		if cn.y >= 0.65:
			on_ground = true
		elif absf(cn.y) < 0.65:
			wall_contact = true
			wall_normal_sum += cn
		if prop_dmg_on and flight_controller != null and flight_controller.state_armed and (_was_airborne or basis.y.dot(Vector3.UP) < 0.35):
			var raw_cp := state.get_contact_local_position(ci)
			var local_cp := basis.inverse() * (raw_cp - pos)
			var local_cn := basis.inverse() * cn
			var contact_spd := maxf(absf(lin_vel.dot(cn)), absf(_prev_lin_vel.dot(cn)))
			if basis.y.dot(Vector3.UP) < 0.35 and throttle_cmd > 0.14:
				contact_spd = maxf(contact_spd, 8.8)
			if contact_spd > 2.2:
				_evaluate_prop_strike(local_cp, local_cn, contact_spd, pos, basis)
	# Landing assist: at low collective, look up to 5 m below the airframe and
	# cushion the final descent.  One centre probe gives the real altitude AGL;
	# the four corner rays only fire close to the ground (or while touching it),
	# so cruise flight pays for one ray instead of five every physics step.
	var landing_assist := false
	var support_dist := 999.0
	if flight_controller.state_armed and throttle_cmd < 0.25:
		var space: PhysicsDirectSpaceState3D = state.get_space_state()
		if space != null:
			var span := clampf(maxf(frame_dimensions.x, frame_dimensions.z),
					0.18, 1.2) + 0.35
			_landing_support_dist = 999.0
			_landing_assist = false
			_centre_ray_q.from = pos + Vector3.UP * 0.30
			_centre_ray_q.to = pos - Vector3.UP * 5.0
			var altitude_agl := 999.0
			if space.intersect_ray_into(_centre_ray_q, _ray_result):
				_apply_landing_hit_vec(_ray_result.position, _ray_result.normal, Vector3.ZERO, pos, basis)
				altitude_agl = maxf(pos.y + 0.30 - _ray_result.position.y, 0.0)
			if on_ground or altitude_agl < 2.2:
				_corner_offsets[0] = Vector3(span, 0.0, 0.0)
				_corner_offsets[1] = Vector3(-span, 0.0, 0.0)
				_corner_offsets[2] = Vector3(0.0, 0.0, span)
				_corner_offsets[3] = Vector3(0.0, 0.0, -span)
				for corner_off in _corner_offsets:
					_corner_ray_q.from = pos + corner_off + Vector3.UP * 0.30
					_corner_ray_q.to = pos + corner_off - Vector3.UP * 5.0
					if space.intersect_ray_into(_corner_ray_q, _ray_result):
						_apply_landing_hit_vec(_ray_result.position, _ray_result.normal, corner_off, pos, basis)
			support_dist = _landing_support_dist
			landing_assist = _landing_assist
			if landing_assist:
				lin_vel.y = maxf(lin_vel.y, -1.8)
				if support_dist < 1.6:
					lin_vel.x = move_toward(lin_vel.x, 0.0, 7.0 * state.step)
					lin_vel.z = move_toward(lin_vel.z, 0.0, 7.0 * state.step)
				ang_vel.x = move_toward(ang_vel.x, 0.0, 2.5 * state.step)
				ang_vel.z = move_toward(ang_vel.z, 0.0, 2.5 * state.step)
	if _env_autotest and flight_controller.state_armed \
			and _arm_diag_frames < 8:
		_arm_diag_frames += 1
		print("[Drone] diag frame=", _arm_diag_frames, " pos=", pos,
			" up=", basis.y, " contacts=", contact_count,
			" vel=", lin_vel, " ang=", ang_vel,
			" rpm=", [motors[0].get_rpm_target(), motors[1].get_rpm_target(),
				motors[2].get_rpm_target(), motors[3].get_rpm_target()])
	
	# P1-8 Crash Detection & Auto-disarm
	if flight_controller.state_armed:
		if not on_ground:
			_was_airborne = true
		if on_ground:
			var impact_speed := (lin_vel - _prev_lin_vel).length()
			if _env_kamikaze_test:
				print("[KAMTEST][Drone] contact contacts=", contact_count,
						" impact=", roundf(impact_speed * 10.0) / 10.0,
						" lin=", lin_vel, " prev=", _prev_lin_vel,
						" airborne=", _was_airborne)
			# Strike airframes listen to this to initiate the warhead before
			# the generic 14 m/s crash threshold.  The landing assist and the
			# frozen spawn never reach the required speed, so a grass graze or
			# a normal touchdown cannot self-detonate.
			if _was_airborne and impact_speed > 5.0:
				call_deferred("emit_signal", "hard_impact", impact_speed)
			if not landing_assist and (impact_speed > 14.0 or _prev_lin_vel.y < -12.0):
				if _env_autotest:
					print("[Drone] impact check: contacts=", contact_count,
						" lin=", lin_vel, " prev=", _prev_lin_vel,
						" speed=", impact_speed, " pos=", pos)
				call_deferred("_trigger_crash", "HARD_IMPACT")
			elif basis.y.dot(Vector3.UP) < -0.2:
				_inverted_ground_timer += state.step
				if _inverted_ground_timer > 0.6:
					call_deferred("_trigger_crash", "INVERTED_ON_GROUND")
			else:
				_inverted_ground_timer = 0.0
				var min_impact := 2.8 if landing_assist else 1.8
				if impact_speed > min_impact and visible and not freeze:
					Haptics.trigger_collision(impact_speed)
				# A gentle touchdown at idle becomes a stable parked state:
				# disarm, zero the airframe and freeze it so it cannot slide or
				# tip over on a roof, slope, container or vehicle.  Arming
				# unfreezes it again.
				if _was_airborne and throttle_cmd <= 0.04 \
						and lin_vel.length() < 2.4:
					_landing_timer += state.step
					if _landing_timer > 1.1:
						flight_controller.request_disarm()
						for motor in motors:
							if motor != null:
								motor.set_pwm(0.0)
						lin_vel = Vector3.ZERO
						ang_vel = Vector3.ZERO
						_landing_timer = 0.0
						_park_on_surface()
				else:
					_landing_timer = 0.0
		else:
			_inverted_ground_timer = 0.0
			_landing_timer = 0.0
	else:
		_was_airborne = false
		_landing_timer = 0.0
		if on_ground and not _crash_emitted:
			var soc_now := 1.0 - (battery_used_mah / maxf(battery_capacity_mah, 1.0))
			if soc_now <= 0.001:
				call_deferred("_trigger_crash", "BATTERY_EMPTY")
			elif basis.y.dot(Vector3.UP) < -0.2:
				_inverted_ground_timer += state.step
				if _inverted_ground_timer > 0.6:
					call_deferred("_trigger_crash", "INVERTED_ON_GROUND")
			else:
				_inverted_ground_timer = 0.0
	if wall_contact and wall_normal_sum.length_squared() > 0.0001:
		var wn := wall_normal_sum.normalized()
		var into := lin_vel.dot(wn)
		if flight_controller.state_armed and _was_airborne and into < -5.0:
			call_deferred("emit_signal", "hard_impact", absf(into))
		if flight_controller.state_armed and not landing_assist and into < -15.0 and _prev_lin_vel.length() > 15.0:
			call_deferred("_trigger_crash", "HARD_IMPACT")
		else:
			if into < 0.0:
				lin_vel -= wn * into * 1.15
			lin_vel += wn * 1.1
	
	var weight: float = mass * 9.81
	# On ground at idle throttle (<= 4%), eliminate idle lift so the drone rests completely stable on grass
	var idle_t: float = 0.0 if (on_ground and throttle_cmd <= 0.04) else (weight * 0.06)
	var max_t: float = weight * target_max_twr * (battery_sag_factor * battery_sag_factor)
	
	var demanded_thrust := 0.0
	if not flight_controller.state_armed:
		demanded_thrust = 0.0
	elif throttle_cmd <= 0.45:
		demanded_thrust = lerpf(idle_t, weight, clampf(throttle_cmd / 0.45, 0.0, 1.0))
	else:
		demanded_thrust = lerpf(weight, max_t, clampf((throttle_cmd - 0.45) / 0.55, 0.0, 1.0))
	
	current_total_thrust = demanded_thrust
	var arm_len: float = frame_dimensions.x * 0.5
	# Blade Element Theory already predicts forward-flight thrust loss; this
	# explicit high-speed term accounts for the extra tip compressibility and
	# fuselage blanking at 130+ km/h.
	var airspeed := (lin_vel - wind_velocity).length()
	var bet_high_speed_loss := 1.0
	if is_jet:
		bet_high_speed_loss = 1.0
	elif is_fixed_wing:
		bet_high_speed_loss = 1.0 - clampf(pow(airspeed / 65.0, 2.0) * 0.12, 0.0, 0.15)
	else:
		bet_high_speed_loss = 1.0 - clampf(pow(airspeed / 45.0, 2.0) * 0.22, 0.0, 0.30)
	# The throttle curve must be normalised against the propellers' real static
	# thrust, not the design "twr" figure, or the hover stick produces 2 g.
	var curve_twr: float = physical_max_twr if physical_max_twr > 0.01 else target_max_twr
	
	flight_controller.on_ground = on_ground
	for i in range(steps):
		if i == 0:
			update_voltage_sag(state.step)
		flight_controller.configure_throttle_curve(sim_thrust_mode,
				curve_twr * battery_sag_factor * battery_sag_factor)
		flight_controller.integrate_loop(dt, pos, basis, lin_vel, ang_vel)
		
		_step_force = Vector3.ZERO
		_step_torque = Vector3.ZERO
		
		# Ground anti-windup & rest stability: when touched down with zero/idle throttle,
		# disarmed, or inverted, suppress all Air Mode motor torques and heavy-damp
		# velocities so the drone rests completely flat without hopping or jittering.
		var ground_torque_scale: float = 1.0
		var resting_on_ground: bool = on_ground and (throttle_cmd <= 0.08 or not flight_controller.state_armed or basis.y.dot(Vector3.UP) < 0.25)
		if resting_on_ground:
			ground_torque_scale = 0.0
			ang_vel = ang_vel.move_toward(Vector3.ZERO, 35.0 * dt)
			lin_vel.x = move_toward(lin_vel.x, 0.0, 25.0 * dt)
			lin_vel.z = move_toward(lin_vel.z, 0.0, 25.0 * dt)
			if lin_vel.y < 0.0:
				lin_vel.y = 0.0
			if lin_vel.length() < 0.15 and ang_vel.length() < 0.15:
				lin_vel = Vector3.ZERO
				ang_vel = Vector3.ZERO
		elif on_ground and flight_controller.flight_mode == FlightController.FlightMode.LEVEL and throttle_cmd < 0.28:
			# In ANGLE mode, prevent right-stick ground deflections at sub-hover
			# throttle from digging a skid into the terrain and flipping over.
			ground_torque_scale = clampf((throttle_cmd - 0.08) / 0.20, 0.0, 1.0)
			ang_vel.x = move_toward(ang_vel.x, 0.0, 12.0 * dt * (1.0 - ground_torque_scale))
			ang_vel.z = move_toward(ang_vel.z, 0.0, 12.0 * dt * (1.0 - ground_torque_scale))
		
		if sim_thrust_mode:
			# P1-1 Realistic motor RPM & propeller aerodynamics
			for mi in range(motors.size()):
				var motor = motors[mi]
				var p_eff := _prop_efficiency(mi)
				motor.update_thrust(dt)
				var prop = motor.propeller
				if prop != null:
					prop.set_velocity((lin_vel - wind_velocity) * basis)
					prop.update_forces()
					var m_thrust: float = maxf(prop.forces[0].y, 0.0) \
							* battery_sag_factor * battery_sag_factor * _battery_cutoff * p_eff
					m_thrust *= bet_high_speed_loss
					if on_ground and throttle_cmd <= 0.05:
						m_thrust = 0.0
					if _prop_states[mi] == 1 and m_thrust > 0.05:
						_prop_vib_phase += dt * 115.0
						m_thrust *= (1.0 + sin(_prop_vib_phase + float(mi)) * 0.14)
					var m_force: Vector3 = basis.y * m_thrust
					_step_force += m_force
					
					var r_motor: Vector3 = basis * (motor.transform.origin - center_of_mass)
					_step_torque += r_motor.cross(m_force) * ground_torque_scale
					
					_step_force += basis * prop.forces[1] * p_eff
					_step_torque += basis * prop.forces[3] * 0.5 * p_eff
					_step_torque += basis * prop.forces[4] * 0.5 * p_eff
				
				_step_torque += motor.get_torque() * _yaw_torque_scale * basis.y * battery_sag_factor * ground_torque_scale * ground_torque_scale * p_eff
		else:
			# 1. Primary collective lift applied cleanly through center of mass along body normal
			var eff0 := _prop_efficiency(0)
			var eff1 := _prop_efficiency(1)
			var eff2 := _prop_efficiency(2)
			var eff3 := _prop_efficiency(3)
			var avg_eff := (eff0 + eff1 + eff2 + eff3) * 0.25
			_step_force += basis.y * demanded_thrust * avg_eff
			var roll_imbal := ((eff0 + eff3) - (eff1 + eff2)) * 0.5
			var pitch_imbal := ((eff0 + eff1) - (eff2 + eff3)) * 0.5
			var yaw_imbal := ((eff0 + eff2) - (eff1 + eff3)) * 0.5
			if absf(roll_imbal) > 0.01 or absf(pitch_imbal) > 0.01:
				var imbal_cap := demanded_thrust * arm_len * 0.72 * ground_torque_scale
				_step_torque += basis.z * (-roll_imbal * imbal_cap)
				_step_torque += basis.x * (pitch_imbal * imbal_cap)
				_step_torque += basis.y * (yaw_imbal * demanded_thrust * arm_len * 0.18 * ground_torque_scale)
			
			# 2. Update motor RPM and collect motor reaction torques + blade drag
			for mi in range(motors.size()):
				var motor = motors[mi]
				var p_eff := _prop_efficiency(mi)
				motor.update_thrust(dt)
				var prop = motor.propeller
				if prop != null:
					prop.set_velocity((lin_vel - wind_velocity) * basis)
					prop.update_forces()
					var prop_drag: Vector3 = basis * prop.forces[1] * p_eff
					_step_force += prop_drag
				_step_torque += motor.get_torque() * basis.y * battery_sag_factor * ground_torque_scale * p_eff
			
			# 3. Control torques from flight controller PID mixer around CoG (Air Mode)
			var pitch_roll_thrust_cap: float = max_t * 0.40 * battery_sag_factor * ground_torque_scale
			
			# Pitch: differential between front (0, 1) and rear (2, 3)
			var front_pwr: float = (float(motors[0].rpm_target) * eff0 + float(motors[1].rpm_target) * eff1) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var rear_pwr: float = (float(motors[2].rpm_target) * eff2 + float(motors[3].rpm_target) * eff3) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var diff_pitch: float = front_pwr - rear_pwr
			_step_torque += basis.x * (diff_pitch * pitch_roll_thrust_cap * arm_len)
			
			# Roll: differential between left (0, 3) and right (1, 2)
			var left_pwr: float = (float(motors[0].rpm_target) * eff0 + float(motors[3].rpm_target) * eff3) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var right_pwr: float = (float(motors[1].rpm_target) * eff1 + float(motors[2].rpm_target) * eff2) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var diff_roll: float = left_pwr - right_pwr
			_step_torque += basis.z * (-diff_roll * pitch_roll_thrust_cap * arm_len)
			
			# Yaw: differential between CW (0, 2) and CCW (1, 3) motors
			var cw_pwr: float = (float(motors[0].rpm_target) * eff0 + float(motors[2].rpm_target) * eff2) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var ccw_pwr: float = (float(motors[1].rpm_target) * eff1 + float(motors[3].rpm_target) * eff3) * 0.5 / maxf(float(motors[0].MAX_RPM), 1.0)
			var diff_yaw: float = cw_pwr - ccw_pwr
			_step_torque += basis.y * (diff_yaw * max_t * 0.10 * arm_len * battery_sag_factor * ground_torque_scale)
		
		# 4. Aerodynamic quadratic drag and forward tilted body lift
		_compute_drag(lin_vel, ang_vel, basis)
		_step_force += _drag_force
		_step_force += external_force
		_step_torque += _drag_torque

		# 4b. Fixed-wing / VTOL aerodynamic wing lift, weathervane stability and jet cruise
		if (is_fixed_wing or is_vtol_frame) and not on_ground:
			var local_v := basis.inverse() * (lin_vel - wind_velocity)
			var fwd_speed := maxf(-local_v.z, 0.0)
			var onset := 4.0 if is_fixed_wing else 9.0
			if fwd_speed > onset and basis.y.dot(Vector3.UP) > 0.15:
				var span_ref := 14.0 if is_fixed_wing else 18.0
				var wing_factor := clampf((fwd_speed - onset) / span_ref, 0.0, 1.0)
				var max_lift_frac := 0.80 if is_fixed_wing else 0.32
				# Counter gravity-aligned vertical loss when pitched into forward cruise.
				var lift_dir := (basis.y * 0.4 + Vector3.UP * 0.6).normalized()
				_step_force += lift_dir * (weight * max_lift_frac * wing_factor * _battery_cutoff)
				# Weathervane sideslip damping keeps turns coordinated instead of skidding sideways.
				_step_force += basis * Vector3(-local_v.x * fwd_speed * mass * (0.06 if is_fixed_wing else 0.025), 0.0, 0.0)
			if is_jet and flight_controller.state_armed and throttle_cmd > 0.20:
				var jet_push := weight * 1.15 * clampf((throttle_cmd - 0.20) / 0.80, 0.0, 1.0) * battery_sag_factor * _battery_cutoff
				_step_force += (-basis.z) * jet_push
			elif is_fixed_wing and is_pusher and flight_controller.state_armed and throttle_cmd > 0.25:
				var nose_dip := clampf((-(-basis.z).y - 0.03) / 0.25, 0.0, 1.0)
				var cruise_blend := maxf(nose_dip, clampf((fwd_speed - 2.0) / 8.0, 0.0, 1.0))
				if cruise_blend > 0.01:
					var pusher_push := weight * 0.52 * clampf((throttle_cmd - 0.25) / 0.75, 0.0, 1.0) * cruise_blend * battery_sag_factor * _battery_cutoff
					_step_force += (-basis.z) * pusher_push
			if _catapult_boost_timer > 0.0 and flight_controller.state_armed:
				_catapult_boost_timer = maxf(_catapult_boost_timer - dt, 0.0)
				var boost_k := clampf(_catapult_boost_timer / maxf(_catapult_boost_duration, 0.25), 0.0, 1.0)
				# Cap forward sustain so catapult keeps a calm, controllable climb (~45-65 km/h)
				var speed_cap := 17.5 if is_jet else 14.5
				var fwd_sustain_k := clampf((speed_cap - fwd_speed) / 4.5, 0.0, 1.0)
				_step_force += (-basis.z) * (_catapult_boost_thrust * boost_k * fwd_sustain_k * _battery_cutoff)
				# Keep gentle lift assist so slow catapult launch climbs steadily without stalling
				_step_force += Vector3.UP * (weight * 0.44 * boost_k * _battery_cutoff)
		
		# 5. Propwash: descending into the drone's own wake or chopping the
		# throttle at speed.  The pilot has to damp the resulting wobble.
		_propwash_phase += dt
		var local_vel_pw: Vector3 = basis.inverse() * (lin_vel - wind_velocity)
		var descent := clampf((-local_vel_pw.y - 1.0) / 7.0, 0.0, 1.0)
		# Only a real chop towards idle counts. The old formula treated any
		# throttle reduction (even 100% -> hover) as full propwash and could
		# throw a 0.6 kg quad into a 2 rad/s tumble.
		var brake := clampf((_prev_throttle_cmd - throttle_cmd) * 4.0, 0.0, 1.0) \
				* clampf(airspeed / 10.0, 0.0, 1.0) \
				* clampf(1.0 - throttle_cmd / 0.5, 0.0, 1.0) \
				* clampf((5.0 - local_vel_pw.y) / 5.0, 0.0, 1.0)
		var propwash := maxf(descent * clampf(throttle_cmd / 0.25, 0.0, 1.0), brake)
		if propwash > 0.001:
			var osc := Vector3(
				sin(_propwash_phase * 53.0),
				sin(_propwash_phase * 37.0 + 1.7),
				sin(_propwash_phase * 61.0 + 0.4))
			_step_torque += basis * osc * propwash * propwash_gain * mass * 0.12
			_step_force += basis.y * sin(_propwash_phase * 43.0) * propwash * propwash_gain * weight * 0.04
		# Rapid descent: crisp, damped micro-oscillation scaled by sink rate,
		# mass and propwash gain; angular damping keeps it from tumbling the quad.
		if -local_vel_pw.y > 2.2:
			var sink := clampf((-local_vel_pw.y - 2.2) / 6.0, 0.0, 1.0)
			var wash_env := sink * (1.0 - 0.45 * sink) * clampf(throttle_cmd / 0.2, 0.0, 1.0)
			var wash_scale := clampf(mass / 0.65, 0.5, 2.5) * propwash_gain
			var micro := Vector3(
				sin(_propwash_phase * 71.0),
				0.35 * sin(_propwash_phase * 47.0 + 0.9),
				sin(_propwash_phase * 83.0 + 2.1))
			var ang_local: Vector3 = basis.inverse() * ang_vel
			_step_torque += basis * (micro * wash_env * wash_scale * 0.035 \
					- ang_local * wash_env * 0.004) * mass

		# 5b. Aerodynamics 2.0 — Vortex Ring State (VRS): descending rapidly
		# straight through own downwash with low horizontal airspeed causes
		# unsteady thrust loss and roll/pitch buffet; pitching horizontally exits it.
		var vrs_target := 0.0
		if not is_fixed_wing and not is_jet and not on_ground and flight_controller.state_armed:
			var rel_air := lin_vel - wind_velocity
			var sink_rate := -rel_air.y
			var horiz_air := Vector2(rel_air.x, rel_air.z).length()
			if sink_rate > 3.6 and horiz_air < 3.8 and throttle_cmd > 0.14:
				var sink_k := clampf((sink_rate - 3.6) / 5.5, 0.0, 1.0)
				var horiz_escape := clampf(1.0 - (horiz_air / 3.8), 0.0, 1.0)
				vrs_target = sink_k * horiz_escape * clampf(throttle_cmd / 0.35, 0.0, 1.0)
		vrs_intensity = lerpf(vrs_intensity, vrs_target, clampf(dt * 8.0, 0.0, 1.0))
		if vrs_intensity > 0.02:
			_vrs_phase += dt
			var vrs_lift_loss := vrs_intensity * 0.22 * weight * clampf(throttle_cmd, 0.15, 1.0)
			_step_force -= basis.y * vrs_lift_loss
			var vrs_buffet := Vector3(
				sin(_vrs_phase * 29.0) + 0.45 * cos(_vrs_phase * 47.0),
				0.28 * sin(_vrs_phase * 19.0 + 1.1),
				cos(_vrs_phase * 33.0) + 0.45 * sin(_vrs_phase * 53.0))
			_step_torque += basis * (vrs_buffet * vrs_intensity * propwash_gain * mass * 0.14)
		
		# Integrate forces and velocities
		var a := _step_force * state.inverse_mass + Vector3(0, -9.81, 0)
		lin_vel += a * dt
		pos += lin_vel * dt
		
		# Angular acceleration through principal axes of inertia
		var local_torque: Vector3 = basis.inverse() * _step_torque
		var local_ang_a: Vector3 = local_torque * state.inverse_inertia
		var ang_a: Vector3 = basis * local_ang_a
		ang_vel += ang_a * dt
		var delta_ang_vel := ang_vel * dt
		var d_len := delta_ang_vel.length()
		if d_len > 0.00001:
			basis = basis.rotated(delta_ang_vel / d_len, d_len).orthonormalized()
		
		xform = Transform3D(basis, pos)
	
	# Heavy-lift speed envelope.  This is a soft physical limiter rather than a
	# teleport: excess horizontal velocity is bled off by the airframe drag and
	# capped just above the documented cruise speed.
	if speed_limit_ms > 0.0:
		var hv := Vector3(lin_vel.x, 0.0, lin_vel.z)
		if hv.length() > speed_limit_ms:
			hv = hv.normalized() * speed_limit_ms
			lin_vel.x = hv.x
			lin_vel.z = hv.z
	# P1-2 Synchronize state.transform with custom integrator
	var resting_on_ground: bool = on_ground and (throttle_cmd <= 0.08 or not flight_controller.state_armed or basis.y.dot(Vector3.UP) < 0.25)
	var start_pos := state.transform.origin
	var body_space := state.get_space_state()
	var bottom_ext := _body_bottom_extent()
	var body_r := _body_radius()
	if not resting_on_ground:
		# Sweep a sphere sized to the airframe so a fast frame cannot tunnel
		# skids, arms, or belly payload into a wall or straight into the ground.
		var motion := pos - start_pos
		if motion.length_squared() > 1e-8 and body_space != null:
			_sweep_sphere.radius = clampf(minf(body_r * 0.85, bottom_ext * 0.95), 0.11, 0.35)
			_sweep_query.transform = Transform3D(Basis.IDENTITY, start_pos)
			_sweep_query.motion = motion
			var hit_frac := body_space.cast_motion(_sweep_query)
			if hit_frac.size() >= 2 and float(hit_frac[0]) < 1.0:
				_sweep_query.transform = Transform3D(Basis.IDENTITY, start_pos + motion * float(hit_frac[1]))
				var rest := body_space.get_rest_info(_sweep_query)
				var fallback_n := -motion.normalized() if motion.length_squared() > 1e-8 else Vector3.UP
				var normal: Vector3 = rest.get("normal", fallback_n)
				if normal.length_squared() < 1e-6:
					normal = fallback_n
				normal = normal.normalized()
				var skip_upward_snag := float(hit_frac[0]) <= 0.0 and motion.y > 0.0 \
						and (normal.y > 0.35 or (on_ground and normal.y < -0.35))
				# Treat contact as blocking only when swept forward (>0) or moving into the surface;
				# touching a pad beneath while lifting off upward must never glue the airframe.
				if not skip_upward_snag and (float(hit_frac[0]) > 0.0 or motion.dot(normal) < 0.0):
					pos = start_pos + motion * maxf(float(hit_frac[0]) - 0.015, 0.0)
					var vn := lin_vel.dot(normal)
					if vn < 0.0:
						var pre_spd := lin_vel.length()
						lin_vel -= normal * vn * 1.15
						if flight_controller != null and flight_controller.state_armed \
								and _was_airborne and absf(vn) > 5.0:
							call_deferred("emit_signal", "hard_impact", absf(vn))
						if prop_dmg_on and flight_controller != null and flight_controller.state_armed:
							var sw_p: Vector3 = rest.get("position", pos + normal * -0.18)
							_evaluate_prop_strike(basis.inverse() * (sw_p - pos), basis.inverse() * normal,
									maxf(absf(vn), pre_spd * 0.65), pos, basis)
						if flight_controller != null and flight_controller.state_armed \
								and not landing_assist and absf(vn) > 15.0 and pre_spd > 15.0:
							call_deferred("_trigger_crash", "HARD_IMPACT")
					if not (on_ground and motion.y >= 0.0 and normal.y < 0.0):
						pos += normal * 0.02
		# Thin decks/walls can slip between sphere-sweep samples at dive speed:
		# a ray along the final motion (+0.10 m margin) is a second line of defence.
		var travel := pos - start_pos
		var travel_len := travel.length()
		if travel_len > 0.14 and body_space != null:
			var tdir := travel / travel_len
			_sweep_ray_q.from = start_pos
			_sweep_ray_q.to = start_pos + tdir * (travel_len + 0.10)
			if body_space.intersect_ray_into(_sweep_ray_q, _ray_result):
				var rn: Vector3 = _ray_result.normal
				var rpos: Vector3 = _ray_result.position
				var rdist := start_pos.distance_to(rpos)
				var skip_ray := tdir.dot(rn) >= 0.0 \
						or (motion.y > 0.0 and on_ground and rn.y < -0.35)
				if not skip_ray:
					var clearance := lerpf(body_r * 0.82, bottom_ext, absf(rn.y))
					var safe_len := maxf(rdist - maxf(_sweep_sphere.radius, clearance) - 0.015, 0.0)
					if safe_len < travel_len:
						pos = start_pos + tdir * safe_len
					var rvn := lin_vel.dot(rn)
					if rvn < 0.0:
						lin_vel -= rn * rvn * 1.15
						if flight_controller != null and flight_controller.state_armed \
								and _was_airborne and absf(rvn) > 5.0:
							call_deferred("emit_signal", "hard_impact", absf(rvn))
						if prop_dmg_on and flight_controller != null and flight_controller.state_armed:
							_evaluate_prop_strike(basis.inverse() * (rpos - pos), basis.inverse() * rn,
									absf(rvn), pos, basis)
	else:
		basis = state.transform.basis.orthonormalized()
		pos = state.transform.origin
	# A short downward ray also catches shallow surfaces the sphere sweep
	# may only graze, so the airframe never settles inside the collider.
	if body_space != null:
		_ground_ray_q.from = start_pos + Vector3.UP * 0.25
		_ground_ray_q.to = pos - Vector3.UP * (bottom_ext + 0.06)
		if body_space.intersect_ray_into(_ground_ray_q, _ray_result):
			var gnorm: Vector3 = _ray_result.normal
			var hy: float = _ray_result.position.y
			if gnorm.y > 0.45 and hy <= start_pos.y + 0.05:
				pos.y = maxf(pos.y, hy + bottom_ext + 0.015)
				lin_vel.y = maxf(lin_vel.y, 0.0)
				if resting_on_ground:
					lin_vel.x = move_toward(lin_vel.x, 0.0, 12.0 * state.step)
					lin_vel.z = move_toward(lin_vel.z, 0.0, 12.0 * state.step)
					ang_vel = ang_vel.move_toward(Vector3.ZERO, 12.0 * state.step)
	state.linear_velocity = lin_vel
	state.angular_velocity = ang_vel
	state.transform = Transform3D(basis.orthonormalized(), pos)
	drone_transform = state.transform
	drone_pos = state.transform.origin
	drone_basis = state.transform.basis
	var broken_props := 0
	for st in _prop_states:
		if st >= 2:
			broken_props += 1
	if prop_dmg_on and broken_props >= 2 and flight_controller != null and flight_controller.state_armed and not is_fixed_wing:
		_prop_fail_timer += state.step
		if _prop_fail_timer >= 1.35:
			call_deferred("_trigger_crash", "PROP_FAILURE")
	else:
		_prop_fail_timer = 0.0
	_prev_lin_vel = lin_vel
	_prev_throttle_cmd = throttle_cmd
	external_force = Vector3.ZERO


## Half-height of the live body collider (the catalog resizes it per preset).
func _body_half_height() -> float:
	var col := get_node_or_null("BodyCol") as CollisionShape3D
	if col != null:
		if col.shape is CylinderShape3D:
			return (col.shape as CylinderShape3D).height * 0.5
		if col.shape is BoxShape3D:
			return (col.shape as BoxShape3D).size.y * 0.5
	return 0.15


func _body_bottom_extent() -> float:
	var col := get_node_or_null("BodyCol") as CollisionShape3D
	return clampf(_body_half_height() - (col.position.y if col != null else 0.0), 0.10, 0.85)


func _body_radius() -> float:
	var col := get_node_or_null("BodyCol") as CollisionShape3D
	if col != null:
		if col.shape is CylinderShape3D:
			return clampf((col.shape as CylinderShape3D).radius, 0.16, 0.85)
		if col.shape is BoxShape3D:
			var sz := (col.shape as BoxShape3D).size
			return clampf(maxf(sz.x, sz.z) * 0.5, 0.16, 0.85)
	return 0.18


## Fold one landing-assist ground hit into the reusable accumulators.  The old
## code built an Array of per-hit Dictionaries on every physics tick just to
## walk the centre hit plus (at most) four corner hits.
func _apply_landing_hit(hit_data: Dictionary, entry_off: Vector3, pos: Vector3, basis: Basis) -> void:
	_apply_landing_hit_vec(hit_data["position"], hit_data["normal"], entry_off, pos, basis)


func _apply_landing_hit_vec(n: Vector3, normal: Vector3, entry_off: Vector3, pos: Vector3, basis: Basis) -> void:
	# Only flat-ish landing surfaces (>= 0.72, ~44 deg max slope) engage landing assist;
	# walls and tree trunks must never attract or slow the drone.
	if normal.y < 0.72:
		return
	var dist := n.distance_to(pos + entry_off)
	if dist < _landing_support_dist:
		_landing_support_dist = dist
	if basis.y.dot(Vector3.UP) > 0.20:
		_landing_assist = true


## Keep the FPV lens outside nearby walls and clear of the ground.  The
## authored local offset lives in a meta value so a clamped position never
## becomes the new "desired" one (which would make the lens creep over time).
func _update_fpv_camera_anticlip() -> void:
	if not is_inside_tree():
		return
	var world := get_world_3d()
	if world == null:
		return
	var cam := get_node_or_null("FPVCamera") as Camera3D
	if cam == null or not cam.current or bool(cam.get_meta("bomb_view_active", false)):
		return
	var space := world.direct_space_state
	if space == null:
		return
	if not cam.has_meta("desired_local_pos"):
		cam.set_meta("desired_local_pos", cam.position)
	var desired_local := cam.get_meta("desired_local_pos", cam.position) as Vector3
	var anchor := global_position
	var desired_world := to_global(desired_local)
	var offset := desired_world - anchor
	var cam_world := desired_world
	var upright := global_transform.basis.y.y > 0.35

	# Keep the camera locked to its authored UFDS rig on the airframe when
	# upright; only pull back inside solid geometry using a compact sphere
	# radius so ground takeoffs and walls never rip the lens upward out of frame.
	_anticlip_sphere.radius = maxf(cam.near + 0.022, 0.042)
	_anticlip_query.transform = Transform3D(Basis.IDENTITY, anchor)
	_anticlip_query.motion = offset
	var hit := space.cast_motion(_anticlip_query)
	var swept_hit := hit.size() >= 2 and float(hit[0]) < 1.0
	if swept_hit:
		cam_world = anchor + offset * maxf(float(hit[0]) - 0.02, 0.0)

	var cam_basis := cam.global_transform.basis
	_floor_ray_q.from = anchor + Vector3.UP * 0.45
	_floor_ray_q.to = anchor - Vector3.UP * 1.4
	if space.intersect_ray_into(_floor_ray_q, _ray_result):
		var hy: float = _ray_result.position.y
		cam_world.y = maxf(cam_world.y, hy + 0.085)

	# Tight rest check prevents the lens embedding inside a solid wall/terrain collider.
	_anticlip_rest_sphere.radius = maxf(cam.near + 0.025, 0.048)
	_anticlip_rest_query.transform = Transform3D(Basis.IDENTITY, cam_world)
	var rest := space.get_rest_info(_anticlip_rest_query)
	if not rest.is_empty():
		var rn: Vector3 = rest.get("normal", Vector3.ZERO)
		var rp: Vector3 = rest.get("point", cam_world)
		if rn.length_squared() > 0.0001:
			var depth := _anticlip_rest_sphere.radius - (cam_world - rp).dot(rn)
			cam_world += rn * clampf(depth, 0.0, 0.25)

	cam.global_position = cam_world
	_anticlip_prev_world = cam_world
	_anticlip_prev_desired = desired_local
	_anticlip_prev_basis = cam_basis
	_anticlip_has_prev = true


func update_hud_data(delta: float) -> void:
	if flight_controller == null or hud == null:
		return
	var mot: Array = flight_controller.motors
	var input: Array = flight_controller.input
	if mot.size() < 4 or input.size() < 4:
		return
	var angles: Vector3 = flight_controller.angles
	var velocity: Vector3 = flight_controller.lin_vel
	var position: Vector3 = flight_controller.pos
	var left_stick := Vector2(input[1], -2 * (input[0] - 0.5))
	var right_stick := Vector2(input[2], -input[3])
	var rpm := [mot[0].rpm, mot[1].rpm, mot[2].rpm, mot[3].rpm]
	hud.update_data(delta, position, angles, velocity, left_stick, right_stick, rpm)
	if hud.has_method("update_realtime_sticks"):
		hud.update_realtime_sticks(left_stick, right_stick)


func reset() -> void:
	_on_reset()


## Zero the motion history used by crash detection. Call after teleporting a
## frozen drone so the first physics frame cannot see the pre-teleport velocity
## as a hard impact.
func reset_motion_history() -> void:
	_prev_lin_vel = Vector3.ZERO
	_inverted_ground_timer = 0.0
	_arm_diag_frames = 0
	_crash_emitted = false


func _on_reset() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var respawn_point: Node3D = null
	if tree.current_scene != null:
		respawn_point = tree.current_scene.get_node_or_null("Respawn") as Node3D
	var parent_node := get_parent()
	if respawn_point == null and parent_node != null:
		respawn_point = parent_node.get_node_or_null("Respawn") as Node3D
	var respawn_transform := global_transform
	if respawn_point != null and is_instance_valid(respawn_point):
		respawn_transform = respawn_point.global_transform.translated(Vector3(0, 0.1, 0))
	
	if Global.game_mode == Global.GameMode.RACE and Global.active_track:
		var launch_area: LaunchArea = Global.active_track.get_random_launch_area()
		if launch_area != null and is_instance_valid(launch_area) and not motors.is_empty():
			var launch_transform: Transform3D = launch_area.global_transform
			var offset: float = -motors[0].transform.origin.z + 0.02
			respawn_transform = launch_transform.translated(Vector3(0, 0.1, offset))
	
	await tree.physics_frame
	if not is_inside_tree():
		return
	_parked = false
	# Keep frozen after reset in BigLevel (which unfreezes in _on_drone_armed),
	# while stand-alone Level scenes without _on_drone_armed resume directly.
	freeze = (parent_node != null and is_instance_valid(parent_node) \
			and parent_node.has_method("_on_drone_armed"))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = respawn_transform
	reset_motion_history()
	flight_controller.reset()
	battery_used_mah = 0.0
	battery_cell_voltage = battery_cell_voltage_rest
	battery_voltage = battery_cell_voltage_rest * float(battery_cells)
	battery_sag_factor = 1.0
	_battery_cutoff = 1.0
	battery_current_draw = 0.0
	sustained_sag_accum = 0.0
	low_voltage_warn = false
	repair_propellers()
	
	emit_signal("respawned")


## Compute drag into reusable scratch vectors: the flight loop runs this eight
## times per physics tick, so the hot path must not allocate an Array.
func _compute_drag(lin_vel: Vector3, ang_vel: Vector3, orientation: Basis) -> void:
	var rho := 1.225 # Air density kg/m^3
	var airspeed: Vector3 = lin_vel - wind_velocity
	var local_vel: Vector3 = orientation.inverse() * airspeed
	var local_ang: Vector3 = orientation.inverse() * ang_vel
	
	# Quadratic aerodynamic drag along each body axis: F = 0.5 * rho * Cd * A * v * |v|
	var drag_force_local := Vector3(
		-0.5 * rho * cd.x * projected_area.x * local_vel.x * absf(local_vel.x),
		-0.5 * rho * cd.y * projected_area.y * local_vel.y * absf(local_vel.y),
		-0.5 * rho * cd.z * projected_area.z * local_vel.z * absf(local_vel.z)
	)

	# Payload parasitic drag: a PG-7V / VOG hangs under the belly and acts as
	# an aerodynamic sail, especially in forward flight.
	if has_payload and payload_mass > 0.001:
		var pay_x: float = 0.006 + payload_mass * 0.002
		var pay_y: float = 0.008 + payload_mass * 0.004
		var pay_z: float = 0.012 + payload_mass * 0.006
		drag_force_local.x += -0.5 * rho * 1.05 * pay_x * local_vel.x * absf(local_vel.x)
		drag_force_local.y += -0.5 * rho * 1.10 * pay_y * local_vel.y * absf(local_vel.y)
		drag_force_local.z += -0.5 * rho * 1.25 * pay_z * local_vel.z * absf(local_vel.z)
	
	if weapon_mass > 0.001:
		var wpn_x: float = 0.004 + weapon_mass * 0.002
		var wpn_y: float = 0.005 + weapon_mass * 0.003
		var wpn_z: float = 0.010 + weapon_mass * 0.005
		drag_force_local.x += -0.5 * rho * 1.05 * wpn_x * local_vel.x * absf(local_vel.x)
		drag_force_local.y += -0.5 * rho * 1.10 * wpn_y * local_vel.y * absf(local_vel.y)
		drag_force_local.z += -0.5 * rho * 1.20 * wpn_z * local_vel.z * absf(local_vel.z)

	# Body aerodynamic lift from forward flight with pitch tilt
	# When tilted nose down (-Z is forward), forward motion creates positive Y lift on bottom plate
	if local_vel.z < -1.0: # Moving forward (negative Z is forward in Godot)
		var angle_of_attack: float = atan2(-local_vel.y, -local_vel.z)
		var lift_coeff: float = clampf(sin(2.0 * angle_of_attack) * 1.1, -1.0, 1.0)
		var dynamic_pressure: float = 0.5 * rho * (local_vel.y * local_vel.y + local_vel.z * local_vel.z)
		var body_lift: float = dynamic_pressure * projected_area.y * lift_coeff
		drag_force_local.y += body_lift
	
	# Angular aerodynamic damping (resists fast spinning)
	var drag_torque_local := Vector3(
		-0.5 * rho * cd.x * projected_area.x * 0.08 * local_ang.x * absf(local_ang.x) - 0.005 * local_ang.x,
		-0.5 * rho * cd.y * projected_area.y * 0.08 * local_ang.y * absf(local_ang.y) - 0.005 * local_ang.y,
		-0.5 * rho * cd.z * projected_area.z * 0.08 * local_ang.z * absf(local_ang.z) - 0.005 * local_ang.z
	)
	
	_drag_force = orientation * drag_force_local
	_drag_torque = orientation * drag_torque_local


func get_drag(lin_vel: Vector3, ang_vel: Vector3, orientation: Basis) -> Array:
	_compute_drag(lin_vel, ang_vel, orientation)
	# External callers (including tests holding several results at once) still
	# get their own array; only the internal physics loop uses the scratch pair.
	return [_drag_force, _drag_torque]


func _on_flight_mode_changed(flight_mode: int) -> void:
	var led := $LEDMode
	led.set_blink_pattern()
	if flight_mode == FlightController.FlightMode.RATE:
		led.change_color(Color(1, 0, 0))
	elif flight_mode == FlightController.FlightMode.LEVEL:
		led.change_color(Color(0.2, 0.2, 1))
	elif flight_mode == FlightController.FlightMode.SPEED:
		led.change_color(Color(1, 1, 0))
	elif flight_mode == FlightController.FlightMode.TRACK:
		led.change_color(Color(0, 1, 0))
	elif flight_mode == FlightController.FlightMode.AUTO:
		led.change_color(Color(1, 0, 0))
		led.set_blink_pattern([Vector2(0.25, 0.25)])
	elif flight_mode == FlightController.FlightMode.TURTLE:
		led.change_color(Color(1, 0, 0))
		led.set_blink_pattern([Vector2(0.1, 0.1), Vector2(0.1, 0.7)])
	elif flight_mode == FlightController.FlightMode.LAUNCH:
		led.change_color(Color(1, 0, 0))
		led.set_blink_pattern([Vector2(0.15, 0.15), Vector2(0.55, 0.15)])
	
	hud.update_flight_mode(flight_mode)
	if _flight_mode_sfx_ready:
		CombatSfx.play_mode_switch(self)


## Individual masses used for the honest inertia tensor.  Positions are in
## body space: the battery sits on the top deck, the payload hangs under the
## belly, so the CoG moves forward and down exactly like the real drone.
func _mass_parts() -> Array:
	var parts: Array = []
	var frame_mass: float = dry_mass * 0.45
	var electronics_mass: float = dry_mass * 0.11
	var motor_mass: float = dry_mass * 0.11
	parts.append([frame_mass, Vector3.ZERO])
	parts.append([electronics_mass, Vector3(0.0, 0.012, 0.0)])
	if motors.size() >= 4:
		for motor in motors:
			parts.append([motor_mass, motor.transform.origin])
	else:
		var arm: float = frame_dimensions.x * 0.5
		var z: float = frame_dimensions.z * 0.5
		parts.append([motor_mass, Vector3(-arm, 0.01, -z)])
		parts.append([motor_mass, Vector3(arm, 0.01, -z)])
		parts.append([motor_mass, Vector3(-arm, 0.01, z)])
		parts.append([motor_mass, Vector3(arm, 0.01, z)])
	# Keep the battery centred over the frame. A rearward battery offset used to
	# be harmless when lift acted through the CoM, but with per-motor thrust it
	# creates a permanent nose-up torque that the rate loop has to fight.
	parts.append([battery_mass, Vector3(0.0, 0.032, 0.0)])
	if has_payload and payload_mass > 0.001:
		parts.append([payload_mass, payload_cog_offset])
	if weapon_mass > 0.001:
		parts.append([weapon_mass, weapon_cog_offset])
	return parts


## Mounts (or removes, with p_mass <= 0) a weapon module and refreshes mass,
## inertia and the thrust-dependent values.
func set_weapon_loadout(p_mass: float, p_cog: Vector3) -> void:
	weapon_mass = maxf(p_mass, 0.0)
	weapon_cog_offset = p_cog
	recalculate_mass_and_inertia()
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)


func recalculate_mass_and_inertia() -> void:
	# Honest tensor: I = sum m_i (r_i^2 E - r_i (x) r_i), with every part
	# (frame, four motors, battery, payload) contributing its own mass and
	# coordinate.  Godot only accepts the principal diagonal, so the diagonal
	# terms are applied; the off-diagonal coupling is left out by design.
	var parts := _mass_parts()
	var total_mass := 0.0
	var cog := Vector3.ZERO
	for part in parts:
		var m: float = part[0]
		var r: Vector3 = part[1]
		total_mass += m
		cog += r * m
	if total_mass < 0.01:
		total_mass = 0.1
	cog /= total_mass
	mass = maxf(total_mass, 0.1)

	# Keep the vertical CG (it is what a slung battery/payload really changes),
	# but balance the horizontal offset.  A horizontal CG offset puts a pitching
	# torque on every throttle change, which the pilot sees as the nose dipping
	# forward when the throttle is raised.  The airframe is treated as balanced
	# in X/Z; the attitude PID only has to handle real disturbances.
	var balanced_cog := Vector3(0.0, cog.y, 0.0)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = balanced_cog

	var i_xx := 0.0
	var i_yy := 0.0
	var i_zz := 0.0
	for part in parts:
		var m: float = part[0]
		var r: Vector3 = part[1] - balanced_cog
		i_xx += m * (r.y * r.y + r.z * r.z)
		i_yy += m * (r.x * r.x + r.z * r.z)
		i_zz += m * (r.x * r.x + r.y * r.y)
	# The carbon plate's own box inertia keeps a point-mass model from making
	# the frame unrealistically twitchy around the diagonal.
	var w: float = maxf(frame_dimensions.x, 0.1)
	var h: float = maxf(frame_dimensions.y, 0.02)
	var l: float = maxf(frame_dimensions.z, 0.1)
	var plate_mass: float = dry_mass * 0.45
	i_xx += plate_mass * (h * h + l * l) / 12.0
	i_yy += plate_mass * (w * w + l * l) / 12.0
	i_zz += plate_mass * (w * w + h * h) / 12.0

	inertia = Vector3(maxf(i_xx, 1e-5), maxf(i_yy, 1e-5), maxf(i_zz, 1e-5))
	if flight_controller != null and flight_controller.has_method("update_pid_for_inertia"):
		flight_controller.update_pid_for_inertia(inertia, mass)


func update_voltage_sag(dt: float) -> void:
	if motors.is_empty():
		return
	var total_load := 0.0
	for motor in motors:
		total_load += clampf(absf(motor.rpm) / maxf(motor.MAX_RPM, 1.0), 0.0, 1.0)
	var avg_load := total_load / float(motors.size())

	var base_current := 1.4
	var load_sq := avg_load * avg_load
	var current: float = base_current + load_sq * maxf(battery_max_current - base_current, 12.0)
	battery_current_draw = current
	var usable_mah := maxf(battery_capacity_mah, 1.0)
	var nominal_cell := battery_cell_voltage_rest
	var cells := maxi(battery_cells, 1)
	var v_nominal: float = nominal_cell * float(cells)
	var sag: float = current * battery_internal_resistance

	# Sustained punch-out heat build-up.
	if avg_load > 0.75:
		sustained_sag_accum = minf(sustained_sag_accum + dt * 0.06, 0.08)
	else:
		sustained_sag_accum = maxf(sustained_sag_accum - dt * 0.04, 0.0)

	# Training / accessibility option: keep thrust & cutoff unaffected while still
	# driving realistic live current (A), integrated mAh, and transient voltage sag (V).
	if bool(GameSettings.hud_config.get("infinite_battery", false)):
		battery_used_mah += current * dt / 3.6
		var v_vis := clampf(v_nominal - sag * 0.65 - sustained_sag_accum * v_nominal * 0.4,
				v_nominal * 0.85, v_nominal)
		battery_voltage = v_vis
		battery_cell_voltage = battery_voltage / float(cells)
		battery_sag_factor = 1.0
		_battery_cutoff = 1.0
		low_voltage_warn = false
		return

	battery_used_mah = minf(battery_used_mah + current * dt / 3.6, usable_mah)
	var soc := clampf(1.0 - battery_used_mah / usable_mah, 0.0, 1.0)

	# A LiPo/Li-ion pack is ~4.2 V full and ~3.3 V empty per cell.
	var rest_cell := lerpf(3.30, nominal_cell, soc)
	var v_rest: float = rest_cell * float(cells)

	var v := v_rest - sag - sustained_sag_accum * v_nominal
	battery_voltage = clampf(v, v_nominal * 0.55, v_nominal)
	battery_sag_factor = clampf(battery_voltage / v_nominal, 0.55, 1.0)
	_battery_cutoff = clampf(soc / 0.02, 0.0, 1.0)
	battery_cell_voltage = battery_voltage / float(cells)
	low_voltage_warn = battery_cell_voltage < 3.3 or soc < 0.12


func drop_payload_action() -> float:
	if is_operator_launch_locked():
		return 0.0
	if payload_mass <= 0.001 or not has_payload:
		return 0.0
	
	var dropped_weight: float = payload_mass / float(maxi(max_payload_count, 1))
	payload_count = maxi(payload_count - 1, 0)
	
	# Mechanical release separation upward jump impulse
	var jump_impulse: float = dropped_weight * 2.2
	linear_velocity += global_transform.basis.y * jump_impulse
	
	if payload_count <= 0:
		has_payload = false
		payload_mass = 0.0
	else:
		payload_mass -= dropped_weight
	
	recalculate_mass_and_inertia()
	var preset := DroneCatalog.preset(Global.drone_preset)
	speed_limit_ms = float(preset.get("max_speed_loaded" if has_payload \
			else "max_speed_empty", speed_limit_ms))
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)
	return dropped_weight


func refill_payload(_silent: bool = false) -> bool:
	var p := DroneCatalog.preset(Global.drone_preset) if Global != null and DroneCatalog != null else {}
	max_payload_count = maxi(int(p.get("payload", max_payload_count)), 1)
	payload_count = max_payload_count
	payload_mass = float(p.get("payload_mass", payload_mass))
	has_payload = payload_mass > 0.001 or payload_count > 0
	speed_limit_ms = float(p.get("max_speed_loaded" if has_payload else "max_speed_empty", speed_limit_ms))
	recalculate_mass_and_inertia()
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)
	return true


func _physics_class_for_prop(prop_d: float) -> String:
	if prop_d <= 0.01:
		return "5inch"
	if prop_d <= 4.0:
		return "micro"
	if prop_d <= 6.0:
		return "5inch"
	if prop_d <= 7.5:
		return "7inch"
	if prop_d <= 9.0:
		return "8inch"
	return "10inch"


func apply_preset_physics(p: Dictionary) -> void:
	dry_mass = float(p.get("dry", 0.42))
	battery_mass = float(p.get("batt", 0.18))
	payload_mass = float(p.get("payload_mass", 0.0))
	payload_count = int(p.get("payload", 0))
	if payload_mass > 0.001 and payload_count == 0:
		payload_count = 1
	max_payload_count = maxi(payload_count, 1)
	has_payload = (payload_mass > 0.001)
	speed_limit_ms = float(p.get("max_speed_loaded" if has_payload \
			else "max_speed_empty", 0.0))
	base_cog_offset = Vector3.ZERO
	payload_cog_offset = p.get("cog_offset", Vector3.ZERO)
	frame_dimensions = p.get("dimensions", Vector3(0.22, 0.06, 0.22))
	is_fixed_wing = bool(p.get("fixed_wing", false))
	is_pusher = bool(p.get("pusher", false))
	is_jet = bool(p.get("is_jet", false))
	is_vtol_frame = (str(p.get("id", "")) == "sokil_vtol")
	if motors.size() >= 4:
		if _base_motor_origins.size() < 4:
			_base_motor_origins.clear()
			for idx_m in range(4):
				_base_motor_origins.append(motors[idx_m].transform.origin)
		var arm_x := clampf(frame_dimensions.x * 0.36, 0.08, 1.05)
		var arm_z := clampf(frame_dimensions.z * 0.36, 0.08, 1.05)
		var signs := [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]
		for idx_m in range(4):
			if motors[idx_m] != null:
				var y_base := _base_motor_origins[idx_m].y
				motors[idx_m].transform.origin = Vector3(signs[idx_m].x * arm_x, y_base, signs[idx_m].y * arm_z)
	if p.has("drag_area"):
		projected_area = p["drag_area"]
	if p.has("twr"):
		target_max_twr = float(p["twr"])
	# Select the motor/airframe response class from the real prop diameter.
	physics_class = _physics_class_for_prop(float(p.get("prop_d", 5.0)))
	var profile: Dictionary = PHYSICS_PROFILES[physics_class]
	propwash_gain = float(profile["propwash"])
	var prop_d := float(p.get("prop_d", 5.0))
	if prop_d > 0.01 and motors.size() >= 4:
		# Ground-effect geometry depends on the installed propeller and motor
		# spacing.  Recompute it on every preset change; otherwise a 10" bomber
		# kept the ground-effect radius of the previous 5" racer.
		var rad: float = prop_d * 0.0254 * 0.5
		var span_d: float = minf(
				(motors[0].transform.origin - motors[1].transform.origin).length(),
				(motors[0].transform.origin - motors[3].transform.origin).length())
		var span_b: float = (motors[0].transform.origin - motors[2].transform.origin).length()
		for motor in motors:
			if motor != null and motor.propeller != null:
				motor.propeller.set_ground_effect_parameters(rad, span_d, span_b, 1.0)
	for motor in motors:
		if motor == null:
			continue
		motor.RPM_ACCELERATION = float(profile["rpm_accel"])
		motor.ESC_BRAKING = float(profile["esc_brake"])
		motor.max_rpm_change = motor.MAX_TORQUE * motor.RPM_ACCELERATION
	# Invalid until DroneCatalog has applied the actual motors and propellers.
	physical_max_twr = 0.0

	# Battery chemistry: LiPo (0) vs Li-ion 6S2P 21700 (1).  The preset may
	# override resistance/current/capacity for a specific pack.
	battery_chemistry = int(p.get("battery_chemistry", 0))
	battery_cells = int(p.get("battery_cells", 6))
	battery_cell_voltage_rest = float(p.get("battery_cell_rest", 4.2))
	battery_capacity_mah = float(p.get("battery_mah", 1300.0)) * BATTERY_CAPACITY_SCALE
	battery_used_mah = 0.0
	battery_max_current = float(p.get("battery_max_current",
			90.0 if battery_chemistry == 1 else 120.0))
	battery_internal_resistance = float(p.get("battery_resistance",
			0.065 if battery_chemistry == 1 else 0.018))

	battery_cell_voltage = battery_cell_voltage_rest
	battery_voltage = battery_cell_voltage_rest * float(battery_cells)
	battery_sag_factor = 1.0
	_battery_cutoff = 1.0
	battery_current_draw = 0.0
	low_voltage_warn = false
	sustained_sag_accum = 0.0

	recalculate_mass_and_inertia()
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set("_is_fixed_wing", is_fixed_wing)
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)
	repair_propellers()
	apply_engineering_and_betaflight(current_preset_index)


## Applies saved Workshop Pro functional hardware spec & Betaflight 4.5 PID profile.
func apply_engineering_and_betaflight(preset_index: int) -> void:
	engineering_custom_active = false
	engineering_ew_immune = false
	engineering_thermal_capable = false
	engineering_vtx_range_m = 680.0
	_engineering_drag_mult = 1.0

	var patch := EngineeringSpecScript.get_active_flight_patch(preset_index)
	if not patch.is_empty():
		engineering_custom_active = true
		dry_mass = float(patch.get("dry_g", dry_mass * 1000.0)) / 1000.0
		battery_mass = float(patch.get("battery_g", battery_mass * 1000.0)) / 1000.0
		target_max_twr = float(patch.get("twr", target_max_twr))
		battery_cells = int(patch.get("battery_cells", battery_cells))
		battery_capacity_mah = float(patch.get("battery_mah", battery_capacity_mah))
		battery_chemistry = int(patch.get("battery_chemistry", battery_chemistry))
		battery_internal_resistance = float(patch.get("battery_resistance", battery_internal_resistance))
		battery_max_current = float(patch.get("battery_max_current", battery_max_current))
		battery_voltage = battery_cell_voltage_rest * float(battery_cells)
		battery_cell_voltage = battery_cell_voltage_rest
		base_cog_offset = Vector3(0.0, float(patch.get("cog_y_mm", 0.0)) / 1000.0, 0.0)
		_engineering_drag_mult = float(patch.get("drag_mult", 1.0))
		projected_area *= _engineering_drag_mult
		propwash_gain *= float(patch.get("propwash_mult", 1.0))
		engineering_ew_immune = bool(patch.get("ew_immune", false))
		engineering_thermal_capable = bool(patch.get("thermal_capable", false))
		engineering_vtx_range_m = float(patch.get("vtx_range_m", 680.0))
		var rpm_mult := float(patch.get("rpm_accel_mult", 1.0))
		var brake_mult := float(patch.get("esc_brake_mult", 1.0))
		for motor in motors:
			if motor == null:
				continue
			motor.RPM_ACCELERATION *= rpm_mult
			motor.ESC_BRAKING *= brake_mult
			motor.max_rpm_change = motor.MAX_TORQUE * motor.RPM_ACCELERATION
		recalculate_mass_and_inertia()
		thrust_scale = clampf((mass / THRUST_REFERENCE_MASS) * float(patch.get("thrust_mult", 1.0)), 0.35, 5.2)
		if flight_controller != null:
			flight_controller.set_hover_thrust(mass / 4.0 * 9.81)

	if flight_controller != null and flight_controller.has_method("apply_betaflight_tuning"):
		if BetaflightTuningScript.has_profile(preset_index):
			flight_controller.call("apply_betaflight_tuning", BetaflightTuningScript.get_profile(preset_index))


## Measure the installed propeller set's static thrust at full RPM and keep it
## as a TWR.  DroneCatalog calls this after motors and propellers are applied,
## so the throttle curve's hover point matches the blade-element physics.
func recalibrate_static_twr() -> void:
	var total_thrust := 0.0
	var total_torque := 0.0
	for motor in motors:
		if motor == null:
			continue
		var prop: Propeller = motor.get("propeller")
		if prop != null:
			total_thrust += maxf(prop.static_thrust(float(motor.MAX_RPM)), 0.0)
		total_torque += absf(float(motor.MAX_TORQUE))
	var weight := maxf(mass * 9.81, 0.001)
	physical_max_twr = total_thrust / weight
	var desired_yaw_alpha := 48.0 if is_fixed_wing else 75.0
	var desired_total_tau := inertia.y * desired_yaw_alpha * 0.12
	_yaw_torque_scale = clampf(desired_total_tau / maxf(total_torque, 0.5), 1.0, 6.0)


func set_payload_attached(attached: bool) -> void:
	has_payload = attached
	recalculate_mass_and_inertia()
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)


func _on_quad_settings_updated() -> void:
	dry_mass = QuadSettings.dry_weight
	battery_mass = QuadSettings.battery_weight
	payload_mass = QuadSettings.payload_weight
	has_payload = (payload_mass > 0.001)
	var pnow := DroneCatalog.preset(Global.drone_preset)
	speed_limit_ms = float(pnow.get("max_speed_loaded" if has_payload \
			else "max_speed_empty", 0.0))
	recalculate_mass_and_inertia()
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	if flight_controller != null:
		flight_controller.set_hover_thrust(mass / 4.0 * 9.81)
	
	thrust_scale = clampf(mass / THRUST_REFERENCE_MASS, 0.35, 4.5)
	var fpv := get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		var p := DroneCatalog.preset(Global.drone_preset)
		fpv.near = clampf(float(p.get("fpv_cam_near", 0.015)), 0.015, 0.025)
		var cam_pos = p.get("fpv_cam_pos", null)
		if cam_pos is Vector3:
			var adj_pos: Vector3 = cam_pos
			if bool(p.get("fpv_quad_ufds", false)):
				adj_pos.y += 0.012
			fpv.position = adj_pos
		# Remember the authored offset: the FPV anti-clip code may pull the
		# camera back from a wall but must never treat that as its home position.
		fpv.set_meta("desired_local_pos", fpv.position)
		var cam_pitch: float = GameSettings.get_camera_tilt(Global.drone_preset) if GameSettings != null \
				else float(p.get("fpv_cam_pitch", QuadSettings.angle))
		fpv.transform.basis = Basis.IDENTITY.rotated(Vector3.RIGHT, deg_to_rad(cam_pitch))
		var parent_level := get_parent()
		if parent_level != null and parent_level.has_method("_sync_fpv_drone_model") \
				and fpv.has_meta("base_pos"):
			parent_level.call("_sync_fpv_drone_model", false, false, true)
	control_profile.set_rates(QuadSettings.rate_pitch, QuadSettings.rate_roll, QuadSettings.rate_yaw)
	control_profile.set_expo(QuadSettings.expo_pitch, QuadSettings.expo_roll, QuadSettings.expo_yaw)
	control_profile.set_rate_type(QuadSettings.rate_type)
	control_profile.set_betaflight_axis_rates(QuadSettings.rc_rate_roll,
			QuadSettings.rc_rate_pitch, QuadSettings.rc_rate_yaw,
			QuadSettings.super_rate_roll, QuadSettings.super_rate_pitch,
			QuadSettings.super_rate_yaw)
	control_profile.set_level_control(QuadSettings.level_bank,
			QuadSettings.level_angle_gain, QuadSettings.level_rate_gain,
			QuadSettings.level_rate_limit)
	_sync_active_input_rate_profile()


## On mobile, picks the saved touch or radio rate profile. Touch skips expo
## because TouchControls already applies its own deep stick expo.
func _sync_active_input_rate_profile() -> void:
	if control_profile == null or not is_inside_tree():
		return
	var tc := get_node_or_null("/root/TouchControls")
	var touching: bool = tc != null and (tc.get("touch_mode") == true)
	if not (MenuUI.is_mobile_ui() or touching):
		return
	var profiles: Variant = GameSettings.hud_config.get("mobile_rate_profiles", {})
	var prof: Dictionary = {}
	if profiles is Dictionary:
		var entry: Variant = (profiles as Dictionary).get("touch" if touching else "radio", {})
		if entry is Dictionary:
			prof = entry
	if prof.is_empty():
		return
	control_profile.apply_rate_profile(prof, touching)


func _on_touch_mode_changed(_using_touch: bool) -> void:
	_on_quad_settings_updated()


func _on_armed_signal(_mode: int = 0) -> void:
	if is_operator_launch_locked():
		freeze = true
		if flight_controller != null and flight_controller.state_armed:
			flight_controller.set_armed(false)
		return
	if _parked:
		_parked = false
		freeze = false
		global_position.y += 0.025
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	_landing_timer = 0.0
	_was_airborne = false
	_crash_emitted = false
	Haptics.trigger_arm_toggle(true)
	if not _prev_armed_sfx:
		_prev_armed_sfx = true
		CombatSfx.play_esc_arm(self)


func _on_disarmed_signal() -> void:
	if is_operator_launch_locked():
		return
	Haptics.trigger_arm_toggle(false)
	if _prev_armed_sfx:
		_prev_armed_sfx = false
		CombatSfx.play_esc_disarm(self)


func _park_on_surface() -> void:
	_parked = true
	# Setting freeze from inside _integrate_forces is illegal; defer to idle.
	# The guard makes an immediate re-arm win the race, so the player never
	# gets a drone frozen by a landing that happened on the previous frame.
	call_deferred("_apply_park_freeze")


func _apply_park_freeze() -> void:
	if _parked and flight_controller != null and not flight_controller.state_armed:
		freeze = true


func _trigger_crash(reason: String) -> void:
	if is_operator_launch_locked():
		return
	if _crash_emitted:
		return
	var was_armed: bool = flight_controller != null and bool(flight_controller.state_armed)
	var allow_disarmed_crash := reason == "BATTERY_EMPTY" or reason == "INVERTED_ON_GROUND" or reason == "WATER_IMPACT" or reason == "SHOT_DOWN"
	if not was_armed and not allow_disarmed_crash:
		return
	if reason == "SHOT_DOWN":
		freeze = false
	_crash_emitted = true
	Haptics.trigger_crash()
	emit_signal("crashed", reason)
	if flight_controller != null:
		flight_controller.request_disarm()
	for motor in motors:
		if motor != null:
			motor.set_pwm(0.0)
			motor.set_rpm_target(0.0)
	print("[Drone] CRASH DETECTED: ", reason)


func _on_hud_config_updated() -> void:
	var fps_rate := int(GameSettings.hud_config.get("fps", 20))
	hud.hud_timer = 1.0 / float(maxi(fps_rate, 5))
	hud.show_component(HUD.Component.CROSSHAIR, false)
	hud.show_component(HUD.Component.STATUS, bool(GameSettings.hud_config.get("status", true)))
	hud.show_component(HUD.Component.LADDER, GameSettings.hud_config["ladder"])
	hud.show_component(HUD.Component.SPEED, GameSettings.hud_config["speed"])
	hud.show_component(HUD.Component.ALTITUDE, GameSettings.hud_config["altitude"])
	hud.show_component(HUD.Component.HEADING, GameSettings.hud_config["heading"])
	# Live axis monitor: useful with a real radio/keyboard.  It is hidden only
	# when the on-screen twin sticks already show the same input.
	var show_stick_monitor := (MenuUI.is_mobile_ui() \
			or bool(ProjectSettings.get_setting("application/config/desktop_courses", false))) \
			and bool(GameSettings.hud_config.get("sticks", true))
	var touch_pad := get_node_or_null("/root/TouchControls")
	if touch_pad != null and (touch_pad.get("touch_mode") == true):
		show_stick_monitor = false
	hud.show_component(HUD.Component.STICKS, show_stick_monitor)
	hud.show_component(HUD.Component.RPM, false)
	sim_thrust_mode = bool(GameSettings.hud_config.get("sim_thrust", true))
	if not is_prop_damage_enabled():
		repair_propellers()
	if flight_controller != null:
		var resolved: int = flight_controller.resolve_flight_mode(flight_controller.flight_mode)
		if resolved != flight_controller.flight_mode:
			flight_controller.select_flight_mode(resolved)


func _hide_all_visuals(node: Node) -> void:
	if node == null:
		return
	if node is VisualInstance3D:
		(node as VisualInstance3D).visible = false
	for child in node.get_children():
		_hide_all_visuals(child)


## Guarantees that the stock prototype scene meshes (Frame1, Motor1, Propeller1, LEDMode)
## never render underneath the active DroneModel or Workshop custom airframe, while
## preserving physical CollisionShape3D, Motor/Propeller simulation nodes and FPVCamera.
func clear_legacy_stock_visuals() -> void:
	var frame := get_node_or_null("Frame")
	if frame != null and is_instance_valid(frame):
		var frame_vis: Array[Node] = []
		for ch in frame.find_children("*", "VisualInstance3D", true, false):
			frame_vis.append(ch)
		for v in frame_vis:
			if is_instance_valid(v):
				var vp := v.get_parent()
				if vp != null:
					vp.remove_child(v)
				v.queue_free()
		if frame is Node3D:
			(frame as Node3D).visible = false
	for motor in motors:
		if motor == null or not is_instance_valid(motor):
			continue
		_hide_all_visuals(motor)
		var prop = motor.get("propeller")
		if prop != null and is_instance_valid(prop):
			prop.suppressed = true
			prop.set_process(false)
			if prop.has_method("set_visibility"):
				prop.call("set_visibility", false)
			var blur_disk := prop.get_node_or_null("PropBlurDisk") as VisualInstance3D
			if blur_disk != null:
				blur_disk.visible = false
			_hide_all_visuals(prop)
	var led_mode := get_node_or_null("LEDMode")
	if led_mode != null and is_instance_valid(led_mode):
		_hide_all_visuals(led_mode)
		if led_mode is Node3D:
			(led_mode as Node3D).visible = false


## Removes and frees every dynamically attached DroneModel under this Drone before
## mounting a newly built or updated model (re-applying Workshop tuning, switching
## drone presets, resetting back to factory stock, or respawning).
func clear_dynamic_drone_models() -> void:
	var to_remove: Array[Node] = []
	for child in get_children():
		if not is_instance_valid(child):
			continue
		if child.name == "DroneModel" or child.is_in_group("drone_model"):
			to_remove.append(child)
	for old in to_remove:
		remove_child(old)
		old.queue_free()
	_drone_model = null


func set_active_drone_model(model: Node3D) -> void:
	_drone_model = model
	clear_legacy_stock_visuals()


func is_prop_damage_enabled() -> bool:
	var gs := get_node_or_null("/root/GameSettings")
	if gs != null and gs.has_method("is_prop_damage_enabled"):
		return bool(gs.call("is_prop_damage_enabled"))
	return true


func get_propeller_states() -> Array[int]:
	return _prop_states.duplicate()


func _prop_efficiency(idx: int) -> float:
	if idx < 0 or idx >= _prop_states.size():
		return 1.0
	match _prop_states[idx]:
		1:
			return 0.55
		2:
			return 0.0
		_:
			return 1.0


func repair_propellers() -> void:
	_prop_states = [0, 0, 0, 0]
	_prop_hit_cd = [0.0, 0.0, 0.0, 0.0]
	_prop_fail_timer = 0.0
	if _drone_model != null and is_instance_valid(_drone_model):
		DroneCatalog.DronePropellerSystem.reset_propeller_damage(_drone_model)


func _evaluate_prop_strike(local_hit: Vector3, local_normal: Vector3,
		hit_speed: float, body_pos: Vector3, body_basis: Basis) -> void:
	if not is_prop_damage_enabled() or motors.is_empty():
		return
	if catapult_locked or _catapult_boost_timer > 0.0:
		return
	var upright := body_basis.y.dot(Vector3.UP)
	# Protect soft upright landing touches on horizontal ground.
	if upright > 0.72 and local_normal.y > 0.65 and hit_speed < 7.5:
		return
	var best_idx := 0
	if is_fixed_wing or is_pusher:
		best_idx = 0
		if hit_speed < 8.0 and local_hit.z < 0.05:
			return
	else:
		var best_d := 1e9
		for i in range(mini(motors.size(), 4)):
			var m_pos: Vector3 = motors[i].transform.origin
			var d := Vector2(local_hit.x - m_pos.x, local_hit.z - m_pos.z).length_squared()
			if d < best_d:
				best_d = d
				best_idx = i
	if _prop_hit_cd[best_idx] > 0.0 or _prop_states[best_idx] >= 2:
		return
	var p := DroneCatalog.preset(current_preset_index)
	var is_ducted := bool(p.get("ducted", false)) or float(p.get("prop_d", 5.0)) <= 3.5
	var side_or_inverted := absf(local_normal.y) < 0.72 or upright < 0.35
	var chip_spd := 9.2 if is_ducted else (3.4 if side_or_inverted else 4.6)
	var break_spd := 14.5 if is_ducted else (6.2 if side_or_inverted else 7.8)
	var new_state := _prop_states[best_idx]
	if hit_speed >= break_spd or (new_state == 1 and hit_speed >= chip_spd):
		new_state = 2
	elif hit_speed >= chip_spd and new_state < 1:
		new_state = 1
	else:
		return
	_prop_states[best_idx] = new_state
	_prop_hit_cd[best_idx] = 0.25
	var m_node: Node3D = motors[best_idx] as Node3D
	var m_orig: Vector3 = m_node.transform.origin if m_node != null else Vector3.ZERO
	var world_hit: Vector3 = body_pos + body_basis * m_orig
	call_deferred("_notify_prop_damage", best_idx, new_state, world_hit)


func _notify_prop_damage(motor_idx: int, new_state: int, world_pos: Vector3) -> void:
	if _drone_model == null or not is_instance_valid(_drone_model):
		_drone_model = get_node_or_null("DroneModel") as Node3D
	if _drone_model != null and is_instance_valid(_drone_model):
		DroneCatalog.DronePropellerSystem.set_motor_prop_state(_drone_model, motor_idx, new_state)
	propeller_damaged.emit(motor_idx, new_state, world_pos)


func set_downwash_preview(active: bool, throttle_val: float = 0.75) -> void:
	_downwash_preview_active = active
	_downwash_preview_throttle = clampf(throttle_val, 0.0, 1.0)
	_downwash_probe_timer = 0.0
	if _fpv_camera_cached != null and is_instance_valid(_fpv_camera_cached) \
			and _fpv_camera_cached.has_method("set_downwash_override"):
		_fpv_camera_cached.call("set_downwash_override", active, _downwash_preview_throttle)


func _ensure_downwash_vfx() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if not is_inside_tree():
		return false
	var host := get_parent()
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return false
	if _downwash_root != null and is_instance_valid(_downwash_root) and _downwash_root.is_inside_tree():
		if _downwash_root.get_parent() != host:
			_downwash_root.reparent(host, false)
		return true

	_downwash_root = Node3D.new()
	_downwash_root.name = "RotorDownwashVfx"
	host.add_child(_downwash_root)
	_downwash_root.global_position = Vector3.ZERO

	var low_q := QualityManager.get_active_level() == QualityManager.Level.LOW or QualityManager.is_eco_mode()
	var puff_tex := ExplosionScript._smoke_puff_texture()

	# Pooled ground dust plume (< 4 m over dirt/concrete/deck)
	var dust_gp := GPUParticles3D.new()
	dust_gp.name = "RotorDownwashDust"
	dust_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust_gp.amount = 16 if low_q else 28
	dust_gp.lifetime = 0.68
	dust_gp.local_coords = false
	dust_gp.emitting = false
	dust_gp.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 7, 16))
	var dproc := ParticleProcessMaterial.new()
	dproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	dproc.emission_ring_radius = 0.38
	dproc.emission_ring_inner_radius = 0.08
	dproc.emission_ring_height = 0.05
	dproc.emission_ring_axis = Vector3.UP
	dproc.direction = Vector3(1.0, 0.14, 0.0)
	dproc.spread = 180.0
	dproc.flatness = 0.90
	dproc.initial_velocity_min = 0.9
	dproc.initial_velocity_max = 2.3
	dproc.radial_accel_min = 0.6
	dproc.radial_accel_max = 1.6
	dproc.damping_min = 2.2
	dproc.damping_max = 3.8
	dproc.gravity = Vector3(0.0, 0.20, 0.0)
	dproc.scale_min = 0.38
	dproc.scale_max = 0.90
	var d_curve := Curve.new()
	d_curve.max_value = 1.65
	d_curve.add_point(Vector2(0.0, 0.42))
	d_curve.add_point(Vector2(0.45, 1.05))
	d_curve.add_point(Vector2(1.0, 1.65))
	var d_curve_tex := CurveTexture.new()
	d_curve_tex.curve = d_curve
	dproc.scale_curve = d_curve_tex
	dproc.angle_min = -180.0
	dproc.angle_max = 180.0
	dproc.angular_velocity_min = -72.0
	dproc.angular_velocity_max = 72.0
	var dgrad := Gradient.new()
	dgrad.offsets = PackedFloat32Array([0.0, 0.22, 0.65, 1.0])
	dgrad.colors = PackedColorArray([
		Color(0.62, 0.54, 0.42, 0.0),
		Color(0.60, 0.52, 0.41, 0.38),
		Color(0.56, 0.49, 0.39, 0.19),
		Color(0.52, 0.46, 0.37, 0.0),
	])
	var dtex := GradientTexture1D.new()
	dtex.gradient = dgrad
	dproc.color_ramp = dtex
	dust_gp.process_material = dproc
	var dust_quad := QuadMesh.new()
	dust_quad.size = Vector2(0.62, 0.62)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust_mat.billboard_keep_scale = true
	dust_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dust_mat.vertex_color_use_as_albedo = true
	dust_mat.albedo_texture = puff_tex
	dust_quad.material = dust_mat
	dust_gp.draw_pass_1 = dust_quad
	_downwash_root.add_child(dust_gp)
	_downwash_dust_gp = dust_gp

	# Pooled water spray mist (< 4 m over river/ocean)
	var spray_gp := GPUParticles3D.new()
	spray_gp.name = "RotorDownwashWaterSpray"
	spray_gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray_gp.amount = 16 if low_q else 26
	spray_gp.lifetime = 0.58
	spray_gp.local_coords = false
	spray_gp.emitting = false
	spray_gp.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 7, 16))
	var sproc := ParticleProcessMaterial.new()
	sproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	sproc.emission_ring_radius = 0.35
	sproc.emission_ring_inner_radius = 0.08
	sproc.emission_ring_height = 0.04
	sproc.emission_ring_axis = Vector3.UP
	sproc.direction = Vector3(1.0, 0.32, 0.0)
	sproc.spread = 180.0
	sproc.flatness = 0.74
	sproc.initial_velocity_min = 1.1
	sproc.initial_velocity_max = 2.4
	sproc.damping_min = 2.4
	sproc.damping_max = 4.0
	sproc.gravity = Vector3(0.0, -2.6, 0.0)
	sproc.scale_min = 0.28
	sproc.scale_max = 0.78
	sproc.angle_min = -180.0
	sproc.angle_max = 180.0
	sproc.scale_curve = preload("res://scripts/util/particle_profiles.gd").expansion()
	sproc.lifetime_randomness = 0.25
	var wgrad := Gradient.new()
	wgrad.offsets = PackedFloat32Array([0.0, 0.24, 0.65, 1.0])
	wgrad.colors = PackedColorArray([
		Color(0.86, 0.93, 0.97, 0.0),
		Color(0.84, 0.92, 0.96, 0.34),
		Color(0.80, 0.89, 0.94, 0.14),
		Color(0.78, 0.87, 0.92, 0.0),
	])
	var wtex := GradientTexture1D.new()
	wtex.gradient = wgrad
	sproc.color_ramp = wtex
	spray_gp.process_material = sproc
	var spray_quad := QuadMesh.new()
	spray_quad.size = Vector2(0.55, 0.55)
	var spray_mat := StandardMaterial3D.new()
	spray_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spray_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spray_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spray_mat.billboard_keep_scale = true
	spray_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	spray_mat.vertex_color_use_as_albedo = true
	spray_mat.albedo_texture = puff_tex
	spray_quad.material = spray_mat
	spray_gp.draw_pass_1 = spray_quad
	_downwash_root.add_child(spray_gp)
	_downwash_spray_gp = spray_gp

	# Pooled expanding water-ripple ring meshes
	_downwash_ripples.clear()
	var ripple_plane := PlaneMesh.new()
	ripple_plane.size = Vector2(2.0, 2.0)
	for i in range(DOWNWASH_RIPPLE_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.name = "RotorDownwashRipple%d" % i
		mi.mesh = ripple_plane
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		var rmat := ShaderMaterial.new()
		rmat.shader = DOWNWASH_RIPPLE_SHADER
		rmat.set_shader_parameter("progress", 0.0)
		rmat.set_shader_parameter("intensity", 0.0)
		rmat.set_shader_parameter("seed", float(i) * 11.3)
		mi.material_override = rmat
		_downwash_root.add_child(mi)
		_downwash_ripples.append({
			"mesh": mi,
			"mat": rmat,
			"active": false,
			"age": 0.0,
			"duration": 0.95,
			"start_radius": 0.85,
			"max_radius": 3.4,
			"intensity": 0.0,
		})
	return true


func _update_downwash_vfx(delta: float) -> void:
	if not _ensure_downwash_vfx():
		return
	var armed: bool = (flight_controller != null and flight_controller.state_armed and visible and not freeze)
	var active: bool = (armed or _downwash_preview_active) and not is_jet
	var mass_scale := clampf(sqrt(mass / 0.75), 0.78, 1.75)

	if not active:
		_downwash_strength = 0.0
		_downwash_dust_gp.emitting = false
		_downwash_spray_gp.emitting = false
	else:
		var throttle := _downwash_preview_throttle if _downwash_preview_active else 0.0
		if not _downwash_preview_active and flight_controller != null and not flight_controller.input.is_empty():
			throttle = clampf(float(flight_controller.input[0]), 0.0, 1.0)
		var avg_rpm_norm := 0.0
		if not motors.is_empty():
			var r_sum := 0.0
			for m in motors:
				if m != null:
					r_sum += absf(float(m.rpm)) / maxf(float(m.MAX_RPM), 1.0)
			avg_rpm_norm = clampf(r_sum / float(motors.size()), 0.0, 1.0)

		_downwash_probe_timer -= delta
		if _downwash_probe_timer <= 0.0:
			_downwash_probe_timer = 0.05
			_downwash_strength = 0.0
			_downwash_agl = 999.0
			var w3d := get_world_3d()
			var space := w3d.direct_space_state if w3d != null else null
			if space != null:
				var gp := global_position
				_downwash_ray_q.from = gp + Vector3.UP * 0.10
				_downwash_ray_q.to = gp + Vector3.DOWN * (DOWNWASH_MAX_ALT + 0.5)
				var has_hit := space.intersect_ray_into(_downwash_ray_q, _ray_result)
				var water_y := -1000.0
				var tree := get_tree()
				var scene := tree.current_scene if tree != null else null
				if scene != null and scene.has_method("_map_water_level"):
					water_y = float(scene.call("_map_water_level"))
				var h_water := gp.y - water_y
				var found := false
				if water_y > -500.0 and h_water >= 0.05 and h_water < DOWNWASH_MAX_ALT \
						and (not has_hit or _ray_result.position.y < water_y + 0.08):
					_downwash_over_water = true
					_downwash_surface_pos = Vector3(gp.x, water_y + 0.04, gp.z)
					_downwash_agl = h_water
					found = true
				elif has_hit and _ray_result.normal.y > 0.55:
					var hp: Vector3 = _ray_result.position
					var agl := gp.y - hp.y
					if agl >= 0.0 and agl < DOWNWASH_MAX_ALT:
						_downwash_over_water = false
						_downwash_surface_pos = hp + Vector3.UP * 0.10
						_downwash_agl = agl
						found = true
				if found:
					var prox := pow(clampf(1.0 - _downwash_agl / DOWNWASH_MAX_ALT, 0.0, 1.0), 1.35)
					var drive := clampf(maxf(throttle, avg_rpm_norm), 0.18, 1.0)
					_downwash_strength = prox * drive

		if _downwash_strength > 0.04:
			if not _downwash_over_water:
				_downwash_dust_gp.global_position = _downwash_surface_pos
				_downwash_dust_gp.scale = Vector3.ONE * mass_scale
				_downwash_dust_gp.amount_ratio = clampf(_downwash_strength, 0.14, 1.0)
				_downwash_dust_gp.emitting = true
				_downwash_spray_gp.emitting = false
				if _downwash_agl < 2.2 and _fpv_camera_cached != null \
						and is_instance_valid(_fpv_camera_cached) \
						and _fpv_camera_cached.has_method("trigger_lens_splash"):
					_fpv_camera_cached.call("trigger_lens_splash", 0.0, clampf(_downwash_strength * 0.28, 0.0, 0.30))
			else:
				_downwash_spray_gp.global_position = _downwash_surface_pos + Vector3.UP * 0.06
				_downwash_spray_gp.scale = Vector3.ONE * mass_scale
				_downwash_spray_gp.amount_ratio = clampf(_downwash_strength, 0.16, 1.0)
				_downwash_spray_gp.emitting = true
				_downwash_dust_gp.emitting = false
				_downwash_ripple_timer -= delta
				if _downwash_ripple_timer <= 0.0:
					_downwash_ripple_timer = lerpf(0.36, 0.20, _downwash_strength)
					_spawn_downwash_ripple(_downwash_surface_pos, mass_scale, _downwash_strength)
				if _downwash_agl < 2.4 and _fpv_camera_cached != null \
						and is_instance_valid(_fpv_camera_cached) \
						and _fpv_camera_cached.has_method("trigger_lens_splash"):
					_fpv_camera_cached.call("trigger_lens_splash", clampf(_downwash_strength * 0.42, 0.0, 0.45), 0.0)
		else:
			_downwash_dust_gp.emitting = false
			_downwash_spray_gp.emitting = false

	# Step pooled water-ripple rings
	for slot in _downwash_ripples:
		if not bool(slot["active"]):
			continue
		var age := float(slot["age"]) + delta
		var dur := maxf(float(slot["duration"]), 0.1)
		var mi := slot["mesh"] as MeshInstance3D
		if age >= dur or mi == null or not is_instance_valid(mi):
			slot["active"] = false
			if mi != null and is_instance_valid(mi):
				mi.visible = false
			continue
		slot["age"] = age
		var t := clampf(age / dur, 0.0, 1.0)
		var r := lerpf(float(slot["start_radius"]), float(slot["max_radius"]), 1.0 - pow(1.0 - t, 1.8))
		mi.scale = Vector3(r, 1.0, r)
		var rmat := slot["mat"] as ShaderMaterial
		if rmat != null:
			rmat.set_shader_parameter("progress", t)
			rmat.set_shader_parameter("intensity", float(slot["intensity"]))


func _spawn_downwash_ripple(surface_pos: Vector3, mass_scale: float, strength: float) -> void:
	for slot in _downwash_ripples:
		if bool(slot["active"]):
			continue
		var mi := slot["mesh"] as MeshInstance3D
		var rmat := slot["mat"] as ShaderMaterial
		if mi == null or not is_instance_valid(mi) or rmat == null:
			continue
		slot["active"] = true
		slot["age"] = 0.0
		slot["duration"] = lerpf(1.05, 0.82, strength)
		slot["start_radius"] = 0.45 * mass_scale
		slot["max_radius"] = (1.85 + strength * 0.85) * mass_scale
		slot["intensity"] = clampf(0.28 + strength * 0.32, 0.22, 0.58)
		mi.global_position = surface_pos
		mi.rotation = Vector3(0.0, randf() * TAU, 0.0)
		mi.scale = Vector3(float(slot["start_radius"]), 1.0, float(slot["start_radius"]))
		mi.visible = true
		rmat.set_shader_parameter("progress", 0.0)
		rmat.set_shader_parameter("intensity", float(slot["intensity"]))
		rmat.set_shader_parameter("seed", randf() * 64.0)
		return


func _resolve_scene_sun() -> DirectionalLight3D:
	if _sun_ref != null:
		var cached: Object = _sun_ref.get_ref()
		if cached is DirectionalLight3D and is_instance_valid(cached) and (cached as Node).is_inside_tree():
			return cached as DirectionalLight3D
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene == null:
		return null
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = scene.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		_sun_ref = weakref(sun)
	return sun


func _update_fpv_prop_blur(model: Node3D, rpms: Array, is_fpv_view: bool,
		delta: float = 0.016) -> void:
	var sun_dir := Vector3(0.45, 0.72, 0.52)
	var sun_col := Color(1.0, 0.95, 0.86)
	var sun := _resolve_scene_sun()
	if sun != null and sun.is_visible_in_tree():
		sun_dir = sun.global_transform.basis.z.normalized()
		sun_col = sun.light_color
	DroneCatalog.DronePropellerSystem.update_fpv_prop_blur(model, rpms, is_fpv_view, sun_dir, sun_col, delta)


func _exit_tree() -> void:
	if _downwash_root != null and is_instance_valid(_downwash_root):
		_downwash_root.queue_free()
	_downwash_root = null
	_downwash_dust_gp = null
	_downwash_spray_gp = null
	_downwash_ripples.clear()
	if _propwash_audio != null and is_instance_valid(_propwash_audio):
		_propwash_audio.stop()
		_propwash_audio.stream = null
	if _motor_audio != null and is_instance_valid(_motor_audio):
		_motor_audio.stop()
		_motor_audio.stream = null
	var tc_node := get_node_or_null("/root/TouchControls")
	if tc_node != null and tc_node.has_signal("mode_changed") \
			and tc_node.is_connected("mode_changed", _on_touch_mode_changed):
		tc_node.disconnect("mode_changed", _on_touch_mode_changed)
	if QuadSettings != null and QuadSettings.settings_updated.is_connected(_on_quad_settings_updated):
		QuadSettings.settings_updated.disconnect(_on_quad_settings_updated)
	if GameSettings != null and GameSettings.hud_config_updated.is_connected(_on_hud_config_updated):
		GameSettings.hud_config_updated.disconnect(_on_hud_config_updated)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _downwash_root != null and is_instance_valid(_downwash_root) and _downwash_root.get_parent() == null:
			_downwash_root.free()
		if control_profile != null and is_instance_valid(control_profile) and control_profile.get_parent() == null:
			control_profile.free()
		if hud != null and is_instance_valid(hud) and hud.get_parent() == null:
			hud.free()
