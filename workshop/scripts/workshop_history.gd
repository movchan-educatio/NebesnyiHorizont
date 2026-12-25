class_name WorkshopHistory
extends RefCounted

## Snapshot-based Undo / Redo history stack for DRONE WORKSHOP (Stages 4-8).
## Stores serialized DroneConfiguration snapshots with automatic deduplication,
## bounded memory footprint (MAX_STEPS), and clean signals for UI buttons.

signal history_changed(can_undo: bool, can_redo: bool)

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const MAX_STEPS := 40

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _current_hash: String = ""
var _current_snapshot: Dictionary = {}


func reset(initial_config: ConfigScript) -> void:
	_undo_stack.clear()
	_redo_stack.clear()
	if initial_config != null:
		_current_snapshot = initial_config.to_dict()
		_current_hash = JSON.stringify(_current_snapshot)
	else:
		_current_snapshot = {}
		_current_hash = ""
	history_changed.emit(false, false)


func push_state(config: ConfigScript) -> bool:
	if config == null:
		return false
	var snap := config.to_dict()
	var h := JSON.stringify(snap)
	if h == _current_hash:
		return false
	if not _current_snapshot.is_empty():
		_undo_stack.append(_current_snapshot)
		if _undo_stack.size() > MAX_STEPS:
			_undo_stack.pop_front()
	_redo_stack.clear()
	_current_snapshot = snap
	_current_hash = h
	history_changed.emit(can_undo(), can_redo())
	return true


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func undo(fallback_preset: int = 11, fallback_id: String = "") -> ConfigScript:
	if _undo_stack.is_empty():
		return null
	if not _current_snapshot.is_empty():
		_redo_stack.append(_current_snapshot)
		if _redo_stack.size() > MAX_STEPS:
			_redo_stack.pop_front()
	var prev: Dictionary = _undo_stack.pop_back()
	_current_snapshot = prev
	_current_hash = JSON.stringify(prev)
	history_changed.emit(can_undo(), can_redo())
	return ConfigScript.from_dict(prev, fallback_preset, fallback_id) as ConfigScript


func redo(fallback_preset: int = 11, fallback_id: String = "") -> ConfigScript:
	if _redo_stack.is_empty():
		return null
	if not _current_snapshot.is_empty():
		_undo_stack.append(_current_snapshot)
		if _undo_stack.size() > MAX_STEPS:
			_undo_stack.pop_front()
	var nxt: Dictionary = _redo_stack.pop_back()
	_current_snapshot = nxt
	_current_hash = JSON.stringify(nxt)
	history_changed.emit(can_undo(), can_redo())
	return ConfigScript.from_dict(nxt, fallback_preset, fallback_id) as ConfigScript


func get_undo_count() -> int:
	return _undo_stack.size()


func get_redo_count() -> int:
	return _redo_stack.size()
