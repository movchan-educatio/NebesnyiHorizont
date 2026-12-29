extends Node3D

## Comprehensive automated QA test for Sky Horizon Update 1 (v2.0):
##  1. MapRegistry canonical IDs, alias normalization & scene paths
##  2. TerrainHeightQuery decoupled from 10k-line frontline_terrain.gd
##  3. DroneEngineeringSpec physics math, persistence & FullVersion gating
##  4. BetaflightTuning 4.5 presets, CRC16 BF1-... codes & FlightController binding
##  5. WindFieldSystem spatial altitude/wake profiles
##  6. Live Drone1 integration (engineering + Betaflight + VRS state)
##  7. RebSystem fiber-optic accumulated path spool & snap physics
##  8. DvrFlightRecorder (.shdvr round-trip) + DvrReplayStudio (6 cams) + BlackboxHud + 0 orphans

const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const TerrainQueryScript := preload("res://scripts/util/terrain_height_query.gd")
const EngineeringSpecScript := preload("res://workshop/scripts/drone_engineering_spec.gd")
const BetaflightTuningScript := preload("res://workshop/scripts/betaflight_tuning.gd")
const WindFieldScript := preload("res://scripts/level/wind_field_system.gd")
const DvrRecorderScript := preload("res://scripts/replay/dvr_flight_recorder.gd")
const DvrStudioScript := preload("res://scripts/replay/dvr_replay_studio.gd")
const RebScript := preload("res://combat/reb_system.gd")
const DroneScene := preload("res://drone/drones/Drone1.tscn")

var _pass_count: int = 0
var _fail_count: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass_count += 1
		print("[QA_V20 PASS] ", msg)
	else:
		_fail_count += 1
		printerr("[QA_V20 FAIL] ", msg)


func _ready() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await get_tree().process_frame
	_test_map_registry()
	_test_terrain_height_query()
	_test_drone_engineering_spec()
	_test_betaflight_tuning()
	_test_wind_field_system()
	await _test_live_drone_integration()
	await _test_reb_fiber_physics()
	await _test_dvr_and_replay_studio()
	if "--with-lis-ram" in OS.get_cmdline_user_args():
		await _test_lis_live_ram_and_dvr()

	await get_tree().process_frame
	await get_tree().process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "Zero orphan nodes after full v2.0 test suite (orphans=%d)" % orphans)
	print("[QA_V20 SUMMARY] passed=%d failures=%d" % [_pass_count, _fail_count])
	get_tree().quit(0 if _fail_count == 0 else 1)


func _test_map_registry() -> void:
	_check(MapRegistryScript.normalize_id("lis") == "lis_forest_freestyle", "Alias 'lis' -> 'lis_forest_freestyle'")
	_check(MapRegistryScript.normalize_id("oil_rig") == "oilrig", "Alias 'oil_rig' -> 'oilrig'")
	_check(MapRegistryScript.normalize_id("AIRPORT") == "airport", "Case-insensitive 'AIRPORT' -> 'airport'")
	_check(MapRegistryScript.get_unlock_id("lis") == "map_lis_forest_freestyle", "Unlock ID for 'lis' matches Progress/FullVersion")
	_check(not MapRegistryScript.supports_combat("oil_rig"), "OilRig combat disabled via normalized alias")
	_check(MapRegistryScript.supports_combat("lis"), "Lis combat enabled via normalized alias")
	for cid in MapRegistryScript.ACTIVE_MAP_IDS:
		var sp := MapRegistryScript.get_scene_path(cid)
		_check(ResourceLoader.exists(sp), "Active map scene exists: %s -> %s" % [cid, sp])
		_check(not MapRegistryScript.get_label(cid, false).is_empty() and not MapRegistryScript.get_label(cid, true).is_empty(),
				"Bilingual UA/EN labels present for %s" % cid)


func _test_terrain_height_query() -> void:
	_check(is_equal_approx(TerrainQueryScript.height_at("airport", 10.0, 20.0), 0.12), "TerrainHeightQuery airport tarmac = 0.12")
	_check(is_equal_approx(TerrainQueryScript.height_at("ruins", 0.0, 0.0), 0.0), "TerrainHeightQuery ruins fallback = 0.0")
	_check(is_equal_approx(TerrainQueryScript.water_level("lis"), -12.0), "TerrainHeightQuery lis water_level = -12.0")
	_check(TerrainQueryScript.forest_is_water(33.3, 0.0, -12.5), "TerrainHeightQuery forest_is_water detects river channel")
	_check(not TerrainQueryScript.forest_is_water(33.3, 0.0, 5.0), "TerrainHeightQuery forest_is_water dry above water")
	_check(TerrainQueryScript.hall_site("ruins").is_empty(), "TerrainHeightQuery hall_site empty on authored map")
	_check(not ResourceLoader.has_cached("res://scripts/util/frontline_terrain.gd"),
			"frontline_terrain.gd NOT preloaded for active authored maps")


func _test_drone_engineering_spec() -> void:
	var preset_idx := 11 # Freestyle 5"
	var orig := EngineeringSpecScript.get_spec(preset_idx)
	var stock_m := EngineeringSpecScript.compute_metrics(preset_idx, EngineeringSpecScript.make_default_spec())
	var race_spec := {
		"enabled": true,
		"motors": "race_high_kv",
		"props": "tri_blade_race",
		"battery": "lipo_6s_1300",
		"vtx_link": "analog_lr",
	}
	var race_m := EngineeringSpecScript.compute_metrics(preset_idx, race_spec)
	_check(float(race_m["twr"]) > float(stock_m["twr"]), "Race build increases TWR (%.2f > %.2f)" % [float(race_m["twr"]), float(stock_m["twr"])])
	_check(float(race_m["vtx_range_m"]) > float(stock_m["vtx_range_m"]), "Analog LR increases VTX range")

	var lr_spec := {
		"enabled": true,
		"motors": "longrange_2807",
		"props": "bi_blade_eco",
		"battery": "liion_6s2p_8400",
		"vtx_link": "fiber_spool",
	}
	var lr_m := EngineeringSpecScript.compute_metrics(preset_idx, lr_spec)
	_check(float(lr_m["flight_time_min"]) > float(stock_m["flight_time_min"]) * 1.5,
			"Li-Ion 8400 LR dramatically boosts flight time (%.1f vs %.1f min)" % [float(lr_m["flight_time_min"]), float(stock_m["flight_time_min"])])
	_check(bool(lr_m["ew_immune"]), "Fiber spool sets ew_immune = true")

	var err := EngineeringSpecScript.save_spec(preset_idx, race_spec)
	_check(err == OK, "DroneEngineeringSpec save_spec returns OK")
	EngineeringSpecScript.reload_from_disk()
	var loaded := EngineeringSpecScript.get_spec(preset_idx)
	_check(bool(loaded["enabled"]) and str(loaded["motors"]) == "race_high_kv", "DroneEngineeringSpec persists across reload")
	EngineeringSpecScript.save_spec(preset_idx, orig)


func _test_betaflight_tuning() -> void:
	var preset_idx := 11
	var orig_has := BetaflightTuningScript.has_profile(preset_idx)
	var orig := BetaflightTuningScript.get_profile(preset_idx)

	var race := BetaflightTuningScript.get_preset_profile("race")
	var cine := BetaflightTuningScript.get_preset_profile("cinematic")
	_check(float((race["pid_roll"] as Array)[0]) > float((cine["pid_roll"] as Array)[0]), "Race P > Cinematic P")
	_check(float(race["ff_gain"]) > float(cine["ff_gain"]), "Race Feedforward > Cinematic Feedforward")

	var code := BetaflightTuningScript.encode_code(race)
	_check(code.begins_with("BF1-"), "Encoded BF1 code starts with BF1-: %s" % code)
	var dec := BetaflightTuningScript.decode_code(code)
	_check(bool(dec.get("ok", false)), "Valid BF1 code decodes cleanly")
	var dp: Dictionary = dec.get("profile", {}) as Dictionary
	_check(is_equal_approx(float(dp.get("tpa_rate", 0.0)), float(race["tpa_rate"])), "BF1 round-trip preserves TPA rate")
	_check(is_equal_approx(float(dp.get("anti_gravity_gain", 0.0)), float(race["anti_gravity_gain"])), "BF1 round-trip preserves Anti-Gravity")

	# Tamper CRC check
	var tampered := code.substr(0, code.length() - 1) + ("0" if not code.ends_with("0") else "F")
	var bad_dec := BetaflightTuningScript.decode_code(tampered)
	_check(not bool(bad_dec.get("ok", true)) and str(bad_dec.get("error", "")) == "crc_mismatch",
			"Corrupted BF1 code rejected with crc_mismatch")

	var serr := BetaflightTuningScript.save_profile(preset_idx, race)
	_check(serr == OK, "BetaflightTuning save_profile returns OK")
	BetaflightTuningScript.reload_from_disk()
	var loaded := BetaflightTuningScript.get_profile(preset_idx)
	_check(is_equal_approx(float(loaded["tpa_breakpoint"]), float(race["tpa_breakpoint"])), "BetaflightTuning persists across reload")

	if orig_has:
		BetaflightTuningScript.save_profile(preset_idx, orig)
	else:
		BetaflightTuningScript.reset_profile(preset_idx)


func _test_wind_field_system() -> void:
	var wf := WindFieldScript.new()
	var w_clear := wf.sample_wind(Vector3(10, 20, 10), 0.0, 0, "ruins", 1.0, 0.5)
	var w_storm := wf.sample_wind(Vector3(10, 20, 10), 0.0, 2, "ruins", 1.0, 0.5)
	_check(w_storm.length() > w_clear.length() * 2.5, "WindFieldSystem storm >> clear (%.2f vs %.2f)" % [w_storm.length(), w_clear.length()])

	wf.reset()
	var w_canopy := wf.sample_wind(Vector3(0, 5.0, 0), 0.0, 1, "lis_forest_freestyle", 1.0, 0.2)
	wf.reset()
	var w_ridge := wf.sample_wind(Vector3(0, 32.0, 0), 0.0, 1, "lis_forest_freestyle", 1.0, 0.2)
	_check(w_ridge.length() > w_canopy.length() * 1.8, "Forest canopy shields wind below 14m vs ridge (%.2f vs %.2f)" % [w_ridge.length(), w_canopy.length()])

	wf.reset()
	var w_oil := wf.sample_wind(Vector3(25, 18, -15), 0.0, 0, "oilrig", 1.0, 0.3)
	_check(w_oil.length() > 0.5 and wf.get_last_turbulence() > 0.0, "OilRig offshore wind & shear active")


func _test_live_drone_integration() -> void:
	var preset_idx := 11
	var orig_eng := EngineeringSpecScript.get_spec(preset_idx)
	var orig_bf_has := BetaflightTuningScript.has_profile(preset_idx)
	var orig_bf := BetaflightTuningScript.get_profile(preset_idx)

	EngineeringSpecScript.save_spec(preset_idx, {
		"enabled": true,
		"motors": "race_high_kv",
		"props": "quad_blade_grip",
		"battery": "liion_6s2p_8400",
		"vtx_link": "fiber_spool",
	})
	BetaflightTuningScript.save_profile(preset_idx, BetaflightTuningScript.get_preset_profile("race"))

	var d := DroneScene.instantiate() as Drone
	d.name = "TestDroneV20"
	add_child(d)
	await get_tree().physics_frame
	d.current_preset_index = preset_idx
	d.apply_preset_physics(DroneCatalog.preset(preset_idx))

	_check(d.engineering_custom_active, "Live Drone activated custom Workshop Pro engineering")
	_check(d.engineering_ew_immune, "Live Drone inherited fiber_spool EW immunity")
	_check(d.battery_chemistry == 1 and d.battery_capacity_mah > 8000.0,
			"Live Drone applied Li-Ion 8400 pack (mah=%.0f)" % d.battery_capacity_mah)
	_check(d.flight_controller != null and is_equal_approx(d.flight_controller.pid_roll_p, 92.0),
			"Live FlightController applied Betaflight Race Roll P=92")
	_check(d.flight_controller != null and is_equal_approx(d.flight_controller.anti_gravity_gain, 3.4),
			"Live FlightController applied Betaflight Race Anti-Gravity=3.4")

	d.queue_free()
	await get_tree().process_frame
	EngineeringSpecScript.save_spec(preset_idx, orig_eng)
	if orig_bf_has:
		BetaflightTuningScript.save_profile(preset_idx, orig_bf)
	else:
		BetaflightTuningScript.reset_profile(preset_idx)


func _test_reb_fiber_physics() -> void:
	var dummy_drone := Node3D.new()
	dummy_drone.name = "Drone"
	dummy_drone.set_meta("test_marker", true)
	# Provide a minimal script-less object with global_position; enable global fiber mode
	add_child(dummy_drone)
	var prev_fiber := bool(Global.menu_settings.get("fiber_optic_mode", false))
	Global.menu_settings["fiber_optic_mode"] = true

	var reb := RebScript.new()
	reb.name = "TestReb"
	reb.home_position = Vector3.ZERO
	reb.use_own_position_as_home = false
	add_child(reb)
	reb._drone = dummy_drone
	reb.reset_fiber_state()

	# Simulate 100 m of flight path in 10 m steps
	for step in range(1, 12):
		dummy_drone.global_position = Vector3(float(step) * 10.0, 15.0, 0.0)
		reb._update_fiber_tether_physics(0.5, dummy_drone.global_position)
	_check(reb.fiber_deployed_m >= 95.0, "RebSystem tracks accumulated fiber spool path (%.1fm)" % reb.fiber_deployed_m)
	_check(reb.fiber_remaining_m < RebScript.FIBER_SPOOL_LIMIT_M - 90.0, "RebSystem decrements remaining spool meters")

	# Deplete spool to trigger realistic snap
	reb.fiber_deployed_m = RebScript.FIBER_SPOOL_LIMIT_M - 2.0
	dummy_drone.global_position += Vector3(10.0, 0.0, 0.0)
	reb._update_fiber_tether_physics(0.5, dummy_drone.global_position)
	_check(reb.fiber_snapped and reb.failsafe, "Spool depletion triggers fiber_snapped + failsafe")

	reb.reset_fiber_state()
	_check(not reb.fiber_snapped and is_equal_approx(reb.fiber_deployed_m, 0.0), "reset_fiber_state clears spool & snap")

	Global.menu_settings["fiber_optic_mode"] = prev_fiber
	reb.queue_free()
	dummy_drone.queue_free()
	await get_tree().process_frame


func _test_dvr_and_replay_studio() -> void:
	var rec := DvrRecorderScript.new()
	rec.name = "TestRecorder"
	add_child(rec)
	rec.start_session(null, "oilrig", 11, null)
	for i in range(180):
		var t := float(i) / 60.0
		var pos := Vector3(sin(t) * 18.0, 8.0 + cos(t * 2.0) * 3.0, cos(t) * 18.0)
		var rot := Vector3(sin(t) * 0.35, t * 0.8, cos(t) * 0.45)
		var vel := Vector3(cos(t) * 18.0, -sin(t * 2.0) * 6.0, -sin(t) * 18.0)
		var gyro := Vector3(sin(t * 4.0) * 180.0, cos(t * 3.0) * 120.0, sin(t * 5.0) * 240.0)
		var sp := gyro * 0.92
		var sticks := Vector4(0.55 + sin(t) * 0.2, cos(t) * 0.4, sin(t) * 0.5, cos(t * 2.0) * 0.6)
		var meta := Vector4(24.2 - t * 0.08, 42.0, 0.96, 0.05)
		rec.record_raw_sample(t, pos, rot, vel, gyro, sp, sticks, meta, 1)
		if i == 10:
			rec.mark_event("ARM", "ARM")
		elif i == 90:
			rec.mark_event("GATE", "GATE #1")
	var clip := rec.stop_and_snapshot()
	_check(int(clip.get("frame_count", 0)) == 180, "DvrFlightRecorder captured exact 180 frames")
	_check((clip.get("events", []) as Array).size() == 2, "DvrFlightRecorder preserved 2 timeline markers")

	var saved_path := DvrRecorderScript.save_clip_file(clip, "qa_v20_test_clip.shdvr")
	_check(not saved_path.is_empty() and FileAccess.file_exists(saved_path), "Saved compressed .shdvr file: %s" % saved_path)
	var loaded_clip := DvrRecorderScript.load_clip_file(saved_path)
	_check(int(loaded_clip.get("frame_count", 0)) == 180 and str(loaded_clip.get("map_id", "")) == "oilrig",
			"Loaded .shdvr matches frame_count=180 and map_id=oilrig")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))

	var studio := DvrStudioScript.new()
	studio.name = "TestStudio"
	add_child(studio)
	var opened := studio.open_with_clip(self, loaded_clip)
	_check(opened, "DvrReplayStudio opened cleanly with loaded .shdvr clip")
	for cm in range(6):
		studio.set_camera_mode(cm)
		studio._process(0.05)
	_check(studio._replay_cam != null and is_instance_valid(studio._replay_cam), "DvrReplayStudio cycled all 6 camera modes")
	studio.close_studio()
	rec.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_lis_live_ram_and_dvr() -> void:
	var before_mb := float(OS.get_static_memory_usage()) / 1048576.0
	var packed := load("res://sceneries/LisLevel.tscn") as PackedScene
	_check(packed != null, "LisLevel.tscn loads cleanly")
	if packed == null:
		return
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	var lvl := packed.instantiate() as Node3D
	lvl.name = "LisLiveProbe"
	add_child(lvl)
	var t0 := Time.get_ticks_msec()
	while lvl.get_node_or_null("DvrFlightRecorder") == null and Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
	for _i in range(20):
		await get_tree().physics_frame
	var loaded_mb := float(OS.get_static_memory_usage()) / 1048576.0
	var peak_mb := float(OS.get_static_memory_peak_usage()) / 1048576.0
	print("[LIS_RAM_V20] before=%.1fMB loaded=%.1fMB peak=%.1fMB load_ms=%d" % [
		before_mb, loaded_mb, peak_mb, Time.get_ticks_msec() - t0
	])
	_check(lvl.has_method("has_dvr_replay") and bool(lvl.call("has_dvr_replay")),
			"Live LisLevel recorded DVR frames automatically")
	var opened := bool(lvl.call("open_dvr_replay_studio"))
	_check(opened, "Live LisLevel opened DvrReplayStudio cleanly")
	var studio_node := lvl.get_node_or_null("DvrReplayStudio")
	if studio_node != null and studio_node.has_method("close_studio"):
		studio_node.call("close_studio")
	lvl.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var mem_mgr := load("res://scripts/util/memory_manager.gd")
	if mem_mgr != null:
		mem_mgr.call("prepare_for_map_switch", "menu", true)
	await get_tree().process_frame
	var after_mb := float(OS.get_static_memory_usage()) / 1048576.0
	print("[LIS_RAM_V20] after_cleanup=%.1fMB" % after_mb)
	_check(loaded_mb < 900.0, "LisLevel live static RAM below old 975-1016MB peak (got %.1fMB)" % loaded_mb)
