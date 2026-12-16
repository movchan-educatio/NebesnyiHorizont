## Reusable explosion: procedural VFX, radius damage, chain reactions and a
## short knockback impulse for the player drone. No external assets required.
class_name Explosion
extends Node3D

const CombatSfxScript = preload("res://combat/sfx.gd")

const BINBUN_GROUND := "res://Assets/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn"
const BINBUN_AIR := "res://Assets/BinbunVFX_Vol2/ExplosionFX/effects/air/vfx_air_explosion_01.tscn"

## Fragmentation reaches further through an airframe than through soil or
## sandbags.  Without this, a bomb that detonated a few metres from a flying
## helicopter or Shahed dealt no damage at all, so the campaign air targets
## could only be hit by a perfect physical contact.
const AIR_TARGET_BLAST_SCALE := 1.45
const AIR_TARGET_BLAST_BONUS := 2.0
const COMBAT_COLLISION_MASK := 0xFFFFFFFF

var radius := 8.0
var damage := 450.0
@export var silent := false
var _damage_pending := true
var _age := 0.0
var _pooled := false
var _skip_build := false
var _fire: GPUParticles3D = null
var _smoke: GPUParticles3D = null
var _flash: MeshInstance3D = null
var _flash_mat: StandardMaterial3D = null
var _light: OmniLight3D = null
var _flash_tween: Tween = null
var _light_tween: Tween = null

const POOL_ROOT_NAME := "_VfxPoolRoot"
const EXPLOSION_POOL_CAP := 16
const SPARK_POOL_CAP := 16
const MAX_ACTIVE_EXPLOSIONS_LOW := 6
const MAX_ACTIVE_EXPLOSIONS_HIGH := 10
const MAX_ACTIVE_COLUMNS_LOW := 6
const MAX_ACTIVE_COLUMNS_HIGH := 10
static var _explosion_pool: Array = []
static var _spark_pool: Array = []
static var _active_explosion_count := 0
static var _active_smoke_list: Array = []
static var _active_fire_list: Array = []
static var _pool_root_ref: Node3D = null
static var _particle_quad_cache: Dictionary = {}
var _counted_active := false


static func _is_low_or_eco() -> bool:
	return QualityManager.get_active_level() == QualityManager.Level.LOW or QualityManager.is_eco_mode()


## Hidden, process-disabled holder for pooled VFX. It lives inside the current
## scene so a scene change frees every pooled node together with the level.
static func vfx_pool_root(from: Node = null) -> Node3D:
	# The pool root lives directly under the SceneTree root (Window), NOT
	# under the current scene. A scene-owned root cannot be created or
	# parked into reliably during change_scene: _exit_tree parking (e.g.
	# DroneWeaponController releasing its muzzle rig) races the incoming
	# scene's setup, add_child fails "busy", and the detached root leaked
	# +2 orphan nodes per map switch (qa_ios_stability_suite). The Window
	# root is never busy once autoloads are up, pooled VFX survive map
	# switches (the point of pooling), and the root dies with the tree.
	var tree: SceneTree = null
	if from != null and is_instance_valid(from) and from.is_inside_tree():
		tree = from.get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	if _pool_root_ref != null and is_instance_valid(_pool_root_ref) \
			and _pool_root_ref.get_parent() == tree.root and _pool_root_ref.is_inside_tree():
		return _pool_root_ref
	var existing := tree.root.get_node_or_null(POOL_ROOT_NAME) as Node3D
	if existing == null:
		existing = Node3D.new()
		existing.name = POOL_ROOT_NAME
		existing.visible = false
		existing.process_mode = Node.PROCESS_MODE_DISABLED
		tree.root.add_child(existing)
		if existing.get_parent() != tree.root:
			existing.free()
			return null
	_pool_root_ref = existing
	return existing


static func _pop_pooled(pool: Array) -> Node:
	while not pool.is_empty():
		var cand = pool.pop_back()
		if cand != null and is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion() \
				and (cand as Node).is_inside_tree():
			return cand as Node
	return null


static func spawn(parent: Node, world_position: Vector3, blast_radius: float = 8.0,
		blast_damage: float = 450.0, is_silent: bool = false) -> Explosion:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var in_phys := Engine.is_in_physics_frame()
	var explosion := _pop_pooled(_explosion_pool) as Explosion
	if explosion != null:
		explosion._pooled = false
		explosion._skip_build = false
		explosion.radius = blast_radius
		explosion.damage = blast_damage
		explosion.silent = is_silent
		explosion._age = 0.0
		explosion._damage_pending = true
		explosion.visible = true
		explosion.set_meta("_pending_world_pos", world_position)
		if in_phys:
			explosion.call_deferred("_attach_deferred", parent, world_position)
		else:
			explosion.reparent(parent, false)
			explosion.global_position = world_position
			explosion.set_physics_process(true)
			explosion.call_deferred("_build_vfx")
		return explosion
	explosion = Explosion.new()
	explosion.radius = blast_radius
	explosion.damage = blast_damage
	explosion.silent = is_silent
	explosion.set_meta("_pending_world_pos", world_position)
	if in_phys:
		parent.call_deferred("add_child", explosion)
	else:
		parent.add_child(explosion)
		explosion.global_position = world_position
	return explosion


func _attach_deferred(parent: Node, world_position: Vector3) -> void:
	if not is_instance_valid(self) or parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		queue_free()
		return
	if get_parent() != parent:
		reparent(parent, false)
	global_position = world_position
	set_physics_process(true)
	_build_vfx()


func _ready() -> void:
	if has_meta("_pending_world_pos"):
		global_position = get_meta("_pending_world_pos") as Vector3
		remove_meta("_pending_world_pos")
	if _skip_build:
		return
	call_deferred("_build_vfx")


func _physics_process(delta: float) -> void:
	_age += delta
	if _damage_pending:
		_damage_pending = false
		_apply_damage()
	if _age > 4.0:
		_release_to_pool()


func _release_to_pool() -> void:
	if _pooled:
		return
	_pooled = true
	if _counted_active:
		_counted_active = false
		_active_explosion_count = maxi(0, _active_explosion_count - 1)
	set_physics_process(false)
	for tw in [_flash_tween, _light_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	for e in [_fire, _smoke]:
		if e != null and is_instance_valid(e):
			e.emitting = false
	if _flash != null and is_instance_valid(_flash):
		_flash.visible = false
	if _light != null and is_instance_valid(_light):
		_light.visible = false
		_light.light_energy = 0.0
	visible = false
	var root := vfx_pool_root(self)
	if root == null:
		queue_free()
		return
	_explosion_pool = _explosion_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if _explosion_pool.size() >= EXPLOSION_POOL_CAP:
		queue_free()
		return
	if get_parent() != root:
		call_deferred("reparent", root, false)
	_explosion_pool.append(self)


static func _resolve_damageable_target(obj: Object) -> Object:
	if obj == null or not is_instance_valid(obj):
		return null
	if obj.has_method("take_damage"):
		return obj
	if obj is Area3D:
		var p := (obj as Area3D).get_parent()
		if p != null and is_instance_valid(p) and p.has_method("take_damage"):
			return p
	return null


static func _is_combat_node(obj: Object) -> bool:
	if obj == null or not is_instance_valid(obj) or not (obj is Node):
		return false
	var n := obj as Node
	for grp in ["combat_target", "enemy_infantry", "enemy_kamikaze", "air_target"]:
		if n.is_in_group(grp):
			return true
	return false


static func _is_target_dead(obj: Object) -> bool:
	if obj == null or not is_instance_valid(obj):
		return true
	if obj is Node and (obj as Node).is_queued_for_deletion():
		return true
	if obj.get("is_destroyed") == true:
		return true
	var ph: Variant = obj.get("phase")
	if ph != null and (int(ph) == 5 or int(ph) == 6):
		return true
	var hp: Variant = obj.get("health")
	if hp != null and float(hp) <= 0.0:
		return true
	return false


func _apply_damage() -> void:
	if damage <= 0.0 or not is_inside_tree():
		return
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return
	var space := w3d.direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = COMBAT_COLLISION_MASK
	query.collide_with_bodies = true
	query.collide_with_areas = true
	var seen: Dictionary = {}
	var any_hit := false
	var any_killed := false
	for hit in space.intersect_shape(query, 256):
		var body := _resolve_damageable_target(hit.get("collider"))
		if body == null or not _is_combat_node(body):
			continue
		var id: int = body.get_instance_id()
		if seen.has(id):
			continue
		var owner_ref: Variant = body.get("landmark")
		if owner_ref is Object and is_instance_valid(owner_ref) and seen.has(owner_ref.get_instance_id()):
			continue
		seen[id] = true
		if owner_ref is Object and is_instance_valid(owner_ref):
			seen[owner_ref.get_instance_id()] = true
		var center: Vector3 = (body as Node3D).global_position + Vector3.UP * 0.8
		var distance := global_position.distance_to(center)
		var falloff := clampf(1.0 - distance / maxf(radius, 0.01), 0.15, 1.0)
		var was_dead := _is_target_dead(body)
		body.take_damage(damage * falloff, global_position)
		if not was_dead:
			any_hit = true
			if _is_target_dead(body):
				any_killed = true
	# Direct distance sweep guarantees infantry/targets near dense geometry
	# still receive splash damage even if physics shape overlap hits saturate.
	var tree := get_tree()
	if tree != null:
		for target in tree.get_nodes_in_group("combat_target"):
			if target == null or not is_instance_valid(target) or not (target is Node3D):
				continue
			if not target.has_method("take_damage"):
				continue
			var id: int = target.get_instance_id()
			if seen.has(id):
				continue
			var owner_ref: Variant = target.get("landmark")
			if owner_ref is Object and is_instance_valid(owner_ref) and seen.has(owner_ref.get_instance_id()):
				continue
			var effective_radius := radius
			if target.is_in_group("air_target"):
				effective_radius = radius * AIR_TARGET_BLAST_SCALE + AIR_TARGET_BLAST_BONUS
			var max_dist := effective_radius + 1.0
			var center: Vector3 = (target as Node3D).global_position + Vector3.UP * 0.8
			var distance := global_position.distance_to(center)
			if distance > max_dist:
				continue
			seen[id] = true
			if owner_ref is Object and is_instance_valid(owner_ref):
				seen[owner_ref.get_instance_id()] = true
			var falloff := clampf(1.0 - distance / maxf(effective_radius, 0.01),
					0.25 if target.is_in_group("air_target") else 0.15, 1.0)
			var t_was_dead := _is_target_dead(target)
			target.take_damage(damage * falloff, global_position)
			if not t_was_dead:
				any_hit = true
				if _is_target_dead(target):
					any_killed = true
		var alert_dist := maxf(radius * 2.4, 24.0)
		for soldier in tree.get_nodes_in_group("enemy_infantry"):
			if soldier == null or not is_instance_valid(soldier) or not (soldier is Node3D):
				continue
			if (soldier as Node3D).global_position.distance_to(global_position) <= alert_dist:
				if soldier.has_method("notify_blast"):
					soldier.call("notify_blast", global_position, alert_dist)
	if damage > 0.0 and any_hit:
		CombatSfxScript.play_target_hit(get_parent(), global_position, any_killed, true)
		var scene := tree.current_scene if tree != null else null
		if scene != null and is_instance_valid(scene) and scene.has_method("notify_weapon_hit"):
			scene.call("notify_weapon_hit", any_killed)
		elif get_parent() != null and is_instance_valid(get_parent()) and get_parent().has_method("notify_weapon_hit"):
			get_parent().call("notify_weapon_hit", any_killed)
	_push_drone()


func _push_drone() -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var scene := tree.current_scene
	if scene == null or not is_instance_valid(scene):
		return
	var drone := scene.get_node_or_null("Drone")
	if not (drone is RigidBody3D):
		return
	var body := drone as RigidBody3D
	var distance := body.global_position.distance_to(global_position)
	var reach := radius * 1.6
	if distance > reach:
		return
	var strength := 5.0 * clampf(1.0 - distance / reach, 0.0, 1.0) * body.mass
	var dir := (body.global_position - global_position).normalized()
	if dir == Vector3.ZERO:
		dir = Vector3.UP
	body.apply_central_impulse((dir + Vector3.UP * 0.35).normalized() * strength)


func _route_last_sfx_bus(parent: Node, bus_name: StringName) -> void:
	if parent == null or not is_instance_valid(parent) or parent.get_child_count() <= 0:
		return
	var p := parent.get_child(parent.get_child_count() - 1)
	if p is AudioStreamPlayer3D or p is AudioStreamPlayer:
		p.set("bus", bus_name)


func _exit_tree() -> void:
	if _counted_active:
		_counted_active = false
		_active_explosion_count = maxi(0, _active_explosion_count - 1)


func _build_vfx() -> void:
	if radius >= 4.0 and not silent and get_parent() != null:
		vfx_burst(get_parent(), global_position, clampf(radius * 0.14, 0.72, 1.75), global_position.y > 4.5)
	if not is_inside_tree():
		return
	var low_or_eco := _is_low_or_eco()
	var max_active := MAX_ACTIVE_EXPLOSIONS_LOW if low_or_eco else MAX_ACTIVE_EXPLOSIONS_HIGH
	var allow_vfx := (_active_explosion_count < max_active)
	if allow_vfx and not _counted_active:
		_counted_active = true
		_active_explosion_count += 1
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else get_parent()
	if scene != null and is_instance_valid(scene):
		var living := scene.get_node_or_null("LivingWorld")
		if living != null and living.has_method("notify_blast"):
			living.call("notify_blast", global_position)
		if damage > 0.0 and scene.has_method("add_camera_trauma"):
			var player_drone := scene.get_node_or_null("Drone") as Node3D
			if player_drone != null and is_instance_valid(player_drone):
				var dist := player_drone.global_position.distance_to(global_position)
				if dist < 55.0:
					scene.call("add_camera_trauma", clampf((1.0 - dist / 55.0) * 0.55, 0.08, 0.55))
	if DisplayServer.get_name() == "headless":
		return
	var p := get_parent()
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return
	var is_real_blast := damage > 0.0
	var is_heavy_blast := radius >= 9.0 or damage >= 800.0
	if not silent:
		CombatSfxScript.play_boom(p, global_position,
				1.5 if is_real_blast else -1.5,
				is_real_blast,
				is_heavy_blast if is_real_blast else false)
		_route_last_sfx_bus(p, &"Combat")
	if not allow_vfx:
		return
	if damage > 0.0:
		# A delayed, quieter tail makes the blast read as a real pressure wave
		# rather than a single dry sample.  Ambient explosions skip it to keep
		# the horizon mix clean.
		var tail_parent_ref: WeakRef = weakref(p)
		var tail_pos := global_position
		var tail := Timer.new()
		tail.one_shot = true
		tail.wait_time = 0.32
		p.add_child(tail)
		tail.timeout.connect(func() -> void:
			var tp := tail_parent_ref.get_ref() as Node
			if tp != null and is_instance_valid(tp) and tp.is_inside_tree():
				if not silent:
					CombatSfxScript.play_boom(tp, tail_pos, -13.0)
					_route_last_sfx_bus(tp, &"Combat")
			if is_instance_valid(tail):
				tail.queue_free())
		tail.start()
	var true_ground_y := _resolve_ground_y(global_position)
	var is_aerial := (global_position.y - true_ground_y) > 6.0
	var dfx = load("res://combat/destruction_fx.gd")
	var blast_scale := clampf(radius / 8.0, 0.45, 1.75) if damage > 0.0 else clampf(radius / 10.0, 0.38, 0.95)
	if dfx != null:
		dfx.spawn_multiphase_explosion(p, global_position, blast_scale,
				global_position.y if is_aerial else true_ground_y, is_aerial)
	else:
		_spawn_flash()
		if not low_or_eco:
			_spawn_light()
	_spawn_flash()
	if not low_or_eco:
		_spawn_light()
	_spawn_crater()


func _resolve_ground_y(pos: Vector3) -> float:
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
				pos + Vector3.UP * 1.0,
				pos + Vector3.DOWN * 80.0)
		q.collision_mask = 1
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return (hit["position"] as Vector3).y
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene != null and scene.has_method("_find_ground_y"):
		return float(scene.call("_find_ground_y", pos.x, pos.z))
	var p := get_parent()
	if p != null and p.has_method("_find_ground_y"):
		return float(p.call("_find_ground_y", pos.x, pos.z))
	return pos.y - 0.5


static var _crater_texture: GradientTexture2D = null
static var _crater_clod_mat: StandardMaterial3D = null
static var _flash_quad_cache: QuadMesh = null
static var _radial_tex_cache: GradientTexture2D = null
static var _soft_tex_cache: GradientTexture2D = null


static func clear_level_pools() -> void:
	for node in _explosion_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_explosion_pool.clear()
	for node in _spark_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_spark_pool.clear()
	_active_smoke_list.clear()
	_active_fire_list.clear()
	_active_explosion_count = 0
	_pool_root_ref = null


static func clear_caches() -> void:
	clear_level_pools()
	_particle_quad_cache.clear()
	_crater_texture = null
	_crater_clod_mat = null
	_flash_quad_cache = null
	_radial_tex_cache = null
	_soft_tex_cache = null


static func _ensure_crater_texture() -> GradientTexture2D:
	if _crater_texture == null:
		# Built-in radial gradient instead of a per-pixel image loop: the old
		# 16k set_pixel loop caused a one-second hitch on the first impact.
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.55, 0.88, 1.0])
		grad.colors = PackedColorArray([
			Color(0.020, 0.017, 0.013, 0.96),
			Color(0.055, 0.043, 0.031, 0.80),
			Color(0.120, 0.095, 0.065, 0.35),
			Color(0.20, 0.16, 0.11, 0.0),
		])
		_crater_texture = GradientTexture2D.new()
		_crater_texture.gradient = grad
		_crater_texture.width = 64
		_crater_texture.height = 64
		_crater_texture.fill = GradientTexture2D.FILL_RADIAL
		_crater_texture.fill_from = Vector2(0.5, 0.5)
		_crater_texture.fill_to = Vector2(1.0, 0.5)
	return _crater_texture


static func _get_crater_clod_mat() -> StandardMaterial3D:
	if _crater_clod_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.09, 0.075, 0.055)
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.20
		_crater_clod_mat = mat
	return _crater_clod_mat


static func _get_flash_quad() -> QuadMesh:
	if _flash_quad_cache == null:
		var q := QuadMesh.new()
		q.size = Vector2(2.0, 2.0)
		_flash_quad_cache = q
	return _flash_quad_cache


static func prewarm(parent: Node = null) -> void:
	_ensure_crater_texture()
	_get_crater_clod_mat()
	_get_flash_quad()
	_radial_texture()
	_soft_texture()
	_particle_quad(0.95, Color(1.0, 0.55, 0.15), true)
	_particle_quad(1.7, Color(0.5, 0.5, 0.5), false)
	_particle_quad(0.35, Color(1.0, 0.7, 0.2), true)
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var root := vfx_pool_root(parent)
	if root == null:
		return
	while _explosion_pool.size() < 2:
		var e := Explosion.new()
		e._skip_build = true
		e._pooled = true
		root.add_child(e)
		e.set_physics_process(false)
		e.visible = false
		e._spawn_fire()
		e._spawn_smoke()
		e._fire.emitting = false
		e._smoke.emitting = false
		_explosion_pool.append(e)
	while _spark_pool.size() < 4:
		var s := _make_sparks()
		root.add_child(s)
		s.emitting = false
		s.visible = false
		_spark_pool.append(s)


## Ground bursts leave a scorch decal, a dark crater disc and a ring of dirt
## clods.  This is a visual crater (the terrain mesh is not carved) but from an
## FPV camera it reads exactly like a fresh impact hole.
func _spawn_crater() -> void:
	if damage <= 0.0 or not is_inside_tree():
		return  # ambient battle noise: no decal spam on the horizon
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null and cam.global_position.distance_to(global_position) > 180.0:
		return
	var w3d := get_world_3d()
	var space := w3d.direct_space_state if w3d != null else null
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 40.0,
			global_position + Vector3.DOWN * 40.0)
	query.collision_mask = 1
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var ground: Vector3 = hit["position"]
	if absf(ground.y - global_position.y) > 5.0:
		return  # airborne burst, no ground crater
	var crater_r := clampf(radius * 0.95, 3.0, 24.0)
	var parent_node := get_parent()
	if parent_node == null or not is_instance_valid(parent_node):
		return
	var decal := Decal.new()
	decal.texture_albedo = _ensure_crater_texture()
	decal.size = Vector3(crater_r * 2.1, 4.5, crater_r * 2.1)
	decal.cull_mask = 1
	decal.albedo_mix = 0.55
	decal.upper_fade = 0.45
	decal.lower_fade = 0.35
	parent_node.add_child(decal)
	decal.global_position = Vector3(ground.x, ground.y + 1.5, ground.z)
	_free_after(decal, 75.0)
	# Keep ground clods parented under parent_node directly on the terrain
	# (never as children of the elevated decal) and clean them up quickly.
	var mat := _get_crater_clod_mat()
	var clods_root := Node3D.new()
	clods_root.name = "CraterClods"
	parent_node.add_child(clods_root)
	clods_root.global_position = Vector3.ZERO
	var low_q := _is_low_or_eco()
	var clod_count := 3 if low_q else 7
	for i in range(clod_count):
		var a := TAU * float(i) / float(clod_count) + randf() * 0.4
		var dist := crater_r * randf_range(0.45, 0.85)
		var cx := ground.x + cos(a) * dist
		var cz := ground.z + sin(a) * dist
		var clod_y := ground.y
		if not low_q:
			var cq := PhysicsRayQueryParameters3D.create(
					Vector3(cx, ground.y + 3.0, cz),
					Vector3(cx, ground.y - 3.0, cz))
			cq.collision_mask = 1
			var chit := space.intersect_ray(cq)
			if not chit.is_empty():
				clod_y = (chit["position"] as Vector3).y
		var h := randf_range(0.08, 0.25)
		var clod := MeshInstance3D.new()
		var w := randf_range(0.12, 0.42)
		var d := randf_range(0.12, 0.42)
		clod.mesh = DestructionFx.debris_mesh()
		clod.scale = Vector3(w / 0.34, h / 0.22, d / 0.28)
		clod.material_override = mat
		clod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clods_root.add_child(clod)
		clod.global_position = Vector3(cx, clod_y + h * 0.35, cz)
		clod.rotation.y = randf() * TAU
	_free_after(clods_root, 3.0)


## Instantiates the authored "BinbunVFX" explosion at a world position. The scene
## autoplays and removes itself.
static var _active_binbun_vfx: Array = []
const MAX_ACTIVE_BINBUN_VFX := 5

static func vfx_burst(parent: Node, world_position: Vector3, size: float = 1.0,
		airborne: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or parent == null \
			or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	for i in range(_active_binbun_vfx.size() - 1, -1, -1):
		if not is_instance_valid(_active_binbun_vfx[i]):
			_active_binbun_vfx.remove_at(i)
	if _active_binbun_vfx.size() >= MAX_ACTIVE_BINBUN_VFX:
		return
	var path := BINBUN_AIR if airborne else BINBUN_GROUND
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var fx := packed.instantiate() as Node3D
	if fx == null:
		return
	# The authored effect autoplays, but its default `one_shot` is false, which
	# makes it restart forever. Force a single blast and let it self-clean.
	fx.set("one_shot", true)
	parent.add_child(fx)
	_active_binbun_vfx.append(fx)
	fx.global_position = world_position
	fx.scale = Vector3.ONE * clampf(size, 0.5, 2.5)
	if fx.has_signal("finished"):
		fx.connect("finished", fx.queue_free)
	_free_after(fx, 6.0)


func _spawn_fire() -> void:
	if _fire != null and is_instance_valid(_fire):
		_fire.visible = true
		_fire.restart()
		_fire.emitting = true
		return
	var fire := GPUParticles3D.new()
	fire.amount = 72
	fire.lifetime = 0.9
	fire.one_shot = true
	fire.explosiveness = 0.95
	fire.emitting = true
	fire.visibility_aabb = AABB(Vector3(-35, -35, -35), Vector3(70, 70, 70))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.4
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = 4.0
	process.initial_velocity_max = 15.0
	process.gravity = Vector3(0.0, -7.0, 0.0)
	process.damping_min = 2.0
	process.damping_max = 4.0
	process.scale_min = 0.4
	process.scale_max = 1.35
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.color_ramp = _ramp(Color(1.0, 0.92, 0.55, 1.0), Color(1.0, 0.35, 0.05, 0.85),
			Color(0.35, 0.08, 0.02, 0.0))
	fire.process_material = process
	fire.draw_pass_1 = _particle_quad(0.95, Color(1.0, 0.55, 0.15), true)
	add_child(fire)
	_fire = fire


func _spawn_smoke() -> void:
	if _smoke != null and is_instance_valid(_smoke):
		_smoke.visible = true
		_smoke.restart()
		_smoke.emitting = true
		return
	var smoke := GPUParticles3D.new()
	smoke.amount = 46
	smoke.lifetime = 3.2
	smoke.one_shot = true
	smoke.explosiveness = 0.8
	smoke.emitting = true
	smoke.visibility_aabb = AABB(Vector3(-45, -20, -45), Vector3(90, 70, 90))
	var wind := _scene_wind(self)
	var wind_speed := wind.length()
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.8
	process.direction = (Vector3.UP + wind * 0.14).normalized()
	process.spread = 80.0
	process.initial_velocity_min = 1.5 + wind_speed * 0.25
	process.initial_velocity_max = 5.0 + wind_speed * 0.45
	process.gravity = Vector3(0.0, 0.8, 0.0) + wind * 0.45
	process.damping_min = 1.0
	process.damping_max = 2.0
	process.scale_min = 1.2
	process.scale_max = 3.6
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.color_ramp = _ramp(Color(0.30, 0.28, 0.25, 0.65), Color(0.12, 0.11, 0.10, 0.35),
			Color(0.05, 0.05, 0.05, 0.0))
	smoke.process_material = process
	smoke.draw_pass_1 = _particle_quad(1.7, Color(0.5, 0.5, 0.5), false)
	add_child(smoke)
	_smoke = smoke


func _spawn_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	if _flash == null or not is_instance_valid(_flash):
		_flash = MeshInstance3D.new()
		_flash.mesh = _get_flash_quad()
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_flash_mat.billboard_keep_scale = true
		_flash_mat.albedo_texture = _radial_texture()
		_flash_mat.emission_enabled = true
		_flash_mat.emission = Color(1.0, 0.5, 0.12)
		_flash_mat.emission_energy_multiplier = 3.0
		_flash.material_override = _flash_mat
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)
	var flash := _flash
	var material := _flash_mat
	material.albedo_color = Color(1.0, 0.95, 0.78, 1.0)
	flash.scale = Vector3.ONE * 0.7
	flash.visible = true
	var tween := create_tween().set_parallel(true)
	_flash_tween = tween
	tween.tween_property(flash, "scale", Vector3.ONE * radius * 0.8, 0.28) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color", Color(1.0, 0.35, 0.08, 0.0), 0.38)
	tween.chain().tween_callback(flash.hide)


func _spawn_light() -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	if _light == null or not is_instance_valid(_light):
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.6, 0.25)
		_light.shadow_enabled = false
		add_child(_light)
	var light := _light
	light.visible = true
	light.light_energy = 10.0
	light.omni_range = radius * 2.6
	var tween := create_tween()
	_light_tween = tween
	tween.tween_property(light, "light_energy", 0.0, 0.45)
	tween.tween_callback(light.hide)


## Persistent smoke column for a destroyed target / burning wreck.
static func smoke_column(parent: Node, world_position: Vector3, duration: float = 26.0) -> void:
	if DisplayServer.get_name() == "headless" or parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	_active_smoke_list = _active_smoke_list.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	var col_cap := MAX_ACTIVE_COLUMNS_LOW if _is_low_or_eco() else MAX_ACTIVE_COLUMNS_HIGH
	while _active_smoke_list.size() >= col_cap:
		var oldest := _active_smoke_list.pop_front() as Node
		if oldest != null and is_instance_valid(oldest):
			oldest.queue_free()
	var smoke := GPUParticles3D.new()
	smoke.amount = 14 if _is_low_or_eco() else 20
	smoke.lifetime = 3.8
	smoke.emitting = true
	smoke.visibility_aabb = AABB(Vector3(-35, -5, -35), Vector3(70, 65, 70))
	var wind := _scene_wind(parent)
	var wind_speed := wind.length()
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.5
	process.direction = (Vector3.UP + wind * 0.18).normalized()
	process.spread = 10.0
	process.initial_velocity_min = 1.0 + wind_speed * 0.22
	process.initial_velocity_max = 2.8 + wind_speed * 0.42
	process.gravity = Vector3(0.0, 0.6, 0.0) + wind * 0.45
	process.scale_min = 1.4
	process.scale_max = 3.2
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.color_ramp = _ramp(Color(0.10, 0.10, 0.10, 0.55), Color(0.22, 0.21, 0.20, 0.35),
			Color(0.35, 0.34, 0.32, 0.0))
	smoke.process_material = process
	smoke.draw_pass_1 = _particle_quad(1.8, Color(0.5, 0.5, 0.5), false)
	parent.add_child(smoke)
	smoke.global_position = world_position
	_active_smoke_list.append(smoke)
	_free_after(smoke, duration)


## Short flames on a wreck, removed after `duration` seconds.
static func fire_column(parent: Node, world_position: Vector3, duration: float = 7.0) -> void:
	if DisplayServer.get_name() == "headless" or parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	_active_fire_list = _active_fire_list.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	var col_cap := MAX_ACTIVE_COLUMNS_LOW if _is_low_or_eco() else MAX_ACTIVE_COLUMNS_HIGH
	while _active_fire_list.size() >= col_cap:
		var oldest := _active_fire_list.pop_front() as Node
		if oldest != null and is_instance_valid(oldest):
			oldest.queue_free()
	var fire := GPUParticles3D.new()
	fire.amount = 10 if _is_low_or_eco() else 14
	fire.lifetime = 1.0
	fire.emitting = true
	fire.visibility_aabb = AABB(Vector3(-10, -5, -10), Vector3(20, 20, 20))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.7
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 1.2
	process.initial_velocity_max = 2.6
	process.gravity = Vector3(0.0, 0.4, 0.0)
	process.scale_min = 0.7
	process.scale_max = 1.7
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.color_ramp = _ramp(Color(1.0, 0.9, 0.5, 0.9), Color(1.0, 0.4, 0.05, 0.6),
			Color(0.3, 0.05, 0.0, 0.0))
	fire.process_material = process
	fire.draw_pass_1 = _particle_quad(0.9, Color(1.0, 0.5, 0.12), true)
	parent.add_child(fire)
	fire.global_position = world_position
	_active_fire_list.append(fire)
	_free_after(fire, duration)


## Small hit spark burst (used when a target is damaged but survives).
static func _make_sparks() -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.amount = 12
	sparks.lifetime = 0.45
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 100.0
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 6.0
	process.gravity = Vector3(0.0, -9.0, 0.0)
	process.scale_min = 0.3
	process.scale_max = 0.7
	process.color_ramp = _ramp(Color(1.0, 0.95, 0.6, 1.0), Color(1.0, 0.5, 0.1, 0.8),
			Color(0.4, 0.1, 0.0, 0.0))
	sparks.process_material = process
	sparks.draw_pass_1 = _particle_quad(0.35, Color(1.0, 0.7, 0.2), true)
	return sparks


static func spark_burst(parent: Node, world_position: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or parent == null \
			or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var tree := parent.get_tree()
	if tree == null:
		return
	var sparks := _pop_pooled(_spark_pool) as GPUParticles3D
	if sparks != null:
		sparks.reparent(parent, false)
		sparks.visible = true
		sparks.global_position = world_position
		sparks.restart()
		sparks.emitting = true
	else:
		sparks = _make_sparks()
		sparks.emitting = true
		parent.add_child(sparks)
		sparks.global_position = world_position
	var gen := int(sparks.get_meta("spark_gen", 0)) + 1
	sparks.set_meta("spark_gen", gen)
	var sparks_id := sparks.get_instance_id()
	tree.create_timer(1.2).timeout.connect(func() -> void:
		var sparks_node := instance_from_id(sparks_id) as GPUParticles3D
		if sparks_node != null and int(sparks_node.get_meta("spark_gen", 0)) == gen:
			_release_sparks(sparks_node))


static func _release_sparks(sparks: GPUParticles3D) -> void:
	if not is_instance_valid(sparks):
		return
	sparks.emitting = false
	sparks.visible = false
	var root := vfx_pool_root(sparks) if sparks.is_inside_tree() else null
	_spark_pool = _spark_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if root == null or _spark_pool.size() >= SPARK_POOL_CAP:
		sparks.queue_free()
		return
	var rel_gen := int(sparks.get_meta("spark_gen", 0))
	if sparks.get_parent() != root:
		var sid := sparks.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var sn := instance_from_id(sid) as Node
			var rn := instance_from_id(rid) as Node
			if sn != null and rn != null and sn.is_inside_tree() and rn.is_inside_tree() and int(sn.get_meta("spark_gen", 0)) == rel_gen and sn.get_parent() != rn:
				sn.reparent(rn, false)).call_deferred()
	_spark_pool.append(sparks)


static func _scene_wind(node: Node) -> Vector3:
	var tree: SceneTree = null
	if node != null and node.is_inside_tree():
		tree = node.get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	var raw: Variant = null
	if tree != null and tree.current_scene != null:
		raw = tree.current_scene.get("_current_wind_vector")
	if not (raw is Vector3) and node != null:
		raw = node.get("_current_wind_vector")
	if raw is Vector3:
		var w := raw as Vector3
		return Vector3(w.x, 0.0, w.z)
	return Vector3.ZERO


static func _free_after(node: Node, seconds: float) -> void:
	var timer := Timer.new()
	timer.wait_time = maxf(seconds, 0.1)
	timer.one_shot = true
	timer.autostart = true
	node.add_child(timer)
	timer.timeout.connect(node.queue_free)


static func _soft_texture() -> GradientTexture2D:
	if _soft_tex_cache != null:
		return _soft_tex_cache
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.4, 0.75, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0.8),
		Color(1, 1, 1, 0.3),
		Color(1, 1, 1, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_soft_tex_cache = texture
	return _soft_tex_cache


static func _radial_texture() -> GradientTexture2D:
	if _radial_tex_cache != null:
		return _radial_tex_cache
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 0.98, 0.86, 1.0),
		Color(1.0, 0.72, 0.26, 0.88),
		Color(0.95, 0.28, 0.04, 0.32),
		Color(0.3, 0.05, 0.0, 0.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	_radial_tex_cache = texture
	return _radial_tex_cache


static func _particle_quad(size: float, color: Color, additive: bool) -> QuadMesh:
	var key := "%.3f_%d_%d_%d_%d_%d" % [size, int(round(color.r * 255.0)),
			int(round(color.g * 255.0)), int(round(color.b * 255.0)),
			int(round(color.a * 255.0)), 1 if additive else 0]
	if _particle_quad_cache.has(key):
		return _particle_quad_cache[key] as QuadMesh
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_texture()
	material.albedo_color = color
	if additive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.0
	quad.material = material
	_particle_quad_cache[key] = quad
	return quad


static func _ramp(a: Color, b: Color, c: Color) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([a, b, c])
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture
