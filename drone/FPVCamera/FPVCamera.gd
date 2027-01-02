extends Camera3D
class_name FPVCamera

const GOPRO_OPTICS_SHADER: Shader = preload("res://shaders/gopro_optics.gdshader")
const ExplosionScript = preload("res://combat/explosion.gd")
const QualityManagerScript = preload("res://scripts/util/quality_manager.gd")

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

var _fisheye_active := false
var _optics_layer: CanvasLayer = null
var _optics_rect: ColorRect = null
var _optics_mat: ShaderMaterial = null
var _sun_ref: WeakRef = null
var _sun_ray_query: PhysicsRayQueryParameters3D = null
var _env_ray_query: PhysicsRayQueryParameters3D = null
var _ray_result := PhysicsIntersectRayResult3D.new()
var _sun_ray_timer := 0.0
var _env_ray_timer := 0.0
var _sun_ray_phase := 0
var _sun_ray_occluded := false
var _sun_visibility := 0.0
var _sun_flare_intensity := 0.0
var _dive_vignette := 0.0
var _water_droplets := 0.0
var _dust_amount := 0.0
var _droplet_drift_x := 0.0
var _droplet_slide := 0.0
var _cached_exclude_rid: RID = RID()
var _downwash_throttle := 0.0
var _downwash_active := false
var _downwash_override_active := false
var _downwash_override_throttle := 0.0
var _loading_suspended := false
var _saved_optics_vis := true

@onready var render_quad: MeshInstance3D = null
var mat: ShaderMaterial = null


func _ready() -> void:
	# 32-bit reversed-Z depth allows 0.015-0.025 m near plane (>= 0.01 for Metal) so close props/warheads stay unclipped.
	near = clampf(clip_near, 0.015, 0.025)
	far = minf(clip_far, 2500.0)
	_collect_fisheye_nodes()
	_setup_gopro_optics()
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
	var mode: int = int(Graphics.graphics_settings.get("fisheye_mode", 0))
	_fisheye_active = mode != Graphics.FisheyeMode.OFF and _fisheye_ready()
	set_process(_fisheye_active or _optics_mat != null)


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
	_dive_vignette = 0.0
	_water_droplets = 0.0
	_dust_amount = 0.0
	_sun_visibility = 0.0
	_sun_flare_intensity = 0.0


func trigger_lens_splash(water_amount: float = 0.0, dust_amount: float = 0.0) -> void:
	_water_droplets = maxf(_water_droplets, clampf(water_amount, 0.0, 1.0))
	_dust_amount = maxf(_dust_amount, clampf(dust_amount, 0.0, 1.0))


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


func set_loading_suspended(suspended: bool) -> void:
	if _loading_suspended == suspended:
		return
	_loading_suspended = suspended
	if suspended:
		if _optics_layer != null and is_instance_valid(_optics_layer):
			_saved_optics_vis = _optics_layer.visible
			_optics_layer.visible = false
		set_process(false)
	else:
		if _optics_layer != null and is_instance_valid(_optics_layer):
			_optics_layer.visible = _saved_optics_vis
		_sync_fisheye_process()


func _process(delta: float) -> void:
	if _loading_suspended:
		return
	if _fisheye_active:
		var fisheye_mode: int = int(Graphics.graphics_settings.get("fisheye_mode", 0))
		if fisheye_mode == Graphics.FisheyeMode.OFF or not _fisheye_ready():
			_fisheye_active = false
		else:
			for camera in cameras:
				(camera as Camera3D).global_transform = global_transform
			if fisheye_mode == Graphics.FisheyeMode.FULL:
				(cameras[1] as Camera3D).rotate_object_local(Vector3.UP, PI / 2)
				(cameras[2] as Camera3D).rotate_object_local(Vector3.UP, -PI / 2)
				(cameras[3] as Camera3D).rotate_object_local(Vector3.RIGHT, -PI / 2)
				(cameras[4] as Camera3D).rotate_object_local(Vector3.RIGHT, PI / 2)
	_update_gopro_optics(delta)
	_update_downwash_globals(delta)
	if not _fisheye_active and _optics_mat == null:
		set_process(false)


func set_downwash_override(active: bool, throttle_val: float = 0.0) -> void:
	_downwash_override_active = active
	_downwash_override_throttle = clampf(throttle_val, 0.0, 1.0)
	if active:
		_downwash_throttle = _downwash_override_throttle
		var p := get_parent() as Node3D
		if p != null and p.is_inside_tree():
			RenderingServer.global_shader_parameter_set(&"drone_world_pos", p.global_position)
			RenderingServer.global_shader_parameter_set(&"drone_throttle", _downwash_throttle)
			_downwash_active = true


func _update_downwash_globals(delta: float) -> void:
	# Only the player's drone (the parent of this camera) drives grass downwash.
	var p := get_parent() as Node3D
	if p == null or not p.is_inside_tree():
		return
	var thr := 0.0
	if _downwash_override_active:
		thr = _downwash_override_throttle
	else:
		var fc_var: Variant = p.get("flight_controller")
		if fc_var is Object and fc_var != null:
			var fc_obj := fc_var as Object
			var armed_var: Variant = fc_obj.get("state_armed")
			var is_armed := bool(armed_var) if armed_var != null else false
			if is_armed:
				var inp_var: Variant = fc_obj.get("input")
				if inp_var is Array:
					var inp_arr := inp_var as Array
					if not inp_arr.is_empty():
						thr = clampf(float(inp_arr[0]), 0.0, 1.0)
				elif inp_var is PackedFloat32Array:
					var inp_p := inp_var as PackedFloat32Array
					if not inp_p.is_empty():
						thr = clampf(inp_p[0], 0.0, 1.0)
				thr = maxf(thr, 0.14)
	_downwash_throttle = lerpf(_downwash_throttle, thr, 1.0 - exp(-maxf(delta, 0.001) * 6.0))
	RenderingServer.global_shader_parameter_set(&"drone_world_pos", p.global_position)
	RenderingServer.global_shader_parameter_set(&"drone_throttle", _downwash_throttle)
	_downwash_active = true


func _setup_gopro_optics() -> void:
	if DisplayServer.get_name() == "headless" or GOPRO_OPTICS_SHADER == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "GoProOpticsLayer"
	layer.layer = 7
	add_child(layer)

	var bbc := BackBufferCopy.new()
	bbc.name = "GoProOpticsBBC"
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(bbc)

	var smat := ShaderMaterial.new()
	smat.shader = GOPRO_OPTICS_SHADER
	smat.set_shader_parameter("sun_flare_intensity", 0.0)
	smat.set_shader_parameter("water_droplets", 0.0)
	smat.set_shader_parameter("dust_amount", 0.0)
	smat.set_shader_parameter("vignette_base", 0.12)
	smat.set_shader_parameter("vignette_dive", 0.0)

	var rect := ColorRect.new()
	rect.name = "GoProOpticsRect"
	rect.material = smat
	rect.color = Color(1.0, 1.0, 1.0, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.focus_mode = Control.FOCUS_NONE
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_optics_layer = layer
	_optics_rect = rect
	_optics_mat = smat
	_sun_ray_query = PhysicsRayQueryParameters3D.new()
	_sun_ray_query.collision_mask = 1
	_sun_ray_query.collide_with_areas = false
	_env_ray_query = PhysicsRayQueryParameters3D.new()
	_env_ray_query.collision_mask = 1
	_env_ray_query.collide_with_areas = false
	set_process(true)


func _resolve_scene_sun(scene: Node) -> DirectionalLight3D:
	if _sun_ref != null:
		var cached: Object = _sun_ref.get_ref()
		if cached is DirectionalLight3D and is_instance_valid(cached) and (cached as Node).is_inside_tree():
			return cached as DirectionalLight3D
	if scene == null:
		return null
	var sun := scene.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = scene.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		_sun_ref = weakref(sun)
	return sun


func _sync_ray_excludes() -> void:
	var p := get_parent()
	if p is CollisionObject3D:
		var rid: RID = (p as CollisionObject3D).get_rid()
		if rid != _cached_exclude_rid:
			_cached_exclude_rid = rid
			var excludes: Array[RID] = [rid]
			if _sun_ray_query != null:
				_sun_ray_query.exclude = excludes
			if _env_ray_query != null:
				_env_ray_query.exclude = excludes


func _update_gopro_optics(delta: float) -> void:
	if _optics_layer == null or _optics_mat == null or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null or vp.get_camera_3d() != self:
		_optics_layer.visible = false
		return
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree != null else null
	if scene != null:
		var vision_val: Variant = scene.get("_vision_mode")
		if vision_val != null and int(vision_val) != 0:
			_optics_layer.visible = false
			return
	var eco := QualityManagerScript.is_eco_mode()
	var allow_optics := (not eco) and bool(QualityManagerScript.get_value("fpv_optics", true))
	if not allow_optics:
		_optics_layer.visible = false
		return

	var dt := maxf(delta, 0.001)
	var vp_size := vp.get_visible_rect().size
	if vp_size.x > 1.0 and vp_size.y > 1.0:
		_optics_mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)

	_sync_ray_excludes()
	var w3d := get_world_3d()
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state if w3d != null else null
	var cam_basis := global_transform.basis
	var cam_fwd := -cam_basis.z.normalized()
	var cam_right := cam_basis.x.normalized()
	var cam_up := cam_basis.y.normalized()

	# 1. Dynamic Sun Lens Flare & Anamorphic Glare occluded by geometry raycast.
	var sun := _resolve_scene_sun(scene)
	var target_flare := 0.0
	var sun_uv := Vector2(0.5, 0.25)
	if sun != null and sun.is_visible_in_tree() and sun.light_energy > 0.25:
		var to_sun := sun.global_transform.basis.z.normalized()
		var sun_dot := cam_fwd.dot(to_sun)
		if to_sun.y > -0.04 and sun_dot > 0.06:
			var sun_world := global_position + to_sun * 100.0
			if not is_position_behind(sun_world):
				var sun_px := unproject_position(sun_world)
				if vp_size.x > 1.0 and vp_size.y > 1.0:
					sun_uv = sun_px / vp_size
				var edge_dist := maxf(absf(sun_uv.x - 0.5), absf(sun_uv.y - 0.5)) * 2.0
				var edge_fade := 1.0 - smoothstep(0.85, 1.35, edge_dist)
				if edge_fade > 0.002 and space_state != null and _sun_ray_query != null:
					_sun_ray_timer -= dt
					if _sun_ray_timer <= 0.0:
						_sun_ray_timer = 0.033
						_sun_ray_phase = (_sun_ray_phase + 1) % 3
						var ray_dir := to_sun
						if _sun_ray_phase == 1:
							ray_dir = (to_sun + cam_right * 0.012).normalized()
						elif _sun_ray_phase == 2:
							ray_dir = (to_sun + cam_up * 0.012).normalized()
						_sun_ray_query.from = global_position + cam_fwd * 0.05
						_sun_ray_query.to = global_position + ray_dir * 450.0
						_sun_ray_occluded = space_state.intersect_ray_into(_sun_ray_query, _ray_result)
				var align := smoothstep(0.16, 0.96, sun_dot)
				var vis_target := 0.0 if _sun_ray_occluded else 1.0
				_sun_visibility = lerpf(_sun_visibility, vis_target, 1.0 - exp(-dt * 18.0))
				target_flare = clampf(align * edge_fade * _sun_visibility
						* clampf(sun.light_energy / 1.85, 0.45, 1.25), 0.0, 1.15)
				var lc := sun.light_color
				_optics_mat.set_shader_parameter("sun_tint", Vector3(lc.r, lc.g, lc.b))
	else:
		_sun_visibility = lerpf(_sun_visibility, 0.0, 1.0 - exp(-dt * 12.0))

	_sun_flare_intensity = lerpf(_sun_flare_intensity, target_flare, 1.0 - exp(-dt * 14.0))
	_optics_mat.set_shader_parameter("sun_uv", sun_uv)
	_optics_mat.set_shader_parameter("sun_flare_intensity", _sun_flare_intensity)

	# 2. Dynamic dive speed vignette + outer-8% chromatic aberration.
	var vel := Vector3.ZERO
	var p := get_parent()
	if p is RigidBody3D:
		vel = (p as RigidBody3D).linear_velocity
	var speed := vel.length()
	var dive_down := maxf(-vel.y, 0.0)
	var forward_dive := maxf(vel.dot(cam_fwd), 0.0) * maxf(-cam_fwd.y, 0.0)
	var dive_metric := maxf(dive_down, forward_dive) + maxf(speed - 28.0, 0.0) * 0.32
	var target_dive_vig := smoothstep(6.0, 34.0, dive_metric) * 0.28
	var vig_rate := 8.0 if target_dive_vig > _dive_vignette else 4.0
	_dive_vignette = lerpf(_dive_vignette, target_dive_vig, 1.0 - exp(-dt * vig_rate))
	_optics_mat.set_shader_parameter("vignette_dive", _dive_vignette)

	var ca := 0.0 if eco else (0.0052 + _dive_vignette * 0.0065 + _trauma * 0.003)
	_optics_mat.set_shader_parameter("ca_strength", ca)

	# 3. Brief water droplets (low over water / rain) & dust (explosion smoke / low ground).
	_water_droplets = maxf(_water_droplets - dt * (0.48 + speed * 0.018), 0.0)
	_dust_amount = maxf(_dust_amount - dt * (0.52 + speed * 0.020), 0.0)

	var weather_id := 0
	if scene != null:
		var w_val: Variant = scene.get("_weather")
		if w_val != null:
			weather_id = int(w_val)

	if weather_id == 1 or weather_id == 2:
		var rain_overlay := scene.get_node_or_null("RainLensOverlay") as CanvasLayer
		var rl_active := rain_overlay != null and rain_overlay.visible
		var rain_floor := 0.12 if rl_active else (0.64 if weather_id == 2 else 0.44)
		_water_droplets = maxf(_water_droplets, rain_floor)
	elif weather_id == 4:
		_dust_amount = maxf(_dust_amount, 0.26)

	var water_y := -1000.0
	if scene != null and scene.has_method("_map_water_level"):
		water_y = float(scene.call("_map_water_level"))

	_env_ray_timer -= dt
	if _env_ray_timer <= 0.0 and space_state != null and _env_ray_query != null:
		_env_ray_timer = 0.065
		var h_water := global_position.y - water_y
		if water_y > -500.0 and h_water >= -0.2 and h_water <= 4.0 and speed > 2.0:
			_env_ray_query.from = global_position
			_env_ray_query.to = Vector3(global_position.x, water_y + 0.10, global_position.z)
			if not space_state.intersect_ray_into(_env_ray_query, _ray_result):
				var prox := 1.0 - smoothstep(0.6, 4.0, h_water)
				_water_droplets = maxf(_water_droplets, clampf(0.38 + prox * 0.44, 0.0, 0.82))
		elif speed > 10.0:
			_env_ray_query.from = global_position
			_env_ray_query.to = global_position + Vector3(0.0, -2.0, 0.0)
			if space_state.intersect_ray_into(_env_ray_query, _ray_result):
				var hit_pos: Vector3 = _ray_result.position
				if global_position.y - hit_pos.y < 1.8:
					_dust_amount = maxf(_dust_amount, 0.24)

	var smoke_list: Array = ExplosionScript._active_smoke_list
	for smoke_node in smoke_list:
		if not (smoke_node is GPUParticles3D) or not is_instance_valid(smoke_node):
			continue
		var sp := smoke_node as GPUParticles3D
		if not sp.is_inside_tree() or not sp.emitting:
			continue
		var s_pos := sp.global_position
		var dx := global_position.x - s_pos.x
		var dz := global_position.z - s_pos.z
		var horiz_d2 := dx * dx + dz * dz
		var dy := global_position.y - s_pos.y
		if horiz_d2 < 144.0 and dy > -2.5 and dy < 32.0:
			var horiz_d := sqrt(horiz_d2)
			var smoke_prox := (1.0 - horiz_d / 12.0) * (1.0 - clampf(absf(dy - 8.0) / 24.0, 0.0, 1.0))
			_dust_amount = maxf(_dust_amount, clampf(0.36 + smoke_prox * 0.52, 0.0, 0.86))

	var target_drift := clampf(-vel.dot(cam_right) * 0.014, -0.22, 0.22)
	_droplet_drift_x = lerpf(_droplet_drift_x, target_drift, 1.0 - exp(-dt * 4.0))
	_droplet_slide += dt * clampf(0.16 + maxf(vel.dot(cam_fwd), 0.0) * 0.014, 0.14, 0.55)

	_optics_mat.set_shader_parameter("water_droplets", _water_droplets)
	_optics_mat.set_shader_parameter("dust_amount", _dust_amount)
	_optics_mat.set_shader_parameter("droplet_drift_x", _droplet_drift_x)
	_optics_mat.set_shader_parameter("droplet_slide", _droplet_slide)
	# Skip full-screen BackBufferCopy when all dynamic optical effects are dormant
	# on mobile/low tiers so pure clear-sky flight pays zero post-copy overhead.
	var any_dynamic := _sun_flare_intensity > 0.004 or _water_droplets > 0.004 \
			or _dust_amount > 0.004 or _dive_vignette > 0.006 or _trauma > 0.01
	var always_on_optics := (not QualityManagerScript.is_mobile_renderer()) \
			and QualityManagerScript.pc_profile() in ["high", "ultra"]
	_optics_layer.visible = always_on_optics or any_dynamic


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
	if _downwash_active:
		_downwash_active = false
		RenderingServer.global_shader_parameter_set(&"drone_world_pos", Vector3(0.0, -10000.0, 0.0))
		RenderingServer.global_shader_parameter_set(&"drone_throttle", 0.0)
	if Graphics.fisheye_mode_changed.is_connected(_on_fisheye_mode_changed):
		Graphics.fisheye_mode_changed.disconnect(_on_fisheye_mode_changed)
	if Graphics.fisheye_resolution_changed.is_connected(_on_fisheye_resolution_changed):
		Graphics.fisheye_resolution_changed.disconnect(_on_fisheye_resolution_changed)
	if Graphics.fisheye_msaa_changed.is_connected(_on_fisheye_msaa_changed):
		Graphics.fisheye_msaa_changed.disconnect(_on_fisheye_msaa_changed)
	viewports.clear()
	cameras.clear()
