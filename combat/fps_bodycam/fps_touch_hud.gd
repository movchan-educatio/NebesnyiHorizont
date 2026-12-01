class_name FpsTouchHud
extends CanvasLayer

## Mobile touch HUD for the FPS bodycam mode: multi-touch controls, tactical
## overlay, and full per-element / global HUD customization (position, size, alpha).

signal menu_requested()
signal hud_editor_opened()
signal hud_editor_closed()

const HudLayoutManagerScript := preload("res://scripts/util/hud_layout_manager.gd")
const HudEditorToolbarScript := preload("res://scripts/util/hud_editor_toolbar.gd")

const MOUSE_ID: int = -100
const PAD_RADIUS: float = 72.0
const KNOB_RADIUS: float = 28.0
const FIRE_RADIUS: float = 50.0
const ADS_RADIUS: float = 36.0
const RELOAD_SIZE := Vector2(104.0, 38.0)
const MENU_SIZE := Vector2(92.0, 36.0)
const HUD_BTN_SIZE := Vector2(68.0, 36.0)
const JUMP_SIZE := Vector2(92.0, 32.0)
const VEHICLE_SIZE := Vector2(156.0, 38.0)
const STATS_SIZE := Vector2(228.0, 92.0)
const AMMO_SIZE := Vector2(150.0, 46.0)
const PILL_H: float = 34.0
const PILL_GAP: float = 6.0
const HIT_FLASH_TIME: float = 0.22
const BASE_MARGIN: float = 16.0
const TOTAL_WAVES_DEFAULT: int = 5
const TARGET_GROUPS: Array[String] = [
	"air_target", "ground_enemy", "infantry_enemy", "combat_target",
	"enemy_fpv_drone", "shahed", "recon_uav", "heli"
]
const BOX_CLEAR := Color(0.94, 0.36, 0.37, 0.95)
const BOX_COVER := Color(0.94, 0.36, 0.37, 0.45)
const BOX_FRIENDLY := Color(0.32, 0.92, 0.46, 0.95)
const BUTTON_BG := Color(0.067, 0.067, 0.071, 0.78)
const BUTTON_BG_PRESSED := Color(0.30, 0.10, 0.10, 0.85)

var player: Node = null
var level: Node = null

var _overlay: Control = null
var _wave_idx: int = 0
var _total_waves: int = TOTAL_WAVES_DEFAULT
var _remaining: int = 0
var _score: int = 0
var _hp: float = 100.0
var _max_hp: float = 100.0
var _slot: int = 0
var _mag: int = 0
var _reserve: int = 0
var _heat: float = 0.0
var _hit_timer: float = 0.0
var _hit_killed: bool = false
var _lock_target: Node3D = null
var _lock_progress: float = 0.0

# pointer id -> role ("move", "look", "fire", "ads", "reload", "menu", "hud_edit", "weapon", "vehicle", "jump")
var _pointers: Dictionary = {}
var _pad_center: Vector2 = Vector2.ZERO
var _pad_vec: Vector2 = Vector2.ZERO
var _pad_id: int = -1
var _fire_id: int = -1
var _ads_id: int = -1
var _flash_reload: float = 0.0
var _flash_menu: float = 0.0
var _flash_slot: int = -1
var _flash_slot_t: float = 0.0

# HUD customization editor state
var _editing: bool = false
var _preview_mode: bool = false
var _saved_layer: int = 20
var _paused_tree: bool = false
var _saved_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _on_editor_closed: Callable = Callable()
var _selected_id: String = ""
var _drag_id: String = ""
var _drag_pointer: int = -999
var _drag_offset: Vector2 = Vector2.ZERO
var _toolbar: HudEditorToolbar = null


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_on_overlay_draw)
	add_child(_overlay)

	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and not Global.is_connected("hud_layout_changed", Callable(self, "_on_hud_layout_changed")):
		Global.connect("hud_layout_changed", Callable(self, "_on_hud_layout_changed"))
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)

	set_process(true)
	set_process_input(true)


func setup(p_player: Node, p_level: Node) -> void:
	_disconnect_player()
	player = p_player
	level = p_level
	if player == null:
		return
	if player.has_signal("health_changed"):
		player.health_changed.connect(_on_health_changed)
	if player.has_signal("weapon_changed"):
		player.weapon_changed.connect(_on_weapon_changed)
	if player.has_signal("ammo_changed"):
		player.ammo_changed.connect(_on_ammo_changed)
	if player.has_signal("hit_confirmed"):
		player.hit_confirmed.connect(_on_hit_confirmed)
	if player.has_signal("lock_updated"):
		player.lock_updated.connect(_on_lock_updated)
	if player.has_signal("player_died"):
		player.player_died.connect(_on_player_died)
	_hp = float(player.get("health"))
	_max_hp = maxf(1.0, float(player.get("max_health")))
	_slot = int(player.get("current_slot"))
	if player.has_method("_emit_ammo"):
		player.call("_emit_ammo")


func set_wave_info(wave_idx: int, total_waves: int, remaining: int, score: int) -> void:
	_wave_idx = wave_idx
	_total_waves = maxi(1, total_waves)
	_remaining = remaining
	_score = score


func is_editing() -> bool:
	return _editing


func open_hud_editor(on_closed: Callable = Callable()) -> void:
	if _editing:
		return
	_release_all()
	_on_editor_closed = on_closed
	_editing = true
	_drag_id = ""
	_drag_pointer = -999
	_selected_id = ""
	_saved_layer = layer
	layer = 60
	var tree := get_tree()
	if tree != null and not _preview_mode and not tree.paused:
		tree.paused = true
		_paused_tree = true
	else:
		_paused_tree = false
	if DisplayServer.get_name() != "headless":
		_saved_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ensure_toolbar()
	var vp := _vp_size()
	var safe := _insets(vp)
	_toolbar.visible = true
	_toolbar.reset_toolbar_placement()
	_toolbar.refresh_labels()
	_toolbar.sync_state("", true)
	_toolbar.fit_to_viewport(vp, safe)
	if _overlay != null:
		_overlay.queue_redraw()
	hud_editor_opened.emit()


func open_preview_editor(on_closed: Callable = Callable()) -> void:
	_preview_mode = true
	_wave_idx = 1
	_total_waves = 5
	_remaining = 7
	_score = 450
	_hp = 85.0
	_max_hp = 100.0
	_slot = 1
	_mag = 30
	_reserve = 120
	_heat = 0.0
	open_hud_editor(on_closed)


func close_hud_editor() -> void:
	if not _editing:
		return
	_editing = false
	_drag_id = ""
	_drag_pointer = -999
	_selected_id = ""
	if _toolbar != null and is_instance_valid(_toolbar):
		_toolbar.visible = false
	HudLayoutManagerScript.save_and_notify()
	layer = _saved_layer
	var tree := get_tree()
	if _paused_tree and tree != null:
		tree.paused = false
		_paused_tree = false
	if DisplayServer.get_name() != "headless" and not _preview_mode:
		Input.mouse_mode = _saved_mouse_mode
	var cb := _on_editor_closed
	_on_editor_closed = Callable()
	hud_editor_closed.emit()
	if cb.is_valid():
		cb.call()
	if _preview_mode:
		_preview_mode = false
		queue_free()
	elif _overlay != null:
		_overlay.queue_redraw()


func _ensure_toolbar() -> void:
	if _toolbar != null and is_instance_valid(_toolbar):
		return
	_toolbar = HudEditorToolbarScript.new()
	_toolbar.name = "FpsHudEditorToolbar"
	_toolbar.visible = false
	add_child(_toolbar)
	_toolbar.target_mode_changed.connect(_on_toolbar_target_mode_changed)
	_toolbar.scale_changed.connect(_on_toolbar_scale_changed)
	_toolbar.scale_committed.connect(func(): HudLayoutManagerScript.save_and_notify())
	_toolbar.opacity_changed.connect(_on_toolbar_opacity_changed)
	_toolbar.opacity_committed.connect(func(): HudLayoutManagerScript.save_and_notify())
	_toolbar.reset_element_pressed.connect(_on_toolbar_reset_element)
	_toolbar.reset_all_pressed.connect(_on_toolbar_reset_all)
	_toolbar.done_pressed.connect(close_hud_editor)


func _on_toolbar_target_mode_changed(_is_global: bool) -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _on_toolbar_scale_changed(value: float, is_global: bool) -> void:
	if is_global or _selected_id.is_empty():
		HudLayoutManagerScript.set_global_scale(value, false)
	else:
		HudLayoutManagerScript.set_element_scale(_selected_id, value, false)
	if _overlay != null:
		_overlay.queue_redraw()


func _on_toolbar_opacity_changed(value: float, is_global: bool) -> void:
	if is_global or _selected_id.is_empty():
		HudLayoutManagerScript.set_global_opacity(value, false)
	else:
		HudLayoutManagerScript.set_element_opacity(_selected_id, value, false)
	if _overlay != null:
		_overlay.queue_redraw()


func _on_toolbar_reset_element() -> void:
	if _selected_id.is_empty():
		return
	HudLayoutManagerScript.reset_element(_selected_id, true)
	if _toolbar != null:
		_toolbar.sync_state(_selected_id, false)
	if _overlay != null:
		_overlay.queue_redraw()


func _on_toolbar_reset_all() -> void:
	HudLayoutManagerScript.reset_elements(HudLayoutManagerScript.INFANTRY_ELEMENT_IDS, true, true)
	if _toolbar != null:
		_toolbar.sync_state(_selected_id, _selected_id.is_empty() or _toolbar.is_global_mode())
	if _overlay != null:
		_overlay.queue_redraw()


func _on_hud_layout_changed() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _on_viewport_resized() -> void:
	if _editing and _toolbar != null and is_instance_valid(_toolbar):
		var vp := _vp_size()
		_toolbar.fit_to_viewport(vp, _insets(vp))
	if _overlay != null:
		_overlay.queue_redraw()


func _disconnect_player() -> void:
	if player == null or not is_instance_valid(player):
		player = null
		return
	var pairs: Array = [
		["health_changed", _on_health_changed], ["weapon_changed", _on_weapon_changed],
		["ammo_changed", _on_ammo_changed], ["hit_confirmed", _on_hit_confirmed],
		["lock_updated", _on_lock_updated], ["player_died", _on_player_died]]
	for p in pairs:
		if player.has_signal(p[0]) and player.is_connected(p[0], p[1]):
			player.disconnect(p[0], p[1])


func _exit_tree() -> void:
	_disconnect_player()
	_release_all()
	if is_instance_valid(Global) and Global.has_signal("hud_layout_changed") \
			and Global.is_connected("hud_layout_changed", Callable(self, "_on_hud_layout_changed")):
		Global.disconnect("hud_layout_changed", Callable(self, "_on_hud_layout_changed"))


func _on_health_changed(hp: float, max_hp: float) -> void:
	_hp = hp
	_max_hp = maxf(1.0, max_hp)


func _on_weapon_changed(slot: int) -> void:
	_slot = slot


func _on_ammo_changed(mag: int, reserve: int, heat: float) -> void:
	_mag = mag
	_reserve = reserve
	_heat = heat


func _on_hit_confirmed(killed: bool) -> void:
	_hit_timer = HIT_FLASH_TIME
	_hit_killed = killed


func _on_lock_updated(target: Node3D, progress: float) -> void:
	_lock_target = target if is_instance_valid(target) else null
	_lock_progress = progress


func _on_player_died() -> void:
	_release_all()


func _process(delta: float) -> void:
	_hit_timer = maxf(0.0, _hit_timer - delta)
	_flash_reload = maxf(0.0, _flash_reload - delta)
	_flash_menu = maxf(0.0, _flash_menu - delta)
	_flash_slot_t = maxf(0.0, _flash_slot_t - delta)
	if _overlay != null:
		_overlay.queue_redraw()


# ---------------------------------------------------------------- layout

func _vp_size() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var r := vp.get_visible_rect().size
		if r.x > 10.0 and r.y > 10.0:
			return r
	return Vector2(1920.0, 1080.0)


func _insets(vp: Vector2) -> Vector4:
	var n: Vector4 = MenuUI.mobile_notch_insets(vp)
	return Vector4(n.x + BASE_MARGIN, n.y + BASE_MARGIN * 0.6, n.z + BASE_MARGIN, n.w + BASE_MARGIN * 0.6)


func _elem_rect(id: String, base_size: Vector2, default_center: Vector2, vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var eff_s := HudLayoutManagerScript.get_effective_scale(id)
	var vis_sz := base_size * eff_s
	var custom: Variant = HudLayoutManagerScript.get_pos_norm(id)
	var center := Vector2((custom as Vector2).x * vp.x, (custom as Vector2).y * vp.y) if custom is Vector2 else default_center
	center = HudLayoutManagerScript.clamp_center_in_safe_area(center, vis_sz, vp, m)
	return Rect2(center - vis_sz * 0.5, vis_sz)


func _pad_radius() -> float:
	return PAD_RADIUS * HudLayoutManagerScript.get_effective_scale("fps_move_pad")


func _knob_radius() -> float:
	return KNOB_RADIUS * HudLayoutManagerScript.get_effective_scale("fps_move_pad")


func _fire_radius() -> float:
	return FIRE_RADIUS * HudLayoutManagerScript.get_effective_scale("fps_fire")


func _ads_radius() -> float:
	return ADS_RADIUS * HudLayoutManagerScript.get_effective_scale("fps_ads")


func _pad_home(vp: Vector2) -> Vector2:
	var m := _insets(vp)
	var r := _pad_radius()
	var def_c := Vector2(m.x + r + 24.0, vp.y - m.w - r - 12.0)
	return _elem_rect("fps_move_pad", Vector2.ONE * (PAD_RADIUS * 2.0), def_c, vp).get_center()


func _fire_center(vp: Vector2) -> Vector2:
	var m := _insets(vp)
	var r := _fire_radius()
	var def_c := Vector2(vp.x - m.z - r - 18.0, vp.y - m.w - r - 24.0)
	return _elem_rect("fps_fire", Vector2.ONE * (FIRE_RADIUS * 2.0), def_c, vp).get_center()


func _ads_center(vp: Vector2) -> Vector2:
	var f := _fire_center(vp)
	var fr := _fire_radius()
	var ar := _ads_radius()
	var def_c := Vector2(f.x - fr - ar - 14.0, f.y + 18.0)
	return _elem_rect("fps_ads", Vector2.ONE * (ADS_RADIUS * 2.0), def_c, vp).get_center()


func _reload_rect(vp: Vector2) -> Rect2:
	var f := _fire_center(vp)
	var fr := _fire_radius()
	var s := HudLayoutManagerScript.get_effective_scale("fps_reload")
	var sz := RELOAD_SIZE * s
	var def_c := Vector2(f.x, f.y - fr - sz.y * 0.5 - 14.0)
	return _elem_rect("fps_reload", RELOAD_SIZE, def_c, vp)


func _menu_rect(vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_menu")
	var sz := MENU_SIZE * s
	var def_c := Vector2(vp.x - m.z - sz.x * 0.5, m.y + sz.y * 0.5)
	return _elem_rect("fps_menu", MENU_SIZE, def_c, vp)


func _hud_btn_rect(vp: Vector2) -> Rect2:
	var mr := _menu_rect(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_hud_btn")
	var sz := HUD_BTN_SIZE * s
	var def_c := Vector2(mr.position.x - 8.0 - sz.x * 0.5, mr.get_center().y)
	return _elem_rect("fps_hud_btn", HUD_BTN_SIZE, def_c, vp)


func _stats_rect(vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_stats")
	var sz := STATS_SIZE * s
	var def_c := Vector2(m.x + sz.x * 0.5, m.y + sz.y * 0.5)
	return _elem_rect("fps_stats", STATS_SIZE, def_c, vp)


func _ammo_rect(vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var mr := _menu_rect(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_ammo")
	var sz := AMMO_SIZE * s
	var def_c := Vector2(vp.x - m.z - sz.x * 0.5, mr.end.y + 8.0 + sz.y * 0.5)
	return _elem_rect("fps_ammo", AMMO_SIZE, def_c, vp)


func _jump_rect(vp: Vector2) -> Rect2:
	var a := _ads_center(vp)
	var ar := _ads_radius()
	var s := HudLayoutManagerScript.get_effective_scale("fps_jump")
	var sz := JUMP_SIZE * s
	var def_c := Vector2(a.x, a.y - ar - sz.y * 0.5 - 12.0)
	return _elem_rect("fps_jump", JUMP_SIZE, def_c, vp)


func _weapon_labels() -> Array[String]:
	if MenuUI.is_english():
		return ["1 SHOTGUN", "2 RIFLE", "3 MANPADS", "4 ZU-23"]
	return ["1 ДРОБОВИК", "2 АВТОМАТ", "3 ПЗРК", "4 ЗУ-23"]


func _pill_base_width(vp: Vector2) -> float:
	var m := _insets(vp)
	var avail: float = vp.x - m.x - m.z - 2.0 * (PAD_RADIUS * 2.0 + 60.0)
	return clampf((avail - PILL_GAP * 3.0) / 4.0, 70.0, 118.0)


func _weapon_bar_rect(vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var base_w := _pill_base_width(vp) * 4.0 + PILL_GAP * 3.0
	var base_sz := Vector2(base_w, PILL_H)
	var s := HudLayoutManagerScript.get_effective_scale("fps_weapons")
	var vis_sz := base_sz * s
	var def_c := Vector2(vp.x * 0.5, vp.y - m.w - vis_sz.y * 0.5)
	return _elem_rect("fps_weapons", base_sz, def_c, vp)


func _pill_rect(vp: Vector2, i: int) -> Rect2:
	var bar := _weapon_bar_rect(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_weapons")
	var gap := PILL_GAP * s
	var pw := (bar.size.x - gap * 3.0) * 0.25
	return Rect2(Vector2(bar.position.x + float(i) * (pw + gap), bar.position.y), Vector2(pw, bar.size.y))


func _vehicle_rect(vp: Vector2) -> Rect2:
	var m := _insets(vp)
	var bar := _weapon_bar_rect(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_vehicle")
	var sz := VEHICLE_SIZE * s
	var def_c := Vector2(vp.x * 0.5, bar.position.y - 10.0 - sz.y * 0.5)
	if def_c.y < m.y + 80.0:
		def_c.y = vp.y - m.w - sz.y * 0.5 - 48.0
	return _elem_rect("fps_vehicle", VEHICLE_SIZE, def_c, vp)


func _element_rect(id: String, vp: Vector2) -> Rect2:
	match id:
		"fps_move_pad":
			var r := _pad_radius()
			return Rect2(_pad_home(vp) - Vector2.ONE * r, Vector2.ONE * (r * 2.0))
		"fps_fire":
			var r := _fire_radius()
			return Rect2(_fire_center(vp) - Vector2.ONE * r, Vector2.ONE * (r * 2.0))
		"fps_ads":
			var r := _ads_radius()
			return Rect2(_ads_center(vp) - Vector2.ONE * r, Vector2.ONE * (r * 2.0))
		"fps_reload": return _reload_rect(vp)
		"fps_jump": return _jump_rect(vp)
		"fps_weapons": return _weapon_bar_rect(vp)
		"fps_vehicle": return _vehicle_rect(vp)
		"fps_stats": return _stats_rect(vp)
		"fps_ammo": return _ammo_rect(vp)
		"fps_menu": return _menu_rect(vp)
		"fps_hud_btn": return _hud_btn_rect(vp)
	return Rect2()


func _in_vehicle() -> bool:
	return not _preview_mode and player != null and is_instance_valid(player) and bool(player.get("in_vehicle"))


func _nearby_vehicle() -> Node3D:
	if _preview_mode or player == null or not is_instance_valid(player):
		return null
	if player.has_method("nearby_vehicle"):
		return player.call("nearby_vehicle") as Node3D
	return null


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if _editing:
		if _handle_edit_input(event):
			var vp_tree := get_viewport()
			if vp_tree != null:
				vp_tree.set_input_as_handled()
		return
	if player == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_pointer_down(st.index, st.position)
		else:
			_pointer_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_pointer_move(sd.index, sd.position, sd.relative)
	elif event is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down(MOUSE_ID, mb.position)
			else:
				_pointer_up(MOUSE_ID)
	elif event is InputEventMouseMotion and not DisplayServer.is_touchscreen_available():
		if _pointers.has(MOUSE_ID):
			var mm := event as InputEventMouseMotion
			_pointer_move(MOUSE_ID, mm.position, mm.relative)


func _handle_edit_input(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_hud_editor()
			return true
		return false
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _drag_id.is_empty() and _toolbar != null and _toolbar.visible \
					and _toolbar.get_global_rect().has_point(st.position):
				return false
			if not _begin_edit_drag(st.index, st.position):
				_select_edit_item("")
			return true
		if st.index == _drag_pointer:
			_end_edit_drag()
			return true
		return false
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _drag_pointer and not _drag_id.is_empty():
			_move_edit_drag(sd.position)
			return true
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		if mb.pressed:
			if _drag_id.is_empty() and _toolbar != null and _toolbar.visible \
					and _toolbar.get_global_rect().has_point(mb.position):
				return false
			if not _begin_edit_drag(MOUSE_ID, mb.position):
				_select_edit_item("")
			return true
		if _drag_pointer == MOUSE_ID:
			_end_edit_drag()
			return true
		return false
	if event is InputEventMouseMotion and _drag_pointer == MOUSE_ID and not _drag_id.is_empty():
		_move_edit_drag((event as InputEventMouseMotion).position)
		return true
	return false


func _select_edit_item(id: String) -> void:
	_selected_id = id
	if _toolbar != null:
		_toolbar.sync_state(id, id.is_empty())
	if _overlay != null:
		_overlay.queue_redraw()


func _edit_hit_test(pos: Vector2) -> String:
	var vp := _vp_size()
	for id in ["fps_menu", "fps_hud_btn", "fps_ammo", "fps_stats", "fps_vehicle",
			"fps_jump", "fps_reload", "fps_weapons", "fps_ads", "fps_fire", "fps_move_pad"]:
		if id == "fps_move_pad":
			if pos.distance_to(_pad_home(vp)) <= _pad_radius() * 1.25:
				return id
		elif id == "fps_fire":
			if pos.distance_to(_fire_center(vp)) <= _fire_radius() * 1.15:
				return id
		elif id == "fps_ads":
			if pos.distance_to(_ads_center(vp)) <= _ads_radius() * 1.15:
				return id
		elif _element_rect(id, vp).grow(6.0).has_point(pos):
			return id
	return ""


func _begin_edit_drag(pointer: int, pos: Vector2) -> bool:
	if not _drag_id.is_empty():
		return false
	var id := _edit_hit_test(pos)
	if id.is_empty():
		return false
	_drag_id = id
	_drag_pointer = pointer
	_select_edit_item(id)
	var vp := _vp_size()
	_drag_offset = _element_rect(id, vp).get_center() - pos
	_move_edit_drag(pos)
	return true


func _move_edit_drag(pos: Vector2) -> void:
	if _drag_id.is_empty():
		return
	var vp := _vp_size()
	var m := _insets(vp)
	var cur_r := _element_rect(_drag_id, vp)
	var target_center := HudLayoutManagerScript.clamp_center_in_safe_area(
			pos + _drag_offset, cur_r.size, vp, m)
	var norm := Vector2(target_center.x / maxf(vp.x, 1.0), target_center.y / maxf(vp.y, 1.0))
	HudLayoutManagerScript.set_pos_norm(_drag_id, norm, false)
	if _overlay != null:
		_overlay.queue_redraw()


func _end_edit_drag() -> void:
	_drag_id = ""
	_drag_pointer = -999
	_drag_offset = Vector2.ZERO
	HudLayoutManagerScript.save_and_notify()


func _pointer_down(id: int, pos: Vector2) -> void:
	if _pointers.has(id):
		return
	var vp := _vp_size()
	var role := ""
	if _hud_btn_rect(vp).grow(8.0).has_point(pos):
		role = "hud_edit"
		open_hud_editor()
	elif _menu_rect(vp).grow(8.0).has_point(pos):
		role = "menu"
		_flash_menu = 0.15
		_request_menu()
	elif pos.distance_to(_fire_center(vp)) <= _fire_radius() + 12.0 and _fire_id == -1:
		role = "fire"
		_fire_id = id
		player.set("firing", true)
	elif not _in_vehicle() and pos.distance_to(_ads_center(vp)) <= _ads_radius() + 12.0 and _ads_id == -1:
		role = "ads"
		_ads_id = id
		player.set("ads_active", true)
	elif _reload_rect(vp).grow(8.0).has_point(pos) and not _in_vehicle():
		role = "reload"
		_flash_reload = 0.15
		player.request_reload()
	elif (_in_vehicle() or _nearby_vehicle() != null) and _vehicle_rect(vp).grow(8.0).has_point(pos):
		role = "vehicle"
		if player.has_method("toggle_vehicle"):
			player.call("toggle_vehicle")
	elif not _in_vehicle() and _jump_rect(vp).grow(8.0).has_point(pos):
		role = "jump"
		if player.has_method("request_jump"):
			player.call("request_jump")
	elif not _in_vehicle():
		for i in 4:
			if _pill_rect(vp, i).grow(4.0).has_point(pos):
				role = "weapon"
				_flash_slot = i
				_flash_slot_t = 0.15
				player.select_weapon(i)
				break
	if role == "":
		var home := _pad_home(vp)
		var pr := _pad_radius()
		if _pad_id == -1 and pos.x < vp.x * 0.5 and pos.y > vp.y * 0.30 \
				and pos.distance_to(home) <= pr * 1.6:
			role = "move"
			_pad_id = id
			_pad_center = home
			_update_pad(pos)
		elif pos.x >= vp.x * 0.5:
			role = "look"
	if role != "":
		_pointers[id] = role
		get_viewport().set_input_as_handled()


func _pointer_move(id: int, pos: Vector2, rel: Vector2) -> void:
	var role: String = _pointers.get(id, "")
	if role == "move":
		_update_pad(pos)
		get_viewport().set_input_as_handled()
	elif role == "look":
		player.add_touch_look(rel)
		get_viewport().set_input_as_handled()
	elif role != "":
		get_viewport().set_input_as_handled()


func _pointer_up(id: int) -> void:
	var role: String = _pointers.get(id, "")
	if role == "":
		return
	_pointers.erase(id)
	if role == "move":
		_pad_id = -1
		_pad_vec = Vector2.ZERO
		player.set("move_input", Vector2.ZERO)
	elif role == "fire":
		_fire_id = -1
		player.set("firing", false)
	elif role == "ads":
		_ads_id = -1
		player.set("ads_active", false)
	get_viewport().set_input_as_handled()


func _update_pad(pos: Vector2) -> void:
	var pr := maxf(10.0, _pad_radius())
	var d := pos - _pad_center
	var v := d / pr
	if v.length() > 1.0:
		v = v.normalized()
	_pad_vec = v
	player.set("move_input", Vector2(v.x, -v.y))


func _release_all() -> void:
	_pointers.clear()
	_pad_id = -1
	_fire_id = -1
	_ads_id = -1
	_pad_vec = Vector2.ZERO
	if player != null and is_instance_valid(player):
		player.set("move_input", Vector2.ZERO)
		player.set("firing", false)
		player.set("ads_active", false)


func _request_menu() -> void:
	_release_all()
	menu_requested.emit()
	if level == null or not is_instance_valid(level):
		return
	for m in ["open_pause_menu", "exit_to_menu", "request_exit_to_menu", "return_to_menu", "go_to_menu", "_on_menu_pressed"]:
		if level.has_method(m):
			level.call(m)
			return
	if level.has_signal("menu_requested"):
		level.emit_signal("menu_requested")


# ---------------------------------------------------------------- drawing

func _col_a(c: Color, alpha_mult: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * alpha_mult)


func _text(font: Font, pos: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	_overlay.draw_string(font, pos, s, align, width, maxi(8, size), col)


func _centered_text(font: Font, center: Vector2, s: String, size: int, col: Color) -> void:
	var pt := maxi(8, size)
	var sz := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, pt)
	_overlay.draw_string(font, Vector2(center.x - sz.x * 0.5, center.y + font.get_ascent(pt) - sz.y * 0.5), s,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, pt, col)


func _round_rect(rect: Rect2, bg: Color, border: Color, radius: float, bw: float = 2.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(int(bw))
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	_overlay.draw_style_box(sb, rect)


func _circle_button(c: Vector2, r: float, label: String, size: int, border: Color, pressed: bool, alpha_mult: float) -> void:
	var bg := _col_a(BUTTON_BG_PRESSED if pressed else BUTTON_BG, alpha_mult)
	var brd := _col_a(border, alpha_mult)
	var txt_col := _col_a(VoltTheme.TEXT if not pressed else border, alpha_mult)
	_overlay.draw_circle(c, r, bg)
	_overlay.draw_arc(c, r - 1.0, 0.0, TAU, 48, brd, 3.0, true)
	_centered_text(VoltTheme.font_display(), c, label, size, txt_col)


func _on_overlay_draw() -> void:
	if (player == null or not is_instance_valid(player)) and not _preview_mode:
		return
	var vp := _vp_size()
	if _preview_mode:
		_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.04, 0.05, 0.84), true)
	if not _preview_mode and player != null and is_instance_valid(player):
		_draw_targets(vp)
		_draw_manpads(vp)
	_draw_crosshair(vp)
	_draw_stats(vp)
	_draw_controls(vp)
	if _editing:
		_draw_edit_guides(vp)


func _draw_crosshair(vp: Vector2) -> void:
	var c := vp * 0.5
	var g_op := HudLayoutManagerScript.get_global_opacity()
	var col := Color(VoltTheme.STONE, 0.75 * g_op)
	var shadow := Color(0, 0, 0, 0.55 * g_op)
	for off in [Vector2(1, 1), Vector2.ZERO]:
		var k: Color = shadow if off != Vector2.ZERO else col
		_overlay.draw_line(c + off + Vector2(-14, 0), c + off + Vector2(-5, 0), k, 2.0)
		_overlay.draw_line(c + off + Vector2(5, 0), c + off + Vector2(14, 0), k, 2.0)
		_overlay.draw_line(c + off + Vector2(0, -14), c + off + Vector2(0, -5), k, 2.0)
		_overlay.draw_line(c + off + Vector2(0, 5), c + off + Vector2(0, 14), k, 2.0)
	_overlay.draw_circle(c, 1.5, col)
	if _hit_timer > 0.0:
		var a: float = _hit_timer / HIT_FLASH_TIME
		var hc := VoltTheme.DANGER if _hit_killed else VoltTheme.STONE
		hc.a = a
		var w := 3.0 if _hit_killed else 2.0
		var near := 7.0
		var far := 17.0 if _hit_killed else 13.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_overlay.draw_line(c + d * near, c + d * far, hc, w, true)
		if _hit_killed:
			_overlay.draw_arc(c, 20.0, 0.0, TAU, 32, Color(VoltTheme.DANGER, a * 0.6), 2.0, true)


func _target_tag(n: Node) -> String:
	var en := MenuUI.is_english()
	if n.is_in_group("infantry_enemy"):
		return "INFANTRY" if en else "ПІХОТА"
	if n.is_in_group("shahed"):
		return "SHAHED" if en else "ШАХЕД"
	if n.is_in_group("heli"):
		return "HELICOPTER" if en else "ГЕЛІКОПТЕР"
	if n.is_in_group("enemy_fpv_drone"):
		return "FPV"
	if n.is_in_group("recon_uav"):
		return "UAV" if en else "БПЛА"
	if n.is_in_group("ground_enemy") or n.is_in_group("vehicle"):
		var v := str(n.get("variant")).to_lower() if "variant" in n else ""
		if v.contains("mlrs"):
			return "MLRS" if en else "РСЗВ"
		if v.contains("spaag"):
			return "SPAAG" if en else "ЗСУ"
		if v.contains("btr"):
			return "APC" if en else "БТР"
		var k := int(n.get("kind")) if "kind" in n else -1
		if k == 0:
			return "TANK" if en else "ТАНК"
		if k == 3:
			return "IFV" if en else "БМП"
		if k == 1 or k == 4:
			return "APC" if en else "БТР"
		return "ARMOR" if en else "ТЕХНІКА"
	var nm := String(n.name).to_lower()
	if nm.contains("shahed") or nm.contains("geran"):
		return "SHAHED" if en else "ШАХЕД"
	if nm.contains("heli"):
		return "HELICOPTER" if en else "ГЕЛІКОПТЕР"
	if nm.contains("fpv"):
		return "FPV"
	return "UAV" if en else "БПЛА"


func _active_cam() -> Camera3D:
	if player != null and is_instance_valid(player) and player.has_method("get_active_camera"):
		var c := player.call("get_active_camera") as Camera3D
		if c != null:
			return c
	var vc := get_viewport().get_camera_3d()
	return vc if vc != null else (player.get("camera") as Camera3D)


func _draw_targets(vp: Vector2) -> void:
	var cam := _active_cam()
	if cam == null:
		return
	var seen: Dictionary = {}
	var font := VoltTheme.font_mono()
	var origin := cam.global_position
	var en := MenuUI.is_english()
	if not _in_vehicle():
		for fv in get_tree().get_nodes_in_group("friendly_vehicle"):
			var fvn := fv as Node3D
			if fvn == null or not is_instance_valid(fvn) or fvn.get("is_destroyed") == true:
				continue
			var fpos := fvn.global_position + Vector3(0.0, 1.5, 0.0)
			if cam.is_position_behind(fpos):
				continue
			var fsp := cam.unproject_position(fpos)
			if fsp.x < -40.0 or fsp.y < -40.0 or fsp.x > vp.x + 40.0 or fsp.y > vp.y + 40.0:
				continue
			var fd := origin.distance_to(fpos)
			var fhalf := clampf(1600.0 / maxf(fd, 1.0), 18.0, 60.0)
			_draw_brackets(fsp, fhalf, BOX_FRIENDLY)
			var flbl := "%s • %d %s" % ["TIGR 4x4" if en else "ТИГР · ТЕХНІКА", int(round(fd)), "m" if en else "м"]
			var ftw := font.get_string_size(flbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13).x
			var flp := Vector2(fsp.x - ftw * 0.5, fsp.y - fhalf - 8.0)
			_text(font, flp + Vector2(1, 1), flbl, 13, Color(0, 0, 0, 0.7))
			_text(font, flp, flbl, 13, BOX_FRIENDLY)

	for g in TARGET_GROUPS:
		for n in get_tree().get_nodes_in_group(g):
			var t := n as Node3D
			if t == null or not is_instance_valid(t) or t.is_queued_for_deletion() or not t.is_inside_tree():
				continue
			if t.is_in_group("friendly_vehicle") or t.is_in_group("player"):
				continue
			if t.get("dead") == true or t.get("is_destroyed") == true:
				continue
			if seen.has(t.get_instance_id()):
				continue
			seen[t.get_instance_id()] = true
			var pos := t.global_position + (Vector3(0.0, 1.1, 0.0) if t.is_in_group("ground_enemy") else Vector3.ZERO)
			if cam.is_position_behind(pos):
				continue
			var sp := cam.unproject_position(pos)
			if sp.x < -40.0 or sp.y < -40.0 or sp.x > vp.x + 40.0 or sp.y > vp.y + 40.0:
				continue
			var dist := origin.distance_to(pos)
			var half := clampf(1500.0 / maxf(dist, 1.0), 16.0, 64.0)
			var covered := _is_covered(origin, t)
			var col := BOX_COVER if covered else BOX_CLEAR
			_draw_brackets(sp, half, col)
			var label := "%s • %d %s" % [_target_tag(t), int(round(dist)), "m" if en else "м"]
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13).x
			var lp := Vector2(sp.x - tw * 0.5, sp.y - half - 8.0)
			_text(font, lp + Vector2(1, 1), label, 13, Color(0, 0, 0, 0.7))
			_text(font, lp, label, 13, col if not covered else Color(col, 0.8))


func _is_covered(origin: Vector3, t: Node3D) -> bool:
	if player == null or not player.has_method("_has_line_of_sight"):
		return false
	return not bool(player.call("_has_line_of_sight", origin, t))


func _draw_brackets(c: Vector2, half: float, col: Color) -> void:
	var arm := maxf(6.0, half * 0.45)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(sx * half, sy * half)
			_overlay.draw_line(corner, corner + Vector2(-sx * arm, 0), col, 2.0)
			_overlay.draw_line(corner, corner + Vector2(0, -sy * arm), col, 2.0)


func _draw_manpads(vp: Vector2) -> void:
	if int(player.get("current_slot")) != 2:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var c := vp * 0.5
	var tgt: Node3D = _lock_target
	if tgt == null and is_instance_valid(player.get("lock_target")):
		tgt = player.get("lock_target") as Node3D
	var prog: float = clampf(_lock_progress, 0.0, 1.0)
	if tgt != null and cam != null and not cam.is_position_behind(tgt.global_position):
		c = cam.unproject_position(tgt.global_position)
	var r := 46.0
	var locked := prog >= 1.0
	var col: Color = VoltTheme.DANGER if locked else VoltTheme.YELLOW
	_overlay.draw_arc(c, r, 0.0, TAU, 56, Color(col, 0.35), 2.0, true)
	if prog > 0.0:
		var fill := Color(VoltTheme.YELLOW.lerp(VoltTheme.DANGER, prog), 0.95)
		_overlay.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * prog, 56, fill, 5.0, true)
		_overlay.draw_circle(c, r - 6.0, Color(fill, 0.10 + 0.18 * prog))
	for i in 4:
		var a := float(i) * PI * 0.5 + PI * 0.25
		var dir := Vector2.from_angle(a)
		_overlay.draw_line(c + dir * (r + 4.0), c + dir * (r + 14.0), col, 2.0)
	var msg := ""
	if locked:
		msg = "LOCKED — FIRE!" if MenuUI.is_english() else "ЗАХОПЛЕНО — ВОГОНЬ!"
	elif prog > 0.0:
		msg = "%d%%" % int(prog * 100.0)
	if msg != "":
		var f := VoltTheme.font_display()
		var sz := f.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15)
		_text(f, Vector2(c.x - sz.x * 0.5, c.y + r + 28.0), msg, 15, col)


func _draw_stats(vp: Vector2) -> void:
	var en := MenuUI.is_english()
	# Top-left stats panel ("fps_stats")
	var panel := _stats_rect(vp)
	var st_s := HudLayoutManagerScript.get_effective_scale("fps_stats")
	var st_op := HudLayoutManagerScript.get_effective_opacity("fps_stats")
	_round_rect(panel, _col_a(VoltTheme.SURFACE, st_op), _col_a(VoltTheme.BORDER, st_op), 12.0 * st_s, 1.0)
	var bar := Rect2(panel.position + Vector2(12.0, 12.0) * st_s, Vector2(120.0, 10.0) * st_s)
	var frac := clampf(_hp / _max_hp, 0.0, 1.0)
	_round_rect(bar, Color(1, 1, 1, 0.10 * st_op), Color(0, 0, 0, 0), 5.0 * st_s, 0.0)
	if frac > 0.0:
		var hp_col: Color = _col_a(VoltTheme.DANGER if frac < 0.3 else VoltTheme.YELLOW, st_op)
		_round_rect(Rect2(bar.position, Vector2(maxf(8.0 * st_s, bar.size.x * frac), bar.size.y)), hp_col, Color(0, 0, 0, 0), 5.0 * st_s, 0.0)
	_text(VoltTheme.font_mono(), panel.position + Vector2(142.0, 22.0) * st_s, "%d HP" % int(ceil(_hp)),
		int(roundf(14.0 * st_s)), _col_a(VoltTheme.TEXT, st_op))
	var wave_txt := ("WAVE %d/%d" if en else "ХВИЛЯ %d/%d") % [maxi(_wave_idx, 1), _total_waves]
	_text(VoltTheme.font_display(), panel.position + Vector2(12.0, 46.0) * st_s, wave_txt,
		int(roundf(13.0 * st_s)), _col_a(VoltTheme.YELLOW, st_op))
	var thr := ("THREATS %d" if en else "ЗАГРОЗИ %d") % _remaining
	_text(VoltTheme.font_ui_bold(), panel.position + Vector2(12.0, 66.0) * st_s, thr,
		int(roundf(13.0 * st_s)), _col_a(VoltTheme.STONE, st_op))
	_text(VoltTheme.font_mono(), panel.position + Vector2(12.0, 84.0) * st_s,
		("SCORE %d" if en else "РАХУНОК %d") % _score,
		int(roundf(12.0 * st_s)), _col_a(VoltTheme.STONE_DIM, st_op))

	# Top-right MENU button ("fps_menu")
	var mr := _menu_rect(vp)
	var m_s := HudLayoutManagerScript.get_effective_scale("fps_menu")
	var m_op := HudLayoutManagerScript.get_effective_opacity("fps_menu")
	var mp := _flash_menu > 0.0
	_round_rect(mr, _col_a(BUTTON_BG_PRESSED if mp else BUTTON_BG, m_op),
		_col_a(VoltTheme.DANGER if mp else VoltTheme.YELLOW_BORDER, m_op), 18.0 * m_s)
	_centered_text(VoltTheme.font_display(), mr.get_center(), "MENU" if en else "МЕНЮ",
		int(roundf(12.0 * m_s)), _col_a(VoltTheme.TEXT, m_op))

	# Top-right HUD quick-edit button ("fps_hud_btn")
	var hr := _hud_btn_rect(vp)
	var h_s := HudLayoutManagerScript.get_effective_scale("fps_hud_btn")
	var h_op := HudLayoutManagerScript.get_effective_opacity("fps_hud_btn")
	_round_rect(hr, _col_a(BUTTON_BG, h_op), _col_a(VoltTheme.YELLOW if _editing else VoltTheme.BORDER_STRONG, h_op), 16.0 * h_s, 1.5)
	_centered_text(VoltTheme.font_mono(), hr.get_center(), "HUD",
		int(roundf(12.0 * h_s)), _col_a(VoltTheme.YELLOW if _editing else VoltTheme.STONE, h_op))

	# Top-right ammo / heat / vehicle armor panel ("fps_ammo")
	var ammo_rect := _ammo_rect(vp)
	var a_s := HudLayoutManagerScript.get_effective_scale("fps_ammo")
	var a_op := HudLayoutManagerScript.get_effective_opacity("fps_ammo")
	_round_rect(ammo_rect, _col_a(VoltTheme.SURFACE, a_op), _col_a(VoltTheme.BORDER, a_op), 12.0 * a_s, 1.0)
	if _in_vehicle():
		var veh := player.get("active_vehicle") as Node
		var vhp := int(round(float(veh.get("health")))) if veh != null and is_instance_valid(veh) else 0
		_text(VoltTheme.font_ui_bold(), ammo_rect.position + Vector2(10.0, 16.0) * a_s,
				"14.5MM RWS" if en else "ТИГР · 14.5ММ", int(roundf(11.0 * a_s)), _col_a(VoltTheme.YELLOW, a_op))
		_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(10.0, 38.0) * a_s,
				("ARMOR %d" if en else "БРОНЯ %d") % vhp, int(roundf(15.0 * a_s)), _col_a(VoltTheme.GOOD, a_op))
	else:
		var slot := _slot if _preview_mode else int(player.get("current_slot"))
		var names: Array[String] = _weapon_labels()
		var wname: String = names[clampi(slot, 0, 3)].substr(2)
		_text(VoltTheme.font_ui_bold(), ammo_rect.position + Vector2(10.0, 16.0) * a_s,
			wname, int(roundf(11.0 * a_s)), _col_a(VoltTheme.STONE_DIM, a_op))
		if slot == 3:
			var hb := Rect2(ammo_rect.position + Vector2(10.0, 26.0) * a_s, Vector2(130.0, 8.0) * a_s)
			_round_rect(hb, Color(1, 1, 1, 0.10 * a_op), Color(0, 0, 0, 0), 4.0 * a_s, 0.0)
			var hc: Color = _col_a(VoltTheme.DANGER if _heat > 0.75 else VoltTheme.YELLOW, a_op)
			if _heat > 0.0:
				_round_rect(Rect2(hb.position, Vector2(maxf(8.0 * a_s, hb.size.x * clampf(_heat, 0.0, 1.0)), hb.size.y)), hc, Color(0, 0, 0, 0), 4.0 * a_s, 0.0)
			_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(10.0, 43.0) * a_s,
				("HEAT %d%%  %d" if en else "ТЕМП. %d%%  %d") % [int(_heat * 100.0), _mag],
				int(roundf(11.0 * a_s)), _col_a(VoltTheme.TEXT, a_op))
		else:
			_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(10.0, 38.0) * a_s,
				"%d / %d" % [_mag, _reserve], int(roundf(18.0 * a_s)),
				_col_a(VoltTheme.DANGER if _mag == 0 else VoltTheme.TEXT, a_op))


func _draw_controls(vp: Vector2) -> void:
	var en := MenuUI.is_english()
	# Movement pad ("fps_move_pad")
	var home := _pad_home(vp)
	var pc: Vector2 = _pad_center if _pad_id != -1 else home
	var pr := _pad_radius()
	var kr := _knob_radius()
	var pad_op := HudLayoutManagerScript.get_effective_opacity("fps_move_pad")
	_overlay.draw_circle(pc, pr, Color(BUTTON_BG, 0.55 * pad_op))
	_overlay.draw_arc(pc, pr, 0.0, TAU, 56, _col_a(VoltTheme.BORDER_STRONG, pad_op), 2.0, true)
	var knob := pc + _pad_vec * (pr - kr * 0.4)
	_overlay.draw_circle(knob, kr, Color(0.12, 0.12, 0.13, 0.92 * pad_op))
	_overlay.draw_arc(knob, kr, 0.0, TAU, 32, _col_a(VoltTheme.YELLOW if _pad_id != -1 else VoltTheme.YELLOW_BORDER, pad_op), 2.5, true)

	# Fire button ("fps_fire")
	var f_s := HudLayoutManagerScript.get_effective_scale("fps_fire")
	var f_op := HudLayoutManagerScript.get_effective_opacity("fps_fire")
	_circle_button(_fire_center(vp), _fire_radius(), "FIRE" if en else "ВОГОНЬ",
		int(roundf(13.0 * f_s)), VoltTheme.DANGER if _fire_id != -1 else VoltTheme.YELLOW, _fire_id != -1, f_op)

	if not _in_vehicle() or _editing:
		# ADS button ("fps_ads")
		var ads_s := HudLayoutManagerScript.get_effective_scale("fps_ads")
		var ads_op := HudLayoutManagerScript.get_effective_opacity("fps_ads")
		_circle_button(_ads_center(vp), _ads_radius(), "ADS" if en else "ПРИЦІЛ",
			int(roundf(10.0 * ads_s)), VoltTheme.DANGER if _ads_id != -1 else VoltTheme.YELLOW, _ads_id != -1, ads_op)

		# Reload button ("fps_reload")
		var rr := _reload_rect(vp)
		var r_s := HudLayoutManagerScript.get_effective_scale("fps_reload")
		var r_op := HudLayoutManagerScript.get_effective_opacity("fps_reload")
		var rp := _flash_reload > 0.0
		_round_rect(rr, _col_a(BUTTON_BG_PRESSED if rp else BUTTON_BG, r_op),
			_col_a(VoltTheme.DANGER if rp else VoltTheme.YELLOW_BORDER, r_op), 19.0 * r_s)
		_centered_text(VoltTheme.font_display(), rr.get_center(), "RELOAD" if en else "ПЕРЕЗАР.",
			int(roundf(11.0 * r_s)), _col_a(VoltTheme.TEXT, r_op))

		# Jump button ("fps_jump")
		var jr := _jump_rect(vp)
		var j_s := HudLayoutManagerScript.get_effective_scale("fps_jump")
		var j_op := HudLayoutManagerScript.get_effective_opacity("fps_jump")
		_round_rect(jr, _col_a(BUTTON_BG, j_op), _col_a(VoltTheme.BORDER_STRONG, j_op), 16.0 * j_s)
		_centered_text(VoltTheme.font_display(), jr.get_center(), "JUMP" if en else "СТРИБОК",
			int(roundf(10.0 * j_s)), _col_a(VoltTheme.STONE, j_op))

		# Weapon bar ("fps_weapons")
		var labels := _weapon_labels()
		var slot := _slot if _preview_mode else int(player.get("current_slot"))
		var w_s := HudLayoutManagerScript.get_effective_scale("fps_weapons")
		var w_op := HudLayoutManagerScript.get_effective_opacity("fps_weapons")
		for i in 4:
			var r := _pill_rect(vp, i)
			var active := i == slot
			var bg: Color = _col_a(VoltTheme.YELLOW if active else BUTTON_BG, w_op)
			var border: Color = _col_a(VoltTheme.YELLOW if (active or (i == _flash_slot and _flash_slot_t > 0.0)) else VoltTheme.BORDER_STRONG, w_op)
			_round_rect(r, bg, border, r.size.y * 0.5, 1.5)
			_centered_text(VoltTheme.font_ui_bold(), r.get_center(), labels[i],
				int(roundf(12.0 * w_s)), _col_a(VoltTheme.TEXT_DARK if active else VoltTheme.STONE, w_op))

	if _in_vehicle() or _nearby_vehicle() != null or _editing:
		var vr := _vehicle_rect(vp)
		var v_s := HudLayoutManagerScript.get_effective_scale("fps_vehicle")
		var v_op := HudLayoutManagerScript.get_effective_opacity("fps_vehicle")
		var driving := _in_vehicle()
		_round_rect(vr, _col_a(VoltTheme.YELLOW if not driving else BUTTON_BG, v_op),
			_col_a(VoltTheme.YELLOW, v_op), 18.0 * v_s, 2.0)
		var vtxt := ("EXIT [E]" if en else "ВИЙТИ [E]") if driving else ("DRIVE TIGR [E]" if en else "СІСТИ В ТИГР [E]")
		_centered_text(VoltTheme.font_display(), vr.get_center(), vtxt,
			int(roundf(12.0 * v_s)), _col_a(VoltTheme.TEXT if driving else VoltTheme.TEXT_DARK, v_op))


func _draw_edit_guides(vp: Vector2) -> void:
	var font := VoltTheme.font_mono()
	for raw_id in HudLayoutManagerScript.INFANTRY_ELEMENT_IDS:
		var id: String = str(raw_id)
		var r := _element_rect(id, vp)
		var sel: bool = _selected_id == id
		var col := VoltTheme.YELLOW if sel else Color(0.76, 0.96, 0.65, 0.68)
		_overlay.draw_rect(r, col, false, 3.0 if sel else 1.5, true)
		if sel:
			var tag := "%s · %d%% · A%d%%" % [
				HudLayoutManagerScript.get_element_display_name(id),
				int(roundf(HudLayoutManagerScript.get_element_scale(id) * 100.0)),
				int(roundf(HudLayoutManagerScript.get_element_opacity(id) * 100.0)),
			]
			var tpos := Vector2(r.position.x, maxf(18.0, r.position.y - 6.0))
			_overlay.draw_string_outline(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, 4, Color(0.02, 0.04, 0.05, 0.92))
			_overlay.draw_string(font, tpos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, VoltTheme.YELLOW)
