extends Node

const Presets := preload("res://workshop/resources/drone_preset_definition.gd")
const Custom := preload("res://workshop/scripts/drone_customization.gd")
const Builds := preload("res://workshop/scripts/drone_build_manager.gd")
const Paint := preload("res://scripts/util/FreestylePaint.gd")
var failures := 0
var output := OS.get_environment("FULL_SHOTS")


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, label: String) -> void:
	print("[FULL] ", label, " ", "PASS" if condition else "FAIL")
	if not condition:
		failures += 1


func shot(tag: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	check(image.save_png(output.path_join(tag + ".png")) == OK, tag)


func settle() -> void:
	for i in 3:
		await get_tree().process_frame


func _run() -> void:
	await settle()
	var store = FullVersion.backend
	if not OS.has_feature("editor") or store == null or not store.has_method("refund") or not "full_qa" in OS.get_user_data_dir():
		push_error("Use --full-version-test and an isolated full_qa APPDATA profile")
		get_tree().quit(2)
		return
	if "--restart" in OS.get_cmdline_user_args():
		check(FullVersion.owned, "restart keeps purchase")
		store.online = false
		FullVersion.request("refresh")
		await settle()
		check(FullVersion.owned, "offline entitlement")
		store.reinstall()
		check(not FullVersion.owned, "reinstall without local state")
		store.online = true
		FullVersion.request("restore")
		await settle()
		check(FullVersion.owned and FullVersion.status == "restored", "restore from account")
		store.refund()
		FullVersion.request("refresh")
		await settle()
		check(not FullVersion.owned and not Global.is_mission_unlocked(3), "refund after restart")
		_finish()
		return
	check(not FullVersion.owned and not FullVersion.busy, "clean boot")
	_check_transport()
	var en := "--en" in OS.get_cmdline_user_args()
	Loc.set_language(1 if en else 0, false)
	var menu = load("res://GUI/mobile/MobileMenu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(1.1).timeout
	check(not is_instance_valid(FullVersion._offer) and menu._selected_map == "ruins", "no unsolicited offer")
	check(DroneCatalog.allowed_for_map() == [10, 3] and DroneCatalog.first_combat_index() == 3, "free fleet")
	check(Global.is_mission_unlocked(1) and Global.is_mission_unlocked(2) and not Global.is_mission_unlocked(3), "free missions")
	check(not Progress.try_unlock("map_airport") and not Progress.is_unlocked("mode_special_1"), "no coin bypass")
	var factory := Presets.build_configuration("factory", 10, "freestyle_3")
	check(Custom.save_active_config(10, factory) == OK, "factory saves")
	var blocked := 0
	for pid in Presets.PRESET_ORDER:
		if pid == "factory":
			continue
		var cfg := Presets.build_configuration(pid, 10, "freestyle_3")
		if cfg != null and Custom.save_active_config(10, cfg) == ERR_UNAUTHORIZED and Builds.save_build("blocked", cfg).is_empty():
			blocked += 1
	check(blocked == Presets.PRESET_ORDER.size() - 1 and not Paint.save(10, Paint.choices(10)), "preview configs only %d" % blocked)
	await shot("home")
	menu._show("play")
	for mode in menu._play_modes_row.get_children():
		if mode.get_meta("mode_id", -1) == Global.PlayMode.COMBAT:
			mode.pressed.emit()
	check(Global.drone_preset == 3, "combat auto-selects FPV 5")
	menu._mission_buttons["tac:2"].pressed.emit()
	check(menu._selected_mission == 2, "select TAC-02")
	menu._mission_buttons["tac:1"].pressed.emit()
	await shot("free")
	menu._select_map("airport")
	check(is_instance_valid(FullVersion._offer) and menu._selected_map == "ruins", "paid map offer")
	FullVersion._offer.queue_free()
	await settle()
	menu._mission_buttons["tac:3"].pressed.emit()
	check(is_instance_valid(FullVersion._offer) and menu._selected_mission != 3, "mission offer")
	FullVersion._offer.queue_free()
	await settle()
	menu._show("drone")
	await settle()
	var paid_row := menu._hangar_list_container.get_child(2) as Button
	paid_row.pressed.emit()
	check(is_instance_valid(FullVersion._offer) and Global.drone_preset == 3 and paid_row.icon != null, "locked drone only previews")
	FullVersion._offer.queue_free()
	await settle()
	await shot("hangar")
	menu._show("main")
	menu._version_button.pressed.emit()
	await settle()
	var offer = FullVersion._offer
	check(offer._buy.text.contains("$3.99") and offer._title.text == ("Full Version" if en else "Повна версія"), "localized price and title")
	await shot("offer")
	if "--phone-qa" in OS.get_cmdline_user_args():
		offer.find_child("TestFull", true, false).pressed.emit()
		check(FullVersion.owned and Global.is_mission_unlocked(20) and paid_row.icon == null, "phone Full")
		await shot("switch_full")
		offer.find_child("TestFree", true, false).pressed.emit()
		check(not FullVersion.owned and not Global.is_mission_unlocked(3) and paid_row.icon != null, "phone Free")
		offer.queue_free()
		await settle()
		menu._version_button.pressed.emit()
		offer = FullVersion._offer
	for result in ["cancelled", "error", "offline", "pending", "success"]:
		store.online = result != "offline"
		store.outcome = result
		FullVersion.request("refresh")
		await settle()
		offer._buy.pressed.emit()
		FullVersion.request("buy")
		await settle()
		check(FullVersion.owned if result == "success" else not FullVersion.owned and FullVersion.status == result, result)
	await shot("active")
	check(paid_row.icon == null, "live hangar refresh")
	check(DroneCatalog.allowed_for_map().size() > 2 and Global.is_mission_unlocked(20) and Progress.is_unlocked("mode_special_13") and menu._mission_buttons["tac:3"].icon == null, "live catalog refresh")
	FullVersion.request("buy")
	await settle()
	check(store.purchases == 1, "no second purchase")
	offer.queue_free()
	await settle()
	menu._show("play")
	await shot("catalog")
	menu.queue_free()
	await settle()
	if "--workshop" in OS.get_cmdline_user_args():
		store.refund()
		Global.workshop_initial_preset = 10
		var workshop = load("res://workshop/scenes/drone_workshop.tscn").instantiate()
		add_child(workshop)
		await get_tree().create_timer(1.2).timeout
		workshop._on_category_selected("presets")
		await settle()
		var visits := 0
		for pid in Presets.PRESET_ORDER:
			workshop._on_design_preset_selected(pid)
			await get_tree().process_frame
			if workshop._active_preset_id == pid:
				visits += 1
		check(visits == Presets.PRESET_ORDER.size(), "3D style previews")
		workshop._on_design_preset_selected("ice")
		workshop.set_drawers_open(false, true)
		for i in 180:
			if not workshop._thumb_renderer.is_busy():
				break
			await get_tree().process_frame
		await shot("preview")
		workshop._on_apply_pressed()
		check(is_instance_valid(FullVersion._offer) and not Custom.has_custom_config(10), "workshop apply gate")
		FullVersion.request("buy")
		await settle()
		FullVersion._offer.queue_free()
		await settle()
		workshop._on_apply_pressed()
		check(Custom.has_custom_config(10), "paid style saved after purchase")
		workshop._release_workshop_resources()
		await settle()
		workshop.queue_free()
		await settle()
	_finish()


func _check_transport() -> void:
	# Check the Godot half of the Swift protocol without requesting a purchase.
	var bridge := preload("res://scripts/store/AppleStore.gd").new()
	add_child(bridge)
	var received := []
	bridge.snapshot.connect(func(full: bool, price: String, status: String, busy: bool):
		received.append([full, price, status, busy])
	)
	bridge.request("refresh")
	var command: Dictionary = JSON.parse_string(OS.get_environment(bridge.COMMAND))
	check(command.product == FullVersion.PRODUCT_ID and command.action == "refresh", "store request")
	var reply := {"session": command.session, "serial": 0, "full": true, "price": "3,99 €", "status": "", "busy": false}
	OS.set_environment(bridge.RESPONSE, JSON.stringify(reply))
	bridge._poll()
	check(received.is_empty(), "ignore stale responses")
	reply.serial = command.serial
	OS.set_environment(bridge.RESPONSE, JSON.stringify(reply))
	bridge._poll()
	check(received == [[true, "3,99 €", "", false]], "localized store response")
	OS.unset_environment(bridge.COMMAND)
	OS.unset_environment(bridge.RESPONSE)
	bridge.queue_free()


func _finish() -> void:
	Audio.stop_menu_music()
	DroneCatalog.flush_prefetch()
	DroneCatalog.clear_model_cache()
	await get_tree().create_timer(1.0).timeout
	print("[FULL] failures=", failures)
	get_tree().quit(1 if failures else 0)
