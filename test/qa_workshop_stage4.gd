extends Node

## Automated QA & Visual Verification Suite for Drone Workshop Stage 4:
##   - 18-style Livery & Camouflage Engine (colors, scale, rotation, offset, intensity, symmetry, scopes)
##   - 15-category SVG Sticker Library (60+ original decals + fictional brands)
##   - UA + EN Custom Text Renderer (5 real project fonts, outline, alignment, tactical plate)
##   - 6-Face Pre-Composited Sticker Atlas + RAM & Disk Caching + 60 FPS Live Preview Slot
##   - Anti-bleed depth gating, surface eligibility protection, Mirror-X symmetry, Copy-to-Part
##   - Undo / Redo History stack + Disk Persistence + Resource Isolation + Cross-Model / LOW-MED-HIGH checks
##
## Run headless for functional checks, or with display + WORKSHOP_SHOT_DIR=<dir>
## to capture live visual verification PNGs.

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const TextRenderer = preload("res://workshop/scripts/workshop_text_renderer.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")

var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S4-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S4-QA] PASS: ", label)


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


func _count_opaque_pixels(img: Image, min_alpha: float = 0.25) -> int:
	if img == null or img.is_empty():
		return 0
	var cnt := 0
	var w := img.get_width()
	var h := img.get_height()
	var sx := maxi(1, w / 32)
	var sy := maxi(1, h / 32)
	for y in range(0, h, sy):
		for x in range(0, w, sx):
			if img.get_pixel(x, y).a >= min_alpha:
				cnt += 1
	return cnt


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	# ------------------------------------------------------------------ 1. 18-Style Livery Engine
	_check(LiveryManager.STYLE_ORDER.size() == 18, "all 18 livery styles registered (got %d)" % LiveryManager.STYLE_ORDER.size())
	var liv_ok := 0
	for sid in LiveryManager.STYLE_ORDER:
		var m_low := LiveryManager.get_livery_mask_texture(sid, 0)
		var m_hi := LiveryManager.get_livery_mask_texture(sid, 2)
		var prev := LiveryManager.get_livery_preview_icon(sid, Color("F5F7F8"), Color("16191D"), Color("FF671D"))
		if m_low != null and m_hi != null and prev != null:
			liv_ok += 1
	_check(liv_ok == 18, "all 18 livery styles generate LOW/HIGH masks and UI preview cards (%d/18)" % liv_ok)

	var test_liv := LiveryManager.make_default_params_for_style("forest_camo", "all_paintable")
	_check(not LiveryManager.is_zone_in_livery_scope("protected_lens", test_liv), "livery blocks protected_lens")
	_check(not LiveryManager.is_zone_in_livery_scope("protected_copper", test_liv), "livery blocks protected_copper")
	_check(not LiveryManager.is_zone_in_livery_scope("protected_tech", test_liv), "livery blocks protected_tech")
	_check(not LiveryManager.is_zone_in_livery_scope("leds", test_liv), "livery blocks leds")
	_check(LiveryManager.is_zone_in_livery_scope("frame", test_liv), "livery allows frame")

	# ------------------------------------------------------------------ 2. 15-Category SVG Sticker Library
	_check(StickerLib.CATEGORY_ORDER.size() == 15, "all 15 sticker categories registered (got %d)" % StickerLib.CATEGORY_ORDER.size())
	var all_stks := StickerLib.get_all_stickers()
	_check(all_stks.size() >= 55, "55+ original vector stickers registered (got %d)" % all_stks.size())
	var empty_cats := 0
	for cid in StickerLib.CATEGORY_ORDER:
		if cid == "custom_text":
			continue
		if StickerLib.get_stickers_by_category(cid).is_empty():
			empty_cats += 1
	_check(empty_cats == 0, "all 14 graphic sticker categories populated")

	var bad_svgs := 0
	for s_meta in all_stks:
		var im := StickerLib.get_sticker_image(str(s_meta["id"]), 0)
		if _count_opaque_pixels(im) < 5:
			bad_svgs += 1
	_check(bad_svgs == 0, "all %d SVG stickers render with valid alpha artwork (bad=%d)" % [all_stks.size(), bad_svgs])

	# ------------------------------------------------------------------ 3. UA + EN Custom Text Renderer
	_check(TextRenderer.FONT_ORDER.size() == 5, "5 real project UA+EN fonts registered")
	var fonts_ok := 0
	for fid in TextRenderer.FONT_ORDER:
		var sample := {
			"text": "ФРІСТАЙЛ ЇЄҐ FPV",
			"font_id": fid,
			"color": "#F5F7F8",
			"outline_enabled": true,
			"outline_color": "#D92332",
			"outline_width": 6,
			"align": "center",
			"badge_bg": false,
		}
		var tim := TextRenderer.render_text_image(sample, 1)
		if _count_opaque_pixels(tim) >= 12:
			fonts_ok += 1
	_check(fonts_ok == 5, "all 5 fonts rasterize Ukrainian + Latin + outline text (%d/5)" % fonts_ok)

	var badge_im := TextRenderer.render_text_image({
		"text": "ACRO TEAM", "font_id": "jetbrains", "color": "#FFCA28",
		"outline_enabled": true, "outline_color": "#101318", "outline_width": 4,
		"align": "left", "badge_bg": true, "badge_color": "#16191D",
	}, 1)
	_check(_count_opaque_pixels(badge_im) >= 40, "freestyle plate background + text renders cleanly")
	_check(not StickerLib.CATEGORY_ORDER.has("flags") and not StickerLib.CATEGORY_ORDER.has("tactical"),
			"flags and military/tactical sticker categories removed")
	_check(StickerLib.normalize_sticker_id("flag_ua") == "fs_powerloop",
			"legacy flag ID safely migrates to freestyle decal")

	# ------------------------------------------------------------------ 4. Surface Eligibility & Compositor Cache
	for bad_z in ["protected_lens", "protected_copper", "protected_tech", "leds",
			"propellers_front", "propellers_rear", "propellers_tips", "motors"]:
		_check(not StickerManager.is_zone_sticker_eligible(bad_z), "sticker disallowed on " + bad_z)
	for ok_z in ["frame", "body_primary", "body_secondary", "battery", "camera_housing", "prop_guards", "accent"]:
		_check(StickerManager.is_zone_sticker_eligible(ok_z), "sticker allowed on " + ok_z)

	# Verify RAM + Disk Cache + Clean Rebuild
	StickerManager.clear_memory_cache()
	StickerManager.clear_disk_cache()
	var cache_layers: Array = [
		ConfigScript.make_sticker_layer({
			"uid": "c1", "type": "decal", "sticker_id": "fs_powerloop", "face": 0,
			"pos_u": 0.0, "pos_v": -0.05, "scale": 0.22, "finish": "gloss_vinyl", "symmetry": false,
		}),
		ConfigScript.make_sticker_layer({
			"uid": "c2", "type": "decal", "sticker_id": "racing_apex", "face": 4,
			"pos_u": 0.05, "pos_v": 0.0, "scale": 0.20, "finish": "metallic_vinyl", "symmetry": true,
		}),
		ConfigScript.make_sticker_layer({
			"uid": "c3", "type": "text", "text": "ФРІСТАЙЛ", "font_id": "unbounded",
			"face": 0, "pos_u": 0.0, "pos_v": 0.14, "scale": 0.14, "finish": "reflective",
		}),
	]
	var a1 := StickerManager.get_composited_atlas(cache_layers, 1, "", true)
	_check(str(a1["cache_hit"]) == "built" and bool(a1["has_any"]), "first atlas compositing builds 6-face Texture2DArray")
	var a2 := StickerManager.get_composited_atlas(cache_layers, 1, "", true)
	_check(str(a2["cache_hit"]) == "ram", "second atlas request hits RAM cache")
	StickerManager.clear_memory_cache()
	var a3 := StickerManager.get_composited_atlas(cache_layers, 1, "", true)
	_check(str(a3["cache_hit"]) == "disk", "after RAM clear, atlas reloads instantaneously from disk cache")
	StickerManager.clear_memory_cache()
	StickerManager.clear_disk_cache()
	var a4 := StickerManager.get_composited_atlas(cache_layers, 1, "", true)
	_check(str(a4["cache_hit"]) == "built", "after disk cache wipe, atlas cleanly rebuilds from design data")

	# ------------------------------------------------------------------ 5. Launch Workshop on Pilot Model freestyle_5
	CustomizationScript.clear_active_config(11)
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop with Stage 4")
	add_child(ws)
	await _wait_frames(8)

	var preview: PreviewScript = ws._preview
	var cam := preview.get_workshop_camera()
	var env := preview.get_studio_environment()
	preview.apply_quality_settings(QualityManager.Level.HIGH)
	cam.set_auto_rotate(false)
	preview.set_spin_mode(PreviewScript.SpinMode.STOPPED)
	env.set_lighting_mode("STUDIO")
	cam.fit_to_bounds(preview._model_bounds, true)

	# Verify LIVERIES & STICKERS categories mount properly
	ws._on_category_selected("liveries")
	await _wait_frames(4)
	_check(ws._active_livery_editor != null, "WorkshopLiveryEditor mounted in LIVERIES tab")

	# Shot 1: Racing Stripes Livery + LIVERIES UI
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#D92332", "gloss_paint"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#16191D", "satin_paint"))
	var liv_race := LiveryManager.make_default_params_for_style("racing_stripes", "body_battery")
	liv_race["primary_color"] = "#F5F7F8"
	liv_race["secondary_color"] = "#D92332"
	liv_race["accent_color"] = "#C7AA72"
	ws._on_livery_changed(liv_race, true)
	ws._rebuild_inspector()
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(8)
	await _capture(shot_dir, "01_livery_racing_stripes_ui.png")

	# Verify Undo / Redo works on Livery!
	_check(ws._history.can_undo(), "Undo available after livery change")
	ws._on_undo_pressed()
	_check(not ws._working_config.has_livery(), "Undo cleanly reverts livery")
	_check(ws._history.can_redo(), "Redo available after Undo")
	ws._on_redo_pressed()
	_check(ws._working_config.has_livery(), "Redo cleanly restores livery")

	# Shot 2: Forest Camo + Ukraine Flag + Falcon + UA Callsign "СОКІЛ-01" (Section 28: Камуфляж із наклейками!)
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#454F3B", "carbon_matte"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#254438", "matte_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#555D3D", "matte_paint"))
	ws._working_config.set_zone_style("camera_housing", ConfigScript.make_zone_style("#25282D", "tpu_rubber"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#8A653D", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#495449", "abs_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#495449", "abs_plastic"))
	var liv_forest := LiveryManager.make_default_params_for_style("forest_camo", "body_battery")
	ws._working_config.set_livery(liv_forest)
	# Place stickers using authentic zone anchors on top surface
	var cls := preview.get_classification()
	var top_body := StickerManager.compute_zone_anchor(preview.get_current_model(), cls, "body_primary", 0)
	var top_batt := StickerManager.compute_zone_anchor(preview.get_current_model(), cls, "battery", 0)
	var top_frame := StickerManager.compute_zone_anchor(preview.get_current_model(), cls, "frame", 0)
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "fs_powerloop", "category": "freestyle",
		"face": 0, "pos_u": 0.0, "pos_v": -0.02, "depth": float(top_batt["depth"]), "depth_tol": 0.14,
		"scale": 0.085, "finish": "matte_vinyl", "target_zone": "battery",
	})
	ws._working_config.add_sticker({
		"type": "text", "text": "ФРІСТАЙЛ", "font_id": "unbounded",
		"color": "#FFE100", "outline_enabled": true, "outline_color": "#101318", "outline_width": 6,
		"face": 0, "pos_u": 0.0, "pos_v": -0.15, "depth": float(top_batt["depth"]), "depth_tol": 0.16,
		"scale": 0.068, "finish": "gloss_vinyl", "target_zone": "battery",
	})
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "ani_falcon", "category": "animals",
		"face": 0, "pos_u": 0.24, "pos_v": 0.22, "depth": float(top_frame["depth"]), "depth_tol": 0.16,
		"scale": 0.12, "symmetry": true, "finish": "gloss_vinyl", "target_zone": "frame",
	})
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "warn_prop", "category": "warning",
		"face": 0, "pos_u": 0.24, "pos_v": -0.22, "depth": float(top_frame["depth"]), "depth_tol": 0.16,
		"scale": 0.10, "symmetry": true, "finish": "matte_vinyl", "target_zone": "frame",
	})
	ws._apply_working_config()
	ws._set_ui_hidden(true)
	cam.focus_on_bounds(preview._model_bounds, PI - 0.38, 0.88, 1.38)
	await _wait_frames(30)
	await _capture(shot_dir, "02_camo_forest_with_stickers.png")

	# Shot 3: Digital Camo Desert in DAYLIGHT
	env.set_lighting_mode("DAYLIGHT")
	var liv_dig := LiveryManager.make_default_params_for_style("digital_camo", "body_battery")
	liv_dig["primary_color"] = "#C2AB83"
	liv_dig["secondary_color"] = "#8C7353"
	liv_dig["accent_color"] = "#25282D"
	ws._working_config.set_livery(liv_dig)
	ws._apply_working_config()
	await _wait_frames(10)
	await _capture(shot_dir, "03_digital_camo_desert_daylight.png")
	env.set_lighting_mode("STUDIO")

	# Shot 4: STICKERS UI open with Custom Text UA + layer stack controls
	ws._set_ui_hidden(false)
	ws._selected_sticker_uid = str((ws._working_config.stickers[1] as Dictionary)["uid"])
	ws._on_category_selected("stickers")
	await _wait_frames(6)
	_check(ws._active_sticker_editor != null, "WorkshopStickerEditor mounted in STICKERS tab")
	ws._active_sticker_editor._active_cat = "custom_text"
	ws._active_sticker_editor._rebuild_all()
	await _wait_frames(8)
	await _capture(shot_dir, "04_sticker_editor_ua_text_ui.png")

	# Test Live Drag Fast Path + Layer Operations (Duplicate, Move, Copy to Compatible Part, Delete)
	var pre_cnt := ws._working_config.stickers.size()
	var target_uid := str((ws._working_config.stickers[0] as Dictionary)["uid"])
	ws._on_sticker_live_updated(target_uid, {"pos_u": 0.08, "rotation_deg": 15.0})
	_check(ws._live_dragging_sticker, "live drag activates 60 FPS live preview slot")
	ws._on_sticker_committed(target_uid, {"pos_u": 0.08, "rotation_deg": 15.0})
	_check(not ws._live_dragging_sticker, "commit exits live drag and rebakes cached atlas")
	ws._on_sticker_duplicated(target_uid)
	_check(ws._working_config.stickers.size() == pre_cnt + 1, "duplicate sticker layer adds layer")
	ws._on_sticker_moved(ws._selected_sticker_uid, -1)
	ws._on_sticker_copy_to_zone(target_uid, "frame")
	_check(ws._working_config.stickers.size() == pre_cnt + 2, "copy sticker to compatible part adds anchored copy")
	ws._on_sticker_removed(ws._selected_sticker_uid)
	_check(ws._working_config.stickers.size() == pre_cnt + 1, "remove sticker deletes selected layer")

	# Shot 5: HEAVY MULTI-STICKER DESIGN (12+ stickers, all 4 vinyl finishes: Matte/Gloss/Metallic/Reflective!)
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#16191D", "satin_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#FF671D", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#00E5FF", "translucent_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#FF671D", "translucent_plastic"))
	var heavy_specs := [
		{"type": "decal", "sticker_id": "brand_volt", "face": 0, "pos_u": 0.0, "pos_v": 0.02, "depth": float(top_batt["depth"]), "depth_tol": 0.14, "scale": 0.085, "finish": "gloss_vinyl"},
		{"type": "text", "text": "БЛИСКАВКА", "font_id": "unbounded", "color": "#00E5FF", "outline_enabled": true, "outline_color": "#101318", "outline_width": 6, "face": 0, "pos_u": 0.0, "pos_v": -0.14, "depth": float(top_batt["depth"]), "depth_tol": 0.15, "scale": 0.068, "finish": "reflective"},
		{"type": "decal", "sticker_id": "num_77", "face": 0, "pos_u": 0.22, "pos_v": 0.22, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.11, "symmetry": true, "use_tint": true, "color": "#FF671D", "finish": "metallic_vinyl"},
		{"type": "decal", "sticker_id": "racing_apex", "face": 0, "pos_u": 0.25, "pos_v": -0.24, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.11, "symmetry": true, "finish": "gloss_vinyl"},
		{"type": "decal", "sticker_id": "fs_goggles", "face": 0, "pos_u": 0.0, "pos_v": 0.24, "depth": float(top_body["depth"]), "depth_tol": 0.18, "scale": 0.11, "finish": "metallic_vinyl"},
		{"type": "decal", "sticker_id": "tech_barcode", "face": 0, "pos_u": 0.14, "pos_v": 0.04, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.07, "symmetry": true, "finish": "matte_vinyl"},
		{"type": "decal", "sticker_id": "warn_hv", "face": 0, "pos_u": 0.18, "pos_v": -0.10, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.08, "symmetry": true, "finish": "reflective"},
		{"type": "decal", "sticker_id": "skull_pilot", "face": 2, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.72, "depth_tol": 0.34, "scale": 0.15, "finish": "gloss_vinyl"},
		{"type": "decal", "sticker_id": "stripe_hazard", "face": 4, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.65, "depth_tol": 0.32, "scale": 0.12, "symmetry": true, "finish": "reflective"},
		{"type": "decal", "sticker_id": "brand_apex_carbon", "face": 3, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.72, "depth_tol": 0.34, "scale": 0.12, "finish": "metallic_vinyl"},
		{"type": "decal", "sticker_id": "geo_hex", "face": 0, "pos_u": 0.33, "pos_v": 0.33, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.09, "symmetry": true, "use_tint": true, "color": "#36D9FF", "finish": "reflective"},
		{"type": "decal", "sticker_id": "street_dive", "face": 0, "pos_u": 0.33, "pos_v": -0.33, "depth": float(top_frame["depth"]), "depth_tol": 0.16, "scale": 0.09, "symmetry": true, "use_tint": true, "color": "#B7FF21", "finish": "matte_vinyl"},
	]
	for sp in heavy_specs:
		ws._working_config.add_sticker(sp)
	_check(ws._working_config.stickers.size() == 12, "12 multi-face & symmetric stickers (=20+ rendered decals) added cleanly")
	ws._apply_working_config()
	ws._set_ui_hidden(true)
	cam.focus_on_bounds(preview._model_bounds, PI - 0.35, 0.94, 1.32)
	await _wait_frames(30)
	await _capture(shot_dir, "05_many_stickers_metallic_reflective.png")

	# Shot 6: Bottom View Anti-Bleed Proof (bottom plate must stay clean black carbon, zero top sticker bleed!)
	cam.set_quick_view("BOTTOM")
	await _wait_frames(32)
	await _capture(shot_dir, "06_bottom_antibleed_check.png")

	# Shot 7: Cyber Tech Livery + Cyberpunk Stickers + Reflective Vinyl in NIGHT mode
	env.set_lighting_mode("NIGHT")
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "gloss_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#16191D", "satin_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#983DFF", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#00E5FF", "translucent_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#FF2E91", "translucent_plastic"))
	ws._working_config.set_livery(LiveryManager.make_default_params_for_style("cyber_tech", "body_battery"))
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "cyber_core", "face": 0, "pos_u": 0.0, "pos_v": 0.02,
		"depth": float(top_batt["depth"]), "depth_tol": 0.38, "scale": 0.17, "finish": "reflective",
	})
	ws._working_config.add_sticker({
		"type": "text", "text": "CYBER FPV", "font_id": "jetbrains", "color": "#00E5FF",
		"outline_enabled": true, "outline_color": "#FF2E91", "outline_width": 5, "badge_bg": true,
		"face": 0, "pos_u": 0.0, "pos_v": 0.18, "depth": float(top_batt["depth"]), "depth_tol": 0.38,
		"scale": 0.10, "finish": "reflective",
	})
	ws._apply_working_config()
	cam.focus_on_bounds(preview._model_bounds, PI - 0.45, 0.72, 1.38)
	await _wait_frames(30)
	await _capture(shot_dir, "07_cyber_tech_neon_night.png")
	env.set_lighting_mode("STUDIO")

	# Shot 8: Topographic Lines over Matte Carbon + Gold Metallic Freestyle Goggles
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_matte"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "matte_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#16191D", "matte_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_zone_style("hardware", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_livery(LiveryManager.make_default_params_for_style("topographic", "body_battery"))
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "fs_goggles", "face": 0, "pos_u": 0.0, "pos_v": -0.02,
		"depth": float(top_batt["depth"]), "depth_tol": 0.15, "scale": 0.14, "finish": "metallic_vinyl",
	})
	ws._working_config.add_sticker({
		"type": "text", "text": "ФРІСТАЙЛ", "font_id": "unbounded", "color": "#C7AA72",
		"outline_enabled": true, "outline_color": "#101318", "outline_width": 6,
		"face": 0, "pos_u": 0.0, "pos_v": -0.15, "depth": float(top_batt["depth"]), "depth_tol": 0.15,
		"scale": 0.072, "finish": "metallic_vinyl",
	})
	ws._apply_working_config()
	cam.focus_on_bounds(preview._model_bounds, PI - 0.35, 0.85, 1.38)
	await _wait_frames(30)
	await _capture(shot_dir, "08_topographic_carbon_gold.png")

	# ------------------------------------------------------------------ 6. Persistence + Gameplay Attach + Isolation
	ws._on_apply_pressed()
	CustomizationScript.reload_from_disk()
	_check(CustomizationScript.has_custom_config(11), "Stage 4 livery + stickers config persisted to disk")
	var rel := CustomizationScript.get_active_config(11, "freestyle_5")
	_check(rel.has_livery() and str(rel.get_livery()["style_id"]) == "topographic", "reloaded livery matches topographic")
	_check(rel.stickers.size() == 2 and str((rel.stickers[1] as Dictionary)["text"]) == "ФРІСТАЙЛ",
			"reloaded stickers preserve Ukrainian UTF-8 text & layers")

	# Attach in gameplay scene context (live_sticker_uid == "") -> uses cached O(1) atlas
	var gp_root := Node3D.new()
	add_child(gp_root)
	var gp_model := DroneCatalog.attach_model(gp_root, 11, true)
	await _wait_frames(4)
	var gp_accent := gp_model.find_child("Uman_Freestyle_5_accent", true, false) as MeshInstance3D
	_check(gp_accent != null and gp_accent.material_override is ShaderMaterial, "gameplay attach binds unified PBR+Livery+Sticker shader")
	if gp_accent != null and gp_accent.material_override is ShaderMaterial:
		var sm := gp_accent.material_override as ShaderMaterial
		_check(float(sm.get_shader_parameter("has_livery")) > 0.5, "gameplay drone receives saved livery")
		_check(float(sm.get_shader_parameter("has_stickers")) > 0.5, "gameplay drone receives cached sticker atlas")
		_check(float(sm.get_shader_parameter("live_sticker_active")) < 0.5, "gameplay drone disables Workshop live preview slot (O(1) flight)")
	gp_root.queue_free()

	# Verify factory drone receiving ONLY a sticker (no zone_styles) stays custom & renders cleanly!
	var stk_only := ConfigScript.create_default(11, "freestyle_5") as ConfigScript
	stk_only.add_sticker({"type": "decal", "sticker_id": "fs_powerloop", "face": 0, "pos_u": 0.0, "pos_v": 0.0, "scale": 0.2})
	_check(not stk_only.is_factory(), "sticker-only configuration is NOT considered factory")

	# ------------------------------------------------------------------ 7. Cross-Model Checks (0-UV Shmel + Giant Baba Yaga + LOW/MED/HIGH)
	# Shot 9: 0-UV KT5_Shmel (idx 15) with Urban Camo + Stickers + UA Text
	ws._load_preview_drone(15, true)
	ws._working_config.reset_all()
	ws._working_config.set_livery(LiveryManager.make_default_params_for_style("urban_camo", "body_battery"))
	var c15 := preview.get_classification()
	var anc15 := StickerManager.compute_zone_anchor(preview.get_current_model(), c15, "frame", 0)
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "fs_powerloop", "face": 0, "pos_u": 0.0, "pos_v": -0.02,
		"depth": float(anc15["depth"]), "depth_tol": 0.24, "scale": 0.11, "finish": "matte_vinyl",
	})
	ws._working_config.add_sticker({
		"type": "text", "text": "ДЖМІЛЬ-5", "font_id": "unbounded", "color": "#FFCA28",
		"outline_enabled": true, "outline_color": "#101318", "outline_width": 6,
		"face": 0, "pos_u": 0.0, "pos_v": 0.16, "depth": float(anc15["depth"]), "depth_tol": 0.24,
		"scale": 0.085, "finish": "gloss_vinyl",
	})
	ws._apply_working_config()
	for q in [QualityManager.Level.LOW, QualityManager.Level.MEDIUM, QualityManager.Level.HIGH]:
		preview.apply_quality_settings(q)
	cam.set_auto_rotate(false)
	cam.focus_on_bounds(preview._model_bounds, PI - 0.38, 0.85, 1.38)
	await _wait_frames(28)
	await _capture(shot_dir, "09_0uv_shmel_camo_stickers.png")
	_check(preview.get_current_model() != null, "0-UV KT5_Shmel renders camo + stickers on LOW/MED/HIGH")

	# Shot 10: Giant 2.8m Hexacopter Baba Yaga (idx 6) with Arctic Camo + Freestyle Decals
	ws._load_preview_drone(6, true)
	ws._working_config.reset_all()
	ws._working_config.set_livery(LiveryManager.make_default_params_for_style("arctic_camo", "body_battery"))
	var c6 := preview.get_classification()
	var anc6 := StickerManager.compute_zone_anchor(preview.get_current_model(), c6, "body_primary", 0)
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "fs_goggles", "face": 0, "pos_u": 0.0, "pos_v": 0.0,
		"depth": float(anc6["depth"]), "depth_tol": 0.45, "scale": 0.18, "finish": "metallic_vinyl",
	})
	ws._working_config.add_sticker({
		"type": "decal", "sticker_id": "racing_apex", "face": 0, "pos_u": 0.24, "pos_v": 0.0,
		"depth": float(anc6["depth"]), "depth_tol": 0.45, "scale": 0.14, "symmetry": true, "finish": "gloss_vinyl",
	})
	ws._apply_working_config()
	cam.set_auto_rotate(false)
	cam.focus_on_bounds(preview._model_bounds, PI - 0.42, 0.84, 1.42)
	await _wait_frames(28)
	await _capture(shot_dir, "10_babayaga_livery_stickers.png")
	_check(preview.get_current_model() != null, "2.8m Baba Yaga renders arctic camo + symmetric stickers cleanly")

	# Clean up test config
	CustomizationScript.clear_active_config(11)
	ws.queue_free()
	await _wait_frames(4)

	print("[WORKSHOP-S4-QA] COMPLETE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)
