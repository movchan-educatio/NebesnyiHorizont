class_name BombBallistics
extends RefCounted

## Shared free-fall model for the Baba Yaga bomb sight and the physical
## Payload.  A bomb inherits the drone velocity, is retarded by quadratic drag
## relative to the air mass and drifts with the wind while gravity pulls it
## down.  Keeping the predictor and the rigid body on the same equations means
## the CCIP pipper lands where the bomb actually goes.

const G := 9.81
const COMBAT_COLLISION_MASK := 0xFFFFFFFF
const FRONTLINE_TERRAIN := preload("res://scripts/util/frontline_terrain.gd")


static func _is_combat_area(area: Area3D) -> bool:
	if area == null or not is_instance_valid(area):
		return false
	for grp in ["combat_target", "enemy_infantry", "enemy_kamikaze", "air_target"]:
		if area.is_in_group(grp):
			return true
	if area.has_method("take_damage"):
		return true
	var p := area.get_parent()
	if p != null and is_instance_valid(p):
		for grp in ["combat_target", "enemy_infantry", "enemy_kamikaze", "air_target"]:
			if p.is_in_group(grp):
				return true
		if p.has_method("take_damage"):
			return true
	return false

## Canonical release state shared by the CCIP sight and every physical dropper.
## The store leaves the hardpoint slightly below and ahead of the airframe
## origin so it clears the propellers, with the same small forward/down impulse
## in both the predictor and the spawned rigid body.  Keeping one definition is
## what makes the pipper land on the real impact point.
const RELEASE_DOWN_OFFSET := 0.35
const RELEASE_FORWARD_OFFSET := 0.2
const RELEASE_FORWARD_IMPULSE := 2.0
const RELEASE_DOWN_IMPULSE := 1.0


## Return the exact origin/velocity used when a store leaves an airframe at
## transform `xf` with `linear_velocity`.  `bay_override` lets an airframe with
## a modelled rack release from the bay; pass `Vector3.INF` (the default) to
## use the shared hardpoint.
static func release_state_at(xf: Transform3D, linear_velocity: Vector3,
		bay_override = Vector3.INF) -> Dictionary:
	var forward := -xf.basis.z
	var origin := xf.origin + Vector3.DOWN * RELEASE_DOWN_OFFSET \
			+ forward * RELEASE_FORWARD_OFFSET
	if bay_override is Vector3 and (bay_override as Vector3).is_finite():
		origin = bay_override
	return {
		"origin": origin,
		"velocity": linear_velocity + forward * RELEASE_FORWARD_IMPULSE \
				+ Vector3.DOWN * RELEASE_DOWN_IMPULSE,
		"forward": forward,
	}


## Return the exact origin/velocity used when a store leaves `drone`.
## Delegates to release_state_at() so the sight can feed an interpolated
## transform and velocity through the same equations.
static func release_state(drone: Node3D, bay_override = Vector3.INF) -> Dictionary:
	if drone == null or not is_instance_valid(drone):
		return {"origin": Vector3.ZERO, "velocity": Vector3.ZERO, "forward": Vector3.FORWARD}
	return release_state_at(drone.global_transform, drone.linear_velocity, bay_override)


static func drag_k(kind: String) -> float:
	match kind:
		"120mm":
			return 0.00055
		"tm62":
			return 0.0018
		"vog":
			return 0.0018
		_:
			return 0.0011


static func mass_for(kind: String) -> float:
	match kind:
		"120mm":
			return 16.0
		"tm62":
			return 10.0
		"vog":
			return 0.8
		_:
			return 3.2


static func damage_for(kind: String) -> float:
	match kind:
		"120mm":
			return 1200.0
		"tm62":
			return 1600.0
		_:
			return 420.0


static func blast_for(kind: String) -> float:
	match kind:
		"120mm":
			return 13.0
		"tm62":
			return 11.0
		_:
			return 8.0


## Small integer code for munition kinds, used by the raycast solver's compact
## signature.  0 is the generic 82 mm profile.
static func kind_code(kind: String) -> int:
	match kind:
		"120mm":
			return 1
		"tm62":
			return 2
		"vog":
			return 3
		_:
			return 0


static func kind_from_code(code: int) -> String:
	match code:
		1:
			return "120mm"
		2:
			return "tm62"
		3:
			return "vog"
		_:
			return "82mm"


## Pick the closest munition profile for a per-unit payload mass.  Keeps every
## airframe on its own drag/mass curve instead of one global "vog" default.
static func kind_for_mass(mass_kg: float) -> String:
	if mass_kg >= 10.0:
		return "120mm"
	if mass_kg >= 1.4:
		return "82mm"
	return "vog"


static func ground_at(level: Node, map_name: String, x: float, z: float) -> float:
	if level == null:
		return -100.0
	if map_name == "airport" and level.has_method("_surface_h"):
		return float(level.call("_surface_h", x, z))
	if map_name == "airport" or map_name == "lis_forest_freestyle" or map_name == "oilrig" or map_name == "ruins":
		if level.has_method("_find_ground_y"):
			return float(level.call("_find_ground_y", x, z))
		return 0.12 if map_name == "airport" else 0.0
	if not map_name.is_empty():
		return FRONTLINE_TERRAIN.height_at(map_name, x, z)
	if level.has_method("_find_ground_y"):
		return float(level.call("_find_ground_y", x, z))
	return float(level.get("_ground_y")) if level.get("_ground_y") != null else -100.0


## Integrate a bomb released at `origin` with `initial_velocity`.
## Returns impact, time of flight and wind drift.  `dt` is coarse on purpose:
## the sight solves at 20 Hz and extrapolates between solves, so a 0.035 s step
## keeps the predictor affordable on iOS without moving the pipper noticeably.
static func simulate(level: Node, map_name: String, origin: Vector3,
		initial_velocity: Vector3, wind: Vector3, kind: String = "82mm",
		dt: float = 0.05) -> Dictionary:
	var pos := origin
	var vel := initial_velocity
	var k := drag_k(kind)
	var age := 0.0
	var prev_ground := ground_at(level, map_name, origin.x, origin.z)
	var safe_pos := pos
	var safe_vel := vel
	var safe_age := age
	var safe_ground := prev_ground
	var steps_since_sample := 0
	var coarse_allowed := true
	for i in range(700):
		var prev_pos := pos
		var rel := vel - wind
		var speed := rel.length()
		var accel := Vector3.DOWN * G - rel * (speed * k)
		vel += accel * dt
		pos += vel * dt
		age += dt
		steps_since_sample += 1
		if coarse_allowed and pos.y > prev_ground + 8.0 and steps_since_sample < 12:
			if age > 40.0 or pos.y < -60.0:
				break
			continue
		var ground := ground_at(level, map_name, pos.x, pos.z)
		if pos.y <= ground and age > 0.05:
			if steps_since_sample > 1:
				pos = safe_pos
				vel = safe_vel
				age = safe_age
				prev_ground = safe_ground
				steps_since_sample = 0
				coarse_allowed = false
				continue
			var prev_clear := prev_pos.y - prev_ground
			var cur_pen := pos.y - ground
			var frac := clampf(prev_clear / maxf(prev_clear - cur_pen, 0.0001), 0.0, 1.0)
			var hit_x := lerpf(prev_pos.x, pos.x, frac)
			var hit_z := lerpf(prev_pos.z, pos.z, frac)
			var hit_y := ground_at(level, map_name, hit_x, hit_z)
			var hit_tof := age - dt * (1.0 - frac)
			return {
				"impact": Vector3(hit_x, hit_y, hit_z),
				"tof": hit_tof,
				"drift": Vector2(hit_x - origin.x, hit_z - origin.z),
				"wind": wind,
				"kind": kind,
			}
		prev_ground = ground
		safe_pos = pos
		safe_vel = vel
		safe_age = age
		safe_ground = ground
		steps_since_sample = 0
		if age > 40.0 or pos.y < -60.0:
			break
	return {
		"impact": Vector3(pos.x, maxf(pos.y, -60.0), pos.z),
		"tof": age,
		"drift": Vector2(pos.x - origin.x, pos.z - origin.z),
		"wind": wind,
		"kind": kind,
	}


## Each sight owns its ray buffers. Never share mutable exclusions across views.
class RayBuffers:
	var query := PhysicsRayQueryParameters3D.new()
	var result := PhysicsIntersectRayResult3D.new()
	var excluded: Array[RID] = []
	var damping := float(ProjectSettings.get_setting("physics/3d/default_linear_damp", 0.1)) + 0.01

	func _init() -> void:
		query.collision_mask = COMBAT_COLLISION_MASK
		query.collide_with_areas = true


## Use longer steps in open air and short segments for final contact.
static func simulate_with_raycast(level, map_name: String, origin: Vector3,
		vel: Vector3, wind: Vector3, kind: int, dt: float = 0.04,
		exclude_rids: Array[RID] = [], raycast_stride: int = 1,
		buffers: RayBuffers = null) -> Dictionary:
	if buffers == null:
		buffers = RayBuffers.new()
	var kind_name := kind_from_code(kind)
	var pos := origin
	var velocity := vel
	var k := drag_k(kind_name)
	var age := 0.0
	var prev_ground := ground_at(level, map_name, origin.x, origin.z)
	var safe_pos := pos
	var safe_vel := velocity
	var safe_age := age
	var safe_ground := prev_ground
	var steps_since_sample := 0
	var coarse_allowed := true
	var space: PhysicsDirectSpaceState3D = null
	if level != null and is_instance_valid(level) and level.is_inside_tree() \
			and level.has_method("get_world_3d"):
		var world: World3D = level.call("get_world_3d")
		if world != null:
			space = world.direct_space_state
	var query: PhysicsRayQueryParameters3D = null
	var ray_result := buffers.result
	var base_exclude := buffers.excluded
	if space != null:
		query = buffers.query
		base_exclude.assign(exclude_rids)
		query.exclude = base_exclude
	var seg_start := origin
	var seg_start_age := 0.0
	var ray_steps := 0
	var base_step := clampf(dt, 0.01, 0.05)
	for i in range(700):
		var prev_pos := pos
		var clearance := pos.y - prev_ground
		var step := base_step
		if coarse_allowed and clearance > 40.0:
			step *= 2.0
		elif clearance < 5.0:
			step = minf(step, 0.02)
		# Match the live payload's combined linear damping and quadratic drag.
		var rel := velocity - wind
		var accel := Vector3.DOWN * G - rel * (rel.length() * k) - velocity * buffers.damping
		var mid := velocity + accel * (0.5 * step)
		rel = mid - wind
		velocity += (Vector3.DOWN * G - rel * (rel.length() * k) - mid * buffers.damping) * step
		pos += mid * step
		age += step
		# Stride > 1 cuts high-altitude raycasts; near ground/roofs/vehicles
		# every segment is still cast for single-step precision.
		ray_steps += 1
		var do_cast := raycast_stride <= 1 or ray_steps >= raycast_stride \
				or pos.y <= prev_ground + 14.0
		if query != null and do_cast:
			query.from = seg_start
			query.to = pos
			for _attempt in range(4):
				if not space.intersect_ray_into(query, ray_result):
					break
				var col: Object = ray_result.collider
				if col is Area3D and not _is_combat_area(col as Area3D):
					base_exclude.append((col as Area3D).get_rid())
					query.exclude = base_exclude
					continue
				var hit_pos: Vector3 = ray_result.position
				var seg_len := seg_start.distance_to(pos)
				var hit_frac := 0.0
				if seg_len > 0.0001:
					hit_frac = clampf(seg_start.distance_to(hit_pos) / seg_len, 0.0, 1.0)
				var normal: Vector3 = ray_result.normal
				if normal.length_squared() < 0.0001:
					normal = Vector3.UP
				return {
					"impact": hit_pos,
					"tof": lerpf(seg_start_age, age, hit_frac),
					"hit_normal": normal.normalized(),
					"hit_collider": col,
					"drift": Vector2(hit_pos.x - origin.x, hit_pos.z - origin.z),
					"wind": wind,
					"kind": kind_name,
				}
			seg_start = pos
			seg_start_age = age
			ray_steps = 0
		steps_since_sample += 1
		if coarse_allowed and pos.y > prev_ground + 8.0 and steps_since_sample < 12:
			if age > 40.0 or pos.y < -60.0:
				break
			continue
		var ground := ground_at(level, map_name, pos.x, pos.z)
		if pos.y <= ground and age > 0.05:
			if steps_since_sample > 1:
				pos = safe_pos
				velocity = safe_vel
				age = safe_age
				prev_ground = safe_ground
				seg_start = safe_pos
				seg_start_age = safe_age
				ray_steps = 0
				steps_since_sample = 0
				coarse_allowed = false
				continue
			var prev_clear := prev_pos.y - prev_ground
			var cur_pen := pos.y - ground
			var frac := clampf(prev_clear / maxf(prev_clear - cur_pen, 0.0001), 0.0, 1.0)
			var hit_x := lerpf(prev_pos.x, pos.x, frac)
			var hit_z := lerpf(prev_pos.z, pos.z, frac)
			var hit_y := ground_at(level, map_name, hit_x, hit_z)
			return {
				"impact": Vector3(hit_x, hit_y, hit_z),
				"tof": age - step * (1.0 - frac),
				"hit_normal": Vector3.UP,
				"hit_collider": null,
				"drift": Vector2(hit_x - origin.x, hit_z - origin.z),
				"wind": wind,
				"kind": kind_name,
			}
		prev_ground = ground
		safe_pos = pos
		safe_vel = velocity
		safe_age = age
		safe_ground = ground
		steps_since_sample = 0
		if age > 40.0 or pos.y < -60.0:
			break
	return {
		"impact": Vector3(pos.x, maxf(pos.y, -60.0), pos.z),
		"tof": age,
		"hit_normal": Vector3.UP,
		"hit_collider": null,
		"drift": Vector2(pos.x - origin.x, pos.z - origin.z),
		"wind": wind,
		"kind": kind_name,
	}


## Apply the same quadratic drag to a live RigidBody3D payload.
static func apply_drag(body: RigidBody3D, wind: Vector3, kind: String) -> void:
	if body == null:
		return
	var rel := body.linear_velocity - wind
	var k := drag_k(kind)
	body.apply_central_force(-rel * (rel.length() * k) * body.mass)
