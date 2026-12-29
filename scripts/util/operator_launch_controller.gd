## First-person operator drone launch sequence (combat missions only).
##
## Finite state machine:
##   OPERATOR_HOLDING     - operator holds the real selected drone model in gloved hands
##   PLACEMENT_PREVIEW    - 1.0-3.8 m raycast places a real semi-transparent PBR preview
##                          + thin tactical ring aligned to the surface normal
##   PLACING_AND_GOGGLES  - ~1.0 s crouch, drone placement, goggles put-on, VTX static burst + ESC beep
##   FPV_FLIGHT           - control passes to Drone/FPVCamera and standard Betaflight/Acro flight;
##                          all operator visuals/raycasts/UI are hidden and disabled (0% FPS overhead)
class_name OperatorLaunchController
extends Node3D

signal launch_completed(from_quick_start: bool)

enum State {
	OPERATOR_HOLDING,
	PLACEMENT_PREVIEW,
	PLACING_AND_GOGGLES,
	FPV_FLIGHT,
}

const ARMS_GLB_PATH := "res://Assets/Models/Operator/fps_tactical_arms.glb"
const RELAY_PACK_GLB_PATH := "res://Assets/Models/Operator/operator_relay_pack.glb"
const FOOTSTEP_PATHS := [
	"res://Assets/Audio/SFX/Combat/footstep_1.wav",
	"res://Assets/Audio/SFX/Combat/footstep_2.wav",
	"res://Assets/Audio/SFX/Combat/footstep_3.wav",
]
const VTX_STATIC_PATH := "res://Assets/Audio/SFX/Combat/ew_static_loop.wav"
const ESC_ARM_PATH := "res://Assets/Audio/SFX/Drone/esc_arm.wav"

const EYE_HEIGHT := 1.58
const CROUCH_DROP := 0.18
const CAMERA_FOV := 68.0
const CAMERA_NEAR := 0.03
const CAMERA_FAR := 2500.0
const PITCH_MIN_DEG := -75.0
const PITCH_MAX_DEG := 65.0
const GamepadNavigationScript := preload("res://scripts/util/gamepad_navigation.gd")
const GAMEPAD_LOOK_SPEED := 2.2
const WALK_SPEED := 3.8
const WALK_ACCEL := 14.0
const GRAVITY := 9.81
const SAFE_WALK_RADIUS := 55.0
const OPERATOR_MAX_STEP_DROP := 1.65
const OPERATOR_WATER_MARGIN := 0.20

const PLACE_DIST_MIN := 1.0
const PLACE_DIST_MAX := 3.8
const MAX_SLOPE_DEG := 25.0
const MIN_OPERATOR_CLEARANCE := 0.72

const PLACE_TOTAL_DURATION := 1.00
const PLACE_DROP_END := 0.52
const PLACE_GOGGLES_RAISE_END := 0.78
const GOGGLES_BLACKOUT_DURATION := 0.22

const RING_VALID_COLOR := Color(0.84, 0.96, 0.86, 0.86)
const RING_INVALID_COLOR := Color(0.92, 0.28, 0.24, 0.88)
const PREVIEW_VALID_ALPHA := 0.65
const PREVIEW_INVALID_TINT := Color(1.0, 0.42, 0.38, 1.0)
const PREVIEW_INVALID_ALPHA := 0.55

const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const MenuUI = preload("res://GUI/ui/MenuUI.gd")

const GOGGLES_SHADER_CODE := """
shader_type canvas_item;

uniform float blackout : hint_range(0.0, 1.0) = 0.0;
uniform float static_amount : hint_range(0.0, 1.0) = 0.0;
uniform float time_sec = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	float r = length(c * vec2(1.0, 1.18));
	float vignette = smoothstep(0.28, 0.72, r);
	float grain = hash12(floor(uv * vec2(320.0, 180.0)) + vec2(fract(time_sec * 17.3) * 100.0, fract(time_sec * 31.7) * 100.0));
	float scan = 0.5 + 0.5 * sin(uv.y * 260.0 + time_sec * 50.0);
	float band = smoothstep(0.90, 1.0, sin(uv.y * 12.0 - time_sec * 18.0));
	vec3 snow = vec3(0.76, 0.80, 0.78) * (grain * 0.85 + scan * 0.15 + band * 0.35);
	vec3 col = mix(vec3(0.012, 0.014, 0.014), snow, static_amount * (0.45 + 0.55 * (1.0 - vignette)));
	float alpha = clamp(blackout * (0.65 + 0.35 * vignette) + static_amount * 0.72, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
"""

static var _arms_scene_cache: PackedScene = null
static var _relay_scene_cache: PackedScene = null
static var _audio_cache: Dictionary = {}
static var _goggles_shader_cache: Shader = null


static func clear_static_caches() -> void:
	_arms_scene_cache = null
	_relay_scene_cache = null
	_audio_cache.clear()
	_goggles_shader_cache = null


static func _load_audio_cached(path: String) -> AudioStream:
	if _audio_cache.has(path):
		return _audio_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var st := load(path) as AudioStream
	if st != null:
		_audio_cache[path] = st
	return st


var state: int = State.OPERATOR_HOLDING
var _active := false
var _level: Node3D = null
var _drone: Node3D = null
var _respawn: Node3D = null
var _fpv_cam: Camera3D = null
var _touch_controls: Node = null
var _elrs_input: Node = null
var _bt_input: Node = null
var _saved_touch_enabled := false
var _saved_barrel_layer := 0
var _saved_barrel_mask := 0
var _saved_barrel_visible := true
var _launch_barrel: StaticBody3D = null

var _operator_body: CharacterBody3D = null
var _operator_col: CollisionShape3D = null
var _operator_head: Node3D = null
var _operator_cam: Camera3D = null
var _viewmodel_rig: Node3D = null
var _held_drone_pivot: Node3D = null
var _held_drone_model: Node3D = null
var _arms_rig: Node3D = null
var _left_arm: Node3D = null
var _right_arm: Node3D = null

var _preview_root: Node3D = null
var _preview_drone_holder: Node3D = null
var _preview_drone_model: Node3D = null
var _preview_materials: Array[Dictionary] = []
var _ground_ring: MeshInstance3D = null
var _ground_ring_mat: StandardMaterial3D = null

var _ui_layer: CanvasLayer = null
var _status_label: Label = null
var _drone_label: Label = null
var _place_btn: Button = null
var _quick_btn: Button = null
var _menu_btn: Button = null
var _aim_dot: Control = null
var _walk_stick_ctrl: Control = null
var _controller_hint_panel: PanelContainer = null
var _controller_hint_label: Label = null
var _goggles_rect: ColorRect = null
var _goggles_mat: ShaderMaterial = null
var _goggles_layer: CanvasLayer = null

var _audio_footsteps: Array[AudioStream] = []
var _sfx_player: AudioStreamPlayer = null
var _static_player: AudioStreamPlayer = null
var _esc_player: AudioStreamPlayer = null
var _footstep_index := 0

var _preset_idx := 0
var _held_scale := 1.0
var _held_fit: Dictionary = {}
var _preview_aabb: AABB = AABB()
var _preview_ground_lift := 0.06
var _preview_radius := 0.35
var _start_origin := Vector3.ZERO
var _last_safe_pos := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.0
var _target_yaw := 0.0
var _target_pitch := 0.0
var _sway_yaw := 0.0
var _sway_pitch := 0.0
var _bob_phase := 0.0
var _breath_phase := 0.0
var _prev_bob_sin := 0.0

var _placement_hit := false
var _placement_valid := false
var _placement_pos := Vector3.ZERO
var _placement_normal := Vector3.UP
var _placement_reason := ""
var _smoothed_preview_pos := Vector3.ZERO
var _smoothed_preview_basis := Basis.IDENTITY
var _has_preview_pose := false

var _place_t := 0.0
var _place_start_body_pos := Vector3.ZERO
var _place_end_body_pos := Vector3.ZERO
var _place_start_pivot_pos := Vector3.ZERO
var _place_start_pivot_rot := Vector3.ZERO
var _place_end_pivot_pos := Vector3.ZERO
var _place_end_pivot_rot := Vector3.ZERO
var _place_start_left_arm_pos := Vector3.ZERO
var _place_start_right_arm_pos := Vector3.ZERO
var _place_start_left_arm_rot := Vector3.ZERO
var _place_start_right_arm_rot := Vector3.ZERO
var _place_start_head_y := EYE_HEIGHT
var _place_start_pitch := 0.0
var _place_end_pitch := 0.0
var _touchdown_played := false
var _goggles_sfx_played := false
var _final_placed_xf := Transform3D.IDENTITY
var _use_touch_ui := false

var _walk_touch_id := -2
var _walk_origin := Vector2.ZERO
var _walk_knob := Vector2.ZERO
var _walk_radius := 76.0
var _touch_move_vec := Vector2.ZERO
var _navigation_gamepad := -1
var _navigation_calibrated_joystick := false
var _navigation_vertical_ready := false
var _controller_ui_mode := false
var _arm_switch_prev := false
var _arm_switch_ready := false
var _placed_via_controller_arm := false
var _arm_edge_frame := -1
var _look_touch_id := -2
var _last_look_pos := Vector2.ZERO

var _ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _clear_ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _probe_ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _footprint_ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _clear_shape_query := PhysicsShapeQueryParameters3D.new()
var _clear_sphere := SphereShape3D.new()
var _relay_pack_node: Node3D = null


func get_state() -> int:
	return state


func is_active() -> bool:
	return _active and state != State.FPV_FLIGHT


func is_closed() -> bool:
	return (not _active) and state == State.FPV_FLIGHT


func is_placement_valid() -> bool:
	return _placement_valid


func get_held_fit() -> Dictionary:
	return _held_fit


func get_operator_camera() -> Camera3D:
	return _operator_cam


func get_preview_root() -> Node3D:
	return _preview_root


func get_relay_pack_node() -> Node3D:
	return _relay_pack_node


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


# ---------------------------------------------------------------------------
# Static AABB Fit Math (shared with headless verification tests)
# ---------------------------------------------------------------------------
static func _is_prop_or_blur_name(n: String) -> bool:
	var low := n.to_lower()
	return low.contains("prop") or low.contains("blade") or low.contains("rotor") \
			or low.contains("blur") or low.contains("disk") or low.contains("spinner")


static func _compute_local_aabb_recursive(node: Node, rel_xf: Transform3D,
		exclude_props: bool, include_out: Array) -> void:
	if node == null:
		return
	var next_xf := rel_xf
	if node is Node3D:
		next_xf = rel_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visible and mi.mesh != null:
			var mname := String(mi.name).to_lower()
			var skip := mname.contains("propblurdisk") or mname.contains("blurdisk")
			if not skip and exclude_props and _is_prop_or_blur_name(mname):
				skip = true
			if not skip:
				var aabb: AABB = next_xf * mi.get_aabb()
				if aabb.position.is_finite() and aabb.size.is_finite() \
						and aabb.size.length_squared() > 1e-8:
					include_out.append(aabb)
	for ch in node.get_children():
		if ch is Node3D and not (ch as Node3D).visible:
			continue
		if exclude_props and _is_prop_or_blur_name(String(ch.name)):
			continue
		_compute_local_aabb_recursive(ch, next_xf, exclude_props, include_out)


static func _merge_aabbs(boxes: Array) -> AABB:
	if boxes.is_empty():
		return AABB()
	var merged: AABB = boxes[0]
	for i in range(1, boxes.size()):
		merged = merged.merge(boxes[i])
	return merged


# Palm contact points in viewmodel space relative to the centered, scaled GLB.
# X is the half span. Y follows the rails/wing underside, Z the support station.
# A combined bounding box also includes landing feet, payloads and tail fins.
const PALM_CONTACTS := {
	"grim7": Vector3(0.078, -0.038, 0.052),
	"grim7m": Vector3(0.080, -0.053, 0.056),
	"strila8": Vector3(0.073, -0.037, 0.056),
	"quad5": Vector3(0.071, -0.039, 0.036),
	"sokil_vtol": Vector3(0.090, -0.104, 0.032),
	"military_fpv": Vector3(0.074, -0.039, 0.055),
	"baba_yaga": Vector3(0.110, -0.052, 0.047),
	"leleka100": Vector3(0.155, -0.014, -0.041),
	"furia": Vector3(0.162, -0.042, 0.015),
	"chaklun_jet": Vector3(0.133, -0.047, 0.026),
	"wraith": Vector3(0.150, -0.066, 0.063),
	"komar": Vector3(0.087, -0.044, 0.046),
	"shmel": Vector3(0.077, -0.044, 0.055),
	"freestyle_3": Vector3(0.078, -0.028, 0.038),
	"freestyle_5": Vector3(0.072, -0.035, 0.037),
	"freestyle_7": Vector3(0.082, -0.035, 0.048),
}

static func compute_model_fit(model: Node3D, preset_idx: int) -> Dictionary:
	var p := DroneCatalog.preset(preset_idx)
	var fallback_dim: Vector3 = p.get("dimensions", Vector3(0.32, 0.12, 0.32))
	var fallback_aabb := AABB(-fallback_dim * 0.5, fallback_dim)

	var full_boxes: Array = []
	var body_boxes: Array = []
	if model != null and is_instance_valid(model):
		_compute_local_aabb_recursive(model, Transform3D.IDENTITY, false, full_boxes)
		_compute_local_aabb_recursive(model, Transform3D.IDENTITY, true, body_boxes)

	var full_aabb := _merge_aabbs(full_boxes)
	if full_aabb.size.length_squared() < 1e-6 or not full_aabb.size.is_finite():
		full_aabb = fallback_aabb

	var body_aabb := _merge_aabbs(body_boxes)
	if body_aabb.size.length_squared() < 1e-6 or not body_aabb.size.is_finite():
		var bs := Vector3(full_aabb.size.x * 0.62, full_aabb.size.y * 0.85, full_aabb.size.z * 0.62)
		body_aabb = AABB(full_aabb.get_center() - bs * 0.5, bs)

	var max_dim := maxf(full_aabb.size.x, maxf(full_aabb.size.y, full_aabb.size.z))
	var held_scale := 1.0
	if max_dim > 0.65:
		held_scale = clampf(0.56 / max_dim, 0.18, 1.0)

	var full_center := full_aabb.get_center()
	var body_center := body_aabb.get_center()
	var scaled_full_size := full_aabb.size * held_scale
	var half_z := scaled_full_size.z * 0.5
	var half_y := scaled_full_size.y * 0.5

	# Keep closest vertex cleanly beyond CAMERA_NEAR (0.03 m) and out of center reticle.
	var hold_dist := clampf(0.36 + half_z + 0.08, 0.44, 0.72)
	var hold_y := clampf(-0.20 - half_y * 0.16, -0.28, -0.16)

	# Dynamic left/right palm contact points derived from the actual chassis/frame AABB.
	# Kept slightly lower and closer to chassis center so palms cradle beneath the frame
	# well clear of rear propeller blades.
	var body_half_x := body_aabb.size.x * 0.5
	var full_half_x := full_aabb.size.x * 0.5
	var grip_half_x := clampf(maxf(body_half_x * 0.90, full_half_x * 0.36) * held_scale, 0.075, 0.215)
	var grip_y_local := body_aabb.position.y + clampf(body_aabb.size.y * 0.05, 0.002, 0.010)
	var grip_z_local := body_center.z + clampf(body_aabb.size.z * 0.04, -0.015, 0.025)

	var grip_y := (grip_y_local - full_center.y) * held_scale
	var grip_z := (grip_z_local - full_center.z) * held_scale

	var preset_id := str(p.get("id", ""))
	var contact: Vector3 = PALM_CONTACTS.get(preset_id, Vector3(grip_half_x, grip_y, grip_z))
	# Give the tall VTOL and the hexacopter landing gear room above the bottom edge.
	if preset_id in ["sokil_vtol", "baba_yaga"]:
		hold_y = -0.178
		hold_dist = 0.74

	return {
		"preset_index": preset_idx,
		"preset_id": str(p.get("id", "")),
		"full_aabb": full_aabb,
		"body_aabb": body_aabb,
		"max_dim": max_dim,
		"held_scale": held_scale,
		"model_offset": -full_center * held_scale,
		"hold_pos": Vector3(0.0, hold_y, -hold_dist),
		"hold_rot_deg": Vector3(13.0, 0.0, 0.0),
		"nearest_z": hold_dist - half_z,
		"left_arm_pos": Vector3(-contact.x, contact.y, contact.z),
		"right_arm_pos": contact,
		"left_arm_rot_deg": Vector3(3.0, 12.0, -8.0),
		"right_arm_rot_deg": Vector3(3.0, -12.0, 8.0),
		"ground_lift": maxf(-full_aabb.position.y, 0.04) + 0.015,
		"footprint_radius": clampf(maxf(full_aabb.size.x, full_aabb.size.z) * 0.56, 0.22, 1.55),
	}


static func compute_held_fit_for_preset(preset_idx: int) -> Dictionary:
	var tmp := Node3D.new()
	var model := DroneCatalog.attach_model(tmp, preset_idx, false)
	var fit := compute_model_fit(model, preset_idx)
	fit["model_valid"] = model != null
	tmp.queue_free()
	return fit


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------
func begin(level: Node3D) -> bool:
	if _active or level == null or not is_instance_valid(level):
		return false
	_level = level
	_remove_operator_relay_pack()
	_active = true
	state = State.OPERATOR_HOLDING
	_preset_idx = Global.drone_preset if Global != null else 0
	_drone = level.get_node_or_null("Drone") as Node3D
	_respawn = level.get_node_or_null("Respawn") as Node3D
	_fpv_cam = _drone.get_node_or_null("FPVCamera") as Camera3D if _drone != null else null
	if _drone == null or not is_instance_valid(_drone):
		push_warning("[OperatorLaunchController] Drone node missing — aborting operator launch safely")
		_active = false
		return false
	_touch_controls = get_node_or_null("/root/TouchControls")
	_use_touch_ui = OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("TOUCH_CONTROLS") or OS.has_environment("MOBILE_UI") \
			or DisplayServer.is_touchscreen_available()
	_placed_via_controller_arm = false
	_arm_edge_frame = -1
	_connect_controller_signals()
	_ensure_elrs_ready_for_operator()
	_refresh_navigation_devices()
	_arm_switch_prev = _is_controller_arm_active()
	_arm_switch_ready = true

	# Freeze & hide the real drone until placement completes.
	if _drone != null:
		_drone.visible = false
		if _drone is RigidBody3D:
			var rb := _drone as RigidBody3D
			rb.freeze = true
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		if _drone.has_method("reset_motion_history"):
			_drone.call("reset_motion_history")
		var fc = _drone.get("flight_controller")
		if fc != null and fc.has_method("reset"):
			fc.call("reset")
		if fc != null and fc.has_method("set_require_disarm_before_arm"):
			fc.call("set_require_disarm_before_arm", false)

	# Temporarily hide and disable the legacy launch barrel so ground placement is natural.
	_launch_barrel = level.get_node_or_null("TacticalLaunchBarrel") as StaticBody3D
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		_saved_barrel_layer = _launch_barrel.collision_layer
		_saved_barrel_mask = _launch_barrel.collision_mask
		_saved_barrel_visible = _launch_barrel.visible
		_launch_barrel.collision_layer = 0
		_launch_barrel.collision_mask = 0
		_launch_barrel.visible = false

	# Suppress flight HUD & TouchControls while in operator preparation phase.
	_set_level_flight_ui_visible(false)
	if _touch_controls != null and is_instance_valid(_touch_controls):
		_saved_touch_enabled = bool(_touch_controls.get("enabled"))
		if _touch_controls.has_method("set_enabled"):
			_touch_controls.call("set_enabled", false)
		elif _touch_controls is CanvasLayer:
			(_touch_controls as CanvasLayer).visible = false

	_build_audio()
	_build_operator_body()
	_build_viewmodel()
	_build_preview_rig()
	_build_ui()

	if _operator_cam == null or not is_instance_valid(_operator_cam) \
			or _viewmodel_rig == null or _preview_root == null or _ui_layer == null:
		push_warning("[OperatorLaunchController] Incomplete rig — restoring FPV camera and skipping")
		cleanup()
		_set_level_flight_ui_visible(true)
		if _drone != null and is_instance_valid(_drone):
			_drone.visible = true
		if _fpv_cam != null and is_instance_valid(_fpv_cam):
			_fpv_cam.current = true
		return false

	if DisplayServer.get_name() != "headless" and not _use_touch_ui:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	refresh_input_mode_ui()
	_update_ui_state()
	set_process(true)
	set_physics_process(true)
	set_process_input(true)
	set_process_unhandled_input(false)
	return true


func _hide_and_disable_operator_nodes() -> void:
	if _static_player != null and is_instance_valid(_static_player) and _static_player.playing:
		_static_player.stop()
	if _sfx_player != null and is_instance_valid(_sfx_player) and _sfx_player.playing:
		_sfx_player.stop()
	if _esc_player != null and is_instance_valid(_esc_player) and _esc_player.playing:
		_esc_player.stop()
	if _operator_cam != null and is_instance_valid(_operator_cam):
		_operator_cam.current = false
	if _operator_body != null and is_instance_valid(_operator_body):
		_operator_body.visible = false
	if _operator_col != null and is_instance_valid(_operator_col):
		_operator_col.disabled = true
	if _held_drone_pivot != null and is_instance_valid(_held_drone_pivot):
		_held_drone_pivot.visible = false
	if _arms_rig != null and is_instance_valid(_arms_rig):
		_arms_rig.visible = false
	if _preview_root != null and is_instance_valid(_preview_root):
		_preview_root.visible = false
	if _place_btn != null and is_instance_valid(_place_btn):
		_place_btn.visible = false
	if _quick_btn != null and is_instance_valid(_quick_btn):
		_quick_btn.visible = false
	if _menu_btn != null and is_instance_valid(_menu_btn):
		_menu_btn.visible = false
	if _walk_stick_ctrl != null and is_instance_valid(_walk_stick_ctrl):
		_walk_stick_ctrl.visible = false
	if _aim_dot != null and is_instance_valid(_aim_dot):
		_aim_dot.visible = false
	if _controller_hint_panel != null and is_instance_valid(_controller_hint_panel):
		_controller_hint_panel.visible = false
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.visible = false
	_walk_touch_id = -2
	_look_touch_id = -2
	_walk_knob = Vector2.ZERO
	_touch_move_vec = Vector2.ZERO
	_navigation_vertical_ready = false
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)


func _remove_operator_relay_pack() -> void:
	if _relay_pack_node != null and is_instance_valid(_relay_pack_node):
		_relay_pack_node.queue_free()
		_relay_pack_node = null
	if _level != null and is_instance_valid(_level):
		var stray := _level.get_node_or_null("OperatorRelayPack")
		if stray != null and is_instance_valid(stray) and not stray.is_queued_for_deletion():
			stray.queue_free()


func _free_operator_3d_nodes() -> void:
	if _operator_cam != null and is_instance_valid(_operator_cam):
		_operator_cam.current = false
	if _operator_col != null and is_instance_valid(_operator_col):
		_operator_col.disabled = true
	if _operator_body != null and is_instance_valid(_operator_body):
		_operator_body.visible = false
		_operator_body.queue_free()
	if _preview_root != null and is_instance_valid(_preview_root):
		_preview_root.visible = false
		_preview_root.queue_free()
	_operator_body = null
	_operator_col = null
	_operator_head = null
	_operator_cam = null
	_viewmodel_rig = null
	_held_drone_pivot = null
	_held_drone_model = null
	_arms_rig = null
	_left_arm = null
	_right_arm = null
	_preview_root = null
	_preview_drone_holder = null
	_preview_drone_model = null
	_ground_ring = null
	_ground_ring_mat = null
	_preview_materials.clear()
	_remove_operator_relay_pack()


func force_close_to_fpv(restore_hud: bool = true) -> void:
	var was_open := _active or state != State.FPV_FLIGHT \
			or (_ui_layer != null and is_instance_valid(_ui_layer) and _ui_layer.visible)
	state = State.FPV_FLIGHT
	_active = false
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		_launch_barrel.collision_layer = _saved_barrel_layer
		_launch_barrel.collision_mask = _saved_barrel_mask
		_launch_barrel.visible = _saved_barrel_visible
	if _goggles_rect != null and is_instance_valid(_goggles_rect):
		_goggles_rect.visible = false
	if _goggles_mat != null:
		_goggles_mat.set_shader_parameter("blackout", 0.0)
		_goggles_mat.set_shader_parameter("static_amount", 0.0)
	_hide_and_disable_operator_nodes()
	if _drone != null and is_instance_valid(_drone):
		_drone.visible = true
	if _fpv_cam != null and is_instance_valid(_fpv_cam):
		_fpv_cam.current = true
	_free_operator_3d_nodes()
	if restore_hud and was_open:
		if _level != null and is_instance_valid(_level) \
				and _level.has_method("_restore_full_flight_hud_after_operator"):
			_level.call("_restore_full_flight_hud_after_operator")
		else:
			_set_level_flight_ui_visible(true)
			if _touch_controls != null and is_instance_valid(_touch_controls) \
					and (_saved_touch_enabled or _use_touch_ui):
				if _touch_controls.has_method("set_enabled"):
					_touch_controls.call("set_enabled", true)
				elif _touch_controls is CanvasLayer:
					(_touch_controls as CanvasLayer).visible = true
				if _touch_controls.has_method("reapply_layout"):
					_touch_controls.call("reapply_layout")


func cleanup() -> void:
	_disconnect_controller_signals()
	if _launch_barrel != null and is_instance_valid(_launch_barrel) and state != State.FPV_FLIGHT:
		_launch_barrel.collision_layer = _saved_barrel_layer
		_launch_barrel.collision_mask = _saved_barrel_mask
		_launch_barrel.visible = _saved_barrel_visible
	_hide_and_disable_operator_nodes()
	_free_operator_3d_nodes()
	if _goggles_rect != null and is_instance_valid(_goggles_rect):
		_goggles_rect.visible = false
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.queue_free()
		_ui_layer = null
	if _goggles_layer != null and is_instance_valid(_goggles_layer):
		_goggles_layer.queue_free()
		_goggles_layer = null
	state = State.FPV_FLIGHT
	_active = false


func _ready() -> void:
	_connect_controller_signals()
	_refresh_navigation_devices()


func _resolve_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	var loop := Engine.get_main_loop()
	if loop is SceneTree and (loop as SceneTree).root != null:
		return (loop as SceneTree).root.get_node_or_null(node_name)
	return null


func _connect_controller_signals() -> void:
	if not Input.joy_connection_changed.is_connected(_on_navigation_gamepad_changed):
		Input.joy_connection_changed.connect(_on_navigation_gamepad_changed)
	var elrs := _resolve_autoload("ElrsWifiInput")
	if elrs != null and is_instance_valid(elrs):
		_elrs_input = elrs
		if elrs.has_signal("status_changed") \
				and not elrs.is_connected("status_changed", _on_elrs_status_changed):
			elrs.connect("status_changed", _on_elrs_status_changed)
		if elrs.has_signal("connection_changed") \
				and not elrs.is_connected("connection_changed", _on_elrs_connection_changed):
			elrs.connect("connection_changed", _on_elrs_connection_changed)
		if elrs.has_signal("arm_state_changed") \
				and not elrs.is_connected("arm_state_changed", _on_elrs_arm_state_changed):
			elrs.connect("arm_state_changed", _on_elrs_arm_state_changed)
	var bt := _resolve_autoload("BluetoothControllerInput")
	if bt != null and is_instance_valid(bt):
		_bt_input = bt
		if bt.has_signal("status_changed") \
				and not bt.is_connected("status_changed", _on_bt_status_changed):
			bt.connect("status_changed", _on_bt_status_changed)
		if bt.has_signal("connection_changed") \
				and not bt.is_connected("connection_changed", _on_bt_connection_changed):
			bt.connect("connection_changed", _on_bt_connection_changed)
		if bt.has_signal("arm_state_changed") \
				and not bt.is_connected("arm_state_changed", _on_bt_arm_state_changed):
			bt.connect("arm_state_changed", _on_bt_arm_state_changed)
	var tc := _touch_controls if (_touch_controls != null and is_instance_valid(_touch_controls)) \
			else _resolve_autoload("TouchControls")
	if tc != null and is_instance_valid(tc):
		_touch_controls = tc
		if tc.has_signal("mode_changed") \
				and not tc.is_connected("mode_changed", _on_touch_mode_changed):
			tc.connect("mode_changed", _on_touch_mode_changed)


func _disconnect_controller_signals() -> void:
	if Input.joy_connection_changed.is_connected(_on_navigation_gamepad_changed):
		Input.joy_connection_changed.disconnect(_on_navigation_gamepad_changed)
	var elrs := _elrs_input if (_elrs_input != null and is_instance_valid(_elrs_input)) \
			else _resolve_autoload("ElrsWifiInput")
	if elrs != null and is_instance_valid(elrs):
		if elrs.has_signal("status_changed") \
				and elrs.is_connected("status_changed", _on_elrs_status_changed):
			elrs.disconnect("status_changed", _on_elrs_status_changed)
		if elrs.has_signal("connection_changed") \
				and elrs.is_connected("connection_changed", _on_elrs_connection_changed):
			elrs.disconnect("connection_changed", _on_elrs_connection_changed)
		if elrs.has_signal("arm_state_changed") \
				and elrs.is_connected("arm_state_changed", _on_elrs_arm_state_changed):
			elrs.disconnect("arm_state_changed", _on_elrs_arm_state_changed)
	_elrs_input = null
	var bt := _bt_input if (_bt_input != null and is_instance_valid(_bt_input)) \
			else _resolve_autoload("BluetoothControllerInput")
	if bt != null and is_instance_valid(bt):
		if bt.has_signal("status_changed") \
				and bt.is_connected("status_changed", _on_bt_status_changed):
			bt.disconnect("status_changed", _on_bt_status_changed)
		if bt.has_signal("connection_changed") \
				and bt.is_connected("connection_changed", _on_bt_connection_changed):
			bt.disconnect("connection_changed", _on_bt_connection_changed)
		if bt.has_signal("arm_state_changed") \
				and bt.is_connected("arm_state_changed", _on_bt_arm_state_changed):
			bt.disconnect("arm_state_changed", _on_bt_arm_state_changed)
	_bt_input = null
	var tc := _touch_controls if (_touch_controls != null and is_instance_valid(_touch_controls)) \
			else _resolve_autoload("TouchControls")
	if tc != null and is_instance_valid(tc) and tc.has_signal("mode_changed") \
			and tc.is_connected("mode_changed", _on_touch_mode_changed):
		tc.disconnect("mode_changed", _on_touch_mode_changed)


func _on_navigation_gamepad_changed(_device: int, _connected: bool) -> void:
	if is_active():
		_refresh_navigation_devices()
		refresh_input_mode_ui()


func _on_elrs_status_changed(_status: String) -> void:
	if is_active():
		refresh_input_mode_ui()


func _on_elrs_connection_changed(_connected: bool) -> void:
	if is_active():
		refresh_input_mode_ui()


func _on_touch_mode_changed(_using_touch: bool) -> void:
	if is_active():
		refresh_input_mode_ui()


func _on_elrs_arm_state_changed(is_on: bool) -> void:
	if not is_active():
		return
	if _configured_input_mode() == "touch":
		return
	if not _is_elrs_stream_active(_resolve_elrs(), 3500):
		return
	var prev := _arm_switch_prev
	_arm_switch_prev = is_on
	_arm_switch_ready = true
	if is_on and not prev:
		_handle_controller_arm_rising_edge()


func _on_bt_status_changed(_status: String) -> void:
	if is_active():
		refresh_input_mode_ui()


func _on_bt_connection_changed(_connected: bool) -> void:
	if is_active():
		_refresh_navigation_devices()
		refresh_input_mode_ui()


func _on_bt_arm_state_changed(is_on: bool) -> void:
	if not is_active():
		return
	if _configured_input_mode() == "touch":
		return
	if _is_elrs_stream_active(_resolve_elrs(), 3500):
		return
	if not _is_bt_active():
		return
	var prev := _arm_switch_prev
	_arm_switch_prev = is_on
	_arm_switch_ready = true
	if is_on and not prev:
		_handle_controller_arm_rising_edge()


func _resolve_bt() -> Node:
	if _bt_input != null and is_instance_valid(_bt_input):
		return _bt_input
	var bt := _resolve_autoload("BluetoothControllerInput")
	if bt != null and is_instance_valid(bt):
		_bt_input = bt
	return _bt_input


func _is_bt_active() -> bool:
	var bt := _resolve_bt()
	return bt != null and bt.has_method("is_active") and bool(bt.call("is_active"))


func _resolve_elrs() -> Node:
	if _elrs_input != null and is_instance_valid(_elrs_input):
		return _elrs_input
	var elrs := _resolve_autoload("ElrsWifiInput")
	if elrs != null and is_instance_valid(elrs):
		_elrs_input = elrs
	return _elrs_input


func _is_elrs_stream_active(elrs: Node, max_age_ms: int = 3500) -> bool:
	if elrs == null or not is_instance_valid(elrs):
		return false
	if elrs.has_method("is_stream_active"):
		return bool(elrs.call("is_stream_active", max_age_ms))
	return bool(elrs.get("valid"))


func _configured_input_mode() -> String:
	if Global != null and Global.get("menu_settings") is Dictionary:
		return str((Global.get("menu_settings") as Dictionary).get("touch_input_mode", "auto")).to_lower()
	return "auto"


func _ensure_elrs_ready_for_operator() -> void:
	var elrs := _resolve_elrs()
	if elrs == null:
		return
	var cfg_mode := _configured_input_mode()
	var gs := _resolve_autoload("GameSettings")
	var wifi_enabled := OS.get_name() != "iOS" or OS.has_environment("ELRS_WIFI") \
			or (gs != null and gs.get("hud_config") is Dictionary \
			and bool((gs.get("hud_config") as Dictionary).get("elrs_wifi_enabled", false)))
	if (cfg_mode == "controller" or wifi_enabled) and elrs.has_method("ensure_started"):
		elrs.call("ensure_started", not _is_elrs_stream_active(elrs, 3500))
	if elrs.has_method("poll_now"):
		elrs.call("poll_now")


func has_live_controller_signal() -> bool:
	var elrs := _resolve_elrs()
	if _is_elrs_stream_active(elrs, 3500):
		return true
	if _is_bt_active():
		return true
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return false
	if _navigation_calibrated_joystick and Controls != null \
			and Controls.active_device >= 0 and pads.has(Controls.active_device):
		return true
	if _navigation_gamepad >= 0 and pads.has(_navigation_gamepad):
		return true
	if Controls != null and Controls.active_device >= 0 \
			and pads.has(Controls.active_device) \
			and Controls.has_method("has_radio_sticks") \
			and bool(Controls.call("has_radio_sticks")):
		return true
	return false


func _refresh_navigation_devices() -> void:
	_navigation_gamepad = GamepadNavigationScript.first_standard_gamepad()
	_navigation_calibrated_joystick = false
	_navigation_vertical_ready = false
	if Controls == null:
		return
	var device := Controls.ensure_active_joypad()
	if device < 0:
		return
	var device_name := Input.get_joy_name(device).to_lower()
	var is_radio_joystick := not Input.is_joy_known(device) \
			or "edgetx" in device_name or "radiomaster" in device_name \
			or "opentx" in device_name or "pocket" in device_name \
			or "boxer" in device_name or "zorro" in device_name \
			or "tx16" in device_name or "jumper" in device_name \
			or "tbs" in device_name or "tango" in device_name \
			or "mambo" in device_name or "frsky" in device_name \
			or "betafpv" in device_name or "elrs" in device_name \
			or "expresslrs" in device_name or "radio" in device_name \
			or "commando" in device_name
	if not is_radio_joystick:
		return
	for channel in ["roll", "pitch", "yaw", "throttle"]:
		if not Controls.has_stick_binding(channel):
			return
	_navigation_calibrated_joystick = true


func is_controller_mode_active() -> bool:
	if _configured_input_mode() == "touch":
		return false
	# Only hide touch walk stick and Place Drone button when a physical
	# controller or ExpressLRS Wi-Fi TX is actively delivering live signal.
	# Never strand the player without controls if the radio is disconnected.
	return has_live_controller_signal()


func refresh_input_mode_ui() -> void:
	_controller_ui_mode = is_controller_mode_active()
	var prep_visible := is_active() and state != State.PLACING_AND_GOGGLES
	if _walk_stick_ctrl != null and is_instance_valid(_walk_stick_ctrl):
		_walk_stick_ctrl.visible = prep_visible and _use_touch_ui and not _controller_ui_mode
	if _controller_ui_mode:
		_walk_touch_id = -2
		_walk_knob = Vector2.ZERO
		_touch_move_vec = Vector2.ZERO
	if _place_btn != null and is_instance_valid(_place_btn):
		_place_btn.visible = prep_visible and not _controller_ui_mode
	if _controller_hint_panel != null and is_instance_valid(_controller_hint_panel):
		_controller_hint_panel.visible = prep_visible and _controller_ui_mode
	if _controller_hint_label != null and is_instance_valid(_controller_hint_label):
		_controller_hint_label.text = _tx(
				"СТІКИ — ХОДЬБА / ОГЛЯД · ARM — ПОСТАВИТИ ДРОН",
				"STICKS — MOVE / LOOK · ARM — PLACE DRONE")
	if _quick_btn != null and is_instance_valid(_quick_btn):
		_quick_btn.visible = prep_visible
	if _menu_btn != null and is_instance_valid(_menu_btn):
		_menu_btn.visible = prep_visible
	_update_ui_state()


func _exit_tree() -> void:
	_disconnect_controller_signals()
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.queue_free()
	if _goggles_layer != null and is_instance_valid(_goggles_layer):
		_goggles_layer.queue_free()


func _set_level_flight_ui_visible(vis: bool) -> void:
	if _level == null or not is_instance_valid(_level):
		return
	var hud = _level.get("_hud")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = vis
	var chud := _level.get_node_or_null("CombatHUD")
	if chud is CanvasLayer:
		(chud as CanvasLayer).visible = vis and Global.play_mode == Global.PlayMode.COMBAT
	var fov_ov := _level.get_node_or_null("FPVOverlay")
	if fov_ov is CanvasLayer:
		if not vis:
			(fov_ov as CanvasLayer).visible = false
		elif fov_ov.has_method("_update_auto_visibility"):
			fov_ov.call("_update_auto_visibility")
	var help_ov := _level.get_node_or_null("Help")
	if help_ov is CanvasLayer and not vis:
		(help_ov as CanvasLayer).visible = false
	if _drone != null and is_instance_valid(_drone):
		var dhud = _drone.get("hud")
		if dhud is CanvasItem:
			(dhud as CanvasItem).visible = vis


# ---------------------------------------------------------------------------
# Scene Construction
# ---------------------------------------------------------------------------
func _build_audio() -> void:
	_audio_footsteps.clear()
	for p in FOOTSTEP_PATHS:
		var st := _load_audio_cached(p)
		if st != null:
			_audio_footsteps.append(st)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "OperatorSfxPlayer"
	_sfx_player.bus = &"Master"
	add_child(_sfx_player)

	_static_player = AudioStreamPlayer.new()
	_static_player.name = "VtxStaticPlayer"
	_static_player.bus = &"Master"
	_static_player.stream = _load_audio_cached(VTX_STATIC_PATH)
	add_child(_static_player)

	_esc_player = AudioStreamPlayer.new()
	_esc_player.name = "EscBeepPlayer"
	_esc_player.bus = &"Master"
	_esc_player.stream = _load_audio_cached(ESC_ARM_PATH)
	add_child(_esc_player)


func _build_operator_body() -> void:
	_operator_body = CharacterBody3D.new()
	_operator_body.name = "OperatorBody"
	_operator_body.collision_layer = 0
	_operator_body.collision_mask = 1
	_operator_body.floor_snap_length = 0.54
	_operator_body.floor_max_angle = deg_to_rad(50.0)
	add_child(_operator_body)

	_operator_col = CollisionShape3D.new()
	_operator_col.name = "OperatorCapsule"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.68
	_operator_col.shape = cap
	_operator_col.position = Vector3(0.0, 0.84, 0.0)
	_operator_body.add_child(_operator_col)

	var spawn_pos := _respawn.global_position if _respawn != null else Vector3.ZERO
	var spawn_yaw := _respawn.global_rotation.y if _respawn != null else 0.0
	var ref_y: float = spawn_pos.y if _respawn != null \
			else (float(_level.get("_ground_y")) if _level != null and _level.get("_ground_y") != null else 0.0)
	var ground_y := _sample_ground_y(spawn_pos.x, spawn_pos.z, ref_y)
	_start_origin = Vector3(spawn_pos.x, ground_y + 0.02, spawn_pos.z)
	_last_safe_pos = _start_origin
	_operator_body.global_position = _start_origin
	_yaw = spawn_yaw
	_target_yaw = spawn_yaw
	_pitch = deg_to_rad(-10.0)
	_target_pitch = _pitch
	_operator_body.rotation = Vector3(0.0, _yaw, 0.0)

	_operator_head = Node3D.new()
	_operator_head.name = "OperatorHead"
	_operator_head.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	_operator_head.rotation = Vector3(_pitch, 0.0, 0.0)
	_operator_body.add_child(_operator_head)

	_operator_cam = Camera3D.new()
	_operator_cam.name = "OperatorCamera"
	_operator_cam.fov = CAMERA_FOV
	_operator_cam.near = CAMERA_NEAR
	_operator_cam.far = CAMERA_FAR
	_operator_cam.cull_mask = 1
	_operator_head.add_child(_operator_cam)
	_operator_cam.current = true
	if _fpv_cam != null:
		_fpv_cam.current = false


func _sample_ground_y(x: float, z: float, fallback_y: float) -> float:
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var excl := _build_ray_exclude()
		# First probe a local vertical window around fallback_y so overhead
		# decks, cranes, bridges or viaducts do not steal the ground hit, while
		# elevated platforms (e.g. OilRigLevel deck at ~50 m) are found cleanly.
		var q_local := PhysicsRayQueryParameters3D.create(
				Vector3(x, fallback_y + 2.5, z),
				Vector3(x, fallback_y - 12.0, z))
		q_local.collision_mask = 1
		q_local.collide_with_areas = false
		q_local.exclude = excl
		var hit_local := w3d.direct_space_state.intersect_ray(q_local)
		if not hit_local.is_empty():
			return float((hit_local["position"] as Vector3).y)
		var q := PhysicsRayQueryParameters3D.create(
				Vector3(x, fallback_y + 35.0, z),
				Vector3(x, fallback_y - 35.0, z))
		q.collision_mask = 1
		q.collide_with_areas = false
		q.exclude = excl
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return float((hit["position"] as Vector3).y)
	return fallback_y


func _build_ray_exclude() -> Array[RID]:
	var arr: Array[RID] = []
	if _operator_body != null and is_instance_valid(_operator_body):
		arr.append(_operator_body.get_rid())
	if _drone is CollisionObject3D and is_instance_valid(_drone):
		arr.append((_drone as CollisionObject3D).get_rid())
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		arr.append(_launch_barrel.get_rid())
	return arr


func _build_viewmodel() -> void:
	_viewmodel_rig = Node3D.new()
	_viewmodel_rig.name = "ViewModelRig"
	_operator_cam.add_child(_viewmodel_rig)

	_held_drone_pivot = Node3D.new()
	_held_drone_pivot.name = "HeldDronePivot"
	_viewmodel_rig.add_child(_held_drone_pivot)

	_held_drone_model = DroneCatalog.attach_model(_held_drone_pivot, _preset_idx, false)
	var p := DroneCatalog.preset(_preset_idx)
	var has_wh := int(p.get("payload", 0)) > 0 and not bool(p.get("has_drop", false))
	var has_wpn := _level != null and _level.has_method("_has_mounted_weapon") and bool(_level.call("_has_mounted_weapon"))
	if _held_drone_model != null:
		DroneCatalog.apply_ufds_fpv_visibility(_held_drone_model, _preset_idx, Vector3.ZERO, true, has_wh, has_wpn)
		_prepare_static_model(_held_drone_model)

	_arms_rig = _instantiate_arms_glb()
	_arms_rig.name = "ArmsRig"
	_held_drone_pivot.add_child(_arms_rig)
	_left_arm = _arms_rig.find_child("LeftArm", true, false) as Node3D
	_right_arm = _arms_rig.find_child("RightArm", true, false) as Node3D

	_apply_aabb_grip_fit()


func _instantiate_arms_glb() -> Node3D:
	if _arms_scene_cache == null and ResourceLoader.exists(ARMS_GLB_PATH):
		_arms_scene_cache = load(ARMS_GLB_PATH) as PackedScene
	if _arms_scene_cache != null:
		var inst := _arms_scene_cache.instantiate() as Node3D
		if inst != null:
			_disable_shadows_recursive(inst)
			return inst
	push_warning("[OperatorLaunchController] Missing tactical arms GLB: " + ARMS_GLB_PATH)
	return Node3D.new()


func _prepare_static_model(model: Node3D) -> void:
	if model == null:
		return
	for ch in model.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mname := String(mi.name).to_lower()
		if mname.contains("propblurdisk") or mname.contains("blurdisk"):
			mi.visible = false


func _disable_shadows_recursive(root: Node3D) -> void:
	for ch in root.find_children("*", "GeometryInstance3D", true, false):
		(ch as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _apply_aabb_grip_fit() -> void:
	_held_fit = compute_model_fit(_held_drone_model, _preset_idx)
	_held_scale = float(_held_fit.get("held_scale", 1.0))
	_preview_aabb = _held_fit.get("full_aabb", AABB()) as AABB
	_preview_ground_lift = float(_held_fit.get("ground_lift", 0.06))
	_preview_radius = float(_held_fit.get("footprint_radius", 0.35))

	if _held_drone_model != null:
		_held_drone_model.scale = _held_drone_model.scale * _held_scale
		_held_drone_model.position = (_held_fit.get("model_offset", Vector3.ZERO) as Vector3)

	_held_drone_pivot.position = _held_fit.get("hold_pos", Vector3(0.0, -0.22, -0.52)) as Vector3
	_held_drone_pivot.rotation_degrees = _held_fit.get("hold_rot_deg", Vector3(8.5, -5.0, 0.0)) as Vector3

	if _arms_rig != null:
		_arms_rig.position = Vector3.ZERO
		_arms_rig.rotation = Vector3.ZERO
		_arms_rig.scale = Vector3.ONE

	if _left_arm != null:
		_left_arm.position = _held_fit.get("left_arm_pos", Vector3(-0.11, -0.02, 0.01)) as Vector3
		_left_arm.rotation_degrees = _held_fit.get("left_arm_rot_deg", Vector3(5.0, 11.0, -7.0)) as Vector3
	if _right_arm != null:
		_right_arm.position = _held_fit.get("right_arm_pos", Vector3(0.11, -0.02, 0.01)) as Vector3
		_right_arm.rotation_degrees = _held_fit.get("right_arm_rot_deg", Vector3(5.0, -11.0, 7.0)) as Vector3


func _build_preview_rig() -> void:
	_preview_root = Node3D.new()
	_preview_root.name = "PlacementPreviewRoot"
	_preview_root.visible = false
	add_child(_preview_root)

	_preview_drone_holder = Node3D.new()
	_preview_drone_holder.name = "PreviewDroneHolder"
	_preview_root.add_child(_preview_drone_holder)

	# Reuse the already-attached held drone model instead of parsing/attaching the GLB a 3rd time.
	if _held_drone_model != null and is_instance_valid(_held_drone_model):
		_preview_drone_model = _held_drone_model.duplicate() as Node3D
		if _preview_drone_model != null:
			_preview_drone_holder.add_child(_preview_drone_model)
			_preview_drone_model.position = Vector3.ZERO
			if _held_scale > 0.001:
				_preview_drone_model.scale = _held_drone_model.scale / _held_scale
			_make_preview_materials_subtle(_preview_drone_model)
	else:
		_preview_drone_model = DroneCatalog.attach_model(_preview_drone_holder, _preset_idx, false)
		var p := DroneCatalog.preset(_preset_idx)
		var has_wh := int(p.get("payload", 0)) > 0 and not bool(p.get("has_drop", false))
		var has_wpn := _level != null and _level.has_method("_has_mounted_weapon") and bool(_level.call("_has_mounted_weapon"))
		if _preview_drone_model != null:
			DroneCatalog.apply_ufds_fpv_visibility(_preview_drone_model, _preset_idx, Vector3.ZERO, true, has_wh, has_wpn)
			_prepare_static_model(_preview_drone_model)
			_make_preview_materials_subtle(_preview_drone_model)
	_preview_drone_holder.position = Vector3(0.0, _preview_ground_lift + 0.04, 0.0)

	_ground_ring = MeshInstance3D.new()
	_ground_ring.name = "TacticalGroundRing"
	_ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ground_ring.mesh = _build_tactical_ring_mesh(_preview_radius)
	_ground_ring.position = Vector3(0.0, 0.04, 0.0)
	_ground_ring_mat = StandardMaterial3D.new()
	_ground_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_ring_mat.render_priority = 5
	_ground_ring.ignore_occlusion_culling = true
	_ground_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground_ring_mat.albedo_color = RING_VALID_COLOR
	_ground_ring.material_override = _ground_ring_mat
	_preview_root.add_child(_ground_ring)


func _make_preview_materials_subtle(model: Node3D) -> void:
	_preview_materials.clear()
	for ch in model.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		var orig_ov := mi.material_override
		mi.material_override = null
		mi.ignore_occlusion_culling = true
		for s in range(mi.mesh.get_surface_count()):
			var src: Material = orig_ov if orig_ov != null else mi.get_active_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var mat: StandardMaterial3D = null
			if src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			elif src is ShaderMaterial:
				mat = StandardMaterial3D.new()
				var bc: Variant = (src as ShaderMaterial).get_shader_parameter("base_color")
				mat.albedo_color = bc as Color if bc is Color else Color(0.28, 0.30, 0.32, 1.0)
				mat.roughness = 0.60
			else:
				mat = StandardMaterial3D.new()
				mat.albedo_color = Color(0.28, 0.30, 0.32, 1.0)
				mat.roughness = 0.60
			if mat == null:
				continue
			var base_col := mat.albedo_color
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.render_priority = 4
			mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, PREVIEW_VALID_ALPHA)
			mi.set_surface_override_material(s, mat)
			_preview_materials.append({"mat": mat, "base_color": base_col})


func _set_preview_valid_visual(valid: bool) -> void:
	if _ground_ring_mat != null:
		# Render only a validated landing marker over decorative ground above its collider.
		_ground_ring_mat.no_depth_test = valid
		_ground_ring_mat.albedo_color = RING_VALID_COLOR if valid else RING_INVALID_COLOR
	for entry in _preview_materials:
		var mat := entry["mat"] as StandardMaterial3D
		var base_col := entry["base_color"] as Color
		if mat == null:
			continue
		mat.no_depth_test = valid
		if valid:
			mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, PREVIEW_VALID_ALPHA).lerp(Color(0.36, 1.0, 0.8, 0.65), 0.65)
		else:
			mat.albedo_color = Color(
					lerpf(base_col.r, PREVIEW_INVALID_TINT.r, 0.45),
					lerpf(base_col.g, PREVIEW_INVALID_TINT.g, 0.45),
					lerpf(base_col.b, PREVIEW_INVALID_TINT.b, 0.45),
					PREVIEW_INVALID_ALPHA)


func _build_tactical_ring_mesh(outer_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner_r := maxf(outer_r - 0.024, outer_r * 0.90)
	var segs := 48
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := cos(a0)
		var s0 := sin(a0)
		var c1 := cos(a1)
		var s1 := sin(a1)
		var p_in0 := Vector3(c0 * inner_r, 0.0, s0 * inner_r)
		var p_out0 := Vector3(c0 * outer_r, 0.0, s0 * outer_r)
		var p_in1 := Vector3(c1 * inner_r, 0.0, s1 * inner_r)
		var p_out1 := Vector3(c1 * outer_r, 0.0, s1 * outer_r)
		st.set_normal(Vector3.UP)
		st.add_vertex(p_in0)
		st.add_vertex(p_out0)
		st.add_vertex(p_out1)
		st.add_vertex(p_in0)
		st.add_vertex(p_out1)
		st.add_vertex(p_in1)
	# Four crisp cardinal micro-ticks pointing outward (subtle forward arrow at -Z).
	var tick_w := 0.014
	for dir_idx in range(4):
		var ang := float(dir_idx) * PI * 0.5
		var fwd := Vector3(sin(ang), 0.0, -cos(ang))
		var right := Vector3(fwd.z, 0.0, -fwd.x)
		var t_len := 0.11 if dir_idx == 0 else 0.065
		var b0 := fwd * outer_r - right * tick_w
		var b1 := fwd * outer_r + right * tick_w
		var tip := fwd * (outer_r + t_len)
		st.set_normal(Vector3.UP)
		st.add_vertex(b0)
		st.add_vertex(b1)
		st.add_vertex(tip)
	return st.commit()


# ---------------------------------------------------------------------------
# UI (iOS Safe Area aware)
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "OperatorLaunchUI"
	_ui_layer.layer = 35
	add_child(_ui_layer)

	var vp := get_viewport()
	var vsize := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	var sm := MenuUI.get_safe_margins(vsize)
	var sl := float(sm.get("left", 0))
	var sr := float(sm.get("right", 0))
	var st := float(sm.get("top", 0))
	var sb := float(sm.get("bottom", 0))

	# Top-left tactical card (Volt Monolith style matching flight HUD)
	var compact_h := vsize.y <= 640.0
	var top_btn_h := 56.0 if compact_h else 66.0
	var quick_btn_w := 248.0 if compact_h else 286.0
	var menu_btn_w := 134.0 if compact_h else 156.0
	var top_font_sz := 17 if compact_h else 19
	var place_w := 312.0 if compact_h else 348.0
	var place_h := 76.0 if compact_h else 86.0

	var info_card := PanelContainer.new()
	info_card.name = "OperatorInfoCard"
	info_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_card.position = Vector2(20.0 + sl, 18.0 + st)
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.055, 0.055, 0.065, 0.90)
	card_sb.border_color = VoltThemeScript.YELLOW_BORDER
	card_sb.border_width_left = 4
	card_sb.border_width_top = 1
	card_sb.border_width_right = 1
	card_sb.border_width_bottom = 1
	card_sb.set_corner_radius_all(10)
	card_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	card_sb.shadow_size = 10
	card_sb.shadow_offset = Vector2(0, 4)
	card_sb.content_margin_left = 15
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 10
	card_sb.content_margin_bottom = 10
	info_card.add_theme_stylebox_override("panel", card_sb)
	_ui_layer.add_child(info_card)

	var info_vb := VBoxContainer.new()
	info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_vb.add_theme_constant_override("separation", 3)
	info_card.add_child(info_vb)

	_drone_label = Label.new()
	_drone_label.text = DroneCatalog.get_drone_name(_preset_idx)
	_drone_label.add_theme_font_override("font", VoltThemeScript.font_display())
	_drone_label.add_theme_font_size_override("font_size", 19 if compact_h else 21)
	_drone_label.add_theme_color_override("font_color", VoltThemeScript.TEXT)
	info_vb.add_child(_drone_label)

	_status_label = Label.new()
	_status_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_status_label.add_theme_font_size_override("font_size", 13 if compact_h else 14)
	_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE)
	info_vb.add_child(_status_label)

	# Top-right Volt Monolith action buttons (large, readable, consistent with flight HUD)
	var top_right := HBoxContainer.new()
	top_right.name = "OperatorTopRightBar"
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right.offset_right = -(20.0 + sr)
	top_right.offset_left = -(quick_btn_w + menu_btn_w + 36.0 + sr)
	top_right.offset_top = 18.0 + st
	top_right.offset_bottom = 18.0 + st + top_btn_h
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 12)
	_ui_layer.add_child(top_right)

	_quick_btn = Button.new()
	_quick_btn.name = "QuickStartButton"
	_quick_btn.text = _tx("ШВИДКИЙ СТАРТ", "QUICK START")
	_quick_btn.custom_minimum_size = Vector2(quick_btn_w, top_btn_h)
	_quick_btn.focus_mode = Control.FOCUS_NONE
	_quick_btn.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	_quick_btn.add_theme_font_size_override("font_size", top_font_sz)
	var q_sb := StyleBoxFlat.new()
	q_sb.bg_color = Color(0.055, 0.055, 0.065, 0.92)
	q_sb.border_color = VoltThemeScript.YELLOW_BORDER
	q_sb.set_border_width_all(2)
	q_sb.set_corner_radius_all(12)
	q_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	q_sb.shadow_size = 10
	q_sb.shadow_offset = Vector2(0, 4)
	q_sb.content_margin_left = 18
	q_sb.content_margin_right = 18
	q_sb.content_margin_top = 8
	q_sb.content_margin_bottom = 8
	_quick_btn.add_theme_stylebox_override("normal", q_sb)
	var q_hov := q_sb.duplicate() as StyleBoxFlat
	q_hov.bg_color = Color(0.14, 0.13, 0.04, 0.96)
	q_hov.border_color = VoltThemeScript.YELLOW
	_quick_btn.add_theme_stylebox_override("hover", q_hov)
	var q_prs := q_sb.duplicate() as StyleBoxFlat
	q_prs.bg_color = VoltThemeScript.YELLOW
	q_prs.border_color = VoltThemeScript.YELLOW
	_quick_btn.add_theme_stylebox_override("pressed", q_prs)
	_quick_btn.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	_quick_btn.add_theme_color_override("font_hover_color", VoltThemeScript.YELLOW_HOVER)
	_quick_btn.add_theme_color_override("font_pressed_color", VoltThemeScript.TEXT_DARK)
	_quick_btn.pressed.connect(quick_start)
	top_right.add_child(_quick_btn)

	_menu_btn = Button.new()
	_menu_btn.name = "OperatorMenuButton"
	_menu_btn.text = _tx("МЕНЮ", "MENU")
	_menu_btn.custom_minimum_size = Vector2(menu_btn_w, top_btn_h)
	_menu_btn.focus_mode = Control.FOCUS_NONE
	_menu_btn.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	_menu_btn.add_theme_font_size_override("font_size", top_font_sz)
	var m_sb := StyleBoxFlat.new()
	m_sb.bg_color = Color(0.055, 0.055, 0.065, 0.92)
	m_sb.border_color = VoltThemeScript.BORDER_STRONG
	m_sb.set_border_width_all(2)
	m_sb.set_corner_radius_all(12)
	m_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	m_sb.shadow_size = 10
	m_sb.shadow_offset = Vector2(0, 4)
	m_sb.content_margin_left = 18
	m_sb.content_margin_right = 18
	m_sb.content_margin_top = 8
	m_sb.content_margin_bottom = 8
	_menu_btn.add_theme_stylebox_override("normal", m_sb)
	var m_hov := m_sb.duplicate() as StyleBoxFlat
	m_hov.bg_color = VoltThemeScript.SURFACE_HOVER
	m_hov.border_color = VoltThemeScript.STONE
	_menu_btn.add_theme_stylebox_override("hover", m_hov)
	var m_prs := m_sb.duplicate() as StyleBoxFlat
	m_prs.bg_color = Color(0.14, 0.13, 0.04, 0.96)
	m_prs.border_color = VoltThemeScript.YELLOW
	_menu_btn.add_theme_stylebox_override("pressed", m_prs)
	_menu_btn.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_menu_btn.add_theme_color_override("font_hover_color", VoltThemeScript.TEXT)
	_menu_btn.add_theme_color_override("font_pressed_color", VoltThemeScript.YELLOW)
	_menu_btn.pressed.connect(_on_pause_pressed)
	top_right.add_child(_menu_btn)

	# Bottom-right large tactile placement button (Volt Monolith primary CTA matching ARM)
	_place_btn = Button.new()
	_place_btn.name = "PlaceDroneButton"
	_place_btn.text = _tx("ПОСТАВИТИ ДРОН", "PLACE DRONE")
	_place_btn.custom_minimum_size = Vector2(place_w, place_h)
	_place_btn.anchor_left = 1.0
	_place_btn.anchor_right = 1.0
	_place_btn.anchor_top = 1.0
	_place_btn.anchor_bottom = 1.0
	_place_btn.offset_right = -(24.0 + sr)
	_place_btn.offset_left = -(24.0 + place_w + sr)
	_place_btn.offset_bottom = -(24.0 + sb)
	_place_btn.offset_top = -(24.0 + place_h + sb)
	_place_btn.focus_mode = Control.FOCUS_NONE
	VoltThemeScript.apply_button_variant(_place_btn, "primary", 14, 22, 12)
	_place_btn.add_theme_font_override("font", VoltThemeScript.font_display())
	_place_btn.add_theme_font_size_override("font_size", 20 if compact_h else 22)

	var p_dis := StyleBoxFlat.new()
	p_dis.bg_color = Color(0.055, 0.055, 0.065, 0.80)
	p_dis.border_color = VoltThemeScript.BORDER
	p_dis.set_border_width_all(2)
	p_dis.set_corner_radius_all(14)
	p_dis.content_margin_left = 22
	p_dis.content_margin_right = 22
	p_dis.content_margin_top = 12
	p_dis.content_margin_bottom = 12
	_place_btn.add_theme_stylebox_override("disabled", p_dis)
	_place_btn.add_theme_color_override("font_disabled_color", VoltThemeScript.STONE_DIM)
	_place_btn.pressed.connect(func(): begin_placement())
	_ui_layer.add_child(_place_btn)

	# Subtle 4 px center dot
	_aim_dot = Control.new()
	_aim_dot.name = "AimDot"
	_aim_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aim_dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aim_dot.draw.connect(_draw_aim_dot)
	_ui_layer.add_child(_aim_dot)

	# Virtual walk stick (bottom-left) for iOS/touch
	_walk_stick_ctrl = Control.new()
	_walk_stick_ctrl.name = "WalkStickOverlay"
	_walk_stick_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_walk_stick_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_walk_stick_ctrl.visible = _use_touch_ui and not _controller_ui_mode
	_walk_stick_ctrl.draw.connect(_draw_walk_stick)
	_walk_origin = Vector2(126.0 + sl, vsize.y - (124.0 + sb))
	_ui_layer.add_child(_walk_stick_ctrl)

	# Compact bottom-center hint pill shown when physical controller mode is active
	_controller_hint_panel = PanelContainer.new()
	_controller_hint_panel.name = "OperatorControllerHint"
	_controller_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controller_hint_panel.anchor_left = 0.5
	_controller_hint_panel.anchor_right = 0.5
	_controller_hint_panel.anchor_top = 1.0
	_controller_hint_panel.anchor_bottom = 1.0
	_controller_hint_panel.offset_left = -310.0
	_controller_hint_panel.offset_right = 310.0
	_controller_hint_panel.offset_top = -(64.0 + sb)
	_controller_hint_panel.offset_bottom = -(20.0 + sb)
	var hint_sb := StyleBoxFlat.new()
	hint_sb.bg_color = Color(0.055, 0.055, 0.065, 0.90)
	hint_sb.border_color = VoltThemeScript.YELLOW_BORDER
	hint_sb.set_border_width_all(2)
	hint_sb.set_corner_radius_all(999)
	hint_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.50)
	hint_sb.shadow_size = 8
	hint_sb.shadow_offset = Vector2(0, 3)
	hint_sb.content_margin_left = 20
	hint_sb.content_margin_right = 20
	hint_sb.content_margin_top = 8
	hint_sb.content_margin_bottom = 8
	_controller_hint_panel.add_theme_stylebox_override("panel", hint_sb)
	_controller_hint_panel.visible = _controller_ui_mode
	_ui_layer.add_child(_controller_hint_panel)

	_controller_hint_label = Label.new()
	_controller_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controller_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_controller_hint_label.add_theme_font_override("font", VoltThemeScript.font_mono())
	_controller_hint_label.add_theme_font_size_override("font_size", 14 if compact_h else 15)
	_controller_hint_label.add_theme_color_override("font_color", VoltThemeScript.STONE)
	_controller_hint_label.text = _tx(
			"СТІКИ — ХОДЬБА / ОГЛЯД · ARM — ПОСТАВИТИ ДРОН",
			"STICKS — MOVE / LOOK · ARM — PLACE DRONE")
	_controller_hint_panel.add_child(_controller_hint_label)

	# Goggles transition overlay (separate high layer so fade-out runs after UI hides)
	_goggles_layer = CanvasLayer.new()
	_goggles_layer.name = "OperatorGogglesOverlay"
	_goggles_layer.layer = 42
	add_child(_goggles_layer)

	_goggles_rect = ColorRect.new()
	_goggles_rect.name = "GogglesStaticRect"
	_goggles_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_goggles_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goggles_rect.visible = false
	if _goggles_shader_cache == null:
		var sh := Shader.new()
		sh.code = GOGGLES_SHADER_CODE
		_goggles_shader_cache = sh
	_goggles_mat = ShaderMaterial.new()
	_goggles_mat.shader = _goggles_shader_cache
	_goggles_mat.set_shader_parameter("blackout", 0.0)
	_goggles_mat.set_shader_parameter("static_amount", 0.0)
	_goggles_rect.material = _goggles_mat
	_goggles_layer.add_child(_goggles_rect)


func _draw_aim_dot() -> void:
	if _aim_dot == null or state == State.PLACING_AND_GOGGLES or state == State.FPV_FLIGHT:
		return
	var c := _aim_dot.size * 0.5
	var col := Color(0.86, 0.96, 0.88, 0.82) if _placement_valid else (
			Color(0.92, 0.34, 0.28, 0.84) if _placement_hit else Color(0.92, 0.94, 0.92, 0.55))
	_aim_dot.draw_circle(c, 3.0, Color(0.0, 0.0, 0.0, 0.45))
	_aim_dot.draw_circle(c, 2.0, col)


func _draw_walk_stick() -> void:
	if _walk_stick_ctrl == null or not _walk_stick_ctrl.visible:
		return
	var base := _walk_origin
	var vp_s := _walk_stick_ctrl.size
	if vp_s.x > 100.0 and vp_s.y > 100.0 and _walk_touch_id == -2:
		var sm := MenuUI.get_safe_margins(vp_s)
		base = Vector2(126.0 + float(sm.get("left", 0)), vp_s.y - (124.0 + float(sm.get("bottom", 0))))
		_walk_origin = base
	_walk_stick_ctrl.draw_circle(base, _walk_radius, Color(0.055, 0.055, 0.065, 0.44))
	_walk_stick_ctrl.draw_arc(base, _walk_radius, 0.0, TAU, 40,
			VoltThemeScript.YELLOW_BORDER if _walk_touch_id != -2 else VoltThemeScript.BORDER_STRONG, 2.0, true)
	var knob_pos := base + _walk_knob
	_walk_stick_ctrl.draw_circle(knob_pos, 26.0,
			Color(VoltThemeScript.YELLOW.r, VoltThemeScript.YELLOW.g, VoltThemeScript.YELLOW.b, 0.62)
			if _walk_touch_id != -2 else Color(0.918, 0.906, 0.875, 0.28))
	_walk_stick_ctrl.draw_arc(knob_pos, 26.0, 0.0, TAU, 28,
			VoltThemeScript.YELLOW if _walk_touch_id != -2 else VoltThemeScript.STONE, 2.0, true)


func _on_pause_pressed() -> void:
	if _level == null:
		return
	var pm = _level.get("pause_menu")
	if pm != null and is_instance_valid(pm):
		get_tree().paused = true
		if pm.has_method("show_menu"):
			pm.call("show_menu", true)
		else:
			pm.visible = true
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _update_ui_state() -> void:
	if _place_btn != null:
		_place_btn.disabled = not (_placement_valid and state == State.PLACEMENT_PREVIEW)
	if _status_label != null:
		if state == State.PLACING_AND_GOGGLES:
			_status_label.text = _tx("ПІДГОТОВКА ДО ЗЛЬОТУ…", "PREPARING TAKEOFF…")
			_status_label.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
		elif _placement_hit and _placement_valid:
			if _controller_ui_mode:
				_status_label.text = _tx("ТОЧКА ГОТОВА", "SPOT CLEAR")
			else:
				_status_label.text = _tx(
						"ТОЧКА ГОТОВА · НАТИСНІТЬ «ПОСТАВИТИ ДРОН»",
						"SPOT CLEAR · TAP «PLACE DRONE»")
			_status_label.add_theme_color_override("font_color", VoltThemeScript.GOOD)
		elif _placement_hit and not _placement_valid:
			_status_label.text = _placement_reason
			_status_label.add_theme_color_override("font_color", VoltThemeScript.DANGER)
		else:
			_status_label.text = _tx("ПОДИВІТЬСЯ ВНИЗ НА ЗЕМЛЮ (1.0–3.8 м)", "LOOK DOWN AT THE GROUND (1.0–3.8 m)")
			_status_label.add_theme_color_override("font_color", VoltThemeScript.STONE)
	if _aim_dot != null:
		_aim_dot.queue_redraw()
	if _walk_stick_ctrl != null and _walk_stick_ctrl.visible:
		_walk_stick_ctrl.queue_redraw()


# ---------------------------------------------------------------------------
# Input Handling (Touch + Desktop)
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not is_active() or state == State.PLACING_AND_GOGGLES:
		return
	if get_tree() != null and get_tree().paused:
		return

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		var vp_size := get_viewport().get_visible_rect().size
		if te.pressed:
			if _is_point_on_buttons(te.position):
				return
			if not _controller_ui_mode and te.position.x < vp_size.x * 0.45 and _walk_touch_id == -2:
				_walk_touch_id = te.index
				_walk_origin = te.position
				_walk_knob = Vector2.ZERO
				_touch_move_vec = Vector2.ZERO
				if _walk_stick_ctrl != null:
					_walk_stick_ctrl.queue_redraw()
			elif not _controller_ui_mode and te.position.x >= vp_size.x * 0.45 and _look_touch_id == -2:
				_look_touch_id = te.index
				_last_look_pos = te.position
		else:
			if te.index == _walk_touch_id:
				_walk_touch_id = -2
				_walk_knob = Vector2.ZERO
				_touch_move_vec = Vector2.ZERO
				if _walk_stick_ctrl != null:
					_walk_stick_ctrl.queue_redraw()
			elif te.index == _look_touch_id:
				_look_touch_id = -2
		return

	if event is InputEventScreenDrag:
		if _controller_ui_mode:
			return
		var de := event as InputEventScreenDrag
		if de.index == _walk_touch_id:
			var delta := de.position - _walk_origin
			if delta.length() > _walk_radius:
				delta = delta.normalized() * _walk_radius
			_walk_knob = delta
			_touch_move_vec = delta / maxf(_walk_radius, 1.0)
			if _walk_stick_ctrl != null:
				_walk_stick_ctrl.queue_redraw()
		elif de.index == _look_touch_id:
			var look_delta := de.position - _last_look_pos
			_last_look_pos = de.position
			_apply_look_delta(look_delta.x * 0.0046, look_delta.y * 0.0042)
		return

	var bt_ev := _resolve_bt()
	if bt_ev != null and bt_ev.has_method("consumes_raw_event") \
			and bool(bt_ev.call("consumes_raw_event", event)):
		return
	if not (event is InputEventJoypadMotion) and not event.is_echo():
		if InputMap.has_action("arm") and event.is_action_pressed("arm"):
			var was_on := _arm_switch_prev
			_arm_switch_prev = true
			_arm_switch_ready = true
			if not was_on:
				_handle_controller_arm_rising_edge()
			get_viewport().set_input_as_handled()
			return
		if InputMap.has_action("arm") and event.is_action_released("arm"):
			_arm_switch_prev = false
			_arm_switch_ready = true
			get_viewport().set_input_as_handled()
			return
		if (event is InputEventJoypadButton or event is InputEventAction) \
				and Controls != null and Controls.is_action_edge(event, "toggle_arm"):
			_handle_controller_arm_rising_edge()
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_apply_look_delta(mm.relative.x * 0.0028, mm.relative.y * 0.0026)
		return

	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and state == State.PLACEMENT_PREVIEW and _placement_valid:
			begin_placement()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_E or ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			if state == State.PLACEMENT_PREVIEW and _placement_valid:
				begin_placement()
				get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_Q or ke.keycode == KEY_TAB:
			quick_start()
			get_viewport().set_input_as_handled()


func _is_point_on_buttons(pt: Vector2) -> bool:
	for btn in [_place_btn, _quick_btn, _menu_btn]:
		if btn != null and btn.visible and btn.get_global_rect().grow(10.0).has_point(pt):
			return true
	return false


func _apply_look_delta(dx_rad: float, dy_rad: float) -> void:
	_target_yaw -= dx_rad
	_target_pitch = clampf(_target_pitch - dy_rad, deg_to_rad(PITCH_MIN_DEG), deg_to_rad(PITCH_MAX_DEG))
	_sway_yaw = clampf(_sway_yaw + dx_rad * 2.4, -0.10, 0.10)
	_sway_pitch = clampf(_sway_pitch + dy_rad * 2.1, -0.08, 0.08)


# ---------------------------------------------------------------------------
# Simulation Tick
# ---------------------------------------------------------------------------
func _avatar_axis(channel: String) -> float:
	# Read the calibration as data, without writing the shared flight filter.
	if not is_active() or Controls == null or Controls.active_device < 0 or not Controls.has_stick_binding(channel):
		return NAN
	var val := Controls.normalize_stick_raw(channel, Controls.raw_channel(channel))
	if Controls.stick_invert is Dictionary and bool(Controls.stick_invert.get(channel, false)):
		val = -val
	return val


func _calibrated_elrs(mobile: Node, channel: String, value: float) -> float:
	if mobile != null and mobile.has_method("calibrate"):
		return float(mobile.call("calibrate", "elrs", channel, value))
	return value


func _is_controller_arm_active() -> bool:
	if _configured_input_mode() == "touch":
		return false
	var elrs := _resolve_elrs()
	if _is_elrs_stream_active(elrs, 3500) \
			and elrs.has_method("is_arm_switch_active") \
			and bool(elrs.call("is_arm_switch_active")):
		return true
	var bt := _resolve_bt()
	if _is_bt_active():
		return bt.has_method("is_arm_switch_active") and bool(bt.call("is_arm_switch_active"))
	if InputMap.has_action("arm") and Input.is_action_pressed("arm"):
		return true
	if Controls != null and Controls.active_device >= 0 \
			and Input.get_connected_joypads().has(Controls.active_device):
		var dev := Controls.active_device
		for act in Controls.action_list:
			if act == null or not act.bound or String(act.action_name) != "arm":
				continue
			if act.type == ControllerAction.Type.AXIS:
				var v := Input.get_joy_axis(dev, act.axis)
				if v >= act.axis_min and v <= act.axis_max:
					return true
			elif act.type == ControllerAction.Type.BUTTON:
				if Input.is_joy_button_pressed(dev, act.button):
					return true
	return false


func _handle_controller_arm_rising_edge() -> void:
	var cur_frame := Engine.get_physics_frames()
	if cur_frame == _arm_edge_frame:
		return
	_arm_edge_frame = cur_frame
	if not is_active() or state == State.PLACING_AND_GOGGLES or state == State.FPV_FLIGHT:
		return
	if state == State.PLACEMENT_PREVIEW and _placement_valid:
		_placed_via_controller_arm = true
		begin_placement()


func _read_controller_sticks() -> Dictionary:
	if _configured_input_mode() == "touch":
		return {"active": false, "move": Vector2.ZERO, "look": Vector2.ZERO}

	# Priority 1: ExpressLRS WiFi TX (same source & calibration as RadioController / Drone.gd).
	var elrs := _resolve_elrs()
	if elrs != null and elrs.has_method("poll_now"):
		elrs.call("poll_now")
	if _is_elrs_stream_active(elrs, 3500):
		var mobile := _resolve_autoload("MobileInput")
		var thr_01 := float(elrs.call("throttle"))
		var thr_signed := clampf(thr_01 * 2.0 - 1.0, -1.0, 1.0)
		thr_signed = clampf(_calibrated_elrs(mobile, "throttle", thr_signed), -1.0, 1.0)
		var yaw_v := _calibrated_elrs(mobile, "yaw", float(elrs.call("yaw")))
		var roll_v := _calibrated_elrs(mobile, "roll", float(elrs.call("roll")))
		var pitch_v := _calibrated_elrs(mobile, "pitch", float(elrs.call("pitch")))
		if GamepadNavigationScript.radio_vertical_centered(thr_signed):
			_navigation_vertical_ready = true
		var move_v := GamepadNavigationScript.calibrated_walk(
				yaw_v, thr_signed, _navigation_vertical_ready)
		var look_v := GamepadNavigationScript.calibrated_look(roll_v, pitch_v)
		return {"active": true, "move": move_v, "look": look_v}

	# Priority 2: Isolated Bluetooth / HID controller layer (same logic as ELRS).
	var bt := _resolve_bt()
	if _is_bt_active():
		var bt_thr_signed := float(bt.throttle_signed())
		var bt_yaw := float(bt.yaw())
		var bt_roll := float(bt.roll())
		var bt_pitch := float(bt.pitch())
		var bt_vertical_ready := true
		if not bt.is_throttle_centered():
			if GamepadNavigationScript.radio_vertical_centered(bt_thr_signed):
				_navigation_vertical_ready = true
			bt_vertical_ready = _navigation_vertical_ready
		var bt_move := GamepadNavigationScript.calibrated_walk(
				bt_yaw, bt_thr_signed, bt_vertical_ready)
		var bt_look := GamepadNavigationScript.calibrated_look(bt_roll, bt_pitch)
		return {"active": true, "move": bt_move, "look": bt_look}

	# Priority 3: Calibrated HID radio transmitter (USB/BT).
	var pads := Input.get_connected_joypads()
	if _navigation_calibrated_joystick and Controls != null \
			and Controls.active_device >= 0 and pads.has(Controls.active_device):
		var walk_vertical := _avatar_axis("throttle")
		if is_nan(walk_vertical):
			_navigation_vertical_ready = false
		elif GamepadNavigationScript.radio_vertical_centered(walk_vertical):
			_navigation_vertical_ready = true
		var move_h := GamepadNavigationScript.calibrated_walk(
				_avatar_axis("yaw"), walk_vertical, _navigation_vertical_ready)
		var look_h := GamepadNavigationScript.calibrated_look(
				_avatar_axis("roll"), _avatar_axis("pitch"))
		return {"active": true, "move": move_h, "look": look_h}

	# Priority 3: Standard gamepad (Xbox / PlayStation / MFi).
	if _navigation_gamepad >= 0 and pads.has(_navigation_gamepad):
		return {
			"active": true,
			"move": GamepadNavigationScript.left_stick(_navigation_gamepad),
			"look": GamepadNavigationScript.right_stick(_navigation_gamepad),
		}

	return {"active": false, "move": Vector2.ZERO, "look": Vector2.ZERO}


func _get_map_ground_bound() -> float:
	if _level != null and is_instance_valid(_level):
		var gs: Variant = _level.get("MAP_GROUND_SAFE")
		if gs != null and float(gs) > 10.0:
			return float(gs)
		var fb: Variant = _level.get("MAP_FLIGHT_BOUND")
		if fb != null and float(fb) > 20.0:
			return float(fb) - 10.0
	return 10000.0


func _is_wet_point(x: float, z: float, y: float) -> bool:
	var water_y := _get_water_level()
	if y <= water_y + OPERATOR_WATER_MARGIN:
		return true
	if _level != null and is_instance_valid(_level) and _level.has_method("_spawn_is_wet"):
		return bool(_level.call("_spawn_is_wet", x, z, y))
	return false


func _is_step_surface_safe(x: float, z: float, cur_y: float) -> bool:
	var bound := _get_map_ground_bound()
	if absf(x) > bound or absf(z) > bound:
		return false
	var rel_xz := Vector2(x - _start_origin.x, z - _start_origin.z)
	if rel_xz.length() > SAFE_WALK_RADIUS + 0.35:
		return false
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	_probe_ray_query.from = Vector3(x, cur_y + 1.25, z)
	_probe_ray_query.to = Vector3(x, cur_y - OPERATOR_MAX_STEP_DROP - 0.5, z)
	_probe_ray_query.collision_mask = 1
	_probe_ray_query.collide_with_areas = false
	_probe_ray_query.exclude = _build_ray_exclude()
	var hit := w3d.direct_space_state.intersect_ray(_probe_ray_query)
	if hit.is_empty():
		return false
	var hit_y := float((hit["position"] as Vector3).y)
	# Wall or raised obstacle ahead: let CharacterBody3D collide/slide against it.
	if hit_y > cur_y + 0.55:
		return true
	if _is_wet_point(x, z, hit_y):
		return false
	if cur_y - hit_y > OPERATOR_MAX_STEP_DROP:
		return false
	return true


# Sweep the whole capsule up, across and down. Only accept a walkable landing.
func _try_step_up(motion: Vector3) -> bool:
	const STEP := 0.52
	var body := _operator_body
	if not body.is_on_floor() or motion.length_squared() < 0.000001:
		return false
	var start := body.global_transform
	var wall := KinematicCollision3D.new()
	if not body.test_move(start, motion, wall) or wall.get_normal().y >= cos(body.floor_max_angle):
		return false
	var up := Vector3.UP * (STEP + 0.01)
	if body.test_move(start, up):
		return false
	# Look past the rounded capsule rim to find the tread without jumping forward.
	var ahead := motion + motion.normalized() * 0.34
	var raised := start.translated(up)
	if body.test_move(raised, ahead):
		return false
	var landing := KinematicCollision3D.new()
	if not body.test_move(raised.translated(ahead), -up, landing):
		return false
	var rise := up.y + landing.get_travel().y
	if rise < 0.005 or rise > STEP or landing.get_normal().y < cos(body.floor_max_angle):
		return false
	var end := start.origin + ahead
	if not _is_step_surface_safe(end.x, end.z, start.origin.y):
		return false
	body.global_position.y += rise
	_operator_head.position.y -= rise
	return true


func _physics_process(delta: float) -> void:
	if not is_active() or state == State.FPV_FLIGHT:
		_navigation_vertical_ready = false
		return
	if get_tree() != null and get_tree().paused:
		_navigation_vertical_ready = false
		return

	if state == State.PLACING_AND_GOGGLES:
		_navigation_vertical_ready = false
		_tick_placing_and_goggles(delta)
		return

	# Drain ELRS UDP packets before evaluating controller availability, ARM, or sticks.
	var elrs_poll := _resolve_elrs()
	if elrs_poll != null and elrs_poll.has_method("poll_now"):
		elrs_poll.call("poll_now")

	var want_ctrl_ui := is_controller_mode_active()
	if want_ctrl_ui != _controller_ui_mode:
		refresh_input_mode_ui()

	# Poll ARM rising edge as a fallback for axis-bound HID switches.
	var arm_now := _is_controller_arm_active()
	if not _arm_switch_ready:
		_arm_switch_prev = arm_now
		_arm_switch_ready = true
	elif arm_now and not _arm_switch_prev:
		_arm_switch_prev = true
		_handle_controller_arm_rising_edge()
		if state == State.PLACING_AND_GOGGLES:
			return
	else:
		_arm_switch_prev = arm_now

	# Sample physical controller sticks (ELRS WiFi, calibrated HID radio, or gamepad).
	var ctrl_sticks := _read_controller_sticks()
	var ctrl_active := bool(ctrl_sticks.get("active", false))
	var ctrl_move := ctrl_sticks.get("move", Vector2.ZERO) as Vector2
	var ctrl_look := ctrl_sticks.get("look", Vector2.ZERO) as Vector2
	if ctrl_active and _look_touch_id == -2 and ctrl_look.length_squared() > 0.0:
		_apply_look_delta(ctrl_look.x * GAMEPAD_LOOK_SPEED * delta,
				ctrl_look.y * GAMEPAD_LOOK_SPEED * delta)

	# Smooth camera yaw/pitch
	var look_alpha := clampf(delta * 18.0, 0.0, 1.0)
	_yaw = lerp_angle(_yaw, _target_yaw, look_alpha)
	_pitch = lerpf(_pitch, _target_pitch, look_alpha)
	_operator_body.rotation.y = _yaw
	_operator_head.rotation.x = _pitch

	# Walk movement from touch stick, keyboard, or physical controller sticks
	var move_2d := _touch_move_vec if not _controller_ui_mode else Vector2.ZERO
	if move_2d.length_squared() < 0.001:
		var kx := float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) \
				- float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		var ky := float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) \
				- float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		move_2d = Vector2(kx, ky)
	if _walk_touch_id == -2 and move_2d.length_squared() < 0.001 and ctrl_active:
		move_2d = ctrl_move
	if move_2d.length() > 1.0:
		move_2d = move_2d.normalized()

	var fwd := -_operator_body.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := _operator_body.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var wish_vel := (fwd * (-move_2d.y) + right * move_2d.x) * WALK_SPEED
	var vel := _operator_body.velocity
	var horiz := Vector2(vel.x, vel.z).lerp(Vector2(wish_vel.x, wish_vel.z), clampf(delta * WALK_ACCEL, 0.0, 1.0))

	# Keep operator safely inside start perimeter radius and map bounds
	var cur_pos := _operator_body.global_position
	var rel_start := cur_pos - _start_origin
	var rel_xz := Vector2(rel_start.x, rel_start.z)
	if rel_xz.length() > SAFE_WALK_RADIUS:
		var inward := -rel_xz.normalized()
		if horiz.dot(inward) < 0.0:
			horiz -= inward * horiz.dot(inward)
	var map_bound := _get_map_ground_bound()
	if cur_pos.x >= map_bound - 0.5 and horiz.x > 0.0:
		horiz.x = 0.0
	elif cur_pos.x <= -(map_bound - 0.5) and horiz.x < 0.0:
		horiz.x = 0.0
	if cur_pos.z >= map_bound - 0.5 and horiz.y > 0.0:
		horiz.y = 0.0
	elif cur_pos.z <= -(map_bound - 0.5) and horiz.y < 0.0:
		horiz.y = 0.0

	# Guard against stepping off OilRig decks, into water, or past terrain edges.
	if horiz.length_squared() > 0.01:
		var step_dir := horiz.normalized()
		var probe_dist := clampf(horiz.length() * delta + 0.52, 0.52, 0.85)
		if not _is_step_surface_safe(
				cur_pos.x + step_dir.x * probe_dist,
				cur_pos.z + step_dir.y * probe_dist,
				cur_pos.y):
			var can_x := absf(horiz.x) > 0.05 and _is_step_surface_safe(
					cur_pos.x + signf(horiz.x) * probe_dist, cur_pos.z, cur_pos.y)
			var can_z := absf(horiz.y) > 0.05 and _is_step_surface_safe(
					cur_pos.x, cur_pos.z + signf(horiz.y) * probe_dist, cur_pos.y)
			if not can_x:
				horiz.x = 0.0
			if not can_z:
				horiz.y = 0.0

	vel.x = horiz.x
	vel.z = horiz.y
	if _operator_body.is_on_floor():
		if vel.y < 0.0:
			vel.y = -0.2
	else:
		vel.y -= GRAVITY * delta
	_operator_head.position.y = lerpf(_operator_head.position.y, EYE_HEIGHT, 1.0 - exp(-14.0 * delta))
	var stepped := _try_step_up(Vector3(horiz.x, 0.0, horiz.y) * delta)
	_operator_body.velocity = vel
	if stepped:
		_operator_body.floor_snap_length = 0.01
	_operator_body.move_and_slide()
	if stepped:
		_operator_body.floor_snap_length = 0.54

	# Prevent falling into water, off elevated decks, or beneath terrain
	var post_pos := _operator_body.global_position
	var unsafe_pos := _is_wet_point(post_pos.x, post_pos.z, post_pos.y) \
			or post_pos.y < _last_safe_pos.y - 3.5 \
			or absf(post_pos.x) > map_bound or absf(post_pos.z) > map_bound
	if unsafe_pos:
		_operator_body.global_position = _last_safe_pos
		_operator_body.velocity = Vector3.ZERO
		horiz = Vector2.ZERO
	elif _operator_body.is_on_floor():
		_last_safe_pos = post_pos

	_update_viewmodel_motion(delta, horiz.length())
	_update_placement_raycast(delta)
	_update_ui_state()


func _get_water_level() -> float:
	if _level != null and _level.has_method("_map_water_level"):
		return float(_level.call("_map_water_level"))
	return -999.0


func _update_viewmodel_motion(delta: float, horiz_speed: float) -> void:
	_breath_phase += delta * 1.75
	var speed_ratio := clampf(horiz_speed / WALK_SPEED, 0.0, 1.0)
	_bob_phase += delta * lerpf(0.0, 8.6, speed_ratio)

	var bob_sin := sin(_bob_phase)
	if speed_ratio > 0.25 and _operator_body.is_on_floor() and _prev_bob_sin > 0.0 and bob_sin <= 0.0:
		_play_footstep()
	_prev_bob_sin = bob_sin

	# Decay inertia sway smoothly
	var sway_decay := exp(-delta * 10.5)
	_sway_yaw *= sway_decay
	_sway_pitch *= sway_decay

	var breath_y := sin(_breath_phase) * 0.0062
	var breath_x := cos(_breath_phase * 0.5) * 0.0024
	var breath_pitch := sin(_breath_phase - 0.4) * deg_to_rad(0.45)

	var bob_x := cos(_bob_phase * 0.5) * 0.013 * speed_ratio
	var bob_y := absf(bob_sin) * -0.011 * speed_ratio
	var bob_roll := cos(_bob_phase * 0.5) * deg_to_rad(1.1) * speed_ratio

	var sway_x := _sway_yaw * 0.24
	var sway_y := -_sway_pitch * 0.20

	var base_pos := _held_fit.get("hold_pos", Vector3(0.0, -0.22, -0.52)) as Vector3
	var base_rot_deg := _held_fit.get("hold_rot_deg", Vector3(8.5, -5.0, 0.0)) as Vector3

	_held_drone_pivot.position = base_pos + Vector3(
			clampf(breath_x + bob_x + sway_x, -0.036, 0.036),
			clampf(breath_y + bob_y + sway_y, -0.034, 0.034),
			0.0)
	_held_drone_pivot.rotation = Vector3(
			deg_to_rad(base_rot_deg.x) + breath_pitch - _sway_pitch * 0.55,
			deg_to_rad(base_rot_deg.y) + _sway_yaw * 0.65,
			deg_to_rad(base_rot_deg.z) + bob_roll + _sway_yaw * 0.40)


func _play_footstep() -> void:
	if _sfx_player == null or _audio_footsteps.is_empty():
		return
	var st := _audio_footsteps[_footstep_index % _audio_footsteps.size()]
	_footstep_index += 1
	_sfx_player.stream = st
	_sfx_player.pitch_scale = randf_range(0.92, 1.08)
	_sfx_player.volume_db = -14.0
	_sfx_player.play()


func _update_placement_raycast(delta: float) -> void:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null or _operator_cam == null:
		_placement_hit = false
		_placement_valid = false
		_preview_root.visible = false
		state = State.OPERATOR_HOLDING
		return

	var space := w3d.direct_space_state
	var origin := _operator_cam.global_position
	var cam_fwd := -_operator_cam.global_transform.basis.z.normalized()
	_ray_query.from = origin
	_ray_query.to = origin + cam_fwd * PLACE_DIST_MAX
	_ray_query.collision_mask = 1
	_ray_query.collide_with_areas = false
	_ray_query.exclude = _build_ray_exclude()

	var hit := space.intersect_ray(_ray_query)
	if hit.is_empty():
		_placement_hit = false
		_placement_valid = false
		_has_preview_pose = false
		_preview_root.visible = false
		state = State.OPERATOR_HOLDING
		return

	var hit_pos := hit["position"] as Vector3
	var hit_norm := (hit["normal"] as Vector3).normalized()
	var dist := origin.distance_to(hit_pos)
	if dist < PLACE_DIST_MIN or dist > PLACE_DIST_MAX:
		_placement_hit = false
		_placement_valid = false
		_has_preview_pose = false
		_preview_root.visible = false
		state = State.OPERATOR_HOLDING
		return

	state = State.PLACEMENT_PREVIEW
	_placement_hit = true
	_placement_pos = hit_pos
	_placement_normal = hit_norm

	# Validate slope, operator distance, water height, and overhead clearance.
	var slope_deg := rad_to_deg(acos(clampf(hit_norm.dot(Vector3.UP), -1.0, 1.0)))
	var flat_dist := Vector2(hit_pos.x - _operator_body.global_position.x,
			hit_pos.z - _operator_body.global_position.z).length()
	var water_y := _get_water_level()

	var valid := true
	var reason := ""
	var map_bound := _get_map_ground_bound()
	if absf(hit_pos.x) > map_bound or absf(hit_pos.z) > map_bound:
		valid = false
		reason = _tx("ЗА МЕЖАМИ ЗОНИ ЗАПУСКУ", "OUTSIDE LAUNCH ZONE")
	elif slope_deg >= MAX_SLOPE_DEG:
		valid = false
		reason = _tx("НАДТО КРУТИЙ СХИЛ (%.0f°)" % slope_deg, "SURFACE TOO STEEP (%.0f°)" % slope_deg)
	elif flat_dist < MIN_OPERATOR_CLEARANCE:
		valid = false
		reason = _tx("НАДТО БЛИЗЬКО ДО ОПЕРАТОРА", "TOO CLOSE TO OPERATOR")
	elif hit_pos.y <= water_y + 0.12 or _is_wet_point(hit_pos.x, hit_pos.z, hit_pos.y):
		valid = false
		reason = _tx("НЕ МОЖНА СТАВИТИ У ВОДУ", "CANNOT PLACE IN WATER")
	else:
		# Verify solid footprint support around the landing point (keeps drone off OilRig deck ledges).
		var foot_r := clampf(_preview_radius * 0.62, 0.14, 0.42)
		var excl_fp := _build_ray_exclude()
		var ledge_ok := true
		for foff in [Vector2(foot_r, 0.0), Vector2(-foot_r, 0.0), Vector2(0.0, foot_r), Vector2(0.0, -foot_r)]:
			_footprint_ray_query.from = Vector3(hit_pos.x + foff.x, hit_pos.y + 0.35, hit_pos.z + foff.y)
			_footprint_ray_query.to = Vector3(hit_pos.x + foff.x, hit_pos.y - 0.45, hit_pos.z + foff.y)
			_footprint_ray_query.collision_mask = 1
			_footprint_ray_query.collide_with_areas = false
			_footprint_ray_query.exclude = excl_fp
			var fhit := space.intersect_ray(_footprint_ray_query)
			if fhit.is_empty() or float((fhit["position"] as Vector3).y) <= water_y + 0.12:
				ledge_ok = false
				break
		if not ledge_ok:
			valid = false
			reason = _tx("КРАЙ ПОВЕРХНІ — ЗМІСТІТЬ ТОЧКУ", "EDGE TOO NARROW — MOVE SPOT")
		else:
			# Clearance sphere check (avoid walls/obstacles).
			var clear_r := clampf(_preview_radius * 0.55, 0.14, 0.45)
			_clear_sphere.radius = clear_r
			_clear_shape_query.shape = _clear_sphere
			_clear_shape_query.collision_mask = 1
			_clear_shape_query.collide_with_areas = false
			_clear_shape_query.exclude = excl_fp
			_clear_shape_query.transform = Transform3D(Basis.IDENTITY, hit_pos + hit_norm * (clear_r + 0.10))
			var hits := space.intersect_shape(_clear_shape_query, 1)
			if not hits.is_empty():
				valid = false
				reason = _tx("ПЕРЕШКОДА НА ТОЧЦІ ПОСАДКИ", "OBSTACLE BLOCKING SPOT")
			else:
				_clear_ray_query.from = hit_pos + hit_norm * 0.08
				_clear_ray_query.to = hit_pos + Vector3.UP * 1.1
				_clear_ray_query.collision_mask = 1
				_clear_ray_query.collide_with_areas = false
				_clear_ray_query.exclude = excl_fp
				if not space.intersect_ray(_clear_ray_query).is_empty():
					valid = false
					reason = _tx("НЕДОСТАТНЬО ВИСОТИ НАД ТОЧКОЮ", "INSUFFICIENT OVERHEAD CLEARANCE")

	_placement_valid = valid
	_placement_reason = reason

	# Align preview basis cleanly to hit normal, facing operator's look direction.
	var op_fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right_axis := op_fwd.cross(hit_norm)
	if right_axis.length_squared() < 1e-4:
		right_axis = Vector3.RIGHT
	else:
		right_axis = right_axis.normalized()
	var aligned_fwd := hit_norm.cross(right_axis).normalized()
	var target_basis := Basis(right_axis, hit_norm, -aligned_fwd).orthonormalized()

	if valid or not _has_preview_pose:
		_smoothed_preview_pos = hit_pos
		_smoothed_preview_basis = target_basis
		_has_preview_pose = true
	else:
		var sm_a := clampf(delta * 20.0, 0.0, 1.0)
		_smoothed_preview_pos = _smoothed_preview_pos.lerp(hit_pos, sm_a)
		_smoothed_preview_basis = _smoothed_preview_basis.slerp(target_basis, sm_a).orthonormalized()

	_preview_root.visible = true
	_preview_root.global_transform = Transform3D(_smoothed_preview_basis, _smoothed_preview_pos)
	_set_preview_valid_visual(valid)


# ---------------------------------------------------------------------------
# Placement & Goggles Sequence (~1.0 s)
# ---------------------------------------------------------------------------
static func _ease_in_out_cubic(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return 4.0 * c * c * c if c < 0.5 else 1.0 - pow(-2.0 * c + 2.0, 3.0) * 0.5


func begin_placement() -> bool:
	if state != State.PLACEMENT_PREVIEW or not _placement_valid:
		return false
	state = State.PLACING_AND_GOGGLES
	_place_t = 0.0
	_touchdown_played = false
	_goggles_sfx_played = false

	_walk_touch_id = -2
	_look_touch_id = -2
	_walk_knob = Vector2.ZERO
	_touch_move_vec = Vector2.ZERO

	_preview_root.visible = false
	if _place_btn != null:
		_place_btn.visible = false
	if _quick_btn != null:
		_quick_btn.visible = false
	if _menu_btn != null:
		_menu_btn.visible = false
	if _walk_stick_ctrl != null:
		_walk_stick_ctrl.visible = false
	if _aim_dot != null:
		_aim_dot.visible = false
	if _controller_hint_panel != null:
		_controller_hint_panel.visible = false

	# Keep _held_drone_pivot and _arms_rig anchored to OperatorCamera shoulders so
	# sleeves ALWAYS enter cleanly from the bottom edges of the viewport.
	# OperatorBody steps smoothly forward to arm's reach of the landing spot while crouching.
	_place_start_body_pos = _operator_body.global_position
	var to_spot_xz := Vector3(_smoothed_preview_pos.x - _place_start_body_pos.x, 0.0,
			_smoothed_preview_pos.z - _place_start_body_pos.z)
	var horiz_dist := to_spot_xz.length()
	var reach_dist := 0.72
	if horiz_dist > reach_dist:
		var step_dir := to_spot_xz / horiz_dist
		_place_end_body_pos = _smoothed_preview_pos - step_dir * reach_dist
	else:
		_place_end_body_pos = _place_start_body_pos
	_place_end_body_pos.y = _sample_ground_y(_place_end_body_pos.x, _place_end_body_pos.z, _smoothed_preview_pos.y)

	var drone_world_origin := _smoothed_preview_pos + _smoothed_preview_basis.y * _preview_ground_lift
	_final_placed_xf = Transform3D(_smoothed_preview_basis, drone_world_origin)

	_place_start_pivot_pos = _held_drone_pivot.position
	_place_start_pivot_rot = _held_drone_pivot.rotation
	_place_end_pivot_pos = Vector3(0.0, -0.25, -0.56)
	_place_end_pivot_rot = Vector3(deg_to_rad(22.0), 0.0, 0.0)

	if _left_arm != null:
		_place_start_left_arm_pos = _left_arm.position
		_place_start_left_arm_rot = _left_arm.rotation
	if _right_arm != null:
		_place_start_right_arm_pos = _right_arm.position
		_place_start_right_arm_rot = _right_arm.rotation

	_place_start_head_y = _operator_head.position.y
	_place_start_pitch = _pitch
	var end_eye_pos := _place_end_body_pos + Vector3(0.0, EYE_HEIGHT - CROUCH_DROP, 0.0)
	var to_target := drone_world_origin - end_eye_pos
	var flat_len := maxf(Vector2(to_target.x, to_target.z).length(), 0.25)
	_place_end_pitch = clampf(atan2(to_target.y, flat_len), deg_to_rad(-62.0), deg_to_rad(-34.0))

	_update_ui_state()
	return true


func force_set_preview_for_qa(hit_pos: Vector3, hit_norm: Vector3, valid: bool, reason: String = "") -> void:
	## Deterministic QA helper for capturing exact visual states without mouse/touch automation.
	_placement_hit = true
	_placement_valid = valid
	_placement_pos = hit_pos
	_placement_normal = hit_norm.normalized()
	_placement_reason = reason
	var op_fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right_axis := op_fwd.cross(_placement_normal)
	if right_axis.length_squared() < 1e-4:
		right_axis = Vector3.RIGHT
	else:
		right_axis = right_axis.normalized()
	var aligned_fwd := _placement_normal.cross(right_axis).normalized()
	_smoothed_preview_pos = hit_pos
	_smoothed_preview_basis = Basis(right_axis, _placement_normal, -aligned_fwd).orthonormalized()
	_has_preview_pose = true
	state = State.PLACEMENT_PREVIEW
	_preview_root.visible = true
	_preview_root.global_transform = Transform3D(_smoothed_preview_basis, _smoothed_preview_pos)
	_set_preview_valid_visual(valid)
	_update_ui_state()


func _tick_placing_and_goggles(delta: float) -> void:
	_place_t += delta

	# Phase A (0.00..0.52 s): Operator steps smoothly closer, crouches, and lowers drone in anchored hands.
	if _place_t <= PLACE_DROP_END:
		var u := _ease_in_out_cubic(_place_t / PLACE_DROP_END)
		_operator_body.global_position = _place_start_body_pos.lerp(_place_end_body_pos, u)
		_operator_head.position.y = lerpf(_place_start_head_y, EYE_HEIGHT - CROUCH_DROP, u)
		_operator_head.rotation.x = lerpf(_place_start_pitch, _place_end_pitch, u)
		_held_drone_pivot.position = _place_start_pivot_pos.lerp(_place_end_pivot_pos, u)
		_held_drone_pivot.rotation = _place_start_pivot_rot.lerp(_place_end_pivot_rot, u)
		if _held_drone_model != null:
			_held_drone_model.scale = _held_drone_model.scale
	elif not _touchdown_played:
		_touchdown_played = true
		_operator_body.global_position = _place_end_body_pos
		_play_touchdown_sfx()
		_snap_real_drone_to_placed_pose()
		if _held_drone_model != null:
			_held_drone_model.visible = false
		if _arms_rig != null:
			_arms_rig.reparent(_operator_cam, true)
			if _left_arm != null:
				_place_start_left_arm_pos = _left_arm.position
				_place_start_left_arm_rot = _left_arm.rotation
			if _right_arm != null:
				_place_start_right_arm_pos = _right_arm.position
				_place_start_right_arm_rot = _right_arm.rotation

	# Phase B (0.52..0.78 s): Hands release drone and rise toward goggles/temples.
	if _place_t > PLACE_DROP_END and _place_t <= PLACE_GOGGLES_RAISE_END:
		var v := _ease_in_out_cubic((_place_t - PLACE_DROP_END) / (PLACE_GOGGLES_RAISE_END - PLACE_DROP_END))
		_operator_head.position.y = lerpf(EYE_HEIGHT - CROUCH_DROP, EYE_HEIGHT - CROUCH_DROP * 0.35, v)
		_operator_head.rotation.x = lerpf(_place_end_pitch, deg_to_rad(-4.0), v)
		if _left_arm != null:
			_left_arm.position = _place_start_left_arm_pos.lerp(Vector3(-0.22, -0.02, -0.22), v)
			_left_arm.rotation = _place_start_left_arm_rot.lerp(Vector3(deg_to_rad(32.0), deg_to_rad(-24.0), deg_to_rad(-18.0)), v)
		if _right_arm != null:
			_right_arm.position = _place_start_right_arm_pos.lerp(Vector3(0.22, -0.02, -0.22), v)
			_right_arm.rotation = _place_start_right_arm_rot.lerp(Vector3(deg_to_rad(32.0), deg_to_rad(24.0), deg_to_rad(18.0)), v)

	# Phase C (0.78..1.00 s): 0.22 s goggles blackout + VTX static burst + ESC beep.
	if _place_t > PLACE_GOGGLES_RAISE_END:
		var w := clampf((_place_t - PLACE_GOGGLES_RAISE_END) / GOGGLES_BLACKOUT_DURATION, 0.0, 1.0)
		if not _goggles_sfx_played:
			_goggles_sfx_played = true
			_play_goggles_and_esc_sfx()
		if _goggles_rect != null and _goggles_mat != null:
			_goggles_rect.visible = true
			_goggles_mat.set_shader_parameter("blackout", smoothstep(0.0, 0.65, w))
			_goggles_mat.set_shader_parameter("static_amount", sin(w * PI) * 0.85)
			_goggles_mat.set_shader_parameter("time_sec", _place_t * 14.0)

	if _place_t >= PLACE_TOTAL_DURATION:
		_enter_fpv_flight(false)


func _play_touchdown_sfx() -> void:
	if _sfx_player != null and _audio_footsteps.size() >= 2:
		_sfx_player.stream = _audio_footsteps[1]
		_sfx_player.pitch_scale = 0.62
		_sfx_player.volume_db = -9.5
		_sfx_player.play()
	var haptics := load("res://scripts/util/haptics.gd")
	if haptics != null and haptics.has_method("tap"):
		haptics.call("tap")


func _play_goggles_and_esc_sfx() -> void:
	if _static_player != null and _static_player.stream != null:
		_static_player.volume_db = -14.0
		_static_player.pitch_scale = 1.15
		_static_player.play()
	if _esc_player != null and _esc_player.stream != null:
		_esc_player.volume_db = -6.0
		_esc_player.play()


func _snap_real_drone_to_placed_pose() -> void:
	if _drone == null or not is_instance_valid(_drone):
		return
	var body_half_y := 0.08
	var bcol := _drone.get_node_or_null("BodyCol") as CollisionShape3D
	if bcol != null and bcol.shape is BoxShape3D:
		body_half_y = (bcol.shape as BoxShape3D).size.y * 0.5
	elif bcol != null and bcol.shape is CylinderShape3D:
		body_half_y = (bcol.shape as CylinderShape3D).height * 0.5
	var lift := maxf(_preview_ground_lift, body_half_y + 0.03)
	var placed_base := _smoothed_preview_pos
	# Re-sample the footprint surface height so landing on road markings, curbs,
	# or concrete slab edges always places the drone cleanly ON TOP of the highest solid surface.
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var space := w3d.direct_space_state
		var excl := _build_ray_exclude()
		var fp_r := clampf(_preview_radius * 0.50, 0.12, 0.34)
		var best_y := placed_base.y
		for off in [Vector2.ZERO, Vector2(fp_r, 0.0), Vector2(-fp_r, 0.0), Vector2(0.0, fp_r), Vector2(0.0, -fp_r)]:
			_footprint_ray_query.from = Vector3(placed_base.x + off.x, placed_base.y + 0.35, placed_base.z + off.y)
			_footprint_ray_query.to = Vector3(placed_base.x + off.x, placed_base.y - 0.35, placed_base.z + off.y)
			_footprint_ray_query.collision_mask = 1
			_footprint_ray_query.collide_with_areas = false
			_footprint_ray_query.exclude = excl
			var fhit := space.intersect_ray(_footprint_ray_query)
			if not fhit.is_empty():
				var hy := float((fhit["position"] as Vector3).y)
				if hy > best_y and hy <= placed_base.y + 0.22:
					best_y = hy
		placed_base.y = best_y
	var final_origin := placed_base + _smoothed_preview_basis.y * lift
	_final_placed_xf = Transform3D(_smoothed_preview_basis, final_origin)
	_drone.global_transform = _final_placed_xf
	_drone.visible = true
	if _drone is RigidBody3D:
		(_drone as RigidBody3D).linear_velocity = Vector3.ZERO
		(_drone as RigidBody3D).angular_velocity = Vector3.ZERO
		(_drone as RigidBody3D).freeze = true
	if _drone.has_method("reset_motion_history"):
		_drone.call("reset_motion_history")
	var dm := _drone.get_node_or_null("DroneModel") as Node3D
	if dm != null:
		dm.visible = true
		var p := DroneCatalog.preset(_preset_idx)
		var has_wh := int(p.get("payload", 0)) > 0 and not bool(p.get("has_drop", false))
		var has_wpn := _level != null and _level.has_method("_has_mounted_weapon") and bool(_level.call("_has_mounted_weapon"))
		DroneCatalog.apply_ufds_fpv_visibility(dm, _preset_idx, Vector3.ZERO, true, has_wh, has_wpn)


# ---------------------------------------------------------------------------
# Quick Start & Transition to FPV_FLIGHT (0% FPS overhead)
# ---------------------------------------------------------------------------
func quick_start() -> void:
	if state == State.FPV_FLIGHT:
		return
	if _respawn != null:
		_final_placed_xf = _respawn.global_transform
	elif _drone != null:
		_final_placed_xf = _drone.global_transform
	_enter_fpv_flight(true)


func _spawn_operator_relay_pack() -> void:
	if _level == null or not is_instance_valid(_level):
		return
	if _relay_pack_node != null and is_instance_valid(_relay_pack_node):
		return
	var pack_pos := _operator_body.global_position if _operator_body != null else _start_origin
	pack_pos.y = _sample_ground_y(pack_pos.x, pack_pos.z, pack_pos.y)
	var holder := Node3D.new()
	holder.name = "OperatorRelayPack"
	_level.add_child(holder)
	holder.global_position = pack_pos
	holder.rotation = Vector3(0.0, _yaw, 0.0)
	if ResourceLoader.exists(RELAY_PACK_GLB_PATH):
		var packed := load(RELAY_PACK_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				inst.name = "RelayPackModel"
				holder.add_child(inst)
	_relay_pack_node = holder


func _enter_fpv_flight(from_quick_start: bool) -> void:
	if state == State.FPV_FLIGHT:
		return
	var arm_held_now := _is_controller_arm_active()
	var keep_disarmed := _placed_via_controller_arm or _controller_ui_mode or arm_held_now
	state = State.FPV_FLIGHT
	_active = false

	# Place the real drone cleanly at the chosen ground point (or original safe spawn).
	if _drone != null and is_instance_valid(_drone):
		if not from_quick_start:
			_drone.global_transform = _final_placed_xf
			if _respawn != null:
				_respawn.global_transform = _final_placed_xf
		else:
			if _respawn != null:
				_drone.global_transform = _respawn.global_transform
		_drone.visible = true
		if _drone is RigidBody3D:
			var rb := _drone as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			rb.freeze = keep_disarmed
		if _drone.has_method("reset_motion_history"):
			_drone.call("reset_motion_history")
		# Sync speed tracking right after placement so walking from Respawn and
		# teleporting the drone never produces a false velocity/impact spike.
		if _level != null and is_instance_valid(_level):
			_level.set("_drone_prev_pos", _drone.global_position)
			_level.set("_drone_last_speed", 0.0)
			_level.set("_drone_peak_speed", 0.0)

	# Zero overhead in FPV_FLIGHT: hide & turn off all operator processing and collision.
	_hide_and_disable_operator_nodes()

	# Switch active camera back to the drone's FPVCamera and restore full flight HUD.
	if _fpv_cam != null and is_instance_valid(_fpv_cam):
		_fpv_cam.current = true
	_free_operator_3d_nodes()
	if _level != null and is_instance_valid(_level) \
			and _level.has_method("_restore_full_flight_hud_after_operator"):
		_level.call("_restore_full_flight_hud_after_operator")
	else:
		if _level != null and is_instance_valid(_level) and _level.has_method("_refresh_model_visibility"):
			_level.call("_refresh_model_visibility")
		_set_level_flight_ui_visible(true)
		if _touch_controls != null and is_instance_valid(_touch_controls):
			if _saved_touch_enabled or _use_touch_ui:
				if _touch_controls.has_method("set_enabled"):
					_touch_controls.call("set_enabled", true)
				elif _touch_controls is CanvasLayer:
					(_touch_controls as CanvasLayer).visible = true
				if _touch_controls.has_method("reapply_layout"):
					_touch_controls.call("reapply_layout")

	if _level != null and is_instance_valid(_level) and _level.has_method("_reset_fiber_cable"):
		_level.call("_reset_fiber_cable")

	# Two-stage physical controller ARM:
	#   1st ARM placed the drone on the ground -> keep motors DISARMED and
	#   require a fresh DISARM -> ARM switch transition after placement.
	# Touch / desktop without physical controller keeps immediate arming.
	if _drone != null and is_instance_valid(_drone):
		var fc = _drone.get("flight_controller")
		if keep_disarmed:
			if fc != null:
				if bool(fc.get("state_armed")) and fc.has_method("set_armed"):
					fc.call("set_armed", false)
				if fc.has_method("set_require_disarm_before_arm"):
					fc.call("set_require_disarm_before_arm", arm_held_now)
			if _level != null and is_instance_valid(_level) and _level.has_method("_set_flash"):
				var hint_msg := _tx(
						"ДРОН НА ЗЕМЛІ · ПЕРЕМКНІТЬ ARM (DISARM → ARM) ДЛЯ ЗЛЬОТУ",
						"DRONE PLACED · CYCLE ARM (DISARM → ARM) TO LAUNCH") if arm_held_now \
						else _tx(
						"ДРОН НА ЗЕМЛІ · УВІМКНІТЬ ARM ДЛЯ ЗЛЬОТУ",
						"DRONE PLACED · SWITCH ARM ON TO LAUNCH")
				_level.call("_set_flash", hint_msg)
		else:
			if fc != null and not bool(fc.get("state_armed")) and fc.has_method("request_arm"):
				fc.call("request_arm", true)
			if _level != null and is_instance_valid(_level) and _level.has_method("_start_mission") \
					and not bool(_level.get("_mission_started")):
				_level.call("_start_mission")

	# Fade goggles blackout cleanly away, then fully disable.
	if _goggles_rect != null and _goggles_rect.visible and not from_quick_start:
		var tw := create_tween()
		tw.tween_method(func(val: float):
			if _goggles_mat != null:
				_goggles_mat.set_shader_parameter("blackout", val)
				_goggles_mat.set_shader_parameter("static_amount", val * 0.25),
			1.0, 0.0, 0.18)
		tw.tween_callback(func():
			if _goggles_rect != null and is_instance_valid(_goggles_rect):
				_goggles_rect.visible = false)
	elif _goggles_rect != null:
		_goggles_rect.visible = false

	if DisplayServer.get_name() != "headless" and not _use_touch_ui:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	launch_completed.emit(from_quick_start)
