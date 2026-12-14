extends Node

## OpenCode surgical-pass verification. Captures real-GPU screenshots plus
## deterministic probes for the code-only fixes:
##   * monotonic loading progress (Lis)
##   * Lis bridge guard ignores a deck above the drone
##   * weapon pod node contract and in-game MG/HUD firing
##   * rain wetness on the lite terrain shader
##   * fisheye no-op on BigLevel's camera without the five viewports
##   * localization of LOW/MEDIUM/HIGH, valley cache purge, export excludes
## Run: Godot --windowed --path . res://test/qa_opencode_pass.tscn
## Output: res://qa_shots/opencode_pass/

const OUT_DIR := "res://qa_shots/opencode_pass"
const AsyncSceneLoaderScript = preload("res://scripts/util/async_scene_loader.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")

const WAV_DIR := "res://Assets/Audio/SFX/Weapons"
const POD_DIR := "res://Assets/Models/Weapons"

var _failures := 0
var _progress_back_steps := 0
var _progress_min := 101.0
var _progress_max := -1.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	call_deferred("_detach_and_run")


func _detach_and_run() -> void:
	var tree := get_tree()
	if tree.current_scene == self:
		tree.current_scene = null
	if get_parent() != tree.root:
		reparent(tree.root, false)
	var win := get_window()
	if win != null:
		win.size = Vector2i(1280, 720)
	await _run()
	tree.quit(0 if _failures == 0 else 1)


func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		print("[OCQA] PASS ", label, ("" if detail.is_empty() else " :: " + detail))
	else:
		_failures += 1
		push_error("[OCQA] FAIL %s :: %s" % [label, detail])


func _wait(n: int = 8) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	if img == null or img.is_empty():
		_check(false, "screenshot " + name, "empty viewport image")
		return
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(name))
	var err := img.save_png(path)
	_check(err == OK, "screenshot " + name, "%s err=%d" % [str(img.get_size()), err])


func _run() -> void:
	var saved_lang := Loc.get_language()
	var saved_menu: Dictionary = Global.menu_settings.duplicate(true)
	var saved_gfx: Dictionary = Graphics.graphics_settings.duplicate(true)
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("QA_NO_AMBIENT", "1")
	# Force the LOW preset through the env override: QualityManager.level()
	# checks it before the Graphics dictionary, so terrain builds on the lite
	# shader even if the level re-applies saved menu quality during _ready.
	OS.set_environment("DRONE_QUALITY", "low")
	Graphics.graphics_settings["quality"] = Graphics.QualityPreset.LOW
	Graphics.graphics_settings["fisheye_mode"] = Graphics.FisheyeMode.OFF
	Global.play_mode = Global.PlayMode.COMBAT
	Global.combat_mission = 1
	Global.special_mission = 0
	Global.drone_preset = 0
	Global.menu_settings["drone_weapon"] = "mg"

	_check_wavs()
	_check_localization()
	_check_export_excludes()
	_check_memory_manager()
	_check_kamikaze_cadence()
	await _run_world_checks()

	Global.menu_settings = saved_menu
	Graphics.graphics_settings = saved_gfx
	Loc.set_language(saved_lang, false)
	OS.unset_environment("MOBILE_UI")
	OS.unset_environment("DRONE_QUALITY")
	print("[OCQA] COMPLETE failures=", _failures)


## Parsed from the source RIFF file so the QA reads the shipped PCM, not the
## QOA-compressed runtime import.
func _wav_file_metrics(path: String) -> Dictionary:
	var b := FileAccess.get_file_as_bytes(path)
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return {"peak": -1, "onset_ms": -1.0, "rate": 0, "channels": 0,
			"bits": 0, "duration": 0.0}
	var pos := 12
	var channels := 0
	var rate := 0
	var bits := 0
	var data_off := -1
	var data_len := 0
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var sz := b.decode_u32(pos + 4)
		if id == "fmt ":
			channels = b.decode_u16(pos + 10)
			rate = b.decode_u32(pos + 12)
			bits = b.decode_u16(pos + 22)
		elif id == "data":
			data_off = pos + 8
			data_len = mini(sz, b.size() - data_off)
			break
		pos += 8 + sz + (sz & 1)
	if data_off < 0 or bits != 16 or channels < 1:
		return {"peak": -1, "onset_ms": -1.0, "rate": rate,
			"channels": channels, "bits": bits, "duration": 0.0}
	var count := data_len >> 1
	var peak := 0
	var onset_samples := -1
	for i in range(count):
		var a: int = absi(b.decode_s16(data_off + i * 2))
		peak = maxi(peak, a)
		if onset_samples < 0 and a >= 64:
			onset_samples = i
	var onset_ms := -1.0
	if onset_samples >= 0 and rate > 0:
		onset_ms = float(onset_samples) * 1000.0 / float(rate)
	var duration := 0.0
	if rate > 0:
		duration = float(count) / float(rate)
	return {"peak": peak, "onset_ms": onset_ms, "rate": rate,
		"channels": channels, "bits": bits, "duration": duration}


func _check_wavs() -> void:
	for name in ["weapon_mg.wav", "weapon_shotgun.wav", "weapon_gl40.wav", "weapon_reload.wav"]:
		var path := WAV_DIR.path_join(name)
		var stream := load(path) as AudioStreamWAV
		_check(stream != null, "WAV imports " + name, path)
		var m := _wav_file_metrics(path)
		_check(int(m["peak"]) >= 29000 and int(m["peak"]) <= 29300,
				"WAV normalized to -1 dBFS " + name,
				"peak=%d rate=%d onset=%.2fms dur=%.3fs" % [
					int(m["peak"]), int(m["rate"]), float(m["onset_ms"]),
					float(m["duration"])])
		_check(float(m["onset_ms"]) >= 0.0 and float(m["onset_ms"]) < 10.0,
				"WAV onset < 10 ms " + name, "%.2f ms" % float(m["onset_ms"]))
		_check(int(m["rate"]) >= 44100 and int(m["channels"]) == 1,
				"WAV 44.1/48 kHz mono " + name,
				"rate=%d channels=%d bits=%d" % [
					int(m["rate"]), int(m["channels"]), int(m["bits"])])
	# Player weapon streams must serve the recorded WAVs (same duration as
	# the source files), with the procedural synthesis only as fallback.
	var player_streams := {
		"weapon_shotgun.wav": CombatSfx.player_shotgun_stream(0),
		"weapon_mg.wav": CombatSfx.player_mg_stream(0),
		"weapon_gl40.wav": CombatSfx.player_launcher_stream(),
		"weapon_reload.wav": CombatSfx.weapon_reload_stream("mg"),
	}
	for wav_name in player_streams.keys():
		var metrics := _wav_file_metrics(WAV_DIR.path_join(wav_name))
		var stream := player_streams[wav_name] as AudioStreamWAV
		var len_delta := absf(stream.get_length() - float(metrics["duration"])) if stream != null else 999.0
		_check(stream != null and len_delta < 0.02 and stream.mix_rate >= 44100,
				"player stream uses real WAV " + wav_name,
				"len=%s file=%.3fs rate=%s" % [
					str(stream.get_length()) if stream != null else "null",
					float(metrics["duration"]),
					str(stream.mix_rate) if stream != null else "null"])


func _check_localization() -> void:
	Loc.set_language(Loc.Language.EN, false)
	_check(MenuUI.translate_text("НИЗЬКА") == "LOW", "EN translation LOW")
	_check(MenuUI.translate_text("СЕРЕДНЯ") == "MEDIUM", "EN translation MEDIUM")
	_check(MenuUI.translate_text("ВИСОКА") == "HIGH", "EN translation HIGH")
	_check(QualityManager.level_name(0) == "LOW", "QualityManager.level_name(0)")
	_check(QualityManager.level_name(1) == "MEDIUM", "QualityManager.level_name(1)")
	_check(QualityManager.level_name(2) == "HIGH", "QualityManager.level_name(2)")
	Loc.set_language(Loc.Language.UA, false)
	_check(QualityManager.level_name(0) == "НИЗЬКА", "QualityManager.level_name UK")


func _check_export_excludes() -> void:
	var txt := FileAccess.get_file_as_string("res://export_presets.cfg")
	for token in ["README*.txt", "test_*.tscn", "test_*.gd", "Import*.gd",
			"DebugGeometry.gd", "_nav_test.tscn"]:
		_check(txt.contains(token), "export excludes " + token)


func _check_memory_manager() -> void:
	_check("valley" in MemoryManagerScript.ALL_MAP_IDS, "memory manager ALL_MAP_IDS has valley")
	ResourceLoader.load("res://sceneries/BigLevel.gd")
	MemoryManagerScript.set_active_map_id("valley")
	MemoryManagerScript._purge_map_caches("valley")
	_check(true, "memory manager valley purge does not crash")


func _check_kamikaze_cadence() -> void:
	var script: Script = load("res://combat/enemy_kamikaze_drone.gd")
	if script == null:
		_check(false, "kamikaze script loads")
		return
	var periods: Array[float] = []
	var offsets: Array[float] = []
	var valid := true
	for _i in range(12):
		var k = script.new()
		k.set("dormant_pooled", true)
		add_child(k)
		var period := float(k.get("_avoid_ray_period"))
		var cd := float(k.get("_avoid_ray_cd"))
		periods.append(period)
		offsets.append(cd)
		if period < 0.149 or period > 0.181 or cd < 0.0 or cd > period:
			valid = false
		k.queue_free()
	_check(valid, "kamikaze cadence 0.15-0.18 s with phase offset",
			"periods=%s" % str(periods))
	var unique_periods := {}
	for p in periods:
		unique_periods[snappedf(p, 0.0001)] = true
	var unique_offsets := {}
	for o in offsets:
		unique_offsets[snappedf(o, 0.0001)] = true
	_check(unique_periods.size() >= 8 and unique_offsets.size() >= 8,
			"kamikaze swarm desynchronized",
			"period_variants=%d offset_variants=%d" % [
				unique_periods.size(), unique_offsets.size()])


func _load_with_progress(scene_path: String, map_id: String, mode: int,
		mission: int, capture: bool, shot_name: String) -> Node:
	_progress_back_steps = 0
	_progress_min = 101.0
	_progress_max = -1.0
	var last := -1.0
	var captured := false
	# The loader is a coroutine that manages the overlay and scene swap; poll it
	# from this coroutine instead of awaiting it, otherwise no screenshot can be
	# taken while the bar is moving.
	AsyncSceneLoaderScript.load_level_async(
			get_tree(), scene_path, map_id, mode, mission, "OP", false)
	var guard := 0
	while AsyncSceneLoaderScript.is_loading() and guard < 6000:
		var overlay := get_tree().root.get_node_or_null("GlobalLoadingOverlay")
		if overlay != null:
			# The animator owns the visible bar and overwrites bar.value with its
			# smoothed display_pct every frame, so sampling bar.value would catch
			# the set_progress spike instead of the stage contract.  The contract
			# under test is monotonic target_pct/display_pct.
			var anim = overlay.get_meta("animator", null)
			if anim != null:
				var disp := float(anim.get("display_pct"))
				var targ := float(anim.get("target_pct"))
				var v := maxf(disp, targ)
				_progress_min = minf(_progress_min, disp)
				_progress_max = maxf(_progress_max, v)
				if last >= 0.0 and disp + 0.05 < last:
					_progress_back_steps += 1
				last = maxf(last, disp)
				if capture and not captured and disp >= 60.0:
					await _shot(shot_name)
					captured = true
		await get_tree().process_frame
		guard += 1
	await _wait(10)
	return get_tree().current_scene


func _find_bridge(level: Node) -> MeshInstance3D:
	# Prefer a single-span bridge piece over the whole-valley ensemble mesh
	# (z03_bridges_wood): its AABB centre can sit over open camp ground, which
	# makes both the probe point and the screenshot meaningless.
	var stack: Array[Node] = [level]
	var best: MeshInstance3D = null
	var best_area := 1.0e18
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.is_visible_in_tree():
				var nm := String(mi.name).to_lower()
				if nm.contains("bridge") or nm.contains("trestle"):
					var waabb := _world_aabb(mi)
					var area := absf(waabb.size.x * waabb.size.z)
					if area >= 4.0 and area < best_area:
						best_area = area
						best = mi
		for c in n.get_children():
			stack.append(c)
	return best


func _mesh_top(mi: MeshInstance3D) -> float:
	var aabb := mi.get_aabb()
	var xf := mi.global_transform
	var top := -1.0e9
	for xi in [aabb.position.x, aabb.position.x + aabb.size.x]:
		for yi in [aabb.position.y, aabb.position.y + aabb.size.y]:
			for zi in [aabb.position.z, aabb.position.z + aabb.size.z]:
				top = maxf(top, (xf * Vector3(xi, yi, zi)).y)
	return top


func _world_aabb(mi: MeshInstance3D) -> AABB:
	var local := mi.get_aabb()
	var xf := mi.global_transform
	var out := AABB(xf * local.position, Vector3.ZERO)
	for xi in [local.position.x, local.position.x + local.size.x]:
		for yi in [local.position.y, local.position.y + local.size.y]:
			for zi in [local.position.z, local.position.z + local.size.z]:
				out = out.expand(xf * Vector3(xi, yi, zi))
	return out


func _combined_aabb_prefix(level: Node, prefix: String) -> AABB:
	var combined := AABB()
	var has := false
	var stack: Array[Node] = [level]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and String(n.name).begins_with(prefix):
			var b := _world_aabb(n as MeshInstance3D)
			combined = b if not has else combined.merge(b)
			has = true
	return combined if has else AABB()


func _check_airport_grounding(airport: Node) -> void:
	# Both landmarks must stay tied to the measured surface (_surface_h),
	# not to a hard-coded absolute Y: HeroCab's floor sits 40.35 m above
	# the local surface on the control-tower shaft, and the overhead
	# bridge crane's hook bottom hangs 12 m above the apron inside the
	# terminal frame (model origin = hook tip, beam above).
	for spec in [["PHGantryCrane", 12.0], ["HeroCab", 40.35]]:
		var prefix: String = spec[0]
		var expected_clearance := float(spec[1])
		var box := _combined_aabb_prefix(airport, prefix)
		var centre := box.get_center()
		var surf := float(airport.call("_surface_h", centre.x, centre.z))
		var clearance := box.position.y - surf
		_check(box.size.y > 0.5 and absf(clearance - expected_clearance) < 0.35,
				"airport grounding " + prefix,
				"bottom=%.2f surface=%.2f clearance=%.2f expected=%.2f" % [
					box.position.y, surf, clearance, expected_clearance])


func _run_world_checks() -> void:
	# 1) Lis: loading progress + real bridge screenshot.
	var lis := await _load_with_progress("res://sceneries/LisLevel.tscn",
			"lis_forest_freestyle", Global.PlayMode.TRAINING, 0, true,
			"01_loading_progress_lis.png")
	_check(lis != null, "Lis level loaded")
	_check(_progress_back_steps == 0, "loading bar never moved backwards",
			"samples min=%.1f max=%.1f back_steps=%d" % [
				_progress_min, _progress_max, _progress_back_steps])
	_check(_progress_max >= 90.0, "loading bar reached >= 90%",
			"max=%.1f" % _progress_max)
	if lis == null:
		return

	var bridge := _find_bridge(lis)
	var bridge_top := _mesh_top(bridge) if bridge != null else -1.0
	_check(bridge != null, "Lis contains a bridge mesh",
			"" if bridge == null else String(bridge.name))
	if bridge != null:
		var bc := bridge.global_transform * bridge.get_aabb().get_center()
		var under := float(lis.call("_find_ground_y", bc.x, bc.z, bridge_top - 1.0))
		_check(under < bridge_top - 0.5, "bridge deck is skipped by the guard probe",
				"deck_top=%.2f under=%.2f" % [bridge_top, under])
		var drone := lis.get_node_or_null("Drone") as RigidBody3D
		if drone != null:
			drone.freeze = true
			var drone_pos := Vector3(bc.x, bridge_top - 3.0, bc.z)
			drone.global_position = drone_pos
			drone.rotation = Vector3(0.0, deg_to_rad(35.0), 0.0)
			# FPV visibility hides the airframe from its own camera; force it
			# visible for this external shot.
			var dstack: Array[Node] = [drone]
			while not dstack.is_empty():
				var dn: Node = dstack.pop_back()
				for dc in dn.get_children():
					dstack.append(dc)
				if dn is MeshInstance3D:
					(dn as MeshInstance3D).visible = true
			var cam := Camera3D.new()
			cam.name = "QABridgeCam"
			lis.add_child(cam)
			# Side view perpendicular to the bridge span, aimed at the bridge
			# AABB centre from below: deck + trestlework fill the frame with the
			# drone holding station underneath it.
			var waabb := _world_aabb(bridge)
			var side_dir := Vector3(0.0, 0.0, 1.0) if waabb.size.x >= waabb.size.z \
					else Vector3(1.0, 0.0, 0.0)
			cam.global_position = Vector3(bc.x, bridge_top - 9.0, bc.z) + side_dir * 24.0
			cam.look_at(Vector3(bc.x, bridge_top - 2.0, bc.z), Vector3.UP)
			cam.fov = 62.0
			cam.current = true
			await _wait(4)
			await _shot("02_lis_bridge_under_drone.png")
			cam.queue_free()
			drone.global_position = bc + Vector3(0.0, 4.0, 0.0)

	# Synthetic deck unit test (deterministic, independent of map art names).
	var map_instance: Node = lis.get("_map_instance")
	var terrain_root: Node3D = null
	if map_instance != null:
		terrain_root = map_instance.get_node_or_null("Terrain") as Node3D
	if terrain_root != null:
		# The spawn probe caches per XZ cell; clear it so the synthetic deck is
		# actually raycast instead of answered from an earlier probe.
		var ground_cache: Dictionary = lis.get("_ground_y_cache")
		ground_cache.clear()
		var base_y := float(lis.call("_find_ground_y", 0.0, 0.0))
		ground_cache.clear()
		var deck := StaticBody3D.new()
		deck.name = "QABridgeDeck"
		deck.collision_layer = 1
		deck.collision_mask = 0
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(30.0, 0.6, 10.0)
		cs.shape = box
		deck.add_child(cs)
		terrain_root.add_child(deck)
		deck.global_position = Vector3(0.0, base_y + 9.0, 0.0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		ground_cache.clear()
		var deck_hit := float(lis.call("_find_ground_y", 0.0, 0.0))
		var guard_hit := float(lis.call("_find_ground_y", 0.0, 0.0, deck_hit - 1.0))
		_check(deck_hit > base_y + 8.0, "synthetic bridge deck detected by spawn probe",
				"base=%.2f deck=%.2f" % [base_y, deck_hit])
		_check(guard_hit < deck_hit - 1.0, "synthetic deck ignored by guard probe",
				"deck=%.2f guard=%.2f" % [deck_hit, guard_hit])
		var drone2 := lis.get_node_or_null("Drone") as RigidBody3D
		if drone2 != null:
			drone2.freeze = false
			drone2.gravity_scale = 0.0
			drone2.global_position = Vector3(0.0, deck_hit - 2.0, 0.0)
			drone2.linear_velocity = Vector3.ZERO
			lis.set("_guard_probe_ms", 0)
			lis.set("_guard_probe_xz", Vector2(1.0e9, 1.0e9))
			lis.call("_guard_drone_above_terrain")
			var after := drone2.global_position.y
			_check(after < deck_hit - 1.0, "guard keeps drone under the synthetic deck",
					"after=%.2f deck=%.2f" % [after, deck_hit])
			drone2.gravity_scale = 1.0
			drone2.freeze = true
		deck.queue_free()

	# 2) Airport: weapon pods, HUD/MG firing, rain wetness, fisheye guard.
	Global.menu_settings["drone_weapon"] = "mg"
	var airport := await _load_with_progress("res://sceneries/AirportLevel.tscn",
			"airport", Global.PlayMode.COMBAT, 1, false, "")
	_check(airport != null, "Airport level loaded")
	if airport == null:
		return
	_check_airport_grounding(airport)
	var drone := airport.get_node_or_null("Drone") as RigidBody3D
	if drone != null:
		drone.freeze = true
		drone.global_position = Vector3(-120.0, 38.0, 150.0)
		drone.rotation = Vector3(deg_to_rad(-8.0), deg_to_rad(35.0), 0.0)
	var fpv: Camera3D = null
	if drone != null:
		fpv = drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.current = true
		var ready_probe: bool = bool(fpv.call("_fisheye_ready"))
		_check(not ready_probe, "fisheye reports not ready without 5 viewports")
		var saved_mode := int(Graphics.graphics_settings.get("fisheye_mode", 0))
		Graphics.graphics_settings["fisheye_mode"] = Graphics.FisheyeMode.FULL
		fpv.call("_sync_fisheye_process")
		_check(not fpv.is_processing(), "fisheye processing stays off on bare camera")
		Graphics.graphics_settings["fisheye_mode"] = saved_mode
		fpv.call("_sync_fisheye_process")

	await _capture_pods(airport, fpv)
	await _capture_hud_fire(airport, drone)
	await _capture_rain()


func _capture_pods(level: Node3D, fpv: Camera3D) -> void:
	# Stage the pods in front of the drone's own FPV camera: BigLevel/Drone
	# re-asserts the FPV camera as current every frame, so a separate QA camera
	# never actually renders (run 1 evidence).  Transforms are read after a
	# settle wait so the frozen drone pose is final.
	if fpv == null:
		_check(false, "pod showcase has an FPV camera")
		return
	await _wait(4)
	var holder := Node3D.new()
	holder.name = "QAPodShowcase"
	level.add_child(holder)
	fpv.current = true
	var cam_pos := fpv.global_position
	var forward := -fpv.global_transform.basis.z
	var right := fpv.global_transform.basis.x
	var up := fpv.global_transform.basis.y
	# Premium payload pods (tools/build_premium_pod_weapons.py): joined
	# meshes + baked MuzzlePoint. The legacy procedural pods carried
	# Barrel_Assembly/Ammo_Belt/Cylinder_Drum sub-nodes; the controller
	# guards all of those, so the contract here is the muzzle anchor
	# plus a -Z barrel axis (length along local Z).
	var required := {
		"weapon_shotgun.glb": ["MuzzlePoint"],
		"weapon_mg.glb": ["MuzzlePoint"],
		"weapon_launcher.glb": ["MuzzlePoint"],
		"weapon_rocket.glb": ["MuzzlePoint"],
	}
	var order := ["weapon_shotgun.glb", "weapon_mg.glb", "weapon_launcher.glb", "weapon_rocket.glb"]
	for i in range(order.size()):
		var fname: String = order[i]
		var packed := load(POD_DIR.path_join(fname)) as PackedScene
		_check(packed != null, "pod loads " + fname)
		if packed == null:
			continue
		var pod := packed.instantiate() as Node3D
		holder.add_child(pod)
		pod.global_position = cam_pos + forward * 1.35 \
				+ right * ((float(i) - float(order.size() - 1) * 0.5) * 0.62) + up * -0.12
		# Muzzle is local -Z (premium pods, tools/build_premium_pod_weapons.py):
		# aim -Z along camera-right so the pod reads side-on.
		pod.look_at(pod.global_position + right * 3.0, up)
		pod.scale = Vector3.ONE * 1.15
		var missing: Array[String] = []
		for r in required[fname]:
			if pod.find_child(r, true, false) == null:
				missing.append(r)
		_check(missing.is_empty(), "pod nodes " + fname, str(missing))
		# Barrel axis contract: length along local Z, muzzle ahead on -Z,
		# muzzle essentially on the centreline (x ~ 0).
		var pod_box := AABB()
		var has_box := false
		var pod_stack: Array[Node] = [pod]
		while not pod_stack.is_empty():
			var pn: Node = pod_stack.pop_back()
			for pc in pn.get_children():
				pod_stack.append(pc)
			if pn is MeshInstance3D and (pn as MeshInstance3D).mesh != null:
				var rel := Transform3D.IDENTITY
				var cur: Node = pn
				while cur != null and cur != pod:
					if cur is Node3D:
						rel = (cur as Node3D).transform * rel
					cur = cur.get_parent()
				var b: AABB = rel * (pn as MeshInstance3D).get_aabb()
				pod_box = b if not has_box else pod_box.merge(b)
				has_box = true
		var muzzle_node := pod.find_child("MuzzlePoint", true, false) as Node3D
		var muzzle_local := Vector3.ZERO
		if muzzle_node != null:
			muzzle_local = muzzle_node.position
			var mcur: Node = muzzle_node.get_parent()
			while mcur != null and mcur != pod:
				if mcur is Node3D:
					muzzle_local = (mcur as Node3D).transform * muzzle_local
				mcur = mcur.get_parent()
		var mz_ok := muzzle_node != null and muzzle_local.z < -0.15 \
				and absf(muzzle_local.x) < 0.02 \
				and absf(muzzle_local.z - pod_box.position.z) < 0.03
		_check(has_box and pod_box.size.z > pod_box.size.x and pod_box.size.z > pod_box.size.y and mz_ok,
				"pod barrel -Z + muzzle at tip " + fname,
				"size=%s muzzle_local=%s" % [str(pod_box.size), str(muzzle_local)])
	await _wait(6)
	await RenderingServer.frame_post_draw
	await _shot("03_weapon_pods.png")
	holder.queue_free()


func _capture_hud_fire(level: Node3D, drone: RigidBody3D) -> void:
	if drone == null:
		return
	var controller := level.get_node_or_null("DroneWeaponController")
	_check(controller != null, "MG weapon controller mounted")
	# TouchControls starts disabled off-device; enable its touch mode so the
	# payload/fire button sync runs exactly like on iOS.
	TouchControls.set("enabled", true)
	TouchControls.set("touch_mode", true)
	TouchControls.call("_sync_payload_buttons")
	await _wait(2)
	var drop_btn: Button = TouchControls.get("_drop_button") as Button
	var fire_btn: Button = TouchControls.get("_fire_button") as Button
	if drop_btn != null:
		_check(not drop_btn.visible, "payload DROP hidden while a weapon is mounted")
	if fire_btn != null:
		_check(fire_btn.visible, "FIRE button visible with MG")
	await _wait(4)
	await _shot("04_hud_mg_ready.png")
	if controller != null and controller.has_method("fire_once"):
		var fired: bool = bool(controller.call("fire_once"))
		_check(fired, "MG fire_once() succeeded",
				"ammo=%s" % str(controller.call("get_ammo")))
		await get_tree().process_frame
		await _shot("05_hud_mg_firing.png")
		await _wait(8)


func _capture_rain() -> void:
	# Airport ground uses its own Assets/GroundShader.gdshader (run 4 debug:
	# exactly one ShaderMaterial in the whole level), so the lite-terrain
	# wetness check runs on Promzona, whose frontline terrain is built from
	# terrain_pbr_lite.gdshader at LOW (forced via DRONE_QUALITY above).
	var level := await _load_with_progress("res://sceneries/PromzonaPlavniLevel.tscn",
			"promzona_plavni", Global.PlayMode.COMBAT, 1, false, "")
	_check(level != null, "Promzona level loaded for rain check")
	if level == null:
		return
	var sun := level.get_node_or_null("Sun") as DirectionalLight3D
	level.set("_weather", 2)
	if level.has_method("_apply_weather"):
		level.call("_apply_weather")
	if level.has_method("_sync_terrain_and_water_shaders"):
		level.call("_sync_terrain_and_water_shaders", sun)
	await _wait(6)
	var drone := level.get_node_or_null("Drone") as RigidBody3D
	var fpv: Camera3D = null
	if drone != null:
		drone.freeze = true
		drone.global_position = Vector3(-12.0, 26.0, -82.0)
		drone.look_at(Vector3(-42.0, 8.0, -125.0), Vector3.UP)
		fpv = drone.get_node_or_null("FPVCamera") as Camera3D
	if fpv != null:
		fpv.current = true
	await _wait(3)
	await _shot("06_rain_wetness_promzona.png")
	# Scan the whole level: Airport keeps terrain under FrontlineTerrain but
	# also decor meshes, and the lite/full choice depends on the active preset.
	var lite_mats := 0
	var lite_wet := -1.0
	var full_mats := 0
	var full_wet := -1.0
	var shader_mats_seen := 0
	var dbg_paths: Array[String] = []
	var mesh_seen := 0
	# Manual stack traversal mirroring BigLevel._sync_terrain_and_water_shaders
	# (find_children with owned=false missed the runtime-built terrain nodes).
	var stack: Array[Node] = [level]
	var seen_mats := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		mesh_seen += 1
		var mi := n as MeshInstance3D
		var mats: Array[Material] = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm0 := mi.mesh.surface_get_material(s)
				if sm0 != null:
					mats.append(sm0)
				var active := mi.get_active_material(s)
				if active != null:
					mats.append(active)
		for m in mats:
			if not (m is ShaderMaterial):
				continue
			var sm := m as ShaderMaterial
			if sm.shader == null or seen_mats.has(sm.get_instance_id()):
				continue
			seen_mats[sm.get_instance_id()] = true
			shader_mats_seen += 1
			var sp := str(sm.shader.resource_path)
			dbg_paths.append("%s|wet=%s" % [sp, str(sm.get_shader_parameter("rain_wetness"))])
			var v = sm.get_shader_parameter("rain_wetness")
			if v == null:
				continue
			if sp.ends_with("terrain_pbr_lite.gdshader"):
				lite_mats += 1
				lite_wet = float(v)
			elif sp.ends_with("terrain_pbr.gdshader"):
				full_mats += 1
				full_wet = float(v)
	_check(lite_mats > 0 and lite_wet > 0.5,
			"rain wetness applied to lite terrain shader (forced LOW)",
			"lite=%d wet=%.2f full=%d full_wet=%.2f shader_mats=%d meshes=%d paths=%s" % [
				lite_mats, lite_wet, full_mats, full_wet, shader_mats_seen, mesh_seen,
				str(dbg_paths)])
	var lite_shader := load("res://shaders/terrain_pbr_lite.gdshader") as Shader
	var lite_has_uniform := false
	if lite_shader != null:
		for entry in lite_shader.get_shader_uniform_list():
			if String(entry.get("name", "")) == "rain_wetness":
				lite_has_uniform = true
	_check(lite_has_uniform, "terrain_pbr_lite.gdshader declares rain_wetness uniform")
