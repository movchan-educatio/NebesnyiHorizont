class_name FreestyleTrickEngine
extends Node

## Real-time FPV Freestyle Trick Detector & Combo Multiplier HUD (Update 3 — Phase 3.2).
## Analyzes body-frame angular velocities, attitude, linear velocity, and AGL every tick to detect
## 10 authentic FPV freestyle maneuvers with clean-recovery combo chaining (`x1..x8`).
## Works both live on a Drone in BigLevel and deterministically via `feed_sample(...)` in tests.

signal trick_detected(trick_id: String, title: String, base_points: int, multiplier: int, total_points: int)
signal combo_banked(banked_points: int, combo_count: int, max_multiplier: int)
signal combo_broken(lost_points: int)

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const TerrainHeightQueryScript := preload("res://scripts/util/terrain_height_query.gd")

const COMBO_WINDOW_SEC := 4.5
const MAX_MULTIPLIER := 8
const TRICK_COOLDOWN_SEC := 1.15

const TRICKS := {
	"barrel_roll": {"ua": "БОЧКА 360°", "en": "BARREL ROLL", "pts": 120},
	"snap_flip": {"ua": "ФРОНТ/БЕК ФЛІП", "en": "SNAP FLIP", "pts": 130},
	"flat_spin": {"ua": "ФЛЕТ-СПІН 360°", "en": "FLAT SPIN 360°", "pts": 150},
	"inverted_yaw_spin": {"ua": "ІНВЕРТОВАНИЙ ЯВ-СПІН", "en": "INVERTED YAW SPIN", "pts": 260},
	"power_loop": {"ua": "POWER LOOP", "en": "POWER LOOP", "pts": 320},
	"split_s": {"ua": "SPLIT-S РОЗВОРОТ", "en": "SPLIT-S REVERSAL", "pts": 280},
	"matty_flip": {"ua": "MATTY FLIP", "en": "MATTY FLIP", "pts": 360},
	"juicy_flick": {"ua": "JUICY FLICK", "en": "JUICY FLICK", "pts": 240},
	"dive_pullout": {"ua": "ВИХІД ІЗ ПІКІРУВАННЯ", "en": "DIVE PULLOUT", "pts": 220},
	"low_proximity": {"ua": "ПРОКСІМІТІ ПРОХІД", "en": "LOW PROXIMITY RUN", "pts": 190},
}

var enabled: bool = true
var hud_enabled: bool = true

var session_score: int = 0
var pending_combo_score: int = 0
var combo_count: int = 0
var combo_multiplier: int = 1
var combo_timer: float = 0.0
var best_combo_score: int = 0
var best_combo_chain: int = 0
var trick_counts: Dictionary = {}

var _drone: Node3D = null
var _level: Node3D = null
var _ground_y: float = 0.0
var _sim_time: float = 0.0

# Continuous kinematic accumulators
var _roll_accum_deg: float = 0.0
var _pitch_accum_deg: float = 0.0
var _yaw_accum_deg: float = 0.0
var _inv_yaw_accum_deg: float = 0.0
var _roll_window_timer: float = 0.0
var _pitch_window_timer: float = 0.0
var _yaw_window_timer: float = 0.0

# Power Loop / Split-S / Matty / Dive / Juicy / Proximity state
var _loop_alt_start: float = 0.0
var _loop_alt_peak: float = -999.0
var _loop_active: bool = false
var _split_s_inverted_seen: bool = false
var _split_s_start_alt: float = 0.0
var _split_s_timer: float = 0.0
var _matty_inverted_fwd_sec: float = 0.0
var _dive_peak_speed: float = 0.0
var _dive_timer: float = 0.0
var _flick_peak_sign: int = 0
var _flick_timer: float = 0.0
var _proximity_sec: float = 0.0
var _cooldowns: Dictionary = {}  # trick_id -> last sim_time

# HUD
var _hud_layer: CanvasLayer = null
var _panel: PanelContainer = null
var _trick_lbl: Label = null
var _combo_lbl: Label = null
var _score_lbl: Label = null
var _popup_timer: float = 0.0


func initialize(level: Node3D, drone: Node3D, ground_y: float = 0.0, show_hud: bool = true) -> void:
	_level = level
	_drone = drone
	_ground_y = ground_y
	hud_enabled = show_hud
	reset_session()
	if _drone != null and is_instance_valid(_drone) and _drone.has_signal("crashed"):
		var cb := Callable(self, "_on_drone_crashed")
		if not _drone.is_connected("crashed", cb):
			_drone.connect("crashed", cb)
	if hud_enabled:
		_ensure_hud()


func reset_session() -> void:
	session_score = 0
	pending_combo_score = 0
	combo_count = 0
	combo_multiplier = 1
	combo_timer = 0.0
	best_combo_score = 0
	best_combo_chain = 0
	trick_counts.clear()
	_reset_accumulators()
	_cooldowns.clear()
	_refresh_hud()


func _reset_accumulators() -> void:
	_roll_accum_deg = 0.0
	_pitch_accum_deg = 0.0
	_yaw_accum_deg = 0.0
	_inv_yaw_accum_deg = 0.0
	_roll_window_timer = 0.0
	_pitch_window_timer = 0.0
	_yaw_window_timer = 0.0
	_loop_active = false
	_loop_alt_peak = -999.0
	_split_s_inverted_seen = false
	_split_s_timer = 0.0
	_matty_inverted_fwd_sec = 0.0
	_dive_peak_speed = 0.0
	_dive_timer = 0.0
	_flick_peak_sign = 0
	_flick_timer = 0.0
	_proximity_sec = 0.0


func _exit_tree() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.queue_free()


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func _ensure_hud() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		return
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 16
	add_child(_hud_layer)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -286.0
	_panel.offset_right = -14.0
	_panel.offset_top = 56.0
	_panel.offset_bottom = 148.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.78)
	sb.border_color = Color(0.95, 0.85, 0.22, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	_hud_layer.add_child(_panel)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	_panel.add_child(v)

	_trick_lbl = Label.new()
	_trick_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_trick_lbl.add_theme_font_override("font", VoltThemeScript.font_display())
	_trick_lbl.add_theme_font_size_override("font_size", 18)
	_trick_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	v.add_child(_trick_lbl)

	_combo_lbl = Label.new()
	_combo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_combo_lbl.add_theme_font_size_override("font_size", 13)
	_combo_lbl.add_theme_color_override("font_color", Color(0.28, 0.96, 0.84))
	v.add_child(_combo_lbl)

	_score_lbl = Label.new()
	_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_score_lbl.add_theme_font_size_override("font_size", 11)
	_score_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
	v.add_child(_score_lbl)


func _physics_process(delta: float) -> void:
	if not enabled:
		return
	if _drone == null or not is_instance_valid(_drone):
		if _level != null and is_instance_valid(_level):
			_drone = _level.get_node_or_null("Drone") as Node3D
		return
	var armed: bool = false
	var fc: Variant = _drone.get("flight_controller")
	var throttle: float = 0.0
	if fc != null:
		armed = (fc.get("state_armed") == true)
		var inp: Variant = fc.get("input")
		if inp is Array and (inp as Array).size() >= 1:
			throttle = clampf((float((inp as Array)[0]) + 1.0) * 0.5, 0.0, 1.0)
	var lin_vel := Vector3.ZERO
	var ang_vel_world := Vector3.ZERO
	if _drone is RigidBody3D:
		var rb := _drone as RigidBody3D
		lin_vel = rb.linear_velocity
		ang_vel_world = rb.angular_velocity
	var basis := _drone.global_transform.basis
	var ang_vel_local := basis.inverse() * ang_vel_world
	var pos := _drone.global_position
	var terr_y := _ground_y
	if _level != null and is_instance_valid(_level) and _level.has_method("_get_current_map_id"):
		terr_y = TerrainHeightQueryScript.height_at(str(_level.call("_get_current_map_id")), pos.x, pos.z)
	var agl := maxf(0.0, pos.y - terr_y)
	feed_sample(delta, basis, lin_vel, ang_vel_local, agl, throttle, armed)


## Deterministic kinematic sample feed (usable both in live gameplay and headless unit tests).
## `ang_vel_local` is body-frame angular velocity in rad/s (x=pitch, y=yaw, z=roll).
func feed_sample(delta: float, basis: Basis, lin_vel: Vector3, ang_vel_local: Vector3,
		agl: float, _throttle: float, armed: bool) -> void:
	if delta <= 0.0 or not enabled:
		return
	_sim_time += delta

	# Combo timer banking
	if combo_count > 0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			bank_combo()

	if _popup_timer > 0.0:
		_popup_timer = maxf(0.0, _popup_timer - delta)
		if _popup_timer <= 0.0 and combo_count == 0 and _panel != null and is_instance_valid(_panel):
			_panel.visible = false

	if not armed or agl < 0.65:
		_reset_accumulators()
		return

	var pitch_deg_s := rad_to_deg(ang_vel_local.x)
	var yaw_deg_s := rad_to_deg(ang_vel_local.y)
	var roll_deg_s := rad_to_deg(ang_vel_local.z)
	var up_y := basis.y.y
	var is_inverted := up_y < -0.35
	var local_vel := basis.inverse() * lin_vel
	var speed := lin_vel.length()

	# 1. Roll accumulator -> Barrel Roll
	if absf(roll_deg_s) > 120.0:
		_roll_accum_deg += roll_deg_s * delta
		_roll_window_timer = 0.0
	else:
		_roll_window_timer += delta
		if _roll_window_timer > 0.45:
			_roll_accum_deg = move_toward(_roll_accum_deg, 0.0, 420.0 * delta)

	# 2. Pitch accumulator -> Power Loop / Matty Flip / Snap Flip
	if absf(pitch_deg_s) > 105.0:
		if not _loop_active:
			_loop_active = true
			_loop_alt_start = agl
			_loop_alt_peak = agl
		_loop_alt_peak = maxf(_loop_alt_peak, agl)
		_pitch_accum_deg += pitch_deg_s * delta
		_pitch_window_timer = 0.0
	else:
		_pitch_window_timer += delta
		if _pitch_window_timer > 0.55:
			_pitch_accum_deg = move_toward(_pitch_accum_deg, 0.0, 380.0 * delta)
			if absf(_pitch_accum_deg) < 25.0:
				_loop_active = false

	# 3. Yaw accumulator -> Flat Spin / Inverted Yaw Spin
	if absf(yaw_deg_s) > 120.0:
		if is_inverted:
			_inv_yaw_accum_deg += yaw_deg_s * delta
		else:
			_yaw_accum_deg += yaw_deg_s * delta
		_yaw_window_timer = 0.0
	else:
		_yaw_window_timer += delta
		if _yaw_window_timer > 0.55:
			_yaw_accum_deg = move_toward(_yaw_accum_deg, 0.0, 360.0 * delta)
			_inv_yaw_accum_deg = move_toward(_inv_yaw_accum_deg, 0.0, 360.0 * delta)

	# 4. Matty Flip tracking (inverted while translating forward)
	if is_inverted and local_vel.z < -3.5 and absf(pitch_deg_s) > 85.0:
		_matty_inverted_fwd_sec += delta
	elif not is_inverted and _matty_inverted_fwd_sec > 0.0:
		_matty_inverted_fwd_sec = maxf(0.0, _matty_inverted_fwd_sec - delta * 2.0)

	# 5. Split-S tracking (rolled inverted at altitude, then pitched out while losing altitude)
	if is_inverted and agl > 8.0 and absf(_roll_accum_deg) >= 135.0:
		if not _split_s_inverted_seen:
			_split_s_inverted_seen = true
			_split_s_start_alt = agl
			_split_s_timer = 0.0
	if _split_s_inverted_seen:
		_split_s_timer += delta
		if _split_s_timer > 3.2:
			_split_s_inverted_seen = false
		elif up_y > 0.65 and (_split_s_start_alt - agl) >= 5.5 and absf(_pitch_accum_deg) >= 120.0:
			_award_trick("split_s")
			_split_s_inverted_seen = false
			_roll_accum_deg = 0.0
			_pitch_accum_deg = 0.0

	# 6. Juicy Flick (high-rate multi-axis snap reversal > 360 deg/s within 0.65s)
	var combo_rate := absf(roll_deg_s) + absf(pitch_deg_s)
	var cur_sign := 1 if (roll_deg_s + pitch_deg_s) >= 0.0 else -1
	if combo_rate > 380.0 and absf(roll_deg_s) > 150.0 and absf(pitch_deg_s) > 150.0:
		if _flick_peak_sign == 0:
			_flick_peak_sign = cur_sign
			_flick_timer = 0.65
		elif _flick_peak_sign != cur_sign and _flick_timer > 0.0:
			_award_trick("juicy_flick")
			_flick_peak_sign = 0
			_flick_timer = 0.0
	elif _flick_timer > 0.0:
		_flick_timer -= delta
		if _flick_timer <= 0.0:
			_flick_peak_sign = 0

	# 7. Dive Pullout (steep descent < -13 m/s cleanly leveled out near ground)
	if lin_vel.y < -13.0:
		_dive_peak_speed = maxf(_dive_peak_speed, -lin_vel.y)
		_dive_timer = 2.0
	elif _dive_timer > 0.0:
		_dive_timer -= delta
		if lin_vel.y > -2.0 and up_y > 0.65 and agl <= 14.0 and _dive_peak_speed >= 14.0:
			_award_trick("dive_pullout")
			_dive_peak_speed = 0.0
			_dive_timer = 0.0

	# 8. Low Proximity Run (fast low flight < 4.5m AGL at > 16 m/s for >= 1.6s)
	if agl >= 0.8 and agl <= 4.5 and speed >= 16.0 and up_y > 0.45:
		_proximity_sec += delta
		if _proximity_sec >= 1.6:
			_award_trick("low_proximity")
			_proximity_sec = 0.0
	else:
		_proximity_sec = maxf(0.0, _proximity_sec - delta * 2.0)

	# Full-rotation triggers
	if absf(_pitch_accum_deg) >= 325.0:
		if _matty_inverted_fwd_sec >= 0.22:
			_award_trick("matty_flip")
		elif (_loop_alt_peak - _loop_alt_start) >= 4.5 and speed >= 8.0:
			_award_trick("power_loop")
		else:
			_award_trick("snap_flip")
		_pitch_accum_deg = 0.0
		_loop_active = false
		_matty_inverted_fwd_sec = 0.0

	if absf(_roll_accum_deg) >= 330.0:
		_award_trick("barrel_roll")
		_roll_accum_deg = 0.0

	if absf(_inv_yaw_accum_deg) >= 245.0:
		_award_trick("inverted_yaw_spin")
		_inv_yaw_accum_deg = 0.0

	if absf(_yaw_accum_deg) >= 335.0:
		_award_trick("flat_spin")
		_yaw_accum_deg = 0.0


func _award_trick(trick_id: String) -> void:
	if not TRICKS.has(trick_id):
		return
	var last_t := float(_cooldowns.get(trick_id, -99.0))
	if _sim_time - last_t < TRICK_COOLDOWN_SEC:
		return
	_cooldowns[trick_id] = _sim_time

	var info: Dictionary = TRICKS[trick_id] as Dictionary
	var base_pts: int = int(info.get("pts", 100))
	combo_count += 1
	combo_multiplier = clampi(combo_count, 1, MAX_MULTIPLIER)
	var gained := base_pts * combo_multiplier
	pending_combo_score += gained
	combo_timer = COMBO_WINDOW_SEC
	trick_counts[trick_id] = int(trick_counts.get(trick_id, 0)) + 1

	var title := str(info.get("en" if _is_en() else "ua", trick_id.to_upper()))
	_popup_timer = 3.2
	_refresh_hud(title, gained)
	trick_detected.emit(trick_id, title, base_pts, combo_multiplier, gained)

	# Forward to MultiplayerSessionBridge if in an online room
	if _level != null and is_instance_valid(_level):
		var bridge := _level.get_node_or_null("MultiplayerSessionBridge")
		if bridge != null and bridge.has_method("report_freestyle_trick"):
			bridge.call("report_freestyle_trick", title, gained)


func bank_combo() -> int:
	if combo_count <= 0 or pending_combo_score <= 0:
		combo_count = 0
		combo_multiplier = 1
		pending_combo_score = 0
		combo_timer = 0.0
		return 0
	var banked := pending_combo_score
	var chain := combo_count
	var mult := combo_multiplier
	session_score += banked
	best_combo_score = maxi(best_combo_score, banked)
	best_combo_chain = maxi(best_combo_chain, chain)
	pending_combo_score = 0
	combo_count = 0
	combo_multiplier = 1
	combo_timer = 0.0
	_refresh_hud()
	combo_banked.emit(banked, chain, mult)
	if Global != null and Global.has_method("submit_game_center_score"):
		Global.call("submit_game_center_score", "freestyle_session_score", session_score)
	return banked


func _on_drone_crashed(_reason: String = "") -> void:
	break_combo()


func break_combo() -> void:
	var lost := pending_combo_score
	pending_combo_score = 0
	combo_count = 0
	combo_multiplier = 1
	combo_timer = 0.0
	_reset_accumulators()
	if lost > 0:
		_popup_timer = 2.0
		_refresh_hud("COMBO LOST" if _is_en() else "КОМБО ВТРАЧЕНО", 0)
		combo_broken.emit(lost)


func get_total_score() -> int:
	return session_score + pending_combo_score


func _refresh_hud(last_trick_title: String = "", last_gained: int = 0) -> void:
	if not hud_enabled or _panel == null or not is_instance_valid(_panel):
		return
	var active := combo_count > 0 or _popup_timer > 0.0
	_panel.visible = active
	if not active:
		return
	if _trick_lbl != null and not last_trick_title.is_empty():
		_trick_lbl.text = ("%s +%d" % [last_trick_title, last_gained]) if last_gained > 0 else last_trick_title
	if _combo_lbl != null:
		if combo_count > 0:
			_combo_lbl.text = "COMBO x%d  •  %d pts  (%.1fs)" % [combo_multiplier, pending_combo_score, maxf(0.0, combo_timer)]
		else:
			_combo_lbl.text = "BANKED" if _is_en() else "ЗАРАХОВАНО"
	if _score_lbl != null:
		_score_lbl.text = ("FREESTYLE SCORE: %d" if _is_en() else "РАХУНОК ФРІСТАЙЛ: %d") % get_total_score()
