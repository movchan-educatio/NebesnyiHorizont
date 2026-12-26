extends Node

## Run with a private APPDATA and WORKSHOP_SHOT_DIR. No player builds are modified.
const Designs = preload("res://workshop/resources/drone_preset_definition.gd")
const Rig = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const Builds = preload("res://workshop/scripts/drone_build_manager.gd")
var folder := OS.get_environment("WORKSHOP_SHOT_DIR")
var rig: Rig

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	print("PROFILE ", OS.get_user_data_dir())
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	if Global.startup:
		Global.initialize()
	var inspect := OS.get_environment("ICE_INSPECT") == "1"
	var quick := inspect or OS.get_environment("ICE_ONLY") == "1"
	if not quick:
		await _cards()
	rig = Rig.new()
	add_child(rig)
	rig._ensure_rig()
	rig._viewport.size = Vector2i(1280, 720)
	rig._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	rig._studio_env.apply_quality_level(2)
	for idx in [11, 0]:
		rig._ensure_model_loaded(idx)
		var model := rig._current_model
		var center := rig._model_bounds.get_center()
		rig._camera.fov = 28.0
		rig._camera.position = center + Vector3(0.54, 0.40, -0.77).normalized() * 1.65
		rig._camera.look_at(center)
		print("RIG ", idx, " ", rig._camera.transform, " ", rig._model_bounds)
		await _shot("%d_original" % idx)
		for pid in Designs.PRESET_ORDER:
			if inspect and pid != "ice":
				continue
			if quick and pid not in ["ice","stealth","racing_red"]:
				continue
			var cfg := Designs.build_configuration(pid, idx)
			var res := Rig.PartsManager.apply_parts(model, idx, cfg.get_parts(), cfg.get_lighting(), 2)
			var cls: Dictionary = res.classification
			Rig.MaterialManager.apply_configuration(model, cls, cfg, 2)
			rig._studio_env.fit_floor_to_bounds(MenuUI.preview_world_bounds(model))
			if pid in ["factory","ice"]:
				_audit(model, cls, "%d_%s" % [idx,pid])
			await _shot("%d_%s" % [idx,pid])
			if inspect:
				await _inspect(idx, cls)
			if not quick and idx == 11 and pid in ["ice","stealth"]:
				await _measure(pid)
	get_tree().quit()

func _audit(model: Node3D, cls: Dictionary, tag: String) -> void:
	var out := FileAccess.open(folder.path_join(tag + ".txt"), FileAccess.WRITE)
	for mi: MeshInstance3D in cls.mesh_to_zone:
		if not mi.is_visible_in_tree():
			continue
		var box: AABB = model.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		var src: Dictionary = model.get_meta("workshop_mat_snapshot")[mi.get_instance_id()].surf_sources[0]
		var fmt := mi.mesh.surface_get_arrays(0)
		out.store_line("%s %s %s %s uv%d tan%d a%d n%d r%d" % [cls.mesh_to_zone[mi],mi.name,box.get_center(),box.size,int(fmt[Mesh.ARRAY_TEX_UV] != null),int(fmt[Mesh.ARRAY_TANGENT] != null),int(src.albedo_tex != null),int(src.normal_tex != null),int(src.rough_tex != null)])

func _shot(tag: String) -> void:
	for i in 5:
		await RenderingServer.frame_post_draw
	rig._viewport.get_texture().get_image().save_png(folder.path_join(tag + ".png"))

func _cards() -> void:
	for pass_idx in 2:
		Rig.clear_memory_cache()
		var renderer := Rig.new()
		add_child(renderer)
		var keys := {}
		var start := Time.get_ticks_msec()
		var hits := 0
		for pid in Designs.PRESET_ORDER:
			var cfg := Designs.build_configuration(pid,11)
			var key := "preset_%s_%s" % [pid,Builds.get_thumbnail_cache_key(11,cfg)]
			keys[key] = pid
			if renderer.request_thumbnail(key,11,cfg) != null:
				hits += 1
		while renderer.is_busy():
			await get_tree().process_frame
		print("CARDS ", pass_idx, " ms=",Time.get_ticks_msec()-start," hits=",hits," q=",QualityManager.level())
		for key in keys:
			renderer.get_cached_thumbnail(key).get_image().save_png(folder.path_join("card_"+keys[key]+".png"))
		renderer.queue_free()
		await get_tree().process_frame

func _measure(pid: String) -> void:
	for i in 45:
		await RenderingServer.frame_post_draw
	var samples := []
	var t := Time.get_ticks_usec()
	for i in 180:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append((now-t)/1000.0)
		t = now
	samples.sort()
	print("BENCH ",pid," median=",samples[90]," p95=",samples[170]," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," prim=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," vram=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)," static=",Performance.get_monitor(Performance.MEMORY_STATIC))

func _inspect(idx: int, cls: Dictionary) -> void:
	var camera := rig._camera
	var model := rig._current_model
	var center := rig._model_bounds.get_center() - Vector3.UP*0.045
	var saved := camera.transform
	for speed in [0,780]:
		for disk in model.find_children("FpvPropBlurDisk","MeshInstance3D",true,false):
			disk.visible = speed > 0
			if disk.visible:
				disk.material_override.set_shader_parameter("blur_alpha",0.58)
				disk.material_override.set_shader_parameter("rpm_norm",1.0)
		for frame in 72:
			var yaw := PI - TAU*frame/72.0
			camera.position = center + Vector3(sin(yaw),0.37,cos(yaw)).normalized()*1.86
			camera.look_at(center)
			if speed > 0:
				DroneCatalog.animate_propellers(model,1.0/60,[780,780,780,780])
			await RenderingServer.frame_post_draw
			if frame%3 == 0:
				rig._viewport.get_texture().get_image().save_png(folder.path_join("%d_orbit_%d_%02d.png"%[idx,speed,frame]))
	for disk in model.find_children("FpvPropBlurDisk","MeshInstance3D",true,false):
		disk.visible = false
	for side: float in [-1,1]:
		camera.position = center + Vector3(0,side*2.65,-0.07)
		camera.look_at(center)
		await _shot("%d_%s"%[idx,"top" if side > 0 else "bottom"])
	camera.transform = saved
	for backdrop in ["obsidian","white_studio","env"]:
		rig._studio_env.set_photo_backdrop(backdrop)
		await _shot("%d_%s"%[idx,backdrop])
	var exploded := preload("res://workshop/scripts/workshop_exploded_view.gd").new()
	exploded.capture_model(model,cls)
	exploded.set_enabled(true,true)
	camera.position = center + saved.basis.z*3.6
	camera.look_at(center)
	await _shot("%d_exploded"%idx)
	exploded.restore_rest_pose()
	for level in [0,1,2]:
		rig._studio_env.apply_quality_level(level)
		Rig.MaterialManager.apply_configuration(model,cls,Designs.build_configuration("ice",idx),level)
		camera.transform = saved
		await _shot("%d_tier%d"%[idx,level])
	if idx == 11:
		for pair in [["battery","battery",0.74],["motors","motor",0.48],["propellers_front","blade",0.78],["protected_lens","camera",0.36],["battery_strap","mount",0.43]]:
			var focus := Vector3.ZERO
			var best := INF
			for mi in cls.zone_to_meshes[pair[0]]:
				var pt: Vector3 = mi.global_transform*mi.get_aabb().get_center()
				if pt.distance_to(saved.origin) < best:
					focus = pt
					best = pt.distance_to(saved.origin)
			var angle := Vector3(0.54,0.49,-0.75) if pair[1] != "camera" else Vector3(0.21,0.2,-1)
			camera.position = focus + angle.normalized()*float(pair[2])
			camera.look_at(focus)
			await _shot("detail_"+pair[1])
	camera.transform = saved
