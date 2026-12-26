extends Node

## Run with a private APPDATA and WORKSHOP_SHOT_DIR. No player builds are modified.
const Designs = preload("res://workshop/resources/drone_preset_definition.gd")
const Rig = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const Builds = preload("res://workshop/scripts/drone_build_manager.gd")
var folder := OS.get_environment("WORKSHOP_SHOT_DIR")
var rig: Rig
const HEROES := ["stealth","arctic","toxic","lava"]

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
	var phone := OS.get_environment("WORKSHOP_PHONE_BENCH") == "1"
	var draft := OS.get_environment("WORKSHOP_DRAFT") == "1"
	if not quick and not phone and not draft:
		await _cards()
	rig = Rig.new()
	add_child(rig)
	rig._ensure_rig()
	rig._viewport.size = Vector2i(1280, 720)
	rig._viewport.msaa_3d = Viewport.MSAA_2X
	rig._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	rig._studio_env.apply_quality_level(2)
	if phone:
		await _phone_bench()
		get_tree().quit()
		return
	for idx in [11, 0]:
		rig._ensure_model_loaded(idx)
		var model := rig._current_model
		var center := rig._model_bounds.get_center()
		rig._camera.fov = 28.0
		rig._camera.position = center + Vector3(0.54, 0.40, -0.77).normalized() * 1.65
		rig._camera.look_at(center)
		print("RIG ", idx, " ", rig._camera.transform, " ", rig._model_bounds)
		await _shot("%d_original" % idx)
		var fixed := rig._camera.transform
		for pid in Designs.PRESET_ORDER:
			if draft and pid not in HEROES:
				continue
			if inspect and pid != "ice":
				continue
			if quick and pid not in ["ice","stealth","racing_red"]:
				continue
			var cfg := Designs.build_configuration(pid, idx)
			rig._camera.transform = fixed
			var res := Rig.PartsManager.apply_parts(model, idx, cfg.get_parts(), cfg.get_lighting(), 2)
			var cls: Dictionary = res.classification
			Rig.MaterialManager.apply_configuration(model, cls, cfg, 2)
			rig._studio_env.fit_floor_to_bounds(MenuUI.preview_world_bounds(model))
			rig._studio_env.set_design(cfg,model)
			if draft:
				rig._model_bounds = MenuUI.preview_world_bounds(model)
				rig._frame_camera_isometric()
			if pid in ["factory","ice"]:
				_audit(model, cls, "%d_%s" % [idx,pid])
			await _shot("%d_%s" % [idx,pid])
			if inspect:
				await _inspect(idx, cls)
			if not quick and not draft and idx == 11 and (pid in HEROES or pid == "ice"):
				await _measure(pid)
			if not draft and not quick:
				await _survey(idx,pid,cls)
	get_tree().quit()

func _survey(idx: int, pid: String, cls: Dictionary) -> void:
	var model := rig._current_model
	var camera := rig._camera
	var prefix := "%d_%s_" % [idx,pid]
	rig._model_bounds = MenuUI.preview_world_bounds(model)
	rig._frame_camera_isometric()
	var center := Rig.CameraScript.studio_focus(rig._model_bounds)
	var dist := camera.position.distance_to(center)
	if pid in ["stealth","lava"]:
		camera.position.x = -camera.position.x
		camera.look_at(center)
	await _shot(prefix+"studio")
	var hero := camera.transform
	if pid == "factory":
		return
	for pair in [["battery","pack",0.83],["motors","bell",0.55],["propellers_front","blade",1.0],["protected_lens","camera",0.48]]:
		if pair[1] != "pack" and pid not in HEROES:
			continue
		var best := INF
		var focus := Vector3.ZERO
		var group: Array = cls.zone_to_meshes.get(pair[0],[])
		if group.is_empty() and pair[1] == "camera":
			group = cls.zone_to_meshes.get("camera_housing",[])
		for mi in group:
			if not mi.is_visible_in_tree():
				continue
			var pt: Vector3 = mi.global_transform*mi.get_aabb().get_center()
			if pt.distance_to(hero.origin)<best:
				focus = pt
				best = pt.distance_to(hero.origin)
		if is_inf(best):
			print("NO TARGET ", prefix, pair[1])
			continue
		camera.position = focus+hero.basis.z*float(pair[2])
		camera.look_at(focus)
		await _shot(prefix+pair[1])
	if pid not in HEROES:
		return
	for pair in [["side",Vector3(1,0.12,0)],["rear",Vector3(0,0.22,1)],["top",Vector3(0,1,-0.01)]]:
		camera.position = center + (pair[1] as Vector3).normalized()*maxf(dist,2.7 if pair[0]=="top" else 1.9)
		camera.look_at(center)
		await _shot(prefix+pair[0])
	var rest := {}
	for m in model.get_meta("workshop_hardpoints").motors:
		rest[m.pivot] = m.pivot.transform
	for speed in [0,780]:
		for disk in model.find_children("FpvPropBlurDisk","MeshInstance3D",true,false):
			disk.visible = speed>0
			if disk.visible:
				disk.material_override.set_shader_parameter("blur_alpha",0.58)
				disk.material_override.set_shader_parameter("rpm_norm",1.0)
		for i in 72:
			camera.position = center+Vector3(sin(i*TAU/72),0.48,cos(i*TAU/72)).normalized()*maxf(dist,1.9)
			camera.look_at(center)
			if speed>0:
				DroneCatalog.animate_propellers(model,1.0/60,[780,780,780,780])
			await RenderingServer.frame_post_draw
			if i%6 == 0:
				rig._viewport.get_texture().get_image().save_png(folder.path_join(prefix+"orbit_%d_%02d.png"%[speed,i]))
	for pivot in rest:
		pivot.transform = rest[pivot]
	for disk in model.find_children("FpvPropBlurDisk","MeshInstance3D",true,false):
		disk.visible = false
	camera.transform = hero
	rig._studio_env._env.glow_enabled = false
	rig._studio_env.set_design(Designs.build_configuration("factory",idx),model)
	await _shot(prefix+"neutral")
	rig._studio_env.apply_quality_level(2)

func _phone_bench() -> void:
	rig._viewport.size = Vector2i(1300,600)
	rig._ensure_model_loaded(11)
	for tier in [0,1]:
		rig._viewport.msaa_3d = Viewport.MSAA_DISABLED
		rig._viewport.scaling_3d_mode = QualityManager.scaling_mode()
		rig._viewport.scaling_3d_scale = 0.67 if tier == 0 else 0.85
		rig._studio_env.apply_quality_level(tier)
		for pid in HEROES:
			var cfg := Designs.build_configuration(pid,11)
			var res := Rig.PartsManager.apply_parts(rig._current_model,11,cfg.get_parts(),cfg.get_lighting(),tier)
			Rig.MaterialManager.apply_configuration(rig._current_model,res.classification,cfg,tier)
			rig._model_bounds = MenuUI.preview_world_bounds(rig._current_model)
			rig._studio_env.fit_floor_to_bounds(rig._model_bounds)
			rig._studio_env.set_design(cfg,rig._current_model)
			rig._frame_camera_isometric()
			var tag := "%s_q%d" % [pid,tier]
			await _shot(tag)
			await _measure(tag)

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
	var triangles := 0
	for mi: MeshInstance3D in rig._current_model.find_children("*","MeshInstance3D",true,false):
		if mi.is_visible_in_tree() and mi.mesh:
			triangles += int(mi.mesh.get_faces().size()/3.0)
	print("MODEL ",pid," triangles=",triangles," max_fps=",Engine.max_fps," msaa=",rig._viewport.msaa_3d)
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
