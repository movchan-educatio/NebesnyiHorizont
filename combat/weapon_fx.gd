## Shared App-Store-grade weapon VFX: blackbody barrel heat glow shader,
## world-space muzzle blast puffs, rising thermal barrel smoke wisps,
## crossed-star volumetric muzzle flash + light, and tumbling ejected shells.
class_name WeaponFx
extends RefCounted

const MAX_ACTIVE_CASINGS := 12
const CASING_POOL_CAP := 16
const BLAST_POOL_CAP := 4
const HEAT_SMOKE_POOL_CAP := 4
const BLAST_MIN_RESTART_MS := 130
const ExplosionScript = preload("res://combat/explosion.gd")

static var _heat_shader: Shader = null
static var _smoke_tex: ImageTexture = null
static var _flash_tex: ImageTexture = null
static var _smoke_quad: QuadMesh = null
static var _flash_mesh: ArrayMesh = null
static var _shell_brass_mesh: CylinderMesh = null
static var _shell_shotgun_hull_mesh: CylinderMesh = null
static var _shell_brass_mat: StandardMaterial3D = null
static var _shell_red_mat: StandardMaterial3D = null
static var _casing_pool: Array = []
static var _active_casings: int = 0
static var _blast_pool: Array[GPUParticles3D] = []
static var _heat_smoke_pool: Array[GPUParticles3D] = []
static var _blast_proc_mat: ParticleProcessMaterial = null
static var _heat_proc_mat: ParticleProcessMaterial = null
static var _last_blast_ms: int = -1000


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
	float mask = smoothstep(0.28, 0.92, v_tip_t);
	float h = clamp((heat_level - 0.12) * 1.16, 0.0, 1.0) * mask;
	float shimmer = 0.92 + 0.08 * sin(TIME * 7.0 + v_tip_t * 14.0);
	h *= shimmer;
	vec3 dark_cherry = vec3(0.50, 0.025, 0.004);
	vec3 bright_red = vec3(1.00, 0.22, 0.025);
	vec3 orange_hot = vec3(1.00, 0.62, 0.14);
	vec3 col = mix(dark_cherry, bright_red, smoothstep(0.05, 0.50, h));
	col = mix(col, orange_hot, smoothstep(0.50, 0.95, h));
	ALBEDO = col * (h * 2.25);
	ALPHA = clamp(h * 0.94, 0.0, 0.94);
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
	var size := 48
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var dx := (float(x) + 0.5 - half) / half
			var dy := (float(y) + 0.5 - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var star := maxf(exp(-absf(dx) * 8.0) * exp(-absf(dy) * 1.9),
					exp(-absf(dy) * 8.0) * exp(-absf(dx) * 1.9))
			var core := exp(-r * r * 5.2)
			var halo := clampf(1.0 - r, 0.0, 1.0) * 0.35
			var v := clampf(core + star * 0.85 + halo, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, lerpf(0.55, 0.98, v), lerpf(0.10, 0.85, core), v))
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


static func _get_flash_mesh() -> ArrayMesh:
	if _flash_mesh != null:
		return _flash_mesh
	var q1 := QuadMesh.new()
	q1.size = Vector2(0.40, 0.24)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two axial crossed plumes along -Z plus a forward corona quad.
	st.append_from(q1, 0, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, -0.14)))
	st.append_from(q1, 0, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.0, -0.14)))
	var qf := QuadMesh.new()
	qf.size = Vector2(0.28, 0.28)
	st.append_from(qf, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.05)))
	_flash_mesh = st.commit()
	return _flash_mesh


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
	for good in ["steel", "gunmetal", "olive", "barrel", "muzzle", "tube"]:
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
	bproc.scale_min = 0.42
	bproc.scale_max = 1.05
	bproc.angle_min = -180.0
	bproc.angle_max = 180.0
	var bgrad := Gradient.new()
	bgrad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	bgrad.colors = PackedColorArray([
		Color(0.34, 0.34, 0.36, 0.72),
		Color(0.68, 0.69, 0.72, 0.42),
		Color(0.55, 0.56, 0.58, 0.0),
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
	hproc.emission_sphere_radius = 0.02
	hproc.direction = Vector3(0.0, 1.0, -0.15)
	hproc.spread = 20.0
	hproc.initial_velocity_min = 0.40
	hproc.initial_velocity_max = 0.95
	hproc.gravity = Vector3(0.0, 1.35, 0.0)
	hproc.damping_min = 0.4
	hproc.damping_max = 0.9
	hproc.scale_min = 0.28
	hproc.scale_max = 0.72
	hproc.angle_min = -180.0
	hproc.angle_max = 180.0
	var hgrad := Gradient.new()
	hgrad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	hgrad.colors = PackedColorArray([
		Color(0.28, 0.30, 0.34, 0.66),
		Color(0.66, 0.68, 0.72, 0.38),
		Color(0.52, 0.54, 0.58, 0.0),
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


static func _acquire_blast_particles() -> GPUParticles3D:
	var blast := _pop_particle_pool(_blast_pool)
	if blast == null:
		blast = GPUParticles3D.new()
		blast.name = "MuzzleBlastPuff"
		# Fixed capacity avoids iOS Metal buffer reallocation stalls on rapid MG bursts.
		blast.amount = 8 if _is_mobile_perf() else 12
		blast.lifetime = 0.54
		blast.one_shot = true
		blast.explosiveness = 0.92
		blast.local_coords = false
		blast.emitting = false
		blast.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
		blast.process_material = _get_blast_proc_material()
		blast.draw_pass_1 = _get_smoke_quad()
	blast.amount_ratio = 1.0
	return blast


static func _acquire_heat_smoke_particles() -> GPUParticles3D:
	var heat_smoke := _pop_particle_pool(_heat_smoke_pool)
	if heat_smoke == null:
		heat_smoke = GPUParticles3D.new()
		heat_smoke.name = "BarrelHeatSmoke"
		heat_smoke.amount = 10 if _is_mobile_perf() else 18
		heat_smoke.lifetime = 1.55
		heat_smoke.one_shot = false
		heat_smoke.local_coords = false
		heat_smoke.emitting = false
		heat_smoke.amount_ratio = 0.0
		heat_smoke.visibility_aabb = AABB(Vector3(-8, -8, -8), Vector3(16, 16, 16))
		heat_smoke.process_material = _get_heat_proc_material()
		heat_smoke.draw_pass_1 = _get_smoke_quad()
	heat_smoke.amount_ratio = 0.0
	return heat_smoke


static func _park_pooled_particles(gp: GPUParticles3D, pool: Array[GPUParticles3D], cap: int) -> void:
	if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion():
		return
	gp.emitting = false
	gp.visible = false
	if pool.size() >= cap:
		gp.queue_free()
		return
	var root := ExplosionScript.vfx_pool_root(gp)
	if root != null and is_instance_valid(root):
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
	for k in ["flash", "light"]:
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

	var heat_smoke := _acquire_heat_smoke_particles()
	if heat_smoke.get_parent() != null:
		heat_smoke.reparent(anchor, false)
	else:
		anchor.add_child(heat_smoke)
	heat_smoke.position = Vector3.ZERO
	heat_smoke.scale = Vector3.ONE * clampf(flash_scale, 0.85, 1.35)

	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	flash_mat.albedo_texture = _get_flash_texture()
	flash_mat.albedo_color = Color(1.0, 0.90, 0.62, 0.95)
	flash_mat.emission_enabled = true
	flash_mat.emission = Color(1.0, 0.66, 0.22)
	flash_mat.emission_energy_multiplier = 3.2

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

	var light := OmniLight3D.new()
	light.name = "MuzzleFlashLight"
	light.light_color = Color(1.0, 0.68, 0.30)
	light.light_energy = 0.0
	light.omni_range = 7.5
	light.shadow_enabled = false
	light.visible = false
	anchor.add_child(light)

	return {
		"blast": blast,
		"heat_smoke": heat_smoke,
		"flash": flash,
		"flash_mat": flash_mat,
		"light": light,
		"flash_wide": flash_wide,
	}


static func update_heat_smoke(heat_smoke: GPUParticles3D, heat: float) -> void:
	if heat_smoke == null or not is_instance_valid(heat_smoke):
		return
	var active := heat > 0.14
	heat_smoke.emitting = active
	if active:
		heat_smoke.amount_ratio = clampf((heat - 0.12) * 1.15, 0.12, 1.0)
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
	var flash := rig.get("flash", null) as MeshInstance3D
	if flash != null and is_instance_valid(flash):
		flash.visible = true
		flash.set_meta("base_flash_scale", flash_scale)
		flash.set_meta("base_flash_wide", wide)
		flash.rotation.z = randf() * TAU
		flash.scale = wide * flash_scale * randf_range(0.92, 1.22)
	var fmat := rig.get("flash_mat", null) as StandardMaterial3D
	if fmat != null and is_instance_valid(fmat):
		fmat.albedo_color.a = 0.96
	var light := rig.get("light", null) as OmniLight3D
	if light != null and is_instance_valid(light):
		light.visible = true
		light.light_energy = 7.5 if is_heavy else 4.8


static func decay_muzzle_fx(rig: Dictionary, flash_timer: float) -> void:
	if rig.is_empty():
		return
	var active := flash_timer > 0.0
	var k := clampf(flash_timer / 0.055, 0.0, 1.0)
	var flash := rig.get("flash", null) as MeshInstance3D
	if flash != null and is_instance_valid(flash):
		flash.visible = active
		if active:
			var bs := float(flash.get_meta("base_flash_scale", 1.0))
			var bw := flash.get_meta("base_flash_wide", Vector3.ONE) as Vector3
			flash.scale = bw * bs * (0.45 + 0.55 * k)
	var fmat := rig.get("flash_mat", null) as StandardMaterial3D
	if fmat != null and is_instance_valid(fmat):
		fmat.albedo_color.a = k
	var light := rig.get("light", null) as OmniLight3D
	if light != null and is_instance_valid(light):
		light.visible = active
		if active:
			light.light_energy = k * 5.6


static func _ensure_shell_resources() -> void:
	if _shell_brass_mesh == null:
		_shell_brass_mesh = CylinderMesh.new()
		_shell_brass_mesh.top_radius = 0.008
		_shell_brass_mesh.bottom_radius = 0.009
		_shell_brass_mesh.height = 0.045
		_shell_brass_mesh.radial_segments = 8
		_shell_brass_mat = StandardMaterial3D.new()
		_shell_brass_mat.albedo_color = Color(0.86, 0.68, 0.24)
		_shell_brass_mat.metallic = 0.85
		_shell_brass_mat.roughness = 0.28
	if _shell_shotgun_hull_mesh == null:
		_shell_shotgun_hull_mesh = CylinderMesh.new()
		_shell_shotgun_hull_mesh.top_radius = 0.011
		_shell_shotgun_hull_mesh.bottom_radius = 0.011
		_shell_shotgun_hull_mesh.height = 0.058
		_shell_shotgun_hull_mesh.radial_segments = 8
		_shell_red_mat = StandardMaterial3D.new()
		_shell_red_mat.albedo_color = Color(0.76, 0.11, 0.09)
		_shell_red_mat.roughness = 0.45


static func prewarm(parent: Node = null) -> void:
	_ensure_shell_resources()
	if DisplayServer.get_name() == "headless":
		return
	var root := ExplosionScript.vfx_pool_root(parent)
	if root == null:
		return
	_casing_pool = _casing_pool.filter(func(n) -> bool: return is_instance_valid(n))
	while _casing_pool.size() < 4:
		var casing := Node3D.new()
		casing.name = "ShellCasing"
		var body := MeshInstance3D.new()
		body.mesh = _shell_brass_mesh
		body.material_override = _shell_brass_mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.rotation_degrees.x = 90.0
		casing.add_child(body)
		casing.visible = false
		root.add_child(casing)
		_casing_pool.append(casing)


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
	if casing.get_parent() != root:
		casing.call_deferred("reparent", root, false)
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
	var body: MeshInstance3D = null
	while not _casing_pool.is_empty() and casing == null:
		var cand = _casing_pool.pop_back()
		if cand != null and is_instance_valid(cand) and not (cand as Node).is_queued_for_deletion():
			casing = cand as Node3D
	if casing == null:
		casing = Node3D.new()
		casing.name = "ShellCasing"
		body = MeshInstance3D.new()
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.rotation_degrees.x = 90.0
		casing.add_child(body)
		parent.add_child(casing)
	else:
		if casing.get_child_count() > 0:
			body = casing.get_child(0) as MeshInstance3D
		if casing.get_parent() != parent:
			casing.reparent(parent, false)
	if body != null:
		body.mesh = _shell_shotgun_hull_mesh if is_shotgun else _shell_brass_mesh
		body.material_override = _shell_red_mat if is_shotgun else _shell_brass_mat
	casing.visible = true
	casing.global_position = world_pos
	casing.rotation = Vector3.ZERO
	_active_casings += 1

	var eject_vel := inherit_vel + basis.x * randf_range(1.6, 2.5) + basis.y * randf_range(0.7, 1.4) + basis.z * randf_range(0.3, 0.8)
	var spin := Vector3(randf_range(10.0, 22.0), randf_range(-16.0, 16.0), randf_range(12.0, 24.0))
	var tween := casing.create_tween()
	tween.set_parallel(true)
	var end_pos := world_pos + eject_vel * 0.45 + Vector3(0.0, -1.65, 0.0)
	tween.tween_property(casing, "global_position", end_pos, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(casing, "rotation", spin, 0.48)
	tween.chain().tween_callback(Callable(WeaponFx, "_release_casing").bind(casing))


static func clear_level_pools() -> void:
	for c in _casing_pool:
		if c != null and is_instance_valid(c):
			(c as Node).queue_free()
	_casing_pool.clear()
	_active_casings = 0
	for pool: Array[GPUParticles3D] in [_blast_pool, _heat_smoke_pool]:
		for gp in pool:
			if gp != null and is_instance_valid(gp):
				gp.queue_free()
		pool.clear()
	_last_blast_ms = -1000


static func reset_level_counters() -> void:
	_active_casings = 0
	_last_blast_ms = -1000
	for pool: Array[GPUParticles3D] in [_blast_pool, _heat_smoke_pool]:
		for i in range(pool.size() - 1, -1, -1):
			var gp := pool[i]
			if gp == null or not is_instance_valid(gp) or gp.is_queued_for_deletion() or not gp.is_inside_tree():
				pool.remove_at(i)
