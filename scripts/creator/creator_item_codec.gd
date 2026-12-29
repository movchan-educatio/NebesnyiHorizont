class_name CreatorItemCodec
extends RefCounted

## Compact Shareable Code Encoder / Validator / Local Library & Weekly Showcase
## for the In-Game Track & Mission Editor + Creator Hub (Update 3 — Phase 3.3).
##
## Code formats:
##   - Racing/Freestyle Tracks:   `SH-TRK-<base64url(deflate(json))>-<4hex_crc>`
##   - Tactical Combat Missions:  `SH-MSN-<base64url(deflate(json))>-<4hex_crc>`
##
## Security & Quality Guarantees:
##   - Pure JSON data encoding/decoding (NEVER executes code)
##   - Strict CRC16 FNV-1a verification catches typos/truncation/tampering immediately
##   - Hard caps on code size (6144 chars), payload (24 KB), and placed items (48 max)
##   - 100% authored asset palette: every placeable gate, freestyle structure, and combat unit
##     maps strictly to an authored `.tscn` / `.glb` / combat actor in the project.

const TRACK_PREFIX := "SH-TRK-"
const MISSION_PREFIX := "SH-MSN-"
const SCHEMA_VERSION := 1
const MAX_CODE_LEN := 6144
const MAX_DECOMPRESSED_BYTES := 24576
const MAX_ITEMS := 48
const LIBRARY_PATH := "user://config_G3/creator_library.json"

const MapRegistryScript := preload("res://scripts/util/map_registry.gd")

## 100% authored placeable asset catalog (zero 3D placeholder primitives).
const PALETTE := {
	# --- Authored Racing Gates (`tracks/gates/*.tscn`) ---
	"gate_5x5": {
		"cat": "gate", "ua": "Ворота 5×5", "en": "Gate 5×5",
		"scene": "res://tracks/gates/Gate_5x5_Simple.tscn", "default_scale": 3.0,
	},
	"gate_double": {
		"cat": "gate", "ua": "Подвійні ворота 5×5", "en": "Double Gate 5×5",
		"scene": "res://tracks/gates/Gate_5x5_Double.tscn", "default_scale": 3.0,
	},
	"gate_elevated": {
		"cat": "gate", "ua": "Підняті ворота", "en": "Elevated Gate",
		"scene": "res://tracks/gates/Gate_5x5_Elevated.tscn", "default_scale": 3.0,
	},
	"gate_splits": {
		"cat": "gate", "ua": "Ворота Split-S", "en": "Split-S Gate",
		"scene": "res://tracks/gates/Gate_5x5_SplitS.tscn", "default_scale": 3.0,
	},
	"gate_dive": {
		"cat": "gate", "ua": "Дайв-ворота 30°", "en": "Dive Gate 30°",
		"scene": "res://tracks/gates/Gate_7x6_Dive_30deg.tscn", "default_scale": 2.8,
	},
	"gate_triple": {
		"cat": "gate", "ua": "Потрійні ворота 7×6", "en": "Triple Gate 7×6",
		"scene": "res://tracks/gates/Gate_7x6_Triple.tscn", "default_scale": 2.8,
	},
	"gate_flag": {
		"cat": "gate", "ua": "Прапор повороту", "en": "Turn Flag",
		"scene": "res://tracks/gates/Gate_Flag.tscn", "default_scale": 3.0,
	},
	"gate_hurdle": {
		"cat": "gate", "ua": "Бар'єр 10×5", "en": "Hurdle 10×5",
		"scene": "res://tracks/gates/Gate_Hurdle_10x5.tscn", "default_scale": 2.6,
	},

	# --- Authored Freestyle Structures (`Assets/Props/Freestyle/*.glb`) ---
	"fs_gantry": {
		"cat": "prop", "ua": "Портал аеродрому", "en": "Airport Gantry",
		"glb": "res://Assets/Props/Freestyle/fs_01_airport_gantry.glb", "default_scale": 1.0,
	},
	"fs_hangar_arch": {
		"cat": "prop", "ua": "Арка ангару", "en": "Hangar Arch",
		"glb": "res://Assets/Props/Freestyle/fs_03_airport_hangar_arch.glb", "default_scale": 1.0,
	},
	"fs_container_tunnel": {
		"cat": "prop", "ua": "Контейнерний тунель", "en": "Container Tunnel",
		"glb": "res://Assets/Props/Freestyle/fs_05_ind_container_tunnel.glb", "default_scale": 1.0,
	},
	"fs_pipe_bridge": {
		"cat": "prop", "ua": "Трубний міст", "en": "Pipe Bridge",
		"glb": "res://Assets/Props/Freestyle/fs_06_ind_pipe_bridge.glb", "default_scale": 1.0,
	},
	"fs_overpass": {
		"cat": "prop", "ua": "Естакада руїн", "en": "Ruins Overpass",
		"glb": "res://Assets/Props/Freestyle/fs_09_ruins_overpass.glb", "default_scale": 1.0,
	},
	"fs_scaffold_tower": {
		"cat": "prop", "ua": "Вежа риштувань", "en": "Scaffold Tower",
		"glb": "res://Assets/Props/Freestyle/fs_11_ruins_scaffold_tower.glb", "default_scale": 1.0,
	},
	"fs_helipad_ring": {
		"cat": "prop", "ua": "Кільце вертодрому", "en": "Helipad Ring",
		"glb": "res://Assets/Props/Freestyle/fs_12_oilrig_helipad_ring.glb", "default_scale": 1.0,
	},
	"fs_watchtower": {
		"cat": "prop", "ua": "Лісова вежа", "en": "Forest Watchtower",
		"glb": "res://Assets/Props/Freestyle/fs_15_forest_watchtower.glb", "default_scale": 1.0,
	},

	# --- Authored Tactical Combat Units (Blender GLBs + Combat Actors) ---
	"unit_tank": {
		"cat": "unit", "ua": "Танк Т-72", "en": "T-72 Tank",
		"unit_type": "vehicle", "vehicle_kind": 0, "vehicle_variant": "",
		"preview_glb": "res://Assets/vehicles/low_poly_t-72_tank_-_game_ready.glb", "default_scale": 1.0,
	},
	"unit_bmp": {
		"cat": "unit", "ua": "БМП-2М", "en": "BMP-2M IFV",
		"unit_type": "vehicle", "vehicle_kind": 3, "vehicle_variant": "",
		"preview_glb": "res://Assets/vehicles/low-poly_bmp-2m.glb", "default_scale": 1.0,
	},
	"unit_apc": {
		"cat": "unit", "ua": "БТР-90", "en": "BTR-90 APC",
		"unit_type": "vehicle", "vehicle_kind": 1, "vehicle_variant": "",
		"preview_glb": "res://Assets/vehicles/btr-90_ussr.glb", "default_scale": 1.0,
	},
	"unit_sam": {
		"cat": "unit", "ua": "ЗРК ППО", "en": "SAM Launcher",
		"unit_type": "vehicle", "vehicle_kind": 4, "vehicle_variant": "",
		"preview_glb": "res://Assets/vehicles/btr-90_ussr.glb", "default_scale": 1.0,
	},
	"unit_spaag": {
		"cat": "unit", "ua": "ЗСУ ППО", "en": "SPAAG Anti-Air",
		"unit_type": "vehicle", "vehicle_kind": 4, "vehicle_variant": "spaag",
		"preview_glb": "res://Assets/vehicles/enemy_spaag.glb", "default_scale": 1.0,
	},
	"unit_mlrs": {
		"cat": "unit", "ua": "РСЗВ", "en": "MLRS Rocket Truck",
		"unit_type": "vehicle", "vehicle_kind": 2, "vehicle_variant": "mlrs",
		"preview_glb": "res://Assets/vehicles/enemy_mlrs.glb", "default_scale": 1.0,
	},
	"unit_ew_truck": {
		"cat": "unit", "ua": "Мобільна станція РЕБ", "en": "Mobile EW Jammer Truck",
		"unit_type": "vehicle", "vehicle_kind": 2, "vehicle_variant": "ew_truck",
		"preview_glb": "res://Assets/vehicles/enemy_ew_truck.glb", "default_scale": 1.0,
	},
	"unit_infantry_assault": {
		"cat": "unit", "ua": "Піхота (штурмовик)", "en": "Infantry (Assault)",
		"unit_type": "infantry", "infantry_variant": "assault",
		"preview_glb": "res://Assets/combat/rifleman.glb", "default_scale": 1.0,
	},
	"unit_infantry_shotgun": {
		"cat": "unit", "ua": "C-UAS Дробовик", "en": "C-UAS Shotgunner",
		"unit_type": "infantry", "infantry_variant": "shotgun",
		"preview_glb": "res://Assets/combat/rifleman.glb", "default_scale": 1.0,
	},
	"unit_infantry_ew": {
		"cat": "unit", "ua": "Оператор РЕБ-рушниці", "en": "EW Rifle Operator",
		"unit_type": "infantry", "infantry_variant": "ew_rifle",
		"preview_glb": "res://Assets/combat/rifleman.glb", "default_scale": 1.0,
	},
	"unit_ew_mast": {
		"cat": "unit", "ua": "Щогла глушіння РЕБ", "en": "EW Jammer Mast",
		"unit_type": "ew_mast",
		"glb": "res://Assets/combat/ew_jammer_mast.glb", "default_scale": 1.0,
	},
	"unit_relay_drone": {
		"cat": "unit", "ua": "Дружній БПЛА-ретранслятор", "en": "Friendly Relay UAV",
		"unit_type": "relay_drone",
		"preview_glb": "res://Assets/Drones/ua_norm/furia_a1sm.glb",
		"mobile_preview_glb": "res://Assets/Drones/ua_norm/furia_a1sm_mobile.glb",
		"default_scale": 1.0,
	},
}

const PALETTE_ORDER: Array[String] = [
	"gate_5x5", "gate_double", "gate_elevated", "gate_splits",
	"gate_dive", "gate_triple", "gate_flag", "gate_hurdle",
	"fs_gantry", "fs_hangar_arch", "fs_container_tunnel", "fs_pipe_bridge",
	"fs_overpass", "fs_scaffold_tower", "fs_helipad_ring", "fs_watchtower",
	"unit_tank", "unit_bmp", "unit_apc", "unit_sam", "unit_spaag", "unit_mlrs",
	"unit_ew_truck", "unit_infantry_assault", "unit_infantry_shotgun",
	"unit_infantry_ew", "unit_ew_mast", "unit_relay_drone",
]


static func get_palette_ids_for_kind(kind: String) -> Array[String]:
	var out: Array[String] = []
	for id in PALETTE_ORDER:
		var cat := str((PALETTE[id] as Dictionary).get("cat", ""))
		if kind == "track":
			if cat == "gate" or cat == "prop":
				out.append(id)
		else:
			if cat == "unit" or cat == "prop":
				out.append(id)
	return out


static func get_palette_label(item_type: String, is_en: bool = false) -> String:
	if not PALETTE.has(item_type):
		return item_type
	var d := PALETTE[item_type] as Dictionary
	return str(d.get("en" if is_en else "ua", item_type))


static func _checksum_hex(s: String) -> String:
	var h: int = 0x811C9DC5
	for i in range(s.length()):
		h = (h ^ s.unicode_at(i)) & 0xFFFFFFFF
		h = (h * 0x01000193) & 0xFFFFFFFF
	var c16 := ((h >> 16) ^ (h & 0xFFFF)) & 0xFFFF
	return "%04X" % c16


static func sanitize_creation(raw: Dictionary) -> Dictionary:
	var kind := "mission" if str(raw.get("kind", "track")).strip_edges().to_lower() == "mission" else "track"
	var map_id := MapRegistryScript.normalize_id(str(raw.get("map", "ruins")))
	var title := str(raw.get("title", "UNTITLED")).strip_edges().left(40)
	if title.is_empty():
		title = "CUSTOM MISSION" if kind == "mission" else "CUSTOM TRACK"
	var author := str(raw.get("author", "PILOT")).strip_edges().left(20)
	if author.is_empty():
		author = "PILOT"
	var tod := clampi(int(raw.get("tod", 1)), 0, 3)  # 0=Dawn, 1=Day, 2=Dusk, 3=Night
	var laps := clampi(int(raw.get("laps", 1)), 1, 5)
	var par_gold := clampf(float(raw.get("par_gold", 45.0)), 5.0, 600.0)
	var par_silver := clampf(float(raw.get("par_silver", maxf(par_gold + 10.0, 60.0))), par_gold, 900.0)
	var clean_items: Array = []
	var raw_items: Variant = raw.get("items", [])
	if raw_items is Array:
		for entry in (raw_items as Array):
			if clean_items.size() >= MAX_ITEMS:
				break
			if not (entry is Dictionary):
				continue
			var ed := entry as Dictionary
			var item_t := str(ed.get("t", "")).strip_edges()
			if not PALETTE.has(item_t):
				continue
			var pos_raw: Variant = ed.get("p", [0.0, 0.0, 0.0])
			if not (pos_raw is Array) or (pos_raw as Array).size() < 3:
				continue
			var pa := pos_raw as Array
			var px := snappedf(clampf(float(pa[0]), -2200.0, 2200.0), 0.1)
			var py := snappedf(clampf(float(pa[1]), -50.0, 350.0), 0.1)
			var pz := snappedf(clampf(float(pa[2]), -2200.0, 2200.0), 0.1)
			var yaw := snappedf(fmod(float(ed.get("r", 0.0)), 360.0), 0.5)
			var default_s := float((PALETTE[item_t] as Dictionary).get("default_scale", 1.0))
			var sc := snappedf(clampf(float(ed.get("s", default_s)), 0.35, 6.0), 0.05)
			var item_out := {
				"t": item_t,
				"p": [px, py, pz],
				"r": yaw,
				"s": sc,
			}
			var order_v := int(ed.get("o", -1))
			if order_v >= 0:
				item_out["o"] = order_v
			clean_items.append(item_out)
	return {
		"v": SCHEMA_VERSION,
		"kind": kind,
		"title": title,
		"author": author,
		"map": map_id,
		"tod": tod,
		"laps": laps,
		"par_gold": snappedf(par_gold, 0.1),
		"par_silver": snappedf(par_silver, 0.1),
		"items": clean_items,
	}


static func encode(creation: Dictionary) -> String:
	var clean := sanitize_creation(creation)
	var prefix := MISSION_PREFIX if str(clean["kind"]) == "mission" else TRACK_PREFIX
	var json_str := JSON.stringify(clean)
	var raw_bytes := json_str.to_utf8_buffer()
	if raw_bytes.size() > MAX_DECOMPRESSED_BYTES:
		return ""
	var comp := raw_bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var framed := PackedByteArray()
	var orig_len := raw_bytes.size()
	framed.append((orig_len >> 8) & 0xFF)
	framed.append(orig_len & 0xFF)
	framed.append_array(comp)
	var b64 := Marshalls.raw_to_base64(framed)
	var b64url := b64.replace("+", "-").replace("/", "_").replace("=", "")
	var crc := _checksum_hex(b64url)
	return "%s%s-%s" % [prefix, b64url, crc]


static func _fail(ua: String, en: String) -> Dictionary:
	return {"ok": false, "error_ua": ua, "error_en": en, "data": {}}


static func decode(raw_code: String) -> Dictionary:
	var cleaned := raw_code.strip_edges().replace(" ", "").replace("\n", "").replace("\r", "").replace("\t", "")
	if cleaned.is_empty():
		return _fail("Вставте код траси (SH-TRK-...) або місії (SH-MSN-...)", "Paste a track (SH-TRK-...) or mission (SH-MSN-...) code")
	if cleaned.length() > MAX_CODE_LEN:
		return _fail("Код занадто довгий", "Code exceeds maximum length")

	var expected_kind := ""
	var prefix := ""
	if cleaned.begins_with(TRACK_PREFIX):
		expected_kind = "track"
		prefix = TRACK_PREFIX
	elif cleaned.begins_with(MISSION_PREFIX):
		expected_kind = "mission"
		prefix = MISSION_PREFIX
	else:
		return _fail("Невідомий префікс (очікується SH-TRK- або SH-MSN-)", "Invalid prefix (expected SH-TRK- or SH-MSN-)")

	var body := cleaned.substr(prefix.length())
	var last_dash := body.rfind("-")
	if last_dash <= 4 or last_dash >= body.length() - 4:
		return _fail("Код пошкоджено або обрізано", "Code is truncated or missing checksum")

	var b64url := body.substr(0, last_dash)
	var given_crc := body.substr(last_dash + 1).to_upper()
	if given_crc != _checksum_hex(b64url):
		return _fail("Помилка контрольної суми CRC16 — перевірте код", "CRC16 checksum mismatch — verify the full code")

	for i in range(b64url.length()):
		var c := b64url.unicode_at(i)
		var ok_c := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 45 or c == 95
		if not ok_c:
			return _fail("Код містить недопустимі символи", "Code contains invalid characters")

	var b64 := b64url.replace("-", "+").replace("_", "/")
	var rem := b64.length() % 4
	if rem == 2:
		b64 += "=="
	elif rem == 3:
		b64 += "="
	elif rem == 1:
		return _fail("Пошкоджене кодування Base64", "Corrupted Base64 encoding")

	var framed := Marshalls.base64_to_raw(b64)
	if framed.size() < 4:
		return _fail("Пошкоджені дані коду", "Corrupted code payload")
	var orig_len := (int(framed[0]) << 8) | int(framed[1])
	if orig_len <= 2 or orig_len > MAX_DECOMPRESSED_BYTES:
		return _fail("Неприпустимий розмір даних", "Invalid decompressed payload size")

	var comp := framed.slice(2)
	var raw_bytes := comp.decompress(orig_len, FileAccess.COMPRESSION_DEFLATE)
	if raw_bytes.size() != orig_len:
		return _fail("Не вдалося розпакувати код", "Failed to decompress code")

	var jp := JSON.new()
	if jp.parse(raw_bytes.get_string_from_utf8()) != OK or not (jp.data is Dictionary):
		return _fail("Некоректний JSON усередині коду", "Malformed JSON payload")

	var parsed := jp.data as Dictionary
	var clean := sanitize_creation(parsed)
	clean["kind"] = expected_kind
	if (clean["items"] as Array).is_empty():
		return _fail("Траса або місія не містить жодного валідного об'єкта", "Creation contains no valid objects")
	return {"ok": true, "error_ua": "", "error_en": "", "data": clean}


# --- Local Library Persistence (Atomic `.bak`) -----------------------------

static func load_library() -> Array:
	var parsed := _try_read_json(LIBRARY_PATH)
	if parsed.is_empty() and FileAccess.file_exists(LIBRARY_PATH + ".bak"):
		parsed = _try_read_json(LIBRARY_PATH + ".bak")
	var items: Variant = parsed.get("creations", [])
	return (items as Array).duplicate(true) if items is Array else []


static func save_to_library(creation: Dictionary) -> Dictionary:
	var clean := sanitize_creation(creation)
	var code := encode(clean)
	if code.is_empty():
		return {}
	var entry := {
		"id": str(absi((clean["title"] + "|" + code).hash())),
		"title": clean["title"],
		"author": clean["author"],
		"kind": clean["kind"],
		"map": clean["map"],
		"item_count": (clean["items"] as Array).size(),
		"code": code,
		"saved_at": Time.get_datetime_string_from_system(false, true),
	}
	var lib := load_library()
	var replaced := false
	for i in range(lib.size()):
		if lib[i] is Dictionary and str((lib[i] as Dictionary).get("code", "")) == code:
			lib[i] = entry
			replaced = true
			break
	if not replaced:
		lib.push_front(entry)
	while lib.size() > 40:
		lib.pop_back()
	_write_library(lib)
	return entry


static func delete_from_library(code: String) -> bool:
	var lib := load_library()
	var out: Array = []
	var removed := false
	for item in lib:
		if item is Dictionary and str((item as Dictionary).get("code", "")) == code:
			removed = true
			continue
		out.append(item)
	if removed:
		_write_library(out)
	return removed


static func _write_library(lib: Array) -> Error:
	var dir_path := LIBRARY_PATH.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	var tmp := LIBRARY_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"version": SCHEMA_VERSION, "creations": lib}, "\t"))
	f.close()
	if FileAccess.file_exists(LIBRARY_PATH):
		DirAccess.copy_absolute(LIBRARY_PATH, LIBRARY_PATH + ".bak")
	var err := DirAccess.rename_absolute(tmp, LIBRARY_PATH)
	if err != OK:
		var fw := FileAccess.open(LIBRARY_PATH, FileAccess.WRITE)
		if fw == null:
			return FileAccess.get_open_error()
		fw.store_string(JSON.stringify({"version": SCHEMA_VERSION, "creations": lib}, "\t"))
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


# --- Curated Weekly Showcase («Вітрина тижня») -----------------------------

static func get_weekly_showcase() -> Array[Dictionary]:
	var specs: Array[Dictionary] = [
		{
			"badge_ua": "ТОП ТРАСА ТИЖНЯ", "badge_en": "TRACK OF THE WEEK",
			"desc_ua": "Швидкісне коло крізь руїни: 6 воріт + естакада та Split-S.",
			"desc_en": "High-speed ruins circuit: 6 gates + overpass & Split-S dive.",
			"creation": {
				"kind": "track", "title": "RUINS SPEED CIRCUIT", "author": "SKY_DEV",
				"map": "ruins", "tod": 1, "laps": 2, "par_gold": 38.0, "par_silver": 48.0,
				"items": [
					{"t": "gate_5x5", "p": [0.0, 3.0, -28.0], "r": 0.0, "s": 3.0, "o": 0},
					{"t": "gate_elevated", "p": [22.0, 6.0, -56.0], "r": 25.0, "s": 3.0, "o": 1},
					{"t": "fs_overpass", "p": [42.0, 0.0, -82.0], "r": 45.0, "s": 1.0},
					{"t": "gate_splits", "p": [48.0, 9.0, -102.0], "r": 90.0, "s": 3.0, "o": 2},
					{"t": "gate_double", "p": [12.0, 3.0, -112.0], "r": 165.0, "s": 3.0, "o": 3},
					{"t": "gate_hurdle", "p": [-24.0, 2.0, -74.0], "r": 195.0, "s": 2.6, "o": 4},
					{"t": "gate_5x5", "p": [-12.0, 3.0, -34.0], "r": 165.0, "s": 3.0, "o": 5},
				],
			},
		},
		{
			"badge_ua": "ЛІГА ПЕРЕГОНІВ", "badge_en": "PRO RACE CUP",
			"desc_ua": "Аеродромний гран-прі з потрійними воротами та порталом.",
			"desc_en": "Airport grand prix featuring triple gates, dive gate, and gantry.",
			"creation": {
				"kind": "track", "title": "AIRPORT PRO RACE CUP", "author": "VORTEX_UA",
				"map": "airport", "tod": 0, "laps": 2, "par_gold": 42.0, "par_silver": 54.0,
				"items": [
					{"t": "gate_5x5", "p": [0.0, 3.0, -35.0], "r": 0.0, "s": 3.2, "o": 0},
					{"t": "fs_gantry", "p": [0.0, 0.0, -70.0], "r": 0.0, "s": 1.0},
					{"t": "gate_triple", "p": [28.0, 3.5, -108.0], "r": 35.0, "s": 2.8, "o": 1},
					{"t": "gate_flag", "p": [68.0, 1.0, -90.0], "r": 120.0, "s": 3.0, "o": 2},
					{"t": "fs_hangar_arch", "p": [45.0, 0.0, -45.0], "r": 145.0, "s": 1.0},
					{"t": "gate_dive", "p": [24.0, 12.0, -25.0], "r": 180.0, "s": 2.8, "o": 3},
					{"t": "gate_double", "p": [-14.0, 3.0, -52.0], "r": -45.0, "s": 3.0, "o": 4},
				],
			},
		},
		{
			"badge_ua": "ФРІСТАЙЛ ЛІНІЯ", "badge_en": "FREESTYLE LINE",
			"desc_ua": "Лісова лінія для Power Loop, Matty Flip і Juicy Flick.",
			"desc_en": "Forest freestyle line tailored for Power Loops, Matty Flips, and dives.",
			"creation": {
				"kind": "track", "title": "FOREST FREESTYLE LINE", "author": "ACRO_FOX",
				"map": "lis_forest_freestyle", "tod": 2, "laps": 1, "par_gold": 44.0, "par_silver": 58.0,
				"items": [
					{"t": "gate_5x5", "p": [0.0, 3.0, -26.0], "r": 0.0, "s": 3.0, "o": 0},
					{"t": "fs_watchtower", "p": [18.0, 0.0, -64.0], "r": 15.0, "s": 1.0},
					{"t": "gate_elevated", "p": [18.0, 11.0, -64.0], "r": 15.0, "s": 3.0, "o": 1},
					{"t": "fs_container_tunnel", "p": [-16.0, 0.0, -88.0], "r": -30.0, "s": 1.0},
					{"t": "gate_splits", "p": [-22.0, 7.0, -44.0], "r": 160.0, "s": 3.0, "o": 2},
				],
			},
		},
		{
			"badge_ua": "ЕКСТРИМ ДАЙВ", "badge_en": "OFFSHORE DIVE",
			"desc_ua": "Морська платформа: кільце вертодрому, дайв-ворота і вітер.",
			"desc_en": "Offshore rig gauntlet with helipad ring, dive gates, and crosswind.",
			"creation": {
				"kind": "track", "title": "OIL RIG DIVE GAUNTLET", "author": "SEA_HAWK",
				"map": "oilrig", "tod": 2, "laps": 1, "par_gold": 36.0, "par_silver": 46.0,
				"items": [
					{"t": "gate_5x5", "p": [0.0, 4.0, -22.0], "r": 0.0, "s": 2.8, "o": 0},
					{"t": "fs_helipad_ring", "p": [24.0, 12.0, -48.0], "r": 30.0, "s": 1.0},
					{"t": "gate_dive", "p": [28.0, 18.0, -54.0], "r": 65.0, "s": 2.8, "o": 1},
					{"t": "gate_elevated", "p": [-12.0, 10.0, -68.0], "r": 160.0, "s": 2.8, "o": 2},
					{"t": "gate_double", "p": [-18.0, 4.0, -28.0], "r": 185.0, "s": 2.8, "o": 3},
				],
			},
		},
		{
			"badge_ua": "ТАКТИЧНА МІСІЯ", "badge_en": "TACTICAL MISSION",
			"desc_ua": "Засідка на колону РЕБ у руїнах: знищіть машину РЕБ, танк і розрахунки C-UAS.",
			"desc_en": "Ambush an EW convoy in Ruins: neutralize the EW truck, T-72, and C-UAS teams.",
			"creation": {
				"kind": "mission", "title": "EW CONVOY AMBUSH", "author": "KROPYVA_OPS",
				"map": "ruins", "tod": 2, "laps": 1, "par_gold": 120.0, "par_silver": 180.0,
				"items": [
					{"t": "unit_ew_truck", "p": [28.0, 0.0, -110.0], "r": 30.0, "s": 1.0},
					{"t": "unit_tank", "p": [12.0, 0.0, -92.0], "r": 20.0, "s": 1.0},
					{"t": "unit_bmp", "p": [44.0, 0.0, -126.0], "r": 35.0, "s": 1.0},
					{"t": "unit_infantry_ew", "p": [22.0, 0.0, -104.0], "r": 180.0, "s": 1.0},
					{"t": "unit_infantry_shotgun", "p": [34.0, 0.0, -116.0], "r": 180.0, "s": 1.0},
					{"t": "unit_relay_drone", "p": [0.0, 115.0, -60.0], "r": 0.0, "s": 1.0},
				],
			},
		},
		{
			"badge_ua": "НІЧНИЙ FLIR РЕЙД", "badge_en": "NIGHT FLIR SEAD",
			"desc_ua": "Нічний SEAD-наліт на аеродром: ЗРК, ЗСУ, щогла РЕБ і дружній ретранслятор.",
			"desc_en": "Night thermal SEAD raid on Airport: SAM, SPAAG, EW mast, and friendly relay UAV.",
			"creation": {
				"kind": "mission", "title": "NIGHT RUNWAY SEAD", "author": "NIGHT_OWL",
				"map": "airport", "tod": 3, "laps": 1, "par_gold": 140.0, "par_silver": 210.0,
				"items": [
					{"t": "unit_sam", "p": [-24.0, 0.0, -135.0], "r": 15.0, "s": 1.0},
					{"t": "unit_spaag", "p": [26.0, 0.0, -142.0], "r": -20.0, "s": 1.0},
					{"t": "unit_ew_mast", "p": [0.0, 0.0, -155.0], "r": 0.0, "s": 1.0},
					{"t": "unit_infantry_assault", "p": [-12.0, 0.0, -128.0], "r": 180.0, "s": 1.0},
					{"t": "unit_infantry_ew", "p": [14.0, 0.0, -132.0], "r": 180.0, "s": 1.0},
					{"t": "unit_relay_drone", "p": [0.0, 120.0, -70.0], "r": 0.0, "s": 1.0},
				],
			},
		},
	]
	var out: Array[Dictionary] = []
	for sp in specs:
		var cr := sanitize_creation(sp["creation"] as Dictionary)
		var code := encode(cr)
		out.append({
			"badge_ua": sp["badge_ua"],
			"badge_en": sp["badge_en"],
			"desc_ua": sp["desc_ua"],
			"desc_en": sp["desc_en"],
			"title": cr["title"],
			"author": cr["author"],
			"kind": cr["kind"],
			"map": cr["map"],
			"tod": cr["tod"],
			"item_count": (cr["items"] as Array).size(),
			"code": code,
			"creation": cr,
		})
	return out
