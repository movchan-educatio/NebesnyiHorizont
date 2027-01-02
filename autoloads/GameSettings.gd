extends Node

const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")
const LocScript := preload("res://scripts/util/localization_manager.gd")

signal hud_config_updated
signal camera_tilt_changed(preset_idx: int, tilt_deg: float)

## Realism presets.  Arcade is the default for a fresh install: a new pilot
## gets a calm, predictable aircraft for the first sorties.  Combat restores
## the full field model (gusts, EW domes, range/terrain link loss and pack sag).
const REALISM_ARCADE := "arcade"
const REALISM_COMBAT := "combat"
const REALISM_CUSTOM := "custom"

const MIN_CAMERA_TILT := -15.0
const MAX_CAMERA_TILT := 45.0


var game_settings_path := "%s/GameSettings.cfg" % Global.config_dir
var camera_tilt_overrides: Dictionary = {}


func _ready() -> void:
	# Load the player's HUD/ELRS/mobile settings before ElrsWifiInput and
	# MobileInput initialise.  The mobile build boots directly into MobileMenu,
	# so it never went through StartScreen/MainMenu, which were the only paths
	# that called this.  Without it every launch started from defaults and the
	# saved calibration/action map looked like it had not been saved.
	load_hud_config()

var hud_config := {"fps": 20, "crosshair": false, "ladder": false,
		"speed": true, "altitude": true, "heading": true, "sticks": true, "rpm": false,
		"osd": true, "fpv_rig": true, "fpv_props": true, "weather": 0, "rain_lens_fx": true,
		"time_of_day_preset": 0,
		"sim_thrust": true,
		"infinite_battery": true,
		"auto_refill_ammo": true,
		# Simulator aids.  Kept in the same persisted dictionary so older
		# GameSettings.cfg files keep working (missing keys use these defaults).
		"link_limit": false, "wind_sim": false, "reb_zones": false,
		"prop_damage": true,
		"realism_profile": REALISM_ARCADE,
		"angle_mode": true, "acro_mode": true,
		# ELRS WiFi / mobile input.  These keys must live in the default
		# dictionary, otherwise load_hud_config() would drop them when the
		# saved file is read back (it only copies known keys).
		"elrs_invert_roll": true,
		"elrs_invert_pitch": false,
		"elrs_invert_yaw": false,
		"elrs_invert_throttle": false,
		"elrs_arm_channel": 4,
		"elrs_mode_channel": 5,
		"elrs_video_channel": 6,
		"elrs_action_channels": {},
		"elrs_channel_map": {"roll": 0, "pitch": 1, "throttle": 2, "yaw": 3},
		# 1 keeps the old-profile AUX migration armed; after it runs the value
		# 2 is written back and future launches skip the migration.
		"elrs_action_defaults_version": 1,
		"touch_invert_roll": false,
		"touch_invert_pitch": false,
		"mobile_input_calibration": {},
		"osd_palette": 0,
		"status": true,
		"mobile_pilot_name": "ПІЛОТ",
		"mobile_render_scale": 80,
		"mobile_stream_mode": false,
		"mobile_ghost": false,
		"mobile_racing_line": false,
		"mobile_distance_units": "km",
		"mobile_rate_profiles": {},
		"mobile_drone_tint": "ХАКІ",
		"mobile_drone_parts": {},
		"language": "ua",
		"controller_preset": "",
		"rc_expo": 0.20,
		"rc_super_rate": 0.70,
		"rc_deadzone": 0.02,
		"fpv_rig_v2_migrated": true}


func load_hud_config() -> void:
	game_settings_path = "%s/GameSettings.cfg" % Global.config_dir
	var config := ConfigFile.new()
	var text := ""
	var err := config.load(game_settings_path)
	if err == OK:
		var hud_section := "hud_config"
		var has_reb_zones := false
		var has_profile := false
		var has_fpv_rig_v2 := false
		if config.has_section(hud_section):
			for key in config.get_section_keys(hud_section):
				var value = config.get_value(hud_section, key)
				if key == "reb_zones":
					has_reb_zones = true
				elif key == "fpv_rig_v2_migrated":
					has_fpv_rig_v2 = bool(value)
				if hud_config.has(key):
					if key == "fps" and (value is int or value is float):
						var iv := int(value)
						hud_config[key] = 0 if iv <= 0 else clampi(iv, 5, 60)
					elif key == "weather" and (value is int or value is float):
						# 0 Clear, 1 Rain, 2 Storm, 3 Night, 4 Dust.
						hud_config[key] = clampi(int(value), 0, 4)
					elif key == "time_of_day_preset" and (value is int or value is float):
						hud_config[key] = clampi(int(value), 0, 3)
					elif key == "realism_profile" and value is String:
						var profile_text := String(value).to_lower()
						if profile_text in [REALISM_ARCADE, REALISM_COMBAT, REALISM_CUSTOM]:
							hud_config[key] = profile_text
							has_profile = true
					elif key in ["elrs_arm_channel", "elrs_mode_channel", "elrs_video_channel"] \
							and (value is int or value is float):
						hud_config[key] = clampi(int(value), 0, 15)
					elif key in ["mobile_input_calibration", "elrs_action_channels",
							"elrs_channel_map", "mobile_rate_profiles",
							"mobile_drone_parts"] and value is Dictionary:
						hud_config[key] = value
					elif key == "osd_palette" and (value is int or value is float):
						hud_config[key] = clampi(int(value), 0, 4)
					elif key == "elrs_action_defaults_version" \
							and (value is int or value is float):
						hud_config[key] = maxi(int(value), 1)
					elif key in ["mobile_pilot_name", "mobile_distance_units",
							"mobile_drone_tint", "controller_preset"] and value is String:
						hud_config[key] = value
					elif key == "language" and value is String:
						var lang_val := String(value).strip_edges().to_lower()
						if lang_val in ["ua", "en"]:
							hud_config[key] = lang_val
					elif key == "rc_expo" and (value is int or value is float):
						hud_config[key] = clampf(float(value), 0.0, 0.80)
					elif key == "rc_super_rate" and (value is int or value is float):
						hud_config[key] = clampf(float(value), 0.0, 0.95)
					elif key == "rc_deadzone" and (value is int or value is float):
						hud_config[key] = clampf(float(value), 0.0, 0.20)
					elif key == "mobile_render_scale" and (value is int or value is float):
						hud_config[key] = clampi(int(value), 50, 100)
					elif key in ["mobile_stream_mode", "mobile_ghost", "mobile_racing_line"] \
							and value is bool:
						hud_config[key] = value
					elif value is bool:
						hud_config[key] = value
				elif key == "mobile_rate_source" and value is String:
					hud_config[key] = value
				elif key == "mobile_prev_quad" and value is Dictionary:
					hud_config[key] = value
		# Preserve explicitly saved HUD preferences on mobile and the modern PC build.
		# The legacy desktop path retains its previous default/reset behavior.
		if not (OS.get_name() == "iOS" or OS.has_feature("mobile") \
				or OS.has_environment("MOBILE_UI") \
				or bool(ProjectSettings.get_setting("application/config/desktop_courses", false))):
			hud_config["crosshair"] = false
		# Migration for settings files written before the realism profile
		# existed.  REB used to be bundled into "link_limit", so keep that
		# behaviour for an existing player, then infer the closest preset.
		if not has_fpv_rig_v2:
			hud_config["fpv_rig"] = true
			hud_config["fpv_rig_v2_migrated"] = true
			config.set_value(hud_section, "fpv_rig", true)
			config.set_value(hud_section, "fpv_rig_v2_migrated", true)
			var _discard = config.save(game_settings_path)
		if not has_reb_zones:
			hud_config["reb_zones"] = bool(hud_config.get("link_limit", false))
		if not has_profile:
			hud_config["realism_profile"] = infer_realism_profile()
		camera_tilt_overrides.clear()
		if config.has_section("camera_tilt"):
			for k in config.get_section_keys("camera_tilt"):
				var tv = config.get_value("camera_tilt", k)
				if tv is int or tv is float:
					camera_tilt_overrides[String(k)] = clampf(float(tv), MIN_CAMERA_TILT, MAX_CAMERA_TILT)
		if OS.get_environment("DRONE_LANG").strip_edges().is_empty():
			var loaded_lang := str(hud_config.get("language", "ua")).strip_edges().to_lower()
			LocScript.set_language(LocScript.Language.EN if loaded_lang == "en" else LocScript.Language.UA, false)
		LocScript._current_palette = clampi(int(hud_config.get("osd_palette", 0)), 0, 4) as LocScript.OsdPalette
		return
	elif err == ERR_PARSE_ERROR:
		Global.log_error(err, "Parse error while loading HUD config.")
		text = "Error parsing settings file, default settings will be loaded."
	elif err != ERR_FILE_NOT_FOUND:
		Global.log_error(err, "Error while loading HUD config.")
		text = "Error loading settings file, default settings will be loaded."
	if text != "":
		Global.log_error(err, text)
		var scene := get_tree().current_scene
		if scene is Control:
			Global.show_error_popup(scene, text)


var _emitting_hud_config := false


func save_hud_config() -> void:
	game_settings_path = "%s/GameSettings.cfg" % Global.config_dir
	if not DirAccess.dir_exists_absolute(Global.config_dir):
		DirAccess.make_dir_recursive_absolute(Global.config_dir)
	var config := ConfigFile.new()
	var err := config.load(game_settings_path)
	if err == OK or err == ERR_FILE_NOT_FOUND or err == ERR_PARSE_ERROR:
		for key in hud_config.keys():
			config.set_value("hud_config", key, hud_config[key])
		if config.has_section("camera_tilt"):
			config.erase_section("camera_tilt")
		for tk in camera_tilt_overrides.keys():
			config.set_value("camera_tilt", String(tk), float(camera_tilt_overrides[tk]))
		var save_err := config.save(game_settings_path)
		if save_err != OK:
			Global.log_error(save_err, "Error writing HUD config file.")
		if not _emitting_hud_config:
			_emitting_hud_config = true
			emit_signal("hud_config_updated")
			_emitting_hud_config = false
	else:
		Global.log_error(err, "Error while saving HUD config.")


func reset_hud_to_defaults() -> void:
	hud_config["fps"] = 20
	hud_config["crosshair"] = false
	hud_config["ladder"] = false
	hud_config["speed"] = true
	hud_config["altitude"] = true
	hud_config["heading"] = true
	hud_config["sticks"] = true
	hud_config["rpm"] = false
	hud_config["osd"] = true
	hud_config["fpv_rig"] = true
	hud_config["fpv_props"] = true
	hud_config["rain_lens_fx"] = true
	hud_config["status"] = true
	save_hud_config()
	HudLayoutManagerScript.reset_all(true)


func get_default_camera_tilt(preset_idx: int) -> float:
	var p := DroneCatalog.preset(preset_idx)
	return clampf(float(p.get("fpv_cam_pitch", 14.0)), MIN_CAMERA_TILT, MAX_CAMERA_TILT)


func get_camera_tilt(preset_idx: int) -> float:
	var key := str(preset_idx)
	if camera_tilt_overrides.has(key):
		return clampf(float(camera_tilt_overrides[key]), MIN_CAMERA_TILT, MAX_CAMERA_TILT)
	return get_default_camera_tilt(preset_idx)


func set_camera_tilt(preset_idx: int, tilt_deg: float, save_now: bool = true) -> float:
	var clamped := clampf(float(tilt_deg), MIN_CAMERA_TILT, MAX_CAMERA_TILT)
	camera_tilt_overrides[str(preset_idx)] = clamped
	if Global != null and preset_idx == Global.drone_preset and QuadSettings != null:
		QuadSettings.angle = int(roundf(clamped))
	if save_now:
		save_hud_config()
	camera_tilt_changed.emit(preset_idx, clamped)
	return clamped


func reset_camera_tilt(preset_idx: int, save_now: bool = true) -> float:
	camera_tilt_overrides.erase(str(preset_idx))
	var def_tilt := get_default_camera_tilt(preset_idx)
	if Global != null and preset_idx == Global.drone_preset and QuadSettings != null:
		QuadSettings.angle = int(roundf(def_tilt))
	if save_now:
		save_hud_config()
	camera_tilt_changed.emit(preset_idx, def_tilt)
	return def_tilt


func is_prop_damage_enabled() -> bool:
	return bool(hud_config.get("prop_damage", true))


func is_fpv_props_visible() -> bool:
	return bool(hud_config.get("fpv_props", true))


# ------------------------------------------- mobile rate-profile ownership --
# The mobile menu mirrors its active rate profile into the shared Quad.cfg so
# flight uses the phone profiles.  Track which tab owns that mirror, plus a
# snapshot of the desktop feel it replaced, so the radio/touch tabs never
# cross-contaminate and the desktop menu can restore its own rates.

func mobile_rate_source() -> String:
	return str(hud_config.get("mobile_rate_source", ""))


## Default mobile rate profile for the "radio" or "touch" tab. Every key a
## flight profile needs is present so old saves can be merged on top.
func default_mobile_rate_profile(tab: String) -> Dictionary:
	var touch := tab == "touch"
	var rate := 500.0 if touch else 667.0
	var expo := 0.30 if touch else 0.20
	return {
		"rate_type": 0,
		"rate_roll": rate, "rate_pitch": rate, "rate_yaw": rate,
		"rc_rate_roll": 1.0, "rc_rate_pitch": 1.0, "rc_rate_yaw": 1.0,
		"super_rate_roll": 0.70, "super_rate_pitch": 0.70, "super_rate_yaw": 0.70,
		"expo_roll": expo, "expo_pitch": expo, "expo_yaw": expo,
	}


## Saved profile for a tab merged over the defaults (empty tabs -> defaults).
func mobile_rate_profile(tab: String) -> Dictionary:
	var merged := default_mobile_rate_profile(tab)
	var stored: Variant = hud_config.get("mobile_rate_profiles", {})
	if stored is Dictionary and (stored as Dictionary).get(tab, null) is Dictionary:
		for key in (stored as Dictionary)[tab]:
			merged[key] = (stored as Dictionary)[tab][key]
	return merged


## Called by MobileMenu BEFORE it overwrites QuadSettings with a phone profile.
func set_mobile_rate_source(tab: String) -> void:
	if not hud_config.has("mobile_prev_quad"):
		hud_config["mobile_prev_quad"] = {
			"custom_rates": QuadSettings.custom_rates,
			"rate_roll": QuadSettings.rate_roll,
			"rate_pitch": QuadSettings.rate_pitch,
			"rate_yaw": QuadSettings.rate_yaw,
			"expo_roll": QuadSettings.expo_roll,
			"expo_pitch": QuadSettings.expo_pitch,
			"expo_yaw": QuadSettings.expo_yaw,
		}
	hud_config["mobile_rate_source"] = tab
	save_hud_config()


## Desktop edits (sliders, calibration, reset) take ownership back.
func clear_mobile_rate_source() -> void:
	if not hud_config.has("mobile_rate_source") and not hud_config.has("mobile_prev_quad"):
		return
	hud_config.erase("mobile_rate_source")
	hud_config.erase("mobile_prev_quad")
	save_hud_config()


## Desktop menu entry: undo a mobile-owned mirror so the PC keeps its own feel.
func restore_desktop_rates_if_mobile_owned() -> bool:
	var src := mobile_rate_source()
	if src != "radio" and src != "touch":
		return false
	var snap: Dictionary = hud_config.get("mobile_prev_quad", {})
	if not snap.is_empty():
		QuadSettings.custom_rates = bool(snap.get("custom_rates", false))
		QuadSettings.rate_roll = int(snap.get("rate_roll", QuadSettings.rate_roll))
		QuadSettings.rate_pitch = int(snap.get("rate_pitch", QuadSettings.rate_pitch))
		QuadSettings.rate_yaw = int(snap.get("rate_yaw", QuadSettings.rate_yaw))
		QuadSettings.expo_roll = float(snap.get("expo_roll", QuadSettings.expo_roll))
		QuadSettings.expo_pitch = float(snap.get("expo_pitch", QuadSettings.expo_pitch))
		QuadSettings.expo_yaw = float(snap.get("expo_yaw", QuadSettings.expo_yaw))
		QuadSettings.save_quad_settings()
	clear_mobile_rate_source()
	return true


## Derive the closest preset from the individual simulator aids.  Manual
## changes outside a preset are reported as "custom" so the menu can say so.
func infer_realism_profile() -> String:
	var wind := bool(hud_config.get("wind_sim", false))
	var reb := bool(hud_config.get("reb_zones", false))
	var link := bool(hud_config.get("link_limit", false))
	var infinite := bool(hud_config.get("infinite_battery", false))
	if not wind and not reb and not link and infinite:
		return REALISM_ARCADE
	if wind and reb and link and not infinite:
		return REALISM_COMBAT
	return REALISM_CUSTOM


func refresh_realism_profile() -> String:
	var profile := infer_realism_profile()
	hud_config["realism_profile"] = profile
	return profile


## Apply a preset atomically.  Saves (and emits hud_config_updated) unless the
## caller is batching several changes and wants to save once at the end.
func apply_realism_profile(profile: String, save := true) -> bool:
	var preset := profile.to_lower()
	if preset != REALISM_ARCADE and preset != REALISM_COMBAT:
		return false
	var realism := preset == REALISM_COMBAT
	hud_config["wind_sim"] = realism
	hud_config["reb_zones"] = realism
	hud_config["link_limit"] = realism
	hud_config["infinite_battery"] = not realism
	hud_config["realism_profile"] = preset
	if save:
		save_hud_config()
	else:
		emit_signal("hud_config_updated")
	return true


func is_auto_refill_ammo_enabled() -> bool:
	return bool(hud_config.get("auto_refill_ammo", true))


func set_auto_refill_ammo(enabled: bool) -> void:
	hud_config["auto_refill_ammo"] = enabled
	save_hud_config()
