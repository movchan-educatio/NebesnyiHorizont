class_name LivingWorld
extends Node3D

## Ambient dynamic world life with minimal GPU overhead:
##   1. Single draw-call MultiMesh bird flock that wheels and scatters from drone/blasts.
##   2. Ground-wash rotor dust directly under low hovering aircraft (< 3.5 m AGL).
##   3. Periodic distant horizon flyovers to keep the airspace active.

const TerrainScript = preload("res://scripts/util/frontline_terrain.gd")
const FLAG_WIND_SHADER := preload("res://shaders/flag_wind.gdshader")

var map_name := ""
var _drone: WeakRef = null
var _ground_y := 0.0
var _quality := 0

var _birds_mmi: MultiMeshInstance3D = null
var _birds: Array[Dictionary] = []
var _bird_count := 20

var _downwash: GPUParticles3D = null
var _dust_motes: GPUParticles3D = null
var _flyovers: Array[Dictionary] = []
var _flyover_mesh: ArrayMesh = null
var _flyover_mat: StandardMaterial3D = null
var _flyover_timer := 18.0
var _rng := RandomNumberGenerator.new()
var _radars: Array[Node3D] = []
var _beacons: Array[StandardMaterial3D] = []
var _beacon_t := 0.0


func _is_desktop_fx() -> bool:
	return _quality >= 1 and OS.get_name() != "iOS" \
			and not OS.has_feature("mobile") \
			and not OS.has_environment("MOBILE_UI")


func setup(p_map: String, p_drone: Node3D, p_quality: int = 0, p_ground_y: float = 0.0) -> void:
	map_name = p_map
	_drone = weakref(p_drone) if p_drone != null else null
	_quality = p_quality
	_ground_y = p_ground_y
	_rng.randomize()
	_bird_count = 18 if _quality == 0 else (24 if _quality == 1 else 28)
	_build_bird_flock()
	_build_downwash()
	_build_flyover_mesh()
	_build_ambient_props()
	if _is_desktop_fx():
		_build_dust_motes()
	_flyover_timer = _rng.randf_range(28.0, 48.0)


func _terrain_y(wx: float, wz: float) -> float:
	if map_name.is_empty() or map_name in ["ruins", "airport", "uman", "lis_forest_freestyle", "oilrig", "valley"]:
		return _ground_y
	return TerrainScript.height_at(map_name, wx, wz)


func _build_bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Compact 4-triangle gull silhouette (beak along -Z, swept wings +/-X)
	var nose := Vector3(0.0, 0.02, -0.26)
	var tail := Vector3(0.0, 0.0, 0.22)
	var lw := Vector3(-0.48, 0.10, 0.04)
	var rw := Vector3(0.48, 0.10, 0.04)
	var lt := Vector3(-0.22, 0.04, 0.12)
	var rt := Vector3(0.22, 0.04, 0.12)
	# Left wing
	st.set_normal(Vector3(0.0, 1.0, 0.0))
	st.add_vertex(nose)
	st.add_vertex(lw)
	st.add_vertex(lt)
	st.add_vertex(nose)
	st.add_vertex(lt)
	st.add_vertex(tail)
	# Right wing
	st.add_vertex(nose)
	st.add_vertex(rt)
	st.add_vertex(rw)
	st.add_vertex(nose)
	st.add_vertex(tail)
	st.add_vertex(rt)
	return st.commit()


func _build_bird_flock() -> void:
	if _birds_mmi != null and is_instance_valid(_birds_mmi):
		_birds_mmi.queue_free()
	_birds.clear()
	_birds_mmi = MultiMeshInstance3D.new()
	_birds_mmi.name = "LivingBirds"
	_birds_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_birds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _build_bird_mesh()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.13, 0.12)
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.mesh.surface_set_material(0, mat)
	mm.instance_count = _bird_count
	_birds_mmi.multimesh = mm
	add_child(_birds_mmi)

	var anchor := Vector3(_rng.randf_range(-60.0, 60.0), 0.0, _rng.randf_range(-60.0, 60.0))
	for i in range(_bird_count):
		var a := float(i) / float(maxi(_bird_count, 1)) * TAU
		var rad := _rng.randf_range(12.0, 38.0)
		var pos := Vector3(anchor.x + cos(a) * rad, 0.0, anchor.z + sin(a) * rad)
		pos.y = _terrain_y(pos.x, pos.z) + _rng.randf_range(18.0, 44.0)
		_birds.append({
			"anchor": anchor,
			"angle": a,
			"radius": rad,
			"speed": _rng.randf_range(0.24, 0.42),
			"alt": _rng.randf_range(18.0, 44.0),
			"bob_phase": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.85, 1.35),
			"pos": pos,
			"scatter_vel": Vector3.ZERO,
			"scatter_t": 0.0,
		})


static var _soft_puff_tex_cache: GradientTexture2D = null


static func _soft_puff_tex() -> GradientTexture2D:
	if _soft_puff_tex_cache != null:
		return _soft_puff_tex_cache
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.65, 0.90, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.56),
		Color(1.0, 1.0, 1.0, 0.18),
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.95, 0.5)
	tex.gradient = grad
	_soft_puff_tex_cache = tex
	return tex


func _build_downwash() -> void:
	if _downwash != null and is_instance_valid(_downwash):
		_downwash.queue_free()
	_downwash = GPUParticles3D.new()
	_downwash.name = "RotorDownwashDust"
	_downwash.amount = 24 if _quality == 0 else (40 if _quality == 1 else 56)
	_downwash.lifetime = 0.85
	_downwash.local_coords = false
	_downwash.emitting = false
	_downwash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.12
	pm.emission_ring_radius = 1.45
	pm.emission_ring_inner_radius = 0.55
	pm.direction = Vector3(0.0, 0.22, 0.0)
	pm.spread = 85.0
	pm.initial_velocity_min = 2.6
	pm.initial_velocity_max = 5.4
	pm.gravity = Vector3(0.0, -1.2, 0.0)
	pm.scale_min = 0.55
	pm.scale_max = 1.25
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.20, 0.65, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.76, 0.68, 0.54, 0.0),
		Color(0.76, 0.68, 0.54, 0.26),
		Color(0.72, 0.64, 0.50, 0.14),
		Color(0.70, 0.62, 0.48, 0.0),
	])
	var rtex := GradientTexture1D.new()
	rtex.gradient = ramp
	pm.color_ramp = rtex
	_downwash.process_material = pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.65, 0.65)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_puff_tex()
	mat.albedo_color = Color.WHITE
	mat.disable_receive_shadows = true
	qm.material = mat
	_downwash.draw_pass_1 = qm
	add_child(_downwash)


func _build_dust_motes() -> void:
	if _dust_motes != null and is_instance_valid(_dust_motes):
		_dust_motes.queue_free()
	_dust_motes = GPUParticles3D.new()
	_dust_motes.name = "SunlitDustMotes"
	_dust_motes.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_dust_motes.amount = 36
	_dust_motes.lifetime = 2.8
	_dust_motes.local_coords = false
	_dust_motes.emitting = false
	_dust_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(14.0, 5.0, 14.0)
	pm.direction = Vector3(0.4, 0.12, 0.25)
	pm.spread = 45.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.75
	pm.gravity = Vector3(0.0, 0.04, 0.0)
	pm.scale_min = 0.035
	pm.scale_max = 0.075
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.78, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.94, 0.80, 0.0),
		Color(1.0, 0.94, 0.80, 0.22),
		Color(1.0, 0.94, 0.80, 0.20),
		Color(1.0, 0.94, 0.80, 0.0),
	])
	var rtex := GradientTexture1D.new()
	rtex.gradient = ramp
	pm.color_ramp = rtex
	_dust_motes.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.28, 0.28)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_puff_tex()
	mat.albedo_color = Color.WHITE
	mat.disable_receive_shadows = true
	qm.material = mat
	_dust_motes.draw_pass_1 = qm
	add_child(_dust_motes)


func _build_flyover_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# High-altitude twin-wing UAV / transport silhouette pointing along -Z
	var nose := Vector3(0.0, 0.0, -2.2)
	var tail := Vector3(0.0, 0.1, 2.0)
	var lw := Vector3(-3.6, 0.05, 0.2)
	var rw := Vector3(3.6, 0.05, 0.2)
	var mid_l := Vector3(-0.35, 0.0, 0.4)
	var mid_r := Vector3(0.35, 0.0, 0.4)
	st.set_normal(Vector3.UP)
	st.add_vertex(nose)
	st.add_vertex(lw)
	st.add_vertex(mid_l)
	st.add_vertex(nose)
	st.add_vertex(mid_r)
	st.add_vertex(rw)
	st.add_vertex(nose)
	st.add_vertex(mid_l)
	st.add_vertex(tail)
	st.add_vertex(nose)
	st.add_vertex(tail)
	st.add_vertex(mid_r)
	_flyover_mesh = st.commit()
	_flyover_mat = StandardMaterial3D.new()
	_flyover_mat.albedo_color = Color(0.20, 0.22, 0.25)
	_flyover_mat.roughness = 0.65


func notify_blast(pos: Vector3) -> void:
	for b in _birds:
		var bp: Vector3 = b["pos"]
		var diff := bp - pos
		var d := diff.length()
		if d < 70.0:
			var push := (diff / maxf(d, 0.5)) * randf_range(12.0, 22.0) + Vector3(0.0, 8.0, 0.0)
			b["scatter_vel"] = push
			b["scatter_t"] = 2.6


func _spawn_flyover(drone_pos: Vector3) -> void:
	if _flyover_mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _flyover_mesh
	mi.material_override = _flyover_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var angle := _rng.randf() * TAU
	var dir := Vector3(cos(angle), 0.0, sin(angle)).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x) * _rng.randf_range(95.0, 175.0) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var alt := _rng.randf_range(85.0, 130.0)
	var center := Vector3(drone_pos.x, _terrain_y(drone_pos.x, drone_pos.z), drone_pos.z) + side
	var start_p := center - dir * 220.0 + Vector3(0.0, alt, 0.0)
	mi.position = start_p
	mi.look_at_from_position(start_p, start_p + dir * 20.0, Vector3.UP)
	add_child(mi)
	_flyovers.append({
		"node": mi,
		"vel": dir * _rng.randf_range(26.0, 38.0),
		"life": 13.0,
	})


func _process(delta: float) -> void:
	var drone: Node3D = _drone.get_ref() as Node3D if _drone != null else null
	var has_drone := drone != null and is_instance_valid(drone)
	var drone_pos := drone.global_position if has_drone else Vector3.ZERO

	# 1. Update birds MultiMesh
	if _birds_mmi != null and _birds_mmi.multimesh != null and not _birds.is_empty():
		var mm := _birds_mmi.multimesh
		var t_now := Time.get_ticks_msec() * 0.001
		for i in range(_birds.size()):
			var b: Dictionary = _birds[i]
			var a := float(b["angle"]) + float(b["speed"]) * delta
			b["angle"] = a
			var anchor: Vector3 = b["anchor"]
			var rad := float(b["radius"])
			var orbit_pos := Vector3(anchor.x + cos(a) * rad, 0.0, anchor.z + sin(a) * rad)
			orbit_pos.y = _terrain_y(orbit_pos.x, orbit_pos.z) + float(b["alt"]) + sin(t_now * 2.4 + float(b["bob_phase"])) * 0.9
			var cur_pos: Vector3 = b["pos"]
			var st: float = float(b["scatter_t"])
			if has_drone and cur_pos.distance_to(drone_pos) < 24.0 and st <= 0.2:
				var away := (cur_pos - drone_pos).normalized()
				b["scatter_vel"] = away * 14.0 + Vector3(0.0, 6.0, 0.0)
				st = 2.0
				b["scatter_t"] = st
			var forward_dir := Vector3(-sin(a), 0.0, cos(a)).normalized()
			if st > 0.0:
				st = maxf(st - delta, 0.0)
				b["scatter_t"] = st
				var svel: Vector3 = b["scatter_vel"]
				cur_pos += svel * delta
				b["scatter_vel"] = svel.lerp(Vector3.ZERO, clampf(delta * 1.6, 0.0, 1.0))
				if svel.length_squared() > 0.2:
					forward_dir = Vector3(svel.x, 0.0, svel.z).normalized()
			else:
				cur_pos = cur_pos.lerp(orbit_pos, clampf(delta * 2.5, 0.0, 1.0))
			b["pos"] = cur_pos
			var yaw := atan2(-forward_dir.x, -forward_dir.z)
			var bank := sin(t_now * 4.5 + float(b["bob_phase"])) * 0.14
			var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, bank)
			basis = basis.scaled(Vector3.ONE * float(b["scale"]))
			mm.set_instance_transform(i, Transform3D(basis, cur_pos))

	# 2. Downwash ground dust below low hovering armed aircraft
	if _downwash != null and is_instance_valid(_downwash):
		var armed := false
		if has_drone:
			var fc = drone.get("flight_controller")
			armed = fc != null and (fc.get("state_armed") == true)
		if armed and has_drone and drone.visible:
			var gy := _terrain_y(drone_pos.x, drone_pos.z)
			var agl := drone_pos.y - gy
			if agl > 0.15 and agl < 3.5:
				_downwash.global_position = Vector3(drone_pos.x, gy + 0.12, drone_pos.z)
				_downwash.emitting = true
			else:
				_downwash.emitting = false
		else:
			_downwash.emitting = false

	# 3. Sunlit dust motes (Desktop MEDIUM/HIGH)
	if _dust_motes != null and is_instance_valid(_dust_motes):
		var show_motes := has_drone and (drone_pos.y - _terrain_y(drone_pos.x, drone_pos.z)) < 42.0
		if show_motes:
			_dust_motes.global_position = drone_pos + Vector3(0.0, 1.5, 0.0)
		_dust_motes.emitting = show_motes

	# 4. Distant horizon flyovers
	_flyover_timer -= delta
	if _flyover_timer <= 0.0:
		_flyover_timer = _rng.randf_range(28.0, 55.0)
		if _flyovers.size() < 2:
			_spawn_flyover(drone_pos)
	for idx in range(_flyovers.size() - 1, -1, -1):
		var f: Dictionary = _flyovers[idx]
		var nd: Node3D = f["node"] as Node3D
		f["life"] = float(f["life"]) - delta
		if nd == null or not is_instance_valid(nd) or float(f["life"]) <= 0.0:
			if nd != null and is_instance_valid(nd):
				nd.queue_free()
			_flyovers.remove_at(idx)
		else:
			nd.global_position += (f["vel"] as Vector3) * delta

	# 5. Rotate radar antennas & blink aviation obstacle beacons
	for r in _radars:
		if r != null and is_instance_valid(r):
			r.rotate_y(delta * 1.45)
	if not _beacons.is_empty():
		_beacon_t += delta
		var pulse := 1.0 if fmod(_beacon_t, 1.4) < 0.42 else 0.12
		for bm in _beacons:
			if bm != null:
				bm.albedo_color = Color(1.0, 0.14, 0.08) * pulse
				bm.emission_energy_multiplier = 5.0 * pulse



func _build_ambient_props() -> void:
	# 1. Animated flapping flags / windsocks (GPU vertex wave, zero CPU cost)
	var flag_pts := [
		Vector2(28.0, -24.0),
		Vector2(-38.0, 32.0),
		Vector2(62.0, 48.0),
		Vector2(-70.0, -52.0),
	]
	var flag_mat := ShaderMaterial.new()
	flag_mat.shader = FLAG_WIND_SHADER
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.55, 0.58, 0.62)
	pole_mat.metallic = 0.65
	pole_mat.roughness = 0.45
	for fp in flag_pts:
		var gy := _terrain_y(fp.x, fp.y)
		var holder := Node3D.new()
		holder.position = Vector3(fp.x, gy, fp.y)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.09
		cm.height = 9.5
		cm.radial_segments = 6
		pole.mesh = cm
		pole.material_override = pole_mat
		pole.position = Vector3(0.0, 4.75, 0.0)
		pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(pole)

		var cloth := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.6, 1.55)
		pm.subdivide_width = 10
		pm.subdivide_depth = 3
		pm.orientation = PlaneMesh.FACE_Z
		cloth.mesh = pm
		cloth.material_override = flag_mat
		cloth.position = Vector3(1.3, 8.65, 0.0)
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(cloth)
		add_child(holder)

	# 2. Rotating radar antennas + blinking red aviation beacons on tall masts
	var mast_pts := [
		Vector2(54.0, -68.0),
		Vector2(-86.0, 42.0),
	]
	var dish_mat := StandardMaterial3D.new()
	dish_mat.albedo_color = Color(0.76, 0.78, 0.75)
	dish_mat.metallic = 0.45
	dish_mat.roughness = 0.48
	for mp in mast_pts:
		var gy := _terrain_y(mp.x, mp.y)
		var mast := Node3D.new()
		mast.position = Vector3(mp.x, gy, mp.y)
		var tower := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.16
		tm.bottom_radius = 0.42
		tm.height = 14.0
		tm.radial_segments = 6
		tower.mesh = tm
		tower.material_override = pole_mat
		tower.position = Vector3(0.0, 7.0, 0.0)
		tower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mast.add_child(tower)

		var spinner := Node3D.new()
		spinner.position = Vector3(0.0, 14.2, 0.0)
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.4, 0.55, 0.28)
		bar.mesh = bm
		bar.material_override = dish_mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spinner.add_child(bar)
		mast.add_child(spinner)
		_radars.append(spinner)

		var beacon := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = 0.22
		bs.height = 0.44
		bs.radial_segments = 8
		bs.rings = 4
		beacon.mesh = bs
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = Color(1.0, 0.14, 0.08)
		bmat.emission_enabled = true
		bmat.emission = Color(1.0, 0.12, 0.06)
		bmat.emission_energy_multiplier = 4.5
		beacon.material_override = bmat
		beacon.position = Vector3(0.0, 15.1, 0.0)
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mast.add_child(beacon)
		_beacons.append(bmat)
		add_child(mast)

	# 3. Rising distant chimney / ruin smoke plume (1 lightweight GPU particle system)
	var smoke := GPUParticles3D.new()
	smoke.name = "AmbientSmokePlume"
	smoke.amount = 18
	smoke.lifetime = 7.5
	smoke.preprocess = 4.0
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-24, -4, -24), Vector3(48, 46, 48))
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 1.2
	spm.direction = Vector3(0.35, 1.0, 0.18).normalized()
	spm.spread = 14.0
	spm.gravity = Vector3(0.45, 0.35, 0.20)
	spm.initial_velocity_min = 1.8
	spm.initial_velocity_max = 3.2
	spm.scale_min = 2.8
	spm.scale_max = 6.5
	spm.color = Color(0.55, 0.56, 0.58, 0.34)
	smoke.process_material = spm
	var squad := QuadMesh.new()
	squad.size = Vector2(1.0, 1.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.billboard_keep_scale = true
	smat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(0.65, 0.66, 0.68, 0.32)
	squad.material = smat
	smoke.draw_pass_1 = squad
	var sy := _terrain_y(-48.0, -72.0)
	smoke.position = Vector3(-48.0, sy + 6.0, -72.0)
	add_child(smoke)
