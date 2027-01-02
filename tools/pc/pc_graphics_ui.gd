extends RefCounted

## Full commercial-grade Windows PC Display & Graphics Settings UI builder.
## Mounted exclusively by tools/pc/desktop.gd inside the Settings -> Graphics tab.
## Never loaded by iOS / Mobile builds.
##
## Features:
##   - 5 PC profiles: Performance / Balanced / High / Ultra / Custom
##   - Hardware Auto-Detect + Quick Benchmark (never overwrites manual settings unprompted)
##   - DISPLAY section: Monitor (multi-screen only), Window Mode, Resolution,
##     VSync, FPS Limit (30/45/60/90/120/144/Unlimited), UI Scale, 3D Scale, Dynamic Resolution
##   - GRAPHICS section: only supported, live-working parameters with FPS-impact badges
##   - Apply / Cancel / Restore Defaults + 15-second Display Mode auto-revert confirmation dialog

const Volt := preload("res://GUI/mobile/VoltTheme.gd")

const PROFILE_ORDER := ["performance", "balanced", "high", "ultra", "custom"]
const FPS_OPTIONS := [30, 45, 60, 90, 120, 144, 0]
const STD_RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(1920, 1200),
	Vector2i(2560, 1440),
	Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]
const UI_SCALES := [0.85, 0.95, 1.0, 1.10, 1.20]
const SHADOW_DISTANCES := [75, 115, 165, 220, 300]
const VIEW_DISTANCES := [0.75, 0.85, 1.0, 1.15, 1.25]
const LOD_DETAILS := [1.65, 1.15, 0.75, 0.55]
const VEG_DENSITIES := [0.60, 0.75, 0.90, 1.0, 1.15]


class _Controller extends Node:
	var host: Control = null
	var page: Control = null
	var en: bool = false
	var draft: Dictionary = {}
	var committed_display: Dictionary = {}
	var widgets: Dictionary = {}
	var profile_btns: Dictionary = {}
	var status_lbl: Label = null
	var dirty_lbl: Label = null
	var apply_btn: Button = null
	var cancel_btn: Button = null
	var bench_btn: Button = null
	var _syncing := false
	var _confirm_layer: CanvasLayer = null
	var _confirm_timer: float = 0.0
	var _confirm_lbl: Label = null
	var _res_options: Array[String] = []
	var _is_forward_plus := true

	func _tx(ua: String, eng: String) -> String:
		return eng if en else ua

	func _process(delta: float) -> void:
		if _confirm_layer != null and is_instance_valid(_confirm_layer):
			_confirm_timer -= delta
			if _confirm_lbl != null:
				var secs := maxi(ceili(_confirm_timer), 0)
				_confirm_lbl.text = _tx(
					"Зберегти нові параметри екрана?\nАвтоматичне повернення через %d с…" % secs,
					"Keep the new display settings?\nReverting automatically in %ds…" % secs
				)
			if _confirm_timer <= 0.0:
				_revert_display_settings()

	func _snapshot_from_graphics() -> Dictionary:
		var src: Dictionary = Graphics.graphics_settings if Graphics != null else {}
		var d := src.duplicate(true)
		if not d.has("pc_profile"):
			d["pc_profile"] = Graphics.recommended_pc_profile() if Graphics != null else "balanced"
		var wres := str(d.get("window_resolution", "")).strip_edges()
		if wres.is_empty():
			d["window_resolution"] = "auto"
		if int(d.get("display_screen", -1)) < 0:
			d["display_screen"] = DisplayServer.window_get_current_screen()
		return d

	func _capture_display_state() -> Dictionary:
		var s: Dictionary = Graphics.graphics_settings if Graphics != null else {}
		var wres := str(s.get("window_resolution", "")).strip_edges()
		if wres.is_empty():
			wres = "auto"
		var scr := int(s.get("display_screen", -1))
		if scr < 0:
			scr = DisplayServer.window_get_current_screen()
		return {
			"display_screen": scr,
			"window_mode": int(s.get("window_mode", Graphics.WindowMode.FULLSCREEN)),
			"window_resolution": wres,
		}

	func build_into(p: Control, menu_host: Control) -> void:
		page = p
		host = menu_host
		en = MenuUI.is_english()
		_is_forward_plus = RenderingServer.get_current_rendering_method() != "mobile"
		draft = _snapshot_from_graphics()
		committed_display = _capture_display_state()
		_res_options = _collect_resolutions()

		for ch in page.get_children():
			if ch != self:
				ch.queue_free()

		var outer := VBoxContainer.new()
		outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer.add_theme_constant_override("separation", 12)
		page.add_child(outer)

		# --- Header: GPU info + Auto-Detect + Quick Benchmark ---
		var hdr_panel := PanelContainer.new()
		hdr_panel.add_theme_stylebox_override("panel", Volt.panel_box(
				Color(0.055, 0.060, 0.072, 0.94), Volt.BORDER_STRONG, 1, 10, 14, 10, 10))
		outer.add_child(hdr_panel)

		var hdr_v := VBoxContainer.new()
		hdr_v.add_theme_constant_override("separation", 8)
		hdr_panel.add_child(hdr_v)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 10)
		hdr_v.add_child(top_row)

		var gpu_name := RenderingServer.get_video_adapter_name()
		if gpu_name.is_empty():
			gpu_name = "GPU"
		var rec := Graphics.recommended_pc_profile() if Graphics != null else "balanced"
		var rec_label := _profile_title(rec)
		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		top_row.add_child(info_v)

		var title_l := _make_label(_tx("ГРАФІКА ТА ЕКРАН · WINDOWS PC", "DISPLAY & GRAPHICS · WINDOWS PC"),
				19, Volt.YELLOW, Volt.font_display())
		info_v.add_child(title_l)
		status_lbl = _make_label(
			_tx("GPU: %s  ·  Рекомендовано: %s" % [gpu_name, rec_label],
				"GPU: %s  ·  Recommended: %s" % [gpu_name, rec_label]),
			15, Volt.STONE, Volt.font_mono())
		status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info_v.add_child(status_lbl)

		var auto_btn := _make_btn(_tx("Авто-підбір", "Auto-Detect"), "secondary", 42)
		auto_btn.tooltip_text = _tx(
			"Підібрати рекомендований профіль для вашої відеокарти (не змінює збереження до натискання «Застосувати»)",
			"Select the recommended profile for your GPU (previewed until you click Apply)")
		auto_btn.pressed.connect(_on_auto_detect)
		top_row.add_child(auto_btn)

		bench_btn = _make_btn(_tx("Швидкий тест", "Quick Bench"), "secondary", 42)
		bench_btn.tooltip_text = _tx(
			"Короткий замір швидкодії GPU (~0,4 с) для точної рекомендації профілю",
			"Short (~0.4s) GPU throughput check to recommend the best 60 FPS profile")
		bench_btn.pressed.connect(_on_quick_benchmark)
		top_row.add_child(bench_btn)

		# Profile bar
		var prof_row := HBoxContainer.new()
		prof_row.add_theme_constant_override("separation", 8)
		hdr_v.add_child(prof_row)
		var plbl := _make_label(_tx("Профіль:", "Profile:"), 16, Volt.TEXT, Volt.font_ui_bold())
		plbl.custom_minimum_size.x = 104
		prof_row.add_child(plbl)
		for pid in PROFILE_ORDER:
			var pb := _make_btn(_profile_title(pid), "secondary", 42)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.pressed.connect(_on_profile_selected.bind(pid))
			prof_row.add_child(pb)
			profile_btns[pid] = pb

		# --- Scrollable settings body ---
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		outer.add_child(scroll)

		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 10)
		scroll.add_child(body)

		# === SECTION 1: DISPLAY ===
		body.add_child(_section_header(_tx("ЕКРАН ТА ПРОДУКТИВНІСТЬ", "DISPLAY & PACING")))
		var disp_grid := _make_grid()
		body.add_child(disp_grid)

		if DisplayServer.get_screen_count() > 1:
			var sc_labels: Array[String] = []
			var sc_vals: Array = []
			for si in range(DisplayServer.get_screen_count()):
				var ssz := DisplayServer.screen_get_size(si)
				var hz := int(roundf(maxf(DisplayServer.screen_get_refresh_rate(si), 60.0)))
				sc_labels.append(_tx("Монітор %d (%dx%d · %d Гц)" % [si + 1, ssz.x, ssz.y, hz],
						"Monitor %d (%dx%d · %d Hz)" % [si + 1, ssz.x, ssz.y, hz]))
				sc_vals.append(si)
			_add_option(disp_grid, "display_screen", _tx("Монітор", "Monitor"), sc_labels, sc_vals,
					"LOW", _tx("Вибір дисплея для відображення гри", "Select which display runs the game"), false)

		_add_option(disp_grid, "window_mode", _tx("Режим екрана", "Display Mode"),
				[_tx("Повноекранний", "Fullscreen"), _tx("Без рамки", "Borderless"), _tx("У вікні", "Windowed")],
				[Graphics.WindowMode.FULLSCREEN, Graphics.WindowMode.BORDERLESS_WINDOW, Graphics.WindowMode.WINDOW],
				"LOW", _tx("Повноекранний забезпечує мінімальну затримку; Без рамки — швидкий Alt+Tab",
						"Fullscreen gives lowest latency; Borderless allows instant Alt+Tab"), false)

		var res_labels: Array[String] = []
		for r in _res_options:
			if r == "auto":
				var nat := DisplayServer.screen_get_size()
				res_labels.append(_tx("Нативна (%dx%d)" % [nat.x, nat.y], "Native (%dx%d)" % [nat.x, nat.y]))
			else:
				res_labels.append(r.replace("x", "×"))
		_add_option(disp_grid, "window_resolution", _tx("Роздільна здатність", "Resolution"),
				res_labels, _res_options, "HIGH",
				_tx("Кількість пікселів вікна. Зниження дає найбільший приріст FPS на вбудованій графіці",
					"Output resolution. Lowering significantly boosts FPS on integrated GPUs"), false)

		_add_toggle(disp_grid, "vsync", "VSync", "LOW",
				_tx("Усуває розриви кадру. Вимкніть для мінімальної затримки або FPS понад частоту монітора",
					"Eliminates screen tearing. Disable for lowest latency or uncapped frame rates"), false)

		var fps_labels: Array[String] = []
		for fv in FPS_OPTIONS:
			fps_labels.append(_tx("Без обмеження", "Unlimited") if fv == 0 else "%d FPS" % fv)
		_add_option(disp_grid, "fps_limit", _tx("Ліміт FPS", "FPS Limit"), fps_labels, FPS_OPTIONS,
				"LOW", _tx("Цільова межа кадрів за секунду (0 = без обмеження)",
						"Maximum frame rate cap (Unlimited removes the cap)"), false)

		var ui_labels: Array[String] = []
		for us in UI_SCALES:
			ui_labels.append("%d%%" % int(roundf(us * 100.0)))
		_add_option(disp_grid, "ui_scale", _tx("Масштаб інтерфейсу", "UI Scale"), ui_labels, UI_SCALES,
				"LOW", _tx("Масштаб шрифтів і панелей меню на моніторах високої щільності",
						"Scale menus and text cleanly on 1080p, 1440p and 4K displays"), false)

		_add_slider(disp_grid, "resolution_num", _tx("Масштаб 3D-рендеру", "3D Render Scale"), 50.0, 100.0, 5.0, "%",
				"HIGH", _tx("Внутрішня роздільна здатність 3D-світу. HUD і текст завжди залишаються чіткими",
						"Internal 3D render resolution. HUD and text stay razor-sharp at native resolution"), true)

		_add_toggle(disp_grid, "dynamic_resolution", _tx("Динамічна роздільна здатність", "Dynamic Resolution"),
				"MED", _tx("Автоматично підлаштовує масштаб 3D при навантаженні GPU для стабільних 60 FPS",
						"Automatically adjusts 3D scale under heavy GPU load to sustain target FPS"), true)

		# === SECTION 2: GRAPHICS ===
		body.add_child(_section_header(_tx("ЯКІСТЬ ГРАФІКИ", "GRAPHICS QUALITY")))
		var gfx_grid := _make_grid()
		body.add_child(gfx_grid)

		_add_option(gfx_grid, "texture_quality", _tx("Якість текстур", "Texture Quality"),
				[_tx("Низька", "Low"), _tx("Середня", "Medium"), _tx("Висока", "High"), _tx("Ультра", "Ultra")],
				[0, 1, 2, 3], "MED",
				_tx("Деталізація текстур (mipmap bias). Впливає на пропускну здатність VRAM",
					"Texture sharpness (mipmap bias). Affects VRAM bandwidth"), true)

		_add_option(gfx_grid, "af", _tx("Анізотропна фільтрація", "Anisotropic Filtering"),
				[_tx("Вимк.", "Off"), "2×", "4×", "8×", "16×"],
				[0, 1, 2, 3, 4], "LOW",
				_tx("Чіткість асфальту, землі й текстур під гострим кутом польоту",
					"Keeps runways, roads and terrain crisp at shallow FPV viewing angles"), true)

		_add_option(gfx_grid, "aa_mode", _tx("Згладжування (AA)", "Anti-Aliasing"),
				[_tx("Вимк.", "Off"), "FXAA", "MSAA 2×", "MSAA 4×"],
				["off", "fxaa", "msaa_2x", "msaa_4x"], "MED",
				_tx("FXAA — швидке згладжування для iGPU; MSAA 2×/4× — для дискретних відеокарт",
					"FXAA is fast on integrated GPUs; MSAA 2x/4x suits discrete GPUs"), true)

		if _is_forward_plus:
			_add_option(gfx_grid, "upscaling_mode", _tx("Масштабування 3D", "3D Upscaling"),
					["Bilinear (" + _tx("найшвидший", "Fastest") + ")", "FSR 1.0", "FSR 2.2 (" + _tx("вимогливий", "Heavy") + ")"],
					["bilinear", "fsr1", "fsr2"], "MED",
					_tx("Bilinear найшвидший на Intel UHD; FSR 1.0 додає чіткості; FSR 2.2 лише для потужних GPU",
						"Bilinear is fastest on iGPU; FSR 1.0 sharpens edges; FSR 2.2 requires a discrete GPU"), true)

		_add_option(gfx_grid, "shadows", _tx("Якість тіней", "Shadow Quality"),
				[_tx("Вимк.", "Off"), _tx("Низька", "Low"), _tx("Середня", "Medium"), _tx("Висока", "High"), _tx("Ультра", "Ultra")],
				[0, 1, 2, 3, 4], "HIGH",
				_tx("Роздільність атласу, каскади та м'якість тіней сонця",
					"Sun shadow atlas resolution, cascade splits and soft filtering"), true)

		var sd_labels: Array[String] = []
		for sd in SHADOW_DISTANCES:
			sd_labels.append("%d м" % sd if not en else "%d m" % sd)
		_add_option(gfx_grid, "shadow_distance", _tx("Дистанція тіней", "Shadow Distance"),
				sd_labels, SHADOW_DISTANCES, "HIGH",
				_tx("Дальність малювання тіней від камери дрона",
					"Maximum distance from the drone where sun shadows are rendered"), true)

		var vd_labels: Array[String] = []
		for vd in VIEW_DISTANCES:
			vd_labels.append("%d%%" % int(roundf(vd * 100.0)))
		_add_option(gfx_grid, "view_distance", _tx("Дальність видимості", "View Distance"),
				vd_labels, VIEW_DISTANCES, "MED",
				_tx("Дальність відображення об'єктів, споруд і лісових масивів",
					"Draw distance multiplier for world props, structures and forests"), true)

		_add_option(gfx_grid, "lod_detail", _tx("Деталізація геометрії (LOD)", "Geometry / LOD Detail"),
				[_tx("Продуктивність", "Performance"), _tx("Баланс", "Balanced"), _tx("Висока", "High"), _tx("Ультра", "Ultra")],
				LOD_DETAILS, "MED",
				_tx("Керує порогом перемикання LOD-рівнів 3D-моделей",
					"Controls 3D mesh LOD transition distance threshold"), true)

		var veg_labels: Array[String] = []
		for v in VEG_DENSITIES:
			veg_labels.append("%d%%" % int(roundf(v * 100.0)))
		_add_option(gfx_grid, "vegetation_density", _tx("Щільність рослинності", "Vegetation Density"),
				veg_labels, VEG_DENSITIES, "HIGH",
				_tx("Щільність підліску, папороті та кущів (застосовується при перезавантаженні карти)",
					"Undergrowth, fern and shrub density (fully applies on next map load)"), true)

		_add_option(gfx_grid, "grass_quality", _tx("Трава", "Grass Quality"),
				[_tx("Вимк.", "Off"), _tx("Низька", "Low"), _tx("Середня", "Medium"), _tx("Висока", "High")],
				[0, 1, 2, 3], "MED",
				_tx("Дальність і щільність трави на місцевості",
					"Terrain grass density and draw range"), true)

		_add_option(gfx_grid, "water_quality", _tx("Якість води", "Water Quality"),
				[_tx("Низька", "Low"), _tx("Середня", "Medium"), _tx("Висока", "High")],
				[0, 1, 2], "MED",
				_tx("Деталізація хвиль, нормалей і піни океану та річки",
					"Wave normal detail and shore/piling foam precision on OilRig & Lis"), true)

		_add_option(gfx_grid, "reflections", _tx("Відбиття", "Reflections"),
				[_tx("Вимк.", "Off"), _tx("Небо (IBL)", "Sky IBL"), _tx("Локальні проби", "Local Probes")],
				[0, 1, 2], "MED",
				_tx("Локальні ReflectionProbes покращують мокрі палуби й калюжі (потрібно більше VRAM)",
					"Local ReflectionProbes enhance wet decks and puddles (higher VRAM/bake cost)"), true)

		if _is_forward_plus:
			_add_toggle(gfx_grid, "ssao", "SSAO", "HIGH",
					_tx("Контактні тіні в кутах і під конструкціями (рекомендовано для дискретних GPU)",
						"Screen-space ambient occlusion for contact shadows (recommended on discrete GPUs)"), true)
			_add_toggle(gfx_grid, "ssil", "SSIL", "HIGH",
					_tx("Непряме відбите світло на поверхнях (тільки для потужних відеокарт)",
						"Screen-space indirect lighting (for high-end discrete GPUs)"), true)

		_add_toggle(gfx_grid, "fog", _tx("Атмосферний туман", "Atmospheric Fog"), "LOW",
				_tx("Повітряна перспектива та глибина горизонту",
					"Exponential aerial perspective and horizon depth"), true)

		if _is_forward_plus:
			_add_toggle(gfx_grid, "volumetric_fog", _tx("Об'ємний туман", "Volumetric Fog"), "HIGH",
					_tx("Об'ємне розсіювання сонячного світла в повітрі (для High/Ultra GPU)",
						"Volumetric atmospheric light scattering (for High/Ultra GPUs)"), true)

		_add_toggle(gfx_grid, "glow", _tx("Селективний Glow (HDR)", "Selective HDR Glow"), "MED",
				_tx("М'яке світіння вогнів, воріт і факелів без замилювання",
					"Restrained HDR bloom on lights, gates and flares"), true)

		_add_option(gfx_grid, "particles", _tx("Частинки та ефекти", "Particles & FX"),
				[_tx("Низька", "Low"), _tx("Середня", "Medium"), _tx("Висока", "High")],
				[0, 1, 2], "LOW",
				_tx("Повітряний пил, дим та іскри під час польоту",
					"Airborne dust, smoke and combat spark density"), true)

		_add_option(gfx_grid, "motion_blur", "Motion Blur",
				[_tx("Вимк.", "Off"), _tx("Легкий", "Subtle"), _tx("Середній", "Medium")],
				[0.0, 0.25, 0.50], "MED",
				_tx("Легке розмиття в русі (рекомендовано Вимк. для максимальної чіткості FPV)",
					"Subtle camera motion blur (recommended Off for crispest FPV gates)"), true)

		_add_toggle(gfx_grid, "fpv_optics", _tx("Оптичні ефекти FPV-лінзи", "FPV Lens Optics"), "MED",
				_tx("Сонячні відблиски, краплі води й пил на об'єктиві",
					"Dynamic sun flare, water droplets and dust on the FPV lens"), true)

		_add_toggle(gfx_grid, "perf_overlay", _tx("Лічильник FPS / часу кадру [F3]", "FPS & Frame-Time Overlay [F3]"), "LOW",
				_tx("Живий оверлей FPS, 1% low, p95, GPU/CPU ms і графік кадру",
					"Live HUD overlay showing FPS, 1% low, p95, GPU/CPU ms and frame graph"), false)

		# --- Bottom action bar: Restore Defaults | dirty indicator | Cancel | Apply ---
		var bar := PanelContainer.new()
		bar.add_theme_stylebox_override("panel", Volt.panel_box(
				Color(0.05, 0.055, 0.066, 0.96), Volt.BORDER_STRONG, 1, 10, 12, 8, 8))
		outer.add_child(bar)

		var bar_h := HBoxContainer.new()
		bar_h.add_theme_constant_override("separation", 10)
		bar.add_child(bar_h)

		var def_btn := _make_btn(_tx("Скинути до стандартних", "Restore Defaults"), "ghost", 44)
		def_btn.pressed.connect(_on_restore_defaults)
		bar_h.add_child(def_btn)

		dirty_lbl = _make_label("", 15, Volt.YELLOW, Volt.font_mono())
		dirty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dirty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bar_h.add_child(dirty_lbl)

		cancel_btn = _make_btn(_tx("Скасувати", "Cancel"), "secondary", 44)
		cancel_btn.custom_minimum_size.x = 152
		cancel_btn.pressed.connect(_on_cancel)
		bar_h.add_child(cancel_btn)

		apply_btn = _make_btn(_tx("Застосувати", "Apply"), "primary", 44)
		apply_btn.custom_minimum_size.x = 180
		apply_btn.pressed.connect(_on_apply)
		bar_h.add_child(apply_btn)

		_sync_widgets_from_draft()
		_update_dirty_state()

	func _collect_resolutions() -> Array[String]:
		var out: Array[String] = ["auto"]
		var screen_idx := int(draft.get("display_screen", DisplayServer.window_get_current_screen()))
		if screen_idx < 0 or screen_idx >= DisplayServer.get_screen_count():
			screen_idx = 0
		var max_sz := DisplayServer.screen_get_size(screen_idx)
		if max_sz.x < 800 or max_sz.y < 600:
			max_sz = Vector2i(3840, 2160)
		for sz in STD_RESOLUTIONS:
			if sz.x <= max_sz.x and sz.y <= max_sz.y:
				var s := "%dx%d" % [sz.x, sz.y]
				if not out.has(s):
					out.append(s)
		var cur := str(draft.get("window_resolution", "auto"))
		if not cur.is_empty() and not out.has(cur):
			out.append(cur)
		return out

	func _profile_title(pid: String) -> String:
		match pid:
			"performance": return _tx("Продуктивність", "Performance")
			"balanced": return _tx("Баланс", "Balanced")
			"high": return _tx("Висока", "High")
			"ultra": return _tx("Ультра", "Ultra")
			_: return _tx("Власна", "Custom")

	func _make_label(txt: String, sz: int, col: Color, fnt: Font = null) -> Label:
		var l := Label.new()
		l.text = txt
		l.add_theme_font_size_override("font_size", sz)
		l.add_theme_color_override("font_color", col)
		if fnt != null:
			l.add_theme_font_override("font", fnt)
		return l

	func _make_btn(txt: String, variant: String, h: int = 42) -> Button:
		var b := Button.new()
		b.text = txt
		b.custom_minimum_size = Vector2(0, h)
		b.add_theme_font_size_override("font_size", 16)
		Volt.apply_button_variant(b, variant, 8)
		return b

	func _section_header(txt: String) -> Label:
		var l := _make_label(txt, 17, Volt.YELLOW, Volt.font_mono())
		return l

	func _make_grid() -> GridContainer:
		var g := GridContainer.new()
		g.columns = 2
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 24)
		g.add_theme_constant_override("v_separation", 10)
		return g

	func _impact_badge(tier: String) -> Label:
		var b := Label.new()
		var txt := tier
		if not en:
			txt = "НИЗ" if tier == "LOW" else ("СЕР" if tier == "MED" else "ВИС")
		b.text = txt
		b.add_theme_font_override("font", Volt.font_mono())
		b.add_theme_font_size_override("font_size", 12)
		var col := Color(0.45, 0.85, 0.56) if tier == "LOW" \
				else (Volt.YELLOW if tier == "MED" else Color(1.0, 0.48, 0.34))
		b.add_theme_color_override("font_color", col)
		b.custom_minimum_size.x = 46
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return b

	func _make_row_wrap(grid: GridContainer, label_txt: String, impact: String, tip: String) -> HBoxContainer:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		row.tooltip_text = tip
		grid.add_child(row)
		var lbl := _make_label(label_txt, 16, Volt.TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.tooltip_text = tip
		row.add_child(lbl)
		row.add_child(_impact_badge(impact))
		return row

	func _add_option(grid: GridContainer, key: String, title: String, labels: Array, values: Array,
			impact: String, tip: String, marks_custom: bool) -> void:
		var row := _make_row_wrap(grid, title, impact, tip)
		var opt := OptionButton.new()
		opt.custom_minimum_size = Vector2(226, 40)
		opt.tooltip_text = tip
		opt.add_theme_font_size_override("font_size", 15)
		for lb in labels:
			opt.add_item(str(lb))
		opt.item_selected.connect(func(idx: int):
			if _syncing or idx < 0 or idx >= values.size():
				return
			draft[key] = values[idx]
			if marks_custom:
				draft["pc_profile"] = "custom"
				_refresh_profile_buttons()
			_update_dirty_state()
		)
		row.add_child(opt)
		widgets[key] = {"kind": "option", "node": opt, "values": values}

	func _add_toggle(grid: GridContainer, key: String, title: String,
			impact: String, tip: String, marks_custom: bool) -> void:
		var row := _make_row_wrap(grid, title, impact, tip)
		var cb := CheckButton.new()
		cb.custom_minimum_size = Vector2(72, 34)
		cb.tooltip_text = tip
		cb.toggled.connect(func(pressed: bool):
			if _syncing:
				return
			draft[key] = pressed
			if marks_custom:
				draft["pc_profile"] = "custom"
				_refresh_profile_buttons()
			_update_dirty_state()
		)
		row.add_child(cb)
		widgets[key] = {"kind": "toggle", "node": cb}

	func _add_slider(grid: GridContainer, key: String, title: String, min_v: float, max_v: float,
			step_v: float, suffix: String, impact: String, tip: String, marks_custom: bool) -> void:
		var row := _make_row_wrap(grid, title, impact, tip)
		var box := HBoxContainer.new()
		box.custom_minimum_size = Vector2(226, 40)
		box.add_theme_constant_override("separation", 8)
		row.add_child(box)
		var sl := HSlider.new()
		sl.min_value = min_v
		sl.max_value = max_v
		sl.step = step_v
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.tooltip_text = tip
		var val_l := _make_label("100" + suffix, 15, Volt.YELLOW, Volt.font_mono())
		val_l.custom_minimum_size.x = 52
		val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sl.value_changed.connect(func(v: float):
			val_l.text = "%d%s" % [int(roundf(v)), suffix]
			if _syncing:
				return
			if key == "resolution_num":
				draft["resolution"] = str(int(roundf(v)))
			else:
				draft[key] = v
			if marks_custom:
				draft["pc_profile"] = "custom"
				_refresh_profile_buttons()
			_update_dirty_state()
		)
		box.add_child(sl)
		box.add_child(val_l)
		widgets[key] = {"kind": "slider", "node": sl, "label": val_l, "suffix": suffix}

	func _refresh_profile_buttons() -> void:
		var cur := str(draft.get("pc_profile", "balanced")).to_lower()
		for pid in profile_btns.keys():
			var b := profile_btns[pid] as Button
			if b != null:
				Volt.apply_button_variant(b, "primary" if pid == cur else "secondary", 8)

	func _sync_widgets_from_draft() -> void:
		_syncing = true
		_refresh_profile_buttons()
		for key in widgets.keys():
			var w: Dictionary = widgets[key]
			var kind := str(w["kind"])
			if kind == "option":
				var opt := w["node"] as OptionButton
				var vals: Array = w["values"]
				var cur_v: Variant = draft.get(key)
				var best := 0
				for i in range(vals.size()):
					var item: Variant = vals[i]
					if typeof(item) == TYPE_FLOAT or typeof(cur_v) == TYPE_FLOAT:
						if absf(float(item) - float(cur_v)) < 0.03:
							best = i
							break
					elif str(item) == str(cur_v):
						best = i
						break
				opt.selected = best
			elif kind == "toggle":
				var cb := w["node"] as CheckButton
				cb.button_pressed = bool(draft.get(key, false))
			elif kind == "slider":
				var sl := w["node"] as HSlider
				var vl := w["label"] as Label
				var num := float(draft.get("resolution", "100")) if key == "resolution_num" else float(draft.get(key, 100.0))
				sl.value = num
				vl.text = "%d%s" % [int(roundf(num)), str(w["suffix"])]
		_syncing = false

	func _is_dirty() -> bool:
		var live := _snapshot_from_graphics()
		for k in draft.keys():
			if str(draft[k]) != str(live.get(k)):
				return true
		return false

	func _update_dirty_state() -> void:
		var dirty := _is_dirty()
		if dirty_lbl != null:
			dirty_lbl.text = _tx("Є незбережені зміни", "Unsaved changes") if dirty else ""
		if cancel_btn != null:
			cancel_btn.disabled = not dirty

	func _on_profile_selected(pid: String) -> void:
		if pid == "custom":
			draft["pc_profile"] = "custom"
			_refresh_profile_buttons()
			_update_dirty_state()
			return
		var saved_disp := {
			"display_screen": draft.get("display_screen", 0),
			"window_mode": draft.get("window_mode", Graphics.WindowMode.FULLSCREEN),
			"window_resolution": draft.get("window_resolution", "auto"),
			"vsync": draft.get("vsync", true),
			"fps_limit": draft.get("fps_limit", 60),
			"ui_scale": draft.get("ui_scale", 1.0),
			"perf_overlay": draft.get("perf_overlay", false),
		}
		var preset_vals: Dictionary = Graphics.get_pc_profile_defaults(pid)
		for k in preset_vals.keys():
			draft[k] = preset_vals[k]
		draft["pc_profile"] = pid
		for dk in saved_disp.keys():
			draft[dk] = saved_disp[dk]
		_sync_widgets_from_draft()
		_update_dirty_state()

	func _on_auto_detect() -> void:
		var rec := Graphics.recommended_pc_profile() if Graphics != null else "balanced"
		_on_profile_selected(rec)
		if status_lbl != null:
			status_lbl.text = _tx(
				"Авто-підбір обрав «%s» · Натисніть «Застосувати» для активації" % _profile_title(rec),
				"Auto-Detect selected '%s' · Click Apply to activate" % _profile_title(rec))

	func _on_quick_benchmark() -> void:
		if bench_btn != null:
			bench_btn.disabled = true
			bench_btn.text = _tx("Тест…", "Testing…")
		var vp := get_viewport()
		var rid := vp.get_viewport_rid() if vp != null else RID()
		if vp != null and DisplayServer.get_name() != "headless":
			RenderingServer.viewport_set_measure_render_time(rid, true)
		var samples: Array[float] = []
		var t0 := Time.get_ticks_usec()
		for _i in range(24):
			await get_tree().process_frame
			if not is_instance_valid(self):
				return
			var dt := float(Time.get_ticks_usec() - t0) / 1000.0
			t0 = Time.get_ticks_usec()
			var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid) if vp != null else 0.0
			samples.append(gpu if gpu > 0.1 else dt)
		var sum := 0.0
		for v in samples:
			sum += v
		var avg_gpu := sum / maxf(float(samples.size()), 1.0)
		var is_ded := Graphics != null and Graphics.has_method("_is_dedicated_gpu") and bool(Graphics.call("_is_dedicated_gpu"))
		var rec := "performance"
		if is_ded:
			rec = "ultra" if avg_gpu < 4.5 else ("high" if avg_gpu < 8.5 else "balanced")
		else:
			rec = "balanced" if avg_gpu < 7.5 else "performance"
		_on_profile_selected(rec)
		if bench_btn != null:
			bench_btn.disabled = false
			bench_btn.text = _tx("Швидкий тест", "Quick Bench")
		if status_lbl != null:
			status_lbl.text = _tx(
				"Тест GPU: %.1f мс · Рекомендовано «%s» · Натисніть «Застосувати»" % [avg_gpu, _profile_title(rec)],
				"GPU Bench: %.1f ms · Recommended '%s' · Click Apply" % [avg_gpu, _profile_title(rec)])

	func _on_restore_defaults() -> void:
		var rec := Graphics.recommended_pc_profile() if Graphics != null else "balanced"
		_on_profile_selected(rec)
		draft["vsync"] = true
		draft["fps_limit"] = 60
		draft["ui_scale"] = 1.0
		draft["window_resolution"] = "auto"
		draft["pc_profile_manual"] = false
		_sync_widgets_from_draft()
		_update_dirty_state()

	func _on_cancel() -> void:
		draft = _snapshot_from_graphics()
		_sync_widgets_from_draft()
		_update_dirty_state()

	func _on_apply() -> void:
		var prev_disp := _capture_display_state()
		var disp_changed := str(draft.get("window_mode")) != str(prev_disp["window_mode"]) \
				or str(draft.get("window_resolution")) != str(prev_disp["window_resolution"]) \
				or str(draft.get("display_screen")) != str(prev_disp["display_screen"])

		for k in draft.keys():
			Graphics.graphics_settings[k] = draft[k]
		if not draft.has("pc_profile_manual"):
			Graphics.graphics_settings["pc_profile_manual"] = true

		# Keep legacy quality int aligned with pc_profile
		match str(draft.get("pc_profile", "balanced")).to_lower():
			"performance": Graphics.graphics_settings["quality"] = Graphics.QualityPreset.LOW
			"balanced": Graphics.graphics_settings["quality"] = Graphics.QualityPreset.MEDIUM
			"high", "ultra": Graphics.graphics_settings["quality"] = Graphics.QualityPreset.HIGH

		Graphics.apply_all_desktop_settings()
		Graphics.save_graphics_settings()

		var ui := get_tree().root.get_node_or_null("DesktopUI")
		if ui != null and ui.has_method("sync_perf_overlay"):
			ui.call("sync_perf_overlay")

		draft = _snapshot_from_graphics()
		_sync_widgets_from_draft()
		_update_dirty_state()

		if disp_changed and DisplayServer.get_name() != "headless":
			committed_display = prev_disp
			_show_display_confirm_dialog()

	func _show_display_confirm_dialog() -> void:
		_close_confirm_dialog()
		var tree := get_tree()
		if tree == null or tree.root == null:
			return
		var layer := CanvasLayer.new()
		layer.name = "PcDisplayConfirmDialog"
		layer.layer = 130
		layer.process_mode = Node.PROCESS_MODE_ALWAYS

		var bg := ColorRect.new()
		bg.color = Color(0.02, 0.025, 0.032, 0.78)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(bg)

		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(center)

		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(460, 175)
		panel.add_theme_stylebox_override("panel", Volt.panel_box(
				Color(0.045, 0.050, 0.062, 0.98), Volt.YELLOW_BORDER, 2, 14, 24, 18, 18))
		center.add_child(panel)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		panel.add_child(v)

		var hdr := _make_label(_tx("ПІДТВЕРДЖЕННЯ РЕЖИМУ ЕКРАНА", "CONFIRM DISPLAY MODE"),
				17, Volt.YELLOW, Volt.font_display())
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(hdr)

		_confirm_lbl = _make_label("", 14, Volt.TEXT)
		_confirm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_confirm_lbl)

		var btns := HBoxContainer.new()
		btns.alignment = BoxContainer.ALIGNMENT_CENTER
		btns.add_theme_constant_override("separation", 14)
		v.add_child(btns)

		var rev_b := _make_btn(_tx("Повернути", "Revert"), "secondary", 40)
		rev_b.custom_minimum_size.x = 150
		rev_b.pressed.connect(_revert_display_settings)
		btns.add_child(rev_b)

		var keep_b := _make_btn(_tx("Зберегти", "Keep Changes"), "primary", 40)
		keep_b.custom_minimum_size.x = 170
		keep_b.pressed.connect(_accept_display_settings)
		btns.add_child(keep_b)

		tree.root.add_child(layer)
		_confirm_layer = layer
		_confirm_timer = 15.0

	func _accept_display_settings() -> void:
		committed_display = _capture_display_state()
		Graphics.save_graphics_settings()
		_close_confirm_dialog()

	func _revert_display_settings() -> void:
		for k in committed_display.keys():
			Graphics.graphics_settings[k] = committed_display[k]
		Graphics.apply_all_desktop_settings()
		Graphics.save_graphics_settings()
		draft = _snapshot_from_graphics()
		_sync_widgets_from_draft()
		_update_dirty_state()
		_close_confirm_dialog()

	func _close_confirm_dialog() -> void:
		if _confirm_layer != null and is_instance_valid(_confirm_layer):
			_confirm_layer.queue_free()
		_confirm_layer = null
		_confirm_lbl = null
		_confirm_timer = 0.0


static func build_into(page: Control, menu_host: Control) -> void:
	if page == null:
		return
	var old := page.get_node_or_null("_PcGraphicsUiCtrl")
	if old != null:
		old.queue_free()
	var ctrl := _Controller.new()
	ctrl.name = "_PcGraphicsUiCtrl"
	page.add_child(ctrl)
	ctrl.build_into(page, menu_host)
