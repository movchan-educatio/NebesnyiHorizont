## Pooled projectile with a swept collision ray from the previous to the next nose position.
class_name AATracer
extends Node3D

const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")
const COMBAT_COLLISION_MASK := 0xFFFFFFFF

enum Round { DEFAULT, RIFLE, MACHINE_GUN, SNIPER, BUCKSHOT, AUTOCANNON, SHELL, ROCKET, MISSILE }

# Visual sizes are exaggerated for FPV readability. They never expand the hit ray.
# Radius, body length, luminous tail length in world units.
const ROUND_SIZE := {
	Round.RIFLE: Vector3(0.024, 0.105, 0.55),
	Round.MACHINE_GUN: Vector3(0.035, 0.15, 0.83),
	Round.SNIPER: Vector3(0.055, 0.24, 1.3),
	Round.BUCKSHOT: Vector3(0.032, 0.064, 0.0),
	Round.AUTOCANNON: Vector3(0.066, 0.31, 1.12),
	Round.SHELL: Vector3(0.115, 0.65, 1.45),
	Round.ROCKET: Vector3(0.135, 1.55, 0.94),
	Round.MISSILE: Vector3(0.17, 2.1, 1.26),
}
const ROUND_COLOR := {
	Round.RIFLE: Color("ffab43"), Round.MACHINE_GUN: Color("ff702a"),
	Round.SNIPER: Color("fff2b0"), Round.BUCKSHOT: Color("ffc171"),
	Round.AUTOCANNON: Color("ff892b"), Round.SHELL: Color("ff621c"),
	Round.ROCKET: Color("ff731d"), Round.MISSILE: Color("ffae4b"),
}

var round_type := Round.DEFAULT
var _blast_target: Drone
var velocity := Vector3.ZERO
var damage := 8.5
var life := 3.0
var shooter: CollisionObject3D = null
var tracer_color := Color(1.0, 0.94, 0.55)
var tracer_width := 1.0
var _core: MeshInstance3D
var _glow: MeshInstance3D
var _round_body: MeshInstance3D
var _exhaust: CPUParticles3D
var _heavy := false
var _whiz_played: bool = false
var _ray_query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO)
## One whiz per listener per short window, even with dozens of tracers in flight.
static var _last_whiz_ms: int = 0
static var _shared_visuals: Dictionary = {}
static var _pool: Array = []
static var _active_tracers: Array = []
static var _air_targets_cache: Array = []
static var _air_targets_cache_ms: int = -1000
const POOL_CAP := 64
## When true the tracer belongs to the player: it ignores the Drone and
## damages anything with take_damage() instead.
var player_friendly := false
var visible_tracer := true
var is_pellet := false
var _pooled := false
var _extra_groups: Array = []


static func acquire(parent: Node, origin: Vector3, direction: Vector3, speed: float,
		hit_damage: float, from_shooter: CollisionObject3D,
		color: Color = Color(1.0, 0.94, 0.55), width: float = 1.0,
		friendly: bool = false, extra_groups: Array = [],
		inherit_vel: Vector3 = Vector3.ZERO,
		p_visible_tracer: bool = true, p_is_pellet: bool = false) -> AATracer:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var tracer: AATracer = null
	while not _pool.is_empty() and tracer == null:
		var cand = _pool.pop_back()
		if is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion() \
				and (cand as Node).is_inside_tree():
			tracer = cand as AATracer
	var vis_width := maxf(width, 0.2)
	if tracer == null:
		tracer = AATracer.new()
		tracer.tracer_color = color
		tracer.tracer_width = width
		tracer.player_friendly = friendly
		tracer.visible_tracer = p_visible_tracer
		tracer.is_pellet = p_is_pellet
		parent.add_child(tracer)
	else:
		tracer._pooled = false
		tracer.tracer_color = color
		tracer.tracer_width = width
		tracer.player_friendly = friendly
		tracer.visible_tracer = p_visible_tracer
		tracer.is_pellet = p_is_pellet
		if tracer.get_parent() != parent:
			tracer.reparent(parent, false)
		if tracer._core != null and tracer._glow != null:
			var vis := _get_shared_visuals(color, vis_width, friendly, p_is_pellet)
			tracer._core.mesh = vis["core_mesh"]
			tracer._core.material_override = vis["core_mat"]
			tracer._glow.mesh = vis["glow_mesh"]
			tracer._glow.material_override = vis["glow_mat"]
	tracer.life = 4.5 if friendly else 3.0
	tracer._whiz_played = friendly
	tracer.player_friendly = friendly
	tracer._extra_groups = []
	for g in extra_groups:
		var g_str := str(g)
		tracer._extra_groups.append(g_str)
		tracer.add_to_group(g_str)
	tracer.process_mode = Node.PROCESS_MODE_PAUSABLE
	tracer.visible = true
	tracer.set_physics_process(true)
	if not _active_tracers.has(tracer):
		_active_tracers.append(tracer)
	tracer.setup(origin, direction, speed, hit_damage, from_shooter, inherit_vel)
	return tracer


static func fire_enemy(parent: Node, origin: Vector3, direction: Vector3, speed: float,
		hit_damage: float, source: CollisionObject3D, ammo: Round, target: Drone = null,
		groups: Array = ["aa_tracer"], tint: Color = Color.TRANSPARENT) -> AATracer:
	var size: Vector3 = ROUND_SIZE[ammo]
	var color: Color = ROUND_COLOR[ammo] if tint == Color.TRANSPARENT else tint
	var tracer := acquire(parent, origin, direction, speed, hit_damage, source, color,
			clampf(size.x * 30.0, 0.75, 1.85), false, groups, Vector3.ZERO, true, ammo == Round.BUCKSHOT)
	if tracer == null or tracer._pooled:
		return null
	tracer.round_type = ammo
	var powered := ammo == Round.ROCKET or ammo == Round.MISSILE
	tracer._heavy = powered or ammo == Round.SHELL
	if powered:
		tracer._whiz_played = true
		tracer._blast_target = target
	elif ammo == Round.BUCKSHOT:
		tracer.life = 68.0 / speed
	tracer._fit_round(size, powered)
	return tracer


static func get_active_tracers() -> Array:
	return _active_tracers


static func get_cached_air_targets(tree: SceneTree) -> Array:
	if tree == null:
		return []
	var now := Time.get_ticks_msec()
	if now - _air_targets_cache_ms >= 90 or _air_targets_cache.is_empty():
		_air_targets_cache_ms = now
		_air_targets_cache.clear()
		var seen: Dictionary = {}
		for group_name in ["enemy_kamikaze", "air_target"]:
			for raw in tree.get_nodes_in_group(group_name):
				var n := raw as Node3D
				if n == null or not is_instance_valid(n) or not n.is_inside_tree():
					continue
				var nid := n.get_instance_id()
				if seen.has(nid):
					continue
				seen[nid] = true
				_air_targets_cache.append(n)
	return _air_targets_cache


static func prewarm(parent: Node, count: int = 16) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var root := ExplosionScript.vfx_pool_root(parent)
	if root == null:
		return
	_get_shared_visuals(Color(1.0, 0.94, 0.55), 1.0, false, false)
	_get_shared_visuals(Color(1.0, 0.94, 0.68), 0.85, true, false)
	_get_shared_visuals(Color(1.0, 0.86, 0.46), 0.72, true, true)
	while _pool.size() < mini(count, POOL_CAP):
		var tracer := AATracer.new()
		root.add_child(tracer)
		tracer.visible = false
		tracer.set_physics_process(false)
		tracer._pooled = true
		_pool.append(tracer)


func release_to_pool() -> void:
	_active_tracers.erase(self)
	if _pooled:
		return
	for g in _extra_groups:
		if is_in_group(g):
			remove_from_group(g)
	if is_in_group("aa_tracer"):
		remove_from_group("aa_tracer")
	_extra_groups = []
	player_friendly = false
	visible_tracer = true
	is_pellet = false
	_heavy = false
	round_type = Round.DEFAULT
	_blast_target = null
	if _round_body:
		_round_body.hide()
	if _exhaust:
		_exhaust.emitting = false
		_exhaust.hide()
	set_physics_process(false)
	visible = false
	var root: Node = null
	if is_inside_tree():
		root = ExplosionScript.vfx_pool_root(self)
	if root == null or _pool.size() >= POOL_CAP:
		_pool = _pool.filter(func(n) -> bool: return is_instance_valid(n))
	if root == null or _pool.size() >= POOL_CAP:
		queue_free()
		return
	_pooled = true
	if get_parent() != root:
		call_deferred("_deferred_park_in_pool", root)
	_pool.append(self)


func _deferred_park_in_pool(root: Node) -> void:
	if not _pooled or not is_inside_tree():
		return
	if root == null or not is_instance_valid(root) or not root.is_inside_tree():
		return
	if get_parent() != root:
		reparent(root, false)


static func _get_shared_visuals(color: Color, width: float, friendly: bool = false,
		pellet: bool = false) -> Dictionary:
	var key := "%d_%d_%d_%.2f_%d_%d" % [int(round(color.r * 255.0)), int(round(color.g * 255.0)),
			int(round(color.b * 255.0)), width, 1 if friendly else 0, 1 if pellet else 0]
	if _shared_visuals.has(key):
		return _shared_visuals[key]
	var w_scale := clampf(width, 0.75, 1.85)
	# Tapered ballistic spearhead core (CylinderMesh rotated along Z via SurfaceTool)
	var core_cyl := CylinderMesh.new()
	core_cyl.radial_segments = 6
	core_cyl.rings = 1
	if friendly:
		var r_f := (0.011 if pellet else 0.015) * w_scale
		core_cyl.top_radius = r_f * 1.15
		core_cyl.bottom_radius = r_f * 0.18
		core_cyl.height = 1.45 if not pellet else 1.05
	else:
		var r_e := 0.024 * w_scale
		core_cyl.top_radius = r_e * 1.25
		core_cyl.bottom_radius = r_e * 0.15
		core_cyl.height = 1.55 * clampf(w_scale, 0.85, 1.45)
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_c.append_from(core_cyl, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	var core_mesh: Mesh = st_c.commit()

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.albedo_color = color.lerp(Color(1.0, 0.99, 0.94), 0.72 if friendly else 0.52)
	core_mat.emission_enabled = true
	core_mat.emission = color.lerp(Color(1.0, 0.98, 0.88), 0.62 if friendly else 0.42)
	core_mat.emission_energy_multiplier = (8.5 if pellet else 10.8) if friendly else 8.6

	var glow_cyl := CylinderMesh.new()
	glow_cyl.radial_segments = 6
	glow_cyl.rings = 1
	if friendly:
		var rg_f := (0.032 if pellet else 0.044) * w_scale
		glow_cyl.top_radius = rg_f * 1.1
		glow_cyl.bottom_radius = rg_f * 0.12
		glow_cyl.height = 1.85 if not pellet else 1.30
	else:
		var rg_e := 0.062 * w_scale
		glow_cyl.top_radius = rg_e * 1.15
		glow_cyl.bottom_radius = rg_e * 0.12
		glow_cyl.height = 2.05 * clampf(w_scale, 0.85, 1.45)
	var st_g := SurfaceTool.new()
	st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_g.append_from(glow_cyl, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	var glow_mesh: Mesh = st_g.commit()

	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glow_mat.albedo_color = Color(color.r, color.g * 0.82, color.b * 0.38, 0.28 if friendly else 0.26)
	glow_mat.emission_enabled = true
	glow_mat.emission = color
	glow_mat.emission_energy_multiplier = 4.4 if friendly else 3.8

	var entry := {
		"core_mesh": core_mesh,
		"core_mat": core_mat,
		"glow_mesh": glow_mesh,
		"glow_mat": glow_mat,
	}
	_shared_visuals[key] = entry
	return entry


static func _collect_shooter_exclude_rids(root: Node) -> Array[RID]:
	var rids: Array[RID] = []
	if root == null or not is_instance_valid(root):
		return rids
	if root is CollisionObject3D:
		rids.append((root as CollisionObject3D).get_rid())
	for child: CollisionObject3D in root.find_children("*", "CollisionObject3D", true, false):
		rids.append(child.get_rid())
	return rids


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


func setup(origin: Vector3, direction: Vector3, speed: float, hit_damage: float,
		from_shooter: CollisionObject3D, inherit_vel: Vector3 = Vector3.ZERO) -> void:
	global_position = origin
	if direction.length_squared() < 0.0001 or speed < 0.5:
		release_to_pool()
		return
	velocity = direction.normalized() * speed + inherit_vel
	damage = hit_damage
	shooter = from_shooter
	_ray_query.collision_mask = COMBAT_COLLISION_MASK
	_ray_query.collide_with_bodies = true
	_ray_query.collide_with_areas = true
	_ray_query.hit_from_inside = player_friendly
	if shooter != null and is_instance_valid(shooter):
		_ray_query.exclude = _collect_shooter_exclude_rids(shooter)
	else:
		_ray_query.exclude = []
	var flat := direction.normalized()
	if flat.length_squared() > 0.0001 and absf(flat.dot(Vector3.UP)) < 0.985:
		look_at(origin + flat, Vector3.UP)
	elif flat.length_squared() > 0.0001:
		look_at(origin + flat, Vector3.FORWARD)
	var len_scale := 1.0
	if player_friendly:
		len_scale = clampf(speed * 0.0045, 0.40, 0.95) if is_pellet else clampf(speed * 0.016, 1.5, 4.6)
	# Anchor rear tail at origin (weapon muzzle) so tracer extends strictly forward (-Z)
	# instead of protruding backwards through the gun and drone body.
	var core_len := (1.0 if player_friendly else 0.85 * clampf(tracer_width, 0.75, 1.25)) * len_scale
	var glow_len := (1.18 if player_friendly else 0.95 * clampf(tracer_width, 0.75, 1.25)) * len_scale
	if _core != null:
		_core.visible = visible_tracer
		_core.scale = Vector3(1.0, 1.0, len_scale)
		_core.position = Vector3(0.0, 0.0, -0.5 * core_len)
	if _glow != null:
		_glow.visible = visible_tracer
		_glow.scale = Vector3(1.0, 1.0, len_scale)
		_glow.position = Vector3(0.0, 0.0, -0.5 * glow_len)
	reset_physics_interpolation()


## A normalized jacket or finned rocket, shared across calibres. Local +Z
## runs from the nose (the collision point) back to the base.
static func _body_mesh(powered: bool) -> Mesh:
	var key := "missile" if powered else "jacket"
	if _shared_visuals.has(key):
		return _shared_visuals[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jacket := Color("b3b6a4") if powered else Color("db9351")
	var dark := Color("414642")
	var band := Color("ffb62e")
	var rings := [Vector2(0, 0), Vector2(1, 0.22), Vector2(1, 0.29),
			Vector2(1, 0.34), Vector2(1, 0.92), Vector2(0.84, 1), Vector2(0, 1)]
	var colors := [dark if powered else jacket, jacket, band, jacket, dark, dark]
	for i in 8:
		var radial := Vector3.RIGHT.rotated(Vector3.BACK, i * TAU / 8.0)
		var next := radial.rotated(Vector3.BACK, TAU / 8.0)
		for j in colors.size():
			var a: Vector2 = rings[j]
			var b: Vector2 = rings[j + 1]
			var front := Vector3.BACK * a.y
			var rear := Vector3.BACK * b.y
			st.set_color(colors[j])
			if a.x > 0:
				st.add_vertex(front + radial * a.x)
				st.add_vertex(rear + radial * b.x)
				st.add_vertex(front + next * a.x)
			if b.x > 0:
				st.add_vertex(rear + radial * b.x)
				st.add_vertex(rear + next * b.x)
				st.add_vertex(front + next * a.x)
		if powered and i % 2 == 0:
			st.set_color(dark)
			st.add_vertex(radial * 0.9 + Vector3.BACK * 0.65)
			st.add_vertex(radial * 2.25 + Vector3.BACK)
			st.add_vertex(radial * 0.9 + Vector3.BACK)
	st.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.metallic = 0.32
	material.roughness = 0.46
	st.set_material(material)
	var mesh := st.commit()
	_shared_visuals[key] = mesh
	return mesh


func _fit_round(size: Vector3, powered: bool) -> void:
	if is_pellet:
		# One small bright bead per pellet. No long streak or second glow pass.
		if not _shared_visuals.has("buckshot"):
			var bead := SphereMesh.new()
			bead.radial_segments = 6
			bead.rings = 3
			_shared_visuals["buckshot"] = bead
		_core.mesh = _shared_visuals["buckshot"]
		_core.scale = Vector3.ONE * size.y
		_core.position.z = size.x
		_glow.hide()
		return
	if _round_body == null:
		_round_body = MeshInstance3D.new()
		_round_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_round_body)
	_round_body.mesh = _body_mesh(powered)
	_round_body.scale = Vector3(size.x, size.x, size.y)
	_round_body.show()
	var width := 1.85 if powered else (1.1 if _heavy else 0.78)
	_core.scale = Vector3(width, width, size.z / _core.mesh.get_aabb().size.z)
	_glow.scale = Vector3(width, width, size.z * 1.25 / _glow.mesh.get_aabb().size.z)
	_core.position.z = size.y + size.z * 0.5
	_glow.position.z = size.y + size.z * 0.625
	if not powered or DisplayServer.get_name() == "headless":
		return
	if _exhaust == null:
		_exhaust = CPUParticles3D.new()
		_exhaust.mesh = WeaponFxScript._get_smoke_quad()
		_exhaust.local_coords = false
		_exhaust.amount = 32
		_exhaust.lifetime = 0.45
		_exhaust.gravity = Vector3.UP * 0.35
		_exhaust.scale_amount_min = 1.2
		_exhaust.scale_amount_max = 2.1
		_exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])
		fade.colors = PackedColorArray([Color(1, 0.91, 0.68, 0.75), Color(0.72, 0.66, 0.56, 0.54),
				Color(0.60, 0.61, 0.61, 0.16), Color(0.53, 0.54, 0.52, 0)])
		_exhaust.scale_amount_curve = preload("res://scripts/util/particle_profiles.gd").expansion().curve
		_exhaust.color_ramp = fade
		add_child(_exhaust)
	_exhaust.position.z = size.y
	_exhaust.show()
	_exhaust.restart()
	_exhaust.emitting = true


func _ready() -> void:
	var width := maxf(tracer_width, 0.2)
	var vis := _get_shared_visuals(tracer_color, width, player_friendly, is_pellet)
	_core = MeshInstance3D.new()
	_core.mesh = vis["core_mesh"]
	_core.material_override = vis["core_mat"]
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.visible = visible_tracer
	add_child(_core)

	_glow = MeshInstance3D.new()
	_glow.mesh = vis["glow_mesh"]
	_glow.material_override = vis["glow_mat"]
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.visible = visible_tracer
	add_child(_glow)


func _hit_drone(drone: Drone, point: Vector3, amount: float) -> void:
	if amount <= 0.0 or not drone.is_inside_tree():
		return
	var combat := drone.get_parent().get_node_or_null("CombatSystem")
	if combat != null and combat.has_method("damage_drone") \
			and (not combat.has_method("can_take_damage") or combat.can_take_damage()):
		var source := shooter.global_position if is_instance_valid(shooter) else Vector3.ZERO
		combat.call("damage_drone", amount, point, source)


# Heavy impacts use a visual explosion only. Resolve drone splash here so it
# respects cover and spawn protection without damaging the shooter's allies.
func _blast(point: Vector3, normal: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	if not is_instance_valid(_blast_target) or not _blast_target.is_inside_tree():
		return
	var dest := _blast_target.global_position
	var radius := 3.2 if round_type == Round.MISSILE else 2.4
	var distance := point.distance_to(dest)
	if distance >= radius:
		return
	var sight := PhysicsRayQueryParameters3D.create(point + normal * 0.02, dest, 1)
	sight.hit_from_inside = true
	var obstruction := space.intersect_ray(sight)
	if not obstruction.is_empty() and obstruction.collider != _blast_target:
		return
	_hit_drone(_blast_target, point, damage * (1.0 - distance / radius))


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	life -= delta
	if life <= 0.0:
		release_to_pool()
		return
	if not _whiz_played:
		var vp := get_viewport()
		var cam := vp.get_camera_3d() if vp != null else null
		if cam != null and global_position.distance_squared_to(cam.global_position) < 9.5 * 9.5:
			var now := Time.get_ticks_msec()
			if now - _last_whiz_ms >= 160:
				_last_whiz_ms = now
				_whiz_played = true
				CombatSfxScript.play_bullet_whiz(get_parent(), global_position, -9.0)
	var from := global_position
	var to := from + velocity * delta
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		global_position = to
		return
	_ray_query.from = from
	_ray_query.to = to
	var hit: Dictionary = {}
	for _attempt in range(4):
		var cand := w3d.direct_space_state.intersect_ray(_ray_query)
		if cand.is_empty():
			break
		var cand_col = cand.get("collider")
		if player_friendly and cand_col is Drone:
			var skip: Array[RID] = []
			skip.assign(_ray_query.exclude)
			skip.append((cand_col as Drone).get_rid())
			_ray_query.exclude = skip
			continue
		if cand_col is Area3D and not _is_combat_area(cand_col as Area3D):
			var skip_a: Array[RID] = []
			skip_a.assign(_ray_query.exclude)
			skip_a.append((cand_col as Area3D).get_rid())
			_ray_query.exclude = skip_a
			continue
		hit = cand
		break
	# Wait until closest approach so the fuse cannot preempt a direct hit.
	if hit.is_empty() and round_type == Round.MISSILE and is_instance_valid(_blast_target) \
			and _blast_target.is_inside_tree() and (to - _blast_target.global_position).dot(velocity) >= 0.0:
		var nearest := Geometry3D.get_closest_point_to_segment(_blast_target.global_position, from, to)
		if nearest.distance_squared_to(_blast_target.global_position) <= 1.0:
			_blast(nearest, Vector3.ZERO, w3d.direct_space_state)
			ExplosionScript.spawn(get_parent(), nearest, 0.0, 0.0)
			release_to_pool()
			return
	if not hit.is_empty():
		var collider = hit.get("collider")
		if damage > 0.0:
			preload("res://combat/field_breakage.gd").strike(collider, hit.get("shape", -1))
		var point: Vector3 = hit.get("position", to)
		var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
		if hit_normal.is_zero_approx():
			hit_normal = -velocity.normalized()
		var tree := get_tree()
		var scene := tree.current_scene if tree != null else null
		if player_friendly:
			var target := ExplosionScript.damage_owner(collider)
			var result := ExplosionScript.DamageResult.MISS
			if target != null and target != shooter:
				var level := get_parent() if get_parent().has_method("notify_player_impact") else scene
				result = ExplosionScript.apply_hit(target, damage, point, level)
				if result != ExplosionScript.DamageResult.MISS:
					var killed := result == ExplosionScript.DamageResult.DESTROYED
					var sfx_parent: Node = scene if (scene != null and is_instance_valid(scene) and scene.is_inside_tree()) else get_parent()
					if sfx_parent != null and is_instance_valid(sfx_parent) and sfx_parent.is_inside_tree():
						CombatSfxScript.play_hitmarker(sfx_parent, killed, 0.5 if killed else -0.5)
						if sfx_parent.has_method("notify_weapon_hit"):
							sfx_parent.call("notify_weapon_hit", killed)
					elif scene != null and is_instance_valid(scene) and scene.has_method("notify_weapon_hit"):
						scene.call("notify_weapon_hit", killed)
			if scene != null and is_instance_valid(scene) and scene.is_inside_tree():
				ExplosionScript.spark_burst(scene, point, hit_normal)
				WeaponFxScript.spawn_impact_fx(scene, point, hit_normal, result != ExplosionScript.DamageResult.MISS)
		elif collider is Drone:
			_hit_drone(collider, point, damage)
		elif _heavy:
			_blast(point, hit_normal, w3d.direct_space_state)
		elif scene != null and is_instance_valid(scene) and scene.is_inside_tree():
			ExplosionScript.spark_burst(scene, point, hit_normal)
			if not is_pellet:
				WeaponFxScript.spawn_impact_fx(scene, point, hit_normal, false)
		if _heavy and is_instance_valid(get_parent()):
			ExplosionScript.spawn(get_parent(), point, 0.0, 0.0)
		release_to_pool()
		return
	global_position = to


static func clear_level_pools() -> void:
	for n in _pool:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_pool.clear()
	_active_tracers.clear()
	_air_targets_cache.clear()
	_air_targets_cache_ms = -1000


static func clear_caches() -> void:
	clear_level_pools()
	_shared_visuals.clear()
