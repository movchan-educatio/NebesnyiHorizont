## Reusable explosion: procedural VFX, radius damage, chain reactions and a
## short knockback impulse for the player drone. No external assets required.
class_name Explosion
extends Node3D

const CombatSfxScript = preload("res://combat/sfx.gd")
const SHOCKWAVE_RING_SHADER: Shader = preload("res://shaders/shockwave_ring.gdshader")

const BINBUN_GROUND := "res://Assets/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn"
const BINBUN_AIR := "res://Assets/BinbunVFX_Vol2/ExplosionFX/effects/air/vfx_air_explosion_01.tscn"

## Fragmentation reaches further through an airframe than through soil or
## sandbags.  Without this, a bomb that detonated a few metres from a flying
## helicopter or Shahed dealt no damage at all, so the campaign air targets
## could only be hit by a perfect physical contact.
const AIR_TARGET_BLAST_SCALE := 1.45
const AIR_TARGET_BLAST_BONUS := 2.0
enum DamageResult { MISS, HIT, DESTROYED }

var direct_target: Node3D
var payload_strike := false
var rocket_strike := false

var radius := 8.0
var damage := 450.0
@export var silent := false
signal damage_resolved(hit: bool, destroyed: bool)

var _damage_pending := true
var _age := 0.0
var _pooled := false
var _skip_build := false
var _fire: GPUParticles3D = null
var _smoke: GPUParticles3D = null
var _sparks: GPUParticles3D = null
var _flash: MeshInstance3D = null
var _flash_mat: StandardMaterial3D = null
var _light: OmniLight3D = null
var _shock_ring: MeshInstance3D = null
var _shock_mat: ShaderMaterial = null
var _debris_mmi: MultiMeshInstance3D = null
var _debris_active := false
var _debris_age := 0.0
var _debris_local_ground_y := -1.0
var _debris_pos := PackedVector3Array()
var _debris_vel := PackedVector3Array()
var _debris_rot := PackedVector3Array()
var _debris_spin := PackedVector3Array()
var _debris_scale := PackedFloat32Array()
var _debris_shape := PackedVector3Array()
var _flash_tween: Tween = null
var _light_tween: Tween = null
var _shock_tween: Tween = null
var _light_counted := false

const POOL_ROOT_NAME := "_VfxPoolRoot"
const EXPLOSION_POOL_CAP := 16
const SPARK_POOL_CAP := 16
const SMOKE_COLUMN_POOL_CAP := 10
const CRATER_POOL_CAP_LOW := 10
const CRATER_POOL_CAP_HIGH := 16
const MAX_ACTIVE_EXPLOSIONS_LOW := 6
const MAX_ACTIVE_EXPLOSIONS_HIGH := 10
const MAX_ACTIVE_FLASH_LIGHTS_LOW := 2
const MAX_ACTIVE_FLASH_LIGHTS_HIGH := 3
const MAX_ACTIVE_COLUMNS_LOW := 6
const MAX_ACTIVE_COLUMNS_HIGH := 10
static var _explosion_pool: Array = []
static var _spark_pool: Array = []
static var _smoke_column_pool: Array = []
static var _crater_pool: Array = []
static var _active_craters: Array = []
static var _clods_pool: Array = []
static var _active_clods: Array = []
static var _active_explosion_count := 0
static var _active_flash_lights := 0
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
		explosion.direct_target = null
		explosion.payload_strike = false
		explosion.rocket_strike = false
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
	if _debris_active:
		_step_debris(delta)
	if _age > 4.0:
		_release_to_pool()


func _release_light_slot() -> void:
	if _light_counted:
		_light_counted = false
		_active_flash_lights = maxi(0, _active_flash_lights - 1)


func _release_to_pool() -> void:
	if _pooled:
		return
	_pooled = true
	if _counted_active:
		_counted_active = false
		_active_explosion_count = maxi(0, _active_explosion_count - 1)
	_release_light_slot()
	set_physics_process(false)
	for tw in [_flash_tween, _light_tween, _shock_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	_flash_tween = null
	_light_tween = null
	_shock_tween = null
	for e in [_fire, _smoke, _sparks]:
		if e != null and is_instance_valid(e):
			e.emitting = false
	if _flash != null and is_instance_valid(_flash):
		_flash.visible = false
	if _light != null and is_instance_valid(_light):
		_light.visible = false
		_light.light_energy = 0.0
	if _shock_ring != null and is_instance_valid(_shock_ring):
		_shock_ring.visible = false
	if _debris_mmi != null and is_instance_valid(_debris_mmi):
		_debris_mmi.visible = false
	_debris_active = false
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


static func damage_owner(obj: Object) -> Node3D:
	if not is_instance_valid(obj) or not obj is Node3D:
		return null
	if obj is Area3D and not obj.has_method("take_damage"):
		obj = obj.get_parent()
	if not is_instance_valid(obj) or not obj.has_method("take_damage"):
		return null
	var landmark: Variant = obj.get("landmark")
	return landmark if is_instance_valid(landmark) else obj


static func _is_target_dead(obj: Object) -> bool:
	return not is_instance_valid(obj) or obj.is_queued_for_deletion() \
			or obj.get("is_destroyed") == true or obj.get("health") == null or obj.health <= 0.0


## Only an actual HP transition produces a hit. Armor, immunity and proxies
## are resolved by the same entity that emits the destruction signal.
static func apply_hit(target: Node3D, amount: float, point: Vector3, player_level: Node = null) -> DamageResult:
	if amount <= 0.0 or not is_finite(amount) or _is_target_dead(target):
		return DamageResult.MISS
	var before: float = target.health
	target.take_damage(amount, point)
	if target.health >= before:
		return DamageResult.MISS
	var destroyed: bool = target.health <= 0.0
	if is_instance_valid(player_level) and player_level.has_method("notify_player_impact"):
		player_level.call("notify_player_impact", target, destroyed)
	return DamageResult.DESTROYED if destroyed else DamageResult.HIT


func _apply_damage() -> void:
	if not is_inside_tree():
		return
	if damage <= 0.0 or not is_finite(damage):
		damage_resolved.emit(false, false)
		return
	var tree := get_tree()
	preload("res://combat/field_breakage.gd").blast(self, radius)
	var any_hit := false
	var any_killed := false
	var any_wounded := false
	var receiver := get_parent()
	if not receiver.has_method("notify_weapon_hit"):
		receiver = tree.current_scene
	var player_level := receiver if payload_strike or rocket_strike else null
	# The combat group contains HP owners and collider proxies. Iterate owners
	# once, independent of the number of overlapping physics shapes.
	for target in tree.get_nodes_in_group("combat_target"):
		if not target is Node3D or not target.is_inside_tree() or target.get_world_3d() != get_world_3d() \
				or target.get("landmark") != null or _is_target_dead(target):
			continue
		var amount := damage
		if target != direct_target:
			var reach := radius
			if target.is_in_group("air_target"):
				reach = radius * AIR_TARGET_BLAST_SCALE + AIR_TARGET_BLAST_BONUS
			var distance := global_position.distance_to(target.global_position + Vector3.UP * 0.8)
			if radius <= 0.0 or distance >= reach:
				continue
			amount *= 1.0 - distance / reach
		var result := apply_hit(target, amount, global_position, player_level)
		any_hit = any_hit or result != DamageResult.MISS
		any_killed = any_killed or result == DamageResult.DESTROYED
		any_wounded = any_wounded or result == DamageResult.HIT
	if tree != null:
		var alert_dist := maxf(radius * 2.4, 24.0)
		for soldier in tree.get_nodes_in_group("enemy_infantry"):
			if soldier == null or not is_instance_valid(soldier) or not (soldier is Node3D):
				continue
			if (soldier as Node3D).global_position.distance_to(global_position) <= alert_dist:
				if soldier.has_method("notify_blast"):
					soldier.call("notify_blast", global_position, alert_dist)
	if any_hit:
		CombatSfxScript.play_target_hit(get_parent(), global_position, any_killed, true)
		if is_instance_valid(receiver) and receiver.has_method("notify_weapon_hit"):
			receiver.call("notify_weapon_hit", any_killed, any_wounded, payload_strike)
	damage_resolved.emit(any_hit, any_killed)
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
	if reach <= 0.0 or distance >= reach:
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
	_release_light_slot()


func _build_vfx() -> void:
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
	var is_aerial := (global_position.y - true_ground_y) > 5.0
	_spawn_flash()
	_spawn_light()
	_spawn_fire()
	_spawn_smoke()
	_spawn_blast_sparks()
	_spawn_shockwave_ring(true_ground_y, is_aerial)
	_spawn_debris(true_ground_y)
	_spawn_crater()
	if damage > 0.0 and radius >= 5.0 and not is_aerial:
		smoke_column(p, Vector3(global_position.x, true_ground_y + 0.4, global_position.z), 16.0)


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
static var _crater_scorch_tex_cache: ImageTexture = null
static var _smoke_puff_tex_cache: ImageTexture = null
static var _crater_clod_mat: StandardMaterial3D = null
static var _flash_quad_cache: QuadMesh = null
static var _shock_plane_cache: PlaneMesh = null
static var _smoke_col_quad_cache: QuadMesh = null
static var _spark_streak_quad_cache: QuadMesh = null
static var _blast_spark_quad_cache: QuadMesh = null
static var _fire_puff_quad_cache: QuadMesh = null
static var _smoke_puff_quad_cache: QuadMesh = null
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
	for node in _smoke_column_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_smoke_column_pool.clear()
	for node in _active_smoke_list:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_active_smoke_list.clear()
	for node in _active_fire_list:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_active_fire_list.clear()
	for node in _crater_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_crater_pool.clear()
	for node in _active_craters:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_active_craters.clear()
	for node in _clods_pool:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_clods_pool.clear()
	for node in _active_clods:
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_active_clods.clear()
	_active_explosion_count = 0
	_active_flash_lights = 0
	_pool_root_ref = null


static func clear_caches() -> void:
	clear_level_pools()
	_particle_quad_cache.clear()
	_crater_texture = null
	_crater_scorch_tex_cache = null
	_smoke_puff_tex_cache = null
	_crater_clod_mat = null
	_flash_quad_cache = null
	_shock_plane_cache = null
	_smoke_col_quad_cache = null
	_spark_streak_quad_cache = null
	_blast_spark_quad_cache = null
	_fire_puff_quad_cache = null
	_smoke_puff_quad_cache = null
	_radial_tex_cache = null
	_soft_tex_cache = null


static func _smoke_puff_texture() -> ImageTexture:
	if _smoke_puff_tex_cache != null:
		return _smoke_puff_tex_cache
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	var noise := FastNoiseLite.new()
	noise.seed = 64137
	noise.frequency = 0.093
	noise.fractal_octaves = 3
	for y in range(size):
		for x in range(size):
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5)) / half - Vector2.ONE
			var r := uv.length()
			var n := noise.get_noise_2d(x, y)
			var density := 1.0 - smoothstep(0.08, 0.96, r + n * 0.24)
			var alpha := density * (0.78 + n * 0.22) * (1.0 - smoothstep(0.78, 0.98, r))
			var shade := 0.85 + 0.12 * n - 0.09 * uv.y
			img.set_pixel(x, y, Color(shade, shade, shade, alpha))
	img.generate_mipmaps()
	_smoke_puff_tex_cache = ImageTexture.create_from_image(img)
	return _smoke_puff_tex_cache


static func _ensure_crater_texture() -> Texture2D:
	if _crater_scorch_tex_cache != null:
		return _crater_scorch_tex_cache
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 91307
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			if r >= 1.0:
				img.set_pixel(x, y, Color(0.08, 0.07, 0.05, 0.0))
				continue
			var ang := atan2(dy, dx)
			var ray_raw := 0.5 + 0.22 * sin(ang * 9.0 + 0.4) \
					+ 0.16 * cos(ang * 17.0 - 1.1) \
					+ 0.12 * sin(ang * 23.0 + 2.3)
			var rays := clampf(ray_raw, 0.0, 1.0)
			var grain := rng.randf_range(-0.045, 0.045)
			var r_warp := clampf(r + (rays - 0.5) * 0.18 + grain, 0.0, 1.0)
			# Carbonized dark core (r < 0.34), displaced dirt rim (~0.44), feathered starburst apron.
			var core := 1.0 - smoothstep(0.18, 0.38, r_warp)
			var d_rim := (r_warp - 0.44) / 0.09
			var rim := exp(-(d_rim * d_rim))
			var scorch := (1.0 - smoothstep(0.32, 0.96, r_warp)) * (0.45 + 0.55 * rays)
			var alpha := clampf(maxf(core * 0.96, maxf(rim * 0.68, scorch * 0.62)), 0.0, 0.96)
			alpha *= (1.0 - smoothstep(0.84, 1.0, r))
			var col := Color(0.18, 0.15, 0.11, alpha)
			col = col.lerp(Color(0.095, 0.078, 0.058, alpha), clampf(rim * 0.85, 0.0, 1.0))
			col = col.lerp(Color(0.018, 0.015, 0.012, alpha), clampf(core * 1.15, 0.0, 1.0))
			img.set_pixel(x, y, col)
	_crater_scorch_tex_cache = ImageTexture.create_from_image(img)
	return _crater_scorch_tex_cache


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


static func _shock_plane() -> PlaneMesh:
	if _shock_plane_cache == null:
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.0, 2.0)
		_shock_plane_cache = pm
	return _shock_plane_cache


static func _smoke_col_quad() -> QuadMesh:
	if _smoke_col_quad_cache == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(2.3, 2.3)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _smoke_puff_texture()
		quad.material = mat
		_smoke_col_quad_cache = quad
	return _smoke_col_quad_cache


static func _fire_puff_quad() -> QuadMesh:
	if _fire_puff_quad_cache == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(1.25, 1.25)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _smoke_puff_texture()
		mat.albedo_color = Color(1.0, 0.72, 0.28)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.56, 0.16)
		mat.emission_energy_multiplier = 2.6
		quad.material = mat
		_fire_puff_quad_cache = quad
	return _fire_puff_quad_cache


static func _smoke_puff_quad() -> QuadMesh:
	if _smoke_puff_quad_cache == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(1.9, 1.9)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.vertex_color_use_as_albedo = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture = _smoke_puff_texture()
		mat.albedo_color = Color(0.85, 0.84, 0.82)
		quad.material = mat
		_smoke_puff_quad_cache = quad
	return _smoke_puff_quad_cache


static func _spark_streak_quad(w: float = 0.045, h: float = 0.34, hdr_energy: float = 3.4) -> QuadMesh:
	var is_blast := h >= 0.45
	if is_blast and _blast_spark_quad_cache != null:
		return _blast_spark_quad_cache
	if not is_blast and _spark_streak_quad_cache != null:
		return _spark_streak_quad_cache
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	mat.albedo_color = Color(1.0, 0.85, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.68, 0.22)
	mat.emission_energy_multiplier = hdr_energy
	quad.material = mat
	if is_blast:
		_blast_spark_quad_cache = quad
	else:
		_spark_streak_quad_cache = quad
	return quad


static func _make_crater_decal() -> Decal:
	var decal := Decal.new()
	decal.name = "CraterDecal"
	decal.texture_albedo = _ensure_crater_texture()
	decal.cull_mask = 1
	decal.albedo_mix = 0.86
	decal.normal_fade = 0.45
	decal.upper_fade = 0.45
	decal.lower_fade = 0.35
	return decal


static func _make_clods_mmi(count: int = 7) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CraterClods"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	mm.mesh = DestructionFx.debris_mesh()
	mmi.multimesh = mm
	mmi.material_override = _get_crater_clod_mat()
	return mmi


static func prewarm(parent: Node = null) -> void:
	_ensure_crater_texture()
	_smoke_puff_texture()
	_get_crater_clod_mat()
	_get_flash_quad()
	_shock_plane()
	_smoke_col_quad()
	_fire_puff_quad()
	_smoke_puff_quad()
	_spark_streak_quad(0.045, 0.34, 3.4)
	_spark_streak_quad(0.075, 0.68, 4.2)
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
	while _explosion_pool.size() < 3:
		var e := Explosion.new()
		e._skip_build = true
		e._pooled = true
		root.add_child(e)
		e.set_physics_process(false)
		e.visible = false
		e._ensure_fire_node()
		e._ensure_smoke_node()
		e._ensure_sparks_node()
		e._ensure_flash_node()
		e._ensure_light_node()
		e._ensure_shock_ring_node()
		e._ensure_debris_node()
		e._fire.emitting = false
		e._smoke.emitting = false
		e._sparks.emitting = false
		e._flash.visible = false
		e._light.visible = false
		e._light.light_energy = 0.0
		e._shock_ring.visible = false
		e._debris_mmi.visible = false
		_explosion_pool.append(e)
	while _spark_pool.size() < 4:
		var s := _make_sparks()
		root.add_child(s)
		s.emitting = false
		s.visible = false
		_spark_pool.append(s)
	while _smoke_column_pool.size() < 2:
		var sc := _make_smoke_column()
		root.add_child(sc)
		sc.emitting = false
		sc.visible = false
		_smoke_column_pool.append(sc)
	while _crater_pool.size() < 4:
		var cd := _make_crater_decal()
		root.add_child(cd)
		cd.visible = false
		_crater_pool.append(cd)
	while _clods_pool.size() < 2:
		var cl := _make_clods_mmi(7)
		root.add_child(cl)
		cl.visible = false
		_clods_pool.append(cl)


## Ground bursts leave a pooled persistent scorch/crater decal and a batched
## ring of dirt clods. Neither CraterDecal nor CraterClods ever holds children.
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
	var low_q := _is_low_or_eco()
	var cap := CRATER_POOL_CAP_LOW if low_q else CRATER_POOL_CAP_HIGH
	_active_craters = _active_craters.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	var decal := _pop_pooled(_crater_pool) as Decal
	if decal == null:
		if _active_craters.size() >= cap:
			decal = _active_craters.pop_front() as Decal
		else:
			decal = _make_crater_decal()
			parent_node.add_child(decal)
	if decal.get_parent() != parent_node:
		decal.reparent(parent_node, false)
	decal.name = "CraterDecal"
	decal.texture_albedo = _ensure_crater_texture()
	decal.size = Vector3(crater_r * 2.15, 4.5, crater_r * 2.15)
	decal.cull_mask = 1
	decal.albedo_mix = 0.86
	decal.normal_fade = 0.45
	decal.upper_fade = 0.45
	decal.lower_fade = 0.35
	decal.visible = true
	decal.global_position = Vector3(ground.x, ground.y + 1.5, ground.z)
	decal.rotation = Vector3(0.0, randf() * TAU, 0.0)
	_active_craters.append(decal)

	# Pooled single-draw MultiMesh dirt clod ring snapped to terrain (0 children).
	var clods_mmi := _pop_pooled(_clods_pool) as MultiMeshInstance3D
	if clods_mmi == null:
		clods_mmi = _make_clods_mmi(7)
		parent_node.add_child(clods_mmi)
	elif clods_mmi.get_parent() != parent_node:
		clods_mmi.reparent(parent_node, false)
	clods_mmi.name = "CraterClods"
	clods_mmi.global_position = Vector3.ZERO
	clods_mmi.visible = true
	var mm := clods_mmi.multimesh
	var clod_count := 3 if low_q else 7
	if mm != null:
		mm.visible_instance_count = mini(clod_count, mm.instance_count)
		for i in range(mm.visible_instance_count):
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
			var w := randf_range(0.12, 0.42)
			var d := randf_range(0.12, 0.42)
			var basis := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(w / 0.34, h / 0.22, d / 0.28))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(cx, clod_y + h * 0.35, cz)))
	_active_clods = _active_clods.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	if not _active_clods.has(clods_mmi):
		_active_clods.append(clods_mmi)
	var gen := int(clods_mmi.get_meta("clod_gen", 0)) + 1
	clods_mmi.set_meta("clod_gen", gen)
	var tree := get_tree()
	if tree != null:
		var cid := clods_mmi.get_instance_id()
		tree.create_timer(6.0).timeout.connect(func() -> void:
			var cn := instance_from_id(cid) as MultiMeshInstance3D
			if cn != null and int(cn.get_meta("clod_gen", 0)) == gen:
				_release_clods(cn))


static func _release_clods(clods_mmi: MultiMeshInstance3D) -> void:
	_active_clods.erase(clods_mmi)
	if not is_instance_valid(clods_mmi):
		return
	clods_mmi.visible = false
	var root := vfx_pool_root(clods_mmi) if clods_mmi.is_inside_tree() else null
	_clods_pool = _clods_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if root == null or _clods_pool.size() >= CRATER_POOL_CAP_HIGH:
		clods_mmi.queue_free()
		return
	var rel_gen := int(clods_mmi.get_meta("clod_gen", 0))
	if clods_mmi.get_parent() != root:
		var cid := clods_mmi.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var cn := instance_from_id(cid) as Node
			var rn := instance_from_id(rid) as Node
			if cn != null and rn != null and cn.is_inside_tree() and rn.is_inside_tree() \
					and int(cn.get_meta("clod_gen", 0)) == rel_gen and cn.get_parent() != rn:
				cn.reparent(rn, false)).call_deferred()
	_clods_pool.append(clods_mmi)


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


func _ensure_fire_node() -> void:
	if _fire != null and is_instance_valid(_fire):
		return
	var fire := GPUParticles3D.new()
	fire.name = "BlastFire"
	fire.amount = 18 if _is_low_or_eco() else 32
	fire.lifetime = 0.72
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.one_shot = true
	fire.explosiveness = 0.94
	fire.emitting = false
	fire.visibility_aabb = AABB(Vector3(-32, -16, -32), Vector3(64, 54, 64))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.45
	process.direction = Vector3.UP
	process.spread = 155.0
	process.initial_velocity_min = 4.5
	process.initial_velocity_max = 14.5
	process.gravity = Vector3(0.0, 1.8, 0.0)
	process.damping_min = 2.6
	process.damping_max = 4.4
	process.scale_min = 0.85
	process.scale_max = 2.15
	var f_curve := Curve.new()
	f_curve.max_value = 1.9
	f_curve.add_point(Vector2(0.0, 0.45))
	f_curve.add_point(Vector2(0.28, 1.15))
	f_curve.add_point(Vector2(1.0, 1.85))
	var f_curve_tex := CurveTexture.new()
	f_curve_tex.curve = f_curve
	process.scale_curve = f_curve_tex
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -34.0
	process.angular_velocity_max = 34.0
	var fgrad := Gradient.new()
	fgrad.offsets = PackedFloat32Array([0.0, 0.22, 0.58, 1.0])
	fgrad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.72, 1.0),
		Color(1.0, 0.50, 0.09, 0.92),
		Color(0.55, 0.14, 0.02, 0.55),
		Color(0.10, 0.05, 0.03, 0.0),
	])
	var ftex := GradientTexture1D.new()
	ftex.gradient = fgrad
	process.color_ramp = ftex
	fire.process_material = process
	fire.draw_pass_1 = _fire_puff_quad()
	add_child(fire)
	_fire = fire


func _spawn_fire() -> void:
	_ensure_fire_node()
	var sc := clampf(radius / 8.0, 0.55, 1.85)
	_fire.scale = Vector3.ONE * sc
	_fire.visible = true
	_fire.restart()
	_fire.emitting = true


func _ensure_smoke_node() -> void:
	if _smoke != null and is_instance_valid(_smoke):
		return
	var smoke := GPUParticles3D.new()
	smoke.name = "BlastSmoke"
	smoke.amount = 16 if _is_low_or_eco() else 30
	smoke.lifetime = 2.6
	smoke.one_shot = true
	smoke.explosiveness = 0.84
	smoke.emitting = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-42, -16, -42), Vector3(84, 68, 84))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.85
	process.direction = Vector3.UP
	process.spread = 78.0
	process.initial_velocity_min = 2.2
	process.initial_velocity_max = 6.8
	process.gravity = Vector3(0.0, 1.35, 0.0)
	process.damping_min = 1.1
	process.damping_max = 2.2
	process.scale_min = 1.25
	process.scale_max = 2.35
	var s_curve := Curve.new()
	s_curve.max_value = 2.1
	s_curve.add_point(Vector2(0.0, 0.52))
	s_curve.add_point(Vector2(0.35, 1.18))
	s_curve.add_point(Vector2(1.0, 1.72))
	var s_curve_tex := CurveTexture.new()
	s_curve_tex.curve = s_curve
	process.scale_curve = s_curve_tex
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -34.0
	process.angular_velocity_max = 34.0
	var sgrad := Gradient.new()
	sgrad.offsets = PackedFloat32Array([0.0, 0.25, 0.65, 1.0])
	sgrad.colors = PackedColorArray([
		Color(0.26, 0.20, 0.15, 0.72),
		Color(0.11, 0.105, 0.10, 0.58),
		Color(0.29, 0.28, 0.26, 0.24),
		Color(0.51, 0.50, 0.48, 0.0),
	])
	var stex := GradientTexture1D.new()
	stex.gradient = sgrad
	process.color_ramp = stex
	smoke.process_material = process
	smoke.draw_pass_1 = _smoke_puff_quad()
	add_child(smoke)
	_smoke = smoke


func _spawn_smoke() -> void:
	_ensure_smoke_node()
	var wind := _scene_wind(self)
	var wind_speed := wind.length()
	var process := _smoke.process_material as ParticleProcessMaterial
	if process != null:
		process.direction = (Vector3.UP + wind * 0.14).normalized()
		process.initial_velocity_min = 2.2 + wind_speed * 0.25
		process.initial_velocity_max = 6.8 + wind_speed * 0.45
		process.gravity = Vector3(0.0, 1.35, 0.0) + wind * 0.45
	var sc := clampf(radius / 8.0, 0.60, 1.85)
	_smoke.scale = Vector3.ONE * sc
	_smoke.visible = true
	_smoke.restart()
	_smoke.emitting = true


func _ensure_sparks_node() -> void:
	if _sparks != null and is_instance_valid(_sparks):
		return
	var sparks := GPUParticles3D.new()
	sparks.name = "BlastSparks"
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.amount = 18 if _is_low_or_eco() else 36
	sparks.lifetime = 0.78
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.emitting = false
	sparks.visibility_aabb = AABB(Vector3(-24, -12, -24), Vector3(48, 36, 48))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.45
	process.direction = Vector3.UP
	process.spread = 82.0
	process.initial_velocity_min = 11.0
	process.initial_velocity_max = 26.0
	process.gravity = Vector3(0.0, -18.5, 0.0)
	process.damping_min = 0.6
	process.damping_max = 1.4
	process.particle_flag_align_y = true
	process.lifetime_randomness = 0.31
	process.scale_min = 0.65
	process.scale_max = 1.25
	process.color_ramp = _ramp(
			Color(1.0, 0.97, 0.76, 1.0),
			Color(1.0, 0.56, 0.14, 0.90),
			Color(0.55, 0.12, 0.02, 0.0))
	sparks.process_material = process
	sparks.draw_pass_1 = _spark_streak_quad(0.075, 0.68, 4.2)
	add_child(sparks)
	_sparks = sparks


func _spawn_blast_sparks() -> void:
	_ensure_sparks_node()
	var sc := clampf(radius / 8.0, 0.65, 1.75)
	_sparks.scale = Vector3.ONE * sc
	_sparks.visible = true
	_sparks.restart()
	_sparks.emitting = true


func _ensure_flash_node() -> void:
	if _flash != null and is_instance_valid(_flash):
		return
	_flash = MeshInstance3D.new()
	_flash.name = "BlastFlash"
	_flash.mesh = _get_flash_quad()
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.billboard_keep_scale = true
	_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flash_mat.albedo_texture = _radial_texture()
	_flash_mat.emission_enabled = true
	_flash_mat.emission = Color(1.0, 0.62, 0.20)
	_flash_mat.emission_energy_multiplier = 4.2
	_flash.material_override = _flash_mat
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)


func _spawn_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_ensure_flash_node()
	var flash := _flash
	var material := _flash_mat
	material.albedo_color = Color(1.0, 0.96, 0.82, 1.0)
	flash.scale = Vector3.ONE * 0.85
	flash.visible = true
	var tween := create_tween().set_parallel(true)
	_flash_tween = tween
	tween.tween_property(flash, "scale", Vector3.ONE * clampf(radius * 0.82, 3.2, 14.0), 0.18) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color", Color(1.0, 0.36, 0.08, 0.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "emission_energy_multiplier", 0.4, 0.16).from(4.2)
	tween.chain().tween_callback(flash.hide)


func _ensure_light_node() -> void:
	if _light != null and is_instance_valid(_light):
		return
	_light = OmniLight3D.new()
	_light.name = "BlastFlashLight"
	_light.position = Vector3(0.0, 0.95, 0.0)
	_light.light_color = Color(1.0, 0.72, 0.32)
	_light.omni_attenuation = 1.45
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)


func _spawn_light() -> void:
	if _light_tween != null and _light_tween.is_valid():
		_light_tween.kill()
	if QualityManager.is_eco_mode():
		_release_light_slot()
		if _light != null and is_instance_valid(_light):
			_light.visible = false
			_light.light_energy = 0.0
		return
	var cap := MAX_ACTIVE_FLASH_LIGHTS_LOW if _is_low_or_eco() else MAX_ACTIVE_FLASH_LIGHTS_HIGH
	if preload("res://combat/field_visuals.gd").level_for(self):
		cap = mini(cap, 2)
	if not _light_counted:
		if _active_flash_lights >= cap:
			return
		_light_counted = true
		_active_flash_lights += 1
	_ensure_light_node()
	var light := _light
	light.position = Vector3(0.0, 0.95, 0.0)
	light.light_color = Color(1.0, 0.72, 0.32)
	light.omni_attenuation = 1.45
	light.visible = true
	light.light_energy = clampf(12.0 + (radius - 6.0) * 0.65, 12.0, 18.0)
	light.omni_range = clampf(radius * 3.5, 16.0, 42.0)
	var tween := create_tween()
	_light_tween = tween
	tween.tween_interval(0.03)
	tween.tween_property(light, "light_energy", 0.0, 0.22) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.visible = false
			light.light_energy = 0.0
		_release_light_slot())


func _ensure_shock_ring_node() -> void:
	if _shock_ring != null and is_instance_valid(_shock_ring):
		return
	_shock_ring = MeshInstance3D.new()
	_shock_ring.name = "BlastShockwaveRing"
	_shock_ring.mesh = _shock_plane()
	_shock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock_mat = ShaderMaterial.new()
	_shock_mat.shader = SHOCKWAVE_RING_SHADER
	_shock_mat.set_shader_parameter("progress", 0.0)
	_shock_mat.set_shader_parameter("intensity", 1.15)
	_shock_mat.set_shader_parameter("seed", 0.0)
	_shock_ring.material_override = _shock_mat
	_shock_ring.visible = false
	add_child(_shock_ring)


func _spawn_shockwave_ring(true_ground_y: float, is_aerial: bool) -> void:
	if _shock_tween != null and _shock_tween.is_valid():
		_shock_tween.kill()
	_ensure_shock_ring_node()
	var ring := _shock_ring
	var smat := _shock_mat
	var local_y := 0.0 if is_aerial else clampf(true_ground_y - global_position.y + 0.14, -4.0, 0.4)
	ring.position = Vector3(0.0, local_y, 0.0)
	ring.rotation = Vector3(0.0, randf() * TAU, 0.0)
	ring.scale = Vector3(1.2, 1.0, 1.2)
	ring.visible = true
	smat.set_shader_parameter("progress", 0.0)
	smat.set_shader_parameter("intensity", 1.15)
	smat.set_shader_parameter("seed", randf() * 48.0)
	var target_r := clampf(radius * 2.5, 14.0, 32.0)
	var tween := create_tween().set_parallel(true)
	_shock_tween = tween
	tween.tween_property(ring, "scale", Vector3(target_r, 1.0, target_r), 0.48) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(val: float) -> void:
		if is_instance_valid(smat):
			smat.set_shader_parameter("progress", val), 0.0, 1.0, 0.48)
	tween.chain().tween_callback(ring.hide)


func _ensure_debris_node() -> void:
	if _debris_mmi != null and is_instance_valid(_debris_mmi):
		return
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BlastDebrisChunks"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 16
	mm.mesh = DestructionFx.debris_mesh()
	mmi.multimesh = mm
	mmi.material_override = _get_crater_clod_mat()
	mmi.visible = false
	add_child(mmi)
	_debris_mmi = mmi


func _spawn_debris(true_ground_y: float) -> void:
	_ensure_debris_node()
	var count := 10 if _is_low_or_eco() else 16
	var sc := clampf(radius / 8.0, 0.60, 1.65)
	_debris_pos.resize(count)
	_debris_vel.resize(count)
	_debris_rot.resize(count)
	_debris_spin.resize(count)
	_debris_scale.resize(count)
	_debris_shape.resize(count)
	var mm := _debris_mmi.multimesh
	if mm == null:
		return
	mm.visible_instance_count = count
	for i in range(count):
		var a := randf() * TAU
		var spd := randf_range(5.5, 14.5) * clampf(sc, 0.85, 1.30)
		var p0 := Vector3(randf_range(-0.45, 0.45), randf_range(0.15, 0.65), randf_range(-0.45, 0.45))
		_debris_pos[i] = p0
		_debris_vel[i] = Vector3(cos(a) * spd, randf_range(6.0, 14.0) * clampf(sc, 0.85, 1.25), sin(a) * spd)
		_debris_rot[i] = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		_debris_spin[i] = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
		_debris_scale[i] = randf_range(0.55, 1.35) * sc
		_debris_shape[i] = Vector3(randf_range(0.60, 1.55), randf_range(0.42, 1.05), randf_range(0.60, 1.55))
		mm.set_instance_transform(i, Transform3D(Basis.from_euler(_debris_rot[i]).scaled(_debris_shape[i] * _debris_scale[i]), p0))
	_debris_local_ground_y = true_ground_y - global_position.y + 0.08
	_debris_age = 0.0
	_debris_active = true
	_debris_mmi.visible = true


func _step_debris(delta: float) -> void:
	if _debris_mmi == null or not is_instance_valid(_debris_mmi) or _debris_mmi.multimesh == null:
		_debris_active = false
		return
	_debris_age += delta
	if _debris_age >= 2.2:
		_debris_active = false
		_debris_mmi.visible = false
		return
	var mm := _debris_mmi.multimesh
	var fade := clampf(1.0 - (_debris_age - 1.55) / 0.65, 0.0, 1.0) if _debris_age > 1.55 else 1.0
	for i in range(_debris_pos.size()):
		var vel := _debris_vel[i]
		var p := _debris_pos[i]
		if p.y > _debris_local_ground_y or vel.y > 0.0:
			vel.y -= 20.0 * delta
			p += vel * delta
			if p.y <= _debris_local_ground_y:
				p.y = _debris_local_ground_y
				if absf(vel.y) < 1.2:
					vel = Vector3.ZERO
					_debris_spin[i] = Vector3.ZERO
				else:
					vel.y = absf(vel.y) * 0.25
					vel.x *= 0.55
					vel.z *= 0.55
					_debris_spin[i] *= 0.46
		_debris_pos[i] = p
		_debris_vel[i] = vel
		if _debris_spin[i] != Vector3.ZERO:
			_debris_rot[i] += _debris_spin[i] * delta
		mm.set_instance_transform(i, Transform3D(Basis.from_euler(_debris_rot[i]).scaled(_debris_shape[i] * _debris_scale[i] * fade), p))


static func _make_smoke_column() -> GPUParticles3D:
	var smoke := GPUParticles3D.new()
	smoke.name = "SmokeColumn"
	smoke.amount = 18 if _is_low_or_eco() else 28
	smoke.lifetime = 6.2 if _is_low_or_eco() else 7.2
	smoke.emitting = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-42, -5, -42), Vector3(84, 72, 84))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.45
	process.direction = Vector3.UP
	process.spread = 9.0
	process.initial_velocity_min = 3.6
	process.initial_velocity_max = 5.6
	process.gravity = Vector3(0.0, 0.72, 0.0)
	process.damping_min = 0.12
	process.damping_max = 0.22
	process.scale_min = 1.6
	process.scale_max = 2.7
	var c_curve := Curve.new()
	c_curve.max_value = 2.0
	c_curve.add_point(Vector2(0.0, 0.72))
	c_curve.add_point(Vector2(0.28, 1.22))
	c_curve.add_point(Vector2(1.0, 1.94))
	var c_tex := CurveTexture.new()
	c_tex.curve = c_curve
	process.scale_curve = c_tex
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -34.0
	process.angular_velocity_max = 34.0
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.07, 0.068, 0.065, 0.78),
		Color(0.14, 0.135, 0.13, 0.56),
		Color(0.24, 0.23, 0.22, 0.22),
		Color(0.28, 0.27, 0.26, 0.0),
	])
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	process.color_ramp = gtex
	smoke.process_material = process
	smoke.draw_pass_1 = _smoke_col_quad()
	return smoke


## Pooled tall dark smoke column (30-50 m rise) for ground blasts and wrecks.
static func smoke_column(parent: Node, world_position: Vector3, duration: float = 26.0) -> void:
	if DisplayServer.get_name() == "headless" or parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var tree := parent.get_tree()
	if tree == null:
		return
	_active_smoke_list = _active_smoke_list.filter(func(n) -> bool: return is_instance_valid(n) and not (n as Node).is_queued_for_deletion())
	# Proximity dedup: refresh an existing nearby plume instead of stacking two.
	for existing in _active_smoke_list:
		var ex := existing as GPUParticles3D
		if ex == null or not ex.is_inside_tree():
			continue
		var dx := ex.global_position.x - world_position.x
		var dz := ex.global_position.z - world_position.z
		if (dx * dx + dz * dz) < 4.5 * 4.5:
			var bump_gen := int(ex.get_meta("smoke_col_gen", 0)) + 1
			ex.set_meta("smoke_col_gen", bump_gen)
			ex.emitting = true
			var ex_id := ex.get_instance_id()
			tree.create_timer(maxf(duration, 1.0)).timeout.connect(func() -> void:
				var sn := instance_from_id(ex_id) as GPUParticles3D
				if sn != null and int(sn.get_meta("smoke_col_gen", 0)) == bump_gen:
					_release_smoke_column(sn))
			return
	var col_cap := MAX_ACTIVE_COLUMNS_LOW if _is_low_or_eco() else MAX_ACTIVE_COLUMNS_HIGH
	while _active_smoke_list.size() >= col_cap:
		var oldest := _active_smoke_list.pop_front() as GPUParticles3D
		if oldest != null and is_instance_valid(oldest):
			_release_smoke_column(oldest)
	var smoke := _pop_pooled(_smoke_column_pool) as GPUParticles3D
	if smoke == null:
		smoke = _make_smoke_column()
		parent.add_child(smoke)
	elif smoke.get_parent() != parent:
		smoke.reparent(parent, false)
	var wind := _scene_wind(parent).limit_length(5.0)
	var wind_speed := wind.length()
	var process := smoke.process_material as ParticleProcessMaterial
	if process != null:
		process.direction = (Vector3.UP + wind * 0.16).normalized()
		process.initial_velocity_min = 2.5 + wind_speed * 0.25
		process.initial_velocity_max = 3.9 + wind_speed * 0.42
		process.gravity = Vector3(0.0, 0.72, 0.0) + wind * 0.48
	# Include the full advected column, including the terminal billboard radius.
	var drift := Vector3(wind.x, 0.0, wind.z) * smoke.lifetime * (1.3 + 0.24 * smoke.lifetime)
	var base := AABB(Vector3(-22, -8, -22), Vector3(44, 92, 44))
	smoke.visibility_aabb = base.merge(AABB(base.position + drift, base.size))
	smoke.visible = true
	smoke.global_position = world_position
	smoke.restart()
	smoke.emitting = true
	_active_smoke_list.append(smoke)
	var gen := int(smoke.get_meta("smoke_col_gen", 0)) + 1
	smoke.set_meta("smoke_col_gen", gen)
	var smoke_id := smoke.get_instance_id()
	tree.create_timer(maxf(duration, 1.0)).timeout.connect(func() -> void:
		var sn := instance_from_id(smoke_id) as GPUParticles3D
		if sn != null and int(sn.get_meta("smoke_col_gen", 0)) == gen:
			_release_smoke_column(sn))


static func _release_smoke_column(smoke: GPUParticles3D) -> void:
	_active_smoke_list.erase(smoke)
	if not is_instance_valid(smoke):
		return
	smoke.emitting = false
	smoke.visible = false
	var root := vfx_pool_root(smoke) if smoke.is_inside_tree() else null
	_smoke_column_pool = _smoke_column_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if root == null or _smoke_column_pool.size() >= SMOKE_COLUMN_POOL_CAP:
		smoke.queue_free()
		return
	var rel_gen := int(smoke.get_meta("smoke_col_gen", 0))
	if smoke.get_parent() != root:
		var sid := smoke.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var sn := instance_from_id(sid) as Node
			var rn := instance_from_id(rid) as Node
			if sn != null and rn != null and sn.is_inside_tree() and rn.is_inside_tree() \
					and int(sn.get_meta("smoke_col_gen", 0)) == rel_gen and sn.get_parent() != rn:
				sn.reparent(rn, false)).call_deferred()
	_smoke_column_pool.append(smoke)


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
	process.angular_velocity_min = -34.0
	process.angular_velocity_max = 34.0
	process.color_ramp = _ramp(Color(1.0, 0.9, 0.5, 0.9), Color(1.0, 0.4, 0.05, 0.6),
			Color(0.3, 0.05, 0.0, 0.0))
	fire.process_material = process
	fire.draw_pass_1 = _fire_puff_quad()
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fire)
	fire.global_position = world_position
	DestructionFx._plume(fire, "ColumnCore", 1.55, 2.35).position.y = 0.88
	DestructionFx._emitter(fire, "ColumnEmbers", 7, 1.7, Color.WHITE,
			DestructionFx._texture("spark"), 1.5, 3.8, Vector3(0.24, 0.52, -0.15), 0.045, 0.098, true)
	_active_fire_list.append(fire)
	_free_after(fire, duration)


## Small hit spark burst (used when a target is damaged or tracer strikes armor/ground).
static func _make_sparks() -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.name = "HitSparks"
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.amount = 14
	sparks.lifetime = 0.48
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 72.0
	process.initial_velocity_min = 4.5
	process.initial_velocity_max = 12.0
	process.gravity = Vector3(0.0, -14.0, 0.0)
	process.particle_flag_align_y = true
	process.lifetime_randomness = 0.31
	process.scale_min = 0.55
	process.scale_max = 1.15
	process.color_ramp = _ramp(Color(1.0, 0.96, 0.72, 1.0), Color(1.0, 0.54, 0.12, 0.85),
			Color(0.45, 0.10, 0.0, 0.0))
	sparks.process_material = process
	sparks.draw_pass_1 = _spark_streak_quad(0.045, 0.34, 3.4)
	return sparks


static func spark_burst(parent: Node, world_position: Vector3, normal: Vector3 = Vector3.UP) -> void:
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
	else:
		sparks = _make_sparks()
		parent.add_child(sparks)
	var n_dir := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var ref_up := Vector3.FORWARD if absf(n_dir.dot(Vector3.UP)) > 0.96 else Vector3.UP
	var x_axis := ref_up.cross(n_dir).normalized()
	var z_axis := n_dir.cross(x_axis).normalized()
	sparks.global_transform = Transform3D(Basis(x_axis, n_dir, z_axis), world_position)
	sparks.restart()
	sparks.emitting = true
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
