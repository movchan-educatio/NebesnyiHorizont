extends Node

var failures := 0


func _check(ok: bool, label_text: String) -> void:
	if not ok:
		failures += 1
		push_error(label_text)


func _populate(scene: Node) -> Array:
	var mesh := MeshInstance3D.new()
	scene.add_child(mesh)
	mesh.mesh = BoxMesh.new()
	var source := StandardMaterial3D.new()
	source.emission_enabled = true
	source.cull_mode = BaseMaterial3D.CULL_DISABLED
	source.albedo_texture = GradientTexture1D.new()
	source.next_pass = StandardMaterial3D.new()
	mesh.material_override = source
	var other := MeshInstance3D.new()
	other.mesh = BoxMesh.new()
	other.mesh.material = source.duplicate()
	scene.add_child(other)
	return [weakref(scene), weakref(source), weakref(source.albedo_texture), weakref(source.next_pass)]


func _ready() -> void:
	OS.set_environment("QA_SIMULATE_IOS", "1")
	var cache = SceneLoader._mobile_variants
	cache.clear()
	var scene := Node.new()
	scene.scene_file_path = scene_file_path
	var refs := _populate(scene)
	cache.capture(scene)
	cache.capture(scene)
	_check(cache._variants.size() == 1, "Deduplicate identical variants")
	for variant in cache._variants.values():
		_check(variant.emission_enabled and variant.cull_mode == BaseMaterial3D.CULL_DISABLED, "Feature switches")
		_check(variant.albedo_texture == null and variant.next_pass == null, "No texture or next pass")
	scene.free()
	await get_tree().process_frame
	for ref in refs:
		_check(ref.get_ref() == null, "Outgoing resource released")
	for i in 100:
		var m := StandardMaterial3D.new()
		m.render_priority = i
		m.transparency = i % 4
		m.billboard_mode = (i / 4) % 4
		m.cull_mode = (i / 16) % 3
		m.emission_enabled = i >= 48
		cache._collect(m, {})
	_check(cache._variants.size() == cache.LIMIT, "Bounded variant count")
	var rig := Node.new()
	rig.scene_file_path = "res://sceneries/OilRigLevel.tscn"
	var ocean := load("res://maps/oil_rig/shaders/ocean_water.gdshader") as Shader
	var ocean_ref: WeakRef = weakref(ocean)
	var texture := FreestyleCourse.get_horizon_gate_texture()
	var texture_ref: WeakRef = weakref(texture)
	var sky := QualityManager._get_static_sky()
	var sky_ref: WeakRef = weakref(sky)
	_check(ocean != null and texture != null and sky != null, "Loaded flight resources")
	cache.capture(rig)
	rig.free()
	ocean = null
	_check(ocean_ref.get_ref() != null and cache._programs.size() <= cache.RIG_PROGRAMS.size(),
			"Loaded rig shader survives a full material cache")
	SceneLoader.notification(NOTIFICATION_OS_MEMORY_WARNING)
	_check(cache._variants.is_empty() and cache._scanned.is_empty() and cache._programs.is_empty(),
			"Memory warning clears shader caches")
	_check(QualityManager._static_sky_materials.is_empty() and FreestyleCourse._cached_gate_tex == null,
			"Memory warning releases cached flight textures")
	_check(texture.get_width() > 0 and sky.panorama != null, "Live scene references remain usable")
	texture = null
	sky = null
	await get_tree().process_frame
	_check(ocean_ref.get_ref() == null and texture_ref.get_ref() == null and sky_ref.get_ref() == null,
			"No retained shader or flight textures after release")
	print("[VARIANTS] failures=", failures)
	get_tree().quit(int(failures > 0))
