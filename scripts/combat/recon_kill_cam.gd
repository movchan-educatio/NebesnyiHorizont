## One small GPU view mirrors the flight camera without touch controls, then
## tracks the actual impact in the same world, clear of the FPV blast.
class_name ReconKillCamDirector
extends Node

signal kill_cam_finished()
signal playback_started()

const DURATION := 4.0
const AFTER_HIT := 1.65
const FPS := 24
const CAPACITY := 4 * FPS
# Small pages limit tile load/store traffic on mobile GPUs.
const GRID := Vector2i(3, 2)
const PAGE_SIZE := GRID.x * GRID.y
const EXTERIOR_LAYER := 1 << 19
const CaptureNet := preload("res://combat/capture_net.gd")
const FONT := preload("res://GUI/mobile/fonts/JetBrainsMono-Bold.ttf")

var _pages: Array[SubViewport] = []
var _copies: Array[TextureRect] = []
var _frame_size: Vector2i
var _timestamps := PackedFloat64Array()
var _next := 0
var _count := 0
var _clock := 0.0
var _until_sample := 0.0
var _skip_previous := true
var _active := false
var _destroyed := false
var _hit_time := 0.0
var _playing := false
var _started_usec := 0
var _cursor := 0
var _overlay: CanvasLayer
var _live_view: TextureRect
var _screen: Control
var _elapsed := 0.0
var _owns_pause := false
var _target: Node3D
var _detail: SubViewport
var _camera: Camera3D
var _camera_offset := Vector3.ZERO
var _aim_height := 0.0
var _detail_ready := false
var _tracking := false
var _tail := AFTER_HIT
var _following_fall := false
var _fall_age := 0.0
var _fall_start_y := 0.0
var _fall_height := 0.0
var _fall_seconds := 0.0
var _suspended_at := 0
var _exterior: Dictionary[MeshInstance3D, MeshInstance3D] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("recon_kill_cam")
	_timestamps.resize(CAPACITY)
	set_process(false)


func start_recording() -> void:
	var size := get_viewport().get_visible_rect().size
	var width := 576 if OS.has_feature("mobile") or MenuUI.is_mobile_ui() else 640
	_frame_size = Vector2i(width, clampi(roundi(width * size.y / maxf(size.x, 1.0)), 160, 360))
	set_process(true)


func reset_history() -> void:
	if _active:
		return
	_count = 0
	_next = 0
	_clock = 0.0
	_until_sample = 0.0
	_skip_previous = true
	_detail_ready = false
	_tracking = false


func is_active() -> bool:
	return _active


func is_playing() -> bool:
	return _playing


## The FPV rig hides the chassis and rear rotors. Share only the missing
## exterior meshes on a separate camera layer. Never duplicate the drone's
## physics, scripts, lights or sound sources.
func set_exterior(parts: Array[MeshInstance3D]) -> void:
	for copy in _exterior.values():
		copy.queue_free()
	_exterior.clear()
	for part in parts:
		if part.mesh == null or part.is_visible_in_tree():
			continue
		var copy := MeshInstance3D.new()
		copy.layers = EXTERIOR_LAYER
		copy.mesh = part.mesh
		copy.material_override = part.material_override
		for i in part.get_surface_override_material_count():
			copy.set_surface_override_material(i, part.get_surface_override_material(i))
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(copy)
		_exterior[part] = copy


func _sync_exterior() -> void:
	for part in _exterior:
		var copy := _exterior[part]
		copy.visible = is_instance_valid(part) and part.is_inside_tree() and not part.is_visible_in_tree()
		if copy.visible:
			copy.global_transform = part.get_global_transform_interpolated()


func has_destruction() -> bool:
	return _active and _destroyed


func is_net_capture() -> bool:
	return _active and _target is Drone


func trigger(destroyed: bool, target: Node3D = null) -> void:
	# A net ending the player's flight takes priority over pending splash hits.
	if _active:
		if _playing or is_net_capture():
			return
		if not (target is Drone) and (_destroyed or not destroyed):
			return
	_active = true
	_destroyed = destroyed
	_hit_time = _clock
	_elapsed = 0.0
	_target = target
	_tracking = is_instance_valid(target) and DisplayServer.get_name() != "headless"
	_tail = AFTER_HIT if destroyed else 1.4
	_following_fall = destroyed and _is_falling()
	_fall_age = 0.0
	_fall_height = 0.0
	if _following_fall and target is Vehicle:
		_fall_start_y = target.global_position.y
		_fall_height = maxf(1.0, _fall_start_y - target._crash_ground_y)
		var speed: float = -target._crash_vel.y
		var gravity := 9.81 if target._visuals else 21.0
		_fall_seconds = (sqrt(speed * speed + 2.0 * gravity * _fall_height) - speed) / gravity
	if _tracking:
		_setup_detail(target)
		_until_sample = 0.0
		# The consumed airframe's camera is at the collision surface. Show
		# the live exterior view while recording the blast and the fall.
		var live := get_viewport().get_camera_3d()
		if _live_view == null and is_instance_valid(live) and live.get_parent() is Drone \
				and not live.get_parent().visible:
			_overlay = CanvasLayer.new()
			_overlay.layer = 125
			add_child(_overlay)
			_live_view = TextureRect.new()
			_live_view.texture = _detail.get_texture()
			_live_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_live_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_overlay.add_child(_live_view)
			_live_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _is_falling() -> bool:
	if not is_instance_valid(_target):
		return false
	return (_target is Vehicle and _target._crash_falling) or \
			(_target is EnemyKamikazeDrone and _target.phase == EnemyKamikazeDrone.Phase.FALLING)


func _ensure_camera() -> void:
	if _detail == null:
		_detail = SubViewport.new()
		_detail.size = _frame_size
		_detail.gui_disable_input = true
		_detail.positional_shadow_atlas_size = 0
		_detail.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_detail)
		_camera = Camera3D.new()
		_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_detail.add_child(_camera)


func _sample_flight() -> void:
	var live := get_viewport().get_camera_3d()
	if not is_instance_valid(live):
		_detail_ready = false
		return
	_ensure_camera()
	var pose := live.get_camera_transform()
	var fov := live.fov
	var near_plane := live.near
	_camera.cull_mask = live.cull_mask
	if live.name == &"FPVCamera" and live.get_parent() is Drone:
		var drone := live.get_parent() as Drone
		var origin := drone.get_global_transform_interpolated().origin
		var forward := -pose.basis.z.normalized()
		# Camera-local up is continuous even in a vertical dive. Projecting
		# world up onto the view plane flips the boom at the vertical.
		var up := pose.basis.y.normalized()
		var boom := up * 0.36 - forward * 0.69
		var preset := DroneCatalog.preset(Global.drone_preset)
		if preset.get("heavy_bomber", false):
			boom *= 7.0
		elif preset.get("fixed_wing", false):
			boom *= 5.0
		var clearance := boom.length() * 0.6
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + boom, 1)
		ray.exclude = [drone.get_rid()]
		var wall := live.get_world_3d().direct_space_state.intersect_ray(ray)
		if not wall.is_empty():
			boom = boom.limit_length(maxf(0.0, origin.distance_to(wall.position) - 0.3))
		if boom.length() > clearance and drone.visible:
			pose.origin = origin + boom
			pose = pose.looking_at(origin + forward * boom.length() * 1.8, up)
			fov = 82.0
			near_plane = 0.08
			_camera.cull_mask |= EXTERIOR_LAYER
			_sync_exterior()
		else:
			near_plane = 0.75
	_camera.global_transform = pose
	_camera.set_perspective(fov, near_plane, minf(live.far, 1200.0))
	_camera.keep_aspect = live.keep_aspect
	_detail.render_target_update_mode = SubViewport.UPDATE_ONCE
	_detail_ready = true


func _setup_detail(target: Node3D) -> void:
	_ensure_camera()
	_camera.set_perspective(46.0, 0.1, 180.0)
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.cull_mask = 1 | EXTERIOR_LAYER
	# Local model dimensions exclude the level's target scale and mobile boost.
	var unit_scale := target.global_basis.get_scale().abs()
	var factor := unit_scale[unit_scale.max_axis_index()]
	var distance := 8.0
	var view_angle := target.global_rotation.y + 1.12
	_aim_height = 1.45
	if target is Drone:
		distance = 3.5
		_aim_height = 0.0
	elif target is EnemyRifleman:
		distance = 7.4
		_aim_height = 1.88
	elif target is Vehicle:
		var length := float(target._variant_get("size", Vehicle.MODEL_SIZE[target.kind]))
		distance = maxf(10.0, length * 1.15)
		_aim_height = 1.85
		if target.kind == Vehicle.Kind.TANK and is_instance_valid(target._barrel):
			# Frame the long moving tube across the image, clear of the lens.
			var axis: Vector3 = target._barrel.global_basis.z
			view_angle = atan2(axis.x, axis.z) + 1.35
			distance *= 1.08
		if target.kind in [Vehicle.Kind.HELI, Vehicle.Kind.SHAHED]:
			_aim_height = 0.0
			if target.kind == Vehicle.Kind.HELI:
				distance *= 1.45 if _following_fall else 1.25
				_aim_height = 2.0
		elif _destroyed:
			# Leave room for the separated gun, cage, wheels and blast.
			distance *= 1.28
			_aim_height += 0.4
	elif target is EnemyKamikazeDrone:
		_aim_height = 0.0
	elif target is CombatTarget:
		distance = float(CombatTarget.MODEL_SIZE.get(target.kind, 8.0)) * 1.4
	distance *= factor
	_aim_height *= factor
	var aim := target.global_position + Vector3.UP * _aim_height
	var space := target.get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append(target.get_rid())
	# Prefer a three-quarter view. Try higher angles in streets and trenches.
	for i in 9:
		var elevation := 0.45 if i < 4 else (0.95 if i < 8 else 1.5)
		var angle := view_angle + i * PI * 0.5
		_camera_offset = Vector3(sin(angle) * cos(elevation), sin(elevation), cos(angle) * cos(elevation)) * distance
		var ray := PhysicsRayQueryParameters3D.create(aim, aim + _camera_offset, 1, exclude)
		if space.intersect_ray(ray).is_empty():
			break


func _update_detail() -> void:
	_sync_exterior()
	if is_instance_valid(_target) and _target.is_inside_tree():
		var height := _aim_height
		if _destroyed and _target is EnemyRifleman:
			height *= lerpf(1.0, 0.30, smoothstep(0.12, 0.95, _clock - _hit_time))
		var aim := _target.global_position + Vector3.UP * height
		if _fall_height > 0.0:
			# Let the wreck travel from the upper to the lower third of the
			# shot against a stable horizon, without losing it on a high fall.
			var descent := clampf((_fall_start_y - _target.global_position.y) / _fall_height, 0.0, 1.0)
			var travel := minf(_fall_height * 0.8, _camera_offset.length() * 0.25)
			aim.y += (descent - 0.5) * travel
		var offset := _camera_offset
		if is_net_capture():
			var net := _target.get_node_or_null("CaptureNet") as CaptureNet
			if net != null:
				var pose := _target.get_global_transform_interpolated()
				var zoom := smoothstep(0.0, 0.53, _clock - _hit_time)
				aim = pose * (net.wrap_center * zoom)
				var distance := maxf(0.42, net.wrap_radius * 3.8)
				offset = offset.normalized() * lerpf(offset.length(), distance, zoom)
		_camera.global_position = aim + offset
		_camera.look_at(aim)
	_detail.render_target_update_mode = SubViewport.UPDATE_ONCE


func _add_page() -> void:
	var page := SubViewport.new()
	page.disable_3d = true
	page.gui_disable_input = true
	page.size = _frame_size * GRID
	page.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(page)
	var copy := TextureRect.new()
	copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	copy.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	copy.texture = get_viewport().get_texture()
	copy.size = _frame_size
	page.add_child(copy)
	_pages.append(page)
	_copies.append(copy)


func _offset(slot: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(slot % GRID.x, (slot % PAGE_SIZE) / GRID.x) * _frame_size


func _capture() -> void:
	# Child viewports draw before their parent, sampling its last completed frame.
	if DisplayServer.get_name() != "headless":
		@warning_ignore("integer_division")
		var page := _next / PAGE_SIZE
		if page == _pages.size():
			_add_page()
		_copies[page].texture = _detail.get_texture() if _detail_ready else get_viewport().get_texture()
		_copies[page].position = _offset(_next)
		_pages[page].render_target_update_mode = SubViewport.UPDATE_ONCE
	_timestamps[_next] = _clock
	_next = (_next + 1) % CAPACITY
	_count = mini(_count + 1, CAPACITY)


func _process(delta: float) -> void:
	if _suspended_at != 0:
		return
	if _playing:
		_elapsed = (Time.get_ticks_usec() - _started_usec) / 1000000.0
		if _elapsed >= DURATION:
			cancel()
		else:
			_seek(_elapsed / DURATION)
		return
	if get_tree().paused:
		_skip_previous = true
		return
	if _skip_previous:
		_skip_previous = false
		return
	if not _active:
		var live := get_viewport().get_camera_3d()
		if is_instance_valid(live) and live.get_parent() is Drone and not live.get_parent().visible:
			# The impact resolver runs deferred. Never record a frame from
			# the vanished aircraft or a respawn between contact and blast.
			return
	var dt := delta / maxf(Engine.time_scale, 0.01)
	if _following_fall:
		if _is_falling() and _fall_age < 12.0:
			var previous := _fall_age
			_fall_age += delta
			if _fall_height > 0.0:
				# Reserve about two seconds for the descent and a full second
				# for impact. Only playback timing changes, never live gravity.
				dt = delta * 2.05 / maxf(_fall_seconds, 0.65)
				if _clock - _hit_time >= 2.1:
					dt = delta * 0.05
			else:
				dt = log(1.0 + _fall_age) - log(1.0 + previous)
		else:
			_following_fall = false
			_tail = maxf(AFTER_HIT, _clock - _hit_time + 1.0)
	_clock += dt
	_until_sample -= dt
	if _until_sample <= 0.0:
		if _tracking:
			_update_detail()
			_detail_ready = true
		elif DisplayServer.get_name() != "headless":
			_sample_flight()
		_capture()
		_until_sample = 1.0 / FPS - fposmod(-_until_sample, 1.0 / FPS)
	if _active and not _following_fall and _clock - _hit_time >= _tail and _count >= 2:
		_begin_playback()


func _begin_playback() -> void:
	_playing = true
	_started_usec = Time.get_ticks_usec()
	_cursor = (_next - _count + CAPACITY) % CAPACITY
	# Pause physics, mission time and AI together. Flight velocities stay intact.
	_owns_pause = not get_tree().paused
	if _owns_pause:
		get_tree().paused = true
	playback_started.emit()
	if DisplayServer.get_name() == "headless":
		return
	if _live_view != null:
		_live_view.queue_free()
		_live_view = null
	else:
		_overlay = CanvasLayer.new()
		_overlay.layer = 125
		add_child(_overlay)
	_screen = Control.new()
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.draw.connect(_draw_frame)
	_overlay.add_child(_screen)
	_seek(0.0)


func _seek(progress: float) -> void:
	# Stretch a short first flight to four seconds without inventing frames.
	var oldest := (_next - _count + CAPACITY) % CAPACITY
	var latest := (_next + CAPACITY - 1) % CAPACITY
	var end := _timestamps[latest]
	var start := maxf(_timestamps[oldest], end - DURATION)
	var t := lerpf(start, end + 1.0 / FPS, progress)
	while _cursor != latest and _timestamps[(_cursor + 1) % CAPACITY] <= t:
		_cursor = (_cursor + 1) % CAPACITY
	if _screen != null:
		_screen.queue_redraw()


func _draw_frame() -> void:
	var size := _screen.size
	@warning_ignore("integer_division")
	var texture := _pages[_cursor / PAGE_SIZE].get_texture()
	var source := Rect2(_offset(_cursor), _frame_size).grow(-0.5)
	_screen.draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), source)
	var safe := MenuUI.mobile_notch_insets(size)
	var en := MenuUI.is_english()
	var title := "REPLAY" if en else "ПОВТОР"
	var status := ("DESTROYED" if en else "ЗНИЩЕНО") if _destroyed else ("HIT" if en else "ВРАЖЕНО")
	if is_net_capture():
		status = "CAUGHT IN NET" if en else "СПІЙМАНО В СІТКУ"
	var text := "%s   /   %s" % [title, status]
	var font_size := clampi(roundi(size.y * 0.031), 18, 36)
	var origin := Vector2(safe.x + 24, safe.y + 24)
	var box := Vector2(FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 44, font_size * 2)
	_screen.draw_rect(Rect2(origin, box), Color("071119e8"))
	_screen.draw_string(FONT, origin + Vector2(22, font_size * 1.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	_screen.draw_rect(Rect2(origin + Vector2(0, box.y), Vector2(box.x * _elapsed / DURATION, 4)), Color("ffba48"))


func cancel() -> void:
	if not _active:
		return
	_cleanup()
	kill_cam_finished.emit()


func _cleanup() -> void:
	_active = false
	_playing = false
	_detail_ready = false
	_following_fall = false
	_target = null
	reset_history()
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null
		_live_view = null
		_screen = null
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _suspended_at == 0:
		_suspended_at = Time.get_ticks_usec()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _suspended_at != 0:
		if _playing:
			_started_usec += Time.get_ticks_usec() - _suspended_at
		_suspended_at = 0


func _exit_tree() -> void:
	_cleanup()
