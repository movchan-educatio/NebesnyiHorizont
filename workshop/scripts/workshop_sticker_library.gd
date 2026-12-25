class_name WorkshopStickerLibrary
extends RefCounted

## Original 15-Category Vector Sticker Library for DRONE WORKSHOP (Section 9).
## Pure FPV Freestyle & Motorsport styling — zero flags, national emblems, or military symbols.
## Categories:
##   Freestyle, Racing, Numbers, Typography, Geometric, Stripes, Street & Acro,
##   Technical, Warning, Animals, Skulls, Cyberpunk, Minimal, Original Brands, Custom Text.
##
## All graphic stickers are 100% original SVG vector artwork rendered via Godot's native
## ThorVG rasterizer with `fix_alpha_edges()` (zero dark/white fringe halos) and mipmaps.

const CATEGORY_ORDER: Array[String] = [
	"freestyle",
	"racing",
	"numbers",
	"typography",
	"geometric",
	"stripes",
	"street",
	"technical",
	"warning",
	"animals",
	"skulls",
	"cyberpunk",
	"minimal",
	"brands",
	"custom_text",
]

const CATEGORY_LABELS := {
	"freestyle": {"ua": "Фрістайл", "en": "Freestyle"},
	"racing": {"ua": "Гонки", "en": "Racing"},
	"numbers": {"ua": "Номери", "en": "Numbers"},
	"typography": {"ua": "Типографіка", "en": "Typography"},
	"geometric": {"ua": "Геометрія", "en": "Geometric"},
	"stripes": {"ua": "Смуги", "en": "Stripes"},
	"street": {"ua": "Стріт / Акро", "en": "Street & Acro"},
	"technical": {"ua": "Технічні", "en": "Technical"},
	"warning": {"ua": "Попередження", "en": "Warning"},
	"animals": {"ua": "Тварини", "en": "Animals"},
	"skulls": {"ua": "Черепи", "en": "Skulls"},
	"cyberpunk": {"ua": "Кіберпанк", "en": "Cyberpunk"},
	"minimal": {"ua": "Мінімал", "en": "Minimal"},
	"brands": {"ua": "Бренди", "en": "Original Brands"},
	"custom_text": {"ua": "Власний текст", "en": "Custom Text"},
}

## Safe migration map for any older saved configs that referenced removed flags/symbols.
const LEGACY_ID_MAP := {
	"flag_ua": "fs_powerloop",
	"flag_trident": "fs_goggles",
	"flag_ua_pixel": "fs_sticks",
	"flag_checkered": "racing_gate",
	"racing_chevron": "racing_apex",
	"racing_checkered": "racing_gate",
	"tac_shield": "street_drip",
	"tac_compass": "street_flip",
	"tac_crosshair": "street_dive",
	"tac_radar": "fs_propwash",
	"tac_wings": "street_wings",
}

static var _catalog: Dictionary = {}      # id -> Dictionary
static var _order: Array[String] = []
static var _image_cache: Dictionary = {}  # "id:sz" -> Image
static var _tex_cache: Dictionary = {}    # "id:sz" -> ImageTexture


static func get_category_label(cat_id: String, english: bool = false) -> String:
	var m: Dictionary = CATEGORY_LABELS.get(cat_id, {})
	if m.is_empty():
		return cat_id.capitalize()
	return str(m["en" if english else "ua"])


static func get_all_stickers() -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	for sid in _order:
		out.append(_catalog[sid] as Dictionary)
	return out


static func get_stickers_by_category(cat_id: String) -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	for sid in _order:
		var d := _catalog[sid] as Dictionary
		if str(d["category"]) == cat_id:
			out.append(d)
	return out


static func normalize_sticker_id(sticker_id: String) -> String:
	_ensure_catalog()
	var sid := sticker_id.strip_edges()
	if LEGACY_ID_MAP.has(sid):
		sid = str(LEGACY_ID_MAP[sid])
	if _catalog.has(sid):
		return sid
	return _order[0] if not _order.is_empty() else "fs_powerloop"


static func get_sticker_meta(sticker_id: String) -> Dictionary:
	_ensure_catalog()
	var sid := normalize_sticker_id(sticker_id)
	return _catalog[sid] as Dictionary


static func has_sticker(sticker_id: String) -> bool:
	_ensure_catalog()
	return _catalog.has(sticker_id)


static func get_sticker_aspect(sticker_id: String) -> float:
	var m := get_sticker_meta(sticker_id)
	return float(m.get("aspect", 1.0))


static func get_sticker_image(sticker_id: String, quality_level: int = 1) -> Image:
	_ensure_catalog()
	var m := get_sticker_meta(sticker_id)
	var sid := str(m["id"])
	var base_sz := 128 if quality_level <= 0 else 256
	var key := "%s:%d" % [sid, base_sz]
	if _image_cache.has(key):
		return _image_cache[key] as Image

	var aspect := float(m.get("aspect", 1.0))
	var w := int(roundf(float(base_sz) * maxf(aspect, 1.0)))
	var h := int(roundf(float(base_sz) / maxf(1.0 / maxf(aspect, 0.2), 1.0)))
	if aspect > 1.01:
		w = base_sz
		h = maxi(64, int(roundf(float(base_sz) / aspect)))
	else:
		w = base_sz
		h = base_sz

	var vb: String = str(m.get("viewbox", "0 0 100 100"))
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s">%s</svg>' % [
		w, h, vb, str(m["svg"])
	]
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		push_warning("WorkshopStickerLibrary: invalid SVG for " + sid)
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(1.0, 1.0, 1.0, 0.0))
	img.fix_alpha_edges()
	_image_cache[key] = img
	return img


static func get_sticker_texture(sticker_id: String, quality_level: int = 1) -> ImageTexture:
	_ensure_catalog()
	var m := get_sticker_meta(sticker_id)
	var sid := str(m["id"])
	var base_sz := 128 if quality_level <= 0 else 256
	var key := "%s:%d" % [sid, base_sz]
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var img := get_sticker_image(sid, quality_level).duplicate() as Image
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func clear_ui_caches() -> void:
	_tex_cache.clear()
	_image_cache.clear()


static func clear_cache() -> void:
	_image_cache.clear()
	_tex_cache.clear()


static func _reg(id: String, cat: String, ua: String, en: String, svg: String,
		tintable: bool = false, default_col: String = "#F5F7F8",
		aspect: float = 1.0, viewbox: String = "0 0 100 100") -> void:
	_catalog[id] = {
		"id": id,
		"category": cat,
		"ua": ua,
		"en": en,
		"svg": svg,
		"tintable": tintable,
		"default_color": default_col,
		"aspect": aspect,
		"viewbox": viewbox,
	}
	_order.append(id)


## Crisp vector 7-segment-inspired bold motorsport digit paths (0-9) inside x=0..38, y=14..86.
static func _digit_svg(d: String, ox: float, fill: String) -> String:
	var p := ""
	match d:
		"0":
			p = 'M6 0 H34 L40 6 V66 L34 72 H6 L0 66 V6 Z M13 12 V60 H27 V12 Z'
		"1":
			p = 'M16 0 H30 V72 H16 V16 L6 22 V10 Z'
		"2":
			p = 'M2 0 H34 L40 6 V34 L34 40 H14 V60 H40 V72 H0 V36 L6 30 H26 V12 H2 Z'
		"4":
			p = 'M0 0 H14 V30 H26 V0 H40 V72 H26 V42 H6 L0 36 Z'
		"7":
			p = 'M0 0 H40 V12 L22 72 H7 L25 12 H0 Z'
		"8":
			p = 'M6 0 H34 L40 6 V31 L35 36 L40 41 V66 L34 72 H6 L0 66 V41 L5 36 L0 31 V6 Z M13 11 V30 H27 V11 Z M13 42 V61 H27 V42 Z'
		"9":
			p = 'M6 0 H34 L40 6 V66 L34 72 H4 V60 H26 V42 H6 L0 36 V6 Z M13 12 V30 H27 V12 Z'
	return '<path fill="%s" fill-rule="evenodd" transform="translate(%.1f,14) skewX(-8)" d="%s"/>' % [fill, ox, p]


static func _make_number_svg(d1: String, d2: String) -> String:
	return (
		'<polygon fill="#101318" fill-opacity="0.72" points="10,8 96,8 88,92 2,92"/>' +
		'<polygon fill="none" stroke="#ffffff" stroke-width="3" points="10,8 96,8 88,92 2,92"/>' +
		_digit_svg(d1, 14.0, "#ffffff") +
		_digit_svg(d2, 54.0, "#ffffff")
	)


static func _ensure_catalog() -> void:
	if not _catalog.is_empty():
		return

	# --------------------------------------------------------- 1. FREESTYLE (100% FPV Freestyle Culture!)
	_reg("fs_powerloop", "freestyle", "Паверлуп", "Power Loop",
		'<circle cx="50" cy="50" r="38" fill="#101318" stroke="#ffe100" stroke-width="5"/>' +
		'<path fill="none" stroke="#f5f7f8" stroke-width="6" stroke-linecap="round" d="M26 66 C14 42 32 16 56 20 C80 24 84 56 62 72"/>' +
		'<polygon fill="#ffe100" points="58,76 76,72 64,58"/>' +
		'<path fill="#ff671d" d="M40 44 H60 L54 56 H46 Z"/>' +
		'<circle cx="38" cy="42" r="5" fill="#36d9ff"/><circle cx="62" cy="42" r="5" fill="#36d9ff"/>',
		false, "#FFE100")

	_reg("fs_goggles", "freestyle", "FPV-окуляри", "FPV Goggles",
		'<rect x="10" y="28" width="180" height="54" rx="18" fill="#101318" stroke="#f5f7f8" stroke-width="5"/>' +
		'<rect x="24" y="38" width="62" height="34" rx="9" fill="#ffe100"/>' +
		'<rect x="114" y="38" width="62" height="34" rx="9" fill="#ffe100"/>' +
		'<polygon fill="#ffffff" fill-opacity="0.65" points="32,42 54,42 40,68 28,68"/>' +
		'<polygon fill="#ffffff" fill-opacity="0.65" points="122,42 144,42 130,68 118,68"/>' +
		'<rect x="86" y="48" width="28" height="14" rx="4" fill="#25282d"/>' +
		'<line x1="158" y1="28" x2="174" y2="8" stroke="#f5f7f8" stroke-width="5" stroke-linecap="round"/>' +
		'<circle cx="176" cy="8" r="7" fill="#ff671d"/>',
		false, "#FFE100", 2.0, "0 0 200 100")

	_reg("fs_sticks", "freestyle", "Стіки Acro", "Acro Gimbals",
		'<rect x="8" y="14" width="184" height="72" rx="14" fill="#101318" stroke="#f5f7f8" stroke-width="4"/>' +
		'<circle cx="56" cy="50" r="24" fill="none" stroke="#929ead" stroke-width="4"/>' +
		'<circle cx="144" cy="50" r="24" fill="none" stroke="#929ead" stroke-width="4"/>' +
		'<circle cx="48" cy="40" r="9" fill="#ffe100"/><circle cx="154" cy="44" r="9" fill="#ff671d"/>' +
		'<path fill="none" stroke="#ffe100" stroke-width="3.5" stroke-linecap="round" d="M56 50 L48 40 M144 50 L154 44"/>' +
		'<rect x="90" y="24" width="20" height="8" rx="3" fill="#36d9ff"/>' +
		'<rect x="90" y="68" width="20" height="8" rx="3" fill="#55d890"/>',
		false, "#FFE100", 2.0, "0 0 200 100")

	_reg("fs_drip_tag", "freestyle", "Фрістайл-тег", "Freestyle Drip",
		'<path fill="#ffffff" d="M12 30 C24 14 76 14 88 30 C94 40 90 56 80 60 V78 C80 84 72 84 72 78 V62 H62 V88 C62 94 52 94 52 88 V62 H40 V74 C40 80 32 80 32 74 V60 C16 58 6 42 12 30 Z"/>' +
		'<polygon fill="#101318" points="52,24 38,48 49,48 45,64 62,40 51,40"/>',
		true, "#B7FF21")

	_reg("fs_mattyflip", "freestyle", "Матті-фліп", "Matty Flip",
		'<path fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" d="M18 68 C10 26 52 8 78 30 C94 44 88 78 58 84 C42 87 30 80 24 72"/>' +
		'<polygon fill="#ffffff" points="16,54 32,70 12,76"/>' +
		'<polygon fill="#ffffff" points="50,34 55,46 68,46 58,54 62,66 50,58 38,66 42,54 32,46 45,46"/>',
		true, "#00E5FF")

	_reg("fs_propwash", "freestyle", "Вихор гвинтів", "Propwash Vortex",
		'<circle cx="50" cy="50" r="10" fill="#ffffff"/>' +
		'<path fill="#ffffff" d="M50 38 C46 12 72 6 84 22 C70 22 62 30 58 40 Z"/>' +
		'<path fill="#ffffff" d="M60 56 C84 62 84 88 64 92 C68 78 64 68 56 60 Z"/>' +
		'<path fill="#ffffff" d="M40 56 C24 76 4 64 12 44 C20 56 30 58 40 52 Z"/>',
		true, "#FF671D")

	# --------------------------------------------------------- 2. RACING
	_reg("racing_apex", "racing", "Стріла Apex", "Apex Velocity",
		'<path fill="#101318" d="M8 62 L50 18 L92 62 L80 74 L50 42 L20 74 Z"/>' +
		'<path fill="#ffffff" d="M12 61 L50 22 L88 61 L80 69 L50 38 L20 69 Z"/>' +
		'<path fill="#ff671d" d="M22 80 L50 52 L78 80 L70 88 L50 68 L30 88 Z"/>',
		false, "#FF671D")

	_reg("racing_gate", "racing", "Аероворота", "FPV Air Gate",
		'<path fill="none" stroke="#101318" stroke-width="14" stroke-linecap="round" d="M16 86 V46 C16 20 84 20 84 46 V86"/>' +
		'<path fill="none" stroke="#ffe100" stroke-width="8" stroke-linecap="round" d="M16 86 V46 C16 20 84 20 84 46 V86"/>' +
		'<path fill="none" stroke="#ff671d" stroke-width="5" stroke-dasharray="10 8" stroke-linecap="round" d="M28 84 V48 C28 32 72 32 72 48 V84"/>' +
		'<polygon fill="#f5f7f8" points="50,44 64,62 55,62 55,84 45,84 45,62 36,62"/>',
		false, "#FFE100")

	_reg("racing_wing", "racing", "Аерокрило", "Aero Speed Wing",
		'<path fill="#ffffff" d="M6 26 H94 L82 40 H26 L18 52 H74 L62 66 H16 L8 78 H54 L44 88 H2 Z"/>',
		true, "#FF671D", 1.8, "0 0 100 100")

	_reg("racing_turbo", "racing", "Турбо-імпульс", "Turbo Crest",
		'<circle cx="50" cy="50" r="42" fill="#101318" stroke="#ff671d" stroke-width="5"/>' +
		'<path fill="#f5f7f8" d="M50 14 A36 36 0 0 1 86 50 H68 A18 18 0 0 0 50 32 Z"/>' +
		'<path fill="#ff671d" d="M50 86 A36 36 0 0 1 14 50 H32 A18 18 0 0 0 50 68 Z"/>' +
		'<polygon fill="#ffca28" points="54,26 36,54 49,54 45,76 66,46 52,46"/>',
		false, "#FF671D")

	# --------------------------------------------------------- 2. NUMBERS
	_reg("num_01", "numbers", "Номер 01", "Number 01", _make_number_svg("0", "1"), true, "#F5F7F8")
	_reg("num_07", "numbers", "Номер 07", "Number 07", _make_number_svg("0", "7"), true, "#FFCA28")
	_reg("num_24", "numbers", "Номер 24", "Number 24", _make_number_svg("2", "4"), true, "#F5F7F8")
	_reg("num_42", "numbers", "Номер 42", "Number 42", _make_number_svg("4", "2"), true, "#36D9FF")
	_reg("num_77", "numbers", "Номер 77", "Number 77", _make_number_svg("7", "7"), true, "#FF671D")
	_reg("num_88", "numbers", "Номер 88", "Number 88", _make_number_svg("8", "8"), true, "#F5F7F8")
	_reg("num_99", "numbers", "Номер 99", "Number 99", _make_number_svg("9", "9"), true, "#D92332")

	# --------------------------------------------------------- 3. TYPOGRAPHY (pure SVG vector glyphs!)
	_reg("typo_fpv", "typography", "Напис FPV", "FPV Vector Badge",
		'<polygon fill="#101318" points="6,14 196,14 186,86 0,86"/>' +
		'<polygon fill="none" stroke="#36d9ff" stroke-width="4" points="6,14 196,14 186,86 0,86"/>' +
		# F
		'<path fill="#ffffff" d="M22 26 H64 V37 H35 V47 H58 V58 H35 V74 H22 Z"/>' +
		# P
		'<path fill="#ffffff" fill-rule="evenodd" d="M74 26 H112 L118 32 V50 L112 56 H87 V74 H74 Z M87 37 V46 H105 V37 Z"/>' +
		# V
		'<path fill="#36d9ff" d="M126 26 H140 L152 60 L164 26 H178 L159 74 H145 Z"/>',
		false, "#36D9FF", 2.0, "0 0 200 100")

	_reg("typo_pro", "typography", "Напис PRO", "PRO Motorsport",
		'<polygon fill="#d92332" points="10,16 194,16 184,84 4,84"/>' +
		'<path fill="#ffffff" fill-rule="evenodd" d="M24 28 H60 L66 34 V50 L60 56 H37 V72 H24 Z M37 38 V46 H53 V38 Z"/>' +
		'<path fill="#ffffff" fill-rule="evenodd" d="M76 28 H114 L120 34 V49 L112 55 L122 72 H107 L98 56 H89 V72 H76 Z M89 38 V47 H106 V38 Z"/>' +
		'<path fill="#ffffff" fill-rule="evenodd" d="M136 28 H168 L174 34 V66 L168 72 H136 L130 66 V34 Z M143 38 V62 H161 V38 Z"/>',
		false, "#D92332", 2.0, "0 0 200 100")

	_reg("typo_apex", "typography", "Напис APEX", "APEX Vector",
		'<path fill="#ffffff" fill-rule="evenodd" d="M8 74 L24 24 H38 L54 74 H41 L38 62 H24 L21 74 Z M26 52 H36 L31 35 Z"/>' +
		'<path fill="#ffffff" fill-rule="evenodd" d="M60 24 H94 L100 30 V48 L94 54 H72 V74 H60 Z M72 34 V44 H88 V34 Z"/>' +
		'<path fill="#ffffff" d="M108 24 H146 V35 H120 V44 H142 V54 H120 V63 H146 V74 H108 Z"/>' +
		'<path fill="#ff671d" d="M154 24 H168 L176 41 L184 24 H198 L183 49 L198 74 H184 L176 57 L168 74 H154 L169 49 Z"/>',
		true, "#F5F7F8", 2.0, "0 0 200 100")

	_reg("typo_turbo", "typography", "Напис V-MAX", "V-MAX Vector",
		'<rect x="4" y="18" width="192" height="64" rx="8" fill="#101318" stroke="#ffca28" stroke-width="4"/>' +
		'<path fill="#ffca28" d="M18 30 H32 L42 60 L52 30 H66 L49 72 H35 Z"/>' +
		'<rect x="68" y="47" width="14" height="8" fill="#ff671d"/>' +
		'<path fill="#ffffff" d="M88 30 H100 L110 52 L120 30 H132 V72 H120 V46 L112 63 H108 L100 46 V72 H88 Z"/>' +
		'<path fill="#ffffff" d="M140 72 L152 30 H164 L176 72 H164 L161 61 H153 L150 72 Z M155 52 H159 L157 41 Z"/>',
		false, "#FFCA28", 2.0, "0 0 200 100")

	_reg("typo_gt", "typography", "Знак GT-R", "GT-R Emblem",
		'<polygon fill="#101318" points="14,12 94,12 86,88 6,88"/>' +
		'<polygon fill="none" stroke="#ffffff" stroke-width="3.5" points="14,12 94,12 86,88 6,88"/>' +
		'<path fill="#ffffff" d="M22 26 H48 V36 H32 V64 H40 V52 H34 V43 H50 V74 H22 Z"/>' +
		'<path fill="#d92332" d="M56 26 H86 V36 H76 V74 H65 V36 H56 Z"/>',
		false, "#D92332")

	# --------------------------------------------------------- 4. GEOMETRIC
	_reg("geo_hex", "geometric", "Гексагон-емблема", "Hexagon Core",
		'<polygon fill="none" stroke="#ffffff" stroke-width="6" points="50,6 88,28 88,72 50,94 12,72 12,28"/>' +
		'<polygon fill="#ffffff" points="50,24 72,37 72,63 50,76 28,63 28,37"/>' +
		'<polygon fill="#101318" points="50,36 62,43 62,57 50,64 38,57 38,43"/>',
		true, "#36D9FF")

	_reg("geo_prism", "geometric", "Діамант-призма", "Diamond Prism",
		'<polygon fill="#ffffff" points="50,6 92,50 50,94 8,50"/>' +
		'<polygon fill="#101318" points="50,22 76,50 50,78 24,50"/>' +
		'<polygon fill="#ffffff" points="50,34 64,50 50,66 36,50"/>',
		true, "#F5F7F8")

	_reg("geo_delta", "geometric", "Дельта-крило", "Delta Wing",
		'<polygon fill="#ffffff" points="50,8 94,86 64,86 50,60 36,86 6,86"/>' +
		'<polygon fill="#101318" points="50,30 62,54 38,54"/>',
		true, "#FF671D")

	_reg("geo_target", "geometric", "Концентричний знак", "Orbital Rings",
		'<circle cx="50" cy="50" r="42" fill="none" stroke="#ffffff" stroke-width="6"/>' +
		'<circle cx="50" cy="50" r="26" fill="none" stroke="#ffffff" stroke-width="5" stroke-dasharray="16 8"/>' +
		'<circle cx="50" cy="50" r="10" fill="#ffffff"/>',
		true, "#00E5FF")

	_reg("geo_shard", "geometric", "Осколки", "Poly Shards",
		'<polygon fill="#ffffff" points="10,20 62,8 48,46 16,42"/>' +
		'<polygon fill="#ffffff" fill-opacity="0.72" points="54,48 92,28 84,82 44,68"/>' +
		'<polygon fill="#ffffff" points="14,54 44,62 28,92"/>',
		true, "#B7FF21")

	# --------------------------------------------------------- 5. STRIPES
	_reg("stripe_twin", "stripes", "Подвійна смуга", "Twin Speed Stripe",
		'<rect x="6" y="18" width="188" height="22" fill="#ffffff"/>' +
		'<rect x="6" y="48" width="188" height="10" fill="#ffffff"/>' +
		'<rect x="6" y="66" width="188" height="16" fill="#ffffff" fill-opacity="0.72"/>',
		true, "#FF671D", 2.0, "0 0 200 100")

	_reg("stripe_hazard", "stripes", "Смуга небезпеки", "Hazard Bar",
		'<rect x="4" y="18" width="192" height="64" fill="#101318"/>' +
		'<g fill="#ffca28">' +
		'<polygon points="10,22 36,22 20,78 4,78"/>' +
		'<polygon points="54,22 80,22 64,78 38,78"/>' +
		'<polygon points="98,22 124,22 108,78 82,78"/>' +
		'<polygon points="142,22 168,22 152,78 126,78"/>' +
		'<polygon points="184,22 196,22 196,78 170,78"/>' +
		'</g>',
		false, "#FFCA28", 2.0, "0 0 200 100")

	_reg("stripe_slash", "stripes", "Три штрихи", "Triple Racing Slash",
		'<polygon fill="#ffffff" points="28,12 56,12 32,88 4,88"/>' +
		'<polygon fill="#ffffff" points="72,12 100,12 76,88 48,88"/>' +
		'<polygon fill="#ffffff" points="116,12 144,12 120,88 92,88"/>',
		true, "#D92332", 1.6, "0 0 150 100")

	_reg("stripe_bracket", "stripes", "Кутова рамка", "Corner Brackets",
		'<path fill="none" stroke="#ffffff" stroke-width="9" d="M8 38 V10 H38 M62 10 H92 V38 M92 62 V90 H62 M38 90 H8 V62"/>',
		true, "#36D9FF")

	# --------------------------------------------------------- 7. STREET & ACRO (Pure Freestyle)
	_reg("street_bolt", "street", "Іскра дрифту", "Drift Spark",
		'<polygon fill="#101318" points="58,6 22,56 46,56 36,94 78,42 54,42"/>' +
		'<polygon fill="#ffe100" points="56,12 28,53 49,53 41,86 72,45 52,45"/>' +
		'<polygon fill="#ff671d" points="55,20 36,49 50,49 46,72 64,47 52,47"/>',
		false, "#FFE100")

	_reg("street_spray", "street", "Спрей-зірка", "Spray Burst",
		'<polygon fill="#ffffff" points="50,6 58,34 86,20 68,44 94,54 66,60 78,88 54,70 46,94 40,66 14,76 32,54 8,40 36,38 26,14 46,32"/>' +
		'<circle cx="50" cy="50" r="14" fill="#101318"/>' +
		'<circle cx="50" cy="50" r="6" fill="#ffffff"/>',
		true, "#FF2E91")

	_reg("street_flip", "street", "Вектор фліпу", "Flip Vector",
		'<path fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" d="M22 44 A30 30 0 1 1 56 80"/>' +
		'<polygon fill="#ffffff" points="16,56 12,32 34,42"/>' +
		'<path fill="none" stroke="#ffffff" stroke-width="5" stroke-dasharray="8 6" d="M50 28 V72 M28 50 H72"/>',
		true, "#B7FF21")

	_reg("street_dive", "street", "Ворота пікірування", "Dive Line",
		'<path fill="none" stroke="#101318" stroke-width="11" d="M16 18 L50 86 L84 18"/>' +
		'<path fill="none" stroke="#36d9ff" stroke-width="6" d="M16 18 L50 86 L84 18"/>' +
		'<path fill="none" stroke="#ffe100" stroke-width="4" d="M32 18 L50 56 L68 18"/>' +
		'<circle cx="50" cy="84" r="6" fill="#ff671d"/>',
		false, "#36D9FF")

	_reg("street_drip", "street", "Стріт-корона", "Freestyle Crown",
		'<polygon fill="#101318" stroke="#ffe100" stroke-width="4" points="12,78 8,30 32,50 50,18 68,50 92,30 88,78"/>' +
		'<polygon fill="#ffe100" points="18,72 15,39 34,55 50,27 66,55 85,39 82,72"/>' +
		'<rect x="16" y="76" width="68" height="10" rx="3" fill="#ff671d"/>',
		false, "#FFE100")

	_reg("street_wings", "street", "Крила фрістайлу", "Freestyle Wings",
		'<polygon fill="#ffffff" points="100,28 118,50 100,72 82,50"/>' +
		'<path fill="#ffffff" d="M78 36 H14 L26 48 H74 Z M72 52 H28 L40 64 H68 Z M66 68 H46 L54 78 H64 Z"/>' +
		'<path fill="#ffffff" d="M122 36 H186 L174 48 H126 Z M128 52 H172 L160 64 H132 Z M134 68 H154 L146 78 H136 Z"/>',
		true, "#FFE100", 2.0, "0 0 200 100")

	# --------------------------------------------------------- 7. TECHNICAL
	_reg("tech_barcode", "technical", "Штрихкод-мітка", "Spec Barcode",
		'<rect x="6" y="14" width="188" height="72" rx="4" fill="#101318" stroke="#ffffff" stroke-width="3"/>' +
		'<g fill="#ffffff">' +
		'<rect x="18" y="24" width="6" height="44"/><rect x="28" y="24" width="3" height="44"/>' +
		'<rect x="36" y="24" width="9" height="44"/><rect x="50" y="24" width="4" height="44"/>' +
		'<rect x="60" y="24" width="8" height="44"/><rect x="74" y="24" width="3" height="44"/>' +
		'<rect x="82" y="24" width="12" height="44"/><rect x="100" y="24" width="5" height="44"/>' +
		'<rect x="110" y="24" width="3" height="44"/><rect x="118" y="24" width="9" height="44"/>' +
		'<rect x="132" y="24" width="4" height="44"/><rect x="142" y="24" width="10" height="44"/>' +
		'<rect x="158" y="24" width="4" height="44"/><rect x="168" y="24" width="7" height="44"/>' +
		'<rect x="179" y="24" width="4" height="44"/>' +
		'</g>' +
		'<rect x="18" y="73" width="66" height="5" fill="#36d9ff"/>' +
		'<rect x="136" y="73" width="47" height="5" fill="#ff8135"/>',
		false, "#F5F7F8", 2.0, "0 0 200 100")

	_reg("tech_cg_mark", "technical", "Центр мас (CG)", "Center of Gravity",
		'<circle cx="50" cy="50" r="36" fill="none" stroke="#ffffff" stroke-width="5"/>' +
		'<path fill="#ffffff" d="M50 14 A36 36 0 0 1 86 50 H50 Z"/>' +
		'<path fill="#ffffff" d="M50 86 A36 36 0 0 1 14 50 H50 Z"/>' +
		'<path stroke="#ffffff" stroke-width="4" d="M50 2 V14 M50 86 V98 M2 50 H14 M86 50 H98"/>',
		true, "#FFCA28")

	_reg("tech_grid", "technical", "Телеметрія", "Telemetry Scale",
		'<rect x="6" y="20" width="188" height="60" fill="none" stroke="#ffffff" stroke-width="3.5"/>' +
		'<path fill="none" stroke="#ffffff" stroke-width="3" d="M22 20 V42 M42 20 V34 M62 20 V42 M82 20 V34 M102 20 V48 M122 20 V34 M142 20 V42 M162 20 V34 M182 20 V42"/>' +
		'<path fill="none" stroke="#36d9ff" stroke-width="4" d="M16 66 L48 56 L78 68 L114 44 L148 62 L184 50"/>',
		true, "#36D9FF", 2.0, "0 0 200 100")

	_reg("tech_serial", "technical", "Технічна бирка", "Airframe Spec Plate",
		'<polygon fill="#101318" stroke="#f5f7f8" stroke-width="3.5" points="14,14 194,14 194,74 180,86 6,86 6,26"/>' +
		'<rect x="18" y="26" width="28" height="46" fill="#ff8135"/>' +
		'<rect x="56" y="28" width="120" height="9" fill="#f5f7f8"/>' +
		'<rect x="56" y="45" width="84" height="7" fill="#929ead"/>' +
		'<rect x="56" y="60" width="104" height="7" fill="#36d9ff"/>',
		false, "#FF8135", 2.0, "0 0 200 100")

	# --------------------------------------------------------- 8. WARNING
	_reg("warn_prop", "warning", "Обережно гвинти!", "Caution Propellers",
		'<polygon fill="#ffca28" stroke="#101318" stroke-width="6" stroke-linejoin="round" points="50,8 94,88 6,88"/>' +
		'<circle cx="50" cy="60" r="8" fill="#101318"/>' +
		'<path fill="#101318" d="M50 52 C44 36 58 30 56 48 Z M57 63 C72 60 76 74 58 68 Z M43 63 C28 60 24 74 42 68 Z"/>',
		false, "#FFCA28")

	_reg("warn_hv", "warning", "Висока напруга", "High Voltage",
		'<polygon fill="#ffca28" stroke="#101318" stroke-width="6" stroke-linejoin="round" points="50,8 94,88 6,88"/>' +
		'<polygon fill="#101318" points="54,28 36,60 49,60 44,82 66,52 53,52"/>',
		false, "#FFCA28")

	_reg("warn_lipo", "warning", "Увага LiPo 6S", "LiPo Caution",
		'<rect x="6" y="14" width="188" height="72" rx="8" fill="#d92332" stroke="#f5f7f8" stroke-width="4"/>' +
		'<polygon fill="#ffca28" points="44,24 26,56 40,56 36,78 58,46 44,46"/>' +
		'<rect x="74" y="28" width="104" height="14" rx="2" fill="#f5f7f8"/>' +
		'<rect x="74" y="50" width="76" height="10" rx="2" fill="#ffca28"/>' +
		'<rect x="74" y="66" width="94" height="6" rx="2" fill="#f5f7f8" fill-opacity="0.7"/>',
		false, "#D92332", 2.0, "0 0 200 100")

	_reg("warn_triangle", "warning", "Знак уваги", "Danger Exclamation",
		'<polygon fill="#d92332" stroke="#f5f7f8" stroke-width="5" stroke-linejoin="round" points="50,8 94,88 6,88"/>' +
		'<rect x="44" y="34" width="12" height="30" rx="3" fill="#ffffff"/>' +
		'<circle cx="50" cy="75" r="6.5" fill="#ffffff"/>',
		false, "#D92332")

	# --------------------------------------------------------- 9. ANIMALS
	_reg("ani_falcon", "animals", "Сокіл", "Falcon Crest",
		'<path fill="#101318" stroke="#f5f7f8" stroke-width="3.5" d="M12 22 L46 30 L68 12 L90 22 L76 42 L88 54 L60 66 L48 88 L28 66 L10 50 L24 42 Z"/>' +
		'<path fill="#36d9ff" d="M22 28 L46 34 L66 19 L80 25 L68 41 L56 48 L34 46 Z"/>' +
		'<path fill="#f5f7f8" d="M54 34 L72 28 L66 38 Z"/>' +
		'<polygon fill="#ffca28" points="72,28 88,24 76,38"/>',
		false, "#36D9FF")

	_reg("ani_wolf", "animals", "Кібер-вовк", "Cyber Wolf",
		'<polygon fill="#101318" stroke="#f5f7f8" stroke-width="3" points="16,12 38,34 50,28 62,34 84,12 90,52 72,78 50,92 28,78 10,52"/>' +
		'<polygon fill="#89939d" points="22,22 38,38 50,34 62,38 78,22 82,50 66,72 50,84 34,72 18,50"/>' +
		'<polygon fill="#101318" points="32,48 44,54 36,60"/><polygon fill="#101318" points="68,48 56,54 64,60"/>' +
		'<polygon fill="#00e5ff" points="34,50 42,54 37,57"/><polygon fill="#00e5ff" points="66,50 58,54 63,57"/>' +
		'<polygon fill="#101318" points="44,70 56,70 50,79"/>',
		false, "#00E5FF")

	_reg("ani_hornet", "animals", "Шершень", "Wasp / Hornet",
		'<ellipse cx="50" cy="54" rx="20" ry="30" fill="#ffca28" stroke="#101318" stroke-width="4"/>' +
		'<path fill="#101318" d="M32 46 H68 V54 H32 Z M34 62 H66 V70 H34 Z M44 82 L50 96 L56 82 Z"/>' +
		'<path fill="#f5f7f8" fill-opacity="0.88" stroke="#101318" stroke-width="3" d="M34 38 L6 16 L18 48 Z M66 38 L94 16 L82 48 Z"/>' +
		'<circle cx="50" cy="24" r="12" fill="#101318"/>' +
		'<circle cx="45" cy="23" r="3" fill="#ff5b17"/><circle cx="55" cy="23" r="3" fill="#ff5b17"/>',
		false, "#FFCA28")

	_reg("ani_viper", "animals", "Ікла гадюки", "Viper Fangs",
		'<path fill="#101318" stroke="#b7ff21" stroke-width="4" d="M10 22 L50 34 L90 22 L84 64 L66 86 L50 76 L34 86 L16 64 Z"/>' +
		'<path fill="#b7ff21" d="M18 32 L50 42 L82 32 L76 58 L64 74 L50 66 L36 74 L24 58 Z"/>' +
		'<polygon fill="#ffffff" points="26,38 40,44 35,70"/><polygon fill="#ffffff" points="74,38 60,44 65,70"/>',
		false, "#B7FF21")

	_reg("ani_hawk", "animals", "Силует яструба", "Hawk Silhouette",
		'<path fill="#ffffff" d="M50 18 L60 32 L96 22 L76 48 L90 56 L62 60 L56 88 L50 76 L44 88 L38 60 L10 56 L24 48 L4 22 L40 32 Z"/>',
		true, "#F5F7F8")

	# --------------------------------------------------------- 10. SKULLS
	_reg("skull_pilot", "skulls", "Череп-пілот FPV", "FPV Goggle Skull",
		'<path fill="#f5f7f8" stroke="#101318" stroke-width="4" d="M22 46 C22 20 34 10 50 10 C66 10 78 20 78 46 C78 60 72 68 68 72 V88 H32 V72 C28 68 22 60 22 46 Z"/>' +
		# FPV Goggles over eyes!
		'<rect x="18" y="34" width="64" height="22" rx="7" fill="#101318" stroke="#ff671d" stroke-width="3"/>' +
		'<rect x="24" y="39" width="22" height="12" rx="3" fill="#36d9ff"/>' +
		'<rect x="54" y="39" width="22" height="12" rx="3" fill="#36d9ff"/>' +
		'<polygon fill="#101318" points="50,58 45,68 55,68"/>' +
		'<path stroke="#101318" stroke-width="3.5" d="M40 74 V88 M50 74 V88 M60 74 V88"/>',
		false, "#36D9FF")

	_reg("skull_cyber", "skulls", "Кібер-череп", "Mecha Skull",
		'<polygon fill="#101318" stroke="#00e5ff" stroke-width="4" points="30,10 70,10 84,32 80,62 66,86 34,86 20,62 16,32"/>' +
		'<polygon fill="#00e5ff" points="28,38 45,42 42,54 26,50"/>' +
		'<polygon fill="#ff2e91" points="72,38 55,42 58,54 74,50"/>' +
		'<polygon fill="#f5f7f8" points="50,54 45,65 55,65"/>' +
		'<rect x="36" y="72" width="6" height="12" fill="#f5f7f8"/><rect x="47" y="72" width="6" height="12" fill="#f5f7f8"/><rect x="58" y="72" width="6" height="12" fill="#f5f7f8"/>',
		false, "#00E5FF")

	_reg("skull_wings", "skulls", "Крилатий череп", "Winged Skull",
		'<path fill="#ffffff" d="M62 34 H12 L24 48 H64 Z M66 52 H24 L36 66 H68 Z"/>' +
		'<path fill="#ffffff" d="M138 34 H188 L176 48 H136 Z M134 52 H176 L164 66 H132 Z"/>' +
		'<circle cx="100" cy="46" r="24" fill="#ffffff"/>' +
		'<rect x="86" y="60" width="28" height="20" rx="4" fill="#ffffff"/>' +
		'<circle cx="91" cy="45" r="6" fill="#101318"/><circle cx="109" cy="45" r="6" fill="#101318"/>' +
		'<polygon fill="#101318" points="100,52 96,60 104,60"/>',
		true, "#F5F7F8", 2.0, "0 0 200 100")

	_reg("skull_bolt", "skulls", "Череп-блискавка", "Voltage Skull",
		'<path fill="#ffffff" d="M24 44 C24 20 36 12 50 12 C64 12 76 20 76 44 C76 58 68 68 64 72 V86 H36 V72 C32 68 24 58 24 44 Z"/>' +
		'<circle cx="38" cy="44" r="7" fill="#101318"/><circle cx="62" cy="44" r="7" fill="#101318"/>' +
		'<polygon fill="#ffca28" points="54,18 42,46 51,46 47,68 61,40 52,40"/>',
		false, "#FFCA28")

	# --------------------------------------------------------- 11. CYBERPUNK
	_reg("cyber_core", "cyberpunk", "Ядро матриці", "Circuit Core",
		'<polygon fill="#101318" stroke="#00e5ff" stroke-width="4" points="50,8 88,29 88,71 50,92 12,71 12,29"/>' +
		'<polygon fill="none" stroke="#ff2e91" stroke-width="3.5" points="50,22 74,36 74,64 50,78 26,64 26,36"/>' +
		'<circle cx="50" cy="50" r="10" fill="#00e5ff"/>' +
		'<path stroke="#00e5ff" stroke-width="3" d="M50 8 V22 M50 78 V92 M12 29 L26 36 M88 71 L74 64"/>',
		false, "#00E5FF")

	_reg("cyber_sun", "cyberpunk", "Синтвейв-сонце", "Synthwave Horizon",
		'<circle cx="50" cy="50" r="40" fill="#ff2e91"/>' +
		'<path fill="#ffca28" d="M10 50 A40 40 0 0 1 90 50 Z"/>' +
		'<g fill="#101318">' +
		'<rect x="8" y="54" width="84" height="4"/><rect x="8" y="63" width="84" height="5"/>' +
		'<rect x="12" y="73" width="76" height="6"/><rect x="20" y="83" width="60" height="6"/>' +
		'</g>',
		false, "#FF2E91")

	_reg("cyber_glitch", "cyberpunk", "Глітч-знак", "Glitch Emblem",
		'<polygon fill="#ff2e91" points="16,24 88,24 80,46 8,46"/>' +
		'<polygon fill="#00e5ff" points="22,30 94,30 86,52 14,52"/>' +
		'<polygon fill="#f5f7f8" points="19,27 91,27 83,49 11,49"/>' +
		'<rect x="14" y="58" width="54" height="10" fill="#00e5ff"/>' +
		'<rect x="34" y="74" width="52" height="10" fill="#ff2e91"/>',
		false, "#00E5FF")

	_reg("cyber_pulse", "cyberpunk", "Імпульс даних", "Data Pulse",
		'<path fill="none" stroke="#983dff" stroke-width="10" stroke-linejoin="round" d="M6 52 H44 L62 18 L82 82 L102 36 L122 64 L138 52 H194"/>' +
		'<path fill="none" stroke="#00e5ff" stroke-width="4" stroke-linejoin="round" d="M6 52 H44 L62 18 L82 82 L102 36 L122 64 L138 52 H194"/>' +
		'<circle cx="62" cy="18" r="6" fill="#ff2e91"/><circle cx="102" cy="36" r="6" fill="#b7ff21"/>',
		false, "#00E5FF", 2.0, "0 0 200 100")

	# --------------------------------------------------------- 12. MINIMAL
	_reg("min_ring", "minimal", "Кільце", "Minimal Ring",
		'<circle cx="50" cy="50" r="38" fill="none" stroke="#ffffff" stroke-width="7"/>' +
		'<circle cx="50" cy="50" r="9" fill="#ffffff"/>',
		true, "#F5F7F8")

	_reg("min_cross", "minimal", "Тонкий хрест", "Precision Cross",
		'<path fill="#ffffff" d="M44 10 H56 V44 H90 V56 H56 V90 H44 V56 H10 V44 H44 Z"/>',
		true, "#F5F7F8")

	_reg("min_horizon", "minimal", "Горизонт", "Horizon Line",
		'<path fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round" d="M8 50 H36 L50 36 L64 50 H92"/>' +
		'<circle cx="50" cy="64" r="5" fill="#ffffff"/>',
		true, "#36D9FF")

	_reg("min_wing", "minimal", "Мінімал-крило", "Minimal Aero Mark",
		'<path fill="#ffffff" d="M12 68 L50 22 L88 68 L76 68 L50 37 L24 68 Z"/>' +
		'<rect x="34" y="72" width="32" height="6" rx="3" fill="#ffffff"/>',
		true, "#F5F7F8")

	# --------------------------------------------------------- 14. ORIGINAL BRANDS (100% Fictional Freestyle Brands!)
	_reg("brand_volt", "brands", "VOLT FPV", "VOLT FPV",
		'<polygon fill="#101318" stroke="#36d9ff" stroke-width="4" points="12,14 194,14 184,86 4,86"/>' +
		'<polygon fill="#ffca28" points="38,24 20,56 34,56 28,78 52,44 38,44"/>' +
		# V O L T
		'<path fill="#ffffff" d="M62 28 H74 L82 60 L90 28 H102 L88 72 H76 Z"/>' +
		'<path fill="#ffffff" fill-rule="evenodd" d="M110 28 H134 L138 34 V66 L134 72 H110 L106 66 V34 Z M116 38 V62 H128 V38 Z"/>' +
		'<path fill="#36d9ff" d="M146 28 H157 V61 H174 V72 H146 Z"/>' +
		'<path fill="#36d9ff" d="M168 28 H186 V38 H181 V52 H171 V38 H168 Z"/>',
		false, "#36D9FF", 2.0, "0 0 200 100")

	_reg("brand_sokil", "brands", "SOKIL AERO", "SOKIL AERO",
		'<rect x="6" y="14" width="188" height="72" rx="10" fill="#101318" stroke="#ff8135" stroke-width="4"/>' +
		'<path fill="#ff8135" d="M22 66 L44 26 L68 38 L46 50 L62 66 Z"/>' +
		'<rect x="80" y="30" width="96" height="14" rx="2" fill="#f5f7f8"/>' +
		'<rect x="80" y="52" width="68" height="8" rx="2" fill="#ff8135"/>' +
		'<rect x="80" y="66" width="84" height="5" rx="2" fill="#929ead"/>',
		false, "#FF8135", 2.0, "0 0 200 100")

	_reg("brand_apex_carbon", "brands", "APEX CARBON", "APEX CARBON",
		'<polygon fill="#16191d" stroke="#c7aa72" stroke-width="4" points="16,14 192,14 180,86 6,86"/>' +
		'<polygon fill="#c7aa72" points="28,72 48,26 68,72 56,72 48,50 40,72"/>' +
		'<rect x="78" y="30" width="94" height="12" fill="#f5f7f8"/>' +
		'<rect x="78" y="50" width="72" height="10" fill="#c7aa72"/>' +
		'<rect x="78" y="66" width="88" height="5" fill="#626c76"/>',
		false, "#C7AA72", 2.0, "0 0 200 100")

	_reg("brand_kinetic", "brands", "KINETIC LAB", "KINETIC LAB",
		'<rect x="6" y="14" width="188" height="72" rx="6" fill="#101318" stroke="#55d890" stroke-width="4"/>' +
		'<path fill="#55d890" d="M24 26 H36 V46 L54 26 H68 L48 50 L68 74 H54 L36 54 V74 H24 Z"/>' +
		'<rect x="80" y="28" width="100" height="14" fill="#f5f7f8"/>' +
		'<rect x="80" y="50" width="54" height="10" fill="#55d890"/>' +
		'<circle cx="152" cy="55" r="7" fill="#36d9ff"/><circle cx="172" cy="55" r="7" fill="#55d890"/>',
		false, "#55D890", 2.0, "0 0 200 100")

	_reg("brand_nova", "brands", "NOVA PROP", "NOVA PROP",
		'<circle cx="50" cy="50" r="42" fill="#101318" stroke="#d92332" stroke-width="5"/>' +
		'<path fill="#f5f7f8" d="M50 16 C64 26 60 44 50 50 C40 44 36 26 50 16 Z"/>' +
		'<path fill="#d92332" d="M80 68 C64 74 52 62 50 50 C62 46 76 54 80 68 Z"/>' +
		'<path fill="#f5f7f8" d="M20 68 C24 54 38 46 50 50 C48 62 36 74 20 68 Z"/>' +
		'<circle cx="50" cy="50" r="9" fill="#ffca28"/>',
		false, "#D92332")
