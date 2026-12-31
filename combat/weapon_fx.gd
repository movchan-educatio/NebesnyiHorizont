## Shared App-Store-grade weapon VFX: blackbody barrel heat glow shader,
## world-space muzzle blast puffs, rising thermal barrel smoke wisps,
## crossed-star volumetric muzzle flash + light, and tumbling ejected shells.
class_name WeaponFx
extends RefCounted

const MAX_ACTIVE_CASINGS := 12
const CASING_POOL_CAP := 16
const IMPACT_POOL_CAP := 16
const BLAST_POOL_CAP := 4
const HEAT_SMOKE_POOL_CAP := 4
const BLAST_MIN_RESTART_MS := 55
const ExplosionScript = preload("res://combat/explosion.gd")

static var _heat_shader: Shader = null
static var _smoke_tex: ImageTexture = null
static var _flash_tex: ImageTexture = null
static var _smoke_quad: QuadMesh = null
static var _heat_wisp_quad: QuadMesh = null
static var _flash_mesh: ArrayMesh = null
static var _flash_core_mesh: ArrayMesh = null
static var _shell_brass_mesh: CylinderMesh = null
static var _shell_shotgun_hull_mesh: CylinderMesh = null
static var _shell_shotgun_brass_mesh: CylinderMesh = null
static var _shell_brass_mat: StandardMaterial3D = null
static var _shell_red_mat: StandardMaterial3D = null
static var _casing_pool: Array = []
static var _active_casings: int = 0
static var _active_casing_states: Array[Dictionary] = []
static var _impact_pool: Array[MeshInstance3D] = []
static var _active_impacts: Array[Dictionary] = []
static var _impact_quad_mesh: QuadMesh = null
static var _casing_runner: Node = null
static var _blast_pool: Array[GPUParticles3D] = []
static var _heat_smoke_pool: Array[GPUParticles3D] = []
static var _blast_proc_mat: ParticleProcessMaterial = null
static var _heat_proc_mat: ParticleProcessMaterial = null
static var _last_blast_ms: int = -1000
static var _world_flash_pool: Array[Node3D] = []
static var _active_world_flashes: Array[Dictionary] = []
const WORLD_FLASH_POOL_CAP := 24


class _BallisticCasingRunner:
	extends Node

	func _physics_process(delta: float) -> void:
		for i in range(WeaponFx._active_casing_states.size() - 1, -1, -1):
			var st: Dictionary = WeaponFx._active_casing_states[i]
			var casing := st.get("node", null) as Node3D
			var life := float(st.get("life", 0.0)) - delta
			if casing == null or not is_instance_valid(casing) or casing.is_queued_for_deletion() or not casing.is_inside_tree():
				WeaponFx._active_casing_states.remove_at(i)
				WeaponFx._active_casings = maxi(0, WeaponFx._active_casings - 1)
				continue
			if life <= 0.0:
				WeaponFx._active_casing_states.remove_at(i)
				WeaponFx._release_casing(casing)
				continue
			var vel: Vector3 = st["vel"]
			vel.y -= 9.8 * delta
			casing.global_position += vel * delta
			var spin: Vector3 = st["spin"]
			casing.rotate_object_local(Vector3.RIGHT, spin.x * delta)
			casing.rotate_object_local(Vector3.UP, spin.y * delta)
			st["vel"] = vel
			st["life"] = life

		for i in range(WeaponFx._active_impacts.size() - 1, -1, -1):
			var imp: Dictionary = WeaponFx._active_impacts[i]
			var mi := imp.get("node", null) as MeshInstance3D
			var life := float(imp.get("life", 0.0)) - delta
			if mi == null or not is_instance_valid(mi) or mi.is_queued_for_deletion() or not mi.is_inside_tree():
				WeaponFx._active_impacts.remove_at(i)
				continue
			if life <= 0.0:
				WeaponFx._active_impacts.remove_at(i)
				WeaponFx._release_impact_fx(mi)
				continue
			var max_life := maxf(float(imp.get("max_life", 0.3)), 0.02)
			var t := 1.0 - clampf(life / max_life, 0.0, 1.0)
			var vel: Vector3 = imp["vel"]
			vel *= maxf(0.0, 1.0 - delta * 3.8)
			mi.global_position += vel * delta
			var s0 := float(imp.get("scale_start", 0.2))
			var s1 := float(imp.get("scale_end", 0.7))
			mi.scale = Vector3.ONE * lerpf(s0, s1, t)
			var mat := mi.material_override as StandardMaterial3D
			if mat != null:
				var a0 := float(imp.get("alpha_start", 0.6))
				mat.albedo_color.a = a0 * (1.0 - t) * (1.0 - t)
			imp["vel"] = vel
			imp["life"] = life

		for i in range(WeaponFx._active_world_flashes.size() - 1, -1, -1):
			var wf: Dictionary = WeaponFx._active_world_flashes[i]
			var root_f := wf.get("node", null) as Node3D
			var life := float(wf.get("life", 0.0)) - delta
			if root_f == null or not is_instance_valid(root_f) or root_f.is_queued_for_deletion() or not root_f.is_inside_tree():
				WeaponFx._active_world_flashes.remove_at(i)
				continue
			if life <= 0.0:
				WeaponFx._active_world_flashes.remove_at(i)
				WeaponFx._release_world_flash(root_f)
				continue
			var max_l := maxf(float(wf.get("max_life", 0.09)), 0.015)
			var t := 1.0 - clampf(life / max_l, 0.0, 1.0)
			var s0 := float(wf.get("s0", 1.0))
			var s1 := float(wf.get("s1", 1.8))
			root_f.scale = Vector3.ONE * lerpf(s0, s1, sqrt(t))
			var omat := wf.get("outer_mat", null) as StandardMaterial3D
			if omat != null:
				omat.albedo_color.a = clampf((1.0 - t) * (1.0 - t * 0.4), 0.0, 1.0)
			var cmat := wf.get("core_mat", null) as StandardMaterial3D
			if cmat != null:
				cmat.albedo_color.a = clampf(1.0 - t * 1.45, 0.0, 1.0)
			wf["life"] = life

		if WeaponFx._active_casing_states.is_empty() and WeaponFx._active_impacts.is_empty() and WeaponFx._active_world_flashes.is_empty():
			set_physics_process(false)


static func _get_heat_shader() -> Shader:
	if _heat_shader != null:
		return _heat_shader
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back;

uniform float heat_level : hint_range(0.0, 1.0) = 0.0;
uniform vec3 breech_local = vec3(0.0, 0.0, 0.0);
uniform vec3 barrel_dir = vec3(0.0, 0.0, -1.0);
uniform float barrel_len = 0.5;

varying float v_tip_t;

void vertex() {
	v_tip_t = clamp(dot(VERTEX - breech_local, barrel_dir) / max(barrel_len, 0.05), 0.0, 1.0);
}

void fragment() {
	// Glow concentrates along the forward barrel & muzzle crown, zero at breech/hands.
	float mask = smoothstep(0.14, 0.85, v_tip_t);
	float h = clamp((heat_level - 0.04) * 1.25, 0.0, 1.0) * mask;
	float shimmer = 0.90 + 0.10 * sin(TIME * 8.5 + v_tip_t * 16.0);
	h *= shimmer;
	vec3 dark_cherry = vec3(0.72, 0.04, 0.006);
	vec3 bright_red = vec3(1.00, 0.24, 0.02);
	vec3 orange_hot = vec3(1.00, 0.72, 0.18);
	vec3 col = mix(dark_cherry, bright_red, smoothstep(0.04, 0.45, h));
	col = mix(col, orange_hot, smoothstep(0.45, 0.92, h));
	ALBEDO = col * (h * 3.4);
	ALPHA = clamp(h * 0.96, 0.0, 0.96);
}
"""
	_heat_shader = sh
	return _heat_shader


static func _get_smoke_texture() -> ImageTexture:
	if _smoke_tex != null:
		return _smoke_tex
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 48151
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var lobe := 0.84 + 0.16 * sin(ang * 3.0 + 0.6) * cos(ang * 2.0 - 0.5)
			var d := clampf(r / lobe + rng.randf_range(-0.07, 0.07), 0.0, 1.0)
			var a := clampf(pow(1.0 - d, 1.85), 0.0, 1.0)
			var shade := lerpf(0.95, 0.72, d)
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	_smoke_tex = ImageTexture.create_from_image(img)
	return _smoke_tex


static func _get_flash_texture() -> ImageTexture:
	if _flash_tex != null:
		return _flash_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var rays := pow(maxf(0.0, cos(ang * 3.0)), 6.0) * 0.72 + pow(maxf(0.0, sin(ang * 2.0 + 0.35)), 8.0) * 0.58
			var cross_star := maxf(exp(-absf(dx) * 9.5) * exp(-absf(dy) * 2.0),
					exp(-absf(dy) * 9.5) * exp(-absf(dx) * 2.0))
			var spike := maxf(cross_star, rays * exp(-r * 2.2))
			var core := exp(-r * r * 7.2)
			var halo := clampf(1.0 - r, 0.0, 1.0) * 0.28
			var v := clampf(core * 1.1 + spike * 0.85 + halo, 0.0, 1.0)
			var g_ch := lerpf(0.68, 0.99, clampf(core * 0.85 + v * 0.35, 0.0, 1.0))
			var b_ch := lerpf(0.22, 0.92, clampf(core * 1.15, 0.0, 1.0))
			img.set_pixel(x, y, Color(1.0, g_ch, b_ch, v))
	_flash_tex = ImageTexture.create_from_image(img)
	return _flash_tex


static func _get_smoke_quad() -> QuadMesh:
	if _smoke_quad == null:
		_smoke_quad = QuadMesh.new()
		_smoke_quad.size = Vector2(0.56, 0.56)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = _get_smoke_texture()
		_smoke_quad.material = mat
	return _smoke_quad


static func _get_heat_wisp_quad() -> QuadMesh:
	if _heat_wisp_quad == null:
		_heat_wisp_quad = QuadMesh.new()
		_heat_wisp_quad.size = Vector2(0.22, 0.22)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = _get_smoke_texture()
		_heat_wisp_quad.material = mat
	return _heat_wisp_quad


static func _get_flash_mesh() -> ArrayMesh:
	if _flash_mesh != null:
		return _flash_mesh
	var q1 := QuadMesh.new()
	q1.size = Vector2(0.38, 0.22)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three intersecting axial star planes (0, 60, 120 deg) along -Z + radial front star quad.
	for deg in [0.0, 60.0, 120.0]:
		var b := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.FORWARD, deg_to_rad(deg))
		st.append_from(q1, 0, Transform3D(b, Vector3(0.0, 0.0, -0.13)))
	var qf := QuadMesh.new()
	qf.size = Vector2(0.28, 0.28)
	st.append_from(qf, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.045)))
	_flash_mesh = st.commit()
	return _flash_mesh


static func _get_flash_core_mesh() -> ArrayMesh:
	if _flash_core_mesh != null:
		return _flash_core_mesh
	var qc := QuadMesh.new()
	qc.size = Vector2(0.18, 0.12)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(qc, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, -0.06)))
	st.append_from(qc, 0, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.0, -0.06)))
	var qf := QuadMesh.new()
	qf.size = Vector2(0.15, 0.15)
	st.append_from(qf, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.025)))
	_flash_core_mesh = st.commit()
	return _flash_core_mesh


static func find_muzzle_node(weapon_root: Node3D) -> Node3D:
	if weapon_root == null or not is_instance_valid(weapon_root):
		return null
	var m := weapon_root.find_child("MuzzlePoint", true, false)
	if m == null:
		m = weapon_root.find_child("Muzzle_Point", true, false)
	return m as Node3D


static func _is_barrel_heat_candidate(mi: MeshInstance3D) -> bool:
	if mi == null or mi.mesh == null:
		return false
	var nm := String(mi.name).to_lower()
	for bad in ["glove", "sleeve", "grip", "optic", "reticle", "glass", "shell", "brass",
			"polymer", "tan", "hand", "arm", "rail", "clamp", "trunnion", "bolt",
			"mount", "spring", "receiver", "cradle", "box", "ammo"]:
		if nm.contains(bad):
			return false
	for good in ["steel", "gunmetal", "olive", "barrel", "muzzle", "tube", "payload_", "detail_material", "mg", "shotgun", "mortar", "rocket", "blunderbuss"]:
		if nm.contains(good):
			return true
	for s in range(mi.mesh.get_surface_count()):
		var mat := mi.get_active_material(s)
		if mat != null:
			var mname := mat.resource_name.to_lower()
			if mname.contains("steel") or mname.contains("gunmetal") or mname.contains("olive_metal"):
				return true
	return false


## Applies the additive blackbody heat shader as material_overlay on barrel metal
## meshes and returns the created ShaderMaterials so callers can drive heat_level.
static func attach_barrel_heat(weapon_root: Node3D, muzzle_node: Node3D = null) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	if weapon_root == null or not is_instance_valid(weapon_root):
		return mats
	var muzzle := muzzle_node if (muzzle_node != null and is_instance_valid(muzzle_node)) else find_muzzle_node(weapon_root)
	var sh := _get_heat_shader()
	var in_tree := weapon_root.is_inside_tree()
	var root_pos := weapon_root.global_position if in_tree else Vector3.ZERO
	var muzzle_pos := (muzzle.global_position if in_tree else muzzle.position) if muzzle != null else (root_pos - (weapon_root.global_transform.basis.z if in_tree else Vector3.FORWARD) * 0.45)

	for child in weapon_root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if not _is_barrel_heat_candidate(mi):
			continue
		var aabb := mi.get_aabb()
		var p_root := mi.to_local(root_pos) if in_tree else Vector3.ZERO
		var p_muzzle := mi.to_local(muzzle_pos) if in_tree else Vector3(0.0, 0.0, -0.45)
		var dir := p_muzzle - p_root
		var len_b := dir.length()
		if len_b < 0.05:
			dir = Vector3(0.0, 0.0, -1.0)
			len_b = maxf(aabb.size.z, 0.35)
			p_root = Vector3(aabb.get_center().x, aabb.get_center().y, aabb.end.z)
		else:
			dir /= len_b
		var smat := ShaderMaterial.new()
		smat.shader = sh
		smat.set_shader_parameter("heat_level", 0.0)
		smat.set_shader_parameter("breech_local", p_root)
		smat.set_shader_parameter("barrel_dir", dir)
		smat.set_shader_parameter("barrel_len", len_b)
		mi.material_overlay = smat
		mats.append(smat)
	if mats.is_empty():
		var best_mi: MeshInstance3D = null
		var best_vol := -1.0
		for child in weapon_root.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi == null or mi.mesh == null or String(mi.name).to_lower().contains("mount"):
				continue
			var sz := mi.get_aabb().size
			var vol := sz.x * sz.y * sz.z
			if vol > best_vol:
				best_vol = vol
				best_mi = mi
		if best_mi != null:
			var aabb := best_mi.get_aabb()
			var smat := ShaderMaterial.new()
			smat.shader = sh
			smat.set_shader_parameter("heat_level", 0.0)
			smat.set_shader_parameter("breech_local", Vector3(aabb.get_center().x, aabb.get_center().y, aabb.end.z))
			smat.set_shader_parameter("barrel_dir", Vector3(0.0, 0.0, -1.0))
			smat.set_shader_parameter("barrel_len", maxf(aabb.size.z, 0.25))
			best_mi.material_overlay = smat
			mats.append(smat)
	return mats


static func set_heat(mats: Array[ShaderMaterial], heat: float) -> void:
	var h := clampf(heat, 0.0, 1.0)
	for smat in mats:
		if smat != null and is_instance_valid(smat):
			smat.set_shader_parameter("heat_level", h)


static func _is_mobile_perf() -> bool:
	return OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or QualityManager.get_active_level() == QualityManager.Level.LOW


static func _get_blast_proc_material() -> ParticleProcessMaterial:
	if _blast_proc_mat != null:
		return _blast_proc_mat
	var bproc := ParticleProcessMaterial.new()
	bproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	bproc.emission_sphere_radius = 0.03
	bproc.direction = Vector3(0.0, 0.08, -1.0)
	bproc.spread = 24.0
	bproc.initial_velocity_min = 4.2
	bproc.initial_velocity_max = 7.8
	bproc.gravity = Vector3(0.0, 1.35, 0.0)
	bproc.damping_min = 4.5
	bproc.damping_max = 7.5
	bproc.lifetime_randomness = 0.32
	bproc.angular_velocity_min = -64.0
	bproc.angular_velocity_max = 64.0
	bproc.scale_min = 0.45
	bproc.scale_max = 1.10
	var sc_curve := Curve.new()
	sc_curve.max_value = 1.8
	sc_curve.add_point(Vector2(0.0, 0.38))
	sc_curve.add_point(Vector2(0.35, 0.95))
	sc_curve.add_point(Vector2(1.0, 1.48))
	var sc_tex := CurveTexture.new()
	sc_tex.curve = sc_curve
	bproc.scale_curve = sc_tex
	bproc.angle_min = -180.0
	bproc.angle_max = 180.0
	var bgrad := Gradient.new()
	bgrad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	bgrad.colors = PackedColorArray([
		Color(0.52, 0.50, 0.48, 0.82),
		Color(0.72, 0.72, 0.74, 0.48),
		Color(0.58, 0.60, 0.62, 0.0),
	])
	var btex := GradientTexture1D.new()
	btex.gradient = bgrad
	bproc.color_ramp = btex
	_blast_proc_mat = bproc
	return _blast_proc_mat


static func _get_heat_proc_material() -> ParticleProcessMaterial:
	if _heat_proc_mat != null:
		return _heat_proc_mat
	var hproc := ParticleProcessMaterial.new()
	hproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	hproc.emission_sphere_radius = 0.015
	hproc.direction = Vector3(0.0, 1.0, -0.15)
	hproc.spread = 15.0
	hproc.initial_velocity_min = 0.22
	hproc.initial_velocity_max = 0.56
	hproc.gravity = Vector3(0.0, 0.65, 0.0)
	hproc.damping_min = 0.55
	hproc.damping_max = 1.15
	hproc.scale_min = 0.35
	hproc.scale_max = 0.72
	var sc_curve := Curve.new()
	sc_curve.max_value = 1.8
	sc_curve.add_point(Vector2(0.0, 0.28))
	sc_curve.add_point(Vector2(0.35, 0.95))
	sc_curve.add_point(Vector2(1.0, 1.78))
	var sc_tex := CurveTexture.new()
	sc_tex.curve = sc_curve
	hproc.scale_curve = sc_tex
	hproc.angle_min = -180.0
	hproc.angle_max = 180.0
	hproc.angular_velocity_min = -32.0
	hproc.angular_velocity_max = 32.0
	var hgrad := Gradient.new()
	hgrad.offsets = PackedFloat32Array([0.0, 0.16, 0.55, 1.0])
	hgrad.colors = PackedColorArray([
		Color(0.78, 0.82, 0.86, 0.00),
		Color(0.76, 0.79, 0.84, 0.26),
		Color(0.68, 0.71, 0.75, 0.14),
		Color(0.60, 0.63, 0.66, 0.00),
	])
	var htex := GradientTexture1D.new()
	htex.gradient = hgrad
	hproc.color_ramp = htex
	_heat_proc_mat = hproc
	return _heat_proc_mat


static func _pop_particle_pool(pool: Array[GPUParticles3D]) -> GPUParticles3D:
	while not pool.is_empty():
		var gp := pool.pop_back() as GPUParticles3D
		if gp != null and is_instance_valid(gp) and not gp.is_queued_for_deletion():
			gp.visible = true
			gp.process_mode = Node.PROCESS_MODE_INHERIT
			gp.emitting = false
			return gp
	return null


static func _create_blast_particles() -> GPUParticles3D:
	var blast := GPUParticles3D.new()
	blast.name = "MuzzleBlastPuff"
	# Fixed capacity avoids iOS Metal buffer reallocation stalls on rapid MG bursts.
	blast.amount = 14 if _is_mobile_perf() else 20
	blast.lifetime = 0.55
	blast.one_shot = true
	blast.explosiveness = 0.92
	blast.local_coords = false
	blast.emitting = false
	blast.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	blast.process_material = _get_blast_proc_material()
	blast.draw_pass_1 = _get_smoke_quad()
	return blast


static func _acquire_blast_particles() -> GPUParticles3D:
	var blast := _pop_particle_pool(_blast_pool)
	if blast == null:
		blast = _create_blast_particles()
	blast.amount_ratio = 1.0
	return blast


static func _create_heat_smoke_particles() -> GPUParticles3D:
	var heat_smoke := GPUParticles3D.new()
	heat_smoke.name = "BarrelHeatSmoke"
	heat_smoke.amount = 14 if _is_mobile_perf() else 22
	heat_smoke.lifetime = 2.05
	heat_smoke.one_shot = false
	heat_smoke.local_coords = false
	heat_smoke.emitting = false
	heat_smoke.amount_ratio = 0.0
	heat_smoke.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
	heat_smoke.process_material = _get_heat_proc_material()
	heat_smoke.draw_pass_1 = _get_heat_wisp_quad()
	return heat_smoke


static func _acquire_heat_smoke_particles() -> GPUParticles3D:
	var heat_smoke := _pop_particle_pool(_heat_smoke_pool)
	if heat_smoke == null:
		heat_smoke = _create_heat_smoke_particles()
	heat_smoke.amount_ratio = 0.0
	return heat_smoke


static func _park_pooled_particles(gp: GPUParticles3D, pool: Array[GPUParticles3D], cap: int) -> void:
	if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion():
		return
	if not gp.is_inside_tree():
		# Scene teardown (_exit_tree during a map switch): the incoming
		# scene is still busy setting up, so parking into its pool root
		# fails add_child and leaks orphans. Freeing is cheap here; live
		# rebinds (setup) still park normally below.
		gp.queue_free()
		return
	gp.emitting = false
	gp.visible = false
	if pool.size() >= cap:
		gp.queue_free()
		return
	var root := ExplosionScript.vfx_pool_root(gp)
	if root != null and is_instance_valid(root) and root.is_inside_tree():
		if gp.get_parent() != root:
			if gp.get_parent() != null:
				gp.reparent(root, false)
			else:
				root.add_child(gp)
		gp.process_mode = Node.PROCESS_MODE_DISABLED
		pool.append(gp)
	else:
		if gp.get_parent() != null:
			gp.get_parent().remove_child(gp)
		gp.queue_free()


static func release_muzzle_rig(rig: Dictionary) -> void:
	if rig.is_empty():
		return
	_park_pooled_particles(rig.get("blast", null) as GPUParticles3D, _blast_pool, BLAST_POOL_CAP)
	_park_pooled_particles(rig.get("heat_smoke", null) as GPUParticles3D, _heat_smoke_pool, HEAT_SMOKE_POOL_CAP)
	for k in ["flash", "core", "light"]:
		var n := rig.get(k, null) as Node
		if n != null and is_instance_valid(n) and not n.is_queued_for_deletion():
			n.queue_free()
	rig.clear()


## Builds [blast_smoke, heat_smoke, muzzle_flash_mesh, muzzle_light] parented to anchor.
static func build_muzzle_rig(anchor: Node3D, flash_scale: float = 1.0,
		flash_wide: Vector3 = Vector3.ONE) -> Dictionary:
	if anchor == null or not is_instance_valid(anchor):
		return {}
	var blast := _acquire_blast_particles()
	if blast.get_parent() != null:
		blast.reparent(anchor, false)
	else:
		anchor.add_child(blast)
	blast.position = Vector3.ZERO
	blast.scale = Vector3.ONE * clampf(flash_scale, 0.75, 1.5)
	blast.emitting = false

	var heat_smoke := _acquire_heat_smoke_particles()
	if heat_smoke.get_parent() != null:
		heat_smoke.reparent(anchor, false)
	else:
		anchor.add_child(heat_smoke)
	heat_smoke.position = Vector3.ZERO
	heat_smoke.scale = Vector3.ONE * clampf(flash_scale, 0.85, 1.35)
	heat_smoke.emitting = false
	heat_smoke.amount_ratio = 0.0

	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	flash_mat.albedo_texture = _get_flash_texture()
	flash_mat.albedo_color = Color(1.0, 0.92, 0.68, 0.95)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.72, 0.28)
	flash_mat.emission_energy_multiplier = 3.8

	var flash := MeshInstance3D.new()
	flash.name = "VolumetricMuzzleFlash"
	flash.mesh = _get_flash_mesh()
	flash.material_override = flash_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.scale = flash_wide * flash_scale
	flash.set_meta("base_flash_scale", flash_scale)
	flash.set_meta("base_flash_wide", flash_wide)
	flash.visible = false
	anchor.add_child(flash)

	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	core_mat.albedo_texture = _get_flash_texture()
	core_mat.albedo_color = Color(1.0, 0.99, 0.90, 0.98)
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.96, 0.78)
	core_mat.emission_energy_multiplier = 6.2

	var core := MeshInstance3D.new()
	core.name = "MuzzleFlashCore"
	core.mesh = _get_flash_core_mesh()
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = flash_wide * flash_scale
	core.visible = false
	anchor.add_child(core)

	var light := OmniLight3D.new()
	light.name = "MuzzleFlashLight"
	light.light_color = Color(1.0, 0.82, 0.50)
	light.light_energy = 0.0
	light.omni_range = 8.0
	light.shadow_enabled = false
	light.visible = false
	anchor.add_child(light)

	# A freshly built rig must be fully dark: flash/core meshes hidden,
	# particles not emitting, light off.  trigger_muzzle_fx() is the only
	# path that turns a rig on, and only for a real shot pulse.
	blast.emitting = false
	heat_smoke.emitting = false
	flash.visible = false
	core.visible = false
	light.visible = false
	light.light_energy = 0.0

	return {
		"blast": blast,
		"heat_smoke": heat_smoke,
		"flash": flash,
		"flash_mat": flash_mat,
		"core": core,
		"core_mat": core_mat,
		"light": light,
		"flash_wide": flash_wide,
	}


static func update_heat_smoke(heat_smoke: GPUParticles3D, heat: float,
		post_burst_linger: float = 0.0, airspeed: float = 0.0) -> void:
	if heat_smoke == null or not is_instance_valid(heat_smoke):
		return
	var smoke_drive := clampf(maxf((heat - 0.10) * 1.25, post_burst_linger * 0.42), 0.0, 1.0)
	var air_atten := lerpf(1.0, 0.38, clampf((airspeed - 12.0) / 28.0, 0.0, 1.0))
	var eff := smoke_drive * air_atten
	var active := eff > 0.05
	heat_smoke.emitting = active
	if active:
		heat_smoke.amount_ratio = clampf(eff, 0.14, 1.0)
	else:
		heat_smoke.amount_ratio = 0.0


static func trigger_muzzle_fx(rig: Dictionary, flash_scale: float = 1.0,
		is_heavy: bool = false, flash_wide: Vector3 = Vector3.ZERO) -> void:
	if rig.is_empty():
		return
	var blast := rig.get("blast", null) as GPUParticles3D
	if blast != null and is_instance_valid(blast):
		var now_ms := Time.get_ticks_msec()
		if is_heavy or now_ms - _last_blast_ms >= BLAST_MIN_RESTART_MS:
			_last_blast_ms = now_ms
			blast.amount_ratio = 1.0 if is_heavy else 0.58
			blast.restart()
			blast.emitting = true
	var wide := flash_wide if flash_wide.length_squared() > 0.01 \
			else (rig.get("flash_wide", Vector3.ONE) as Vector3)
	var max_dur := 0.052 if is_heavy else 0.042
	var flash := rig.get("flash", null) as MeshInstance3D
	if flash != null and is_instance_valid(flash):
		flash.visible = true
		flash.set_meta("base_flash_scale", flash_scale)
		flash.set_meta("base_flash_wide", wide)
		flash.set_meta("flash_max_dur", max_dur)
		flash.rotation.z = randf() * TAU
		flash.scale = wide * flash_scale * randf_range(0.92, 1.20)
	var fmat := rig.get("flash_mat", null) as StandardMaterial3D
	if fmat != null and is_instance_valid(fmat):
		fmat.albedo_color.a = 0.96
	var core := rig.get("core", null) as MeshInstance3D
	if core != null and is_instance_valid(core):
		core.visible = true
		core.rotation.z = randf() * TAU
		core.scale = wide * flash_scale * randf_range(0.88, 1.18)
	var cmat := rig.get("core_mat", null) as StandardMaterial3D
	if cmat != null and is_instance_valid(cmat):
		cmat.albedo_color.a = 0.98
	var light := rig.get("light", null) as OmniLight3D
	if light != null and is_instance_valid(light):
		var peak := 8.5 if is_heavy else 5.4
		light.set_meta("peak_energy", peak)
		light.visible = true
		light.light_energy = peak


static func decay_muzzle_fx(rig: Dictionary, flash_timer: float) -> void:
	if rig.is_empty():
		return
	var active := flash_timer > 0.0
	var flash := rig.get("flash", null) as MeshInstance3D
	var max_dur := float(flash.get_meta("flash_max_dur", 0.048)) if (flash != null and is_instance_valid(flash)) else 0.048
	var k := clampf(flash_timer / maxf(max_dur, 0.02), 0.0, 1.0)
	var k2 := k * k
	var bs := 1.0
	var bw := Vector3.ONE
	if flash != null and is_instance_valid(flash):
		flash.visible = active
		if active:
			bs = float(flash.get_meta("base_flash_scale", 1.0))
			bw = flash.get_meta("base_flash_wide", Vector3.ONE) as Vector3
			flash.scale = bw * bs * (0.42 + 0.58 * k)
	var fmat := rig.get("flash_mat", null) as StandardMaterial3D
	if fmat != null and is_instance_valid(fmat):
		fmat.albedo_color.a = k2
	var core := rig.get("core", null) as MeshInstance3D
	if core != null and is_instance_valid(core):
		core.visible = active
		if active:
			core.scale = bw * bs * (0.35 + 0.65 * k)
	var cmat := rig.get("core_mat", null) as StandardMaterial3D
	if cmat != null and is_instance_valid(cmat):
		cmat.albedo_color.a = k2
	var light := rig.get("light", null) as OmniLight3D
	if light != null and is_instance_valid(light):
		light.visible = active
		if active:
			light.light_energy = k2 * float(light.get_meta("peak_energy", 5.8))


static func _ensure_shell_resources() -> void:
	if _shell_brass_mesh == null:
		_shell_brass_mesh = CylinderMesh.new()
		_shell_brass_mesh.top_radius = 0.008
		_shell_brass_mesh.bottom_radius = 0.009
		_shell_brass_mesh.height = 0.045
		_shell_brass_mesh.radial_segments = 8
		_shell_brass_mat = StandardMaterial3D.new()
		_shell_brass_mat.albedo_color = Color(0.88, 0.69, 0.25)
		_shell_brass_mat.metallic = 0.90
		_shell_brass_mat.roughness = 0.24
	if _shell_shotgun_hull_mesh == null:
		_shell_shotgun_hull_mesh = CylinderMesh.new()
		_shell_shotgun_hull_mesh.top_radius = 0.011
		_shell_shotgun_hull_mesh.bottom_radius = 0.011
		_shell_shotgun_hull_mesh.height = 0.044
		_shell_shotgun_hull_mesh.radial_segments = 8
		_shell_shotgun_brass_mesh = CylinderMesh.new()
		_shell_shotgun_brass_mesh.top_radius = 0.0116
		_shell_shotgun_brass_mesh.bottom_radius = 0.0118
		_shell_shotgun_brass_mesh.height = 0.016
		_shell_shotgun_brass_mesh.radial_segments = 8
		_shell_red_mat = StandardMaterial3D.new()
		_shell_red_mat.albedo_color = Color(0.78, 0.08, 0.07)
		_shell_red_mat.roughness = 0.40


static func _ensure_casing_runner(parent: Node) -> void:
	if _casing_runner != null and is_instance_valid(_casing_runner) and _casing_runner.is_inside_tree():
		_casing_runner.process_mode = Node.PROCESS_MODE_PAUSABLE
		_casing_runner.set_physics_process(true)
		return
	var tree: SceneTree = null
	if parent != null and is_instance_valid(parent) and parent.is_inside_tree():
		tree = parent.get_tree()
	if tree == null:
		tree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var existing := tree.root.get_node_or_null("BallisticFxRunner")
	if existing != null and is_instance_valid(existing):
		_casing_runner = existing
		_casing_runner.process_mode = Node.PROCESS_MODE_PAUSABLE
		_casing_runner.set_physics_process(true)
		return
	var runner := _BallisticCasingRunner.new()
	runner.name = "BallisticFxRunner"
	runner.process_mode = Node.PROCESS_MODE_PAUSABLE
	tree.root.add_child(runner)
	_casing_runner = runner
	_casing_runner.set_physics_process(true)


static func _build_casing_node() -> Node3D:
	var casing := Node3D.new()
	casing.name = "ShellCasing"
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _shell_brass_mesh
	body.material_override = _shell_brass_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.rotation_degrees.x = 90.0
	casing.add_child(body)
	var brass_head := MeshInstance3D.new()
	brass_head.name = "BrassHead"
	brass_head.mesh = _shell_shotgun_brass_mesh
	brass_head.material_override = _shell_brass_mat
	brass_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	brass_head.rotation_degrees.x = 90.0
	brass_head.visible = false
	casing.add_child(brass_head)
	return casing


static func _build_impact_node() -> MeshInstance3D:
	if _impact_quad_mesh == null:
		_impact_quad_mesh = QuadMesh.new()
		_impact_quad_mesh.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = "ImpactFx"
	mi.mesh = _impact_quad_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = m
	return mi


static func _build_world_flash_node() -> Node3D:
	var node := Node3D.new()
	node.name = "VolMuzzleFlash"
	var outer := MeshInstance3D.new()
	outer.name = "Outer"
	outer.mesh = _get_flash_mesh()
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	outer_mat.albedo_texture = _get_flash_texture()
	outer_mat.emission_enabled = true
	outer.material_override = outer_mat
	node.add_child(outer)

	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = _get_flash_core_mesh()
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	core_mat.albedo_texture = _get_flash_texture()
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.98, 0.88)
	core_mat.emission_energy_multiplier = 9.5
	core.material_override = core_mat
	node.add_child(core)
	return node


static func prewarm(parent: Node = null) -> void:
	_get_heat_shader()
	_get_smoke_texture()
	_get_flash_texture()
	_get_smoke_quad()
	_get_heat_wisp_quad()
	_get_flash_mesh()
	_get_flash_core_mesh()
	_get_blast_proc_material()
	_get_heat_proc_material()
	_ensure_shell_resources()
	if _impact_quad_mesh == null:
		_impact_quad_mesh = QuadMesh.new()
		_impact_quad_mesh.size = Vector2.ONE
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	var root := ExplosionScript.vfx_pool_root(parent)
	if root == null:
		return
	_casing_pool = _casing_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _casing_pool.size() < 4:
		var casing := _build_casing_node()
		casing.visible = false
		root.add_child(casing)
		_casing_pool.append(casing)
	_blast_pool = _blast_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _blast_pool.size() < 2:
		var blast := _create_blast_particles()
		blast.visible = false
		blast.emitting = false
		blast.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(blast)
		_blast_pool.append(blast)
	_heat_smoke_pool = _heat_smoke_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _heat_smoke_pool.size() < 2:
		var hs := _create_heat_smoke_particles()
		hs.visible = false
		hs.emitting = false
		hs.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(hs)
		_heat_smoke_pool.append(hs)
	_impact_pool = _impact_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _impact_pool.size() < 6:
		var imp := _build_impact_node()
		imp.visible = false
		imp.set_meta("wf_pooled", true)
		root.add_child(imp)
		_impact_pool.append(imp)
	_world_flash_pool = _world_flash_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _world_flash_pool.size() < 6:
		var wf := _build_world_flash_node()
		wf.visible = false
		wf.set_meta("wf_pooled", true)
		root.add_child(wf)
		_world_flash_pool.append(wf)


static func _release_casing(casing: Node3D) -> void:
	_active_casings = maxi(0, _active_casings - 1)
	if casing == null or not is_instance_valid(casing) or casing.is_queued_for_deletion():
		return
	casing.visible = false
	var root := ExplosionScript.vfx_pool_root(casing)
	if root == null or not is_instance_valid(root):
		casing.queue_free()
		return
	_casing_pool = _casing_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if _casing_pool.size() >= CASING_POOL_CAP:
		casing.queue_free()
		return
	casing.set_meta("wf_pooled", true)
	if casing.get_parent() != root:
		var cid := casing.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var cn := instance_from_id(cid) as Node
			var rn := instance_from_id(rid) as Node
			if cn != null and rn != null and cn.is_inside_tree() and rn.is_inside_tree() and bool(cn.get_meta("wf_pooled", false)) and cn.get_parent() != rn:
				cn.reparent(rn, false)).call_deferred()
	_casing_pool.append(casing)


static func spawn_shell_casing(parent: Node, world_pos: Vector3, basis: Basis,
		is_shotgun: bool = false, inherit_vel: Vector3 = Vector3.ZERO) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _active_casings >= MAX_ACTIVE_CASINGS:
		return
	_ensure_shell_resources()

	var casing: Node3D = null
	while not _casing_pool.is_empty() and casing == null:
		var cand = _casing_pool.pop_back()
		if cand != null and is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion():
			casing = cand as Node3D
	if casing == null:
		casing = _build_casing_node()
		parent.add_child(casing)
	else:
		if casing.get_parent() != parent:
			casing.reparent(parent, false)
	var body := casing.get_node_or_null("Body") as MeshInstance3D
	var brass_head := casing.get_node_or_null("BrassHead") as MeshInstance3D
	if body != null:
		body.mesh = _shell_shotgun_hull_mesh if is_shotgun else _shell_brass_mesh
		body.material_override = _shell_red_mat if is_shotgun else _shell_brass_mat
		body.position = Vector3(0.0, 0.0, 0.007) if is_shotgun else Vector3.ZERO
	if brass_head != null:
		brass_head.visible = is_shotgun
		if is_shotgun:
			brass_head.mesh = _shell_shotgun_brass_mesh
			brass_head.material_override = _shell_brass_mat
			brass_head.position = Vector3(0.0, 0.0, -0.022)
	casing.set_meta("wf_pooled", false)
	casing.visible = true
	casing.global_position = world_pos
	casing.rotation = Vector3.ZERO
	_active_casings += 1

	var eject_vel := inherit_vel + basis.x * randf_range(1.7, 2.7) \
			+ basis.y * randf_range(0.95, 1.65) + basis.z * randf_range(0.2, 0.7)
	var spin_x := randf_range(16.0, 30.0) * (1.0 if randf() > 0.5 else -1.0)
	var spin_y := randf_range(14.0, 28.0) * (1.0 if randf() > 0.5 else -1.0)
	_active_casing_states.append({
		"node": casing,
		"vel": eject_vel,
		"spin": Vector3(spin_x, spin_y, 0.0),
		"life": 0.45,
	})
	_ensure_casing_runner(parent)


static func _release_impact_fx(mi: MeshInstance3D) -> void:
	if mi == null or not is_instance_valid(mi) or mi.is_queued_for_deletion():
		return
	mi.visible = false
	var root := ExplosionScript.vfx_pool_root(mi)
	if root == null or not is_instance_valid(root):
		mi.queue_free()
		return
	_impact_pool = _impact_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if _impact_pool.size() >= IMPACT_POOL_CAP:
		mi.queue_free()
		return
	mi.set_meta("wf_pooled", true)
	if mi.get_parent() != root:
		var mid := mi.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var mn := instance_from_id(mid) as Node
			var rn := instance_from_id(rid) as Node
			if mn != null and rn != null and mn.is_inside_tree() and rn.is_inside_tree() and bool(mn.get_meta("wf_pooled", false)) and mn.get_parent() != rn:
				mn.reparent(rn, false)).call_deferred()
	_impact_pool.append(mi)


static func spawn_impact_fx(parent: Node, world_pos: Vector3, normal: Vector3, is_armor: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _active_impacts.size() >= IMPACT_POOL_CAP:
		return
	if _impact_quad_mesh == null:
		_impact_quad_mesh = QuadMesh.new()
		_impact_quad_mesh.size = Vector2.ONE
	var n_dir := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var count := 1 if is_armor else 2
	for k in range(count):
		if _active_impacts.size() >= IMPACT_POOL_CAP:
			break
		var mi: MeshInstance3D = null
		while not _impact_pool.is_empty() and mi == null:
			var cand: MeshInstance3D = _impact_pool.pop_back() as MeshInstance3D
			if cand != null and is_instance_valid(cand) and not cand.is_queued_for_deletion():
				mi = cand
		if mi == null:
			mi = MeshInstance3D.new()
			mi.name = "ImpactFx"
			mi.mesh = _impact_quad_mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.billboard_keep_scale = true
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mi.material_override = m
			parent.add_child(mi)
		elif mi.get_parent() != parent:
			mi.reparent(parent, false)
		var mat := mi.material_override as StandardMaterial3D
		if is_armor:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_texture = _get_flash_texture()
			mat.albedo_color = Color(1.0, 0.88, 0.56, 0.92)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.70, 0.25)
			mat.emission_energy_multiplier = 4.0
			mi.global_position = world_pos + n_dir * 0.06
			mi.scale = Vector3.ONE * 0.34
			mi.set_meta("wf_pooled", false)
			mi.visible = true
			_active_impacts.append({
				"node": mi,
				"vel": n_dir * 1.4,
				"life": 0.09,
				"max_life": 0.09,
				"scale_start": 0.34,
				"scale_end": 0.12,
				"alpha_start": 0.92,
			})
		else:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			mat.albedo_texture = _get_smoke_texture()
			mat.albedo_color = Color(0.68, 0.64, 0.56, 0.52)
			mat.emission_enabled = false
			var jitter := Vector3(randf_range(-0.45, 0.45), randf_range(0.15, 0.55), randf_range(-0.45, 0.45))
			mi.global_position = world_pos + n_dir * 0.08 + jitter * 0.08
			mi.scale = Vector3.ONE * 0.20
			mi.set_meta("wf_pooled", false)
			mi.visible = true
			var dur := randf_range(0.26, 0.38)
			_active_impacts.append({
				"node": mi,
				"vel": n_dir * randf_range(1.2, 2.4) + Vector3.UP * 0.9 + jitter,
				"life": dur,
				"max_life": dur,
				"scale_start": 0.20,
				"scale_end": randf_range(0.75, 1.05),
				"alpha_start": 0.52,
			})
	_ensure_casing_runner(parent)




static func _release_world_flash(node: Node3D) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	node.visible = false
	var root := ExplosionScript.vfx_pool_root(node)
	_world_flash_pool = _world_flash_pool.filter(func(n) -> bool: return is_instance_valid(n))
	if root == null or not is_instance_valid(root) or _world_flash_pool.size() >= WORLD_FLASH_POOL_CAP:
		node.queue_free()
		return
	node.set_meta("wf_pooled", true)
	if node.get_parent() != root:
		var nid := node.get_instance_id()
		var rid := root.get_instance_id()
		(func() -> void:
			var nn := instance_from_id(nid) as Node
			var rn := instance_from_id(rid) as Node
			if nn != null and rn != null and nn.is_inside_tree() and rn.is_inside_tree() and bool(nn.get_meta("wf_pooled", false)) and nn.get_parent() != rn:
				nn.reparent(rn, false)).call_deferred()
	_world_flash_pool.append(node)


## Pooled volumetric crossed-star muzzle flash + optional muzzle smoke puff for
## enemy infantry, vehicles, tanks, and AA guns (replaces legacy SphereMesh balls).
static func spawn_world_muzzle_flash(parent: Node, world_pos: Vector3, direction: Vector3,
		scale_mult: float = 1.0, tint: Color = Color(1.0, 0.76, 0.28),
		with_smoke: bool = true, duration: float = 0.095) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var pool_root: Node = parent
	var node: Node3D = null
	while not _world_flash_pool.is_empty() and node == null:
		var cand: Node3D = _world_flash_pool.pop_back() as Node3D
		if is_instance_valid(cand) and not cand.is_queued_for_deletion() and cand.is_inside_tree():
			node = cand
	var outer_mat: StandardMaterial3D = null
	var core_mat: StandardMaterial3D = null
	if node == null:
		node = Node3D.new()
		node.name = "VolMuzzleFlash"
		var outer := MeshInstance3D.new()
		outer.name = "Outer"
		outer.mesh = _get_flash_mesh()
		outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outer_mat = StandardMaterial3D.new()
		outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		outer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		outer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		outer_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		outer_mat.albedo_texture = _get_flash_texture()
		outer_mat.emission_enabled = true
		outer.material_override = outer_mat
		node.add_child(outer)

		var core := MeshInstance3D.new()
		core.name = "Core"
		core.mesh = _get_flash_core_mesh()
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		core_mat = StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		core_mat.albedo_texture = _get_flash_texture()
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.98, 0.88)
		core_mat.emission_energy_multiplier = 9.5
		core.material_override = core_mat
		node.add_child(core)
		pool_root.add_child(node)
	else:
		if node.get_parent() != parent:
			node.reparent(parent, false)
		var o_mi := node.get_node_or_null("Outer") as MeshInstance3D
		var c_mi := node.get_node_or_null("Core") as MeshInstance3D
		if o_mi != null:
			outer_mat = o_mi.material_override as StandardMaterial3D
		if c_mi != null:
			core_mat = c_mi.material_override as StandardMaterial3D
	if outer_mat != null:
		outer_mat.albedo_color = Color(tint.r * 2.8, tint.g * 2.4, tint.b * 1.6, 1.0)
		outer_mat.emission_enabled = false
	if core_mat != null:
		core_mat.albedo_color = Color(3.6, 3.4, 2.8, 1.0)
		core_mat.emission_enabled = false
	var fwd := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.FORWARD
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.97 else Vector3.RIGHT
	var b := Basis.looking_at(fwd, up) * Basis(Vector3.FORWARD, randf_range(0.0, TAU))
	node.global_transform = Transform3D(b, world_pos)
	var s0 := maxf(scale_mult, 0.35) * randf_range(0.88, 1.16)
	node.scale = Vector3.ONE * s0
	node.set_meta("wf_pooled", false)
	node.visible = true
	_active_world_flashes.append({
		"node": node,
		"outer_mat": outer_mat,
		"core_mat": core_mat,
		"life": duration,
		"max_life": duration,
		"s0": s0,
		"s1": s0 * 1.65,
	})
	if with_smoke:
		if _impact_quad_mesh == null:
			_impact_quad_mesh = QuadMesh.new()
			_impact_quad_mesh.size = Vector2.ONE
		var smoke_mi: MeshInstance3D = null
		while not _impact_pool.is_empty() and smoke_mi == null:
			var sc: MeshInstance3D = _impact_pool.pop_back() as MeshInstance3D
			if sc != null and is_instance_valid(sc) and not sc.is_queued_for_deletion():
				smoke_mi = sc
		if smoke_mi == null and _active_impacts.size() < IMPACT_POOL_CAP:
			smoke_mi = MeshInstance3D.new()
			smoke_mi.name = "MuzzleSmokeFx"
			smoke_mi.mesh = _impact_quad_mesh
			smoke_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			sm.billboard_keep_scale = true
			sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			smoke_mi.material_override = sm
			pool_root.add_child(smoke_mi)
		if smoke_mi != null:
			if smoke_mi.get_parent() != parent:
				smoke_mi.reparent(parent, false)
			var smat := smoke_mi.material_override as StandardMaterial3D
			if smat != null:
				smat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
				smat.albedo_texture = _get_smoke_texture()
				smat.albedo_color = Color(0.76, 0.74, 0.70, 0.44)
				smat.emission_enabled = false
			smoke_mi.global_position = world_pos + fwd * (0.18 * s0)
			smoke_mi.scale = Vector3.ONE * (0.28 * s0)
			smoke_mi.set_meta("wf_pooled", false)
			smoke_mi.visible = true
			var sdur := randf_range(0.28, 0.46)
			_active_impacts.append({
				"node": smoke_mi,
				"vel": fwd * randf_range(2.2, 4.4) + Vector3.UP * randf_range(0.7, 1.6),
				"life": sdur,
				"max_life": sdur,
				"scale_start": 0.28 * s0,
				"scale_end": 1.25 * s0,
				"alpha_start": 0.44,
			})
	_ensure_casing_runner(pool_root)


static func clear_level_pools() -> void:
	for c in _casing_pool:
		if c != null and is_instance_valid(c):
			(c as Node).queue_free()
	_casing_pool.clear()
	for st in _active_casing_states:
		var cn := st.get("node", null) as Node
		if cn != null and is_instance_valid(cn):
			cn.queue_free()
	_active_casing_states.clear()
	_active_casings = 0
	for imp in _impact_pool:
		if imp != null and is_instance_valid(imp):
			imp.queue_free()
	_impact_pool.clear()
	for imp_st in _active_impacts:
		var im := imp_st.get("node", null) as Node
		if im != null and is_instance_valid(im):
			im.queue_free()
	_active_impacts.clear()
	for wf in _world_flash_pool:
		if wf != null and is_instance_valid(wf):
			wf.queue_free()
	_world_flash_pool.clear()
	for wf_st in _active_world_flashes:
		var wn := wf_st.get("node", null) as Node
		if wn != null and is_instance_valid(wn):
			wn.queue_free()
	_active_world_flashes.clear()
	if _casing_runner != null and is_instance_valid(_casing_runner):
		_casing_runner.queue_free()
	_casing_runner = null
	for pool: Array[GPUParticles3D] in [_blast_pool, _heat_smoke_pool]:
		for gp in pool:
			if gp != null and is_instance_valid(gp):
				gp.queue_free()
		pool.clear()
	_last_blast_ms = -1000


static func reset_level_counters() -> void:
	_active_casings = 0
	_active_casing_states.clear()
	_active_impacts.clear()
	_active_world_flashes.clear()
	if _casing_runner != null and is_instance_valid(_casing_runner):
		_casing_runner.set_physics_process(false)
	_last_blast_ms = -1000
	for pool: Array[GPUParticles3D] in [_blast_pool, _heat_smoke_pool]:
		for i in range(pool.size() - 1, -1, -1):
			var gp := pool[i]
			if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion() or not gp.is_inside_tree():
				pool.remove_at(i)
