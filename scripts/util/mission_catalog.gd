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

	var cspec := _campaign_spec(clampi(mission_id, 1, 4), is_en)
	cspec["reward_coins"] = int(round(float(cspec["reward_coins"]) * diff_mult))
	cspec["reward_xp"] = int(round(float(cspec["reward_xp"]) * diff_mult))
	cspec["map_brief"] = map_brief
	return cspec


static func _campaign_spec(mission_id: int, is_en: bool) -> Dictionary:
	match mission_id:
		1:
			return {
				"code": "TAC-01",
				"title": "Trench & Sector Sweep" if is_en else "Зачистка опорного сектора",
				"difficulty": "Easy" if is_en else "Легка",
				"color": Color("79a58a"),
				"stages": [
					"1. Recon forward patrol zones" if is_en else "1. Розвідка передових позицій",
					"2. Neutralize hostile squad targets" if is_en else "2. Ураження живої сили противника",
					"3. Confirm zero remaining threats" if is_en else "3. Підтвердження чистоти сектора",
				],
				"win_condition": "Neutralize all primary infantry targets." if is_en else "Знищити всі основні цілі піхоти в секторі.",
				"fail_condition": "Time expires or all sortie airframes lost." if is_en else "Вичерпано час операції або втрачено всі борти.",
				"reward_coins": 180,
				"reward_xp": 320,
			}
		2:
			return {
				"code": "TAC-02",
				"title": "Armor Column Strike" if is_en else "Удар по бронеколоні",
				"difficulty": "Medium" if is_en else "Середня",
				"color": Color("e2c276"),
				"stages": [
					"1. Track armor route & bypass AA" if is_en else "1. Пошук колони на марші в обхід ППО",
					"2. Destroy MBT, IFV & APC vehicles" if is_en else "2. Знищення танка, БМП та БТР",
					"3. Suppress escorting AA crews" if is_en else "3. Зачистка супроводу й завершення вильоту",
				],
				"win_condition": "Eliminate all primary armored vehicles." if is_en else "Уразити всю основну бронетехніку колони.",
				"fail_condition": "Time expires or all sortie airframes lost." if is_en else "Вичерпано таймер місії або втрачено всі борти.",
				"reward_coins": 260,
				"reward_xp": 480,
			}
		3:
			return {
				"code": "TAC-03",
				"title": "Air Defense & Gunship" if is_en else "Подавлення ППО і вертольота",
				"difficulty": "Hard" if is_en else "Складна",
				"color": Color("e29a52"),
				"stages": [
					"1. Evade SAM lock on low deck" if is_en else "1. Маневрування на гранично малій висоті",
					"2. Destroy mobile SAM & SPAAG units" if is_en else "2. Знищення ЗРК та зенітних установок",
					"3. Intercept patrolling gunship heli" if is_en else "3. Перехоплення ударного гелікоптера",
				],
				"win_condition": "Destroy all SAM systems and enemy helicopter." if is_en else "Ліквідувати ЗРК та ворожий гелікоптер.",
				"fail_condition": "Air defense downs all airframes or timeout." if is_en else "Втрачено всі дрони від ППО або вичерпано час.",
				"reward_coins": 340,
				"reward_xp": 650,
			}
		_:
			return {
				"code": "TAC-04",
				"title": "Deep Intercept · Shahed" if is_en else "Перехоплення ударних БПЛА",
				"difficulty": "Ace" if is_en else "Екстрим",
				"color": Color("c96f67"),
				"stages": [
					"1. Climb to patrol altitude corridor" if is_en else "1. Набір висоти на перехоплення маршрутів",
					"2. Down high-speed Shahed / Delta-X UAVs" if is_en else "2. Збиття швидкісних ударних БПЛА",
					"3. Clear supporting SAM & recon drone" if is_en else "3. Ліквідація ЗРК та БПЛА-розвідника",
				],
				"win_condition": "Intercept every strike UAV and air-defense battery." if is_en else "Знищити всі ударні БПЛА та прикриття ЗРК.",
				"fail_condition": "Timeout or loss of all airframes." if is_en else "Вичерпано ліміт часу або втрачено всі дрони.",
				"reward_coins": 460,
				"reward_xp": 900,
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
					"3. Exfiltrate to green extraction beacon" if is_en else "3. Вихід до зеленого маяка евакуації",
				],
				"win_condition": "Eliminate all strike targets and reach Exfil." if is_en else "Знищити цілі удару та повернутися на точку виходу.",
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
					"3. Return to Exfil zone" if is_en else "3. Повернення в зону виходу після ураження",
				],
				"win_condition": "Destroy strike targets through EW and exfiltrate." if is_en else "Уразити всі цілі під дією РЕБ і вийти на базу.",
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
					"3. Reach Exfil point after convoy wipe" if is_en else "3. Вихід у точку евакуації після розгрому колони",
				],
				"win_condition": "Destroy every vehicle in the supply convoy + Exfil." if is_en else "Знищити весь транспорт тилової колони та вийти.",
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
					"3. Return safely to Base Exfil" if is_en else "3. Повернення до зеленого маяка виходу",
				],
				"win_condition": "Destroy launcher + escort and hold Exfil." if is_en else "Знищити ПУ та супровід і дістатися точки виходу.",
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
					"3. Complete extraction to Exfil beacon" if is_en else "3. Відхід на точку евакуації",
				],
				"win_condition": "Eliminate all high-value targets & Exfil." if is_en else "Знищити всі пріоритетні цілі й завершити відхід.",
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
					"2. Intercept 3 incoming missile waves" if is_en else "2. Збиття 3 хвиль крилатих ракет на підльоті",
					"3. Prevent missiles from breaching perimeter" if is_en else "3. Не допустити прориву ракет крізь рубіж",
				],
				"win_condition": "Destroy every cruise missile wave." if is_en else "Перехопити всі хвилі крилатих ракет.",
				"fail_condition": "Missiles leak through perimeter or all drones lost." if is_en else "Прорив ракет за периметр або втрата всіх дронів.",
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
				"win_condition": "Stop the assault force before it reaches Strongpoint." if is_en else "Зупинити штурм ворога до опорного пункту.",
				"fail_condition": "Enemy armor breaches Strongpoint or all drones lost." if is_en else "Прорив техніки в опорний пункт або втрата дронів.",
				"reward_coins": 400,
				"reward_xp": 760,
			}
		_:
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
