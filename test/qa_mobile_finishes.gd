extends Node

class TestRig extends "res://sceneries/OilRigLevel.gd":
	var notice := ""

	func _set_flash(text: String) -> void:
		notice = text


## Run only with a dedicated disposable profile. Never overwrite player data.
func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_shots/altqa_test/") or OS.has_feature("mobile"):
		get_tree().quit(2)
		return
	OS.unset_environment("DRONE_NO_RECORD")
	Progress.qa_reset()
	Global.campaign_records.clear()
	var id := "lis_forest_freestyle"
	var summary := preload("res://GUI/mobile/ArcadeSummary.gd")
	Global.campaign_records["training_" + id] = {"completed": true, "best_passed": 2, "total": 8, "best_time": 4.0, "runs": 1}
	var ok: bool = summary.goal(Global.get_training_record(id), true).badge == "BRONZE  0/1"
	for i in range(1, 12):
		var result := Global.record_training_result(id, 51.0 - i, 8, 8, true)
		var bonus := 50 if i == 5 else (100 if i == 10 else 0)
		ok = ok and result.finishes == i and result.milestone_bonus == bonus and result.new_best
		if i == 4:
			ok = ok and summary.goal(result, false).hint.contains("50 монет")
		if i == 5:
			ok = ok and summary.goal(result, true).hint.contains("100 bonus coins")
		if i == 10:
			ok = ok and summary.goal(result, false).badge == "ЗОЛОТО"
		var coins := Progress.coins
		Global.record_training_result(id, 1.0, 1, 8, true)
		Global.record_training_result(id, 0.0, 8, 8, true)
		ok = ok and coins == Progress.coins and Global.get_training_record(id).best_time == 51.0 - i
		Global.load_campaign_records()
		Progress.load_progress()
	ok = ok and Progress.coins == 81 + 7 * 51 + 150
	ok = ok and Global.get_records_report(false).contains("Фініші 11") and Global.get_records_report(true).contains("Finishes 11")
	var slower := Global.record_training_result(id, 59.0, 8, 8, true)
	ok = ok and not slower.new_best and slower.best_time == 40.0 and slower.finishes == 12
	Progress.qa_reset()
	var rig := TestRig.new()
	var drone := Node3D.new()
	drone.name = "Drone"
	rig.add_child(drone)
	rig._rig_gate_triggers.resize(30)
	for i in range(29):
		rig._rig_gates_passed[i] = true
	rig._rig_lap_start = Time.get_ticks_msec() / 1000.0 - 60.0
	rig._on_oilrig_gate_entered(drone, 29)
	ok = ok and not rig.notice.is_empty() and rig._rig_gates_passed.is_empty()
	ok = ok and Global.get_training_record("oilrig").get("finishes") == 1
	ok = ok and Progress.daily_caps.get("daily_training", {}).get("count") == 1
	rig.free()
	var controls := preload("res://GUI/mobile/SessionControls.gd").new()
	add_child(controls)
	controls.configure(false, Button.new(), Button.new(), Label.new())
	controls._toggle_run()
	ok = ok and controls._active() != null
	await get_tree().process_frame
	controls._toggle_run()
	await get_tree().process_frame
	ok = ok and controls._active() == null and FileAccess.get_file_as_string("user://mobile_latest.jsonl").contains("stopped")
	print("[FINISHES] ok=", ok, " coins=", Progress.coins)
	get_tree().quit(0 if ok else 1)
