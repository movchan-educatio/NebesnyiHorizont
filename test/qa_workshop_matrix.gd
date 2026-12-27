extends "res://test/qa_workshop_art.gd"

## Uses the production thumbnail rig at review resolution. Optional user args
## select individual drone numbers and/or preset names. A missing, changed or
## failed entry is captured again. The ledger is flushed after each capture.
const Builds = preload("res://workshop/scripts/drone_build_manager.gd")
const Stats = preload("res://workshop/resources/drone_stats_calculator.gd")
const REV := "fleet17.4"
const SIZE := Vector2i(1280,800)
var hashes := {}
var entries := {}
var captured := 0
var reused := 0
var seen := {}
var folder := ""

func _fingerprint(paths: Array) -> String:
	var keys := PackedStringArray()
	for path: String in paths:
		if not hashes.has(path):
			hashes[path] = FileAccess.get_sha256(path)
		keys.append(path+"="+hashes[path])
	return "\n".join(keys).sha256_text()

func _dependencies() -> Array:
	var paths := ["res://test/qa_workshop_matrix.gd","res://autoloads/DroneCatalog.gd",
		"res://project.godot","res://workshop/scenes/workshop_environment.tscn"]
	for script in ["airframe_surface","collection_fittings","drone_build_manager","drone_customization",
			"drone_led_controller","drone_livery_manager","drone_material_manager","drone_part_classifier",
			"drone_parts_manager","drone_sticker_manager","workshop_environment","workshop_part_meshes","freestyle_display","workshop_camera",
			"workshop_sticker_library","workshop_text_renderer","workshop_texture_library","workshop_thumbnail_renderer"]:
		paths.append("res://workshop/scripts/"+script+".gd")
	for dir in ["res://workshop/shaders","res://workshop/resources"]:
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in ["gd","gdshader","gdshaderinc","tres","tscn"]:
				# Preset data is represented by the normalized build key per row.
				if file in ["drone_preset_definition.gd","studio_art.gdshaderinc"] or file.begins_with("galaxy_") or (file.begins_with("freestyle_") and file != "freestyle_stock.gdshader"):
					continue
				paths.append(dir.path_join(file))
	paths.sort()
	return paths

func _run() -> void:
	if base.is_empty() or DisplayServer.get_name()=="headless":
		get_tree().quit(2)
		return
	if Global.startup:
		Global.initialize()
	var args := OS.get_cmdline_user_args()
	var models := []
	var presets := []
	for arg in args:
		if arg.is_valid_int() and arg.to_int() in range(DroneCatalog.count()):
			models.append(arg.to_int())
		elif arg in Designs.PRESET_ORDER:
			presets.append(arg)
		else:
			push_error("Unknown filter "+arg)
			get_tree().quit(2)
			return
	folder = base.path_join(RenderingServer.get_current_rendering_method())
	DirAccess.make_dir_recursive_absolute(folder)
	var ledger := folder.path_join("results.json")
	if FileAccess.file_exists(ledger):
		var old = JSON.parse_string(FileAccess.get_file_as_string(ledger))
		if old is Dictionary:
			entries=old
	var rev: String = REV+"|"+str(Engine.get_version_info().string)+"|"+RenderingServer.get_video_adapter_name()+"|"+_fingerprint(_dependencies())
	var audit := FileAccess.get_file_as_string("res://test/qa_workshop_art.gd").get_slice("func _audit(",1).get_slice("const Preview",0)
	rev+=audit.sha256_text()
	var studio := _fingerprint(["res://workshop/shaders/studio_art.gdshaderinc","res://workshop/shaders/freestyle_medusa.gdshaderinc"])
	rig=Rig.new()
	add_child(rig)
	rig._ensure_rig()
	rig._viewport.size=SIZE
	rig._viewport.msaa_3d=Viewport.MSAA_2X
	rig._studio_env.apply_quality_level(2)
	var selected := 0
	for idx in DroneCatalog.count():
		if not models.is_empty() and idx not in models:
			continue
		var preset := DroneCatalog.preset(idx)
		var source := str(preset.get("model",""))
		var model_key := rev+_fingerprint([source,source+".import"])+JSON.stringify(preset)
		var loaded := false
		for pid in Designs.PRESET_ORDER:
			if not presets.is_empty() and pid not in presets:
				continue
			selected+=1
			var cfg := Designs.build_configuration(pid,idx)
			var key := "%02d_%s"%[idx,pid]
			var art := studio if pid in ["galaxy","abyss","violet_storm","crystal"] else ""
			var version := (model_key+art+Builds.get_thumbnail_cache_key(idx,cfg)).sha256_text()
			var path := folder.path_join(key+".png")
			var slots := folder.path_join(key+".tsv")
			var row: Dictionary=entries.get(key,{})
			if (row.get("version")==version and row.get("result")=="PASS" and not seen.has(row.get("sha256"))
					and FileAccess.file_exists(path) and FileAccess.get_sha256(path)==row.get("sha256")
					and FileAccess.file_exists(slots) and FileAccess.get_sha256(slots)==row.get("slots_sha256")):
				reused+=1
				seen[row.sha256]=key
				continue
			if not loaded:
				loaded=rig._ensure_model_loaded(idx)
			var previous:=failures
			if not loaded or not Stats.validate_build(idx,cfg.get_parts()).ok:
				failures+=1
			elif (pid=="factory" and not cfg.is_factory()) or (pid!="factory" and cfg.finish_id!=pid):
				failures+=1
			else:
				report=FileAccess.open(slots,FileAccess.WRITE)
				if report==null:
					get_tree().quit(2)
					return
				var model:=rig._current_model
				Custom.apply_configuration_to_model(model,idx,cfg,2,false,"",true)
				_audit(model,idx,pid)
				if report.get_position()==0:
					failures+=1
				report.close()
				rig._model_bounds=MenuUI.preview_world_bounds(model)
				rig._studio_env.fit_floor_to_bounds(rig._model_bounds)
				rig._studio_env.set_design(cfg,model)
				rig._frame_camera_isometric()
				rig._viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				var shot:=rig._viewport.get_texture().get_image()
				if shot.get_size()!=SIZE or shot.save_png(path)!=OK:
					failures+=1
			var digest:=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
			if digest.is_empty() or seen.has(digest):
				print("MISSING OR DUPLICATE ",key," ",seen.get(digest,""))
				failures+=1
			seen[digest]=key
			var result := "PASS" if failures==previous else "FAIL"
			entries[key]={"model":str(preset.get("id",idx)),"preset":pid,"result":result,
				"version":version,"screenshot":key+".png","sha256":digest,
				"slots_sha256":FileAccess.get_sha256(slots) if FileAccess.file_exists(slots) else ""}
			var out:=FileAccess.open(ledger,FileAccess.WRITE)
			out.store_string(JSON.stringify(entries,"\t"))
			out.close()
			print("ROW ",key," ",result," ",digest.left(10))
			captured+=1
		print("FLEET ",idx," captured=",captured," reused=",reused," failures=",failures)
	if selected==0 or (args.is_empty() and selected!=272):
		failures+=1
	print("MATRIX ",REV," selected=",selected," captured=",captured," reused=",reused," failures=",failures)
	get_tree().quit(int(failures!=0))
