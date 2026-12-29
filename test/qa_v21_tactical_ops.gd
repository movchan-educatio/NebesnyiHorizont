extends Node3D

## Comprehensive automated QA test for Sky Horizon Update 2 (v2.1):
## "Tactical Operations 2.0 & Dynamic Battlefield"
##  1. ArmorHitbox directional zones, Cope Cage ("Mangal") absorption/breach & BDA
##  2. BattlefieldDirector radar -> AA/infantry handoff & smoke screen optical vs FLIR LOS
##  3. C-UAS Infantry (shotgun & anti-drone EW rifle) + Mobile EW Truck
##  4. EW 2.0: Dynamic moving jammers, FriendlyRelayDrone dual-path LOS & FHSS frequency hopping
##  5. Career 2.0 (15 ranks, 24 medals), Procedural Daily Contracts & Recon -> Strike chain
##  6. Map #5 Mountain Hydro Dam ("mountain_dam"): live scene load, 3 hollow spillway tunnels
##     physics clearance, 12 Dam Dive gates, canyon wind shear & RAM <= 450 MB budget
##  7. DayNightCycle (Dawn/Day/Dusk/Night) + Physical FLIR thermal pass through smoke & darkness
##  8. Clean teardown & 0 orphan nodes

const ArmorHitboxScript := preload("res://combat/armor_hitbox.gd")
const BattlefieldDirectorScript := preload("res://combat/battlefield_director.gd")
const FriendlyRelayDroneScript := preload("res://combat/relay_drone.gd")
const RebScript := preload("res://combat/reb_system.gd")
const ReconStrikeChainScript := preload("res://combat/recon_strike_chain.gd")
const CareerScript := preload("res://scripts/career/career_progression.gd")
const ContractScript := preload("res://scripts/career/contract_manager.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const TerrainQueryScript := preload("res://scripts/util/terrain_height_query.gd")
const WindFieldScript := preload("res://scripts/level/wind_field_system.gd")
const DayNightCycleScript := preload("res://scripts/level/day_night_cycle.gd")
const ThermalVisionScript := preload("res://scripts/level/thermal_vision_system.gd")
const DamBuilderScript := preload("res://maps/mountain_dam/scripts/mountain_dam_builder.gd")
const VehicleScript := preload("res://combat/vehicle.gd")
const InfantryScript := preload("res://combat/enemy_infantry.gd")

var _pass_count: int = 0
var _fail_count: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass_count += 1
		print("[QA_V21 PASS] ", msg)
	else:
		_fail_count += 1
		printerr("[QA_V21 FAIL] ", msg)


func _ready() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await get_tree().process_frame
	_test_armor_hitbox_and_cope_cage()
	await _test_battlefield_director_radar_and_smoke()
	await _test_ew20_mobile_jammer_relay_and_fhss()
	_test_career_20_and_contracts()
	await _test_recon_strike_chain()
	_test_day_night_cycle()
	await _test_physical_flir_and_cuas()
	await _test_mountain_dam_live_and_ram()

	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "Zero orphan nodes after full v2.1 test suite (orphans=%d)" % orphans)
	print("[QA_V21 SUMMARY] passed=%d failures=%d" % [_pass_count, _fail_count])
	get_tree().quit(0 if _fail_count == 0 else 1)


func _test_armor_hitbox_and_cope_cage() -> void:
	var ah := ArmorHitboxScript.new()
	var tank_box := Vector3(4.32, 2.88, 9.12)
	ah.configure(ArmorHitboxScript.KIND_TANK, tank_box, true)
	_check(ah.has_cope_cage and not ah.cope_cage_breached and ah.cope_cage_hp > 200.0,
			"Tank ArmorHitbox initialized with intact Cope Cage (HP=%.0f)" % ah.cope_cage_hp)

	# 1. Heavy frontal glacis (-Z)
	var bda_front := ah.evaluate_hit(Vector3(0.0, 1.2, -3.8), 100.0, false)
	_check(int(bda_front["zone"]) == ArmorHitboxScript.Zone.FRONT_GLACIS and float(bda_front["multiplier"]) < 0.65,
			"Frontal glacis mitigates damage (mult=%.2f)" % float(bda_front["multiplier"]))

	# 2. First top-down hit absorbed by intact Cope Cage
	var bda_cage1 := ah.evaluate_hit(Vector3(0.0, 3.1, 0.0), 150.0, true)
	_check(bool(bda_cage1["cage_blocked"]) and not bool(bda_cage1["cage_destroyed"]) and float(bda_cage1["multiplier"]) < 0.5,
			"Intact Cope Cage absorbs first top-down strike (mult=%.2f, hp_left=%.0f)" % [float(bda_cage1["multiplier"]), float(bda_cage1["cage_hp_left"])])

	# 3. Second heavy top-down hit breaches Cope Cage
	var bda_cage2 := ah.evaluate_hit(Vector3(0.0, 3.1, 0.0), 150.0, true)
	_check(bool(bda_cage2["cage_destroyed"]) and ah.cope_cage_breached and str(bda_cage2["subsystem_effect"]) == "CAGE_BREACHED",
			"Second top-down hit breaches Cope Cage (CAGE_BREACHED)")

	# 4. Subsequent roof hit penetrates roof hatch cleanly
	var bda_roof := ah.evaluate_hit(Vector3(0.0, 2.7, 0.0), 100.0, true)
	_check(int(bda_roof["zone"]) == ArmorHitboxScript.Zone.ROOF_HATCH and float(bda_roof["multiplier"]) >= 1.5,
			"Post-breach roof hit penetrates turret hatch (mult=%.2f)" % float(bda_roof["multiplier"]))

	# 5. Low-angle rear engine deck (+Z) triggers MOBILITY_KILL
	var bda_eng := ah.evaluate_hit(Vector3(0.0, 1.4, 3.2), 100.0, false)
	_check(int(bda_eng["zone"]) == ArmorHitboxScript.Zone.REAR_ENGINE and str(bda_eng["subsystem_effect"]) == "MOBILITY_KILL" and float(bda_eng["multiplier"]) >= 1.7,
			"Rear engine deck hit triggers MOBILITY_KILL (mult=%.2f)" % float(bda_eng["multiplier"]))

	# 6. Ammo rack hit triggers AMMO_COOKOFF
	var bda_ammo := ah.evaluate_hit(Vector3(1.2, 1.6, 0.0), 100.0, false)
	_check(int(bda_ammo["zone"]) == ArmorHitboxScript.Zone.AMMO_RACK and str(bda_ammo["subsystem_effect"]) == "AMMO_COOKOFF" and float(bda_ammo["multiplier"]) >= 1.85,
			"Ammo rack hit triggers AMMO_COOKOFF (mult=%.2f)" % float(bda_ammo["multiplier"]))

	# 7. Optics / radar hit disables optics
	var bda_opt := ah.evaluate_hit(Vector3(0.0, 2.4, -1.6), 100.0, false)
	_check(int(bda_opt["zone"]) == ArmorHitboxScript.Zone.OPTICS_RADAR and ah.optics_destroyed,
			"Optics/radar hit triggers OPTICS_DESTROYED")

	# 8. Attach physical cope cage mesh cleanly
	var host := Node3D.new()
	add_child(host)
	var cage_node := ah.attach_cope_cage_mesh(host)
	_check(cage_node != null and cage_node.get_child_count() >= 10,
			"Cope Cage procedural 3D slat mesh attached (%d bars)" % (cage_node.get_child_count() if cage_node != null else 0))
	var toast_ua := ArmorHitboxScript.format_bda_toast(bda_ammo, false)
	var toast_en := ArmorHitboxScript.format_bda_toast(bda_ammo, true)
	_check(toast_ua.contains("ДЕТОНАЦІЯ") and toast_en.contains("AMMO RACK"), "Localized UA/EN BDA toast formatting valid")
	host.queue_free()


func _test_battlefield_director_radar_and_smoke() -> void:
	var dir := BattlefieldDirectorScript.new()
	dir.name = "TestDirector"
	add_child(dir)
	var severed_count := [0]
	dir.radar_link_severed.connect(func(_n: String) -> void: severed_count[0] += 1)

	var radar_src := Node3D.new()
	radar_src.name = "SamRadarUnit"
	radar_src.position = Vector3(20.0, 0.0, 0.0)
	add_child(radar_src)
	dir.report_radar_detection(radar_src, Vector3(0.0, 35.0, -80.0), Vector3(10.0, 0.0, 0.0), 1.0)
	_check(dir.has_active_radar_track(), "BattlefieldDirector holds live radar detection track")

	var cue := dir.query_shared_target(Vector3(60.0, 0.0, 10.0))
	_check(not cue.is_empty() and float(cue.get("range_mult", 1.0)) > 1.15,
			"Allied AA/infantry receives radar handoff cue (range_mult=%.2f)" % float(cue.get("range_mult", 0.0)))

	# Destroy radar source -> link severed on next physics tick
	radar_src.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not dir.has_active_radar_track() and severed_count[0] == 1,
			"Destroying radar source severs BattlefieldDirector handoff track")

	# Smoke screen blocks optical LOS, but FLIR sees right through it!
	var smoke_node := dir.deploy_smoke_screen(self, Vector3(0.0, 0.0, -30.0), Vector3.FORWARD, 12.0, 14.0)
	_check(smoke_node != null and dir.active_smoke_count() == 1, "Tactical smoke screen deployed cleanly")
	var opt_blocked := dir.is_los_obscured_by_smoke(Vector3(0.0, 4.0, 0.0), Vector3(0.0, 3.0, -60.0), false)
	var flir_blocked := dir.is_los_obscured_by_smoke(Vector3(0.0, 4.0, 0.0), Vector3(0.0, 3.0, -60.0), true)
	_check(opt_blocked and not flir_blocked, "Smoke obscures optical LOS while Physical FLIR penetrates smoke cleanly")

	dir.set_flir_active(true)
	var smat: StandardMaterial3D = smoke_node.get_meta("smoke_material") as StandardMaterial3D
	_check(smat != null and smat.albedo_color.a < 0.15,
			"FLIR activation drops smoke cloud alpha to IR-transmissive (a=%.2f)" % (smat.albedo_color.a if smat != null else 1.0))
	dir.set_flir_active(false)
	_check(smat != null and smat.albedo_color.a > 0.70, "Disabling FLIR restores dense optical smoke opacity")

	dir.queue_free()
	await get_tree().process_frame


func _test_ew20_mobile_jammer_relay_and_fhss() -> void:
	var prev_fiber := bool(Global.menu_settings.get("fiber_optic_mode", false))
	Global.menu_settings["fiber_optic_mode"] = false
	var prev_ll: Variant = GameSettings.hud_config.get("link_limit", true)
	var prev_rz: Variant = GameSettings.hud_config.get("reb_zones", true)
	GameSettings.hud_config["link_limit"] = true
	GameSettings.hud_config["reb_zones"] = true

	var drone_stub := Node3D.new()
	drone_stub.name = "Drone"
	drone_stub.add_to_group("player_drone")
	drone_stub.position = Vector3(0.0, 12.0, -140.0)
	add_child(drone_stub)

	# Solid concrete wall at Z = -70 blocking direct LOS between Home (0, 2, 0) and Drone (0, 12, -140)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wshape := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(120.0, 55.0, 8.0)
	wshape.shape = wbox
	wall.add_child(wshape)
	wall.position = Vector3(0.0, 25.0, -70.0)
	add_child(wall)

	var reb := RebScript.new()
	reb.name = "TestRebV21"
	reb.use_own_position_as_home = false
	reb.home_position = Vector3(0.0, 1.0, 0.0)
	reb.limits_enabled = true
	reb.reb_zones_enabled = true
	add_child(reb)
	reb._drone = drone_stub
	await get_tree().physics_frame
	for _i in range(12):
		reb._los_timer = 0.0
		reb._physics_process(0.1)
	var lq_blocked := reb.link_quality
	_check(reb.blocked and lq_blocked < 0.72, "Terrain wall blocks direct LOS without relay (lq=%.2f)" % lq_blocked)

	# Deploy Friendly High-Altitude Relay Drone above the wall -> bridges LOS!
	var relay := FriendlyRelayDroneScript.new()
	relay.name = "TestRelay"
	add_child(relay)
	relay.configure_orbit(Vector3(0.0, 0.0, -70.0), 30.0, 130.0, 0.0, 780.0)
	reb.relay_node = relay
	for _i in range(14):
		reb._los_timer = 0.0
		reb._physics_process(0.1)
	_check(reb.relay_active and not reb.blocked and reb.link_quality > lq_blocked + 0.15,
			"FriendlyRelayDrone bridges occluded canyon LOS (lq %.2f -> %.2f)" % [lq_blocked, reb.link_quality])

	# Register Mobile EW dynamic jammer right beside the drone
	var ew_emitter := Node3D.new()
	ew_emitter.position = Vector3(0.0, 6.0, -135.0)
	add_child(ew_emitter)
	reb.register_dynamic_jammer("test_mobile_ew", ew_emitter, 200.0, 0.95, false)
	for _i in range(12):
		reb._physics_process(0.1)
	var ew_before_hop := reb.in_ew
	_check(reb.mobile_ew_active and ew_before_hop > 0.35,
			"Mobile EW dynamic jammer actively degrades signal (in_ew=%.2f)" % ew_before_hop)

	# Trigger FHSS Frequency Hop -> slashes jamming significantly!
	var hop := reb.trigger_frequency_hop()
	_check(bool(hop.get("ok", false)) and reb.fhss_band_index == 1 and reb.fhss_shield > 0.5,
			"FHSS Frequency Hop switches channel to %s (shield=%.2f)" % [str(hop.get("band", "")), reb.fhss_shield])
	reb._physics_process(0.05)
	var ew_after_hop := reb.in_ew
	_check(ew_after_hop < ew_before_hop * 0.55,
			"FHSS slashes active EW jamming (%.2f -> %.2f)" % [ew_before_hop, ew_after_hop])
	var hop_cd := reb.trigger_frequency_hop()
	_check(not bool(hop_cd.get("ok", true)), "FHSS cooldown prevents instant spam hopping")

	# Destroy / remove Mobile EW emitter -> dynamic jammer auto-clears!
	ew_emitter.queue_free()
	await get_tree().process_frame
	reb._physics_process(0.1)
	_check(reb.get_dynamic_jammer_count() == 0 and not reb.mobile_ew_active,
			"Destroying Mobile EW emitter automatically clears dynamic jamming dome")

	Global.menu_settings["fiber_optic_mode"] = prev_fiber
	GameSettings.hud_config["link_limit"] = prev_ll
	GameSettings.hud_config["reb_zones"] = prev_rz
	relay.queue_free()
	reb.queue_free()
	wall.queue_free()
	drone_stub.queue_free()
	await get_tree().process_frame


func _test_career_20_and_contracts() -> void:
	var prev_no_rec := OS.get_environment("DRONE_NO_RECORD")
	OS.unset_environment("DRONE_NO_RECORD")

	_check(CareerScript.RANKS.size() == 15, "CareerProgression defines exact 15 pilot ranks")
	_check(CareerScript.MEDALS.size() == 24, "CareerProgression defines exact 24 tactical medals")

	var prev_xp := -1
	var monotonic := true
	for r in CareerScript.RANKS:
		var rxp := int(r["xp"])
		if rxp <= prev_xp:
			monotonic = false
		prev_xp = rxp
	_check(monotonic, "All 15 Career 2.0 rank XP thresholds strictly increase")

	var r_low := Global.get_pilot_rank_info(0)
	var r_mid := Global.get_pilot_rank_info(9800)
	var r_max := Global.get_pilot_rank_info(40000)
	_check(int(r_low["rank_id"]) == 1 and int(r_mid["rank_id"]) == 9 and int(r_max["rank_id"]) == 15,
			"Global.get_pilot_rank_info maps XP across all 15 ranks (1 / 9 / 15)")

	CareerScript.qa_reset()
	var unlocked1 := CareerScript.increment_stat("kills_armor", 10, true)
	_check(CareerScript.is_medal_unlocked("first_blood") and CareerScript.is_medal_unlocked("armor_hunter") and unlocked1.size() >= 2,
			"CareerProgression unlocks medals dynamically on stat thresholds")
	CareerScript.increment_stat("bda_ammo_cookoffs", 3, true)
	CareerScript.reload_from_disk()
	_check(CareerScript.is_medal_unlocked("ammo_cookoff") and CareerScript.get_stat("bda_ammo_cookoffs") == 3,
			"CareerProgression persists stats and medals across disk reload")

	# Procedural Daily Contracts
	ContractScript.qa_reset()
	var day_a := ContractScript.get_daily_contracts("2026-12-29")
	var day_b := ContractScript.get_daily_contracts("2026-12-30")
	_check(day_a.size() == 3 and day_b.size() == 3, "ContractManager generates 3 daily contracts per date")
	_check(str(day_a[0]["id"]) != str(day_b[0]["id"]), "Procedural contracts rotate deterministically across calendar days")
	var first_ev := str(day_a[0]["event"])
	var first_tgt := int(day_a[0]["target"])
	var done_list := ContractScript.report_event(first_ev, first_tgt, "2026-12-29")
	_check(done_list.size() == 1 and bool(done_list[0]["completed"]),
			"ContractManager tracks progress & completes daily contract (%s)" % first_ev)
	ContractScript.reload_from_disk("2026-12-29")
	var reloaded := ContractScript.get_daily_contracts("2026-12-29")
	_check(bool(reloaded[0]["completed"]), "Daily contract completion persists across reload")

	# Clean up test profile data
	CareerScript.qa_reset()
	ContractScript.qa_reset()
	if not prev_no_rec.is_empty():
		OS.set_environment("DRONE_NO_RECORD", prev_no_rec)


func _test_recon_strike_chain() -> void:
	var dir := BattlefieldDirectorScript.new()
	add_child(dir)
	var drone_stub := Node3D.new()
	drone_stub.position = Vector3(0.0, 25.0, 0.0)
	add_child(drone_stub)

	var hvt1 := Node3D.new()
	hvt1.name = "HVT_1"
	hvt1.position = Vector3(0.0, 2.0, -70.0)
	add_child(hvt1)
	var hvt2 := Node3D.new()
	hvt2.name = "HVT_2"
	hvt2.position = Vector3(8.0, 2.0, -85.0)
	add_child(hvt2)

	# Smoke between drone and HVTs blocks RGB recon scan
	dir.deploy_smoke_screen(self, Vector3(0.0, 4.0, -35.0), Vector3.FORWARD, 18.0, 20.0)

	var chain := ReconStrikeChainScript.new()
	add_child(chain)
	var completed_flag := [false]
	chain.chain_completed.connect(func(_s: Dictionary) -> void: completed_flag[0] = true)
	var started := chain.start_chain(drone_stub, [hvt1, hvt2], null)
	_check(started and chain.phase == ReconStrikeChainScript.Phase.RECON, "ReconStrikeChain starts in RECON phase")

	# Try scanning in RGB mode through smoke -> should NOT accumulate
	chain.set_flir_enabled(false)
	for _i in range(20):
		chain._physics_process(0.1)
	_check(chain.get_marked_count() == 0, "RGB recon scan blocked by smoke screen")

	# Enable FLIR -> cuts right through smoke and marks both HVTs into STRIKE phase!
	chain.set_flir_enabled(true)
	for _i in range(20):
		chain._physics_process(0.1)
	_check(chain.get_marked_count() == 2 and chain.phase == ReconStrikeChainScript.Phase.STRIKE,
			"Physical FLIR pierces smoke, marks all HVTs & transitions to STRIKE phase")

	# Simulate eliminating both HVTs
	hvt1.queue_free()
	hvt2.queue_free()
	await get_tree().process_frame
	chain._physics_process(0.1)
	_check(chain.phase == ReconStrikeChainScript.Phase.COMPLETED and completed_flag[0],
			"Eliminating marked HVTs completes Recon -> Strike chain")

	chain.queue_free()
	dir.queue_free()
	drone_stub.queue_free()
	await get_tree().process_frame


func _test_day_night_cycle() -> void:
	var host := Node3D.new()
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	host.add_child(sun)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = Environment.new()
	host.add_child(we)
	add_child(host)

	var dnc := DayNightCycleScript.new()
	host.add_child(dnc)
	dnc.bind_scene(host)

	dnc.set_preset(DayNightCycleScript.Preset.DAY)
	var day_energy := sun.light_energy
	var day_gain := dnc.computed_night_gain
	dnc.set_preset(DayNightCycleScript.Preset.DUSK)
	var dusk_col := sun.light_color
	dnc.set_preset(DayNightCycleScript.Preset.NIGHT)
	var night_energy := sun.light_energy
	var night_gain := dnc.computed_night_gain
	dnc.set_preset(DayNightCycleScript.Preset.DAWN)
	var dawn_elev := dnc.sun_elevation_deg

	_check(day_energy > night_energy * 2.5 and night_gain > 4.0 and day_gain <= 1.15,
			"DayNightCycle drives Day/Night lighting & night_gain (day=%.2f night=%.2f gain=%.2f)" % [day_energy, night_energy, night_gain])
	_check(dusk_col.r > dusk_col.b + 0.15 and absf(dawn_elev) < 12.0,
			"DayNightCycle Dusk has warm sunset hue and Dawn sits near horizon (elev=%.1f deg)" % dawn_elev)

	host.queue_free()


func _test_physical_flir_and_cuas() -> void:
	var dir := BattlefieldDirectorScript.new()
	add_child(dir)
	var tv := ThermalVisionScript.new()
	add_child(tv)

	# Create dummy vehicle and infantry meshes with original materials
	var orig_mat := StandardMaterial3D.new()
	orig_mat.albedo_color = Color(0.2, 0.3, 0.2)
	var veh_dummy := Node3D.new()
	veh_dummy.add_to_group("vehicle")
	var vmesh := MeshInstance3D.new()
	vmesh.mesh = BoxMesh.new()
	vmesh.material_override = orig_mat
	veh_dummy.add_child(vmesh)
	add_child(veh_dummy)

	var inf_dummy := Node3D.new()
	inf_dummy.add_to_group("enemy_infantry")
	var imesh := MeshInstance3D.new()
	imesh.mesh = BoxMesh.new()
	inf_dummy.add_child(imesh)
	add_child(inf_dummy)

	var smoke_n := dir.deploy_smoke_screen(self, Vector3(0.0, 2.0, -10.0))

	# Enable FLIR White-Hot (mode 2)
	tv.set_vision_mode(2)
	_check(tv.is_thermal_active() and tv.get_tracked_thermal_count() >= 2,
			"ThermalVisionSystem applies physical LWIR signature shaders (tracked=%d)" % tv.get_tracked_thermal_count())
	_check(vmesh.material_override is ShaderMaterial and imesh.material_override is ShaderMaterial,
			"Vehicle & infantry meshes receive unshaded physical thermal materials")
	_check(ThermalVisionScript.get_unit_kelvin(veh_dummy) > ThermalVisionScript.get_unit_kelvin(inf_dummy),
			"Vehicle engine thermal signature (%.0fK) > infantry body heat (%.0fK)" % [
				ThermalVisionScript.get_unit_kelvin(veh_dummy),
				ThermalVisionScript.get_unit_kelvin(inf_dummy)
			])
	var smat: StandardMaterial3D = smoke_n.get_meta("smoke_material") as StandardMaterial3D
	_check(smat != null and smat.albedo_color.a < 0.15, "ThermalVisionSystem makes battlefield smoke IR-transmissive")

	# Disable FLIR (mode 0) -> original materials restored cleanly
	tv.set_vision_mode(0)
	_check(not tv.is_thermal_active() and vmesh.material_override == orig_mat and imesh.material_override == null,
			"Disabling FLIR restores original mesh materials with zero leaks")

	# Verify C-UAS Infantry variants ("shotgun" & "ew_rifle") configure properly
	var sg := InfantryScript.new()
	sg.variant = "shotgun"
	add_child(sg)
	var ewg := InfantryScript.new()
	ewg.variant = "ew_rifle"
	add_child(ewg)
	_check(sg.is_in_group("cuas_shotgun") and sg.detect_range <= 65.0,
			"C-UAS Shotgun infantry initialized with close-range buckshot profile")
	_check(ewg.is_in_group("cuas_ew_rifle") and ewg.detect_range >= 100.0,
			"C-UAS EW-Rifle infantry initialized with directional jamming profile")

	sg.queue_free()
	ewg.queue_free()
	veh_dummy.queue_free()
	inf_dummy.queue_free()
	tv.queue_free()
	dir.queue_free()
	await get_tree().process_frame


func _test_mountain_dam_live_and_ram() -> void:
	# Registry, terrain height, and canyon wind shear checks
	_check(MapRegistryScript.normalize_id("dam") == "mountain_dam" and MapRegistryScript.normalize_id("ges") == "mountain_dam",
			"MapRegistry aliases 'dam'/'ges' -> 'mountain_dam'")
	_check(MapRegistryScript.supports_combat("mountain_dam") and ResourceLoader.exists(MapRegistryScript.get_scene_path("mountain_dam")),
			"MapRegistry registers MountainDamLevel.tscn with full combat + freestyle")
	_check(is_equal_approx(TerrainQueryScript.height_at("mountain_dam", 0.0, 0.0), DamBuilderScript.DAM_CREST_Y),
			"TerrainHeightQuery resolves Dam Crest = 124.0 m")
	_check(TerrainQueryScript.height_at("mountain_dam", -120.0, -220.0) >= 5.0,
			"TerrainHeightQuery resolves lower combat terrace >= 5 m")

	var wf := WindFieldScript.new()
	var dam_wind := wf.sample_wind(Vector3(0.0, 80.0, -18.0), 6.0, 0, "mountain_dam", 1.0, 0.25)
	_check(dam_wind.length() > 1.0 and dam_wind.y < -0.2,
			"WindFieldSystem 'canyon_dam' produces Dam Dive downdraft (vy=%.2f)" % dam_wind.y)

	# Load live MountainDamLevel.tscn, verify RAM <= 450 MB, hollow spillway tunnels & gates!
	var before_mb := float(OS.get_static_memory_usage()) / 1048576.0
	var packed := load("res://sceneries/MountainDamLevel.tscn") as PackedScene
	_check(packed != null, "MountainDamLevel.tscn loads cleanly")
	if packed == null:
		return
	var prev_mode := Global.play_mode
	Global.play_mode = Global.PlayMode.TRAINING
	Global.combat_training = false
	var lvl := packed.instantiate() as Node3D
	lvl.name = "MountainDamLiveProbe"
	add_child(lvl)
	var t0 := Time.get_ticks_msec()
	while lvl.get_node_or_null("ThermalVisionSystem") == null and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	for _i in range(6):
		await get_tree().physics_frame

	var loaded_mb := float(OS.get_static_memory_usage()) / 1048576.0
	print("[MOUNTAIN_DAM_RAM] before=%.1fMB loaded=%.1fMB load_ms=%d" % [
		before_mb, loaded_mb, Time.get_ticks_msec() - t0
	])
	_check(loaded_mb <= 450.0, "MountainDamLevel live static RAM <= 450 MB budget (got %.1f MB)" % loaded_mb)
	_check(lvl.has_method("get_dam_gate_count") and int(lvl.call("get_dam_gate_count")) == 12,
			"MountainDamLevel spawned all 12 Dam Dive & Spillway gates")
	_check(lvl.get_node_or_null("BattlefieldDirector") != null and lvl.get_node_or_null("DayNightCycle") != null and lvl.get_node_or_null("ThermalVisionSystem") != null,
			"MountainDamLevel initialized BattlefieldDirector, DayNightCycle & ThermalVisionSystem")

	# Physics raycast verification: all 3 spillway tunnels MUST be genuinely hollow fly-through passages!
	var space := get_world_3d().direct_space_state
	var all_tunnels_open := true
	for tun in DamBuilderScript.SPILLWAY_TUNNELS:
		var tx := float(tun["x"])
		var mid_y := float(tun["floor_y"]) + float(tun["height"]) * 0.5
		var p_start := Vector3(tx, mid_y, float(tun["z_min"]) - 2.0)
		var p_end := Vector3(tx, mid_y, float(tun["z_max"]) + 2.0)
		var q := PhysicsRayQueryParameters3D.create(p_start, p_end)
		q.collision_mask = 1
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			all_tunnels_open = false
			printerr("[QA_V21] Spillway tunnel '%s' blocked at %s" % [str(tun["id"]), str(hit.get("position"))])
	_check(all_tunnels_open, "All 3 Mountain Dam spillway tunnels (west/center/east) are 100% hollow & fly-through")

	# Verify solid concrete dam pier between tunnels IS solid!
	var q_pier := PhysicsRayQueryParameters3D.create(Vector3(-25.0, 50.0, -45.0), Vector3(-25.0, 50.0, 30.0))
	q_pier.collision_mask = 1
	var hit_pier := space.intersect_ray(q_pier)
	_check(not hit_pier.is_empty(), "Solid concrete dam piers have accurate collision blocking")

	# Verify Dam Crest roadway has solid collision for takeoff!
	var q_crest := PhysicsRayQueryParameters3D.create(Vector3(0.0, 128.0, -4.0), Vector3(0.0, 120.0, -4.0))
	q_crest.collision_mask = 1
	var hit_crest := space.intersect_ray(q_crest)
	_check(not hit_crest.is_empty() and absf((hit_crest["position"] as Vector3).y - 124.0) < 0.6,
			"Dam Crest launch pad solid at Y=124.0 m")

	# Cleanup
	Global.play_mode = prev_mode
	lvl.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var mem_mgr := load("res://scripts/util/memory_manager.gd")
	if mem_mgr != null:
		mem_mgr.call("prepare_for_map_switch", "menu", true)
	await get_tree().process_frame
