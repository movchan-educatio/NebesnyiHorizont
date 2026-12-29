class_name ProAcroAcademy
extends Node

## Pro Acro Academy (Update 3 — Phase 3.2).
## 10 structured progressive Acro FPV lessons with a live 2D Ghost Stick Tutor overlay
## showing animated target Mode-2 RC gimbal choreography alongside the pilot's real sticks.

signal lesson_started(lesson_index: int, lesson_data: Dictionary)
signal lesson_progress(lesson_index: int, ratio: float, stick_match: float)
signal lesson_completed(lesson_index: int, lesson_id: String, score: int)
signal academy_completed()
signal closed()

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const TrickEngineScript := preload("res://scripts/freestyle/freestyle_trick_engine.gd")

const SAVE_PATH := "user://config_G3/acro_academy.json"

## 10 progressive Acro lessons (all bilingual UA/EN).
## Stick vectors: left = (yaw [-1..1], throttle [-1..1]), right = (roll [-1..1], pitch [-1..1]).
const LESSONS: Array[Dictionary] = [
	{
		"id": "acro_hover",
		"index": 1,
		"title_ua": "1. ЗАВИСАННЯ В ACRO",
		"title_en": "1. ACRO HOVER CONTROL",
		"desc_ua": "Утримуйте дрон у повітрі в режимі ACRO (газ 42–58%, мінімум крену) протягом 4 секунд.",
		"desc_en": "Hold a steady hover in ACRO mode (42–58% throttle, level attitude) for 4 seconds.",
		"goal_type": "hover_hold",
		"duration": 4.0,
		"xp": 80,
		"keyframes": [
			{"t": 0.0, "l": [0.0, -0.05], "r": [0.0, 0.0]},
			{"t": 1.0, "l": [0.0, 0.04], "r": [0.04, -0.04]},
			{"t": 2.0, "l": [0.0, -0.02], "r": [-0.04, 0.04]},
		],
	},
	{
		"id": "banked_turn",
		"index": 2,
		"title_ua": "2. КООРДИНОВАНИЙ ВІРАЖ",
		"title_en": "2. COORDINATED BANKED TURN",
		"desc_ua": "Поєднайте Roll + Yaw в один бік із плавною тягою, виконавши чистий віраж 180°.",
		"desc_en": "Coordinate Roll + Yaw in the same direction with steady throttle for a smooth 180° turn.",
		"goal_type": "coordinated_turn",
		"target_deg": 180.0,
		"xp": 100,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.10], "r": [0.0, 0.15]},
			{"t": 0.8, "l": [0.42, 0.20], "r": [0.45, 0.22]},
			{"t": 2.0, "l": [0.40, 0.20], "r": [0.35, 0.18]},
			{"t": 2.6, "l": [0.0, 0.10], "r": [0.0, 0.10]},
		],
	},
	{
		"id": "clean_roll",
		"index": 3,
		"title_ua": "3. ЧИСТА БОЧКА 360°",
		"title_en": "3. CLEAN 360° BARREL ROLL",
		"desc_ua": "Короткий підйом газу, скидання газу до 15%, різкий Roll 360° та підхоплення газом.",
		"desc_en": "Bump throttle, cut to 15%, snap a clean 360° roll, and catch with throttle.",
		"goal_type": "trick",
		"trick_id": "barrel_roll",
		"xp": 120,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.55], "r": [0.0, 0.0]},
			{"t": 0.4, "l": [0.0, -0.70], "r": [0.95, 0.0]},
			{"t": 1.0, "l": [0.0, -0.65], "r": [0.95, 0.0]},
			{"t": 1.3, "l": [0.0, 0.35], "r": [0.0, 0.0]},
		],
	},
	{
		"id": "clean_flip",
		"index": 4,
		"title_ua": "4. ФРОНТ / БЕК ФЛІП 360°",
		"title_en": "4. CRISP 360° PITCH FLIP",
		"desc_ua": "Підкиньте дрон газом, скиньте тягу та виконайте чіткий 360° переворот по Pitch.",
		"desc_en": "Pop upward with throttle, drop to low throttle, and snap a crisp 360° pitch flip.",
		"goal_type": "trick",
		"trick_id": "snap_flip",
		"xp": 130,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.60], "r": [0.0, 0.0]},
			{"t": 0.4, "l": [0.0, -0.72], "r": [0.0, -0.95]},
			{"t": 1.0, "l": [0.0, -0.70], "r": [0.0, -0.95]},
			{"t": 1.35, "l": [0.0, 0.38], "r": [0.0, 0.0]},
		],
	},
	{
		"id": "split_s",
		"index": 5,
		"title_ua": "5. SPLIT-S РОЗВОРОТ",
		"title_en": "5. SPLIT-S REVERSAL",
		"desc_ua": "На висоті >10м переверніться на 180° по Roll, вирівняйтесь по Pitch вниз і вийдіть у протилежний курс.",
		"desc_en": "Above 10m AGL, half-roll inverted, pull back on pitch through the dive, and exit opposite heading.",
		"goal_type": "trick",
		"trick_id": "split_s",
		"xp": 160,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.30], "r": [0.0, 0.15]},
			{"t": 0.45, "l": [0.0, -0.65], "r": [0.85, 0.0]},
			{"t": 1.15, "l": [0.0, -0.55], "r": [0.0, -0.65]},
			{"t": 1.85, "l": [0.0, 0.50], "r": [0.0, -0.30]},
		],
	},
	{
		"id": "power_loop",
		"index": 6,
		"title_ua": "6. POWER LOOP",
		"title_en": "6. FULL POWER LOOP",
		"desc_ua": "Потужний набір висоти, плавний Pitch назад через верхню точку і підхоплення газом на виході.",
		"desc_en": "Punch throttle upward, smoothly pitch back over the apex, and catch the exit smoothly.",
		"goal_type": "trick",
		"trick_id": "power_loop",
		"xp": 190,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.78], "r": [0.0, -0.35]},
			{"t": 0.7, "l": [0.0, -0.50], "r": [0.0, -0.62]},
			{"t": 1.5, "l": [0.0, -0.60], "r": [0.0, -0.55]},
			{"t": 2.1, "l": [0.0, 0.55], "r": [0.0, 0.0]},
		],
	},
	{
		"id": "inverted_hang",
		"index": 7,
		"title_ua": "7. ІНВЕРТОВАНИЙ ЗАВИС (ZERO-G)",
		"title_en": "7. INVERTED ZERO-G HANG",
		"desc_ua": "Переверніться догори ногами й утримайте інвертований політ з нульовим газом 1.2 секунди, потім вирівняйтесь.",
		"desc_en": "Flip inverted and hold a clean zero-G inverted hang for 1.2s before rolling upright.",
		"goal_type": "inverted_hold",
		"duration": 1.2,
		"xp": 180,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.75], "r": [0.0, 0.0]},
			{"t": 0.4, "l": [0.0, -0.82], "r": [0.85, 0.0]},
			{"t": 1.4, "l": [0.0, -0.85], "r": [0.0, 0.0]},
			{"t": 1.85, "l": [0.0, 0.45], "r": [-0.85, 0.0]},
		],
	},
	{
		"id": "juicy_flick",
		"index": 8,
		"title_ua": "8. JUICY FLICK",
		"title_en": "8. HIGH-RATE JUICY FLICK",
		"desc_ua": "Різкий діагональний імпульс Roll+Pitch і миттєвий реверс у протилежну діагональ (<0.65с).",
		"desc_en": "Snap a rapid diagonal Roll+Pitch flick and immediately counter-flick the opposite diagonal.",
		"goal_type": "trick",
		"trick_id": "juicy_flick",
		"xp": 210,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.55], "r": [0.0, 0.0]},
			{"t": 0.3, "l": [0.0, -0.75], "r": [0.92, -0.85]},
			{"t": 0.6, "l": [0.0, -0.75], "r": [-0.92, 0.85]},
			{"t": 1.0, "l": [0.0, 0.40], "r": [0.0, 0.0]},
		],
	},
	{
		"id": "dive_recovery",
		"index": 9,
		"title_ua": "9. ВИХІД ІЗ ПІКІРУВАННЯ",
		"title_en": "9. PROXIMITY DIVE PULLOUT",
		"desc_ua": "Виконайте стрімке пікірування (>14 м/с вниз) та чисто вийдіть у горизонталь нижче 14 м AGL.",
		"desc_en": "Execute a steep dive (>14 m/s vertical drop) and pull out cleanly below 14m AGL.",
		"goal_type": "trick",
		"trick_id": "dive_pullout",
		"xp": 220,
		"keyframes": [
			{"t": 0.0, "l": [0.0, -0.80], "r": [0.0, 0.72]},
			{"t": 0.9, "l": [0.0, -0.75], "r": [0.0, 0.35]},
			{"t": 1.4, "l": [0.0, 0.85], "r": [0.0, -0.68]},
			{"t": 2.0, "l": [0.0, 0.30], "r": [0.0, 0.0]},
		],
	},
	{
		"id": "acro_combo",
		"index": 10,
		"title_ua": "10. ФРІСТАЙЛ-КОМБО 3×",
		"title_en": "10. 3-TRICK FREESTYLE COMBO",
		"desc_ua": "Об'єднайте 3 будь-які FPV-трюки в одне безперервне комбо (×3) без падіння.",
		"desc_en": "Link any 3 FPV tricks into a single unbroken ×3 combo chain without crashing.",
		"goal_type": "combo_chain",
		"target_chain": 3,
		"xp": 300,
		"keyframes": [
			{"t": 0.0, "l": [0.0, 0.65], "r": [0.90, 0.0]},
			{"t": 0.8, "l": [0.0, -0.70], "r": [0.0, -0.90]},
			{"t": 1.6, "l": [0.85, -0.60], "r": [0.0, 0.0]},
			{"t": 2.2, "l": [0.0, 0.45], "r": [0.0, 0.0]},
		],
	},
]


## Inner 2D Control rendering dual Mode-2 RC gimbals with animated Ghost Target Stick vs Player Stick.
class GhostStickTutorCanvas extends Control:
	var target_left: Vector2 = Vector2.ZERO   # (yaw, throttle) in [-1, 1]
	var target_right: Vector2 = Vector2.ZERO  # (roll, pitch) in [-1, 1]
	var player_left: Vector2 = Vector2.ZERO
	var player_right: Vector2 = Vector2.ZERO
	var trail_left: PackedVector2Array = PackedVector2Array()
	var trail_right: PackedVector2Array = PackedVector2Array()
	var match_pct: float = 0.0
	var is_en: bool = false

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 80.0 or h < 60.0:
			return
		var pad := 10.0
		var box_s := minf((w - pad * 3.0) * 0.5, h - 26.0)
		var y0 := 18.0
		var left_rect := Rect2(Vector2(pad, y0), Vector2(box_s, box_s))
		var right_rect := Rect2(Vector2(w - pad - box_s, y0), Vector2(box_s, box_s))
		var font := VoltThemeScript.font_mono()

		_draw_gimbal(left_rect, "THR / YAW" if is_en else "ГАЗ / ЯВ", target_left, player_left, trail_left, font)
		_draw_gimbal(right_rect, "PITCH / ROLL" if is_en else "ТАНГАЖ / КРЕН", target_right, player_right, trail_right, font)

		var pct_col := Color(0.32, 0.95, 0.58) if match_pct >= 0.72 else VoltThemeScript.YELLOW
		var pct_txt := ("MATCH %d%%" if is_en else "ТОЧНІСТЬ %d%%") % int(roundf(match_pct * 100.0))
		draw_string(font, Vector2(w * 0.5 - 42.0, 12.0), pct_txt, HORIZONTAL_ALIGNMENT_LEFT, 96.0, 11, pct_col)

	func _draw_gimbal(rect: Rect2, caption: String, tgt: Vector2, ply: Vector2, trail: PackedVector2Array, font: Font) -> void:
		draw_rect(rect, Color(0.03, 0.04, 0.06, 0.88), true)
		draw_rect(rect, Color(0.35, 0.42, 0.52, 0.65), false, 1.5)
		var c := rect.get_center()
		var r := rect.size.x * 0.44
		# Crosshair
		draw_line(Vector2(rect.position.x + 4.0, c.y), Vector2(rect.end.x - 4.0, c.y), Color(1, 1, 1, 0.14), 1.0)
		draw_line(Vector2(c.x, rect.position.y + 4.0), Vector2(c.x, rect.end.y - 4.0), Color(1, 1, 1, 0.14), 1.0)
		# Ghost choreography path
		if trail.size() >= 2:
			var pts := PackedVector2Array()
			for pt in trail:
				pts.append(c + Vector2(pt.x * r, -pt.y * r))
			draw_polyline(pts, Color(0.18, 0.88, 1.0, 0.42), 2.0, true)
		# Ghost target stick (cyan ring + vector)
		var t_pos := c + Vector2(clampf(tgt.x, -1.0, 1.0) * r, -clampf(tgt.y, -1.0, 1.0) * r)
		draw_line(c, t_pos, Color(0.18, 0.88, 1.0, 0.55), 2.0)
		draw_circle(t_pos, 8.5, Color(0.18, 0.88, 1.0, 0.30))
		draw_arc(t_pos, 8.5, 0.0, TAU, 20, Color(0.24, 0.95, 1.0, 0.95), 2.0)
		# Live player stick (volt yellow)
		var p_pos := c + Vector2(clampf(ply.x, -1.0, 1.0) * r, -clampf(ply.y, -1.0, 1.0) * r)
		draw_circle(p_pos, 5.5, VoltThemeScript.YELLOW)
		draw_string(font, Vector2(rect.position.x + 2.0, rect.end.y + 12.0), caption, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, 10, VoltThemeScript.STONE_DIM)


var active_lesson_index: int = 0
var active: bool = false
var progress_ratio: float = 0.0
var stick_match_ratio: float = 0.0

var _drone: Node3D = null
var _trick_engine: Node = null
var _lesson_elapsed: float = 0.0
var _hold_timer: float = 0.0
var _turn_accum_deg: float = 0.0
var _completed_ids: Dictionary = {}  # lesson_id -> int best_score

var _hud_layer: CanvasLayer = null
var _title_lbl: Label = null
var _desc_lbl: Label = null
var _progress_bar: ProgressBar = null
var _status_lbl: Label = null
var _tutor_canvas: GhostStickTutorCanvas = null


func _ready() -> void:
	load_progress()


func _exit_tree() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.queue_free()


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


static func get_lesson_count() -> int:
	return LESSONS.size()


static func get_lesson_info(idx: int) -> Dictionary:
	if idx < 0 or idx >= LESSONS.size():
		return {}
	return LESSONS[idx]


func get_completed_count() -> int:
	return _completed_ids.size()


func is_lesson_completed(lesson_id: String) -> bool:
	return _completed_ids.has(lesson_id)


func load_progress() -> void:
	_completed_ids.clear()
	var parsed := _try_read_json(SAVE_PATH)
	if parsed.is_empty() and FileAccess.file_exists(SAVE_PATH + ".bak"):
		parsed = _try_read_json(SAVE_PATH + ".bak")
	var comp: Variant = parsed.get("completed", {})
	if comp is Dictionary:
		for k in (comp as Dictionary).keys():
			_completed_ids[str(k)] = int((comp as Dictionary)[k])


func save_progress() -> Error:
	var dir_path := SAVE_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var payload := {"version": 1, "completed": _completed_ids}
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(SAVE_PATH, SAVE_PATH + ".bak")
	var err := DirAccess.rename_absolute(tmp, SAVE_PATH)
	if err != OK:
		var fw := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if fw == null:
			return FileAccess.get_open_error()
		fw.store_string(JSON.stringify(payload, "\t"))
		fw.close()
		DirAccess.remove_absolute(tmp)
	return OK


static func _try_read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var jp := JSON.new()
	if jp.parse(txt) == OK and jp.data is Dictionary:
		return jp.data as Dictionary
	return {}


func start_academy(drone: Node3D, trick_engine: Node, start_idx: int = 0, show_hud: bool = true) -> void:
	_drone = drone
	_trick_engine = trick_engine
	if _trick_engine != null and is_instance_valid(_trick_engine):
		var cb_t := Callable(self, "_on_trick_detected")
		if _trick_engine.has_signal("trick_detected") and not _trick_engine.is_connected("trick_detected", cb_t):
			_trick_engine.connect("trick_detected", cb_t)
	if show_hud:
		_ensure_hud()
	start_lesson(clampi(start_idx, 0, LESSONS.size() - 1))


func start_lesson(idx: int) -> void:
	active_lesson_index = clampi(idx, 0, LESSONS.size() - 1)
	active = true
	progress_ratio = 0.0
	stick_match_ratio = 0.0
	_lesson_elapsed = 0.0
	_hold_timer = 0.0
	_turn_accum_deg = 0.0
	# Switch flight controller to ACRO (RATE) mode for authentic Acro lessons
	if _drone != null and is_instance_valid(_drone):
		var fc: Variant = _drone.get("flight_controller")
		if fc != null and fc.has_method("set_flight_mode"):
			fc.call("set_flight_mode", 0)  # FlightController.FlightMode.RATE
	_refresh_lesson_ui()
	lesson_started.emit(active_lesson_index, LESSONS[active_lesson_index])


func stop_academy() -> void:
	active = false
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.visible = false
	closed.emit()


## Samples the animated Ghost Stick target (left = [yaw, throttle], right = [roll, pitch]) at time `t`.
static func sample_ghost_sticks(lesson: Dictionary, t: float) -> Dictionary:
	var kfs: Variant = lesson.get("keyframes", [])
	if not (kfs is Array) or (kfs as Array).is_empty():
		return {"left": Vector2.ZERO, "right": Vector2.ZERO}
	var arr := kfs as Array
	var last_kf := arr[-1] as Dictionary
	var loop_len := maxf(0.4, float(last_kf.get("t", 2.0)) + 0.35)
	var lt := fposmod(t, loop_len)
	var prev_kf := arr[0] as Dictionary
	var next_kf := arr[0] as Dictionary
	for i in range(arr.size()):
		var cur := arr[i] as Dictionary
		if float(cur.get("t", 0.0)) <= lt:
			prev_kf = cur
			next_kf = arr[mini(i + 1, arr.size() - 1)] as Dictionary
	var t0 := float(prev_kf.get("t", 0.0))
	var t1 := float(next_kf.get("t", t0 + 0.001))
	var u := clampf((lt - t0) / maxf(0.001, t1 - t0), 0.0, 1.0)
	var l0: Array = prev_kf.get("l", [0.0, 0.0]) as Array
	var l1: Array = next_kf.get("l", [0.0, 0.0]) as Array
	var r0: Array = prev_kf.get("r", [0.0, 0.0]) as Array
	var r1: Array = next_kf.get("r", [0.0, 0.0]) as Array
	return {
		"left": Vector2(lerpf(float(l0[0]), float(l1[0]), u), lerpf(float(l0[1]), float(l1[1]), u)),
		"right": Vector2(lerpf(float(r0[0]), float(r1[0]), u), lerpf(float(r0[1]), float(r1[1]), u)),
	}


func _physics_process(delta: float) -> void:
	if not active:
		return
	var left_stick := Vector2.ZERO
	var right_stick := Vector2.ZERO
	var basis := Basis.IDENTITY
	var ang_vel_local := Vector3.ZERO
	var armed := false
	var agl := 0.0
	if _drone != null and is_instance_valid(_drone):
		basis = _drone.global_transform.basis
		agl = maxf(0.0, _drone.global_position.y)
		if _drone is RigidBody3D:
			ang_vel_local = basis.inverse() * (_drone as RigidBody3D).angular_velocity
		var fc: Variant = _drone.get("flight_controller")
		if fc != null:
			armed = (fc.get("state_armed") == true)
			var inp: Variant = fc.get("input")
			if inp is Array and (inp as Array).size() >= 4:
				# FlightController input order: [throttle, yaw, pitch, roll]
				left_stick = Vector2(float((inp as Array)[1]), float((inp as Array)[0]))
				right_stick = Vector2(float((inp as Array)[3]), float((inp as Array)[2]))
	evaluate_tick(delta, left_stick, right_stick, basis, ang_vel_local, agl, armed)


## Public deterministic evaluator usable in live flight and headless QA tests.
func evaluate_tick(delta: float, player_left: Vector2, player_right: Vector2,
		basis: Basis, ang_vel_local: Vector3, agl: float, armed: bool) -> void:
	if not active or delta <= 0.0:
		return
	var lesson := LESSONS[active_lesson_index]
	_lesson_elapsed += delta
	var ghost := sample_ghost_sticks(lesson, _lesson_elapsed)
	var tgt_l: Vector2 = ghost["left"] as Vector2
	var tgt_r: Vector2 = ghost["right"] as Vector2
	var dist_l := player_left.distance_to(tgt_l)
	var dist_r := player_right.distance_to(tgt_r)
	stick_match_ratio = clampf(1.0 - (dist_l + dist_r) * 0.38, 0.0, 1.0)

	if _tutor_canvas != null and is_instance_valid(_tutor_canvas):
		_tutor_canvas.target_left = tgt_l
		_tutor_canvas.target_right = tgt_r
		_tutor_canvas.player_left = player_left
		_tutor_canvas.player_right = player_right
		_tutor_canvas.match_pct = stick_match_ratio
		_tutor_canvas.is_en = _is_en()
		_tutor_canvas.queue_redraw()

	if not armed or agl < 0.8:
		return

	var goal_type := str(lesson.get("goal_type", ""))
	match goal_type:
		"hover_hold":
			var dur := float(lesson.get("duration", 4.0))
			if basis.y.y > 0.88 and absf(player_left.y) <= 0.45:
				_hold_timer += delta
			else:
				_hold_timer = maxf(0.0, _hold_timer - delta * 0.5)
			progress_ratio = clampf(_hold_timer / dur, 0.0, 1.0)
			if progress_ratio >= 1.0:
				_complete_current_lesson()
		"coordinated_turn":
			var target_deg := float(lesson.get("target_deg", 180.0))
			var yaw_deg_s := rad_to_deg(ang_vel_local.y)
			var roll_deg_s := rad_to_deg(ang_vel_local.z)
			if absf(yaw_deg_s) > 20.0 and (absf(roll_deg_s) > 8.0 or basis.y.y < 0.96):
				_turn_accum_deg += absf(yaw_deg_s) * delta
			progress_ratio = clampf(_turn_accum_deg / target_deg, 0.0, 1.0)
			if progress_ratio >= 1.0:
				_complete_current_lesson()
		"inverted_hold":
			var dur_inv := float(lesson.get("duration", 1.2))
			if basis.y.y < -0.50:
				_hold_timer += delta
			progress_ratio = clampf(_hold_timer / dur_inv, 0.0, 1.0)
			if progress_ratio >= 1.0:
				_complete_current_lesson()

	if _progress_bar != null and is_instance_valid(_progress_bar):
		_progress_bar.value = progress_ratio * 100.0
	lesson_progress.emit(active_lesson_index, progress_ratio, stick_match_ratio)


func _on_trick_detected(trick_id: String, _title: String, _base_pts: int, multiplier: int, _total_pts: int) -> void:
	if not active:
		return
	var lesson := LESSONS[active_lesson_index]
	var goal_type := str(lesson.get("goal_type", ""))
	if goal_type == "trick" and str(lesson.get("trick_id", "")) == trick_id:
		progress_ratio = 1.0
		_complete_current_lesson()
	elif goal_type == "combo_chain":
		var tgt := int(lesson.get("target_chain", 3))
		progress_ratio = clampf(float(multiplier) / float(maxi(1, tgt)), 0.0, 1.0)
		if _progress_bar != null and is_instance_valid(_progress_bar):
			_progress_bar.value = progress_ratio * 100.0
		if multiplier >= tgt:
			_complete_current_lesson()


func _complete_current_lesson() -> void:
	var lesson := LESSONS[active_lesson_index]
	var lid := str(lesson.get("id", ""))
	var score := int(roundf(float(lesson.get("xp", 100)) * (0.75 + 0.25 * stick_match_ratio)))
	_completed_ids[lid] = maxi(int(_completed_ids.get(lid, 0)), score)
	save_progress()
	if _progress_bar != null and is_instance_valid(_progress_bar):
		_progress_bar.value = 100.0
	if _status_lbl != null and is_instance_valid(_status_lbl):
		_status_lbl.text = ("✓ LESSON PASSED (+%d XP)" if _is_en() else "✓ УРОК ПРОЙДЕНО (+%d XP)") % score
	if Global != null and Global.has_method("record_sortie_career"):
		Global.call("record_sortie_career", score)
	lesson_completed.emit(active_lesson_index, lid, score)
	if _completed_ids.size() >= LESSONS.size():
		academy_completed.emit()


func next_lesson() -> void:
	start_lesson((active_lesson_index + 1) % LESSONS.size())


func prev_lesson() -> void:
	start_lesson((active_lesson_index - 1 + LESSONS.size()) % LESSONS.size())


func _ensure_hud() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		_hud_layer.visible = true
		return
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 19
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 12.0
	panel.offset_right = 330.0
	panel.offset_top = 54.0
	panel.offset_bottom = 340.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.88)
	sb.border_color = Color(0.24, 0.90, 1.0, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)
	var badge := Label.new()
	badge.text = "PRO ACRO ACADEMY" if _is_en() else "АКАДЕМІЯ PRO ACRO"
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge.add_theme_font_override("font", VoltThemeScript.font_mono())
	badge.add_theme_font_size_override("font_size", 11)
	badge.add_theme_color_override("font_color", Color(0.24, 0.95, 1.0))
	hdr.add_child(badge)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(28, 24)
	VoltThemeScript.apply_button_variant(close_btn, "ghost", 6, 6, 2)
	close_btn.pressed.connect(stop_academy)
	hdr.add_child(close_btn)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_override("font", VoltThemeScript.font_ui_bold())
	_title_lbl.add_theme_font_size_override("font_size", 15)
	_title_lbl.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	v.add_child(_title_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.add_theme_font_override("font", VoltThemeScript.font_ui())
	_desc_lbl.add_theme_font_size_override("font_size", 12)
	_desc_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
	v.add_child(_desc_lbl)

	_tutor_canvas = GhostStickTutorCanvas.new()
	_tutor_canvas.custom_minimum_size = Vector2(290, 128)
	v.add_child(_tutor_canvas)

	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.custom_minimum_size = Vector2(0, 16)
	v.add_child(_progress_bar)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.35, 0.95, 0.62))
	v.add_child(_status_lbl)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	v.add_child(nav)
	var prev_btn := Button.new()
	prev_btn.text = "◀ PREV" if _is_en() else "◀ ПОПЕР."
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_btn.focus_mode = Control.FOCUS_NONE
	VoltThemeScript.apply_button_variant(prev_btn, "ghost", 6, 8, 4)
	prev_btn.pressed.connect(prev_lesson)
	nav.add_child(prev_btn)

	var next_btn := Button.new()
	next_btn.text = "NEXT ▶" if _is_en() else "ДАЛІ ▶"
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_btn.focus_mode = Control.FOCUS_NONE
	VoltThemeScript.apply_button_variant(next_btn, "primary", 6, 8, 4)
	next_btn.pressed.connect(next_lesson)
	nav.add_child(next_btn)


func _refresh_lesson_ui() -> void:
	if _title_lbl == null or not is_instance_valid(_title_lbl):
		return
	var lesson := LESSONS[active_lesson_index]
	var is_en := _is_en()
	var done := is_lesson_completed(str(lesson.get("id", "")))
	_title_lbl.text = str(lesson.get("title_en" if is_en else "title_ua", "")) + (" ✓" if done else "")
	_desc_lbl.text = str(lesson.get("desc_en" if is_en else "desc_ua", ""))
	if _progress_bar != null:
		_progress_bar.value = 0.0
	if _status_lbl != null:
		_status_lbl.text = ("%d / %d COMPLETED · CYAN = TARGET STICK" if is_en
				else "%d / %d ПРОЙДЕНО · БЛАКИТНИЙ = ЦІЛЬОВИЙ СТІК") % [get_completed_count(), LESSONS.size()]
	if _tutor_canvas != null:
		var trail_l := PackedVector2Array()
		var trail_r := PackedVector2Array()
		var kfs: Array = lesson.get("keyframes", []) as Array
		var max_t := float((kfs[-1] as Dictionary).get("t", 2.0)) if not kfs.is_empty() else 2.0
		for step_i in range(25):
			var st := (float(step_i) / 24.0) * max_t
			var sp := sample_ghost_sticks(lesson, st)
			trail_l.append(sp["left"] as Vector2)
			trail_r.append(sp["right"] as Vector2)
		_tutor_canvas.trail_left = trail_l
		_tutor_canvas.trail_right = trail_r
		_tutor_canvas.queue_redraw()
