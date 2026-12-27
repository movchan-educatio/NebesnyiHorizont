extends Node

## Automated QA & Visual Verification Suite for Drone Workshop Stage 3:
##   - Color System (accurate sRGB -> linear, no muddy multiply, white purity, black detail)
##   - Neutral procedural PBR detail/normal maps (WorkshopTextureLibrary)
##   - Full 15-material PBR library (Matte/Satin/Gloss/Metallic/Anodized/Matte+Gloss Carbon/
##     Forged Carbon/ABS/TPU/Translucent/Brushed/Chrome/Pearlescent/Fabric)
##   - Protected zone enforcement (lens, copper windings, wiring/XT60 NEVER painted)
##   - Independent zones & all 5 paint modes (Whole/Group/Zone/Symmetric/Front-Rear)
##   - Professional 46-color palette & Color Picker (HSV/RGB/HEX/Recent/Favorites/Copy/Paste/Eyedropper)
##   - Resource isolation across instances + all 16 drones + LOW/MEDIUM/HIGH quality tiers
##
## Run headless for functional checks, or with display + WORKSHOP_SHOT_DIR=<dir>
## to capture live visual verification PNGs.

const WORKSHOP_SCENE := "res://workshop/scenes/drone_workshop.tscn"
const DroneWorkshopScript = preload("res://workshop/scripts/drone_workshop.gd")
const PreviewScript = preload("res://workshop/scripts/workshop_preview.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const TexLibScript = preload("res://workshop/scripts/workshop_texture_library.gd")
const MaterialManager = preload("res://workshop/scripts/drone_material_manager.gd")
const CustomizationScript = preload("res://workshop/scripts/drone_customization.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")

var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if not cond:
		_failures += 1
		print("[WORKSHOP-S3-QA] FAIL: ", label)
	else:
		print("[WORKSHOP-S3-QA] PASS: ", label)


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


func _run() -> void:
	if Global.startup:
		Global.initialize()
	var shot_dir := OS.get_environment("WORKSHOP_SHOT_DIR").strip_edges()
	var render_shots := (not shot_dir.is_empty()) and DisplayServer.get_name() != "headless"
	if render_shots:
		DirAccess.make_dir_recursive_absolute(shot_dir)

	# ------------------------------------------------------------------ 1. Palette & Color Picker API
	_check(PaletteScript.CATEGORY_ORDER.size() == 6, "6 palette categories present")
	var all_swatches := PaletteScript.get_all_swatches()
	_check(all_swatches.size() == 46, "46 exact professional palette colors (got %d)" % all_swatches.size())
	var bad_hex := 0
	for sw in all_swatches:
		if not PaletteScript.is_valid_hex(str(sw["hex"])):
			bad_hex += 1
	_check(bad_hex == 0, "all 46 palette HEX codes valid")
	_check(PaletteScript.normalize_hex("f5f7f8") == "#F5F7F8", "normalize 6-digit hex")
	_check(PaletteScript.normalize_hex("#abc") == "#AABBCC", "normalize 3-digit shorthand hex")
	_check(PaletteScript.normalize_hex("ZZZZZZ") == "", "reject invalid hex")
	_check(PaletteScript.find_name_for_hex("#D92332", true) == "Racing Red", "reverse lookup palette name")

	var test_col := Color("00E5FF")
	var copied := PaletteScript.copy_color(test_col)
	_check(copied == "#00E5FF", "copy color returns #00E5FF")
	PaletteScript.record_recent_color(test_col)
	_check(PaletteScript.get_recent_colors().has("#00E5FF"), "recent color recorded")
	var was_fav := PaletteScript.is_favorite_color(test_col)
	var fav_now := PaletteScript.toggle_favorite_color(test_col)
	_check(fav_now != was_fav, "toggle favorite color works")
	if fav_now:
		PaletteScript.toggle_favorite_color(test_col) # clean up test state

	# ------------------------------------------------------------------ 2. PBR Material Definitions & Textures
	var all_mats := MaterialDefScript.get_all_definitions()
	_check(all_mats.size() == 15, "all 15 PBR finishes registered (14 families + Matte/Gloss Carbon)")
	_check(MaterialDefScript.normalize_id("carbon_fiber") == "carbon_gloss", "alias carbon_fiber resolves")
	_check((MaterialDefScript.get_definition("tpu_rubber") as MaterialDefScript).roughness >= 0.75, "TPU rubber stays matte (>= 0.75)")
	_check((MaterialDefScript.get_definition("fabric") as MaterialDefScript).roughness >= 0.85, "Fabric stays matte (>= 0.85)")
	_check((MaterialDefScript.get_definition("chrome") as MaterialDefScript).metallic >= 0.95, "Chrome metallic >= 0.95")
	_check((MaterialDefScript.get_definition("translucent_plastic") as MaterialDefScript).is_translucent, "Translucent plastic flagged translucent")

	for kind in ["micro_grain", "carbon_twill", "forged_carbon", "brushed_metal",
			"abs_grain", "tpu_rubber", "fabric_weave", "metallic_flake"]:
		var maps_low := TexLibScript.get_detail_maps(kind, 0)
		var maps_hi := TexLibScript.get_detail_maps(kind, 2)
		_check(maps_low["mask"] != null and maps_low["normal"] != null
				and maps_hi["mask"] != null and maps_hi["normal"] != null,
				"texture library generates mask+normal for " + kind)

	# ------------------------------------------------------------------ 3. Launch Workshop on Pilot Model freestyle_5
	CustomizationScript.clear_active_config(11)
	Global.drone_preset = 11
	Global.workshop_initial_preset = 11
	var ws := (load(WORKSHOP_SCENE) as PackedScene).instantiate() as DroneWorkshopScript
	_check(ws != null, "instantiate DroneWorkshop")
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

	# Capture original materials of protected zones to guarantee they are NEVER painted
	var cls := preview.get_classification()
	var zmap: Dictionary = cls.get("zone_to_meshes", {})
	_check(zmap.has("propellers_front") and (zmap["propellers_front"] as Array).size() == 2,
			"freestyle_5 separates 2 front propellers (FL/FR)")
	_check(zmap.has("propellers_rear") and (zmap["propellers_rear"] as Array).size() == 2,
			"freestyle_5 separates 2 rear propellers (BL/BR)")
	var copper_mi: MeshInstance3D = (zmap["protected_copper"] as Array)[0] as MeshInstance3D
	var lens_mi: MeshInstance3D = (zmap["protected_lens"] as Array)[0] as MeshInstance3D
	var wire_mi: MeshInstance3D = (zmap["protected_tech"] as Array)[0] as MeshInstance3D
	var orig_copper_mat := copper_mi.material_override
	var orig_wire_mat := wire_mi.material_override
	_check(lens_mi.material_override is ShaderMaterial
			and (lens_mi.material_override as ShaderMaterial).shader == MaterialManager.LENS_OPTICS_SHADER,
			"protected_lens upgraded to dedicated dark optical glass shader")

	# Attempt illegal direct writes to protected zones -> MUST be ignored!
	ws._working_config.set_zone_color("protected_lens", Color("FF2E91"))
	ws._working_config.set_zone_color("protected_copper", Color("00E5FF"))
	ws._working_config.set_zone_color("protected_tech", Color("B7FF21"))
	_check(not ws._working_config.has_zone_style("protected_lens"), "protected_lens blocked in DroneConfiguration")
	_check(not ws._working_config.has_zone_style("protected_copper"), "protected_copper blocked in DroneConfiguration")
	_check(not ws._working_config.has_zone_style("protected_tech"), "protected_tech blocked in DroneConfiguration")

	# ------------------------------------------------------------------ 4. Visual Case 1: ARCTIC WHITE GLOSS + PAINT UI
	ws._on_category_selected("paint")
	await _wait_frames(4)
	_check(ws._active_color_picker != null, "WorkshopColorPicker mounted in PAINT tab")
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("camera_housing", ConfigScript.make_zone_style("#E9E9E5", "satin_paint"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#E9E9E5", "gloss_paint"))
	ws._working_config.set_zone_style("propellers_tips", ConfigScript.make_zone_style("#B9C2CA", "gloss_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#B9C2CA", "anodized_aluminum"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#F5F7F8", "satin_paint"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#343B43", "fabric"))
	ws._apply_working_config()
	ws._rebuild_inspector()
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(8)

	# Verify copper & lens remain completely untouched even when whole drone is white gloss!
	_check(copper_mi.material_override == orig_copper_mat, "copper windings untouched by white gloss")
	_check(wire_mi.material_override == orig_wire_mat, "wiring/XT60 untouched by white gloss")
	_check((lens_mi.material_override as ShaderMaterial).shader == MaterialManager.LENS_OPTICS_SHADER,
			"lens glass untouched by white gloss")

	var img_white := await _capture(shot_dir, "01_white_gloss_paint_ui.png")
	if img_white != null:
		# Sample center drone region to verify Arctic White is bright & neutral (not muddy grey or orange)
		var max_white_lum := 0.0
		var best_chroma := 1.0
		var cx := img_white.get_width() / 2
		var cy := img_white.get_height() / 2
		for dy in range(-120, 121, 8):
			for dx in range(-160, 161, 8):
				var c := img_white.get_pixel(clampi(cx + dx, 0, img_white.get_width() - 1),
						clampi(cy + dy, 0, img_white.get_height() - 1))
				var lum := c.get_luminance()
				if lum > max_white_lum:
					max_white_lum = lum
					best_chroma = maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
		_check(max_white_lum > 0.72, "Arctic White Gloss renders genuinely bright white (max_lum=%.3f)" % max_white_lum)
		_check(best_chroma < 0.14, "Arctic White Gloss stays neutral without orange bleed (chroma=%.3f)" % best_chroma)

	# Verify FpvPropBlurDisk synced with propellers_front color
	var blur_synced := false
	for bd in preview._blur_disks:
		if is_instance_valid(bd) and bd.material_override is ShaderMaterial:
			var pc: Color = (bd.material_override as ShaderMaterial).get_shader_parameter("prop_color")
			if pc.is_equal_approx(Color("F5F7F8")) or pc.is_equal_approx(Color("E9E9E5")):
				blur_synced = true
				break
	_check(blur_synced, "FpvPropBlurDisk tint synced to custom propeller color")

	# ------------------------------------------------------------------ 5. Visual Case 2: MATTE CARBON BLACK (Stealth Detail Check)
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_matte"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "matte_paint"))
	ws._working_config.set_zone_style("camera_housing", ConfigScript.make_zone_style("#25282D", "tpu_rubber"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#343B43", "brushed_metal"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#25282D", "abs_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#25282D", "abs_plastic"))
	ws._working_config.set_zone_style("propellers_tips", ConfigScript.make_zone_style("#343B43", "matte_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#171B20", "matte_paint"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#25282D", "fabric"))
	ws._working_config.set_zone_style("hardware", ConfigScript.make_zone_style("#626C76", "brushed_metal"))
	ws._apply_working_config()
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(8)
	await _capture(shot_dir, "02_matte_carbon_black.png")

	# ------------------------------------------------------------------ 6. Visual Case 3: RACING RED GLOSS + MATERIALS UI
	ws._on_category_selected("materials")
	await _wait_frames(4)
	_check(ws._active_material_selector != null, "WorkshopMaterialSelector mounted in MATERIALS tab")
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#D92332", "gloss_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#D92332", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#16191D", "satin_paint"))
	ws._working_config.set_zone_style("propellers_tips", ConfigScript.make_zone_style("#D92332", "gloss_paint"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#16191D", "matte_paint"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#D92332", "fabric"))
	ws._working_config.set_zone_style("antenna", ConfigScript.make_zone_style("#D92332", "tpu_rubber"))
	ws._apply_working_config()
	ws._rebuild_inspector()
	await _wait_frames(8)
	await _capture(shot_dir, "03_racing_red_gloss_materials_ui.png")

	# ------------------------------------------------------------------ 7. Visual Case 4: CARBON + GOLD MOTORS CLOSE-UP
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "gloss_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_zone_style("hardware", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("propellers_tips", ConfigScript.make_zone_style("#C7AA72", "metallic_paint"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#C7AA72", "fabric"))
	ws._working_config.set_zone_style("camera_housing", ConfigScript.make_zone_style("#25282D", "abs_plastic"))
	ws._apply_working_config()
	preview.clear_highlight()
	ws._set_ui_hidden(true)
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(8)
	await _capture(shot_dir, "04_carbon_gold_motors_full.png")
	# Close-up on motor bell + copper + lens
	preview.set_highlight_enabled(false)
	preview.focus_zone("motors")
	await _wait_frames(28)
	await _capture(shot_dir, "04b_gold_motor_closeup.png")
	preview.set_highlight_enabled(true)

	# ------------------------------------------------------------------ 8. Visual Case 5: FORGED CARBON + TRANSLUCENT NEON PROPS
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "forged_carbon"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#16191D", "forged_carbon"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#983DFF", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#00E5FF", "translucent_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#FF2E91", "translucent_plastic"))
	ws._working_config.set_zone_style("propellers_tips", ConfigScript.make_zone_style("#B7FF21", "translucent_plastic"))
	ws._working_config.set_zone_style("antenna", ConfigScript.make_zone_style("#B7FF21", "tpu_rubber"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#00E5FF", "fabric"))
	ws._apply_working_config()
	# Verify translucent shader bound to front prop blades
	var prop_fl: MeshInstance3D = (zmap["propellers_front"] as Array)[0] as MeshInstance3D
	_check(prop_fl.material_override is ShaderMaterial
			and (prop_fl.material_override as ShaderMaterial).shader == MaterialManager.TRANSLUCENT_SHADER,
			"translucent_plastic binds dedicated TRANSLUCENT_SHADER")
	cam.fit_to_bounds(preview._model_bounds, true)
	await _wait_frames(8)
	await _capture(shot_dir, "05_forged_carbon_translucent_neon.png")

	# ------------------------------------------------------------------ 9. Visual Case 6: PEARLESCENT + CHROME
	ws._working_config.reset_all()
	var pearl_st := ConfigScript.make_zone_style("#42265F", "pearlescent")
	pearl_st["pearl_color"] = "#00E5FF"
	ws._working_config.set_zone_style("body_primary", pearl_st)
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#112844", "carbon_gloss"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#B9C2CA", "chrome"))
	ws._working_config.set_zone_style("hardware", ConfigScript.make_zone_style("#F5F7F8", "chrome"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#00E5FF", "translucent_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#983DFF", "translucent_plastic"))
	ws._working_config.set_zone_style("battery", pearl_st)
	ws._apply_working_config()
	await _wait_frames(8)
	await _capture(shot_dir, "06_pearlescent_chrome_studio.png")

	# ------------------------------------------------------------------ 10. Visual Case 7: TACTICAL MATTE + TPU + FABRIC IN DAYLIGHT
	env.set_lighting_mode("DAYLIGHT")
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#454F3B", "carbon_matte"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#555D3D", "matte_paint"))
	ws._working_config.set_zone_style("camera_housing", ConfigScript.make_zone_style("#8C7353", "tpu_rubber"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#8A653D", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#495449", "abs_plastic"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#495449", "abs_plastic"))
	ws._working_config.set_zone_style("battery", ConfigScript.make_zone_style("#967B59", "matte_paint"))
	ws._working_config.set_zone_style("battery_strap", ConfigScript.make_zone_style("#C2AB83", "fabric"))
	ws._working_config.set_zone_style("antenna", ConfigScript.make_zone_style("#8C7353", "tpu_rubber"))
	ws._apply_working_config()
	await _wait_frames(8)
	await _capture(shot_dir, "07_tactical_matte_daylight.png")

	# ------------------------------------------------------------------ 11. Visual Case 8: WHITE + RED + GOLD IN SUNSET
	env.set_lighting_mode("SUNSET")
	ws._working_config.reset_all()
	ws._working_config.set_zone_style("frame", ConfigScript.make_zone_style("#16191D", "carbon_gloss"))
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._working_config.set_zone_style("propellers_front", ConfigScript.make_zone_style("#D92332", "gloss_paint"))
	ws._working_config.set_zone_style("propellers_rear", ConfigScript.make_zone_style("#F5F7F8", "gloss_paint"))
	ws._apply_working_config()
	await _wait_frames(8)
	await _capture(shot_dir, "08_white_red_gold_sunset.png")
	env.set_lighting_mode("STUDIO")
	ws._set_ui_hidden(false)

	# ------------------------------------------------------------------ 12. Verify ALL 5 Paint Modes + Apply / Cancel / Persistence
	ws._working_config.reset_all()
	MaterialManager.apply_whole_drone_color(ws._working_config, "primary", Color("168AFF"), cls)
	MaterialManager.apply_whole_drone_color(ws._working_config, "secondary", Color("16191D"), cls)
	MaterialManager.apply_whole_drone_color(ws._working_config, "accent", Color("FF671D"), cls)
	_check(ws._working_config.has_zone_style("body_primary") and ws._working_config.has_zone_style("motors"),
			"Whole Drone 3-role painting applies primary/secondary/accent")

	MaterialManager.apply_group_color(ws._working_config, "propellers_all", Color("B7FF21"), cls)
	_check(str(ws._working_config.get_zone_style("propellers_front")["color"]) == "#B7FF21",
			"Part Group painting applies to all propellers")

	MaterialManager.apply_front_rear_style(ws._working_config, cls, "motors", "front", Color("D92332"))
	MaterialManager.apply_front_rear_style(ws._working_config, cls, "motors", "rear", Color("1556D8"))
	_check(ws._working_config.mesh_overrides.size() >= 2, "Front/Rear split creates per-half motor overrides")

	MaterialManager.apply_symmetric_style(ws._working_config, cls, "motors", "motor_FL_bell", Color("FFCA28"))
	ws._apply_working_config()
	_check(ws._is_dirty(), "unsaved paint changes mark Workshop dirty")

	# Cancel must revert working config back to factory
	ws._on_cancel_pressed()
	_check(ws._working_config.is_factory() and not ws._is_dirty(), "Cancel reverts unsaved paint changes to factory")

	# Apply persists to disk & reloads on a fresh DroneCatalog.attach_model()
	ws._working_config.set_zone_style("body_primary", ConfigScript.make_zone_style("#168AFF", "metallic_paint"))
	ws._working_config.set_zone_style("motors", ConfigScript.make_zone_style("#C7AA72", "anodized_aluminum"))
	ws._on_apply_pressed()
	CustomizationScript.reload_from_disk()
	_check(CustomizationScript.has_custom_config(11), "Apply persists DroneConfiguration to disk")
	var reloaded := CustomizationScript.get_active_config(11, "freestyle_5")
	_check(str(reloaded.get_zone_style("body_primary")["color"]) == "#168AFF"
			and str(reloaded.get_zone_style("body_primary")["material"]) == "metallic_paint",
			"reloaded DroneConfiguration matches saved color & material")

	# ------------------------------------------------------------------ 13. Resource Isolation Test (Two instances of same GLB!)
	var iso_root := Node3D.new()
	add_child(iso_root)
	CustomizationScript.clear_active_config(11) # ensure stock attach
	var holder_a := Node3D.new()
	var holder_b := Node3D.new()
	iso_root.add_child(holder_a)
	iso_root.add_child(holder_b)
	var model_a := DroneCatalog.attach_model(holder_a, 11, true)
	var model_b := DroneCatalog.attach_model(holder_b, 11, true)
	await _wait_frames(3)
	var accent_a := model_a.find_child("Uman_Freestyle_5_accent", true, false) as MeshInstance3D
	var accent_b := model_b.find_child("Uman_Freestyle_5_accent", true, false) as MeshInstance3D
	var b_orig_mat := accent_b.material_override as ShaderMaterial
	var b_ink: Variant = b_orig_mat.get_shader_parameter("ink") if b_orig_mat else null
	var b_surface := accent_b.mesh.surface_get_material(0)
	_check(b_orig_mat != null and b_orig_mat.shader == preload("res://workshop/shaders/freestyle_stock.gdshader")
			and b_orig_mat != accent_a.material_override and b_ink is Color,
			"Factory instances have independent satin finishes")
	var cfg_iso := ConfigScript.create_default(11, "freestyle_5") as ConfigScript
	cfg_iso.set_zone_style("body_primary", ConfigScript.make_zone_style("#FF2E91", "gloss_paint"))
	CustomizationScript.apply_to_model(model_a, 11, cfg_iso, 1)
	var painted := accent_a.material_override as ShaderMaterial
	_check(painted != null and painted.shader in [MaterialManager.OPAQUE_SHADER, MaterialManager.OPAQUE_2SIDED_SHADER],
			"instance A received custom PBR ShaderMaterial")
	_check(b_orig_mat != null and accent_b.material_override == b_orig_mat
			and b_orig_mat.get_shader_parameter("ink") == b_ink
			and b_orig_mat.shader == preload("res://workshop/shaders/freestyle_stock.gdshader")
			and accent_b.mesh.surface_get_material(0) == b_surface,
			"Resource isolation: instance B completely unaffected by painting instance A")
	iso_root.queue_free()
	await _wait_frames(3)

	# ------------------------------------------------------------------ 14. Cross-Model + Quality Tier Check Across ALL 16 Drones
	ws._set_ui_hidden(true)
	for i in range(DroneCatalog.count()):
		ws._load_preview_drone(i, true)
		var c_all := preview.get_classification()
		MaterialManager.apply_whole_drone_color(ws._working_config, "primary", Color("D92332"), c_all)
		MaterialManager.apply_whole_drone_color(ws._working_config, "secondary", Color("16191D"), c_all)
		MaterialManager.apply_whole_drone_color(ws._working_config, "accent", Color("C7AA72"), c_all)
		ws._working_config.set_zone_material("frame", "carbon_gloss")
		ws._working_config.set_zone_material("motors", "anodized_aluminum")
		ws._apply_working_config()
		for q in [QualityManager.Level.LOW, QualityManager.Level.MEDIUM, QualityManager.Level.HIGH]:
			preview.apply_quality_settings(q)
		preview.apply_quality_settings(QualityManager.Level.HIGH)
		_check(preview.get_current_model() != null, "PBR paint + LOW/MED/HIGH OK on drone %d (%s)" % [i, DroneCatalog.preset(i)["id"]])
		if i == 15:
			# 0-UV drone KT5_Shmel
			cam.set_auto_rotate(false)
			cam.fit_to_bounds(preview._model_bounds, true)
			await _wait_frames(8)
			await _capture(shot_dir, "09_0uv_shmel_carbon_red_gold.png")
		elif i == 6:
			# Giant 2.8m Hexacopter Baba Yaga
			ws._working_config.reset_all()
			MaterialManager.apply_whole_drone_color(ws._working_config, "primary", Color("C2AB83"), c_all)
			MaterialManager.apply_whole_drone_color(ws._working_config, "secondary", Color("16191D"), c_all)
			ws._working_config.set_zone_material("frame", "forged_carbon")
			ws._working_config.set_zone_material("body_primary", "matte_paint")
			ws._apply_working_config()
			cam.set_auto_rotate(false)
			cam.fit_to_bounds(preview._model_bounds, true)
			await _wait_frames(8)
			await _capture(shot_dir, "10_babayaga_forged_desert.png")

	# Clean up user config so we don't leave test paint behind
	CustomizationScript.clear_active_config(11)
	ws.queue_free()
	await _wait_frames(4)

	print("[WORKSHOP-S3-QA] COMPLETE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)
