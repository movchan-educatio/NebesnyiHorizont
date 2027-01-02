extends Node

## Persistent autoload state-machine scene loader designed for iOS Metal & low RAM.
## Replaces detached static coroutines and ResourceLoader.load_threaded_request():
## - Unload-first staging swaps to an empty _LoadingStage and waits PURGE_WAIT_FRAMES
##   so the old scene (MobileMenu 3D SubViewports or outgoing level) releases VRAM/RAM
##   BEFORE the next scene is loaded or instantiated.
## - Zero load_threaded_request() calls in level/map/menu paths (avoids Godot 4.7 iOS
##   cyclic GDScript preload deadlocks and sync-fallback freezes).
## - Hard stall & total-time watchdogs ensure GlobalLoadingOverlay can never hang.

signal load_finished(map_id: String, ok: bool)

const LoadingScreenScript = preload("res://scripts/util/loading_screen.gd")
const MemoryManagerScript = preload("res://scripts/util/memory_manager.gd")
const ReflectionProbeStaggerScript = preload("res://scripts/util/reflection_probe_stagger.gd")

enum State {
	IDLE,
	SHOW_OVERLAY,
	UNLOAD_OLD_SCENE,
	WAIT_PURGE_FRAMES,
	LOAD_TARGET_SCENE,
	MOUNT_SCENE,
	WAIT_LEVEL_BUILD,
	FINALIZE_REVEAL,
}

const PURGE_WAIT_FRAMES := 2
const READY_STALL_TIMEOUT_MS := 18000
const READY_HARD_CAP_MS := 35000
const MOBILE_MENU := "res://GUI/mobile/MobileMenu.tscn"
var _mobile_watchdog := preload("res://scripts/util/mobile_build_watchdog.gd").new()
var _mobile_variants := preload("res://scripts/util/mobile_shader_variants.gd").new()


func _mobile_load() -> bool:
	return OS.has_feature("mobile") or OS.get_environment("QA_SIMULATE_IOS") == "1" or OS.get_environment("MOBILE_UI") == "1"


func _notification(what: int) -> void:
	if what == NOTIFICATION_OS_MEMORY_WARNING:
		_mobile_variants.clear()
		LoadingScreenScript.clear_caches()
		for p in ["res://scripts/util/winter_snow_system.gd", "res://scripts/util/living_world.gd"]:
			if ResourceLoader.has_cached(p):
				var scr := ResourceLoader.load(p)
				if scr != null and scr.has_method("clear_static_caches"):
					scr.call("clear_static_caches")
		if _mobile_load():
			MemoryManagerScript.release_flight_visuals()
	if not OS.has_feature("mobile"):
		return
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_mobile_watchdog.suspend(true, Time.get_ticks_msec())
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_mobile_watchdog.suspend(false, Time.get_ticks_msec())

var _state: int = State.IDLE
var _wait_frames: int = 0
var _is_menu_load: bool = false
var _is_retry: bool = false
var _scene_path: String = ""
var _map_id: String = ""
var _mode: int = 0
var _mission_id: int = 0
var _difficulty: String = ""

var _stage_node: Node = null
var _menu_curtain: CanvasLayer = null
var _packed_scene: PackedScene = null
var _target_scene: Node = null

var _load_started_ms: int = 0
var _stage_start_ms: int = 0
var _purge_ms: int = 0
var _unload_start_ms: int
var _unload_end_ms: int
var _purge_details: Dictionary
var _scene_pack_ms: int = 0
var _scene_swap_ms: int = 0
var _level_ready_ms: int = 0
var _ready_deadline_ms: int = 0
var _ready_hard_deadline_ms: int = 0
var _last_seen_pct: float = -1.0
var _progress_frames: int = 0
var _timed_out: bool = false
var _finalized_once: bool = false
var _last_load_metrics: Dictionary = {}
var _pending_probes: Array[ReflectionProbe] = []
var _saved_max_fps: int = -1


func _cap_fps_for_transition() -> void:
	if _saved_max_fps >= 0:
		return
	_saved_max_fps = Engine.max_fps
	# On Vulkan Forward+ with VSync=OFF and max_fps=0, rapid empty frames during
	# scene teardown stall Vulkan queue destruction for 5-20s on integrated GPUs.
	if Engine.max_fps == 0 or Engine.max_fps > 60:
		Engine.max_fps = 60


func _restore_fps_after_transition() -> void:
	if _saved_max_fps < 0:
		return
	var prev := _saved_max_fps
	_saved_max_fps = -1
	var tree := get_tree()
	var gfx := tree.root.get_node_or_null("Graphics") if tree != null and tree.root != null else null
	if gfx != null and gfx.has_method("update_fps_limit"):
		gfx.call("update_fps_limit")
	else:
		Engine.max_fps = prev


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_loading() -> bool:
	return _state != State.IDLE


func get_last_load_metrics() -> Dictionary:
	return _last_load_metrics.duplicate(true)


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


func start_level_load(scene_path: String, map_id: String, mode: int,
		mission_id: int, difficulty: String = "", is_retry: bool = false) -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	if _state != State.IDLE:
		if not _mobile_load() and Time.get_ticks_msec() - _load_started_ms > READY_HARD_CAP_MS:
			push_warning("[SceneLoader] stale load state detected — force resetting")
			_abort_to_idle(false)
		else:
			return false
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		push_error("[SceneLoader] level scene not found: " + scene_path)
		return false

	_is_menu_load = false
	_is_retry = is_retry
	_scene_path = scene_path
	_map_id = map_id
	_mode = mode
	_mission_id = mission_id
	_difficulty = difficulty
	_timed_out = false
	_finalized_once = false
	_pending_probes.clear()
	_cap_fps_for_transition()
	_packed_scene = null
	_target_scene = null
	_progress_frames = 0
	_purge_ms = 0
	_scene_pack_ms = 0
	_scene_swap_ms = 0
	_level_ready_ms = 0
	_load_started_ms = Time.get_ticks_msec()
	_stage_start_ms = _load_started_ms

	tree.paused = false
	_prepare_autoloads_for_load(false)
	_free_menu_curtain()

	var overlay := tree.root.get_node_or_null("GlobalLoadingOverlay") as CanvasLayer
	if overlay == null or not is_instance_valid(overlay):
		var built := LoadingScreenScript.build(mode, mission_id, map_id, difficulty, true)
		overlay = built.get("layer") as CanvasLayer
		if overlay != null:
			tree.root.add_child(overlay)
	if overlay != null and is_instance_valid(overlay):
		overlay.set_meta("managed_by_async_loader", true)

	LoadingScreenScript.set_progress(tree, 6.0,
			_tx("ОЧИЩЕННЯ ПАМ'ЯТІ ПЕРЕД СТАРТОМ…", "CLEARING MEMORY BEFORE LAUNCH…"))
	_progress_frames += 1
	_wait_frames = 1
	_state = State.SHOW_OVERLAY
	return true


func start_menu_load(menu_scene_path: String) -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	if _state != State.IDLE:
		if not _mobile_load() and Time.get_ticks_msec() - _load_started_ms > READY_HARD_CAP_MS:
			push_warning("[SceneLoader] stale load state detected in start_menu_load — force resetting")
			_abort_to_idle(false)
		else:
			return false
	if menu_scene_path.is_empty() or not ResourceLoader.exists(menu_scene_path):
		push_error("[SceneLoader] menu scene not found: " + menu_scene_path)
		return false

	_is_menu_load = true
	_is_retry = false
	_scene_path = menu_scene_path
	_map_id = "menu"
	_mode = 0
	_mission_id = 0
	_difficulty = ""
	_timed_out = false
	_finalized_once = false
	_pending_probes.clear()
	_cap_fps_for_transition()
	_packed_scene = null
	_target_scene = null
	_progress_frames = 0
	_purge_ms = 0
	_scene_pack_ms = 0
	_scene_swap_ms = 0
	_level_ready_ms = 0
	_load_started_ms = Time.get_ticks_msec()
	_stage_start_ms = _load_started_ms

	tree.paused = false
	_prepare_autoloads_for_load(true)
	_show_menu_curtain(tree)
	_wait_frames = 1
	_state = State.SHOW_OVERLAY
	return true


func _prepare_autoloads_for_load(is_menu: bool) -> void:
	var root := get_tree().root if get_tree() != null else null
	if root == null:
		return
	var audio_node := root.get_node_or_null("Audio")
	if audio_node != null:
		if is_menu:
			if audio_node.has_method("stop_radio"):
				audio_node.call("stop_radio")
		else:
			if audio_node.has_method("prepare_for_map_load"):
				audio_node.call("prepare_for_map_load")
	var dc_node := root.get_node_or_null("DroneCatalog")
	if dc_node != null:
		if dc_node.has_method("flush_prefetch"):
			dc_node.call("flush_prefetch")
		if not is_menu and dc_node.has_method("trim_model_cache"):
			dc_node.call("trim_model_cache", 1)


func _show_menu_curtain(tree: SceneTree) -> void:
	_free_menu_curtain()
	if tree == null or tree.root == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "_MenuTransitionCurtain"
	layer.layer = 120
	var rect := ColorRect.new()
	rect.color = Color(0.02, 0.04, 0.03, 1.0)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(rect)
	var lbl := Label.new()
	lbl.text = _tx("ПОВЕРНЕННЯ В МЕНЮ…", "RETURNING TO MENU…")
	lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.84, 0.82))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
	tree.root.add_child(layer)
	_menu_curtain = layer


func _free_menu_curtain() -> void:
	if _menu_curtain != null and is_instance_valid(_menu_curtain):
		_menu_curtain.queue_free()
	_menu_curtain = null


func _suspend_outgoing_scene_3d(scene: Node) -> void:
	if scene == null or not is_instance_valid(scene):
		return
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	if scene is Node3D:
		(scene as Node3D).visible = false
	for heavy_name in ["MapRoot", "WorldEnvironment", "Sun", "DirectionalLight3D",
			"DenseGrassFoliage", "DenseGrassFar", "Drone"]:
		var heavy := scene.get_node_or_null(heavy_name) as Node3D
		if heavy != null and is_instance_valid(heavy):
			heavy.visible = false
	for ch in scene.find_children("*", "SubViewport", true, false):
		var svp := ch as SubViewport
		if svp == null or not is_instance_valid(svp):
			continue
		svp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for sub_ch in svp.get_children():
			if sub_ch is Node3D:
				(sub_ch as Node3D).visible = false


func _finalize_scene_visuals(scene: Node, force_recovery: bool) -> void:
	if scene == null or not is_instance_valid(scene):
		return
	if scene.has_method("_set_loading_render_suspended"):
		scene.call("_set_loading_render_suspended", false)
	var stray_pw := scene.get_node_or_null("PrewarmCamera")
	if stray_pw != null and is_instance_valid(stray_pw):
		stray_pw.queue_free()
	if force_recovery:
		if "is_level_ready" in scene:
			scene.set("is_level_ready", true)
	var op := scene.get_node_or_null("OperatorLaunchController")
	if op != null and is_instance_valid(op) and op.has_method("is_active") and bool(op.call("is_active")):
		if op.has_method("get_operator_camera"):
			var op_cam := op.call("get_operator_camera") as Camera3D
			if op_cam != null and is_instance_valid(op_cam):
				op_cam.current = true
				return
	var drone := scene.get_node_or_null("Drone") as Node3D
	if drone != null and is_instance_valid(drone):
		drone.visible = true
	var fpv_cam := scene.get_node_or_null("Drone/FPVCamera") as Camera3D
	if fpv_cam != null and is_instance_valid(fpv_cam):
		fpv_cam.current = true
	if force_recovery and "_hud" in scene:
		var hud_node = scene.get("_hud")
		if hud_node is CanvasLayer and is_instance_valid(hud_node):
			(hud_node as CanvasLayer).visible = true


func _abort_to_idle(emit_signal_flag: bool = true) -> void:
	var tree := get_tree()
	var done_map := _map_id
	_packed_scene = null
	_target_scene = null
	if _stage_node != null and is_instance_valid(_stage_node):
		_stage_node.queue_free()
	_stage_node = null
	_free_menu_curtain()
	if tree != null:
		LoadingScreenScript.force_close(tree)
		var audio_node := tree.root.get_node_or_null("Audio") if tree.root != null else null
		if audio_node != null and is_instance_valid(audio_node) and audio_node.has_method("finish_map_load"):
			audio_node.call("finish_map_load", 0.0)
	_state = State.IDLE
	_wait_frames = 0
	_finalized_once = false
	_pending_probes.clear()
	_restore_fps_after_transition()
	if emit_signal_flag:
		load_finished.emit(done_map, false)


func _process(_delta: float) -> void:
	if _state == State.IDLE:
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		_abort_to_idle(true)
		return
	var now_ms := Time.get_ticks_msec()

	match _state:
		State.SHOW_OVERLAY:
			if _wait_frames > 0:
				_wait_frames -= 1
				return
			_state = State.UNLOAD_OLD_SCENE

		State.UNLOAD_OLD_SCENE:
			_unload_start_ms = now_ms
			var old_scene := tree.current_scene
			if _mobile_load() and DisplayServer.get_name() != "headless":
				_mobile_variants.capture(old_scene)
			_suspend_outgoing_scene_3d(old_scene)
			var stage := Node.new()
			stage.name = "_LoadingStage"
			tree.root.add_child(stage)
			tree.current_scene = stage
			_stage_node = stage
			if old_scene != null and is_instance_valid(old_scene) and old_scene != stage:
				old_scene.queue_free()
			# Cache cleanup follows the outgoing scene's deferred destruction.
			if not _is_menu_load:
				var dc_node := tree.root.get_node_or_null("DroneCatalog")
				if dc_node != null and dc_node.has_method("trim_model_cache"):
					dc_node.call("trim_model_cache", 1)
				LoadingScreenScript.set_progress(tree, 18.0,
						_tx("ЗВІЛЬНЕННЯ ПОПЕРЕДНЬОЇ СЦЕНИ…", "RELEASING PREVIOUS SCENE…"))
				_progress_frames += 1
			_wait_frames = PURGE_WAIT_FRAMES
			_unload_end_ms = Time.get_ticks_msec()
			_state = State.WAIT_PURGE_FRAMES

		State.WAIT_PURGE_FRAMES:
			if _wait_frames > 0:
				_wait_frames -= 1
				return
			# The previous scene has now left the tree. Its SubViewports and
			# materials no longer compete for shared cached resources.
			var before_bytes := OS.get_static_memory_usage()
			MemoryManagerScript.prepare_for_map_switch(_map_id, _is_menu_load)
			var purge_finished_ms := Time.get_ticks_msec()
			# Deferred scene destruction runs between frames, outside queue_free().
			_purge_details = {
				"overlay_ms": _unload_start_ms - _stage_start_ms,
				"unload_ms": _unload_end_ms - _unload_start_ms,
				"wait_frames_ms": now_ms - _unload_end_ms,
				"cleanup_ms": purge_finished_ms - now_ms,
				"before_static_bytes": before_bytes,
				"after_static_bytes": OS.get_static_memory_usage(),
			}
			_purge_ms = purge_finished_ms - _stage_start_ms
			_stage_start_ms = purge_finished_ms
			if not _is_menu_load:
				LoadingScreenScript.set_progress(tree, 30.0,
						_tx("ЗАВАНТАЖЕННЯ СЦЕНИ КАРТИ…", "LOADING LEVEL SCENE…"))
				_progress_frames += 1
			_wait_frames = 1
			_state = State.LOAD_TARGET_SCENE

		State.LOAD_TARGET_SCENE:
			if _wait_frames > 0:
				_wait_frames -= 1
				return
			var loaded := ResourceLoader.load(_scene_path, "PackedScene") as PackedScene
			_scene_pack_ms = Time.get_ticks_msec() - _stage_start_ms
			_stage_start_ms = Time.get_ticks_msec()
			if loaded == null:
				push_error("[SceneLoader] failed to load PackedScene: " + _scene_path)
				_abort_to_idle(true)
				return
			_packed_scene = loaded
			if not _is_menu_load:
				LoadingScreenScript.set_progress(tree, 45.0,
						_tx("ІНІЦІАЛІЗАЦІЯ СЦЕНИ…", "INSTANTIATING LEVEL…"))
				_progress_frames += 1
			_state = State.MOUNT_SCENE

		State.MOUNT_SCENE:
			if _packed_scene == null:
				push_error("[SceneLoader] packed scene missing at MOUNT_SCENE: " + _scene_path)
				_abort_to_idle(true)
				return
			var inst := _packed_scene.instantiate()
			_packed_scene = null
			if inst == null:
				push_error("[SceneLoader] failed to instantiate scene: " + _scene_path)
				_abort_to_idle(true)
				return
			if not _is_menu_load:
				inst.set_meta("_loading_render_suspended", true)
			tree.root.add_child(inst)
			tree.current_scene = inst
			if _stage_node != null and is_instance_valid(_stage_node):
				_stage_node.queue_free()
			_stage_node = null
			_target_scene = inst
			_scene_swap_ms = Time.get_ticks_msec() - _stage_start_ms
			_stage_start_ms = Time.get_ticks_msec()

			if _is_menu_load:
				_free_menu_curtain()
				var menu_total_ms := Time.get_ticks_msec() - _load_started_ms
				print("[LOAD_TIMING] SceneLoader map=menu total=%dms purge=%dms pack=%dms swap=%dms" % [
					menu_total_ms, _purge_ms, _scene_pack_ms, _scene_swap_ms
				])
				_last_load_metrics = {
					"map_id": "menu",
					"duration_ms": menu_total_ms,
					"purge_ms": _purge_ms,
					"purge_details": _purge_details,
					"shaders_ms": 0,
					"manifest_ms": 0,
					"scene_pack_ms": _scene_pack_ms,
					"scene_swap_ms": _scene_swap_ms,
					"level_ready_ms": 0,
					"timed_out": false,
					"progress_frames": _progress_frames,
					"level_ready": true,
					"unload_first": true,
				}
				_target_scene = null
				_state = State.IDLE
				_restore_fps_after_transition()
				load_finished.emit("menu", true)
				return

			_ready_deadline_ms = _stage_start_ms + READY_STALL_TIMEOUT_MS
			_ready_hard_deadline_ms = _stage_start_ms + READY_HARD_CAP_MS
			_last_seen_pct = float(inst.get("_load_progress_pct")) if "_load_progress_pct" in inst else -1.0
			_mobile_watchdog.begin(_stage_start_ms, _last_seen_pct)
			_state = State.WAIT_LEVEL_BUILD

		State.WAIT_LEVEL_BUILD:
			if _target_scene == null or not is_instance_valid(_target_scene):
				push_error("[SceneLoader] target scene freed during build map=" + _map_id)
				_abort_to_idle(true)
				return
			var needs_wait: bool = ("is_level_ready" in _target_scene) and not (_target_scene.get("is_level_ready") == true)
			if needs_wait:
				var cur_pct := float(_target_scene.get("_load_progress_pct")) if "_load_progress_pct" in _target_scene else -1.0
				if cur_pct > _last_seen_pct + 0.05:
					_last_seen_pct = cur_pct
					_ready_deadline_ms = mini(now_ms + READY_STALL_TIMEOUT_MS, _ready_hard_deadline_ms)
				if _mobile_load():
					if _mobile_watchdog.expired(now_ms, cur_pct):
						push_warning("[SceneLoader] stalled mobile build %s at %.1f%%, returning to menu" % [_map_id, cur_pct])
						_last_load_metrics = {
							"map_id": _map_id, "duration_ms": now_ms - _load_started_ms,
							"level_ready_ms": now_ms - _stage_start_ms,
							"level_ready": false, "timed_out": true,
						}
						_suspend_outgoing_scene_3d(_target_scene)
						_abort_to_idle(true)
						if _state == State.IDLE:
							start_menu_load(MOBILE_MENU)
					else:
						_progress_frames += 1
					return
				if now_ms >= _ready_deadline_ms or now_ms >= _ready_hard_deadline_ms:
					_timed_out = true
					push_warning("[SceneLoader] level_ready timeout map=%s after=%dms at %.1f%% — forcing reveal" % [
						_map_id, now_ms - _stage_start_ms, cur_pct
					])
				else:
					_progress_frames += 1
					return
			_level_ready_ms = now_ms - _stage_start_ms
			_finalized_once = false
			_wait_frames = 1
			_state = State.FINALIZE_REVEAL

		State.FINALIZE_REVEAL:
			if not _finalized_once:
				_finalized_once = true
				_finalize_scene_visuals(_target_scene, _timed_out)
				_pending_probes.clear()
				if _target_scene != null and is_instance_valid(_target_scene):
					if _mobile_load() or _timed_out:
						ReflectionProbeStaggerScript.activate_deferred_post_load(_target_scene, tree)
					else:
						# Bake desktop UPDATE_ONCE probes behind the loading overlay (1 per frame)
						# so takeoff has zero mid-flight cubemap-bake hitches.
						_pending_probes = ReflectionProbeStaggerScript.collect_pending_probes(_target_scene)
				if not _timed_out:
					LoadingScreenScript.set_progress(tree, 100.0,
							_tx("СИСТЕМИ ГОТОВІ · ЗАПУСК ПОЛЬОТУ", "SYSTEMS READY · LAUNCHING SORTIE"))
					_progress_frames += 1
				_wait_frames = 0 if _timed_out else 1
				return
			if not _pending_probes.is_empty():
				var rp: ReflectionProbe = _pending_probes.pop_front()
				if rp != null and is_instance_valid(rp):
					rp.set_meta(ReflectionProbeStaggerScript.META_BAKED, true)
					rp.visible = true
				return
			if _wait_frames > 0:
				_wait_frames -= 1
				return

			var audio_node := tree.root.get_node_or_null("Audio")
			if audio_node != null and is_instance_valid(audio_node) and audio_node.has_method("finish_map_load"):
				audio_node.call("finish_map_load", 0.0 if _timed_out else 0.35)
			if _timed_out:
				LoadingScreenScript.force_close(tree)
			else:
				LoadingScreenScript.fade_out_and_free(tree, 0.12)

			var total_ms := Time.get_ticks_msec() - _load_started_ms
			print("[LOAD_TIMING] SceneLoader map=%s total=%dms purge=%dms pack=%dms swap=%dms ready=%dms timeout=%s" % [
				_map_id, total_ms, _purge_ms, _scene_pack_ms, _scene_swap_ms, _level_ready_ms, str(_timed_out)
			])
			var ready_ok: bool = _target_scene != null and is_instance_valid(_target_scene) \
					and ((_target_scene.get("is_level_ready") == true) if "is_level_ready" in _target_scene else true)
			_last_load_metrics = {
				"map_id": _map_id,
				"duration_ms": total_ms,
				"purge_ms": _purge_ms,
				"purge_details": _purge_details,
				"shaders_ms": 0,
				"manifest_ms": 0,
				"scene_pack_ms": _scene_pack_ms,
				"scene_swap_ms": _scene_swap_ms,
				"level_ready_ms": _level_ready_ms,
				"timed_out": _timed_out,
				"progress_frames": _progress_frames,
				"level_ready": ready_ok,
				"unload_first": true,
			}
			var done_map := _map_id
			var ok: bool = not _timed_out and ready_ok
			_target_scene = null
			_state = State.IDLE
			_restore_fps_after_transition()
			load_finished.emit(done_map, ok)
