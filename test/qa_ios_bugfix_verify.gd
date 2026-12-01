extends Node

const MobileMenuScene := preload("res://GUI/mobile/MobileMenu.tscn")
const PromzonaScene := preload("res://sceneries/PromzonaPlavniLevel.tscn")
const LisScene := preload("res://sceneries/LisLevel.tscn")
const InfantryScene := preload("res://sceneries/InfantryDefenseLevel.tscn")
const LoadingScreenScript := preload("res://scripts/util/loading_screen.gd")
const DroneWeaponControllerScript := preload("res://combat/drone_weapon_controller.gd")
const FpsTouchHudScript := preload("res://combat/fps_bodycam/fps_touch_hud.gd")

var _errors: int = 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[IOS_FIX_QA] PASS ", msg)
	else:
		_errors += 1
		push_error("[IOS_FIX_QA] FAIL " + msg)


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


func _diag_hangar(menu: Node, tag: String) -> void:
	var hc := menu.get("_hangar_container") as SubViewportContainer
	var hv := menu.get("_hangar_viewport") as SubViewport
	var hcam := menu.get("_hangar_camera") as Camera3D
	var hh := menu.get("_hangar_holder") as Node3D
	var child_info := []
	if hh != null:
		for ch in hh.get_children():
			var n3 := ch as Node3D
			child_info.append("%s vis=%s meta=%s pos=%s sc=%s" % [ch.name, str(n3.visible if n3 else false), str(ch.get_meta("preset_idx", -1)), str(n3.position if n3 else Vector3.ZERO), str(n3.scale if n3 else Vector3.ONE)])
	var b: AABB = (menu.call("_combined_bounds", hh) as AABB) if (hh != null and menu.has_method("_combined_bounds")) else AABB()
	print("[HANGAR_DIAG %s] cont=%s vp_sz=%s vp_upd=%s cam_pos=%s cam_fov=%.1f cur=%s holder_children=%d bounds=%s detail=%s" % [
		tag,
		str(hc.size if hc else Vector2.ZERO),
		str(hv.size if hv else Vector2i.ZERO),
		str(hv.render_target_update_mode if hv else -1),
		str(hcam.global_position if hcam else Vector3.ZERO),
		float(hcam.fov if hcam else 0.0),
		str(hcam.current if hcam else false),
		hh.get_child_count() if hh != null else -1,
		str(b),
		str(child_info),
	])


func _open_hangar_vtol(menu: Node, vtol: int) -> Node3D:
	if menu.has_method("show_drone"):
		menu.call("show_drone")
	menu.set("_hangar_preview_idx", vtol)
	if menu.has_method("_load_hangar_model"):
		menu.call("_load_hangar_model", vtol)
	if menu.has_method("_update_hangar_info"):
		menu.call("_update_hangar_info", vtol)
	if menu.has_method("_update_hangar_list_styles"):
		menu.call("_update_hangar_list_styles")
	if menu.has_method("_sync_weapon_selector_ui"):
		menu.call("_sync_weapon_selector_ui")
	var hh := menu.get("_hangar_holder") as Node3D
	for _f in range(120):
		await _wait_frames(1)
		if hh != null and is_instance_valid(hh):
			for ch in hh.get_children():
				var m := ch as Node3D
				if m != null and m.name == "DroneModel" and m.visible and int(m.get_meta("preset_idx", -1)) == vtol:
					await _wait_frames(4)
					return m
	return null


func _run() -> void:
	if OS.get_environment("QA_HANGAR_ONLY") == "1":
		var capture_d := OS.get_environment("QA_CAPTURE_DIR").strip_edges()
		var vtol := _find_preset_by_id("pisun_vtol")
		Global.drone_preset = vtol
		Global.menu_settings["drone_weapon"] = "shotgun"
		var menu := MobileMenuScene.instantiate()
		get_tree().root.add_child(menu)
		get_tree().current_scene = menu
		await _wait_frames(8)
		await _open_hangar_vtol(menu, vtol)
		_diag_hangar(menu, "after_wait_vtol")
		if not capture_d.is_empty():
			await _save_shot(capture_d, "fix_06_vtol_weapons_disabled.png", 4)
		get_tree().quit(0)
		return
	var capture_dir := OS.get_environment("QA_CAPTURE_DIR").strip_edges()
	if not capture_dir.is_empty():
		await _run_captures(capture_dir)
		get_tree().quit(0)
		return
	await _run_assertions()
	print("[IOS_FIX_QA] errors=%d" % _errors)
	get_tree().quit(1 if _errors > 0 else 0)


func _run_assertions() -> void:
	# 1. Loading screen title + InfantryDefenseLevel dismisses GlobalLoadingOverlay
	var inf_overlay: Dictionary = LoadingScreenScript.build(Global.PlayMode.COMBAT, 1, "promzona_plavni", "OPERATOR", true, "infantry")
	var inf_layer := inf_overlay.get("layer") as CanvasLayer
	_check(inf_layer != null, "LoadingScreen builds Infantry overlay")
	if inf_layer != null:
		var labels := inf_layer.find_children("*", "Label", true, false)
		var joined := ""
		for l in labels:
			joined += (l as Label).text + " | "
		_check(joined.contains("ПІХОТНОГО БОЮ") or joined.contains("INFANTRY COMBAT"), "Infantry loading title is shown (got: %s)" % joined)
		_check(joined.contains("ПРОМЗОНА") or joined.contains("PROMZONA"), "Localized map name shown on Infantry loading screen")
		get_tree().root.add_child(inf_layer)

	Global.menu_settings["selected_map"] = "promzona_plavni"
	Global.menu_settings["infantry_map"] = "promzona_plavni"
	var inf_lvl := InfantryScene.instantiate()
	get_tree().root.add_child(inf_lvl)
	get_tree().current_scene = inf_lvl
	for _i in range(60):
		await _wait_frames(2)
		if get_tree().root.get_node_or_null("GlobalLoadingOverlay") == null:
			break
	_check(get_tree().root.get_node_or_null("GlobalLoadingOverlay") == null, "InfantryDefenseLevel dismisses GlobalLoadingOverlay")
	_check(is_equal_approx(FpsTouchHudScript.PAD_RADIUS, 90.0), "Infantry touch pad radius increased +25% to 90px")
	await _clear_scene(inf_lvl)

	# 2. Sokol VTOL disallows mounted weapons everywhere
	var vtol_idx := _find_preset_by_id("pisun_vtol")
	_check(vtol_idx >= 0, "Found Sokol VTOL preset index=%d" % vtol_idx)
	if vtol_idx >= 0:
		_check(DroneCatalog.is_vtol(vtol_idx), "DroneCatalog.is_vtol true for Sokol VTOL")
		_check(not DroneCatalog.weapon_allowed(vtol_idx), "DroneCatalog.weapon_allowed false for Sokol VTOL")
		Global.drone_preset = vtol_idx
		Global.play_mode = Global.PlayMode.COMBAT
		Global.menu_settings["drone_weapon"] = "shotgun"
		var dummy_drone := Node3D.new()
		var dummy_level := Node3D.new()
		get_tree().root.add_child(dummy_level)
		dummy_level.add_child(dummy_drone)
		var ctrl := DroneWeaponControllerScript.new()
		dummy_level.add_child(ctrl)
		ctrl.setup(dummy_drone, dummy_level)
		_check(ctrl.get_weapon_id() == "none", "DroneWeaponController forces 'none' on Sokol VTOL")
		if TouchControls != null:
			_check(not bool(TouchControls.call("_weapon_equipped")), "TouchControls hides fire button on Sokol VTOL")
		await _clear_scene(dummy_level)

	# 3. Camera near clipping on Dzhmil-3 and Sokil-5
	var dz_idx := _find_preset_by_id("freestyle_3")
	var sok_idx := _find_preset_by_id("freestyle_5")
	_check(dz_idx >= 0 and sok_idx >= 0, "Found Dzhmil-3 and Sokil-5 presets")
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.drone_preset = dz_idx
	Global.menu_settings["drone_weapon"] = "none"
	var lis := LisScene.instantiate()
	get_tree().root.add_child(lis)
	get_tree().current_scene = lis
	await _wait_physics(8)
	var fpv_cam := lis.get_node_or_null("Drone/FPVCamera") as Camera3D
	_check(fpv_cam != null and fpv_cam.near <= 0.015, "Dzhmil-3 FPVCamera near <= 0.015 (got %.4f)" % (fpv_cam.near if fpv_cam != null else -1.0))
	DroneCatalog.apply_to_drone(lis.get_node_or_null("Drone"), sok_idx)
	Global.drone_preset = sok_idx
	lis.call("_setup_fpv_camera_for_preset")
	await _wait_physics(4)
	_check(fpv_cam != null and fpv_cam.near <= 0.015, "Sokil-5 FPVCamera near <= 0.015 (got %.4f)" % (fpv_cam.near if fpv_cam != null else -1.0))

	# 6 (reusing Lis Training): Crash auto-restart
	var d_train := lis.get_node_or_null("Drone") as Drone
	if d_train != null:
		d_train.emit_signal("crashed", "HARD_IMPACT")
		await _wait_frames(3)
		var t_auto := lis.get("_training_auto_restart_timer") as Timer
		_check(t_auto != null and not t_auto.is_stopped(), "Training crash starts auto-restart timer")
		await get_tree().create_timer(1.55).timeout
		await _wait_physics(6)
		_check(d_train.flight_controller != null and d_train.flight_controller.state_armed, "Training auto-restart respawns and arms drone")
	await _clear_scene(lis)

	# 4 & 5: Combat BigLevel -> HUD editor box size + sticks + barrel heat/smoke + kamikaze shootdown
	Global.drone_preset = 0
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.menu_settings["drone_weapon"] = "shotgun"
	Global.menu_settings["hud_scale"] = 1.0
	HudLayoutManager.reset_all(false)
	var prom := PromzonaScene.instantiate()
	get_tree().root.add_child(prom)
	get_tree().current_scene = prom
	await _wait_physics(10)

	# 4a: In-game HUD Editor RadioSubtitlePanel height & +25% stick radius
	if TouchControls != null:
		GameSettings.hud_config["input_mode"] = "touch"
		TouchControls.set_enabled(true)
		TouchControls.touch_mode = true
		TouchControls.open_layout_editor()
		await _wait_frames(4)
		var radio_p: Control = prom.get("_radio_subtitle_panel") as Control
		var radio_vis_h: float = (radio_p.size.y * radio_p.scale.y) if radio_p != null else 999.0
		_check(radio_p != null and radio_vis_h < 95.0, "FPV HUD editor RadioSubtitlePanel stays compact (h=%.1f)" % radio_vis_h)
		if TouchControls.has_method("_on_layout_done_pressed"):
			TouchControls.call("_on_layout_done_pressed")
		await _wait_frames(3)
		var vp_s := get_viewport().get_visible_rect().size
		var rad := float(TouchControls.get("_radius"))
		var ui_sc := float(TouchControls.get("_touch_ui_scale"))
		_check(rad >= minf(minf(vp_s.x, vp_s.y) * 0.19, 220.0), "TouchControls default stick radius increased 25 pct (rad=%.1f vp=%s sc=%.2f)" % [rad, str(vp_s), ui_sc])

	# 5a: Shotgun fire -> heat, smoke, recoil & EnemyKamikazeDrone kill without self-detonation
	var pdrone := prom.get_node_or_null("Drone") as Drone
	var wctrl := prom.get_node_or_null("DroneWeaponController")
	var cam := prom.get_node_or_null("Drone/FPVCamera") as Camera3D
	_check(wctrl != null and str(wctrl.call("get_weapon_id")) == "shotgun", "DroneWeaponController armed with shotgun")
	_check(bool(prom.call("_has_mounted_weapon")) and not bool(prom.get("_payload_enabled")), "Weapon pod disables kamikaze warhead self-detonation")
	if pdrone != null and wctrl != null and cam != null:
		pdrone.freeze = true
		pdrone.global_position = Vector3(0.0, 25.0, 0.0)
		pdrone.flight_controller.request_arm(true)
		await _wait_physics(4)
		var enemy := EnemyKamikazeDrone.new()
		enemy.hostile = true
		prom.add_child(enemy)
		var aim_fwd := (-cam.global_transform.basis.z).normalized()
		enemy.global_position = cam.global_position + aim_fwd * 14.0
		enemy.set_physics_process(false)
		await _wait_physics(3)
		var fired: bool = bool(wctrl.call("fire_once"))
		await _wait_frames(2)
		var rig_dict: Dictionary = wctrl.get("_muzzle_rig")
		var b_smoke := rig_dict.get("blast", null) as GPUParticles3D
		var h_smoke := rig_dict.get("heat_smoke", null) as GPUParticles3D
		_check(fired and float(wctrl.call("get_barrel_heat")) >= 0.25, "Shotgun shot heats barrel (heat=%.2f)" % float(wctrl.call("get_barrel_heat")))
		_check(h_smoke != null and h_smoke.emitting and b_smoke != null, "Shotgun shot triggers barrel smoke emitters")
		# Wait briefly for pellets to travel 14 m (speed 175 m/s -> ~0.08 s) + fire second shot if needed.
		for _t in range(18):
			await _wait_physics(2)
		if is_instance_valid(enemy) and enemy.phase != EnemyKamikazeDrone.Phase.FALLING and enemy.phase != EnemyKamikazeDrone.Phase.DEAD:
			wctrl.set("_cooldown", 0.0)
			wctrl.call("fire_once")
			for _t2 in range(18):
				await _wait_physics(2)
		var downed := (not is_instance_valid(enemy)) or enemy.phase == EnemyKamikazeDrone.Phase.FALLING or enemy.phase == EnemyKamikazeDrone.Phase.DEAD or enemy.health <= 0.0
		_check(downed, "Shotgun pellets reliably shoot down EnemyKamikazeDrone in reticle")
		_check(pdrone.visible, "Player drone stays intact without self-detonating")
	await _clear_scene(prom)

	# 6. MobileMenu Hangar renders Sokil VTOL visibly centered & locks weapon buttons
	if vtol_idx >= 0:
		Global.drone_preset = vtol_idx
		Global.menu_settings["drone_weapon"] = "shotgun"
		var menu := MobileMenuScene.instantiate()
		get_tree().root.add_child(menu)
		get_tree().current_scene = menu
		await _wait_frames(8)
		var vmodel := await _open_hangar_vtol(menu, vtol_idx)
		var hh := menu.get("_hangar_holder") as Node3D
		var hcam := menu.get("_hangar_camera") as Camera3D
		var hbox: AABB = (menu.call("_combined_bounds", hh, false) as AABB) if (hh != null and menu.has_method("_combined_bounds")) else AABB()
		var max_d := maxf(hbox.size.x, maxf(hbox.size.y, hbox.size.z))
		var hcenter := hbox.get_center()
		_check(vmodel != null and vmodel.visible and int(vmodel.get_meta("preset_idx", -1)) == vtol_idx, "Hangar displays visible Sokol VTOL model")
		_check(max_d >= 0.25 and max_d <= 0.70, "Hangar Sokol VTOL fitted within pedestal bounds (max_dim=%.3f)" % max_d)
		_check(absf(hcenter.x) < 0.15 and absf(hcenter.z) < 0.15, "Hangar Sokol VTOL centered on turntable (c=%s)" % str(hcenter))
		_check(hcam != null and hcam.global_position.length() > 1.0, "Hangar camera framed outside turntable (pos=%s)" % str(hcam.global_position if hcam else Vector3.ZERO))
		var wbtns: Variant = menu.get("_weapon_buttons")
		var locked_ok := true
		if wbtns is Array:
			for wb in (wbtns as Array):
				if wb is Dictionary and str(wb.get("ctx", "")) == "hangar" and str(wb.get("id", "")) != "none":
					var b := wb.get("btn") as Button
					if b == null or not b.disabled:
						locked_ok = false
		_check(locked_ok, "Hangar weapon buttons disabled for Sokol VTOL even if shotgun previously selected")
		await _clear_scene(menu)


func _save_shot(dir_path: String, filename: String, wait_frames: int = 6) -> void:
	await _wait_frames(wait_frames)
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var out_p := dir_path.path_join(filename)
		var err := img.save_png(out_p)
		print("[IOS_FIX_QA] SHOT ", out_p, " err=", err)


func _run_captures(dir_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir_path)
	if TouchControls != null:
		GameSettings.hud_config["input_mode"] = "touch"
		TouchControls.set_enabled(true)
		TouchControls.touch_mode = true

	# 1. Dzhmil-3 FPV (no prop guard clipping)
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	Global.drone_preset = _find_preset_by_id("freestyle_3")
	Global.menu_settings["drone_weapon"] = "none"
	var lis := LisScene.instantiate()
	get_tree().root.add_child(lis)
	get_tree().current_scene = lis
	await _wait_physics(10)
	var d1 := lis.get_node_or_null("Drone") as Drone
	if d1 != null:
		d1.global_position += Vector3(0.0, 12.0, 0.0)
		d1.flight_controller.request_arm(true)
	await _save_shot(dir_path, "fix_01_dzhmil3_fpv_noclip.png")

	# 2. Sokil-5 FPV (no frame/motor clipping)
	var s5 := _find_preset_by_id("freestyle_5")
	Global.drone_preset = s5
	DroneCatalog.apply_to_drone(d1, s5)
	lis.call("_setup_fpv_camera_for_preset")
	await _wait_physics(6)
	await _save_shot(dir_path, "fix_02_sokil5_fpv_noclip.png")
	await _clear_scene(lis)

	# 3. Firing shotgun + barrel red-hot heat + smoke + reticle
	Global.drone_preset = 0
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.menu_settings["drone_weapon"] = "shotgun"
	HudLayoutManager.reset_all(false)
	var prom := PromzonaScene.instantiate()
	get_tree().root.add_child(prom)
	get_tree().current_scene = prom
	await _wait_physics(10)
	var d3 := prom.get_node_or_null("Drone") as Drone
	var wc := prom.get_node_or_null("DroneWeaponController")
	if d3 != null and wc != null:
		d3.global_position += Vector3(0.0, 14.0, 0.0)
		d3.flight_controller.request_arm(true)
		await _wait_physics(3)
		for _s in range(4):
			wc.set("_cooldown", 0.0)
			wc.call("fire_once")
			await _wait_frames(5)
		await _wait_frames(2)
	await _save_shot(dir_path, "fix_03_weapon_heat_smoke_shotgun.png", 3)

	# 4. In-game FPV HUD Editor (no giant cyan box + +25% sticks)
	if TouchControls != null:
		TouchControls.open_layout_editor()
		await _wait_frames(5)
	await _save_shot(dir_path, "fix_04_fpv_hud_editor_fixed.png")
	if TouchControls != null and TouchControls.has_method("_on_layout_done_pressed"):
		TouchControls.call("_on_layout_done_pressed")
	await _clear_scene(prom)

	# 5. Infantry mode with Arena Breakout tactical vector HUD
	Global.menu_settings["selected_map"] = "promzona_plavni"
	Global.menu_settings["infantry_map"] = "promzona_plavni"
	var inf := InfantryScene.instantiate()
	get_tree().root.add_child(inf)
	get_tree().current_scene = inf
	await _wait_physics(24)
	await _save_shot(dir_path, "fix_05_infantry_pro_hud.png")
	await _clear_scene(inf)

	# 6. MobileMenu Hangar with Sokil VTOL (weapon buttons locked)
	var vtol := _find_preset_by_id("pisun_vtol")
	Global.drone_preset = vtol
	var menu := MobileMenuScene.instantiate()
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _wait_frames(8)
	await _open_hangar_vtol(menu, vtol)
	await _save_shot(dir_path, "fix_06_vtol_weapons_disabled.png", 4)

	# 7. RC controls screen lighting & FIRE switch binding
	if menu.has_method("show_controls"):
		menu.call("show_controls")
	await _save_shot(dir_path, "fix_07_rc_controls_lighting.png")
	await _clear_scene(menu)
