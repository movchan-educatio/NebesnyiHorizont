class_name WorkshopTextRenderer
extends RefCounted

## CPU-based Ukrainian + Latin Custom Text Sticker Rasterizer for DRONE WORKSHOP.
## Uses Godot 4.8's native TextServer (FreeType + HarfBuzz) so text stickers render
## identically with true Cyrillic/Ukrainian + Latin kerning and smooth stroke outlines
## across Forward+, Mobile (iOS/Android), AND Headless QA — with ZERO extra SubViewports.

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")

const FONT_ORDER: Array[String] = [
	"unbounded", "manrope", "jetbrains", "noto_sans", "noto_serif"
]

const FONT_DEFS := {
	"unbounded": {
		"ua": "Unbounded (Спорт)",
		"en": "Unbounded (Display)",
		"path": "res://GUI/mobile/fonts/Unbounded-Bold.ttf",
	},
	"manrope": {
		"ua": "Manrope (Модерн)",
		"en": "Manrope (Modern)",
		"path": "res://GUI/mobile/fonts/Manrope-Variable.ttf",
	},
	"jetbrains": {
		"ua": "JetBrains (Моно)",
		"en": "JetBrains (Mono)",
		"path": "res://GUI/mobile/fonts/JetBrainsMono-Bold.ttf",
	},
	"noto_sans": {
		"ua": "Noto Sans (Чистий)",
		"en": "Noto Sans (Clean)",
		"path": "res://GUI/NotoSans-Regular.ttf",
	},
	"noto_serif": {
		"ua": "Noto Serif (Класика)",
		"en": "Noto Serif (Classic)",
		"path": "res://GUI/NotoSerif-Regular.ttf",
	},
}

const QUICK_CALLSIGNS: Array[Dictionary] = [
	{"text": "FREESTYLE", "ua": "ФРІСТАЙЛ", "en": "FREESTYLE"},
	{"text": "ACRO-01", "ua": "ACRO-01", "en": "ACRO-01"},
	{"text": "RIPPER-5", "ua": "RIPPER-5", "en": "RIPPER-5"},
	{"text": "POWERLOOP", "ua": "POWERLOOP", "en": "POWERLOOP"},
	{"text": "FULL SEND", "ua": "FULL SEND", "en": "FULL SEND"},
	{"text": "FPV PRO", "ua": "FPV PRO", "en": "FPV PRO"},
]

const TEXT_ASPECT := 2.5 # Width / Height ratio of rendered text sticker canvas

static var _fonts_cache: Dictionary = {} # font_id -> FontFile
static var _image_cache: Dictionary = {} # hash_key -> Image
static var _tex_cache: Dictionary = {}   # hash_key -> ImageTexture


static func get_font_label(font_id: String, english: bool = false) -> String:
	var d: Dictionary = FONT_DEFS.get(font_id, FONT_DEFS["unbounded"])
	return str(d["en" if english else "ua"])


static func _load_font(font_id: String) -> FontFile:
	var key := font_id if FONT_DEFS.has(font_id) else "unbounded"
	if _fonts_cache.has(key):
		return _fonts_cache[key] as FontFile
	var path: String = str((FONT_DEFS[key] as Dictionary)["path"])
	var f := load(path) as FontFile
	if f == null:
		f = load("res://GUI/NotoSans-Regular.ttf") as FontFile
	_fonts_cache[key] = f
	return f


static func _build_cache_key(sticker: Dictionary, res_w: int) -> String:
	return "%s|%s|%s|%s|%s|%d|%s|%s|%s|%d" % [
		str(sticker.get("text", "")),
		str(sticker.get("font_id", "unbounded")),
		str(sticker.get("color", "#F5F7F8")),
		str(bool(sticker.get("outline_enabled", true))),
		str(sticker.get("outline_color", "#101318")),
		int(sticker.get("outline_width", 5)),
		str(sticker.get("align", "center")),
		str(bool(sticker.get("badge_bg", false))),
		str(sticker.get("badge_color", "#16191D")),
		res_w,
	]


## Renders a custom text sticker into an RGBA8 Image (cached).
static func render_text_image(sticker: Dictionary, quality_level: int = 1) -> Image:
	var res_w := 256 if quality_level <= 0 else 512
	var res_h := int(roundf(float(res_w) / TEXT_ASPECT))
	var key := _build_cache_key(sticker, res_w)
	if _image_cache.has(key):
		return _image_cache[key] as Image

	var img := _rasterize_text(sticker, res_w, res_h)
	if _image_cache.size() > 64:
		_image_cache.clear()
		_tex_cache.clear()
	_image_cache[key] = img
	return img


static func render_text_texture(sticker: Dictionary, quality_level: int = 1) -> ImageTexture:
	var res_w := 256 if quality_level <= 0 else 512
	var key := _build_cache_key(sticker, res_w)
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := render_text_image(sticker, quality_level)
	var copy := img.duplicate() as Image
	copy.generate_mipmaps()
	var tex := ImageTexture.create_from_image(copy)
	_tex_cache[key] = tex
	return tex


static func clear_cache() -> void:
	_image_cache.clear()
	_tex_cache.clear()


static func _rasterize_text(sticker: Dictionary, w: int, h: int) -> Image:
	var text := str(sticker.get("text", "FREESTYLE")).strip_edges()
	if text.is_empty():
		text = "FPV"
	var font_id := str(sticker.get("font_id", "unbounded"))
	var font := _load_font(font_id)
	var fill_col := PaletteScript.parse_hex(str(sticker.get("color", "#F5F7F8")), Color.WHITE)
	var outline_on := bool(sticker.get("outline_enabled", true))
	var outline_col := PaletteScript.parse_hex(str(sticker.get("outline_color", "#101318")), Color("101318"))
	var outline_w_raw := clampi(int(sticker.get("outline_width", 5)), 1, 12)
	var align := str(sticker.get("align", "center")).to_lower()
	var badge_bg := bool(sticker.get("badge_bg", false))
	var badge_col := PaletteScript.parse_hex(str(sticker.get("badge_color", "#16191D")), Color("16191D"))

	var scale_f := float(w) / 512.0
	var outline_px := maxi(1, int(roundf(float(outline_w_raw) * 2.2 * scale_f))) if outline_on else 0

	var dst := PackedByteArray()
	dst.resize(w * h * 4)
	dst.fill(0)

	# Optional chamfered tactical badge plate behind text
	if badge_bg:
		_draw_chamfered_plate(dst, w, h, badge_col, outline_col if outline_on else fill_col,
				maxi(2, int(roundf(4.0 * scale_f))))

	if font == null:
		var empty_im := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, dst)
		return empty_im

	var ts := TextServerManager.get_primary_interface()
	var rids := font.get_rids()
	if rids.is_empty():
		var empty_im := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, dst)
		return empty_im

	# Auto-fit font size cleanly inside horizontal & vertical safe margins
	var pad_x := int(roundf(28.0 * scale_f)) + outline_px
	var pad_y := int(roundf(22.0 * scale_f)) + outline_px
	var max_text_w := float(maxi(w - pad_x * 2, 32))
	var max_text_h := float(maxi(h - pad_y * 2, 24))
	var font_size := int(roundf(94.0 * scale_f))
	var min_font_size := maxi(14, int(roundf(22.0 * scale_f)))

	var shaped := ts.create_shaped_text()
	var text_w := 0.0
	var ascent := 0.0
	var descent := 0.0
	while font_size >= min_font_size:
		ts.shaped_text_clear(shaped)
		ts.shaped_text_add_string(shaped, text, rids, font_size)
		text_w = ts.shaped_text_get_width(shaped)
		ascent = ts.shaped_text_get_ascent(shaped)
		descent = ts.shaped_text_get_descent(shaped)
		if text_w <= max_text_w and (ascent + descent) <= max_text_h:
			break
		font_size = maxi(min_font_size, int(floor(float(font_size) * 0.88)))

	var glyphs := ts.shaped_text_get_glyphs(shaped)

	var start_x := float(pad_x)
	if align == "center":
		start_x = (float(w) - text_w) * 0.5
	elif align == "right":
		start_x = float(w - pad_x) - text_w
	var baseline_y := (float(h) + ascent - descent) * 0.5

	# Pass 1: Stroke Outline (if enabled)
	if outline_on and outline_px > 0:
		_blit_glyph_pass(ts, glyphs, Vector2i(font_size, outline_px), start_x, baseline_y, outline_col, dst, w, h)

	# Pass 2: Crisp Foreground Fill
	_blit_glyph_pass(ts, glyphs, Vector2i(font_size, 0), start_x, baseline_y, fill_col, dst, w, h)

	ts.free_rid(shaped)

	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, dst)
	img.fix_alpha_edges()
	return img


static func _blit_glyph_pass(ts: TextServer, glyphs: Array, size_key: Vector2i,
		start_x: float, baseline_y: float, color: Color,
		dst: PackedByteArray, dst_w: int, dst_h: int) -> void:
	var cr := color.r
	var cg := color.g
	var cb := color.b
	var tex_cache_local: Dictionary = {} # "rid_id:tex_idx" -> {"data": PackedByteArray, "w": int, "h": int, "fmt": int}

	var pen_x := start_x
	for g in glyphs:
		var frid: RID = g["font_rid"]
		var idx: int = int(g["index"])
		var adv: float = float(g.get("advance", 0.0))
		var g_x_off: float = float(g.get("x_off", 0.0))
		var g_y_off: float = float(g.get("y_off", 0.0))
		var rep: int = maxi(1, int(g.get("repeat", 1)))

		for _r in range(rep):
			if frid.is_valid() and idx > 0:
				var tex_idx := ts.font_get_glyph_texture_idx(frid, size_key, idx)
				if tex_idx >= 0:
					var g_size := ts.font_get_glyph_size(frid, size_key, idx)
					if g_size.x > 0.0 and g_size.y > 0.0:
						var g_off := ts.font_get_glyph_offset(frid, size_key, idx)
						var uv_rect := ts.font_get_glyph_uv_rect(frid, size_key, idx)
						var tkey := "%d:%d" % [frid.get_id(), tex_idx]
						var tinfo: Dictionary = {}
						if tex_cache_local.has(tkey):
							tinfo = tex_cache_local[tkey] as Dictionary
						else:
							var atlas_img := ts.font_get_texture_image(frid, size_key, tex_idx)
							if atlas_img != null and not atlas_img.is_empty():
								tinfo = {
									"data": atlas_img.get_data(),
									"w": atlas_img.get_width(),
									"h": atlas_img.get_height(),
									"fmt": atlas_img.get_format(),
								}
							tex_cache_local[tkey] = tinfo

						if not tinfo.is_empty():
							var src_data: PackedByteArray = tinfo["data"]
							var sw: int = int(tinfo["w"])
							var sh: int = int(tinfo["h"])
							var fmt: int = int(tinfo["fmt"])

							# Support both pixel-space and normalized uv_rect cleanly
							var sx0 := int(roundf(uv_rect.position.x * float(sw))) if (uv_rect.size.x <= 1.0 and uv_rect.position.x <= 1.0 and sw > 2) else int(roundf(uv_rect.position.x))
							var sy0 := int(roundf(uv_rect.position.y * float(sh))) if (uv_rect.size.y <= 1.0 and uv_rect.position.y <= 1.0 and sh > 2) else int(roundf(uv_rect.position.y))
							var gw := int(roundf(g_size.x))
							var gh := int(roundf(g_size.y))
							var dx0 := int(roundf(pen_x + g_x_off + g_off.x))
							var dy0 := int(roundf(baseline_y + g_y_off + g_off.y))

							_composite_glyph_rect(src_data, sw, sh, fmt, sx0, sy0, gw, gh,
									dst, dst_w, dst_h, dx0, dy0, cr, cg, cb)
			pen_x += adv


static func _composite_glyph_rect(src: PackedByteArray, sw: int, sh: int, fmt: int,
		sx0: int, sy0: int, gw: int, gh: int,
		dst: PackedByteArray, dw: int, dh: int, dx0: int, dy0: int,
		cr: float, cg: float, cb: float) -> void:
	var stride := 1
	var alpha_offset := 0
	if fmt == Image.FORMAT_LA8:
		stride = 2
		alpha_offset = 1
	elif fmt == Image.FORMAT_RGBA8:
		stride = 4
		alpha_offset = 3
	elif fmt == Image.FORMAT_RGB8:
		stride = 3
		alpha_offset = 0

	var max_src_idx := src.size() - 1
	for gy in range(gh):
		var dy := dy0 + gy
		if dy < 0 or dy >= dh:
			continue
		var sy := sy0 + gy
		if sy < 0 or sy >= sh:
			continue
		var s_row := sy * sw
		var d_row := dy * dw
		for gx in range(gw):
			var dx := dx0 + gx
			if dx < 0 or dx >= dw:
				continue
			var sx := sx0 + gx
			if sx < 0 or sx >= sw:
				continue
			var si := (s_row + sx) * stride + alpha_offset
			if si < 0 or si > max_src_idx:
				continue
			var sa_byte := src[si]
			if sa_byte == 0:
				continue
			var sa := float(sa_byte) / 255.0
			var di := (d_row + dx) * 4
			var da := float(dst[di + 3]) / 255.0
			var out_a := sa + da * (1.0 - sa)
			if out_a <= 0.0001:
				continue
			var inv_oa := 1.0 / out_a
			var dr := float(dst[di]) / 255.0
			var dg := float(dst[di + 1]) / 255.0
			var db := float(dst[di + 2]) / 255.0
			var out_r := (cr * sa + dr * da * (1.0 - sa)) * inv_oa
			var out_g := (cg * sa + dg * da * (1.0 - sa)) * inv_oa
			var out_b := (cb * sa + db * da * (1.0 - sa)) * inv_oa
			dst[di] = int(clampf(out_r * 255.0, 0.0, 255.0))
			dst[di + 1] = int(clampf(out_g * 255.0, 0.0, 255.0))
			dst[di + 2] = int(clampf(out_b * 255.0, 0.0, 255.0))
			dst[di + 3] = int(clampf(out_a * 255.0, 0.0, 255.0))


static func _draw_chamfered_plate(dst: PackedByteArray, w: int, h: int,
		bg_col: Color, border_col: Color, border_px: int) -> void:
	var pad := maxi(4, int(float(h) * 0.07))
	var chamf := maxi(10, int(float(h) * 0.19))
	var x0 := pad
	var y0 := pad
	var x1 := w - 1 - pad
	var y1 := h - 1 - pad
	var bgr := int(clampf(bg_col.r * 255.0, 0.0, 255.0))
	var bgg := int(clampf(bg_col.g * 255.0, 0.0, 255.0))
	var bgb := int(clampf(bg_col.b * 255.0, 0.0, 255.0))
	var brr := int(clampf(border_col.r * 255.0, 0.0, 255.0))
	var brg := int(clampf(border_col.g * 255.0, 0.0, 255.0))
	var brb := int(clampf(border_col.b * 255.0, 0.0, 255.0))

	for y in range(y0, y1 + 1):
		var dy_top := y - y0
		var dy_bot := y1 - y
		for x in range(x0, x1 + 1):
			var dx_left := x - x0
			var dx_right := x1 - x
			# Chamfer top-left and bottom-right corners for sleek FPV tactical badge look
			if dx_left + dy_top < chamf or dx_right + dy_bot < chamf:
				continue
			var on_border := (dx_left < border_px or dx_right < border_px
					or dy_top < border_px or dy_bot < border_px
					or (dx_left + dy_top < chamf + border_px)
					or (dx_right + dy_bot < chamf + border_px))
			var di := (y * w + x) * 4
			if on_border:
				dst[di] = brr
				dst[di + 1] = brg
				dst[di + 2] = brb
				dst[di + 3] = 242
			else:
				dst[di] = bgr
				dst[di + 1] = bgg
				dst[di + 2] = bgb
				dst[di + 3] = 228
