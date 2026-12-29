class_name BetaflightTuning
extends RefCounted

## Betaflight 4.5 PID, TPA, D-Min, Anti-Gravity, Feedforward, Horizon and Rates
## profile manager with per-drone persistence, 4 pro presets, and compact
## CRC16-validated sharing codes ("BF1-...").

const SAVE_PATH := "user://config_G3/betaflight_profiles.json"
const BACKUP_PATH := "user://config_G3/betaflight_profiles.json.bak"
const SCHEMA_VERSION := 1
const CODE_PREFIX := "BF1-"

const PRESETS: Array[Dictionary] = [
	{
		"id": "cinematic",
		"ua": "Кіно Smooth",
		"en": "Cinematic Smooth",
		"desc_ua": "М'які реакції, високе експо 0.45, демпфований D-терм для плавних прольотів.",
		"desc_en": "Silky responses, high 0.45 expo, damped D-term for smooth lines.",
		"pid_roll": [62.0, 38.0, 52.0],
		"pid_pitch": [64.0, 40.0, 54.0],
		"pid_yaw": [58.0, 82.0, 35.0],
		"tpa_breakpoint": 0.62,
		"tpa_rate": 0.45,
		"d_min_ratio": 0.55,
		"anti_gravity_gain": 1.6,
		"ff_gain": 0.002,
		"horizon_threshold": 0.78,
		"horizon_bank_deg": 35.0,
		"rate_type": 0,
		"rates": [320.0, 320.0, 280.0],
		"expos": [0.45, 0.45, 0.35],
	},
	{
		"id": "freestyle",
		"ua": "Фрістайл Juicy",
		"en": "Freestyle Juicy",
		"desc_ua": "Збалансований Betaflight 4.5 із високим Anti-Gravity та чітким D-Min.",
		"desc_en": "Balanced Betaflight 4.5 with strong Anti-Gravity and crisp D-Min.",
		"pid_roll": [78.0, 34.0, 48.0],
		"pid_pitch": [80.0, 36.0, 50.0],
		"pid_yaw": [72.0, 92.0, 40.0],
		"tpa_breakpoint": 0.65,
		"tpa_rate": 0.55,
		"d_min_ratio": 0.35,
		"anti_gravity_gain": 3.0,
		"ff_gain": 0.006,
		"horizon_threshold": 0.68,
		"horizon_bank_deg": 48.0,
		"rate_type": 0,
		"rates": [720.0, 720.0, 620.0],
		"expos": [0.22, 0.22, 0.18],
	},
	{
		"id": "race",
		"ua": "Гонка Snappy",
		"en": "Race Snappy",
		"desc_ua": "Миттєвий відгук Feedforward, агресивні рейти 920°/с і високий TPA.",
		"desc_en": "Locked-in Feedforward snap, 920 deg/s rates and high TPA.",
		"pid_roll": [92.0, 42.0, 56.0],
		"pid_pitch": [95.0, 44.0, 58.0],
		"pid_yaw": [82.0, 105.0, 42.0],
		"tpa_breakpoint": 0.58,
		"tpa_rate": 0.68,
		"d_min_ratio": 0.28,
		"anti_gravity_gain": 3.4,
		"ff_gain": 0.012,
		"horizon_threshold": 0.55,
		"horizon_bank_deg": 58.0,
		"rate_type": 1,
		"rates": [920.0, 920.0, 740.0],
		"expos": [0.12, 0.12, 0.10],
	},
	{
		"id": "heavy_tactical",
		"ua": "Важкий / БЧ Stable",
		"en": "Heavy Payload Stable",
		"desc_ua": "Посилений I-term і демпфування для важких бомбардувальників та БЧ.",
		"desc_en": "Boosted I-term and damping tailored for heavy warheads and drops.",
		"pid_roll": [84.0, 52.0, 64.0],
		"pid_pitch": [88.0, 55.0, 68.0],
		"pid_yaw": [76.0, 100.0, 48.0],
		"tpa_breakpoint": 0.72,
		"tpa_rate": 0.42,
		"d_min_ratio": 0.58,
		"anti_gravity_gain": 2.4,
		"ff_gain": 0.003,
		"horizon_threshold": 0.80,
		"horizon_bank_deg": 34.0,
		"rate_type": 0,
		"rates": [420.0, 420.0, 360.0],
		"expos": [0.32, 0.32, 0.25],
	},
]

static var _loaded: bool = false
static var _profiles_by_preset: Dictionary = {}


static func make_default_profile() -> Dictionary:
	return {
		"preset_id": "default",
		"pid_roll": [75.0, 30.0, 45.0],
		"pid_pitch": [75.0, 30.0, 45.0],
		"pid_yaw": [70.0, 90.0, 40.0],
		"tpa_breakpoint": 0.65,
		"tpa_rate": 0.55,
		"d_min_ratio": 0.40,
		"anti_gravity_gain": 2.0,
		"ff_gain": 0.005,
		"horizon_threshold": 0.70,
		"horizon_bank_deg": 45.0,
		"rate_type": 0,
		"rates": [667.0, 667.0, 667.0],
		"expos": [0.20, 0.20, 0.20],
	}


static func get_preset_profile(preset_id: String) -> Dictionary:
	for row in PRESETS:
		if str(row.get("id", "")) == preset_id:
			var prof := make_default_profile()
			prof["preset_id"] = preset_id
			for k in ["pid_roll", "pid_pitch", "pid_yaw", "tpa_breakpoint", "tpa_rate",
					"d_min_ratio", "anti_gravity_gain", "ff_gain", "horizon_threshold",
					"horizon_bank_deg", "rate_type", "rates", "expos"]:
				if row.has(k):
					var v: Variant = row[k]
					prof[k] = (v as Array).duplicate() if v is Array else v
			return sanitize_profile(prof)
	return make_default_profile()


static func _clamp_triple(raw: Variant, def: Array, lo: Array, hi: Array) -> Array:
	var src: Array = raw if (raw is Array and (raw as Array).size() >= 3) else def
	return [
		clampf(float(src[0]), float(lo[0]), float(hi[0])),
		clampf(float(src[1]), float(lo[1]), float(hi[1])),
		clampf(float(src[2]), float(lo[2]), float(hi[2])),
	]


static func sanitize_profile(raw: Variant) -> Dictionary:
	var base := make_default_profile()
	if not (raw is Dictionary):
		return base
	var d := raw as Dictionary
	return {
		"preset_id": str(d.get("preset_id", "custom")).strip_edges().left(24),
		"pid_roll": _clamp_triple(d.get("pid_roll"), base["pid_roll"], [20.0, 5.0, 10.0], [160.0, 120.0, 110.0]),
		"pid_pitch": _clamp_triple(d.get("pid_pitch"), base["pid_pitch"], [20.0, 5.0, 10.0], [160.0, 120.0, 110.0]),
		"pid_yaw": _clamp_triple(d.get("pid_yaw"), base["pid_yaw"], [20.0, 10.0, 5.0], [160.0, 160.0, 100.0]),
		"tpa_breakpoint": clampf(float(d.get("tpa_breakpoint", 0.65)), 0.40, 0.95),
		"tpa_rate": clampf(float(d.get("tpa_rate", 0.55)), 0.0, 0.85),
		"d_min_ratio": clampf(float(d.get("d_min_ratio", 0.40)), 0.15, 1.0),
		"anti_gravity_gain": clampf(float(d.get("anti_gravity_gain", 2.0)), 0.0, 5.0),
		"ff_gain": clampf(float(d.get("ff_gain", 0.005)), 0.0, 0.025),
		"horizon_threshold": clampf(float(d.get("horizon_threshold", 0.70)), 0.45, 0.95),
		"horizon_bank_deg": clampf(float(d.get("horizon_bank_deg", 45.0)), 25.0, 75.0),
		"rate_type": clampi(int(d.get("rate_type", 0)), 0, 2),
		"rates": _clamp_triple(d.get("rates"), base["rates"], [120.0, 120.0, 120.0], [1800.0, 1800.0, 1800.0]),
		"expos": _clamp_triple(d.get("expos"), base["expos"], [0.0, 0.0, 0.0], [0.95, 0.95, 0.95]),
	}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_profiles_by_preset.clear()
	var parsed := _try_load_json(SAVE_PATH)
	if parsed.is_empty() and FileAccess.file_exists(BACKUP_PATH):
		parsed = _try_load_json(BACKUP_PATH)
	var entries: Variant = parsed.get("drones", {})
	if entries is Dictionary:
		for k in (entries as Dictionary).keys():
			_profiles_by_preset[int(str(k))] = sanitize_profile((entries as Dictionary)[k])


static func _try_load_json(path: String) -> Dictionary:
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


static func _save_to_disk() -> Error:
	var dir_abs := ProjectSettings.globalize_path(SAVE_PATH.get_base_dir())
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var drones_dict: Dictionary = {}
	for idx in _profiles_by_preset.keys():
		drones_dict[str(idx)] = sanitize_profile(_profiles_by_preset[idx])
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"drones": drones_dict,
	}
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_PATH))
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(SAVE_PATH))
	if err != OK:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(SAVE_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return OK


static func has_profile(preset_index: int) -> bool:
	_ensure_loaded()
	return _profiles_by_preset.has(preset_index)


static func get_profile(preset_index: int) -> Dictionary:
	_ensure_loaded()
	if _profiles_by_preset.has(preset_index):
		return sanitize_profile(_profiles_by_preset[preset_index])
	return make_default_profile()


static func save_profile(preset_index: int, profile: Dictionary) -> Error:
	_ensure_loaded()
	var clean := sanitize_profile(profile)
	_profiles_by_preset[preset_index] = clean
	return _save_to_disk()


static func reset_profile(preset_index: int) -> Error:
	_ensure_loaded()
	_profiles_by_preset.erase(preset_index)
	return _save_to_disk()


static func reload_from_disk() -> void:
	_loaded = false
	_ensure_loaded()


## Synchronizes rates & expos to QuadSettings for live flight preview/persistence.
static func sync_rates_to_quad_settings(profile: Dictionary) -> void:
	var clean := sanitize_profile(profile)
	var rates: Array = clean["rates"]
	var expos: Array = clean["expos"]
	QuadSettings.rate_roll = int(roundf(float(rates[0])))
	QuadSettings.rate_pitch = int(roundf(float(rates[1])))
	QuadSettings.rate_yaw = int(roundf(float(rates[2])))
	QuadSettings.expo_roll = float(expos[0])
	QuadSettings.expo_pitch = float(expos[1])
	QuadSettings.expo_yaw = float(expos[2])
	QuadSettings.rate_type = int(clean["rate_type"])
	QuadSettings.custom_rates = true
	QuadSettings.save_quad_settings()


## CRC-16/CCITT checksum for BF1 tuning codes.
static func _crc16(bytes: PackedByteArray) -> int:
	var crc := 0xFFFF
	for b in bytes:
		crc ^= int(b) << 8
		for _i in range(8):
			if (crc & 0x8000) != 0:
				crc = ((crc << 1) ^ 0x1021) & 0xFFFF
			else:
				crc = (crc << 1) & 0xFFFF
	return crc


## Encodes a Betaflight profile into a compact shareable code: "BF1-<base64url>-<crc4>".
static func encode_code(profile: Dictionary) -> String:
	var clean := sanitize_profile(profile)
	var pr: Array = clean["pid_roll"]
	var pp: Array = clean["pid_pitch"]
	var py: Array = clean["pid_yaw"]
	var rt: Array = clean["rates"]
	var ex: Array = clean["expos"]
	var buf := PackedByteArray()
	buf.append(SCHEMA_VERSION)
	buf.append(int(clean["rate_type"]))
	for v in [pr[0], pr[1], pr[2], pp[0], pp[1], pp[2], py[0], py[1], py[2]]:
		buf.append(clampi(int(roundf(float(v))), 0, 255))
	buf.append(clampi(int(roundf(float(clean["tpa_breakpoint"]) * 100.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["tpa_rate"]) * 100.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["d_min_ratio"]) * 100.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["anti_gravity_gain"]) * 50.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["ff_gain"]) * 10000.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["horizon_threshold"]) * 100.0)), 0, 255))
	buf.append(clampi(int(roundf(float(clean["horizon_bank_deg"]))), 0, 255))
	for r_val in rt:
		var ri := clampi(int(roundf(float(r_val))), 0, 65535)
		buf.append(ri & 0xFF)
		buf.append((ri >> 8) & 0xFF)
	for e_val in ex:
		buf.append(clampi(int(roundf(float(e_val) * 100.0)), 0, 100))
	var crc := _crc16(buf)
	var b64 := Marshalls.raw_to_base64(buf).replace("+", "-").replace("/", "_").trim_suffix("=")
	return "%s%s-%04X" % [CODE_PREFIX, b64, crc]


## Decodes & validates a "BF1-..." sharing code. Returns {"ok": bool, "profile": Dictionary, "error": String}.
static func decode_code(code: String) -> Dictionary:
	var s := code.strip_edges()
	if not s.begins_with(CODE_PREFIX):
		return {"ok": false, "error": "invalid_prefix"}
	var body := s.substr(CODE_PREFIX.length())
	var dash := body.rfind("-")
	if dash <= 0 or body.length() - dash - 1 != 4:
		return {"ok": false, "error": "invalid_format"}
	var b64_part := body.substr(0, dash).replace("-", "+").replace("_", "/")
	var crc_hex := body.substr(dash + 1).to_upper()
	if not crc_hex.is_valid_hex_number(false):
		return {"ok": false, "error": "invalid_crc"}
	var pad := (4 - (b64_part.length() % 4)) % 4
	b64_part += "=".repeat(pad)
	var buf: PackedByteArray = Marshalls.base64_to_raw(b64_part)
	if buf.size() != 27:
		return {"ok": false, "error": "invalid_length"}
	var expected_crc := _crc16(buf)
	var got_crc := crc_hex.hex_to_int()
	if expected_crc != got_crc:
		return {"ok": false, "error": "crc_mismatch"}
	if int(buf[0]) != SCHEMA_VERSION:
		return {"ok": false, "error": "unsupported_version"}
	var r0 := int(buf[18]) | (int(buf[19]) << 8)
	var r1 := int(buf[20]) | (int(buf[21]) << 8)
	var r2 := int(buf[22]) | (int(buf[23]) << 8)
	var raw := {
		"preset_id": "imported",
		"rate_type": int(buf[1]),
		"pid_roll": [float(buf[2]), float(buf[3]), float(buf[4])],
		"pid_pitch": [float(buf[5]), float(buf[6]), float(buf[7])],
		"pid_yaw": [float(buf[8]), float(buf[9]), float(buf[10])],
		"tpa_breakpoint": float(buf[11]) / 100.0,
		"tpa_rate": float(buf[12]) / 100.0,
		"d_min_ratio": float(buf[13]) / 100.0,
		"anti_gravity_gain": float(buf[14]) / 50.0,
		"ff_gain": float(buf[15]) / 10000.0,
		"horizon_threshold": float(buf[16]) / 100.0,
		"horizon_bank_deg": float(buf[17]),
		"rates": [float(r0), float(r1), float(r2)],
		"expos": [float(buf[24]) / 100.0, float(buf[25]) / 100.0, float(buf[26]) / 100.0],
	}
	return {"ok": true, "profile": sanitize_profile(raw), "error": ""}
