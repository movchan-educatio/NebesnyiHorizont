class_name WorkshopTheme
extends RefCounted

## Unified visual language for DRONE WORKSHOP aligned with the game's Main Menu:
##   - Desktop (`MainMenu` / `MenuUI` Feel FPV): deep forest-charcoal panels
##     (#080f0c / #0b120e / #111a15), sage-green accents (#79a58a / #5f9078),
##     warm amber highlights (#e2c276), paper-ivory text (#f1f3ee), corner brackets.
##   - Mobile / iOS (`MobileMenu` / `VoltTheme` 03 · VOLT MONOLITH): obsidian black
##     (#080808), dark translucent charcoal cards, Volt Yellow (#FFE100) primary
##     accents, Warm Stone (#EAE7DF) secondary highlights, Volt slider knobs & frame.

const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")

# Desktop Feel FPV Main Menu tokens (also kept as default constants for compatibility)
const BG := Color("080f0c")
const BG_SECONDARY := Color("0d1711")
const PANEL := Color("111a15")
const PANEL_TRANSLUCENT := Color(0.043, 0.071, 0.055, 0.90)
const PANEL_DARK_TRANSLUCENT := Color(0.035, 0.059, 0.047, 0.88)
const PANEL_SELECTED := Color("20372a")
const PANEL_HOVER := Color("1b2b20")

const BORDER := Color("304139")
const BORDER_STRONG := Color("587464")
const BORDER_CYAN := Color("79a58a")

const TEXT_PRIMARY := Color("f1f3ee")
const TEXT_SECONDARY := Color("c4cec6")
const TEXT_MUTED := Color("8d9a90")
const TEXT_DARK := Color("0e1611")

const ACCENT_CYAN := Color("79a58a")    # Sage Green main menu primary accent
const ACCENT_ORANGE := Color("e2c276")  # Warm Amber main menu secondary accent
const SUCCESS := Color("79a58a")
const WARNING := Color("e2c276")
const ERROR := Color("c96f67")


static func is_en() -> bool:
	return MenuUI.is_english()


static func is_volt_style() -> bool:
	return MenuUI.is_mobile_ui() or bool(Global.menu_settings.get("workshop_force_volt_preview", false))


static func tx(ua: String, en: String) -> String:
	return en if is_en() else ua


# Dynamic Main Menu color getters (Volt Monolith on Mobile, Feel FPV on Desktop)
static func bg() -> Color:
	return VoltThemeScript.BG if is_volt_style() else MenuUI.FPV_BG


static func bg_secondary() -> Color:
	return VoltThemeScript.SURFACE_SOLID if is_volt_style() else MenuUI.BG_2


static func panel() -> Color:
	return VoltThemeScript.SURFACE_2 if is_volt_style() else MenuUI.FPV_BG_CARD


static func panel_translucent() -> Color:
	return VoltThemeScript.SURFACE if is_volt_style() else Color(0.043, 0.071, 0.055, 0.90)


static func panel_dark() -> Color:
	return Color(0.055, 0.055, 0.060, 0.88) if is_volt_style() else Color(0.035, 0.059, 0.047, 0.88)


static func panel_selected() -> Color:
	return VoltThemeScript.YELLOW_SOFT if is_volt_style() else MenuUI.FPV_BG_ACTIVE


static func panel_hover() -> Color:
	return VoltThemeScript.SURFACE_HOVER if is_volt_style() else MenuUI.CARD_HOVER


static func border() -> Color:
	return VoltThemeScript.BORDER if is_volt_style() else MenuUI.FPV_BORDER


static func border_strong() -> Color:
	return VoltThemeScript.BORDER_STRONG if is_volt_style() else MenuUI.BORDER_HIGHLIGHT


static func border_accent() -> Color:
	return VoltThemeScript.YELLOW_BORDER if is_volt_style() else MenuUI.FPV_BORDER_ACTIVE


static func text_primary() -> Color:
	return VoltThemeScript.TEXT if is_volt_style() else MenuUI.FPV_TEXT


static func text_secondary() -> Color:
	return VoltThemeScript.STONE if is_volt_style() else Color("c4cec6")


static func text_muted() -> Color:
	return VoltThemeScript.STONE_DIM if is_volt_style() else MenuUI.FPV_MUTED


static func text_dark() -> Color:
	return VoltThemeScript.TEXT_DARK if is_volt_style() else MenuUI.BUTTON_TEXT


static func accent() -> Color:
	return VoltThemeScript.YELLOW if is_volt_style() else MenuUI.FPV_GREEN


static func accent_secondary() -> Color:
	return VoltThemeScript.STONE if is_volt_style() else MenuUI.FPV_AMBER


static func success() -> Color:
	return VoltThemeScript.GOOD if is_volt_style() else MenuUI.FPV_GREEN


static func warning() -> Color:
	return VoltThemeScript.YELLOW if is_volt_style() else MenuUI.FPV_AMBER


static func error() -> Color:
	return VoltThemeScript.DANGER if is_volt_style() else MenuUI.FPV_RED


static func panel_radius() -> int:
	return 14 if is_volt_style() else 8


static func button_radius() -> int:
	return 10 if is_volt_style() else 7


static func font_display() -> Font:
	return VoltThemeScript.font_display()


static func font_ui() -> Font:
	return VoltThemeScript.font_ui()


static func font_ui_bold() -> Font:
	return VoltThemeScript.font_ui_bold()


static func font_mono() -> Font:
	return VoltThemeScript.font_mono()


static func style_panel(bg_col: Color = Color(-1, -1, -1, -1), border_col: Color = Color(-1, -1, -1, -1),
		radius: int = -1, pad_h: int = 12, pad_v: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var use_bg := panel_dark() if bg_col.r < 0.0 else bg_col
	var use_border := border() if border_col.r < 0.0 else border_col
	var use_rad := panel_radius() if radius < 0 else radius
	var sb := StyleBoxFlat.new()
	sb.bg_color = use_bg
	sb.border_color = use_border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(use_rad)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if border_w > 0 and use_rad >= 6:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42 if is_volt_style() else 0.30)
		sb.shadow_size = 10 if is_volt_style() else 6
		sb.shadow_offset = Vector2(0, 3)
	return sb


static func style_main_panel(pad_h: int = 12, pad_v: int = 10) -> StyleBoxFlat:
	return style_panel(panel_dark(), border(), panel_radius(), pad_h, pad_v, 1)


static func style_card(selected: bool = false, pad_h: int = 10, pad_v: int = 8) -> StyleBoxFlat:
	if selected:
		return style_panel(panel_selected(), border_accent(), button_radius(), pad_h, pad_v, 2 if is_volt_style() else 1)
	return style_panel(panel(), border(), button_radius(), pad_h, pad_v, 1)


static func style_pill(bg_col: Color = Color(-1, -1, -1, -1), border_col: Color = Color(-1, -1, -1, -1),
		pad_h: int = 10, pad_v: int = 5, border_w: int = 1) -> StyleBoxFlat:
	var use_bg := panel_dark() if bg_col.r < 0.0 else bg_col
	var use_border := border() if border_col.r < 0.0 else border_col
	var sb := StyleBoxFlat.new()
	sb.bg_color = use_bg
	sb.border_color = use_border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(999)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func apply_button(btn: Button, variant: String = "default", radius: int = -1,
		pad_h: int = 12, pad_v: int = 6) -> void:
	if btn == null:
		return
	var r := button_radius() if radius < 0 else radius
	if is_volt_style():
		_apply_volt_button(btn, variant, r, pad_h, pad_v)
	else:
		_apply_desktop_menu_button(btn, variant, r, pad_h, pad_v)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func _apply_volt_button(btn: Button, variant: String, radius: int, pad_h: int, pad_v: int) -> void:
	match variant:
		"primary":
			VoltThemeScript.apply_button_variant(btn, "primary", radius, pad_h, pad_v)
		"accent_orange":
			VoltThemeScript.apply_button_variant(btn, "stone", radius, pad_h, pad_v)
		"selected":
			VoltThemeScript.apply_button_variant(btn, "active_soft", radius, pad_h, pad_v)
		"ghost":
			VoltThemeScript.apply_button_variant(btn, "ghost", radius, pad_h, pad_v)
		"danger":
			VoltThemeScript.apply_button_variant(btn, "danger", radius, pad_h, pad_v)
		_:
			VoltThemeScript.apply_button_variant(btn, "secondary", radius, pad_h, pad_v)


static func _apply_desktop_menu_button(btn: Button, variant: String, radius: int, pad_h: int, pad_v: int) -> void:
	var norm: StyleBoxFlat
	var hov: StyleBoxFlat
	var prs: StyleBoxFlat
	var dis: StyleBoxFlat
	var fg := MenuUI.FPV_TEXT
	var fg_hov := MenuUI.FPV_TEXT
	var fg_prs := MenuUI.FPV_TEXT
	var fg_dis := MenuUI.FPV_MUTED

	match variant:
		"primary":
			# Exact MainMenu primary green CTA button
			norm = _flat_btn_box(MenuUI.BUTTON_ACTIVE, MenuUI.FPV_GREEN, radius, pad_h, pad_v, 2)
			hov = _flat_btn_box(MenuUI.BUTTON_ACTIVE.lightened(0.09), MenuUI.BORDER_HIGHLIGHT, radius, pad_h, pad_v, 2)
			prs = _flat_btn_box(MenuUI.BUTTON_ACTIVE.darkened(0.10), MenuUI.FPV_GREEN, radius, pad_h, pad_v, 2)
			dis = _flat_btn_box(Color(0.16, 0.24, 0.19, 0.50), MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			fg = Color.WHITE
			fg_hov = Color.WHITE
			fg_prs = Color.WHITE
			btn.add_theme_font_override("font", font_ui_bold())
		"accent_orange":
			# Warm amber-gold action button matching MainMenu secondary highlights
			norm = _flat_btn_box(MenuUI.FPV_AMBER, MenuUI.FPV_AMBER, radius, pad_h, pad_v, 1)
			hov = _flat_btn_box(MenuUI.FPV_AMBER.lightened(0.10), Color.WHITE, radius, pad_h, pad_v, 1)
			prs = _flat_btn_box(MenuUI.FPV_AMBER.darkened(0.14), MenuUI.FPV_AMBER, radius, pad_h, pad_v, 1)
			dis = _flat_btn_box(Color(0.32, 0.28, 0.18, 0.45), MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			fg = MenuUI.BUTTON_TEXT
			fg_hov = MenuUI.BUTTON_TEXT
			fg_prs = MenuUI.BUTTON_TEXT
			btn.add_theme_font_override("font", font_ui_bold())
		"selected":
			# Exact MainMenu active/selected card surface with sage border & left accent bar
			norm = _flat_btn_box(MenuUI.FPV_BG_ACTIVE, MenuUI.FPV_GREEN, radius, pad_h, pad_v, 1, 3)
			hov = _flat_btn_box(MenuUI.FPV_BG_ACTIVE.lightened(0.08), MenuUI.BORDER_HIGHLIGHT, radius, pad_h, pad_v, 1, 3)
			prs = _flat_btn_box(MenuUI.BUTTON_ACTIVE, MenuUI.FPV_GREEN, radius, pad_h, pad_v, 1, 3)
			dis = _flat_btn_box(MenuUI.FPV_BG_CARD, MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			fg = MenuUI.FPV_CYAN
			fg_hov = Color.WHITE
			fg_prs = Color.WHITE
			btn.add_theme_font_override("font", font_ui_bold())
		"ghost":
			norm = _flat_btn_box(Color(0.067, 0.102, 0.082, 0.60), MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			hov = _flat_btn_box(MenuUI.CARD_HOVER, MenuUI.FPV_BORDER_ACTIVE, radius, pad_h, pad_v, 1)
			prs = _flat_btn_box(MenuUI.FPV_BG_ACTIVE, MenuUI.FPV_GREEN, radius, pad_h, pad_v, 1)
			dis = _flat_btn_box(Color(0.045, 0.068, 0.055, 0.42), Color(0.19, 0.25, 0.22, 0.45), radius, pad_h, pad_v, 1)
			fg = Color("c4cec6")
			fg_hov = MenuUI.FPV_TEXT
			fg_prs = MenuUI.FPV_CYAN
			btn.add_theme_font_override("font", font_ui())
		"danger":
			norm = _flat_btn_box(Color(0.32, 0.14, 0.13, 0.72), MenuUI.FPV_RED, radius, pad_h, pad_v, 1)
			hov = _flat_btn_box(Color(0.45, 0.19, 0.18, 0.88), MenuUI.FPV_RED.lightened(0.15), radius, pad_h, pad_v, 1)
			prs = _flat_btn_box(Color(0.25, 0.11, 0.10, 0.90), MenuUI.FPV_RED, radius, pad_h, pad_v, 1)
			dis = _flat_btn_box(MenuUI.FPV_BG_CARD, MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			fg = MenuUI.FPV_TEXT
			fg_hov = Color.WHITE
			fg_prs = Color.WHITE
			btn.add_theme_font_override("font", font_ui_bold())
		_:
			norm = _flat_btn_box(MenuUI.FPV_BG_CARD, MenuUI.FPV_BORDER, radius, pad_h, pad_v, 1)
			hov = _flat_btn_box(MenuUI.CARD_HOVER, MenuUI.FPV_BORDER_ACTIVE, radius, pad_h, pad_v, 1)
			prs = _flat_btn_box(MenuUI.FPV_BG_ACTIVE, MenuUI.FPV_GREEN, radius, pad_h, pad_v, 1)
			dis = _flat_btn_box(Color(0.05, 0.08, 0.06, 0.58), Color(0.19, 0.25, 0.22, 0.45), radius, pad_h, pad_v, 1)
			fg = MenuUI.FPV_TEXT
			fg_hov = Color.WHITE
			fg_prs = MenuUI.FPV_CYAN
			btn.add_theme_font_override("font", font_ui())

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", prs)
	btn.add_theme_stylebox_override("focus", hov)
	btn.add_theme_stylebox_override("disabled", dis)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg_hov)
	btn.add_theme_color_override("font_pressed_color", fg_prs)
	btn.add_theme_color_override("font_focus_color", fg_hov)
	btn.add_theme_color_override("font_disabled_color", fg_dis)


static func _flat_btn_box(bg_col: Color, border_col: Color, radius: int,
		pad_h: int, pad_v: int, border_w: int = 1, left_w: int = -1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	if left_w > 0:
		sb.border_width_left = left_w
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_slider(sl: HSlider) -> void:
	if sl == null:
		return
	if is_volt_style():
		sl.add_theme_stylebox_override("slider", VoltThemeScript.slider_track())
		sl.add_theme_stylebox_override("grabber_area", VoltThemeScript.slider_fill(false))
		sl.add_theme_stylebox_override("grabber_area_highlight", VoltThemeScript.slider_fill(true))
		var knob := VoltThemeScript.make_volt_knob_texture(18)
		if knob != null:
			sl.add_theme_icon_override("grabber", knob)
			sl.add_theme_icon_override("grabber_highlight", knob)
	else:
		var trk := StyleBoxFlat.new()
		trk.bg_color = Color("070c09")
		trk.border_color = MenuUI.FPV_BORDER
		trk.set_border_width_all(1)
		trk.set_corner_radius_all(4)
		trk.content_margin_top = 3
		trk.content_margin_bottom = 3
		var fill := StyleBoxFlat.new()
		fill.bg_color = MenuUI.MIL_GREEN
		fill.set_corner_radius_all(4)
		fill.content_margin_top = 3
		fill.content_margin_bottom = 3
		var fill_h := StyleBoxFlat.new()
		fill_h.bg_color = MenuUI.FPV_AMBER
		fill_h.set_corner_radius_all(4)
		fill_h.content_margin_top = 3
		fill_h.content_margin_bottom = 3
		sl.add_theme_stylebox_override("slider", trk)
		sl.add_theme_stylebox_override("grabber_area", fill)
		sl.add_theme_stylebox_override("grabber_area_highlight", fill_h)


static func style_line_edit(le: LineEdit) -> void:
	if le == null:
		return
	le.add_theme_color_override("font_color", text_primary())
	le.add_theme_color_override("font_placeholder_color", text_muted())
	le.add_theme_color_override("caret_color", accent())
	le.add_theme_stylebox_override("normal", style_panel(bg_secondary(), border(), 7, 8, 3, 1))
	le.add_theme_stylebox_override("focus", style_panel(bg_secondary(), border_accent(), 7, 8, 3, 1))


static func style_progress_bar(bar: ProgressBar, fill_col: Color = Color(-1, -1, -1, -1)) -> void:
	if bar == null:
		return
	var col := accent() if fill_col.r < 0.0 else fill_col
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(1.0, 1.0, 1.0, 0.09)
	bg_sb.set_corner_radius_all(99)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = col
	fill_sb.set_corner_radius_all(99)
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)


## Section header matching MainMenu.feel_section (Desktop) and VoltTheme mono section (Mobile).
static func make_section_header(text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	if is_volt_style():
		var lbl := make_label(text, 10, VoltThemeScript.YELLOW, "mono")
		row.add_child(lbl)
	else:
		var dot := make_label("•", 13, MenuUI.FPV_GREEN, "bold")
		row.add_child(dot)
		var lbl := make_label(text, 10, MenuUI.FPV_CYAN, "mono")
		row.add_child(lbl)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = border()
	sb.content_margin_top = 1
	line.add_theme_stylebox_override("separator", sb)
	row.add_child(line)
	return row


## Draws subtle Main Menu corner brackets + accent pips around the Workshop frame
## (matches MobileMenu._on_draw_hud_frame on mobile and MenuUI._TacticalBackdrop on desktop).
static func draw_menu_frame_overlay(canvas: Control, safe_margins: Dictionary) -> void:
	if canvas == null:
		return
	var sz := canvas.size
	if sz.x < 80.0 or sz.y < 80.0:
		return
	var lp := maxf(6.0, float(safe_margins.get("left", 0.0)) * 0.5 + 5.0)
	var rp := maxf(6.0, float(safe_margins.get("right", 0.0)) * 0.5 + 5.0)
	var tp := maxf(5.0, float(safe_margins.get("top", 0.0)) * 0.5 + 4.0)
	var bp := maxf(5.0, float(safe_margins.get("bottom", 0.0)) * 0.5 + 4.0)
	var tl := Vector2(lp, tp)
	var tr := Vector2(sz.x - rp, tp)
	var bl := Vector2(lp, sz.y - bp)
	var br := Vector2(sz.x - rp, sz.y - bp)
	var br_len := 18.0
	var line_col := Color(0.918, 0.906, 0.875, 0.24) if is_volt_style() else Color(0.475, 0.647, 0.541, 0.44)
	var pip_col := VoltThemeScript.YELLOW if is_volt_style() else MenuUI.FPV_AMBER
	canvas.draw_line(tl, tl + Vector2(br_len, 0), line_col, 1.5)
	canvas.draw_line(tl, tl + Vector2(0, br_len), line_col, 1.5)
	canvas.draw_rect(Rect2(tl - Vector2(1.5, 1.5), Vector2(3.5, 3.5)), pip_col, true)
	canvas.draw_line(tr, tr + Vector2(-br_len, 0), line_col, 1.5)
	canvas.draw_line(tr, tr + Vector2(0, br_len), line_col, 1.5)
	canvas.draw_rect(Rect2(tr - Vector2(2.0, 1.5), Vector2(3.5, 3.5)), pip_col, true)
	canvas.draw_line(bl, bl + Vector2(br_len, 0), line_col, 1.5)
	canvas.draw_line(bl, bl + Vector2(0, -br_len), line_col, 1.5)
	canvas.draw_rect(Rect2(bl - Vector2(1.5, 2.0), Vector2(3.5, 3.5)), pip_col, true)
	canvas.draw_line(br, br + Vector2(-br_len, 0), line_col, 1.5)
	canvas.draw_line(br, br + Vector2(0, -br_len), line_col, 1.5)
	canvas.draw_rect(Rect2(br - Vector2(2.0, 2.0), Vector2(3.5, 3.5)), pip_col, true)


static func make_label(text: String, font_size: int = 13, color: Color = Color(-1, -1, -1, -1),
		font_kind: String = "ui") -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", text_primary() if color.r < 0.0 else color)
	match font_kind:
		"display":
			lbl.add_theme_font_override("font", font_display())
		"bold":
			lbl.add_theme_font_override("font", font_ui_bold())
		"mono":
			lbl.add_theme_font_override("font", font_mono())
		_:
			lbl.add_theme_font_override("font", font_ui())
	return lbl
