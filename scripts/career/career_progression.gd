## Career 2.0 Progression Engine — 15 Pilot Ranks & 24 Tactical Medals.
##
## Tracks extended battlefield telemetry (BDA weak spots, cope-cage breaches,
## Mobile EW neutralizations, FHSS hops, Relay sorties, FLIR/night strikes,
## Dam Dives, Recon->Strike chains, and completed daily contracts) with atomic
## ConfigFile persistence and `.bak` recovery.
class_name CareerProgression
extends RefCounted

const SAVE_PATH := "user://config_G3/CareerV2.cfg"
const BACKUP_PATH := "user://config_G3/CareerV2.cfg.bak"
const SCHEMA_VERSION := 1

## 15 Pilot Ranks from Cadet to Sky Horizon Marshal.
const RANKS: Array[Dictionary] = [
	{"id": 1,  "xp": 0,     "ua": "КУРСАНТ",                       "en": "CADET",                  "badge": "I",    "reward_coins": 0},
	{"id": 2,  "xp": 350,   "ua": "РЕКРУТ БПЛА",                   "en": "UAV RECRUIT",            "badge": "II",   "reward_coins": 50},
	{"id": 3,  "xp": 800,   "ua": "МОЛОДШИЙ ОПЕРАТОР",             "en": "JUNIOR OPERATOR",        "badge": "III",  "reward_coins": 75},
	{"id": 4,  "xp": 1500,  "ua": "ОПЕРАТОР FPV",                  "en": "FPV OPERATOR",           "badge": "IV",   "reward_coins": 100},
	{"id": 5,  "xp": 2400,  "ua": "СТАРШИЙ ОПЕРАТОР",              "en": "SENIOR OPERATOR",        "badge": "V",    "reward_coins": 120},
	{"id": 6,  "xp": 3600,  "ua": "БОЙОВИЙ ПІЛОТ",                 "en": "COMBAT PILOT",           "badge": "VI",   "reward_coins": 150},
	{"id": 7,  "xp": 5200,  "ua": "ПІЛОТ-РОЗВІДНИК",               "en": "RECON SPECIALIST",       "badge": "VII",  "reward_coins": 180},
	{"id": 8,  "xp": 7200,  "ua": "УДАРНИЙ СПЕЦІАЛІСТ",            "en": "STRIKE SPECIALIST",      "badge": "VIII", "reward_coins": 220},
	{"id": 9,  "xp": 9600,  "ua": "ВЕТЕРАН РЕБ",                   "en": "EW VETERAN",             "badge": "IX",   "reward_coins": 260},
	{"id": 10, "xp": 12500, "ua": "МАЙСТЕР-ПІЛОТ",                 "en": "MASTER PILOT",           "badge": "X",    "reward_coins": 300},
	{"id": 11, "xp": 16000, "ua": "СТАРШИЙ АС",                    "en": "SENIOR ACE",             "badge": "XI",   "reward_coins": 350},
	{"id": 12, "xp": 20000, "ua": "КОМАНДИР ЛАНКИ",                "en": "FLIGHT COMMANDER",       "badge": "XII",  "reward_coins": 400},
	{"id": 13, "xp": 24500, "ua": "КОМАНДИР ЕСКАДРИЛЬЇ",           "en": "SQUADRON COMMANDER",     "badge": "XIII", "reward_coins": 480},
	{"id": 14, "xp": 29500, "ua": "ПОЛКОВНИК БПС",                 "en": "DRONE FORCE COLONEL",    "badge": "XIV",  "reward_coins": 600},
	{"id": 15, "xp": 36000, "ua": "МАРШАЛ «НЕБЕСНИЙ ГОРИЗОНТ»",    "en": "SKY HORIZON MARSHAL",    "badge": "XV",   "reward_coins": 900},
]

## 24 Tactical & Aviation Medals.
const MEDALS: Array[Dictionary] = [
	{"id": "first_blood",        "stat": "total_kills",         "req": 1,   "tier": "bronze",    "coins": 40,  "ua": "Перший контакт",          "en": "First Contact",         "desc_ua": "Знищити першу бойову ціль",                        "desc_en": "Destroy your first hostile target"},
	{"id": "armor_hunter",       "stat": "kills_armor",         "req": 10,  "tier": "silver",    "coins": 90,  "ua": "Мисливець за бронею",     "en": "Armor Hunter",          "desc_ua": "Знищити 10 одиниць бронетехніки",                  "desc_en": "Destroy 10 armored vehicles"},
	{"id": "tank_buster_ace",    "stat": "kills_armor",         "req": 35,  "tier": "gold",      "coins": 180, "ua": "Гроза танків",            "en": "Tank Buster Ace",       "desc_ua": "Знищити 35 одиниць бронетехніки",                  "desc_en": "Destroy 35 armored vehicles"},
	{"id": "sead_suppressor",    "stat": "kills_aa",            "req": 8,   "tier": "silver",    "coins": 100, "ua": "Подавлення ППО (SEAD)",   "en": "SEAD Suppressor",       "desc_ua": "Знищити 8 одиниць ППО / ЗРК",                      "desc_en": "Neutralize 8 AA / SAM units"},
	{"id": "sky_guardian",       "stat": "kills_air",           "req": 10,  "tier": "gold",      "coins": 160, "ua": "Вартовий неба",           "en": "Sky Guardian",          "desc_ua": "Перехопити 10 повітряних цілей",                   "desc_en": "Intercept 10 aerial targets"},
	{"id": "infantry_sweeper",   "stat": "kills_infantry",      "req": 25,  "tier": "bronze",    "coins": 80,  "ua": "Зачистка сектору",        "en": "Sector Sweeper",        "desc_ua": "Ліквідувати 25 піхотинців",                        "desc_en": "Neutralize 25 enemy infantry"},
	{"id": "engine_sniper",      "stat": "bda_engine_hits",     "req": 5,   "tier": "silver",    "coins": 110, "ua": "Хірург МТВ",              "en": "Engine Deck Surgeon",   "desc_ua": "5 влучань у моторний відсік (Mobility Kill)",      "desc_en": "Score 5 rear engine-deck mobility kills"},
	{"id": "ammo_cookoff",       "stat": "bda_ammo_cookoffs",   "req": 3,   "tier": "gold",      "coins": 150, "ua": "Детонація БК",            "en": "Ammo Rack Detonator",   "desc_ua": "Викликати 3 детонації боєкомплекту",               "desc_en": "Trigger 3 catastrophic ammo-rack cookoffs"},
	{"id": "cage_breaker",       "stat": "bda_cage_breaches",   "req": 5,   "tier": "silver",    "coins": 120, "ua": "Руйнівник «мангалів»",    "en": "Cope Cage Breaker",     "desc_ua": "Пробити 5 антидронових мангалів техніки",          "desc_en": "Breach 5 vehicle anti-drone cope cages"},
	{"id": "blinder_optics",     "stat": "bda_optics_kills",    "req": 4,   "tier": "silver",    "coins": 115, "ua": "Осліплення РЛС",          "en": "Radar Blinder",         "desc_ua": "Вивести з ладу оптику або РЛС 4 цілей",            "desc_en": "Disable optics or radar on 4 enemy units"},
	{"id": "ew_hunter",          "stat": "mobile_ew_kills",     "req": 3,   "tier": "gold",      "coins": 170, "ua": "Мисливець на РЕБ",        "en": "EW Stalker",            "desc_ua": "Знищити 3 мобільні станції РЕБ",                   "desc_en": "Destroy 3 mobile EW jamming trucks"},
	{"id": "fhss_ghost",         "stat": "fhss_hops",           "req": 10,  "tier": "bronze",    "coins": 85,  "ua": "Привид частот (FHSS)",    "en": "Frequency Ghost",       "desc_ua": "Виконати 10 успішних стрибків частоти під РЕБ",    "desc_en": "Execute 10 FHSS frequency hops under EW"},
	{"id": "relay_operator",     "stat": "relay_sorties",       "req": 3,   "tier": "silver",    "coins": 100, "ua": "Оператор ретранслятора",  "en": "Relay Link Operator",   "desc_ua": "Виконати 3 вильоти з роботою ретранслятора LOS",   "desc_en": "Complete 3 sorties utilizing Friendly Relay LOS"},
	{"id": "fiber_phantom",      "stat": "fiber_sorties",       "req": 3,   "tier": "silver",    "coins": 110, "ua": "Оптоволоконний фантом",   "en": "Fiber Optic Phantom",   "desc_ua": "Виконати 3 бойові вильоти на оптоволокні",         "desc_en": "Complete 3 combat sorties on fiber-optic tether"},
	{"id": "night_owl_flir",     "stat": "flir_kills",          "req": 8,   "tier": "silver",    "coins": 130, "ua": "Нічний сокіл (FLIR)",     "en": "Thermal Night Owl",     "desc_ua": "Уразити 8 цілей у режимі тепловізора FLIR",        "desc_en": "Score 8 kills using physical FLIR thermal optics"},
	{"id": "smoke_piercer",      "stat": "smoke_flir_kills",    "req": 3,   "tier": "gold",      "coins": 165, "ua": "Крізь дим",               "en": "Through The Smoke",     "desc_ua": "Уразити 3 цілі у FLIR крізь димову завісу",        "desc_en": "Hit 3 targets in FLIR through smoke screens"},
	{"id": "cuas_evader",        "stat": "cuas_kills",          "req": 6,   "tier": "silver",    "coins": 115, "ua": "Анти-антидрон",           "en": "Counter-C-UAS Ace",     "desc_ua": "Знищити 6 ворожих операторів дробовиків / РЕБ-рушниць", "desc_en": "Eliminate 6 C-UAS shotgun or EW-rifle troops"},
	{"id": "recon_strike_pro",   "stat": "recon_strike_chains", "req": 3,   "tier": "gold",      "coins": 190, "ua": "Майстер «Розвідка→Удар»", "en": "Recon-Strike Tactician","desc_ua": "Завершити 3 ланцюжки «Розвідка → Удар»",           "desc_en": "Complete 3 Recon -> Strike tactical chains"},
	{"id": "dam_diver",          "stat": "dam_dives",           "req": 3,   "tier": "silver",    "coins": 140, "ua": "Підкорювач ГЕС",          "en": "Mountain Dam Diver",    "desc_ua": "Виконати 3 вертикальні Dam Dive та тунелі ГЕС",    "desc_en": "Complete 3 Mountain Dam dives & spillway runs"},
	{"id": "contract_broker",    "stat": "contracts_completed", "req": 5,   "tier": "silver",    "coins": 130, "ua": "Виконавець контрактів",   "en": "Contract Specialist",   "desc_ua": "Виконати 5 щоденних бойових контрактів",           "desc_en": "Complete 5 procedural daily contracts"},
	{"id": "contract_legend",    "stat": "contracts_completed", "req": 20,  "tier": "legendary", "coins": 320, "ua": "Легенда контрактів",      "en": "Contract Legend",       "desc_ua": "Виконати 20 щоденних контрактів",                  "desc_en": "Complete 20 procedural daily contracts"},
	{"id": "iron_streak",        "stat": "daily_streak",        "req": 7,   "tier": "gold",      "coins": 220, "ua": "Залізна серія (7 днів)",  "en": "Iron 7-Day Streak",     "desc_ua": "Утримати серію щоденних завдань 7 днів поспіль",   "desc_en": "Maintain a 7-day daily challenge streak"},
	{"id": "veteran_sorties",    "stat": "sorties",             "req": 25,  "tier": "silver",    "coins": 140, "ua": "Ветеран 25 вильотів",     "en": "25-Sortie Veteran",     "desc_ua": "Здійснити 25 успішних вильотів",                   "desc_en": "Complete 25 operational sorties"},
	{"id": "sky_horizon_hero",   "stat": "rank_id",             "req": 12,  "tier": "legendary", "coins": 450, "ua": "Орден «Небесний Горизонт»","en": "Order of Sky Horizon",  "desc_ua": "Досягти звання Командира ланки (Ранг XII)",        "desc_en": "Reach Flight Commander (Rank XII)"},
]

static var _loaded: bool = false
static var _stats: Dictionary = {}
static var _unlocked_medals: Dictionary = {}


static func _ensure_loaded() -> void:
	if not _loaded:
		reload_from_disk()


static func reload_from_disk() -> void:
	_loaded = true
	_stats = {}
	_unlocked_medals = {}
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		var bak := ConfigFile.new()
		if bak.load(BACKUP_PATH) == OK:
			cfg = bak
			err = OK
	if err != OK:
		return
	var s_val: Variant = cfg.get_value("career", "stats", {})
	if s_val is Dictionary:
		_stats = (s_val as Dictionary).duplicate(true)
	var m_val: Variant = cfg.get_value("career", "medals", [])
	if m_val is Array:
		for mid in (m_val as Array):
			var sid := str(mid)
			if not sid.is_empty():
				_unlocked_medals[sid] = true


static func save_state() -> Error:
	_ensure_loaded()
	if OS.has_environment("DRONE_NO_RECORD"):
		return OK
	var dir_abs := ProjectSettings.globalize_path("user://config_G3")
	if not DirAccess.dir_exists_absolute(dir_abs):
		DirAccess.make_dir_recursive_absolute(dir_abs)
	var tmp_path := SAVE_PATH + ".tmp"
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "schema_version", SCHEMA_VERSION)
	cfg.set_value("career", "stats", _stats)
	cfg.set_value("career", "medals", _unlocked_medals.keys())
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


static func get_rank_info(xp_val: int) -> Dictionary:
	var xp := maxi(0, xp_val)
	var idx := 0
	for i in range(RANKS.size()):
		if xp >= int(RANKS[i]["xp"]):
			idx = i
	var rank: Dictionary = RANKS[idx]
	var cur_min := int(rank["xp"])
	var next_xp := xp
	var progress := 1.0
	if idx + 1 < RANKS.size():
		next_xp = int(RANKS[idx + 1]["xp"])
		var span := maxi(1, next_xp - cur_min)
		progress = clampf(float(xp - cur_min) / float(span), 0.0, 1.0)
	return {
		"xp": xp,
		"rank_idx": idx,
		"rank_id": int(rank["id"]),
		"rank_total": RANKS.size(),
		"badge": str(rank["badge"]),
		"rank_ua": str(rank["ua"]),
		"rank_en": str(rank["en"]),
		"next_xp": next_xp,
		"progress": progress,
		"reward_coins": int(rank["reward_coins"]),
	}


static func get_stat(key: String) -> int:
	_ensure_loaded()
	return maxi(0, int(_stats.get(key, 0)))


static func set_stat_max(key: String, value: int) -> void:
	_ensure_loaded()
	var prev := maxi(0, int(_stats.get(key, 0)))
	if value > prev:
		_stats[key] = value


static func increment_stat(key: String, delta: int = 1, auto_eval: bool = true) -> Array[Dictionary]:
	_ensure_loaded()
	if delta <= 0:
		return []
	_stats[key] = maxi(0, int(_stats.get(key, 0))) + delta
	if key in ["kills_armor", "kills_aa", "kills_infantry", "kills_air"]:
		_stats["total_kills"] = maxi(0, int(_stats.get("total_kills", 0))) + delta
	var newly := evaluate_medals() if auto_eval else ([] as Array[Dictionary])
	save_state()
	return newly


static func sync_from_global(menu_settings: Dictionary, daily_streak: int = 0) -> Array[Dictionary]:
	_ensure_loaded()
	var xp := maxi(0, int(menu_settings.get("career_xp", 0)))
	var rinfo := get_rank_info(xp)
	set_stat_max("rank_id", int(rinfo["rank_id"]))
	set_stat_max("kills_armor", int(menu_settings.get("career_kills_armor", 0)))
	set_stat_max("kills_aa", int(menu_settings.get("career_kills_aa", 0)))
	set_stat_max("kills_infantry", int(menu_settings.get("career_kills_infantry", 0)))
	set_stat_max("kills_air", int(menu_settings.get("career_kills_air", 0)))
	set_stat_max("sorties", int(menu_settings.get("career_sorties", 0)))
	var tot := get_stat("kills_armor") + get_stat("kills_aa") + get_stat("kills_infantry") + get_stat("kills_air")
	set_stat_max("total_kills", tot)
	if daily_streak > 0:
		set_stat_max("daily_streak", daily_streak)
	var newly := evaluate_medals()
	if not newly.is_empty():
		save_state()
	return newly


static func evaluate_medals() -> Array[Dictionary]:
	_ensure_loaded()
	var newly_awarded: Array[Dictionary] = []
	for m in MEDALS:
		var mid := str(m["id"])
		if _unlocked_medals.has(mid):
			continue
		var stat_k := str(m["stat"])
		var req := int(m["req"])
		if get_stat(stat_k) >= req:
			_unlocked_medals[mid] = true
			newly_awarded.append(m)
	return newly_awarded


static func is_medal_unlocked(medal_id: String) -> bool:
	_ensure_loaded()
	return bool(_unlocked_medals.get(medal_id, false))


static func unlocked_medal_count() -> int:
	_ensure_loaded()
	return _unlocked_medals.size()


static func get_all_medals_status() -> Array[Dictionary]:
	_ensure_loaded()
	var out: Array[Dictionary] = []
	for m in MEDALS:
		var row := m.duplicate(true)
		var mid := str(m["id"])
		var cur := get_stat(str(m["stat"]))
		var req := int(m["req"])
		row["unlocked"] = _unlocked_medals.has(mid)
		row["progress"] = mini(cur, req)
		row["ratio"] = clampf(float(cur) / float(maxi(req, 1)), 0.0, 1.0)
		out.append(row)
	return out


static func format_medals_report(is_en: bool) -> String:
	_ensure_loaded()
	var lines: PackedStringArray = []
	lines.append("%s (%d/%d):" % [
		"TACTICAL MEDALS" if is_en else "ТАКТИЧНІ МЕДАЛІ ТА ВІДЗНАКИ",
		unlocked_medal_count(), MEDALS.size()
	])
	for m in get_all_medals_status():
		var mark := "★" if bool(m["unlocked"]) else "☆"
		var title := str(m["en"] if is_en else m["ua"])
		var prog := "%d/%d" % [int(m["progress"]), int(m["req"])]
		lines.append("  %s %s [%s]" % [mark, title, prog])
	return "\n".join(lines)


static func qa_reset() -> void:
	_loaded = true
	_stats = {}
	_unlocked_medals = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	if FileAccess.file_exists(BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_PATH))
