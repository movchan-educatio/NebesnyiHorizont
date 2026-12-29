class_name TrackMissionEditor
extends Node

## Interactive 3D In-Game Track & Mission Editor + Runtime Spawner (Update 3 — Phase 3.3).
## Works on both PC (WASD/QE + mouse look + hotkeys) and Mobile (touch D-pad & action buttons).
## Uses 100% authored scenes/GLBs from `CreatorItemCodec.PALETTE` (zero 3D primitive placeholders).

signal editor_closed()
signal creation_saved(code: String, entry: Dictionary)
signal playtest_started(creation: Dictionary)
signal custom_gate_passed(gate_index: int, total_gates: int, elapsed_sec: float)
signal custom_track_finished(total_time_sec: float, laps: int)

const VoltThemeScript := preload("res://GUI/mobile/VoltTheme.gd")
const CodecScript := preload("res://scripts/creator/creator_item_codec.gd")
const TerrainHeightQueryScript := preload("res://scripts/util/terrain_height_query.gd")
const MapRegistryScript := preload("res://scripts/util/map_registry.gd")
const VehicleScript := preload("res://combat/vehicle.gd")
const InfantryScript := preload("res://combat/enemy_infantry.gd")
const RelayDroneScript := preload("res://combat/relay_drone.gd")

const MAX_UNDO := 64

var active: bool = false
var is_playtesting: bool = false
var edit_kind: String = "track"  # "track" or "mission"
var map_id: String = "ruins"
var title_text: String = "MY TRACK"
var tod_preset: int = 1
var laps_count: int = 1

var placed_items: Array[Dictionary] = []
var selected_palette_id: String = "gate_5x5"
var placement_yaw_deg: float = 0.0
var placement_alt_offset: float = 0.0
var placement_scale: float = 3.0

var _level: Node3D = null
var _saved_cam: Camera3D = null
var _editor_cam: Camera3D = null
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.35
var _dragging_look: bool = false

var _placed_root: Node3D = null
var _placed_nodes: Array[Node3D] = []
var _preview_root: Node3D = null
var _preview_type: String = ""
var _undo_stack: Array = []
var _redo_stack: Array = []

# Runtime custom track playtest state
var _runtime_root: Node3D = null
var _runtime_gates: Array = []
var _runtime_gate_idx: int = 0
var _runtime_lap: int = 1
var _runtime_total_laps: int = 1
var _runtime_timer: float = 0.0
var _runtime_running: bool = false

# UI
var _ui_layer: CanvasLayer = null
var _title_edit: LineEdit = null
var _kind_btn: Button = null
var _palette_opt: OptionButton = null
var _info_lbl: Label = null
var _code_edit: LineEdit = null
var _status_lbl: Label = null
var _move_vec_mobile := Vector3.ZERO


func _exit_tree() -> void:
	if _placed_root != null and is_instance_valid(_placed_root):
		_placed_root.queue_free()
	if _preview_root != null and is_instance_valid(_preview_root):
		_preview_root.queue_free()
	if _runtime_root != null and is_instance_valid(_runtime_root):
		_runtime_root.queue_free()
	if _editor_cam != null and is_instance_valid(_editor_cam):
		_editor_cam.queue_free()
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.queue_free()


func _is_en() -> bool:
	return MenuUI.is_english() if MenuUI != null else false


func open_editor(level: Node3D, canonical_map_id: String, initial_creation: Dictionary = {}, show_ui: bool = true) -> void:
	_level = level
	map_id = MapRegistryScript.normalize_id(canonical_map_id)
	active = true
	is_playtesting = false

	if _placed_root == null or not is_instance_valid(_placed_root):
		_placed_root = Node3D.new()
		_placed_root.name = "CreatorEditorPlaced"
		if _level != null:
			_level.add_child(_placed_root)
		else:
			add_child(_placed_root)
	if _preview_root == null or not is_instance_valid(_preview_root):
		_preview_root = Node3D.new()
		_preview_root.name = "CreatorEditorPreview"
		if _level != null:
			_level.add_child(_preview_root)
		else:
			add_child(_preview_root)

	# Save current camera & create free-fly editor camera
	var vp := get_viewport()
	if vp != null:
		var cur := vp.get_camera_3d()
		if cur != null and cur != _editor_cam:
			_saved_cam = cur
	if _editor_cam == null or not is_instance_valid(_editor_cam):
		_editor_cam = Camera3D.new()
		_editor_cam.name = "CreatorEditorCamera"
		_editor_cam.fov = 75.0
		_editor_cam.far = 2800.0
		if _level != null:
			_level.add_child(_editor_cam)
		else:
			add_child(_editor_cam)

	var spawn_origin := Vector3(0.0, 22.0, 12.0)
	if _level != null:
		var drone := _level.get_node_or_null("Drone") as Node3D
		if drone != null and is_instance_valid(drone):
			spawn_origin = drone.global_position + Vector3(0.0, 18.0, 18.0)
	_editor_cam.global_position = spawn_origin
	_cam_yaw = 0.0
	_cam_pitch = -0.35
	_apply_cam_rotation()
	_editor_cam.current = true

	if not initial_creation.is_empty():
		load_creation_dict(initial_creation)
	else:
		_clear_placed()
		edit_kind = "track"
		title_text = "NEW TRACK" if _is_en() else "НОВА ТРАСА"
		_select_default_palette()

	if show_ui:
		_build_ui()
	_rebuild_preview_model()
	_refresh_ui()


func close_editor() -> void:
	active = false
	is_playtesting = false
	if _editor_cam != null and is_instance_valid(_editor_cam):
		_editor_cam.current = false
	if _saved_cam != null and is_instance_valid(_saved_cam):
		_saved_cam.current = true
	if _preview_root != null and is_instance_valid(_preview_root):
		_preview_root.visible = false
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.visible = false
	editor_closed.emit()


func set_edit_kind(kind: String) -> void:
	edit_kind = "mission" if kind == "mission" else "track"
	_select_default_palette()
	_rebuild_palette_dropdown()
	_rebuild_preview_model()
	_refresh_ui()


func _select_default_palette() -> void:
	var ids := CodecScript.get_palette_ids_for_kind(edit_kind)
	if not ids.is_empty():
		select_palette_item(ids[0])


func select_palette_item(item_type: String) -> void:
	if not CodecScript.PALETTE.has(item_type):
		return
	selected_palette_id = item_type
	var spec := CodecScript.PALETTE[item_type] as Dictionary
	placement_scale = float(spec.get("default_scale", 1.0))
	placement_alt_offset = 115.0 if item_type == "unit_relay_drone" else (3.0 if str(spec.get("cat", "")) == "gate" else 0.0)
	_rebuild_preview_model()
	_refresh_ui()


func _sample_surface_y(x: float, z: float, fallback_y: float = 0.0) -> float:
	if _level != null and is_instance_valid(_level) and _level.get_world_3d() != null:
		var space := _level.get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 260.0, z), Vector3(x, -60.0, z))
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				return float((hit["position"] as Vector3).y)
	var h := TerrainHeightQueryScript.height_at(map_id, x, z)
	return h if is_finite(h) else fallback_y


func get_cursor_world_position() -> Vector3:
	if _editor_cam == null or not is_instance_valid(_editor_cam):
		return Vector3(0.0, placement_alt_offset, -25.0)
	var fwd := -_editor_cam.global_transform.basis.z
	var pt := _editor_cam.global_position + fwd * 32.0
	var ground_y := _sample_surface_y(pt.x, pt.z, 0.0)
	pt.y = ground_y + placement_alt_offset
	return Vector3(snappedf(pt.x, 0.5), snappedf(pt.y, 0.25), snappedf(pt.z, 0.5))


func place_item(item_type: String = "", world_pos: Variant = null, yaw_deg: float = NAN, scale_override: float = NAN) -> Dictionary:
	var t := selected_palette_id if item_type.is_empty() else item_type
	if not CodecScript.PALETTE.has(t) or placed_items.size() >= CodecScript.MAX_ITEMS:
		return {}
	var pos: Vector3 = get_cursor_world_position() if world_pos == null else (world_pos as Vector3)
	var yaw := placement_yaw_deg if is_nan(yaw_deg) else yaw_deg
	var sc := placement_scale if is_nan(scale_override) else scale_override
	var spec := CodecScript.PALETTE[t] as Dictionary
	var entry: Dictionary = {
		"t": t,
		"p": [snappedf(pos.x, 0.1), snappedf(pos.y, 0.1), snappedf(pos.z, 0.1)],
		"r": snappedf(fmod(yaw, 360.0), 0.5),
		"s": snappedf(clampf(sc, 0.35, 6.0), 0.05),
	}
	if str(spec.get("cat", "")) == "gate":
		var gate_num := 0
		for existing in placed_items:
			var et := str(existing.get("t", ""))
			if CodecScript.PALETTE.has(et) and str((CodecScript.PALETTE[et] as Dictionary).get("cat", "")) == "gate":
				gate_num += 1
		entry["o"] = gate_num

	_push_undo()
	placed_items.append(entry)
	var node := _spawn_authored_visual(t, pos, yaw, sc, true)
	if node != null and _placed_root != null and is_instance_valid(_placed_root):
		_placed_root.add_child(node)
		_placed_nodes.append(node)
	else:
		_placed_nodes.append(null)
	_refresh_ui()
	return entry


func remove_last_item() -> bool:
	if placed_items.is_empty():
		return false
	_push_undo()
	placed_items.pop_back()
	if not _placed_nodes.is_empty():
		var last_n: Node3D = _placed_nodes.pop_back() as Node3D
		if last_n != null and is_instance_valid(last_n):
			last_n.queue_free()
	_refresh_ui()
	return true


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	_redo_stack.append(_snapshot_items())
	var prev: Array = _undo_stack.pop_back() as Array
	_restore_items_snapshot(prev)
	_refresh_ui()
	return true


func redo() -> bool:
	if _redo_stack.is_empty():
		return false
	_undo_stack.append(_snapshot_items())
	var nxt: Array = _redo_stack.pop_back() as Array
	_restore_items_snapshot(nxt)
	_refresh_ui()
	return true


func _snapshot_items() -> Array:
	var out: Array = []
	for it in placed_items:
		out.append(it.duplicate(true))
	return out


func _push_undo() -> void:
	_undo_stack.append(_snapshot_items())
	while _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()
	_redo_stack.clear()


func _clear_placed() -> void:
	placed_items.clear()
	for n in _placed_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_placed_nodes.clear()


func _restore_items_snapshot(snap: Array) -> void:
	_clear_placed()
	for raw in snap:
		if raw is Dictionary:
			var d := (raw as Dictionary).duplicate(true)
			placed_items.append(d)
			var pa: Array = d.get("p", [0.0, 0.0, 0.0]) as Array
			var pos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
			var node := _spawn_authored_visual(str(d.get("t", "")), pos, float(d.get("r", 0.0)), float(d.get("s", 1.0)), true)
			if node != null and _placed_root != null and is_instance_valid(_placed_root):
				_placed_root.add_child(node)
				_placed_nodes.append(node)
			else:
				_placed_nodes.append(null)


func export_creation_dict() -> Dictionary:
	var author := "PILOT"
	var mp := get_node_or_null("/root/MultiplayerManager")
	if mp != null and not str(mp.get("callsign")).is_empty():
		author = str(mp.get("callsign"))
	var raw_title := _title_edit.text if (_title_edit != null and is_instance_valid(_title_edit)) else title_text
	return CodecScript.sanitize_creation({
		"kind": edit_kind,
		"title": raw_title,
		"author": author,
		"map": map_id,
		"tod": tod_preset,
		"laps": laps_count,
		"items": placed_items,
	})


func export_share_code() -> String:
	return CodecScript.encode(export_creation_dict())


func import_share_code(code: String) -> Dictionary:
	var res := CodecScript.decode(code)
	if res.get("ok") == true:
		load_creation_dict(res["data"] as Dictionary)
	return res


func load_creation_dict(creation: Dictionary) -> void:
	var clean := CodecScript.sanitize_creation(creation)
	edit_kind = str(clean.get("kind", "track"))
	title_text = str(clean.get("title", "CUSTOM"))
	map_id = str(clean.get("map", map_id))
	tod_preset = int(clean.get("tod", 1))
	laps_count = int(clean.get("laps", 1))
	_undo_stack.clear()
	_redo_stack.clear()
	_restore_items_snapshot(clean.get("items", []) as Array)
	_select_default_palette()
	_rebuild_palette_dropdown()
	_refresh_ui()


func save_current_creation() -> Dictionary:
	var cr := export_creation_dict()
	var entry := CodecScript.save_to_library(cr)
	if not entry.is_empty():
		var code := str(entry.get("code", ""))
		if _code_edit != null and is_instance_valid(_code_edit):
			_code_edit.text = code
		DisplayServer.clipboard_set(code)
		_set_status(("SAVED & COPIED: " if _is_en() else "ЗБЕРЕЖЕНО ТА СКОПІЙОВАНО: ") + code.left(26) + "…")
		creation_saved.emit(code, entry)
	return entry


## Instantiates a validated track or tactical mission into a live level using 100% authored assets.
func start_playtest(creation_override: Dictionary = {}) -> Dictionary:
	var cr := export_creation_dict() if creation_override.is_empty() else CodecScript.sanitize_creation(creation_override)
	if (cr.get("items", []) as Array).is_empty():
		_set_status("Place at least 1 object first!" if _is_en() else "Розмістіть хоча б 1 об'єкт!")
		return {"ok": false, "spawned": 0}
	close_editor()
	is_playtesting = true
	if _placed_root != null and is_instance_valid(_placed_root):
		_placed_root.visible = false
	var res := spawn_creation_into_level(_level if _level != null else get_parent() as Node3D, cr)
	playtest_started.emit(cr)
	return res


func spawn_creation_into_level(target_level: Node3D, creation: Dictionary) -> Dictionary:
	if _runtime_root != null and is_instance_valid(_runtime_root):
		_runtime_root.queue_free()
	_runtime_root = Node3D.new()
	_runtime_root.name = "CreatorRuntimeContent"
	if target_level != null and is_instance_valid(target_level):
		target_level.add_child(_runtime_root)
	else:
		add_child(_runtime_root)

	_runtime_gates.clear()
	_runtime_gate_idx = 0
	_runtime_lap = 1
	_runtime_total_laps = clampi(int(creation.get("laps", 1)), 1, 5)
	_runtime_timer = 0.0
	_runtime_running = false

	# Apply time-of-day preset if DayNightCycle exists on level
	if target_level != null and is_instance_valid(target_level):
		var dnc := target_level.get_node_or_null("DayNightCycle")
		if dnc != null and dnc.has_method("set_preset"):
			dnc.call("set_preset", clampi(int(creation.get("tod", 1)), 0, 3))

	var spawned_count := 0
	var gate_entries: Array[Dictionary] = []
	var items: Array = creation.get("items", []) as Array
	for raw in items:
		if not (raw is Dictionary):
			continue
		var d := raw as Dictionary
		var t := str(d.get("t", ""))
		if not CodecScript.PALETTE.has(t):
			continue
		var spec := CodecScript.PALETTE[t] as Dictionary
		var pa: Array = d.get("p", [0.0, 0.0, 0.0]) as Array
		var pos := Vector3(float(pa[0]), float(pa[1]), float(pa[2]))
		var yaw := float(d.get("r", 0.0))
		var sc := float(d.get("s", spec.get("default_scale", 1.0)))
		var cat := str(spec.get("cat", ""))

		if cat == "gate":
			var gate_node := _spawn_authored_visual(t, pos, yaw, sc, false)
			if gate_node != null:
				_runtime_root.add_child(gate_node)
				spawned_count += 1
				var cp := gate_node.get_node_or_null("Checkpoint")
				gate_entries.append({"order": int(d.get("o", gate_entries.size())), "node": gate_node, "cp": cp})
		elif cat == "prop":
			var prop_node := _spawn_authored_visual(t, pos, yaw, sc, false)
			if prop_node != null:
				_runtime_root.add_child(prop_node)
				_add_trimesh_collision(prop_node)
				spawned_count += 1
		elif cat == "unit":
			var unit_node := _spawn_tactical_unit(target_level, spec, pos, yaw)
			if unit_node != null:
				_runtime_root.add_child(unit_node)
				spawned_count += 1

	# Wire custom race gate sequence
	if not gate_entries.is_empty():
		gate_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("order", 0)) < int(b.get("order", 0))
		)
		for gi in range(gate_entries.size()):
			var ge := gate_entries[gi]
			_runtime_gates.append(ge)
			var cp: Node = ge.get("cp", null) as Node
			if cp != null and cp.has_signal("passed"):
				var idx_captured := gi
				cp.connect("passed", func(_c: Node = null) -> void: _on_runtime_gate_passed(idx_captured))
				if cp.has_method("set_active"):
					cp.call("set_active", gi == 0)
		_runtime_running = true

	return {"ok": spawned_count > 0, "spawned": spawned_count, "gates": _runtime_gates.size(), "root": _runtime_root}


func _on_runtime_gate_passed(idx: int) -> void:
	if not _runtime_running or idx != _runtime_gate_idx or _runtime_gates.is_empty():
		return
	var cur_cp: Node = (_runtime_gates[idx] as Dictionary).get("cp", null) as Node
	if cur_cp != null and cur_cp.has_method("set_active"):
		cur_cp.call("set_active", false)
	_runtime_gate_idx += 1
	custom_gate_passed.emit(_runtime_gate_idx, _runtime_gates.size(), _runtime_timer)
	if _runtime_gate_idx >= _runtime_gates.size():
		if _runtime_lap >= _runtime_total_laps:
			_runtime_running = false
			custom_track_finished.emit(_runtime_timer, _runtime_total_laps)
			return
		_runtime_lap += 1
		_runtime_gate_idx = 0
	var next_cp: Node = (_runtime_gates[_runtime_gate_idx] as Dictionary).get("cp", null) as Node
	if next_cp != null and next_cp.has_method("set_active"):
		next_cp.call("set_active", true)


func _spawn_tactical_unit(target_level: Node3D, spec: Dictionary, pos: Vector3, yaw_deg: float) -> Node3D:
	var utype := str(spec.get("unit_type", ""))
	var ground_y := _sample_surface_y(pos.x, pos.z, pos.y)
	match utype:
		"vehicle":
			var v := VehicleScript.new()
			v.kind = int(spec.get("vehicle_kind", 0))
			v.variant = str(spec.get("vehicle_variant", ""))
			v.hostile = true
			v.track_drone = true
			v.move_speed = 0.0
			v.position = Vector3(pos.x, ground_y, pos.z)
			v.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			return v
		"infantry":
			var inf := InfantryScript.new()
			inf.variant = str(spec.get("infantry_variant", "assault"))
			inf.position = Vector3(pos.x, ground_y, pos.z)
			inf.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
			return inf
		"ew_mast":
			var mast := _spawn_authored_visual("unit_ew_mast", Vector3(pos.x, ground_y, pos.z), yaw_deg, 1.0, false)
			if mast != null and target_level != null and is_instance_valid(target_level):
				var reb := target_level.get_node_or_null("RebSystem")
				if reb != null and reb.has_method("register_dynamic_jammer"):
					reb.call("register_dynamic_jammer", mast, 165.0, 0.92, "EW_MAST")
			return mast
		"relay_drone":
			var r := RelayDroneScript.new()
			r.orbit_center = Vector3(pos.x, ground_y, pos.z)
			r.orbit_radius = 85.0
			r.orbit_altitude = maxf(65.0, pos.y - ground_y)
			r.orbit_speed_rad = 0.22
			r.relay_range_m = 780.0
			return r
	return null


static func _spawn_authored_visual(item_type: String, pos: Vector3, yaw_deg: float, sc: float, is_preview: bool) -> Node3D:
	if not CodecScript.PALETTE.has(item_type):
		return null
	var spec := CodecScript.PALETTE[item_type] as Dictionary
	var res_path := ""
	var use_mobile := OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("mobile")
	if spec.has("scene"):
		res_path = str(spec["scene"])
	elif spec.has("glb"):
		res_path = str(spec["glb"])
	elif use_mobile and spec.has("mobile_preview_glb"):
		res_path = str(spec["mobile_preview_glb"])
	elif spec.has("preview_glb"):
		res_path = str(spec["preview_glb"])
		if not ResourceLoader.exists(res_path) and spec.has("mobile_preview_glb"):
			res_path = str(spec["mobile_preview_glb"])
	if res_path.is_empty() or not ResourceLoader.exists(res_path):
		return null
	var packed := ResourceLoader.load(res_path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.scale = Vector3.ONE * clampf(sc, 0.35, 6.0)
	if is_preview:
		# Disable physics collision shapes on editor preview ghosts so they never block cameras or drones
		for col in inst.find_children("*", "CollisionShape3D", true, false):
			if col is CollisionShape3D:
				(col as CollisionShape3D).disabled = true
	return inst


static func _add_trimesh_collision(root: Node3D) -> void:
	if not root.find_children("*", "CollisionShape3D", true, false).is_empty():
		return
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and (mi as MeshInstance3D).mesh != null:
			(mi as MeshInstance3D).create_trimesh_collision()


func _rebuild_preview_model() -> void:
	if _preview_root == null or not is_instance_valid(_preview_root):
		return
	for ch in _preview_root.get_children():
		ch.queue_free()
	_preview_type = selected_palette_id
	var vis := _spawn_authored_visual(selected_palette_id, Vector3.ZERO, 0.0, placement_scale, true)
	if vis != null:
		_preview_root.add_child(vis)
	_preview_root.visible = active


func _apply_cam_rotation() -> void:
	if _editor_cam != null and is_instance_valid(_editor_cam):
		_editor_cam.rotation = Vector3(clampf(_cam_pitch, -1.35, 1.15), _cam_yaw, 0.0)


func _process(delta: float) -> void:
	if _runtime_running:
		_runtime_timer += delta
	if not active or _editor_cam == null or not is_instance_valid(_editor_cam):
		return

	# PC keyboard + mobile pad camera movement
	var move := _move_vec_mobile
	if Input.is_key_pressed(KEY_W):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		move.x += 1.0
	if Input.is_key_pressed(KEY_E):
		move.y += 1.0
	if Input.is_key_pressed(KEY_Q):
		move.y -= 1.0
	var spd := 52.0 if Input.is_key_pressed(KEY_SHIFT) else 24.0
	if move.length_squared() > 0.001:
		var basis := _editor_cam.global_transform.basis
		var flat_fwd := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
		var flat_right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
		_editor_cam.global_position += (flat_right * move.x - flat_fwd * move.z + Vector3.UP * move.y) * spd * delta
		_editor_cam.global_position.y = clampf(_editor_cam.global_position.y, 3.0, 260.0)

	if _preview_root != null and is_instance_valid(_preview_root):
		_preview_root.visible = true
		_preview_root.global_position = get_cursor_world_position()
		_preview_root.rotation_degrees = Vector3(0.0, placement_yaw_deg, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging_look = mb.pressed
	elif event is InputEventMouseMotion and _dragging_look:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * 0.0045
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.0045, -1.35, 1.15)
		_apply_cam_rotation()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_R:
				placement_yaw_deg = fmod(placement_yaw_deg + 15.0, 360.0)
				_refresh_ui()
			elif ke.keycode == KEY_Z and ke.ctrl_pressed:
				undo()
			elif ke.keycode == KEY_Y and ke.ctrl_pressed:
				redo()
			elif ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
				place_item()
			elif ke.keycode == KEY_BACKSPACE:
				remove_last_item()
			elif ke.keycode == KEY_ESCAPE:
				close_editor()


# --- Responsive PC + Mobile VoltTheme Editor HUD ---------------------------

func _mk_btn(txt: String, variant: String = "ghost", min_w: int = 0, min_h: int = 34) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.add_theme_font_override("font", VoltThemeScript.font_mono())
	b.add_theme_font_size_override("font_size", 12)
	VoltThemeScript.apply_button_variant(b, variant, 8, 10, 4)
	return b


func _build_ui() -> void:
	if _ui_layer != null and is_instance_valid(_ui_layer):
		_ui_layer.visible = true
		return
	var is_en := _is_en()
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 22
	add_child(_ui_layer)

	# Top toolbar
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 10.0
	top_bar.offset_right = -10.0
	top_bar.offset_top = 8.0
	top_bar.offset_bottom = 60.0
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.04, 0.05, 0.07, 0.92)
	tsb.border_color = VoltThemeScript.YELLOW
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(10)
	tsb.content_margin_left = 10
	tsb.content_margin_right = 10
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 6
	top_bar.add_theme_stylebox_override("panel", tsb)
	_ui_layer.add_child(top_bar)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	top_bar.add_child(h)

	_kind_btn = _mk_btn("TRACK" if edit_kind == "track" else "MISSION", "secondary", 96, 36)
	_kind_btn.pressed.connect(func() -> void:
		set_edit_kind("mission" if edit_kind == "track" else "track")
	)
	h.add_child(_kind_btn)

	_title_edit = LineEdit.new()
	_title_edit.text = title_text
	_title_edit.placeholder_text = "Title..." if is_en else "Назва..."
	_title_edit.custom_minimum_size = Vector2(150, 36)
	h.add_child(_title_edit)

	_palette_opt = OptionButton.new()
	_palette_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_opt.custom_minimum_size = Vector2(180, 36)
	_palette_opt.item_selected.connect(func(i: int) -> void:
		var meta: Variant = _palette_opt.get_item_metadata(i)
		if meta is String:
			select_palette_item(String(meta))
	)
	h.add_child(_palette_opt)
	_rebuild_palette_dropdown()

	var play_btn := _mk_btn("▶ PLAYTEST" if is_en else "▶ ТЕСТ", "primary", 104, 36)
	play_btn.pressed.connect(func() -> void: start_playtest())
	h.add_child(play_btn)

	var save_btn := _mk_btn("SAVE CODE" if is_en else "КОД", "ghost", 92, 36)
	save_btn.pressed.connect(func() -> void: save_current_creation())
	h.add_child(save_btn)

	var close_btn := _mk_btn("✕", "danger", 38, 36)
	close_btn.pressed.connect(close_editor)
	h.add_child(close_btn)

	# Bottom PC + Mobile controls bar
	var bot_bar := PanelContainer.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_left = 10.0
	bot_bar.offset_right = -10.0
	bot_bar.offset_top = -108.0
	bot_bar.offset_bottom = -10.0
	bot_bar.add_theme_stylebox_override("panel", tsb)
	_ui_layer.add_child(bot_bar)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bot_bar.add_child(bv)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	bv.add_child(act_row)

	var place_btn := _mk_btn("+ PLACE" if is_en else "+ ПОСТАВИТИ", "primary", 124, 38)
	place_btn.pressed.connect(func() -> void: place_item())
	act_row.add_child(place_btn)

	var rot_l := _mk_btn("⟲ -15°", "ghost", 72, 38)
	rot_l.pressed.connect(func() -> void:
		placement_yaw_deg = fmod(placement_yaw_deg - 15.0 + 360.0, 360.0)
		_refresh_ui()
	)
	act_row.add_child(rot_l)

	var rot_r := _mk_btn("⟳ +15°", "ghost", 72, 38)
	rot_r.pressed.connect(func() -> void:
		placement_yaw_deg = fmod(placement_yaw_deg + 15.0, 360.0)
		_refresh_ui()
	)
	act_row.add_child(rot_r)

	var alt_up := _mk_btn("ALT +2m", "ghost", 78, 38)
	alt_up.pressed.connect(func() -> void:
		placement_alt_offset = clampf(placement_alt_offset + 2.0, 0.0, 150.0)
		_refresh_ui()
	)
	act_row.add_child(alt_up)

	var alt_dn := _mk_btn("ALT -2m", "ghost", 78, 38)
	alt_dn.pressed.connect(func() -> void:
		placement_alt_offset = clampf(placement_alt_offset - 2.0, 0.0, 150.0)
		_refresh_ui()
	)
	act_row.add_child(alt_dn)

	var undo_btn := _mk_btn("UNDO" if is_en else "НАЗАД", "ghost", 70, 38)
	undo_btn.pressed.connect(undo)
	act_row.add_child(undo_btn)

	var del_btn := _mk_btn("DEL" if is_en else "ВИДАЛ.", "danger", 70, 38)
	del_btn.pressed.connect(remove_last_item)
	act_row.add_child(del_btn)

	# Mobile forward/back camera nudge buttons
	var fwd_btn := _mk_btn("▲", "ghost", 40, 38)
	fwd_btn.button_down.connect(func() -> void: _move_vec_mobile.z = -1.0)
	fwd_btn.button_up.connect(func() -> void: _move_vec_mobile.z = 0.0)
	act_row.add_child(fwd_btn)
	var bwd_btn := _mk_btn("▼", "ghost", 40, 38)
	bwd_btn.button_down.connect(func() -> void: _move_vec_mobile.z = 1.0)
	bwd_btn.button_up.connect(func() -> void: _move_vec_mobile.z = 0.0)
	act_row.add_child(bwd_btn)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 8)
	bv.add_child(info_row)

	_info_lbl = Label.new()
	_info_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_info_lbl.add_theme_font_size_override("font_size", 11)
	_info_lbl.add_theme_color_override("font_color", VoltThemeScript.STONE)
	info_row.add_child(_info_lbl)

	_code_edit = LineEdit.new()
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.placeholder_text = "SH-TRK-... / SH-MSN-..."
	_code_edit.custom_minimum_size = Vector2(200, 30)
	info_row.add_child(_code_edit)

	var imp_btn := _mk_btn("IMPORT" if is_en else "ІМПОРТ", "ghost", 78, 30)
	imp_btn.pressed.connect(func() -> void:
		var r := import_share_code(_code_edit.text)
		if r.get("ok") == true:
			_set_status("IMPORTED ✓" if is_en else "ІМПОРТОВАНО ✓")
		else:
			_set_status(str(r.get("error_en" if is_en else "error_ua", "Invalid code")))
	)
	info_row.add_child(imp_btn)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_override("font", VoltThemeScript.font_mono())
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.42, 0.95, 0.70))
	info_row.add_child(_status_lbl)


func _rebuild_palette_dropdown() -> void:
	if _palette_opt == null or not is_instance_valid(_palette_opt):
		return
	_palette_opt.clear()
	var ids := CodecScript.get_palette_ids_for_kind(edit_kind)
	var is_en := _is_en()
	var sel := 0
	for i in range(ids.size()):
		var pid := ids[i]
		_palette_opt.add_item(CodecScript.get_palette_label(pid, is_en))
		_palette_opt.set_item_metadata(i, pid)
		if pid == selected_palette_id:
			sel = i
	if _palette_opt.item_count > 0:
		_palette_opt.selected = sel


func _set_status(msg: String) -> void:
	if _status_lbl != null and is_instance_valid(_status_lbl):
		_status_lbl.text = msg


func _refresh_ui() -> void:
	if _kind_btn != null and is_instance_valid(_kind_btn):
		var is_en := _is_en()
		_kind_btn.text = ("TRACK" if is_en else "ТРАСА") if edit_kind == "track" else ("MISSION" if is_en else "МІСІЯ")
	if _info_lbl != null and is_instance_valid(_info_lbl):
		_info_lbl.text = "ITEMS %d/%d · YAW %d° · ALT +%.0fm" % [
			placed_items.size(), CodecScript.MAX_ITEMS, int(placement_yaw_deg), placement_alt_offset
		]
