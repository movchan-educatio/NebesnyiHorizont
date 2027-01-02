extends Node

const LocScript = preload("res://scripts/util/localization_manager.gd")
const ExplosionScript = preload("res://combat/explosion.gd")
const CareerProgressionScript = preload("res://scripts/career/career_progression.gd")
const ContractManagerScript = preload("res://scripts/career/contract_manager.gd")

signal game_mode_changed
signal leaderboard_requested
signal hud_layout_changed


enum GameMode {FREE, RACE}
enum RaceState {START, RACE, END}
enum PlayMode { TRAINING = 0, COMBAT = 1, TUTORIAL = 3 }
enum Difficulty { RECRUIT = 0, OPERATOR = 1, ACE = 2 }

var difficulty: int = Difficulty.OPERATOR


var packed_popup := preload("res://GUI/ConfirmationPopup.tscn")

var log_path := "user://output.log"

var startup := true

var highscore_path := "user://highscores.sav"

var config_dir_old := "user://config"
var config_dir := "user://config_G3"
var replay_dir_old := "user://replays"
var replay_dir := "user://replays_G3"

var game_mode: int = GameMode.FREE: set = set_game_mode
var active_track: Track = null

## Currently selected gameplay mode, chosen in the main menu and consumed by
## CourseLevel when it starts.
var play_mode: int = PlayMode.TUTORIAL
## Standalone combat-training sortie: TRAINING mode with one tutorial target and
## an explicit three-step guide instead of the freestyle ring course.  It never
## touches campaign records.
var combat_training: bool = false
## Current combat mission stage (1 = Recon Sector, 2 = Armor Column, 3 = Rotary Target, 4 = Aerial Intercept).
var combat_mission: int = 1
## Special operations are standalone sorties, not campaign records.  0 means a
## normal campaign mission; 1-9 select the original ops; 10 is the cruise
## missile intercept wave defence mission.
var special_mission: int = 0
const SPECIAL_MISSION_NAMES := {
	1: "РОЗВІДКА",
	2: "СУПРОВІД",
	3: "ЕВАКУАЦІЯ",
	4: "ДОСТАВКА ВАНТАЖУ",
	5: "НІЧНИЙ ВИЛІТ",
	6: "ПРОРИВ РЕБ",
	7: "ТИЛОВА КОЛОНА",
	8: "РАКЕТНИЙ КОМПЛЕКС",
	9: "ГЛИБОКИЙ ТИЛ",
	10: "ПЕРЕХОПЛЕННЯ РАКЕТ",
	11: "ПОДВІЙНИЙ КОНВОЙ",
	12: "ОБОРОНА ДО СВІТАНКУ",
	13: "ПОШУК І ПОРЯТУНОК",
	14: "РОЗВІДКА → УДАР",
}
const SPECIAL_MISSION_NAMES_EN := {
	1: "RECONNAISSANCE",
	2: "CONVOY ESCORT",
	3: "PILOT EXTRACTION",
	4: "CARGO DELIVERY",
	5: "NIGHT STRIKE",
	6: "EW BREACH",
	7: "REAR-AREA CONVOY",
	8: "BALLISTIC LAUNCHER",
	9: "DEEP-STRIKE OPERATION",
	10: "CRUISE MISSILE INTERCEPT",
	11: "DUAL CONVOY ESCORT",
	12: "HOLD UNTIL DAWN",
	13: "SEARCH & RESCUE",
	14: "RECON -> STRIKE",
}


func _is_english() -> bool:
	return LocScript.get_language() == LocScript.Language.EN


func get_special_mission_name(mission_id: int = -1) -> String:
	var id := special_mission if mission_id < 0 else mission_id
	if _is_english():
		return str(SPECIAL_MISSION_NAMES_EN.get(id, "SPECIAL OPERATION"))
	return str(SPECIAL_MISSION_NAMES.get(id, "СПЕЦОПЕРАЦІЯ"))
## Set by the results screen when "Next mission" is pressed.  The next level
## shows its briefing overlay before flight so the campaign flows
## briefing -> mission -> debriefing without a trip to the main menu.
var chain_briefing_pending: bool = false
## 20-minute time limit (in seconds) for each combat mission.
const COMBAT_TIME_LIMIT := 1200.0
## Small set of menu-only preferences (haptics, defaults, ...).
var menu_settings := {"haptics_enabled": true, "drone_preset": 10,
		"mp_callsign": "", "mp_mode": "", "mp_relay_url": "",
		"stock_fleet_order_v4": false,
		"freestyle_paint": {},
		"selected_mode": PlayMode.TUTORIAL, "selected_mission": 1, "selected_special": 0,
		"selected_map": "ruins", "difficulty": 1, "drone_weapon": "none",
		"radio_chatter_mode": 2,
		"fiber_optic_mode": false,
		"flank_spawn": false,
		"workshop_env_style": "studio",
		"operator_first_person_launch": true,
		"touch_floating_sticks": false, "touch_left_spring": false,
		"touch_input_mode": "auto",
		"touch_sensitivity": 1.0, "touch_expo": 0.20,
		"touch_deadzone": 0.04, "touch_smoothing": 0.0,
		"touch_layout_positions": {}, "touch_layout_scale": 1.0,
		"hud_custom_layout": {},
		"career_xp": 0, "career_kills_armor": 0, "career_kills_aa": 0,
		"career_kills_infantry": 0, "career_kills_air": 0,
		"career_sorties": 0, "career_hits": 0, "career_drops": 0}

## Currently selected drone preset (index into DroneCatalog.PRESETS).
## Defaults to stock remodeled Freestyle 3" (10), followed by 5" (11) and 7" (12).
var drone_preset: int = 10

## Target scene to return to from the calibration wizard (e.g. ControlsScreen).
## If empty, defaults to MainMenu.
var calibration_return_scene := ""

## Target scene to return to from Drone Workshop and optional initial drone preset.
var workshop_return_scene := ""
var workshop_initial_preset: int = -1


func get_difficulty_name() -> String:
	var is_en := _is_english()
	match difficulty:
		Difficulty.RECRUIT: return "RECRUIT" if is_en else "РЕКРУТ"
		Difficulty.OPERATOR: return "OPERATOR" if is_en else "ОПЕРАТОР"
		Difficulty.ACE: return "ACE" if is_en else "АС"
		_: return "OPERATOR" if is_en else "ОПЕРАТОР"


func get_difficulty_time_limit() -> float:
	match difficulty:
		Difficulty.RECRUIT: return COMBAT_TIME_LIMIT * 1.25 # 25 хв
		Difficulty.OPERATOR: return COMBAT_TIME_LIMIT        # 20 хв
		Difficulty.ACE: return COMBAT_TIME_LIMIT * 0.75      # 15 хв
		_: return COMBAT_TIME_LIMIT


func get_difficulty_wind_scale() -> float:
	match difficulty:
		Difficulty.RECRUIT: return 0.45
		Difficulty.OPERATOR: return 1.0
		Difficulty.ACE: return 1.45
		_: return 1.0


func get_difficulty_score_multiplier() -> float:
	match difficulty:
		Difficulty.RECRUIT: return 1.0
		Difficulty.OPERATOR: return 1.25
		Difficulty.ACE: return 1.75
		_: return 1.0


func get_difficulty_enemy_accuracy_scale() -> float:
	match difficulty:
		Difficulty.RECRUIT: return 0.68
		Difficulty.OPERATOR: return 1.0
		Difficulty.ACE: return 1.35
		_: return 1.0


func get_difficulty_missile_speed_scale() -> float:
	match difficulty:
		Difficulty.RECRUIT: return 0.85
		Difficulty.OPERATOR: return 1.0
		Difficulty.ACE: return 1.22
		_: return 1.0


func get_difficulty_target_delta() -> int:
	match difficulty:
		Difficulty.RECRUIT: return -1
		Difficulty.OPERATOR: return 0
		Difficulty.ACE: return 2
		_: return 0


func get_difficulty_default_weather(_mission_id: int = 1, special_id: int = 0,
		map_name: String = "") -> int:
	if special_id == 5 or special_id == 12:
		return 3 # Night
	if difficulty == Difficulty.ACE:
		if special_id in [6, 9, 10]:
			return 2 # Storm
		if map_name in ["village", "wetlands", "promzona_plavni"]:
			return 1 # Rain
		return 4 # Dust
	return 0 # Clear


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("race_mode"):
		if game_mode == GameMode.FREE:
			self.game_mode = GameMode.RACE
		elif game_mode == GameMode.RACE:
			self.game_mode = GameMode.FREE


func _prewarm_vfx_pool() -> void:
	if is_inside_tree():
		ExplosionScript.vfx_pool_root(self)


func _is_dir_writable(dir_path: String) -> bool:
	if not DirAccess.dir_exists_absolute(dir_path):
		DirAccess.make_dir_recursive_absolute(dir_path)
	if not DirAccess.dir_exists_absolute(dir_path):
		return false
	var probe := dir_path.path_join(".write_probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(probe))
	return true


func _migrate_readable_configs(src_dir: String, dst_dir: String) -> void:
	var src_abs := ProjectSettings.globalize_path(src_dir)
	var dst_abs := ProjectSettings.globalize_path(dst_dir)
	if not DirAccess.dir_exists_absolute(src_abs):
		return
	var da := DirAccess.open(src_abs)
	if da == null:
		return
	for fname in da.get_files():
		if not (fname.ends_with(".cfg") or fname.ends_with(".json") or fname.ends_with(".bak")):
			continue
		var dst_file := dst_abs.path_join(fname)
		if FileAccess.file_exists(dst_file):
			continue
		var src_file := src_abs.path_join(fname)
		var content := FileAccess.get_file_as_bytes(src_file)
		if not content.is_empty():
			var out := FileAccess.open(dst_file, FileAccess.WRITE)
			if out != null:
				out.store_buffer(content)
				out.close()


func _ensure_writable_config_dir() -> void:
	if OS.get_name() != "Windows" or OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"):
		return
	if _is_dir_writable(config_dir):
		return
	var candidates: Array[String] = []
	var exe_dir := OS.get_executable_path().get_base_dir()
	if not exe_dir.is_empty():
		candidates.append(exe_dir.path_join("save_data/config_G3"))
	var res_dir := ProjectSettings.globalize_path("res://")
	if not res_dir.is_empty() and not res_dir.begins_with("res://"):
		candidates.append(res_dir.path_join("save_data/config_G3"))
	for cand in candidates:
		if _is_dir_writable(cand):
			var prev_dir := config_dir
			config_dir = cand
			_migrate_readable_configs(prev_dir, config_dir)
			return


func initialize() -> void:
	if not DirAccess.dir_exists_absolute(config_dir):
		if DirAccess.dir_exists_absolute(config_dir_old):
			DirAccess.rename_absolute(config_dir_old, config_dir)
		else:
			DirAccess.make_dir_recursive_absolute(config_dir)
	_ensure_writable_config_dir()
	if not DirAccess.dir_exists_absolute(replay_dir):
		if DirAccess.dir_exists_absolute(replay_dir_old):
			DirAccess.rename_absolute(replay_dir_old, replay_dir)
		else:
			DirAccess.make_dir_recursive_absolute(replay_dir)
	if not FileAccess.file_exists(highscore_path):
		var file := FileAccess.open(highscore_path, FileAccess.WRITE)
		if file != null:
			file.close()
	
	startup = false


func get_formatted_date_time() -> String:
	var date_time := Time.get_datetime_dict_from_system()
	var time := "[%04d-%02d-%02d %02d:%02d:%02d]" % [date_time["year"], date_time["month"], \
			date_time["day"], date_time["hour"], date_time["minute"], date_time["second"]]
	return time


func show_error_popup(control: Control, error: String) -> void:
	var controller_dialog := packed_popup.instantiate()
	control.add_child(controller_dialog)
	controller_dialog.set_text(error)
	controller_dialog.set_buttons("OK")
	controller_dialog.show_modal(true)
	var _dialog = await controller_dialog.validated


func log_error(err_code: int, message: String = "") -> void:
	var file := FileAccess.open(log_path, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(log_path, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line("%s ERROR %d: %s" % [get_formatted_date_time(), err_code, message])
	file.close()


func sanitize_play_mode(mode: int) -> int:
	if mode == PlayMode.TUTORIAL or mode == PlayMode.TRAINING or mode == PlayMode.COMBAT:
		return mode
	return PlayMode.TUTORIAL


func set_play_mode(mode: int) -> int:
	play_mode = sanitize_play_mode(mode)
	menu_settings["selected_mode"] = play_mode
	return play_mode


func should_use_gentle_angle_assist() -> bool:
	return not is_tutorial_completed()


var _had_saved_menu_file: bool = false


func _ready() -> void:
	# Create the global VFX pool root while the Window root is idle.  Creating
	# it lazily during a scene change fails with "Parent node is busy setting
	# up children", which poisoned map-switch QA runs.  Deferred because the
	# Window root is still setting up children during autoload _ready.
	call_deferred("_prewarm_vfx_pool")
	initialize()
	load_campaign_records()
	load_menu_settings()
	var mode_env := OS.get_environment("DRONE_PLAY_MODE").strip_edges().to_lower()
	match mode_env:
		"training":
			play_mode = PlayMode.TRAINING
		"combat":
			play_mode = PlayMode.COMBAT
		"tutorial":
			play_mode = PlayMode.TUTORIAL
		_:
			if not mode_env.is_empty():
				play_mode = PlayMode.TUTORIAL
	if OS.has_environment("DRONE_TUTORIAL") or (mode_env.is_empty() and not is_tutorial_completed() and not _had_saved_menu_file):
		play_mode = PlayMode.TUTORIAL
		menu_settings["selected_mode"] = PlayMode.TUTORIAL
	if OS.has_environment("DRONE_COMBAT_MISSION"):
		combat_mission = clampi(int(OS.get_environment("DRONE_COMBAT_MISSION")), 1, 20)
	if OS.has_environment("DRONE_PRESET"):
		drone_preset = clampi(int(OS.get_environment("DRONE_PRESET")), 0, maxi(DroneCatalog.count() - 1, 0))
	# QA screenshot hook: enter the three-step combat lesson directly with the
	# GRIM-7M dropper, without navigating the menus.
	if OS.has_environment("DRONE_COMBAT_TRAINING"):
		combat_training = true
		play_mode = PlayMode.TRAINING
		drone_preset = 1


func _exit_tree() -> void:
	active_track = null


func get_drone_weapon() -> String:
	var raw := str(menu_settings.get("drone_weapon", "none")).strip_edges().to_lower()
	return raw if raw in ["none", "shotgun", "mg", "launcher", "rocket"] else "none"


func is_operator_first_person_launch_enabled() -> bool:
	var env := OS.get_environment("DRONE_OPERATOR_LAUNCH").strip_edges().to_lower()
	if env == "1" or env == "true":
		return true
	if env == "0" or env == "false":
		return false
	return bool(menu_settings.get("operator_first_person_launch", true))


func menu_settings_path() -> String:
	return "%s/Menu.cfg" % config_dir


func load_menu_settings() -> void:
	var config := ConfigFile.new()
	var path := menu_settings_path()
	var had_saved_file := false
	var stripped_bom := false
	if FileAccess.file_exists(path):
		var raw := FileAccess.get_file_as_string(path)
		if raw.begins_with("\ufeff"):
			raw = raw.substr(1)
			stripped_bom = true
		had_saved_file = (config.parse(raw) == OK)
	if not had_saved_file:
		had_saved_file = (config.load(path) == OK)
	_had_saved_menu_file = had_saved_file and config.has_section("menu")
	var has_corrupt_root := had_saved_file and config.has_section("")
	if had_saved_file:
		for key in menu_settings.keys():
			if config.has_section_key("menu", key):
				menu_settings[key] = config.get_value("menu", key)
	if (stripped_bom or has_corrupt_root) and had_saved_file:
		call_deferred("save_menu_settings")
	menu_settings["selected_mode"] = sanitize_play_mode(int(menu_settings.get("selected_mode", PlayMode.TUTORIAL)))
	play_mode = int(menu_settings["selected_mode"])
	# Migrate removed legacy maps (industrial/wetlands/promzona_plavni) to Ruins.
	var saved_map := str(menu_settings.get("selected_map", "ruins")).strip_edges().to_lower()
	if saved_map in ["industrial", "wetlands", "promzona_plavni", "promzona"] or saved_map.is_empty():
		saved_map = "ruins"
	menu_settings["selected_map"] = saved_map
	# Keep the live selection in sync with the saved one.
	if menu_settings.has("drone_preset"):
		drone_preset = clampi(int(menu_settings["drone_preset"]), 0,
				maxi(DroneCatalog.count() - 1, 0))
	# One-time migration from legacy default preset 0 -> new stock Freestyle 3" (10).
	if not bool(menu_settings.get("stock_fleet_order_v4", false)):
		menu_settings["stock_fleet_order_v4"] = true
		if drone_preset == 0 and DroneCatalog.count() > 10:
			drone_preset = 10
			menu_settings["drone_preset"] = 10
		if had_saved_file:
			save_menu_settings()
	difficulty = clampi(int(menu_settings.get("difficulty", difficulty)), 0, 2)
	var raw_w := str(menu_settings.get("drone_weapon", "none")).strip_edges().to_lower()
	if not (raw_w in ["none", "shotgun", "mg", "launcher", "rocket"]):
		raw_w = "none"
	menu_settings["drone_weapon"] = raw_w
	menu_settings["fiber_optic_mode"] = bool(menu_settings.get("fiber_optic_mode", false))
	menu_settings["operator_first_person_launch"] = bool(menu_settings.get("operator_first_person_launch", true))
	menu_settings["touch_floating_sticks"] = bool(menu_settings.get("touch_floating_sticks", false))
	menu_settings["touch_left_spring"] = bool(menu_settings.get("touch_left_spring", false))
	var raw_tim := str(menu_settings.get("touch_input_mode", "auto")).to_lower()
	menu_settings["touch_input_mode"] = raw_tim if raw_tim in ["auto", "controller", "touch"] else "auto"
	menu_settings["touch_sensitivity"] = clampf(float(menu_settings.get("touch_sensitivity", 1.0)), 0.4, 1.6)
	menu_settings["touch_expo"] = clampf(float(menu_settings.get("touch_expo", 0.40)), 0.0, 0.85)
	menu_settings["touch_deadzone"] = clampf(float(menu_settings.get("touch_deadzone", 0.04)), 0.0, 0.15)
	menu_settings["touch_smoothing"] = clampf(float(menu_settings.get("touch_smoothing", 0.10)), 0.0, 0.35)
	var touch_positions: Variant = menu_settings.get("touch_layout_positions", {})
	if not (touch_positions is Dictionary):
		touch_positions = {}
	menu_settings["touch_layout_positions"] = touch_positions
	menu_settings["touch_layout_scale"] = clampf(
			float(menu_settings.get("touch_layout_scale", 1.0)), 0.7, 1.4)
	var custom_hud: Variant = menu_settings.get("hud_custom_layout", {})
	if not (custom_hud is Dictionary):
		custom_hud = {}
	menu_settings["hud_custom_layout"] = custom_hud
	menu_settings["career_xp"] = maxi(0, int(menu_settings.get("career_xp", 0)))
	menu_settings["career_kills_armor"] = maxi(0, int(menu_settings.get("career_kills_armor", 0)))
	menu_settings["career_kills_aa"] = maxi(0, int(menu_settings.get("career_kills_aa", 0)))
	menu_settings["career_kills_infantry"] = maxi(0, int(menu_settings.get("career_kills_infantry", 0)))
	menu_settings["career_kills_air"] = maxi(0, int(menu_settings.get("career_kills_air", 0)))
	menu_settings["career_sorties"] = maxi(0, int(menu_settings.get("career_sorties", 0)))
	menu_settings["career_hits"] = maxi(0, int(menu_settings.get("career_hits", 0)))
	menu_settings["career_drops"] = maxi(0, int(menu_settings.get("career_drops", 0)))


func save_menu_settings() -> Error:
	menu_settings["selected_mode"] = sanitize_play_mode(int(menu_settings.get("selected_mode", play_mode)))
	if not DirAccess.dir_exists_absolute(config_dir):
		DirAccess.make_dir_recursive_absolute(config_dir)
	var path := menu_settings_path()
	var existing := ConfigFile.new()
	var config := ConfigFile.new()
	if FileAccess.file_exists(path):
		var raw := FileAccess.get_file_as_string(path)
		if raw.begins_with("\ufeff"):
			raw = raw.substr(1)
		if existing.parse(raw) == OK:
			for sec in existing.get_sections():
				if String(sec).is_empty() or sec == "menu":
					continue
				for k in existing.get_section_keys(sec):
					config.set_value(sec, k, existing.get_value(sec, k))
	for key in menu_settings.keys():
		config.set_value("menu", key, menu_settings[key])
	_had_saved_menu_file = true
	var save_err := config.save(path)
	if save_err != OK:
		log_error(save_err, "Error while saving menu settings.")
	return save_err


var campaign_records: Dictionary = {}


func campaign_records_path() -> String:
	return "%s/Campaign.cfg" % config_dir


func load_campaign_records() -> void:
	campaign_records.clear()
	var config := ConfigFile.new()
	if config.load(campaign_records_path()) == OK:
		for sec in config.get_sections():
			var m_dict := {}
			for k in config.get_section_keys(sec):
				m_dict[k] = config.get_value(sec, k)
			campaign_records[sec] = m_dict


func save_campaign_records() -> void:
	var config := ConfigFile.new()
	for sec in campaign_records.keys():
		var m_dict: Dictionary = campaign_records[sec]
		for k in m_dict.keys():
			config.set_value(sec, k, m_dict[k])
	config.save(campaign_records_path())


func _record_entry(sec: String, score: int, time_taken: float, diff: int) -> Dictionary:
	if OS.has_environment("DRONE_NO_RECORD"):
		return {"completed": true, "best_score": score, "best_time": time_taken,
				"stars": 3, "highest_diff": diff}
	var prev: Dictionary = campaign_records.get(sec, {
		"completed": false,
		"best_score": 0,
		"best_time": 9999.0,
		"stars": 0,
		"highest_diff": 0
	})
	var stars: int = 1
	# A missing/non-positive time must never earn a time-based star bonus
	# (time_taken <= 0 used to satisfy every threshold and award 3 stars).
	var has_valid_time := time_taken > 0.0
	if diff == Difficulty.ACE or (has_valid_time and time_taken <= 300.0):
		stars = 3
	elif diff == Difficulty.OPERATOR or (has_valid_time and time_taken <= 540.0):
		stars = 2
	var prev_best_time := float(prev.get("best_time", 9999.0))
	var new_best_time := prev_best_time
	if has_valid_time:
		new_best_time = minf(time_taken, prev_best_time) \
				if prev_best_time > 0.0 else time_taken

	var rec := {
		"completed": true,
		"best_score": maxi(score, int(prev.get("best_score", 0))),
		"best_time": new_best_time,
		"stars": maxi(stars, int(prev.get("stars", 0))),
		"highest_diff": maxi(diff, int(prev.get("highest_diff", 0)))
	}
	# Hard cap: no 3-star record may exist without a valid best time.
	if float(rec["best_time"]) <= 0.0:
		rec["stars"] = mini(int(rec["stars"]), 2)
	campaign_records[sec] = rec
	save_campaign_records()
	return rec


func record_mission_result(mission_id: int, score: int, time_taken: float, diff: int) -> Dictionary:
	var rec := _record_entry("mission_%d" % mission_id, score, time_taken, diff)
	Progress.award_mission("mission", mission_id, 0, true, int(rec.get("stars", 1)), diff)
	return rec


func record_special_mission_result(mission_id: int, score: int, time_taken: float, diff: int) -> Dictionary:
	var rec := _record_entry("special_%d" % mission_id, score, time_taken, diff)
	Progress.award_mission("special", 0, mission_id, true, int(rec.get("stars", 1)), diff)
	return rec


func get_mission_record(mission_id: int) -> Dictionary:
	var sec := "mission_%d" % mission_id
	return campaign_records.get(sec, {
		"completed": false,
		"best_score": 0,
		"best_time": 0.0,
		"stars": 0,
		"highest_diff": 0
	})


func get_special_mission_record(mission_id: int) -> Dictionary:
	var sec := "special_%d" % mission_id
	return campaign_records.get(sec, {
		"completed": false,
		"best_score": 0,
		"best_time": 0.0,
		"stars": 0,
		"highest_diff": 0
	})


## Sequential campaign gate: missions unlock only when the previous one is
## completed.  Returns the first incomplete mission (1..4).
const CAMPAIGN_MISSION_COUNT := 20


func campaign_unlocked_mission() -> int:
	for mission_id in range(1, CAMPAIGN_MISSION_COUNT + 1):
		if not bool(get_mission_record(mission_id).get("completed", false)):
			return mission_id
	return CAMPAIGN_MISSION_COUNT


func is_mission_unlocked(mission_id: int) -> bool:
	if FullVersion.enabled:
		return mission_id >= 1 and mission_id <= CAMPAIGN_MISSION_COUNT and FullVersion.mission_allowed(mission_id)
	return mission_id >= 1 and mission_id <= campaign_unlocked_mission()


func campaign_completed_count() -> int:
	var count := 0
	for mission_id in range(1, CAMPAIGN_MISSION_COUNT + 1):
		if bool(get_mission_record(mission_id).get("completed", false)):
			count += 1
	return count


func campaign_stars_total() -> int:
	var total := 0
	for mission_id in range(1, CAMPAIGN_MISSION_COUNT + 1):
		total += int(get_mission_record(mission_id).get("stars", 0))
	return total


func campaign_is_complete() -> bool:
	return campaign_completed_count() >= CAMPAIGN_MISSION_COUNT


func is_tutorial_completed() -> bool:
	var sec := "flight_school"
	var rec: Dictionary = campaign_records.get(sec, {})
	return bool(rec.get("completed", false))


func set_tutorial_completed(completed: bool = true) -> void:
	var sec := "flight_school"
	var rec: Dictionary = campaign_records.get(sec, {})
	rec["completed"] = completed
	rec["timestamp"] = get_formatted_date_time()
	campaign_records[sec] = rec
	save_campaign_records()
	if completed and not OS.has_environment("DRONE_NO_RECORD"):
		if Progress != null and Progress.has_method("award_activity"):
			Progress.call("award_activity", "tutorial_complete", 10, 0.0)


## The combat-training badge is a progress marker only; it is not a campaign
## mission and does not unlock anything or contribute stars.
func is_combat_training_completed() -> bool:
	var rec: Dictionary = campaign_records.get("combat_training", {})
	return bool(rec.get("completed", false))


func set_combat_training_completed(completed: bool = true) -> void:
	var sec := "combat_training"
	var rec: Dictionary = campaign_records.get(sec, {})
	rec["completed"] = completed
	rec["timestamp"] = get_formatted_date_time()
	campaign_records[sec] = rec
	save_campaign_records()
	if completed and not OS.has_environment("DRONE_NO_RECORD"):
		if Progress != null and Progress.has_method("award_activity"):
			Progress.call("award_activity", "combat_training", 3, 0.0)


func set_game_mode(mode: int) -> void:
	if mode < GameMode.size():
		if mode == game_mode:
			return
		game_mode = mode
		emit_signal("game_mode_changed", game_mode)


func compute_rating(score: int, time_s: float, passed: int, total: int,
		failed: bool = false) -> Dictionary:
	if failed:
		return {"stars": 1, "rank": "B"}
	var safe_total := maxi(total, 1)
	var completion := float(passed) / float(safe_total) if total > 0 else 1.0
	var fast_run := (time_s > 0.0 and time_s <= 130.0)
	var medium_run := (time_s > 0.0 and time_s <= 260.0)
	if completion >= 0.99 and (score >= 900 or fast_run):
		return {"stars": 3, "rank": "S"}
	if completion >= 0.65 and (score >= 450 or medium_run or passed >= 3):
		return {"stars": 2, "rank": "A"}
	return {"stars": 1, "rank": "B"}


const COURSE_BONUSES := {5: 50, 10: 100}


# Legacy records belong to the full course. Shorter courses have their own
# times and scores, but milestone rewards are still earned once per map.
func _course_section(base: String, mobile: bool) -> String:
	# Keep the retired 15-gate lap intact. Map-wide finish bonuses still use base.
	if mobile and base == "training_oilrig" and difficulty == Difficulty.RECRUIT:
		return base + "_d0_v2"
	if mobile and difficulty != Difficulty.ACE:
		return base + "_d%d" % difficulty
	return base


func course_finishes() -> int:
	var count := 0
	for section in campaign_records:
		# Difficulty-specific records duplicate the shared map total.
		if not str(section).begins_with("training_"):
			continue
		if str(section).ends_with("_d0_v2") or str(section).right(3) in ["_d0", "_d1", "_d2"]:
			continue
		count += maxi(0, int(campaign_records[section].get("finishes", 0)))
	return count


func get_training_record(map_id: String) -> Dictionary:
	var base := "training_%s" % map_id.strip_edges().to_lower()
	var sec := _course_section(base, OS.has_feature("mobile") or OS.has_environment("MOBILE_UI"))
	var record: Dictionary = campaign_records.get(sec, {
		"completed": false,
		"best_time": 0.0,
		"best_passed": 0,
		"total": 0,
		"best_score": 0,
		"stars": 0,
		"rank": "-",
		"runs": 0,
	}).duplicate()
	if sec != base:
		var shared: Dictionary = campaign_records.get(base, {})
		record["finishes"] = int(shared.get("finishes", 0))
	return record


func sprint_tier(record: Dictionary) -> int:
	var baseline := float(record.get("sprint_start", 0.0))
	var best := float(record.get("best_time", 0.0))
	if baseline <= 0 or best <= 0:
		return 0
	var ticks := roundi(best * 100)
	if ticks <= floori(baseline * 95):
		return 2
	return int(ticks <= floori(baseline * 98))


func record_training_result(map_id: String, time_s: float, passed: int,
		total: int, mobile_course: bool = false) -> Dictionary:
	var clean_id := map_id.strip_edges().to_lower()
	if clean_id.is_empty():
		clean_id = str(menu_settings.get("selected_map", "ruins")).to_lower()
	var base := "training_%s" % clean_id
	var sec := _course_section(base, mobile_course)
	var prev: Dictionary = campaign_records.get(sec, {})
	if mobile_course:
		if total <= 0 or passed != total or not is_finite(time_s) or time_s <= 0.0:
			var unchanged := prev.duplicate()
			unchanged.merge({"new_best": false, "coins_awarded": 0}, true)
			return unchanged
		# Older profiles also marked partial laps as completed.
		if int(prev.get("best_passed", 0)) != total or int(prev.get("total", 0)) != total:
			prev = {"runs": prev.get("runs", 0), "finishes": prev.get("finishes", 0)}
	var time_bonus := maxi(0, int(round(360.0 - time_s))) if time_s > 0.0 else 0
	var score := maxi(0, passed) * 120 + time_bonus
	var rating := compute_rating(score, time_s, passed, total, false)
	var prev_best_time := float(prev.get("best_time", 0.0))
	var prev_best_passed := int(prev.get("best_passed", 0))
	var is_new_best := passed > 0 and (
		prev_best_passed <= 0
		or passed > prev_best_passed
		or (passed == prev_best_passed and time_s > 0.0 and (prev_best_time <= 0.0 or time_s < prev_best_time))
	)
	if OS.has_environment("DRONE_NO_RECORD"):
		return {
			"completed": passed > 0 or total == 0,
			"best_time": time_s,
			"best_passed": passed,
			"total": total,
			"best_score": score,
			"stars": int(rating["stars"]),
			"rank": str(rating["rank"]),
			"runs": 1,
			"new_best": is_new_best,
		}
	var new_best_time := time_s
	if prev_best_time > 0.0 and time_s > 0.0:
		new_best_time = minf(prev_best_time, time_s)
	elif prev_best_time > 0.0:
		new_best_time = prev_best_time
	var rank_order := {"S": 3, "A": 2, "B": 1, "-": 0}
	var prev_rank := str(prev.get("rank", "-"))
	var new_rank := str(rating["rank"])
	if int(rank_order.get(prev_rank, 0)) > int(rank_order.get(new_rank, 0)):
		new_rank = prev_rank
	var rec := {
		"completed": bool(prev.get("completed", false)) or passed > 0 or total == 0,
		"best_time": new_best_time,
		"best_passed": maxi(passed, prev_best_passed),
		"total": maxi(total, int(prev.get("total", 0))),
		"best_score": maxi(score, int(prev.get("best_score", 0))),
		"stars": maxi(int(rating["stars"]), int(prev.get("stars", 0))),
		"rank": new_rank,
		"runs": int(prev.get("runs", 0)) + 1,
	}
	if mobile_course:
		rec["sprint_start"] = float(prev.get("sprint_start", prev_best_time if prev_best_time > 0 else time_s))
		var shared: Dictionary = campaign_records.get(base, {})
		var old_total := int(shared.get("total", 0))
		var legacy_finish := int(old_total > 0 and int(shared.get("best_passed", 0)) == old_total)
		rec["finishes"] = int(shared.get("finishes", legacy_finish)) + 1
		if sec != base:
			shared["finishes"] = rec["finishes"]
			campaign_records[base] = shared
	elif prev.has("finishes"):
		rec["finishes"] = prev["finishes"]
	campaign_records[sec] = rec
	save_campaign_records()
	var coins_gained := 0
	var bonus := 0
	if (passed > 0 or total == 0) and Progress != null and Progress.has_method("award_activity"):
		coins_gained = int(Progress.call("award_activity", "training_" + clean_id, passed, time_s))
		if mobile_course and COURSE_BONUSES.has(int(rec.finishes)):
			bonus = Progress.award("course_%s_%d" % [clean_id, rec.finishes], COURSE_BONUSES[rec.finishes])
			Progress.last_awarded_coins += bonus
			coins_gained += bonus
	var out := rec.duplicate()
	out["milestone_bonus"] = bonus
	if mobile_course:
		out["course_finishes"] = course_finishes()
	out["previous_best"] = prev_best_time
	out["new_best"] = is_new_best
	out["coins_awarded"] = coins_gained
	return out


## Whole days between two YYYY-MM-DD keys (1024 on any parse failure).
## Noon-based unix times keep DST transitions from skewing the gap.
func _daily_date_gap_days(from_key: String, to_key: String) -> int:
	var parse_key := func(k: String) -> int:
		var parts := k.split("-")
		if parts.size() != 3:
			return -1
		return int(Time.get_unix_time_from_datetime_dict({
			"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]),
			"hour": 12, "minute": 0, "second": 0,
		}))
	var from_unix: int = parse_key.call(from_key)
	var to_unix: int = parse_key.call(to_key)
	if from_unix < 0 or to_unix < 0:
		return 1024
	return int(roundf(float(to_unix - from_unix) / 86400.0))


func get_daily_challenge() -> Dictionary:
	var d := Time.get_date_dict_from_system()
	var y := int(d.get("year", 2026))
	var m := int(d.get("month", 1))
	var day := int(d.get("day", 1))
	var date_key := "%04d-%02d-%02d" % [y, m, day]
	var seed_idx := absi(y * 372 + m * 31 + day)
	var pool := [
		{
			"id": "daily_oilrig_freestyle",
			"map": "oilrig",
			"mode": PlayMode.TRAINING,
			"mission": 1,
			"bonus_score": 350,
			"title_ua": "НАФТОВА ПЛАТФОРМА · ФРІСТАЙЛ",
			"title_en": "OIL RIG FREESTYLE",
			"desc_ua": "Пролетіть маршрутом платформи з рангом A або S",
			"desc_en": "Complete the Oil Rig freestyle run with Rank A or S",
		},
		{
			"id": "daily_ruins_gates",
			"map": "ruins",
			"mode": PlayMode.TRAINING,
			"mission": 2,
			"bonus_score": 500,
			"title_ua": "РУЇНИ · ФРІСТАЙЛ-МАРШРУТ",
			"title_en": "RUINS FREESTYLE RUN",
			"desc_ua": "Пройдіть маршрут крізь руїни та естакади без пошкоджень",
			"desc_en": "Complete the ruins and viaduct gate course without damage",
		},
		{
			"id": "daily_airport_runway",
			"map": "airport",
			"mode": PlayMode.COMBAT,
			"mission": 2,
			"bonus_score": 500,
			"title_ua": "ПРОРИВ ЗЛІТНОЇ СМУГИ",
			"title_en": "AIRPORT RUNWAY ASSAULT",
			"desc_ua": "Зачистка вузла ППО та бронегрупи на аеродромі",
			"desc_en": "Clear air defense and armor around the abandoned airport",
		},
	]
	var tpl: Dictionary = pool[seed_idx % pool.size()].duplicate(true)
	var rec: Dictionary = campaign_records.get("daily_challenge", {})
	tpl["date"] = date_key
	tpl["completed"] = (str(rec.get("last_completed_date", "")) == date_key)
	# A missed day breaks the streak: only a completion today or yesterday
	# keeps the stored streak alive.
	var last_done := str(rec.get("last_completed_date", ""))
	var gap := _daily_date_gap_days(last_done, date_key) if not last_done.is_empty() else 1024
	tpl["streak"] = int(rec.get("streak", 0)) if gap <= 1 else 0
	return tpl


func mark_daily_challenge_completed() -> void:
	if OS.has_environment("DRONE_NO_RECORD"):
		return
	var ch := get_daily_challenge()
	var date_key := str(ch.get("date", ""))
	var rec: Dictionary = campaign_records.get("daily_challenge", {})
	if str(rec.get("last_completed_date", "")) == date_key:
		return
	# Consecutive day extends the streak; any gap (missed day) restarts at 1
	# instead of growing a stale streak forever.  Read the previous date
	# before overwriting it below.
	var prev_done := str(rec.get("last_completed_date", ""))
	var streak_gap := _daily_date_gap_days(prev_done, date_key) \
			if not prev_done.is_empty() else 1024
	rec["last_completed_date"] = date_key
	rec["streak"] = int(rec.get("streak", 0)) + 1 if streak_gap == 1 else 1
	rec["total_completed"] = int(rec.get("total_completed", 0)) + 1
	rec["bonus_total"] = int(rec.get("bonus_total", 0)) + int(ch.get("bonus_score", 300))
	campaign_records["daily_challenge"] = rec
	save_campaign_records()
	if Progress != null and Progress.has_method("award_activity"):
		Progress.call("award_activity", "daily_challenge", 1, 0.0)


func _ghost_track_path(key: String) -> String:
	var clean := key.strip_edges().validate_filename()
	if clean.is_empty():
		clean = "default"
	return "%s/%s.ghost" % [replay_dir, clean]


func save_ghost_track(key: String, samples: Array) -> void:
	if samples.is_empty():
		return
	if not DirAccess.dir_exists_absolute(replay_dir):
		DirAccess.make_dir_recursive_absolute(replay_dir)
	var f := FileAccess.open(_ghost_track_path(key), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(samples))
	f.close()


func load_ghost_track(key: String) -> Array:
	var p := _ghost_track_path(key)
	if not FileAccess.file_exists(p):
		return []
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return []
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Array:
		return parsed as Array
	return []


func export_ghost_track_text(key: String = "", samples: Array = []) -> String:
	var data: Array = samples if not samples.is_empty() else load_ghost_track(key)
	if data.is_empty():
		return ""
	var json_str := JSON.stringify(data)
	return "FPVGHOST1:" + Marshalls.raw_to_base64(json_str.to_utf8_buffer())


func import_ghost_track_text(encoded: String, save_key: String = "") -> Array:
	var clean := encoded.strip_edges()
	if clean.is_empty():
		return []
	var json_str := clean
	if clean.begins_with("FPVGHOST1:"):
		var b64 := clean.substr(10).strip_edges()
		if b64.is_empty():
			return []
		var raw := Marshalls.base64_to_raw(b64)
		if raw.is_empty():
			return []
		json_str = raw.get_string_from_utf8()
	var parsed = JSON.parse_string(json_str)
	if not (parsed is Array):
		return []
	var out: Array = []
	for item in (parsed as Array):
		if item is Array and (item as Array).size() >= 12:
			var row: Array = []
			for k in range(12):
				row.append(float((item as Array)[k]))
			out.append(row)
	if not out.is_empty() and not save_key.strip_edges().is_empty():
		save_ghost_track(save_key, out)
	return out


func is_game_center_available() -> bool:
	return Engine.has_singleton("GameCenter")


func get_leaderboard_summary(is_en: bool = false) -> String:
	var best_score := 0
	var completed := campaign_completed_count()
	var stars := campaign_stars_total()
	for m_id in range(1, 5):
		best_score = maxi(best_score, int(get_mission_record(m_id).get("best_score", 0)))
	for map_id in ["course", "oilrig", "uman", "promzona_plavni", "industrial", "wetlands", "airport", "ruins", "lis_forest_freestyle"]:
		best_score = maxi(best_score, int(get_training_record(map_id).get("best_score", 0)))
	var daily_streak := int(campaign_records.get("daily_challenge", {}).get("streak", 0))
	if is_en:
		var gc_tag := "GAME CENTER" if is_game_center_available() else "LOCAL RECORDS"
		return "%s · %d★ · %d/4 OPS · TOP %d · STREAK %d" % [
			gc_tag, stars, completed, best_score, daily_streak
		]
	var gc_tag_ua := "GAME CENTER" if is_game_center_available() else "ЛОКАЛЬНІ РЕКОРДИ"
	return "%s · %d★ · %d/4 ЕТАПІВ · РЕКОРД %d · СЕРІЯ %d" % [
		gc_tag_ua, stars, completed, best_score, daily_streak
	]


func get_records_report(is_en: bool = false) -> String:
	var lines: PackedStringArray = []
	var rank_info := get_pilot_rank_info()
	var xp := int(menu_settings.get("career_xp", 0))
	var dc: Dictionary = campaign_records.get("daily_challenge", {})
	CareerProgressionScript.sync_from_global(menu_settings, int(dc.get("streak", 0)))
	lines.append("%s: [%s] %s (%d/%d · %d XP)" % [
		"PILOT RANK" if is_en else "РАНГ ПІЛОТА",
		str(rank_info.get("badge", "I")),
		str(rank_info.get("rank_en" if is_en else "rank_ua", "")),
		int(rank_info.get("rank_id", 1)),
		int(rank_info.get("rank_total", 15)),
		xp])
	lines.append("%s: %d  (%s)" % [
		"DAILY STREAK" if is_en else "ЩОДЕННА СЕРІЯ",
		int(dc.get("streak", 0)),
		("DONE TODAY ✓" if is_en else "ВИКОНАНО СЬОГОДНІ ✓") if bool(get_daily_challenge().get("completed", false))
		else ("IN PROGRESS" if is_en else "АКТИВНИЙ")])
	lines.append("")
	lines.append("CAMPAIGN (TAC-01..04):" if is_en else "КАМПАНІЯ (TAC-01..04):")
	for m_id in range(1, 5):
		var rec := get_mission_record(m_id)
		if bool(rec.get("completed", false)):
			var sc := int(rec.get("best_score", 0))
			var bt := float(rec.get("best_time", 0.0))
			var st := "★".repeat(maxi(1, int(rec.get("stars", 1))))
			if sc > 0 or bt > 0.0:
				lines.append(("  • TAC-0%d: %s · %d pts · %.1fs" if is_en else "  • TAC-0%d: %s · %d оч. · %.1f с") % [m_id, st, sc, bt])
			else:
				lines.append("  • TAC-0%d: %s · %s" % [
					m_id, st, "COMPLETED" if is_en else "ВИКОНАНО"])
		else:
			lines.append("  • TAC-0%d: —" % m_id)
	lines.append("")
	lines.append("SPECIAL OPS (1..14):" if is_en else "СПЕЦОПЕРАЦІЇ (1..14):")
	var any_spec := false
	for sp_id in range(1, 15):
		var srec := get_special_mission_record(sp_id)
		if bool(srec.get("completed", false)):
			any_spec = true
			lines.append("  • %s-%02d (%s): %s · %d" % [
				"OP" if is_en else "СО", sp_id, get_special_mission_name(sp_id),
				"★".repeat(maxi(1, int(srec.get("stars", 1)))), int(srec.get("best_score", 0))])
	if not any_spec:
		lines.append("  • —")
	lines.append("")
	lines.append("TRAINING & TIME TRIAL:" if is_en else "ТРЕНУВАННЯ ТА ПОЛІТ НА ЧАС:")
	var course_names := {
		"airport": "Airport" if is_en else "Аеропорт", "ruins": "Ruins" if is_en else "Руїни",
		"oilrig": "Oil Rig" if is_en else "Нафтова платформа", "lis_forest_freestyle": "Forest" if is_en else "Ліс",
	}
	for map_id in ["course", "oilrig", "uman", "promzona_plavni", "industrial", "wetlands", "airport", "ruins", "lis_forest_freestyle"]:
		var trec := get_training_record(map_id)
		if bool(trec.get("completed", false)):
			var finishes := int(trec.get("finishes", 0))
			var count := ((" · Finishes %d" if is_en else " · Фініші %d") % finishes) if finishes > 0 else ""
			lines.append(("  • %s: %.2fs · %s [%s] · %d" if is_en else "  • %s: %.2f с · %s [%s] · %d") % [
				course_names.get(map_id, map_id.to_upper()), float(trec.get("best_time", 0.0)),
				"★".repeat(maxi(1, int(trec.get("stars", 1)))),
				str(trec.get("rank", trec.get("best_rank", "B"))), int(trec.get("best_score", 0))] + count)
	lines.append("")
	lines.append(ContractManagerScript.format_contracts_summary(is_en))
	lines.append("")
	lines.append(CareerProgressionScript.format_medals_report(is_en))
	return "\n".join(lines)


func open_game_center_leaderboard() -> void:
	if Engine.has_singleton("GameCenter"):
		var gc := Engine.get_singleton("GameCenter")
		if gc != null and gc.has_method("show_game_center"):
			gc.call("show_game_center", {"view": "leaderboards"})
	emit_signal("leaderboard_requested")


func submit_game_center_score(leaderboard_id: String, score_value: int) -> bool:
	var clean_id := leaderboard_id.strip_edges()
	if clean_id.is_empty() or score_value <= 0:
		return false
	if not OS.has_environment("DRONE_NO_RECORD"):
		var cache: Dictionary = campaign_records.get("game_center_cache", {}) as Dictionary
		var prev := int(cache.get(clean_id, 0))
		if score_value > prev:
			cache[clean_id] = score_value
			campaign_records["game_center_cache"] = cache
			save_campaign_records()
	if Engine.has_singleton("GameCenter"):
		var gc := Engine.get_singleton("GameCenter")
		if gc != null and gc.has_method("post_score"):
			gc.call("post_score", {"score": score_value, "category": clean_id})
			return true
	return false


func submit_game_center_achievement(achievement_id: String, percent_complete: float = 100.0) -> bool:
	var clean_id := achievement_id.strip_edges()
	if clean_id.is_empty():
		return false
	if Engine.has_singleton("GameCenter"):
		var gc := Engine.get_singleton("GameCenter")
		if gc != null and gc.has_method("award_achievement"):
			gc.call("award_achievement", {"name": clean_id, "progress": clampf(percent_complete, 0.0, 100.0)})
			return true
	return false


func get_game_center_cached_score(leaderboard_id: String) -> int:
	var cache: Variant = campaign_records.get("game_center_cache", {})
	if cache is Dictionary:
		return int((cache as Dictionary).get(leaderboard_id, 0))
	return 0


const PILOT_RANKS := CareerProgressionScript.RANKS


func get_pilot_rank_info(xp_val: int = -1) -> Dictionary:
	var xp: int = maxi(0, int(menu_settings.get("career_xp", 0))) if xp_val < 0 else maxi(0, xp_val)
	return CareerProgressionScript.get_rank_info(xp)


func record_sortie_career(xp_gain: int, kills: Dictionary = {},
		hits: int = 0, drops: int = 0) -> Dictionary:
	var prev_info := get_pilot_rank_info()
	var prev_idx := int(prev_info.get("rank_idx", 0))
	var gained := maxi(0, xp_gain)
	if OS.has_environment("DRONE_NO_RECORD"):
		var preview := get_pilot_rank_info(maxi(0, int(menu_settings.get("career_xp", 0))) + gained)
		preview["prev_rank_idx"] = prev_idx
		preview["promoted"] = int(preview.get("rank_idx", 0)) > prev_idx
		preview["xp_gain"] = gained
		return preview
	menu_settings["career_xp"] = maxi(0, int(menu_settings.get("career_xp", 0))) + gained
	menu_settings["career_kills_armor"] = maxi(0, int(menu_settings.get("career_kills_armor", 0))) + maxi(0, int(kills.get("armor", 0)))
	menu_settings["career_kills_aa"] = maxi(0, int(menu_settings.get("career_kills_aa", 0))) + maxi(0, int(kills.get("aa", 0)))
	menu_settings["career_kills_infantry"] = maxi(0, int(menu_settings.get("career_kills_infantry", 0))) + maxi(0, int(kills.get("infantry", 0)))
	menu_settings["career_kills_air"] = maxi(0, int(menu_settings.get("career_kills_air", 0))) + maxi(0, int(kills.get("air", 0)))
	menu_settings["career_sorties"] = maxi(0, int(menu_settings.get("career_sorties", 0))) + 1
	menu_settings["career_hits"] = maxi(0, int(menu_settings.get("career_hits", 0))) + maxi(0, hits)
	menu_settings["career_drops"] = maxi(0, int(menu_settings.get("career_drops", 0))) + maxi(0, drops)
	save_menu_settings()
	var dc_streak := int(campaign_records.get("daily_challenge", {}).get("streak", 0))
	var new_medals := CareerProgressionScript.sync_from_global(menu_settings, dc_streak)
	var info := get_pilot_rank_info()
	info["prev_rank_idx"] = prev_idx
	info["promoted"] = int(info.get("rank_idx", 0)) > prev_idx
	info["xp_gain"] = gained
	info["new_medals"] = new_medals
	return info
