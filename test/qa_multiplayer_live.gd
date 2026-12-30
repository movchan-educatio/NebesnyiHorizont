extends Node

## Launch twice with -- host lan <file> / -- guest lan <file>, or replace lan with a relay URL.
## Optional fourth argument: direct (loopback, port 42400) or late (join after start).
## Use isolated QA profiles. Only join the room identified by the host's code file.
var role := ""
var code_file := ""
var started := 0
var packets := 0
var received_event := false
var peer_stage := 0
var other := ""
var deadline := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	call_deferred("_run")


func _fail(reason: String) -> void:
	print("[NET] FAIL ", role, " ", reason, " ", MultiplayerManager.current_room)
	get_tree().quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		_fail("Expected host|guest lan|URL code_file")
		return
	role = args[0]
	code_file = args[2]
	var host := role == "host"
	var late := "late" in args
	var mp := MultiplayerManager
	if Global.startup:
		Global.initialize()
	Global.drone_preset = 10 if host else 11
	mp.callsign = "QA-" + role
	mp.connection_mode = "lan" if args[1] == "lan" else "relay"
	if mp.connection_mode == "relay":
		mp.relay_url = args[1]
	mp.error_received.connect(_fail)
	mp.room_updated.connect(func(room): print("[NET] ", role, " room ", room.get("code"), " host=", room.get("host_id"), " self=", mp.peer_id, " players=", mp.player_count()))
	mp.match_started.connect(func(mid, mode):
		print("[NET] ", role, " start ", mid, " ", mode)
		if mid != "ruins" or mode != "race":
			_fail("Wrong match")
		started += 1
	)
	mp.peer_state_received.connect(func(pid, pname, state):
		if pid != mp.peer_id and pname == ("QA-guest" if host else "QA-host") and int(state.get("pr", -1)) == (11 if host else 10):
			other = pid
			packets += 1
	)
	mp.peer_event_received.connect(func(pid, _pname, ev):
		if pid != mp.peer_id and ev.get("t") == "qa":
			received_event = true
			peer_stage = maxi(peer_stage, int(ev.get("stage", 0)))
	)
	# Keep this probe alive while the real scene loader replaces the lobby.
	var lobby := Node.new()
	get_tree().root.add_child(lobby)
	get_tree().current_scene = lobby
	reparent(mp)
	var ui := preload("res://GUI/mobile/MultiplayerLobbyModal.gd").new()
	lobby.add_child(ui)
	mp.connect_to_server()
	deadline = Time.get_ticks_msec() + 100000
	while not mp.is_connected_to_server():
		await get_tree().process_frame
	print("[NET] connected ", role)
	deadline = Time.get_ticks_msec() + 50000
	if host:
		mp.create_room("ruins", "race", false)
		while not mp.is_in_room():
			await get_tree().process_frame
		if late:
			ui._start_match_btn.pressed.emit()
		var file := FileAccess.open(code_file, FileAccess.WRITE)
		file.store_string(mp.room_code())
		file.close()
	else:
		while not FileAccess.file_exists(code_file) or FileAccess.get_file_as_string(code_file).length() != 4:
			await get_tree().process_frame
		var code := FileAccess.get_file_as_string(code_file)
		mp.join_room(code + ("@127.0.0.1" if "direct" in args else ""))
	if not late:
		while mp.player_count() != 2:
			await get_tree().process_frame
		if mp.is_room_host() != host or ui._start_match_btn.disabled == host:
			_fail("Wrong host or lobby button")
			return
		if host:
			await get_tree().create_timer(0.6).timeout
			ui._start_match_btn.pressed.emit()
	while started == 0:
		await get_tree().process_frame
	deadline = Time.get_ticks_msec() + 120000
	while get_tree().current_scene.get("is_level_ready") != true:
		await get_tree().process_frame
	var level := get_tree().current_scene
	var drone := level.get_node("Drone") as RigidBody3D
	drone.freeze = true
	drone.global_position = Vector3(48 if host else 52, 8, 144)
	var expected := Vector3(52 if host else 48, 8, 144)
	var avatar: Node3D
	for stage in [1, 2]:
		var synced := false
		var baseline := packets
		if stage == 2:
			var offset := Vector3(0, 3, -8)
			drone.global_position += offset
			expected += offset
		while not synced or peer_stage < stage:
			avatar = level.get_node_or_null("RemoteDrones/RemotePeer_" + other)
			if packets >= baseline + 10 and avatar != null and avatar.global_position.distance_to(expected) < 0.15:
				synced = true
			mp.send_match_event({"t": "qa", "stage": stage if synced else stage - 1})
			await get_tree().create_timer(0.2).timeout
	if started != 1 or mp.room_mode() != "race":
		_fail("Missing avatar or duplicate start")
		return
	print("[NET] PASS ", role, " ", level.name, " packets=", packets, " avatar=", avatar.name, " position=", avatar.global_position)
	if host:
		while mp.player_count() > 1:
			mp.send_match_event({"t": "qa"})
			await get_tree().create_timer(0.2).timeout
	else:
		await get_tree().create_timer(1.0).timeout
	mp.disconnect_from_server()
	get_tree().quit()


func _process(_delta: float) -> void:
	if deadline > 0 and Time.get_ticks_msec() > deadline:
		_fail("Timeout, starts=%d packets=%d event=%s" % [started, packets, received_event])
