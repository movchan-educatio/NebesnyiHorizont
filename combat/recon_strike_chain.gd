## Multi-Stage Tactical Operation Chain: "RECON -> STRIKE" ("РОЗВІДКА -> УДАР").
##
## Stage 1 (RECON): Player optically or thermally scans HVT targets within range
##   (FLIR marks 45% faster and pierces tactical smoke screens & night darkness).
## Stage 2 (STRIKE): Marked HVTs receive live priority strike designations;
##   neutralizing all marked HVTs completes the chain and awards Career/Contract credit.
class_name ReconStrikeChain
extends Node

signal target_marked(target: Node3D, marked_count: int, total_count: int)
signal phase_changed(phase: int)
signal chain_completed(summary: Dictionary)

enum Phase {
	IDLE = 0,
	RECON = 1,
	STRIKE = 2,
	COMPLETED = 3,
}

const BattlefieldDirectorScript := preload("res://combat/battlefield_director.gd")
const CareerScript := preload("res://scripts/career/career_progression.gd")
const ContractScript := preload("res://scripts/career/contract_manager.gd")

@export var recon_range_rgb: float = 215.0
@export var recon_range_flir: float = 275.0
@export var mark_hold_rgb_sec: float = 2.0
@export var mark_hold_flir_sec: float = 1.15
@export var fov_half_angle_deg: float = 26.0

var phase: int = Phase.IDLE
var _drone: Node3D = null
var _camera: Camera3D = null
var _hvts: Array[Node3D] = []
var _hvt_ids: Array[int] = []
var _scan_progress: Dictionary = {}  # instance_id -> float [0..1]
var _marked: Dictionary = {}         # instance_id -> bool
var _destroyed: Dictionary = {}      # instance_id -> bool
var _markers: Dictionary = {}        # instance_id -> Label3D
var _flir_enabled: bool = false
var _elapsed_sec: float = 0.0
var _recon_done_sec: float = 0.0


func start_chain(drone: Node3D, targets: Array[Node3D], camera: Camera3D = null) -> bool:
	reset_chain()
	if drone == null or not is_instance_valid(drone) or targets.is_empty():
		return false
	_drone = drone
	_camera = camera
	for t in targets:
		if t != null and is_instance_valid(t) and t.get("is_destroyed") != true:
			var tid := t.get_instance_id()
			_hvts.append(t)
			_hvt_ids.append(tid)
			_scan_progress[tid] = 0.0
			_marked[tid] = false
			_destroyed[tid] = false
			if t.has_signal("destroyed"):
				var cb := Callable(self, "_on_hvt_destroyed").bind(tid)
				if not t.is_connected("destroyed", cb):
					t.connect("destroyed", cb)
	if _hvts.is_empty():
		return false
	phase = Phase.RECON
	phase_changed.emit(phase)
	set_physics_process(true)
	return true


func reset_chain() -> void:
	for tid in _markers.keys():
		var lbl: Variant = _markers[tid]
		if lbl is Node and is_instance_valid(lbl):
			(lbl as Node).queue_free()
	_markers.clear()
	_hvts.clear()
	_hvt_ids.clear()
	_scan_progress.clear()
	_marked.clear()
	_destroyed.clear()
	_elapsed_sec = 0.0
	_recon_done_sec = 0.0
	phase = Phase.IDLE
	set_physics_process(false)


func set_flir_enabled(active: bool) -> void:
	_flir_enabled = active


func get_marked_count() -> int:
	var n := 0
	for v in _marked.values():
		if bool(v):
			n += 1
	return n


func get_destroyed_count() -> int:
	var n := 0
	for v in _destroyed.values():
		if bool(v):
			n += 1
	return n


func get_total_count() -> int:
	return _hvts.size()


func get_scan_progress(target: Node3D) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0
	return float(_scan_progress.get(target.get_instance_id(), 0.0))


func is_target_marked(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return bool(_marked.get(target.get_instance_id(), false))


func get_hud_status(is_en: bool) -> String:
	var tot := get_total_count()
	if phase == Phase.RECON:
		return ("RECON %d/%d · SCAN HVTs" if is_en else "РОЗВІДКА %d/%d · СКАНУЙТЕ ЦІЛІ") % [get_marked_count(), tot]
	if phase == Phase.STRIKE:
		return ("STRIKE %d/%d · ENGAGE MARKED" if is_en else "УДАР %d/%d · ЗНИЩІТЬ ПОЗНАЧЕНІ") % [get_destroyed_count(), tot]
	if phase == Phase.COMPLETED:
		return "RECON -> STRIKE COMPLETE" if is_en else "ЛАНЦЮЖОК «РОЗВІДКА → УДАР» ВИКОНАНО"
	return ""


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.COMPLETED:
		return
	if _drone == null or not is_instance_valid(_drone):
		return
	_elapsed_sec += delta
	_check_destroyed_states()
	if phase == Phase.RECON:
		_tick_recon(delta)
	elif phase == Phase.STRIKE:
		if get_destroyed_count() >= get_total_count():
			_complete_chain()


func _tick_recon(delta: float) -> void:
	var obs_pos := _camera.global_position if (_camera != null and is_instance_valid(_camera)) else _drone.global_position
	var obs_fwd := -(_camera.global_transform.basis.z if (_camera != null and is_instance_valid(_camera)) else _drone.global_transform.basis.z)
	obs_fwd = obs_fwd.normalized()
	var max_r := recon_range_flir if _flir_enabled else recon_range_rgb
	var hold_t := mark_hold_flir_sec if _flir_enabled else mark_hold_rgb_sec
	var cos_limit := cos(deg_to_rad(fov_half_angle_deg))
	var director := BattlefieldDirectorScript.find_in_tree(self)

	for t in _hvts:
		if t == null or not is_instance_valid(t):
			continue
		var tid := t.get_instance_id()
		if bool(_marked.get(tid, false)):
			continue
		if t.get("is_destroyed") == true:
			_mark_hvt(t)
			continue
		var tpos := t.global_position + Vector3.UP * 1.6
		var to_t := tpos - obs_pos
		var dist := to_t.length()
		var in_sight := dist <= max_r and dist > 2.0 and obs_fwd.dot(to_t / dist) >= cos_limit
		if in_sight and director != null and director.is_los_obscured_by_smoke(obs_pos, tpos, _flir_enabled):
			in_sight = false
		if in_sight:
			var prog := clampf(float(_scan_progress.get(tid, 0.0)) + delta / maxf(hold_t, 0.2), 0.0, 1.0)
			_scan_progress[tid] = prog
			if prog >= 1.0:
				_mark_hvt(t)
		else:
			_scan_progress[tid] = maxf(float(_scan_progress.get(tid, 0.0)) - delta * 0.25, 0.0)

	if get_marked_count() >= get_total_count():
		_recon_done_sec = _elapsed_sec
		if get_destroyed_count() >= get_total_count():
			_complete_chain()
		else:
			phase = Phase.STRIKE
			phase_changed.emit(phase)


func _mark_hvt(target: Node3D) -> void:
	var tid := target.get_instance_id()
	if bool(_marked.get(tid, false)):
		return
	_marked[tid] = true
	_scan_progress[tid] = 1.0
	target.set_meta("recon_marked", true)
	_attach_hvt_diamond(target, tid)
	target_marked.emit(target, get_marked_count(), get_total_count())


func _attach_hvt_diamond(target: Node3D, tid: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _markers.has(tid):
		return
	var lbl := Label3D.new()
	lbl.name = "ReconHvtMarker"
	lbl.text = "◆ HVT"
	lbl.font_size = 64
	lbl.pixel_size = 0.012
	lbl.modulate = Color(1.0, 0.34, 0.14)
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	lbl.outline_size = 14
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = Vector3(0.0, 5.4, 0.0)
	target.add_child(lbl)
	_markers[tid] = lbl


func _on_hvt_destroyed(_pts: int, tid: int) -> void:
	_destroyed[tid] = true
	if _markers.has(tid):
		var lbl: Variant = _markers[tid]
		if lbl is Node and is_instance_valid(lbl):
			(lbl as Node).queue_free()
		_markers.erase(tid)
	if phase == Phase.STRIKE and get_destroyed_count() >= get_total_count():
		_complete_chain()


func _check_destroyed_states() -> void:
	for i in range(_hvts.size()):
		var t: Variant = _hvts[i]
		var tid: int = _hvt_ids[i]
		var dead: bool = (not is_instance_valid(t)) or ((t as Node).get("is_destroyed") == true)
		if dead and not bool(_destroyed.get(tid, false)):
			_destroyed[tid] = true
			if _markers.has(tid):
				var lbl: Variant = _markers[tid]
				if is_instance_valid(lbl):
					(lbl as Node).queue_free()
				_markers.erase(tid)


func _complete_chain() -> void:
	if phase == Phase.COMPLETED:
		return
	phase = Phase.COMPLETED
	set_physics_process(false)
	var summary := {
		"total_hvts": get_total_count(),
		"recon_sec": _recon_done_sec,
		"total_sec": _elapsed_sec,
		"bonus_score": 650,
		"bonus_xp": 320,
	}
	CareerScript.increment_stat("recon_strike_chains", 1, true)
	ContractScript.report_event("recon_strike_complete", 1)
	phase_changed.emit(phase)
	chain_completed.emit(summary)
