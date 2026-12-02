class_name FpsWeaponRig
extends Node3D

const WeaponFxScript = preload("res://combat/weapon_fx.gd")

const WEAPON_PATHS: Array[String] = [
	"res://Assets/weapons/fps/fps_shotgun.glb",
	"res://Assets/weapons/fps/fps_rifle.glb",
	"res://Assets/weapons/fps/fps_manpads.glb",
	"res://Assets/weapons/fps/fps_aa_turret.glb",
]
const ADS_OFFSET: Vector3 = Vector3(-0.145, 0.064, 0.020)
const FOV_HIP: float = 78.0
const FOV_ADS: float = 54.0

var _cache: Dictionary = {}
var _fx_cache: Dictionary = {}
var _slot: int = -1
var _weapon: Node3D = null
var _ads_offset: Vector3 = ADS_OFFSET
var _reload_parts: Array[Dictionary] = []
var _recoil_pos: float = 0.0
var _recoil_vel: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_pitch_vel: float = 0.0
var _reload_t: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _bob_amount: float = 0.0
var _heat_levels: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _flash_timer: float = 0.0


func _exit_tree() -> void:
	for key in _cache:
		var node: Node3D = _cache[key] as Node3D
		if node != null and is_instance_valid(node) and node.get_parent() == null:
			node.free()
	_cache.clear()
	_fx_cache.clear()


func select_slot(slot: int) -> void:
	var s: int = clampi(slot, 0, WEAPON_PATHS.size() - 1)
	if s == _slot and _weapon != null:
		return
	_restore_reload_parts()
	if _weapon != null and is_instance_valid(_weapon) and _weapon.get_parent() == self:
		remove_child(_weapon)
	_slot = s
	_weapon = null
	_flash_timer = 0.0

	if _cache.has(s) and is_instance_valid(_cache[s]):
		_weapon = _cache[s] as Node3D
	else:
		var res: Resource = load(WEAPON_PATHS[s])
		var packed: PackedScene = res as PackedScene
		if packed != null:
			var inst: Node3D = packed.instantiate() as Node3D
			if inst != null:
				_disable_shadows(inst)
				_apply_optic_materials(inst)
				_cache[s] = inst
				_weapon = inst
	if _weapon != null:
		add_child(_weapon)
		_weapon.position = Vector3.ZERO
		_weapon.rotation = Vector3.ZERO
		_ensure_slot_fx(s, _weapon)
		_ads_offset = _compute_ads_offset(_weapon)
		_add_collimator_reticle(_weapon, s)
		_cache_reload_parts(_weapon)
	_recoil_pos = 0.0
	_recoil_vel = 0.0
	_recoil_pitch = 0.0
	_recoil_pitch_vel = 0.0
	_reload_t = 0.0


## The collimator window is the actual aiming reference.  `wp_reticle_dot` in
## the authored GLBs is the LED emitter at the bottom of the housing, not the
## reticle itself, so centring it left the glass ~1.5 cm above the camera axis.
## Centre the glass instead and add a synthetic dot at its centre.
func _compute_ads_offset(weapon: Node3D) -> Vector3:
	var aim: Variant = _part_center(weapon, "wp_optic_glass")
	if aim == null:
		aim = _part_center(weapon, "wp_reticle_dot")
	if aim is Vector3:
		var p := aim as Vector3
		return Vector3(-p.x, -p.y, 0.020)
	return ADS_OFFSET


## Builds a small emissive dot + ring inside the optic.  Some weapon GLBs have
## no usable reticle geometry (or an emitter hidden under the housing), which
## made ADS feel like looking through an empty green window.
func _add_collimator_reticle(weapon: Node3D, slot: int) -> void:
	if weapon == null or slot > 1:
		return
	if weapon.get_node_or_null("CollimatorReticle") != null:
		return
	var glass: Variant = _part_center(weapon, "wp_optic_glass")
	if not (glass is Vector3):
		return
	var root := Node3D.new()
	root.name = "CollimatorReticle"
	root.position = (glass as Vector3) + Vector3(0.0, 0.0, 0.004)
	weapon.add_child(root)

	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(1.0, 0.16, 0.10, 1.0)
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.render_priority = 4
	var dot := MeshInstance3D.new()
	dot.name = "CollimatorDot"
	var sphere := SphereMesh.new()
	sphere.radius = 0.00135
	sphere.height = 0.0027
	sphere.radial_segments = 12
	sphere.rings = 6
	dot.mesh = sphere
	dot.material_override = dot_mat
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dot)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.20, 0.12, 0.55)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := MeshInstance3D.new()
	ring.name = "CollimatorRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.0062
	torus.outer_radius = 0.0070
	torus.rings = 24
	torus.ring_segments = 6
	ring.mesh = torus
	ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)


func _part_center(weapon: Node3D, exact_name: String) -> Variant:
	for node in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if String(mi.name).to_lower() != exact_name:
			continue
		var xf: Transform3D
		if weapon.is_inside_tree() and mi.is_inside_tree():
			xf = weapon.global_transform.affine_inverse() * mi.global_transform
		else:
			xf = Transform3D.IDENTITY
			var cur: Node = mi
			while cur != null and cur != weapon:
				if cur is Node3D:
					xf = (cur as Node3D).transform * xf
				cur = cur.get_parent()
		return (xf * mi.get_aabb()).get_center()
	return null


func _cache_reload_parts(weapon: Node3D) -> void:
	_reload_parts.clear()
	for node in weapon.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		var n := String(mi.name).to_lower()
		if n == "wp_steel_bolt" or n == "wp_shell_red" or n == "wp_brass":
			_reload_parts.append({
				"node": mi,
				"pos": mi.position,
				"rot": mi.rotation,
				"kind": "bolt" if n == "wp_steel_bolt" else "shell",
			})


func _restore_reload_parts() -> void:
	for part in _reload_parts:
		var mi: MeshInstance3D = part.get("node", null) as MeshInstance3D
		if mi != null and is_instance_valid(mi):
			mi.position = part.get("pos", Vector3.ZERO)
			mi.rotation = part.get("rot", Vector3.ZERO)
	_reload_parts.clear()


func get_ads_offset() -> Vector3:
	return _ads_offset


func _ensure_slot_fx(slot: int, weapon_node: Node3D) -> void:
	if _fx_cache.has(slot):
		return
	var muzzle := WeaponFxScript.find_muzzle_node(weapon_node)
	if muzzle == null:
		muzzle = Node3D.new()
		muzzle.name = "MuzzlePoint"
		weapon_node.add_child(muzzle)
		muzzle.position = Vector3(0.0, -0.02, -0.75)
	var heat_mats: Array[ShaderMaterial] = WeaponFxScript.attach_barrel_heat(weapon_node, muzzle)
	var fscale := 1.25 if slot == 3 else (1.15 if slot == 0 or slot == 2 else 0.85)
	var rig := WeaponFxScript.build_muzzle_rig(muzzle, fscale)
	_fx_cache[slot] = {"heat_mats": heat_mats, "rig": rig, "muzzle": muzzle}


func add_recoil(kick_back: float, pitch_kick: float) -> void:
	_recoil_vel += kick_back * 14.0
	_recoil_pitch_vel += pitch_kick * 14.0


func notify_fired(slot: int, heat_override: float = -1.0) -> void:
	var s := clampi(slot, 0, 3)
	if heat_override >= 0.0:
		_heat_levels[s] = clampf(heat_override, 0.0, 1.0)
	else:
		var inc := 0.24 if s == 0 else (0.38 if s == 2 else (0.065 if s == 1 else 0.04))
		_heat_levels[s] = clampf(_heat_levels[s] + inc, 0.0, 1.0)
	_flash_timer = 0.052 if (s == 0 or s == 2) else 0.036
	var fx: Variant = _fx_cache.get(s, null)
	if fx is Dictionary:
		var d := fx as Dictionary
		WeaponFxScript.set_heat(d.get("heat_mats", []), _heat_levels[s])
		var rig := d.get("rig", {}) as Dictionary
		var fscale := 1.25 if s == 3 else (1.15 if s == 0 or s == 2 else 0.85)
		WeaponFxScript.trigger_muzzle_fx(rig, fscale, s != 1)
		var heat_smoke := rig.get("heat_smoke", null) as GPUParticles3D
		WeaponFxScript.update_heat_smoke(heat_smoke, _heat_levels[s])
		if s == 0 or s == 1 or s == 3:
			var muzzle := d.get("muzzle", null) as Node3D
			var scene := get_tree().current_scene if is_inside_tree() else null
			if muzzle != null and scene != null:
				var breech := muzzle.global_position + muzzle.global_transform.basis.z * 0.42 + muzzle.global_transform.basis.x * 0.05
				WeaponFxScript.spawn_shell_casing(scene, breech, muzzle.global_transform.basis, s == 0)


func get_slot_heat(slot: int) -> float:
	return _heat_levels[clampi(slot, 0, 3)]


func set_reload_progress(t: float) -> void:
	_reload_t = clampf(t, 0.0, 1.0)


## Animates the bolt / loose shells that exist in the authored GLBs.  The main
## pose arc is handled in update_rig; this adds the mechanical detail.
func _apply_reload_parts(t: float) -> void:
	if _reload_parts.is_empty():
		return
	var bolt_pull := sin(clampf((t - 0.52) / 0.36, 0.0, 1.0) * PI)
	var shell_out := sin(clampf((t - 0.16) / 0.34, 0.0, 1.0) * PI)
	for part in _reload_parts:
		var mi: MeshInstance3D = part.get("node", null) as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		var base_pos: Vector3 = part.get("pos", Vector3.ZERO)
		var base_rot: Vector3 = part.get("rot", Vector3.ZERO)
		if String(part.get("kind", "")) == "bolt":
			mi.position = base_pos + Vector3(0.0, 0.0, 0.055 * bolt_pull)
			mi.rotation = base_rot + Vector3(0.0, 0.0, 0.06 * bolt_pull)
		else:
			mi.position = base_pos + Vector3(0.020 * shell_out,
					-0.014 * shell_out, 0.014 * shell_out)
			mi.rotation = base_rot


func update_rig(delta: float, look_delta: Vector2, move_speed: float, ads: bool, cam: Camera3D) -> void:
	if _weapon == null:
		return

	# Cool all barrels gradually and drive active slot heat/smoke.
	for i in range(4):
		if _heat_levels[i] > 0.0:
			var cool := 0.11 if i == 0 else (0.14 if i == 1 else 0.12)
			_heat_levels[i] = maxf(_heat_levels[i] - cool * delta, 0.0)
			var fxi: Variant = _fx_cache.get(i, null)
			if fxi is Dictionary:
				var di := fxi as Dictionary
				WeaponFxScript.set_heat(di.get("heat_mats", []), _heat_levels[i])
				var rigi := di.get("rig", {}) as Dictionary
				WeaponFxScript.update_heat_smoke(rigi.get("heat_smoke", null) as GPUParticles3D, _heat_levels[i])

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		var fx_cur: Variant = _fx_cache.get(_slot, null)
		if fx_cur is Dictionary:
			WeaponFxScript.decay_muzzle_fx((fx_cur as Dictionary).get("rig", {}) as Dictionary, _flash_timer)

	# Spring-damped recoil recovery.
	var k: float = 95.0
	var c: float = 14.0
	_recoil_vel += (-k * _recoil_pos - c * _recoil_vel) * delta
	_recoil_pos += _recoil_vel * delta
	_recoil_pitch_vel += (-k * _recoil_pitch - c * _recoil_pitch_vel) * delta
	_recoil_pitch += _recoil_pitch_vel * delta

	var ads_factor: float = 0.25 if ads else 1.0
	var sway_target: Vector2 = (-look_delta * 0.0006).limit_length(0.05) * ads_factor
	_sway = _sway.lerp(sway_target, clampf(delta * 8.0, 0.0, 1.0))

	var moving: float = clampf(move_speed / 6.0, 0.0, 1.5)
	_bob_amount = lerpf(_bob_amount, moving * ads_factor, clampf(delta * 6.0, 0.0, 1.0))
	_bob_phase += delta * (6.0 + move_speed * 0.9)
	var bob: Vector3 = Vector3(
		cos(_bob_phase * 0.5) * 0.008,
		absf(sin(_bob_phase * 0.5)) * 0.012,
		0.0) * _bob_amount

	var reload_dip: float = sin(_reload_t * PI)
	var pose_in := smoothstep(0.0, 0.18, _reload_t)
	var pose_out := 1.0 - smoothstep(0.74, 1.0, _reload_t)
	var pose: float = pose_in * pose_out
	var pump := sin(_reload_t * TAU) * 0.5
	var reload_offset: Vector3 = Vector3(-0.02 * pose,
			-0.105 * pose + pump * 0.008 * pose,
			0.030 * pose + pump * 0.008 * pose)
	var reload_rot: Vector3 = Vector3(0.26 * pose, 0.08 * pose, 0.30 * pose)
	_apply_reload_parts(_reload_t)

	var base: Vector3 = Vector3.ZERO
	if ads and _slot != 3:
		base = _ads_offset
	var target_pos: Vector3 = base + bob + reload_offset \
		+ Vector3(_sway.x, _sway.y, _recoil_pos)
	var w: float = clampf(delta * 14.0, 0.0, 1.0)
	position = position.lerp(target_pos, w)

	var target_rot: Vector3 = Vector3(
		_recoil_pitch + _sway.y * 0.8 + reload_rot.x,
		_sway.x * 0.8 + reload_rot.y,
		reload_rot.z + (0.06 * reload_dip if _reload_t > 0.0 else 0.0))
	rotation = rotation.lerp(target_rot, w)

	if cam != null:
		cam.fov = lerpf(cam.fov, FOV_ADS if ads else FOV_HIP, clampf(delta * 10.0, 0.0, 1.0))


func get_muzzle_global(fallback_cam: Camera3D) -> Vector3:
	if _weapon != null and is_instance_valid(_weapon):
		var m: Node = _weapon.find_child("MuzzlePoint", true, false)
		var m3: Node3D = m as Node3D
		if m3 != null:
			return m3.global_position
	if fallback_cam != null:
		return fallback_cam.global_position - fallback_cam.global_transform.basis.z * 0.75
	return global_position


func _disable_shadows(node: Node) -> void:
	var gi: GeometryInstance3D = node as GeometryInstance3D
	if gi != null:
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)


func _apply_optic_materials(node: Node) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		var node_key := String(mi.name).to_lower()
		var mesh_key := String(mi.mesh.resource_name).to_lower()
		for surf in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(surf)
			var mname := mat.resource_name.to_lower() if mat != null else ""
			var sname: String = (mi.mesh as ArrayMesh).surface_get_name(surf).to_lower() if mi.mesh is ArrayMesh else ""
			var key := "%s %s %s %s" % [node_key, mesh_key, mname, sname]
			if key.contains("optic_glass"):
				var gm := StandardMaterial3D.new()
				gm.resource_name = "optic_glass"
				gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				gm.albedo_color = Color(0.14, 0.62, 0.52, 0.16)
				gm.cull_mode = BaseMaterial3D.CULL_DISABLED
				gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				gm.render_priority = 2
				mi.set_surface_override_material(surf, gm)
			elif key.contains("reticle_dot"):
				var rm := StandardMaterial3D.new()
				rm.resource_name = "reticle_dot"
				rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				rm.albedo_color = Color(0.14, 1.0, 0.36, 0.96)
				rm.render_priority = 3
				mi.set_surface_override_material(surf, rm)
	for child in node.get_children():
		_apply_optic_materials(child)
