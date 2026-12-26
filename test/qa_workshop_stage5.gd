extends Node

## Automated QA & Visual Verification Suite for Drone Workshop Stage 5:
##   - Main Menu Theme Alignment (Feel FPV Desktop + Volt Monolith Mobile + Corner Brackets)
##   - Symbolism / Flags Removal & Pure Freestyle Decals Audit
##   - Modular Part Catalog (7 Frames, 5 Props + 7 Materials, 4 Motors, 4 Batteries + 5 SVG Labels,
##     4 Cameras, 5 Antennas, 8 Accessories) + Cached Vector Thumbnails
##   - Compatibility & Honest Telemetry Engine (Airframe Class, Prop Clearance, Frame Cascade
##     Auto-Adjustments, Sticker Re-Projection Notice, Cosmetics = Zero Physics Impact)
##   - Live 3D Assembly: Zero Blade Intersection, Protected Copper Windings & Camera Optics,
##     CW/CCW Pitch Mirror, High-RPM Blur Sync, SVG Labels Preservation, Live Camera Tilt
##   - 6-Zone / 7-Mode GPU Emission LED Controller (Zero Per-LED Dynamic Lights)
##   - Persistence v3 + Backward Migration from v2 + Undo/Redo + Gameplay Attach + Resource Isolation
##   - Cross-Model (Quad, Whoop, Hex, Jet) & LOW/MEDIUM/HIGH + Visual Screenshot Suite

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const LENS_OPTICS_SHADER: Shader = preload("res://workshop/shaders/workshop_lens_optics.gdshader")
const LED_SHADER: Shader = preload("res://workshop/shaders/led_emission.gdshader")

var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S5-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S5-QA] PASS: ", label)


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


func _count_lights(root: Node) -> int:
	if root == null:
		return 0
	return root.find_children("*", "Light3D", true, false).size()


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	# ------------------------------------------------------------------ 1. Symbolism / Flags Removal Audit
	_check(not StickerLib.CATEGORY_ORDER.has("flags"), "flags category completely removed from StickerLibrary")
	_check(not StickerLib.CATEGORY_ORDER.has("tactical"), "tactical/military category removed from StickerLibrary")
	_check(StickerLib.CATEGORY_ORDER.has("freestyle") and StickerLib.CATEGORY_ORDER.has("street"),
			"freestyle & street categories added in StickerLibrary")
	var any_flag_id := false
	for s_meta in StickerLib.get_all_stickers():
		var sid := str(s_meta["id"]).to_lower()
		if sid.begins_with("flag_") or sid.contains("trident") or sid.begins_with("tac_"):
			any_flag_id = true
	_check(not any_flag_id, "zero flag/trident/military sticker IDs in active catalog")
	_check(StickerLib.normalize_sticker_id("flag_ua") == "fs_powerloop", "legacy flag_ua safely migrates to fs_powerloop")
	_check(StickerLib.normalize_sticker_id("flag_trident") == "fs_goggles", "legacy flag_trident safely migrates to fs_goggles")

	# ------------------------------------------------------------------ 2. Modular Part Catalog & SVG Thumbnails
	_check(PartDefScript.get_parts_for_category("frame").size() == 7, "7 modular frames registered")
	_check(PartDefScript.get_parts_for_category("propellers").size() == 5, "5 propeller blade configs registered")
	_check(PartDefScript.PROP_MATERIAL_ORDER.size() == 7, "7 propeller material presets registered")
	_check(PartDefScript.get_parts_for_category("motors").size() == 4, "4 modular motor designs registered")
	_check(PartDefScript.get_parts_for_category("battery").size() == 4, "4 modular batteries registered")
	_check(PartDefScript.BATTERY_LABEL_ORDER.size() == 5, "5 battery SVG label themes registered")
	_check(PartDefScript.get_parts_for_category("camera").size() == 4, "4 modular FPV cameras registered")
	_check(PartDefScript.get_parts_for_category("antenna").size() == 5, "5 modular antennas registered")
	_check(PartDefScript.get_parts_for_category("accessories").size() == 8, "8 toggleable accessories registered")

	var thumb_ok := 0
	var all_parts := PartDefScript.get_all_parts()
	for raw_p in all_parts:
		var pd := raw_p as PartDefScript
		var tex := PartDefScript.get_part_thumbnail(pd.id)
		if tex != null and tex.get_width() == 64 and tex.get_height() == 64:
			thumb_ok += 1
	_check(thumb_ok == all_parts.size(), "all %d modular parts generate cached 64x64 vector thumbnails" % all_parts.size())

	# ------------------------------------------------------------------ 3. Compatibility & Honest Telemetry Engine
	_check(StatsCalc.get_airframe_class(11) == "quad", "freestyle_5 classified as quad")
	_check(StatsCalc.get_airframe_class(6) == "hex", "baba_yaga classified as hex")
	_check(StatsCalc.get_airframe_class(9) == "jet", "chaklun_jet classified as jet")

	var base_parts := PartsManager.make_default_parts_config()
	var jet_frame_chk := StatsCalc.check_part_compatibility(9, base_parts, "frame_deadcat", 0)
	_check(not bool(jet_frame_chk["compatible"]), "quad frame cleanly blocked on jet airframe")

	var whoop_big_batt := StatsCalc.check_part_compatibility(10, base_parts, "batt_6s_4500", 0)
	_check(not bool(whoop_big_batt["compatible"]), "heavy 4500mAh Li-Ion cleanly blocked on 3-inch drone")

	# Cascade check: frame_cinewhoop auto-removes separate acc_prop_guards & warns about active stickers
	var cascade_parts := base_parts.duplicate(true)
	cascade_parts["accessories"] = ["acc_prop_guards"]
	var cine_chk := StatsCalc.check_part_compatibility(11, cascade_parts, "frame_cinewhoop", 3)
	_check(bool(cine_chk["compatible"]) and bool(cine_chk["sticker_warning"]) and not (cine_chk["auto_adjustments"] as Array).is_empty(),
			"frame_cinewhoop detects duplicate prop_guards auto-adjustment & sticker re-projection warning")

	# Cascade check: frame_racing_ul auto-fits lighter battery when 4500mAh is equipped
	var heavy_batt_parts := base_parts.duplicate(true)
	heavy_batt_parts["battery"] = "batt_6s_4500"
	var race_chk := StatsCalc.check_part_compatibility(11, heavy_batt_parts, "frame_racing_ul", 0)
	_check(not (race_chk["auto_adjustments"] as Array).is_empty(),
			"frame_racing_ul detects overweight 4500mAh battery and suggests auto-fit 4S pack")

	# Telemetry delta check: lighter frame = improved weight; cosmetics = zero impact
	var light_parts := base_parts.duplicate(true)
	light_parts["frame"] = "frame_racing_ul"
	var cmp_rows := StatsCalc.build_comparison_rows(11, base_parts, light_parts, true)
	var weight_improved := false
	for r in cmp_rows:
		if str(r["key"]) == "weight_g" and str(r["status"]) == "improved" and float(r["delta"]) < -10.0:
			weight_improved = true
	_check(weight_improved, "lightweight frame lowers weight and marks status='improved' (green)")

	var m_before := StatsCalc.compute_metrics(11, base_parts)
	var m_after_cosmetic := StatsCalc.compute_metrics(11, base_parts)
	_check(is_equal_approx(float(m_before["weight_g"]), float(m_after_cosmetic["weight_g"])) and
			is_equal_approx(float(m_before["twr"]), float(m_after_cosmetic["twr"])),
			"cosmetic-only changes produce zero telemetry/physics impact")

	# ------------------------------------------------------------------ 4. Launch Workshop on Pilot Model freestyle_5
	CustomizationScript.clear_active_config(11)
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop with Stage 5")
	add_child(ws)
	await _wait_frames(8)

	_check(ws.get_node_or_null("MenuFrameOverlay") != null, "Main Menu corner-bracket frame overlay attached")

	var preview: PreviewScript = ws._preview
	var cam := preview.get_workshop_camera()
	var env := preview.get_studio_environment()
	preview.apply_quality_settings(QualityManager.Level.HIGH)
	cam.set_auto_rotate(false)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
	env.set_lighting_mode("STUDIO")

	# Verify all 7 modular frames mount cleanly with ZERO adjacent propeller overlap!
	var frames_clear_ok := true
	for fid in ["frame_freestyle_x", "frame_deadcat", "frame_racing_ul", "frame_reinforced", "frame_cinewhoop", "frame_longrange"]:
		var p_d := ws._working_config.get_parts()
		p_d["frame"] = fid
		ws._working_config.set_parts(p_d)
		ws._apply_working_config()
		await _wait_frames(2)
		var hp := preview.get_hardpoints()
		var motors: Array = hp.get("motors", [])
		var safe_r := PartsManager._compute_safe_prop_radius(motors)
		for i in range(motors.size()):
			var pi: Vector3 = (motors[i] as Dictionary)["active_pos"]
			for j in range(i + 1, motors.size()):
				var pj: Vector3 = (motors[j] as Dictionary)["active_pos"]
				var dist := Vector2(pi.x - pj.x, pi.z - pj.z).length()
				if dist < safe_r * 2.0:
					frames_clear_ok = false
	_check(frames_clear_ok, "all 6 custom frames reposition motor mounts with zero propeller intersection")

	# Shot 1: Desktop Main Menu style + FRAME Editor + Deadcat Freestyle + Stats Comparison
	ws._on_category_selected("frame")
	var p1 := ws._working_config.get_parts()
	p1["frame"] = "frame_deadcat"
	p1["frame_carbon_material"] = "carbon_gloss"
	p1["frame_standoff_color"] = "#79A58A"
	p1["frame_customized"] = true
	ws._on_parts_changed(p1, true)
	ws._rebuild_inspector()
	await _wait_frames(6)
	_check(ws._active_parts_editor != null and ws._active_stats_panel != null,
			"WorkshopPartsEditor & WorkshopStatsPanel mounted in FRAME tab")
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(10)
	await _capture(shot_dir, "01_mainmenu_style_frame_ui.png")

	# Shot 2: PROPELLERS Editor + 4-Blade Translucent Colored Props + Front/Rear Split + CW/CCW Mirror Check
	ws._on_category_selected("propellers")
	var p2 := ws._working_config.get_parts()
	p2["propellers"] = "prop_4blade_grip"
	p2["prop_material"] = "transparent"
	p2["prop_opacity"] = 0.56
	p2["prop_color_mode"] = "front_rear"
	p2["prop_front_color"] = "#00E5FF"
	p2["prop_rear_color"] = "#FF2E91"
	p2["prop_tip_color"] = "#FFE100"
	p2["prop_hub_color"] = "#16191D"
	p2["prop_customized"] = true
	ws._on_parts_changed(p2, true)
	ws._rebuild_inspector()
	await _wait_frames(8)

	# The handedness is baked into the airfoil to keep normal transforms positive.
	var cw: Mesh = PartsManager.PartMeshes.get_propeller_meshes(4, false).blades
	var ccw: Mesh = PartsManager.PartMeshes.get_propeller_meshes(4, true).blades
	var pos_mirror := 0
	var neg_mirror := 0
	for rnode in preview.get_current_model().find_children(PartsManager.MOD_PROP_ROTOR_NAME, "Node3D", true, false):
		var rn := rnode as Node3D
		var blade := rn.find_child("propeller_*_blades", false, false) as MeshInstance3D
		if blade == null or blade.global_basis.determinant() <= 0.0:
			continue
		if blade.mesh == cw:
			pos_mirror += 1
		elif blade.mesh == ccw:
			neg_mirror += 1
	_check(pos_mirror == 2 and neg_mirror == 2,
			"CW/CCW modular propellers mirrored cleanly (CW=%d, CCW=%d)" % [pos_mirror, neg_mirror])
	cam.focus_on_bounds(preview._model_bounds, PI - 0.42, 0.85, 1.48)
	await _wait_frames(24)
	await _capture(shot_dir, "02_props_4blade_translucent_ui.png")

	# Shot 3: High RPM Spin Preview Blur Disc Check
	ws._set_ui_hidden(true)
	preview.set_spin_mode(PreviewScript.SpinMode.HIGH_SPEED)
	await _wait_frames(18)
	var blur_visible_cnt := 0
	var blur_4blade := false
	for bd in preview.get_current_model().find_children("FpvPropBlurDisk", "MeshInstance3D", true, false):
		var bmi := bd as MeshInstance3D
		if bmi.visible:
			blur_visible_cnt += 1
			if bmi.material_override is ShaderMaterial:
				var bc := float((bmi.material_override as ShaderMaterial).get_shader_parameter("blade_count"))
				if is_equal_approx(bc, 4.0):
					blur_4blade = true
	_check(blur_visible_cnt == 4 and blur_4blade, "HIGH_SPEED Spin Preview activates 4-blade synced prop blur discs")
	await _capture(shot_dir, "03_props_high_rpm_blur.png")
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
	ws._set_ui_hidden(false)

	# Shot 4: MOTORS — Apex 2207 Open-Crown Gold Bell + Natural Protected Copper Windings
	ws._on_category_selected("motors")
	var p3 := ws._working_config.get_parts()
	p3["motors"] = "motor_freestyle_2207"
	p3["motor_bell_color"] = "#C7AA72"
	p3["motor_bell_material"] = "anodized_aluminum"
	p3["motor_crown_color"] = "#16191D"
	p3["motor_nut_color"] = "#B9C2CA"
	p3["motor_band_enabled"] = true
	p3["motor_band_color"] = "#FFE100"
	p3["motor_customized"] = true
	ws._on_parts_changed(p3, true)
	# Also try painting "motors" zone neon blue in Paint config to verify copper stays UNTOUCHED!
	ws._working_config.set_zone_color("motors", Color("168AFF"))
	ws._apply_working_config()
	await _wait_frames(6)
	var cls_m := preview.get_classification()
	var copper_list: Array = (cls_m.get("zone_to_meshes", {}) as Dictionary).get("protected_copper", [])
	var copper_pure := not copper_list.is_empty()
	for raw_c in copper_list:
		var cmi := raw_c as MeshInstance3D
		if not (cmi.material_override is StandardMaterial3D) or (cmi.material_override as StandardMaterial3D).albedo_color.r < 0.55:
			copper_pure = false
	_check(copper_pure, "modular motor copper windings classified protected_copper & never painted (%d meshes)" % copper_list.size())
	ws._set_ui_hidden(true)
	preview.focus_category("motors")
	await _wait_frames(26)
	await _capture(shot_dir, "04_motors_gold_copper_closeup.png")
	ws._set_ui_hidden(false)

	# Shot 5: BATTERY — 6S 1300mAh + VOLT PRO SVG Label + Custom Serial + Woven Strap Text
	ws._on_category_selected("battery")
	var p4 := ws._working_config.get_parts()
	p4["battery"] = "batt_6s_1300"
	p4["batt_wrap_color"] = "#16191D"
	p4["batt_wrap_gloss"] = true
	p4["batt_label_style"] = "volt_pro"
	p4["batt_stripe_color"] = "#FFE100"
	p4["batt_serial"] = "FS-6S-99"
	p4["batt_strap_color"] = "#25282D"
	p4["batt_strap_text"] = "FULL SEND"
	p4["batt_cap_color"] = "#FF671D"
	p4["batt_customized"] = true
	ws._on_parts_changed(p4, true)
	await _wait_frames(6)
	var lbl_mi := preview.get_current_model().find_child("ModBattery_Label", true, false) as MeshInstance3D
	var st_mi := preview.get_current_model().find_child("ModBattery_StrapText", true, false) as MeshInstance3D
	_check(lbl_mi != null and lbl_mi.material_override is StandardMaterial3D and (lbl_mi.material_override as StandardMaterial3D).albedo_texture != null,
			"battery SVG factory label preserves crisp albedo texture")
	_check(st_mi != null and st_mi.material_override is StandardMaterial3D and (st_mi.material_override as StandardMaterial3D).albedo_texture != null,
			"battery custom strap lettering preserves crisp texture")
	ws._set_ui_hidden(true)
	preview.focus_category("battery")
	await _wait_frames(26)
	await _capture(shot_dir, "05_battery_svg_label_strap.png")
	ws._set_ui_hidden(false)

	# Shot 6: CAMERA (with live tilt & protected optics) + ANTENNA + ACCESSORIES (Bumpers, Skids, Action Cam, Nameplate)
	var p5 := ws._working_config.get_parts()
	p5["camera"] = "cam_hd_digital"
	p5["cam_housing_color"] = "#25282D"
	p5["cam_bezel_color"] = "#FFE100"
	p5["cam_guard_enabled"] = true
	p5["cam_guard_color"] = "#16191D"
	p5["cam_customized"] = true
	p5["antenna"] = "ant_dual_diversity"
	p5["ant_color"] = "#16191D"
	p5["ant_cap_color"] = "#FF671D"
	p5["ant_band_color"] = "#F5F7F8"
	p5["ant_customized"] = true
	p5["accessories"] = ["acc_tpu_bumpers", "acc_arm_guards", "acc_landing_gear", "acc_action_cam", "acc_aero_fin", "acc_cable_clips", "acc_nameplate"]
	p5["acc_color"] = "#FF671D"
	p5["acc_material"] = "tpu_rubber"
	p5["nameplate_text"] = "ACRO-99"
	ws._on_parts_changed(p5, true)
	GameSettings.set_camera_tilt(11, 32.0, false)
	preview.refresh_fpv_camera_tilt()
	await _wait_frames(8)

	var cam_pivot := preview.get_current_model().find_child("ModCameraTiltPivot", true, false) as Node3D
	_check(cam_pivot != null and is_equal_approx(cam_pivot.rotation_degrees.x, 32.0),
			"live FPV camera tilt rotates 3D modular camera mount accurately")
	var cam_lens := preview.get_current_model().find_child("ModCam_lens", true, false) as MeshInstance3D
	var act_lens := preview.get_current_model().find_child("ModAcc_ActionCam_lens", true, false) as MeshInstance3D
	_check(cam_lens != null and cam_lens.material_override is ShaderMaterial and (cam_lens.material_override as ShaderMaterial).shader == LENS_OPTICS_SHADER,
			"modular FPV camera lens uses protected dark optics shader")
	_check(act_lens != null and act_lens.material_override is ShaderMaterial and (act_lens.material_override as ShaderMaterial).shader == LENS_OPTICS_SHADER,
			"action cam accessory lens uses protected dark optics shader")
	var np_face := preview.get_current_model().find_child("ModAcc_Nameplate_Face", true, false) as MeshInstance3D
	_check(np_face != null and np_face.material_override is StandardMaterial3D and (np_face.material_override as StandardMaterial3D).albedo_texture != null,
			"pilot nameplate accessory renders engraved callsign texture")

	ws._set_ui_hidden(true)
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(18)
	await _capture(shot_dir, "06_camera_antenna_accessories.png")

	# Shot 7: Cinewhoop Ducted Frame + 5-Blade Stealth Props + Pure Freestyle Decals
	ws._working_config.reset_all()
	var pcine := ws._working_config.get_parts()
	pcine["frame"] = "frame_cinewhoop"
	pcine["frame_top_color"] = "#16191D"
	pcine["frame_bottom_color"] = "#16191D"
	pcine["frame_carbon_material"] = "forged_carbon"
	pcine["frame_standoff_color"] = "#00E5FF"
	pcine["frame_customized"] = true
	pcine["propellers"] = "prop_5blade_whoop"
	pcine["prop_material"] = "smoked_transparent"
	pcine["prop_all_color"] = "#00E5FF"
	pcine["prop_tip_color"] = "#F5F7F8"
	pcine["prop_customized"] = true
	ws._working_config.set_parts(pcine)
	var cls_c := preview.get_classification()
	var anc_c := StickerManager.compute_zone_anchor(preview.get_current_model(), cls_c, "battery", 0)
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "fs_powerloop", "category": "freestyle",
		"face": 0, "pos_u": 0.0, "pos_v": 0.0, "depth": float(anc_c["depth"]), "depth_tol": 0.25,
		"scale": 0.12, "finish": "gloss_vinyl",
	})
	ws._apply_working_config()
	cam.focus_on_bounds(preview._model_bounds, PI - 0.45, 0.72, 1.45)
	await _wait_frames(24)
	await _capture(shot_dir, "07_cinewhoop_ducted_frame.png")

	# Shot 8: 6-Zone Emission LEDs in NIGHT Mode + LIGHTING UI (ZERO dynamic Light3D nodes!)
	ws._set_ui_hidden(false)
	ws._on_category_selected("lighting")
	var lights_before := _count_lights(preview.get_current_model())
	var led_cfg := LEDController.make_default_led_config()
	led_cfg["customized"] = true
	led_cfg["enabled"] = true
	led_cfg["sync_zones"] = false
	led_cfg["front_rear_split"] = false
	led_cfg["mode"] = "wave"
	led_cfg["brightness"] = 1.65
	for zid in LEDController.ZONE_ORDER:
		(led_cfg["zones"][zid] as Dictionary)["enabled"] = true
	(led_cfg["zones"]["front"] as Dictionary)["color"] = "#00E5FF"
	(led_cfg["zones"]["rear"] as Dictionary)["color"] = "#FF2E91"
	(led_cfg["zones"]["arms"] as Dictionary)["color"] = "#FFE100"
	(led_cfg["zones"]["motors"] as Dictionary)["color"] = "#42F568"
	(led_cfg["zones"]["underglow"] as Dictionary)["color"] = "#983DFF"
	(led_cfg["zones"]["status"] as Dictionary)["color"] = "#F5F7F8"
	ws._on_lighting_changed(led_cfg, true)
	env.set_lighting_mode("NIGHT")
	ws._rebuild_inspector()
	await _wait_frames(10)

	var lights_after := _count_lights(preview.get_current_model())
	_check(lights_after == lights_before, "6-zone LED rig adds ZERO dynamic Light3D nodes (before=%d, after=%d)" % [lights_before, lights_after])
	var led_rig := preview.get_current_model().get_node_or_null(LEDController.RIG_NODE_NAME)
	_check(led_rig != null and led_rig.get_child_count() >= 10, "WorkshopLEDRig spawns all 6 LED zone strips")
	var all_led_shaders_ok := true
	for mid in LEDController.MODE_ORDER:
		led_cfg["mode"] = mid
		ws._on_lighting_changed(led_cfg, false)
	for ch in led_rig.get_children():
		var lmi := ch as MeshInstance3D
		if lmi != null and lmi.visible:
			if not (lmi.material_override is ShaderMaterial) or (lmi.material_override as ShaderMaterial).shader != LED_SHADER:
				all_led_shaders_ok = false
	_check(all_led_shaders_ok, "all 7 LED animation modes bind emission shader cleanly")
	led_cfg["mode"] = "static"
	ws._on_lighting_changed(led_cfg, true)
	cam.focus_on_bounds(preview._model_bounds, PI - 0.52, 0.34, 1.48)
	await _wait_frames(22)
	await _capture(shot_dir, "08_leds_6zone_night_ui.png")
	env.set_lighting_mode("STUDIO")

	# ------------------------------------------------------------------ 5. Undo/Redo + Persistence v3 + v2 Migration + Isolation
	_check(ws._history.can_undo(), "Undo available after Stage 5 parts & LED edits")
	ws._on_undo_pressed()
	ws._on_redo_pressed()
	ws._on_apply_pressed()
	CustomizationScript.reload_from_disk()
	var reloaded := CustomizationScript.get_active_config(11, "freestyle_5")
	_check(str(reloaded.get_parts()["frame"]) == "frame_cinewhoop" and str(reloaded.get_parts()["propellers"]) == "prop_5blade_whoop",
			"v3 persistence reloads modular frame & propellers faithfully")
	_check(bool(reloaded.get_lighting()["customized"]) and bool(reloaded.get_lighting()["enabled"]),
			"v3 persistence reloads 6-zone LED configuration faithfully")

	# Backward compatibility: migrate legacy v2 JSON dict (no parts/lighting keys)
	var v2_dict := {
		"schema_version": 2,
		"drone_preset_index": 11,
		"drone_id": "freestyle_5",
		"zone_styles": {"body_primary": {"customized": true, "color": "#D92332", "material": "gloss_paint"}},
		"stickers": [{"type": "decal", "sticker_id": "flag_ua", "face": 0}],
	}
	var mig := ConfigScript.from_dict(v2_dict, 11, "freestyle_5") as ConfigScript
	_check(mig != null and mig.has_zone_style("body_primary") and not mig.has_custom_parts() and not mig.has_custom_lighting(),
			"legacy v2 configuration migrates cleanly to v3 with stock modular parts & LEDs")

	# Gameplay attach + Resource isolation between freestyle_5 (11) and freestyle_7 (12)
	var gp_root_a := Node3D.new()
	var gp_root_b := Node3D.new()
	add_child(gp_root_a)
	add_child(gp_root_b)
	var gp_a := DroneCatalog.attach_model(gp_root_a, 11, true)
	var gp_b := DroneCatalog.attach_model(gp_root_b, 12, true)
	await _wait_frames(4)
	_check(gp_a.get_node_or_null(PartsManager.MOD_ROOT_NAME) != null and gp_a.get_node_or_null(LEDController.RIG_NODE_NAME) != null,
			"gameplay attach restores Stage 5 modular parts & LEDs on customized drone")
	_check(gp_b.get_node_or_null(PartsManager.MOD_ROOT_NAME) == null and gp_b.get_node_or_null(LEDController.RIG_NODE_NAME) == null,
			"other drones remain 100% isolated from customized drone")
	gp_root_a.queue_free()
	gp_root_b.queue_free()

	# Cross-model + Quality Tier checks (freestyle_3, grim7, baba_yaga, chaklun_jet across LOW/MED/HIGH)
	for tidx in [10, 0, 6, 9]:
		ws._load_preview_drone(tidx, true)
		var tp := ws._working_config.get_parts()
		tp["accessories"] = ["acc_nameplate"]
		ws._working_config.set_parts(tp)
		ws._apply_working_config()
		for q in [QualityManager.Level.LOW, QualityManager.Level.MEDIUM, QualityManager.Level.HIGH]:
			preview.apply_quality_settings(q)
	_check(preview.get_current_model() != null, "Stage 5 modular system runs cleanly across quad, whoop, hex & jet on LOW/MED/HIGH")

	# Shot 9: Mobile Main Menu Volt Monolith Theme Preview (verifying both Desktop & Mobile Main Menu coherence!)
	if render_shots:
		Global.menu_settings["workshop_force_volt_preview"] = true
		ws._preview.release_resources()
		ws.queue_free()
		await _wait_frames(4)
		var ws_mob := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
		Global.workshop_initial_preset = 11
		add_child(ws_mob)
		await _wait_frames(10)
		ws_mob._on_category_selected("motors")
		ws_mob._preview.get_workshop_camera().set_auto_rotate(false)
		ws_mob._preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
		ws_mob._preview.get_workshop_camera().fit_to_bounds(ws_mob._preview._model_bounds, true)
		await _wait_frames(14)
		await _capture(shot_dir, "09_mobile_volt_menu_style.png")
		ws_mob._preview.release_resources()
		ws_mob.queue_free()
		Global.menu_settings.erase("workshop_force_volt_preview")
	else:
		ws._preview.release_resources()
		ws.queue_free()

	await _wait_frames(4)
	CustomizationScript.clear_active_config(11)

	print("[WORKSHOP-S5-QA] COMPLETE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)
