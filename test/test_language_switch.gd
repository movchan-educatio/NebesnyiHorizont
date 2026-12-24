extends Node

## Headless autotest verifying crash-free, SubViewport-preserving language
## switching (uk -> en -> uk -> en) across MobileMenu, embedded_pause MobileMenu,
## MainMenu, and StartScreen.

const MOBILE_MENU_SCN := preload("res://GUI/mobile/MobileMenu.tscn")
const MAIN_MENU_SCN := preload("res://GUI/MainMenu.tscn")
const START_SCREEN_SCN := preload("res://GUI/StartScreen.tscn")
const LocScript := preload("res://scripts/util/localization_manager.gd")

var _failures := 0


func _ready() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[TEST_LANG_SWITCH] PASS ", msg)
	else:
		_failures += 1
		push_error("[TEST_LANG_SWITCH] FAIL " + msg)


func _wait_frames(n: int = 3) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _run() -> void:
	var saved_lang := LocScript.get_language()
	var had_mob := OS.has_environment("MOBILE_UI")
	var saved_mob := OS.get_environment("MOBILE_UI")
	var had_no_rec := OS.has_environment("DRONE_NO_RECORD")
	var saved_no_rec := OS.get_environment("DRONE_NO_RECORD")

	OS.set_environment("DRONE_NO_RECORD", "1")
	OS.set_environment("MOBILE_UI", "1")
	LocScript.set_language(LocScript.Language.UA, false)

	# 1. Full MobileMenu: 4+ consecutive toggles preserving all 3 live SubViewports
	var mobile := MOBILE_MENU_SCN.instantiate() as Control
	add_child(mobile)
	await _wait_frames(4)

	var hero_vp_0: SubViewport = mobile.get("_hero_viewport") as SubViewport
	var hangar_vp_0: SubViewport = mobile.get("_hangar_viewport") as SubViewport
	var radio_vp_0: SubViewport = mobile.get("_radio_viewport") as SubViewport
	_check(hero_vp_0 != null and is_instance_valid(hero_vp_0), "MobileMenu has _hero_viewport")
	_check(hangar_vp_0 != null and is_instance_valid(hangar_vp_0), "MobileMenu has _hangar_viewport")
	_check(radio_vp_0 != null and is_instance_valid(radio_vp_0), "MobileMenu has _radio_viewport")
	var hero_id := hero_vp_0.get_instance_id() if hero_vp_0 != null else 0
	var hangar_id := hangar_vp_0.get_instance_id() if hangar_vp_0 != null else 0
	var radio_id := radio_vp_0.get_instance_id() if radio_vp_0 != null else 0

	var tabs_for_toggle := [
		{"screen": "main", "expect_lang": LocScript.Language.EN},
		{"screen": "settings", "expect_lang": LocScript.Language.UA},
		{"screen": "play", "expect_lang": LocScript.Language.EN},
		{"screen": "drone", "expect_lang": LocScript.Language.UA},
		{"screen": "settings", "expect_lang": LocScript.Language.EN},
		{"screen": "main", "expect_lang": LocScript.Language.UA},
	]

	for i in range(tabs_for_toggle.size()):
		var step: Dictionary = tabs_for_toggle[i]
		var target_scr := str(step["screen"])
		var expect_lang: int = int(step["expect_lang"])
		mobile.call("_show", target_scr)
		if target_scr == "settings":
			mobile.set("_settings_tab", "sys")
			mobile.call("_switch_settings_tab")
		await _wait_frames(2)

		mobile.call("_on_toggle_language")
		await _wait_frames(4)

		var cur_lang: int = int(LocScript.get_language())
		_check(cur_lang == expect_lang, "Toggle #%d on '%s' switched language to %s" % [
			i + 1, target_scr, "EN" if expect_lang == LocScript.Language.EN else "UA"])
		_check(not bool(mobile.get("_lang_toggle_busy")), "Toggle #%d cleared _lang_toggle_busy" % (i + 1))
		_check(not bool(mobile.get("_rebuilding_screens")), "Toggle #%d cleared _rebuilding_screens" % (i + 1))

		var hero_vp_now: SubViewport = mobile.get("_hero_viewport") as SubViewport
		var hangar_vp_now: SubViewport = mobile.get("_hangar_viewport") as SubViewport
		var radio_vp_now: SubViewport = mobile.get("_radio_viewport") as SubViewport
		_check(hero_vp_now != null and is_instance_valid(hero_vp_now) and hero_vp_now.get_instance_id() == hero_id,
			"Toggle #%d preserved _hero_viewport instance" % (i + 1))
		_check(hangar_vp_now != null and is_instance_valid(hangar_vp_now) and hangar_vp_now.get_instance_id() == hangar_id,
			"Toggle #%d preserved _hangar_viewport instance" % (i + 1))
		_check(radio_vp_now != null and is_instance_valid(radio_vp_now) and radio_vp_now.get_instance_id() == radio_id,
			"Toggle #%d preserved _radio_viewport instance" % (i + 1))

		var lang_btn: Button = mobile.get("_lang_top_btn") as Button
		var expected_btn := "EN" if expect_lang == LocScript.Language.EN else "UA"
		_check(lang_btn != null and is_instance_valid(lang_btn) and lang_btn.text == expected_btn,
			"Toggle #%d updated masthead button to '%s'" % [i + 1, expected_btn])
		if i == 0:
			var cyrillic := RegEx.new()
			cyrillic.compile("[А-Яа-яІіЇїЄєҐґ]")
			var panels: Dictionary = mobile.get("_settings_panels")
			var untranslated := PackedStringArray()
			for tab in panels:
				for control in panels[tab].find_children("*", "Control", true, false):
					if (control is Label or control is Button) and cyrillic.search(control.text) != null:
						untranslated.append(str(tab) + " " + str(control.text))
			_check(untranslated.is_empty(), "English settings labels " + str(untranslated))

	# Verify deferred GFX tab refresh does not crash or leak.
	mobile.call("_show", "settings")
	mobile.set("_settings_tab", "gfx")
	mobile.call("_switch_settings_tab")
	mobile.call("_refresh_gfx_tab")
	await _wait_frames(3)
	_check(not bool(mobile.get("_gfx_refresh_pending")), "Deferred _refresh_gfx_tab completed cleanly")

	mobile.queue_free()
	await _wait_frames(4)

	# 2. Embedded Pause MobileMenu: must NEVER create hero/hangar SubViewports on language toggle
	LocScript.set_language(LocScript.Language.UA, false)
	var pause_mobile := MOBILE_MENU_SCN.instantiate() as Control
	pause_mobile.set_meta("embedded_pause", true)
	add_child(pause_mobile)
	await _wait_frames(3)
	pause_mobile.call("_show", "settings")
	await _wait_frames(2)

	for i in range(4):
		var want_lang: int = LocScript.Language.EN if (i % 2 == 0) else LocScript.Language.UA
		pause_mobile.call("_on_toggle_language")
		await _wait_frames(3)
		_check(int(LocScript.get_language()) == want_lang, "Embedded pause toggle #%d OK" % (i + 1))
		_check(pause_mobile.get("_hero_viewport") == null, "Embedded pause toggle #%d did NOT spawn _hero_viewport" % (i + 1))
		_check(pause_mobile.get("_hangar_viewport") == null, "Embedded pause toggle #%d did NOT spawn _hangar_viewport" % (i + 1))

	pause_mobile.queue_free()
	await _wait_frames(4)

	# 3. Desktop MainMenu & StartScreen: 4 consecutive toggles each
	OS.unset_environment("MOBILE_UI")
	LocScript.set_language(LocScript.Language.UA, false)

	var main_menu := MAIN_MENU_SCN.instantiate() as Control
	add_child(main_menu)
	await _wait_frames(3)
	for i in range(4):
		var want_m: int = LocScript.Language.EN if (i % 2 == 0) else LocScript.Language.UA
		main_menu.call("_on_toggle_language")
		await _wait_frames(2)
		_check(int(LocScript.get_language()) == want_m, "MainMenu toggle #%d OK" % (i + 1))
		_check(not bool(main_menu.get("_lang_toggle_busy")), "MainMenu toggle #%d cleared busy flag" % (i + 1))
	main_menu.queue_free()
	await _wait_frames(3)

	LocScript.set_language(LocScript.Language.UA, false)
	var start_scr := START_SCREEN_SCN.instantiate() as Control
	add_child(start_scr)
	await _wait_frames(3)
	for i in range(4):
		var want_s: int = LocScript.Language.EN if (i % 2 == 0) else LocScript.Language.UA
		start_scr.call("_on_toggle_language")
		await _wait_frames(2)
		_check(int(LocScript.get_language()) == want_s, "StartScreen toggle #%d OK" % (i + 1))
		_check(not bool(start_scr.get("_lang_toggle_busy")), "StartScreen toggle #%d cleared busy flag" % (i + 1))
	start_scr.queue_free()
	await _wait_frames(3)

	# Restore original language without overwriting user config unnecessarily.
	LocScript.set_language(saved_lang, true)
	if had_mob:
		OS.set_environment("MOBILE_UI", saved_mob)
	else:
		OS.unset_environment("MOBILE_UI")
	if had_no_rec:
		OS.set_environment("DRONE_NO_RECORD", saved_no_rec)
	else:
		OS.unset_environment("DRONE_NO_RECORD")

	print("[TEST_LANG_SWITCH] failures=%d RESULT=%s" % [_failures, "PASS" if _failures == 0 else "FAIL"])
	Audio.stop_menu_music()
	await get_tree().create_timer(0.4).timeout
	get_tree().quit(0 if _failures == 0 else 1)
