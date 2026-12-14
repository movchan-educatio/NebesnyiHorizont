## Flight School & Interactive Pilot Training Course («ШКОЛА ПІЛОТА»).
##
## A direct six-gate beginner course on a dedicated 190 m training strip.  All
## six gates (wide, slalom A/B, low, high, window) are live from the first
## frame: fly through them in any order and the course completes the instant
## the sixth gate is passed.  The legacy Step enum keys are kept for the other
## scripts, but only Step.GATES and Step.COMPLETED are used.
##
## The course is built relative to the tutorial spawn on the north field of
## the village map.  Trees and props are excluded from the strip by
## frontline_terrain.gd, so the runway is always readable.
class_name FlightSchool
extends Node

const MenuUI := preload("res://GUI/ui/MenuUI.gd")
const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const FreestyleCourseScript := preload("res://scripts/util/freestyle_course.gd")
const CombatSfxScript := preload("res://combat/sfx.gd")

signal lesson_advanced(step: int, title: String)
signal course_completed

enum Step {
	START = 0,
	CONTROL = 1,
	GATES = 2,
	ACCURACY = 3,
	BRAKE = 4,
	LANDING = 5,
	COMPLETED = 6
}

const TOTAL_MODULES := 6
const GATE_COUNT := 6
const GATE_DONE_COLOR := Color(0.25, 1.0, 0.45)
## Beginner-friendly tolerances.  The course must be finishable on a phone
## with touch sticks; the old 3 s hover in a narrow 2–4.2 m band and the 70°
## yaw return made most players abandon it.
const HOVER_HOLD := 1.2
const HOVER_MIN := 1.0
const HOVER_MAX := 6.0
const HOVER_RADIUS := 14.0

const STEP_DATA := {
	Step.START: {
		"title": "СТАРТ · АРМІНГ І ЗЛІТ",
		"inst": "Натисніть ARM (ПРОБІЛ) — двигуни увімкнуться. Плавно додайте газ (лівий стік ↑) і підніміться на 1–6 м. Утримайте дрон у зеленому маяку 1.2 секунди.",
		"tip": "Спочатку ARM, потім газ. На землі газ має бути в нулі.",
		"focus": "left"
	},
	Step.CONTROL: {
		"title": "КЕРУВАННЯ · ОБИДВА СТІКИ",
		"inst": "Правий стік: нахил носа ↑/↓, поверніть у центр. Потім крен ←/→ і знову в центр. Лівим стіком ←/→ поверніть на 35° і поверніться на початковий курс.",
		"tip": "Після кожного руху повертайте стік у центр — дрон сам вирівняється. Висоту тримайте газом.",
		"focus": "both"
	},
	Step.GATES: {
		"title": "ШКОЛА ПІЛОТА · 6 ВОРІТ",
		"inst": "ВОРОТА 0/6 — ПРОЛЕТІТЬ ЧЕРЕЗ УСІ 6 ВОРІТ У ДОВІЛЬНОМУ ПОРЯДКУ",
		"tip": "Дивіться на просвіт, а не на стійки. Висота — це газ, а не нахил.",
		"focus": "both"
	},
	Step.ACCURACY: {
		"title": "ТОЧНІСТЬ · ВИСОТА І ВІКНО",
		"inst": "Пролетіть низько крізь перші ворота, підніміться до високих, а потім точно в центр вікна 3.6 × 3.2 м. Обліт стіни не зараховується.",
		"tip": "Висота — це газ, а не нахил. Вирівняйте крен перед вікном.",
		"focus": "both"
	},
	Step.BRAKE: {
		"title": "ГАЛЬМУВАННЯ У ЗОНІ",
		"inst": "Загальмуйте в жовтій зоні: відхиліть ніс назад (правий стік ↓) і додайте газу. Утримайте швидкість нижче 3.5 м/с 0.7 секунди.",
		"tip": "Дрон не має гальм: щоб зупинитись, нахиліть його назад і компенсуйте втрату висоти газом.",
		"focus": "both"
	},
	Step.LANDING: {
		"title": "М'ЯКА ПОСАДКА · ВИМКНЕННЯ ДВИГУНІВ",
		"inst": "Сядьте на майданчик [H] зі швидкістю < 3 м/с, торкніться землі та натисніть ARM (ПРОБІЛ), щоб вимкнути двигуни на висоті < 1.2 м.",
		"tip": "Переконайтеся, що дрон стоїть, перш ніж вимикати двигуни. Це фінальний модуль.",
		"focus": "left"
	},
	Step.COMPLETED: {
		"title": "КУРС ЗАВЕРШЕНО",
		"inst": "Ви пролетіли всі 6 воріт.",
		"tip": "Сертифікат оператора FPV здобуто. Далі — бойова підготовка: 3 кроки до першого ураження цілі.",
		"focus": "none"
	}
}

const STEP_DATA_EN := {
	Step.START: {
		"title": "START · ARM & LIFT-OFF",
		"inst": "Press ARM (SPACE) to start the motors. Raise the throttle gently (left stick ↑) and climb to 1–6 m. Hold inside the green beacon for 1.2 seconds.",
		"tip": "ARM first, throttle second. Keep the throttle at zero while on the ground.",
		"focus": "left"
	},
	Step.CONTROL: {
		"title": "CONTROL · BOTH STICKS",
		"inst": "Right stick: pitch the nose ↑/↓, then centre it. Next roll ←/→ and centre again. Use the left stick ←/→ to turn 35°, then return to the original heading.",
		"tip": "Centre the stick after every input and the drone levels itself. Hold altitude with throttle.",
		"focus": "both"
	},
	Step.GATES: {
		"title": "PILOT SCHOOL · 6 GATES",
		"inst": "GATES 0/6 — FLY THROUGH ALL 6 GATES IN ANY ORDER",
		"tip": "Aim through the opening, not at the posts. Altitude is throttle, not tilt.",
		"focus": "both"
	},
	Step.ACCURACY: {
		"title": "ACCURACY · ALTITUDE & WINDOW",
		"inst": "Fly through the low gate, climb to the high gate, then pass precisely through the centre of the 3.6 × 3.2 m window. Going around the wall does not count.",
		"tip": "Altitude is throttle, not tilt. Level the roll before the window.",
		"focus": "both"
	},
	Step.BRAKE: {
		"title": "BRAKE INSIDE THE ZONE",
		"inst": "Brake in the yellow zone: pitch back (right stick ↓) and add throttle. Hold speed below 3.5 m/s for 0.7 seconds.",
		"tip": "There are no brakes. Pitch back to slow down and add throttle to offset the altitude loss.",
		"focus": "both"
	},
	Step.LANDING: {
		"title": "SOFT LANDING · DISARM",
		"inst": "Touch down on the [H] pad below 3 m/s, then press ARM (SPACE) to disarm below 1.2 m altitude.",
		"tip": "Make sure the drone has settled before disarming. This is the final module.",
		"focus": "left"
	},
	Step.COMPLETED: {
		"title": "COURSE COMPLETE",
		"inst": "You flew through all 6 gates.",
		"tip": "FPV pilot certificate earned. Next: combat training — three steps to your first target.",
		"focus": "none"
	}
}


func _tx(ua: String, en: String) -> String:
	return en if MenuUI.is_english() else ua


func _step_data(step: int = -1) -> Dictionary:
	var data: Dictionary = STEP_DATA_EN if MenuUI.is_english() else STEP_DATA
	var key := current_step if step < 0 else step
	return data.get(key, {})

var current_step: int = Step.GATES
var passed_count: int = 0
var _gates: Array[Dictionary] = []
var is_active: bool = false
var ground_y: float = 0.0

# Scene & drone
var level: Node3D = null
var drone: Drone = null
var school_root: Node3D = null
var start_pos := Vector3.ZERO
var _track_yaw: float = 0.0
var _track_fwd: Vector3 = Vector3(0.0, 0.0, -1.0)
var _track_right: Vector3 = Vector3(1.0, 0.0, 0.0)

# Course objects / gates
var hover_pos := Vector3.ZERO
var hover_beacon: MeshInstance3D = null
var gate_forward: Dictionary = {}
var gate_slalom_a: Dictionary = {}
var gate_slalom_b: Dictionary = {}
var gate_low: Dictionary = {}
var gate_high: Dictionary = {}
var gate_window: Dictionary = {}
var window_node: Node3D = null
var brake_pos := Vector3.ZERO
var brake_node: Node3D = null
var landing_pos := Vector3.ZERO
var landing_node: Node3D = null
var _guide_node: MultiMeshInstance3D = null
var _overview_cam: Camera3D = null
var _school_gate_mats: Array[Dictionary] = []
var _school_gate_pulse: float = 0.0

# Progress / timing
var hover_timer := 0.0
var flare_timer := 0.0
var settle_timer := 0.0
var course_time := 0.0
var retries := 0
var help_opens := 0
var gate_misses := 0

# Internal phase state
var _prev_pos := Vector3.ZERO
var _has_prev := false
var _step_alt := 0.0
var _step_speed := 0.0
var _step_heading := 0.0
var _step_yaw_start := 0.0
var _yaw_turned := false
var _yaw_dir := 0.0
var _start_phase := 0
var _was_armed := false
var _basic_phase := 0
var _basic_hold := 0.0
var _gate_stage := 0
var _accuracy_stage := 0
var _miss_cooldown := 0.0
var _toast_timer := 0.0
var _toast_panel: PanelContainer = null
var _toast_lbl: Label = null
var _error_cooldown := 0.0
var _help_open := false
var _help_cooldown := 0.0

# HUD
var hud_container: Control = null
var panel_card: PanelContainer = null
var title_lbl: Label = null
var progress_lbl: Label = null
var inst_lbl: Label = null
var metric_lbl: Label = null
var _dots_row: HBoxContainer = null
var _dots: Array[Label] = []
var _help_overlay: Control = null


func initialize(p_level: Node3D, p_drone: Drone, p_ground_y: float) -> void:
	level = p_level
	drone = p_drone
	ground_y = p_ground_y
	is_active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	current_step = Step.GATES
	passed_count = 0
	_gates.clear()
	hover_timer = 0.0
	flare_timer = 0.0
	settle_timer = 0.0
	course_time = 0.0
	retries = 0
	help_opens = 0
	gate_misses = 0
	_start_phase = 0
	_basic_phase = 0
	_basic_hold = 0.0
	_gate_stage = 0
	_accuracy_stage = 0
	_school_gate_mats.clear()
	_school_gate_pulse = 0.0
	_prev_pos = drone.global_position if drone != null else Vector3.ZERO
	_has_prev = true
	_build_world_track()
	if OS.has_environment("DRONE_TUTORIAL_STEP"):
		_qa_jump_to_step(int(OS.get_environment("DRONE_TUTORIAL_STEP")))


# ---------------------------------------------------------------------------
#  World: a readable 190 m strip with rectangular arches, a window wall,
#  a brake circle and a landing pad.
# ---------------------------------------------------------------------------
func _build_world_track() -> void:
	if level == null:
		return
	school_root = Node3D.new()
	school_root.name = "FlightSchoolTrack"
	level.add_child(school_root)

	var source := drone.global_position if drone != null else Vector3.ZERO
	start_pos = Vector3(source.x, ground_y, source.z)
	_init_track_frame(drone.global_rotation.y if drone != null else 0.0)

	# Gate sequence placed strictly along the drone's initial launch heading.
	gate_forward = _create_arch(_track_xz(35.0, 0.0),
			7.0, 4.2, 2.6, _tx("ВОРОТА 1 · ШИРОКІ", "GATE 1 · WIDE"), Color(0.20, 0.85, 0.95))
	gate_slalom_a = _create_arch(_track_xz(60.0, -9.0),
			4.2, 3.6, 2.4, _tx("СЛАЛОМ A · ЛІВО", "SLALOM A · LEFT"), Color(0.95, 0.70, 0.20))
	gate_slalom_b = _create_arch(_track_xz(80.0, 9.0),
			4.2, 3.6, 2.4, _tx("СЛАЛОМ B · ПРАВО", "SLALOM B · RIGHT"), Color(0.95, 0.70, 0.20))
	gate_low = _create_arch(_track_xz(105.0, 0.0),
			6.0, 2.8, 2.0, _tx("НИЗЬКО · 2 м", "LOW · 2 m"), Color(0.75, 0.55, 0.95))
	gate_high = _create_arch(_track_xz(123.0, 0.0),
			6.0, 3.2, 5.0, _tx("ВИСОКО · 5 м", "HIGH · 5 m"), Color(0.75, 0.55, 0.95))
	gate_window = _create_window_wall(_track_xz(150.0, 0.0))
	_gates.assign([gate_forward, gate_slalom_a, gate_slalom_b, gate_low, gate_high, gate_window])
	for gate in _gates:
		gate["passed"] = false
		var gate_node: Variant = gate.get("node", null)
		if gate_node is Node:
			school_root.add_child(gate_node as Node)
	_build_guide_path()
	_update_progress_dots()

	if OS.has_environment("DRONE_TUTORIAL_OVERVIEW"):
		_spawn_overview_camera()


func _init_track_frame(yaw: float) -> void:
	_track_yaw = yaw
	var rot := Basis(Vector3.UP, yaw)
	_track_fwd = (rot * Vector3(0.0, 0.0, -1.0))
	_track_fwd.y = 0.0
	_track_fwd = _track_fwd.normalized() if _track_fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, -1.0)
	_track_right = (rot * Vector3(1.0, 0.0, 0.0))
	_track_right.y = 0.0
	_track_right = _track_right.normalized() if _track_right.length_squared() > 0.0001 else Vector3(1.0, 0.0, 0.0)


func _track_xz(fwd_dist: float, right_offset: float) -> Vector2:
	var wp := start_pos + _track_fwd * fwd_dist + _track_right * right_offset
	var safe_bound := 268.0
	if level != null:
		var raw_b: Variant = level.get("MAP_FLIGHT_BOUND")
		if raw_b is float or raw_b is int:
			safe_bound = maxf(float(raw_b) - 10.0, 120.0)
	return Vector2(clampf(wp.x, -safe_bound, safe_bound), clampf(wp.z, -safe_bound, safe_bound))


func _ground_at(x: float, z: float) -> float:
	if level != null and level.has_method("_find_ground_y"):
		return float(level.call("_find_ground_y", x, z))
	return ground_y


## Samples both analytic/mesh terrain height and local physics colliders across
## `half_extent` so landing/brake markers sit cleanly above the visible surface.
func _surface_ground_at(x: float, z: float, half_extent: float = 0.0) -> float:
	var best := _ground_at(x, z)
	var fmap := ""
	if level != null and level.get("frontline_map") != null:
		fmap = String(level.get("frontline_map"))
	var ft = load("res://scripts/util/frontline_terrain.gd") if not fmap.is_empty() else null
	var wl := -999.0
	if ft != null:
		wl = float(ft.water_level(fmap))
	var offsets := [0.0] if half_extent <= 0.01 else [-half_extent, 0.0, half_extent]
	var excl: Array[RID] = []
	if drone is CollisionObject3D:
		excl.append((drone as CollisionObject3D).get_rid())
	var space: PhysicsDirectSpaceState3D = null
	if level != null and level.is_inside_tree():
		space = level.get_world_3d().direct_space_state
	for ox in offsets:
		for oz in offsets:
			var px: float = x + float(ox)
			var pz: float = z + float(oz)
			var h := _ground_at(px, pz)
			best = maxf(best, h)
			if ft != null:
				best = maxf(best, float(ft.mesh_surface_height(fmap, px, pz)))
			if space != null:
				var q := PhysicsRayQueryParameters3D.create(
						Vector3(px, h + 2.8, pz), Vector3(px, h - 3.0, pz))
				q.collision_mask = 1
				q.exclude = excl
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					var hy := (hit["position"] as Vector3).y
					if hy <= h + 2.5 and hy >= h - 2.0:
						best = maxf(best, hy)
	if wl > -100.0:
		best = maxf(best, wl + 0.35)
	return best


func _emissive(color: Color, alpha: float = 1.0, energy: float = 3.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _create_hover_beacon(pos: Vector3) -> MeshInstance3D:
	var root := MeshInstance3D.new()
	root.name = "HoverBeacon"
	root.position = pos
	var torus := TorusMesh.new()
	torus.inner_radius = 2.2
	torus.outer_radius = 2.55
	root.mesh = torus
	root.rotation_degrees.x = 90.0
	root.material_override = _emissive(Color(0.25, 1.0, 0.45), 0.85, 3.5)

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.1
	cyl.bottom_radius = 2.1
	cyl.height = 5.6
	beam.mesh = cyl
	beam.position = Vector3(0.0, -2.8, 0.0)
	var beam_mat := _emissive(Color(0.18, 0.95, 0.40), 0.10, 1.2)
	beam.material_override = beam_mat
	root.add_child(beam)

	var lbl := Label3D.new()
	lbl.text = _tx("ВИСІННЯ 2–4 м", "HOVER 2–4 m")
	lbl.font_size = 30
	lbl.pixel_size = 0.010
	lbl.outline_size = 7
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.55, 1.0, 0.65)
	lbl.position = Vector3(0.0, 3.6, 0.0)
	root.add_child(lbl)
	return root


func _create_arch(at: Vector2, width: float, height: float, center_h: float,
		label_text: String, _color: Color) -> Dictionary:
	var gy := _ground_at(at.x, at.y)
	var root := Node3D.new()
	root.name = "TrainingGate"
	root.position = Vector3(at.x, gy, at.y)
	root.rotation.y = _track_yaw

	var top := center_h + height * 0.5
	var sx := width / 1.94
	var sy := height / 1.68
	var sz := clampf(minf(sx, sy), 1.4, 3.0)
	var face_mat := FreestyleCourseScript.create_horizon_face_material(FreestyleCourseScript.GATE_PINK)
	var glow_mat := FreestyleCourseScript._glow_material(FreestyleCourseScript.GATE_PINK_HOT)
	_school_gate_mats.append({"frame": face_mat, "glow": glow_mat, "node": root})

	var panel := MeshInstance3D.new()
	panel.name = "GatePanel"
	panel.mesh = FreestyleCourseScript.build_horizon_gate_mesh(1.0, false)
	panel.position = Vector3(0.0, center_h, 0.0)
	panel.scale = Vector3(sx, sy, sz)
	panel.set_surface_override_material(0, FreestyleCourseScript.create_horizon_bezel_material())
	panel.set_surface_override_material(1, face_mat)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(panel)

	var glow := MeshInstance3D.new()
	glow.name = "InnerGlow"
	glow.mesh = FreestyleCourseScript.build_horizon_halo_mesh(1.0, false)
	glow.position = Vector3(0.0, center_h, 0.0)
	glow.scale = Vector3(sx, sy, sz)
	glow.material_override = glow_mat
	glow.visible = false
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)

	var bot_y := center_h - 1.12 * sy
	if bot_y > 0.08:
		var dark_mat := FreestyleCourseScript.create_horizon_bezel_material()
		var leg_mesh := BoxMesh.new()
		leg_mesh.size = Vector3(0.18, bot_y + 0.4, 0.18)
		for side_x in [-1.0, 1.0]:
			var lm := MeshInstance3D.new()
			lm.mesh = leg_mesh
			lm.position = Vector3(side_x * (0.96 * sx), bot_y * 0.5, 0.0)
			lm.material_override = dark_mat
			root.add_child(lm)

	# Soft vertical light column so the next gate is visible over the field.
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 24.0
	beam.mesh = cyl
	beam.position = Vector3(width * 0.5 + 1.4, top + 12.0, 0.0)
	beam.material_override = _emissive(FreestyleCourseScript.GATE_PINK, 0.09, 1.0)
	root.add_child(beam)

	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.font_size = 56
	lbl.pixel_size = 0.022
	lbl.outline_size = 12
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = FreestyleCourseScript.GATE_PINK_HOT
	lbl.position = Vector3(0.0, center_h + 1.48 * sy + 0.6, 0.0)
	root.add_child(lbl)

	return {
		"node": root,
		"pos": Vector3(at.x, gy + center_h, at.y),
		"z": at.y,
		"half_w": width * 0.5 - 0.25,
		"half_h": height * 0.5 - 0.2,
		"name": label_text
	}


func _create_window_wall(at: Vector2) -> Dictionary:
	var gy := _ground_at(at.x, at.y)
	var root := Node3D.new()
	root.name = "TrainingWindowWall"
	root.position = Vector3(at.x, gy, at.y)
	root.rotation.y = _track_yaw

	var wall_w := 12.6
	var wall_h := 7.2
	var hole_w := 4.2
	var hole_h := 3.6
	var hole_cy := 2.8
	var hole_bottom := hole_cy - hole_h * 0.5
	var hole_top := hole_cy + hole_h * 0.5
	var side_w := (wall_w - hole_w) * 0.5
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.32, 0.33, 0.31)
	wall_mat.roughness = 0.94
	wall_mat.metallic = 0.05
	var body := StaticBody3D.new()
	body.name = "WindowWallBody"
	root.add_child(body)

	_add_wall_box(root, body, Vector3(-(hole_w * 0.5 + side_w * 0.5), wall_h * 0.5, 0.0),
			Vector3(side_w, wall_h, 0.35), wall_mat)
	_add_wall_box(root, body, Vector3(hole_w * 0.5 + side_w * 0.5, wall_h * 0.5, 0.0),
			Vector3(side_w, wall_h, 0.35), wall_mat)
	_add_wall_box(root, body, Vector3(0.0, hole_bottom * 0.5, 0.0),
			Vector3(hole_w, hole_bottom, 0.35), wall_mat)
	_add_wall_box(root, body, Vector3(0.0, (hole_top + wall_h) * 0.5, 0.0),
			Vector3(hole_w, wall_h - hole_top, 0.35), wall_mat)

	var frame_mat := _emissive(Color(1.0, 0.92, 0.45), 1.0, 3.0)
	var hw := hole_w * 0.5
	for spec in [
		[Vector3(-hw - 0.07, hole_cy, 0.19), Vector3(0.14, hole_h + 0.3, 0.14)],
		[Vector3(hw + 0.07, hole_cy, 0.19), Vector3(0.14, hole_h + 0.3, 0.14)],
		[Vector3(0.0, hole_top + 0.07, 0.19), Vector3(hole_w + 0.3, 0.14, 0.14)],
		[Vector3(0.0, hole_bottom - 0.07, 0.19), Vector3(hole_w + 0.3, 0.14, 0.14)],
	]:
		var fm := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = spec[1]
		fm.mesh = fb
		fm.position = spec[0]
		fm.material_override = frame_mat
		root.add_child(fm)

	var lbl := Label3D.new()
	lbl.text = _tx("ВІКНО 3.6 x 3.2 м", "WINDOW 3.6 × 3.2 m")
	lbl.font_size = 58
	lbl.pixel_size = 0.022
	lbl.outline_size = 12
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.95, 0.60)
	lbl.position = Vector3(0.0, wall_h + 1.2, 0.0)
	root.add_child(lbl)

	# 3D holographic approach glide-path frames leading into the window opening
	var glide_mat := _emissive(Color(0.28, 0.96, 0.68), 0.55, 2.2)
	for gi in range(1, 5):
		var gz := float(gi) * 4.2
		var scale_f := 1.0 + float(gi) * 0.08
		var gw := hole_w * scale_f
		var gh := hole_h * scale_f
		var g_frame := Node3D.new()
		g_frame.name = "WindowGlideFrame_%d" % gi
		g_frame.position = Vector3(0.0, hole_cy, gz)
		for bar_spec in [
			[Vector3(-gw * 0.5, 0.0, 0.0), Vector3(0.08, gh, 0.08)],
			[Vector3(gw * 0.5, 0.0, 0.0), Vector3(0.08, gh, 0.08)],
			[Vector3(0.0, gh * 0.5, 0.0), Vector3(gw, 0.08, 0.08)],
			[Vector3(0.0, -gh * 0.5, 0.0), Vector3(gw, 0.08, 0.08)],
		]:
			var bm := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = bar_spec[1]
			bm.mesh = bb
			bm.position = bar_spec[0]
			bm.material_override = glide_mat
			bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_frame.add_child(bm)
		root.add_child(g_frame)

	return {
		"node": root,
		"frame_mat": frame_mat,
		"pos": Vector3(at.x, gy + hole_cy, at.y),
		"z": at.y,
		"half_w": hw - 0.15,
		"half_h": hole_h * 0.5 - 0.15,
		"name": _tx("ВІКНО", "WINDOW")
	}


func _add_wall_box(root: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3,
		mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.material_override = mat
	root.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


func _create_brake_zone(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "BrakeZone"
	root.position = pos + Vector3.UP * 0.04
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 7.0
	cyl.bottom_radius = 7.0
	cyl.height = 0.06
	disc.mesh = cyl
	disc.material_override = _emissive(Color(1.0, 0.72, 0.15), 0.28, 1.4)
	root.add_child(disc)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 6.7
	torus.outer_radius = 7.2
	ring.mesh = torus
	ring.rotation_degrees.x = 90.0
	ring.position = Vector3(0.0, 0.05, 0.0)
	ring.material_override = _emissive(Color(1.0, 0.75, 0.2), 0.9, 2.4)
	root.add_child(ring)
	var lbl := Label3D.new()
	lbl.text = _tx("ЗОНА ГАЛЬМУВАННЯ", "BRAKING ZONE")
	lbl.font_size = 52
	lbl.pixel_size = 0.020
	lbl.outline_size = 11
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.82, 0.35)
	lbl.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(lbl)
	return root


func _create_landing_pad(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "LandingPad"
	root.position = pos

	# Solid deck collider whose top face sits exactly at local y = 0.0 (= landing_pos.y)
	var body := StaticBody3D.new()
	body.name = "LandingPadCollider"
	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(7.0, 0.30, 7.0)
	col.shape = col_shape
	col.position = Vector3(0.0, -0.15, 0.0)
	body.add_child(col)
	root.add_child(body)

	# Concrete top deck flush at local y = 0.0
	var pad := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(6.8, 0.16, 6.8)
	pad.mesh = box
	pad.position = Vector3(0.0, -0.08, 0.0)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.16, 0.19, 0.16)
	pad_mat.roughness = 0.85
	pad.material_override = pad_mat
	root.add_child(pad)

	# Visual foundation plinth reaching into uneven perimeter terrain (no extra collision)
	var plinth := MeshInstance3D.new()
	var plinth_box := BoxMesh.new()
	plinth_box.size = Vector3(7.4, 2.2, 7.4)
	plinth.mesh = plinth_box
	plinth.position = Vector3(0.0, -1.25, 0.0)
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.11, 0.13, 0.11)
	plinth_mat.roughness = 0.92
	plinth.material_override = plinth_mat
	root.add_child(plinth)

	# Painted "H" helipad markings flush above top deck
	var h_mat := _emissive(Color(0.85, 1.0, 0.72), 0.95, 1.8)
	for x_off in [-0.75, 0.75]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.24, 0.02, 2.2)
		bar.mesh = bm
		bar.position = Vector3(x_off, 0.02, 0.0)
		bar.material_override = h_mat
		root.add_child(bar)
	var cross := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.74, 0.02, 0.24)
	cross.mesh = cm
	cross.position = Vector3(0.0, 0.02, 0.0)
	cross.material_override = h_mat
	root.add_child(cross)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.8
	torus.outer_radius = 3.05
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.04, 0.0)
	ring.material_override = _emissive(Color(0.35, 1.0, 0.45), 1.0, 3.0)
	root.add_child(ring)
	var lbl := Label3D.new()
	lbl.text = _tx("МАЙДАНЧИК [H] · ВИМКНЕННЯ ДВИГУНІВ",
			"LANDING PAD [H] · DISARM MOTORS")
	lbl.font_size = 52
	lbl.pixel_size = 0.020
	lbl.outline_size = 11
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.55, 1.0, 0.60)
	lbl.position = Vector3(0.0, 2.2, 0.0)
	root.add_child(lbl)

	# 3D descending glide-slope rings guiding the pilot smoothly onto the [H] deck
	var slope_mat := _emissive(Color(0.35, 1.0, 0.55), 0.50, 2.0)
	for li in range(1, 4):
		var lz := float(li) * 4.5
		var ly := 0.55 * float(li)
		var g_ring := MeshInstance3D.new()
		var g_torus := TorusMesh.new()
		g_torus.inner_radius = 1.4 + float(li) * 0.25
		g_torus.outer_radius = g_torus.inner_radius + 0.12
		g_ring.mesh = g_torus
		g_ring.rotation_degrees.x = 72.0
		g_ring.position = Vector3(0.0, ly, lz)
		g_ring.material_override = slope_mat
		g_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(g_ring)
	return root


func _build_guide_path() -> void:
	var first_dash := _track_xz(8.0, 0.0)
	var points: Array[Vector3] = [start_pos,
			Vector3(first_dash.x, 0.0, first_dash.y)]
	for gate in [gate_forward, gate_slalom_a, gate_slalom_b, gate_low, gate_high,
			gate_window]:
		var gp: Vector3 = gate.get("pos", start_pos)
		points.append(Vector3(gp.x, 0.0, gp.z))

	var transforms: Array = []
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var dir := (b - a) / maxf(length, 0.001)
		var count := int(length / 5.0)
		for k in range(1, count):
			var p := a + dir * (float(k) * 5.0)
			var gy := _ground_at(p.x, p.z)
			var yaw := atan2(-dir.z, dir.x)
			transforms.append(Transform3D(Basis(Vector3.UP, yaw),
					Vector3(p.x, gy + 0.07, p.z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(2.2, 0.035, 0.42)
	mm.mesh = box
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	_guide_node = MultiMeshInstance3D.new()
	_guide_node.name = "GuideDashes"
	_guide_node.multimesh = mm
	_guide_node.material_override = _emissive(Color(0.25, 0.85, 0.95), 0.42, 1.0)
	_guide_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	school_root.add_child(_guide_node)


func _spawn_overview_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "TutorialOverviewCamera"
	cam.fov = 70.0
	cam.far = 3000.0
	cam.position = Vector3(start_pos.x, ground_y + 42.0, start_pos.z) - _track_fwd * 45.0 + _track_right * 20.0
	add_child(cam)
	var aim_xz := _track_xz(95.0, 0.0)
	cam.look_at(Vector3(aim_xz.x, ground_y + 2.0, aim_xz.y), Vector3.UP)
	_overview_cam = cam
	cam.current = true


## Re-assert the QA overview camera after the level has finished its own camera
## setup.  Without this the drone FPV camera wins the last `current` race.
func show_overview_camera() -> void:
	if _overview_cam != null and is_instance_valid(_overview_cam):
		_overview_cam.current = true


# ---------------------------------------------------------------------------
#  HUD: compact bottom card + progress dots + first-flight help overlay.
# ---------------------------------------------------------------------------
func setup_hud(hud_root: Node) -> void:
	if hud_root == null:
		return
	hud_container = Control.new()
	hud_container.name = "FlightSchoolHUD"
	hud_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(hud_container)

	var vp_size := Vector2(1280, 720)
	if hud_root is Control:
		var r := (hud_root as Control).get_viewport_rect().size
		if r.x > 0.0 and r.y > 0.0:
			vp_size = r
	var safe := MenuUI.get_safe_margins(vp_size)
	var safe_top := float(safe.get("top", 0.0))
	var safe_left := float(safe.get("left", 0.0))
	var safe_right := float(safe.get("right", 0.0))
	var card_width := minf(640.0, vp_size.x - safe_left - safe_right - 28.0)
	card_width = maxf(280.0, card_width)

	var card_anchor := PanelContainer.new()
	card_anchor.name = "InstructorCard"
	card_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_anchor.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card_anchor.offset_left = -card_width * 0.5
	card_anchor.offset_right = card_width * 0.5
	card_anchor.offset_top = safe_top + maxf(64.0, vp_size.y * 0.085)
	card_anchor.offset_bottom = card_anchor.offset_top + 98.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.045, 0.034, 0.91)
	sb.border_color = Color(0.38, 0.55, 0.43, 0.90)
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	card_anchor.add_theme_stylebox_override("panel", sb)
	hud_container.add_child(card_anchor)
	panel_card = card_anchor

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 3)
	card_anchor.add_child(vb)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	title_lbl = Label.new()
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", MenuUI.WARN_AMBER)
	top.add_child(title_lbl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_dots_row = HBoxContainer.new()
	_dots_row.add_theme_constant_override("separation", 3)
	top.add_child(_dots_row)
	for i in range(TOTAL_MODULES):
		var d := Label.new()
		d.text = "●"
		d.add_theme_font_size_override("font_size", 10)
		d.add_theme_color_override("font_color", Color(0.35, 0.40, 0.36))
		_dots_row.add_child(d)
		_dots.append(d)
	progress_lbl = Label.new()
	progress_lbl.add_theme_font_size_override("font_size", 12)
	progress_lbl.add_theme_color_override("font_color", MenuUI.ACCENT)
	top.add_child(progress_lbl)

	var help_btn := Button.new()
	help_btn.name = "TutorialHelpBtn"
	help_btn.text = "?"
	help_btn.tooltip_text = "ДОВІДКА"
	help_btn.custom_minimum_size = Vector2(36, 28)
	help_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	help_btn.focus_mode = Control.FOCUS_NONE
	help_btn.add_theme_font_size_override("font_size", 14)
	help_btn.add_theme_color_override("font_color", MenuUI.WARN_AMBER)
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.08, 0.14, 0.10, 0.92)
	hsb.border_color = MenuUI.WARN_AMBER
	hsb.set_border_width_all(1)
	hsb.set_corner_radius_all(4)
	help_btn.add_theme_stylebox_override("normal", hsb)
	help_btn.add_theme_stylebox_override("hover", hsb)
	help_btn.add_theme_stylebox_override("pressed", hsb)
	help_btn.pressed.connect(open_help)
	top.add_child(help_btn)

	inst_lbl = Label.new()
	inst_lbl.add_theme_font_size_override("font_size", 13)
	inst_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 0.95))
	inst_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(inst_lbl)

	metric_lbl = Label.new()
	metric_lbl.add_theme_font_size_override("font_size", 12)
	metric_lbl.add_theme_color_override("font_color", Color(0.70, 0.95, 0.72))
	vb.add_child(metric_lbl)

	# Feedback toast sits cleanly below the top instructor card, clear of touch sticks.
	var toast_center := CenterContainer.new()
	toast_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var toast_width := minf(620.0, vp_size.x - safe_left - safe_right - 36.0)
	toast_center.offset_left = -toast_width * 0.5
	toast_center.offset_right = toast_width * 0.5
	toast_center.offset_top = card_anchor.offset_bottom + 6.0
	toast_center.offset_bottom = toast_center.offset_top + 32.0
	hud_container.add_child(toast_center)
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.035, 0.095, 0.060, 0.96)
	tsb.border_color = MenuUI.ACCENT
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(8)
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 3
	tsb.content_margin_bottom = 3
	_toast_panel.add_theme_stylebox_override("panel", tsb)
	toast_center.add_child(_toast_panel)
	_toast_lbl = Label.new()
	_toast_lbl.add_theme_font_size_override("font_size", 12)
	_toast_lbl.add_theme_color_override("font_color", MenuUI.ACCENT)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_panel.add_child(_toast_lbl)

	_build_help_overlay(hud_root)
	_update_hud_content()
	_update_progress_dots()
	_apply_stick_focus()
	var tc_node := get_node_or_null("/root/TouchControls")
	var is_mobile_hud: bool = MenuUI.is_mobile_ui() \
			or (tc_node != null and (tc_node.get("touch_mode") == true))
	if OS.has_environment("DRONE_TUTORIAL_SHOW_HELP"):
		open_help()
	elif not is_mobile_hud and not OS.has_environment("DRONE_TUTORIAL_SKIP_BRIEF"):
		open_help()
	if OS.has_environment("DRONE_TUTORIAL_OVERVIEW"):
		get_tree().create_timer(0.7).timeout.connect(show_overview_camera)


func _build_help_overlay(hud_root: Node) -> void:
	_help_overlay = Control.new()
	_help_overlay.name = "FlightSchoolHelp"
	_help_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_help_overlay.visible = false
	hud_root.add_child(_help_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.015, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_help()
		elif ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_help()
	)
	_help_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help_overlay.add_child(center)

	var vp_sz := Vector2(1280, 720)
	if hud_root is Control:
		var r := (hud_root as Control).get_viewport_rect().size
		if r.x > 0.0 and r.y > 0.0:
			vp_sz = r
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(minf(860.0, vp_sz.x * 0.88), minf(520.0, vp_sz.y * 0.86))
	panel.add_theme_stylebox_override("panel",
			VoltThemeScript.panel_box(Color(0.055, 0.056, 0.064, 0.96),
			VoltThemeScript.YELLOW_BORDER, 2, 18, 28, 20, 18))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := Label.new()
	title.text = _tx("ШКОЛА ПІЛОТА · ПЕРШИЙ ПОЛІТ",
			"FPV FLIGHT SCHOOL · FIRST FLIGHT")
	title.add_theme_font_override("font", VoltThemeScript.font_display())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	vb.add_child(title)
	var sub := Label.new()
	sub.text = _tx("6 коротких модулів · орієнтовно 15–25 хвилин · помилки не караються",
			"6 short modules · about 15–25 minutes · mistakes are part of learning")
	sub.add_theme_font_override("font", VoltThemeScript.font_mono())
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", VoltThemeScript.STONE_DIM)
	vb.add_child(sub)

	var diagrams := HBoxContainer.new()
	diagrams.alignment = BoxContainer.ALIGNMENT_CENTER
	diagrams.add_theme_constant_override("separation", 44)
	vb.add_child(diagrams)
	diagrams.add_child(_make_stick_diagram(_tx("ЛІВИЙ СТІК", "LEFT STICK"),
			_tx("ГАЗ", "THROTTLE"), _tx("РИСКАННЯ", "YAW"),
			Color(0.45, 0.90, 0.55)))
	diagrams.add_child(_make_stick_diagram(_tx("ПРАВИЙ СТІК", "RIGHT STICK"),
			_tx("ТАНГАЖ", "PITCH"), _tx("КРЕН", "ROLL"),
			Color(0.95, 0.72, 0.25)))

	var tc_node := get_node_or_null("/root/TouchControls")
	var is_mobile: bool = MenuUI.is_mobile_ui() \
			or (tc_node != null and (tc_node.get("touch_mode") == true))
	var controls := Label.new()
	if is_mobile:
		controls.text = _tx("СЕНСОР:  лівий стік — газ/рискання   ·   правий стік — тангаж/крен\n" \
				+ "АРМ — двигуни   ·   РЕСЕТ — респавн   ·   ВІДЕО — режим зображення\n" \
				+ "ПУЛЬТ ELRS:  лівий стік — газ/рискання   ·   правий стік — тангаж/крен\n" \
				+ "START — довідка   ·   B / T — повторити модуль   ·   CH5/ARM — двигуни\n" \
				+ "ГОЛОВНЕ: рухи плавні, після кожного руху повертайте стік у центр. Висоту тримайте газом, а не нахилом.",
				"TOUCH: left stick — throttle/yaw · right stick — pitch/roll\n" \
				+ "ARM — motors · RESET — respawn · VIDEO — display mode\n" \
				+ "ELRS RADIO: left stick — throttle/yaw · right stick — pitch/roll\n" \
				+ "START — help · B / T — repeat module · CH5/ARM — motors\n" \
				+ "KEY TIP: Use smooth inputs and centre the sticks after each move. Control altitude with throttle, not tilt.")
	else:
		controls.text = _tx("КЛАВІАТУРА:  W / S — газ   ·   A / D — рискання   ·   ↑ / ↓ — тангаж   ·   ← / → — крен\n" \
				+ "ARM (ПРОБІЛ) — увімкнути / вимкнути двигуни   ·   C/V — нахил FPV-камери   ·   T — повторити модуль   ·   F2 — ця довідка   ·   ESC — пауза\n" \
				+ "G — скид   ·   F — активація БЧ   ·   Backspace — респавн\n" \
				+ "ПУЛЬТ:  лівий стік — газ/рискання   ·   правий стік — тангаж/крен   ·   RS — двигуни\n" \
				+ "LB — респавн   ·   X — скид   ·   Y — активація БЧ   ·   B — повторити модуль   ·   Start — довідка\n" \
				+ "ГОЛОВНЕ: рухи плавні, після кожного руху повертайте стік у центр. Висоту тримайте газом, а не нахилом.",
				"KEYBOARD: W / S — throttle · A / D — yaw · ↑ / ↓ — pitch · ← / → — roll\n" \
				+ "ARM (SPACE) — arm/disarm · C/V — FPV camera tilt · T — repeat module · F2 — help · ESC — pause\n" \
				+ "G — payload drop · F — activate warhead · Backspace — respawn\n" \
				+ "RADIO: left stick — throttle/yaw · right stick — pitch/roll · RS — motors\n" \
				+ "LB — respawn · X — payload drop · Y — activate warhead · B — repeat module · Start — help\n" \
				+ "KEY TIP: Use smooth inputs and centre the sticks after each move. Control altitude with throttle, not tilt.")
	controls.add_theme_font_size_override("font_size", 13)
	controls.add_theme_color_override("font_color", Color(0.88, 0.93, 0.88))
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(controls)

	var hint := Label.new()
	hint.text = _tx("ПЕРШИЙ МОДУЛЬ: ARM → плавно газ → утримати 2–4 м 3 секунди. Дрон стоїть на стартовому майданчику.",
			"FIRST MODULE: ARM → throttle up gently → hold 2–4 m for 3 seconds. The drone is on the launch pad.")
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.55, 0.95, 0.60))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)

	var close_btn_row := CenterContainer.new()
	vb.add_child(close_btn_row)
	var close_btn := Button.new()
	close_btn.name = "StartFlightCloseBtn"
	close_btn.text = _tx("ПОЧАТИ ПОЛІТ / ЗАКРИТИ", "START FLIGHT / CLOSE")
	close_btn.custom_minimum_size = Vector2(280, 56)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 17)
	VoltThemeScript.apply_button_variant(close_btn, "primary", 12, 20, 8)
	close_btn.pressed.connect(close_help)
	close_btn_row.add_child(close_btn)

	var footer := Label.new()
	footer.text = _tx("НАТИСНІТЬ КНОПКУ АБО ЕКРАН, ЩОБ ПОЧАТИ",
			"TAP A BUTTON OR THE SCREEN TO BEGIN") if is_mobile \
			else _tx("ENTER — ПОЧАТИ / ПРОДОВЖИТИ", "ENTER — START / RESUME")
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 14)
	footer.add_theme_color_override("font_color", VoltThemeScript.YELLOW)
	vb.add_child(footer)


func _make_stick_diagram(title: String, axis_y: String, axis_x: String,
		color: Color) -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	var cap := Label.new()
	cap.text = title
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", color)
	root.add_child(cap)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(108, 108)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.06, 0.09, 0.07, 1.0)
	bsb.border_color = color
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(4)
	box.add_theme_stylebox_override("panel", bsb)
	root.add_child(box)
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	for i in range(3):
		for j in range(3):
			var l := Label.new()
			l.custom_minimum_size = Vector2(30, 30)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 16)
			var txt := ""
			if i == 0 and j == 1:
				txt = "↑"
			elif i == 1 and j == 0:
				txt = "←"
			elif i == 1 and j == 1:
				txt = "●"
			elif i == 1 and j == 2:
				txt = "→"
			elif i == 2 and j == 1:
				txt = "↓"
			l.text = txt
			l.add_theme_color_override("font_color", color)
			grid.add_child(l)

	var captions := Label.new()
	captions.text = "↑/↓ — %s\n←/→ — %s" % [axis_y, axis_x]
	captions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	captions.add_theme_font_size_override("font_size", 11)
	captions.add_theme_color_override("font_color", Color(0.82, 0.88, 0.82))
	root.add_child(captions)
	return root


func _apply_stick_focus() -> void:
	var focus := "none"
	if current_step < Step.COMPLETED:
		focus = str(_step_data().get("focus", "none"))
	var overlay = level.get("_stick_overlay") if level != null else null
	if overlay != null and overlay.has_method("set_tutorial_focus"):
		overlay.call("set_tutorial_focus", focus)


func _update_progress_dots() -> void:
	for i in range(_dots.size()):
		var col := Color(0.30, 0.35, 0.31)
		if i < passed_count:
			col = Color(0.40, 0.95, 0.50)
		elif i == passed_count and current_step != Step.COMPLETED:
			col = MenuUI.WARN_AMBER
		_dots[i].add_theme_color_override("font_color", col)


func _update_hud_content() -> void:
	if title_lbl == null:
		return
	var d: Dictionary = _step_data()
	title_lbl.text = str(d.get("title", ""))
	var pct := int(round(float(passed_count) / float(GATE_COUNT) * 100.0))
	if current_step == Step.COMPLETED:
		pct = 100
	progress_lbl.text = "%d%%" % pct
	if current_step == Step.GATES:
		inst_lbl.text = _tx(
				"ВОРОТА %d/%d — ПРОЛЕТІТЬ ЧЕРЕЗ УСІ 6 ВОРІТ У ДОВІЛЬНОМУ ПОРЯДКУ",
				"GATES %d/%d — FLY THROUGH ALL 6 GATES IN ANY ORDER") % [
				passed_count, GATE_COUNT]
	else:
		inst_lbl.text = str(d.get("inst", ""))
	var tip := str(d.get("tip", ""))
	if current_step == Step.COMPLETED:
		metric_lbl.text = _tx("КУРС ЗАВЕРШЕНО · СЕРТИФІКАТ ОПЕРАТОРА FPV",
				"COURSE COMPLETE · FPV PILOT CERTIFICATE")
		metric_lbl.add_theme_color_override("font_color", MenuUI.ACCENT)
	else:
		metric_lbl.text = _tx("ПОРАДА: %s", "TIP: %s") % tip
		metric_lbl.add_theme_color_override("font_color",
				Color(0.72, 0.86, 0.74))
	_update_progress_dots()


func open_help() -> void:
	if _help_overlay == null or _help_open:
		return
	_help_open = true
	help_opens += 1
	_help_cooldown = 0.6
	_help_overlay.visible = true
	if not OS.has_environment("DRONE_TUTORIAL_OVERVIEW"):
		get_tree().paused = true


func close_help() -> void:
	if _help_overlay == null or not _help_open:
		return
	_help_open = false
	_help_overlay.visible = false
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tutorial_help"):
		if _help_open:
			close_help()
		else:
			open_help()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("tutorial_retry") and not _help_open \
			and current_step < Step.COMPLETED:
		reset_step()
		get_viewport().set_input_as_handled()
		return
	if _help_open and event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_ENTER \
				or key.keycode == KEY_KP_ENTER or key.keycode == KEY_F2):
			close_help()
			get_viewport().set_input_as_handled()


func show_toast(msg: String, is_error: bool = false) -> void:
	if _toast_lbl == null or _toast_panel == null:
		return
	_toast_lbl.text = MenuUI.translate_text(msg)
	_toast_panel.visible = true
	_toast_timer = 4.0
	var sb: StyleBoxFlat = _toast_panel.get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.bg_color = Color(0.20, 0.05, 0.05, 0.95) if is_error \
				else Color(0.05, 0.15, 0.07, 0.95)
		sb.border_color = MenuUI.DANGER if is_error else MenuUI.ACCENT
	_toast_lbl.add_theme_color_override("font_color",
			Color(1.0, 0.78, 0.74) if is_error else MenuUI.ACCENT)


func _update_toast(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false
	if _help_cooldown > 0.0:
		_help_cooldown -= delta


# ---------------------------------------------------------------------------
#  Per-frame lesson state machine.
# ---------------------------------------------------------------------------
func update_flight_school(delta: float) -> void:
	if not is_active or drone == null or _help_open or get_tree().paused:
		return
	course_time += delta
	_school_gate_pulse += delta * 7.2
	var nearest := _nearest_unpassed_gate()
	var active_gate_node: Node = null
	var nearest_node: Variant = nearest.get("node", null)
	if nearest_node is Node:
		active_gate_node = nearest_node as Node
	for gm_idx in range(_school_gate_mats.size()):
		var gm: Dictionary = _school_gate_mats[gm_idx]
		var gm_node: Variant = gm.get("node", null)
		if _is_node_passed(gm_node):
			continue
		var is_cur: bool = active_gate_node != null and gm_node is Node and (gm_node as Node) == active_gate_node
		FreestyleCourseScript.apply_gate_blink(
				gm.get("frame") as StandardMaterial3D, gm.get("glow") as StandardMaterial3D,
				_school_gate_pulse, 0 if is_cur else 1, gm_idx)
	_update_toast(delta)
	_check_pilot_errors(delta)

	var pos := drone.global_position
	_step_alt = pos.y - _ground_at(pos.x, pos.z)
	_step_speed = drone.linear_velocity.length()
	_step_heading = drone.global_transform.basis.get_euler().y
	if _miss_cooldown > 0.0:
		_miss_cooldown -= delta

	if current_step == Step.GATES:
		for gate in _gates:
			if not bool(gate.get("passed", false)) and _crossed_opening(gate):
				_mark_gate_passed(gate)
				if current_step == Step.COMPLETED:
					break
		if current_step == Step.GATES:
			var target := _nearest_unpassed_gate()
			if not target.is_empty():
				_show_gate_metric(target, str(target.get("name", "")))
				_report_gate_miss()

	_has_prev = true
	_prev_pos = pos


func _is_node_passed(node: Variant) -> bool:
	for gate in _gates:
		if gate.get("node", null) == node:
			return bool(gate.get("passed", false))
	return false


func _nearest_unpassed_gate() -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	var from := drone.global_position if drone != null else start_pos
	for gate in _gates:
		if bool(gate.get("passed", false)):
			continue
		var p: Vector3 = gate.get("pos", start_pos)
		var d := Vector2(from.x - p.x, from.z - p.z).length()
		if d < best_d:
			best_d = d
			best = gate
	return best


func _mark_gate_passed(gate: Dictionary) -> void:
	if bool(gate.get("passed", false)):
		return
	gate["passed"] = true
	passed_count += 1
	_tint_gate_passed(gate)
	if Audio != null and Audio.has_method("play_gate_pass"):
		Audio.call("play_gate_pass")
	else:
		CombatSfxScript.play_hitmarker(self, true)
	if passed_count >= GATE_COUNT:
		show_toast(_tx("✓ ВСІ 6 ВОРІТ ПРОЙДЕНО! КУРС ЗАВЕРШЕНО.",
				"✓ ALL 6 GATES CLEARED! COURSE COMPLETE."))
		complete_course()
		return
	show_toast(_tx("✓ ВОРОТА %d/%d ПРОЙДЕНО", "✓ GATE %d/%d CLEARED") % [
			passed_count, GATE_COUNT])
	_update_hud_content()


func _tint_gate_passed(gate: Dictionary) -> void:
	var node: Variant = gate.get("node", null)
	for gm in _school_gate_mats:
		if gm.get("node", null) != node:
			continue
		var frame := gm.get("frame") as StandardMaterial3D
		var glow := gm.get("glow") as StandardMaterial3D
		if frame != null:
			frame.albedo_color = GATE_DONE_COLOR
			frame.emission = GATE_DONE_COLOR
			frame.emission_energy_multiplier = 0.9
		if glow != null:
			glow.albedo_color = Color(GATE_DONE_COLOR.r, GATE_DONE_COLOR.g, GATE_DONE_COLOR.b, 0.22)
			glow.emission = GATE_DONE_COLOR
			glow.emission_energy_multiplier = 0.6
	var window_mat := gate.get("frame_mat") as StandardMaterial3D
	if window_mat != null:
		window_mat.albedo_color = GATE_DONE_COLOR
		window_mat.emission = GATE_DONE_COLOR


func _show_gate_metric(gate: Dictionary, label: String) -> void:
	var target: Vector3 = gate.get("pos", drone.global_position)
	var d := Vector2(drone.global_position.x - target.x,
			drone.global_position.z - target.z).length()
	metric_lbl.text = _tx("%s · %.0f м · висота %.1f м · швидкість %.0f км/г",
			"%s · %.0f m · ALTITUDE %.1f m · SPEED %.0f km/h") % [
			MenuUI.translate_text(label), d, _step_alt, _step_speed * 3.6]
	metric_lbl.add_theme_color_override("font_color", MenuUI.WARN_AMBER)


func _crossed_opening(gate: Dictionary) -> bool:
	if not _has_prev:
		return false
	var center: Vector3 = gate.get("pos", Vector3.ZERO)
	var s0 := (_prev_pos - center).dot(_track_fwd)
	var s1 := (drone.global_position - center).dot(_track_fwd)
	# Gates may be flown in either direction along the track axis.
	if not ((s0 < 0.0 and s1 >= 0.0) or (s0 > 0.0 and s1 <= 0.0)):
		return false
	var denom := s0 - s1
	if absf(denom) < 0.0001:
		return false
	var t := s0 / denom
	var hit := _prev_pos.lerp(drone.global_position, t)
	var lat := (hit - center).dot(_track_right)
	# Generous forgiveness on touch screens: a near miss still teaches the
	# idea, while a completely different lane is still a miss.
	return absf(lat) <= float(gate.get("half_w", 2.0)) + 0.6 \
			and absf(hit.y - center.y) <= float(gate.get("half_h", 1.5)) + 0.6


func _report_gate_miss() -> void:
	if _miss_cooldown > 0.0 or not _has_prev:
		return
	for gate in _gates:
		if bool(gate.get("passed", false)):
			continue
		var center: Vector3 = gate.get("pos", Vector3.ZERO)
		var s0 := (_prev_pos - center).dot(_track_fwd)
		var s1 := (drone.global_position - center).dot(_track_fwd)
		if (s0 < 0.0 and s1 >= 0.0) or (s0 > 0.0 and s1 <= 0.0):
			gate_misses += 1
			_miss_cooldown = 5.0
			show_toast(_tx("⚠ Пролетіли повз отвір. R — повернутись до найближчих воріт.",
					"⚠ You missed the opening. Press R to return to the nearest gate."), true)
			return


func advance_to_step(next_step: int) -> void:
	current_step = next_step
	if next_step == Step.GATES:
		_force_fpv_camera()
	_update_hud_content()
	_apply_stick_focus()
	var data: Dictionary = _step_data(next_step)
	emit_signal("lesson_advanced", next_step, str(data.get("title", "")))


func _force_fpv_camera() -> void:
	if level == null:
		return
	var cam = level.get("camera")
	for _i in range(3):
		if cam != null and String(cam.name) == "FPVCamera":
			break
		if not level.has_method("change_camera"):
			break
		level.call("change_camera")
		cam = level.get("camera")


func complete_course() -> void:
	current_step = Step.COMPLETED
	_update_hud_content()
	_apply_stick_focus()
	Global.set_tutorial_completed(true)
	emit_signal("course_completed")
	if level != null and level.has_method("_finish_mission"):
		level.call("_finish_mission", "КУРС ЗАВЕРШЕНО")


func get_current_target_info() -> Dictionary:
	if current_step != Step.GATES:
		return {}
	var g := _nearest_unpassed_gate()
	if g.is_empty():
		return {}
	return {"pos": g.get("pos", start_pos),
			"label": MenuUI.translate_text(str(g.get("name", "")))}


func _throttle_percent() -> int:
	if level == null:
		return 0
	var radio := level.get_node_or_null("RadioController")
	if radio == null:
		return 0
	var input_arr = radio.get("input")
	if input_arr is Array and input_arr.size() > 0:
		return int(round(clampf(float(input_arr[0]), 0.0, 1.0) * 100.0))
	return 0


# ---------------------------------------------------------------------------
#  Retry: put the student back on the last checkpoint, keep the module.
# ---------------------------------------------------------------------------
func reset_step() -> void:
	if drone == null:
		return
	retries += 1
	close_help()
	var cp := _checkpoint_for_step()
	var safe_y := maxf(cp.y, _ground_at(cp.x, cp.z) + 2.6)
	drone.global_position = Vector3(cp.x, safe_y, cp.z)
	drone.rotation = Vector3(0.0, _track_yaw, 0.0)
	drone.linear_velocity = Vector3.ZERO
	drone.angular_velocity = Vector3.ZERO
	drone.freeze = false
	var fc := drone.flight_controller
	if fc != null and not fc.state_armed:
		fc.set_armed(true)
	_has_prev = true
	_prev_pos = drone.global_position
	_update_hud_content()
	show_toast(_tx("↻ Повернення до найближчих воріт. Не поспішайте.",
			"↻ Back at the nearest gate. Take your time."))


func _checkpoint_for_step() -> Vector3:
	var g := _nearest_unpassed_gate()
	if g.is_empty():
		return start_pos
	return (g.get("pos", start_pos) as Vector3) - _track_fwd * 14.0


# ---------------------------------------------------------------------------
#  Real-time beginner error assistant.
# ---------------------------------------------------------------------------
func _check_pilot_errors(delta: float) -> void:
	if _error_cooldown > 0.0:
		_error_cooldown -= delta
		return
	if drone == null or drone.flight_controller == null \
			or not drone.flight_controller.state_armed:
		return
	var lin := drone.linear_velocity
	var alt := _step_alt
	var rot := drone.rotation
	if lin.y > 6.5 and alt > 15.0 and absf(rot.x) < 0.25:
		show_toast("⚠ ПЕРЕГАЗОВКА: ви занадто різко додали газ. Скиньте до 45% і вирівняйте дрон.", true)
		_error_cooldown = 6.0
		return
	if (absf(rot.z) > 1.85 or absf(rot.x) > 1.85) and alt < 18.0 and lin.y < -1.5:
		show_toast("⚠ ВТРАТА ГОРИЗОНТУ: дрон перевернувся. Відхиліть правий стік у протилежний бік.", true)
		_error_cooldown = 5.0
		return
	if lin.y < -5.5 and absf(lin.x) < 2.0 and absf(lin.z) < 2.0 and alt > 4.0:
		show_toast("⚠ ВИХРОВЕ КІЛЬЦЕ: не спускайтесь вертикально. Додайте трохи нахилу вперед.", true)
		_error_cooldown = 5.5
		return
	var local_v := drone.global_transform.basis.inverse() * lin
	if absf(local_v.x) > absf(local_v.z) * 2.2 and local_v.length() > 5.5:
		show_toast("💡 БІЧНИЙ ЗНОС: у повороті додавайте крен правим стіком, а не лише рискання.", false)
		_error_cooldown = 6.0


# ---------------------------------------------------------------------------
#  QA hooks: jump to a module (screenshots) / a clean overview camera.
# ---------------------------------------------------------------------------
func _qa_jump_to_step(_step: int) -> void:
	current_step = Step.GATES
	if drone == null:
		return
	var cp := _checkpoint_for_step()
	var y := maxf(cp.y, _ground_at(cp.x, cp.z) + 2.8)
	drone.global_position = Vector3(cp.x, y, cp.z)
	drone.rotation = Vector3(0.0, _track_yaw, 0.0)
	if drone.flight_controller != null:
		drone.flight_controller.set_armed(true)
	# QA screenshots must not fall to the ground while the shutter is open.
	drone.freeze = true
	drone.linear_velocity = Vector3.ZERO
	_has_prev = true
	_prev_pos = drone.global_position
	_update_hud_content()
	if OS.has_environment("DRONE_TUTORIAL_FPV"):
		_force_fpv_camera()
