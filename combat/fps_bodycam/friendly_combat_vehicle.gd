class_name FriendlyCombatVehicle
extends CharacterBody3D

signal occupant_changed(driver: Node)
signal health_changed(hp: float, max_hp: float)
signal hit_confirmed(killed: bool)
signal destroyed()

const TracerScript = preload("res://combat/tracer.gd")
const CombatSfxScript = preload("res://combat/sfx.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const WeaponFxScript = preload("res://combat/weapon_fx.gd")

const MODEL_PATH := "res://Assets/vehicles/gaz_tigr_low_poly.glb"
const MAX_SPEED: float = 14.5
const REVERSE_SPEED: float = 8.5
const ACCEL: float = 16.0
const TURN_RATE: float = 1.65
const FIRE_COOLDOWN: float = 0.11
const TURRET_DMG: float = 48.0
const LOOK_SENS: float = 0.0028
const DAMAGE_GROUPS: Array[String] = [
	"infantry_enemy", "ground_enemy", "combat_target", "vehicle",
	"enemy_fpv_drone", "shahed", "recon_uav", "heli"
]

var max_health: float = 340.0
var health: float = 340.0
var is_destroyed: bool = false
var driver: Node3D = null
var move_input: Vector2 = Vector2.ZERO
var firing: bool = false

var turret_yaw_node: Node3D = null
var turret_pitch_node: Node3D = null
var gunner_cam: Camera3D = null
var muzzle_point: Node3D = null

var _speed: float = 0.0
var _cooldown: float = 0.0
var _turret_yaw: float = 0.0
var _turret_pitch: float = 0.0
var _ground_fn: Callable = Callable()

var _barrel_l: Node3D = null
var _barrel_r: Node3D = null
var _barrel_rest_z: float = -0.92
var _barrel_recoil_l: float = 0.0
var _barrel_recoil_r: float = 0.0
var _barrel_side: int = 0
var _turret_heat: float = 0.0
var _turret_flash_t: float = 0.0
var _heat_mats: Array[ShaderMaterial] = []
var _muzzle_rig: Dictionary = {}
var _occupant_was_touch: bool = false


func setup(ground_fn: Callable) -> void:
	_ground_fn = ground_fn


func _ready() -> void:
	add_to_group("friendly_vehicle")
	collision_layer = 4
	collision_mask = 1
	safe_margin = 0.08
	floor_max_angle = deg_to_rad(32.0)
	floor_snap_length = 0.25
	max_slides = 4
	wall_min_slide_angle = deg_to_rad(15.0)
	_build_body()


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 2.0, 5.1)
	col.shape = box
	col.position = Vector3(0.0, 1.05, 0.0)
	add_child(col)

	var chassis := Node3D.new()
	chassis.name = "Chassis"
	add_child(chassis)

	var hull_loaded := false
	if ResourceLoader.exists(MODEL_PATH):
		var ps := load(MODEL_PATH) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			if inst != null:
				hull_loaded = true
				var b := _compute_aabb(inst)
				var target_len := 5.2
				var cur_len := maxf(b.size.x, b.size.z)
				var s := target_len / maxf(cur_len, 0.1)
				inst.scale = Vector3.ONE * s
				inst.rotation.y = PI
				var ctr := b.get_center()
				inst.position = Vector3(ctr.x * s, -b.position.y * s, ctr.z * s)
				chassis.add_child(inst)
	if not hull_loaded:
		var fb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.3, 1.7, 5.0)
		fb.mesh = bm
		fb.position = Vector3(0.0, 1.0, 0.0)
		chassis.add_child(fb)

	# Blue-yellow friendly ID plates (front grille & rear tailgate)
	var id_blue := StandardMaterial3D.new()
	id_blue.albedo_color = Color(0.10, 0.44, 0.92)
	id_blue.roughness = 0.45
	var id_gold := StandardMaterial3D.new()
	id_gold.albedo_color = Color(0.96, 0.78, 0.14)
	id_gold.roughness = 0.40
	for z_off in [-2.52, 2.52]:
		for half_idx in range(2):
			var plate := MeshInstance3D.new()
			var pl_m := BoxMesh.new()
			pl_m.size = Vector3(0.74, 0.14, 0.04)
			plate.mesh = pl_m
			plate.material_override = id_blue if half_idx == 0 else id_gold
			plate.position = Vector3(0.0, 1.38 if half_idx == 0 else 1.24, z_off)
			chassis.add_child(plate)

	# Roof RWS Heavy 14.5mm Autocannon Turret (raised cleanly above cupola)
	turret_yaw_node = Node3D.new()
	turret_yaw_node.name = "TurretYaw"
	turret_yaw_node.position = Vector3(0.0, 2.62, -0.10)
	add_child(turret_yaw_node)

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.20, 0.24, 0.14)
	base_mat.roughness = 0.58
	base_mat.metallic = 0.35

	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = Color(0.16, 0.19, 0.13)
	armor_mat.roughness = 0.52
	armor_mat.metallic = 0.42

	var gun_mat := StandardMaterial3D.new()
	gun_mat.resource_name = "turret_steel"
	gun_mat.albedo_color = Color(0.11, 0.12, 0.13)
	gun_mat.roughness = 0.32
	gun_mat.metallic = 0.88

	var optic_glass := StandardMaterial3D.new()
	optic_glass.albedo_color = Color(0.10, 0.36, 0.48)
	optic_glass.roughness = 0.08
	optic_glass.metallic = 0.25
	optic_glass.emission_enabled = true
	optic_glass.emission = Color(0.08, 0.32, 0.42)
	optic_glass.emission_energy_multiplier = 0.65

	var ped := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.40
	pm.bottom_radius = 0.48
	pm.height = 0.34
	ped.mesh = pm
	ped.position = Vector3(0.0, -0.05, 0.0)
	ped.material_override = armor_mat
	turret_yaw_node.add_child(ped)

	for side_x in [-0.30, 0.30]:
		var cheek := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.08, 0.34, 0.54)
		cheek.mesh = cm
		cheek.material_override = armor_mat
		cheek.position = Vector3(side_x, 0.16, -0.02)
		turret_yaw_node.add_child(cheek)

	var ammo_box := MeshInstance3D.new()
	var abm := BoxMesh.new()
	abm.size = Vector3(0.24, 0.26, 0.38)
	ammo_box.mesh = abm
	ammo_box.material_override = base_mat
	ammo_box.position = Vector3(-0.44, 0.18, 0.02)
	turret_yaw_node.add_child(ammo_box)

	turret_pitch_node = Node3D.new()
	turret_pitch_node.name = "TurretPitch"
	turret_pitch_node.position = Vector3(0.0, 0.22, 0.0)
	turret_yaw_node.add_child(turret_pitch_node)

	var housing := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.54, 0.30, 0.66)
	housing.mesh = hm
	housing.material_override = base_mat
	turret_pitch_node.add_child(housing)

	var optic_pod := MeshInstance3D.new()
	var opm := BoxMesh.new()
	opm.size = Vector3(0.18, 0.16, 0.28)
	optic_pod.mesh = opm
	optic_pod.material_override = armor_mat
	optic_pod.position = Vector3(0.28, 0.18, -0.14)
	turret_pitch_node.add_child(optic_pod)

	var optic_lens := MeshInstance3D.new()
	var olm := CylinderMesh.new()
	olm.top_radius = 0.055
	olm.bottom_radius = 0.055
	olm.height = 0.04
	optic_lens.mesh = olm
	optic_lens.material_override = optic_glass
	optic_lens.rotation_degrees.x = 90.0
	optic_lens.position = Vector3(0.28, 0.18, -0.285)
	turret_pitch_node.add_child(optic_lens)

	for idx in range(2):
		var sx: float = -0.14 if idx == 0 else 0.14
		var assembly := Node3D.new()
		assembly.name = "BarrelAssembly_%d" % idx
		assembly.position = Vector3(sx, 0.04, _barrel_rest_z)
		turret_pitch_node.add_child(assembly)

		var barrel := MeshInstance3D.new()
		barrel.name = "TurretBarrelSteel_%d" % idx
		var bmesh := CylinderMesh.new()
		bmesh.top_radius = 0.028
		bmesh.bottom_radius = 0.036
		bmesh.height = 1.50
		barrel.mesh = bmesh
		barrel.material_override = gun_mat
		barrel.rotation_degrees.x = 90.0
		assembly.add_child(barrel)

		var shroud := MeshInstance3D.new()
		shroud.name = "CoolingJacket_%d" % idx
		var smesh := CylinderMesh.new()
		smesh.top_radius = 0.046
		smesh.bottom_radius = 0.050
		smesh.height = 0.62
		shroud.mesh = smesh
		shroud.material_override = armor_mat
		shroud.rotation_degrees.x = 90.0
		shroud.position = Vector3(0.0, 0.0, 0.34)
		assembly.add_child(shroud)

		var brake := MeshInstance3D.new()
		brake.name = "MuzzleBrake_%d" % idx
		var mmesh := CylinderMesh.new()
		mmesh.top_radius = 0.042
		mmesh.bottom_radius = 0.034
		mmesh.height = 0.13
		brake.mesh = mmesh
		brake.material_override = gun_mat
		brake.rotation_degrees.x = 90.0
		brake.position = Vector3(0.0, 0.0, -0.78)
		assembly.add_child(brake)

		if idx == 0:
			_barrel_l = assembly
		else:
			_barrel_r = assembly

	muzzle_point = Node3D.new()
	muzzle_point.name = "MuzzlePoint"
	muzzle_point.position = Vector3(0.0, 0.04, -1.78)
	turret_pitch_node.add_child(muzzle_point)

	_heat_mats = WeaponFxScript.attach_barrel_heat(turret_pitch_node, muzzle_point)
	_muzzle_rig = WeaponFxScript.build_muzzle_rig(muzzle_point, 1.35)

	gunner_cam = Camera3D.new()
	gunner_cam.name = "GunnerCamera"
	gunner_cam.fov = 66.0
	gunner_cam.near = 0.06
	gunner_cam.far = 2200.0
	# Positioned directly above the RWS turret pivot so full 360 rotation never
	# clips through the GLB roof cupola hatch.
	gunner_cam.position = Vector3(0.0, 0.56, 0.18)
	turret_pitch_node.add_child(gunner_cam)


func _compute_aabb(node: Node, xform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var acc := AABB()
	var has := false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		acc = xform * (node as MeshInstance3D).mesh.get_aabb()
		has = true
	for c in node.get_children():
		var cx := xform * (c as Node3D).transform if c is Node3D else xform
		var sub := _compute_aabb(c, cx)
		if sub.size.length_squared() > 0.0:
			acc = sub if not has else acc.merge(sub)
			has = true
	return acc


func enter_driver(p_driver: Node3D) -> bool:
	if is_destroyed or driver != null or p_driver == null:
		return false
	driver = p_driver
	_turret_yaw = 0.0
	_turret_pitch = 0.0
	if gunner_cam != null:
		gunner_cam.current = true
	occupant_changed.emit(driver)
	return true


func exit_driver() -> Vector3:
	var out_pos := global_position + global_transform.basis.x * 2.8 + Vector3(0.0, 0.4, 0.0)
	if _ground_fn.is_valid():
		out_pos.y = maxf(out_pos.y, float(_ground_fn.call(out_pos.x, out_pos.z)) + 0.15)
	driver = null
	move_input = Vector2.ZERO
	firing = false
	occupant_changed.emit(null)
	return out_pos


func _rear_min_pitch_rad() -> float:
	var rear_blend := clampf((absf(wrapf(_turret_yaw, -PI, PI)) - deg_to_rad(100.0)) / deg_to_rad(30.0), 0.0, 1.0)
	return lerpf(deg_to_rad(-16.0), deg_to_rad(-4.0), rear_blend)


func add_aim_delta(delta_px: Vector2) -> void:
	_turret_yaw -= delta_px.x * LOOK_SENS
	_turret_pitch = clampf(_turret_pitch - delta_px.y * LOOK_SENS, _rear_min_pitch_rad(), deg_to_rad(72.0))


func _step_turret_fx(delta: float) -> void:
	if _turret_heat > 0.0:
		_turret_heat = maxf(_turret_heat - 0.12 * delta, 0.0)
		WeaponFxScript.set_heat(_heat_mats, _turret_heat)
	var heat_smoke := _muzzle_rig.get("heat_smoke", null) as GPUParticles3D
	WeaponFxScript.update_heat_smoke(heat_smoke, _turret_heat)
	if _turret_flash_t > 0.0:
		_turret_flash_t = maxf(_turret_flash_t - delta, 0.0)
		WeaponFxScript.decay_muzzle_fx(_muzzle_rig, _turret_flash_t)
	elif not _muzzle_rig.is_empty():
		var flash := _muzzle_rig.get("flash", null) as MeshInstance3D
		if flash != null and is_instance_valid(flash) and flash.visible:
			flash.visible = false
		var light := _muzzle_rig.get("light", null) as OmniLight3D
		if light != null and is_instance_valid(light) and light.visible:
			light.visible = false
			light.light_energy = 0.0
	_barrel_recoil_l = move_toward(_barrel_recoil_l, 0.0, delta * 0.95)
	_barrel_recoil_r = move_toward(_barrel_recoil_r, 0.0, delta * 0.95)
	if _barrel_l != null and is_instance_valid(_barrel_l):
		_barrel_l.position.z = _barrel_rest_z + _barrel_recoil_l
	if _barrel_r != null and is_instance_valid(_barrel_r):
		_barrel_r.position.z = _barrel_rest_z + _barrel_recoil_r


func _is_hull_blocked(move_dir: Vector3) -> bool:
	var w3d := get_world_3d()
	if w3d == null or move_dir.length_squared() < 1e-4:
		return false
	var space := w3d.direct_space_state
	if space == null:
		return false
	var d := move_dir.normalized()
	var right := global_transform.basis.x.normalized()
	var ex: Array[RID] = [get_rid()]
	if driver is CollisionObject3D and is_instance_valid(driver):
		ex.append((driver as CollisionObject3D).get_rid())
	for lat: float in [-1.22, -0.62, 0.0, 0.62, 1.22]:
		for h: float in [0.45, 1.15, 1.85]:
			var start: Vector3 = global_position + Vector3(0.0, h, 0.0) + right * lat + d * 0.45
			var q := PhysicsRayQueryParameters3D.create(start, start + d * 3.05)
			q.collision_mask = 1 | 4
			q.collide_with_areas = false
			q.exclude = ex
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var normal: Vector3 = hit.get("normal", Vector3.UP)
				if absf(normal.y) < 0.72:
					return true
	return false


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return
	_cooldown = maxf(0.0, _cooldown - delta)
	_step_turret_fx(delta)

	if driver != null and is_instance_valid(driver):
		var kb := Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_A): kb.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D): kb.x += 1.0
		if Input.is_physical_key_pressed(KEY_W): kb.y += 1.0
		if Input.is_physical_key_pressed(KEY_S): kb.y -= 1.0
		var inp := move_input + kb
		inp.x = clampf(inp.x, -1.0, 1.0)
		inp.y = clampf(inp.y, -1.0, 1.0)

		var target_spd := inp.y * (MAX_SPEED if inp.y >= 0.0 else REVERSE_SPEED)
		_speed = move_toward(_speed, target_spd, ACCEL * delta)
		if absf(inp.x) > 0.05:
			var steer_sign := -1.0 if _speed < -0.5 else 1.0
			rotate_y(-inp.x * TURN_RATE * steer_sign * delta)

		var fwd := -global_transform.basis.z
		if absf(_speed) > 0.2:
			var travel_dir := fwd if _speed > 0.0 else -fwd
			if _is_hull_blocked(travel_dir):
				_speed = 0.0
		velocity.x = fwd.x * _speed
		velocity.z = fwd.z * _speed
		if not is_on_floor():
			velocity.y -= 18.0 * delta
		else:
			velocity.y = maxf(velocity.y, -0.5)
		move_and_slide()
		if _ground_fn.is_valid():
			var gy := float(_ground_fn.call(global_position.x, global_position.z))
			if global_position.y < gy:
				global_position.y = gy
				velocity.y = 0.0

		if turret_yaw_node != null:
			turret_yaw_node.rotation.y = _turret_yaw
		_turret_pitch = clampf(_turret_pitch, _rear_min_pitch_rad(), deg_to_rad(72.0))
		if turret_pitch_node != null:
			turret_pitch_node.rotation.x = _turret_pitch

		var wants_fire := firing or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
				or Input.is_physical_key_pressed(KEY_SPACE)
		if wants_fire and _cooldown <= 0.0:
			_fire_turret()
	else:
		_speed = move_toward(_speed, 0.0, ACCEL * 1.5 * delta)
		if _ground_fn.is_valid():
			var gy := float(_ground_fn.call(global_position.x, global_position.z))
			if absf(global_position.y - gy) > 0.15:
				global_position.y = gy


func _fire_turret() -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree() or gunner_cam == null or not is_instance_valid(gunner_cam) \
			or muzzle_point == null or not is_instance_valid(muzzle_point):
		return
	_cooldown = FIRE_COOLDOWN
	var dir := -gunner_cam.global_transform.basis.z.normalized()
	var side_x := -0.14 if _barrel_side == 0 else 0.14
	if _barrel_side == 0:
		_barrel_recoil_l = 0.13
	else:
		_barrel_recoil_r = 0.13
	_barrel_side = 1 - _barrel_side
	_turret_heat = minf(_turret_heat + 0.048, 1.0)
	_turret_flash_t = 0.048
	WeaponFxScript.set_heat(_heat_mats, _turret_heat)
	WeaponFxScript.trigger_muzzle_fx(_muzzle_rig, 1.35, true)
	WeaponFxScript.update_heat_smoke(_muzzle_rig.get("heat_smoke", null) as GPUParticles3D, _turret_heat)

	var base_origin := muzzle_point.global_position if muzzle_point != null else gunner_cam.global_position + dir * 1.6
	var origin := base_origin + gunner_cam.global_transform.basis.x * side_x
	var root_scene := tree.current_scene if tree.current_scene != null else get_parent()
	if root_scene != null and is_instance_valid(root_scene) and root_scene.is_inside_tree():
		TracerScript.acquire(root_scene, origin, dir, 235.0, TURRET_DMG, self, Color(1.0, 0.65, 0.22), 1.5, true)
		if turret_pitch_node != null and turret_pitch_node.is_inside_tree():
			var breech := base_origin + turret_pitch_node.global_transform.basis.z * 1.65 + turret_pitch_node.global_transform.basis.x * (side_x * 2.2)
			WeaponFxScript.spawn_shell_casing(root_scene, breech, turret_pitch_node.global_transform.basis, false)
	CombatSfxScript.play_player_turret(self, -4.0)
	_hit_along_ray(gunner_cam.global_position, dir, 260.0)


func _hit_along_ray(origin: Vector3, dir: Vector3, max_range: float) -> void:
	var tree := get_tree()
	if tree == null or not is_inside_tree():
		return
	var best: Node3D = null
	var best_t: float = max_range
	for g in DAMAGE_GROUPS:
		for n in tree.get_nodes_in_group(g):
			var t := n as Node3D
			if t == null or not is_instance_valid(t) or t.is_queued_for_deletion():
				continue
			if t == self or t == driver or t.is_in_group("friendly_vehicle") or t.is_in_group("player"):
				continue
			if t.get("dead") == true or t.get("is_destroyed") == true:
				continue
			var center := t.global_position + Vector3(0.0, 1.0, 0.0) if t.is_in_group("ground_enemy") else t.global_position
			var to_t := center - origin
			var along := to_t.dot(dir)
			if along < 1.5 or along > best_t:
				continue
			var perp := (to_t - dir * along).length()
			var tol := 3.2 if t.is_in_group("vehicle") else 2.2
			if perp <= tol:
				best = t
				best_t = along
	if best == null and get_world_3d() != null:
		var space := get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range)
			q.collision_mask = 1
			q.collide_with_areas = false
			q.exclude = [get_rid()]
			var rhit := space.intersect_ray(q)
			if not rhit.is_empty():
				var cur: Node = rhit.get("collider") as Node
				while cur != null and cur != self:
					if cur is Node3D and cur.has_method("take_damage") and not cur.is_in_group("friendly_vehicle") and not cur.is_in_group("player"):
						best = cur as Node3D
						break
					cur = cur.get_parent()
	if best != null and best.has_method("take_damage"):
		var hp_before: Variant = best.get("health") if "health" in best else null
		best.call("take_damage", TURRET_DMG, best.global_position)
		var killed: bool = not is_instance_valid(best) or best.is_queued_for_deletion()
		if not killed and hp_before != null and "health" in best:
			killed = float(best.get("health")) <= 0.0 and float(hp_before) > 0.0
		hit_confirmed.emit(killed)
		CombatSfxScript.play_hitmarker(self, killed)


func take_damage(amount: float, _pos: Vector3 = Vector3.ZERO) -> void:
	if is_destroyed:
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		is_destroyed = true
		if driver != null and driver.has_method("exit_vehicle"):
			driver.call("exit_vehicle")
		var root_scene := get_tree().current_scene if get_tree().current_scene != null else get_parent()
		if root_scene != null:
			ExplosionScript.spawn(root_scene, global_position + Vector3(0.0, 1.2, 0.0), 4.0)
		destroyed.emit()
		visible = false
		collision_layer = 0
