extends CanvasLayer

## Optional Windows PC live FPS & frame-time diagnostic overlay (toggled in
## Graphics settings or via F3). Zero overhead when hidden; never loaded on iOS.

const Volt := preload("res://GUI/mobile/VoltTheme.gd")
const RING_SIZE := 90

var _panel: PanelContainer = null
var _title_lbl: Label = null
var _metrics_lbl: Label = null
var _detail_lbl: Label = null
var _graph_ctrl: Control = null

var _ring := PackedFloat32Array()
var _ring_idx := 0
var _ring_filled := 0
var _accum_s := 0.0
var _last_vp_rid := RID()


class _FrameTimeGraph extends Control:
	var samples := PackedFloat32Array()
	var head := 0
	var count := 0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 4.0 or h <= 4.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.035, 0.045, 0.85), true)
		# 16.67 ms (60 FPS) and 33.33 ms (30 FPS) guide lines
		var max_ms := 40.0
		var y60 := h * (1.0 - 16.67 / max_ms)
		var y30 := h * (1.0 - 33.33 / max_ms)
		draw_line(Vector2(0.0, y60), Vector2(w, y60), Color(0.32, 0.86, 0.48, 0.42), 1.0)
		draw_line(Vector2(0.0, y30), Vector2(w, y30), Color(0.95, 0.36, 0.30, 0.42), 1.0)
		if count <= 1 or samples.is_empty():
			return
		var n := samples.size()
		var bar_w := w / float(n)
		var start := (head - count + n) % n
		for i in range(count):
			var ms := clampf(samples[(start + i) % n], 0.5, max_ms)
			var bh := clampf((ms / max_ms) * h, 1.0, h)
			var col := Color(0.32, 0.90, 0.50, 0.92) if ms <= 17.5 \
					else (Color(0.98, 0.78, 0.22, 0.92) if ms <= 25.0 else Color(0.98, 0.32, 0.26, 0.95))
			var x := float(i) * bar_w
			draw_rect(Rect2(x, h - bh, maxf(bar_w - 0.8, 1.0), bh), col, true)


func _ready() -> void:
	layer = 125
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ring.resize(RING_SIZE)
	_ring.fill(16.67)
	_build_ui()
	sync_from_settings()


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 0.0
	# Positioned in the open top-center-left gap (clear of SKY HORIZON logo and flight OSD)
	_panel.offset_left = 420.0
	_panel.offset_top = 12.0
	_panel.custom_minimum_size = Vector2(276.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.045, 0.82)
	sb.border_color = Volt.YELLOW_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	_panel.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_font_override("font", Volt.font_mono())
	_title_lbl.add_theme_font_size_override("font_size", 13)
	_title_lbl.add_theme_color_override("font_color", Volt.YELLOW)
	_title_lbl.text = "FPS -- | --.- ms"
	vbox.add_child(_title_lbl)

	_metrics_lbl = Label.new()
	_metrics_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metrics_lbl.add_theme_font_override("font", Volt.font_mono())
	_metrics_lbl.add_theme_font_size_override("font_size", 11)
	_metrics_lbl.add_theme_color_override("font_color", Volt.TEXT)
	_metrics_lbl.text = "1% -- | p95 --.- | GPU --.- | CPU --.-"
	vbox.add_child(_metrics_lbl)

	_detail_lbl = Label.new()
	_detail_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_lbl.add_theme_font_override("font", Volt.font_mono())
	_detail_lbl.add_theme_font_size_override("font_size", 10)
	_detail_lbl.add_theme_color_override("font_color", Volt.STONE)
	_detail_lbl.text = "3D 100% | DC -- | TRI --k | VRAM -- MB"
	vbox.add_child(_detail_lbl)

	var g := _FrameTimeGraph.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = Vector2(240.0, 34.0)
	vbox.add_child(g)
	_graph_ctrl = g


func sync_from_settings() -> void:
	var on := false
	if Graphics != null and Graphics.graphics_settings is Dictionary:
		on = bool(Graphics.graphics_settings.get("perf_overlay", false))
	set_overlay_visible(on)


func set_overlay_visible(on: bool) -> void:
	visible = on
	set_process(on)
	if on:
		_accum_s = 0.20
	if on and DisplayServer.get_name() != "headless":
		var vp := get_viewport()
		if vp != null:
			_last_vp_rid = vp.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(_last_vp_rid, true)


func toggle() -> bool:
	var next := not visible
	if Graphics != null and Graphics.graphics_settings is Dictionary:
		Graphics.graphics_settings["perf_overlay"] = next
		Graphics.save_graphics_settings()
	set_overlay_visible(next)
	return next


func _process(delta: float) -> void:
	if not visible:
		return
	var dt_ms := clampf(delta * 1000.0, 0.5, 250.0)
	_ring[_ring_idx] = dt_ms
	_ring_idx = (_ring_idx + 1) % RING_SIZE
	if _ring_filled < RING_SIZE:
		_ring_filled += 1

	_accum_s += delta
	if _accum_s < 0.20:
		return
	_accum_s = 0.0

	var sorted: Array[float] = []
	sorted.resize(_ring_filled)
	var sum_ms := 0.0
	for i in range(_ring_filled):
		var v := _ring[i]
		sorted[i] = v
		sum_ms += v
	sorted.sort()
	var avg_ms := sum_ms / maxf(float(_ring_filled), 1.0)
	var avg_fps := 1000.0 / maxf(avg_ms, 0.001)
	var p95 := sorted[clampi(int(float(_ring_filled) * 0.95), 0, _ring_filled - 1)]
	var p99 := sorted[clampi(int(float(_ring_filled) * 0.99), 0, _ring_filled - 1)]
	var low1 := 1000.0 / maxf(p99, 0.001)

	var vp := get_viewport()
	var gpu_ms := 0.0
	var cpu_ms := 0.0
	var s3d := 1.0
	if vp != null:
		var rid := vp.get_viewport_rid()
		if rid != _last_vp_rid and DisplayServer.get_name() != "headless":
			_last_vp_rid = rid
			RenderingServer.viewport_set_measure_render_time(rid, true)
		gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu_ms = RenderingServer.viewport_get_measured_render_time_cpu(rid)
		s3d = vp.scaling_3d_scale

	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims_k := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0

	_title_lbl.text = "%.0f FPS  |  %.1f ms" % [avg_fps, avg_ms]
	_title_lbl.add_theme_color_override("font_color",
			Color(0.35, 0.95, 0.55) if avg_fps >= 57.0 else (Volt.YELLOW if avg_fps >= 45.0 else Volt.DANGER))
	_metrics_lbl.text = "1%% %.0f | p95 %.1f | GPU %.1f | CPU %.1f" % [low1, p95, gpu_ms, cpu_ms]
	_detail_lbl.text = "3D %d%% | DC %d | TRI %.0fk | VRAM %.0f MB" % [
		int(roundf(s3d * 100.0)), dc, prims_k, vram_mb
	]
	if _graph_ctrl is _FrameTimeGraph:
		var g := _graph_ctrl as _FrameTimeGraph
		g.samples = _ring
		g.head = _ring_idx
		g.count = _ring_filled
		g.queue_redraw()
