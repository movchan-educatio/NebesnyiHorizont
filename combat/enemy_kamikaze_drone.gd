class_name EnemyKamikazeDrone
extends StaticBody3D
## Великий ворожий FPV-дрон-камікадзе (KT-8 «Гриф» / KT-12 «Василіск»).
## Pure ramming interceptor: never carries or drops bombs. It lead-pursues the
## pilot's drone with predictive guidance, dives aggressively, detonates on
## genuine contact/proximity, and banks away into a fresh attack run when the
## pilot evades. Uses the existing Explosion/DestructionFx/Sfx helpers.

signal destroyed(points: int)

const MODEL_PATHS := [
	"res://Assets/enemy_drones/KT8_Grif.glb",
	"res://Assets/enemy_drones/KT12_Basilisk.glb",
]
const PRELOADED_MODELS := [
	preload("res://Assets/enemy_drones/KT8_Grif.glb"),
	preload("res://Assets/enemy_drones/KT12_Basilisk.glb"),
]
static var _led_mesh_cache: SphereMesh = null
static var _led_mats_cache: Array[StandardMaterial3D] = []

enum Phase { SPAWN, APPROACH, LOCK, DIVE, OVERSHOOT, FALLING, DEAD, REATTACK }

const PROXIMITY_FUSE := 1.75
const DIVE_SPEED_MIN := 18.0
const DIVE_SPEED_MAX := 22.5
const DIVE_BASE_SPEED := 19.5
const LEAD_TIME_MAX := 0.65
const TERMINAL_TURN_SPEED := 0.72
## Human-like reaction lag: tracked velocity/position are low-pass filtered so a
## sharp jink throws off the intercept instead of being followed instantly.
const REACTION_VEL_TAU := 0.75
const REACTION_POS_TAU := 0.55
const AIM_ERROR_MIN := 1.6
const AIM_ERROR_MAX := 4.2

@export var variant: int = 0
@export var max_health: float = 45.0
@export var points: int = 260
@export var move_speed: float = 16.5
@export var dive_speed: float = 19.5
@export var turn_speed: float = 1.10
@export var prop_spin_speed: float = 14.0
@export var detect_range: float = 175.0
@export var dive_range: float = 62.0
@export var impact_damage: float = 28.0
@export var cruise_height: float = 58.0
@export var hostile: bool = true
@export var dormant_pooled: bool = false

var is_primary_target: bool = true
var impacted_player: bool = false
var phase: int = Phase.SPAWN
var health: float = 1.0
var is_destroyed: bool:
	get:
		return phase == Phase.FALLING or phase == Phase.DEAD
var _target: Node3D = null
var _model: Node3D = null
var _props: Array[Node3D] = []
var _engine: AudioStreamPlayer3D = null
var _buzz: AudioStreamPlayer3D = null
var _phase_timer: float = 0.0
var _align_timer: float = 0.0
var _closest_dive_dist: float = INF
var _prev_dist: float = 1.0e20
var _reattack_side: float = 1.0
var _passes_left: int = 3
var _dive_speed_smooth := 0.0
var _target_velocity := Vector3.ZERO
var _last_target_position := Vector3.ZERO
var _lagged_target_pos := Vector3.ZERO
var _aim_error := Vector3.ZERO
var _aim_seed: float = 0.0
var _aim_clock: float = 0.0
var _move_velocity := Vector3.ZERO
var _has_target_sample: bool = false
var _fall_velocity := Vector3.ZERO
const FieldVisuals := preload("res://combat/field_visuals.gd")
const FieldEffect := preload("res://combat/field_effect.gd")
var _visuals: FieldVisuals
var _sweep: RayCast3D
var _light_smoke: Node3D
var _fall_timer: float = 0.0
var _warned: bool = false
var _dead_notified: bool = false
var _level_ref: Node = null
var _cached_floor_cell: Vector2i = Vector2i(2147483647, 2147483647)
var _cached_floor_y: float = 0.0
var _obs_ray_q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
var _obs_exclude: Array[RID] = []
var _avoid_ray_cd := 0.0
var _avoid_ray_period := 0.165
var _avoid_wing_side := 1.0
var _avoid_steer := Vector3.ZERO
var _avoid_floor_y := -1.0e9


func _ready() -> void:
	health = max_health
	_aim_seed = randf() * TAU
	# Per-drone cadence + phase: a swarm no longer casts every avoidance ray on
	# the same physics tick.  0.15-0.18 s keeps three rays per drone cheap.
	_avoid_ray_period = randf_range(0.15, 0.18)
	_avoid_ray_cd = randf_range(0.02, _avoid_ray_period)
	_avoid_wing_side = -1.0 if randf() < 0.5 else 1.0
	_obs_ray_q.collision_mask = 1
	_obs_ray_q.collide_with_areas = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	# Body contact also defines when the interceptor reaches the player.
	sphere.radius = 0.75
	shape.shape = sphere
	add_child(shape)
	_build_model()
	_build_audio()
	if dormant_pooled:
		visible = false
		collision_layer = 0
		collision_mask = 0
		set_physics_process(false)
		return
	add_to_group("combat_target")
	add_to_group("air_target")
	if is_primary_target:
		add_to_group("primary_combat_target")
	add_to_group("enemy_kamikaze")
	collision_layer = 1
	collision_mask = 0
	if OS.has_environment("DRONE_KAMIKAZE_DEBUG"):
		print("[KAMIKAZE] spawned variant=", variant, " hp=", health)


static func _ensure_led_resources() -> void:
	if _led_mesh_cache == null:
		var led_mesh := SphereMesh.new()
		led_mesh.radius = 0.012
		led_mesh.height = 0.024
		led_mesh.radial_segments = 8
		led_mesh.rings = 4
		_led_mesh_cache = led_mesh
	if _led_mats_cache.is_empty():
		var colors := [Color(1.0, 0.18, 0.12), Color(1.0, 0.62, 0.12)]
		for col in colors:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = col
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = 3.5
			_led_mats_cache.append(mat)


static func prewarm() -> void:
	_ensure_led_resources()
	CombatSfx.kamikaze_engine_stream(0)
	CombatSfx.kamikaze_engine_stream(1)
	CombatSfx.kamikaze_warning_stream()
	CombatSfx.kamikaze_fall_stream()


static func clear_caches() -> void:
	_led_mesh_cache = null
	_led_mats_cache.clear()


func _build_model() -> void:
	var idx := clampi(variant, 0, PRELOADED_MODELS.size() - 1)
	var packed: PackedScene = PRELOADED_MODELS[idx] as PackedScene
	if packed == null:
		var path: String = MODEL_PATHS[clampi(variant, 0, MODEL_PATHS.size() - 1)]
		if ResourceLoader.exists(path):
			packed = load(path) as PackedScene
	if packed == null:
		push_warning("[KAMIKAZE] model missing variant=%d" % variant)
		return
	_model = packed.instantiate() as Node3D
	if _model == null or not is_instance_valid(_model):
		return
	_model.name = "Model"
	_model.scale = Vector3.ONE * 3.2
	add_child(_model)
	DroneCatalog.apply_pack_colors(_model)
	var field := FieldVisuals.level_for(self)
	if field:
		_visuals = FieldVisuals.new()
		_visuals.attach(self, 2.5)
		FieldVisuals.finish_model(field, _model, Color.WHITE, 0.0)
	_setup_rotor_pivots(_model)
	_attach_nav_leds(_model)
	if OS.has_environment("DRONE_KAMIKAZE_DEBUG"):
		print("[KAMIKAZE] model variant=", idx, " props=", _props.size())


func _attach_nav_leds(model: Node3D) -> void:
	if model == null or not is_instance_valid(model):
		return
	_ensure_led_resources()
	# Fit the nav lights beneath the two outboard motor bells.
	var right := Vector3(0.145, 0.009, -0.145) if variant == 0 else Vector3(0.1429, 0.012, -0.0825)
	var offsets := [Vector3(-right.x, right.y, right.z), right]
	for i in range(2):
		var led := MeshInstance3D.new()
		led.name = "KamikazeNavLED_%d" % i
		led.mesh = _led_mesh_cache
		led.position = offsets[i]
		led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i < _led_mats_cache.size():
			led.material_override = _led_mats_cache[i]
		model.add_child(led)


func _safe_look_at(target_pos: Vector3) -> void:
	if not is_inside_tree() or not global_position.is_finite() or not target_pos.is_finite():
		return
	var dir := target_pos - global_position
	if dir.length_squared() < 0.000001:
		return
	dir = dir.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	if dir.cross(up).length_squared() <= 0.000001:
		return
	look_at(global_position + dir, up)


func deploy_from_pool(spawn_pos: Vector3, primary: bool = false, face_pos: Vector3 = Vector3.INF) -> void:
	if not is_inside_tree() or not spawn_pos.is_finite():
		return
	dormant_pooled = false
	remove_meta("kill_credited")
	health = max_health
	phase = Phase.SPAWN
	_exploded = false
	_dead_notified = false
	impacted_player = false
	_warned = false
	_has_target_sample = false
	_target = null
	_target_velocity = Vector3.ZERO
	_last_target_position = Vector3.ZERO
	_lagged_target_pos = Vector3.ZERO
	_aim_error = Vector3.ZERO
	_move_velocity = Vector3.ZERO
	_fall_velocity = Vector3.ZERO
	_fall_timer = 0.0
	_passes_left = 3
	_phase_timer = 0.0
	_align_timer = 0.0
	_closest_dive_dist = INF
	_prev_dist = 1.0e20
	_dive_speed_smooth = 0.0
	_cached_floor_cell = Vector2i(2147483647, 2147483647)
	_avoid_ray_cd = randf_range(0.02, _avoid_ray_period)
	_avoid_steer = Vector3.ZERO
	_avoid_floor_y = -1.0e9
	if _model != null and is_instance_valid(_model):
		_model.rotation = Vector3.ZERO
	if not is_in_group("combat_target"):
		add_to_group("combat_target")
	if not is_in_group("air_target"):
		add_to_group("air_target")
	if not is_in_group("enemy_kamikaze"):
		add_to_group("enemy_kamikaze")
	set_primary_target(primary)
	global_position = spawn_pos
	if face_pos.is_finite():
		_safe_look_at(face_pos)
	visible = true
	collision_layer = 1
	collision_mask = 0
	set_physics_process(true)
	activate()
	resume_audio()


func set_primary_target(primary: bool) -> void:
	is_primary_target = primary
	set_meta("is_primary_target", primary)
	if primary:
		if not is_in_group("primary_combat_target"):
			add_to_group("primary_combat_target")
	else:
		if is_in_group("primary_combat_target"):
			remove_from_group("primary_combat_target")


func activate() -> void:
	if phase == Phase.SPAWN:
		phase = Phase.APPROACH
		_phase_timer = 0.0
		_prev_dist = 1.0e20
		_has_target_sample = false
		_target_velocity = Vector3.ZERO


func _rotor_prefix(node_name: String) -> String:
	for token in ["_Blade_", "_Tip_", "_Stripe_", "_HubScrew_", "_RootFairing_"]:
		var idx := node_name.find(token)
		if idx > 0:
			return node_name.substr(0, idx + 1)
	for suffix in ["_HubUpper", "_HubLower", "_Nut"]:
		if node_name.ends_with(suffix):
			return node_name.substr(0, node_name.length() - suffix.length() + 1)
	return ""


func _setup_rotor_pivots(root: Node) -> void:
	_props.clear()
	if root == null or not is_instance_valid(root):
		return
	var groups := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or not is_instance_valid(cur):
			continue
		for ch in cur.get_children():
			stack.append(ch)
		if not (cur is Node3D):
			continue
		var n := String(cur.name)
		var prefix := _rotor_prefix(n)
		if prefix.is_empty():
			continue
		var p := cur.get_parent()
		if p == null or not is_instance_valid(p):
			continue
		var key := "%d:%s" % [p.get_instance_id(), prefix]
		if not groups.has(key):
			groups[key] = {"parent": p, "prefix": prefix, "parts": [], "hub": null}
		var g: Dictionary = groups[key]
		(g["parts"] as Array).append(cur)
		if n.ends_with("_HubUpper"):
			g["hub"] = cur
	var keys := groups.keys()
	keys.sort()
	for k in keys:
		var g: Dictionary = groups[k]
		var p: Node = g["parent"]
		var parts: Array = g["parts"]
		if p == null or not is_instance_valid(p) or parts.is_empty():
			continue
		var hub: Node3D = g["hub"] as Node3D
		var origin := hub.transform.origin if (hub != null and is_instance_valid(hub)) else (parts[0] as Node3D).transform.origin
		var pivot := Node3D.new()
		pivot.name = "KamikazePivot_%d" % _props.size()
		pivot.transform = Transform3D(Basis.IDENTITY, origin)
		p.add_child(pivot)
		for part in parts:
			var nd := part as Node3D
			if nd == null or not is_instance_valid(nd) or nd.get_parent() != p:
				continue
			var xf := nd.transform
			p.remove_child(nd)
			pivot.add_child(nd)
			nd.transform = Transform3D(xf.basis, xf.origin - origin)
		_props.append(pivot)


func _build_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_engine = CombatSfx.make_looping_player(
			CombatSfx.kamikaze_engine_stream(variant), -6.0, 24.0, 450.0)
	if _engine != null:
		_engine.name = "KamikazeEngine"
		_engine.bus = &"Combat"
		add_child(_engine)
		if not dormant_pooled:
			_engine.play()
	# Dedicated close-approach buzz layer. It is silent until the drone closes,
	# then pitches up sharply as a terminal-cue over the engine drone.
	_buzz = CombatSfx.make_looping_player(
			CombatSfx.kamikaze_engine_stream(variant), -60.0, 12.0, 110.0)
	if _buzz != null:
		_buzz.name = "KamikazeBuzz"
		_buzz.bus = &"Combat"
		add_child(_buzz)
		_buzz.volume_db = -60.0
		_buzz.pitch_scale = 1.15
		if not dormant_pooled:
			_buzz.play()


func resume_audio() -> void:
	if _exploded or phase == Phase.DEAD or DisplayServer.get_name() == "headless":
		return
	if _engine != null and is_instance_valid(_engine) and not _engine.playing:
		_engine.play()
	if _buzz != null and is_instance_valid(_buzz) and not _buzz.playing:
		_buzz.play()


func _find_level() -> Node:
	if not is_inside_tree():
		return null
	var p := get_parent()
	while p != null:
		if p.has_method("_spawn_special_or_campaign") or p.name == "BigLevel" \
				or p.name.begins_with("LisLevel") or p.name.begins_with("OilRigLevel") \
				or p.name.begins_with("AirportLevel") \
				or p.name.begins_with("PromzonaPlavniLevel"):
			return p
		p = p.get_parent()
	return null


func _find_target() -> Node3D:
	if not is_inside_tree():
		return null
	var level := _find_level()
	if level != null:
		var d := level.get_node_or_null("Drone") as Node3D
		if d != null and is_instance_valid(d):
			return d
	return null


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not is_finite(delta) or delta <= 0.0 or not global_position.is_finite():
		return
	if phase == Phase.FALLING:
		_process_fall(delta)
		return
	if phase == Phase.DEAD:
		return
	if phase == Phase.SPAWN:
		var lvl := _find_level()
		if lvl == null or (lvl.get("_mission_started") == true):
			activate()
		else:
			return
	_spin_props(delta)
	if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		var found := _find_target()
		if found != _target:
			_has_target_sample = false
			_target_velocity = Vector3.ZERO
		_target = found
	if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		_prev_dist = 1.0e20
		return
	var target_pos := _target.global_position
	if not target_pos.is_finite():
		return
	_update_target_velocity(delta)
	var to_target := target_pos - global_position
	var dist := to_target.length()
	var fwd_raw := -global_transform.basis.z
	var forward := fwd_raw.normalized() if fwd_raw.length_squared() > 0.000001 else Vector3.FORWARD
	var speed_scale := _difficulty_factor()
	_phase_timer += delta
	_update_attack_audio(dist, delta)

	# Pure ramming interceptor: no bomb release, no standoff loiter and no
	# ordnance drop at any distance. The warhead only fires on real contact
	# inside LOCK/DIVE (see _try_impact).
	match phase:
		Phase.APPROACH:
			_approach(delta, move_speed * speed_scale)
			if dist < detect_range and not _warned:
				_warned = true
				CombatSfx.play_kamikaze_warning(self, global_position)
			if dist <= dive_range or _phase_timer > 14.0:
				phase = Phase.LOCK
				_phase_timer = 0.0
				_align_timer = 0.0
				CombatSfx.play_kamikaze_warning(self, global_position)
		Phase.LOCK:
			_approach(delta, move_speed * speed_scale)
			if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
				return
			var lock_dist_now := global_position.distance_to(_target.global_position)
			if _try_impact(lock_dist_now < _prev_dist - 0.002):
				return
			if _phase_timer >= 2.4 or (_phase_timer >= 1.8 and dist <= dive_range * 0.55):
				_enter_dive()
		Phase.DIVE:
			var dive_speed := _terminal_dive_speed(delta)
			_approach(delta, dive_speed)
			if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
				return
			var dist_now := global_position.distance_to(_target.global_position)
			if _try_impact(dist_now < _prev_dist - 0.002):
				return
			var to_now := _target.global_position - global_position
			var f_now_raw := -global_transform.basis.z
			var forward_now := f_now_raw.normalized() if f_now_raw.length_squared() > 0.000001 else Vector3.FORWARD
			_closest_dive_dist = minf(_closest_dive_dist, dist_now)
			# The pilot broke the lock and the range is opening behind us:
			# bank/climb back to APPROACH for a fresh lead-pursuit pass.
			var opening_evade := _phase_timer > 1.0 and dist_now > 28.0 \
					and to_now.length_squared() > 0.0001 \
					and forward_now.dot(to_now.normalized()) < -0.25
			if opening_evade:
				_begin_reattack()
			elif _should_reattack(dist_now, to_now):
				_begin_reattack()
		Phase.REATTACK, Phase.OVERSHOOT:
			_fly_reattack(delta)
			if _passes_left <= 0:
				if _phase_timer >= 8.0 and is_inside_tree():
					phase = Phase.DEAD
					queue_free()
					return
			elif _phase_timer >= 10.0 or _phase_timer >= 7.5:
				_enter_approach()

	if _target != null and is_instance_valid(_target) and _target.is_inside_tree():
		_prev_dist = global_position.distance_to(_target.global_position)


## Predictive lead-pursuit: steer at the player's future position, not their
## current one. Pure interception; this function never releases ordnance.
func _approach(delta: float, spd: float) -> void:
	if not is_inside_tree():
		return
	if _target == null or not is_instance_valid(_target):
		return
	_fly_toward(delta, _aim_direction(spd), spd, phase == Phase.DIVE)


func _aim_direction(spd: float) -> Vector3:
	var aim_pos := _lead_point(spd)
	var to_aim := aim_pos - global_position
	if to_aim.length_squared() < 0.0001:
		return -global_transform.basis.z.normalized()
	return to_aim.normalized()


func _update_target_velocity(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or not _target.is_inside_tree():
		_target_velocity = Vector3.ZERO
		_has_target_sample = false
		return
	var pos := _target.global_position
	if not pos.is_finite():
		return
	var tracked := Vector3.ZERO
	var has_declared := false
	if _target is RigidBody3D:
		tracked = (_target as RigidBody3D).linear_velocity
		has_declared = true
	else:
		var linear: Variant = _target.get("linear_velocity")
		if linear is Vector3:
			tracked = linear
			has_declared = true
		elif _target.has_method("get_velocity"):
			var via_method: Variant = _target.call("get_velocity")
			if via_method is Vector3:
				tracked = via_method
				has_declared = true
		else:
			var plain: Variant = _target.get("velocity")
			if plain is Vector3:
				tracked = plain
				has_declared = true
	if not has_declared:
		if _has_target_sample and delta > 0.0001:
			tracked = (pos - _last_target_position) / delta
		else:
			tracked = _target_velocity
	if not tracked.is_finite():
		tracked = Vector3.ZERO
	var tracked_limited := tracked.limit_length(80.0)
	if _has_target_sample:
		_target_velocity = _target_velocity.lerp(tracked_limited,
				1.0 - exp(-delta / REACTION_VEL_TAU))
		_lagged_target_pos = _lagged_target_pos.lerp(pos,
				1.0 - exp(-delta / REACTION_POS_TAU))
	else:
		_target_velocity = tracked_limited
		_lagged_target_pos = pos
	_last_target_position = pos
	_has_target_sample = true
	_update_aim_error(delta)


## Smooth drifting miss offset (1.35..4.2 m) with baseline hover scatter so
## deliberate dodging is rewarded and stationary hovers have a fair evasion window.
func _update_aim_error(delta: float) -> void:
	_aim_clock += delta
	var spd := _target_velocity.length()
	var presence := lerpf(0.35, 1.0, smoothstep(0.6, 3.0, spd))
	var mag := lerpf(AIM_ERROR_MIN, AIM_ERROR_MAX, clampf(spd / 20.0, 0.0, 1.0))
	mag = maxf(1.35, mag * presence) / _difficulty_factor()
	var drift := Vector3(
			sin(_aim_clock * 1.3 + _aim_seed),
			sin(_aim_clock * 0.9 + _aim_seed * 1.7) * 0.6,
			cos(_aim_clock * 1.1 + _aim_seed * 2.3))
	_aim_error = _aim_error.lerp(drift * mag, clampf(delta * 3.0, 0.0, 1.0))


func _lead_point(spd: float) -> Vector3:
	if _target == null or not is_instance_valid(_target):
		return global_position
	var dist := global_position.distance_to(_target.global_position)
	var lead_t := clampf(dist / maxf(spd, 18.0), 0.0, LEAD_TIME_MAX)
	var base_pos := _lagged_target_pos if _has_target_sample else _target.global_position
	return base_pos + _target_velocity * (lead_t * 0.85) + _aim_error


func _terminal_dive_speed(delta: float = -1.0) -> float:
	var base := clampf(maxf(dive_speed, DIVE_BASE_SPEED),
			DIVE_SPEED_MIN, DIVE_SPEED_MAX)
	var target := clampf(base * _difficulty_factor(),
			DIVE_SPEED_MIN, DIVE_SPEED_MAX)
	if _dive_speed_smooth <= 0.0:
		_dive_speed_smooth = move_speed * _difficulty_factor()
	if delta >= 0.0:
		_dive_speed_smooth = move_toward(_dive_speed_smooth, target, 18.0 * delta)
	return _dive_speed_smooth


func _difficulty_factor() -> float:
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			return 0.82
		Global.Difficulty.ACE:
			return 1.22
		_:
			return 1.0


func _turn_difficulty_factor() -> float:
	match Global.difficulty:
		Global.Difficulty.RECRUIT:
			return 0.80
		Global.Difficulty.ACE:
			return 1.18
		_:
			return 1.0


func _try_impact(closing: bool) -> bool:
	if phase != Phase.LOCK and phase != Phase.DIVE:
		return false
	if _target == null or not is_instance_valid(_target):
		return false
	if not is_inside_tree():
		return false
	var dist := global_position.distance_to(_target.global_position)
	if dist > 0.75 + _target_contact_radius() or not closing:
		return false
	# Sphere touch / genuine proximity only, and only while closing on the
	# impact. There is deliberately no bomb-style trigger in this interceptor.
	_impact()
	return true


func _target_contact_radius() -> float:
	return clampf(float(DroneCatalog.preset(Global.drone_preset).get("model_size", 0.4)) * 0.5, 0.12, 0.8)


func _enter_dive() -> void:
	phase = Phase.DIVE
	_phase_timer = 0.0
	_align_timer = 0.0
	_closest_dive_dist = INF
	_dive_speed_smooth = move_speed * _difficulty_factor()
	if _engine != null and is_instance_valid(_engine):
		_engine.pitch_scale = 1.25


func _enter_approach() -> void:
	phase = Phase.APPROACH
	_phase_timer = 0.0
	_align_timer = 0.0
	_closest_dive_dist = INF
	_prev_dist = 1.0e20
	if _engine != null and is_instance_valid(_engine):
		_engine.pitch_scale = minf(_engine.pitch_scale, 1.25)


func _begin_reattack() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	_passes_left = maxi(0, _passes_left - 1)
	phase = Phase.REATTACK
	_phase_timer = 0.0
	_align_timer = 0.0
	_closest_dive_dist = INF
	_prev_dist = 1.0e20
	var right := global_transform.basis.x.normalized()
	var to_target := _target.global_position - global_position
	_reattack_side = 1.0 if to_target.dot(right) >= 0.0 else -1.0
	if _engine != null and is_instance_valid(_engine):
		_engine.pitch_scale = 1.05


func _should_reattack(dist: float, to_target: Vector3) -> bool:
	var forward := -global_transform.basis.z.normalized()
	var passed := to_target.dot(forward) < 1.0 and dist > 7.0
	var range_opened := _closest_dive_dist < 24.0 \
			and dist > _closest_dive_dist + 7.0
	return passed or range_opened or dist > dive_range * 1.1 or _phase_timer > 8.0


func _refresh_obstacle_avoidance(delta: float, forward: Vector3, speed: float) -> void:
	if phase != Phase.APPROACH and phase != Phase.REATTACK and phase != Phase.OVERSHOOT:
		_avoid_steer = _avoid_steer.lerp(Vector3.ZERO, clampf(delta * 10.0, 0.0, 1.0))
		_avoid_floor_y = -1.0e9
		return
	_avoid_ray_cd -= delta
	if _avoid_ray_cd > 0.0:
		return
	_avoid_ray_cd = _avoid_ray_period
	var world := get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var space := world.direct_space_state
	_obs_exclude.clear()
	_obs_exclude.append(get_rid())
	if _target != null and is_instance_valid(_target) and _target is CollisionObject3D:
		_obs_exclude.append((_target as CollisionObject3D).get_rid())
	_obs_ray_q.exclude = _obs_exclude

	var steer := Vector3.ZERO
	# Ray 1/3: ground / building-roof clearance below the aircraft.
	var max_hit_y := -1.0e9
	_obs_ray_q.from = global_position + Vector3.UP * 0.4
	_obs_ray_q.to = global_position - Vector3.UP * 28.0
	var down_hit := space.intersect_ray(_obs_ray_q)
	if not down_hit.is_empty():
		max_hit_y = (down_hit["position"] as Vector3).y
	_avoid_floor_y = max_hit_y
	var safe_agl := 8.0 if phase == Phase.APPROACH else 11.0
	if _avoid_floor_y > -1.0e8 and global_position.y < _avoid_floor_y + safe_agl:
		var alt_err := clampf((_avoid_floor_y + safe_agl - global_position.y) / safe_agl, 0.15, 1.0)
		steer += Vector3.UP * (1.55 * alt_err)

	# Ray 2/3: forward obstacle.
	var look_dist := clampf(speed * 1.25, 16.0, 28.0)
	_obs_ray_q.from = global_position
	_obs_ray_q.to = global_position + forward * look_dist
	var fwd_hit := space.intersect_ray(_obs_ray_q)
	# Ray 3/3: one escape/wing probe, alternating sides between updates.  The
	# old code cast a 3-candidate escape fan (6 rays total) every 0.08 s.
	var side := _avoid_wing_side
	_avoid_wing_side = -_avoid_wing_side
	if not fwd_hit.is_empty():
		var hp: Vector3 = fwd_hit["position"]
		var hn: Vector3 = fwd_hit.get("normal", Vector3.UP)
		var hit_dist := global_position.distance_to(hp)
		var urgency := clampf(1.0 - hit_dist / look_dist, 0.30, 1.0)
		var escape_dir := forward.rotated(Vector3.UP, deg_to_rad(36.0 * side)).normalized()
		_obs_ray_q.from = global_position
		_obs_ray_q.to = global_position + escape_dir * look_dist
		var ehit := space.intersect_ray(_obs_ray_q)
		if ehit.is_empty():
			steer += (hn * 0.65 + escape_dir * 1.25) * urgency
		else:
			# Both the nose and the chosen side are blocked: slide along the
			# surface and climb instead of burning two more rays on candidates.
			steer += (hn * 0.90 + Vector3.UP * 0.85) * urgency
	else:
		var wing_dir := forward.rotated(Vector3.UP, deg_to_rad(24.0 * side)).normalized()
		_obs_ray_q.from = global_position
		_obs_ray_q.to = global_position + wing_dir * (look_dist * 0.60)
		var whit := space.intersect_ray(_obs_ray_q)
		if not whit.is_empty():
			var wdist := global_position.distance_to(whit["position"])
			var wu := clampf(1.0 - wdist / (look_dist * 0.60), 0.1, 1.0)
			steer += (whit.get("normal", -wing_dir) as Vector3) * (wu * 0.65)
	_avoid_steer = _avoid_steer.lerp(steer, 0.65)


func _fly_toward(delta: float, desired: Vector3, speed: float,
		terminal: bool) -> void:
	if not is_inside_tree() or not is_finite(delta) or delta <= 0.0 or not global_position.is_finite():
		return
	if not desired.is_finite() or desired.length_squared() < 0.000001:
		desired = -global_transform.basis.z
		if not desired.is_finite() or desired.length_squared() < 0.000001:
			desired = Vector3.FORWARD
	var floor_y := _ground_floor_y()
	var f_pre_raw := -global_transform.basis.z
	var f_pre := f_pre_raw.normalized() if (f_pre_raw.is_finite() and f_pre_raw.length_squared() > 0.000001) else Vector3.FORWARD
	_refresh_obstacle_avoidance(delta, f_pre, speed)
	if _avoid_floor_y > -1.0e8:
		floor_y = maxf(floor_y, _avoid_floor_y)
	if phase == Phase.APPROACH or phase == Phase.REATTACK or phase == Phase.OVERSHOOT:
		if _avoid_steer.is_finite() and _avoid_steer.length_squared() > 0.0001:
			desired = desired.normalized() + _avoid_steer
	if phase == Phase.APPROACH and global_position.y < floor_y + cruise_height * 0.65:
		desired.y = maxf(desired.y, 0.35)
	elif phase == Phase.LOCK or phase == Phase.REATTACK \
			or phase == Phase.OVERSHOOT:
		if global_position.y < floor_y + cruise_height * 0.45:
			desired.y = maxf(desired.y, 0.22)
	if desired.length_squared() < 0.000001:
		desired = Vector3.FORWARD
	desired = desired.normalized()
	var fwd_raw := -global_transform.basis.z
	var forward := fwd_raw.normalized() if (fwd_raw.is_finite() and fwd_raw.length_squared() > 0.000001) else Vector3.FORWARD
	var dot_val := clampf(forward.dot(desired), -1.0, 1.0)
	var cross := forward.cross(desired)
	var angle := acos(dot_val)
	var rate := (TERMINAL_TURN_SPEED if terminal else turn_speed) * _turn_difficulty_factor()
	if is_finite(angle) and angle > 0.0001:
		var turn := minf(angle, rate * delta)
		var axis := Vector3.ZERO
		if cross.length_squared() > 0.000001:
			axis = cross.normalized()
		elif dot_val < -0.999:
			var ortho := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
			axis = forward.cross(ortho).normalized()
		if axis.length_squared() > 0.000001 and is_finite(turn):
			var rot := Quaternion(axis, turn)
			global_transform.basis = (Basis(rot) * global_transform.basis).orthonormalized()
	# Advance along the airframe's actual heading, softly blended with the
	# previous velocity, so turn_speed genuinely limits the turn radius.
	var h_raw := -global_transform.basis.z
	var heading := h_raw.normalized() if (h_raw.is_finite() and h_raw.length_squared() > 0.000001) else forward
	if not _move_velocity.is_finite() or _move_velocity.length_squared() < 0.01:
		_move_velocity = forward * speed
	_move_velocity = _move_velocity.lerp(heading * speed, clampf(delta * 5.0, 0.0, 1.0))
	if _move_velocity.is_finite():
		global_position += _move_velocity * delta
	var min_y := floor_y + (1.5 if terminal else cruise_height * 0.45)
	if global_position.y < min_y:
		global_position.y = lerpf(global_position.y, min_y,
				clampf(delta * 3.5, 0.0, 1.0))
	var bank := clampf(cross.y * 1.7, -0.8, 0.8) * (1.25 if terminal else 0.75)
	if is_finite(bank):
		_bank_visual(delta, bank)


func _fly_reattack(delta: float) -> void:
	if not is_inside_tree() or _target == null or not is_instance_valid(_target):
		return
	var target_pos := _target.global_position
	var to_target := target_pos - global_position
	var flat := Vector3(to_target.x, 0.0, to_target.z)
	var side := Vector3.ZERO
	if flat.length_squared() > 0.01:
		side = flat.normalized().cross(Vector3.UP) * _reattack_side
	var floor_y := _ground_floor_y()
	var climb_y := maxf(target_pos.y, floor_y + cruise_height * 0.55) + 16.0
	var aim := target_pos + Vector3.UP * 16.0 + side * 18.0
	if global_position.y > climb_y + 8.0:
		aim.y = target_pos.y + 6.0
	var to_aim := aim - global_position
	var dir := to_aim.normalized() if to_aim.length_squared() > 0.0001 \
			else -global_transform.basis.z.normalized()
	_fly_toward(delta, dir,
			move_speed * 1.05 * _difficulty_factor(), false)


func _update_attack_audio(dist: float, delta: float) -> void:
	if not is_inside_tree():
		return
	var near := clampf(1.0 - (dist - PROXIMITY_FUSE) / 45.0, 0.0, 1.0)
	var base_pitch := 0.95
	if phase == Phase.DIVE:
		base_pitch = 1.20
	elif phase == Phase.REATTACK or phase == Phase.OVERSHOOT:
		base_pitch = 1.02
	var target_pitch := base_pitch + near * 0.85
	if phase == Phase.DIVE:
		# Terminal cue rises smoothly from 1.35 to 1.55 as the range closes.
		var dive_near := clampf(1.0 - dist / maxf(dive_range, 1.0), 0.0, 1.0)
		target_pitch = clampf(maxf(target_pitch,
				lerpf(1.35, 1.55, dive_near)), 1.35, 1.55)
	else:
		target_pitch = clampf(target_pitch, 0.60, 1.85)
	var blend := clampf(delta * 8.0, 0.0, 1.0)
	if _engine != null and is_instance_valid(_engine):
		_engine.pitch_scale = lerpf(_engine.pitch_scale, target_pitch, blend)
	if _buzz != null and is_instance_valid(_buzz):
		_buzz.volume_db = lerpf(_buzz.volume_db,
				lerpf(-60.0, -4.0, near * near), blend)
		_buzz.pitch_scale = lerpf(_buzz.pitch_scale,
				lerpf(1.15, 2.2, near), blend)


func _bank_visual(delta: float, target_roll: float) -> void:
	if _model == null or not is_instance_valid(_model):
		return
	_model.rotation.z = lerp_angle(_model.rotation.z, target_roll,
			clampf(delta * 4.0, 0.0, 1.0))


func _spin_props(delta: float) -> void:
	if _visuals:
		delta = _visuals.tick(delta)
		if delta <= 0.0:
			return
	var spin := 1.0
	if phase == Phase.DIVE:
		spin = 1.7
	elif phase == Phase.REATTACK or phase == Phase.OVERSHOOT:
		spin = 1.25
	var step := prop_spin_speed * delta * spin
	for i in range(_props.size()):
		var p := _props[i]
		if is_instance_valid(p):
			var dir := 1.0 if (i % 2 == 0) else -1.0
			p.rotate_object_local(Vector3.UP, step * dir)


func _ground_floor_y() -> float:
	if not is_inside_tree():
		return 0.0
	var cell := Vector2i(int(floor(global_position.x * 0.5)), int(floor(global_position.z * 0.5)))
	if cell == _cached_floor_cell:
		return _cached_floor_y
	if _level_ref == null or not is_instance_valid(_level_ref):
		_level_ref = _find_level()
	if _level_ref != null and _level_ref.has_method("_find_ground_y"):
		_cached_floor_y = float(_level_ref.call("_find_ground_y", global_position.x, global_position.z))
	else:
		_cached_floor_y = 0.0
	_cached_floor_cell = cell
	return _cached_floor_y


var _damage_trail: Node3D = null
var _exploded := false


func _ready_damage_trail() -> void:
	if _damage_trail == null or not is_instance_valid(_damage_trail):
		_damage_trail = DestructionFx.attach_drone_damage_trail(self)


func take_damage(amount: float, _hit_position: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or not is_finite(amount):
		return
	if phase == Phase.FALLING or phase == Phase.DEAD:
		return
	health = maxf(0.0, health - amount)
	if OS.has_environment("DRONE_KAMIKAZE_DEBUG"):
		print("[KAMIKAZE] hit remaining=", health)
	if health <= 0.0:
		_begin_fall(false)
	elif _visuals and not is_instance_valid(_light_smoke):
		_light_smoke = FieldEffect.spawn(self, global_position, FieldEffect.Mode.DAMAGE, 0.5)


func _impact() -> void:
	if phase == Phase.FALLING or phase == Phase.DEAD:
		return
	if not is_inside_tree() or not is_instance_valid(self):
		return
	phase = Phase.DEAD
	health = 0.0
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if _target != null and is_instance_valid(_target) and _target.is_inside_tree():
		var level := _find_level()
		var combat: Node = null
		if level != null and is_instance_valid(level):
			combat = level.get_node_or_null("CombatSystem")
		var dmg := impact_damage
		if Global.difficulty == Global.Difficulty.RECRUIT:
			dmg *= 0.72
		elif Global.difficulty == Global.Difficulty.ACE:
			dmg *= 1.25
		if combat != null and is_instance_valid(combat) and combat.has_method("damage_drone"):
			combat.call("damage_drone", dmg, _target.global_position, global_position)
		elif _target.has_method("take_damage"):
			_target.call("take_damage", dmg)
	impacted_player = true
	if _engine != null and is_instance_valid(_engine):
		_engine.stop()
	if _buzz != null and is_instance_valid(_buzz):
		_buzz.stop()
	if not _dead_notified:
		_dead_notified = true
		destroyed.emit(points)
	call_deferred("_explode_deferred", global_position)


func _begin_fall(impacted: bool) -> void:
	if phase == Phase.FALLING or phase == Phase.DEAD:
		return
	if not is_inside_tree():
		return
	phase = Phase.FALLING
	_fall_timer = 0.0
	_fall_velocity = Vector3(randf_range(-6.0, 6.0), -8.0 if impacted else -3.0,
			randf_range(-6.0, 6.0))
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if _engine != null and is_instance_valid(_engine):
		_engine.pitch_scale = 0.6
	if _buzz != null and is_instance_valid(_buzz):
		_buzz.stop()
	CombatSfx.play_kamikaze_fall(self, global_position)
	if _visuals:
		if is_instance_valid(_light_smoke):
			_light_smoke.queue_free()
		_sweep = FieldVisuals.sweep(self)
		_fall_velocity += _move_velocity * 0.55
		_damage_trail = FieldEffect.spawn(self, global_position, FieldEffect.Mode.TRAIL, 0.5)
		FieldEffect.spawn(get_parent(), global_position, FieldEffect.Mode.BLAST, 0.5)
	else:
		_ready_damage_trail()
	if not _dead_notified:
		_dead_notified = true
		destroyed.emit(points)


func _process_fall(delta: float) -> void:
	if not is_inside_tree() or not is_finite(delta) or delta <= 0.0:
		return
	_fall_timer += delta
	if not _fall_velocity.is_finite():
		_fall_velocity = Vector3(0.0, -5.0, 0.0)
	_fall_velocity.y -= (9.81 if _visuals else 18.0) * delta
	if _sweep and FieldVisuals.contact(_sweep, global_position, _fall_velocity * delta, 0.2):
		call_deferred("_explode_deferred", _sweep.get_collision_point())
		return
	global_position += _fall_velocity * delta
	if _model != null and is_instance_valid(_model):
		_model.rotate_x(4.5 * delta)
		_model.rotate_z(3.1 * delta)
	_spin_props(delta * 0.4)
	if _fall_timer >= (12.0 if _visuals else 1.4):
		call_deferred("_explode_deferred", global_position)


func _explode() -> void:
	call_deferred("_explode_deferred", global_position)


func _explode_deferred(at_pos: Vector3) -> void:
	if not is_instance_valid(self) or _exploded:
		return
	_exploded = true
	phase = Phase.DEAD
	if _engine != null and is_instance_valid(_engine):
		_engine.stop()
	if _buzz != null and is_instance_valid(_buzz):
		_buzz.stop()
	if not _dead_notified:
		_dead_notified = true
		destroyed.emit(points)
	if is_inside_tree() and at_pos.is_finite():
		var parent := get_parent()
		if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
			if _visuals:
				FieldEffect.spawn(parent, at_pos, FieldEffect.Mode.BLAST, 0.5)
			else:
				DestructionFx.detach_and_fade_trail(_damage_trail, parent)
				DestructionFx.spawn_multiphase_explosion(parent, at_pos, 0.56, at_pos.y, true)
				Explosion.spark_burst(parent, at_pos)
			# The interceptor is freed immediately. Let the rotors finish
			# their arcs under the level instead of deleting them with it.
			if parent is Node3D:
				for i in mini(_props.size(), 4):
					var side := -1.0 if i % 2 == 0 else 1.0
					DestructionFx.detach(parent, _props[i], at_pos.y, Vector3(side * 3.5, 5.0, 3.0 if i < 2 else -3.0), 0.05)
			CombatSfx.play_enemy_drone_destroy(parent, at_pos, -1.0)
			if _target != null and is_instance_valid(_target):
				var tdist := at_pos.distance_to(_target.global_position)
				if tdist <= 65.0:
					var cam := _target.get_node_or_null("FPVCamera")
					if cam != null and cam.has_method("add_trauma"):
						cam.call("add_trauma", clampf((1.0 - tdist / 65.0) * 0.65, 0.12, 0.65))
	queue_free()


func get_points() -> int:
	return points
