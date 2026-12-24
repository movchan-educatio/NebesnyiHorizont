extends RefCounted

# A blocked GPU upload can consume a full timeout in a single frame. Give the
# level at least a few process frames to resume its build coroutine.
const STALL_MS := 18000
const TOTAL_MS := 120000
const MIN_IDLE_FRAMES := 6
var _last_ms := 0
var _active_ms := 0
var _idle_ms := 0
var _idle_frames := 0
var _progress := -1.0
var _suspended := false


func begin(now_ms: int, progress: float) -> void:
	_last_ms = now_ms
	_progress = progress
	_active_ms = 0
	_idle_ms = 0
	_idle_frames = 0


func suspend(value: bool, now_ms: int) -> void:
	if value != _suspended:
		_suspended = value
		_last_ms = now_ms


func expired(now_ms: int, progress: float) -> bool:
	if _suspended:
		return false
	var elapsed := maxi(0, now_ms - _last_ms)
	_last_ms = now_ms
	_active_ms += elapsed
	if progress > _progress + 0.05:
		_progress = progress
		_idle_ms = 0
		_idle_frames = 0
	else:
		_idle_ms += elapsed
		_idle_frames += 1
	return _active_ms >= TOTAL_MS or (_idle_ms >= STALL_MS and _idle_frames >= MIN_IDLE_FRAMES)
