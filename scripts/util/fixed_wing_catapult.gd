## Pneumatic / bungee rail catapult launcher for fixed-wing UAVs & gliders
## («АЛЬБАТРОС-100» / leleka100, «КРЕЧЕТ» R1 / furia, «ВИХОР JET» / chaklun_jet).
##
## Lifecycle:
##   READY_ON_RAIL      - aircraft sits pitched 20 deg up on the inclined twin-rail
##                        catapult carriage in an obstacle-free open-sky corridor;
##                        pressing ARM (touch, keyboard, gamepad, ELRS) launches it.
##   SPOOLING           - ~0.20 s rear propeller spool-up and tension ramp.
##   RAIL_ACCELERATION  - ~0.72-0.78 s smooth, slow progressive travel up the rail.
##   POST_LAUNCH_CHASE  - ~0.08 s rail exit beat (~1.0 s total launch view), then
##                        immediate handoff to 1st-person FPVCamera.
##   LAUNCHED           - 0% FPS overhead (process/physics off); catapult stays in
##                        the world behind the takeoff point.
class_name FixedWingCatapultController
extends Node3D

signal catapult_launched

enum State {
	IDLE_INACTIVE,
	READY_ON_RAIL,
	SPOOLING,
	RAIL_ACCELERATION,
	POST_LAUNCH_CHASE,
	LAUNCHED,
}

const CATAPULT_GLB_PATH := "res://Assets/Models/Operator/fixed_wing_catapult.glb"
const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const MenuUI := preload("res://GUI/ui/MenuUI.gd")

const RAIL_PITCH_DEG := 20.0
const CARRIAGE_START_S := 0.72
const CARRIAGE_END_S := 3.48
const BUNGEE_FRONT_S := 3.68
const CARRIAGE_SHACKLE_OFF := 0.175

const SPOOL_DURATION := 0.20
const CHASE_HANDOFF_DURATION := 0.08
const THROTTLE_LAUNCH_THRESHOLD := 0.55
const THROTTLE_HOLD_REQUIRED := 0.28
const CORRIDOR_CHECK_DIST := 120.0
const CORRIDOR_GOOD_DIST := 108.0
const OVERHEAD_CHECK_DIST := 60.0
const SOLID_OBSTACLE_MASK := 0xFFFFFFFF

static var _catapult_scene_cache: PackedScene = null
static var _launch_wav_cache: AudioStreamWAV = null
static var _spool_wav_cache: AudioStreamWAV = null


static func clear_static_caches() -> void:
	_catapult_scene_cache = null
	_launch_wav_cache = null
	_spool_wav_cache = null


var state: int = State.IDLE_INACTIVE
var _level: Node3D = null
var _drone: Node3D = null
var _respawn: Node3D = null
var _fpv_cam: Camera3D = null
var _preset_idx := 0

var _catapult_root: Node3D = null
var _rail_origin: Node3D = null
var _carriage: Node3D = null
var _aircraft_mount: Node3D = null
var _bungee_cords: Node3D = null
var _status_led: MeshInstance3D = null
var _catapult_cam: Camera3D = null
var _launch_barrel: StaticBody3D = null

var _third_person_view := true
var _keep_third_person_after_launch := false
var _aircraft_belly_lift := 0.10
var _aircraft_z_offset := 0.0
var _launch_speed := 25.0
var _rail_accel_duration := 0.32
var _carriage_s := CARRIAGE_START_S
var _carriage_recoil_t := 0.0

var _spool_t := 0.0
var _rail_t := 0.0
var _chase_t := 0.0
var _throttle_hold_t := 0.0
var _visual_rpm := 0.0
var _target_rpm := 12000.0
var _ground_y := 0.0
var _corridor_clear_dist := 0.0
var _gate_positions: Array[Vector3] = []
var _tree_positions: Array[Vector2] = []

var _ui_layer: CanvasLayer = null
var _view_btn: Button = null
var _progress_bar: ProgressBar = null

var _sfx_launch: AudioStreamPlayer = null
var _sfx_spool: AudioStreamPlayer = null
var _dust_particles: GPUParticles3D = null


func get_state() -> int:
	return state


func is_active() -> bool:
	return state == State.READY_ON_RAIL \
			or state == State.SPOOLING \
			or state == State.RAIL_ACCELERATION


func is_controlling_camera() -> bool:
	return _third_person_view and (is_active() or state == State.POST_LAUNCH_CHASE)


func get_catapult_root() -> Node3D:
	return _catapult_root


func get_catapult_camera() -> Camera3D:
	return _catapult_cam


func get_corridor_clear_distance() -> float:
	return _corridor_clear_dist


func recheck_clearance_if_ready() -> void:
	if state != State.READY_ON_RAIL or _catapult_root == null or not is_instance_valid(_catapult_root):
		return
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return
	_refresh_dynamic_obstacle_caches()
	var space := w3d.direct_space_state
	var excl := _build_ray_exclude()
	var cur_pos := _catapult_root.global_position
	var cur_yaw := _catapult_root.global_rotation.y
	var cur_clear := _measure_corridor_clearance(space, cur_pos, cur_yaw, excl)
	var gate_too_close := _is_near_any_gate(cur_pos, 13.0)
	if not gate_too_close and cur_clear >= CORRIDOR_GOOD_DIST:
		_corridor_clear_dist = cur_clear
		return
	_place_catapult_on_ground()
	_apply_carriage_pose(_carriage_s, 0.0)
	_lock_drone_on_carriage()
	_sync_camera_and_model_visibility()


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


static func is_fixed_wing_preset(preset_idx: int) -> bool:
	if DroneCatalog == null:
		return false
	var p := DroneCatalog.preset(preset_idx)
	return bool(p.get("fixed_wing", false))


func begin(level: Node3D) -> bool:
	if level == null or not is_instance_valid(level):
		return false
	_level = level
	_drone = level.get_node_or_null("Drone") as Node3D
	_respawn = level.get_node_or_null("Respawn") as Node3D
	if _drone == null or not is_instance_valid(_drone):
		return false
	_fpv_cam = _drone.get_node_or_null("FPVCamera") as Camera3D
	_preset_idx = Global.drone_preset if Global != null else 0
	if not is_fixed_wing_preset(_preset_idx):
		return false

	_build_audio()
	if not _build_catapult_model():
		return false
	_build_ui()
	_hide_legacy_launch_barrel()
	reset_to_rail()
	return true


func reset_to_rail() -> void:
	if _level == null or not is_instance_valid(_level) \
			or _drone == null or not is_instance_valid(_drone):
		return
	_preset_idx = Global.drone_preset if Global != null else 0
	if not is_fixed_wing_preset(_preset_idx):
		cleanup()
		return
	_fpv_cam = _drone.get_node_or_null("FPVCamera") as Camera3D
	_configure_airframe_launch_params()
	_hide_legacy_launch_barrel()
	_place_catapult_on_ground()

	state = State.READY_ON_RAIL
	_carriage_s = CARRIAGE_START_S
	_spool_t = 0.0
	_rail_t = 0.0
	_chase_t = 0.0
	_throttle_hold_t = 0.0
	_carriage_recoil_t = 0.0
	_visual_rpm = 180.0
	_keep_third_person_after_launch = false
	_third_person_view = true

	_apply_carriage_pose(_carriage_s, 0.0)
	_lock_drone_on_carriage()
	_sync_camera_and_model_visibility()
	_update_ui()
	_sync_touch_arm_button()
	if _level != null and is_instance_valid(_level) and _level.has_method("_set_flash"):
		_level.call("_set_flash", _tx(
				"КАТАПУЛЬТА ГОТОВА · НАТИСНІТЬ ARM ДЛЯ ЗАПУСКУ",
				"CATAPULT READY · PRESS ARM TO LAUNCH"))

	if _sfx_spool != null and _sfx_spool.playing:
		_sfx_spool.stop()
	set_process(true)
	set_physics_process(true)
	set_process_input(true)


func cleanup() -> void:
	state = State.IDLE_INACTIVE
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	if _drone != null and is_instance_valid(_drone) and _drone.has_method("set"):
		_drone.set("catapult_locked", false)
		_drone.set("catapult_visual_rpm", 0.0)
	if _catapult_cam != null and is_instance_valid(_catapult_cam):
		_catapult_cam.current = false
	if _fpv_cam != null and is_instance_valid(_fpv_cam):
		_fpv_cam.current = true
		if _level != null and is_instance_valid(_level):
			_level.set("camera", _fpv_cam)
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.queue_free()
		_ui_layer = null
	if _catapult_root != null and is_instance_valid(_catapult_root):
		_catapult_root.queue_free()
		_catapult_root = null
	if _dust_particles != null and is_instance_valid(_dust_particles):
		_dust_particles.queue_free()
		_dust_particles = null
	if _sfx_launch != null and is_instance_valid(_sfx_launch):
		_sfx_launch.stop()
	if _sfx_spool != null and is_instance_valid(_sfx_spool):
		_sfx_spool.stop()
	if _level != null and is_instance_valid(_level) and _level.has_method("_refresh_model_visibility"):
		_level.call("_refresh_model_visibility")


func trigger_launch() -> bool:
	if state != State.READY_ON_RAIL:
		return false
	state = State.SPOOLING
	_spool_t = 0.0
	_throttle_hold_t = 0.0
	if _sfx_spool != null and _sfx_spool.stream != null:
		_sfx_spool.pitch_scale = 0.72
		_sfx_spool.volume_db = -14.0
		_sfx_spool.play()
	Haptics.pulse(24, 0.45, "catapult_spool")
	_update_ui()
	return true


func toggle_camera_view() -> void:
	set_camera_view(not _third_person_view)


func set_camera_view(third_person: bool) -> void:
	_third_person_view = third_person
	if state == State.POST_LAUNCH_CHASE:
		_keep_third_person_after_launch = third_person
	_sync_camera_and_model_visibility()
	_update_ui()


# ---------------------------------------------------------------------------
# Build 3D Catapult, Audio & Tactical UI
# ---------------------------------------------------------------------------
func _build_catapult_model() -> bool:
	if _catapult_root != null and is_instance_valid(_catapult_root):
		return true
	if _catapult_scene_cache == null and ResourceLoader.exists(CATAPULT_GLB_PATH):
		_catapult_scene_cache = load(CATAPULT_GLB_PATH) as PackedScene
	var inst: Node3D = null
	if _catapult_scene_cache != null:
		inst = _catapult_scene_cache.instantiate() as Node3D
	if inst == null:
		var real_p := ProjectSettings.globalize_path(CATAPULT_GLB_PATH)
		if FileAccess.file_exists(real_p):
			var doc := GLTFDocument.new()
			var gstate := GLTFState.new()
			if doc.append_from_file(real_p, gstate) == OK:
				inst = doc.generate_scene(gstate) as Node3D
	if inst == null:
		push_warning("[FixedWingCatapult] Missing catapult GLB: " + CATAPULT_GLB_PATH)
		return false

	inst.name = "FixedWingCatapult"
	for gi in inst.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(inst)
	_catapult_root = inst
	_rail_origin = inst.find_child("RailTrackOrigin", true, false) as Node3D
	_carriage = inst.find_child("LaunchCarriage", true, false) as Node3D
	_aircraft_mount = inst.find_child("AircraftMount", true, false) as Node3D
	_bungee_cords = inst.find_child("BungeeCords", true, false) as Node3D
	_status_led = inst.find_child("Catapult_StatusLED", true, false) as MeshInstance3D

	if _catapult_cam == null or not is_instance_valid(_catapult_cam):
		_catapult_cam = Camera3D.new()
		_catapult_cam.name = "CatapultLaunchCamera"
		_catapult_cam.fov = 64.0
		_catapult_cam.near = 0.06
		_catapult_cam.far = 2500.0
		_catapult_cam.cull_mask = 1
		_catapult_root.add_child(_catapult_cam)

	_build_dust_vfx()
	return _rail_origin != null and _carriage != null and _aircraft_mount != null


func _build_dust_vfx() -> void:
	if DisplayServer.get_name() == "headless" or _catapult_root == null:
		return
	var gp := GPUParticles3D.new()
	gp.name = "CatapultLaunchDust"
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 9, 12))
	gp.amount = 18
	gp.one_shot = true
	gp.explosiveness = 0.88
	gp.lifetime = 0.72
	gp.emitting = false
	gp.local_coords = false
	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.22, 1.0)
	proc.spread = 32.0
	proc.initial_velocity_min = 2.8
	proc.initial_velocity_max = 6.5
	proc.damping_min = 3.5
	proc.damping_max = 5.5
	proc.gravity = Vector3(0.0, 0.4, 0.0)
	proc.scale_min = 0.35
	proc.scale_max = 0.95
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	grad.colors = PackedColorArray([
		Color(0.75, 0.72, 0.66, 0.0),
		Color(0.72, 0.68, 0.60, 0.42),
		Color(0.65, 0.62, 0.56, 0.16),
		Color(0.60, 0.58, 0.52, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	proc.color_ramp = gtex
	proc.scale_curve = preload("res://scripts/util/particle_profiles.gd").expansion()
	gp.process_material = proc

	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	var exp_script := preload("res://combat/explosion.gd")
	mat.albedo_texture = exp_script._smoke_puff_texture()
	quad.material = mat
	gp.draw_pass_1 = quad
	gp.position = Vector3(0.0, 0.78, 1.45)
	_catapult_root.add_child(gp)
	_dust_particles = gp


func _build_audio() -> void:
	if _sfx_launch == null:
		_sfx_launch = AudioStreamPlayer.new()
		_sfx_launch.name = "CatapultLaunchSFX"
		_sfx_launch.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		_sfx_launch.stream = _get_launch_wav()
		_sfx_launch.volume_db = -3.0
		add_child(_sfx_launch)
	if _sfx_spool == null:
		_sfx_spool = AudioStreamPlayer.new()
		_sfx_spool.name = "CatapultSpoolSFX"
		_sfx_spool.bus = "Engine" if AudioServer.get_bus_index("Engine") >= 0 else "Master"
		_sfx_spool.stream = _get_spool_wav()
		_sfx_spool.volume_db = -14.0
		add_child(_sfx_spool)


static func _get_launch_wav() -> AudioStreamWAV:
	if _launch_wav_cache != null:
		return _launch_wav_cache
	var rate := 22050
	var dur := 0.52
	var samples := int(rate * dur)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40721
	var lp := 0.0
	for i in range(samples):
		var t := float(i) / float(rate)
		# Crisp metallic latch clack at t=0.00..0.04
		var clack := sin(TAU * (360.0 + 520.0 * exp(-t * 48.0)) * t) * exp(-t * 58.0) * 0.68
		# Elastic bungee snap + pneumatic whoosh sweeping upward along rail
		var snap := sin(TAU * (135.0 + 90.0 * t) * t) * exp(-t * 9.5) * 0.42
		var noise := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.16 + 0.24 * clampf(t / 0.25, 0.0, 1.0))
		var whoosh_env := smoothstep(0.0, 0.04, t) * exp(-maxf(t - 0.08, 0.0) * 6.5)
		var rail_whir := sin(TAU * (420.0 + 780.0 * clampf(t / 0.30, 0.0, 1.0)) * t) * whoosh_env * 0.14
		# Carriage bumper thump at rail end (t ~ 0.31)
		var bt := t - 0.31
		var bumper := 0.0
		if bt > 0.0 and bt < 0.09:
			bumper = sin(TAU * 115.0 * bt) * exp(-bt * 45.0) * 0.45
		var s := clampf(clack + snap + lp * whoosh_env * 0.62 + rail_whir + bumper, -0.98, 0.98)
		var v := int(roundf(s * 32767.0))
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_launch_wav_cache = wav
	return wav


static func _get_spool_wav() -> AudioStreamWAV:
	if _spool_wav_cache != null:
		return _spool_wav_cache
	var rate := 22050
	var dur := 0.65
	var samples := int(rate * dur)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var phase := 0.0
	var phase2 := 0.0
	for i in range(samples):
		var t := float(i) / float(rate)
		var u := clampf(t / dur, 0.0, 1.0)
		var freq := lerpf(160.0, 520.0, u * u)
		phase += TAU * freq / float(rate)
		phase2 += TAU * (freq * 2.02) / float(rate)
		var env := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.55, 0.65, t))
		var s := (sin(phase) * 0.42 + sin(phase2) * 0.22) * env
		var v := int(roundf(clampf(s, -0.95, 0.95) * 32767.0))
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	_spool_wav_cache = wav
	return wav


func _build_ui() -> void:
	if _ui_layer != null and is_instance_valid(_ui_layer):
		return
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "CatapultLaunchUI"
	_ui_layer.layer = 18
	add_child(_ui_layer)

	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	# Top-right 3RD / FPV camera toggle badge (below telemetry block, zero overlap)
	_view_btn = Button.new()
	_view_btn.name = "CatapultViewBtn"
	_view_btn.focus_mode = Control.FOCUS_NONE
	_view_btn.custom_minimum_size = Vector2(106, 38)
	_view_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_view_btn.offset_left = -132.0
	_view_btn.offset_top = 132.0
	_view_btn.offset_right = -20.0
	_view_btn.offset_bottom = 170.0
	_view_btn.add_theme_font_size_override("font_size", 15)
	_view_btn.add_theme_color_override("font_color", Color(0.95, 0.97, 0.98))
	var v_norm := StyleBoxFlat.new()
	v_norm.bg_color = Color(0.06, 0.08, 0.10, 0.80)
	v_norm.border_color = Color(0.94, 0.75, 0.12, 0.82)
	v_norm.set_border_width_all(2)
	v_norm.set_corner_radius_all(6)
	var v_hov := v_norm.duplicate() as StyleBoxFlat
	v_hov.bg_color = Color(0.14, 0.17, 0.20, 0.92)
	_view_btn.add_theme_stylebox_override("normal", v_norm)
	_view_btn.add_theme_stylebox_override("hover", v_hov)
	_view_btn.add_theme_stylebox_override("pressed", v_hov)
	_view_btn.pressed.connect(toggle_camera_view)
	root.add_child(_view_btn)

	# Slim top-center spool/launch progress bar (shown ONLY while spooling/accelerating)
	_progress_bar = ProgressBar.new()
	_progress_bar.name = "CatapultSpoolBar"
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.visible = false
	_progress_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_progress_bar.offset_left = -120.0
	_progress_bar.offset_right = 120.0
	_progress_bar.offset_top = 84.0
	_progress_bar.offset_bottom = 92.0
	var bg_bar := StyleBoxFlat.new()
	bg_bar.bg_color = Color(0.10, 0.12, 0.15, 0.85)
	bg_bar.set_corner_radius_all(4)
	var fg_bar := StyleBoxFlat.new()
	fg_bar.bg_color = Color(0.96, 0.78, 0.12, 1.0)
	fg_bar.set_corner_radius_all(4)
	_progress_bar.add_theme_stylebox_override("background", bg_bar)
	_progress_bar.add_theme_stylebox_override("fill", fg_bar)
	root.add_child(_progress_bar)


func _update_ui() -> void:
	if _ui_layer == null or not is_instance_valid(_ui_layer):
		return
	var pause_open := false
	if _level != null and is_instance_valid(_level):
		var pm := _level.get_node_or_null("PauseMenu") as CanvasItem
		if pm != null and pm.visible:
			pause_open = true
	var show_ui := is_active() and not pause_open \
			and not OS.has_environment("DRONE_CLEAN_SHOT")
	_ui_layer.visible = show_ui
	if not show_ui:
		return
	if _view_btn != null:
		_view_btn.text = "[ 3RD ]" if _third_person_view else "[ FPV ]"
	if _progress_bar != null:
		_progress_bar.visible = (state == State.SPOOLING or state == State.RAIL_ACCELERATION)


# ---------------------------------------------------------------------------
# Placement & Per-Airframe Seating Math
# ---------------------------------------------------------------------------
func _configure_airframe_launch_params() -> void:
	var p := DroneCatalog.preset(_preset_idx)
	var pid := str(p.get("id", ""))
	_target_rpm = maxf(float(p.get("rpm", 9000.0)), 4000.0)
	match pid:
		"chaklun_jet":
			_launch_speed = 15.0
			_rail_accel_duration = 0.72
			_aircraft_z_offset = -0.18
		"furia":
			_launch_speed = 13.0
			_rail_accel_duration = 0.75
			_aircraft_z_offset = -0.12
		"leleka100":
			_launch_speed = 11.5
			_rail_accel_duration = 0.78
			_aircraft_z_offset = -0.06
		_:
			_launch_speed = 12.5
			_rail_accel_duration = 0.75
			_aircraft_z_offset = -0.06

	# Compute exact vertical belly lift from the live DroneModel mesh bounds so
	# fuselage/warhead rests cleanly on top of the carriage rubber pads without
	# clipping through the twin aluminum rails.
	var belly_min_y := -0.08
	var model := _drone.get_node_or_null("DroneModel") as Node3D if _drone != null else null
	if model != null and is_instance_valid(model):
		var first := true
		var stack: Array = [[model, model.transform]]
		while not stack.is_empty():
			var pair: Array = stack.pop_back()
			var cur := pair[0] as Node
			var xf := pair[1] as Transform3D
			for ch in cur.get_children():
				var ch_xf := xf * (ch as Node3D).transform if ch is Node3D else xf
				stack.append([ch, ch_xf])
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.mesh == null or not mi.visible:
					continue
				var ln := String(mi.name).to_lower()
				if ln.contains("prop") or ln.contains("blade") or ln.contains("blur") or ln.contains("tip"):
					continue
				var aabb := mi.mesh.get_aabb()
				for ci in range(8):
					var pt := xf * aabb.get_endpoint(ci)
					if first or pt.y < belly_min_y:
						belly_min_y = pt.y
						first = false
	_aircraft_belly_lift = clampf(-belly_min_y + 0.015, 0.04, 0.28)


func _hide_legacy_launch_barrel() -> void:
	if _level == null or not is_instance_valid(_level):
		return
	_launch_barrel = _level.get_node_or_null("TacticalLaunchBarrel") as StaticBody3D
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		_launch_barrel.visible = false
		_launch_barrel.collision_layer = 0
		_launch_barrel.collision_mask = 0


func _build_ray_exclude() -> Array[RID]:
	var excl: Array[RID] = []
	if _drone is CollisionObject3D and is_instance_valid(_drone):
		excl.append((_drone as CollisionObject3D).get_rid())
	if _launch_barrel != null and is_instance_valid(_launch_barrel):
		excl.append(_launch_barrel.get_rid())
	return excl


func _sample_ground_y(x: float, z: float, fallback_y: float) -> float:
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var excl := _build_ray_exclude()
		var q_local := PhysicsRayQueryParameters3D.create(
				Vector3(x, fallback_y + 2.8, z),
				Vector3(x, fallback_y - 12.0, z))
		q_local.collision_mask = SOLID_OBSTACLE_MASK
		q_local.collide_with_areas = false
		q_local.exclude = excl
		var hit_local := w3d.direct_space_state.intersect_ray(q_local)
		if not hit_local.is_empty():
			return float((hit_local["position"] as Vector3).y)
		var q_wide := PhysicsRayQueryParameters3D.create(
				Vector3(x, fallback_y + 38.0, z),
				Vector3(x, fallback_y - 38.0, z))
		q_wide.collision_mask = SOLID_OBSTACLE_MASK
		q_wide.collide_with_areas = false
		q_wide.exclude = excl
		var hit_wide := w3d.direct_space_state.intersect_ray(q_wide)
		if not hit_wide.is_empty():
			return float((hit_wide["position"] as Vector3).y)
	return fallback_y


func _ray_dist(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3,
		excl: Array[RID]) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = SOLID_OBSTACLE_MASK
	q.collide_with_areas = false
	q.exclude = excl
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return from.distance_to(to)
	return from.distance_to(hit["position"] as Vector3)


func _refresh_dynamic_obstacle_caches() -> void:
	_gate_positions.clear()
	_tree_positions.clear()
	if _level == null or not is_instance_valid(_level):
		return
	for prop_name: String in ["_training_rings", "_rig_gate_triggers"]:
		var arr_v: Variant = _level.get(prop_name)
		if arr_v is Array:
			for item in (arr_v as Array):
				if item is Node3D and is_instance_valid(item):
					var n3 := item as Node3D
					if n3.visible:
						_gate_positions.append(n3.global_position)
	var triggers_v: Variant = _level.get("_triggers")
	if triggers_v is Node and is_instance_valid(triggers_v):
		for ch in (triggers_v as Node).get_children():
			if ch is Area3D and is_instance_valid(ch) and (ch as Node3D).visible:
				var gp := (ch as Node3D).global_position
				var dup := false
				for existing: Vector3 in _gate_positions:
					if existing.distance_squared_to(gp) < 4.0:
						dup = true
						break
				if not dup:
					_gate_positions.append(gp)
	if _level.has_method("_tree_positions_snapshot"):
		var trees_v: Variant = _level.call("_tree_positions_snapshot")
		if trees_v is Array:
			for t in (trees_v as Array):
				if t is Vector2:
					_tree_positions.append(t as Vector2)
				elif t is Vector3:
					var tv := t as Vector3
					_tree_positions.append(Vector2(tv.x, tv.z))


func _is_near_any_gate(pos: Vector3, radius: float) -> bool:
	var r2 := radius * radius
	for gp: Vector3 in _gate_positions:
		var dx := pos.x - gp.x
		var dz := pos.z - gp.z
		if dx * dx + dz * dz < r2 and absf(pos.y - gp.y) < 18.0:
			return true
	return false


func _is_near_any_tree(x: float, z: float, radius: float) -> bool:
	var r2 := radius * radius
	for tp: Vector2 in _tree_positions:
		var dx := x - tp.x
		var dz := z - tp.y
		if dx * dx + dz * dz < r2:
			return true
	return false


func _is_spot_wet(x: float, z: float, gy: float) -> bool:
	if _level == null or not is_instance_valid(_level):
		return false
	if _level.has_method("_spawn_is_wet") and bool(_level.call("_spawn_is_wet", x, z, gy)):
		return true
	if _level.has_method("_map_water_level"):
		var wy := float(_level.call("_map_water_level"))
		if gy < wy + 0.35:
			return true
	return false


func _probe_ground_surface(space: PhysicsDirectSpaceState3D, x: float, z: float,
		ref_y: float, excl: Array[RID]) -> Dictionary:
	# Probe slightly above ref_y first to avoid snapping onto high bridge decks or rooftops.
	var q := PhysicsRayQueryParameters3D.create(
			Vector3(x, ref_y + 4.0, z),
			Vector3(x, ref_y - 16.0, z))
	q.collision_mask = SOLID_OBSTACLE_MASK
	q.collide_with_areas = false
	q.exclude = excl
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		q.from = Vector3(x, ref_y + 36.0, z)
		q.to = Vector3(x, ref_y - 36.0, z)
		hit = space.intersect_ray(q)
	if hit.is_empty():
		return {"valid": false, "y": ref_y}
	var pos: Vector3 = hit["position"]
	var norm: Vector3 = hit["normal"]
	if norm.y < 0.86:
		return {"valid": false, "y": pos.y}
	if _is_spot_wet(x, z, pos.y):
		return {"valid": false, "y": pos.y}
	return {"valid": true, "y": pos.y}


func _evaluate_spot_pad(space: PhysicsDirectSpaceState3D, x: float, z: float,
		ref_y: float, excl: Array[RID]) -> Dictionary:
	if _level != null and is_instance_valid(_level) \
			and _level.has_method("_in_building_footprint") \
			and bool(_level.call("_in_building_footprint", x, z, 6.0)):
		return {"valid": false}
	if _is_near_any_tree(x, z, 9.0):
		return {"valid": false}
	var center := _probe_ground_surface(space, x, z, ref_y, excl)
	if not bool(center["valid"]):
		return {"valid": false}
	var cy: float = float(center["y"])
	if _is_near_any_gate(Vector3(x, cy + 1.5, z), 13.0):
		return {"valid": false}
	# Must have completely open sky directly overhead + 2 m canopy margin
	# (rejects bridges, overpasses, hangar roofs, arches, cranes, billboards)
	for sky_off: Vector2 in [Vector2.ZERO, Vector2(2.0, 0.0), Vector2(-2.0, 0.0),
			Vector2(0.0, 2.0), Vector2(0.0, -2.0)]:
		var up_from := Vector3(x + sky_off.x, cy + 1.1, z + sky_off.y)
		var up_d := _ray_dist(space, up_from, up_from + Vector3.UP * OVERHEAD_CHECK_DIST, excl)
		if up_d < OVERHEAD_CHECK_DIST - 0.5:
			return {"valid": false}
	# Check flat tripod footprint (1.8 m radius)
	var max_y := cy
	var min_y := cy
	for off: Vector2 in [Vector2(1.8, 0.0), Vector2(-1.8, 0.0), Vector2(0.0, 1.8), Vector2(0.0, -1.8)]:
		var sp := _probe_ground_surface(space, x + off.x, z + off.y, cy, excl)
		if not bool(sp["valid"]):
			return {"valid": false}
		var sy := float(sp["y"])
		max_y = maxf(max_y, sy)
		min_y = minf(min_y, sy)
	if max_y - min_y > 0.50:
		return {"valid": false}
	# 360-degree clearance at low (ramps/barriers/crates) & mid (walls/pillars/vehicles) height
	for h_off: float in [0.65, 1.50]:
		var side_from := Vector3(x, cy + h_off, z)
		for dir2: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
				Vector3(0.707, 0, 0.707), Vector3(-0.707, 0, 0.707),
				Vector3(0.707, 0, -0.707), Vector3(-0.707, 0, -0.707)]:
			if _ray_dist(space, side_from, side_from + dir2 * 4.2, excl) < 3.8:
				return {"valid": false}
	return {"valid": true, "y": max_y}


func _measure_corridor_clearance(space: PhysicsDirectSpaceState3D, origin: Vector3,
		yaw: float, excl: Array[RID]) -> float:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var min_clear := CORRIDOR_CHECK_DIST

	# Keep the 3RD camera space directly behind the rail completely unobstructed
	for bx: float in [-0.9, 0.0, 0.9]:
		var back_start: Vector3 = origin + Vector3.UP * 1.65 + right * bx
		if _ray_dist(space, back_start, back_start - fwd * 5.0, excl) < 4.5:
			return 0.0

	# Verify open sky above the rail exit & climb zone (prevents hitting bridge beams / cranes)
	for ahead: float in [3.5, 10.0, 20.0, 35.0]:
		var p_sky: Vector3 = origin + fwd * ahead + Vector3.UP * (1.8 + ahead * 0.22)
		var sky_d := _ray_dist(space, p_sky, p_sky + Vector3.UP * 45.0, excl)
		if sky_d < 42.0:
			min_clear = minf(min_clear, ahead)
			if min_clear < 15.0:
				return min_clear

	# Near-field horizontal sweep across wingspan at low & mid height
	for ly_h: float in [0.75, 1.55]:
		for lx: float in [-3.2, -1.6, 0.0, 1.6, 3.2]:
			var p0: Vector3 = origin + Vector3.UP * ly_h + right * lx
			var d_hor := _ray_dist(space, p0, p0 + fwd * 34.0, excl)
			if d_hor < 33.5:
				min_clear = minf(min_clear, d_hor)
				if min_clear < 15.0:
					return min_clear

	# Shallow safety margin (5.5 deg) out to 62 m in case pilot pitches down right after exit
	var pr_shallow := deg_to_rad(5.5)
	var shallow_dir := (fwd * cos(pr_shallow) + Vector3.UP * sin(pr_shallow)).normalized()
	for lx: float in [-3.2, 0.0, 3.2]:
		var s0: Vector3 = origin + fwd * 1.2 + right * lx + Vector3.UP * 1.35
		var ds := _ray_dist(space, s0, s0 + shallow_dir * 62.0, excl)
		if ds < 61.5:
			min_clear = minf(min_clear, ds)
			if min_clear < 15.0:
				return min_clear

	# Full 3D climb corridor envelope: shallow-normal (12 deg), rail (20 deg), steep (28 deg)
	# across generous wingspan (-3.2..+3.2 m) and belly/tail vertical clearance
	for pitch_deg: float in [12.0, 20.0, 28.0]:
		var pr := deg_to_rad(pitch_deg)
		var climb_dir := (fwd * cos(pr) + Vector3.UP * sin(pr)).normalized()
		for lx: float in [-3.2, -1.6, 0.0, 1.6, 3.2]:
			var start: Vector3 = origin + fwd * 1.2 + right * lx + Vector3.UP * 1.55
			var d := _ray_dist(space, start, start + climb_dir * CORRIDOR_CHECK_DIST, excl)
			min_clear = minf(min_clear, d)
			if min_clear < 15.0:
				return min_clear
		for ly: float in [0.85, 2.85]:
			var start_v: Vector3 = origin + fwd * 1.2 + Vector3.UP * ly
			var dv := _ray_dist(space, start_v, start_v + climb_dir * CORRIDOR_CHECK_DIST, excl)
			min_clear = minf(min_clear, dv)
			if min_clear < 15.0:
				return min_clear

	# Reject firing straight into a visual Freestyle Gate arch in the first 52 m
	if not _gate_positions.is_empty():
		var pr20 := deg_to_rad(20.0)
		var rail_dir := (fwd * cos(pr20) + Vector3.UP * sin(pr20)).normalized()
		var rail_origin := origin + Vector3.UP * 1.55
		for gp: Vector3 in _gate_positions:
			var rel := gp - rail_origin
			var proj := rel.dot(rail_dir)
			if proj >= -4.0 and proj <= 52.0:
				var perp := (rel - rail_dir * proj).length()
				if perp < 9.5:
					min_clear = minf(min_clear, maxf(0.0, proj - 9.5))

	# Keep the initial low climb (first 50 m) well clear of MultiMesh tree crowns
	if not _tree_positions.is_empty():
		var ox := origin.x
		var oz := origin.z
		for tp: Vector2 in _tree_positions:
			var rx := tp.x - ox
			var rz := tp.y - oz
			var along := rx * fwd.x + rz * fwd.z
			if along >= -3.0 and along <= 50.0:
				var side := absf(rx * right.x + rz * right.z)
				if side < 7.0:
					min_clear = minf(min_clear, maxf(0.0, along - 7.0))

	return min_clear


func _find_clear_launch_pose(spawn_pos: Vector3, spawn_yaw: float, fallback_y: float) -> Dictionary:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return {"pos": Vector3(spawn_pos.x, fallback_y, spawn_pos.z), "yaw": spawn_yaw, "clear": CORRIDOR_CHECK_DIST}
	_refresh_dynamic_obstacle_caches()
	var space := w3d.direct_space_state
	var excl := _build_ray_exclude()
	var safe_bound := 145.0
	if _level != null and _level.get("MAP_GROUND_SAFE") != null:
		safe_bound = maxf(float(_level.get("MAP_GROUND_SAFE")) - 12.0, 40.0)

	var best_pos := Vector3(spawn_pos.x, _sample_ground_y(spawn_pos.x, spawn_pos.z, fallback_y), spawn_pos.z)
	var best_yaw := spawn_yaw
	var best_clear := -1.0

	# 1. Check original spawn point first: try authored heading, then all 16 compass headings
	var base_pad := _evaluate_spot_pad(space, spawn_pos.x, spawn_pos.z, fallback_y, excl)
	if bool(base_pad["valid"]):
		var base_origin := Vector3(spawn_pos.x, float(base_pad["y"]), spawn_pos.z)
		for step_deg: float in [0.0, 22.5, -22.5, 45.0, -45.0, 67.5, -67.5, 90.0, -90.0,
				112.5, -112.5, 135.0, -135.0, 157.5, -157.5, 180.0]:
			var cand_yaw: float = spawn_yaw + deg_to_rad(step_deg)
			var c := _measure_corridor_clearance(space, base_origin, cand_yaw, excl)
			if c > best_clear:
				best_clear = c
				best_pos = base_origin
				best_yaw = cand_yaw
			if best_clear >= CORRIDOR_CHECK_DIST - 0.5:
				return {"pos": best_pos, "yaw": best_yaw, "clear": best_clear}
		if best_clear >= CORRIDOR_GOOD_DIST:
			return {"pos": best_pos, "yaw": best_yaw, "clear": best_clear}

	# 2. Spawn is under a bridge/overpass, beside a racing gate/wall, or hemmed in by buildings/trees:
	#    search concentric rings (starting small for helipads/decks, expanding up to 136 m for open clearings)
	for radius: float in [6.0, 12.0, 20.0, 32.0, 46.0, 64.0, 84.0, 108.0, 136.0]:
		var ring_best_clear := best_clear
		for k in range(16):
			var ang: float = spawn_yaw + float(k) * (TAU / 16.0)
			var cx: float = spawn_pos.x + sin(ang) * radius
			var cz: float = spawn_pos.z + cos(ang) * radius
			if absf(cx) > safe_bound or absf(cz) > safe_bound:
				continue
			var pad := _evaluate_spot_pad(space, cx, cz, fallback_y, excl)
			if not bool(pad["valid"]):
				continue
			var cand_origin := Vector3(cx, float(pad["y"]), cz)
			var to_center_yaw := atan2(cx, cz)
			var test_yaws: Array[float] = [
				spawn_yaw,
				to_center_yaw,
				spawn_yaw + deg_to_rad(30.0),
				spawn_yaw - deg_to_rad(30.0),
				spawn_yaw + deg_to_rad(60.0),
				spawn_yaw - deg_to_rad(60.0),
				spawn_yaw + deg_to_rad(90.0),
				spawn_yaw - deg_to_rad(90.0),
				spawn_yaw + deg_to_rad(120.0),
				spawn_yaw - deg_to_rad(120.0),
				spawn_yaw + deg_to_rad(150.0),
				spawn_yaw + PI,
			]
			for ty: float in test_yaws:
				var c := _measure_corridor_clearance(space, cand_origin, ty, excl)
				if c > best_clear:
					best_clear = c
					best_pos = cand_origin
					best_yaw = ty
					ring_best_clear = best_clear
				if best_clear >= CORRIDOR_CHECK_DIST - 0.5:
					return {"pos": best_pos, "yaw": best_yaw, "clear": best_clear}
		if ring_best_clear >= CORRIDOR_GOOD_DIST:
			return {"pos": best_pos, "yaw": best_yaw, "clear": best_clear}

	return {"pos": best_pos, "yaw": best_yaw, "clear": maxf(best_clear, 0.0)}


func _place_catapult_on_ground() -> void:
	if _catapult_root == null or not is_instance_valid(_catapult_root):
		return
	var spawn_pos := _respawn.global_position if (_respawn != null and is_instance_valid(_respawn)) \
			else _drone.global_position
	var spawn_yaw := _respawn.global_rotation.y if (_respawn != null and is_instance_valid(_respawn)) \
			else _drone.global_rotation.y
	var fallback_y: float = float(_level.get("_ground_y")) \
			if (_level != null and _level.get("_ground_y") != null) else spawn_pos.y

	var pose := _find_clear_launch_pose(spawn_pos, spawn_yaw, fallback_y)
	var chosen_pos: Vector3 = pose["pos"]
	var chosen_yaw: float = float(pose["yaw"])
	_corridor_clear_dist = float(pose["clear"])

	# Ground all tripod feet cleanly without sinking into slopes
	var base_y := chosen_pos.y
	var fwd := Vector3(-sin(chosen_yaw), 0.0, -cos(chosen_yaw))
	var right := Vector3(cos(chosen_yaw), 0.0, -sin(chosen_yaw))
	var gy_rear := _sample_ground_y(chosen_pos.x - fwd.x * 1.4, chosen_pos.z - fwd.z * 1.4, base_y)
	var gy_front := _sample_ground_y(chosen_pos.x + fwd.x * 0.9, chosen_pos.z + fwd.z * 0.9, base_y)
	var gy_left := _sample_ground_y(chosen_pos.x - right.x * 0.75, chosen_pos.z - right.z * 0.75, base_y)
	var gy_right := _sample_ground_y(chosen_pos.x + right.x * 0.75, chosen_pos.z + right.z * 0.75, base_y)
	_ground_y = maxf(base_y, maxf(maxf(gy_rear, gy_front), maxf(gy_left, gy_right)))
	if _ground_y - base_y > 0.55:
		_ground_y = base_y

	_catapult_root.global_transform = Transform3D(
			Basis(Vector3.UP, chosen_yaw),
			Vector3(chosen_pos.x, _ground_y, chosen_pos.z))
	print("[FixedWingCatapult] placed at ", _catapult_root.global_position.snapped(Vector3(0.1, 0.1, 0.1)),
			" yaw=", int(roundf(rad_to_deg(chosen_yaw))), "deg corridor_clear=", int(roundf(_corridor_clear_dist)), "m")
	_update_static_catapult_camera(0.0)


func _apply_carriage_pose(s: float, shake_amp: float = 0.0) -> void:
	if _carriage == null or not is_instance_valid(_carriage):
		return
	var jit := Vector3.ZERO
	if shake_amp > 0.0001:
		var t := float(Time.get_ticks_msec()) * 0.095
		jit = Vector3(sin(t * 2.3) * shake_amp, cos(t * 3.1) * shake_amp * 0.7, 0.0)
	_carriage.position = Vector3(jit.x, jit.y, -s)
	if _bungee_cords != null and is_instance_valid(_bungee_cords):
		var cord_len := maxf(BUNGEE_FRONT_S - (s + CARRIAGE_SHACKLE_OFF), 0.06)
		_bungee_cords.scale = Vector3(1.0, 1.0, cord_len)


func _lock_drone_on_carriage() -> void:
	if _drone == null or not is_instance_valid(_drone) \
			or _aircraft_mount == null or not is_instance_valid(_aircraft_mount):
		return
	if _drone.has_method("begin_catapult_lock"):
		_drone.call("begin_catapult_lock")
	else:
		if _drone is RigidBody3D:
			var rb := _drone as RigidBody3D
			rb.freeze = true
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		_drone.set("catapult_locked", true)
	_drone.visible = true
	_sync_drone_to_mount()


func _sync_drone_to_mount() -> void:
	if _drone == null or not is_instance_valid(_drone) \
			or _aircraft_mount == null or not is_instance_valid(_aircraft_mount):
		return
	var mount_xf := _aircraft_mount.global_transform
	var seated_xf := mount_xf.translated_local(Vector3(0.0, _aircraft_belly_lift, _aircraft_z_offset))
	_drone.global_transform = seated_xf
	if _drone is RigidBody3D:
		(_drone as RigidBody3D).linear_velocity = Vector3.ZERO
		(_drone as RigidBody3D).angular_velocity = Vector3.ZERO


func _update_static_catapult_camera(shake_amp: float) -> void:
	if _catapult_cam == null or not is_instance_valid(_catapult_cam) \
			or _catapult_root == null or not is_instance_valid(_catapult_root):
		return
	# Reference-matched rear over-the-rail 3rd-person framing showing aircraft,
	# spinning rear propeller, twin ladder rails, yellow tripod accents & horizon.
	var cam_local := Vector3(0.0, 2.24, 3.62)
	var look_local := Vector3(0.0, 1.24, -2.20)
	if shake_amp > 0.0001:
		var t := float(Time.get_ticks_msec()) * 0.085
		cam_local.x += sin(t * 2.7) * shake_amp
		cam_local.y += cos(t * 3.3) * shake_amp * 0.8
	var world_pos := _catapult_root.to_global(cam_local)
	var world_target := _catapult_root.to_global(look_local)
	_catapult_cam.look_at_from_position(world_pos, world_target, Vector3.UP)


func _sync_touch_arm_button() -> void:
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.has_method("_sync_arm_button_state"):
		tc.call("_sync_arm_button_state", true)


func _sync_camera_and_model_visibility() -> void:
	if _level == null or not is_instance_valid(_level):
		return
	if _third_person_view and _catapult_cam != null and is_instance_valid(_catapult_cam):
		_catapult_cam.current = true
		if _fpv_cam != null and is_instance_valid(_fpv_cam):
			_fpv_cam.current = false
		_level.set("camera", _catapult_cam)
	elif _fpv_cam != null and is_instance_valid(_fpv_cam):
		_fpv_cam.current = true
		if _catapult_cam != null and is_instance_valid(_catapult_cam):
			_catapult_cam.current = false
		_level.set("camera", _fpv_cam)
	if _level.has_method("_refresh_model_visibility"):
		_level.call("_refresh_model_visibility")


# ---------------------------------------------------------------------------
# Input & Frame Loop
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if get_tree() != null and get_tree().paused:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_SPACE or ke.keycode == KEY_E or ke.keycode == KEY_ENTER:
				if state == State.READY_ON_RAIL:
					trigger_launch()
					get_viewport().set_input_as_handled()
			elif ke.keycode == KEY_C:
				toggle_camera_view()
				get_viewport().set_input_as_handled()


func _read_pilot_throttle() -> float:
	var th := 0.0
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null and tc.get("enabled") == true and tc.get("throttle") != null:
		th = maxf(th, clampf(float(tc.get("throttle")), 0.0, 1.0))
	var elrs := get_node_or_null("/root/ElrsWifiInput")
	if elrs != null and elrs.has_method("is_stream_active") and bool(elrs.call("is_stream_active", 2500)):
		var eth = elrs.get("throttle")
		if eth != null:
			th = maxf(th, clampf((float(eth) + 1.0) * 0.5, 0.0, 1.0))
	var bt := get_node_or_null("/root/BluetoothControllerInput")
	if bt != null and bt.has_method("is_active") and bool(bt.call("is_active")):
		th = maxf(th, clampf(float(bt.call("throttle", false)), 0.0, 1.0))
	if Controls != null and Controls.has_method("get_throttle_value"):
		th = maxf(th, clampf(float(Controls.call("get_throttle_value")), 0.0, 1.0))
	if InputMap.has_action("throttle_up"):
		var raw_up := Input.get_action_strength("throttle_up")
		if raw_up > 0.05:
			th = maxf(th, raw_up)
	if _drone != null and is_instance_valid(_drone):
		var fc = _drone.get("flight_controller")
		if fc != null and fc.get("input") is Array and not (fc.get("input") as Array).is_empty():
			th = maxf(th, clampf(float((fc.get("input") as Array)[0]), 0.0, 1.0))
	return clampf(th, 0.0, 1.0)


func _process(delta: float) -> void:
	if state == State.IDLE_INACTIVE or state == State.LAUNCHED:
		return
	if _drone == null or not is_instance_valid(_drone):
		cleanup()
		return
	if get_tree() != null and get_tree().paused:
		return

	# Keep UI visibility synced with PauseMenu
	_update_ui()

	# Detect if external code (e.g. camera switch or QA test) made FPVCamera current
	if _third_person_view and _fpv_cam != null and is_instance_valid(_fpv_cam) \
			and _fpv_cam.current and _catapult_cam != null and not _catapult_cam.current:
		_third_person_view = false
		_update_ui()

	match state:
		State.READY_ON_RAIL:
			_tick_ready(delta)
		State.SPOOLING:
			_tick_spooling(delta)
		State.RAIL_ACCELERATION:
			_tick_rail_accel(delta)
		State.POST_LAUNCH_CHASE:
			_tick_post_launch_chase(delta)


func _tick_ready(delta: float) -> void:
	var th := _read_pilot_throttle()
	var target_idle_rpm := lerpf(210.0, _target_rpm * 0.45, th)
	_visual_rpm = lerpf(_visual_rpm, target_idle_rpm, clampf(delta * 8.0, 0.0, 1.0))
	_drone.set("catapult_visual_rpm", _visual_rpm)
	_apply_carriage_pose(CARRIAGE_START_S, 0.0)
	_sync_drone_to_mount()
	if _third_person_view:
		_update_static_catapult_camera(0.0)
	# If flight controller was armed via RC switch/gamepad/keyboard, launch immediately
	var fc = _drone.get("flight_controller")
	if fc != null and (fc.get("state_armed") == true):
		trigger_launch()


func _tick_spooling(delta: float) -> void:
	_spool_t += delta
	var u := clampf(_spool_t / SPOOL_DURATION, 0.0, 1.0)
	_visual_rpm = lerpf(420.0, _target_rpm, u * u)
	_drone.set("catapult_visual_rpm", _visual_rpm)
	if _progress_bar != null:
		_progress_bar.value = lerpf(35.0, 100.0, u)
	if _sfx_spool != null and _sfx_spool.playing:
		_sfx_spool.pitch_scale = lerpf(0.75, 1.65, u)
		_sfx_spool.volume_db = lerpf(-14.0, -5.0, u)

	_apply_carriage_pose(CARRIAGE_START_S, 0.004 * u)
	_sync_drone_to_mount()
	if _third_person_view:
		_update_static_catapult_camera(0.006 * u)

	if _spool_t >= SPOOL_DURATION:
		_enter_rail_acceleration()


func _enter_rail_acceleration() -> void:
	state = State.RAIL_ACCELERATION
	_rail_t = 0.0
	if _sfx_spool != null and _sfx_spool.playing:
		_sfx_spool.stop()
	if _sfx_launch != null and _sfx_launch.stream != null:
		_sfx_launch.pitch_scale = 0.94 if _launch_speed >= 14.0 else 0.88
		_sfx_launch.play()
	if _dust_particles != null and is_instance_valid(_dust_particles):
		_dust_particles.restart()
		_dust_particles.emitting = true
	Haptics.pulse(55, 0.92, "catapult_launch")
	_update_ui()


func _tick_rail_accel(delta: float) -> void:
	_rail_t += delta
	var u := clampf(_rail_t / _rail_accel_duration, 0.0, 1.0)
	# Smooth progressive launch acceleration along the rail (~1.0 s total launch view before instant FPV)
	var travel := CARRIAGE_END_S - CARRIAGE_START_S
	_carriage_s = CARRIAGE_START_S + travel * pow(u, 1.75)
	_visual_rpm = _target_rpm
	_drone.set("catapult_visual_rpm", _visual_rpm)
	_apply_carriage_pose(_carriage_s, 0.003 * (1.0 - u * 0.4))
	_sync_drone_to_mount()

	if _third_person_view and _catapult_cam != null and _catapult_root != null:
		var shake := 0.006 * (1.0 - u * 0.5)
		var t := float(Time.get_ticks_msec()) * 0.09
		var cam_pos := _catapult_root.to_global(
				Vector3(sin(t * 2.1) * shake, 2.24 + cos(t * 2.9) * shake, 3.62))
		var look_pt := _drone.global_position + (-_drone.global_transform.basis.z) * 1.4
		_catapult_cam.look_at_from_position(cam_pos, look_pt, Vector3.UP)

	if u >= 1.0:
		_detach_aircraft_into_flight()


func _detach_aircraft_into_flight() -> void:
	var rail_fwd := (-_aircraft_mount.global_transform.basis.z).normalized()
	var exit_vel := rail_fwd * _launch_speed

	# Transition state BEFORE arming/releasing so BigLevel._on_drone_armed sees
	# the aircraft is exiting the catapult and preserves its launch velocity.
	state = State.POST_LAUNCH_CHASE
	_chase_t = 0.0
	_carriage_recoil_t = 0.0

	# Release aircraft cleanly into live physics flight with gentle climb-sustain
	if _drone.has_method("release_from_catapult"):
		_drone.call("release_from_catapult", exit_vel, 2.2)
	else:
		_drone.set("catapult_locked", false)
		var fc = _drone.get("flight_controller")
		if fc != null and fc.has_method("request_arm"):
			fc.call("request_arm", true)
		if _drone is RigidBody3D:
			var rb := _drone as RigidBody3D
			rb.freeze = false
			rb.linear_velocity = exit_vel
			rb.angular_velocity = Vector3.ZERO

	_update_ui()
	_sync_touch_arm_button()

	# Start mission immediately on rail exit
	if _level != null and is_instance_valid(_level):
		if _level.has_method("_start_mission") and not bool(_level.get("_mission_started")):
			_level.call("_start_mission")
		if _level.has_method("_set_flash"):
			_level.call("_set_flash", _tx(
					"ЗАПУСК З КАТАПУЛЬТИ · %d км/год" % int(roundf(_launch_speed * 3.6)),
					"CATAPULT LAUNCH · %d km/h" % int(roundf(_launch_speed * 3.6))))

	catapult_launched.emit()

	# If pilot was already in FPV on the rail, hand off immediately (0 chase delay)
	if not _third_person_view:
		_finish_launch_transition()


func _tick_post_launch_chase(delta: float) -> void:
	_chase_t += delta
	# Damped carriage bumper recoil along top end of rail
	_carriage_recoil_t += delta
	var bounce := exp(-_carriage_recoil_t * 14.0) * sin(_carriage_recoil_t * 36.0) * 0.075
	_apply_carriage_pose(clampf(CARRIAGE_END_S - absf(bounce), CARRIAGE_START_S, CARRIAGE_END_S), 0.0)

	if _third_person_view and _catapult_cam != null and is_instance_valid(_catapult_cam) \
			and _drone != null and is_instance_valid(_drone):
		var u := clampf(_chase_t / CHASE_HANDOFF_DURATION, 0.0, 1.0)
		var base_cam := _catapult_root.to_global(Vector3(0.0, 2.24, 3.62))
		var chase_pos := _drone.global_position - (-_drone.global_transform.basis.z) * 3.8 + Vector3(0.0, 1.20, 0.0)
		var cam_pos := base_cam.lerp(chase_pos, u * u * 0.45)
		_catapult_cam.look_at_from_position(cam_pos, _drone.global_position, Vector3.UP)

	if _chase_t >= CHASE_HANDOFF_DURATION:
		_finish_launch_transition()


func _finish_launch_transition() -> void:
	state = State.LAUNCHED
	_apply_carriage_pose(CARRIAGE_END_S, 0.0)
	if not _keep_third_person_after_launch:
		_third_person_view = false
		_sync_camera_and_model_visibility()
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.visible = false
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
