## Procedural Daily Tactical Contracts Generator & Progress Tracker (v2.1).
##
## Deterministically generates 3 daily tactical contracts per calendar date
## covering BDA weak-spot strikes, Mobile EW hunting, FLIR/Night sorties,
## Relay LOS operations, FHSS breaches, and Recon -> Strike chains.
class_name ContractManager
extends RefCounted

const SAVE_PATH := "user://config_G3/ContractsV2.cfg"
const BACKUP_PATH := "user://config_G3/ContractsV2.cfg.bak"
const CareerScript := preload("res://scripts/career/career_progression.gd")
const CONTRACTS_PER_DAY := 3

const CONTRACT_POOL: Array[Dictionary] = [
	{
		"tpl": "weakspot_armor",
		"event": "bda_weakspot",
		"target": 2,
		"map": "ruins",
		"coins": 160,
		"xp": 280,
		"ua": "Точкове ураження МТВ/БК",
		"en": "Precision Armor Weak-Spot",
		"desc_ua": "Завдати 2 критичних удари по моторному відсіку або БК бронетехніки",
		"desc_en": "Land 2 critical hits on vehicle engine decks or ammo racks",
	},
	{
		"tpl": "ew_hunter",
		"event": "mobile_ew_kill",
		"target": 1,
		"map": "airport",
		"coins": 190,
		"xp": 340,
		"ua": "Ліквідація мобільного РЕБ",
		"en": "Mobile EW Neutralization",
		"desc_ua": "Знищити мобільну машину РЕБ у бойовому секторі",
		"desc_en": "Destroy a hostile mobile EW jamming truck in combat",
	},
	{
		"tpl": "recon_strike_op",
		"event": "recon_strike_complete",
		"target": 1,
		"map": "ruins",
		"coins": 220,
		"xp": 400,
		"ua": "Операція «Розвідка → Удар»",
		"en": "Recon -> Strike Execution",
		"desc_ua": "Позначити цілі розвідкою та ліквідувати всі HVT у ланцюжку",
		"desc_en": "Spot HVTs in Recon phase and neutralize all marked targets",
	},
	{
		"tpl": "night_flir_ops",
		"event": "flir_kill",
		"target": 3,
		"map": "ruins",
		"coins": 180,
		"xp": 320,
		"ua": "Тепловізійне полювання (FLIR)",
		"en": "Thermal FLIR Hunt",
		"desc_ua": "Уразити 3 цілі з увімкненим фізичним тепловізором FLIR",
		"desc_en": "Destroy 3 hostile targets while using Physical FLIR",
	},
	{
		"tpl": "relay_ops_sortie",
		"event": "relay_active",
		"target": 1,
		"map": "lis_forest_freestyle",
		"coins": 170,
		"xp": 300,
		"ua": "Робота через ретранслятор LOS",
		"en": "Relay LOS Corridor",
		"desc_ua": "Виконати бойовий виліт із підключенням дружнього дрона-ретранслятора",
		"desc_en": "Operate in combat while bridged by the Friendly Relay UAV",
	},
	{
		"tpl": "cope_cage_breach",
		"event": "cage_breach",
		"target": 2,
		"map": "lis_forest_freestyle",
		"coins": 165,
		"xp": 290,
		"ua": "Прорив «мангалів»",
		"en": "Cope Cage Breacher",
		"desc_ua": "Пробити антидроновий захист («мангал») на 2 одиницях техніки",
		"desc_en": "Breach anti-drone cope cages on 2 enemy vehicles",
	},
	{
		"tpl": "fhss_breach",
		"event": "fhss_hop",
		"target": 3,
		"map": "airport",
		"coins": 140,
		"xp": 250,
		"ua": "Стрибок частоти під РЕБ",
		"en": "FHSS Anti-Jam Maneuver",
		"desc_ua": "Виконати 3 стрибки частоти (FHSS) під активним глушінням",
		"desc_en": "Execute 3 FHSS frequency hops under active jamming",
	},
	{
		"tpl": "cuas_sweep",
		"event": "cuas_kill",
		"target": 2,
		"map": "ruins",
		"coins": 175,
		"xp": 310,
		"ua": "Придушення груп анти-БПЛА",
		"en": "C-UAS Team Suppression",
		"desc_ua": "Ліквідувати 2 операторів дробовиків або антидронових рушниць",
		"desc_en": "Neutralize 2 C-UAS shotgunners or EW-rifle operators",
	},
	{
		"tpl": "sead_optics",
		"event": "optics_disable",
		"target": 2,
		"map": "airport",
		"coins": 185,
		"xp": 330,
		"ua": "Осліплення вузлів ППО",
		"en": "SEAD Optics & Radar Kill",
		"desc_ua": "Вивести з ладу РЛС або оптику на 2 одиницях техніки",
		"desc_en": "Disable radar or optics modules on 2 hostile vehicles",
	},
]

static var _loaded: bool = false
static var _date_key: String = ""
static var _active_contracts: Array[Dictionary] = []
static var _total_completed: int = 0


static func today_date_key() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.get("year", 2026)), int(d.get("month", 1)), int(d.get("day", 1))]


static func _date_seed(date_key: String) -> int:
	var h := 2166136261
	for i in range(date_key.length()):
		h = int((h ^ date_key.unicode_at(i)) * 16777619) & 0x7FFFFFFF
	return absi(h)


static func generate_for_date(date_key: String) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = _date_seed(date_key)
	var indices: Array[int] = []
	for i in range(CONTRACT_POOL.size()):
		indices.append(i)
	# Deterministic Fisher-Yates shuffle
	for i in range(indices.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := indices[i]
		indices[i] = indices[j]
		indices[j] = tmp
	var out: Array[Dictionary] = []
	for slot in range(mini(CONTRACTS_PER_DAY, indices.size())):
		var tpl: Dictionary = (CONTRACT_POOL[indices[slot]] as Dictionary).duplicate(true)
		tpl["id"] = "%s_%s" % [date_key, str(tpl["tpl"])]
		tpl["date"] = date_key
		tpl["slot"] = slot + 1
		tpl["progress"] = 0
		tpl["completed"] = false
		tpl["claimed"] = false
		out.append(tpl)
	return out


static func _ensure_loaded(date_override: String = "") -> void:
	var wanted := today_date_key() if date_override.is_empty() else date_override
	if _loaded and _date_key == wanted and not _active_contracts.is_empty():
		return
	reload_from_disk(wanted)


static func reload_from_disk(date_override: String = "") -> void:
	_loaded = true
	var wanted := today_date_key() if date_override.is_empty() else date_override
	_date_key = wanted
	_active_contracts = generate_for_date(wanted)
	_total_completed = 0
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		var bak := ConfigFile.new()
		if bak.load(BACKUP_PATH) == OK:
			cfg = bak
			err = OK
	if err != OK:
		return
	_total_completed = maxi(0, int(cfg.get_value("meta", "total_completed", 0)))
	var saved_date := str(cfg.get_value("daily", "date", ""))
	if saved_date != wanted:
		return
	var saved_list: Variant = cfg.get_value("daily", "contracts", [])
	if not (saved_list is Array):
		return
	var by_id: Dictionary = {}
	for row in (saved_list as Array):
		if row is Dictionary:
			by_id[str((row as Dictionary).get("id", ""))] = row
	for i in range(_active_contracts.size()):
		var cid := str(_active_contracts[i]["id"])
		if by_id.has(cid):
			var rec: Dictionary = by_id[cid] as Dictionary
			_active_contracts[i]["progress"] = clampi(int(rec.get("progress", 0)), 0, int(_active_contracts[i]["target"]))
			_active_contracts[i]["completed"] = bool(rec.get("completed", false))
			_active_contracts[i]["claimed"] = bool(rec.get("claimed", false))


static func save_state() -> Error:
	if OS.has_environment("DRONE_NO_RECORD"):
		return OK
	var dir_abs := ProjectSettings.globalize_path("user://config_G3")
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var tmp_path := SAVE_PATH + ".tmp"
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "total_completed", _total_completed)
	cfg.set_value("daily", "date", _date_key)
	cfg.set_value("daily", "contracts", _active_contracts)
	var err := cfg.save(tmp_path)
	if err != OK:
		return err
	var verify := ConfigFile.new()
	if verify.load(tmp_path) != OK:
		return ERR_FILE_CORRUPT
	var save_abs := ProjectSettings.globalize_path(SAVE_PATH)
	var bak_abs := ProjectSettings.globalize_path(BACKUP_PATH)
	var tmp_abs := ProjectSettings.globalize_path(tmp_path)
	if FileAccess.file_exists(SAVE_PATH):
		if FileAccess.file_exists(BACKUP_PATH):
			DirAccess.remove_absolute(bak_abs)
		DirAccess.copy_absolute(save_abs, bak_abs)
		DirAccess.remove_absolute(save_abs)
	var ren := DirAccess.rename_absolute(tmp_abs, save_abs)
	if ren != OK:
		DirAccess.copy_absolute(tmp_abs, save_abs)
		DirAccess.remove_absolute(tmp_abs)
	return OK


static func get_daily_contracts(date_override: String = "") -> Array[Dictionary]:
	_ensure_loaded(date_override)
	var copy: Array[Dictionary] = []
	for c in _active_contracts:
		copy.append(c.duplicate(true))
	return copy


static func report_event(event_type: String, amount: int = 1,
		date_override: String = "") -> Array[Dictionary]:
	_ensure_loaded(date_override)
	if amount <= 0 or event_type.is_empty():
		return []
	var newly_completed: Array[Dictionary] = []
	var changed := false
	for i in range(_active_contracts.size()):
		var c: Dictionary = _active_contracts[i]
		if bool(c.get("completed", false)):
			continue
		if str(c.get("event", "")) != event_type:
			continue
		var tgt := maxi(1, int(c.get("target", 1)))
		var next_p := mini(int(c.get("progress", 0)) + amount, tgt)
		if next_p != int(c.get("progress", 0)):
			c["progress"] = next_p
			changed = true
		if next_p >= tgt:
			c["completed"] = true
			c["claimed"] = true
			_total_completed += 1
			newly_completed.append(c.duplicate(true))
			CareerScript.increment_stat("contracts_completed", 1, true)
			_payout_contract(c)
	if changed:
		save_state()
	return newly_completed


static func _payout_contract(contract: Dictionary) -> void:
	if OS.has_environment("DRONE_NO_RECORD"):
		return
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree) or (loop as SceneTree).root == null:
		return
	var root := (loop as SceneTree).root
	var prog := root.get_node_or_null("Progress")
	var coins := int(contract.get("coins", 150))
	var cid := "contract_%s" % str(contract.get("id", ""))
	if prog != null and prog.has_method("award"):
		prog.call("award", cid, coins, "", 0)
	var glob := root.get_node_or_null("Global")
	var xp := int(contract.get("xp", 250))
	if glob != null:
		var ms: Variant = glob.get("menu_settings")
		if ms is Dictionary:
			(ms as Dictionary)["career_xp"] = maxi(0, int((ms as Dictionary).get("career_xp", 0))) + xp
			if glob.has_method("save_menu_settings"):
				glob.call("save_menu_settings")


static func format_contracts_summary(is_en: bool, date_override: String = "") -> String:
	var list := get_daily_contracts(date_override)
	var lines: PackedStringArray = []
	lines.append("DAILY TACTICAL CONTRACTS:" if is_en else "ЩОДЕННІ ТАКТИЧНІ КОНТРАКТИ:")
	for c in list:
		var mark := "✓" if bool(c["completed"]) else "•"
		var title := str(c["en"] if is_en else c["ua"])
		var desc := str(c["desc_en"] if is_en else c["desc_ua"])
		lines.append("  %s %s (%d/%d) · +%d CR / +%d XP — %s" % [
			mark, title, int(c["progress"]), int(c["target"]),
			int(c["coins"]), int(c["xp"]), desc
		])
	return "\n".join(lines)


static func total_completed_count() -> int:
	_ensure_loaded()
	return _total_completed


static func qa_reset() -> void:
	_loaded = false
	_date_key = ""
	_active_contracts.clear()
	_total_completed = 0
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	if FileAccess.file_exists(BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_PATH))
