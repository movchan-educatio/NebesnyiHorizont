class_name WorkshopTheme
extends RefCounted

## Shared visual language and color tokens for DRONE WORKSHOP.
## Follows the specification palette (Section 3 of DRONE_WORKSHOP_PLAN.md)
## with clean typography, balanced contrast, and mobile-friendly touch sizing.

const BG := Color("101318")
const BG_SECONDARY := Color("171C23")
const PANEL := Color("1E252E")
const PANEL_TRANSLUCENT := Color(0.118, 0.145, 0.180, 0.88)
const PANEL_DARK_TRANSLUCENT := Color(0.063, 0.075, 0.094, 0.84)
const PANEL_SELECTED := Color("283442")
const PANEL_HOVER := Color("242E3B")

const BORDER := Color(0.573, 0.620, 0.678, 0.18)
const BORDER_STRONG := Color(0.573, 0.620, 0.678, 0.34)
const BORDER_CYAN := Color(0.212, 0.851, 1.0, 0.72)

const TEXT_PRIMARY := Color("F2F5F8")
const TEXT_SECONDARY := Color("929EAD")
const TEXT_MUTED := Color("697686")
const TEXT_DARK := Color("0C1015")

const ACCENT_CYAN := Color("36D9FF")
const ACCENT_ORANGE := Color("FF8135")
const SUCCESS := Color("55D890")
const WARNING := Color("FFBF47")
const ERROR := Color("FF5656")

const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")


static func is_en() -> bool:
	return MenuUI.is_english()


static func tx(ua: String, en: String) -> String:
	return en if is_en() else ua


static func font_display() -> Font:
	return VoltThemeScript.font_display()


static func font_ui() -> Font:
	return VoltThemeScript.font_ui()


static func font_ui_bold() -> Font:
	return VoltThemeScript.font_ui_bold()


static func font_mono() -> Font:
	return VoltThemeScript.font_mono()


static func style_panel(bg: Color = PANEL_TRANSLUCENT, border: Color = BORDER,
		radius: int = 10, pad_h: int = 12, pad_v: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_pill(bg: Color = PANEL_DARK_TRANSLUCENT, border: Color = BORDER,
		pad_h: int = 10, pad_v: int = 5, border_w: int = 1) -> StyleBoxFlat:
	return style_panel(bg, border, 999, pad_h, pad_v, border_w)


static func apply_button(btn: Button, variant: String = "default", radius: int = 8,
		pad_h: int = 12, pad_v: int = 6) -> void:
	if btn == null:
		return
	var norm: StyleBoxFlat
	var hov: StyleBoxFlat
	var prs: StyleBoxFlat
	var dis: StyleBoxFlat
	var fg := TEXT_PRIMARY
	var fg_hov := TEXT_PRIMARY
	var fg_prs := TEXT_PRIMARY
	var fg_dis := TEXT_MUTED

	match variant:
		"primary":
			norm = style_panel(ACCENT_CYAN, ACCENT_CYAN, radius, pad_h, pad_v, 1)
			hov = style_panel(ACCENT_CYAN.lightened(0.12), Color.WHITE, radius, pad_h, pad_v, 1)
			prs = style_panel(ACCENT_CYAN.darkened(0.15), ACCENT_CYAN, radius, pad_h, pad_v, 1)
			dis = style_panel(Color(0.21, 0.35, 0.42, 0.45), BORDER, radius, pad_h, pad_v, 1)
			fg = TEXT_DARK
			fg_hov = TEXT_DARK
			fg_prs = TEXT_DARK
			btn.add_theme_font_override("font", font_ui_bold())
		"accent_orange":
			norm = style_panel(ACCENT_ORANGE, ACCENT_ORANGE, radius, pad_h, pad_v, 1)
			hov = style_panel(ACCENT_ORANGE.lightened(0.10), Color.WHITE, radius, pad_h, pad_v, 1)
			prs = style_panel(ACCENT_ORANGE.darkened(0.15), ACCENT_ORANGE, radius, pad_h, pad_v, 1)
			dis = style_panel(Color(0.40, 0.25, 0.16, 0.45), BORDER, radius, pad_h, pad_v, 1)
			fg = TEXT_DARK
			fg_hov = TEXT_DARK
			fg_prs = TEXT_DARK
			btn.add_theme_font_override("font", font_ui_bold())
		"selected":
			norm = style_panel(PANEL_SELECTED, BORDER_CYAN, radius, pad_h, pad_v, 1)
			hov = style_panel(PANEL_SELECTED.lightened(0.08), ACCENT_CYAN, radius, pad_h, pad_v, 1)
			prs = style_panel(PANEL_SELECTED, ACCENT_CYAN, radius, pad_h, pad_v, 1)
			dis = style_panel(PANEL, BORDER, radius, pad_h, pad_v, 1)
			fg = ACCENT_CYAN
			fg_hov = TEXT_PRIMARY
			fg_prs = ACCENT_CYAN
			btn.add_theme_font_override("font", font_ui_bold())
		"ghost":
			norm = style_panel(Color(0.118, 0.145, 0.180, 0.56), BORDER, radius, pad_h, pad_v, 1)
			hov = style_panel(PANEL_HOVER, BORDER_STRONG, radius, pad_h, pad_v, 1)
			prs = style_panel(PANEL_SELECTED, BORDER_CYAN, radius, pad_h, pad_v, 1)
			dis = style_panel(Color(0.09, 0.11, 0.14, 0.35), Color(1, 1, 1, 0.06), radius, pad_h, pad_v, 1)
			fg = TEXT_SECONDARY
			fg_hov = TEXT_PRIMARY
			fg_prs = ACCENT_CYAN
			btn.add_theme_font_override("font", font_ui())
		"danger":
			norm = style_panel(Color(0.32, 0.12, 0.13, 0.65), Color(1.0, 0.34, 0.34, 0.55), radius, pad_h, pad_v, 1)
			hov = style_panel(Color(0.46, 0.16, 0.17, 0.82), ERROR, radius, pad_h, pad_v, 1)
			prs = style_panel(Color(0.26, 0.10, 0.11, 0.85), ERROR, radius, pad_h, pad_v, 1)
			dis = style_panel(PANEL, BORDER, radius, pad_h, pad_v, 1)
			fg = TEXT_PRIMARY
			fg_hov = TEXT_PRIMARY
			fg_prs = TEXT_PRIMARY
			btn.add_theme_font_override("font", font_ui_bold())
		_:
			norm = style_panel(PANEL, BORDER, radius, pad_h, pad_v, 1)
			hov = style_panel(PANEL_HOVER, BORDER_STRONG, radius, pad_h, pad_v, 1)
			prs = style_panel(PANEL_SELECTED, BORDER_CYAN, radius, pad_h, pad_v, 1)
			dis = style_panel(Color(0.11, 0.13, 0.16, 0.55), Color(1, 1, 1, 0.07), radius, pad_h, pad_v, 1)
			fg = TEXT_PRIMARY
			fg_hov = TEXT_PRIMARY
			fg_prs = ACCENT_CYAN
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
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func make_label(text: String, font_size: int = 13, color: Color = TEXT_PRIMARY,
		font_kind: String = "ui") -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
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
