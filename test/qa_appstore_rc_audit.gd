extends Node

## Comprehensive AppStore RC audit for Sky Horizon:
## 1) App Store compliance (ASCII res:// paths, Sky Horizon branding, PrivacyInfo, icon, no FPS mode leftovers)
## 2) FPV camera near plane, cull_mask, warhead visibility, camera tilt [-15..45]
## 3) Propeller visibility toggle (fpv_props), chipped/broken physics & repair
## 4) Fiber-optic cable spool/remaining sync, EW immunity, snap failsafe, freestyle disable
## 5) 3D audio limiters, attenuation, max_db ceiling, prop_snap pitch/distance fix, no waveform clipping

const TEST_NAME := "APPSTORE_RC_AUDIT"
const CombatSfxScript := preload("res://combat/sfx.gd")
const PropSysScript := preload("res://scripts/util/DronePropellerSystem.gd")

var _failures := 0
var _passes := 0


func _ready() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("[", TEST_NAME, "] PASS ", label)
	else:
		_failures += 1
		push_error("[%s] FAIL %s" % [TEST_NAME, label])


func _scan_non_ascii_res(dir_path: String, out: Array[String]) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var item := da.get_next()
	while not item.is_empty():
		if not item.begins_with("."):
			var full := dir_path.path_join(item) if dir_path != "res://" else "res://" + item
			for i in range(item.length()):
				if item.unicode_at(i) > 127:
					out.append(full)
					break
			if da.current_is_dir():
				_scan_non_ascii_res(full, out)
		item = da.get_next()
	da.list_dir_end()


func _peak_amplitude(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.is_empty():
		return 0.0
	var count := wav.data.size() / 2
	var step := maxi(1, count / 4096)
	var peak := 0.0
	var i := 0
	while i < count:
		var s := absf(float(wav.data.decode_s16(i * 2)) / 32768.0)
		if s > peak:
			peak = s
		i += step
	return peak


func _run() -> void:
	OS.set_environment("DRONE_NO_RECORD", "1")
	var saved_preset := Global.drone_preset
	var saved_mode := Global.play_mode
	var saved_ct := Global.combat_training
	var saved_special := Global.special_mission
	var saved_map := String(Global.menu_settings.get("selected_map", "industrial"))
	var saved_weapon := String(Global.menu_settings.get("drone_weapon", "none"))
	var saved_fiber := bool(Global.menu_settings.get("fiber_optic_mode", false))
	var saved_props := bool(GameSettings.hud_config.get("fpv_props", true))
	var saved_prop_dmg := bool(GameSettings.hud_config.get("prop_damage", true))
	var saved_tilt := GameSettings.get_camera_tilt(0)

	# --- 1. Compliance ---
	var non_ascii: Array[String] = []
	_scan_non_ascii_res("res://", non_ascii)
	_check(non_ascii.is_empty(), "all res:// paths are ASCII (%s)" % str(non_ascii))
	_check(String(ProjectSettings.get_setting("application/config/name", "")) == "Sky Horizon",
			"project.godot config/name is Sky Horizon")
	var ep_bytes := FileAccess.get_file_as_bytes("res://export_presets.cfg")
	var has_bom := ep_bytes.size() >= 3 and ep_bytes[0] == 0xEF and ep_bytes[1] == 0xBB and ep_bytes[2] == 0xBF
	_check(not has_bom, "export_presets.cfg has no UTF-8 BOM")
	var ep_txt := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(ep_txt.contains('application/name="Sky Horizon"'),
			"export_presets.cfg application/name is Sky Horizon")
	_check(not ResourceLoader.exists("res://sceneries/InfantryDefenseLevel.tscn") \
			and not FileAccess.file_exists("res://combat/fps_bodycam/fps_player.gd"),
			"no FPS infantry mode scene/scripts remain")
	_check(FileAccess.file_exists("res://ios/PrivacyInfo.xcprivacy"),
			"ios/PrivacyInfo.xcprivacy exists")
	var icon_img := Image.load_from_file(ProjectSettings.globalize_path("res://Assets/ios_icons/app_store_1024x1024.png"))
	_check(icon_img != null and icon_img.get_width() == 1024 and icon_img.get_height() == 1024 \
			and not icon_img.detect_alpha() == Image.ALPHA_BLEND,
			"app_store_1024x1024.png is 1024x1024")

	var FpvPreviewScript := load("res://scripts/util/fpv_tilt_preview.gd")
	var pv_holder := Node3D.new()
	get_tree().root.add_child(pv_holder)
	var pv_model := DroneCatalog.attach_model(pv_holder, 0)
	var pv_cam := Camera3D.new()
	pv_holder.add_child(pv_cam)
	FpvPreviewScript.apply_live_preview(pv_holder, 0, pv_cam, false, -10.0, false)
	var guide := pv_model.get_node_or_null("FpvTiltGuide")
	var guide_meshes := guide.find_children("*", "MeshInstance3D", true, false).size() if guide != null else -1
	_check(guide != null and not (guide as Node3D).visible and guide_meshes == 0,
			"menu 3D preview hides FpvTiltGuide with 0 blue cone/beam meshes (meshes=%d)" % guide_meshes)
	pv_holder.queue_free()

	# --- 2. Camera tilt & Audio bus limiters ---
	_check(is_equal_approx(GameSettings.MIN_CAMERA_TILT, -15.0) and is_equal_approx(GameSettings.MAX_CAMERA_TILT, 45.0),
			"camera tilt range is [-15, 45]")
	var t_neg := GameSettings.set_camera_tilt(0, -10.0, false)
	_check(is_equal_approx(t_neg, -10.0), "negative camera tilt -10 deg supported")
	GameSettings.reset_camera_tilt(0, false)

	_check(AudioServer.get_bus_effect_count(0) >= 1, "Master bus has AudioEffectLimiter")
	var combat_idx := AudioServer.get_bus_index("Combat")
	_check(combat_idx >= 0 and AudioServer.get_bus_effect_count(combat_idx) >= 1,
			"Combat bus has AudioEffectLimiter")

	# --- 3. Audio stream sanity & 3D attenuation ---
	for entry in [
		["boom", CombatSfxScript.boom_stream()],
		["cannon", CombatSfxScript.cannon_stream()],
		["rocket_launch", CombatSfxScript.rocket_launch_stream()],
		["prop_snap", CombatSfxScript.prop_snap_stream(true)],
		["prop_chip", CombatSfxScript.prop_snap_stream(false)],
	]:
		var pk := _peak_amplitude(entry[1] as AudioStreamWAV)
		_check(pk > 0.05 and pk <= 0.995, "%s waveform peak %.3f within headroom" % [String(entry[0]), pk])

	var loop_3d := CombatSfxScript.make_looping_player(CombatSfxScript.heli_rotor_stream(), -1.5, 44.0, 720.0)
	_check(loop_3d.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE \
			and loop_3d.max_db <= 0.0 and loop_3d.attenuation_filter_cutoff_hz <= 12500.0,
			"3D looping audio enforces inverse attenuation, max_db<=0 and HF rolloff")
	loop_3d.free()

	var sfx_src := FileAccess.get_file_as_string("res://combat/sfx.gd")
	_check(sfx_src.contains("8.0, 55.0, randf_range(0.92, 1.08), \"Combat\", true"),
			"play_prop_snap passes (unit_size=8.0, max_distance=55.0, pitch~1.0) in right order")

	# --- 4. Live BigLevel checks (FPV cam, warhead, fpv_props toggle, prop damage, fiber) ---
	Global.drone_preset = 0
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_training = false
	Global.special_mission = 0
	Global.menu_settings["drone_weapon"] = "none"
	Global.menu_settings["fiber_optic_mode"] = true
	GameSettings.hud_config["fpv_props"] = true
	GameSettings.hud_config["prop_damage"] = true

	var packed := load("res://sceneries/BigLevel.tscn") as PackedScene
	var level := packed.instantiate() as Node3D
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await get_tree().create_timer(2.0).timeout

	var drone := level.get_node_or_null("Drone") as Drone
	var fpv := level.get_node_or_null("Drone/FPVCamera") as Camera3D
	_check(drone != null and fpv != null, "BigLevel spawned Drone and FPVCamera")
	if fpv != null:
		_check(fpv.cull_mask == 1, "FPVCamera cull_mask == 1")
		_check(fpv.near <= 0.02, "FPVCamera near <= 0.02 (got %.4f)" % fpv.near)
		level.call("_on_camera_tilt_changed", 5.0)
		_check(is_equal_approx(fpv.rotation_degrees.x, 5.0),
				"live camera tilt +5 deg updates FPVCamera without stale overwrite (got %.2f)" % fpv.rotation_degrees.x)
		level.call("_on_camera_tilt_changed", -10.0)
		_check(is_equal_approx(fpv.rotation_degrees.x, -10.0),
				"live camera tilt -10 deg updates FPVCamera without stale overwrite (got %.2f)" % fpv.rotation_degrees.x)
		GameSettings.reset_camera_tilt(0, false)

	var model := drone.get_node_or_null("DroneModel") as Node3D if drone != null else null
	_check(model != null, "DroneModel attached")
	if model != null:
		var wh_vis := false
		for mi_n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_n as MeshInstance3D
			if DroneCatalog.is_warhead_mesh_name(String(mi.name).to_lower(), str(model.get_meta("source_glb", ""))):
				if mi.visible:
					wh_vis = true
					break
		_check(wh_vis, "GRIM-7 warhead mesh is visible in combat FPV")

		var pivots: Array = model.get_meta("prop_pivots", [])
		var front_vis_on := 0
		for pv in pivots:
			if pv is Node3D and (pv as Node3D).visible:
				front_vis_on += 1
		_check(front_vis_on >= 2, "fpv_props=true shows front prop pivots (%d)" % front_vis_on)

		GameSettings.hud_config["fpv_props"] = false
		GameSettings.hud_config_updated.emit()
		await get_tree().process_frame
		var front_vis_off := 0
		for pv in pivots:
			if pv is Node3D and (pv as Node3D).visible:
				front_vis_off += 1
		var wh_still_vis := false
		for mi_n in model.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_n as MeshInstance3D
			if DroneCatalog.is_warhead_mesh_name(String(mi.name).to_lower(), str(model.get_meta("source_glb", ""))):
				if mi.visible:
					wh_still_vis = true
					break
		_check(front_vis_off == 0 and wh_still_vis, "fpv_props=false hides props while keeping warhead visible")

		GameSettings.hud_config["fpv_props"] = true
		GameSettings.hud_config_updated.emit()
		await get_tree().process_frame
		var front_vis_restored := 0
		for pv in pivots:
			if pv is Node3D and (pv as Node3D).visible:
				front_vis_restored += 1
		_check(front_vis_restored >= 2, "fpv_props=true restores front prop pivots (%d)" % front_vis_restored)

	if drone != null:
		var m_aud := drone.get_node_or_null("MotorAudio3D") as AudioStreamPlayer3D
		var p_aud := drone.get_node_or_null("PropwashAudio3D") as AudioStreamPlayer3D
		if m_aud != null and p_aud != null:
			_check(m_aud.max_db <= 0.0 and p_aud.max_db <= 0.0 \
					and p_aud.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
					"Drone MotorAudio3D & PropwashAudio3D capped and inverse-attenuated")

		# Propeller damage lifecycle check
		drone.call("_notify_prop_damage", 0, PropSysScript.PROP_CHIPPED, drone.global_position)
		drone._prop_states[0] = PropSysScript.PROP_CHIPPED
		_check(is_equal_approx(float(drone.call("_prop_efficiency", 0)), 0.55),
				"chipped prop efficiency is 0.55")
		drone.call("_notify_prop_damage", 0, PropSysScript.PROP_BROKEN, drone.global_position)
		drone._prop_states[0] = PropSysScript.PROP_BROKEN
		_check(is_equal_approx(float(drone.call("_prop_efficiency", 0)), 0.0),
				"broken prop efficiency is 0.0")
		drone.repair_propellers()
		_check(is_equal_approx(float(drone.call("_prop_efficiency", 0)), 1.0),
				"repair_propellers restores full efficiency")

	# Fiber optic checks
	var reb := level.get_node_or_null("RebSystem")
	_check(reb != null and (reb.get("fiber_optic_active") == true),
			"fiber_optic_active is true in combat fiber mode")
	if drone != null and drone.flight_controller != null:
		drone.flight_controller.request_arm(true)
		drone.freeze = true
		await get_tree().process_frame
		drone.global_position += Vector3(15.0, 20.0, -15.0)
		await get_tree().physics_frame
		await get_tree().process_frame
		await get_tree().process_frame
		var rem := float(reb.get("fiber_remaining_m")) if reb != null else 2500.0
		_check(rem < 2500.0, "fiber_remaining_m decrements during flight (%.1f m)" % rem)
		level.call("_snap_fiber_cable", "spool")
		await get_tree().process_frame
		_check((reb.get("fiber_snapped") == true) and (reb.get("failsafe") == true),
				"spool snap triggers fiber_snapped and failsafe")
		level.call("_reset_fiber_cable")
		_check(not (reb.get("fiber_snapped") == true) and not (reb.get("failsafe") == true),
				"reset_fiber_cable clears snap & failsafe")

	# Verify mid-mission weapon switching across grim7 -> sokil_vtol -> leleka100 (disallowed) -> baba_yaga (allowed)
	Global.menu_settings["drone_weapon"] = "shotgun"
	level.call("switch_drone_in_mission", 0)
	await get_tree().process_frame
	var wc_grim = level.get("_weapon_controller")
	var mv_grim := level.get_node_or_null("Drone/DroneModel/MountedWeaponVisual") as Node3D
	_check(wc_grim != null and str(wc_grim.call("get_weapon_id")) == "shotgun" and mv_grim != null and mv_grim.visible,
			"mid-mission switch to grim7 equips shotgun")
	level.call("switch_drone_in_mission", 4)
	await get_tree().process_frame
	var wc_vtol = level.get("_weapon_controller")
	var mv_vtol := level.get_node_or_null("Drone/DroneModel/MountedWeaponVisual")
	_check(wc_vtol != null and str(wc_vtol.call("get_weapon_id")) == "none" and mv_vtol == null,
			"mid-mission switch to sokil_vtol clears weapon controller and visual")
	level.call("switch_drone_in_mission", 7)
	await get_tree().process_frame
	var wc_lel = level.get("_weapon_controller")
	var mv_lel := level.get_node_or_null("Drone/DroneModel/MountedWeaponVisual")
	_check(wc_lel != null and str(wc_lel.call("get_weapon_id")) == "none" and mv_lel == null,
			"mid-mission switch to leleka100 keeps weapon disabled")
	level.call("switch_drone_in_mission", 6)
	await get_tree().process_frame
	var wc_baba = level.get("_weapon_controller")
	var mv_baba := level.get_node_or_null("Drone/DroneModel/MountedWeaponVisual") as Node3D
	_check(wc_baba != null and str(wc_baba.call("get_weapon_id")) == "shotgun" and mv_baba != null and mv_baba.visible,
			"mid-mission switch to baba_yaga re-binds shotgun")
	Global.menu_settings["drone_weapon"] = "none"

	level.queue_free()
	await get_tree().process_frame

	# Verify grim7 (0) shifts warhead in FPV and restores authored pos in exterior view
	var g7_holder := Node3D.new()
	get_tree().root.add_child(g7_holder)
	var g7_root := DroneCatalog.attach_model(g7_holder, 0)
	var g7_cfg := DroneCatalog.preset(0)
	var g7_wh := {}
	for n_wh in g7_root.find_children("*", "MeshInstance3D", true, false):
		var mi_w := n_wh as MeshInstance3D
		if DroneCatalog.is_warhead_mesh_name(String(mi_w.name).to_lower(), str(g7_root.get_meta("source_glb", ""))):
			g7_wh[mi_w] = mi_w.position
	DroneCatalog.apply_ufds_fpv_visibility(g7_root, 0, g7_cfg.get("fpv_cam_pos", Vector3.ZERO), false, true, false)
	var g7_shifted := false
	for mi_k in g7_wh.keys():
		if not (mi_k as MeshInstance3D).position.is_equal_approx(g7_wh[mi_k] as Vector3):
			g7_shifted = true
			break
	_check(g7_shifted, "grim7 FPV shifts warhead via fpv_warhead_offset")
	DroneCatalog.apply_ufds_fpv_visibility(g7_root, 0, Vector3.ZERO, true, true, false)
	var g7_restored := true
	for mi_k in g7_wh.keys():
		if not (mi_k as MeshInstance3D).position.is_equal_approx(g7_wh[mi_k] as Vector3):
			g7_restored = false
			break
	_check(g7_restored, "grim7 exterior restores authored warhead positions")
	g7_holder.queue_free()

	# Verify komar (14) and shmel (15) hide ducts/arms/motors in FPV and restore warhead pos in exterior view
	for check_idx in [14, 15]:
		var holder := Node3D.new()
		get_tree().root.add_child(holder)
		var m_root := DroneCatalog.attach_model(holder, check_idx)
		var p_cfg := DroneCatalog.preset(check_idx)
		var orig_wh := {}
		for n_wh in m_root.find_children("*", "MeshInstance3D", true, false):
			var mi_w := n_wh as MeshInstance3D
			if DroneCatalog.is_warhead_mesh_name(String(mi_w.name).to_lower(), str(m_root.get_meta("source_glb", ""))):
				orig_wh[mi_w] = mi_w.position
		DroneCatalog.apply_ufds_fpv_visibility(m_root, check_idx, p_cfg.get("fpv_cam_pos", Vector3.ZERO), false, true, false)
		var clutter_vis := 0
		var wh_vis_fpv := 0
		for n_ch in m_root.find_children("*", "MeshInstance3D", true, false):
			var mi_c := n_ch as MeshInstance3D
			var ln := String(mi_c.name).to_lower()
			if (ln.contains("arm_") or ln.contains("motor_") or ln.contains("duct")) and mi_c.visible:
				clutter_vis += 1
			if orig_wh.has(mi_c) and mi_c.visible:
				wh_vis_fpv += 1
		_check(clutter_vis == 0 and wh_vis_fpv > 0,
				"%s FPV hides arms/motors/ducts (%d) and shows warhead (%d)" % [p_cfg["id"], clutter_vis, wh_vis_fpv])
		DroneCatalog.apply_ufds_fpv_visibility(m_root, check_idx, Vector3.ZERO, true, true, false)
		var restored_ok := true
		for mi_k in orig_wh.keys():
			if not (mi_k as MeshInstance3D).position.is_equal_approx(orig_wh[mi_k] as Vector3):
				restored_ok = false
				break
		_check(restored_ok, "%s exterior restores authored warhead positions" % p_cfg["id"])
		holder.queue_free()

	# Verify fixed-wing/VTOL aircraft presets keep visible forward fuselage/wing silhouette in FPV
	# (wraith keeps its spinning nose tractor propeller visible while hiding rear/wing fans and lenses)
	for ac_idx in [4, 7, 8, 9, 13]:
		var ac_holder := Node3D.new()
		get_tree().root.add_child(ac_holder)
		var ac_root := DroneCatalog.attach_model(ac_holder, ac_idx)
		var ac_cfg := DroneCatalog.preset(ac_idx)
		GameSettings.hud_config["fpv_props"] = true
		DroneCatalog.apply_ufds_fpv_visibility(ac_root, ac_idx, ac_cfg.get("fpv_cam_pos", Vector3.ZERO), false, true, false)
		var airframe_vis := 0
		var clutter_vis := 0
		var wraith_front_prop_vis := 0
		for n_ac in ac_root.find_children("*", "MeshInstance3D", true, false):
			var mi_a := n_ac as MeshInstance3D
			var ln := String(mi_a.name).to_lower()
			if mi_a.is_visible_in_tree():
				if ac_idx == 13 and (ln.begins_with("frontprop_") or ln == "frontmotor" or ln == "frontspinner"):
					wraith_front_prop_vis += 1
				elif ln.contains("cam") or ln.contains("lens") or ln.contains("prop") or ln.contains("blade"):
					clutter_vis += 1
				else:
					airframe_vis += 1
		if ac_idx == 13:
			var fp := ac_root.find_child("NativeProp_FrontProp", true, false) as Node3D
			var rot_before := fp.rotation.y if fp != null else 0.0
			var spin_rpms := [15000.0, 15000.0, 15000.0, 15000.0]
			DroneCatalog.animate_propellers(ac_root, 0.05, spin_rpms)
			PropSysScript.update_fpv_prop_blur(ac_root, spin_rpms, true)
			var rot_after := fp.rotation.y if fp != null else 0.0
			var blur_disk := fp.get_node_or_null("FpvPropBlurDisk") as MeshInstance3D if fp != null else null
			var blur_on := blur_disk != null and blur_disk.is_visible_in_tree()
			GameSettings.hud_config["fpv_props"] = false
			DroneCatalog.apply_ufds_fpv_visibility(ac_root, ac_idx, ac_cfg.get("fpv_cam_pos", Vector3.ZERO), false, true, false)
			var front_off := fp == null or not fp.visible
			GameSettings.hud_config["fpv_props"] = true
			_check(airframe_vis > 0 and clutter_vis == 0 and wraith_front_prop_vis > 0 \
					and absf(rot_after - rot_before) > 0.1 and blur_on and front_off,
					"%s FPV shows nose wing (%d) + spinning front prop (%d, blur=%s, off=%s) with 0 lens/rear-prop clutter (%d)" % [
						ac_cfg["id"], airframe_vis, wraith_front_prop_vis, str(blur_on), str(front_off), clutter_vis])
		else:
			_check(airframe_vis > 0 and clutter_vis == 0,
					"%s FPV shows forward airframe silhouette (%d meshes) with 0 lens/prop clutter (%d)" % [ac_cfg["id"], airframe_vis, clutter_vis])
		ac_holder.queue_free()

	# Verify all 5 aircraft-type craft + 3 Uman freestyle craft disallow weapons even when drone_weapon is set
	Global.menu_settings["drone_weapon"] = "shotgun"
	for dis_idx in [4, 7, 8, 9, 10, 11, 12, 13]:
		var dis_cfg := DroneCatalog.preset(dis_idx)
		_check(not DroneCatalog.weapon_allowed(dis_idx), "%s weapon_allowed is false" % dis_cfg["id"])
		var dis_holder := Node3D.new()
		get_tree().root.add_child(dis_holder)
		var dis_root := DroneCatalog.attach_model(dis_holder, dis_idx)
		_check(dis_root.get_node_or_null("MountedWeaponVisual") == null,
				"%s mounts no MountedWeaponVisual" % dis_cfg["id"])
		dis_holder.queue_free()

	# Verify all 8 combat multirotor presets x all 4 weapons (32 combos) frame uniformly in FPV and restore 3P
	var weapon_ok_count := 0
	var weapon_fail_notes: Array[String] = []
	for w_preset in [0, 1, 2, 3, 5, 6, 14, 15]:
		_check(DroneCatalog.weapon_allowed(w_preset), "preset %d weapon_allowed is true" % w_preset)
		var w_cfg := DroneCatalog.preset(w_preset)
		var cam_pos: Vector3 = w_cfg.get("fpv_cam_pos", Vector3.ZERO)
		var cam_pitch: float = float(w_cfg.get("fpv_cam_pitch", 0.0))
		var cam_near: float = float(w_cfg.get("fpv_cam_near", 0.015))
		var cam_basis_inv := Basis(Vector3.RIGHT, deg_to_rad(cam_pitch)).inverse()
		for w_id in ["shotgun", "mg", "launcher", "rocket"]:
			Global.menu_settings["drone_weapon"] = w_id
			var w_holder := Node3D.new()
			get_tree().root.add_child(w_holder)
			var w_root := DroneCatalog.attach_model(w_holder, w_preset)
			var w_vis := w_root.get_node_or_null("MountedWeaponVisual") as Node3D
			if w_vis == null:
				weapon_fail_notes.append("%s/%s: missing MountedWeaponVisual" % [w_cfg["id"], w_id])
				w_holder.queue_free()
				continue
			DroneCatalog.apply_ufds_fpv_visibility(w_root, w_preset, cam_pos, false, false, true)
			DroneCatalog.apply_fpv_weapon_framing(w_vis, w_root, w_id, cam_pos, cam_pitch, true, true)
			var drone_xf := w_root.transform * w_vis.transform
			var fpv_scale := drone_xf.basis.get_scale().x
			var rel_cam := cam_basis_inv * (drone_xf.origin - cam_pos)
			var vis_meshes := 0
			for wm in w_vis.find_children("*", "MeshInstance3D", true, false):
				if (wm as MeshInstance3D).visible:
					vis_meshes += 1
			var scale_ok := fpv_scale >= 0.19 and fpv_scale <= 0.27
			var near_ok := (-rel_cam.z) > cam_near + 0.045
			DroneCatalog.apply_fpv_weapon_framing(w_vis, w_root, w_id, cam_pos, cam_pitch, false, true)
			var restored_3p := w_vis.transform.is_equal_approx(w_vis.get_meta("third_person_xf", Transform3D.IDENTITY) as Transform3D)
			if scale_ok and near_ok and vis_meshes > 0 and restored_3p:
				weapon_ok_count += 1
			else:
				weapon_fail_notes.append("%s/%s: scale=%.3f z=%.3f meshes=%d 3p=%s" % [w_cfg["id"], w_id, fpv_scale, rel_cam.z, vis_meshes, str(restored_3p)])
			w_holder.queue_free()
	_check(weapon_ok_count == 32, "all 32 multirotor x weapon combinations framed uniformly (%d/32; issues=%s)" % [weapon_ok_count, str(weapon_fail_notes)])

	# Restore original menu settings on disk (DroneCatalog.apply_to_drone saves Menu.cfg)
	Global.drone_preset = saved_preset
	Global.menu_settings["drone_preset"] = saved_preset
	Global.play_mode = saved_mode
	Global.combat_training = saved_ct
	Global.special_mission = saved_special
	Global.menu_settings["selected_map"] = saved_map
	Global.menu_settings["drone_weapon"] = saved_weapon
	Global.menu_settings["fiber_optic_mode"] = saved_fiber
	Global.save_menu_settings()
	GameSettings.hud_config["fpv_props"] = saved_props
	GameSettings.hud_config["prop_damage"] = saved_prop_dmg
	GameSettings.set_camera_tilt(0, saved_tilt, false)
	OS.unset_environment("DRONE_NO_RECORD")

	print("[", TEST_NAME, "] SUMMARY passes=", _passes, " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
