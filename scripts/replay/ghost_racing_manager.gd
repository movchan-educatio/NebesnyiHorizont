class_name GhostRacingManager
extends Node

## Multi-Ghost Racing 2.0 Manager (Update 3 — Phase 3.2).
## Runs up to 4 simultaneous authored-model Ghost replays (`Gold Par`, `Silver Par`,
## `Personal Best`, and `Imported Rival FPVGHOST1:`), computes live split-time delta
## against the reference ghost (`-0.42s` emerald / `+0.31s` crimson), and submits
## personal best times/scores to Apple Game Center when available.

signal split_delta_updated(gate_index: int, delta_sec: float, reference_slot: String)
signal rival_imported(sample_count: int)

const GhostScript := preload("res://drone/Ghost.gd")
const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")

const SAMPLE_DT := 0.05  # 20 Hz matching Global.save_ghost_track / BigLevel
const SLOT_ORDER: Array[String] = ["gold", "silver", "pb", "rival"]

var map_id: String = "ruins"
var running: bool = false
var elapsed_sec: float = 0.0
var last_split_delta: float = 0.0
var active_reference_slot: String = "pb"

var _level: Node3D = null
var _ghosts: Dictionary = {}        # slot -> Ghost
var _ghost_times: Dictionary = {}   # slot -> float total duration
var _ghost_splits: Dictionary = {}  # slot -> Array[float] per gate
var _hud_layer: CanvasLayer = null
var _delta_lbl: Label = null
var _legend_lbl: Label = null
var _delta_flash_timer: float = 0.0


func setup(level: Node3D, canonical_map_id: String, show_hud: bool = true) -> void:
	_level = level
	map_id = canonical_map_id
	clear_ghosts()
	if show_hud:
		_ensure_hud()
	_load_saved_slots()
	_refresh_legend()


func clear_ghosts() -> void:
	for slot in _ghosts.keys():
		var g: Node = _ghosts[slot] as Node
		if g != null and is_instance_valid(g):
			g.queue_free()
	_ghosts.clear()
	_ghost_times.clear()
	_ghost_splits.clear()


func _exit_tree() -> void:
	clear_ghosts()
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.queue_free()


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _slot_ghost_type(slot: String) -> int:
	match slot:
		"gold":
			return GhostScript.Type.GOLD
		"silver":
			return GhostScript.Type.SILVER
		"rival":
			return GhostScript.Type.BRONZE
		_:
			return GhostScript.Type.PREVIOUS


func _load_saved_slots() -> void:
	if Global == null or not Global.has_method("load_ghost_track"):
		return
	var pb_samples: Array = Global.call("load_ghost_track", "race_pb_" + map_id)
	if not pb_samples.is_empty():
		register_ghost_slot("pb", pb_samples)
		# Synthesize faster Gold (0.90x time) and Silver (1.06x time) pace ghosts if not explicitly stored
		var gold_samples: Array = Global.call("load_ghost_track", "race_gold_" + map_id) as Array
		if gold_samples.is_empty():
			gold_samples = resample_track_pace(pb_samples, 0.90)
		register_ghost_slot("gold", gold_samples)
		var silver_samples: Array = Global.call("load_ghost_track", "race_silver_" + map_id) as Array
		if silver_samples.is_empty():
			silver_samples = resample_track_pace(pb_samples, 1.06)
		register_ghost_slot("silver", silver_samples)
	var rival_samples: Array = Global.call("load_ghost_track", "race_rival_" + map_id)
	if not rival_samples.is_empty():
		register_ghost_slot("rival", rival_samples)


## Resamples a 12-float transform array to a target duration ratio (e.g. 0.90 = 10% faster Gold pace).
static func resample_track_pace(samples: Array, time_scale: float) -> Array:
	if samples.size() < 2:
		return samples.duplicate(true)
	var s := clampf(time_scale, 0.5, 2.0)
	var out_count := maxi(2, int(roundf(float(samples.size()) * s)))
	var out: Array = []
	for i in range(out_count):
		var u := (float(i) / float(out_count - 1)) * float(samples.size() - 1)
		var i0 := int(floor(u))
		var i1 := mini(i0 + 1, samples.size() - 1)
		var frac := u - float(i0)
		var a: Array = samples[i0] as Array
		var b: Array = samples[i1] as Array
		if a.size() < 12 or b.size() < 12:
			out.append(a.duplicate())
			continue
		var row: Array = []
		row.resize(12)
		for k in range(12):
			row[k] = lerpf(float(a[k]), float(b[k]), frac)
		out.append(row)
	return out


func register_ghost_slot(slot: String, samples: Array, model_path: String = "", gate_splits: Array = []) -> bool:
	if not (slot in SLOT_ORDER) or samples.size() < 2:
		return false
	if _ghosts.has(slot):
		var old_g: Node = _ghosts[slot] as Node
		if old_g != null and is_instance_valid(old_g):
			old_g.queue_free()
		_ghosts.erase(slot)

	var g := GhostScript.new()
	g.name = "MultiGhost_" + slot
	g.type = _slot_ghost_type(slot)
	g.manual_step = true
	if _level != null and is_instance_valid(_level):
		_level.add_child(g)
	else:
		add_child(g)

	var resolved_model := model_path
	if resolved_model.is_empty() and DroneCatalog != null:
		resolved_model = str(DroneCatalog.preset(Global.drone_preset).get("model", ""))
	g.set_samples(samples, resolved_model)
	_ghosts[slot] = g
	_ghost_times[slot] = float(samples.size() - 1) * SAMPLE_DT
	if not gate_splits.is_empty():
		_ghost_splits[slot] = gate_splits.duplicate()
	else:
		_ghost_splits[slot] = []
	_pick_reference_slot()
	_refresh_legend()
	return true


func get_active_ghost_count() -> int:
	return _ghosts.size()


func get_slot_names() -> Array[String]:
	var out: Array[String] = []
	for s in SLOT_ORDER:
		if _ghosts.has(s):
			out.append(s)
	return out


func _pick_reference_slot() -> void:
	for s in ["pb", "rival", "gold", "silver"]:
		if _ghosts.has(s):
			active_reference_slot = s
			return
	active_reference_slot = "pb"


func start_race() -> void:
	running = true
	elapsed_sec = 0.0
	last_split_delta = 0.0
	for slot in _ghosts.keys():
		var g: Node = _ghosts[slot] as Node
		if g != null and is_instance_valid(g):
			g.call("reset_replay")
			g.call("start_replay")


func stop_race() -> void:
	running = false
	for slot in _ghosts.keys():
		var g: Node = _ghosts[slot] as Node
		if g != null and is_instance_valid(g):
			g.call("stop_replay")


func _physics_process(delta: float) -> void:
	if _delta_flash_timer > 0.0:
		_delta_flash_timer = maxf(0.0, _delta_flash_timer - delta)
		if _delta_flash_timer <= 0.0 and _delta_lbl != null and is_instance_valid(_delta_lbl):
			_delta_lbl.visible = false
	if not running:
		return
	step_playback(delta)


func step_playback(delta: float) -> void:
	elapsed_sec += delta
	var f_float := elapsed_sec / SAMPLE_DT
	var idx := int(floor(f_float))
	var frac := f_float - float(idx)
	for slot in _ghosts.keys():
		var g: Node = _ghosts[slot] as Node
		if g == null or not is_instance_valid(g):
			continue
		var rpl: Variant = g.get("replay")
		if rpl is Array and not (rpl as Array).is_empty():
			var clamped_idx := mini(idx, (rpl as Array).size() - 1)
			g.set("frame", clamped_idx)
			g.call("update_transform", frac if clamped_idx < (rpl as Array).size() - 1 else 0.0)


## Computes split-time delta at gate `gate_index` (1-based) out of `total_gates`.
## Negative delta = ahead of ghost (faster, emerald green); positive = behind (crimson).
func report_gate_split(gate_index: int, total_gates: int, player_time_sec: float = -1.0) -> float:
	var t := elapsed_sec if player_time_sec < 0.0 else player_time_sec
	var ref_time := _reference_gate_time(active_reference_slot, gate_index, total_gates)
	if ref_time <= 0.0:
		return 0.0
	last_split_delta = t - ref_time
	_show_delta(last_split_delta)
	split_delta_updated.emit(gate_index, last_split_delta, active_reference_slot)
	return last_split_delta


func _reference_gate_time(slot: String, gate_index: int, total_gates: int) -> float:
	var splits: Variant = _ghost_splits.get(slot, [])
	if splits is Array and gate_index >= 1 and gate_index <= (splits as Array).size():
		return float((splits as Array)[gate_index - 1])
	var total_dur := float(_ghost_times.get(slot, 0.0))
	if total_dur <= 0.0 or total_gates <= 0:
		return 0.0
	return total_dur * (float(gate_index) / float(total_gates))


func record_finished_run(samples: Array, total_time_sec: float, score: int = 0) -> bool:
	if samples.size() < 2 or total_time_sec <= 0.0:
		return false
	var prev_pb := float(_ghost_times.get("pb", 99999.0))
	var is_new_pb := total_time_sec < prev_pb or not _ghosts.has("pb")
	if is_new_pb:
		if Global != null and Global.has_method("save_ghost_track"):
			Global.call("save_ghost_track", "race_pb_" + map_id, samples)
		register_ghost_slot("pb", samples)
		if not _ghosts.has("gold"):
			register_ghost_slot("gold", resample_track_pace(samples, 0.90))
		if not _ghosts.has("silver"):
			register_ghost_slot("silver", resample_track_pace(samples, 1.06))
	if Global != null and Global.has_method("submit_game_center_score"):
		var gc_score := score if score > 0 else maxi(1, int(roundf(100000.0 / maxf(1.0, total_time_sec))))
		Global.call("submit_game_center_score", "race_time_" + map_id, gc_score)
	return is_new_pb


func import_rival_code(encoded_code: String) -> int:
	if Global == null or not Global.has_method("import_ghost_track_text"):
		return 0
	var samples: Array = Global.call("import_ghost_track_text", encoded_code, "race_rival_" + map_id)
	if samples.size() < 2:
		return 0
	register_ghost_slot("rival", samples)
	rival_imported.emit(samples.size())
	return samples.size()


func export_pb_code() -> String:
	if Global == null or not Global.has_method("export_ghost_track_text"):
		return ""
	return str(Global.call("export_ghost_track_text", "race_pb_" + map_id))


func _ensure_hud() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		return
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 17
	add_child(_hud_layer)

	_delta_lbl = Label.new()
	_delta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_delta_lbl.anchor_left = 0.5
	_delta_lbl.anchor_right = 0.5
	_delta_lbl.anchor_top = 0.0
	_delta_lbl.anchor_bottom = 0.0
	_delta_lbl.offset_left = -120.0
	_delta_lbl.offset_right = 120.0
	_delta_lbl.offset_top = 114.0
	_delta_lbl.offset_bottom = 148.0
	_delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delta_lbl.add_theme_font_override("font", VoltThemeScript.font_display())
	_delta_lbl.add_theme_font_size_override("font_size", 24)
	_delta_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.92))
	_delta_lbl.add_theme_constant_override("outline_size", 5)
	_delta_lbl.visible = false
	_hud_layer.add_child(_delta_lbl)

	_legend_lbl = Label.new()
	_legend_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend_lbl.anchor_left = 0.5
	_legend_lbl.anchor_right = 0.5
	_legend_lbl.anchor_top = 0.0
	_legend_lbl.anchor_bottom = 0.0
	_legend_lbl.offset_left = -220.0
	_legend_lbl.offset_right = 220.0
	_legend_lbl.offset_top = 148.0
	_legend_lbl.offset_bottom = 170.0
	_legend_lbl.visible = false
	_legend_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_legend_lbl.add_theme_font_size_override("font_size", 11)
	_legend_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96, 0.85))
	_legend_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.85))
	_legend_lbl.add_theme_constant_override("outline_size", 3)
	_hud_layer.add_child(_legend_lbl)


func _show_delta(delta_sec: float) -> void:
	if _delta_lbl == null or not is_instance_valid(_delta_lbl):
		return
	var sign_str := "+" if delta_sec > 0.0 else ""
	_delta_lbl.text = "%s%.2fs (%s)" % [sign_str, delta_sec, active_reference_slot.to_upper()]
	var col := Color(0.28, 0.96, 0.52) if delta_sec <= 0.0 else Color(1.0, 0.34, 0.34)
	_delta_lbl.add_theme_color_override("font_color", col)
	_delta_lbl.visible = true
	_delta_flash_timer = 2.6


func _refresh_legend() -> void:
	if _legend_lbl == null or not is_instance_valid(_legend_lbl):
		return
	if _ghosts.is_empty():
		_legend_lbl.text = ""
		_legend_lbl.visible = false
		return
	var tags: PackedStringArray = []
	for s in SLOT_ORDER:
		if _ghosts.has(s):
			tags.append("%s %.1fs" % [s.to_upper(), float(_ghost_times.get(s, 0.0))])
	_legend_lbl.text = ("GHOSTS: " if _is_en() else "ПРИВИДИ: ") + "  ·  ".join(tags)
	_legend_lbl.visible = true
