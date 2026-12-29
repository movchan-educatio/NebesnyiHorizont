extends Node3D

## Mobile-only regression test for infantry LOD and animation.
## Authored infantry GLBs drive the skeleton via an AnimationPlayer; the legacy
## merged/spetsnaz soldiers keep the procedural pose assertions.
const TEST_NAME := "MOBILE_INFANTRY_LOD"
var _failures := 0


func _ready() -> void:
	OS.set_environment("MOBILE_UI", "1")
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print("[", TEST_NAME, "] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _run() -> void:
	var soldier := EnemyRifleman.new()
	soldier.name = "MobileSoldier"
	add_child(soldier)
	var camera := Camera3D.new()
	camera.current = true
	add_child(camera)
	await get_tree().process_frame
	await get_tree().process_frame
	if soldier.get("_detailed_rig") == null:
		_check(false, "detailed skinned rig loaded")
		get_tree().quit(1)
		return
	_check(soldier.get("_lod_proxy") != null, "mobile LOD proxy created")

	camera.global_position = Vector3(0, 1.5, 50)
	soldier.call("_update_lod", 0.3)
	var rig := soldier.get("_detailed_rig") as DetailedSoldierRig
	var authored := bool(rig.call("uses_authored_animations"))
	_check(float(rig.get("_mobile_animation_hz")) == 30.0,
			"near LOD updates animation at 30 Hz")
	# Imported GLB bones carry numeric suffixes; use the rig's resolved index.
	var thigh := int(rig.get("_b_thigh_l"))
	_check(thigh >= 0, "left thigh bone available for pose rate test")
	if authored:
		# The authored player must own all eight baked clips; the procedural
		# preview player is deliberately not created for these soldiers.
		var cp := rig.clip_player as AnimationPlayer
		var clip_names := ["Idle_Ready", "Walk_Terrain", "Sprint_Terrain",
				"Fire_Burst", "Take_Cover", "Cover_Peek_Fire", "Hit_React",
				"Death_Collapse"]
		var all_clips := cp != null
		if cp != null:
			for clip_name in clip_names:
				if not cp.has_animation(clip_name):
					all_clips = false
		_check(all_clips, "authored clip player hosts all eight animations")
		var active_before := String(rig.call("get_active_animation"))
		rig.set_walk(PI * 0.5, 1.0)
		_check(String(rig.call("get_active_animation")) == active_before,
				"set_walk does not bypass the mobile animation rate limit")
		rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Walk_Terrain",
				"walk animation updates on the next scheduled mobile tick")
		rig.set_walk(0.0, 0.45)
		rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Walk_Terrain",
				"walk stride selects Walk_Terrain")
		rig.set_walk(0.0, 1.35)
		rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Sprint_Terrain",
				"run stride selects Sprint_Terrain")
		rig.set_crouch(true)
		for i in range(14):
			rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Take_Cover",
				"crouch selects Take_Cover")
		rig.set_firing(true)
		rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Cover_Peek_Fire",
				"crouched firing selects Cover_Peek_Fire")
		rig.set_crouch(false)
		for i in range(14):
			rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Fire_Burst",
				"standing firing selects Fire_Burst")
		rig.set_firing(false)
		var rifle := rig.get("rifle_pivot") as Node3D
		_check(rifle != null, "rifle pivot available for the authored weapon")
		if rifle != null:
			var attachment := rifle.get_parent() as BoneAttachment3D
			_check(attachment != null and attachment.get_parent() == rig.skeleton,
					"rifle pivot lives under the skeleton bone attachment")
			_check(rig.muzzle != null and rig.muzzle.get_parent() == rifle,
					"muzzle marker follows the authored weapon bone")
	else:
		if thigh >= 0:
			var original_pose := rig.skeleton.get_bone_pose_rotation(thigh)
			rig.set_walk(PI * 0.5, 1.0)
			_check(rig.skeleton.get_bone_pose_rotation(thigh).is_equal_approx(original_pose),
					"set_walk does not bypass the mobile pose rate limit")
			rig.call("_process", 1.0 / 30.0)
			_check(not rig.skeleton.get_bone_pose_rotation(thigh).is_equal_approx(original_pose),
					"walk pose updates on the next scheduled mobile tick")
	rig.set_walk(0.0, 0.45)
	_check(float(rig.get("_run_blend")) == 0.0, "walk cycle uses its walk stride")
	rig.set_walk(0.0, 1.35)
	_check(float(rig.get("_run_blend")) == 1.0, "run cycle blends to full run")
	_check(bool(soldier.get("_model").visible) and not bool(soldier.get("_lod_proxy").visible),
			"near LOD shows detailed soldier")

	camera.global_position = Vector3(0, 1.5, 150)
	soldier.call("_update_lod", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 15.0,
			"mid LOD updates animation at 15 Hz")
	_check(not bool(soldier.get("_model").visible) and bool(soldier.get("_lod_proxy").visible),
			"mid LOD swaps to the impostor proxy")
	var impostor := soldier.get("_lod_impostor") as Sprite3D
	_check(impostor != null and impostor.hframes == 2 and impostor.vframes == 2,
			"mid LOD uses the four-view baked billboard atlas")
	if impostor != null:
		_check(impostor.frame >= 0 and impostor.frame < 4,
				"billboard selects a valid directional frame")

	camera.global_position = Vector3(0, 1.5, 300)
	soldier.call("_update_lod", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 0.0,
			"mid-far impostor suspends 3D skeleton pose updates")
	_check(not bool(soldier.get("_model").visible) and bool(soldier.get("_lod_proxy").visible),
			"mid-far LOD (300 m) keeps impostor visible on combat distances")

	camera.global_position = Vector3(0, 1.5, 550)
	soldier.call("_update_lod", 0.3)
	_check(not bool(soldier.get("_model").visible) and bool(soldier.get("_lod_proxy").visible),
			"combat-range LOD (550 m) keeps impostor visible")

	camera.global_position = Vector3(0, 1.5, 700)
	soldier.call("_update_lod", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 0.0,
			"hidden far LOD (>650 m) suspends pose updates")
	_check(not bool(soldier.get("_model").visible) and not bool(soldier.get("_lod_proxy").visible),
			"far LOD (>650 m) hides model and proxy")

	camera.global_position = Vector3(0, 1.5, 50)
	soldier.call("_update_lod", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 30.0
			and bool(soldier.get("_model").visible)
			and not bool(soldier.get("_lod_proxy").visible),
			"near LOD restores rig and animation after far culling")
	# No Drone is present in this test scene; visual LOD must still follow the
	# camera instead of freezing behind the AI's no-drone early return.
	camera.global_position = Vector3(0, 1.5, 700)
	soldier.call("_physics_process", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 0.0
			and not bool(soldier.get("_model").visible)
			and not bool(soldier.get("_lod_proxy").visible),
			"camera-based far LOD updates even without a Drone")
	camera.global_position = Vector3(0, 1.5, 50)
	soldier.call("_physics_process", 0.3)
	_check(float(rig.get("_mobile_animation_hz")) == 30.0
			and bool(soldier.get("_model").visible),
			"camera-based near LOD recovers without a Drone")

	# Procedural polish checks only apply to the legacy rig; authored soldiers
	# get their heel-toe/sway from the baked clips verified above.
	if not authored:
		var foot := int(rig.get("_b_foot_l"))
		_check(foot >= 0, "left foot bone available for the heel-toe check")
		if foot >= 0:
			var foot_rest: Quaternion = rig.get("_rest")[foot]
			rig.set_walk(PI, 1.0)
			rig.call("_process", 1.0 / 30.0)
			var heel_strike := rig.skeleton.get_bone_pose_rotation(foot)
			rig.set_walk(0.0, 1.0)
			rig.call("_process", 1.0 / 30.0)
			var toe_off := rig.skeleton.get_bone_pose_rotation(foot)
			_check(not heel_strike.is_equal_approx(toe_off),
					"foot pose differs between heel strike and toe-off")
			rig.set_walk(0.0, 0.0)
			rig.call("_process", 1.0 / 30.0)
			_check(rig.skeleton.get_bone_pose_rotation(foot).is_equal_approx(foot_rest),
					"foot returns to rest when standing still")
		var rifle := rig.get("rifle_pivot") as Node3D
		_check(rifle != null, "rifle pivot available for the idle sway check")
		if rifle != null:
			var parts_count := rifle.find_children("*", "MeshInstance3D", true, false).size()
			_check(parts_count >= 3,
					"procedural carbine arms the merged soldier (%d parts)" % parts_count)
			var sway_before := rifle.basis
			rig.call("_process", 1.0 / 30.0)
			var sway_after := rifle.basis
			_check(not sway_before.is_equal_approx(sway_after),
					"idle weapon sway animates the rifle while standing")

	# Mobile squad behavior: deterministic gait offset and a local alert reaction.
	var squad_mate := EnemyRifleman.new()
	squad_mate.name = "MobileSquadMate"
	add_child(squad_mate)
	await get_tree().process_frame
	squad_mate.global_position = Vector3(10.0, 0.0, 0.0)
	var phase_a := float(soldier.get("_walk_phase"))
	var phase_b := float(squad_mate.get("_walk_phase"))
	_check(not is_equal_approx(phase_a, phase_b),
			"squad gait phases differ deterministically")
	squad_mate.call("_alert_group", squad_mate.global_position)
	_check(float(soldier.get("_suppress_timer")) >= 1.9,
			"nearby infantry duck when a comrade is hit")
	var breath_before := float(rig.get("_breath_phase"))
	rig.call("_process", 1.0 / 30.0)
	_check(not is_equal_approx(float(rig.get("_breath_phase")), breath_before),
			"idle breathing procedural animation advances")
	rig.set_crouch(true)
	_check(float(rig.get("_crouch_target")) == 1.0, "crouch pose can be activated")
	rig.set_aim_pitch(0.35)
	rig.set_look_yaw(-0.2)
	_check(is_equal_approx(float(rig.get("_aim_pitch")), 0.35)
			and is_equal_approx(float(rig.get("_look_yaw")), -0.2),
			"aim and scan poses accept target angles")
	rig.kick()
	_check(float(rig.get("_kick")) == 1.0, "fire recoil animation can be triggered")
	_check(float(rig.get("_fire_anim_timer")) > 0.0, "fire clip timer can be triggered")
	rig.start_reload(1.75)
	_check(rig.is_reloading(), "reload animation can be triggered")
	rig.hit_react(true)
	_check(float(rig.get("_hit_flinch")) == 1.0, "hit reaction animation can be triggered")
	_check(float(rig.get("_hit_anim_timer")) > 0.0, "hit clip timer can be triggered")
	rig.play_death(0)
	_check((rig.get("_dead") == true), "death pose can be triggered")
	if authored:
		rig.call("_process", 1.0 / 30.0)
		_check(String(rig.call("get_active_animation")) == "Death_Collapse",
				"death plays the authored Death_Collapse clip")
	print("[", TEST_NAME, "] failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)
