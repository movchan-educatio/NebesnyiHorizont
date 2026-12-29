class_name MissionCatalog
extends RefCounted
## Structured mission catalog for Sky Horizon: campaign (TAC-01..04),
## special operations (OP-01..13), freestyle and flight school tutorials,
## with ordered stages, win/fail conditions, coin/XP rewards, and map-specific briefs.


static func get_map_brief(map_id: String, is_en: bool) -> String:
	match map_id:
		"airport":
			return "Donetsk Airport (2100×2100 m): open hangars A/B/C, Terminal, Control Tower & Runway 08/26." \
					if is_en else "Аеропорт ДАП (2100×2100 м): вільні ангари A/B/C, Новий термінал, вежа та Смуга 08/26."
		"promzona_plavni":
			return "Promzona & Wetlands (3× 2.3 km): industrial north depots, river dikes, concrete/timber bridges & outer marsh outposts." \
					if is_en else "Промзона + Плавні (3× 2.3 км): північні цехи, дамби, мости через канал та зовнішні плавні."
		"lis_forest_freestyle":
			return "Forest River Valley (3× 1.9 km): dense conifer banks, winding river channel & outer forest outposts." \
					if is_en else "Ліс (3× 1.9 км): хвойні береги, звивисте русло річки та зовнішні лісові опорні пункти."
		"ruins":
			return "Industrial Ruins (3× 1.7 km): bombed avenue viaducts, perimeter ring road & 8 outer industrial blocks." \
					if is_en else "Руїни (3× 1.7 км): зруйновані проспекти, кільцева траса та 8 зовнішніх промислових кварталів."
		"oilrig":
			return "Offshore Archipelago (3× 3.3 km): central rig 30-gate course, 4 satellite platforms & 3 sea tankers." \
					if is_en else "Нафтова платформа (3× 3.3 км): траса 30 воріт, 4 супутні вишки й 3 танкери у відкритому морі."
		"mountain_dam":
			return "Mountain Hydro Dam & Canyon: 124 m vertical Dam Dive, 3 fly-through spillway tunnels, reservoir & tactical canyon plateaus." \
					if is_en else "Гірська ГЕС / Каньйон: 124 м вертикальний Dam Dive, 3 наскрізні тунелі водоскидів, водосховище й бойові тераси."
	return "Open tactical sector." if is_en else "Тактичний сектор."


static func get_spec(play_mode: int, mission_id: int, special_id: int,
		map_id: String, is_en: bool = false, difficulty: int = 1) -> Dictionary:
	var diff_mult := 1.0 if difficulty == 1 else (0.8 if difficulty == 0 else 1.35)
	var map_brief := get_map_brief(map_id, is_en)

	if play_mode == Global.PlayMode.TUTORIAL:
		return {
			"code": "ACAD",
			"title": "Pilot Academy" if is_en else "Школа пілота FPV",
			"difficulty": "Training" if is_en else "Навчання",
			"color": Color("79a58a"),
			"stages": [
				"1. Arm motors & throttle hover" if is_en else "1. Армінг і зависання на газі",
				"2. Gates, slalom & window pass" if is_en else "2. Ворота, слалом і проліт у вікно",
				"3. Precision brake & pad landing" if is_en else "3. Гальмування і точна посадка",
			],
			"win_condition": "Complete all 10 flight modules." if is_en else "Пройти всі 10 модулів польоту.",
			"fail_condition": "None (instant pad reset)." if is_en else "Без обмежень (миттєвий ресет на базу).",
			"reward_coins": 120,
			"reward_xp": 250,
			"map_brief": map_brief,
		}

	if play_mode == Global.PlayMode.TRAINING:
		return {
			"code": "FREE",
			"title": "Freestyle & Time Attack" if is_en else "Фрістайл і траса на час",
			"difficulty": "Open" if is_en else "Вільна",
			"color": Color("58b4d1"),
			"stages": [
				"1. Take off & clear gate sequence" if is_en else "1. Зліт і проходження воріт за маршрутом",
				"2. Fly through hangars / bridges" if is_en else "2. Прольоти крізь ангари, мости й отвори",
				"3. Cross Finish gate for S/A lap" if is_en else "3. Фініш для рекорду кола S/A",
			],
			"win_condition": "Complete the gate circuit before par time." if is_en else "Замкнути коло воріт із найкращим часом.",
			"fail_condition": "Airframe intact — reset at any time [R]." if is_en else "Безлімітні спроби (ресет [R] у будь-який момент).",
			"reward_coins": 110,
			"reward_xp": 200,
			"map_brief": map_brief,
		}

	if special_id > 0:
		var spec := _special_spec(special_id, is_en)
		spec["reward_coins"] = int(round(float(spec["reward_coins"]) * diff_mult))
		spec["reward_xp"] = int(round(float(spec["reward_xp"]) * diff_mult))
		spec["map_brief"] = map_brief
		return spec

	var cspec := _campaign_spec(clampi(mission_id, 1, 20), is_en)
	cspec["reward_coins"] = int(round(float(cspec["reward_coins"]) * diff_mult))
	cspec["reward_xp"] = int(round(float(cspec["reward_xp"]) * diff_mult))
	cspec["map_brief"] = map_brief
	return cspec


const CAMPAIGN_COUNT := 20

const CAMPAIGN_TABLE := [
	# 1..4: Core Campaign
	{"id": 1,  "arch": 1, "extra_inf": 0, "extra_veh": 0, "diff_en": "Easy",   "diff_ua": "Легка",   "col": "79a58a", "coins": 180, "xp": 320,
	 "en": "Trench & Sector Sweep",      "ua": "Зачистка опорного сектора",
	 "win_en": "Neutralize all primary infantry targets.", "win_ua": "Знищити всі основні цілі піхоти в секторі."},
	{"id": 2,  "arch": 2, "extra_inf": 0, "extra_veh": 0, "diff_en": "Medium", "diff_ua": "Середня", "col": "e2c276", "coins": 240, "xp": 440,
	 "en": "Armor Column Strike",        "ua": "Удар по бронеколоні",
	 "win_en": "Eliminate all primary armored vehicles.",  "win_ua": "Уразити всю основну бронетехніку колони."},
	{"id": 3,  "arch": 3, "extra_inf": 0, "extra_veh": 0, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 300, "xp": 560,
	 "en": "Air Defense & Gunship",      "ua": "Подавлення ППО і вертольота",
	 "win_en": "Destroy SAM units and enemy gunship.",     "win_ua": "Ліквідувати ЗРК та ворожий гелікоптер."},
	{"id": 4,  "arch": 4, "extra_inf": 0, "extra_veh": 0, "diff_en": "Hard",   "diff_ua": "Складна", "col": "c96f67", "coins": 340, "xp": 640,
	 "en": "Deep Intercept · Shahed",    "ua": "Перехоплення ударних БПЛА",
	 "win_en": "Intercept all hostile strike drones.",     "win_ua": "Перехопити всі ударні БПЛА на маршруті."},
	# 5..8: Escalation
	{"id": 5,  "arch": 1, "extra_inf": 2, "extra_veh": 0, "diff_en": "Easy",   "diff_ua": "Легка",   "col": "79a58a", "coins": 220, "xp": 400,
	 "en": "Sniper Overwatch Sweep",     "ua": "Зачистка снайперських точок",
	 "win_en": "Clear forward patrol & overwatch squads.", "win_ua": "Знешкодити патрулі та снайперські розрахунки."},
	{"id": 6,  "arch": 2, "extra_inf": 2, "extra_veh": 0, "diff_en": "Medium", "diff_ua": "Середня", "col": "e2c276", "coins": 280, "xp": 520,
	 "en": "Mechanized Vanguard",        "ua": "Механізований авангард",
	 "win_en": "Destroy vanguard armor and escort squad.", "win_ua": "Знищити передову бронетехніку та супровід."},
	{"id": 7,  "arch": 3, "extra_inf": 1, "extra_veh": 0, "diff_en": "Medium", "diff_ua": "Середня", "col": "e2c276", "coins": 320, "xp": 600,
	 "en": "Low-Deck SEAD Corridor",     "ua": "Прорив коридору ППО",
	 "win_en": "Suppress air-defense cover & air threat.", "win_ua": "Подавити прикриття ППО та повітряну ціль."},
	{"id": 8,  "arch": 4, "extra_inf": 1, "extra_veh": 0, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 360, "xp": 680,
	 "en": "High-Altitude Pursuit",      "ua": "Висотне перехоплення",
	 "win_en": "Track and down hostile UAV wave.",         "win_ua": "Виявити й збити хвилю ворожих БПЛА."},
	# 9..12: Mid-Campaign
	{"id": 9,  "arch": 1, "extra_inf": 3, "extra_veh": 1, "diff_en": "Medium", "diff_ua": "Середня", "col": "e2c276", "coins": 350, "xp": 660,
	 "en": "Forward Depot Raid",         "ua": "Рейд на передовий склад",
	 "win_en": "Eliminate depot garrison and APC guard.",  "win_ua": "Знищити гарнізон складу та охоронний БТР."},
	{"id": 10, "arch": 2, "extra_inf": 2, "extra_veh": 1, "diff_en": "Medium", "diff_ua": "Середня", "col": "e2c276", "coins": 380, "xp": 720,
	 "en": "Supply Convoy Ambush",       "ua": "Засідка на колону постачання",
	 "win_en": "Halt the convoy and destroy all armor.",   "win_ua": "Зупинити колону та знищити всю техніку."},
	{"id": 11, "arch": 2, "extra_inf": 0, "extra_veh": 2, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 420, "xp": 800,
	 "en": "Heavy Tank Breakthrough",    "ua": "Танковий прорив",
	 "win_en": "Stop the heavy armored push.",             "win_ua": "Зупинити важку танкову групу на прориві."},
	{"id": 12, "arch": 3, "extra_inf": 2, "extra_veh": 1, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 450, "xp": 860,
	 "en": "Hunter-Killer Sortie",       "ua": "Полювання на авіацію",
	 "win_en": "Neutralize gunship and ground escort.",    "win_ua": "Знищити гелікоптер і наземне прикриття."},
	# 13..16: Veteran Ops
	{"id": 13, "arch": 1, "extra_inf": 4, "extra_veh": 1, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 470, "xp": 900,
	 "en": "Fortified Strongpoint",      "ua": "Штурм укріпрайону",
	 "win_en": "Clear all entrenched squads and armor.",   "win_ua": "Зачистити укріпрайон від піхоти й техніки."},
	{"id": 14, "arch": 4, "extra_inf": 2, "extra_veh": 1, "diff_en": "Hard",   "diff_ua": "Складна", "col": "e29a52", "coins": 500, "xp": 960,
	 "en": "Drone Launch Site Strike",   "ua": "Удар по точці запуску БПЛА",
	 "win_en": "Down strike UAVs and destroy launch team.","win_ua": "Збити ударні БПЛА та знищити розрахунок."},
	{"id": 15, "arch": 2, "extra_inf": 3, "extra_veh": 2, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "c96f67", "coins": 540, "xp": 1050,
	 "en": "Iron Fist Counterattack",    "ua": "Контратака бронегрупи",
	 "win_en": "Break the reinforced armored column.",     "win_ua": "Розбити посилену бронегрупу на марші."},
	{"id": 16, "arch": 3, "extra_inf": 3, "extra_veh": 1, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "c96f67", "coins": 580, "xp": 1120,
	 "en": "No-Fly Zone Enforcement",    "ua": "Закрите небо",
	 "win_en": "Clear gunship, SAM cover & ground guard.", "win_ua": "Знищити гелікоптер, ППО та наземну охорону."},
	# 17..20: Ace Finale
	{"id": 17, "arch": 4, "extra_inf": 3, "extra_veh": 1, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "c96f67", "coins": 610, "xp": 1180,
	 "en": "Midnight Swarm Defense",     "ua": "Відбиття дронової хвилі",
	 "win_en": "Intercept swarm drones & ground support.", "win_ua": "Перехопити рій БПЛА та наземну підтримку."},
	{"id": 18, "arch": 2, "extra_inf": 4, "extra_veh": 2, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "c96f67", "coins": 650, "xp": 1260,
	 "en": "Combined Arms Gauntlet",     "ua": "Загальновійськовий прорив",
	 "win_en": "Destroy full mechanized assault group.",   "win_ua": "Знищити повну механізовану штурмову групу."},
	{"id": 19, "arch": 3, "extra_inf": 4, "extra_veh": 2, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "c96f67", "coins": 700, "xp": 1380,
	 "en": "Command Sector Collapse",    "ua": "Удар по командному вузлу",
	 "win_en": "Eliminate HQ armor, air cover & guards.",  "win_ua": "Ліквідувати штабну техніку, авіацію й охорону."},
	{"id": 20, "arch": 3, "extra_inf": 5, "extra_veh": 2, "diff_en": "Ace",    "diff_ua": "Екстрим", "col": "d94e4e", "coins": 800, "xp": 1600,
	 "en": "Operation Sky Horizon",      "ua": "Операція «Sky Horizon»",
	 "win_en": "Complete the final combined-arms sortie.", "win_ua": "Знищити фінальне угруповання в секторі."},
]


static func get_campaign_entry(mission_id: int) -> Dictionary:
	var idx := clampi(mission_id, 1, CAMPAIGN_COUNT) - 1
	return CAMPAIGN_TABLE[idx]


static func get_campaign_archetype(mission_id: int) -> int:
	return int(get_campaign_entry(mission_id).get("arch", 1))


static func _campaign_spec(mission_id: int, is_en: bool) -> Dictionary:
	var row := get_campaign_entry(mission_id)
	var mid := int(row["id"])
	var arch := int(row["arch"])
	var stages_en: Array[String]
	var stages_ua: Array[String]
	match arch:
		1:
			stages_en = ["1. Recon forward patrol zones", "2. Neutralize hostile squads", "3. Confirm sector clear"]
			stages_ua = ["1. Розвідка передових позицій", "2. Ураження живої сили та підкріплень", "3. Підтвердження чистоти сектора"]
		2:
			stages_en = ["1. Track armor route & bypass AA", "2. Destroy MBT, IFV & APC vehicles", "3. Clear escorting units"]
			stages_ua = ["1. Пошук колони на марші в обхід ППО", "2. Знищення танків, БМП та БТР", "3. Зачистка супроводу й завершення вильоту"]
		3:
			stages_en = ["1. Evade SAM lock on low deck", "2. Destroy air-defense & armor cover", "3. Down patrolling gunship"]
			stages_ua = ["1. Маневрування на гранично малій висоті", "2. Подавлення ППО та наземного прикриття", "3. Перехоплення ударного гелікоптера"]
		_:
			stages_en = ["1. Climb to patrol altitude corridor", "2. Intercept hostile strike UAVs", "3. Neutralize remaining ground support"]
			stages_ua = ["1. Набір висоти на перехоплення маршрутів", "2. Перехоплення ударних БПЛА", "3. Зачистка залишкових цілей"]
	return {
		"code": "TAC-%02d" % mid,
		"title": str(row["en"]) if is_en else str(row["ua"]),
		"difficulty": str(row["diff_en"]) if is_en else str(row["diff_ua"]),
		"color": Color(str(row["col"])),
		"stages": stages_en if is_en else stages_ua,
		"win_condition": str(row["win_en"]) if is_en else str(row["win_ua"]),
		"fail_condition": "Time expires or all sortie airframes lost." if is_en else "Вичерпано час операції або втрачено всі борти.",
		"reward_coins": int(row["coins"]),
		"reward_xp": int(row["xp"]),
		"archetype": arch,
		"extra_inf": int(row["extra_inf"]),
		"extra_veh": int(row["extra_veh"]),
	}


static func _special_spec(special_id: int, is_en: bool) -> Dictionary:
	match special_id:
		1:
			return {
				"code": "OP-01",
				"title": "Deep Recon" if is_en else "Розвідка секторів",
				"difficulty": "Easy" if is_en else "Легка",
				"color": Color("79a58a"),
				"stages": [
					"1. Fly into Recon Zone 1/3 & hold" if is_en else "1. Зайняти зону розвідки 1/3 та втримати",
					"2. Survey Zone 2/3 bypassing sentries" if is_en else "2. Обстежити зону 2/3 в обхід засідок",
					"3. Complete Zone 3/3 transmission" if is_en else "3. Передати дані із зони 3/3",
				],
				"win_condition": "Hold each of the 3 recon zones in order." if is_en else "Послідовно просканувати всі 3 зони розвідки.",
				"fail_condition": "All airframes lost or mission timeout." if is_en else "Втрачено всі борти або вичерпано час.",
				"reward_coins": 200,
				"reward_xp": 350,
			}
		2:
			return {
				"code": "OP-02",
				"title": "Convoy Escort" if is_en else "Супровід колони",
				"difficulty": "Medium" if is_en else "Середня",
				"color": Color("e2c276"),
				"stages": [
					"1. Stay within escort leash radius" if is_en else "1. Триматись у радіусі прикриття колони",
					"2. Neutralize ambush APC & infantry" if is_en else "2. Знищити засідки й ворожу броню на шляху",
					"3. Guide friendly truck to arrival zone" if is_en else "3. Довести дружній транспорт до точки прибуття",
				],
				"win_condition": "Friendly convoy reaches destination safely." if is_en else "Колона прибуває у точку призначення цілою.",
				"fail_condition": "Convoy destroyed or drone strays too far (>12 s)." if is_en else "Колону знищено або втрачено контакт понад 12 с.",
				"reward_coins": 280,
				"reward_xp": 520,
			}
		3:
			return {
				"code": "OP-03",
				"title": "Pilot Extraction" if is_en else "Евакуація пілота",
				"difficulty": "Medium" if is_en else "Середня",
				"color": Color("e2c276"),
				"stages": [
					"1. Reach crash beacon & clear guards" if is_en else "1. Прорватися до маяка пілота та зачистити охорону",
					"2. Hold LZ 3 s to pick up pilot" if is_en else "2. Зависнути 3 с у зоні підбору пілота",
					"3. Return to base LZ without crashing" if is_en else "3. Доставити пілота на базу евакуації",
				],
				"win_condition": "Extract pilot and hold Base LZ 3 s." if is_en else "Забрати пілота і повернутися на майданчик бази.",
				"fail_condition": "All airframes lost or timeout before extraction." if is_en else "Втрачено всі борти або не встигли до кінця таймера.",
				"reward_coins": 290,
				"reward_xp": 540,
			}
		4:
			return {
				"code": "OP-04",
				"title": "Cargo Supply Drop" if is_en else "Доставка вантажу",
				"difficulty": "Easy" if is_en else "Легка",
				"color": Color("79a58a"),
				"stages": [
					"1. Approach supply depot & hover 2 s" if is_en else "1. Забрати контейнер на складі (утримання 2 с)",
					"2. Bypass enemy ambush corridor" if is_en else "2. Пройти коридор у обхід ворожих точок",
					"3. Deliver cargo to frontline beacon" if is_en else "3. Доставити вантаж до передового маяка",
				],
				"win_condition": "Pick up cargo and deliver to target zone." if is_en else "Забрати вантаж і доставити в точку призначення.",
				"fail_condition": "All airframes lost or time limit reached." if is_en else "Втрачено всі дрони або вичерпано час.",
				"reward_coins": 220,
				"reward_xp": 390,
			}
		5:
			return {
				"code": "OP-05",
				"title": "Night Precision Strike" if is_en else "Нічний точковий удар",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("c96f67"),
				"stages": [
					"1. Navigate low in darkness [N/NVG]" if is_en else "1. Проникнення вночі на малій висоті",
					"2. Destroy SAM & BMP targets" if is_en else "2. Знищення ЗРК та БМП у секторі",
					"3. Destroy the remaining marked targets" if is_en else "3. Знищити решту позначених цілей",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "Time expires or all drones destroyed." if is_en else "Вичерпано час або втрачено всі апарати.",
				"reward_coins": 340,
				"reward_xp": 620,
			}
		6:
			return {
				"code": "OP-06",
				"title": "EW Corridor Breach" if is_en else "Прорив зони РЕБ",
				"difficulty": "Extreme" if is_en else "Екстрим",
				"color": Color("c96f67"),
				"stages": [
					"1. Push through active jamming domes" if is_en else "1. Прохід крізь куполи РЕБ (фіксуйте орієнтири)",
					"2. Neutralize SAM & armored guards" if is_en else "2. Знищення ЗРК і бронетехніки прикриття",
					"3. Destroy the remaining marked targets" if is_en else "3. Знищити решту позначених цілей",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "Signal blackout crash, all drones lost or timeout." if is_en else "Втрата керування в РЕБ, втрата всіх бортів або таймер.",
				"reward_coins": 410,
				"reward_xp": 780,
			}
		7:
			return {
				"code": "OP-07",
				"title": "Rear Supply Ambush" if is_en else "Тилова колона постачання",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("e29a52"),
				"stages": [
					"1. Intercept BTR-80, MT-LB & supply trucks" if is_en else "1. Перехоплення БТР-80, тягача і вантажівок",
					"2. Dodge mobile AA & recon patrols" if is_en else "2. Ухилення від зеніток та вогню охорони",
					"3. Destroy the remaining marked targets" if is_en else "3. Знищити решту позначених цілей",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "Timeout or loss of all airframes." if is_en else "Вичерпано час або втрачено всі борти.",
				"reward_coins": 360,
				"reward_xp": 680,
			}
		8:
			return {
				"code": "OP-08",
				"title": "Launcher Hunt" if is_en else "Полювання на пускову установку",
				"difficulty": "Extreme" if is_en else "Екстрим",
				"color": Color("c96f67"),
				"stages": [
					"1. Locate heavy launcher & BTR escort" if is_en else "1. Пошук важкої ПУ та броньованого супроводу",
					"2. Strike primary launcher & escort" if is_en else "2. Ураження пускової установки і прикриття",
					"3. Destroy the remaining marked targets" if is_en else "3. Знищити решту позначених цілей",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "Timeout or loss of all airframes." if is_en else "Втрачено всі дрони або вичерпано час.",
				"reward_coins": 420,
				"reward_xp": 820,
			}
		9:
			return {
				"code": "OP-09",
				"title": "Deep Strike Raid" if is_en else "Глибокий ударний рейд",
				"difficulty": "Extreme" if is_en else "Екстрим",
				"color": Color("c96f67"),
				"stages": [
					"1. Breaching outer AA & Spetsnaz screen" if is_en else "1. Прорив крізь зовнішнє ППО й спецназ",
					"2. Destroy launcher, SAM & armored group" if is_en else "2. Знищення ПУ, ЗРК, БТР і тягача в тилу",
					"3. Destroy the remaining marked targets" if is_en else "3. Знищити решту позначених цілей",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "All drones destroyed or timeout." if is_en else "Втрачено всі борти або вичерпано час.",
				"reward_coins": 500,
				"reward_xp": 980,
			}
		10:
			return {
				"code": "OP-10",
				"title": "Cruise Missile Shield" if is_en else "Перехоплення крилатих ракет",
				"difficulty": "Extreme" if is_en else "Екстрим",
				"color": Color("c96f67"),
				"stages": [
					"1. Climb to 75–100 m intercept lane" if is_en else "1. Вихід на ешелон перехоплення 75–100 м",
					"2. Intercept six incoming waves" if is_en else "2. Перехопити шість хвиль ракет",
					"3. Prevent missiles from breaching perimeter" if is_en else "3. Не допустити прориву ракет крізь рубіж",
				],
				"win_condition": "Survive six waves with fewer than five breaches." if is_en else "Вистояти шість хвиль, допустивши менше п’яти проривів.",
				"fail_condition": "Five breaches, timeout or all drones lost." if is_en else "П’ять проривів, час вийшов або втрачено всі борти.",
				"reward_coins": 480,
				"reward_xp": 940,
			}
		11:
			return {
				"code": "OP-11",
				"title": "Dual Convoy Cover" if is_en else "Прикриття двох колон",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("e29a52"),
				"stages": [
					"1. Track Convoy A and Convoy B" if is_en else "1. Одночасне прикриття колон A і B",
					"2. Eliminate ambush APCs & infantry" if is_en else "2. Знищення засідок уздовж обох маршрутів",
					"3. Both convoys reach destination zones" if is_en else "3. Обидві колони доходять до фінішу",
				],
				"win_condition": "Both friendly trucks survive to arrival." if is_en else "Обидві колони досягають фінішу без втрат.",
				"fail_condition": "Either convoy destroyed or strayed >12 s." if is_en else "Знищено будь-яку колону або втрачено супровід >12 с.",
				"reward_coins": 390,
				"reward_xp": 740,
			}
		12:
			return {
				"code": "OP-12",
				"title": "Dawn Base Defense" if is_en else "Світанкова оборона рубежу",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("e29a52"),
				"stages": [
					"1. Spot approaching enemy assault column" if is_en else "1. Перехоплення штурмової колони на підступах",
					"2. Destroy BMP, BTR & tank before Strongpoint" if is_en else "2. Знищення БМП, БТР і танка до рубежу",
					"3. Clear remaining assault infantry" if is_en else "3. Зачистка залишків штурмової піхоти",
				],
				"win_condition": "Destroy all required targets." if is_en else "Знищити всі обов’язкові цілі.",
				"fail_condition": "Timeout or all drones lost." if is_en else "Час вийшов або втрачено всі борти.",
				"reward_coins": 400,
				"reward_xp": 760,
			}
		13:
			return {
				"code": "OP-13",
				"title": "Combat SAR Landing" if is_en else "Рятувальна посадка SAR",
				"difficulty": "Medium" if is_en else "Середня",
				"color": Color("e2c276"),
				"stages": [
					"1. Secure Crash LZ guards & land 2.5 s" if is_en else "1. Очистити зону порятунку та сісти на 2.5 с",
					"2. Extract crew onboard drone" if is_en else "2. Евакуація екіпажу з під вогню",
					"3. Touch down gently on Base LZ 2.5 s" if is_en else "3. М’яка посадка на майданчику бази (2.5 с)",
				],
				"win_condition": "Land on rescue zone and return to Base LZ." if is_en else "Сісти в рятувальній зоні та повернутися на базу.",
				"fail_condition": "Hard crash or timeout." if is_en else "Критичне падіння борту або вичерпано час.",
				"reward_coins": 320,
				"reward_xp": 600,
			}
		_:
			return {
				"code": "OP-14",
				"title": "Recon -> Strike Chain" if is_en else "Ланцюжок «Розвідка → Удар»",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("c96f67"),
				"stages": [
					"1. Scan & mark all HVTs (FLIR cuts through smoke)" if is_en else "1. Знайти й позначити всі HVT (FLIR бачить крізь дим)",
					"2. Neutralize Mobile EW & Radar handoff" if is_en else "2. Придушити мобільний РЕБ та РЛС-наведення",
					"3. Strike and destroy all marked HVTs" if is_en else "3. Завдати удар та знищити всі позначені цілі",
				],
				"win_condition": "Mark all HVTs in Recon phase and eliminate them in Strike phase." if is_en else "Позначити всі HVT у фазі Розвідки та знищити у фазі Удару.",
				"fail_condition": "All drones lost or timeout." if is_en else "Втрачено всі дрони або вичерпано час.",
				"reward_coins": 460,
				"reward_xp": 880,
			}
