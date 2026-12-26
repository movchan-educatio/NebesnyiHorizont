class_name WorkshopDesignCode
extends RefCounted

## Compact Shareable Design Code Export & Validated Import for DRONE WORKSHOP (Stage 8-F).
## Format: `DW1-<base64url(deflate(delta_json))>-<4hex_crc>`
##
## Security & Reliability Guarantees:
##   - Pure JSON data encoding/decoding (NEVER executes code or uses str_to_var/Expression)
##   - Strict length & decompressed payload size caps (prevents malformed or zip-bomb inputs)
##   - 16-bit FNV-1a checksum suffix detects copy/paste truncation or typos immediately
##   - Validates every color HEX, material ID, livery style, sticker ID, modular part ID,
##     LED parameter, wear value, and airframe compatibility
##   - NEVER bypasses game progression: codes authored for locked drones adapt safely onto
##     the player's current unlocked drone without altering Progress unlocks.

const CODE_PREFIX := "DW1-"
const MAX_CODE_LEN := 4096
const MAX_DECOMPRESSED_BYTES := 16384

const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const PartsManager = preload("res://workshop/scripts/drone_parts_manager.gd")
const PartDefScript = preload("res://workshop/resources/drone_part_definition.gd")
const LEDController = preload("res://workshop/scripts/drone_led_controller.gd")
const LiveryManager = preload("res://workshop/scripts/drone_livery_manager.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const WearDefScript = preload("res://workshop/resources/drone_wear_definition.gd")
const StatsCalc = preload("res://workshop/resources/drone_stats_calculator.gd")

static var _internal_clipboard: String = ""


## Encodes a DroneConfiguration into a compact, clipboard-safe `DW1-...-XXXX` design code.
static func encode(config: ConfigScript) -> String:
	if config == null:
		return ""
	var compact := _build_delta_payload(config)
	var json_str := JSON.stringify(compact)
	var raw_bytes := json_str.to_utf8_buffer()
	var comp := raw_bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	# Store uncompressed byte length as 2-byte big-endian header inside stream for exact safe decompression
	var framed := PackedByteArray()
	var orig_len := raw_bytes.size()
	framed.append((orig_len >> 8) & 0xFF)
	framed.append(orig_len & 0xFF)
	framed.append_array(comp)

	var b64 := Marshalls.raw_to_base64(framed)
	var b64url := b64.replace("+", "-").replace("/", "_").replace("=", "")
	var crc := _checksum_hex(b64url)
	return "%s%s-%s" % [CODE_PREFIX, b64url, crc]


## Decodes and strictly validates a `DW1-...` design code.
## Returns Dictionary:
##   { ok: bool, error_ua: String, error_en: String, warnings: Array[String],
##     config: DroneConfiguration, target_preset_idx: int, drone_locked: bool, summary: Dictionary }
static func decode(raw_code: String, current_preset_idx: int = -1,
		check_progression: bool = true) -> Dictionary:
	var cleaned := raw_code.strip_edges().replace(" ", "").replace("\n", "").replace("\r", "").replace("\t", "")
	if cleaned.is_empty():
		return _fail("Вставте код дизайну (починається з DW1-)", "Paste a design code starting with DW1-")
	if cleaned.length() > MAX_CODE_LEN:
		return _fail("Код занадто довгий (макс. %d символів)" % MAX_CODE_LEN, "Code is too long (max %d chars)" % MAX_CODE_LEN)
	if not cleaned.begins_with(CODE_PREFIX):
		return _fail("Невідомий формат коду (очікується DW1-...)", "Invalid code format (expected DW1-...)")

	var body := cleaned.substr(CODE_PREFIX.length())
	var last_dash := body.rfind("-")
	if last_dash <= 4 or last_dash >= body.length() - 4:
		return _fail("Код пошкоджено або обрізано (відсутня контрольна сума)", "Code is truncated or missing checksum")

	var b64url := body.substr(0, last_dash)
	var given_crc := body.substr(last_dash + 1).to_upper()
	var expected_crc := _checksum_hex(b64url)
	if given_crc != expected_crc:
		return _fail("Помилка контрольної суми — перевірте, чи код скопійовано повністю", "Checksum mismatch — please verify the full code was copied")

	# Validate strict Base64URL alphabet before decoding
	for i in range(b64url.length()):
		var c := b64url.unicode_at(i)
		var ok_char := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 45 or c == 95
		if not ok_char:
			return _fail("Код містить недопустимі символи", "Code contains invalid characters")

	var b64 := b64url.replace("-", "+").replace("_", "/")
	var rem := b64.length() % 4
	if rem == 2:
		b64 += "=="
	elif rem == 3:
		b64 += "="
	elif rem == 1:
		return _fail("Некоректне кодування Base64", "Invalid Base64 encoding")

	var framed := Marshalls.base64_to_raw(b64)
	if framed.size() < 4:
		return _fail("Порожній або пошкоджений пакет даних", "Empty or corrupted code payload")

	var expected_len := (int(framed[0]) << 8) | int(framed[1])
	if expected_len <= 2 or expected_len > MAX_DECOMPRESSED_BYTES:
		return _fail("Некоректний розмір розпакованих даних", "Invalid decompressed payload size")

	var comp_slice := framed.slice(2)
	var raw_bytes := comp_slice.decompress(expected_len, FileAccess.COMPRESSION_DEFLATE)
	if raw_bytes.size() != expected_len:
		return _fail("Не вдалося розпакувати код дизайну", "Failed to decompress design code")

	var json_str := raw_bytes.get_string_from_utf8()
	var jp := JSON.new()
	if jp.parse(json_str) != OK or not (jp.data is Dictionary):
		return _fail("Пошкоджена структура JSON у коді дизайну", "Corrupted JSON structure in design code")

	var d := jp.data as Dictionary
	var ver := int(d.get("v", 0))
	if ver < 1 or ver > ConfigScript.SCHEMA_VERSION:
		return _fail("Непідтримувана версія коду дизайну (v%d)" % ver, "Unsupported design code version (v%d)" % ver)

	return _reconstruct_validated_config(d, current_preset_idx, check_progression)


static func _reconstruct_validated_config(d: Dictionary, current_preset_idx: int,
		check_progression: bool) -> Dictionary:
	var warnings: Array[String] = []
	var max_idx := maxi(DroneCatalog.count() - 1, 0)
	var req_idx := clampi(int(d.get("p", current_preset_idx if current_preset_idx >= 0 else 11)), 0, max_idx)
	var req_id := str(d.get("d", "")).strip_edges()

	# Match by stable drone_id first if present
	if not req_id.is_empty():
		for i in range(DroneCatalog.count()):
			if str(DroneCatalog.preset(i).get("id", "")) == req_id:
				req_idx = i
				break

	# Progression enforcement: NEVER unlock a locked drone via an imported code!
	var drone_locked := false
	var resolved_idx := req_idx
	if check_progression and req_idx >= 13:
		var unlock_id := Progress.drone_unlock_id(req_idx)
		if not Progress.is_unlocked(unlock_id):
			drone_locked = true
			resolved_idx = clampi(current_preset_idx if current_preset_idx >= 0 else 11, 0, max_idx)
			var req_name := DroneCatalog.get_drone_name(req_idx)
			warnings.append("Дрон «%s» ще не відкрито — стиль застосовано на поточний дрон без обходу прогресії." % req_name)

	var resolved_id := str(DroneCatalog.preset(resolved_idx).get("id", "freestyle_5"))
	var cfg := ConfigScript.create_default(resolved_idx, resolved_id) as ConfigScript

	cfg.finish_id = str(d.get("fx", ""))
	var bname := str(d.get("n", "Imported")).strip_edges().substr(0, 32)
	cfg.build_name = bname if not bname.is_empty() else "Imported"

	# 1. Scheme colors
	var sc: Variant = d.get("sc", null)
	if sc is Array and (sc as Array).size() >= 3:
		var roles := ["primary", "secondary", "accent"]
		for i in range(3):
			var nh := PaletteScript.normalize_hex(str((sc as Array)[i]))
			if not nh.is_empty():
				cfg.scheme_colors[roles[i]] = nh

	# 2. Zone styles (strict validation against paintable zones & material registry)
	var zs: Variant = d.get("z", null)
	if zs is Dictionary:
		for raw_zid in (zs as Dictionary).keys():
			var zid := str(raw_zid)
			if not PartClassifier.is_paintable_zone(zid):
				warnings.append("Пропущено недопустиму/захищену зону: %s" % zid)
				continue
			var raw_st: Variant = (zs as Dictionary)[raw_zid]
			if raw_st is Dictionary:
				var st_in := _expand_compact_zone_style(raw_st as Dictionary, zid)
				var raw_mat := str(st_in.get("material", "")).strip_edges().to_lower()
				if not raw_mat.is_empty() and MaterialDefScript.normalize_id(raw_mat) != raw_mat and not MaterialDefScript.ALIASES.has(raw_mat):
					warnings.append("Невідомий матеріал '%s' замінено на стандартний" % raw_mat)
				cfg.set_zone_style(zid, st_in)

	# 3. Mesh overrides
	var mo: Variant = d.get("mo", null)
	if mo is Dictionary:
		for raw_mk in (mo as Dictionary).keys():
			var mk := str(raw_mk).strip_edges()
			if mk.is_empty() or mk.length() > 160:
				continue
			var raw_st2: Variant = (mo as Dictionary)[raw_mk]
			if raw_st2 is Dictionary:
				cfg.set_mesh_override(mk, "body_primary", _expand_compact_zone_style(raw_st2 as Dictionary, "body_primary"))

	# 4. Livery
	var liv: Variant = d.get("l", null)
	if liv is Dictionary:
		var ld := ConfigScript.make_default_livery()
		for k in (liv as Dictionary).keys():
			ld[k] = (liv as Dictionary)[k]
		var sid := str(ld.get("style_id", "solid"))
		if LiveryManager.normalize_style_id(sid) != sid.strip_edges().to_lower() and sid != "solid":
			warnings.append("Невідомий стиль лівреї '%s' скинуто" % sid)
		ld["style_id"] = LiveryManager.normalize_style_id(sid)
		cfg.set_livery(ld)

	# 5. Stickers (bounded by MAX_STICKERS, strict sticker ID migration & sanitization)
	var stks: Variant = d.get("s", null)
	if stks is Array:
		for raw_item in (stks as Array):
			if cfg.stickers.size() >= ConfigScript.MAX_STICKERS:
				warnings.append("Досягнуто ліміт %d наклейок" % ConfigScript.MAX_STICKERS)
				break
			if not (raw_item is Dictionary):
				continue
			var sd := (raw_item as Dictionary).duplicate(true)
			if str(sd.get("type", "decal")) == "decal":
				var orig_sid := str(sd.get("sticker_id", "fs_powerloop"))
				sd["sticker_id"] = StickerLib.normalize_sticker_id(orig_sid)
			cfg.add_sticker(sd)

	# 6. Modular parts (validated against PartDefScript + airframe compatibility!)
	var pt: Variant = d.get("pt", null)
	if pt is Dictionary:
		var merged_parts := PartsManager.make_default_parts_config()
		for k in (pt as Dictionary).keys():
			if merged_parts.has(k):
				merged_parts[k] = (pt as Dictionary)[k]
		# Check unknown part IDs explicitly for warnings
		for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
			var req_pid := str((pt as Dictionary).get(cat, ""))
			if not req_pid.is_empty() and not PartDefScript.has_part(req_pid):
				warnings.append("Невідому деталь '%s' замінено на заводську" % req_pid)
		var clean_parts := PartsManager.sanitize_parts_config(merged_parts)
		# Verify airframe compatibility for target drone
		for cat in ["frame", "propellers", "motors", "battery", "camera", "antenna"]:
			var pid := str(clean_parts.get(cat, ""))
			if pid != PartDefScript.get_default_part_id(cat):
				var compat := StatsCalc.check_part_compatibility(resolved_idx, clean_parts, pid, cfg.stickers.size())
				if not bool(compat.get("compatible", true)):
					clean_parts[cat] = PartDefScript.get_default_part_id(cat)
					warnings.append("Деталь '%s' несумісна з цим класом дрона — скинуто на заводську" % pid)
		var valid_accs: Array = []
		for aid in (clean_parts.get("accessories", []) as Array):
			var acomp := StatsCalc.check_part_compatibility(resolved_idx, clean_parts, str(aid), cfg.stickers.size())
			if bool(acomp.get("compatible", true)):
				valid_accs.append(aid)
			else:
				warnings.append("Аксесуар '%s' несумісний із цим дроном" % str(aid))
		clean_parts["accessories"] = valid_accs
		cfg.set_parts(clean_parts)

	# 7. LED lighting
	var led: Variant = d.get("ld", null)
	if led is Dictionary:
		var merged_led := LEDController.make_default_led_config()
		for k in (led as Dictionary).keys():
			merged_led[k] = (led as Dictionary)[k]
		cfg.set_lighting(merged_led)

	# 8. Wear & Dirt
	var wr: Variant = d.get("w", null)
	if wr is Dictionary:
		var merged_w := WearDefScript.make_default_wear()
		for k in (wr as Dictionary).keys():
			merged_w[k] = (wr as Dictionary)[k]
		cfg.set_wear(merged_w)

	return {
		"ok": true,
		"error_ua": "",
		"error_en": "",
		"warnings": warnings,
		"config": cfg,
		"target_preset_idx": resolved_idx,
		"drone_locked": drone_locked,
		"summary": {
			"zones": cfg.zone_styles.size(),
			"has_livery": cfg.has_livery(),
			"stickers": cfg.stickers.size(),
			"has_parts": cfg.has_custom_parts(),
			"has_led": cfg.has_custom_lighting(),
			"has_wear": cfg.has_wear(),
		},
	}


static func _build_delta_payload(cfg: ConfigScript) -> Dictionary:
	var out: Dictionary = {
		"v": ConfigScript.SCHEMA_VERSION,
		"p": cfg.drone_preset_index,
		"d": cfg.drone_id,
	}
	if not cfg.finish_id.is_empty():
		out["fx"] = cfg.finish_id
	if not cfg.build_name.is_empty() and cfg.build_name != "Factory":
		out["n"] = cfg.build_name.substr(0, 32)

	out["sc"] = [
		str(cfg.scheme_colors.get("primary", "#F5F7F8")),
		str(cfg.scheme_colors.get("secondary", "#16191D")),
		str(cfg.scheme_colors.get("accent", "#FF671D")),
	]

	# Compact zone styles (omit default offsets)
	if not cfg.zone_styles.is_empty():
		var z_out: Dictionary = {}
		for zid in cfg.zone_styles.keys():
			var st := cfg.zone_styles[zid] as Dictionary
			if bool(st.get("customized", false)):
				z_out[zid] = _compact_zone_style(st, str(zid))
		if not z_out.is_empty():
			out["z"] = z_out

	if not cfg.mesh_overrides.is_empty():
		var mo_out: Dictionary = {}
		for mk in cfg.mesh_overrides.keys():
			var st := cfg.mesh_overrides[mk] as Dictionary
			if bool(st.get("customized", false)):
				mo_out[mk] = _compact_zone_style(st, "body_primary")
		if not mo_out.is_empty():
			out["mo"] = mo_out

	# Livery delta (omit keys identical to default livery)
	if cfg.has_livery():
		var def_liv := ConfigScript.make_default_livery()
		var cur_liv := cfg.get_livery()
		var liv_d: Dictionary = {}
		for k in cur_liv.keys():
			if JSON.stringify(cur_liv[k]) != JSON.stringify(def_liv.get(k)):
				liv_d[k] = cur_liv[k]
		out["l"] = liv_d

	# Stickers (strip ephemeral uid)
	if cfg.has_stickers():
		var stk_arr: Array = []
		var def_stk := ConfigScript.make_sticker_layer({})
		for raw_s in cfg.stickers:
			if raw_s is Dictionary:
				var sd := raw_s as Dictionary
				var mini_s: Dictionary = {}
				for k in sd.keys():
					if k == "uid":
						continue
					if not def_stk.has(k) or sd[k] != def_stk[k]:
						mini_s[k] = sd[k]
				mini_s["type"] = str(sd.get("type", "decal"))
				if mini_s["type"] == "decal":
					mini_s["sticker_id"] = str(sd.get("sticker_id", "fs_powerloop"))
				else:
					mini_s["text"] = str(sd.get("text", "FREESTYLE"))
				stk_arr.append(mini_s)
		if not stk_arr.is_empty():
			out["s"] = stk_arr

	# Modular parts delta (only store fields that differ from stock defaults!)
	if cfg.has_custom_parts():
		var def_pt := PartsManager.make_default_parts_config()
		var cur_pt := cfg.get_parts()
		var pt_delta: Dictionary = {}
		for k in cur_pt.keys():
			if JSON.stringify(cur_pt[k]) != JSON.stringify(def_pt.get(k)):
				pt_delta[k] = cur_pt[k]
		if not pt_delta.is_empty():
			out["pt"] = pt_delta

	# LED delta (omit keys identical to default LED config)
	if cfg.has_custom_lighting():
		var def_led := LEDController.make_default_led_config()
		var cur_led := cfg.get_lighting()
		var led_d: Dictionary = {}
		for k in cur_led.keys():
			if JSON.stringify(cur_led[k]) != JSON.stringify(def_led.get(k)):
				led_d[k] = cur_led[k]
		out["ld"] = led_d

	# Wear delta (omit keys identical to default wear)
	if cfg.has_wear():
		var def_w := WearDefScript.make_default_wear()
		var cur_w := cfg.get_wear()
		var w_d: Dictionary = {}
		for k in cur_w.keys():
			if cur_w[k] != def_w.get(k):
				w_d[k] = cur_w[k]
		out["w"] = w_d

	return out


static func _compact_zone_style(st: Dictionary, zone_id: String) -> Dictionary:
	var mat_id := MaterialDefScript.normalize_id(str(st.get("material", PartClassifier.get_zone_default_material(zone_id))))
	var def := MaterialDefScript.get_definition(mat_id) as MaterialDefScript
	var out: Dictionary = {
		"c": PaletteScript.normalize_hex(str(st.get("color", "#F5F7F8"))),
		"m": mat_id,
	}
	var ro := snappedf(float(st.get("roughness_offset", 0.0)), 0.01)
	if absf(ro) > 0.005:
		out["r"] = ro
	var co := snappedf(float(st.get("clearcoat_offset", 0.0)), 0.01)
	if absf(co) > 0.005:
		out["cc"] = co
	var sc := snappedf(float(st.get("scale", 1.0)), 0.01)
	if absf(sc - 1.0) > 0.01:
		out["s"] = sc
	var op := snappedf(float(st.get("opacity", def.default_opacity)), 0.01)
	if absf(op - def.default_opacity) > 0.01:
		out["o"] = op
	var pc := PaletteScript.normalize_hex(str(st.get("pearl_color", def.default_pearl_hex)))
	if not pc.is_empty() and pc != def.default_pearl_hex:
		out["p"] = pc
	var pd := snappedf(float(st.get("preserve_detail", def.preserve_source_detail_default)), 0.01)
	if absf(pd - def.preserve_source_detail_default) > 0.01:
		out["d"] = pd
	return out


static func _expand_compact_zone_style(raw: Dictionary, zone_id: String) -> Dictionary:
	var out: Dictionary = {"customized": true}
	out["color"] = str(raw.get("c", raw.get("color", "#F5F7F8")))
	out["material"] = str(raw.get("m", raw.get("material", PartClassifier.get_zone_default_material(zone_id))))
	if raw.has("r") or raw.has("roughness_offset"):
		out["roughness_offset"] = float(raw.get("r", raw.get("roughness_offset", 0.0)))
	if raw.has("cc") or raw.has("clearcoat_offset"):
		out["clearcoat_offset"] = float(raw.get("cc", raw.get("clearcoat_offset", 0.0)))
	if raw.has("s") or raw.has("scale"):
		out["scale"] = float(raw.get("s", raw.get("scale", 1.0)))
	if raw.has("o") or raw.has("opacity"):
		out["opacity"] = float(raw.get("o", raw.get("opacity", 0.56)))
	if raw.has("p") or raw.has("pearl_color"):
		out["pearl_color"] = str(raw.get("p", raw.get("pearl_color", "#00E5FF")))
	if raw.has("d") or raw.has("preserve_detail"):
		out["preserve_detail"] = float(raw.get("d", raw.get("preserve_detail", 0.28)))
	return out


static func _checksum_hex(text: String) -> String:
	var h: int = 0x811C9DC5
	var bytes := text.to_ascii_buffer()
	for b in bytes:
		h = (h ^ int(b)) & 0xFFFFFFFF
		h = (h * 0x01000193) & 0xFFFFFFFF
	var folded := ((h >> 16) ^ (h & 0xFFFF)) & 0xFFFF
	return "%04X" % folded


static func _fail(ua: String, en: String) -> Dictionary:
	return {
		"ok": false,
		"error_ua": ua,
		"error_en": en,
		"warnings": [],
		"config": null,
		"target_preset_idx": -1,
		"drone_locked": false,
		"summary": {},
	}


static func copy_to_clipboard(code: String) -> void:
	_internal_clipboard = code
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(code)


static func paste_from_clipboard() -> String:
	if DisplayServer.get_name() != "headless":
		var clip := DisplayServer.clipboard_get().strip_edges()
		if not clip.is_empty():
			return clip
	return _internal_clipboard
