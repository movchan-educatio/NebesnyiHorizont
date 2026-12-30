extends Node3D

## Comprehensive Automated QA Suite for Multiplayer & Ghost Racing:
##   - Multiplayer (WSS Relay protocol, 4 modes, DW1 Workshop sync, VTX Spectator)
##   - Multi-Ghost Racing (4 simultaneous ghosts + split delta + FPVGHOST1 + Game Center hooks)

const WsRelayClientScript := preload("res://scripts/multiplayer/ws_relay_client.gd")
const MultiplayerBridgeScript := preload("res://scripts/util/multiplayer_session_bridge.gd")
const MultiplayerLobbyScript := preload("res://GUI/mobile/MultiplayerLobbyModal.gd")
const GhostRacingScript := preload("res://scripts/replay/ghost_racing_manager.gd")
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
	await _test_ghost_racing_20()

	# Allow queued frees to settle completely before checking orphan count
	for _i in range(4):
		await get_tree().process_frame

	var end_orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var delta_orphans := maxi(0, end_orphans - baseline_orphans)
	_check(delta_orphans == 0, "Zero new orphan nodes leaked (delta=%d)" % delta_orphans)

	print("[QA-V30] SUMMARY passed=%d failures=%d orphans_delta=%d" % [_passed, _failures, delta_orphans])
	get_tree().quit(0 if _failures == 0 else 1)


# ---------------------------------------------------------------------------
# 3.1 Multiplayer + DW1 Workshop Sync + VTX Spectator
# ---------------------------------------------------------------------------
func _test_multiplayer_20() -> void:
	print("[QA-V30] --- Phase 3.1: Multiplayer ---")
	# 1. WSS Relay URL normalization, framing, and incoming protocol handling
	_check(WsRelayClientScript.normalize_relay_url("https://relay.example.com") == "wss://relay.example.com",
			"WsRelayClient normalizes https:// -> wss://")
	_check(WsRelayClientScript.normalize_relay_url("wss://sky-horizon-relay.onrender.com/") == WsRelayClientScript.DEFAULT_RELAY_URL,
			"WsRelayClient migrates the retired endpoint")
	_check(not WsRelayClientScript.is_valid_relay_url("wss://bad url"),
			"WsRelayClient rejects malformed URL with spaces")

	var ws := WsRelayClientScript.new()
	add_child(ws)
	ws._connecting = true
	ws._retry_after_ms = Time.get_ticks_msec() + 10000
	ws.disconnect_from_relay(false)
	_check(not ws.is_ws_connecting() and ws._retry_after_ms == 0, "Cancel stops a pending relay retry")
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
		"seq": 120,
		"p": [12.0, 8.0, -20.0],
		"r": [0.0, 0.4, 0.0],
		"v": [6.0, 0.0, -10.0],
		"pr": 10,
		"a": 1,
		"dc": dw_code,
	})
	await get_tree().process_frame
	var entry: Dictionary = bridge._avatars.get("peer_alpha", {}) as Dictionary
	bridge._on_peer_state("peer_alpha", "VIPER_UA", {"seq": 90, "p": [1, 2, 3]})
	_check(entry.get("target_pos") == Vector3(12, 8, -20), "Late packet cannot rewind the remote drone")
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
	for field in [modal._net_mode_opt, modal._map_opt, modal._mode_opt, modal._code_edit, modal._connect_btn]:
		_check(field.size.y >= 128 and modal.get_global_rect().encloses(field.get_global_rect()),
				"Lobby touch target " + str(field.name))
	modal.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------------------
# Multi-Ghost Racing + Apple Game Center hooks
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
