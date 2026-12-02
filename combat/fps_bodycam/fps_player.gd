class_name FpsPlayer
extends CharacterBody3D

signal health_changed(hp: float, max_hp: float)
signal weapon_changed(slot: int)
signal ammo_changed(mag: int, reserve: int, heat: float)
signal hit_confirmed(killed: bool)
signal lock_updated(target: Node3D, progress: float)
signal friendly_fire_warning()
signal player_died()

const FpsWeaponRigScript = preload("res://combat/fps_bodycam/fps_weapon_rig.gd")
const HomingMissileScript = preload("res://combat/fps_bodycam/homing_missile.gd")
const TracerScript = preload("res://combat/tracer.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")

const MOVE_SPEED: float = 6.0
const SPRINT_SPEED: float = 8.8
const JUMP_SPEED: float = 6.2
const GRAVITY: float = 18.0
const PITCH_MIN: float = -65.0
const PITCH_MAX: float = 82.0
const MOUSE_SENS: float = 0.0022
const TOUCH_SENS: float = 0.0032
const PAD_LOOK_SPEED: float = 2.6
const DAMAGE_GROUPS: Array[String] = [
	"infantry_enemy", "ground_enemy", "combat_target", "vehicle",
	"enemy_fpv_drone", "shahed", "recon_uav", "heli"
]
const LOCK_GROUPS: Array[String] = [
	"enemy_fpv_drone", "shahed", "recon_uav", "heli",
	"ground_enemy", "combat_target", "vehicle"
]
const LOCK_RANGE: float = 480.0
const LOCK_CONE_DEG: float = 14.0
const LOCK_TIME: float = 1.05

const SHOTGUN_MAG: int = 8
const SHOTGUN_RELOAD: float = 1.5
const SHOTGUN_COOLDOWN: float = 0.62
const RIFLE_MAG: int = 30
const RIFLE_RELOAD: float = 1.4
const RIFLE_COOLDOWN: float = 0.095
const MANPADS_TOTAL: int = 3
const MANPADS_RELOAD: float = 2.2
const MANPADS_COOLDOWN: float = 1.3
const TURRET_BELT: int = 240
const TURRET_COOLDOWN: float = 0.08
const TURRET_HEAT_PER_SHOT: float = 0.032
const TURRET_COOL_RATE: float = 0.24
const TURRET_RESUME_HEAT: float = 0.55

var move_input: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO
var firing: bool = false
var ads_active: bool = false
var ads_blend: float = 0.0
var lean_input: float = 0.0
var lean_amount: float = 0.0
var health: float = 100.0
var max_health: float = 100.0
var alive: bool = true
var current_slot: int = 0
var lock_target: Node3D = null
var lock_progress: float = 0.0

var head: Node3D = null
var camera: Camera3D = null
var weapon_rig: Node3D = null

var _mag: Array[int] = [SHOTGUN_MAG, RIFLE_MAG, 1, TURRET_BELT]
var _reserve: Array[int] = [32, 120, MANPADS_TOTAL - 1, 0]
var _heat: float = 0.0
var _overheated: bool = false
var _cooldown: float = 0.0
var _reload_left: float = 0.0
var _reload_total: float = 0.0
var _twin_side: int = 0
var _mouse_fire: bool = false
var _mouse_ads: bool = false
var _ads_input_prev: bool = false
var _key_fire: bool = false
var _pending_look: Vector2 = Vector2.ZERO
var _pitch: float = 0.0
var _last_head_x: float = 0.0
var _last_lock_emit_target: Node3D = null
var _last_lock_emit_progress: float = -1.0
var _jump_queued: bool = false
var _ground_fn: Callable = Callable()
var _head_base_pos: Vector3 = Vector3(0.0, 1.56, 0.0)
var active_vehicle: Node = null
var in_vehicle: bool = false
var _spawn_safe_pos: Vector3 = Vector3.ZERO


func set_ground_sampler(fn: Callable, safe_pos: Vector3) -> void:
	_ground_fn = fn
	_spawn_safe_pos = safe_pos


func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.7
	_build_hierarchy()
	if head != null:
		_head_base_pos = head.position
	_pitch = head.rotation.x
	weapon_changed.emit(current_slot)
	_emit_ammo()
	health_changed.emit(health, max_health)
	if DisplayServer.get_name() != "headless" and not _is_touch_device():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _is_touch_device() -> bool:
	return DisplayServer.is_touchscreen_available()


func _build_hierarchy() -> void:
	if get_node_or_null("CollisionShape3D") == null:
		var col := CollisionShape3D.new()
		col.name = "CollisionShape3D"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.42
		cap.height = 1.75
		col.shape = cap
		col.position = Vector3(0.0, 0.875, 0.0)
		add_child(col)
	head = get_node_or_null("Head") as Node3D
	if head == null:
		head = Node3D.new()
		head.name = "Head"
		head.position = Vector3(0.0, 1.56, 0.0)
		add_child(head)
	camera = head.get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.fov = 78.0
		camera.near = 0.06
		camera.far = 2200.0
		head.add_child(camera)
	camera.current = true
	weapon_rig = camera.get_node_or_null("FpsWeaponRig") as Node3D
	if weapon_rig == null:
		weapon_rig = FpsWeaponRigScript.new()
		weapon_rig.name = "FpsWeaponRig"
		camera.add_child(weapon_rig)
	weapon_rig.call("select_slot", current_slot)


func add_touch_look(delta_px: Vector2) -> void:
	if in_vehicle and active_vehicle != null and is_instance_valid(active_vehicle):
		active_vehicle.call("add_aim_delta", delta_px)
	else:
		_pending_look += delta_px * TOUCH_SENS / MOUSE_SENS


func request_jump() -> void:
	if not in_vehicle:
		_jump_queued = true


## -1 = lean left, +1 = lean right, 0 = upright.  The touch HUD holds this
## while a lean button is pressed; keyboard Z/C is polled in _physics_process.
func set_lean(direction: float) -> void:
	lean_input = clampf(direction, -1.0, 1.0)


func clear_lean() -> void:
	lean_input = 0.0


## Full field resupply: every magazine and reserve is restored, barrel heat and
## the reload timer are cleared.  The HUD calls this from the ammo panel.
func refill_ammo() -> bool:
	if not alive:
		return false
	_mag = [SHOTGUN_MAG, RIFLE_MAG, 1, TURRET_BELT]
	_reserve = [SHOTGUN_MAG * 4, RIFLE_MAG * 4, MANPADS_TOTAL - 1, 0]
	_heat = 0.0
	_overheated = false
	_reload_left = 0.0
	_reload_total = 0.0
	if weapon_rig != null:
		weapon_rig.call("set_reload_progress", 0.0)
	CombatSfxScript.play_reload(self, global_position)
	_emit_ammo()
	return true


func nearby_vehicle() -> Node3D:
	var best: Node3D = null
	var best_d := 7.2
	for v in get_tree().get_nodes_in_group("friendly_vehicle"):
		var n3 := v as Node3D
		if n3 == null or not is_instance_valid(n3) or n3.get("is_destroyed") == true:
			continue
		var d := n3.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = n3
	return best


func enter_vehicle(veh: Node) -> bool:
	if veh == null or not is_instance_valid(veh) or in_vehicle:
		return false
	if not bool(veh.call("enter_driver", self)):
		return false
	active_vehicle = veh
	in_vehicle = true
	collision_layer = 0
	if weapon_rig != null:
		weapon_rig.visible = false
	return true


func exit_vehicle() -> void:
	if not in_vehicle:
		return
	var out_pos := global_position + Vector3(3.0, 0.3, 0.0)
	if active_vehicle != null and is_instance_valid(active_vehicle):
		out_pos = active_vehicle.call("exit_driver")
	active_vehicle = null
	in_vehicle = false
	collision_layer = 2
	global_position = out_pos
	velocity = Vector3.ZERO
	if camera != null:
		camera.current = true
	if weapon_rig != null:
		weapon_rig.visible = true


func toggle_vehicle() -> void:
	if in_vehicle:
		exit_vehicle()
	else:
		var nv := nearby_vehicle()
		if nv != null:
			enter_vehicle(nv)


func get_active_camera() -> Camera3D:
	if in_vehicle and active_vehicle != null and is_instance_valid(active_vehicle):
		var gcam := active_vehicle.get("gunner_cam") as Camera3D
		if gcam != null:
			return gcam
	return camera


func select_weapon(slot: int) -> void:
	slot = clampi(slot, 0, 3)
	if slot == current_slot:
		return
	current_slot = slot
	_reload_left = 0.0
	_cooldown = maxf(_cooldown, 0.2)
	if weapon_rig != null:
		weapon_rig.call("select_slot", slot)
		weapon_rig.call("set_reload_progress", 0.0)
	if slot != 2:
		_clear_lock()
	weapon_changed.emit(slot)
	_emit_ammo()


func request_reload() -> void:
	if not alive or _reload_left > 0.0 or current_slot == 3:
		return
	if _mag[current_slot] >= _mag_size(current_slot) or _reserve[current_slot] <= 0:
		return
	_reload_total = _reload_time(current_slot)
	_reload_left = _reload_total
	CombatSfxScript.play_reload(self, global_position)


func reset_player(spawn_pos: Vector3) -> void:
	global_position = spawn_pos
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	_pitch = 0.0
	lean_input = 0.0
	lean_amount = 0.0
	ads_active = false
	ads_blend = 0.0
	if head != null:
		head.rotation = Vector3.ZERO
		head.position = _head_base_pos
	health = max_health
	alive = true
	_mag = [SHOTGUN_MAG, RIFLE_MAG, 1, TURRET_BELT]
	_reserve = [32, 120, MANPADS_TOTAL - 1, 0]
	_heat = 0.0
	_overheated = false
	_cooldown = 0.0
	_reload_left = 0.0
	_clear_lock()
	health_changed.emit(health, max_health)
	_emit_ammo()


func force_lock_for_test(tgt: Node3D) -> void:
	lock_target = tgt
	lock_progress = 1.0
	lock_updated.emit(lock_target, lock_progress)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO) -> void:
	if not alive:
		return
	if in_vehicle and active_vehicle != null and is_instance_valid(active_vehicle):
		active_vehicle.call("take_damage", amount, hit_pos)
		return
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		alive = false
		firing = false
		_clear_lock()
		player_died.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel := (event as InputEventMouseMotion).relative
		if in_vehicle and active_vehicle != null and is_instance_valid(active_vehicle):
			active_vehicle.call("add_aim_delta", rel)
		else:
			_pending_look += rel
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_fire = mb.pressed
			if mb.pressed and not _is_touch_device() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_ads = mb.pressed
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			match k.physical_keycode:
				KEY_1: select_weapon(0)
				KEY_2: select_weapon(1)
				KEY_3: select_weapon(2)
				KEY_4: select_weapon(3)
				KEY_R: request_reload()
				KEY_F: refill_ammo()
				KEY_E: toggle_vehicle()
				KEY_SPACE: _jump_queued = true
				KEY_ESCAPE:
					if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
						Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if head == null or camera == null:
		return
	if not alive:
		if in_vehicle:
			exit_vehicle()
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return

	if in_vehicle:
		if active_vehicle == null or not is_instance_valid(active_vehicle) or active_vehicle.get("is_destroyed") == true:
			exit_vehicle()
		else:
			active_vehicle.set("move_input", Vector2(move_input.x, -move_input.y))
			active_vehicle.set("firing", firing or _mouse_fire)
			global_position = (active_vehicle as Node3D).global_position + Vector3(0.0, 0.5, 0.0)
			if head != null:
				head.position = _head_base_pos
				head.rotation.z = 0.0
			return

	var move_vec: Vector2 = _gather_move()
	var look: Vector2 = _gather_look(delta)

	if not is_equal_approx(head.rotation.x, _last_head_x):
		_pitch = head.rotation.x
	rotate_y(-look.x * MOUSE_SENS)
	_pitch = clampf(_pitch - look.y * MOUSE_SENS, deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	head.rotation.x = _pitch
	_last_head_x = _pitch

	var sprinting: bool = (Input.is_physical_key_pressed(KEY_SHIFT) or move_vec.length() > 0.88) and not ads_active
	var base_spd: float = SPRINT_SPEED if sprinting else MOVE_SPEED
	var speed: float = base_spd * (0.6 if ads_active else 1.0)
	var dir: Vector3 = (global_transform.basis * Vector3(move_vec.x, 0.0, move_vec.y))
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		if _jump_queued:
			velocity.y = JUMP_SPEED
			_jump_queued = false
		else:
			velocity.y = maxf(velocity.y, -0.1)
	else:
		_jump_queued = false
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if _ground_fn.is_valid():
		var min_y: float = float(_ground_fn.call(global_position.x, global_position.z))
		# When the character controller slips through a thin/streamed mesh the
		# analytic terrain height can be above the body; probe the real collision
		# surface too and use the higher of the two.  This keeps the soldier on
		# the map even on sloped/edge geometry where `is_on_floor()` drops out.
		if not is_on_floor():
			var probe := _ground_probe_y()
			if probe != INF:
				min_y = maxf(min_y, probe)
		if global_position.y < min_y - 0.25:
			global_position.y = min_y + 0.05
			velocity.y = maxf(velocity.y, 0.0)
		var floor_limit := _spawn_safe_pos.y - 22.0 if _spawn_safe_pos != Vector3.ZERO else -20.0
		if global_position.y < floor_limit:
			global_position = _spawn_safe_pos if _spawn_safe_pos != Vector3.ZERO else Vector3(0.0, 3.0, 0.0)
			velocity = Vector3.ZERO
	elif global_position.y < -30.0 and _spawn_safe_pos != Vector3.ZERO:
		global_position = _spawn_safe_pos
		velocity = Vector3.ZERO

	# Tactical lean: shift the head and roll it, leaving the body/capsule in
	# place.  The camera is a child of Head, so this is real lean rather than a
	# post-process bodycam trick.
	var lean_target := lean_input
	if Input.is_physical_key_pressed(KEY_Z):
		lean_target = -1.0
	elif Input.is_physical_key_pressed(KEY_C):
		lean_target = 1.0
	lean_amount = move_toward(lean_amount, clampf(lean_target, -1.0, 1.0),
			delta * 4.2)
	if head != null:
		head.position = _head_base_pos + Vector3(lean_amount * 0.34,
				-absf(lean_amount) * 0.075, 0.0)
		head.rotation.z = -lean_amount * deg_to_rad(10.0)

	var ads_input: bool = _mouse_ads or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)
	if ads_input:
		ads_active = true
	elif _ads_input_prev:
		ads_active = false
	_ads_input_prev = ads_input
	ads_blend = move_toward(ads_blend, 1.0 if ads_active else 0.0, delta * 6.5)
	var wants_fire: bool = firing or _mouse_fire or _key_fire \
			or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.5

	_cooldown = maxf(_cooldown - delta, 0.0)
	_update_reload(delta)
	_update_heat(delta)
	_update_lock(delta)

	if wants_fire and _cooldown <= 0.0 and _reload_left <= 0.0:
		_try_fire()

	if weapon_rig != null:
		var planar_speed: float = Vector2(velocity.x, velocity.z).length()
		weapon_rig.call("update_rig", delta, look, planar_speed if is_on_floor() else 0.0, ads_active, camera)


## Downward collision probe used when `is_on_floor()` is false.  Returns INF
## when there is no walkable surface under the soldier.
func _ground_probe_y() -> float:
	var w3d := get_world_3d()
	if w3d == null:
		return INF
	var space := w3d.direct_space_state
	if space == null:
		return INF
	var from := global_position + Vector3(0.0, 1.25, 0.0)
	var to := global_position + Vector3(0.0, -4.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return INF
	return (hit["position"] as Vector3).y


func _gather_move() -> Vector2:
	var v: Vector2 = move_input
	var kx: float = 0.0
	var ky: float = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		kx -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		kx += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		ky -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		ky += 1.0
	v += Vector2(kx, ky)
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if pad.length() > 0.2:
		v += pad
	return v.limit_length(1.0)


func _gather_look(delta: float) -> Vector2:
	var l: Vector2 = look_delta + _pending_look
	look_delta = Vector2.ZERO
	_pending_look = Vector2.ZERO
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad.length() > 0.2:
		l += pad * PAD_LOOK_SPEED * delta / MOUSE_SENS
	return l


func _mag_size(slot: int) -> int:
	match slot:
		0: return SHOTGUN_MAG
		1: return RIFLE_MAG
		2: return 1
	return TURRET_BELT


func _reload_time(slot: int) -> float:
	match slot:
		0: return SHOTGUN_RELOAD
		1: return RIFLE_RELOAD
	return MANPADS_RELOAD


func _emit_ammo() -> void:
	ammo_changed.emit(_mag[current_slot], _reserve[current_slot], _heat)


func _update_reload(delta: float) -> void:
	if _reload_left <= 0.0:
		return
	_reload_left -= delta
	if weapon_rig != null:
		weapon_rig.call("set_reload_progress", 1.0 - clampf(_reload_left / maxf(_reload_total, 0.001), 0.0, 1.0))
	if _reload_left <= 0.0:
		_reload_left = 0.0
		_cooldown = maxf(_cooldown, 0.25)
		var need: int = _mag_size(current_slot) - _mag[current_slot]
		var take: int = mini(need, _reserve[current_slot])
		_mag[current_slot] += take
		_reserve[current_slot] -= take
		if weapon_rig != null:
			weapon_rig.call("set_reload_progress", 0.0)
		_emit_ammo()


func _update_heat(delta: float) -> void:
	if _heat <= 0.0:
		return
	var was: float = _heat
	_heat = maxf(_heat - TURRET_COOL_RATE * delta, 0.0)
	if _overheated and _heat < TURRET_RESUME_HEAT:
		_overheated = false
	if current_slot == 3 and not is_equal_approx(was, _heat):
		_emit_ammo()


func _try_fire() -> void:
	match current_slot:
		0: _fire_shotgun()
		1: _fire_rifle()
		2: _fire_manpads()
		3: _fire_turret()


func _aim_dir() -> Vector3:
	return -camera.global_transform.basis.z


func _muzzle() -> Vector3:
	if weapon_rig != null:
		return weapon_rig.call("get_muzzle_global", camera)
	return camera.global_position


func _scene_root() -> Node:
	var s: Node = get_tree().current_scene
	return s if s != null else get_parent()


func _spread(dir: Vector3, half_angle_rad: float) -> Vector3:
	var b: Basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var ang: float = randf() * TAU
	var r: float = sqrt(randf()) * tan(half_angle_rad)
	return (dir + b.x * cos(ang) * r + b.y * sin(ang) * r).normalized()


func _spawn_tracer(origin: Vector3, dir: Vector3, speed: float, dmg: float, color: Color, width: float) -> void:
	TracerScript.acquire(_scene_root(), origin, dir, speed, dmg, self, color, width, true)


func _fire_shotgun() -> void:
	if _mag[0] <= 0:
		request_reload()
		return
	_mag[0] -= 1
	_cooldown = SHOTGUN_COOLDOWN
	var dir: Vector3 = _aim_dir()
	var origin: Vector3 = _muzzle()
	var tracer_origin: Vector3 = origin + dir * 0.35
	for i in 10:
		_spawn_tracer(tracer_origin, _spread(dir, deg_to_rad(4.8)), 180.0, 22.0, Color(1.0, 0.8, 0.4), 0.85)
	if not _check_friendly_vehicle_hit(camera.global_position, dir, 55.0):
		_cone_hit(dir, 72.0, 6.0, 46.0, DAMAGE_GROUPS, 1.0, 9.5, 1.30)
	_pitch = clampf(_pitch + deg_to_rad(2.2), deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	head.rotation.x = _pitch
	_last_head_x = _pitch
	if weapon_rig != null:
		weapon_rig.call("add_recoil", 0.11, 0.06)
		weapon_rig.call("notify_fired", 0)
	CombatSfxScript.play_player_shotgun(self, -2.5)
	_emit_ammo()
	if _mag[0] <= 0 and _reserve[0] > 0:
		request_reload()


func _fire_rifle() -> void:
	if _mag[1] <= 0:
		request_reload()
		return
	_mag[1] -= 1
	_cooldown = RIFLE_COOLDOWN
	var dir: Vector3 = _spread(_aim_dir(), deg_to_rad(0.15 if ads_active else 0.45))
	var origin: Vector3 = _muzzle()
	_spawn_tracer(origin + dir * 0.35, dir, 190.0, 26.0, Color(1.0, 0.94, 0.55), 1.0)
	if not _check_friendly_vehicle_hit(camera.global_position, dir, 55.0):
		_segment_hit(camera.global_position, dir, 180.0, 28.0)
	_pitch = clampf(_pitch + deg_to_rad(0.45), deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	head.rotation.x = _pitch
	_last_head_x = _pitch
	if weapon_rig != null:
		weapon_rig.call("add_recoil", 0.036, 0.024)
		weapon_rig.call("notify_fired", 1)
	CombatSfxScript.play_player_rifle(self, -6.5)
	_emit_ammo()
	if _mag[1] <= 0 and _reserve[1] > 0:
		request_reload()


func _fire_manpads() -> void:
	var guided: bool = lock_progress >= 1.0 and is_instance_valid(lock_target)
	if _mag[2] <= 0:
		request_reload()
		return
	var missile: Node3D = HomingMissileScript.new()
	_scene_root().add_child(missile)
	var cam_fwd: Vector3 = -camera.global_transform.basis.z
	missile.call("launch", _muzzle(), cam_fwd, lock_target if guided else null, self)
	_mag[2] -= 1
	_cooldown = MANPADS_COOLDOWN
	_clear_lock()
	_pitch = clampf(_pitch + deg_to_rad(2.8), deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	head.rotation.x = _pitch
	_last_head_x = _pitch
	if weapon_rig != null:
		weapon_rig.call("add_recoil", 0.14, 0.07)
		weapon_rig.call("notify_fired", 2)
	CombatSfxScript.play_player_launcher(self, -2.0)
	_emit_ammo()
	if _mag[2] <= 0 and _reserve[2] > 0:
		request_reload()


func _fire_turret() -> void:
	if _overheated or _mag[3] <= 0:
		return
	_mag[3] -= 1
	_cooldown = TURRET_COOLDOWN
	_heat = minf(_heat + TURRET_HEAT_PER_SHOT, 1.0)
	if _heat >= 1.0:
		_overheated = true
	var dir: Vector3 = _aim_dir()
	var side: float = -0.18 if _twin_side == 0 else 0.18
	_twin_side = 1 - _twin_side
	var origin: Vector3 = _muzzle() + camera.global_transform.basis.x * side
	_spawn_tracer(origin + dir * 0.35, _spread(dir, deg_to_rad(0.25)), 215.0, 42.0, Color(1.0, 0.55, 0.25), 1.4)
	_cone_hit(dir, 240.0, 2.8, 42.0, DAMAGE_GROUPS, 0.65)
	_pitch = clampf(_pitch + deg_to_rad(0.32), deg_to_rad(PITCH_MIN), deg_to_rad(PITCH_MAX))
	head.rotation.x = _pitch
	_last_head_x = _pitch
	if weapon_rig != null:
		weapon_rig.call("add_recoil", 0.032, 0.016)
		weapon_rig.call("notify_fired", 3, _heat)
	CombatSfxScript.play_player_turret(self, -4.5)
	_emit_ammo()


func _target_aim_point(t: Node3D) -> Vector3:
	if t.is_in_group("infantry_enemy"):
		return t.global_position + Vector3(0.0, 1.0, 0.0)
	if t.is_in_group("ground_enemy") or (t.is_in_group("vehicle") and not t.is_in_group("air_target")):
		return t.global_position + Vector3(0.0, 1.25, 0.0)
	return t.global_position


func _apply_damage(t: Node, dmg: float, pos: Vector3) -> void:
	if t == null or not is_instance_valid(t) or t == self or not t.has_method("take_damage"):
		return
	var hp_before: Variant = t.get("health") if "health" in t else null
	t.call("take_damage", dmg, pos)
	var killed: bool = not is_instance_valid(t) or t.is_queued_for_deletion()
	if not killed and hp_before != null and "health" in t:
		killed = float(t.get("health")) <= 0.0 and float(hp_before) > 0.0
	hit_confirmed.emit(killed)
	CombatSfxScript.play_hitmarker(self, killed)


func _collect_targets(groups: Array) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			var n3 := n as Node3D
			if n3 == null or not is_instance_valid(n3) or n3.is_queued_for_deletion():
				continue
			if n3 == self or n3.is_in_group("player") or n3.is_in_group("friendly_vehicle"):
				continue
			if n3.get("dead") == true or n3.get("is_destroyed") == true:
				continue
			if not out.has(n3):
				out.append(n3)
	return out


## Damages the target closest to the aim axis inside a cone; `chance` lets
## long-range automatic fire stay probabilistic.
func _cone_hit(dir: Vector3, max_range: float, half_deg: float, dmg: float, groups: Array,
		chance: float = 1.0, air_half_deg: float = -1.0, air_dmg_mult: float = 1.0) -> void:
	if chance < 1.0 and randf() > chance:
		return
	var origin: Vector3 = camera.global_position
	var ground_cos_lim: float = cos(deg_to_rad(half_deg))
	var air_cos_lim: float = cos(deg_to_rad(air_half_deg if air_half_deg > 0.0 else half_deg))
	var best: Node3D = null
	var best_dot: float = minf(ground_cos_lim, air_cos_lim)
	var best_dmg: float = dmg
	var best_pt := Vector3.ZERO
	for t in _collect_targets(groups):
		var aim_pt := _target_aim_point(t)
		var to_t: Vector3 = aim_pt - origin
		var dist: float = to_t.length()
		if dist < 0.5 or dist > max_range:
			continue
		var is_air := t.is_in_group("air_target") or t.is_in_group("enemy_fpv_drone") \
				or t.is_in_group("enemy_kamikaze")
		var cos_lim: float = air_cos_lim if is_air else ground_cos_lim
		var d: float = dir.dot(to_t / dist)
		if d >= cos_lim and d >= best_dot and _has_line_of_sight(origin, t, aim_pt):
			best_dot = d
			best = t
			best_pt = aim_pt
			var falloff := clampf(1.0 - maxf(dist - 48.0, 0.0) / 24.0 * 0.35, 0.65, 1.0) if max_range <= 80.0 else 1.0
			best_dmg = dmg * (air_dmg_mult if is_air else 1.0) * falloff
	if best != null:
		_apply_damage(best, best_dmg, best_pt)


func _segment_hit(origin: Vector3, dir: Vector3, max_range: float, dmg: float) -> void:
	var best: Node3D = null
	var best_t: float = max_range
	var best_pt := Vector3.ZERO
	for t in _collect_targets(DAMAGE_GROUPS):
		var aim_pt := _target_aim_point(t)
		var to_t: Vector3 = aim_pt - origin
		var along: float = to_t.dot(dir)
		if along < 0.3 or along > best_t:
			continue
		var tol := 2.2 if (t.is_in_group("vehicle") and not t.is_in_group("air_target")) else 1.45
		if (to_t - dir * along).length() <= tol and _has_line_of_sight(origin, t, aim_pt):
			best = t
			best_t = along
			best_pt = aim_pt
	if best != null:
		_apply_damage(best, dmg, best_pt)


func _check_friendly_vehicle_hit(origin: Vector3, dir: Vector3, max_dist: float) -> bool:
	if in_vehicle or get_world_3d() == null:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_dist)
	q.collision_mask = 4
	q.collide_with_areas = false
	q.hit_back_faces = false
	q.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return false
	var col: Node = hit.get("collider") as Node
	if col == null or not col.is_in_group("friendly_vehicle"):
		return false
	friendly_fire_warning.emit()
	CombatSfxScript.play_hitmarker(self, false)
	return true


func _has_line_of_sight(from: Vector3, t: Node3D, aim_pt: Vector3 = Vector3.INF) -> bool:
	var dest := aim_pt if aim_pt.is_finite() else t.global_position
	var q := PhysicsRayQueryParameters3D.create(from, dest)
	q.collision_mask = 1
	var ex: Array[RID] = [get_rid()]
	var tree := get_tree()
	if tree != null:
		for fv in tree.get_nodes_in_group("friendly_vehicle"):
			if fv is CollisionObject3D and is_instance_valid(fv):
				ex.append((fv as CollisionObject3D).get_rid())
	q.exclude = ex
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return true
	var c: Node = hit.get("collider") as Node
	return c != null and (c == t or t.is_ancestor_of(c) or c.is_ancestor_of(t))


func _update_lock(delta: float) -> void:
	if current_slot != 2 or not alive:
		if lock_progress > 0.0 or lock_target != null:
			lock_progress = maxf(lock_progress - delta * 4.0, 0.0)
			if lock_progress <= 0.0:
				lock_target = null
			_emit_lock()
		return
	var cam_fwd: Vector3 = -camera.global_transform.basis.z
	var origin: Vector3 = camera.global_position
	var cos_lim: float = cos(deg_to_rad(LOCK_CONE_DEG))
	var best: Node3D = null
	var best_dot: float = cos_lim
	for t in _collect_targets(LOCK_GROUPS):
		var aim_pt := _target_aim_point(t)
		var to_t: Vector3 = aim_pt - origin
		var dist: float = to_t.length()
		if dist < 1.0 or dist > LOCK_RANGE:
			continue
		var d: float = cam_fwd.dot(to_t / dist)
		if d >= best_dot:
			best_dot = d
			best = t
	if best != null:
		if best != lock_target:
			# Keep an already-valid forced/held lock while it stays in the cone.
			lock_target = best
			lock_progress = 0.0
		lock_progress = minf(lock_progress + delta / LOCK_TIME, 1.0)
	else:
		lock_progress = maxf(lock_progress - delta * 3.0, 0.0)
		if lock_progress <= 0.0 or not is_instance_valid(lock_target):
			lock_target = null
	_emit_lock()


func _clear_lock() -> void:
	lock_target = null
	lock_progress = 0.0
	_emit_lock()


func _emit_lock() -> void:
	if lock_target == _last_lock_emit_target and is_equal_approx(lock_progress, _last_lock_emit_progress):
		return
	_last_lock_emit_target = lock_target
	_last_lock_emit_progress = lock_progress
	lock_updated.emit(lock_target, lock_progress)
