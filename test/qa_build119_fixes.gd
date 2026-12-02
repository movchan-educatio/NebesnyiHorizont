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
const DroneWeaponsScript := preload("res://combat/drone_weapons.gd")
const DronePropellerSystemScript := preload("res://scripts/util/DronePropellerSystem.gd")
const TracerScript := preload("res://combat/tracer.gd")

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

	# ------------------------------------------------------------------
	# CHECK 9: Build #119 Full QA Pass (Menu, Settings, HUD Editor Symmetry,
	# Single-Drop Button, ARM/DISARM, PropBlurDisc, ArmFail 0, Reload, TIGR)
	# ------------------------------------------------------------------
	# #28: 12K naming
	var sg_spec: Dictionary = DroneWeaponsScript.get_spec("shotgun")
	_check(str(sg_spec.get("name", "")) == "ДРОБОВИК 12К", "Shotgun weapon label reads ДРОБОВИК 12К")

	# #9, #11, #27: GameSettings integrity & clean telemetry defaults
	GameSettings.hud_config["angle_mode"] = false
	GameSettings.hud_config["acro_mode"] = false
	GameSettings.hud_config["fps"] = 0
	GameSettings.save_hud_config()
	GameSettings.load_hud_config()
	_check(bool(GameSettings.hud_config.get("angle_mode", false)) or bool(GameSettings.hud_config.get("acro_mode", false)),
			"GameSettings enforces at least one active flight mode (angle or acro)")
	_check(int(GameSettings.hud_config.get("fps", -1)) == 0,
			"GameSettings preserves fps == 0 toggle state (got=%d)" % int(GameSettings.hud_config.get("fps", -1)))
	_check(not bool(GameSettings.hud_config.get("altitude", true)) and not bool(GameSettings.hud_config.get("speed", true)),
			"Default clean HUD hides altitude/speed debug blocks")

	# #12: Split FPV vs Infantry HUD scales
	HudLayoutManagerScript.reset_all(false)
	HudLayoutManagerScript.set_global_scale(1.5, false, "infantry")
	_check(absf(HudLayoutManagerScript.get_global_scale("fpv") - 1.0) < 0.05,
			"Infantry HUD scale 1.5 leaves FPV HUD scale at 1.0 (got=%.2f)" % HudLayoutManagerScript.get_global_scale("fpv"))
	_check(absf(HudLayoutManagerScript.get_global_scale("infantry") - 1.5) < 0.05,
			"Infantry HUD scale stores 1.5 independently")

	# #18 & #19: Infantry 150% no-overlap & TIGR editor filter
	if ihud != null:
		var vp15 := get_viewport().get_visible_rect().size
		var veh_r: Rect2 = ihud.call("_vehicle_rect", vp15)
		var bar_r: Rect2 = ihud.call("_weapon_bar_rect", vp15)
		_check(not veh_r.intersects(bar_r), "At 150 pct Infantry scale, Enter TIGR button does not intersect weapon bar")
		_check(pl.call("enter_vehicle", veh), "Re-enter FriendlyTigr for edit-ID & combat checks")
		await _wait_physics(3)
		var veh_ids: Array = ihud.call("_edit_ids")
		_check(not veh_ids.has("fps_weapon_bar") and not veh_ids.has("fps_reload") and veh_ids.has("fps_vehicle"),
				"Inside TIGR, HUD editor hides on-foot weapon/reload slots (ids=%s)" % str(veh_ids))
		# #43: Rear turret pitch clamp
		veh.set("_turret_yaw", PI)
		veh.set("_turret_pitch", deg_to_rad(-16.0))
		await _wait_physics(3)
		_check(float(veh.get("_turret_pitch")) >= deg_to_rad(-5.0),
				"TIGR rear turret clamps pitch above cupola (pitch_deg=%.1f)" % rad_to_deg(float(veh.get("_turret_pitch"))))
		# #45: Enemy tracer hits TIGR armor while driving
		var hp0: float = float(veh.get("health"))
		var tr: Node3D = TracerScript.acquire(inf, veh.global_position + Vector3(0.0, 1.4, 0.0), Vector3.FORWARD, 0.0, 20.0, null, Color.RED, 1.0, false, ["aa_tracer"])
		await _wait_physics(3)
		_check(float(veh.get("health")) < hp0, "Enemy tracer damages FriendlyTigr while player is inside (before=%.1f after=%.1f)" % [hp0, float(veh.get("health"))])
		if is_instance_valid(tr) and tr.has_method("release_to_pool"):
			tr.call("release_to_pool")
		pl.call("exit_vehicle")
		await _wait_physics(3)

	# #42: Player collision mask includes layer 4 (TIGR hull)
	if pl != null:
		_check((int(pl.collision_mask) & 4) != 0, "FpsPlayer collision_mask includes layer 4 (TIGR solid)")
		# #40: Reload completion preserves full mag & sets post-reload cooldown
		pl.call("select_weapon", 0)
		var mag_arr: Array = pl.get("_mag")
		var res_arr: Array = pl.get("_reserve")
		mag_arr[0] = 0
		res_arr[0] = 16
		pl.set("_reload_left", 0.01)
		pl.call("_update_reload", 0.05)
		_check(int(pl.get("_mag")[0]) == 8 and float(pl.get("_cooldown")) >= 0.2,
				"Shotgun reload finishes cleanly at 8/8 with post-reload cooldown (mag=%d cd=%.2f)" % [int(pl.get("_mag")[0]), float(pl.get("_cooldown"))])
		# #45: Shooting FriendlyTigr deals 0 damage and triggers friendly_fire_warning
		var ff_count := [0]
		pl.connect("friendly_fire_warning", func(): ff_count[0] += 1)
		var veh_hp_before: float = float(veh.get("health"))
		var pcam2 := pl.get("camera") as Camera3D
		if pcam2 != null and veh != null:
			pl.look_at(veh.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
			pcam2.look_at(veh.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
			await _wait_physics(2)
			pl.set("_cooldown", 0.0)
			pl.set("_reload_left", 0.0)
			pl.call("_try_fire")
			await _wait_physics(2)
			_check(ff_count[0] >= 1 and float(veh.get("health")) == veh_hp_before,
					"Friendly fire warns pilot without damaging FriendlyTigr (warns=%d)" % ff_count[0])

	# #38: Optic glass material is transparent & textureless
	if pl != null and pl.get("weapon_rig") != null:
		var wr := pl.get("weapon_rig") as Node
		var found_glass := false
		var glass_clean := true
		for mi in wr.find_children("*", "MeshInstance3D", true, false):
			var mesh_mi := mi as MeshInstance3D
			if mesh_mi.mesh == null:
				continue
			for s_i in range(mesh_mi.mesh.get_surface_count()):
				var am := mesh_mi.get_active_material(s_i) as StandardMaterial3D
				if am != null and am.resource_name.to_lower().contains("optic_glass"):
					found_glass = true
					if am.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or am.albedo_color.a > 0.4 or am.albedo_texture != null:
						glass_clean = false
		_check(found_glass and glass_clean, "FPS optic_glass uses transparent textureless glass material")

	HudLayoutManagerScript.reset_all(false)
	await _clear_scene(inf)

	# #6, #7, #8, #14, #16, #17, #22, #24, #29, #34, #36: Menu Tutorial Ruins + FPV runtime checks
	var m_qa := MobileMenuScene.instantiate()
	get_tree().root.add_child(m_qa)
	get_tree().current_scene = m_qa
	await _wait_frames(6)
	m_qa.set("_selected_mode", Global.PlayMode.TUTORIAL)
	m_qa.call("_select_map", "ruins")
	_check(not str(m_qa.get("_coin_label").text).contains("/"), "Selecting free Ruins map keeps single coin counter without '/ 600' (%s)" % str(m_qa.get("_coin_label").text))
	Global.drone_preset = quad5_idx
	Global.menu_settings["drone_preset"] = quad5_idx
	m_qa.call("_launch", false)
	_check(Global.drone_preset == quad5_idx and str(m_qa.get("_async_load_path")).ends_with("RuinsLevel.tscn"),
			"Tutorial + Quad5 + Ruins keeps quad5 & loads RuinsLevel (preset=%d path=%s)" % [Global.drone_preset, str(m_qa.get("_async_load_path"))])
	var ml_l := m_qa.get("_loading_layer") as CanvasLayer
	if ml_l != null and is_instance_valid(ml_l):
		ml_l.queue_free()
	var g_o := get_tree().root.get_node_or_null("GlobalLoadingOverlay")
	if g_o != null and is_instance_valid(g_o):
		g_o.queue_free()
	m_qa.set("_async_load_active", false)
	TouchControls.open_layout_editor(true)
	await _wait_frames(3)
	var drop_p := TouchControls.get("_drop_button") as Button
	var warhead_p := TouchControls.get("_drop_button_right") as Button
	var fire_p := TouchControls.get("_fire_button") as Button
	_check(drop_p != null and drop_p.visible and warhead_p != null and warhead_p.visible and fire_p != null and fire_p.visible,
			"Menu HUD preview displays СКИД, БЧ, and ВОГОНЬ buttons for layout editing")
	TouchControls.call("_on_layout_reset_pressed")
	await _wait_frames(2)
	_check(absf(float(TouchControls.get("_left_radius")) - float(TouchControls.get("_right_radius"))) < 1.0,
			"HUD Reset All produces symmetric left/right stick radii")
	TouchControls.call("_on_layout_done_pressed")
	await _clear_scene(m_qa)

	# Single-payload GRIM-7M drop button check + ARM/DISARM + PropBlurDisc + ArmFail(0) + Switcher pause
	OS.set_environment("DRONE_SKIP_BRIEFING", "1")
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.drone_preset = grim7m_idx
	Global.menu_settings["drone_weapon"] = "none"
	var p2 := PromzonaScene.instantiate()
	get_tree().root.add_child(p2)
	get_tree().current_scene = p2
	await _wait_physics(10)
	TouchControls.call("_sync_payload_buttons")
	var drop_l := TouchControls.get("_drop_button") as Control
	var drop_r := TouchControls.get("_drop_button_right") as Control
	_check(drop_l != null and drop_l.visible and (drop_r == null or not drop_r.visible),
			"Single-payload GRIM-7M shows only one СКИД button")
	p2.call("_on_arm_failed", 0)
	var flash_lbl := p2.get("_hud_message") as Label
	_check(flash_lbl != null and flash_lbl.text.contains("ГАЗ") and not flash_lbl.text.ends_with(": 0"),
			"ArmFail.THROTTLE_HIGH (0) renders human warning instead of raw ': 0' (%s)" % (flash_lbl.text if flash_lbl else ""))
	var d2 := p2.get_node_or_null("Drone") as Drone
	d2.flight_controller.request_arm(true)
	await _wait_physics(2)
	TouchControls.call("_sync_arm_button_state")
	var arm_b := TouchControls.get("_arm_button") as Button
	_check(arm_b != null and arm_b.text == "DISARM", "ARM button flips text to DISARM when motors armed (got=%s)" % (arm_b.text if arm_b else ""))
	# PropBlurDisc spin check
	var dm2 := d2.get_node_or_null("DroneModel") as Node3D
	DronePropellerSystemScript.animate_propellers(dm2, 0.016, [850.0, 850.0, 850.0, 850.0])
	var pivs: Variant = dm2.get_meta("prop_pivots", []) if dm2 != null else []
	var has_blur := pivs is Array and not (pivs as Array).is_empty() and bool(((pivs as Array)[0] as Node).get_meta("blur_disc").visible)
	_check(has_blur, "PropBlurDisc becomes visible at high RPM")
	# MissionDroneSwitcher freezes Drone & unfreezes cleanly on close
	p2.call("open_drone_switcher")
	await _wait_frames(2)
	_check(d2.freeze and get_tree().paused, "БОРТ switcher freezes Drone and pauses scene tree while open")
	await p2.call("_respawn_and_rearm")
	_check(not get_tree().paused and not d2.freeze, "Respawn/auto-restart closes БОРТ switcher and unfreezes Drone")
	await _clear_scene(p2)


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
		var pdm := pd.get_node_or_null("DroneModel") as Node3D
		if pdm != null:
			DronePropellerSystemScript.animate_propellers(pdm, 0.016, [880.0, 880.0, 880.0, 880.0])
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
		# 7. Infantry HUD editor inside TIGR at 150% scale (must hide on-foot weapon bar & opaque backdrop)
		var ihud_c = inf.get("hud")
		HudLayoutManagerScript.set_global_scale(1.5, false, "infantry")
		if ihud_c != null:
			ihud_c.call("open_hud_editor")
			await _save_shot(dir_path, "b119_07_infantry_tigr_editor_150.png", 6)
			ihud_c.call("close_hud_editor")
		# 8. Shotgun viewmodel with fixed left forearm & transparent collimator glass
		pl.call("exit_vehicle")
		await _wait_physics(4)
		if ihud_c != null:
			ihud_c.call("open_hud_editor")
			await _save_shot(dir_path, "b119_07b_infantry_foot_editor_150.png", 6)
			ihud_c.call("close_hud_editor")
		pl.call("select_weapon", 0)
		await _save_shot(dir_path, "b119_08_shotgun_collimator_arm.png", 6)
		pl.call("select_weapon", 1)
		await _save_shot(dir_path, "b119_09_rifle_collimator_arm.png", 6)
		HudLayoutManagerScript.reset_all(false)
	await _clear_scene(inf)

	# 10. MobileMenu Hangar QUAD-5 clearance (clear of green tube + readable stat bars + clean ANGAR btn)
	var m_shot := MobileMenuScene.instantiate()
	get_tree().root.add_child(m_shot)
	get_tree().current_scene = m_shot
	await _wait_frames(10)
	Global.drone_preset = quad5_idx
	DroneCatalog.apply(quad5_idx)
	m_shot.call("_show", "drone")
	await _save_shot(dir_path, "b119_10_hangar_quad5_clean.png", 14)
	m_shot.call("_show", "main")
	await _save_shot(dir_path, "b119_11_main_menu_masthead.png", 12)
	await _clear_scene(m_shot)

	# 12. GRIM-7M single DROP button + DISARM state
	OS.set_environment("DRONE_SKIP_BRIEFING", "1")
	var g_idx := _find_preset_by_id("grim7m")
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.drone_preset = g_idx
	Global.menu_settings["drone_weapon"] = "none"
	var p_shot := PromzonaScene.instantiate()
	get_tree().root.add_child(p_shot)
	get_tree().current_scene = p_shot
	await _wait_physics(10)
	var d_shot := p_shot.get_node_or_null("Drone") as Drone
	if d_shot != null:
		d_shot.flight_controller.request_arm(true)
	TouchControls.call("_sync_payload_buttons")
	TouchControls.call("_sync_arm_button_state")
	await _save_shot(dir_path, "b119_12_grim7m_single_drop_disarm.png", 8)
	await _clear_scene(p_shot)
