extends Node

## Automated QA, Security/Validation & Visual Verification Suite
## for Drone Workshop Stage 8 (Sections 26 & 27, Features A-G):
##   A. Photo Mode (hide HUD, backdrops, lighting, angles, FOV slider, UI-free PNG snapshot)
##   B. Exploded View (`ASSEMBLY`: smooth separation, 3D->2D callouts, part click, part swap while
##      exploded, lossless reassembly)
##   C. Before / After (instant comparison to saved/factory without mutating working config/history)
##   D. Wear & Dirt + CLEAN DRONE (5 presets, fine sliders, dirt tints, post-flight grime, shader
##      uniform verification, protected optics immunity, CLEAN DRONE reset)
##   E. Unified Favorites (colors, materials, parts, presets, builds + disk round-trip persistence)
##   F. Design Code (compact DW1 encode/decode round-trip, checksum/tamper/size/unknown-ID safety,
##      zero progression bypass on locked drones)
##   G. Quick Customization (3-step fast styling) + 6 Workshop Environments (LOW/HIGH scaling)
##   + Mobile Safe Area verification for Stage 8 top bar & camera action strip.

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"

const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const EnvScript = preload("res://workshop/scripts/workshop_environment.gd")
const CamScript = preload("res://workshop/scripts/workshop_camera.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")
const DesignCodeScript = preload("res://workshop/scripts/workshop_design_code.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

class TestSafeWorkshopS8 extends "res://workshop/scripts/drone_workshop.gd":
	func _read_safe_area() -> Dictionary:
		var sz := get_viewport_rect().size
		return {
			"left": sz.x * 0.068,
			"right": 0.0,
			"top": 0.0,
			"bottom": sz.y * 0.05,
		}


var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S8-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S8-QA] PASS: ", label)


func _ready() -> void:
	call_deferred("_run")


func _wait_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _check_drawer_callouts(ws: DroneWorkshopScript) -> void:
	var overlay := ws._exploded_overlay
	ws._preview.get_workshop_camera().set_auto_rotate(false)
	ws.set_exploded_view(true, true)
	await get_tree().create_timer(0.35).timeout
	var wide := overlay.stage.get_global_rect()
	var positions := {}
	var outside_center := true
	for b: Button in overlay._buttons.values():
		if b.visible:
			positions[b] = b.position.x
			var rect := b.get_global_rect()
			outside_center = outside_center and wide.encloses(rect) and (
					rect.end.x < wide.get_center().x - wide.size.x * 0.15 or
					rect.position.x > wide.get_center().x + wide.size.x * 0.15)
	_check(positions.size() == 8 and outside_center, "All eight pills flank the mobile stage inside Safe Area")

	for toggle: Callable in [ws._on_toggle_right_drawer, ws._on_toggle_left_drawer]:
		toggle.call()
		var stationary := true
		for b: Button in positions:
			stationary = stationary and b.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE
		var opening := get_tree().create_timer(0.25)
		while opening.time_left > 0:
			await get_tree().process_frame
			for b: Button in positions:
				stationary = stationary and is_equal_approx(b.position.x, positions[b])
		_check(not overlay.visible and is_zero_approx(overlay.modulate.a), "Drawer hides the complete overlay")
		toggle.call()
		var until := get_tree().create_timer(0.42)
		while until.time_left > 0:
			await get_tree().process_frame
			if overlay.visible:
				stationary = stationary and not ws._left_panel.visible and not ws._right_panel.visible
				for b: Button in positions:
					stationary = stationary and is_equal_approx(b.position.x, positions[b])
		_check(stationary and overlay.get_visible_callout_count() == 8 and is_equal_approx(overlay.modulate.a, 1.0),
				"First visible frame uses full-width lanes after " + str(toggle.get_method()))

	# Reverse the fade repeatedly, then switch sides during the closing animation.
	for i in 8:
		ws.set_drawers_open(i % 2 == 0, i % 2 == 1)
		await _wait_frames(2)
		ws.set_drawers_open(false, false)
		await _wait_frames(2)
	ws.set_drawers_open(false, true, true)
	await _wait_frames(2)
	ws.set_drawers_open(true, false, true)
	await get_tree().create_timer(0.28).timeout
	_check(not overlay.visible and is_zero_approx(overlay.modulate.a), "Switching drawers keeps callouts hidden")
	ws.set_drawers_open(false, false, true)
	await get_tree().create_timer(0.45).timeout
	_check(overlay.get_visible_callout_count() == 8 and is_equal_approx(overlay.modulate.a, 1.0),
			"Rapid reversals restore all eight interactive callouts")
	var battery := overlay.get_node_or_null("ExplodedCallout_battery") as Button
	if battery != null:
		_check(battery.get_mouse_filter_with_override() == Control.MOUSE_FILTER_STOP, "Restored pill receives taps")
		overlay._on_pill_pressed("battery")
		await get_tree().create_timer(0.45).timeout
		_check(ws._right_panel.visible and not overlay.visible, "Part inspector hides callouts")
		ws._on_toggle_right_drawer()
		await get_tree().create_timer(0.55).timeout
		_check(overlay.get_visible_callout_count() == 8, "Closing part inspector restores the full assembly")
	ws.set_exploded_view(false, true)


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


func _check_controls_inside_safe(root_ctrl: Control, safe: Rect2, tag: String) -> bool:
	var all_ok := true
	for node in root_ctrl.find_children("*", "Button", true, false):
		var b := node as Button
		if b == null or not b.is_visible_in_tree():
			continue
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
			print("[WORKSHOP-S8-SAFE] button outside ", tag, ": ", b.name, " '", b.text, "' rect=", br, " safe=", safe)
			all_ok = false
	return all_ok


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges().replace("\\", "/")
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	var orig_quality := int(Graphics.graphics_settings.get("quality", QualityManager.Level.MEDIUM))
	var orig_volt := bool(Global.menu_settings.get("workshop_force_volt_preview", false))
	var orig_env_style := str(Global.menu_settings.get("workshop_env_style", "studio"))
	Global.menu_settings["workshop_force_volt_preview"] = false
	Global.menu_settings["workshop_env_style"] = "studio"
	CustomizationScript.clear_active_config(11)
	FavoritesScript.clear_all()
	Graphics.apply_quality_preset(QualityManager.Level.HIGH)

	# ==================================================================
	# 1. INSTANTIATE WORKSHOP & BASELINE CHECKS
	# ==================================================================
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop Stage 8")
	add_child(ws)
	await _wait_frames(8)

	var preview: PreviewScript = ws._preview
	var env := preview.get_studio_environment()
	var cam := preview.get_workshop_camera()
	cam.set_auto_rotate(false)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED, true)

	# ==================================================================
	# 2. FEATURE C: BEFORE / AFTER QUICK COMPARE
	# ==================================================================
	ws._on_design_preset_selected("racing_red")
	await _wait_frames(4)
	_check(ws._before_after_btn != null and not ws._before_after_btn.disabled,
			"Before/After button enabled when unsaved changes exist")
	var working_before_ba := JSON.stringify(ws._working_config.to_dict())
	ws.set_before_after_active(true)
	await _wait_frames(3)
	_check(ws.is_before_after_active(), "Before/After enters compare mode cleanly")
	_check(ws._focus_pill_lbl.text.contains("ДО ЗМІН") or ws._focus_pill_lbl.text.contains("BEFORE"),
			"Before/After shows clear compare badge in focus pill")
	_check(JSON.stringify(ws._working_config.to_dict()) == working_before_ba,
			"Before/After does not mutate working_config")
	ws.set_before_after_active(false)
	await _wait_frames(3)
	_check(not ws.is_before_after_active(), "Before/After immediately restores working config on release")

	# ==================================================================
	# 3. FEATURE B: EXPLODED VIEW (`ASSEMBLY`) + 3D->2D CALLOUTS
	# ==================================================================
	# Capture resting positions of key meshes before explosion
	var zmap: Dictionary = preview.get_classification().get("zone_to_meshes", {})
	var rest_positions: Dictionary = {}
	for zid in ["battery", "camera_housing", "antenna", "motors", "propellers_front"]:
		for raw_mi in zmap.get(zid, []):
			var mi := raw_mi as MeshInstance3D
			if mi != null and is_instance_valid(mi):
				rest_positions[mi] = mi.global_position

	ws.set_exploded_view(true, true)
	await _wait_frames(6)
	_check(ws.is_exploded_view() and preview.get_exploded_factor() >= 0.99,
			"Exploded View activates cleanly to factor 1.0")

	var moved_count := 0
	for raw_mi in rest_positions.keys():
		if not is_instance_valid(raw_mi):
			continue
		var mi := raw_mi as MeshInstance3D
		if mi != null and mi.global_position.distance_to(rest_positions[raw_mi] as Vector3) > 0.02:
			moved_count += 1
	_check(moved_count >= 4, "Exploded View physically separates multiple 3D assemblies (moved=%d)" % moved_count)

	# Verify 3D->2D callout overlay computes clickable anchors
	await _wait_frames(6)
	var callout_cnt := ws._exploded_overlay.get_visible_callout_count()
	_check(callout_cnt >= 4, "Exploded View projects >= 4 clickable 3D->2D callout pills (got=%d)" % callout_cnt)

	if render_shots:
		cam.fit_to_bounds(preview._model_bounds.grow(preview._model_bounds.size.length() * 0.28), true)
		await _wait_frames(6)
		await _capture_viewport(get_viewport(), shot_dir, "01_exploded_view_assembly.png")

	# Click a callout pill -> jumps to battery category & keeps model intact
	ws._on_exploded_callout_clicked("battery", "battery")
	await _wait_frames(4)
	_check(ws._active_category == "battery", "Clicking Exploded View callout opens corresponding part category")

	# Swap a modular part WHILE exploded -> must stay exploded without drift
	ws._on_quick_prop_changed("prop_4blade_grip", "transparent")
	await _wait_frames(4)
	_check(ws.is_exploded_view() and preview.get_exploded_factor() >= 0.99,
			"Swapping modular parts while exploded preserves Exploded View cleanly")

	# Collapse back to assembled & verify exact resting positions for native parts
	ws.set_exploded_view(false, true)
	await _wait_frames(4)
	_check(not ws.is_exploded_view() and preview.get_exploded_factor() <= 0.001,
			"Exploded View collapses cleanly back to 0.0")
	var drift_max := 0.0
	for raw_mi in rest_positions.keys():
		if not is_instance_valid(raw_mi):
			continue
		var mi := raw_mi as MeshInstance3D
		if mi != null and mi.visible:
			drift_max = maxf(drift_max, mi.global_position.distance_to(rest_positions[raw_mi] as Vector3))
	_check(drift_max < 0.002, "Reassembly restores resting 3D positions losslessly (max_drift=%.5f)" % drift_max)

	# ==================================================================
	# 4. FEATURE D: WEAR & DIRT + CLEAN DRONE + POST-FLIGHT GRIME
	# ==================================================================
	ws._on_category_selected("quick")
	ws._quick_subtab = "wear"
	ws._rebuild_inspector()
	await _wait_frames(4)

	# Verify all 5 presets
	for wpid in WearDefScript.PRESET_ORDER:
		var wd := WearDefScript.make_preset_wear(wpid)
		ws._on_wear_changed(wd, true)
		await _wait_frames(2)
		var expected_active := (wpid != "factory_new")
		_check(ws._working_config.has_wear() == expected_active, "Wear preset '%s' active=%s" % [wpid, str(expected_active)])

	# Apply heavy Dusty + Scratched wear & verify shader uniforms + lens immunity
	var heavy_wear := {
		"preset": "custom",
		"wear_amount": 0.78,
		"dirt_amount": 0.85,
		"scratch_amount": 0.90,
		"flight_grime": 0.35,
		"dirt_tint": "#74624E",
	}
	ws._on_wear_changed(heavy_wear, true)
	await _wait_frames(4)
	var found_wear_uniform := false
	var lens_clean := true
	var live_mats: Dictionary = preview.get_current_model().get_meta("workshop_live_mats", {})
	for raw_m in live_mats.values():
		var sm := raw_m as ShaderMaterial
		if sm != null:
			var wp_v: Variant = sm.get_shader_parameter("wear_params")
			if wp_v is Vector4 and (wp_v as Vector4).length() > 0.5:
				found_wear_uniform = true
				break
	for raw_lens in preview.get_classification().get("zone_to_meshes", {}).get("protected_lens", []):
		var lmi := raw_lens as MeshInstance3D
		if lmi != null and lmi.material_override is ShaderMaterial:
			var lsh := (lmi.material_override as ShaderMaterial).shader
			if lsh == null or not lsh.resource_path.ends_with("workshop_lens_optics.gdshader"):
				lens_clean = false
	_check(found_wear_uniform, "Wear & Dirt uniforms actively drive PBR surface shaders")
	_check(lens_clean, "Protected camera lens optics stay immune to wear & dirt")

	if render_shots:
		cam.fit_to_bounds(preview._model_bounds, true)
		await _wait_frames(6)
		await _capture_viewport(get_viewport(), shot_dir, "04_wear_dusty_scratched.png")

	# CLEAN DRONE button washes everything back to spotless Factory New
	ws._on_clean_drone_pressed()
	await _wait_frames(4)
	_check(not ws._working_config.has_wear(), "CLEAN DRONE resets wear/dirt/scratches/flight_grime to zero")
	_check(ws._audio.get_last_cue() == "clean_drone", "CLEAN DRONE triggers audio feedback cue")
	if render_shots:
		await _wait_frames(6)
		await _capture_viewport(get_viewport(), shot_dir, "05_wear_after_clean_drone.png")

	# Post-flight grime accumulation API
	ws._on_apply_pressed()
	var grime_after := CustomizationScript.record_flight_wear(11, 120.0, 0.75)
	_check(grime_after > 0.04, "Post-flight record_flight_wear accumulates realistic grime (%.3f)" % grime_after)
	CustomizationScript.reload_from_disk()
	var reloaded_cfg := CustomizationScript.get_active_config(11, "freestyle_5")
	_check(reloaded_cfg.has_wear() and float(reloaded_cfg.get_wear().get("flight_grime", 0.0)) > 0.04,
			"Post-flight grime persists cleanly across disk reload")
	CustomizationScript.clean_drone_active(11)
	CustomizationScript.reload_from_disk()
	_check(not CustomizationScript.get_active_config(11, "freestyle_5").has_wear(),
			"clean_drone_active persists spotless state")

	# ==================================================================
	# 5. FEATURE E: UNIFIED FAVORITES (COLORS, MATERIALS, PARTS, PRESETS, BUILDS)
	# ==================================================================
	if not PaletteScript.is_favorite_color(Color("00E5FF")):
		PaletteScript.toggle_favorite_color(Color("00E5FF"))
	FavoritesScript.toggle_material("forged_carbon")
	FavoritesScript.toggle_material("anodized_aluminum")
	FavoritesScript.toggle_part("prop_4blade_grip")
	FavoritesScript.toggle_part("acc_action_cam")
	FavoritesScript.toggle_preset("cyberpunk")
	FavoritesScript.toggle_preset("royal_gold")

	FavoritesScript.reload_from_disk()
	_check(FavoritesScript.is_material_favorite("forged_carbon") and FavoritesScript.is_material_favorite("anodized_aluminum"),
			"Favorite PBR materials persist across disk reload")
	_check(FavoritesScript.is_part_favorite("prop_4blade_grip") and FavoritesScript.is_part_favorite("acc_action_cam"),
			"Favorite modular parts persist across disk reload")
	_check(FavoritesScript.is_preset_favorite("cyberpunk") and FavoritesScript.is_preset_favorite("royal_gold"),
			"Favorite design presets persist across disk reload")
	_check(FavoritesScript.get_total_count() >= 7, "Unified Favorites hub tracks all favorite categories")

	# Open Favorites Hub tab & apply a favorite material
	ws._quick_subtab = "favorites"
	ws._on_category_selected("quick")
	await _wait_frames(3)
	ws._on_favorite_material_applied("forged_carbon")
	await _wait_frames(2)
	_check(str(ws._working_config.get_zone_style(ws._active_paint_zone).get("material", "")) == "forged_carbon",
			"1-tap apply from Favorites Hub updates active material")

	# ==================================================================
	# 6. FEATURE F: DESIGN CODE EXPORT, IMPORT & SECURITY VALIDATION
	# ==================================================================
	ws._on_design_preset_selected("cyberpunk")
	ws._on_wear_changed(WearDefScript.make_preset_wear("used"), true)
	ws._working_config.build_name = "NEON VIPER"
	await _wait_frames(3)

	var exported_code := DesignCodeScript.encode(ws._working_config)
	print("[WORKSHOP-S8-QA] Exported Design Code (%d chars): %s" % [exported_code.length(), exported_code.substr(0, 48) + "..."])
	_check(exported_code.begins_with("DW1-") and exported_code.length() < 1400,
			"Design Code exports compact DW1 string (%d chars)" % exported_code.length())

	var dec_ok := DesignCodeScript.decode(exported_code, 11, true)
	_check(bool(dec_ok.get("ok", false)), "Valid Design Code decodes cleanly")
	var dec_cfg := dec_ok.get("config", null) as ConfigScript
	_check(dec_cfg != null and dec_cfg.build_name == "NEON VIPER", "Decoded Design Code preserves build name")
	_check(dec_cfg != null and dec_cfg.has_livery() and dec_cfg.has_stickers() and dec_cfg.has_custom_lighting() and dec_cfg.has_wear(),
			"Decoded Design Code preserves livery, stickers, LEDs & wear")

	# Tampered checksum rejected
	var bad_crc := exported_code.substr(0, exported_code.length() - 1) + ("0" if not exported_code.ends_with("0") else "1")
	_check(not bool(DesignCodeScript.decode(bad_crc, 11, true).get("ok", false)),
			"Design Code rejects tampered checksum")
	_check(not bool(DesignCodeScript.decode("GARBAGE-1234", 11, true).get("ok", false)),
			"Design Code rejects invalid prefix / garbage input")
	_check(not bool(DesignCodeScript.decode("DW1-" + "A".repeat(4200) + "-0000", 11, true).get("ok", false)),
			"Design Code rejects oversized payload (> MAX_CODE_LEN)")

	# Zero progression bypass test: encode a code targeting locked drone index 13 (drone_wraith)
	var orig_wraith_unlock := bool(Progress.unlocked.get("drone_wraith", false))
	var orig_qa_env := OS.get_environment("QA_UNLOCK_ALL")
	if not orig_wraith_unlock and orig_qa_env.is_empty():
		var locked_cfg: ConfigScript = PresetDefScript.build_configuration("royal_gold", 13, "wraith")
		var locked_code := DesignCodeScript.encode(locked_cfg)
		var locked_res := DesignCodeScript.decode(locked_code, 11, true)
		_check(bool(locked_res.get("ok", false)) and bool(locked_res.get("drone_locked", false)),
				"Design Code targeting locked drone flags drone_locked without failing")
		_check(int(locked_res.get("target_preset_idx", -1)) == 11 and not Progress.is_unlocked("drone_wraith"),
				"Design Code NEVER bypasses progression to unlock locked drones")
	else:
		print("[WORKSHOP-S8-QA] INFO: drone_wraith already unlocked in test profile; verifying safe decode only")

	# Import directly into Workshop controller
	ws._on_design_code_imported(dec_ok)
	await _wait_frames(3)
	_check(ws._working_config.build_name == "NEON VIPER", "Workshop imports decoded Design Code into live preview")

	# ==================================================================
	# 7. FEATURE G: 6 WORKSHOP ENVIRONMENTS & QUICK CUSTOMIZATION
	# ==================================================================
	var env_shots := {
		"garage": "06_env_garage.png",
		"racing_pit": "07_env_racing_pit.png",
		"cyber_lab": "08_env_cyber_lab.png",
		"outdoor_table": "09_env_outdoor_table.png",
	}
	ws._on_clean_drone_pressed()
	ws._on_category_selected("quick")
	ws._quick_subtab = "env"
	ws._rebuild_inspector()
	for sid in EnvScript.ENV_STYLE_ORDER:
		ws._on_environment_style_selected(sid)
		await _wait_frames(4)
		_check(env.get_environment_style() == sid, "Workshop Environment switches to '%s'" % sid)
		if sid != "studio":
			_check(env._stage_props.visible, "HIGH tier shows peripheral stage props for '%s'" % sid)
		if render_shots and env_shots.has(sid):
			cam.fit_to_bounds(preview._model_bounds, true)
			await _wait_frames(6)
			await _capture_viewport(get_viewport(), shot_dir, str(env_shots[sid]))

	# Verify LOWSPEC hides stage props on LOW tier
	Graphics.apply_quality_preset(QualityManager.Level.LOW)
	await _wait_frames(3)
	_check(not env._stage_props.visible, "LOW tier hides peripheral stage props for LOWSPEC budget")
	Graphics.apply_quality_preset(QualityManager.Level.HIGH)
	ws._on_environment_style_selected("studio")
	await _wait_frames(3)

	# Quick Customization 3-step flow
	ws._quick_subtab = "quick"
	ws._on_quick_style_requested("arctic")
	ws._on_quick_color_changed("accent", Color("FF671D"))
	ws._on_quick_prop_changed("prop_5blade_whoop", "transparent")
	await _wait_frames(3)
	_check(str(ws._working_config.get_parts().get("propellers", "")) == "prop_5blade_whoop" \
			and str(ws._working_config.get_parts().get("prop_material", "")) == "transparent",
			"Quick Customization applies style + 3-role color + modular propellers in 3 taps")

	# ==================================================================
	# 8. FEATURE A: PHOTO MODE + FOV + BACKDROPS + CLEAN PNG SNAPSHOT
	# ==================================================================
	ws.set_photo_mode_active(true)
	await _wait_frames(4)
	_check(ws.is_photo_mode_active(), "Photo Mode activates cleanly")
	_check(not ws._hud_margin.visible and ws._photo_mode.visible,
			"Photo Mode hides main Workshop HUD and shows sleek Photo Studio dock")

	# Test backdrop + FOV control
	ws._photo_mode._on_backdrop_selected("white_studio")
	ws._photo_mode.set_fov(54.0)
	await _wait_frames(10)
	_check(env.get_photo_backdrop() == "white_studio", "Photo Mode switches to White Cyclorama backdrop")
	_check(absf(cam.get_effective_fov() - 54.0) < 0.5, "Photo Mode live FOV slider updates camera FOV (54 deg)")

	if render_shots:
		await _capture_viewport(get_viewport(), shot_dir, "02_photo_mode_white_cyclorama.png")

	# Capture actual UI-free studio snapshot
	var snap_dir := shot_dir if render_shots else "user://screenshots/workshop_qa"
	var snap_res := ws._photo_mode.capture_snapshot(snap_dir)
	_check(bool(snap_res.get("ok", false)), "Photo Mode saves clean UI-free PNG snapshot")
	var snap_path := str(snap_res.get("path", ""))
	_check(not snap_path.is_empty() and FileAccess.file_exists(snap_path),
			"Photo Mode snapshot file exists on disk: " + snap_path.get_file())
	if render_shots and FileAccess.file_exists(snap_path):
		DirAccess.copy_absolute(snap_path, shot_dir.path_join("03_photo_mode_captured_clean.png"))
	_check(ws._audio.get_last_cue() == "photo_shutter", "Photo Mode snapshot plays shutter audio cue")

	var studio_fov: float = CamScript.PORTRAITS[11].x
	ws._photo_mode._fov_reset_btn.pressed.emit()
	_check(ws._photo_mode._fov_reset_btn.text == "%d°" % studio_fov and is_equal_approx(cam.get_effective_fov(), studio_fov),
			"Photo Mode reset restores the Freestyle 5 lens shown on the button")
	ws._photo_mode.set_fov(54.0)
	# Exercise exit independently of the reset button.
	ws.set_photo_mode_active(false)
	await _wait_frames(6)
	_check(not ws.is_photo_mode_active() and ws._hud_margin.visible, "Photo Mode exit restores Workshop HUD")
	_check(absf(cam.get_effective_fov() - studio_fov) < 0.5, "Photo Mode exit restores the model lens")
	_check(env.get_photo_backdrop() == "env", "Photo Mode exit clears backdrop override back to Workshop scene")

	ws.queue_free()
	await _wait_frames(6)

	# ==================================================================
	# 9. MOBILE SAFE AREA VERIFICATION FOR STAGE 8 CONTROLS (1280x590 iPhone Notch)
	# ==================================================================
	Global.menu_settings["workshop_force_volt_preview"] = true
	var phone := SubViewport.new()
	phone.size = Vector2i(1280, 590)
	phone.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(phone)
	var mob := TestSafeWorkshopS8.new()
	phone.add_child(mob)
	await _wait_frames(8)
	mob.refresh_safe_area()
	mob.set_drawers_open(false, false, false)
	await _wait_frames(4)
	var msz := mob.get_viewport_rect().size
	var safe_l := msz.x * 0.068
	var safe_b := msz.y * 0.05
	var safe_rect := Rect2(safe_l, 0.0, msz.x - safe_l, msz.y - safe_b)
	_check(_check_controls_inside_safe(mob._hud_margin, safe_rect, "stage8_mobile_closed"),
			"All Stage 8 Top Bar & Camera Strip buttons stay strictly inside mobile Safe Area")
	await _check_drawer_callouts(mob)
	if render_shots:
		mob._on_category_selected("quick")
		mob.set_drawers_open(false, true, false)
		await _wait_frames(6)
		await _capture_viewport(phone, shot_dir, "10_quick_studio_mobile_safe.png")
	phone.queue_free()
	await _wait_frames(4)

	# Cleanup & restore original settings
	Global.menu_settings["workshop_force_volt_preview"] = orig_volt
	Global.menu_settings["workshop_env_style"] = orig_env_style
	Graphics.apply_quality_preset(orig_quality)
	CustomizationScript.clear_active_config(11)
	FavoritesScript.clear_all()
	CustomizationScript.release_workshop_ui_caches(true)

	print("[WORKSHOP-S8-QA] COMPLETE failures=%d" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)
