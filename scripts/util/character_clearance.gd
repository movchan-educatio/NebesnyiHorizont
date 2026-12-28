extends RefCounted

## Generic NPC collision-volume check for visual mesh clipping.
## The caller owns and reuses the query; no route, steering or target selection.

static func overlaps_world(space: PhysicsDirectSpaceState3D,
		query: PhysicsShapeQueryParameters3D, shape: Shape3D,
		transform: Transform3D, excludes: Array[RID]) -> bool:
	if space == null or shape == null:
		return false
	query.shape = shape
	query.transform = transform
	query.motion = Vector3.ZERO
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = excludes
	return not space.intersect_shape(query, 1).is_empty()


## Checks whether stepping from `current_transform` to `candidate_transform`
## along `move_dir` is blocked by a non-walkable solid obstacle.
## Walkable terrain/slopes (|normal.y| >= max_slope_ny) are ignored, and if the
## volume is already overlapping an obstacle at `current_transform`, steps that
## move cleanly away from that obstacle are permitted so NPCs never get trapped.
static func step_blocked_by_obstacle(space: PhysicsDirectSpaceState3D,
		query: PhysicsShapeQueryParameters3D, shape: Shape3D,
		current_transform: Transform3D, candidate_transform: Transform3D,
		move_dir: Vector3, excludes: Array[RID],
		max_slope_ny: float = 0.70) -> bool:
	if space == null or shape == null:
		return false
	var rest := _non_walkable_rest(space, query, shape, candidate_transform,
			excludes, max_slope_ny)
	if rest.is_empty():
		return false
	# Candidate overlaps a steep/vertical obstacle. Allow stepping only if we
	# are already overlapping at the current spot and `move_dir` moves away
	# from the contact so the character can unstick instead of spinning in place.
	var cur_rest := _non_walkable_rest(space, query, shape, current_transform,
			excludes, max_slope_ny)
	if cur_rest.is_empty():
		return true
	var flat_move := Vector3(move_dir.x, 0.0, move_dir.z)
	if flat_move.length_squared() < 0.0001:
		return true
	flat_move = flat_move.normalized()
	var n: Vector3 = cur_rest.get("normal", Vector3.ZERO)
	var flat_n := Vector3(n.x, 0.0, n.z)
	if flat_n.length_squared() > 0.0001 and flat_move.dot(flat_n.normalized()) > 0.25:
		var pt: Vector3 = cur_rest.get("point", current_transform.origin)
		var away := current_transform.origin - pt
		away.y = 0.0
		if away.length_squared() < 0.0001 or flat_move.dot(away.normalized()) > 0.0:
			return false
	return true


static func _non_walkable_rest(space: PhysicsDirectSpaceState3D,
		query: PhysicsShapeQueryParameters3D, shape: Shape3D,
		transform: Transform3D, excludes: Array[RID],
		max_slope_ny: float) -> Dictionary:
	query.shape = shape
	query.transform = transform
	query.motion = Vector3.ZERO
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.exclude = excludes
	var rest := space.get_rest_info(query)
	if rest.is_empty():
		return rest
	var n: Vector3 = rest.get("normal", Vector3.ZERO)
	if absf(n.y) < max_slope_ny:
		return rest
	# Deepest contact was walkable ground/slope: exclude that collider once
	# and re-check so an adjacent vertical wall is still detected.
	var ground_rid: RID = rest.get("rid", RID())
	if not ground_rid.is_valid():
		return {}
	var retry_excludes: Array[RID] = excludes.duplicate()
	retry_excludes.append(ground_rid)
	query.exclude = retry_excludes
	rest = space.get_rest_info(query)
	if rest.is_empty():
		return rest
	n = rest.get("normal", Vector3.ZERO)
	if absf(n.y) < max_slope_ny:
		return rest
	return {}
