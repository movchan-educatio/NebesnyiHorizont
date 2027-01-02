class_name PerformanceGovernor
extends Node

## Smart GPU-aware adaptive internal-resolution governor.
##
## Features:
##   - Uses real RenderingServer GPU vs CPU render-time measurements together
##     with p95/EMA frame time so CPU spikes never trigger pointless downscaling.
##   - Ignores transient >80 ms hitches (scene loading, shader compile, Alt+Tab).
##   - Quantizes 3D scale onto clean 5% steps with hysteresis and long cooldowns
##     so Vulkan Forward+ never thrashes framebuffer reallocations.
##   - Properly accounts for VSync, Engine.max_fps, Eco 45 FPS cap and monitor
##     refresh rate: can even recover scale smoothly while VSync-locked at 60 FPS
##     by watching GPU render-time headroom!
##   - Keeps HUD/OSD at 100% native screen resolution.

const SAMPLE_TIME := 0.55
const STEP_SIZE := 0.05
const WARMUP_TIME := 3.5
const HITCH_IGNORE_SEC := 0.080

var target_fps := 60.0
var min_scale := 0.55
var max_scale := 0.90
var adaptive := false
var fsr_sharpness := 0.25

var _mobile_profile := false
var _sample_time := SAMPLE_TIME
var _down_step := STEP_SIZE
var _up_step := STEP_SIZE
var _bad_samples_before_down := 3
var _good_samples_before_up := 4
var _down_cooldown := 2.4
var _up_cooldown := 3.2

var _scale := 0.80
var _acc_time := 0.0
var _acc_frames := 0
var _frame_ms_ring: PackedFloat32Array = PackedFloat32Array()
var _gpu_ema_ms := 0.0
var _cpu_ema_ms := 0.0
var _has_gpu_timing := false
var _last_engine_frame := -1
var _gpu_samples_in_window := 0
var _vp_rid: RID = RID()

var _cooldown := 0.0
var _good_samples := 0
var _bad_samples := 0
var _warmup := WARMUP_TIME


func configure(preset: Dictionary) -> void:
	target_fps = float(preset.get("target_fps", 60.0))
	min_scale = clampf(float(preset.get("min_scale", preset.get("scale_3d", 1.0))), 0.40, 1.0)
	max_scale = clampf(float(preset.get("max_scale", preset.get("scale_3d", 1.0))), min_scale, 1.0)
	adaptive = bool(preset.get("adaptive", false))
	fsr_sharpness = float(preset.get("fsr_sharpness", 0.25))
	_mobile_profile = bool(preset.get("mobile_profile", QualityManager.is_mobile_renderer()))

	_sample_time = 0.45 if _mobile_profile else SAMPLE_TIME
	_down_step = 0.05
	_up_step = 0.05
	_bad_samples_before_down = 2 if _mobile_profile else 3
	_good_samples_before_up = 4 if _mobile_profile else 5
	# Longer cooldown on desktop Forward+ prevents framebuffer reallocation hitches.
	_down_cooldown = 1.25 if _mobile_profile else 2.6
	_up_cooldown = 2.0 if _mobile_profile else 3.6

	_scale = _quantize_scale(clampf(float(preset.get("scale_3d", max_scale)), min_scale, max_scale))
	var forced := OS.get_environment("QA_FORCE_SCALE")
	if not forced.is_empty():
		adaptive = false
		_scale = clampf(float(forced), 0.25, 1.0)
	if absf(max_scale - min_scale) < 0.02:
		adaptive = false

	_reset_window()
	_warmup = 2.0 if _mobile_profile else WARMUP_TIME
	_apply_scale()
	_enable_gpu_timing(adaptive)
	set_process(adaptive)


func notify_resume_from_pause(saved_scale: float = -1.0) -> void:
	if saved_scale > 0.24:
		_scale = clampf(saved_scale, min_scale, max_scale)
	_reset_window()
	_warmup = 1.2


func _enable_gpu_timing(enable: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport()
	if vp == null:
		return
	_vp_rid = vp.get_viewport_rid()
	if _vp_rid.is_valid():
		RenderingServer.viewport_set_measure_render_time(_vp_rid, enable)


func _reset_window() -> void:
	_acc_time = 0.0
	_acc_frames = 0
	_frame_ms_ring.clear()
	_gpu_samples_in_window = 0
	_cooldown = 0.0
	_good_samples = 0
	_bad_samples = 0


func _quantize_scale(v: float) -> float:
	var q := roundf(v * 20.0) / 20.0
	return clampf(q, min_scale, max_scale)


func _process(delta: float) -> void:
	if not adaptive:
		return
	if get_tree().paused:
		_reset_window()
		_warmup = maxf(_warmup, 0.8)
		return
	var raw_dt := delta
	var dt := minf(raw_dt, 0.25)
	_cooldown = maxf(0.0, _cooldown - dt)
	_warmup = maxf(0.0, _warmup - dt)
	# Ignore loading, shader compilation, Alt+Tab and post-transition frames.
	if _warmup > 0.0 or _cooldown > 0.0:
		_acc_time = 0.0
		_acc_frames = 0
		_frame_ms_ring.clear()
		return
	if raw_dt > HITCH_IGNORE_SEC:
		return

	_acc_time += dt
	_acc_frames += 1
	_frame_ms_ring.append(raw_dt * 1000.0)

	if _vp_rid.is_valid():
		var cur_frame := Engine.get_process_frames()
		if cur_frame != _last_engine_frame:
			_last_engine_frame = cur_frame
			var g_ms := RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
			var c_ms := RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
			if g_ms > 0.05 and g_ms < 200.0:
				_gpu_samples_in_window += 1
				if not _has_gpu_timing:
					_gpu_ema_ms = g_ms
					_cpu_ema_ms = c_ms
					_has_gpu_timing = true
				else:
					_gpu_ema_ms = lerpf(_gpu_ema_ms, g_ms, 0.14)
					_cpu_ema_ms = lerpf(_cpu_ema_ms, c_ms, 0.14)

	if _acc_time < _sample_time or _acc_frames < 12:
		return

	var fps := float(_acc_frames) / maxf(_acc_time, 0.0001)
	var p95_ms := _compute_p95(_frame_ms_ring)
	var live_gpu := _has_gpu_timing and _gpu_samples_in_window >= 3
	_acc_time = 0.0
	_acc_frames = 0
	_frame_ms_ring.clear()
	_gpu_samples_in_window = 0

	var goal := _effective_target()
	var budget_ms := 1000.0 / maxf(goal, 30.0)

	# Distinguish GPU-bound vs CPU-bound before ever sacrificing 3D clarity.
	var gpu_overloaded := false
	var gpu_has_headroom := false
	if live_gpu:
		var gpu_bound := _gpu_ema_ms >= maxf(_cpu_ema_ms * 0.85, 3.5)
		# Downscale if GPU time threatens frame budget AND frame pacing is suffering.
		gpu_overloaded = gpu_bound and (
			(_gpu_ema_ms > budget_ms * 0.90)
			or (fps < goal * 0.93 and _gpu_ema_ms > budget_ms * 0.74)
			or (p95_ms > budget_ms * 1.18 and _gpu_ema_ms > budget_ms * 0.78)
		)
		# Recover scale cleanly even while VSync-locked at 60 FPS if GPU has >=32% headroom!
		gpu_has_headroom = (_gpu_ema_ms < budget_ms * 0.66) \
				and (fps >= goal * 0.97) \
				and (p95_ms <= budget_ms * 1.08)
	else:
		gpu_overloaded = (fps < goal * 0.92) or (p95_ms > budget_ms * 1.22)
		gpu_has_headroom = (fps >= goal * 0.985) and (p95_ms <= budget_ms * 1.05)

	if gpu_overloaded:
		_good_samples = 0
		_bad_samples += 1
		if _bad_samples >= _bad_samples_before_down and _scale > min_scale + 0.005:
			var next_down := _quantize_scale(maxf(min_scale, _scale - _down_step))
			if next_down < _scale - 0.005:
				_set_scale(next_down)
				_cooldown = _down_cooldown
			_bad_samples = 0
	elif gpu_has_headroom:
		_bad_samples = 0
		_good_samples += 1
		if _good_samples >= _good_samples_before_up and _scale < max_scale - 0.005:
			var next_up := _quantize_scale(minf(max_scale, _scale + _up_step))
			if next_up > _scale + 0.005:
				_set_scale(next_up)
				_cooldown = _up_cooldown
			_good_samples = 0
	else:
		# Inside hysteresis deadband: hold steady so scale never oscillates.
		_good_samples = maxi(_good_samples - 1, 0)
		_bad_samples = maxi(_bad_samples - 1, 0)


func _compute_p95(samples: PackedFloat32Array) -> float:
	var n := samples.size()
	if n == 0:
		return 16.67
	var s := samples.duplicate()
	s.sort()
	return s[clampi(int(ceil(0.95 * float(n))) - 1, 0, n - 1)]


func current_scale() -> float:
	return _scale


func _set_scale(value: float) -> void:
	_scale = clampf(value, min_scale, max_scale)
	_apply_scale()
	print("[PerfGovernor] scale3d=", "%.2f" % _scale, " target=", int(_effective_target()),
			" gpu_ms=", "%.1f" % _gpu_ema_ms, " cpu_ms=", "%.1f" % _cpu_ema_ms,
			" fps=", Engine.get_frames_per_second())


func _apply_scale() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var target_s := _scale if _scale < 0.995 else 1.0
	var target_mode := QualityManager.scaling_mode() if target_s < 0.995 else Viewport.SCALING_3D_MODE_BILINEAR
	if vp.scaling_3d_mode != target_mode:
		vp.scaling_3d_mode = target_mode
	if absf(vp.scaling_3d_scale - target_s) > 0.002:
		vp.scaling_3d_scale = target_s
	if target_s < 0.995 and target_mode == Viewport.SCALING_3D_MODE_FSR:
		vp.fsr_sharpness = fsr_sharpness


## Effective reachable FPS target respecting user FPS cap, Eco cap and VSync/monitor refresh.
func _effective_target() -> float:
	var goal := target_fps
	if QualityManager.is_eco_mode():
		goal = minf(goal, 45.0)
	if Engine.max_fps > 0:
		goal = minf(goal, float(Engine.max_fps))
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh >= 30.0:
		var vsync_on := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
		if vsync_on or _mobile_profile:
			goal = minf(goal, refresh)
	return maxf(goal, 30.0)
