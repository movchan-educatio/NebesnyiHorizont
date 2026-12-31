class_name ShaderPrewarmer
extends RefCounted

## Compiles GPU shader pipelines for combat VFX, projectiles, tracers, decals,
## debris, and ONLY the active map's custom shaders during map loading (behind
## LoadingScreen) in frame-budgeted batches so iOS Metal never stalls >50 ms
## or triggers watchdog/OOM at ~95%.

const _ExplosionScript = preload("res://combat/explosion.gd")
const _DestructionFxScript = preload("res://combat/destruction_fx.gd")
const _HitFxScript = preload("res://combat/hit_fx.gd")
const _TracerScript = preload("res://combat/tracer.gd")
const _PayloadScript = preload("res://combat/payload.gd")
const _WeaponFxScript = preload("res://combat/weapon_fx.gd")

const _SHARED_SHADER_PATHS := {
	"downwash_ripple": "res://shaders/downwash_ripple.gdshader",
	"shockwave_ring": "res://shaders/shockwave_ring.gdshader",
	"prop_blur_disc": "res://shaders/prop_blur_disc.gdshader",
	"light_shaft_additive": "res://shaders/light_shaft_additive.gdshader",
}

const _MAP_SHADER_PATHS := {
	"plume": "res://shaders/ruins_plume_fx.gdshader",
	"barrel_fire": "res://shaders/ruins_barrel_fire.gdshader",
	"flare": "res://maps/oil_rig/shaders/flame.gdshader",
	"ruins_wall_weathering": "res://shaders/ruins_wall_weathering.gdshader",
	"airport_surface_pbr": "res://shaders/airport_surface_pbr.gdshader",
	"airport_heat_haze": "res://shaders/airport_heat_haze.gdshader",
	"lis_dirt_trail": "res://shaders/lis_dirt_trail.gdshader",
	"lis_terrain": "res://maps/lis_forest_freestyle/shaders/lis_terrain.gdshader",
	"lis_river": "res://maps/lis_forest_freestyle/shaders/lis_river.gdshader",
	"oilrig_ocean": "res://maps/oil_rig/shaders/ocean_water.gdshader",
	"oilrig_steel_pbr": "res://shaders/oilrig_steel_pbr.gdshader",
	"oilrig_beacon_dome": "res://shaders/oilrig_beacon_dome.gdshader",
	"oilrig_beacon_glow": "res://shaders/oilrig_beacon_glow.gdshader",
}

static var _core_vfx_warmed := false
static var _warmed_maps: Dictionary = {}


static func _is_mobile_os() -> bool:
	return (OS.get_name() in ["iOS", "Android"]) or OS.has_environment("QA_SIMULATE_IOS")


static func _load_shader_if_exists(path: String) -> Shader:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path) as Shader


static func _shader_specs_for_map(map_id: String) -> Array:
	var key := map_id.strip_edges().to_lower()
	var raw_specs: Array = [
		[_SHARED_SHADER_PATHS["downwash_ripple"], {"progress": 0.45, "intensity": 0.05, "seed": 1.0}],
		[_SHARED_SHADER_PATHS["shockwave_ring"], {"progress": 0.35, "intensity": 0.05, "seed": 1.0}],
		[_SHARED_SHADER_PATHS["prop_blur_disc"], {"rpm_norm": 0.5, "base_alpha": 0.05, "fpv_sweep": true}],
		[_SHARED_SHADER_PATHS["light_shaft_additive"], {"intensity": 0.02, "depth_fade_distance": 2.4}],
	]
	if key in ["ruins", "oilrig"]:
		raw_specs.append([_MAP_SHADER_PATHS["plume"], {"alpha_max": 0.02}])
		raw_specs.append([_MAP_SHADER_PATHS["barrel_fire" if key == "ruins" else "flare"], {}])
	match key:
		"ruins":
			raw_specs.append([_MAP_SHADER_PATHS["ruins_wall_weathering"], {"has_albedo_tex": false, "has_normal_tex": false, "has_rough_tex": false, "grime_height": 1.2}])
		"airport":
			raw_specs.append([_MAP_SHADER_PATHS["airport_surface_pbr"], {"use_planar_xz": true, "has_normal_tex": false, "has_orm_tex": false, "expansion_joint_strength": 0.5, "puddle_strength": 0.3}])
			raw_specs.append([_MAP_SHADER_PATHS["airport_heat_haze"], {"base_alpha": 0.15, "shimmer_strength": 0.15}])
		"lis_forest_freestyle":
			raw_specs.append([_MAP_SHADER_PATHS["lis_dirt_trail"], {"water_level": -12.0, "rain_wetness": 0.0}])
			raw_specs.append([_MAP_SHADER_PATHS["lis_terrain"], {"water_level": -12.0, "rain_wetness": 0.0, "has_dirt_tex": false}])
			raw_specs.append([_MAP_SHADER_PATHS["lis_river"], {"rain_wetness": 0.0}])
		"oilrig":
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_ocean"], {"rain_wetness": 0.0, "use_legacy_foam_mask": false}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_steel_pbr"], {"is_deck_atlas": true, "rain_wetness": 0.0, "puddle_coverage": 0.4}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_beacon_dome"], {"brightness_scale": 1.0}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_beacon_glow"], {"brightness_scale": 1.0}])
		"":
			# Backwards-compatible fallback when caller omits map_id.
			raw_specs.append([_MAP_SHADER_PATHS["ruins_wall_weathering"], {"has_albedo_tex": false, "has_normal_tex": false, "has_rough_tex": false, "grime_height": 1.2}])
			raw_specs.append([_MAP_SHADER_PATHS["airport_surface_pbr"], {"use_planar_xz": true, "has_normal_tex": false, "has_orm_tex": false, "expansion_joint_strength": 0.5, "puddle_strength": 0.3}])
			raw_specs.append([_MAP_SHADER_PATHS["airport_heat_haze"], {"base_alpha": 0.15, "shimmer_strength": 0.15}])
			raw_specs.append([_MAP_SHADER_PATHS["lis_dirt_trail"], {"water_level": -12.0, "rain_wetness": 0.0}])
			raw_specs.append([_MAP_SHADER_PATHS["lis_terrain"], {"water_level": -12.0, "rain_wetness": 0.0, "has_dirt_tex": false}])
			raw_specs.append([_MAP_SHADER_PATHS["lis_river"], {"rain_wetness": 0.0}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_ocean"], {"rain_wetness": 0.0, "use_legacy_foam_mask": false}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_steel_pbr"], {"is_deck_atlas": true, "rain_wetness": 0.0, "puddle_coverage": 0.4}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_beacon_dome"], {"brightness_scale": 1.0}])
			raw_specs.append([_MAP_SHADER_PATHS["oilrig_beacon_glow"], {"brightness_scale": 1.0}])
	var specs: Array = []
	for entry in raw_specs:
		var sh := _load_shader_if_exists(str(entry[0]))
		if sh != null:
			specs.append([sh, entry[1]])
	return specs


static func prewarm_cpu_only(level: Node) -> void:
	var pool_target: Node = null if _is_mobile_os() else level
	_ExplosionScript.prewarm(pool_target)
	_DestructionFxScript.prewarm(null)
	_HitFxScript.prewarm(pool_target)
	if pool_target == null:
		_TracerScript._get_shared_visuals(Color(1.0, 0.94, 0.68), 0.85, true, false)
	else:
		_TracerScript.prewarm(pool_target, 16)
	if _PayloadScript != null:
		_PayloadScript.prewarm(pool_target)
	if _WeaponFxScript != null:
		_WeaponFxScript.prewarm(pool_target)


static func _make_rig(cam: Camera3D, rig_name: String) -> Node3D:
	var rig := Node3D.new()
	rig.name = rig_name
	rig.position = Vector3(0.0, 0.0, -6.5)
	rig.scale = Vector3.ONE * 0.05
	cam.add_child(rig)
	return rig


static func _populate_batch_vfx(rig: Node3D) -> void:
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

	_add_warm_quad(rig, _ExplosionScript._particle_quad(0.95, Color(1.0, 0.55, 0.15), true))
	_add_warm_quad(rig, _ExplosionScript._particle_quad(1.7, Color(0.5, 0.5, 0.5), false))
	_add_warm_quad(rig, _ExplosionScript._particle_quad(0.35, Color(1.0, 0.7, 0.2), true))
	_add_warm_quad(rig, _ExplosionScript._fire_puff_quad())
	_add_warm_quad(rig, _ExplosionScript._smoke_puff_quad())
	_add_warm_quad(rig, _ExplosionScript._smoke_col_quad())
	_add_warm_quad(rig, _ExplosionScript._spark_streak_quad(0.045, 0.34, 3.4))
	_add_warm_quad(rig, _ExplosionScript._spark_streak_quad(0.075, 0.68, 4.2))


static func _populate_batch_shaders(rig: Node3D, specs: Array) -> void:
	var warm_plane := PlaneMesh.new()
	warm_plane.size = Vector2(0.5, 0.5)
	for entry in specs:
		var sh := entry[0] as Shader
		if sh == null:
			continue
		var sh_mi := MeshInstance3D.new()
		sh_mi.mesh = warm_plane
		sh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var smat := ShaderMaterial.new()
		smat.shader = sh
		var params: Dictionary = entry[1]
		for k in params.keys():
			smat.set_shader_parameter(str(k), params[k])
		sh_mi.material_override = smat
		rig.add_child(sh_mi)


static func _populate_batch_particles_and_decals(rig: Node3D) -> void:
	if not _is_mobile_os():
		var warm_decal := Decal.new()
		warm_decal.texture_albedo = _ExplosionScript._ensure_crater_texture()
		warm_decal.size = Vector3(0.4, 0.4, 0.4)
		warm_decal.cull_mask = 1
		warm_decal.albedo_mix = 0.05
		rig.add_child(warm_decal)

	if _WeaponFxScript != null:
		_add_warm_quad(rig, _WeaponFxScript._get_heat_wisp_quad())
	var tracer_vis: Dictionary = _TracerScript._get_shared_visuals(Color(1.0, 0.94, 0.68), 0.85, true, false)
	for key_pair in [["core_mesh", "core_mat"], ["glow_mesh", "glow_mat"]]:
		var t_mi := MeshInstance3D.new()
		t_mi.mesh = tracer_vis.get(key_pair[0], null) as Mesh
		t_mi.material_override = tracer_vis.get(key_pair[1], null) as Material
		t_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(t_mi)

	var clod := MeshInstance3D.new()
	clod.mesh = _DestructionFxScript.debris_mesh()
	clod.material_override = _ExplosionScript._get_crater_clod_mat()
	clod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(clod)

	if not _is_mobile_os():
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
		for bmode in [BaseMaterial3D.BILLBOARD_PARTICLES, BaseMaterial3D.BILLBOARD_FIXED_Y]:
			var gp_w := GPUParticles3D.new()
			gp_w.amount = 1
			gp_w.lifetime = 0.2
			gp_w.one_shot = true
			gp_w.emitting = true
			var pm_w := ParticleProcessMaterial.new()
			pm_w.gravity = Vector3.ZERO
			gp_w.process_material = pm_w
			var q_w := QuadMesh.new()
			q_w.size = Vector2(0.2, 0.2)
			var m_w := StandardMaterial3D.new()
			m_w.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m_w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m_w.vertex_color_use_as_albedo = true
			m_w.billboard_mode = bmode
			m_w.billboard_keep_scale = true
			m_w.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m_w.disable_receive_shadows = true
			q_w.material = m_w
			gp_w.draw_pass_1 = q_w
			rig.add_child(gp_w)


## Frame-budgeted, map-scoped shader prewarm. Renders 1 tiny batch per frame so
## Metal shader compilation never stalls a single frame >50 ms or triggers OOM.
static func prewarm_budgeted(level: Node, cam: Camera3D, map_id: String = "",
		budget_ms: float = 40.0) -> Dictionary:
	var tree: SceneTree = level.get_tree() if (level != null and is_instance_valid(level) and level.is_inside_tree()) else null
	var worst_ms := 0.0
	var batches_run := 0
	var map_key := map_id.strip_edges().to_lower()

	var mobile_os := _is_mobile_os()
	var pool_target: Node = null if mobile_os else level

	# CPU-side pools & procedural textures (yield if slice exceeds budget).
	# On iOS/Android we only build CPU textures/materials here (pass null) and
	# let heavy node pools initialize lazily after mission start.
	var t_slice := Time.get_ticks_usec()
	_ExplosionScript.prewarm(pool_target)
	_DestructionFxScript.prewarm(null)
	_HitFxScript.prewarm(pool_target)
	if tree != null and float(Time.get_ticks_usec() - t_slice) >= budget_ms * 1000.0:
		await tree.process_frame
		t_slice = Time.get_ticks_usec()
	if pool_target == null:
		_TracerScript._get_shared_visuals(Color(1.0, 0.94, 0.68), 0.85, true, false)
	else:
		_TracerScript.prewarm(pool_target, 16)
	if _PayloadScript != null:
		_PayloadScript.prewarm(pool_target)
	if _WeaponFxScript != null:
		_WeaponFxScript.prewarm(pool_target)

	if mobile_os or cam == null or not is_instance_valid(cam) or not cam.is_inside_tree() \
			or tree == null or DisplayServer.get_name() == "headless":
		_core_vfx_warmed = true
		if not map_key.is_empty():
			_warmed_maps[map_key] = true
		return {"worst_frame_ms": worst_ms, "batches": batches_run}

	var batch_steps: Array[Dictionary] = []
	if not _core_vfx_warmed:
		batch_steps.append({"kind": "vfx"})
		batch_steps.append({"kind": "particles_decals"})

	if map_key.is_empty() or not _warmed_maps.has(map_key):
		var specs := _shader_specs_for_map(map_key)
		# Chunk custom shaders into compact groups of 4 so Metal compiles smoothly.
		const CHUNK := 4
		for start_i in range(0, specs.size(), CHUNK):
			var sub: Array = specs.slice(start_i, mini(start_i + CHUNK, specs.size()))
			batch_steps.append({"kind": "shaders", "specs": sub})

	for bi in range(batch_steps.size()):
		if not is_instance_valid(level) or not is_instance_valid(cam) or not cam.is_inside_tree():
			break
		var step: Dictionary = batch_steps[bi]
		var rig := _make_rig(cam, "VfxGpuPrewarmBatch_%d" % bi)
		match str(step.get("kind", "")):
			"vfx":
				_populate_batch_vfx(rig)
			"particles_decals":
				_populate_batch_particles_and_decals(rig)
			"shaders":
				_populate_batch_shaders(rig, step.get("specs", []) as Array)
		var t0 := Time.get_ticks_usec()
		await tree.process_frame
		worst_ms = maxf(worst_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
		batches_run += 1
		if is_instance_valid(rig):
			rig.queue_free()

	_core_vfx_warmed = true
	if not map_key.is_empty():
		_warmed_maps[map_key] = true
	return {"worst_frame_ms": worst_ms, "batches": batches_run}


## Backwards-compatible synchronous single-rig prewarm (map-scoped when map_id is passed).
static func prewarm_all(level: Node, cam: Camera3D, map_id: String = "") -> Node3D:
	prewarm_cpu_only(level)
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return null
	if DisplayServer.get_name() == "headless":
		return null
	var rig := _make_rig(cam, "VfxGpuPrewarmRig")
	_populate_batch_vfx(rig)
	_populate_batch_shaders(rig, _shader_specs_for_map(map_id))
	_populate_batch_particles_and_decals(rig)
	return rig


static func _add_warm_quad(parent: Node3D, mesh: Mesh) -> void:
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
