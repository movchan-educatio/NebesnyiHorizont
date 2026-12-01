extends Node

const MobileMenuScene := preload("res://GUI/mobile/MobileMenu.tscn")
const PromzonaScene := preload("res://sceneries/PromzonaPlavniLevel.tscn")
const InfantryScene := preload("res://sceneries/InfantryDefenseLevel.tscn")
const ExplosionScript := preload("res://combat/explosion.gd")
const DestructionFxScript := preload("res://combat/destruction_fx.gd")
const WeaponFxScript := preload("res://combat/weapon_fx.gd")
const FriendlyVehicleScript := preload("res://combat/fps_bodycam/friendly_combat_vehicle.gd")
const FpsTouchHudScript := preload("res://combat/fps_bodycam/fps_touch_hud.gd")
const CombatTrainingScript := preload("res://scripts/util/combat_training.gd")
const FlightSchoolScript := preload("res://scripts/util/flight_school.gd")
const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")

var _errors: int = 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[BUILD119_QA] PASS ", msg)
	else:
		_errors += 1
		push_error("[BUILD119_QA] FAIL " + msg)


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _wait_physics(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().physics_frame


func _clear_scene(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if get_tree().current_scene == node:
			get_tree().current_scene = self
		node.queue_free()
	await _wait_frames(4)


func _find_preset_by_id(id_str: String) -> int:
	for i in range(DroneCatalog.count()):
		var p: Dictionary = DroneCatalog.preset(i)
		if str(p.get("id", "")) == id_str:
			return i
	return -1


func _run() -> void:
	var capture_dir := OS.get_environment("QA_CAPTURE_DIR").strip_edges()
	if not capture_dir.is_empty():
		await _run_captures(capture_dir)
		get_tree().quit(0)
		return
	await _run_assertions()
	print("[BUILD119_QA] errors=%d" % _errors)
	get_tree().quit(1 if _errors > 0 else 0)


func _run_assertions() -> void:
	HudLayoutManagerScript.reset_all(false)
	var quad5_idx := _find_preset_by_id("quad5")
	_check(quad5_idx >= 0, "Found quad5 preset index=%d" % quad5_idx)

	# ------------------------------------------------------------------
	# CHECK 5: MobileMenu._launch(true) preserves selected «КВАД-5» instead
	# of overwriting with «ГРІМ-7М» (preset 1).
	# ------------------------------------------------------------------
	if quad5_idx >= 0:
		var menu := MobileMenuScene.instantiate()
		get_tree().root.add_child(menu)
		get_tree().current_scene = menu
		await _wait_frames(6)
		Global.drone_preset = quad5_idx
		Global.menu_settings["drone_preset"] = quad5_idx
		Global.menu_settings["drone_weapon"] = "shotgun"
		menu.set("_async_load_active", false)
		menu.set("_handing_off_loading", false)
		menu.call("_launch", true)
		_check(Global.drone_preset == quad5_idx, "MobileMenu._launch(true) preserves selected quad5 instead of overwriting with grim7m (got=%d)" % Global.drone_preset)
		var ml_layer := menu.get("_loading_layer") as CanvasLayer
		if ml_layer != null and is_instance_valid(ml_layer):
			ml_layer.queue_free()
		var g_ov := get_tree().root.get_node_or_null("GlobalLoadingOverlay")
		if g_ov != null and is_instance_valid(g_ov):
			g_ov.queue_free()
		menu.set("_async_load_active", false)
		menu.set("_async_load_path", "")

		# CHECK 8a: FPV HUD preview editor dark backdrop & 150% stick radius cap
		HudLayoutManagerScript.set_global_scale(1.5, false)
		TouchControls.open_layout_editor(true)
		await _wait_frames(4)
		var bdrop := TouchControls.get("_layout_backdrop") as ColorRect
		var preview_r := float(TouchControls.get("_radius"))
		var vp_s := get_viewport().get_visible_rect().size
		_check(bdrop != null and bdrop.visible, "FPV HUD preview editor enables dark dimmed backdrop")
		_check(preview_r <= minf(vp_s.y * 0.20, 200.0) + 0.5, "Preview stick radius capped cleanly at 150 pct scale (r=%.1f vp.y=%.1f)" % [preview_r, vp_s.y])
		TouchControls.call("_on_layout_done_pressed")
		await _wait_frames(3)
		_check(bdrop != null and not bdrop.visible, "FPV HUD preview editor hides dark backdrop on close")
		HudLayoutManagerScript.reset_all(false)
		await _clear_scene(menu)

	# ------------------------------------------------------------------
	# CHECK 1, 2, 3: QUAD-5 + shotgun in Freestyle -> no stuck orange flare,
	# no ПРИЦІЛ / 2× buttons, silent prewarm explosion, and live 150% stick cap
	# ------------------------------------------------------------------
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.drone_preset = quad5_idx
	Global.menu_settings["drone_weapon"] = "shotgun"
	GameSettings.hud_config["input_mode"] = "touch"
	HudLayoutManagerScript.set_global_scale(1.5, false)
	var prom := PromzonaScene.instantiate()
	get_tree().root.add_child(prom)
	get_tree().current_scene = prom
	await _wait_physics(10)

	var flash_node := prom.find_child("VolumetricMuzzleFlash", true, false) as MeshInstance3D
	var flash_light := prom.find_child("MuzzleFlashLight", true, false) as OmniLight3D
	_check(flash_node != null and not flash_node.visible, "Shotgun VolumetricMuzzleFlash is hidden on spawn (no permanent orange flare)")
	_check(flash_light == null or not flash_light.visible, "Shotgun MuzzleFlashLight is hidden on spawn")

	var drop_cam_btn := TouchControls.get("_drop_cam_button") as Button
	var drop_zoom_btn := TouchControls.get("_drop_zoom_button") as Button
	TouchControls.call("_sync_payload_buttons")
	_check(bool(TouchControls.call("_has_mounted_weapon")), "TouchControls detects mounted shotgun in Freestyle")
	_check(drop_cam_btn != null and not drop_cam_btn.visible, "ПРИЦІЛ button hidden on quad5 + mounted shotgun")
	_check(drop_zoom_btn != null and not drop_zoom_btn.visible, "2x zoom button hidden on quad5 + mounted shotgun")
	prom.call("toggle_bomb_drop_camera")
	_check(not bool(prom.call("is_bomb_drop_camera_active")), "BombDropCamera refuses to activate when mounted weapon equipped")

	var live_r := float(TouchControls.get("_radius"))
	var live_vp := get_viewport().get_visible_rect().size
	_check(live_r <= minf(live_vp.y * 0.22, 220.0) + 0.5, "Live stick radius capped at 150 pct scale (r=%.1f vp.y=%.1f)" % [live_r, live_vp.y])

	# Verify respawn keeps muzzle flash hidden
	await prom.call("_respawn_and_rearm")
	await _wait_physics(4)
	flash_node = prom.find_child("VolumetricMuzzleFlash", true, false) as MeshInstance3D
	_check(flash_node != null and not flash_node.visible, "Shotgun VolumetricMuzzleFlash remains hidden after respawn")

	# CHECK 3: Silent Explosion prewarm spawn
	var warm_exp := ExplosionScript.spawn(prom, Vector3(0.0, 10.0, -40.0), 3.0, 0.0, true)
	_check(warm_exp != null and bool(warm_exp.get("silent")), "Explosion.spawn(..., p_silent=true) marks explosion silent")
	await _clear_scene(prom)
	HudLayoutManagerScript.reset_all(false)

	# ------------------------------------------------------------------
	# CHECK 4 & 8b: GRIM-7M in Tutorial / Drop-Cam ground guard + Tutorial auto-restart
	# + FlightSchool / CombatTraining card offset below TopBannerStack
	# ------------------------------------------------------------------
	var grim7m_idx := _find_preset_by_id("grim7m")
	Global.play_mode = Global.PlayMode.TUTORIAL
	Global.combat_training = false
	Global.drone_preset = grim7m_idx
	Global.menu_settings["drone_weapon"] = "none"
	var tut := PromzonaScene.instantiate()
	get_tree().root.add_child(tut)
	get_tree().current_scene = tut
	await _wait_physics(10)

	# Drop cam on ground must be blocked
	tut.call("toggle_bomb_drop_camera")
	_check(not bool(tut.call("is_bomb_drop_camera_active")), "BombDropCamera blocked on ground (prevents PG-7 belly clip)")

	# At 18 m altitude + armed -> activates AND hides belly warhead; lowering to ground auto-deactivates
	var td := tut.get_node_or_null("Drone") as Drone
	var ground_y := float(tut.call("_terrain_height_at", td.global_position.x, td.global_position.z))
	td.freeze = true
	td.global_position = Vector3(td.global_position.x, ground_y + 18.0, td.global_position.z)
	td.flight_controller.request_arm(true)
	await _wait_physics(3)
	tut.call("toggle_bomb_drop_camera")
	await _wait_physics(2)
	_check(bool(tut.call("is_bomb_drop_camera_active")), "BombDropCamera activates in flight at 18m AGL")
	var fpv_pl := tut.get("_fpv_payload") as Node3D
	_check(fpv_pl == null or not fpv_pl.visible, "Belly payload hidden while BombDropCamera is active")
	td.global_position = Vector3(td.global_position.x, ground_y + 0.2, td.global_position.z)
	await _wait_physics(2)
	_check(not bool(tut.call("is_bomb_drop_camera_active")), "BombDropCamera auto-deactivates near ground")

	# Tutorial crash schedules auto-restart
	td.emit_signal("crashed", "INVERTED_ON_GROUND")
	await _wait_frames(3)
	var tut_timer := tut.get("_training_auto_restart_timer") as Timer
	_check(tut_timer != null and not tut_timer.is_stopped(), "Tutorial crash schedules auto-restart timer")

	# Banner / FlightSchool card clearance
	var fs = tut.get("_flight_school")
	if fs != null:
		var card := fs.get("panel_card") as Control
		_check(card != null and card.offset_top >= 118.0, "FlightSchool card sits below TopBannerStack (top=%.1f)" % (card.offset_top if card else -1.0))
	await _clear_scene(tut)

	# CombatTraining card offset check
	var ct := CombatTrainingScript.new()
	var ct_host := Control.new()
	get_tree().root.add_child(ct)
	get_tree().root.add_child(ct_host)
	ct.setup_hud(ct_host)
	var ct_card := ct.get("_card") as Control
	_check(ct_card != null and ct_card.offset_top >= 118.0, "CombatTraining card sits below TopBannerStack (top=%.1f)" % (ct_card.offset_top if ct_card else -1.0))
	ct.queue_free()
	ct_host.queue_free()

	# ------------------------------------------------------------------
	# CHECK 6 & 7: Infantry HUD Editor (FIRE stays visible/independent),
	# TIGR turret overhaul + collision guard + unobstructed GunnerCam +
	# Shotgun hitting EnemyKamikazeDrone at 38m + Heat shader alpha <= 0.65
	# ------------------------------------------------------------------
	Global.menu_settings["selected_map"] = "promzona_plavni"
	Global.menu_settings["infantry_map"] = "promzona_plavni"
	var inf := InfantryScene.instantiate()
	get_tree().root.add_child(inf)
	get_tree().current_scene = inf
	await _wait_physics(16)

	var pl = inf.get("player")
	var veh := inf.get("friendly_vehicle") as CharacterBody3D
	var ihud = inf.get("hud")
	_check(pl != null and veh != null and ihud != null, "Infantry scene initialized player, FriendlyTigr, and HUD")

	if pl != null and veh != null and ihud != null:
		# Enter TIGR
		_check(bool(pl.call("enter_vehicle", veh)), "Player enters FriendlyTigr cleanly")
		var gcam := veh.get("gunner_cam") as Camera3D
		_check(gcam != null and gcam.position.y >= 0.52 and gcam.position.z <= 0.25, "GunnerCamera positioned cleanly above roof hatch (pos=%s)" % str(gcam.position if gcam else Vector3.ZERO))
		var hmats: Variant = veh.get("_heat_mats")
		_check(hmats is Array and (hmats as Array).size() >= 2, "FriendlyTigr attached WeaponFx barrel heat materials (n=%d)" % ((hmats as Array).size() if hmats is Array else -1))

		# Open Infantry HUD editor inside TIGR, drag fps_fire up near top-left, close editor, verify ADS/RELOAD/JUMP unchanged & turret fires safely
		var vp_inf := get_viewport().get_visible_rect().size
		var ads_before := (ihud.call("_ads_center", vp_inf) as Vector2)
		var reload_before := (ihud.call("_reload_rect", vp_inf) as Rect2).get_center()
		ihud.call("open_hud_editor")
		await _wait_frames(3)
		ihud.call("_begin_edit_drag", 0, (ihud.call("_fire_center", vp_inf) as Vector2))
		ihud.call("_move_edit_drag", Vector2(vp_inf.x * 0.35, vp_inf.y * 0.14))
		ihud.call("_end_edit_drag")
		await _wait_frames(2)
		ihud.call("close_hud_editor")
		await _wait_frames(3)
		var fire_after := (ihud.call("_fire_center", vp_inf) as Vector2)
		var ads_after := (ihud.call("_ads_center", vp_inf) as Vector2)
		var reload_after := (ihud.call("_reload_rect", vp_inf) as Rect2).get_center()
		_check(fire_after.x > 0.0 and fire_after.y > 0.0 and fire_after.x < vp_inf.x and fire_after.y < vp_inf.y, "Moved fps_fire button remains inside viewport after closing editor (%s)" % str(fire_after))
		_check(ads_before.distance_to(ads_after) < 1.0 and reload_before.distance_to(reload_after) < 1.0, "Moving fps_fire no longer drags ADS/RELOAD along with it")

		# Fire TIGR turret 6 bursts without crash or errors
		for _s in range(6):
			veh.set("_cooldown", 0.0)
			veh.call("_fire_turret")
			await _wait_physics(2)
		_check(float(veh.get("_turret_heat")) > 0.15, "FriendlyTigr turret heats barrel during fire (heat=%.2f)" % float(veh.get("_turret_heat")))

		# Verify solid wall stops FriendlyTigr hull probe
		var wall_box := StaticBody3D.new()
		wall_box.collision_layer = 1
		var wcs := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(12.0, 6.0, 2.0)
		wcs.shape = wb
		wall_box.add_child(wcs)
		inf.add_child(wall_box)
		var fwd_dir := (-veh.global_transform.basis.z).normalized()
		wall_box.global_position = veh.global_position + fwd_dir * 2.2 + Vector3(0.0, 1.2, 0.0)
		await _wait_physics(3)
		_check(bool(veh.call("_is_hull_blocked", fwd_dir)), "FriendlyTigr hull ray detector stops cleanly before solid wall")
		wall_box.queue_free()

		# Exit TIGR & verify shotgun hits EnemyKamikazeDrone at 38 m cleanly
		pl.call("exit_vehicle")
		await _wait_physics(3)
		var pcam := pl.get("camera") as Camera3D
		var ek := EnemyKamikazeDrone.new()
		ek.hostile = true
		inf.add_child(ek)
		ek.set_physics_process(false)
		ek.global_position = pcam.global_position + (-pcam.global_transform.basis.z).normalized() * 38.0
		await _wait_physics(3)
		pl.call("select_weapon", 0)
		pl.set("_cooldown", 0.0)
		pl.call("_try_fire")
		await _wait_physics(2)
		var ek_hit := (not is_instance_valid(ek)) or ek.health <= 0.0 or ek.phase == EnemyKamikazeDrone.Phase.FALLING or ek.phase == EnemyKamikazeDrone.Phase.DEAD
		_check(ek_hit, "Infantry shotgun reliably downs EnemyKamikazeDrone at 38 m")

	# Heat shader code check & stylebox cache bounded check
	var hsh := WeaponFxScript._get_heat_shader()
	_check(hsh != null and hsh.code.contains("clamp(h * 0.62"), "Barrel heat shader uses subtle forged-steel max alpha 0.62")
	var cache: Variant = ihud.get("_stylebox_cache") if ihud != null else null
	_check(cache is Dictionary and (cache as Dictionary).size() <= 64, "FpsTouchHud _stylebox_cache stays bounded (size=%d)" % ((cache as Dictionary).size() if cache is Dictionary else -1))

	HudLayoutManagerScript.reset_all(false)
	await _clear_scene(inf)


func _save_shot(dir_path: String, filename: String, wait_frames: int = 8) -> void:
	await _wait_frames(wait_frames)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var out_p := dir_path.path_join(filename)
		var err := img.save_png(out_p)
		print("[BUILD119_SHOT] ", out_p, " err=", err)


func _run_captures(dir_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir_path)
	HudLayoutManagerScript.reset_all(false)
	GameSettings.hud_config["input_mode"] = "touch"

	# 1. QUAD-5 + Shotgun at spawn (confirm no orange flare & no ПРИЦІЛ / 2×)
	var quad5_idx := _find_preset_by_id("quad5")
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.drone_preset = quad5_idx
	Global.menu_settings["drone_weapon"] = "shotgun"
	TouchControls.set_enabled(true)
	TouchControls.touch_mode = true
	var prom := PromzonaScene.instantiate()
	get_tree().root.add_child(prom)
	get_tree().current_scene = prom
	await _wait_physics(10)
	TouchControls.call("_sync_payload_buttons")
	await _save_shot(dir_path, "b119_01_quad5_spawn_clean.png", 6)

	# 2. QUAD-5 + Shotgun heated steel + barrel smoke after shots
	var pd := prom.get_node_or_null("Drone") as Drone
	var wc = prom.get_node_or_null("DroneWeaponController")
	if pd != null and wc != null:
		pd.freeze = true
		pd.flight_controller.request_arm(true)
		await _wait_physics(3)
		for _f in range(3):
			wc.set("_cooldown", 0.0)
			wc.call("fire_once")
			await _wait_physics(3)
		await _save_shot(dir_path, "b119_02_quad5_shotgun_heat.png", 4)
	await _clear_scene(prom)

	# 3. FPV HUD preview editor from MobileMenu Settings (dark dimmed backdrop + 150% stick cap)
	var menu := MobileMenuScene.instantiate()
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _wait_frames(8)
	HudLayoutManagerScript.set_global_scale(1.5, false)
	TouchControls.open_layout_editor(true)
	await _save_shot(dir_path, "b119_03_fpv_hud_preview_backdrop.png", 8)
	TouchControls.call("_on_layout_done_pressed")
	HudLayoutManagerScript.reset_all(false)
	await _clear_scene(menu)

	# 4, 5, 6: Infantry mode -> TIGR friendly marker, TIGR 0 deg front & 180 deg rear gunner cam
	Global.menu_settings["selected_map"] = "promzona_plavni"
	Global.menu_settings["infantry_map"] = "promzona_plavni"
	var inf := InfantryScene.instantiate()
	get_tree().root.add_child(inf)
	get_tree().current_scene = inf
	await _wait_physics(16)
	var pl = inf.get("player")
	var veh := inf.get("friendly_vehicle") as CharacterBody3D
	if pl != null and veh != null:
		pl.look_at(veh.global_position + Vector3(0.0, 1.3, 0.0), Vector3.UP)
		await _save_shot(dir_path, "b119_04_infantry_tigr_marker.png", 8)
		pl.call("enter_vehicle", veh)
		await _wait_physics(4)
		for _s in range(8):
			veh.set("_cooldown", 0.0)
			veh.call("_fire_turret")
			await _wait_physics(2)
		await _save_shot(dir_path, "b119_05_tigr_turret_front_heat.png", 4)
		veh.set("_turret_yaw", PI)
		veh.set("_turret_pitch", deg_to_rad(6.0))
		await _wait_physics(4)
		await _save_shot(dir_path, "b119_06_tigr_turret_180_rear.png", 6)
	await _clear_scene(inf)
