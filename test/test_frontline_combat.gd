extends Node

## Headless check for the vehicle weak-spot damage model and bonus score.

var _failed := false


func _ready() -> void:
	var vehicle := Vehicle.new()
	vehicle.kind = Vehicle.Kind.TANK
	add_child(vehicle)
	await get_tree().process_frame

	var spots: Array = vehicle.get("_weak_spots")
	_check(spots.size() == 2, "tank has engine and ammo weak spots")

	_check(vehicle.find_child("WeakSpot_*", true, false) == null, "no visible damage plates")
	# ArmorHitbox determines final damage. Its one-time subsystem awards stack
	# with the original spot bonuses. These values predate the visual changes.
	var engine: Dictionary = spots[0]
	_check(engine.bonus == 35 and is_equal_approx(engine.mult, 1.70), "engine zone unchanged")
	_check(spots[1].bonus == 50 and is_equal_approx(spots[1].mult, 1.60), "ammo zone unchanged")
	const ENGINE_SCORE := 35 + 95
	const AMMO_SCORE := 50 + 120
	var engine_world: Vector3 = vehicle.to_global(engine["pos"])
	var before: float = vehicle.health
	vehicle.take_damage(10.0, engine_world)
	var dealt: float = before - vehicle.health
	_check(is_equal_approx(dealt, 17.5),
			"rear armor hit deals %.1f damage" % dealt)
	_check(int(vehicle.get("_bonus_points")) == ENGINE_SCORE,
			"engine hit awards %d bonus points" % ENGINE_SCORE)

	# Second hit on the same module must not farm the bonus again.
	before = vehicle.health
	vehicle.take_damage(10.0, engine_world)
	dealt = before - vehicle.health
	_check(is_equal_approx(dealt, 17.5),
			"engine stays vulnerable after the first hit")
	_check(int(vehicle.get("_bonus_points")) == ENGINE_SCORE,
			"engine bonus is awarded once")

	# A hit on the thick front glacis is reduced by frontal armor.
	var front: Vector3 = vehicle.to_global(Vector3(0.0, 0.7, -3.2))
	before = vehicle.health
	vehicle.take_damage(10.0, front)
	dealt = before - vehicle.health
	_check(is_equal_approx(dealt, 5.5), "front hull mitigates 45% of damage")

	var ammo_world: Vector3 = vehicle.to_global(spots[1]["pos"])
	before = vehicle.health
	vehicle.take_damage(10.0, ammo_world)
	dealt = before - vehicle.health
	_check(is_equal_approx(dealt, 19.0),
			"ammo rack hit deals %.1f damage" % dealt)
	_check(int(vehicle.get("_bonus_points")) ==
			ENGINE_SCORE + AMMO_SCORE,
			"ammo bonus stacks with engine bonus")

	vehicle.take_damage(10.0, ammo_world)
	_check(vehicle._bonus_points == ENGINE_SCORE + AMMO_SCORE, "ammo bonus is awarded once")

	vehicle.queue_free()
	await get_tree().process_frame
	if _failed:
		print("FRONTLINE COMBAT TEST: FAIL")
	else:
		print("FRONTLINE COMBAT TEST: PASS")
	get_tree().quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[PASS] ", message)
	else:
		_failed = true
		print("[FAIL] ", message)
