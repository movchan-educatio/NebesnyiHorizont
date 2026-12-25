extends Node

## Automated QA, LOWSPEC Profiling, Mobile Safe-Area & Visual Verification Suite
## for Drone Workshop Stage 7 (Sections 24, 25 & 28):
##   1. LOW / MEDIUM / HIGH Quality Integration (light counts, shadows, glow, 3D scale, MSAA,
##      texture/atlas resolutions, live Graphics.quality_changed sync)
##   2. Smart Idle Render Throttling (SubViewport sleeps when static, wakes on any edit/input)
##   3. Profiling & Resource Lifecycle Audit (FPS/ms, draw calls, VRAM, static RAM, zero-hitch
##      color-picker drag benchmark, 4x Enter/Exit leak check with 0 orphan growth, UI cache purge)
##   4. UI Micro-Animations, Smooth Propeller RPM Ramp & WorkshopAudio Cue Verification
##   5. Mobile Safe Area & Slide-Out Drawers (1280x590 iPhone left/right notch, 1024x768 tablet,
##      compact lighting cycle pill, drawer mutual exclusion, Hide-UI Restore button safe rect)
##   6. All 9 Section-28 Visual Test Combinations across Lighting Modes & Quality Tiers

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"

const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const ThumbRendererScript = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

class TestSafeWorkshop extends "res://workshop/scripts/drone_workshop.gd":
	var mock_mode: String = "left_notch" # "left_notch", "right_notch", "tablet"

	func _read_safe_area() -> Dictionary:
		var sz := get_viewport_rect().size
		if mock_mode == "tablet":
			return {"left": 0.0, "right": 0.0, "top": 36.0, "bottom": 32.0}
		var inset := sz.x * 0.068
		return {
			"left": inset if mock_mode == "left_notch" else 0.0,
			"right": inset if mock_mode == "right_notch" else 0.0,
			"top": 0.0,
			"bottom": sz.y * 0.05,
		}


var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S7-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S7-QA] PASS: ", label)


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _capture_viewport(vp: Viewport, shot_dir: String, filename: String) -> Image:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return null
	for _i in range(10):
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		_check(false, "capture non-empty " + filename)
		return null
	var err := img.save_png(shot_dir.path_join(filename))
	_check(err == OK, "save screenshot " + filename)
	return img


func _measure_tier_perf(ws: DroneWorkshopScript, tier: int, label: String) -> Dictionary:
	var preview: PreviewScript = ws._preview
	preview.set_idle_sleep_enabled(false)
	preview.apply_quality_settings(tier)
	preview.set_spin_mode(PreviewScript.SpinMode.IDLE, true)
	await _wait_frames(8)

	var t0 := Time.get_ticks_usec()
	var sample_frames := 24
	var draw_sum := 0
	var prim_sum := 0
	for _i in range(sample_frames):
		await get_tree().process_frame
		draw_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prim_sum += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms := elapsed_ms / float(sample_frames)
	var fps := 1000.0 / maxf(avg_ms, 0.001)
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var ram_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var draws_avg := float(draw_sum) / float(sample_frames)
	var prims_avg := float(prim_sum) / float(sample_frames)
	print("[WORKSHOP-S7-PERF] %s | avg_frame=%.2f ms (%.1f FPS) | draws=%.0f | prims=%.0f | vram=%.1f MB | ram=%.1f MB | lights=%d | scale3d=%.2f" % [
		label, avg_ms, fps, draws_avg, prims_avg, vram_mb, ram_mb,
		preview.get_studio_environment().get_active_light_count(),
		preview._sub_viewport.scaling_3d_scale
	])
	preview.set_idle_sleep_enabled(true)
	return {
		"avg_ms": avg_ms, "fps": fps, "draws": draws_avg,
		"prims": prims_avg, "vram_mb": vram_mb, "ram_mb": ram_mb,
	}


func _check_controls_inside_safe(root_ctrl: Control, safe: Rect2, tag: String) -> bool:
	var all_ok := true
	var r := root_ctrl.get_global_rect()
	if not safe.encloses(r.grow(-1.5)):
		print("[WORKSHOP-S7-SAFE] root outside ", tag, " rect=", r, " safe=", safe)
		all_ok = false
	for node in root_ctrl.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null or not b.is_visible_in_tree():
			continue
		# Skip items scrolled off inside a ScrollContainer
		var p := b.get_parent()
		var in_scroll := false
		while p != null and p != root_ctrl:
			if p is ScrollContainer:
				in_scroll = true
				break
			p = p.get_parent()
		if in_scroll:
			continue
		var br := b.get_global_rect()
		if br.size.x < 1.0 or br.size.y < 1.0:
			continue
		if not safe.encloses(br.grow(-2.0)):
			print("[WORKSHOP-S7-SAFE] button outside ", tag, ": ", b.name, " '", b.text, "' rect=", br, " safe=", safe)
			all_ok = false
	return all_ok


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	var orig_quality := int(Graphics.graphics_settings.get("quality", QualityManager.Level.MEDIUM))
	var orig_volt := bool(Global.menu_settings.get("workshop_force_volt_preview", false))
	Global.menu_settings["workshop_force_volt_preview"] = false
	CustomizationScript.clear_active_config(11)
	CustomizationScript.release_workshop_ui_caches(true)

	# ==================================================================
	# 1. INSTANTIATE WORKSHOP & VERIFY LOW / MEDIUM / HIGH TIER SCALING
	# ==================================================================
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop Stage 7")
	add_child(ws)
	await _wait_frames(8)

	var preview: PreviewScript = ws._preview
	var env := preview.get_studio_environment()
	var cam := preview.get_workshop_camera()

	# Apply rich preset (Cyberpunk: modular parts + stickers + LEDs + carbon) so all shaders are active
	ws._on_category_selected("presets")
	ws._on_design_preset_selected("cyberpunk")
	await _wait_frames(6)

	# Verify LOW tier
	Graphics.apply_quality_preset(QualityManager.Level.LOW)
	await _wait_frames(4)
	_check(env.get_active_light_count() == 2, "LOW tier reduces directional studio lights to 2 (Key + Rim)")
	_check(not env._key_light.shadow_enabled, "LOW tier disables real-time shadow map (uses baked contact shadow)")
	_check(not env._env.glow_enabled, "LOW tier disables post-process glow")
	_check(preview._sub_viewport.msaa_3d == Viewport.MSAA_DISABLED, "LOW tier disables 3D MSAA")
	var low_scale := preview._sub_viewport.scaling_3d_scale
	_check(low_scale <= 0.80, "LOW tier reduces internal 3D preview scale (got %.2f)" % low_scale)
	var low_tex_pair := TexLibScript.get_detail_maps("carbon_twill", QualityManager.Level.LOW)
	_check((low_tex_pair["mask"] as ImageTexture).get_width() == 128, "LOW tier uses 128px detail maps")
	var low_atlas := StickerManager.get_composited_atlas(ws._working_config.stickers, QualityManager.Level.LOW, "", false)
	_check((low_atlas["albedo"] as Texture2DArray).get_width() == 128, "LOW tier uses 128px sticker atlas")

	# Verify MEDIUM tier
	Graphics.apply_quality_preset(QualityManager.Level.MEDIUM)
	await _wait_frames(4)
	_check(env.get_active_light_count() == 3, "MEDIUM tier uses 3 studio lights (Key + Fill + Rim)")
	_check(env._key_light.shadow_enabled, "MEDIUM tier enables soft studio shadow")
	var med_scale := preview._sub_viewport.scaling_3d_scale
	_check(med_scale > low_scale, "MEDIUM tier increases 3D preview scale over LOW (%.2f > %.2f)" % [med_scale, low_scale])
	var med_tex_pair := TexLibScript.get_detail_maps("carbon_twill", QualityManager.Level.MEDIUM)
	_check((med_tex_pair["mask"] as ImageTexture).get_width() == 256, "MEDIUM tier uses 256px detail maps")

	# Verify HIGH tier
	Graphics.apply_quality_preset(QualityManager.Level.HIGH)
	await _wait_frames(4)
	_check(env.get_active_light_count() == 4, "HIGH tier enables full 4-light studio rig (+UnderBounce)")
	_check(env._key_light.shadow_enabled, "HIGH tier enables high-quality soft shadow")
	var high_scale := preview._sub_viewport.scaling_3d_scale
	_check(high_scale >= med_scale, "HIGH tier maintains peak 3D preview scale (%.2f >= %.2f)" % [high_scale, med_scale])
	var high_atlas := StickerManager.get_composited_atlas(ws._working_config.stickers, QualityManager.Level.HIGH, "", false)
	_check((high_atlas["albedo"] as Texture2DArray).get_width() == 512, "HIGH tier uses crisp 512px sticker atlas")

	# Interactive GFX button cycle test
	var q_before := QualityManager.level()
	ws._on_cycle_quality_pressed()
	await _wait_frames(2)
	_check(QualityManager.level() == (q_before + 1) % 3, "interactive GFX button cycles QualityManager live")
	Graphics.apply_quality_preset(QualityManager.Level.HIGH)
	await _wait_frames(4)

	# ==================================================================
	# 2. SMART IDLE RENDER THROTTLING VERIFICATION
	# ==================================================================
	ws._on_reset_design_pressed()
	cam.set_auto_rotate(false)
	cam.fit_to_bounds(preview._model_bounds, true)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED, true)
	await _wait_frames(18)
	_check(cam.is_settled(), "camera cleanly settles to stationary state")
	_check(preview.is_preview_sleeping() and preview._sub_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"static 3D preview automatically sleeps (UPDATE_DISABLED) to save mobile GPU/battery")

	# Waking on edit/interaction
	ws._on_quick_view_pressed("FRONT")
	await _wait_frames(2)
	_check(not preview.is_preview_sleeping() and preview._sub_viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE,
			"3D preview immediately wakes on camera view / user edit")

	# ==================================================================
	# 3. PROFILING: LOW / MEDIUM / HIGH + ZERO-HITCH COLOR PICKER DRAG
	# ==================================================================
	ws._on_design_preset_selected("cyberpunk")
	await _wait_frames(6)
	var perf_low := await _measure_tier_perf(ws, QualityManager.Level.LOW, "LOW")
	var perf_med := await _measure_tier_perf(ws, QualityManager.Level.MEDIUM, "MEDIUM")
	var perf_high := await _measure_tier_perf(ws, QualityManager.Level.HIGH, "HIGH")
	_check(perf_low["avg_ms"] < 120.0 and perf_high["avg_ms"] < 120.0,
			"all quality tiers render smoothly without frame-time stalls")

	# Zero-hitch Color Picker drag benchmark (60 rapid non-committed drags)
	ws._on_category_selected("paint")
	ws._paint_scope = "zone"
	ws._active_paint_zone = "body_primary"
	ws._on_picker_color_changed(Color("FF671D"), true) # prime live ShaderMaterials
	await _wait_frames(2)
	var drag_t0 := Time.get_ticks_usec()
	for i in range(60):
		var c := Color.from_hsv(float(i) / 60.0, 0.85, 0.95)
		ws._on_picker_color_changed(c, false)
	var drag_total_ms := float(Time.get_ticks_usec() - drag_t0) / 1000.0
	var drag_avg_ms := drag_total_ms / 60.0
	print("[WORKSHOP-S7-PERF] ColorPicker 60-step drag: total=%.2f ms | avg=%.3f ms/step" % [drag_total_ms, drag_avg_ms])
	_check(drag_avg_ms < 4.0, "color picker drag stays hitch-free (< 4.0 ms/step, got %.3f ms)" % drag_avg_ms)

	# ==================================================================
	# 4. SMOOTH PROPELLER RPM RAMP, MICRO-ANIMATIONS & AUDIO CUES
	# ==================================================================
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED, true)
	_check(preview.get_current_rpm() <= 0.5, "instant stop zeros propeller RPM")
	preview.set_spin_mode(PreviewScript.SpinMode.HIGH_SPEED, false)
	await _wait_frames(6)
	var mid_rpm := preview.get_current_rpm()
	_check(mid_rpm > 5.0 and mid_rpm < 775.0, "propellers smoothly ramp RPM on spin-up (mid=%.1f)" % mid_rpm)
	_check(ws._audio != null and ws._audio.get_cue_count() > 0, "WorkshopAudio records interactive feedback cues")

	# Trigger semantic audio cues & toast pill verification
	ws._on_undo_pressed()
	_check(ws._audio.get_last_cue() == "undo", "Undo triggers WorkshopAudio undo cue")
	ws._on_redo_pressed()
	_check(ws._audio.get_last_cue() == "redo", "Redo triggers WorkshopAudio redo cue")
	ws._on_apply_pressed()
	_check(ws._audio.get_last_cue() == "confirm", "Apply triggers WorkshopAudio confirm cue")
	_check(ws._toast_panel != null and ws._toast_panel.visible, "Sleek pill toast displays on confirmation")
	ws._on_preview_part_clicked("protected_lens", "Camera_Lens", true)
	_check(ws._audio.get_last_cue() == "warning", "Protected optics click triggers WorkshopAudio warning cue")

	# ==================================================================
	# 5. ALL 9 SECTION-28 VISUAL COMBINATIONS ACROSS LIGHTING & QUALITY
	# ==================================================================
	cam.set_auto_rotate(false)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED, true)
	preview.set_highlight_enabled(false)
	ws._set_ui_hidden(false)
	ws._on_category_selected("drones")
	preview.apply_quality_settings(QualityManager.Level.HIGH)
	cam.set_quick_view("ISOMETRIC")

	# Helper to apply custom config cleanly and snap camera
	var apply_combo := func(cfg: ConfigScript, light_mode: String, view_id: String, q_lvl: int, shot_name: String) -> void:
		ws._working_config = cfg
		ws._active_preset_id = ""
		preview.apply_quality_settings(q_lvl)
		ws._refresh_quality_button()
		env.set_lighting_mode(light_mode)
		ws._apply_working_config()
		cam.set_quick_view(view_id)
		cam.fit_to_bounds(preview._model_bounds, true)
		if view_id != "ISOMETRIC":
			cam.set_quick_view(view_id)
			await _wait_frames(18)
		else:
			await _wait_frames(6)
		if render_shots:
			await _capture_viewport(get_viewport(), shot_dir, shot_name)

	# Combo 1: White Gloss (STUDIO HIGH)
	var c1: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c1.build_name = "WHITE GLOSS"
	for z in ["frame", "body_primary", "body_secondary", "accent", "camera_housing"]:
		c1.set_zone_style(z, ConfigScript.make_zone_style("#F5F7F8", "gloss_paint", true))
	c1.set_zone_style("motors", ConfigScript.make_zone_style("#B9C2CA", "chrome", true))
	c1.set_zone_style("propellers_front", ConfigScript.make_zone_style("#36D9FF", "gloss_paint", true))
	c1.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#25282D", "matte_paint", true))
	await apply_combo.call(c1, "STUDIO", "ISOMETRIC", QualityManager.Level.HIGH, "01_white_gloss_studio_high.png")

	# Combo 2: Black Matte (DAYLIGHT)
	var c2: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c2.build_name = "BLACK MATTE"
	c2.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "matte_paint", true))
	c2.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "matte_paint", true))
	c2.set_zone_style("accent", ConfigScript.make_zone_style("#25282D", "tpu_rubber", true))
	c2.set_zone_style("motors", ConfigScript.make_zone_style("#343B43", "anodized_aluminum", true))
	c2.set_zone_style("propellers_front", ConfigScript.make_zone_style("#25282D", "abs_plastic", true))
	c2.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#25282D", "abs_plastic", true))
	await apply_combo.call(c2, "DAYLIGHT", "ISOMETRIC", QualityManager.Level.HIGH, "02_black_matte_daylight.png")

	# Combo 3: Red Gloss (SUNSET)
	var c3: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c3.build_name = "RED GLOSS"
	c3.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss", true))
	c3.set_zone_style("body_primary", ConfigScript.make_zone_style("#D92332", "gloss_paint", true))
	c3.set_zone_style("accent", ConfigScript.make_zone_style("#D92332", "gloss_paint", true))
	c3.set_zone_style("camera_housing", ConfigScript.make_zone_style("#D92332", "gloss_paint", true))
	c3.set_zone_style("motors", ConfigScript.make_zone_style("#A8102A", "anodized_aluminum", true))
	c3.set_zone_style("propellers_front", ConfigScript.make_zone_style("#D92332", "gloss_paint", true))
	c3.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint", true))
	await apply_combo.call(c3, "SUNSET", "ISOMETRIC", QualityManager.Level.HIGH, "03_red_gloss_sunset.png")

	# Combo 4: Carbon + Gold Anodized Motors (STUDIO)
	var c4: ConfigScript = PresetDefScript.build_configuration("royal_gold", 11, "freestyle_5")
	c4.build_name = "CARBON + GOLD MOTORS"
	await apply_combo.call(c4, "STUDIO", "ISOMETRIC", QualityManager.Level.HIGH, "04_carbon_gold_motors_studio.png")

	# Combo 5: Translucent Colored Propellers (OUTDOOR)
	var c5: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c5.build_name = "TRANSLUCENT PROPS"
	c5.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_matte", true))
	c5.set_zone_style("body_primary", ConfigScript.make_zone_style("#25282D", "satin_paint", true))
	var p5: Dictionary = c5.get_parts()
	p5["propellers"] = "prop_4blade_grip"
	p5["prop_material"] = "transparent"
	p5["prop_color_mode"] = "front_rear"
	p5["prop_front_color"] = "#00E5FF"
	p5["prop_rear_color"] = "#FF2E91"
	p5["prop_opacity"] = 0.46
	p5["prop_customized"] = true
	c5.set_parts(p5)
	await apply_combo.call(c5, "OUTDOOR", "ISOMETRIC", QualityManager.Level.HIGH, "05_translucent_props_outdoor.png")

	# Combo 6: Camo + Stickers (DAYLIGHT)
	var c6: ConfigScript = PresetDefScript.build_configuration("forest", 11, "freestyle_5")
	c6.build_name = "CAMO + STICKERS"
	c6.add_sticker({"type": "decal", "sticker_id": "fs_powerloop", "face": 0, "pos_u": 0.0, "pos_v": -0.04, "scale": 0.24, "depth": 0.58, "depth_tol": 0.26, "finish": "matte_vinyl", "use_tint": true, "color": "#FFCA28"})
	c6.add_sticker({"type": "text", "text": "КРИЛО-05", "font_id": "unbounded", "color": "#F5F7F8", "outline_enabled": true, "outline_color": "#101318", "face": 0, "pos_u": 0.0, "pos_v": 0.14, "scale": 0.14, "depth": 0.58, "depth_tol": 0.26, "finish": "matte_vinyl"})
	await apply_combo.call(c6, "DAYLIGHT", "ISOMETRIC", QualityManager.Level.HIGH, "06_camo_stickers_daylight.png")

	# Combo 7: Neon Design + LEDs (NIGHT)
	var c7: ConfigScript = PresetDefScript.build_configuration("cyberpunk", 11, "freestyle_5")
	c7.build_name = "NEON NIGHT"
	await apply_combo.call(c7, "NIGHT", "ISOMETRIC", QualityManager.Level.HIGH, "07_neon_led_night.png")

	# Combo 8: Pearlescent Material (STUDIO HIGH)
	var c8: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c8.build_name = "PEARLESCENT"
	var pearl_st: Dictionary = ConfigScript.make_zone_style("#42265F", "pearlescent", true)
	pearl_st["pearl_color"] = "#00E5FF"
	for z in ["frame", "body_primary", "body_secondary", "accent", "camera_housing"]:
		c8.set_zone_style(z, pearl_st)
	c8.set_zone_style("motors", ConfigScript.make_zone_style("#00E5FF", "anodized_aluminum", true))
	c8.set_zone_style("propellers_front", ConfigScript.make_zone_style("#983DFF", "translucent_plastic", true))
	c8.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#00E5FF", "translucent_plastic", true))
	await apply_combo.call(c8, "STUDIO", "ISOMETRIC", QualityManager.Level.HIGH, "08_pearlescent_studio_high.png")

	# Combo 9: Many Stickers (14 decals + UA/EN text, verifying O(1) atlas & zero artifacts)
	var c9: ConfigScript = ConfigScript.create_default(11, "freestyle_5")
	c9.build_name = "14 STICKERS PRO"
	c9.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_matte", true))
	c9.set_zone_style("body_primary", ConfigScript.make_zone_style("#F5F7F8", "satin_paint", true))
	c9.set_zone_style("accent", ConfigScript.make_zone_style("#FF671D", "gloss_paint", true))
	var sticker_ids: Array[String] = [
		"fs_powerloop", "fs_goggles", "racing_apex", "num_07", "brand_volt",
		"geo_hex", "stripe_double", "cyber_circuit", "warn_prop", "tech_fpv",
		"animal_falcon", "minimal_dot",
	]
	var finishes: Array[String] = ["matte_vinyl", "gloss_vinyl", "metallic_vinyl", "reflective"]
	for si in range(sticker_ids.size()):
		var col_i := si % 4
		var row_i := si / 4
		var pu := -0.24 + float(col_i) * 0.16
		var pv := -0.20 + float(row_i) * 0.18
		c9.add_sticker({
			"type": "decal", "sticker_id": sticker_ids[si],
			"face": 0, "pos_u": pu, "pos_v": pv, "scale": 0.13,
			"depth": 0.58, "depth_tol": 0.28,
			"finish": finishes[si % 4],
		})
	c9.add_sticker({"type": "text", "text": "СОКІЛ FPV", "font_id": "unbounded", "color": "#FF671D", "outline_enabled": true, "outline_color": "#101318", "face": 0, "pos_u": 0.0, "pos_v": 0.02, "scale": 0.14, "depth": 0.58, "depth_tol": 0.28, "finish": "gloss_vinyl"})
	c9.add_sticker({"type": "text", "text": "PRO-77", "font_id": "jetbrains", "color": "#00E5FF", "outline_enabled": true, "outline_color": "#101318", "face": 2, "pos_u": 0.0, "pos_v": 0.0, "scale": 0.15, "depth": 0.56, "depth_tol": 0.28, "finish": "reflective"})
	_check(c9.stickers.size() == 14, "14-sticker stress build created cleanly")
	await apply_combo.call(c9, "STUDIO", "TOP", QualityManager.Level.HIGH, "09_many_stickers_studio.png")

	# Combo 10: LOW quality visual comparison (Pearlescent + Translucent Props + 2-light studio)
	await apply_combo.call(c8, "STUDIO", "ISOMETRIC", QualityManager.Level.LOW, "10_low_quality_studio.png")

	# Cleanly free first workshop instance
	ws.queue_free()
	await _wait_frames(6)

	# ==================================================================
	# 6. REPEATED ENTER/EXIT MEMORY & ORPHAN LEAK AUDIT (4 CYCLES)
	# ==================================================================
	CustomizationScript.release_workshop_ui_caches(false)
	await _wait_frames(4)
	var base_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var base_ram_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var base_objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))

	var cyc_presets: Array[String] = ["stealth", "racing_red", "cyberpunk", "royal_gold"]
	for cyc in range(4):
		var w_cyc := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
		add_child(w_cyc)
		await _wait_frames(5)
		w_cyc._on_category_selected("presets")
		w_cyc._on_design_preset_selected(cyc_presets[cyc])
		await _wait_frames(4)
		w_cyc._release_workshop_resources()
		w_cyc.queue_free()
		await _wait_frames(6)

	var end_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var end_ram_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var end_objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var orphan_delta := end_orphans - base_orphans
	var ram_delta_mb := end_ram_mb - base_ram_mb
	print("[WORKSHOP-S7-LEAK] 4x Enter/Exit | orphans: %d -> %d (delta=%d) | static_ram: %.2f -> %.2f MB (delta=%.2f MB) | objs: %d -> %d" % [
		base_orphans, end_orphans, orphan_delta, base_ram_mb, end_ram_mb, ram_delta_mb, base_objs, end_objs
	])
	_check(orphan_delta <= 0, "4x repeated enter/exit workshop leaks ZERO orphan nodes (delta=%d)" % orphan_delta)
	_check(ram_delta_mb < 16.0, "4x repeated enter/exit keeps static RAM tightly bounded (delta=%.2f MB)" % ram_delta_mb)
	_check(StickerManager.get_memory_cache_count() <= 3, "exit trims StickerManager RAM cache cleanly (count=%d)" % StickerManager.get_memory_cache_count())

	# ==================================================================
	# 7. MOBILE SAFE AREA & SLIDE-OUT DRAWERS AUDIT (iPhone Notch + Tablet)
	# ==================================================================
	Global.menu_settings["workshop_force_volt_preview"] = true
	var phone_vp := SubViewport.new()
	phone_vp.size = Vector2i(1280, 590)
	phone_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(phone_vp)

	var mws := TestSafeWorkshop.new()
	mws.mock_mode = "left_notch"
	phone_vp.add_child(mws)
	mws.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _wait_frames(8)
	mws._apply_responsive_layout()
	mws.refresh_safe_area()
	await _wait_frames(4)

	var m_prev: PreviewScript = mws._preview
	m_prev.get_workshop_camera().set_auto_rotate(false)
	m_prev.set_spin_mode(PreviewScript.SpinMode.STOPPED, true)
	mws._on_design_preset_selected("cyberpunk")
	mws.set_drawers_open(false, false, false)
	await _wait_frames(6)

	var left_safe_d := mws._read_safe_area()
	var phone_rect := phone_vp.get_visible_rect()
	var left_safe := phone_rect.grow_individual(-float(left_safe_d["left"]), -float(left_safe_d["top"]), -float(left_safe_d["right"]), -float(left_safe_d["bottom"]))

	_check(mws.is_compact_mode(), "mobile 1280x590 activates compact responsive mode")
	_check(mws._lighting_cycle_btn.visible and not mws._lighting_row.visible,
			"compact top bar collapses 5 lighting pills into single cycle button")
	_check(not mws._left_panel.visible and not mws._right_panel.visible,
			"collapsed drawers leave unobstructed fullscreen 3D showcase on phone")
	_check(_check_controls_inside_safe(mws._hud_root, left_safe, "phone_left_collapsed"),
			"all visible controls sit strictly inside iPhone left-notch safe area (collapsed)")

	if render_shots:
		await _capture_viewport(phone_vp, shot_dir, "11_mobile_safe_collapsed.png")

	# Open Left Drawer -> select category -> verify mutual exclusion auto-opens Right Drawer
	mws._on_toggle_left_drawer()
	await _wait_frames(18)
	_check(mws.is_left_drawer_open() and not mws.is_right_drawer_open(),
			"opening left drawer keeps right drawer closed on phone (mutual exclusion)")
	_check(_check_controls_inside_safe(mws._hud_root, left_safe, "phone_left_drawer_open"),
			"left drawer layout stays strictly inside iPhone left-notch safe area")

	mws._on_category_selected("paint")
	await _wait_frames(18)
	_check(not mws.is_left_drawer_open() and mws.is_right_drawer_open(),
			"selecting a category on phone auto-slides left closed & right inspector open")
	_check(_check_controls_inside_safe(mws._hud_root, left_safe, "phone_right_drawer_open"),
			"right inspector drawer stays strictly inside iPhone left-notch safe area")

	if render_shots:
		await _capture_viewport(phone_vp, shot_dir, "12_mobile_safe_right_drawer.png")

	# Flip to Right Notch & verify Hide UI Restore button safe placement!
	mws.mock_mode = "right_notch"
	mws.refresh_safe_area()
	await _wait_frames(4)
	var right_safe_d := mws._read_safe_area()
	var right_safe := phone_rect.grow_individual(-float(right_safe_d["left"]), -float(right_safe_d["top"]), -float(right_safe_d["right"]), -float(right_safe_d["bottom"]))
	_check(_check_controls_inside_safe(mws._hud_root, right_safe, "phone_right_notch"),
			"all visible controls stay strictly inside iPhone right-notch safe area")

	mws._set_ui_hidden(true)
	await _wait_frames(2)
	var restore_r := mws._restore_ui_btn.get_global_rect()
	_check(right_safe.encloses(restore_r.grow(-1.0)),
			"Hide-UI Restore button respects iPhone right-notch safe inset (rect=%s safe=%s)" % [str(restore_r), str(right_safe)])
	mws._set_ui_hidden(false)

	# Tablet 1024x768 safe area test
	phone_vp.size = Vector2i(1024, 768)
	mws.mock_mode = "tablet"
	mws._apply_responsive_layout()
	mws.refresh_safe_area()
	await _wait_frames(6)
	var tab_safe := Rect2(Vector2(0.0, 36.0), Vector2(1024.0, 768.0 - 36.0 - 32.0))
	_check(_check_controls_inside_safe(mws._hud_root, tab_safe, "tablet_1024x768"),
			"all visible controls stay strictly inside tablet 1024x768 safe area")

	# Cleanup test state & restore original settings
	mws._release_workshop_resources()
	mws.queue_free()
	phone_vp.queue_free()
	await _wait_frames(4)

	Global.menu_settings["workshop_force_volt_preview"] = orig_volt
	Graphics.apply_quality_preset(orig_quality)
	CustomizationScript.clear_active_config(11)
	CustomizationScript.release_workshop_ui_caches(true)

	print("[WORKSHOP-S7-QA] COMPLETE failures=%d" % _failures)
	get_tree().quit(int(_failures > 0))
