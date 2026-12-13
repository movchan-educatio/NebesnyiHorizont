class_name ShaderPrewarmer
extends RefCounted

## Compiles GPU shader pipelines for combat VFX, projectiles, tracers, decals,
## and debris during map loading (behind LoadingScreen) so the first live
## explosion, smoke column, or payload drop never causes a frame hitch.

const _ExplosionScript = preload("res://combat/explosion.gd")
const _DestructionFxScript = preload("res://combat/destruction_fx.gd")
const _HitFxScript = preload("res://combat/hit_fx.gd")
const _TracerScript = preload("res://combat/tracer.gd")
const _PayloadScript = preload("res://combat/payload.gd")
const _WeaponFxScript = preload("res://combat/weapon_fx.gd")


static func prewarm_all(level: Node, cam: Camera3D) -> Node3D:
	_ExplosionScript.prewarm(level)
	# Pass null parent so DestructionFx warms its shaders/atlases without
	# scheduling a lingering detached Timer node after level transitions.
	_DestructionFxScript.prewarm(null)
	_HitFxScript.prewarm(level)
	_TracerScript.prewarm(level, 16)
	if _PayloadScript != null:
		_PayloadScript.prewarm(level)
	if _WeaponFxScript != null:
		_WeaponFxScript.prewarm(level)

	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return null
	if DisplayServer.get_name() == "headless":
		return null

	var rig := Node3D.new()
	rig.name = "VfxGpuPrewarmRig"
	rig.position = Vector3(0.0, 0.0, -6.5)
	rig.scale = Vector3.ONE * 0.05
	cam.add_child(rig)

	# 1. DestructionFx shock dome + animated flame shaders
	var dome_mesh := SphereMesh.new()
	dome_mesh.radial_segments = 8
	dome_mesh.rings = 6
	var dome := MeshInstance3D.new()
	dome.mesh = dome_mesh
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dmat := ShaderMaterial.new()
	dmat.shader = _DestructionFxScript._get_shock_dome_shader()
	dmat.set_shader_parameter("rim_power", 3.1)
	dmat.set_shader_parameter("intensity", 0.04)
	dmat.set_shader_parameter("rim_color", Color(1.0, 0.82, 0.52, 0.04))
	dome.material_override = dmat
	rig.add_child(dome)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var flame := MeshInstance3D.new()
	flame.mesh = quad
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := ShaderMaterial.new()
	fmat.shader = _DestructionFxScript._get_flame_shader()
	fmat.set_shader_parameter("flame_atlas", _DestructionFxScript.flame_atlas())
	flame.material_override = fmat
	rig.add_child(flame)

	# 2. Explosion additive fire / alpha smoke / crater clod / unshaded glow
	_add_warm_quad(rig, _ExplosionScript._particle_quad(0.95, Color(1.0, 0.55, 0.15), true))
	_add_warm_quad(rig, _ExplosionScript._particle_quad(1.7, Color(0.5, 0.5, 0.5), false))
	_add_warm_quad(rig, _ExplosionScript._particle_quad(0.35, Color(1.0, 0.7, 0.2), true))

	var clod := MeshInstance3D.new()
	clod.mesh = _DestructionFxScript.debris_mesh()
	clod.material_override = _ExplosionScript._get_crater_clod_mat()
	clod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(clod)

	# 3. Tiny one-shot GPUParticles3D pipelines (additive spark + alpha smoke)
	for additive in [true, false]:
		var gp := GPUParticles3D.new()
		gp.amount = 1
		gp.lifetime = 0.2
		gp.one_shot = true
		gp.emitting = true
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3.ZERO
		gp.process_material = pm
		gp.draw_pass_1 = _ExplosionScript._particle_quad(0.3, Color(1.0, 0.6, 0.2), additive)
		rig.add_child(gp)

	return rig


static func _add_warm_quad(parent: Node3D, mesh: Mesh) -> void:
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
