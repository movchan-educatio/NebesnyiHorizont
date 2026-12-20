class_name BombSight
extends Control

## Ballistic CCIP bomb sight for payload-dropping drones.
##
## Uses ONLY the corner-bracket square [ ] projected directly at the predicted
## ballistic impact point (_display_impact). All 3D ground circles/rings and 2D
## extra circles/fall-lines have been removed.
##
## Keys: T — thermal camera (white-hot).

const Ballistics = preload("res://combat/ballistics.gd")
const SOLVE_INTERVAL := 1.0 / 30.0
const LOCK_GREEN := Color(0.22, 1.0, 0.36)
const AMBER := Color(1.0, 0.85, 0.15)
const ENEMY_GROUPS := ["vehicles", "vehicle", "combat_target", "primary_combat_target", "aa_gun", "enemy_infantry", "enemy_kamikaze", "targets", "mission_targets"]

var level: Node = null
var drone: Node3D = null
var camera: Camera3D = null
var kind := "82mm"
var bomb_view := false
var thermal := false

var _solution: Dictionary = {}
var _aim_point := Vector3.ZERO
var _aim_valid := false
var _tick := 0.0
var _solve_elapsed := 0.0
var _display_impact := Vector3.ZERO
var _font: Font = null
var _ray_query: PhysicsRayQueryParameters3D = null
var _ray_result := PhysicsIntersectRayResult3D.new()
var _hit_normal := Vector3.UP
var _locked := false
var _blast_radius := 8.0
var _wind := Vector3.ZERO
var _map_name := ""
var _enemy_cache: Array[Node3D] = []
var _enemy_cache_ms: int = -1000


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("bomb_sight")
	_font = ThemeDB.fallback_font
	set_process(true)
	queue_redraw()


func _exit_tree() -> void:
	pass


func set_thermal(on: bool) -> void:
	thermal = on
	queue_redraw()


func set_bomb_view(on: bool) -> void:
	bomb_view = on
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_solve_elapsed += delta
	_tick += delta
	if _solution.is_empty() or _tick >= SOLVE_INTERVAL:
		_tick = fmod(_tick, SOLVE_INTERVAL) if _tick >= SOLVE_INTERVAL else 0.0
		_recompute()
		_update_aim_ray()
	_extrapolate_pipper()
	queue_redraw()


## Cheap, every-frame follow-up: extrapolate the last solved impact with the
## drone's horizontal velocity without paying for a ballistic solve or raycast
## on intermediate frames above 30 Hz.
func _extrapolate_pipper() -> void:
	if _solution.is_empty():
		return
	var solved: Vector3 = _solution.get("impact", Vector3.ZERO)
	var vel: Vector3 = Vector3.ZERO
	if drone != null and is_instance_valid(drone):
		vel = drone.linear_velocity
	vel.y = 0.0
	_display_impact = solved + vel * minf(_solve_elapsed, 0.15)


func _is_sight_idle_hidden() -> bool:
	if Global.play_mode == Global.PlayMode.TUTORIAL:
		return true
	var preset: Dictionary = DroneCatalog.preset(Global.drone_preset)
	if not bool(preset.get("has_drop", false)):
		return true
	if level != null and is_instance_valid(level) and level.has_method("_has_mounted_weapon") \
			and bool(level.call("_has_mounted_weapon")):
		return true
	if _ammo() <= 0:
		return true
	if Global.play_mode == Global.PlayMode.TRAINING and not Global.combat_training and not bomb_view:
		return true
	if drone != null and is_instance_valid(drone) and not bomb_view:
		var fc: Variant = drone.get("flight_controller")
		if fc != null and not (fc.get("state_armed") == true):
			return true
	return false


func _update_aim_ray() -> void:
	camera = get_viewport().get_camera_3d()
	if camera == null:
		return
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 3000.0
	var world := camera.get_world_3d()
	if world == null:
		return
	var space := world.direct_space_state
	if space == null:
		return
	if _ray_query == null:
		_ray_query = PhysicsRayQueryParameters3D.create(from, to)
		_ray_query.collision_mask = 1
	else:
		_ray_query.from = from
		_ray_query.to = to
	if drone is CollisionObject3D:
		_ray_query.exclude = [(drone as CollisionObject3D).get_rid()]
	else:
		_ray_query.exclude = []
	_aim_valid = space.intersect_ray_into(_ray_query, _ray_result)
	_aim_point = _ray_result.position if _aim_valid else Vector3.ZERO


func _recompute() -> void:
	_locked = false
	_solution = {}
	if level == null or drone == null or not is_instance_valid(drone) \
			or not is_instance_valid(level):
		return
	camera = get_viewport().get_camera_3d()
	if camera == null:
		return

	_wind = _current_wind()
	_map_name = _resolve_map_name()

	# Use the exact state the physical store will be spawned with.  A modelled
	# bomb rack supplies its own bay origin; every other dropper uses the
	# shared hardpoint.  Keeping the optional bay override here means the
	# pipper and the rigid body always leave from the same point.
	var bay_override: Variant = Vector3.INF
	var rack: Dictionary = {}
	if level.has_method("_bomb_release_state"):
		var rack_value: Variant = level.call("_bomb_release_state", drone, kind)
		if rack_value is Dictionary:
			rack = rack_value
			var rack_origin: Variant = rack.get("origin")
			if rack_origin is Vector3 and (rack_origin as Vector3).is_finite():
				bay_override = rack_origin
	var state: Dictionary = Ballistics.release_state(drone, bay_override)
	if rack.get("velocity") is Vector3:
		state["velocity"] = rack["velocity"]

	var origin: Vector3 = state.get("origin", drone.global_position)
	var vel: Vector3 = state.get("velocity", drone.linear_velocity)
	if not origin.is_finite():
		origin = drone.global_position
	if not vel.is_finite():
		vel = drone.linear_velocity

	var exclude: Array[RID] = []
	if drone is CollisionObject3D:
		exclude.append((drone as CollisionObject3D).get_rid())

	_blast_radius = Ballistics.blast_for(kind)
	# 40 ms segments keep the solve affordable while the raycast pass locks
	# cleanly onto roofs, bridges and vehicle colliders before the terrain
	# height field is used as a fallback.
	_solution = Ballistics.simulate_with_raycast(level, _map_name, origin, vel,
			_wind, Ballistics.kind_code(kind), 0.04, exclude)

	_solve_elapsed = 0.0
	_display_impact = _solution.get("impact", Vector3.ZERO)
	_hit_normal = _solution.get("hit_normal", Vector3.UP)
	_locked = _has_target_in_blast(_display_impact, _blast_radius)


func _has_target_in_blast(center: Vector3, radius: float) -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var now := Time.get_ticks_msec()
	if now - _enemy_cache_ms >= 100 or _enemy_cache.is_empty():
		_enemy_cache_ms = now
		_enemy_cache.clear()
		var seen := {}
		for group_name in ENEMY_GROUPS:
			for node in tree.get_nodes_in_group(group_name):
				if node == null or not is_instance_valid(node) or node == drone:
					continue
				if seen.has(node):
					continue
				seen[node] = true
				var target := node as Node3D
				if target != null:
					_enemy_cache.append(target)
	for target in _enemy_cache:
		if target == null or not is_instance_valid(target) or not _is_live_enemy(target):
			continue
		var delta := target.global_position - center
		# Blast lethality is radial around the impact; a roof hit still
		# catches enemies on the ground below it.
		if Vector2(delta.x, delta.z).length() <= radius \
				and absf(delta.y) <= radius * 2.0:
			return true
	# Some levels expose the same enemy sets as plain arrays/dictionaries
	# instead of groups; scan those too so the lock never misses a valid target.
	if level != null and is_instance_valid(level):
		for field in ENEMY_GROUPS:
			var source: Variant = level.get(field)
			if source != null and _scan_enemy_source(source, center, radius, 0):
				return true
	return false


func _scan_enemy_source(source: Variant, center: Vector3, radius: float,
		depth: int) -> bool:
	if source == null or depth > 3:
		return false
	if source is Vector3:
		return (source as Vector3).distance_to(center) <= radius
	if source is Node3D:
		var target := source as Node3D
		if is_instance_valid(target) and target != drone and _is_live_enemy(target) \
				and target.global_position.distance_to(center) <= radius:
			return true
		for child in target.get_children():
			if _scan_enemy_source(child, center, radius, depth + 1):
				return true
		return false
	if source is Node:
		var root := source as Node
		if not is_instance_valid(root):
			return false
		for child in root.get_children():
			if _scan_enemy_source(child, center, radius, depth + 1):
				return true
		return false
	if source is Array:
		for entry: Variant in (source as Array):
			if _scan_enemy_source(entry, center, radius, depth + 1):
				return true
		return false
	if source is PackedVector3Array:
		for entry: Vector3 in (source as PackedVector3Array):
			if entry.distance_to(center) <= radius:
				return true
		return false
	if source is Dictionary:
		var entry := source as Dictionary
		var alive := true
		for key in ["alive", "is_alive"]:
			if entry.has(key) and not bool(entry[key]):
				alive = false
		for key in ["dead", "destroyed", "is_dead"]:
			if entry.has(key) and bool(entry[key]):
				alive = false
		var pos_value: Variant = entry.get("position",
				entry.get("global_position", entry.get("pos", null)))
		if alive and pos_value is Vector3 \
				and (pos_value as Vector3).distance_to(center) <= radius:
			return true
		for value in entry.values():
			if _scan_enemy_source(value, center, radius, depth + 1):
				return true
	return false


func _is_live_enemy(target: Node3D) -> bool:
	if target.is_queued_for_deletion() or not target.is_inside_tree():
		return false
	if target.has_method("is_dead") and bool(target.call("is_dead")):
		return false
	if target.has_method("is_alive") and not bool(target.call("is_alive")):
		return false
	var hp: Variant = target.get("health")
	if hp != null and (hp is int or hp is float) and float(hp) <= 0.0:
		return false
	if target.get("is_destroyed") == true:
		return false
	var hostile: Variant = target.get("hostile")
	if hostile is bool and not bool(hostile):
		return false
	return true


func _draw() -> void:
	if _is_sight_idle_hidden() or _solution.is_empty() or camera == null:
		return
	var view := get_viewport_rect().size
	var centre := view * 0.5
	var col := LOCK_GREEN if _locked else AMBER
	var behind := camera.is_position_behind(_display_impact)
	var p := Vector2.ZERO
	var marker := Vector2.ZERO
	var below := false

	if not behind:
		p = camera.unproject_position(_display_impact)
		below = p.y > view.y + 1.0
		marker = _edge_marker(p, view)

	if bomb_view:
		# Subtle optic vignette and clear-center guide ticks (no circles).
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.005, 0.012, 0.010, 0.16), true)
		var guide_col := Color(0.18, 0.65, 0.34, 0.32)
		draw_line(Vector2(centre.x, 24.0), Vector2(centre.x, centre.y - 54.0), guide_col, 1.5)
		draw_line(Vector2(centre.x, centre.y + 54.0), Vector2(centre.x, view.y - 24.0), guide_col, 1.5)
		draw_line(Vector2(24.0, centre.y), Vector2(centre.x - 54.0, centre.y), guide_col, 1.5)
		draw_line(Vector2(centre.x + 54.0, centre.y), Vector2(view.x - 24.0, centre.y), guide_col, 1.5)

	if not behind:
		_draw_sight(p, marker, view, centre, col)

	if behind or below:
		_draw_below_frustum_hint(view, _display_impact)

	_draw_ccip_panel(view, col)

	if _locked:
		var lock_text := "DROP" if MenuUI.is_english() else "СКИД"
		var lock_pos := Vector2(centre.x + 28.0, view.y - 122.0)
		if not (behind or below):
			lock_pos = marker + Vector2(36.0, -28.0)
		draw_string(_font, lock_pos, lock_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				19, LOCK_GREEN)

	if thermal:
		draw_string(_font, Vector2(view.x - 148, 30), "THERMAL · WHITE HOT",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color(1.0, 0.82, 0.48, 0.95))


func _edge_marker(p: Vector2, view: Vector2) -> Vector2:
	var margin := 34.0
	return Vector2(
			clampf(p.x, margin, maxf(margin, view.x - margin)),
			clampf(p.y, margin, maxf(margin, view.y - margin)))


func _draw_sight(p: Vector2, marker: Vector2, _view: Vector2, _centre: Vector2,
		col: Color) -> void:
	var off_screen := marker.distance_to(p) > 0.5
	var bracket := 22.0 if (_locked or bomb_view) else 25.0
	var corner_len := 10.0 if (_locked or bomb_view) else 11.0
	var width := 2.8 if _locked else 2.4
	var outline_col := Color(0.0, 0.0, 0.0, 0.60)

	# Only the corner-bracket square [ ] moving dynamically to the predicted CCIP impact.
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var tip: Vector2 = marker + corner * bracket
		draw_line(tip, tip - Vector2(corner.x * corner_len, 0.0), outline_col, width + 2.0)
		draw_line(tip, tip - Vector2(0.0, corner.y * corner_len), outline_col, width + 2.0)
		draw_line(tip, tip - Vector2(corner.x * corner_len, 0.0), col, width)
		draw_line(tip, tip - Vector2(0.0, corner.y * corner_len), col, width)

	# Tiny 2 px square center pip (no circles) so the exact ground point stays pinpoint.
	draw_rect(Rect2(marker - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), outline_col, true)
	draw_rect(Rect2(marker - Vector2(1.2, 1.2), Vector2(2.4, 2.4)), col, true)

	if off_screen:
		var dir := (p - marker).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([
			marker + dir * (bracket + 12.0),
			marker + dir * (bracket + 3.0) + side * 6.0,
			marker + dir * (bracket + 3.0) - side * 6.0,
		]), col)
		var tof := float(_solution.get("tof", 0.0))
		draw_string(_font, marker + Vector2(-24, -bracket - 10.0), "%.1f s" % tof,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(col, 0.92))


func _draw_ccip_panel(view: Vector2, col: Color) -> void:
	var info_pos := Vector2(20.0, maxf(78.0, view.y - 170.0))
	draw_rect(Rect2(info_pos + Vector2(-8, -18), Vector2(340, 76)),
			Color(0.005, 0.012, 0.010, 0.32), true)
	var text_col := Color(0.82, 1.0, 0.86, 0.95)
	var tof := float(_solution.get("tof", 0.0))
	var ammo := _ammo()
	var agl := _agl()
	var ammo_label := "BOMBS" if MenuUI.is_english() else "БОМБИ"
	draw_string(_font, info_pos,
			"AGL %03d m   TOF %.1f s   %s %d" % [
				int(round(maxf(agl, 0.0))), tof, ammo_label, ammo],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, text_col)
	var wind := _current_wind()
	draw_string(_font, info_pos + Vector2(0, 20),
			"WIND %.1f m/s %s" % [wind.length(), _compass_arrow(wind)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, text_col)
	draw_string(_font, info_pos + Vector2(152, 20), _camera_indicator(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, text_col)
	_draw_wind_arrow(info_pos + Vector2(300, 10), wind, col)


func _draw_wind_arrow(origin: Vector2, wind: Vector3, col: Color) -> void:
	if camera == null:
		return
	var basis := camera.global_transform.basis
	var screen_dir := Vector2(wind.dot(basis.x), -wind.dot(basis.y))
	if screen_dir.length() < 0.01:
		draw_line(origin + Vector2(-7, 0), origin + Vector2(7, 0),
				Color(col, 0.55), 1.5, true)
		return
	_draw_screen_arrow(origin, screen_dir.normalized(),
			clampf(9.0 + wind.length() * 3.0, 10.0, 30.0), col)


func _draw_screen_arrow(origin: Vector2, dir: Vector2, length: float,
		col: Color) -> void:
	var d := dir.normalized()
	var tip := origin + d * length
	var side := Vector2(-d.y, d.x)
	draw_line(origin, tip, Color(col, 0.90), 2.0, true)
	draw_colored_polygon(PackedVector2Array([
		tip + d * 5.0,
		tip - d * 3.0 + side * 4.0,
		tip - d * 3.0 - side * 4.0,
	]), col)


## Impact is below the FPV frustum: keep a downward arrow with slant range.
func _draw_below_frustum_hint(view: Vector2, impact: Vector3) -> void:
	var col := LOCK_GREEN if _locked else AMBER
	var anchor := Vector2(view.x * 0.5, view.y - 86.0)
	draw_colored_polygon(PackedVector2Array([
		anchor + Vector2(0, 12),
		anchor + Vector2(-10, -4),
		anchor + Vector2(10, -4),
	]), Color(col, 0.95))
	var distance := int(round(impact.distance_to(camera.global_position)))
	var label := "▼ %d m — ПРИЦІЛ" % distance
	if MenuUI.is_english():
		label = "▼ %d m — AIM" % distance
	draw_string(_font, anchor + Vector2(18, -6), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, 0.98))


func _current_wind() -> Vector3:
	if level != null and is_instance_valid(level):
		var wind: Variant = level.get("_current_wind_vector")
		if wind is Vector3:
			return wind
	return Vector3.ZERO


func _resolve_map_name() -> String:
	if level == null or not is_instance_valid(level):
		return ""
	var value: Variant = level.get("frontline_map")
	return String(value) if value != null else ""


func _agl() -> float:
	if level == null or drone == null or not is_instance_valid(drone):
		return 0.0
	return drone.global_position.y - Ballistics.ground_at(level, _map_name,
			drone.global_position.x, drone.global_position.z)


func _camera_indicator() -> String:
	var english := MenuUI.is_english()
	var cam := "FPV"
	if level != null and is_instance_valid(level) \
			and level.has_method("is_bomb_drop_camera_active") \
			and bool(level.call("is_bomb_drop_camera_active")):
		cam = "BOMB CAM" if english else "ПРИЦІЛ"
	var zoom := 1.0
	if level != null and is_instance_valid(level) \
			and level.has_method("get_bomb_cam_zoom_level"):
		zoom = maxf(1.0, float(level.call("get_bomb_cam_zoom_level")))
	return "%s · %.1f×" % [cam, zoom]


func _airframe_label() -> String:
	if OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI"):
		var preset: Dictionary = DroneCatalog.preset(Global.drone_preset)
		var name_key := "name_en" if MenuUI.is_english() else "name"
		return String(preset.get(name_key, preset.get("name", "ДРОН")))
	return "ATLAS-6"


func _control_hint(in_bomb_view: bool) -> String:
	if OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("MOBILE_UI"):
		if MenuUI.is_english():
			return "DROP — release   VIDEO — image" if in_bomb_view else "VIDEO — image mode"
		return "СКИД — боєприпас   ВІДЕО — зображення" if in_bomb_view \
				else "ВІДЕО — режим зображення"
	if in_bomb_view:
		return "G — release   T — thermal" if MenuUI.is_english() else "G — скид   T — тепловізор"
	return "T — thermal" if MenuUI.is_english() else "T — тепловізор"


func _ammo() -> int:
	if level != null and is_instance_valid(level) and level.has_method("_ammo_count"):
		return int(level.call("_ammo_count"))
	return 0


func _compass_arrow(w: Vector3) -> String:
	if w.length() < 0.1:
		return "—"
	var ang := atan2(w.x, -w.z) * 180.0 / PI
	if ang < 0.0:
		ang += 360.0
	var names := ["Пн", "ПнСх", "Сх", "ПдСх", "Пд", "ПдЗх", "Зх", "ПнЗх"]
	if MenuUI.is_english():
		names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(round(ang / 45.0)) % 8]
