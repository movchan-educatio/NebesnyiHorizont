class_name BlackboxHud
extends Control

## Zero-texture procedural FPV Blackbox oscilloscope & dual stick visualizer.
## Renders synchronized Roll / Pitch / Yaw Gyro vs Setpoint traces, Throttle,
## Battery Voltage, Airspeed, Link Quality, and VRS intensity via _draw().

const WINDOW_SAMPLES := 150 # 2.5 seconds at 60 Hz
const COL_BG := Color(0.04, 0.05, 0.07, 0.84)
const COL_BORDER := Color(0.22, 0.30, 0.38, 0.85)
const COL_GRID := Color(1.0, 1.0, 1.0, 0.08)
const COL_ROLL := Color(0.21, 0.85, 1.0, 0.95)
const COL_PITCH := Color(1.0, 0.52, 0.21, 0.95)
const COL_YAW := Color(0.35, 0.90, 0.56, 0.95)
const COL_THR := Color(0.98, 0.86, 0.24, 0.90)
const COL_TEXT := Color(0.92, 0.95, 0.98, 0.95)
const COL_DIM := Color(0.60, 0.67, 0.75, 0.90)

var _clip: Dictionary = {}
var _frame_idx: int = 0
var _font: Font = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func set_clip_and_frame(clip: Dictionary, frame_idx: int) -> void:
	_clip = clip
	_frame_idx = frame_idx
	queue_redraw()


func _draw() -> void:
	if _clip.is_empty():
		return
	var count := int(_clip.get("frame_count", 0))
	if count <= 0:
		return
	var idx := clampi(_frame_idx, 0, count - 1)
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, COL_BG, true)
	draw_rect(rect, COL_BORDER, false, 1.5)

	var sticks_arr: PackedVector4Array = _clip.get("sticks", PackedVector4Array())
	var gyro_arr: PackedVector3Array = _clip.get("gyro_deg", PackedVector3Array())
	var sp_arr: PackedVector3Array = _clip.get("setpoint_deg", PackedVector3Array())
	var meta_arr: PackedVector4Array = _clip.get("meta_a", PackedVector4Array())
	var vel_arr: PackedVector3Array = _clip.get("vel", PackedVector3Array())
	var pos_arr: PackedVector3Array = _clip.get("pos", PackedVector3Array())

	var stick_box_w := minf(116.0, size.y * 0.72)
	var sticks_total_w := stick_box_w * 2.0 + 26.0
	var graph_x := 12.0
	var graph_w := maxf(140.0, size.x - sticks_total_w - 28.0)
	var graph_y := 26.0
	var graph_h := maxf(64.0, size.y - 38.0)

	# Telemetry header strip
	var m := meta_arr[idx] if idx < meta_arr.size() else Vector4(25.2, 0.0, 1.0, 0.0)
	var spd_kmh := (vel_arr[idx].length() * 3.6) if idx < vel_arr.size() else 0.0
	var alt_m := pos_arr[idx].y if idx < pos_arr.size() else 0.0
	var st := sticks_arr[idx] if idx < sticks_arr.size() else Vector4.ZERO
	var hdr := "BLACKBOX  |  SPD %.0f km/h  ALT %.1fm  BAT %.1fV (%.0fA)  THR %.0f%%  LQ %.0f%%  VRS %.0f%%" % [
		spd_kmh, alt_m, m.x, m.y, clampf(st.x, 0.0, 1.0) * 100.0, clampf(m.z, 0.0, 1.0) * 100.0, clampf(m.w, 0.0, 1.0) * 100.0
	]
	draw_string(_font, Vector2(graph_x, 18.0), hdr, HORIZONTAL_ALIGNMENT_LEFT, graph_w + sticks_total_w, 12, COL_TEXT)

	# Oscilloscope grid
	var g_rect := Rect2(graph_x, graph_y, graph_w, graph_h)
	draw_rect(g_rect, Color(0.02, 0.03, 0.04, 0.75), true)
	draw_rect(g_rect, COL_GRID, false, 1.0)
	var mid_y := graph_y + graph_h * 0.5
	draw_line(Vector2(graph_x, mid_y), Vector2(graph_x + graph_w, mid_y), Color(1.0, 1.0, 1.0, 0.16), 1.0)
	for frac: float in [0.25, 0.75]:
		var gy: float = graph_y + graph_h * frac
		draw_line(Vector2(graph_x, gy), Vector2(graph_x + graph_w, gy), COL_GRID, 1.0)

	# Draw traces: Roll (z), Pitch (x), Yaw (y) normalized to +/- 500 deg/s + Throttle
	var start_i := maxi(0, idx - WINDOW_SAMPLES + 1)
	var span := maxi(idx - start_i, 1)
	var scale_deg := 500.0
	_draw_axis_trace(gyro_arr, sp_arr, start_i, idx, span, g_rect, 2, scale_deg, COL_ROLL)
	_draw_axis_trace(gyro_arr, sp_arr, start_i, idx, span, g_rect, 0, scale_deg, COL_PITCH)
	_draw_axis_trace(gyro_arr, sp_arr, start_i, idx, span, g_rect, 1, scale_deg, COL_YAW)
	_draw_throttle_trace(sticks_arr, start_i, idx, span, g_rect)

	# Legend inside top-right of graph
	var lx := graph_x + 6.0
	var ly := graph_y + 13.0
	draw_string(_font, Vector2(lx, ly), "ROL", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_ROLL)
	draw_string(_font, Vector2(lx + 34.0, ly), "PIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_PITCH)
	draw_string(_font, Vector2(lx + 66.0, ly), "YAW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_YAW)
	draw_string(_font, Vector2(lx + 102.0, ly), "THR", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COL_THR)

	# Dual visual sticks on the right
	var sx := graph_x + graph_w + 14.0
	var sy := graph_y + (graph_h - stick_box_w) * 0.5
	_draw_stick_box(Rect2(sx, sy, stick_box_w, stick_box_w), st.y, (st.x * 2.0 - 1.0), "THR / YAW")
	_draw_stick_box(Rect2(sx + stick_box_w + 10.0, sy, stick_box_w, stick_box_w), st.w, st.z, "PIT / ROL")


func _draw_axis_trace(gyro_arr: PackedVector3Array, sp_arr: PackedVector3Array,
		start_i: int, end_i: int, span: int, r: Rect2, comp: int, scale_deg: float, col: Color) -> void:
	if end_i <= start_i or end_i >= gyro_arr.size():
		return
	var sp_col := Color(col.r, col.g, col.b, 0.35)
	var mid_y := r.position.y + r.size.y * 0.5
	var half_h := r.size.y * 0.46
	var prev_g := Vector2.ZERO
	var prev_s := Vector2.ZERO
	var has_prev := false
	for i in range(start_i, end_i + 1, 2):
		var t := float(i - start_i) / float(span)
		var x := r.position.x + t * r.size.x
		var gv := gyro_arr[i]
		var g_val := gv.x if comp == 0 else (gv.y if comp == 1 else gv.z)
		var pt_g := Vector2(x, mid_y - clampf(g_val / scale_deg, -1.0, 1.0) * half_h)
		var pt_s := pt_g
		if i < sp_arr.size():
			var sv := sp_arr[i]
			var s_val := sv.x if comp == 0 else (sv.y if comp == 1 else sv.z)
			pt_s = Vector2(x, mid_y - clampf(s_val / scale_deg, -1.0, 1.0) * half_h)
		if has_prev:
			draw_line(prev_s, pt_s, sp_col, 1.0)
			draw_line(prev_g, pt_g, col, 1.6)
		prev_g = pt_g
		prev_s = pt_s
		has_prev = true


func _draw_throttle_trace(sticks_arr: PackedVector4Array, start_i: int, end_i: int, span: int, r: Rect2) -> void:
	if end_i <= start_i or end_i >= sticks_arr.size():
		return
	var prev := Vector2.ZERO
	var has_prev := false
	for i in range(start_i, end_i + 1, 2):
		var t := float(i - start_i) / float(span)
		var x := r.position.x + t * r.size.x
		var thr := clampf(sticks_arr[i].x, 0.0, 1.0)
		var pt := Vector2(x, r.position.y + r.size.y * (1.0 - thr * 0.92 - 0.04))
		if has_prev:
			draw_line(prev, pt, COL_THR, 1.2)
		prev = pt
		has_prev = true


func _draw_stick_box(r: Rect2, x_norm: float, y_norm: float, caption: String) -> void:
	draw_rect(r, Color(0.03, 0.04, 0.06, 0.88), true)
	draw_rect(r, COL_BORDER, false, 1.2)
	var c := r.get_center()
	draw_line(Vector2(r.position.x, c.y), Vector2(r.end.x, c.y), COL_GRID, 1.0)
	draw_line(Vector2(c.x, r.position.y), Vector2(c.x, r.end.y), COL_GRID, 1.0)
	var px := c.x + clampf(x_norm, -1.0, 1.0) * (r.size.x * 0.42)
	var py := c.y - clampf(y_norm, -1.0, 1.0) * (r.size.y * 0.42)
	draw_line(c, Vector2(px, py), Color(0.21, 0.85, 1.0, 0.5), 1.5)
	draw_circle(Vector2(px, py), 5.0, COL_ROLL)
	draw_string(_font, Vector2(r.position.x + 4.0, r.end.y - 4.0), caption, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8.0, 10, COL_DIM)
