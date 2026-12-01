class_name FpsWeaponRig
extends Node3D

const WEAPON_PATHS: Array[String] = [
	"res://Assets/weapons/fps/fps_shotgun.glb",
	"res://Assets/weapons/fps/fps_rifle.glb",
	"res://Assets/weapons/fps/fps_manpads.glb",
	"res://Assets/weapons/fps/fps_aa_turret.glb",
]
const ADS_OFFSET: Vector3 = Vector3(-0.04, 0.015, 0.02)
const FOV_HIP: float = 78.0
const FOV_ADS: float = 54.0

var _cache: Dictionary = {}
var _slot: int = -1
var _weapon: Node3D = null
var _recoil_pos: float = 0.0
var _recoil_vel: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_pitch_vel: float = 0.0
var _reload_t: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _bob_amount: float = 0.0


func _exit_tree() -> void:
	for key in _cache:
		var node: Node3D = _cache[key] as Node3D
		if node != null and is_instance_valid(node) and node.get_parent() == null:
			node.free()
	_cache.clear()


func select_slot(slot: int) -> void:
	var s: int = clampi(slot, 0, WEAPON_PATHS.size() - 1)
	if s == _slot and _weapon != null:
		return
	if _weapon != null and is_instance_valid(_weapon) and _weapon.get_parent() == self:
		remove_child(_weapon)
	_slot = s
	_weapon = null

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
	_recoil_pos = 0.0
	_recoil_vel = 0.0
	_recoil_pitch = 0.0
	_recoil_pitch_vel = 0.0
	_reload_t = 0.0


func add_recoil(kick_back: float, pitch_kick: float) -> void:
	_recoil_vel += kick_back * 12.0
	_recoil_pitch_vel += pitch_kick * 12.0


func set_reload_progress(t: float) -> void:
	_reload_t = clampf(t, 0.0, 1.0)


func update_rig(delta: float, look_delta: Vector2, move_speed: float, ads: bool, cam: Camera3D) -> void:
	if _weapon == null:
		return

	# Spring-damped recoil recovery.
	var k: float = 90.0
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
	var reload_offset: Vector3 = Vector3(0.0, -0.18 * reload_dip, 0.04 * reload_dip)

	var base: Vector3 = Vector3.ZERO
	if ads and _slot != 3:
		base = ADS_OFFSET
	var target_pos: Vector3 = base + bob + reload_offset \
		+ Vector3(_sway.x, _sway.y, _recoil_pos)
	var w: float = clampf(delta * 14.0, 0.0, 1.0)
	position = position.lerp(target_pos, w)

	var target_rot: Vector3 = Vector3(
		_recoil_pitch + _sway.y * 0.8 - 0.35 * reload_dip,
		_sway.x * 0.8,
		0.25 * reload_dip)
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
		for surf in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(surf)
			if mat is BaseMaterial3D:
				var mname := mat.resource_name.to_lower()
				if mname.contains("optic_glass"):
					var gm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					gm.albedo_color = Color(0.18, 0.55, 0.48, 0.22)
					gm.roughness = 0.05
					gm.metallic = 0.1
					gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
					mi.set_surface_override_material(surf, gm)
				elif mname.contains("reticle_dot"):
					var rm := StandardMaterial3D.new()
					rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					rm.albedo_color = Color(0.18, 1.0, 0.40, 0.95)
					rm.emission_enabled = true
					rm.emission = Color(0.18, 1.0, 0.40)
					rm.emission_energy_multiplier = 2.2
					mi.set_surface_override_material(surf, rm)
	for child in node.get_children():
		_apply_optic_materials(child)
