extends Node

## Graphical contact sheets and surface audit. Use an isolated APPDATA.
const Designs = preload("res://workshop/resources/drone_preset_definition.gd")
const Rig = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const Custom = preload("res://workshop/scripts/drone_customization.gd")
const Views := {
	"studio": Vector3(0.58,0.57,-0.82), "front": Vector3.FORWARD,
	"side": Vector3.RIGHT, "top": Vector3.UP, "bottom": Vector3.DOWN,
	"detail": Vector3(-0.62,0.39,-0.72)
}
var base := OS.get_environment("WORKSHOP_SHOT_DIR")
var rig: Rig
var report: FileAccess
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	print("PROFILE ", OS.get_user_data_dir(), " GPU ", RenderingServer.get_video_adapter_name(), " ",RenderingServer.get_current_rendering_method())
	if base.is_empty() or args.is_empty() or (DisplayServer.get_name() == "headless" and args[0] != "restart"):
		get_tree().quit(2)
		return
	if Global.startup:
		Global.initialize()
	var mode := args[0]
	if mode not in ["mobile","forward","parity","restart","bench","before","control","detail_check"]:
		get_tree().quit(2)
		return
	if mode in ["parity","restart"]:
		if not OS.get_user_data_dir().replace("\\","/").begins_with(base.replace("\\","/")+"/profile_parity/"):
			push_error("An isolated profile_parity APPDATA inside WORKSHOP_SHOT_DIR is required.")
			get_tree().quit(2)
			return
		await _parity(mode=="restart")
		return
	var folder := base.path_join(mode)
	DirAccess.make_dir_recursive_absolute(folder)
	report = FileAccess.open(folder.path_join("surfaces.tsv"),FileAccess.WRITE)
	if report == null:
		get_tree().quit(2)
		return
	report.store_line("model\tstyle\tmesh\tslot\tslots\tsource\tuv\tmaps\tzone\tresult\tactive\tcolor\tcenter\tsize\tpath\tmaterial\troughness\tmetallic")
	rig = Rig.new()
	add_child(rig)
	rig._ensure_rig()
	rig._viewport.size = Vector2i(1440,900)
	rig._viewport.msaa_3d = Viewport.MSAA_4X
	rig._studio_env.apply_quality_level(2)
	rig._studio_env._floor_mesh.hide()
	rig._studio_env._podium.hide()
	if mode == "bench":
		await _benchmark(folder)
		get_tree().quit(int(failures>0))
		return
	var env := rig._studio_env._env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("667383")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	for idx in [3,13,14,15,0,1,2,4,5,6,7,8,9,10,11,12]:
		if args.size()>1 and not str(idx) in args:
			continue
		if not rig._ensure_model_loaded(idx):
			failures += 1
			continue
		rig._studio_env._podium.hide()
		var model := rig._current_model
		var bounds := rig._model_bounds
		print("MODEL ",idx," ",bounds)
		var styles := Designs.PRESET_ORDER.duplicate()
		if mode == "control":
			await _check_factory(model,idx,bounds)
			continue
		if mode in ["mobile","detail_check"]:
			styles.push_front("stock")
		for pid in styles:
			if pid != "stock":
				var cfg := Designs.build_configuration(pid,idx)
				Custom.apply_configuration_to_model(model,idx,cfg,2,false,"",true)
				_audit(model,idx,pid)
			for view in Views:
				if view != "studio" and (mode not in ["mobile","detail_check"] or pid == "stock"):
					continue
				var cam := rig._camera
				var axis: Vector3 = Views[view]
				var center := bounds.get_center()
				if view in ["side","front"] and idx in [0,1,2,3,5,10,11,12,14,15]:
					center.y += bounds.size.y*0.06
				cam.position = center + axis.normalized()*3.0
				cam.look_at(center, Vector3.BACK if absf(axis.y)==1.0 else Vector3.UP)
				var projected := cam.transform.affine_inverse()*bounds
				var h := maxf(projected.size.y,projected.size.x/1.6)
				cam.set_orthogonal(h*(0.36 if view=="detail" else (1.06 if view=="studio" else 1.19)),0.01,12.0)
				rig._viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				var image := rig._viewport.get_texture().get_image()
				var path := folder.path_join("%02d_%s_%s"%[idx,pid,view])
				var err := image.save_png(path+".png") if view=="studio" else image.save_jpg(path+".jpg",0.97)
				if err != OK:
					failures += 1
			print("FRAME ",idx," ",pid)
		report.flush()
	report.close()
	print("ART failures=",failures)
	get_tree().quit(int(failures>0))

# Compare untouched, reset-only and styled/reset passes on the same scene.
func _check_factory(model: Node3D, idx: int, bounds: AABB) -> void:
	var cam := rig._camera
	var center := bounds.get_center()
	cam.position = center + Views.studio.normalized()*3.0
	cam.look_at(center,Vector3.UP)
	var projected := cam.transform.affine_inverse()*bounds
	cam.set_orthogonal(maxf(projected.size.y,projected.size.x/1.6)*1.06,0.01,12.0)
	var original := _signature(model)
	var originals := {}
	for raw in model.find_children("*","MeshInstance3D",true,false):
		var mi := raw as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null or mi.has_meta("workshop_lens_bound"):
			continue
		for slot in mi.mesh.get_surface_count():
			originals[[mi,slot]] = mi.get_active_material(slot)
	var images: Array[PackedByteArray] = []
	for state in ["fresh","repeat","factory","cycle"]:
		if state == "factory":
			Custom.apply_configuration_to_model(model,idx,Designs.build_configuration("factory",idx),2,false,"",true)
		if state == "cycle":
			for pid in Designs.PRESET_ORDER:
				Custom.apply_configuration_to_model(model,idx,Designs.build_configuration(pid,idx),2,false,"",true)
		_compare(original,_signature(model),"%d %s" % [idx,state])
		for key in originals:
			var item := key[0] as MeshInstance3D
			if not is_instance_valid(item) or item.get_active_material(key[1]) != originals[key]:
				print("MATERIAL DIFF ",idx," ",state," ",key)
				failures += 1
		rig._viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		images.append(rig._viewport.get_texture().get_image().get_data())
	for i in range(1,4):
		var diff := 0
		var peak := 0
		var total := 0
		var frame := images[i]
		var ref := images[0] if i < 3 else images[2]
		if frame != ref:
			for j in frame.size():
				var delta := absi(frame[j]-ref[j])
				if delta > 0:
					total += delta
					diff += 1
					peak = maxi(peak,delta)
		print("RESET ",idx," pass=",i," channels=",diff," max=",peak," sum=",total)


func _audit(model: Node3D, idx: int, pid: String) -> void:
	var cls := Rig.PartClassifier.classify_model(model,idx)
	var snapshot: Dictionary = model.get_meta("workshop_mat_snapshot",{})
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		var mi := mesh as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var zone: String = cls.mesh_to_zone.get(mi,"unknown")
		if mi.has_meta("led_zone"):
			zone = "leds"
		elif mi.has_meta("workshop_cosmetic"):
			zone = "fitting"
		elif DroneCatalog._is_under_mounted_weapon(mi,model):
			zone = "protected_external"
		var snap: Dictionary = snapshot.get(mi.get_instance_id(),{})
		var box: AABB = snap.get("drone_space_xf",Transform3D.IDENTITY)*mi.get_aabb()
		for s in mi.mesh.get_surface_count():
			var src: Material = snap.get("orig_override")
			if src == null and s < snap.get("orig_surfaces",[]).size():
				src = snap.orig_surfaces[s]
			if src == null:
				src = mi.mesh.surface_get_material(s)
			var mat := mi.get_active_material(s)
			var maps := ""
			if src is BaseMaterial3D:
				for channel in ["albedo","normal","roughness","metallic","ao","emission"]:
					var tex: Texture2D = src.get(channel+"_texture")
					if tex:
						maps += channel+"@"+str(tex.get_width())+" "
			var result := "unresolved"
			if zone == "protected_tech" and src != mat and pid != "factory" and mi.name in [&"Uman_Freestyle_3_wire",&"Uman_Freestyle_5_wire",&"Uman_Freestyle_7_wire",&"Upgrade_Grim7_LeadR"]:
				result = "sleeve"
			elif zone.begins_with("protected") or zone == "leds":
				result = "protected"
			elif zone == "fitting":
				result = "fitting"
			elif mi.has_meta("workshop_bumper_material"):
				result = "masked_bumper"
			elif mi.get_meta("workshop_preserve_material",false):
				result = "module"
			elif pid=="factory":
				result = "factory"
			elif mat is ShaderMaterial and mat.get_shader_parameter("finish_id")==Rig.ConfigScript.FINISHES.find(pid):
				result = "paint"
			if result=="unresolved" or zone=="unknown" or mat == null:
				failures += 1
			var uv: bool = (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV) != 0 if mi.mesh is ArrayMesh else mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV] != null
			var surface_zone := Rig.PartClassifier.surface_zone(mi,s,zone)
			var active: String = mat.shader.resource_path.get_file() if mat is ShaderMaterial and mat.shader != null else (mat.get_class() if mat else "-")
			var color: Variant = mat.get_shader_parameter("base_color") if mat is ShaderMaterial else (mat.albedo_color if mat is BaseMaterial3D else null)
			report.store_csv_line([str(idx),pid,mi.name,str(s),str(mi.mesh.get_surface_count()),
				src.resource_name if src else "-",str(uv),maps,surface_zone,result,active,str(color),str(box.get_center()),str(box.size),
				str(model.get_path_to(mi)),src.get_class() if src else "-",
				str(src.roughness) if src is BaseMaterial3D else "-",str(src.metallic) if src is BaseMaterial3D else "-"],"\t")

const Preview = preload("res://workshop/scripts/workshop_preview.gd")
const PARAMS := ["base_color","primary_color","secondary_color","roughness_val","metallic_val",
	"clearcoat_val","opacity_val","finish_id","finish_zone","airframe_id","art_layout",
	"has_livery","has_stickers","wear_params","led_enabled","brightness","anim_mode",
	"source_detail_strength","has_source_albedo","has_source_normal","detail_scale","quality_tier"]

func _signature(model: Node3D) -> Array[String]:
	var rows: Array[String] = []
	for raw in model.find_children("*","MeshInstance3D",true,false):
		var mi := raw as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null or DroneCatalog._is_under_mounted_weapon(mi,model):
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var values := [mi.name,s,mi.mesh.get_surface_count(),mi.get_aabb().size.snapped(Vector3.ONE*0.0001)]
			if mat is ShaderMaterial:
				values.append(mat.shader.resource_path)
				for parameter in PARAMS:
					values.append(mat.get_shader_parameter(parameter))
				for parameter in ["part_origin","part_span"]:
					var coord: Variant = mat.get_shader_parameter(parameter)
					if coord is Vector3:
						values.append(Vector3i((coord*1000.0).round()))
			elif mat is BaseMaterial3D:
				values.append_array([mat.resource_name,mat.albedo_color,mat.roughness,mat.metallic,
					mat.albedo_texture.resource_path if mat.albedo_texture else ""])
			rows.append(str(values))
	rows.sort()
	return rows

func _compare(a: Array[String], b: Array[String], label: String) -> void:
	if not a.is_empty() and a == b:
		return
	failures += 1
	print("DIFF ",label," sizes ",a.size()," ",b.size())
	for row in a:
		if not b.has(row):
			print("WS ",row)
			break
	for row in b:
		if not a.has(row):
			print("OTHER ",row)
			break

func _parity(restart: bool) -> void:
	var ws := Preview.new()
	ws.size = Vector2(320,200)
	add_child(ws)
	ws.apply_quality_settings(QualityManager.level())
	var mount := Node3D.new()
	add_child(mount)
	var checks := 0
	for idx in 16:
		var uid := "Individual %02d" % idx
		var pid_saved := Designs.PRESET_ORDER[idx % (Designs.PRESET_ORDER.size()-1)]
		var own := Designs.build_configuration(pid_saved,idx)
		own.build_name = uid
		own.set_zone_style("frame",Rig.ConfigScript.make_zone_style("#3739%02x" % (48+idx),"carbon_matte",true))
		if restart:
			var saved := Custom.get_active_config(idx)
			if saved.get_zone_style("frame") != own.get_zone_style("frame") or saved.get_livery() != own.get_livery() or saved.get_parts() != own.get_parts():
				print("CONFIG DIFF ",idx)
				failures += 1
			if saved.finish_id != pid_saved or saved.build_name != uid or saved.drone_preset_index != idx:
				failures += 1
			continue
		if not ws.load_drone(idx):
			failures += 1
			continue
		var stock := _signature(ws.get_current_model())
		for pid in Designs.PRESET_ORDER:
			var cfg := Designs.build_configuration(pid,idx)
			ws.apply_configuration(cfg)
			var expected := _signature(ws.get_current_model())
			if pid == "factory":
				_compare(stock,expected,"%d factory reset"%idx)
			if Custom.save_active_config(idx,cfg) != OK:
				failures += 1
			Custom.reload_from_disk()
			for hq in [true,false]:
				var model := DroneCatalog.attach_model(mount,idx,hq)
				_compare(expected,_signature(model),"%d %s hq=%s"%[idx,pid,hq])
				mount.remove_child(model)
				model.free()
			checks += 3
			await get_tree().process_frame
		# Exercise the same preview with no intervening draw or deletion frame.
		for pid in ["lava","ice","stealth","racing_red","toxic","ukraine","galaxy","abyss","violet_storm","crystal","factory"]:
			ws.apply_configuration(Designs.build_configuration(pid,idx))
		_compare(stock,_signature(ws.get_current_model()),"%d rapid reset"%idx)
		if Custom.save_active_config(idx,own) != OK:
			failures += 1
		print("CHECKS ",checks," failures ",failures)
	print("PARITY restart=",restart," models=16 contexts=",checks," failures=",failures)
	get_tree().quit(int(failures>0))

func _benchmark(folder: String) -> void:
	var file := FileAccess.open(folder.path_join("timings.tsv"),FileAccess.WRITE)
	file.store_line("model\tstyle\tmedian_ms\tp95_ms\tdraw_calls")
	rig._viewport.size = Vector2i(1300,600)
	rig._viewport.msaa_3d = Viewport.MSAA_DISABLED
	rig._viewport.scaling_3d_scale = 0.85
	rig._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	rig._studio_env.apply_quality_level(1)
	for idx in 16:
		if not rig._ensure_model_loaded(idx):
			failures += 1
			continue
		for pid in Designs.PRESET_ORDER:
			var cfg := Designs.build_configuration(pid,idx)
			Custom.apply_configuration_to_model(rig._current_model,idx,cfg,1,false,"",true)
			rig._studio_env.fit_floor_to_bounds(MenuUI.preview_world_bounds(rig._current_model))
			rig._studio_env.set_design(cfg,rig._current_model)
			for frame in 5:
				await RenderingServer.frame_post_draw
			var times: Array[float] = []
			var last := Time.get_ticks_usec()
			for frame in 24:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				times.append((now-last)/1000.0)
				last = now
			times.sort()
			file.store_line("%d\t%s\t%.3f\t%.3f\t%d" % [idx,pid,(times[11]+times[12])*0.5,times[22],
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		file.flush()
		print("BENCH model=",idx," cap=",Engine.max_fps)
	file.close()
	print("BENCH failures=",failures)
