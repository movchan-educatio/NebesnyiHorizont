extends Node

## Run with an isolated user data directory. Exercise real buttons, models and saved profiles.
const Workshop := preload("res://workshop/scripts/drone_workshop.gd")
const Editor := preload("res://workshop/scripts/workshop_tuning_editor.gd")
const Spec := preload("res://workshop/scripts/drone_engineering_spec.gd")
const BF := preload("res://workshop/scripts/betaflight_tuning.gd")
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("[PRO] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _ready() -> void:
	OS.set_environment("MOBILE_UI", "1")
	OS.set_environment("QA_SIMULATE_IOS", "1")
	call_deferred("_run")


func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.has_environment("TUNING_QA_DIR"):
		return
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("TUNING_QA_DIR").path_join(label + ".png")
	_check(get_viewport().get_texture().get_image().save_png(path) == OK, label + " screenshot")


func _run() -> void:
	if Global.startup:
		Global.initialize()
	Global.drone_preset = 11
	var old_spec := Spec.get_spec(11)
	var old_bf := BF.get_profile(11)
	var had_bf := BF.has_profile(11)
	var rates_before := {}
	for key in ["rate_roll", "rate_pitch", "rate_yaw", "expo_roll", "expo_pitch", "expo_yaw", "rate_type", "custom_rates"]:
		rates_before[key] = QuadSettings.get(key)
	Spec.save_spec(11, Spec.make_default_spec())
	var ws := preload("res://workshop/scenes/drone_workshop.tscn").instantiate() as Workshop
	add_child(ws)
	await get_tree().process_frame
	ws.set_drawers_open(true, false)
	ws._category_buttons["tuning"].pressed.emit()
	ws.set_drawers_open(false, true)
	await get_tree().process_frame
	var ed := ws.find_child("WorkshopTuningEditor", true, false) as Editor
	var scroll := ws._inspector_vbox.get_parent() as ScrollContainer
	_check(ed.is_visible_in_tree() and ws._right_drawer_open, "mobile inspector")
	var model := ws._preview.get_current_model()
	var before := ws._working_config.to_dict()
	var stock := ws._focus_pill_lbl.text
	await _capture("stock")
	for pair in [
		["motors_freestyle_2306", "WorkshopModMotorRotor"],
		["motors_longrange_2807", "WorkshopModMotorRotor"],
		["motors_race_high_kv", "WorkshopModMotorRotor"],
		["props_bi_blade_eco", "WorkshopModPropRotor"],
		["props_tri_blade_race", "WorkshopModPropRotor"],
		["props_five_blade_cine", "WorkshopModPropRotor"],
		["props_quad_blade_grip", "WorkshopModPropRotor"],
		["battery_lipo_4s_1500", "ModBatteryAssembly"],
		["battery_lipo_6s_1300", "ModBatteryAssembly"],
		["battery_liion_6s2p_8400", "ModBatteryAssembly"],
		["battery_lipo_6s_2200", "ModBatteryAssembly"],
		["vtx_link_analog_lr", "ModAntennaAssembly"],
		["vtx_link_digital_o3", "ModAntennaAssembly"],
		["vtx_link_thermal_flir", "ModCameraTiltPivot"],
		["vtx_link_fiber_spool", "ModFiberSpool"],
	]:
		var button := ed.find_child(pair[0], true, false) as Button
		var previous := ws._focus_pill_lbl.text
		scroll.ensure_control_visible(button)
		button.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		var selected := ed.find_child(pair[0], true, false) as Button
		scroll.ensure_control_visible(selected)
		_check(selected.is_visible_in_tree() and selected.text.begins_with("✓") and model.find_child(pair[1], true, false) != null and ws._focus_pill_lbl.text != previous, pair[0])
		await _capture(pair[0])
	_check(before == ws._working_config.to_dict(), "cosmetic build unchanged")
	Spec.reload_from_disk()
	_check(Spec.get_spec(11).vtx_link == "fiber_spool", "saved hardware")
	ws._on_category_selected("drones")
	await get_tree().process_frame
	_check(model.find_child("ModFiberSpool", true, false) == null, "restore cosmetic build")
	ws._on_category_selected("tuning")
	await get_tree().process_frame
	ed = ws.find_child("WorkshopTuningEditor", true, false) as Editor
	_check(model.find_child("ModFiberSpool", true, false) != null, "restore tuning preview")
	ed._body_box.get_child(0).get_child(0).pressed.emit()
	await get_tree().process_frame
	_check(ws._focus_pill_lbl.text == stock and model.find_child("WorkshopModPropRotor", true, false) == null, "stock")
	ed._subtab_btns.betaflight.pressed.emit()
	scroll.scroll_vertical = 0
	await get_tree().process_frame
	ed.find_child("Preset_race", true, false).pressed.emit()
	await get_tree().process_frame
	_check(ws._focus_pill_lbl.text.contains("920") and QuadSettings.rate_roll == 920, "race rates")
	await _capture("race")
	var code := ed._code_edit.text
	var sliders := ed.find_children("*", "HSlider", true, false)
	var slider := sliders[8] as HSlider
	slider.drag_started.emit()
	slider.value = 37
	_check(ed._code_edit.text != code and ws._focus_pill_lbl.text.contains("Yaw D") and ed._pending_save, "live PID")
	slider.drag_ended.emit(true)
	_check(not ed._pending_save and BF.get_profile(11).pid_yaw[2] == 37, "save PID on release")
	ed._body_box.get_child(-1).pressed.emit()
	await get_tree().process_frame
	_check(QuadSettings.rate_roll == 667 and not BF.has_profile(11), "reset rates")
	Spec.save_spec(11, old_spec)
	if had_bf:
		BF.save_profile(11, old_bf)
	for key in rates_before:
		QuadSettings.set(key, rates_before[key])
	QuadSettings.save_quad_settings()
	ws.queue_free()
	await get_tree().process_frame
	print("[PRO] failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)
