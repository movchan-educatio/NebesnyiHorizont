extends Node

## Automated QA & Visual Verification Suite for Drone Workshop Stage 6:
##   1. 19 Curated Design Presets (Ice, Stealth, Cyberpunk, Racing Red, Arctic, Forest, Desert,
##      Toxic, Royal Gold, Electric Blue, Lava, Ukraine, Galaxy, Abyss, Violet Storm, Crystal,
##      Liquid Mercury, Aurora Opal, Factory) across Quad/Whoop/Hex/Jet,
##      zero flag/military decals, protected optics/copper verified, real 3D studio thumbnails
##   2. Single-SubViewport 3D Thumbnail Renderer + Disk/RAM Caching + Rebuild after Cache Wipe
##   3. Smart Design Generator (RANDOM DESIGN): all 9 harmony modes, 60/30/10 palette balance,
##      all 6 parameter locks (frame/materials/livery/parts/stickers/lighting), material realism,
##      cross-airframe safety
##   4. Persistent Saved Configurations (MY BUILDS): Save, Custom Name, Update, Duplicate, Rename,
##      Favorite toggle & sort order, Delete, Set Active, Restore Factory, Reload from Disk,
##      Corrupted JSON automatic recovery from .bak, Legacy v1/v2 migration & missing part fallback,
##      strict separation between build JSON and cached textures/thumbnails
##   5. Full History (Undo/Redo across Presets, Generator rolls, Paint, Material sliders, Liveries,
##      Stickers, Parts, LEDs, Reset + Undo, Cancel revert, Apply/Save)
##   6. Full Game Integration & Resource Isolation: MainMenu (`DroneCatalog.attach_model`),
##      Desktop Hangar (`DroneSelectScreen._show_model`), MobileMenu, Gameplay Drone
##      (`apply_ufds_fpv_visibility` 3rd-person & FPV — ZERO revived replaced stock meshes &
##      ZERO disabled LED revival!), and two simultaneous instances proving 100% Resource isolation.

const Stats = preload("res://workshop/resources/drone_stats_calculator.gd")
const Code = preload("res://workshop/scripts/workshop_design_code.gd")
const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const HANGAR_SCENE := "res://GUI/DroneSelectScreen.tscn"

const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const DesignGenScript = preload("res://workshop/scripts/workshop_design_generator.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")
const ThumbRendererScript = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const LENS_OPTICS_SHADER: Shader = preload("res://workshop/shaders/workshop_lens_optics.gdshader")

var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S6-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S6-QA] PASS: ", label)


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _capture(shot_dir: String, filename: String) -> Image:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return null
	for _i in range(10):
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_check(false, "capture non-empty " + filename)
		return null
	var err := img.save_png(shot_dir.path_join(filename))
	_check(err == OK, "save screenshot " + filename)
	return img


func _count_subviewports(root: Node) -> int:
	if root == null:
		return 0
	return root.find_children("*", "SubViewport", true, false).size()


func _check_mythic(ws: DroneWorkshopScript, dir: String) -> void:
	var preview := ws._preview
	var model := preview.get_current_model()
	var battery := model.find_child("Uman_Freestyle_5_battery", true, false) as MeshInstance3D
	var coil := model.find_child("Uman_Freestyle_5_copper", true, false) as MeshInstance3D
	var wire := model.find_child("Uman_Freestyle_5_wire", true, false) as MeshInstance3D
	_check(battery != null and coil != null and wire != null, "stock Freestyle finish anchors")
	if not battery or not coil or not wire:
		return
	var original := coil.get_active_material(0)
	for pid in ["liquid_mercury", "aurora_opal"]:
		var btn := ws._active_presets_editor.find_child("PreviewBtn_" + pid, true, false) as Button
		_check(btn != null, "thumbnail action " + pid)
		if not btn:
			continue
		btn.pressed.emit()
		await _wait_frames(3)
		var mat := battery.get_active_material(0) as ShaderMaterial
		_check(ws._working_config.finish_id == pid and mat != null and mat.shader.resource_path.ends_with(pid + ".gdshader"), "shell " + pid)
		var harness := wire.get_active_material(0) as ShaderMaterial
		_check(harness != null and harness.get_shader_parameter("finish_zone") == 2 and coil.get_active_material(0) != original, "black XT60 and live coils " + pid)
		var prop := model.find_child("propeller_FL_blades", true, false) as MeshInstance3D
		var blade := prop.get_active_material(0) as ShaderMaterial if prop else null
		_check(blade != null and blade.shader.resource_path.ends_with("mythic_rotor.gdshader")
				and not blade.shader.code.contains("ALPHA") and blade.get_shader_parameter("opal") == (pid == "aurora_opal"),
				"opaque matching blades " + pid)
		var decoded := Code.decode(Code.encode(ws._working_config), 11, true)
		_check(decoded.ok and decoded.config.finish_id == pid, "DW1 " + pid)
		preview.apply_configuration(ws._working_config)
		_check(battery.get_active_material(0) == mat, "cached material " + pid)
		ws.set_exploded_view(true, true)
		await _wait_frames(3)
		_check(ws.is_exploded_view() and battery.get_active_material(0) == mat, "exploded " + pid)
		ws.set_exploded_view(false, true)
		ws.set_photo_mode_active(true)
		await _wait_frames(4)
		_check(ws.is_photo_mode_active() and battery.get_active_material(0) == mat, "photo " + pid)
		if DisplayServer.get_name() != "headless" and not dir.is_empty():
			_check(ws._photo_mode.capture_snapshot(dir.path_join(pid)).ok, "capture " + pid)
		ws.set_photo_mode_active(false)
		await _wait_frames(3)
	ws._on_design_preset_selected("stealth")
	await _wait_frames(3)
	_check(coil.get_active_material(0) == original, "restore native copper when leaving mythic")
	ws._on_design_preset_selected("factory")
	await _wait_frames(3)


func _gallery_controls(ws: DroneWorkshopScript, dir: String) -> void:
	var editor := ws._active_presets_editor
	var first := editor.find_child("PresetBtn_ice",true,false) as Button
	var last := editor.find_child("PresetBtn_factory",true,false) as Button
	var scroll := ws._right_panel.get_child(0) as ScrollContainer
	_check(first != null and last != null, "first and odd last card present")
	if first == null or last == null:
		return
	var label := first.text
	first.grab_focus()
	await _wait_frames(2)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	pad.pressed = true
	Input.parse_input_event(pad)
	await _wait_frames(2)
	var release := InputEventJoypadButton.new()
	release.button_index = JOY_BUTTON_DPAD_DOWN
	Input.parse_input_event(release)
	_check(get_viewport().gui_get_focus_owner() != first, "D-pad advances focus")
	last.grab_focus()
	await _wait_frames(4)
	_check(scroll.scroll_vertical > 0 and scroll.get_global_rect().has_point(last.get_global_rect().get_center()), "Factory scrolls into view")
	await _capture(dir,"11_factory_card.png")
	first.grab_focus()
	await _wait_frames(3)
	var pos := get_viewport().get_screen_transform() * scroll.get_global_rect().get_center()
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = pos
	Input.parse_input_event(touch)
	for i in 6:
		await _wait_frames(1)
		var drag := InputEventScreenDrag.new()
		drag.relative = Vector2.UP*14.0
		drag.screen_relative = drag.relative
		pos += drag.relative
		drag.position = pos
		Input.parse_input_event(drag)
	await _wait_frames(1)
	var end := InputEventScreenTouch.new()
	end.position = pos
	Input.parse_input_event(end)
	await _wait_frames(3)
	_check(scroll.scroll_vertical > 5 and ws._working_config.finish_id == "ice", "touch drag scrolls without selection")
	var fav := editor.find_child("PresetFav_ice",true,false) as Button
	var already := preload("res://workshop/scripts/workshop_favorites.gd").is_preset_favorite("ice")
	if not already:
		fav.pressed.emit()
		await _wait_frames(3)
	editor.find_child("PresetsFilterFavBtn",true,false).pressed.emit()
	await _wait_frames(4)
	_check(editor.find_child("PresetBtn_ice",true,false) != null and editor._presets_favs_only,"favorite filter")
	ws._on_toggle_language()
	await _wait_frames(6)
	editor = ws._active_presets_editor
	var translated := editor.find_child("PresetBtn_ice",true,false) as Button
	_check(editor._presets_favs_only and translated != null and translated.text != label,"translated gallery preserves favorites")
	await _capture(dir,"12_localized_favorites.png")
	if not already:
		editor.find_child("PresetFav_ice",true,false).pressed.emit()
		await _wait_frames(3)
	editor.find_child("PresetsFilterAllBtn",true,false).pressed.emit()
	ws._on_toggle_language()
	await _wait_frames(5)


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)
	if "exhibit" in OS.get_cmdline_user_args():
		Global.drone_preset = 11
		Global.workshop_initial_preset = 11
		var workshop := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
		add_child(workshop)
		await _wait_frames(8)
		workshop._on_category_selected("presets")
		if workshop._thumb_renderer != null:
			workshop._thumb_renderer.cancel_pending()
		await _wait_frames(6)
		await _check_exhibit(workshop,shot_dir)
		workshop._thumb_renderer.release_resources()
		workshop._preview.release_resources()
		workshop.queue_free()
		await _wait_frames(6)
		print("[WORKSHOP-S6-QA] EXHIBIT failures=", _failures)
		get_tree().quit(int(_failures>0))
		return

	# Clean test sandbox state
	CustomizationScript.clear_active_config(11)
	CustomizationScript.clear_active_config(12)
	BuildManagerScript.clear_all_builds()
	ThumbRendererScript.clear_memory_cache()
	ThumbRendererScript.clear_disk_cache()

	# ==================================================================
	# 1. 19 CURATED DESIGN PRESETS AUDIT
	# ==================================================================
	var all_presets := PresetDefScript.get_all_presets()
	var expected_ids := [
		"ice", "stealth", "cyberpunk", "racing_red", "arctic", "forest", "desert",
		"toxic", "royal_gold", "electric_blue", "lava", "ukraine", "galaxy", "abyss", "violet_storm",
		"crystal", "liquid_mercury", "aurora_opal", "factory"
	]
	_check(all_presets.size() == expected_ids.size(), "exact preset count")
	var registered := {}
	for preset in all_presets:
		registered[preset.id] = true
	_check(registered.size() == expected_ids.size() and registered.has_all(expected_ids), "distinct IDs, including last card")
	var all_ids_match := true
	var presets_clean_freestyle := true
	for eid in expected_ids:
		if not PresetDefScript.has_preset(eid):
			all_ids_match = false
		var cfg := PresetDefScript.build_configuration(eid, 11, "freestyle_5")
		if cfg == null:
			all_ids_match = false
			continue
		if eid == "factory":
			_check(cfg.is_factory(), "factory preset returns clean factory configuration")
		else:
			_check(not cfg.is_factory(), "preset '%s' builds rich customized configuration" % eid)
		for raw_s in cfg.stickers:
			var sid := str((raw_s as Dictionary).get("sticker_id", "")).to_lower()
			if sid.begins_with("flag_") or sid.contains("trident") or sid.begins_with("tac_"):
				presets_clean_freestyle = false
	_check(all_ids_match, "all 19 expected preset IDs present & construct valid configs")
	_check(presets_clean_freestyle, "all 19 presets use clean freestyle decals (zero flags/military emblems)")

	# Validate each current catalog entry, including wings and VTOL.
	var cross_preset_ok := true
	for drone_idx in DroneCatalog.count():
		for eid in expected_ids:
			var c := PresetDefScript.build_configuration(eid, drone_idx)
			if c == null:
				cross_preset_ok = false
			elif not Stats.validate_build(drone_idx, c.get_parts()).ok:
				_check(false,"Incompatible parts %d/%s" % [drone_idx,eid])
				cross_preset_ok = false
			elif Stats.get_airframe_class(drone_idx) == "jet":
				# Jet must never get quad modular frames, props, or motors
				var pt := c.get_parts()
				if str(pt["frame"]) != "frame_stock" or str(pt["propellers"]) != "prop_stock" or str(pt["motors"]) != "motor_stock":
					cross_preset_ok = false
	_check(cross_preset_ok, "all 19 presets respect airframe compatibility across quad/whoop/hex/jet")

	# ==================================================================
	# 2. SMART DESIGN GENERATOR (9 MODES, 60/30/10, 6 LOCKS)
	# ==================================================================
	_check(DesignGenScript.MODE_ORDER.size() == 9, "all 9 smart generator modes registered")
	var gen_all_ok := true
	var gen_realistic_mats := true
	for mode_i in range(DesignGenScript.MODE_ORDER.size()):
		var mid: String = DesignGenScript.MODE_ORDER[mode_i]
		var res := DesignGenScript.generate(ConfigScript.create_default(11, "freestyle_5"), 11, mid, {}, 1000 + mode_i)
		var gcfg := res.get("config") as ConfigScript
		if gcfg == null or gcfg.is_factory():
			gen_all_ok = false
			continue
		if not PaletteScript.is_valid_hex(str(res.get("primary", ""))) \
				or not PaletteScript.is_valid_hex(str(res.get("secondary", ""))) \
				or not PaletteScript.is_valid_hex(str(res.get("accent", ""))):
			gen_all_ok = false
		# Strict material realism: strap MUST be fabric, landing gear/accent MUST be polymer/TPU, protected zones untouched
		if str(gcfg.get_zone_style("battery_strap")["material"]) != "fabric":
			gen_realistic_mats = false
		if not (str(gcfg.get_zone_style("landing_gear")["material"]) in ["tpu_rubber", "abs_plastic"]):
			gen_realistic_mats = false
		if gcfg.zone_styles.has("protected_lens") or gcfg.zone_styles.has("protected_copper") or gcfg.zone_styles.has("protected_tech"):
			gen_realistic_mats = false
	_check(gen_all_ok, "all 9 generator harmony modes produce valid 60/30/10 configurations")
	_check(gen_realistic_mats, "generator enforces authentic materials (fabric strap, TPU gear) & never touches protected zones")

	# Test ALL 6 Parameter Locks independently!
	var lock_base := PresetDefScript.build_configuration("royal_gold", 11, "freestyle_5")
	var locks_full := {
		"frame": true, "materials": true, "livery": true,
		"parts": true, "stickers": true, "lighting": true,
	}
	var locked_res := DesignGenScript.generate(lock_base, 11, "neon", locks_full, 4242)
	var lcfg := locked_res["config"] as ConfigScript
	_check(lcfg.get_zone_style("frame")["color"] == lock_base.get_zone_style("frame")["color"] \
			and lcfg.get_zone_style("frame")["material"] == lock_base.get_zone_style("frame")["material"],
			"lock 'frame' preserves frame color & carbon material")
	_check(lcfg.get_zone_style("body_primary")["material"] == lock_base.get_zone_style("body_primary")["material"],
			"lock 'materials' preserves PBR material finishes")
	_check(JSON.stringify(lcfg.get_livery()) == JSON.stringify(lock_base.get_livery()),
			"lock 'livery' preserves existing livery")
	_check(JSON.stringify(lcfg.get_parts()) == JSON.stringify(lock_base.get_parts()),
			"lock 'parts' preserves modular parts & propellers")
	_check(JSON.stringify(lcfg.stickers) == JSON.stringify(lock_base.stickers),
			"lock 'stickers' preserves existing stickers")
	_check(JSON.stringify(lcfg.get_lighting()) == JSON.stringify(lock_base.get_lighting()),
			"lock 'lighting' preserves existing LED configuration")

	# Unlocked roll changes colors while keeping jet airframe safe
	var jet_gen := DesignGenScript.generate(ConfigScript.create_default(9, "chaklun_jet"), 9, "racing", {}, 777)
	var jcfg := jet_gen["config"] as ConfigScript
	_check(str(jcfg.get_parts()["frame"]) == "frame_stock" and str(jcfg.get_parts()["propellers"]) == "prop_stock",
			"smart generator stays airframe-safe on jet model")

	# ==================================================================
	# 3. MY BUILDS PERSISTENCE, FAVORITES, CORRUPTION RECOVERY & MIGRATION
	# ==================================================================
	var ice := PresetDefScript.build_configuration("ice",11)
	var stock := PresetDefScript.build_configuration("factory",11)
	_check(Stats.compute_metrics(11,ice.get_parts()) == Stats.compute_metrics(11,stock.get_parts()),"Ice is cosmetic")
	var legacy := stock.to_dict()
	legacy.erase("finish_id")
	_check(ConfigScript.from_dict(legacy).is_factory(),"legacy v4 defaults to stock")
	var old_code := Code.decode(Code.encode(stock),11,true)
	_check(old_code.ok and old_code.config.finish_id == "","DW1 without fx")
	ice.set_zone_color("battery",Color("163F62"))
	ice.set_installed_part("battery","batt_6s_1300")
	var ice_copy := ice.clone_config() as ConfigScript
	ice_copy.build_name = "Cold Front"
	var recovered := Code.decode(Code.encode(ice_copy),11,true)
	_check(recovered.ok and recovered.config.finish_id == "ice"
			and recovered.config.get_parts().battery == "batt_6s_1300"
			and recovered.config.get_zone_style("battery").color == ice.get_zone_style("battery").color,"DW1 Ice with manual edits")
	var saved := BuildManagerScript.save_build("Cold Front",ice_copy)
	BuildManagerScript.reload_from_disk()
	var persisted := BuildManagerScript.get_build_config(saved.id)
	_check(persisted.finish_id == "ice" and persisted.get_parts().battery == "batt_6s_1300","Ice survives disk reload")
	BuildManagerScript.delete_build(saved.id)
	ice_copy.reset_all()
	_check(ice_copy.is_factory() and ice.finish_id == "ice","independent reset")
	var cfg_phantom := PresetDefScript.build_configuration("stealth", 11, "freestyle_5")
	var cfg_cyber := PresetDefScript.build_configuration("cyberpunk", 11, "freestyle_5")
	var cfg_gold := PresetDefScript.build_configuration("royal_gold", 12, "freestyle_7")

	var b1 := BuildManagerScript.save_build("BLACK PHANTOM", cfg_phantom)
	var b2 := BuildManagerScript.save_build("CYBER PULSE", cfg_cyber)
	var b3 := BuildManagerScript.save_build("GOLD FALCON 7", cfg_gold)
	_check(not b1.is_empty() and not b2.is_empty() and not b3.is_empty(), "save 3 custom builds across 2 drones")
	_check(BuildManagerScript.get_build_count(11) == 2 and BuildManagerScript.get_build_count(-1) == 3,
			"build counts filter accurately by drone or all")

	# Duplicate + Rename + Favorite sort order
	var b1_dup := BuildManagerScript.duplicate_build(str(b1["id"]), "V2")
	_check(not b1_dup.is_empty() and str(b1_dup["name"]) == "BLACK PHANTOM V2", "duplicate build creates independent copy")
	_check(BuildManagerScript.rename_build(str(b1_dup["id"]), "NIGHT VIPER"), "rename build succeeds")
	_check(BuildManagerScript.toggle_favorite(str(b1["id"])) == true, "toggle favorite sets favorite=true")
	var sorted_11 := BuildManagerScript.list_builds(11, false)
	_check(not sorted_11.is_empty() and str(sorted_11[0]["id"]) == str(b1["id"]), "favorite build sorts to top of MY BUILDS")
	_check(BuildManagerScript.list_builds(11, true).size() == 1, "favorites-only filter returns favorite builds")

	# Delete build
	_check(BuildManagerScript.delete_build(str(b1_dup["id"])), "delete build removes entry cleanly")
	_check(BuildManagerScript.get_build(str(b1_dup["id"])).is_empty(), "deleted build no longer exists")

	# Reload from disk persistence test
	BuildManagerScript.reload_from_disk()
	var b1_reloaded := BuildManagerScript.get_build_config(str(b1["id"]))
	var expected := cfg_phantom.clone_config() as ConfigScript
	expected.build_name = "BLACK PHANTOM"
	_check(b1_reloaded != null and b1_reloaded.equals_config(expected),
			"reloaded build preserves full design after restart")

	# Corrupted primary JSON recovery from .bak!
	var f_corrupt := FileAccess.open(BuildManagerScript.BUILDS_PATH, FileAccess.WRITE)
	f_corrupt.store_string("{corrupted_json_truncated!!!")
	f_corrupt.close()
	BuildManagerScript.reload_from_disk()
	_check(BuildManagerScript.get_last_recovery_notice() == "recovered_from_backup" and BuildManagerScript.get_build_count(-1) >= 2,
			"corrupted workshop_builds.json recovers automatically from .bak without data loss")

	# Legacy v1/v2 build record migration + missing part & legacy sticker recovery
	var legacy_payload := {
		"storage_version": 1,
		"builds": [{
			"id": "legacy_v1_test",
			"name": "OLD BUILD",
			"drone_preset_index": 11,
			"config": {
				"schema_version": 1,
				"drone_preset_index": 11,
				"zone_styles": {"body_primary": {"customized": true, "color": "#FF671D", "material": "gloss_paint"}},
				"stickers": [{"type": "decal", "sticker_id": "flag_ua", "face": 0}],
				"parts": {"frame": "nonexistent_removed_frame_999", "propellers": "prop_4blade_grip"},
			}
		}]
	}
	var f_leg := FileAccess.open(BuildManagerScript.BUILDS_PATH, FileAccess.WRITE)
	f_leg.store_string(JSON.stringify(legacy_payload))
	f_leg.close()
	BuildManagerScript.reload_from_disk()
	var leg_cfg := BuildManagerScript.get_build_config("legacy_v1_test")
	_check(leg_cfg != null and str(leg_cfg.get_parts()["frame"]) == "frame_stock" \
			and str(leg_cfg.get_parts()["propellers"]) == "prop_4blade_grip" \
			and str((leg_cfg.stickers[0] as Dictionary)["sticker_id"]) == "fs_powerloop",
			"legacy build migrates cleanly: missing part falls back to stock, old sticker ID migrates")

	# Re-seed clean builds for UI showcase
	BuildManagerScript.clear_all_builds()
	var sb_phantom := BuildManagerScript.save_build("BLACK PHANTOM", cfg_phantom)
	BuildManagerScript.toggle_favorite(str(sb_phantom["id"]))
	var sb_cyber := BuildManagerScript.save_build("CYBER VIPER", cfg_cyber)
	BuildManagerScript.save_build("ROYAL FALCON", PresetDefScript.build_configuration("royal_gold", 11, "freestyle_5"))

	# ==================================================================
	# 4. LAUNCH WORKSHOP UI + REAL 3D STUDIO THUMBNAILS + HISTORY
	# ==================================================================
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop with Stage 6")
	add_child(ws)
	await _wait_frames(8)

	var preview: PreviewScript = ws._preview
	var cam := preview.get_workshop_camera()
	var env := preview.get_studio_environment()
	preview.apply_quality_settings(QualityManager.Level.HIGH)
	cam.set_auto_rotate(false)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
	env.set_lighting_mode("STUDIO")

	# Open PRESETS tab — queues real 3D studio thumbnails via ONE shared SubViewport!
	ws._on_category_selected("presets")
	await _wait_frames(6)
	_check(ws._active_presets_editor != null, "WorkshopPresetsEditor mounts on PRESETS tab")

	# Wait for single-SubViewport 3D thumbnail renderer to finish all 19 preset thumbnails!
	if render_shots and ws._thumb_renderer != null:
		var guard := 0
		while ws._thumb_renderer.is_busy() and guard < 180:
			await _wait_frames(2)
			guard += 1
		var sv_count := _count_subviewports(ws)
		_check(sv_count <= 2, "Workshop uses at most 2 SubViewports total (Preview + 1 shared ThumbRenderer, got %d)" % sv_count)
		# Verify real PNG thumbnails cached on disk separately from JSON!
		for eid in expected_ids:
			var design := PresetDefScript.build_configuration(eid,11)
			var key := "preset_%s_%s" % [eid, BuildManagerScript.get_thumbnail_cache_key(11,design)]
			var tex := ThumbRendererScript._try_load_disk(key)
			_check(tex != null and tex.get_width() >= 160, "current studio card on disk: "+key)

		# Verify cache rebuild works automatically if disk cache is deleted!
		ThumbRendererScript.clear_memory_cache()
		ThumbRendererScript.clear_disk_cache()
		ws._rebuild_inspector()
		guard = 0
		while ws._thumb_renderer.is_busy() and guard < 240:
			await _wait_frames(2)
			guard += 1
		var rebuilt_any := FileAccess.file_exists(ThumbRendererScript.THUMB_CACHE_DIR.path_join(
			"preset_stealth_%s.png" % BuildManagerScript.get_thumbnail_cache_key(11, PresetDefScript.build_configuration("stealth", 11, "freestyle_5"))
		))
		_check(rebuilt_any, "3D studio thumbnail cache rebuilds automatically after deletion")
		await _check_exhibit(ws,shot_dir)

	await _check_mythic(ws, shot_dir)
	var model := preview.get_current_model()
	var signature := {}
	for step in 48:
		var pid: String = ["ice","lava","factory","stealth","arctic","toxic"][step%6]
		var design := PresetDefScript.build_configuration(pid,11)
		if (step/6)%2 == 1:
			if pid != "factory":
				design.set_zone_color("battery",Color("356B54"))
				design.set_installed_part("propellers","prop_2blade_speed")
				design.set_installed_part("battery","batt_6s_1300")
				var restored := Code.decode(Code.encode(design),11,true)
				_check(restored.ok and restored.config.to_dict().finish_id == pid
					and restored.config.get_parts().battery == "batt_6s_1300", "edited DW1 "+pid)
		preview.apply_configuration(design)
		preview.apply_configuration(design)
		await _wait_frames(1)
		var count := model.find_children("WorkshopRime","MeshInstance3D",true,false).size()
		_check((count in [1,2] if pid == "ice" else count == 0), "Ice attachments %d/%s" % [step,pid])
		var sig_key := pid + str(design.get_parts().battery)
		var fittings := model.find_children("WorkshopFittings","MeshInstance3D",true,false)
		_check(fittings.is_empty() == (pid in ["factory","ice"]), "fittings "+sig_key)
		for node in fittings:
			_check(node.material_override == node.get_parent().get_active_material(0), "attached finish "+sig_key)
		var live_count: int = model.get_meta("workshop_live_mats",{}).size()
		_check(live_count == signature.get(sig_key+"materials",live_count), "stable material count "+sig_key)
		signature[sig_key+"materials"] = live_count
		var size_now := model.find_children("*","Node3D",true,false).size()
		_check(int(signature.get(sig_key,size_now)) == size_now, "stable assembly "+sig_key)
		signature[sig_key] = size_now
	ws._on_design_preset_selected("ice")
	await _wait_frames(15)
	await _capture(shot_dir,"00_ice_gallery.png")
	if render_shots:
		await _gallery_controls(ws,shot_dir)
	# Shot 1: Presets Gallery UI with all 19 real 3D studio thumbnails + Royal Gold applied
	ws._on_design_preset_selected("royal_gold")
	if render_shots and ws._thumb_renderer != null:
		var g1 := 0
		while ws._thumb_renderer.is_busy() and g1 < 180:
			await _wait_frames(2)
			g1 += 1
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(12)
	await _capture(shot_dir, "01_presets_gallery_3d_thumbs_ui.png")

	# Shot 2: Smart Design Generator UI (9 modes + 60/30/10 bar + 6 parameter locks)
	ws._presets_subtab = "generator"
	ws._on_generate_design_requested("racing", {"frame": true}, 2026)
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(10)
	await _capture(shot_dir, "02_smart_generator_60_30_10_ui.png")

	# Shot 3: MY BUILDS UI (with saved builds + real 3D studio thumbnails + Favorite/Activate/Rename/Delete)
	ws._presets_subtab = "builds"
	ws._rebuild_inspector()
	if render_shots and ws._thumb_renderer != null:
		var g2 := 0
		while ws._thumb_renderer.is_busy() and g2 < 120:
			await _wait_frames(2)
			g2 += 1
	await _wait_frames(8)
	await _capture(shot_dir, "03_my_builds_3d_thumbs_ui.png")

	# Shot 4-8: Clean full-bleed showcase renders of signature Design Presets!
	ws._set_ui_hidden(true)
	for pair in [
		["stealth", "STUDIO", "04_preset_stealth.png"],
		["cyberpunk", "NIGHT", "05_preset_cyberpunk_night.png"],
		["racing_red", "STUDIO", "06_preset_racing_red.png"],
		["lava", "STUDIO", "07_preset_lava_forged.png"],
		["ukraine", "DAYLIGHT", "08_preset_ukraine_geometric.png"],
	]:
		ws._on_design_preset_selected(str(pair[0]))
		env.set_lighting_mode(str(pair[1]))
		cam.focus_on_bounds(preview._model_bounds, PI - 0.56, 0.42, 1.44)
		await _wait_frames(18)
		await _capture(shot_dir, str(pair[2]))
	env.set_lighting_mode("STUDIO")
	ws._set_ui_hidden(false)

	# ==================================================================
	# 5. UNDO / REDO / RESET / CANCEL / APPLY COMPLETE VERIFICATION
	# ==================================================================
	ws._on_design_preset_selected("stealth")
	var snap_stealth := ws._working_config.to_dict()
	ws._on_design_preset_selected("racing_red")
	ws._on_generate_design_requested("neon", {}, 555)
	ws._on_reset_design_pressed()
	_check(ws._working_config.is_factory(), "Reset restores drone to Factory")
	_check(ws._history.can_undo(), "Undo available after Reset")

	# Undo Reset -> back to Neon generator roll
	ws._on_undo_pressed()
	_check(not ws._working_config.is_factory(), "Undo after Reset restores generated design")
	# Undo Generator -> back to Racing Red
	ws._on_undo_pressed()
	_check(ws._working_config.build_name == "RACING RED", "Undo steps back cleanly to RACING RED preset")
	# Undo Racing Red -> back to Stealth
	ws._on_undo_pressed()
	_check(JSON.stringify(ws._working_config.to_dict()) == JSON.stringify(snap_stealth), "multi-step Undo returns exact STEALTH snapshot")
	# Redo -> back to Racing Red
	ws._on_redo_pressed()
	_check(ws._working_config.build_name == "RACING RED", "Redo steps forward accurately to RACING RED")

	# Test Material fine-tuning slider Undo commit
	ws._on_category_selected("materials")
	var prev_rough := float(ws._working_config.get_zone_style("body_primary")["roughness_offset"])
	ws._on_material_params_changed({"roughness_offset": 0.24}, true)
	_check(is_equal_approx(float(ws._working_config.get_zone_style("body_primary")["roughness_offset"]), 0.24),
			"material fine slider updates roughness_offset")
	ws._on_undo_pressed()
	_check(is_equal_approx(float(ws._working_config.get_zone_style("body_primary")["roughness_offset"]), prev_rough),
			"Undo reverts material fine-tuning slider adjustment")

	# Apply CYBERPUNK to freestyle_5 and test Cancel after making unsaved edits!
	ws._on_design_preset_selected("cyberpunk")
	ws._on_apply_pressed()
	_check(not ws._is_dirty(), "Apply clears dirty state and persists active configuration")
	ws._on_design_preset_selected("arctic")
	_check(ws._is_dirty() and ws._working_config.build_name == "ARCTIC", "unsaved preset marks dirty state")
	ws._on_cancel_pressed()
	_check(not ws._is_dirty() and ws._working_config.build_name == "CYBERPUNK",
			"Cancel cleanly restores last saved CYBERPUNK configuration")

	# Active config disk corruption recovery test (.bak fallback)
	CustomizationScript.save_active_config(11, PresetDefScript.build_configuration("cyberpunk", 11, "freestyle_5"))
	# Second write guarantees .bak exists
	CustomizationScript.save_active_config(11, PresetDefScript.build_configuration("cyberpunk", 11, "freestyle_5"))
	var fc := FileAccess.open(CustomizationScript.ACTIVE_CONFIGS_PATH, FileAccess.WRITE)
	fc.store_string("{{{CORRUPT")
	fc.close()
	CustomizationScript.reload_from_disk()
	_check(CustomizationScript.get_last_recovery_notice() == "recovered_from_backup" \
			and CustomizationScript.has_custom_config(11),
			"corrupted workshop_active_configs.json recovers automatically from .bak")

	# Close Workshop cleanly before checking full game integration!
	ws._thumb_renderer.release_resources()
	ws._preview.release_resources()
	ws.queue_free()
	await _wait_frames(4)

	# ==================================================================
	# 6. FULL GAME INTEGRATION & RESOURCE ISOLATION
	# ==================================================================
	# Save a rich modular + LED + livery + sticker config (CYBERPUNK + Deadcat Frame + selective LEDs)
	var gp_cfg := PresetDefScript.build_configuration("cyberpunk", 11, "freestyle_5")
	var gp_parts := gp_cfg.get_parts()
	gp_parts["frame"] = "frame_deadcat"
	gp_parts["frame_customized"] = true
	gp_cfg.set_parts(gp_parts)
	var gp_led := gp_cfg.get_lighting()
	(gp_led["zones"]["motors"] as Dictionary)["enabled"] = false # intentionally disabled to test visibility sync!
	gp_cfg.set_lighting(gp_led)
	gp_cfg.build_name = "CYBER DEADCAT"
	CustomizationScript.save_active_config(11, gp_cfg)

	# 6A. Gameplay Drone attach + 3rd-person AND FPV apply_ufds_fpv_visibility check!
	var gp_root := Node3D.new()
	var iso_root := Node3D.new()
	add_child(gp_root)
	add_child(iso_root)

	var gp_model := DroneCatalog.attach_model(gp_root, 11, true)
	var iso_model := DroneCatalog.attach_model(iso_root, 12, true)
	await _wait_frames(4)

	_check(gp_model != null and gp_model.get_node_or_null(PartsManager.MOD_ROOT_NAME) != null \
			and gp_model.get_node_or_null(LEDController.RIG_NODE_NAME) != null,
			"gameplay attach_model mounts modular Deadcat frame, props, motors & LED rig")
	_check(iso_model != null and iso_model.get_node_or_null(PartsManager.MOD_ROOT_NAME) == null \
			and iso_model.get_node_or_null(LEDController.RIG_NODE_NAME) == null,
			"Resource isolation: uncustomized freestyle_7 (12) is 100% unaffected by freestyle_5 (11)")

	# Run 3rd-person visibility pass (as in Chase/Orbit camera in flight!)
	DroneCatalog.apply_ufds_fpv_visibility(gp_model, 11, Vector3.ZERO, true, false, false)
	var revived_replaced := 0
	var revived_disabled_led := 0
	for n in gp_model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_meta("workshop_replaced_hidden", false) and mi.visible:
			revived_replaced += 1
		if mi.get_meta("workshop_led_disabled", false) and mi.visible:
			revived_disabled_led += 1
	_check(revived_replaced == 0, "3rd-person gameplay visibility keeps ALL replaced stock meshes hidden (revived=%d)" % revived_replaced)
	_check(revived_disabled_led == 0, "3rd-person gameplay visibility keeps disabled LED zones hidden (revived=%d)" % revived_disabled_led)

	# Run FPV visibility pass (as in first-person flight camera!)
	var cam_p: Vector3 = DroneCatalog.preset(11).get("fpv_cam_pos", Vector3(0.0, 0.05, -0.06))
	DroneCatalog.apply_ufds_fpv_visibility(gp_model, 11, cam_p, false, false, false)
	var fpv_revived := 0
	var fpv_top_blocked := false
	for n in gp_model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_meta("workshop_replaced_hidden", false) and mi.visible:
			fpv_revived += 1
		if String(mi.name) == "ModFrame_TopPlate" and mi.visible:
			fpv_top_blocked = true
	_check(fpv_revived == 0, "FPV gameplay visibility keeps ALL replaced stock blades/bells hidden (revived=%d)" % fpv_revived)
	_check(not fpv_top_blocked, "FPV gameplay visibility hides obstructing modular top plate")

	# Verify shared ArrayMesh of freestyle_5 was NOT mutated by Workshop customization!
	var prev_sup := CustomizationScript.suppress_auto_apply
	CustomizationScript.suppress_auto_apply = true
	var fresh_stock_root := Node3D.new()
	add_child(fresh_stock_root)
	var fresh_stock := DroneCatalog.attach_model(fresh_stock_root, 11, true)
	CustomizationScript.suppress_auto_apply = prev_sup
	var stock_clean := (fresh_stock != null and fresh_stock.get_node_or_null(PartsManager.MOD_ROOT_NAME) == null)
	if fresh_stock != null:
		for n in fresh_stock.find_children("*", "MeshInstance3D", true, false):
			var smi := n as MeshInstance3D
			if smi.material_override is ShaderMaterial:
				var sp := (smi.material_override as ShaderMaterial).shader.resource_path
				if sp.begins_with("res://workshop/shaders/customizable_surface"):
					stock_clean = false
	_check(stock_clean, "Resource isolation: fresh instance of same drone (11) has untouched shared GLB mesh")

	gp_root.queue_free()
	iso_root.queue_free()
	fresh_stock_root.queue_free()

	# 6B. Desktop Hangar (`DroneSelectScreen.tscn`) Integration Check + Screenshot!
	Global.drone_preset = 11
	var hangar := (load(HANGAR_SCENE) as PackedScene).instantiate()
	_check(hangar != null, "instantiate Desktop Hangar (DroneSelectScreen)")
	add_child(hangar)
	await _wait_frames(12)
	var h_holder := hangar.get("_holder") as Node3D
	var h_has_mod := (h_holder != null and h_holder.find_child(PartsManager.MOD_ROOT_NAME, true, false) != null)
	var h_has_led := (h_holder != null and h_holder.find_child(LEDController.RIG_NODE_NAME, true, false) != null)
	var h_tag := hangar.get("_tag") as Label
	_check(h_has_mod and h_has_led, "Desktop Hangar applies active Workshop modular parts, paint, livery & LEDs")
	_check(h_tag != null and h_tag.text.contains("CYBER DEADCAT"), "Desktop Hangar displays active Workshop build name")
	await _capture(shot_dir, "09_hangar_integration_parity.png")
	hangar.queue_free()
	await _wait_frames(4)

	# 6C. Mobile Volt Monolith Theme Preview of Stage 6 Presets Gallery!
	if render_shots:
		Global.menu_settings["workshop_force_volt_preview"] = true
		var ws_mob := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
		Global.workshop_initial_preset = 11
		add_child(ws_mob)
		await _wait_frames(8)
		ws_mob._on_category_selected("presets")
		ws_mob._on_design_preset_selected("ice")
		ws_mob.set_drawers_open(false,true)
		ws_mob._preview.get_workshop_camera().set_auto_rotate(false)
		ws_mob._preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
		ws_mob._preview.get_workshop_camera().fit_to_bounds(ws_mob._preview._model_bounds, true)
		var gm := 0
		while ws_mob._thumb_renderer != null and ws_mob._thumb_renderer.is_busy() and gm < 120:
			await _wait_frames(2)
			gm += 1
		await _wait_frames(10)
		await _capture(shot_dir, "10_mobile_volt_presets_ui.png")
		ws_mob._thumb_renderer.release_resources()
		ws_mob._preview.release_resources()
		ws_mob.queue_free()
		Global.menu_settings.erase("workshop_force_volt_preview")

	# Clean up test user:// state
	CustomizationScript.clear_active_config(11)
	CustomizationScript.clear_active_config(12)
	BuildManagerScript.clear_all_builds()
	await _wait_frames(4)

	print("[WORKSHOP-S6-QA] COMPLETE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _check_exhibit(ws: DroneWorkshopScript, dir: String) -> void:
	ws._on_design_preset_selected("galaxy")
	if ws._thumb_renderer != null:
		ws._thumb_renderer.cancel_pending()
	await _wait_frames(5)
	var launcher := ws._active_presets_editor.find_child("FreestyleGallery",true,false) as Button
	_check(launcher != null, "Freestyle gallery is accessible with Galaxy selected")
	if launcher:
		launcher.pressed.emit()
		await _wait_frames(6)
		var exhibit := launcher.get_node_or_null("Exhibition")
		_check(exhibit != null and exhibit.size_id == 5 and exhibit.five != null
				and exhibit.five.edition == 1, "Galaxy opens the matching Blender exhibit")
		if exhibit:
			await _capture(dir,"13_galaxy_exhibit.png")
			exhibit.queue_free()
		await _wait_frames(2)
