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
