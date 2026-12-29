extends Node3D

## Comprehensive Automated QA Suite for Update 3 (v2.2 / v3.0):
##   - 3.1 Multiplayer 2.0 (WSS Relay protocol, 4 modes, DW1 Workshop sync, VTX Spectator)
##   - 3.2 Freestyle Trick Engine (10 tricks + combo multiplier), Pro Acro Academy (10 lessons + Ghost Stick Tutor),
##         Multi-Ghost Racing 2.0 (4 simultaneous ghosts + split delta + FPVGHOST1 + Game Center hooks)
##   - 3.3 In-Game Track & Mission Editor + Creator Hub (SH-TRK/SH-MSN CRC16 codes, 100% authored palette,
##         Weekly Showcase, undo/redo, runtime authored spawning, zero primitive 3D placeholders, 0 orphans).

const WsRelayClientScript := preload("res://scripts/multiplayer/ws_relay_client.gd")
const MultiplayerBridgeScript := preload("res://scripts/util/multiplayer_session_bridge.gd")
const MultiplayerLobbyScript := preload("res://GUI/mobile/MultiplayerLobbyModal.gd")
const FreestyleTrickScript := preload("res://scripts/freestyle/freestyle_trick_engine.gd")
const AcroAcademyScript := preload("res://scripts/freestyle/acro_academy.gd")
const GhostRacingScript := preload("res://scripts/replay/ghost_racing_manager.gd")
const CreatorCodecScript := preload("res://scripts/creator/creator_item_codec.gd")
const TrackEditorScript := preload("res://scripts/creator/track_mission_editor.gd")
const CreatorHubScript := preload("res://scripts/creator/creator_hub.gd")
const WorkshopConfigScript := preload("res://workshop/resources/drone_configuration.gd")
const WorkshopCodeScript := preload("res://workshop/scripts/workshop_design_code.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

var _passed: int = 0
var _failures: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[QA-V30] PASS: ", label)
	else:
		_failures += 1
		print("[QA-V30] FAIL: ", label)


func _ready() -> void:
	if Global.startup:
		Global.initialize()
	call_deferred("_run_all")


func _run_all() -> void:
	var baseline_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_multiplayer_20()
	await _test_freestyle_trick_engine()
	await _test_pro_acro_academy()
	await _test_ghost_racing_20()
	await _test_track_mission_editor_and_creator_hub()

	# Allow queued frees to settle completely before checking orphan count
	for _i in range(4):
		await get_tree().process_frame

	var end_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var delta_orphans := maxi(0, end_orphans - baseline_orphans)
	_check(delta_orphans == 0, "Zero new orphan nodes leaked (delta=%d)" % delta_orphans)

	print("[QA-V30] SUMMARY passed=%d failures=%d orphans_delta=%d" % [_passed, _failures, delta_orphans])
	get_tree().quit(0 if _failures == 0 else 1)


# ---------------------------------------------------------------------------
# 3.1 Multiplayer 2.0 + DW1 Workshop Sync + VTX Spectator
# ---------------------------------------------------------------------------
func _test_multiplayer_20() -> void:
	print("[QA-V30] --- Phase 3.1: Multiplayer 2.0 ---")
	# 1. WSS Relay URL normalization, framing, and incoming protocol handling
	_check(WsRelayClientScript.normalize_relay_url("https://relay.example.com") == "wss://relay.example.com",
			"WsRelayClient normalizes https:// -> wss://")
	_check(WsRelayClientScript.is_valid_relay_url("wss://sky-horizon-relay.onrender.com"),
			"WsRelayClient accepts valid wss:// URL")
	_check(not WsRelayClientScript.is_valid_relay_url("wss://bad url"),
			"WsRelayClient rejects malformed URL with spaces")

	var ws := WsRelayClientScript.new()
	add_child(ws)
	var got_welcome := {"pid": ""}
	var got_room := {"code": "", "mode": ""}
	var got_event := {"t": ""}
	ws.connected.connect(func(pid: String) -> void: got_welcome["pid"] = pid)
	ws.room_updated.connect(func(rm: Dictionary) -> void:
		got_room["code"] = str(rm.get("code", ""))
		got_room["mode"] = str(rm.get("mode_id", ""))
	)
	ws.peer_event_received.connect(func(_pid: String, _nm: String, ev: Dictionary) -> void:
		got_event["t"] = str(ev.get("t", ""))
	)

	var raw_msg := WsRelayClientScript.encode_message({"t": "welcome", "peer_id": "p_local_01"})
	var parsed := WsRelayClientScript.parse_message(raw_msg)
	ws.handle_incoming_message(parsed)
	_check(got_welcome["pid"] == "p_local_01", "WsRelayClient handles welcome frame")

	ws.handle_incoming_message({
		"t": "room_update",
		"room": {
			"code": "K7P2",
			"host_id": "p_local_01",
			"map_id": "airport",
			"mode_id": "pvp_intercept",
			"players": [
				{"id": "p_local_01", "name": "HOST", "preset": 10, "design_code": "", "is_host": true},
				{"id": "p_remote_02", "name": "VIPER", "preset": 10, "design_code": "", "is_host": false},
			],
		},
	})
	_check(got_room["code"] == "K7P2" and got_room["mode"] == "pvp_intercept",
			"WsRelayClient updates room with pvp_intercept mode")
	ws.handle_incoming_message({"t": "event", "peer_id": "p_remote_02", "name": "VIPER", "ev": {"t": "pvp_hit", "victim": "p_local_01"}})
	_check(got_event["t"] == "pvp_hit", "WsRelayClient routes peer match events")
	ws.queue_free()

	# 2. MultiplayerManager 4 canonical modes + legacy alias normalization
	var mp := get_node_or_null("/root/MultiplayerManager")
	_check(mp != null, "MultiplayerManager autoload exists")
	if mp != null:
		_check(str(mp.call("normalize_mode_id", "combat")) == "coop_strike",
				"MultiplayerManager normalizes legacy 'combat' -> 'coop_strike'")
		_check(str(mp.call("normalize_mode_id", "pvp_intercept")) == "pvp_intercept",
				"MultiplayerManager supports Aerial Intercept PvP mode")
		_check(str(mp.call("normalize_mode_id", "race")) == "race",
				"MultiplayerManager supports FPV Racing League mode")
		_check(str(mp.call("normalize_mode_id", "freestyle")) == "freestyle",
				"MultiplayerManager supports Free-Roam + VTX Spectator mode")
		_check(not str(mp.call("get_mode_label", "pvp_intercept", false)).is_empty()
				and not str(mp.call("get_mode_label", "pvp_intercept", true)).is_empty(),
				"MultiplayerManager has bilingual UA/EN mode labels")

	# 3. Workshop DW1-... sync onto remote peer model + VTX Spectator camera switching
	var local_cam := Camera3D.new()
	local_cam.name = "LocalTestCamera"
	add_child(local_cam)
	local_cam.current = true

	var bridge := MultiplayerBridgeScript.new()
	bridge.name = "MultiplayerSessionBridge"
	bridge._level = self
	add_child(bridge)
	await get_tree().process_frame

	# Build a genuine custom Workshop configuration & encode DW1-...
	var cfg := WorkshopConfigScript.create_default(10, "freestyle_3")
	cfg.build_name = "QA_NEON_RACER"
	cfg.set_zone_color("frame", "#FF3355")
	cfg.set_zone_color("canopy", "#10E8D0")
	var dw_code := WorkshopCodeScript.encode(cfg)
	_check(dw_code.begins_with("DW1-"), "WorkshopDesignCode encodes custom DW1-... design code")

	bridge._on_peer_state("peer_alpha", "VIPER_UA", {
		"p": [12.0, 8.0, -20.0],
		"r": [0.0, 0.4, 0.0],
		"v": [6.0, 0.0, -10.0],
		"pr": 10,
		"a": 1,
		"dc": dw_code,
	})
	await get_tree().process_frame
	var entry: Dictionary = bridge._avatars.get("peer_alpha", {}) as Dictionary
	_check(not entry.is_empty() and entry.get("design_applied") == true,
			"MultiplayerSessionBridge decoded & applied remote peer DW1-... Workshop design")
	var remote_model: Node3D = entry.get("model", null) as Node3D
	_check(remote_model != null and not remote_model.find_children("*", "MeshInstance3D", true, false).is_empty(),
			"Remote peer renders authored 3D drone model")

	# VTX Spectator cycle -> attach FPV camera to peer_alpha -> exit -> restore local_cam
	var spec_on: bool = bridge.cycle_spectator()
	_check(spec_on and bridge.is_spectating() and bridge.get_spectated_peer_id() == "peer_alpha",
			"VTX Spectator activates live FPV camera on remote peer")
	_check(get_viewport().get_camera_3d() == bridge._spectator_cam,
			"Viewport camera switches to VtxSpectatorCamera")
	bridge.exit_spectator()
	_check(not bridge.is_spectating() and get_viewport().get_camera_3d() == local_cam,
			"VTX Spectator cleanly exits and restores local camera")

	# Mode events (Race gate, Co-op kill, PvP intercept)
	bridge._mode_id = "coop_strike"
	bridge._on_peer_event("peer_alpha", "VIPER_UA", {"t": "coop_kill", "target": "T-72", "pts": 300})
	_check(bridge._coop_squad_kills == 1 and bridge._coop_squad_score == 300,
			"Co-op Tactical Strike syncs squad kill & score")
	bridge._mode_id = "race"
	bridge._on_peer_event("peer_alpha", "VIPER_UA", {"t": "race_gate", "gate": 4, "lap": 1, "time": 18.4})
	_check(int((bridge._scores["peer_alpha"] as Dictionary).get("gates", 0)) == 4,
			"FPV Racing League syncs remote gate progress")
	bridge._mode_id = "pvp_intercept"
	bridge._on_peer_event("peer_alpha", "VIPER_UA", {"t": "pvp_hit", "victim": "local", "victim_name": "YOU"})
	_check(int((bridge._scores["peer_alpha"] as Dictionary).get("intercepts", 0)) == 1,
			"Aerial Intercept PvP tracks intercept hits")

	bridge.queue_free()
	local_cam.queue_free()

	# 4. Lobby Modal UI smoke test
	var modal := MultiplayerLobbyScript.new()
	add_child(modal)
	await get_tree().process_frame
	_check(modal._mode_opt != null and modal._mode_opt.item_count == 4,
			"MultiplayerLobbyModal exposes all 4 gameplay modes")
	modal.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 3.2A Freestyle Trick Engine
# ---------------------------------------------------------------------------
func _test_freestyle_trick_engine() -> void:
	print("[QA-V30] --- Phase 3.2A: Freestyle Trick Engine ---")
	var engine := FreestyleTrickScript.new()
	add_child(engine)
	engine.hud_enabled = false
	var detected: Array[String] = []
	engine.trick_detected.connect(func(tid: String, _title: String, _bp: int, _m: int, _tp: int) -> void:
		detected.append(tid)
	)

	var dt := 0.02
	# 1. Barrel Roll (360 deg roll at 420 deg/s over 0.9s)
	for _i in range(46):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 0, -14), Vector3(0, 0, deg_to_rad(420.0)), 18.0, 0.4, true)
	_check("barrel_roll" in detected, "FreestyleTrickEngine detects Barrel Roll")

	# 2. Power Loop (climbing pitch-back > 325 deg with > 5m altitude climb)
	for i in range(60):
		var agl := 12.0 + sin(float(i) / 59.0 * PI) * 14.0
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 4, -12), Vector3(deg_to_rad(320.0), 0, 0), agl, 0.7, true)
	_check("power_loop" in detected, "FreestyleTrickEngine detects Power Loop")
	_check(engine.combo_multiplier >= 2, "FreestyleTrickEngine chains combo multiplier (%dx)" % engine.combo_multiplier)

	# 3. Inverted Yaw Spin (inverted basis + 360 deg/s yaw for 0.8s)
	var inv_basis := Basis(Vector3(-1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, 1))
	for _i in range(44):
		engine.feed_sample(dt, inv_basis, Vector3(0, 0, -6), Vector3(0, deg_to_rad(350.0), 0), 22.0, 0.1, true)
	_check("inverted_yaw_spin" in detected, "FreestyleTrickEngine detects Inverted Yaw Spin")

	# 4. Juicy Flick (rapid opposing diagonal Roll+Pitch snaps)
	for _i in range(4):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 0, -10), Vector3(deg_to_rad(260.0), 0, deg_to_rad(260.0)), 20.0, 0.2, true)
	for _i in range(4):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 0, -10), Vector3(deg_to_rad(-260.0), 0, deg_to_rad(-260.0)), 20.0, 0.2, true)
	_check("juicy_flick" in detected, "FreestyleTrickEngine detects Juicy Flick")

	# 5. Dive Pullout (fast downward drop followed by upright level-out <= 14m AGL)
	for _i in range(15):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, -18.0, -4), Vector3.ZERO, 24.0, 0.1, true)
	for _i in range(10):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 1.5, -14), Vector3.ZERO, 8.0, 0.85, true)
	_check("dive_pullout" in detected, "FreestyleTrickEngine detects Dive Pullout")

	# 6. Low Proximity Run (fast low AGL < 4.5m for 1.8s)
	for _i in range(95):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 0, -21.0), Vector3.ZERO, 2.5, 0.65, true)
	_check("low_proximity" in detected, "FreestyleTrickEngine detects Low Proximity Run")

	# 7. Combo banking & crash combo break
	var banked := engine.bank_combo()
	_check(banked > 0 and engine.session_score == banked, "FreestyleTrickEngine banks combo into session score (%d)" % banked)

	# Trigger another trick then break combo on crash
	for _i in range(46):
		engine.feed_sample(dt, Basis.IDENTITY, Vector3(0, 0, -14), Vector3(0, 0, deg_to_rad(420.0)), 18.0, 0.4, true)
	var pending_before := engine.pending_combo_score
	engine.break_combo()
	_check(pending_before > 0 and engine.pending_combo_score == 0 and engine.combo_count == 0,
			"FreestyleTrickEngine clears unbanked combo on crash")

	engine.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 3.2B Pro Acro Academy (10 Lessons + Ghost Stick Tutor)
# ---------------------------------------------------------------------------
func _test_pro_acro_academy() -> void:
	print("[QA-V30] --- Phase 3.2B: Pro Acro Academy ---")
	_check(AcroAcademyScript.get_lesson_count() == 10, "ProAcroAcademy has exactly 10 progressive Acro lessons")
	var all_bilingual := true
	for i in range(AcroAcademyScript.get_lesson_count()):
		var l := AcroAcademyScript.get_lesson_info(i)
		if str(l.get("title_ua", "")).is_empty() or str(l.get("title_en", "")).is_empty() \
				or str(l.get("desc_ua", "")).is_empty() or str(l.get("desc_en", "")).is_empty() \
				or (l.get("keyframes", []) as Array).is_empty():
			all_bilingual = false
	_check(all_bilingual, "All 10 Acro lessons have UA/EN text and Ghost Stick Tutor keyframes")

	var trick_eng := FreestyleTrickScript.new()
	trick_eng.hud_enabled = false
	add_child(trick_eng)

	var academy := AcroAcademyScript.new()
	add_child(academy)
	var passed_lessons: Array[String] = []
	academy.lesson_completed.connect(func(_idx: int, lid: String, _sc: int) -> void:
		passed_lessons.append(lid)
	)
	academy.start_academy(null, trick_eng, 0, true)
	await get_tree().process_frame
	_check(academy._tutor_canvas != null and is_instance_valid(academy._tutor_canvas),
			"ProAcroAcademy mounts live 2D GhostStickTutorCanvas")

	# Ghost stick sampler returns finite vectors
	var gs := AcroAcademyScript.sample_ghost_sticks(AcroAcademyScript.get_lesson_info(2), 0.5)
	_check((gs["right"] as Vector2).length() > 0.5, "Ghost Stick Tutor interpolates live roll stick choreography")

	# Pass Lesson 1 (Acro Hover Hold: 4.0s)
	for _i in range(210):
		academy.evaluate_tick(0.02, Vector2(0.0, 0.0), Vector2.ZERO, Basis.IDENTITY, Vector3.ZERO, 6.0, true)
	_check("acro_hover" in passed_lessons and academy.is_lesson_completed("acro_hover"),
			"Lesson 1 (Acro Hover) passes and persists")

	# Pass Lesson 3 (Clean 360 Barrel Roll via FreestyleTrickEngine signal)
	academy.start_lesson(2)
	for _i in range(50):
		trick_eng.feed_sample(0.02, Basis.IDENTITY, Vector3(0, 0, -14), Vector3(0, 0, deg_to_rad(420.0)), 18.0, 0.4, true)
	_check("clean_roll" in passed_lessons and academy.is_lesson_completed("clean_roll"),
			"Lesson 3 (360 Barrel Roll) completes via FreestyleTrickEngine")

	# Verify persistence file written
	_check(FileAccess.file_exists(AcroAcademyScript.SAVE_PATH), "ProAcroAcademy persists progress JSON")

	academy.queue_free()
	trick_eng.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 3.2C Multi-Ghost Racing 2.0 + Apple Game Center hooks
# ---------------------------------------------------------------------------
func _test_ghost_racing_20() -> void:
	print("[QA-V30] --- Phase 3.2C: Ghost Racing 2.0 ---")
	var mgr := GhostRacingScript.new()
	add_child(mgr)
	mgr.setup(self, "ruins", true)

	# Build a 40-sample (2.0s) synthetic PB track
	var samples: Array = []
	for i in range(41):
		var z := -float(i) * 1.5
		samples.append([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 4.0, z])
	var model_path := str(DroneCatalog.preset(10).get("model", ""))
	var gold_s := GhostRacingScript.resample_track_pace(samples, 0.90)
	var silver_s := GhostRacingScript.resample_track_pace(samples, 1.06)
	_check(gold_s.size() < samples.size() and silver_s.size() > samples.size(),
			"GhostRacingManager resamples Gold faster & Silver slower")

	_check(mgr.register_ghost_slot("pb", samples, model_path), "Registers PB ghost with authored drone model")
	_check(mgr.register_ghost_slot("gold", gold_s, model_path), "Registers Gold ghost")
	_check(mgr.register_ghost_slot("silver", silver_s, model_path), "Registers Silver ghost")

	# Export PB -> FPVGHOST1 -> import as Rival 4th simultaneous ghost
	Global.save_ghost_track("race_pb_ruins", samples)
	var fpv_code := mgr.export_pb_code()
	_check(fpv_code.begins_with("FPVGHOST1:"), "Exports PB ghost as FPVGHOST1: share string")
	var imp_cnt := mgr.import_rival_code(fpv_code)
	_check(imp_cnt == samples.size() and mgr.get_active_ghost_count() == 4,
			"Runs all 4 simultaneous ghosts (Gold, Silver, PB, Rival)")

	mgr.start_race()
	mgr.step_playback(0.5)
	var ahead_delta := mgr.report_gate_split(2, 4, 0.80)  # PB expected 1.00s at gate 2/4
	var behind_delta := mgr.report_gate_split(2, 4, 1.35)
	_check(ahead_delta < -0.15 and behind_delta > 0.30,
			"Split-time delta computes ahead (%.2fs) & behind (+%.2fs)" % [ahead_delta, behind_delta])
	mgr.stop_race()

	# Apple Game Center offline score cache hook
	Global.submit_game_center_score("qa_v30_test_board", 4250)
	_check(Global.get_game_center_cached_score("qa_v30_test_board") == 4250,
			"Global Game Center bridge caches high score cleanly without native singleton")

	mgr.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# 3.3 In-Game Track & Mission Editor + Creator Hub
# ---------------------------------------------------------------------------
func _test_track_mission_editor_and_creator_hub() -> void:
	print("[QA-V30] --- Phase 3.3: Track/Mission Editor & Creator Hub ---")
	# 1. Verify EVERY palette item points to a real authored file in res://
	var missing_assets: Array[String] = []
	for key in CreatorCodecScript.PALETTE_ORDER:
		var spec := CreatorCodecScript.PALETTE[key] as Dictionary
		var p := str(spec.get("scene", spec.get("glb", spec.get("preview_glb", ""))))
		if p.is_empty() or not ResourceLoader.exists(p):
			missing_assets.append("%s (%s)" % [key, p])
	_check(missing_assets.is_empty(), "All %d editor palette entries resolve to real authored assets" % CreatorCodecScript.PALETTE_ORDER.size())

	# 2. Verify all 6 Weekly Showcase tracks/missions encode, decode & use only the 4 authored maps
	var showcase := CreatorCodecScript.get_weekly_showcase()
	_check(showcase.size() == 6, "Weekly Showcase provides 6 curated featured tracks & missions")
	var valid_maps := ["ruins", "airport", "lis_forest_freestyle", "oilrig"]
	var showcase_ok := true
	for sp in showcase:
		var code := str(sp.get("code", ""))
		var dec := CreatorCodecScript.decode(code)
		var m := str(sp.get("map", ""))
		if dec.get("ok") != true or not (m in valid_maps):
			showcase_ok = false
	_check(showcase_ok, "All Weekly Showcase SH-TRK/SH-MSN codes pass CRC16 & stay on the 4 authored maps")

	# 3. CRC16 tamper rejection test
	var sample_code := str((showcase[0] as Dictionary).get("code", ""))
	var tampered := sample_code.substr(0, sample_code.length() - 1) + ("0" if sample_code.right(1) != "0" else "1")
	var bad_dec := CreatorCodecScript.decode(tampered)
	_check(bad_dec.get("ok") == false, "CreatorItemCodec strictly rejects tampered CRC16 share code")
	_check(CreatorCodecScript.decode("INVALID-1234").get("ok") == false, "CreatorItemCodec rejects invalid prefix")

	# 4. Track & Mission Editor placement, Undo/Redo, Export/Import, Library persistence & Authored Runtime Spawning
	var editor := TrackEditorScript.new()
	add_child(editor)
	editor.open_editor(self, "ruins", {}, false)

	editor.select_palette_item("gate_5x5")
	editor.place_item("gate_5x5", Vector3(0.0, 3.0, -25.0), 0.0, 3.0)
	editor.place_item("fs_overpass", Vector3(18.0, 0.0, -50.0), 45.0, 1.0)
	_check(editor.placed_items.size() == 2, "TrackMissionEditor places authored gates & freestyle structures")
	_check(editor.undo() and editor.placed_items.size() == 1, "TrackMissionEditor Undo removes last item")
	_check(editor.redo() and editor.placed_items.size() == 2, "TrackMissionEditor Redo restores item")

	var trk_code := editor.export_share_code()
	_check(trk_code.begins_with("SH-TRK-"), "TrackMissionEditor exports SH-TRK-... share code")
	var saved_entry := editor.save_current_creation()
	_check(not saved_entry.is_empty(), "TrackMissionEditor persists creation to local creator_library.json")
	_check(CreatorCodecScript.delete_from_library(trk_code), "CreatorItemCodec deletes library entry cleanly")

	# Runtime playtest spawn of a Tactical Mission containing authored ew_truck, ew_mast, relay_drone & gate
	var test_mission := {
		"kind": "mission",
		"title": "QA TACTICAL SPAWN",
		"author": "QA",
		"map": "ruins",
		"tod": 1,
		"items": [
			{"t": "unit_ew_truck", "p": [14.0, 0.0, -40.0], "r": 0.0, "s": 1.0},
			{"t": "unit_ew_mast", "p": [-12.0, 0.0, -45.0], "r": 0.0, "s": 1.0},
			{"t": "unit_relay_drone", "p": [0.0, 100.0, -30.0], "r": 0.0, "s": 1.0},
			{"t": "fs_scaffold_tower", "p": [28.0, 0.0, -60.0], "r": 30.0, "s": 1.0},
		],
	}
	var msn_code := CreatorCodecScript.encode(test_mission)
	_check(msn_code.begins_with("SH-MSN-"), "CreatorItemCodec encodes SH-MSN-... mission code")
	var msn_dec := CreatorCodecScript.decode(msn_code)
	_check(msn_dec.get("ok") == true, "SH-MSN-... mission code decodes cleanly")

	var spawn_res := editor.start_playtest(msn_dec["data"] as Dictionary)
	await get_tree().process_frame
	_check(spawn_res.get("ok") == true and int(spawn_res.get("spawned", 0)) == 4,
			"Runtime spawner instantiates all 4 authored mission units/props")

	# Verify all spawned objects carry authored ArrayMeshes and zero primitive placeholder bodies
	var spawned_root: Node3D = spawn_res.get("root", null) as Node3D
	var authored_array_meshes := 0
	var bad_primitives := 0
	if spawned_root != null and is_instance_valid(spawned_root):
		for child in spawned_root.get_children():
			var is_vehicle: bool = child.get_script() != null and str(child.get_script().resource_path).ends_with("vehicle.gd")
			for mi in child.find_children("*", "MeshInstance3D", true, false):
				var mesh := (mi as MeshInstance3D).mesh
				if mesh is ArrayMesh:
					authored_array_meshes += 1
				elif not is_vehicle and (mesh is BoxMesh or mesh is SphereMesh or mesh is CylinderMesh or mesh is TorusMesh):
					bad_primitives += 1
	_check(authored_array_meshes >= 4 and bad_primitives == 0,
			"All spawned mission assets use authored GLB ArrayMeshes (authored=%d, primitives=%d)" % [authored_array_meshes, bad_primitives])

	editor.queue_free()
	await get_tree().process_frame

	# 5. Creator Hub modal UI smoke test + live import validation
	var hub := CreatorHubScript.new()
	add_child(hub)
	await get_tree().process_frame
	hub._import_edit.text = msn_code
	hub._validate_import_text()
	_check(not hub._import_play_btn.disabled and not hub._validated_import.is_empty(),
			"CreatorHub modal validates pasted SH-MSN-... code live")
	hub.queue_free()
	await get_tree().process_frame
