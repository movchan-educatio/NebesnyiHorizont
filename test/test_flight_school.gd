extends Node3D

## QA suite for the six-module Flight School.  It builds the real course in an
## empty scene and teleports the drone through each module's success condition,
## so every state transition is exercised without a human pilot.

const FlightSchool = preload("res://scripts/util/flight_school.gd")
const LocScript = preload("res://scripts/util/localization_manager.gd")

var school: FlightSchool = null
var drone: Drone = null
var _saved_records: Dictionary = {}
var _saved_language: int = LocScript.Language.UA


func _ready() -> void:
	OS.set_environment("DRONE_TUTORIAL_SKIP_BRIEF", "1")
	_saved_records = Global.campaign_records.duplicate(true)
	_saved_language = LocScript.get_language()
	LocScript.set_language(LocScript.Language.UA, false)
	print("=== FLIGHT SCHOOL 6-MODULE QA ===")
	Global.play_mode = Global.PlayMode.TUTORIAL
	Global.drone_preset = 0
	Global.set_tutorial_completed(false)

	var scene := load("res://drone/drones/Drone1.tscn") as PackedScene
	assert(scene != null)
	drone = scene.instantiate() as Drone
	add_child(drone)
	drone.freeze = true
	drone.global_position = Vector3(0.0, 1.0, 0.0)

	var hud_root := Control.new()
	hud_root.custom_minimum_size = Vector2(1280, 720)
	add_child(hud_root)

	school = FlightSchool.new()
	add_child(school)
	school.initialize(self, drone, 0.0)
	school.setup_hud(hud_root)
	await get_tree().process_frame
	await get_tree().physics_frame

	assert(school.current_step == FlightSchool.Step.GATES)
	assert(school.passed_count == 0)
	assert(school._gates.size() == FlightSchool.GATE_COUNT)
	assert(school._dots.size() == FlightSchool.GATE_COUNT)
	print("[OK] course built: 6 gates, 6 progress dots")

	# Fly the gates in a scrambled order.
	drone.flight_controller.set_armed(true)
	var order := [3, 0, 5, 1, 4, 2]
	for n in range(order.size()):
		_cross(school._gates[order[n]])
		assert(school.passed_count == n + 1, "gate %d should count" % n)
		if n < order.size() - 1:
			assert(school.current_step == FlightSchool.Step.GATES)
	assert(school.current_step == FlightSchool.Step.COMPLETED)
	assert(Global.is_tutorial_completed())
	print("[OK] 6 gates in any order, graduation")

	# --- Error assistant ---------------------------------------------------
	school._error_cooldown = 0.0
	drone.flight_controller.set_armed(true)
	drone.global_position = Vector3(0.0, 20.0, 0.0)
	drone.linear_velocity = Vector3(0.0, 8.0, 0.0)
	drone.rotation = Vector3.ZERO
	school._step_alt = 20.0
	school._check_pilot_errors(0.05)
	print("  toast1=", school._toast_lbl.text)
	assert(school._toast_lbl.text.contains("ПЕРЕГАЗОВКА"), school._toast_lbl.text)

	school._error_cooldown = 0.0
	drone.global_position = Vector3(0.0, 10.0, 0.0)
	drone.linear_velocity = Vector3(0.0, -3.0, 0.0)
	drone.rotation = Vector3(0.0, 0.0, PI)
	school._step_alt = 10.0
	school._check_pilot_errors(0.05)
	print("  toast2=", school._toast_lbl.text)
	assert(school._toast_lbl.text.contains("ГОРИЗОНТ"), school._toast_lbl.text)

	school._error_cooldown = 0.0
	drone.rotation = Vector3.ZERO
	drone.linear_velocity = Vector3(0.2, -6.5, 0.1)
	school._step_alt = 15.0
	school._check_pilot_errors(0.05)
	print("  toast3=", school._toast_lbl.text)
	assert(school._toast_lbl.text.contains("КІЛЬЦЕ"), school._toast_lbl.text)

	school._error_cooldown = 0.0
	drone.linear_velocity = Vector3(7.0, 0.0, 0.0)
	school._step_alt = 8.0
	school._check_pilot_errors(0.05)
	print("  toast4=", school._toast_lbl.text)
	assert(school._toast_lbl.text.contains("ЗНОС"), school._toast_lbl.text)
	print("[OK] pilot error assistant")

	print("=== RESULT: FLIGHT SCHOOL 6-MODULE QA PASS ===")
	Global.campaign_records = _saved_records
	Global.save_campaign_records()
	LocScript.set_language(_saved_language, false)
	get_tree().quit(0)


func _cross(gate: Dictionary) -> void:
	var p: Vector3 = gate["pos"]
	school._has_prev = false
	drone.global_position = Vector3(p.x, p.y, p.z + 3.0)
	drone.linear_velocity = Vector3(0.0, 0.0, -6.0)
	school.update_flight_school(0.05)
	drone.global_position = Vector3(p.x, p.y, p.z - 3.0)
	school.update_flight_school(0.05)
