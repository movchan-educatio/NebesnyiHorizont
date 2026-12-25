class_name WorkshopPalette
extends RefCounted

## Professional FPV Drone Workshop color palette (Section 7 of DRONE_WORKSHOP_PLAN.md).
## Contains 6 curated categories (46 exact calibrated swatches), HEX/RGB/HSV utilities,
## clipboard copy/paste with headless fallback, and persistent Recent / Favorite swatches.

const PREFS_PATH := "user://config_G3/workshop_palette_prefs.json"
const MAX_RECENT := 12
const MAX_FAVORITES := 24

const CATEGORY_ORDER: Array[String] = [
	"NEUTRAL", "RACING", "TACTICAL", "NEON", "PREMIUM", "PASTEL"
]

const CATEGORY_META := {
	"NEUTRAL": {"ua": "Нейтральні", "en": "Neutral"},
	"RACING": {"ua": "Спорт", "en": "Racing"},
	"TACTICAL": {"ua": "Тактичні", "en": "Tactical"},
	"NEON": {"ua": "Неон", "en": "Neon"},
	"PREMIUM": {"ua": "Преміум", "en": "Premium"},
	"PASTEL": {"ua": "Пастельні", "en": "Pastel"},
}

const SWATCHES := {
	"NEUTRAL": [
		{"id": "carbon_black", "name_en": "Carbon Black", "name_ua": "Карбоновий чорний", "hex": "#16191D"},
		{"id": "graphite_black", "name_en": "Graphite Black", "name_ua": "Графітовий чорний", "hex": "#25282D"},
		{"id": "gunmetal", "name_en": "Gunmetal", "name_ua": "Збройова сталь", "hex": "#343B43"},
		{"id": "titanium_grey", "name_en": "Titanium Grey", "name_ua": "Титановий сірий", "hex": "#626C76"},
		{"id": "steel_grey", "name_en": "Steel Grey", "name_ua": "Сталевий сірий", "hex": "#89939D"},
		{"id": "silver", "name_en": "Silver", "name_ua": "Сріблястий", "hex": "#B9C2CA"},
		{"id": "pearl_white", "name_en": "Pearl White", "name_ua": "Перлинний білий", "hex": "#E9E9E5"},
		{"id": "arctic_white", "name_en": "Arctic White", "name_ua": "Арктичний білий", "hex": "#F5F7F8"},
	],
	"RACING": [
		{"id": "racing_red", "name_en": "Racing Red", "name_ua": "Гоночний червоний", "hex": "#D92332"},
		{"id": "crimson", "name_en": "Crimson", "name_ua": "Карміновий", "hex": "#A8102A"},
		{"id": "blood_orange", "name_en": "Blood Orange", "name_ua": "Криваво-оранжевий", "hex": "#F04423"},
		{"id": "competition_orange", "name_en": "Competition Orange", "name_ua": "Спортивний оранжевий", "hex": "#FF671D"},
		{"id": "sun_yellow", "name_en": "Sun Yellow", "name_ua": "Сонячно-жовтий", "hex": "#FFCA28"},
		{"id": "racing_blue", "name_en": "Racing Blue", "name_ua": "Гоночний синій", "hex": "#1556D8"},
		{"id": "electric_blue", "name_en": "Electric Blue", "name_ua": "Електричний синій", "hex": "#168AFF"},
		{"id": "emerald_green", "name_en": "Emerald Green", "name_ua": "Смарагдовий", "hex": "#08A66C"},
	],
	"TACTICAL": [
		{"id": "olive_drab", "name_en": "Olive Drab", "name_ua": "Олива (Olive Drab)", "hex": "#555D3D"},
		{"id": "army_green", "name_en": "Army Green", "name_ua": "Армійський зелений", "hex": "#454F3B"},
		{"id": "ranger_green", "name_en": "Ranger Green", "name_ua": "Рейнджер зелений", "hex": "#495449"},
		{"id": "forest_green", "name_en": "Forest Green", "name_ua": "Лісовий зелений", "hex": "#254438"},
		{"id": "desert_sand", "name_en": "Desert Sand", "name_ua": "Пустельний пісок", "hex": "#C2AB83"},
		{"id": "coyote_brown", "name_en": "Coyote Brown", "name_ua": "Койот коричневий", "hex": "#8C7353"},
		{"id": "khaki", "name_en": "Khaki", "name_ua": "Хакі", "hex": "#A39976"},
		{"id": "flat_dark_earth", "name_en": "Flat Dark Earth", "name_ua": "Темна земля (FDE)", "hex": "#967B59"},
		{"id": "urban_grey", "name_en": "Urban Grey", "name_ua": "Міський сірий", "hex": "#5D6468"},
		{"id": "night_black", "name_en": "Night Black", "name_ua": "Нічний чорний", "hex": "#171B20"},
	],
	"NEON": [
		{"id": "neon_lime", "name_en": "Neon Lime", "name_ua": "Неоновий лайм", "hex": "#B7FF21"},
		{"id": "acid_green", "name_en": "Acid Green", "name_ua": "Кислотно-зелений", "hex": "#42F568"},
		{"id": "electric_cyan", "name_en": "Electric Cyan", "name_ua": "Електричний ціан", "hex": "#00E5FF"},
		{"id": "cyber_purple", "name_en": "Cyber Purple", "name_ua": "Кібер-фіолетовий", "hex": "#983DFF"},
		{"id": "hot_pink", "name_en": "Hot Pink", "name_ua": "Яскраво-рожевий", "hex": "#FF2E91"},
		{"id": "neon_orange", "name_en": "Neon Orange", "name_ua": "Неоновий оранжевий", "hex": "#FF5B17"},
		{"id": "volt_yellow", "name_en": "Volt Yellow", "name_ua": "Вольт-жовтий", "hex": "#E8FF26"},
	],
	"PREMIUM": [
		{"id": "midnight_blue", "name_en": "Midnight Blue", "name_ua": "Опівнічний синій", "hex": "#112844"},
		{"id": "british_green", "name_en": "British Green", "name_ua": "Британський зелений", "hex": "#123F32"},
		{"id": "burgundy", "name_en": "Burgundy", "name_ua": "Бургунді", "hex": "#631C32"},
		{"id": "champagne_gold", "name_en": "Champagne Gold", "name_ua": "Золото шампань", "hex": "#C7AA72"},
		{"id": "rose_gold", "name_en": "Rose Gold", "name_ua": "Рожеве золото", "hex": "#BC8179"},
		{"id": "copper", "name_en": "Copper", "name_ua": "Мідь", "hex": "#B66B43"},
		{"id": "bronze", "name_en": "Bronze", "name_ua": "Бронза", "hex": "#8A653D"},
		{"id": "deep_purple", "name_en": "Deep Purple", "name_ua": "Глибокий пурпур", "hex": "#42265F"},
	],
	"PASTEL": [
		{"id": "mint", "name_en": "Mint", "name_ua": "М'ята", "hex": "#8EDBC6"},
		{"id": "ice_blue", "name_en": "Ice Blue", "name_ua": "Крижаний блакитний", "hex": "#A2CFE8"},
		{"id": "lavender", "name_en": "Lavender", "name_ua": "Лаванда", "hex": "#B7A5DF"},
		{"id": "peach", "name_en": "Peach", "name_ua": "Персиковий", "hex": "#F3AC8A"},
		{"id": "soft_pink", "name_en": "Soft Pink", "name_ua": "Ніжно-рожевий", "hex": "#E8A6BD"},
	],
}

# Curated pearlescent secondary-shift quick picks
const PEARL_SHIFTS: Array[Dictionary] = [
	{"name_en": "Cyan Shift", "name_ua": "Ціан", "hex": "#00E5FF"},
	{"name_en": "Violet Shift", "name_ua": "Фіолет", "hex": "#983DFF"},
	{"name_en": "Gold Shift", "name_ua": "Золото", "hex": "#FFD26A"},
	{"name_en": "Magenta Shift", "name_ua": "Маджента", "hex": "#FF2E91"},
	{"name_en": "Emerald Shift", "name_ua": "Смарагд", "hex": "#2EF0A5"},
	{"name_en": "Ice Silver", "name_ua": "Крига", "hex": "#D8ECFF"},
]

static var _prefs_loaded: bool = false
static var _recent_hexes: Array[String] = []
static var _favorite_hexes: Array[String] = []
static var _internal_clipboard_hex: String = ""


static func get_category_label(cat_id: String, english: bool = false) -> String:
	var meta: Dictionary = CATEGORY_META.get(cat_id, {})
	if meta.is_empty():
		return cat_id.capitalize()
	return str(meta["en" if english else "ua"])


static func get_category_swatches(cat_id: String) -> Array:
	return SWATCHES.get(cat_id, [])


static func get_all_swatches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cat_id in CATEGORY_ORDER:
		for item in SWATCHES[cat_id]:
			var copy: Dictionary = (item as Dictionary).duplicate()
			copy["category"] = cat_id
			out.append(copy)
	return out


static func get_swatch_name(swatch: Dictionary, english: bool = false) -> String:
	return str(swatch.get("name_en" if english else "name_ua", swatch.get("hex", "")))


static func find_name_for_hex(hex_str: String, english: bool = false) -> String:
	var norm := normalize_hex(hex_str)
	if norm.is_empty():
		return ""
	for cat_id in CATEGORY_ORDER:
		for item in SWATCHES[cat_id]:
			var d := item as Dictionary
			if normalize_hex(str(d.get("hex", ""))) == norm:
				return get_swatch_name(d, english)
	return norm


static func normalize_hex(raw: String) -> String:
	var s := raw.strip_edges().to_upper()
	if s.begins_with("#"):
		s = s.substr(1)
	if s.begins_with("0X"):
		s = s.substr(2)
	if s.length() == 3:
		s = "%s%s%s%s%s%s" % [s[0], s[0], s[1], s[1], s[2], s[2]]
	elif s.length() == 8:
		s = s.substr(0, 6)
	if s.length() != 6:
		return ""
	for i in range(6):
		var c := s.unicode_at(i)
		var is_digit := (c >= 48 and c <= 57)
		var is_af := (c >= 65 and c <= 70)
		if not (is_digit or is_af):
			return ""
	return "#" + s


static func is_valid_hex(raw: String) -> bool:
	return not normalize_hex(raw).is_empty()


static func parse_hex(raw: String, fallback: Color = Color("F5F7F8")) -> Color:
	var norm := normalize_hex(raw)
	if norm.is_empty():
		return fallback
	return Color.html(norm)


static func to_hex(color: Color) -> String:
	var r := clampi(int(roundf(color.r * 255.0)), 0, 255)
	var g := clampi(int(roundf(color.g * 255.0)), 0, 255)
	var b := clampi(int(roundf(color.b * 255.0)), 0, 255)
	return "#%02X%02X%02X" % [r, g, b]


# ----------------------------------------------------------------- Clipboard
static func copy_color(color: Color) -> String:
	var hex_str := to_hex(color)
	_internal_clipboard_hex = hex_str
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(hex_str)
	return hex_str


static func paste_color_hex() -> String:
	if DisplayServer.get_name() != "headless":
		var clip := DisplayServer.clipboard_get().strip_edges()
		var norm := normalize_hex(clip)
		if not norm.is_empty():
			return norm
	return _internal_clipboard_hex


# ----------------------------------------------------------------- Recent & Favorites
static func _ensure_prefs_loaded() -> void:
	if _prefs_loaded:
		return
	_prefs_loaded = true
	_recent_hexes.clear()
	_favorite_hexes.clear()
	if not FileAccess.file_exists(PREFS_PATH):
		return
	var f := FileAccess.open(PREFS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d := parsed as Dictionary
	var rec: Variant = d.get("recent", [])
	if rec is Array:
		for v in rec:
			var h := normalize_hex(str(v))
			if not h.is_empty() and not _recent_hexes.has(h) and _recent_hexes.size() < MAX_RECENT:
				_recent_hexes.append(h)
	var fav: Variant = d.get("favorites", [])
	if fav is Array:
		for v in fav:
			var h := normalize_hex(str(v))
			if not h.is_empty() and not _favorite_hexes.has(h) and _favorite_hexes.size() < MAX_FAVORITES:
				_favorite_hexes.append(h)


static func _save_prefs() -> void:
	var dir_path := PREFS_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var payload := {
		"version": 1,
		"recent": _recent_hexes,
		"favorites": _favorite_hexes,
	}
	var f := FileAccess.open(PREFS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "\t"))
		f.close()


static func get_recent_colors() -> Array[String]:
	_ensure_prefs_loaded()
	return _recent_hexes.duplicate()


static func record_recent_color(color: Color) -> void:
	_ensure_prefs_loaded()
	var h := to_hex(color)
	var idx := _recent_hexes.find(h)
	if idx == 0:
		return
	if idx > 0:
		_recent_hexes.remove_at(idx)
	_recent_hexes.push_front(h)
	while _recent_hexes.size() > MAX_RECENT:
		_recent_hexes.pop_back()
	_save_prefs()


static func get_favorite_colors() -> Array[String]:
	_ensure_prefs_loaded()
	return _favorite_hexes.duplicate()


static func is_favorite_color(color: Color) -> bool:
	_ensure_prefs_loaded()
	return _favorite_hexes.has(to_hex(color))


static func toggle_favorite_color(color: Color) -> bool:
	_ensure_prefs_loaded()
	var h := to_hex(color)
	var idx := _favorite_hexes.find(h)
	var added := false
	if idx >= 0:
		_favorite_hexes.remove_at(idx)
		added = false
	else:
		_favorite_hexes.push_front(h)
		while _favorite_hexes.size() > MAX_FAVORITES:
			_favorite_hexes.pop_back()
		added = true
	_save_prefs()
	return added


static func reload_prefs_from_disk() -> void:
	_prefs_loaded = false
	_ensure_prefs_loaded()
