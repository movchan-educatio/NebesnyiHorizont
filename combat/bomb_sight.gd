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
const VoltThemeScript = preload("res://GUI/mobile/VoltTheme.gd")
const LOCK_GREEN := Color(0.22, 1.0, 0.36)
const AMBER := Color(1.0, 0.85, 0.15)
const ENEMY_GROUPS := [&"combat_target", &"primary_combat_target", &"enemy_infantry",
		&"vehicle", &"vehicles", &"aa_gun", &"enemy_kamikaze", &"targets", &"mission_targets"]
const LOCK_GRACE_USEC := 200_000
const MAX_ASSIST_ANGLE := deg_to_rad(6.0)

var level: Node = null
var drone: Node3D = null
var camera: Camera3D = null
var kind := "82mm"
var bomb_view := false
var thermal := false

var _solution: Dictionary = {}
var _display_impact := Vector3.ZERO
var _font: Font = null
var _prev_vel := Vector3.ZERO
var _curr_vel := Vector3.ZERO
var _vel_ready := false
var _locked := false
var _blast_radius := 8.0
var _wind := Vector3.ZERO
var _map_name := ""
var _locked_target: Node3D
var _lock_until_usec := 0
var _ray_buffers := Ballistics.RayBuffers.new()
var _exclude: Array[RID] = []
var _agl_m := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("bomb_sight")
	# Always solve after Drone, FPVCamera and BigLevel camera FX have updated
	# for the current frame so the pipper uses the same rendered-frame pose.
	process_priority = 100
	var mono_font: Font = VoltThemeScript.font_mono()
	_font = mono_font if mono_font != null else ThemeDB.fallback_font
	set_process(true)
	set_physics_process(true)
	queue_redraw()


func _exit_tree() -> void:
	_clear_sight()


func set_thermal(on: bool) -> void:
	thermal = on
	queue_redraw()


func set_bomb_view(on: bool) -> void:
	bomb_view = on
	queue_redraw()


func _physics_process(_delta: float) -> void:
	if drone == null or not is_instance_valid(drone):
		_vel_ready = false
		return
	var v: Vector3 = drone.linear_velocity
	if not _vel_ready or (drone is RigidBody3D and (drone as RigidBody3D).freeze) \
			or (v - _curr_vel).length_squared() > 625.0:
		_prev_vel = v
		_curr_vel = v
		_vel_ready = true
		return
	_prev_vel = _curr_vel
	_curr_vel = v


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or _is_sight_idle_hidden():
		_clear_sight()
		return
	_recompute()
	_update_lock()
	queue_redraw()


func force_recompute() -> void:
	_vel_ready = false
	_clear_sight()
	if is_inside_tree() and visible:
		_recompute(true)
		if is_visible_in_tree() and not _is_sight_idle_hidden():
			_update_lock()
		queue_redraw()


func _clear_sight() -> void:
	if not _solution.is_empty():
		_solution.clear()
		queue_redraw()
	_clear_lock()


func _clear_lock() -> void:
	_set_lock(false)
	_locked_target = null
	_lock_until_usec = 0


func _set_lock(active: bool) -> void:
	if _locked != active:
		_locked = active
		TouchControls.set_drop_locked(active)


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


func _recompute(immediate := false) -> void:
	if level == null or drone == null or not is_instance_valid(drone) \
			or not is_instance_valid(level):
		_clear_sight()
		return
	camera = get_viewport().get_camera_3d()
	if camera == null:
		_clear_sight()
		return

	_wind = _current_wind()
	_map_name = _resolve_map_name()

	# Use the exact state the physical store will be spawned with, aligned to
	# the rendered frame: interpolated airframe transform and velocity so the
	# pipper tracks instantaneously even at high speed.
	# On spawn, teleport or a frozen frame the interpolation buffer may still
	# contain the old spawn point, including the previous bomber bay.
	var interpolate: bool = not immediate and not (drone is RigidBody3D and (drone as RigidBody3D).freeze)
	var d_xf := drone.get_global_transform_interpolated() if interpolate else drone.global_transform
	var d_vel: Vector3 = drone.linear_velocity
	if _vel_ready and interpolate:
		d_vel = _prev_vel.lerp(_curr_vel,
				clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))

	# A modelled heavy-bomber bomb bay supplies its own interpolated origin;
	# standard droppers (e.g. GRIM-7M, QUAD-5) use the shared hardpoint on the
	# interpolated airframe transform so the yellow square never trails behind.
	var bay_override: Variant = Vector3.INF
	if level.get("_heavy_bomber") == true:
		var fpv_payload: Variant = level.get("_fpv_payload")
		if fpv_payload is Node3D and is_instance_valid(fpv_payload):
			var p_node := fpv_payload as Node3D
			var payload_xf := p_node.get_global_transform_interpolated() if interpolate else p_node.global_transform
			if payload_xf.origin.is_finite():
				bay_override = payload_xf.origin
	var state: Dictionary = Ballistics.release_state_at(d_xf, d_vel, bay_override)

	var origin: Vector3 = state.get("origin", d_xf.origin)
	var vel: Vector3 = state.get("velocity", d_vel)
	if not origin.is_finite():
		origin = d_xf.origin
	if not vel.is_finite():
		vel = d_vel

	_exclude.clear()
	if drone is CollisionObject3D:
		_exclude.append((drone as CollisionObject3D).get_rid())

	_blast_radius = Ballistics.blast_for(kind)
	_solution = _predict(origin, vel)
	_display_impact = _solution.impact
	# Advance the interpolated sample to the latest physics pose. Don't shift
	# a direct collider hit through a wall or across a roof edge.
	if _solution.hit_collider == null:
		var offset := drone.global_position - d_xf.origin
		var dv: Vector3 = drone.linear_velocity - d_vel
		offset += dv * float(_solution.tof)
		_display_impact += Vector3(offset.x, 0.0, offset.z).limit_length(0.5)
	_agl_m = _agl()


func _predict(origin: Vector3, velocity: Vector3) -> Dictionary:
	return Ballistics.simulate_with_raycast(level, _map_name, origin, velocity,
			_wind, Ballistics.kind_code(kind), 0.04, _exclude, 3, _ray_buffers)


func _update_lock() -> void:
	if _solution.is_empty() or _agl_m <= 8.0:
		_clear_lock()
		return
	var now := Time.get_ticks_usec()
	var tree := get_tree()
	var nearest: Node3D
	var best_sq := _blast_radius * _blast_radius
	# Read current membership each frame. Filter by distance before inspecting
	# health or team, and skip duplicate memberships of the same combat target.
	for group in ENEMY_GROUPS:
		if not tree.has_group(group):
			continue
		for node in tree.get_nodes_in_group(group):
			if not node is Node3D or node == drone:
				continue
			var target := node as Node3D
			if group != &"combat_target" and target.is_in_group(&"combat_target"):
				continue
			var diff := target.global_position - _display_impact
			var dist_sq := diff.x * diff.x + diff.z * diff.z
			if dist_sq > best_sq or absf(diff.y) > _blast_radius * 2.0:
				continue
			if _is_live_enemy(target):
				nearest = target
				best_sq = dist_sq
	if nearest != null:
		_locked_target = nearest
		_lock_until_usec = now + LOCK_GRACE_USEC
	elif now > _lock_until_usec or not _is_live_enemy(_locked_target):
		_locked_target = null
		_lock_until_usec = 0
	_set_lock(nearest != null)


## Only adjust the initial velocity of an accepted release. Re-evaluate from
## the actual hardpoint, including movement since the last green frame.
func assisted_velocity(origin: Vector3, velocity: Vector3) -> Vector3:
	if not is_visible_in_tree() or not is_instance_valid(_locked_target) or not _is_live_enemy(_locked_target) \
			or (not _locked and Time.get_ticks_usec() > _lock_until_usec) \
			or _is_sight_idle_hidden() or _agl() <= 8.0 or velocity.length_squared() < 0.01:
		return velocity
	var predicted := _predict(origin, velocity)
	var impact: Vector3 = predicted.impact
	var miss := _locked_target.global_position - impact
	miss.y = 0.0
	var tof := float(predicted.tof)
	if tof < 0.1 or miss.length_squared() < 0.0025:
		return velocity
	# Bound both the angle and the speed change. A second ray test rejects
	# corrections that would instead hit an intervening obstacle.
	var correction := (miss / tof).limit_length(minf(2.0, velocity.length() * 0.12))
	var candidate := velocity + correction
	var angle := velocity.angle_to(candidate)
	if angle > MAX_ASSIST_ANGLE:
		candidate = velocity.slerp(candidate, MAX_ASSIST_ANGLE / angle)
	var corrected: Vector3 = _predict(origin, candidate).impact
	var target_pos := _locked_target.global_position
	if corrected.distance_squared_to(target_pos) < impact.distance_squared_to(target_pos):
		return candidate
	return velocity


func _is_live_enemy(target: Node3D) -> bool:
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_inside_tree():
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
	if hostile is bool and not bool(hostile) and not target.is_in_group("primary_combat_target"):
		return false
	return true


func _draw() -> void:
	camera = get_viewport().get_camera_3d()
	if _solution.is_empty() or camera == null or _is_sight_idle_hidden():
		return
	var view := get_viewport_rect().size
	var centre := view * 0.5
	var col := LOCK_GREEN if _locked else AMBER
	var marker := Vector2(centre.x, view.y - 36.0)
	if not camera.is_position_behind(_display_impact):
		var projected := camera.unproject_position(_display_impact)
		if projected.is_finite():
			# Near the horizon the perspective divide can throw X to infinity.
			# Clip to the lower edge along the direction from screen centre.
			if projected.y > view.y:
				projected = centre.lerp(projected, (centre.y - 36.0) / (projected.y - centre.y))
			marker = _edge_marker(projected, view)

	if bomb_view:
		# Subtle optic vignette and clear-center guide ticks (no circles).
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.005, 0.012, 0.010, 0.16), true)
		var guide_col := Color(0.18, 0.65, 0.34, 0.32)
		draw_line(Vector2(centre.x, 24.0), Vector2(centre.x, centre.y - 54.0), guide_col, 1.5)
		draw_line(Vector2(centre.x, centre.y + 54.0), Vector2(centre.x, view.y - 24.0), guide_col, 1.5)
		draw_line(Vector2(24.0, centre.y), Vector2(centre.x - 54.0, centre.y), guide_col, 1.5)
		draw_line(Vector2(centre.x + 54.0, centre.y), Vector2(view.x - 24.0, centre.y), guide_col, 1.5)

	_draw_sight(marker, col)
	_draw_ccip_panel(view, col)

	if thermal:
		draw_string(_font, Vector2(view.x - 148, 30), "THERMAL · WHITE HOT",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color(1.0, 0.82, 0.48, 0.95))


func _edge_marker(p: Vector2, view: Vector2) -> Vector2:
	var margin := 34.0
	return Vector2(
			clampf(p.x, margin, maxf(margin, view.x - margin)),
			clampf(p.y, margin, maxf(margin, view.y - margin)))


func _draw_sight(marker: Vector2, col: Color) -> void:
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


func _draw_ccip_panel(view: Vector2, col: Color) -> void:
	var info_pos := Vector2(20.0, maxf(78.0, view.y - 170.0))
	draw_rect(Rect2(info_pos + Vector2(-8, -18), Vector2(340, 76)),
			Color(0.005, 0.012, 0.010, 0.32), true)
	var text_col := Color(0.82, 1.0, 0.86, 0.95)
	var tof := float(_solution.get("tof", 0.0))
	var ammo := _ammo()
	var agl := _agl_m
	var ammo_label := "BOMBS" if MenuUI.is_english() else "БОМБИ"
	draw_string(_font, info_pos,
			"AGL %03d m   TOF %.1f s   %s %d" % [
				int(round(maxf(agl, 0.0))), tof, ammo_label, ammo],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, text_col)
	var wind := _wind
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
