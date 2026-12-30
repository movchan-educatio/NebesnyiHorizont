## Fast enemy AA tracer. Uses a segment raycast every physics frame so it
## cannot tunnel through the small drone at 130 m/s.
class_name AATracer
extends Node3D

const ExplosionScript = preload("res://combat/explosion.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")
const COMBAT_COLLISION_MASK := 0xFFFFFFFF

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
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			rids.append((cur as CollisionObject3D).get_rid())
		for ch in cur.get_children():
			stack.append(ch)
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


## Use the same swept collision and pool as ordinary tracers. The nose is
## the simulated position; the incandescent tail follows behind the body.
func set_heavy_round(rocket: bool) -> void:
	_heavy = true
	if DisplayServer.get_name() == "headless":
		return
	if _round_body == null:
		_round_body = MeshInstance3D.new()
		var shell := CapsuleMesh.new()
		shell.radial_segments = 8
		shell.rings = 3
		shell.radius = 0.105
		shell.height = 0.65
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color("817258")
		metal.metallic = 0.55
		shell.material = metal
		_round_body.mesh = shell
		_round_body.rotation.x = PI * 0.5
		_round_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_round_body)
	_round_body.show()
	_round_body.scale = Vector3(1.25, 2.0, 1.25) if rocket else Vector3.ONE
	var length := 1.3 if rocket else 0.65
	_round_body.position.z = length * 0.5
	_core.position.z = length + _core.mesh.get_aabb().size.z * 0.5
	_glow.position.z = length + _glow.mesh.get_aabb().size.z * 0.5
	_core.scale = Vector3(2.1, 2.1, 1.0)
	_glow.scale = Vector3(2.6, 2.6, 1.0)
	if not rocket:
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
		_exhaust.position.z = length
		_exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(0.97, 0.86, 0.65, 0.7), Color(0.53, 0.54, 0.52, 0)])
		_exhaust.color_ramp = fade
		add_child(_exhaust)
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
			var level := (collider as Drone).get_parent()
			if is_instance_valid(level):
				var combat := level.get_node_or_null("CombatSystem")
				if combat != null and combat.has_method("damage_drone") \
						and (not combat.has_method("can_take_damage") or combat.can_take_damage()):
					var source_pos := Vector3.ZERO
					if shooter != null and is_instance_valid(shooter) and shooter is Node3D:
						source_pos = (shooter as Node3D).global_position
					combat.call("damage_drone", damage, point, source_pos)
		elif scene != null and is_instance_valid(scene) and scene.is_inside_tree():
			ExplosionScript.spark_burst(scene, point, hit_normal)
			WeaponFxScript.spawn_impact_fx(scene, point, hit_normal, false)
		if _heavy and is_instance_valid(get_parent()):
			# Impact is visual only. The swept hit above owns all HP changes.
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
