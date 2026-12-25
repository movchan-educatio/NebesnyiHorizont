class_name DroneLiveryManager
extends RefCounted

## 18-Style Livery, Pattern & Camouflage Engine for DRONE WORKSHOP (Section 10).
## Generates seamless tileable RGBA weight masks cached by (style_id, quality_tier)
## so changing Primary/Secondary/Accent colors, scale, rotation, offset, intensity,
## or symmetry updates shader uniforms instantaneously with zero texture rebake.
##
## Channel encoding matching `customizable_surface.gdshader`:
##   B = primary livery color fill weight (0..1)
##   R = secondary livery color weight (0..1)
##   G = accent livery color weight (0..1)
##   A = overall pattern coverage mask (0..1)

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")

const CATEGORY_ORDER: Array[String] = ["all", "clean", "racing", "camo", "geometric", "art"]

const CATEGORY_LABELS := {
	"all": {"ua": "Усі (18)", "en": "All (18)"},
	"clean": {"ua": "Базові", "en": "Clean"},
	"racing": {"ua": "Гонки", "en": "Racing"},
	"camo": {"ua": "Камуфляж", "en": "Camo"},
	"geometric": {"ua": "Геометрія", "en": "Geometric"},
	"art": {"ua": "Арт / Кібер", "en": "Art & Cyber"},
}

const SCOPE_ORDER: Array[String] = ["body_frame", "body_battery", "all_paintable"]

const SCOPE_LABELS := {
	"body_frame": {"ua": "Корпус і рама", "en": "Body & Frame"},
	"body_battery": {"ua": "Корпус + Батарея", "en": "Body & Battery"},
	"all_paintable": {"ua": "Усі деталі", "en": "All Paintable"},
}

const SCOPE_ZONES := {
	"body_frame": ["frame", "body_primary", "body_secondary", "accent", "prop_guards"],
	"body_battery": ["frame", "body_primary", "body_secondary", "accent", "prop_guards", "battery", "camera_housing"],
}

## Exact 18 livery styles required by Section 10 of DRONE_WORKSHOP_PLAN.md.
const STYLE_ORDER: Array[String] = [
	"solid",
	"dual_tone",
	"racing_stripes",
	"diagonal_stripes",
	"geometric",
	"hexagon",
	"honeycomb",
	"digital_camo",
	"forest_camo",
	"desert_camo",
	"urban_camo",
	"arctic_camo",
	"gradient",
	"carbon_pattern",
	"abstract",
	"cyber_tech",
	"splatter",
	"topographic",
]

const STYLES := {
	"solid": {
		"ua": "Без візерунка", "en": "Solid Color", "cat": "clean",
		"primary": "#F5F7F8", "secondary": "#16191D", "accent": "#FF671D",
		"scale": 1.0, "symmetry": true, "intensity": 0.0,
	},
	"dual_tone": {
		"ua": "Двоколірний", "en": "Dual Tone", "cat": "clean",
		"primary": "#F5F7F8", "secondary": "#16191D", "accent": "#FF671D",
		"scale": 1.0, "symmetry": true, "intensity": 0.96,
	},
	"racing_stripes": {
		"ua": "Гоночні смуги", "en": "Racing Stripes", "cat": "racing",
		"primary": "#D92332", "secondary": "#F5F7F8", "accent": "#FFCA28",
		"scale": 1.0, "symmetry": true, "intensity": 0.96,
	},
	"diagonal_stripes": {
		"ua": "Діагональні смуги", "en": "Diagonal Stripes", "cat": "racing",
		"primary": "#16191D", "secondary": "#FF671D", "accent": "#F5F7F8",
		"scale": 1.15, "symmetry": true, "intensity": 0.95,
	},
	"geometric": {
		"ua": "Геометрія", "en": "Geometric", "cat": "geometric",
		"primary": "#16191D", "secondary": "#343B43", "accent": "#36D9FF",
		"scale": 1.25, "symmetry": true, "intensity": 0.95,
	},
	"hexagon": {
		"ua": "Шестикутники", "en": "Hexagon", "cat": "geometric",
		"primary": "#16191D", "secondary": "#25282D", "accent": "#00E5FF",
		"scale": 1.4, "symmetry": true, "intensity": 0.94,
	},
	"honeycomb": {
		"ua": "Соти", "en": "Honeycomb", "cat": "geometric",
		"primary": "#16191D", "secondary": "#C7AA72", "accent": "#FF8135",
		"scale": 1.6, "symmetry": true, "intensity": 0.92,
	},
	"digital_camo": {
		"ua": "Піксельний камуфляж", "en": "Digital Camo", "cat": "camo",
		"primary": "#555D3D", "secondary": "#454F3B", "accent": "#A39976",
		"scale": 1.35, "symmetry": false, "intensity": 0.96,
	},
	"forest_camo": {
		"ua": "Лісовий камуфляж", "en": "Forest Camo", "cat": "camo",
		"primary": "#254438", "secondary": "#555D3D", "accent": "#8C7353",
		"scale": 1.25, "symmetry": false, "intensity": 0.96,
	},
	"desert_camo": {
		"ua": "Пустельний камуфляж", "en": "Desert Camo", "cat": "camo",
		"primary": "#C2AB83", "secondary": "#8C7353", "accent": "#967B59",
		"scale": 1.25, "symmetry": false, "intensity": 0.96,
	},
	"urban_camo": {
		"ua": "Міський камуфляж", "en": "Urban Camo", "cat": "camo",
		"primary": "#5D6468", "secondary": "#25282D", "accent": "#B9C2CA",
		"scale": 1.30, "symmetry": false, "intensity": 0.96,
	},
	"arctic_camo": {
		"ua": "Арктичний камуфляж", "en": "Arctic Camo", "cat": "camo",
		"primary": "#F5F7F8", "secondary": "#89939D", "accent": "#343B43",
		"scale": 1.25, "symmetry": false, "intensity": 0.96,
	},
	"gradient": {
		"ua": "Градієнт", "en": "Gradient", "cat": "clean",
		"primary": "#112844", "secondary": "#168AFF", "accent": "#00E5FF",
		"scale": 1.0, "symmetry": true, "intensity": 0.96,
	},
	"carbon_pattern": {
		"ua": "Карбон-візерунок", "en": "Carbon Pattern", "cat": "racing",
		"primary": "#16191D", "secondary": "#343B43", "accent": "#D92332",
		"scale": 1.35, "symmetry": true, "intensity": 0.92,
	},
	"abstract": {
		"ua": "Абстракція", "en": "Abstract", "cat": "art",
		"primary": "#171B20", "secondary": "#983DFF", "accent": "#FF2E91",
		"scale": 1.20, "symmetry": true, "intensity": 0.95,
	},
	"cyber_tech": {
		"ua": "Кібер-схема", "en": "Cyber Tech", "cat": "art",
		"primary": "#16191D", "secondary": "#00E5FF", "accent": "#FF2E91",
		"scale": 1.30, "symmetry": true, "intensity": 0.95,
	},
	"splatter": {
		"ua": "Бризки фарби", "en": "Splatter", "cat": "art",
		"primary": "#16191D", "secondary": "#B7FF21", "accent": "#FF5B17",
		"scale": 1.20, "symmetry": false, "intensity": 0.94,
	},
	"topographic": {
		"ua": "Топографічні лінії", "en": "Topographic Lines", "cat": "geometric",
		"primary": "#16191D", "secondary": "#626C76", "accent": "#C7AA72",
		"scale": 1.25, "symmetry": false, "intensity": 0.92,
	},
}

static var _mask_tex_cache: Dictionary = {} # "style_id:sz" -> ImageTexture
static var _mask_img_cache: Dictionary = {} # "style_id:sz" -> Image (used for fast UI preview coloring)
static var _preview_cache: Dictionary = {}  # "style_id:p:s:a" -> ImageTexture
static var _empty_mask: ImageTexture = null


static func get_style_meta(style_id: String) -> Dictionary:
	var key := style_id.strip_edges().to_lower()
	if STYLES.has(key):
		return STYLES[key] as Dictionary
	return STYLES["solid"] as Dictionary


static func normalize_style_id(raw_id: String) -> String:
	var key := raw_id.strip_edges().to_lower()
	return key if STYLES.has(key) else "solid"


static func get_style_label(style_id: String, english: bool = false) -> String:
	var m := get_style_meta(style_id)
	return str(m["en" if english else "ua"])


static func get_category_label(cat_id: String, english: bool = false) -> String:
	var m: Dictionary = CATEGORY_LABELS.get(cat_id, {})
	if m.is_empty():
		return cat_id.capitalize()
	return str(m["en" if english else "ua"])


static func get_scope_label(scope_id: String, english: bool = false) -> String:
	var m: Dictionary = SCOPE_LABELS.get(scope_id, {})
	if m.is_empty():
		return scope_id.capitalize()
	return str(m["en" if english else "ua"])


static func get_styles_by_category(cat_id: String) -> Array[String]:
	if cat_id.is_empty() or cat_id == "all":
		return STYLE_ORDER.duplicate()
	var out: Array[String] = []
	for sid in STYLE_ORDER:
		if str((STYLES[sid] as Dictionary).get("cat", "")) == cat_id:
			out.append(sid)
	return out


static func make_default_params_for_style(style_id: String, keep_scope: String = "body_frame") -> Dictionary:
	var sid := normalize_style_id(style_id)
	var m := get_style_meta(sid)
	return {
		"style_id": sid,
		"primary_color": str(m["primary"]),
		"secondary_color": str(m["secondary"]),
		"accent_color": str(m["accent"]),
		"scale": float(m["scale"]),
		"rotation_deg": 0.0,
		"offset_x": 0.0,
		"offset_y": 0.0,
		"intensity": float(m["intensity"]),
		"symmetry": bool(m["symmetry"]),
		"scope": keep_scope,
		"custom_zones": [],
	}


static func is_zone_in_livery_scope(zone_id: String, livery: Dictionary) -> bool:
	if not PartClassifier.is_paintable_zone(zone_id):
		return false
	var sid := normalize_style_id(str(livery.get("style_id", "solid")))
	if sid == "solid" or float(livery.get("intensity", 0.0)) <= 0.005:
		return false
	var scope := str(livery.get("scope", "body_frame"))
	if scope == "all_paintable":
		return true
	if scope == "custom":
		var cz: Array = livery.get("custom_zones", [])
		return cz.has(zone_id)
	var list: Array = SCOPE_ZONES.get(scope, SCOPE_ZONES["body_frame"])
	return list.has(zone_id)


static func get_empty_mask_texture() -> ImageTexture:
	if _empty_mask != null:
		return _empty_mask
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_empty_mask = ImageTexture.create_from_image(img)
	return _empty_mask


static func get_livery_mask_texture(style_id: String, quality_level: int = 1) -> Texture2D:
	var sid := normalize_style_id(style_id)
	if sid == "solid":
		return get_empty_mask_texture()
	var sz := _resolution_for_style(sid, quality_level)
	var key := "%s:%d" % [sid, sz]
	if _mask_tex_cache.has(key):
		return _mask_tex_cache[key] as Texture2D

	var img := _generate_mask_image(sid, sz)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_mask_tex_cache[key] = tex
	_mask_img_cache[key] = img
	return tex


## Generates a colored 72x44 preview card thumbnail for the Livery Selector UI.
static func get_livery_preview_icon(style_id: String, primary_col: Color,
		secondary_col: Color, accent_col: Color) -> ImageTexture:
	var sid := normalize_style_id(style_id)
	var p_hex := PaletteScript.to_hex(primary_col)
	var s_hex := PaletteScript.to_hex(secondary_col)
	var a_hex := PaletteScript.to_hex(accent_col)
	var cache_key := "%s:%s:%s:%s" % [sid, p_hex, s_hex, a_hex]
	if _preview_cache.has(cache_key):
		return _preview_cache[cache_key] as ImageTexture

	var w := 72
	var h := 44
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)

	if sid == "solid":
		var pr := int(clampf(primary_col.r * 255.0, 0.0, 255.0))
		var pg := int(clampf(primary_col.g * 255.0, 0.0, 255.0))
		var pb := int(clampf(primary_col.b * 255.0, 0.0, 255.0))
		for i in range(w * h):
			var di := i * 4
			bytes[di] = pr
			bytes[di + 1] = pg
			bytes[di + 2] = pb
			bytes[di + 3] = 255
	else:
		var src_sz := _resolution_for_style(sid, 0)
		var mask_key := "%s:%d" % [sid, src_sz]
		var mask_img: Image = _mask_img_cache.get(mask_key, null) as Image
		if mask_img == null:
			get_livery_mask_texture(sid, 0)
			mask_img = _mask_img_cache.get(mask_key, null) as Image
		var mw := mask_img.get_width()
		var mh := mask_img.get_height()
		var base_bg := Color("1E252E")
		for py in range(h):
			var sy := clampi(int(float(py) / float(h) * float(mh)), 0, mh - 1)
			for px in range(w):
				var sx := clampi(int(float(px) / float(w) * float(mw)), 0, mw - 1)
				var m := mask_img.get_pixel(sx, sy)
				var c := base_bg.lerp(primary_col, m.b)
				c = c.lerp(secondary_col, m.r)
				c = c.lerp(accent_col, m.g)
				c = base_bg.lerp(c, m.a)
				var di := (py * w + px) * 4
				bytes[di] = int(clampf(c.r * 255.0, 0.0, 255.0))
				bytes[di + 1] = int(clampf(c.g * 255.0, 0.0, 255.0))
				bytes[di + 2] = int(clampf(c.b * 255.0, 0.0, 255.0))
				bytes[di + 3] = 255

	var pimg := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	var tex := ImageTexture.create_from_image(pimg)
	if _preview_cache.size() > 96:
		_preview_cache.clear()
	_preview_cache[cache_key] = tex
	return tex


static func clear_ui_caches() -> void:
	_preview_cache.clear()
	_mask_img_cache.clear()


static func clear_cache() -> void:
	_mask_tex_cache.clear()
	_mask_img_cache.clear()
	_preview_cache.clear()
	_empty_mask = null


static func _resolution_for_style(sid: String, quality_level: int) -> int:
	# Vector SVG styles rasterize via native C++ ThorVG in <3ms -> crisp 512px on MED/HIGH
	if sid in ["dual_tone", "racing_stripes", "diagonal_stripes", "geometric",
			"hexagon", "honeycomb", "cyber_tech", "splatter", "carbon_pattern"]:
		return 256 if quality_level <= 0 else 512
	# Organic procedural fBM camos/topographic look clean & generate super fast at 256px
	return 192 if quality_level <= 0 else 256


# ==============================================================================
# PATTERN MASK GENERATION (SVG VECTOR + SEAMLESS TILEABLE PROCEDURAL)
# ==============================================================================
static func _generate_mask_image(sid: String, sz: int) -> Image:
	match sid:
		"dual_tone", "racing_stripes", "diagonal_stripes", "geometric", \
		"hexagon", "honeycomb", "cyber_tech", "splatter", "carbon_pattern":
			return _render_svg_mask(sid, sz)
		"digital_camo":
			return _build_digital_camo(sz)
		"forest_camo":
			return _build_organic_camo(sz, 101, 5, 0.44, 0.67, 0.24)
		"desert_camo":
			return _build_organic_camo(sz, 211, 4, 0.48, 0.72, 0.30)
		"urban_camo":
			return _build_urban_camo(sz)
		"arctic_camo":
			return _build_organic_camo(sz, 409, 5, 0.56, 0.76, 0.20)
		"gradient":
			return _build_gradient_mask(sz)
		"abstract":
			return _build_abstract_mask(sz)
		"topographic":
			return _build_topographic_mask(sz)
		_:
			var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
			im.fill(Color(0.0, 0.0, 0.0, 0.0))
			return im


## Renders crisp anti-aliased vector livery masks via ThorVG.
## Color key in SVG:
##   #0000ff -> B=1 (livery_primary)
##   #ff0000 -> R=1 (livery_secondary)
##   #00ff00 -> G=1 (livery_accent)
static func _render_svg_mask(sid: String, sz: int) -> Image:
	var body := ""
	match sid:
		"dual_tone":
			# Clean split across front/rear with a razor accent divider stripe
			body = (
				'<rect width="100" height="100" fill="#0000ff"/>' +
				'<path fill="#ff0000" d="M0 46 L100 54 L100 100 L0 100 Z"/>' +
				'<path fill="#00ff00" d="M0 44 L100 52 L100 56 L0 48 Z"/>'
			)
		"racing_stripes":
			# Classic Le Mans / motorsport twin center stripes with accent pinstripes
			body = (
				'<rect width="100" height="100" fill="#0000ff"/>' +
				'<rect x="40" y="0" width="9" height="100" fill="#ff0000"/>' +
				'<rect x="51" y="0" width="9" height="100" fill="#ff0000"/>' +
				'<rect x="36.5" y="0" width="2" height="100" fill="#00ff00"/>' +
				'<rect x="61.5" y="0" width="2" height="100" fill="#00ff00"/>' +
				'<rect x="49.3" y="0" width="1.4" height="100" fill="#00ff00"/>'
			)
		"diagonal_stripes":
			# Seamless 45-degree repeating motorsport slash stripes
			var stripes := '<rect width="100" height="100" fill="#0000ff"/>'
			for k in range(-2, 4):
				var o := k * 50
				stripes += '<polygon fill="#ff0000" points="%d,0 %d,0 %d,100 %d,100"/>' % [o, o + 20, o - 80, o - 100]
				stripes += '<polygon fill="#00ff00" points="%d,0 %d,0 %d,100 %d,100"/>' % [o + 22, o + 27, o - 73, o - 78]
			body = stripes
		"geometric":
			# Sharp stealth/motorsport triangular shard polygons (seamless wrap)
			body = (
				'<rect width="100" height="100" fill="#0000ff"/>' +
				'<polygon fill="#ff0000" points="0,0 44,0 24,38 0,28"/>' +
				'<polygon fill="#ff0000" points="44,0 100,0 74,42 38,54"/>' +
				'<polygon fill="#ff0000" points="0,28 38,54 18,100 0,100"/>' +
				'<polygon fill="#ff0000" points="100,28 100,100 44,100 74,42"/>' +
				'<polygon fill="#00ff00" points="24,38 44,0 50,0 31,42"/>' +
				'<polygon fill="#00ff00" points="38,54 74,42 78,48 41,60"/>' +
				'<polygon fill="#00ff00" points="18,100 38,54 42,57 24,100"/>' +
				'<polygon fill="#00ff00" points="74,42 100,24 100,30 78,46"/>'
			)
		"hexagon":
			body = _svg_hex_pattern(false)
		"honeycomb":
			body = _svg_hex_pattern(true)
		"cyber_tech":
			# Futuristic PCB / circuit telemetry trace layout with accent nodes
			body = (
				'<rect width="100" height="100" fill="#0000ff"/>' +
				'<g fill="none" stroke="#ff0000" stroke-width="2.4" stroke-linecap="square">' +
				'<path d="M0 16 H26 L36 26 H64 L74 16 H100"/>' +
				'<path d="M0 50 H18 L28 40 H48 L58 50 H82 L92 40 H100"/>' +
				'<path d="M0 82 H32 L44 70 H72 L84 82 H100"/>' +
				'<path d="M22 0 V16 M64 26 V50 M36 70 V100 M80 0 V16 M80 82 V100"/>' +
				'</g>' +
				'<g fill="none" stroke="#00ff00" stroke-width="1.3">' +
				'<path d="M0 32 H16 L24 24 H34 M56 64 H78 L88 54 H100"/>' +
				'<rect x="41" y="45" width="10" height="10" fill="#00ff00" stroke="none"/>' +
				'</g>' +
				'<g fill="#00ff00">' +
				'<circle cx="26" cy="16" r="3.1"/><circle cx="74" cy="16" r="3.1"/>' +
				'<circle cx="28" cy="40" r="2.8"/><circle cx="82" cy="50" r="3.1"/>' +
				'<circle cx="44" cy="70" r="3.1"/><circle cx="72" cy="70" r="2.6"/>' +
				'<rect x="12" y="79" width="8" height="6"/><rect x="86" y="13" width="8" height="6"/>' +
				'</g>'
			)
		"splatter":
			# Dynamic freestyle paint splatter with crisp droplets and streaks (tile-wrapped)
			var s := '<rect width="100" height="100" fill="#0000ff"/>'
			var blobs := [
				[22, 26, 13, "#ff0000"], [29, 19, 6, "#ff0000"], [14, 34, 5, "#ff0000"],
				[72, 64, 15, "#ff0000"], [83, 55, 7, "#ff0000"], [62, 74, 6, "#ff0000"],
				[46, 82, 10, "#ff0000"], [86, 18, 9, "#ff0000"], [12, 76, 8, "#ff0000"],
				[54, 34, 11, "#00ff00"], [63, 27, 5, "#00ff00"], [45, 42, 4, "#00ff00"],
				[24, 66, 9, "#00ff00"], [33, 72, 4, "#00ff00"], [78, 86, 7, "#00ff00"],
				[92, 42, 5, "#00ff00"], [8, 46, 5, "#00ff00"], [40, 12, 6, "#00ff00"],
			]
			for b in blobs:
				var bx: float = float(b[0])
				var by: float = float(b[1])
				var br: float = float(b[2])
				var col: String = str(b[3])
				for ox in [-100, 0, 100]:
					for oy in [-100, 0, 100]:
						var cx: float = bx + float(ox)
						var cy: float = by + float(oy)
						if cx > -br - 4 and cx < 100 + br + 4 and cy > -br - 4 and cy < 100 + br + 4:
							s += '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"/>' % [cx, cy, br, col]
			# Dynamic whip streaks
			s += '<path fill="none" stroke="#ff0000" stroke-width="3.2" stroke-linecap="round" d="M18 22 Q42 8 62 28 M66 60 Q88 72 96 92 M8 74 Q24 88 46 82"/>'
			s += '<path fill="none" stroke="#00ff00" stroke-width="2.4" stroke-linecap="round" d="M48 30 Q68 18 84 14 M22 64 Q36 52 54 38"/>'
			# Fine micro droplets
			for i in range(28):
				var dx := _hash2(i, 7, 911) * 96.0 + 2.0
				var dy := _hash2(i, 19, 977) * 96.0 + 2.0
				var dr := 1.2 + _hash2(i, 31, 991) * 2.6
				var dc := "#00ff00" if (i % 3 == 0) else "#ff0000"
				s += '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s"/>' % [dx, dy, dr, dc]
			body = s
		"carbon_pattern":
			# Bold high-contrast motorsport herringbone/chevron weave pattern with accent stitch lines
			var cp := '<rect width="100" height="100" fill="#0000ff"/>'
			for row in range(-1, 6):
				var y0 := row * 20
				cp += '<polygon fill="#ff0000" points="0,%d 50,%d 100,%d 100,%d 50,%d 0,%d"/>' % [
					y0 + 10, y0, y0 + 10, y0 + 18, y0 + 8, y0 + 18
				]
			cp += '<path fill="none" stroke="#00ff00" stroke-width="1.8" d="M0 10 L50 0 L100 10 M0 50 L50 40 L100 50 M0 90 L50 80 L100 90"/>'
			body = cp

	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 100 100">%s</svg>' % [sz, sz, body]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		img = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 1.0, 1.0))
	return img


static func _svg_hex_pattern(honeycomb_outline: bool) -> String:
	# Seamless tiling hex lattice: 4 columns x 4 rows fit cleanly in 100x100
	var s := '<rect width="100" height="100" fill="#0000ff"/>'
	var cols := 4
	var rows := 4
	var dx := 100.0 / float(cols) # 25.0
	var dy := 100.0 / float(rows) # 25.0
	var rx := dx * 0.48
	var ry := dy * 0.56
	for r in range(-1, rows + 2):
		for c in range(-1, cols + 2):
			var cx := (float(c) + (0.5 if (r % 2 != 0) else 0.0)) * dx
			var cy := float(r) * dy
			var pts := PackedStringArray()
			for k in range(6):
				var ang := deg_to_rad(60.0 * float(k) - 30.0)
				pts.append("%.2f,%.2f" % [cx + cos(ang) * rx, cy + sin(ang) * ry])
			var pstr := " ".join(pts)
			var h := _hash2(posmod(c, cols), posmod(r, rows), 419)
			if honeycomb_outline:
				var fill_c := "#00ff00" if h > 0.80 else "none"
				var fill_op := ' fill-opacity="0.35"' if h > 0.80 else ""
				s += '<polygon points="%s" fill="%s"%s stroke="#ff0000" stroke-width="2.4"/>' % [pstr, fill_c, fill_op]
			else:
				var fc := "#00ff00" if h > 0.78 else ("#ff0000" if h > 0.34 else "#0000ff")
				s += '<polygon points="%s" fill="%s" stroke="#0000ff" stroke-width="1.6"/>' % [pstr, fc]
	return s


## Pixelated digital military camo (MM-14 / MARPAT inspired, multi-scale crisp squares).
static func _build_digital_camo(sz: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	var g_coarse := 12
	var g_fine := 24
	for y in range(sz):
		var v := float(y) * inv
		var cy := posmod(int(floor(v * float(g_coarse))), g_coarse)
		var fy := posmod(int(floor(v * float(g_fine))), g_fine)
		for x in range(sz):
			var u := float(x) * inv
			var cx := posmod(int(floor(u * float(g_coarse))), g_coarse)
			var fx := posmod(int(floor(u * float(g_fine))), g_fine)
			var n_big := _hash2(cx, cy, 701)
			var n_med := _hash2(fx, fy, 733)
			var n_mix := n_big * 0.64 + n_med * 0.36
			var r_v := 0
			var g_v := 0
			if n_mix > 0.67:
				g_v = 255 # accent pixel cluster
			elif n_mix > 0.38:
				r_v = 255 # secondary pixel cluster
			var di := (y * sz + x) * 4
			bytes[di] = r_v
			bytes[di + 1] = g_v
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


## Organic seamless military camouflage (Forest / Desert / Arctic).
static func _build_organic_camo(sz: int, seed_val: int, base_per: int,
		t_sec: float, t_acc: float, warp_amp: float) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv
		for x in range(sz):
			var u := float(x) * inv
			var wx := _fbm_tileable(u, v, base_per, 2, seed_val + 17) - 0.5
			var wy := _fbm_tileable(u, v, base_per, 2, seed_val + 59) - 0.5
			var n1 := _fbm_tileable(u + wx * warp_amp, v + wy * warp_amp, base_per, 3, seed_val)
			var n2 := _fbm_tileable(u - wy * warp_amp * 0.7, v + wx * warp_amp * 0.7, base_per * 2, 2, seed_val + 113)
			# Crisp anti-aliased military paint edges
			var sec_w := _smoothstep(t_sec - 0.028, t_sec + 0.028, n1)
			var acc_w := _smoothstep(t_acc - 0.028, t_acc + 0.028, n1 * 0.58 + n2 * 0.42)
			var di := (y * sz + x) * 4
			bytes[di] = int(clampf(sec_w * 255.0, 0.0, 255.0))
			bytes[di + 1] = int(clampf(acc_w * 255.0, 0.0, 255.0))
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


## Sharp angular splinter / urban dazzle camo.
static func _build_urban_camo(sz: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	var grid := 5
	var px_arr := PackedFloat32Array()
	var py_arr := PackedFloat32Array()
	var cls_arr := PackedInt32Array()
	px_arr.resize(grid * grid)
	py_arr.resize(grid * grid)
	cls_arr.resize(grid * grid)
	for gy in range(grid):
		for gx in range(grid):
			var idx := gy * grid + gx
			px_arr[idx] = float(gx) + 0.15 + _hash2(gx, gy, 811) * 0.70
			py_arr[idx] = float(gy) + 0.15 + _hash2(gx, gy, 839) * 0.70
			var r := _hash2(gx, gy, 863)
			cls_arr[idx] = 2 if r > 0.70 else (1 if r > 0.34 else 0)

	for y in range(sz):
		var py := float(y) * inv * float(grid)
		var igy := int(floor(py))
		for x in range(sz):
			var px := float(x) * inv * float(grid)
			var igx := int(floor(px))
			var best_d := 99.0
			var best_c := 0
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var nx := posmod(igx + ox, grid)
					var ny := posmod(igy + oy, grid)
					var idx := ny * grid + nx
					var dx := px - (px_arr[idx] + float(igx + ox - nx))
					var dy := py - (py_arr[idx] + float(igy + oy - ny))
					# Manhattan-skewed metric gives sharp angular splinter facets
					var d := absf(dx * 0.9 + dy * 0.35) + absf(dy * 1.15 - dx * 0.25)
					if d < best_d:
						best_d = d
						best_c = cls_arr[idx]
			var di := (y * sz + x) * 4
			bytes[di] = 255 if best_c == 1 else 0
			bytes[di + 1] = 255 if best_c == 2 else 0
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


## Smooth front-to-back 3-stop automotive gradient.
static func _build_gradient_mask(sz: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv
		# Smooth cyclic blend so it tiles cleanly at arbitrary scale/offset
		var wave := 0.5 - 0.5 * cos(v * TAU)
		var sec_w := _smoothstep(0.12, 0.72, wave)
		var acc_w := _smoothstep(0.56, 0.96, wave)
		var r_b := int(clampf(sec_w * 255.0, 0.0, 255.0))
		var g_b := int(clampf(acc_w * 255.0, 0.0, 255.0))
		for x in range(sz):
			var di := (y * sz + x) * 4
			bytes[di] = r_b
			bytes[di + 1] = g_b
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


## Flowing liquid-marble / aerodynamic ribbon abstract pattern.
static func _build_abstract_mask(sz: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv
		for x in range(sz):
			var u := float(x) * inv
			var w1 := _fbm_tileable(u, v, 4, 3, 503)
			var w2 := _fbm_tileable(u + w1 * 0.45, v - w1 * 0.45, 4, 3, 547)
			var band := 0.5 + 0.5 * sin((u * 2.0 + v * 1.0 + w2 * 2.6) * TAU)
			var sec_w := _smoothstep(0.36, 0.52, band)
			var acc_w := _smoothstep(0.76, 0.86, band) * _smoothstep(0.25, 0.65, w1)
			var di := (y * sz + x) * 4
			bytes[di] = int(clampf(sec_w * 255.0, 0.0, 255.0))
			bytes[di + 1] = int(clampf(acc_w * 255.0, 0.0, 255.0))
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


## Crisp elevation contour map (Topographic Lines).
static func _build_topographic_mask(sz: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(sz * sz * 4)
	var inv := 1.0 / float(sz)
	var levels := 9.0
	for y in range(sz):
		var v := float(y) * inv
		for x in range(sz):
			var u := float(x) * inv
			var h := _fbm_tileable(u, v, 4, 3, 619)
			var scaled := h * levels
			var frac: float = scaled - floorf(scaled)
			var dist := minf(frac, 1.0 - frac)
			var line_w := 1.0 - _smoothstep(0.035, 0.095, dist)
			# Every 3rd contour line is an emphasized accent index contour
			var band_idx := int(floor(scaled))
			var is_index := (posmod(band_idx, 3) == 0)
			var sec_w := line_w if not is_index else 0.0
			var acc_w := line_w if is_index else 0.0
			var di := (y * sz + x) * 4
			bytes[di] = int(clampf(sec_w * 255.0, 0.0, 255.0))
			bytes[di + 1] = int(clampf(acc_w * 255.0, 0.0, 255.0))
			bytes[di + 2] = 255
			bytes[di + 3] = 255
	return Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)


static func _hash2(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0


static func _smooth_value_noise(u: float, v: float, period: int, seed_val: int) -> float:
	var fx := u * float(period)
	var fy := v * float(period)
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var x0 := posmod(ix, period)
	var x1 := posmod(ix + 1, period)
	var y0 := posmod(iy, period)
	var y1 := posmod(iy + 1, period)
	var a := _hash2(x0, y0, seed_val)
	var b := _hash2(x1, y0, seed_val)
	var c := _hash2(x0, y1, seed_val)
	var d := _hash2(x1, y1, seed_val)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


static func _fbm_tileable(u: float, v: float, base_period: int, octaves: int, seed_val: int) -> float:
	var sum := 0.0
	var amp := 0.5
	var norm := 0.0
	var per := base_period
	for o in range(octaves):
		sum += _smooth_value_noise(u, v, per, seed_val + o * 37) * amp
		norm += amp
		amp *= 0.5
		per *= 2
	return sum / maxf(norm, 0.0001)


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
