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
const PAD_RADIUS: float = 90.0
const KNOB_RADIUS: float = 35.0
const FIRE_RADIUS: float = 52.0
const ADS_RADIUS: float = 38.0
const LEAN_SIZE := Vector2(54.0, 54.0)
const RELOAD_SIZE := Vector2(72.0, 72.0)
const MENU_SIZE := Vector2(54.0, 42.0)
const HUD_BTN_SIZE := Vector2(54.0, 42.0)
const JUMP_SIZE := Vector2(68.0, 68.0)
const VEHICLE_SIZE := Vector2(168.0, 42.0)
const STATS_SIZE := Vector2(236.0, 92.0)
const AMMO_SIZE := Vector2(164.0, 50.0)
const PILL_H: float = 48.0
const PILL_GAP: float = 7.0
const HIT_FLASH_TIME: float = 0.22
const BASE_MARGIN: float = 16.0
const TOTAL_WAVES_DEFAULT: int = 5
const TARGET_GROUPS: Array[String] = [
	"air_target", "ground_enemy", "infantry_enemy", "combat_target",
	"enemy_fpv_drone", "shahed", "recon_uav", "heli"
]
const BOX_CLEAR := Color(0.94, 0.36, 0.37, 0.95)
const BOX_COVER := Color(0.94, 0.36, 0.37, 0.45)
const BOX_FRIENDLY := Color(0.24, 0.78, 1.0, 0.95)
const BOX_FRIENDLY_GOLD := Color(1.0, 0.84, 0.22, 0.96)
const BUTTON_BG := Color(0.055, 0.062, 0.072, 0.58)
const BUTTON_BG_PRESSED := Color(0.75, 0.24, 0.12, 0.72)
const RING_IDLE := Color(0.92, 0.95, 0.98, 0.34)
const RING_ACTIVE := Color(1.0, 0.78, 0.24, 0.95)
const ICON_IDLE := Color(0.95, 0.97, 0.99, 0.92)
const ICON_ACTIVE := Color(1.0, 0.84, 0.30, 0.98)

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
var _lean_id: int = -1
var _lean_side: int = 0
var _flash_reload: float = 0.0
var _flash_refill: float = 0.0
var _flash_menu: float = 0.0
var _flash_slot: int = -1
var _flash_slot_t: float = 0.0
var _ff_warn_t: float = 0.0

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
var _stylebox_cache: Dictionary = {}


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
	if player.has_signal("friendly_fire_warning"):
		player.friendly_fire_warning.connect(_on_friendly_fire_warning)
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
	_release_all()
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
	_toolbar.scale_context = "infantry"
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
		HudLayoutManagerScript.set_global_scale(value, false, "infantry")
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
	HudLayoutManagerScript.reset_elements(HudLayoutManagerScript.INFANTRY_ELEMENT_IDS, true, true, "infantry")
	_selected_id = ""
	if _toolbar != null:
		_toolbar.sync_state("", true)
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
		["lock_updated", _on_lock_updated], ["friendly_fire_warning", _on_friendly_fire_warning],
		["player_died", _on_player_died]]
	for p in pairs:
		if player.has_signal(p[0]) and player.is_connected(p[0], p[1]):
			player.disconnect(p[0], p[1])


func _exit_tree() -> void:
	_disconnect_player()
	_release_all()
	_stylebox_cache.clear()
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


func _on_friendly_fire_warning() -> void:
	_ff_warn_t = 2.0


func _on_player_died() -> void:
	_release_all()


func _process(delta: float) -> void:
	_hit_timer = maxf(0.0, _hit_timer - delta)
	_flash_reload = maxf(0.0, _flash_reload - delta)
	_flash_refill = maxf(0.0, _flash_refill - delta)
	_flash_menu = maxf(0.0, _flash_menu - delta)
	_flash_slot_t = maxf(0.0, _flash_slot_t - delta)
	_ff_warn_t = maxf(0.0, _ff_warn_t - delta)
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


func _fire_default_center(vp: Vector2) -> Vector2:
	var m := _insets(vp)
	var r := _fire_radius()
	return Vector2(vp.x - m.z - r - 18.0, vp.y - m.w - r - 24.0)


func _fire_center(vp: Vector2) -> Vector2:
	return _elem_rect("fps_fire", Vector2.ONE * (FIRE_RADIUS * 2.0), _fire_default_center(vp), vp).get_center()


func _ads_default_center(vp: Vector2) -> Vector2:
	var f := _fire_default_center(vp)
	var fr := _fire_radius()
	var ar := _ads_radius()
	return Vector2(f.x - fr - ar - 14.0, f.y + 18.0)


func _ads_center(vp: Vector2) -> Vector2:
	return _elem_rect("fps_ads", Vector2.ONE * (ADS_RADIUS * 2.0), _ads_default_center(vp), vp).get_center()


func _lean_rect(vp: Vector2, side: int) -> Rect2:
	var id := "fps_lean_l" if side < 0 else "fps_lean_r"
	var a := _ads_default_center(vp)
	var ar := _ads_radius()
	var s := HudLayoutManagerScript.get_effective_scale(id)
	var sz := LEAN_SIZE * s
	# Side-by-side to the left of the ADS button, both at ADS height: stacking
	# them vertically pushed the lower button off the bottom edge on 16:9.
	var def_c := Vector2(a.x - ar - 10.0 * s - sz.x * 0.5, a.y)
	if side < 0:
		def_c.x -= sz.x + 8.0 * s
	return _elem_rect(id, LEAN_SIZE, def_c, vp)


func _lean_center(vp: Vector2, side: int) -> Vector2:
	return _lean_rect(vp, side).get_center()


func _lean_radius(vp: Vector2, side: int) -> float:
	var r := _lean_rect(vp, side)
	return minf(r.size.x, r.size.y) * 0.5


## Small "+" refill control inside the ammo panel, so it moves/scales with the
## panel and never adds another loose floating button.
func _refill_rect(vp: Vector2) -> Rect2:
	var ar := _ammo_rect(vp)
	var s := HudLayoutManagerScript.get_effective_scale("fps_ammo")
	return Rect2(Vector2(ar.end.x - 58.0 * s, ar.position.y + 8.0 * s),
			Vector2(46.0, 34.0) * s)


func _reload_rect(vp: Vector2) -> Rect2:
	var f := _fire_default_center(vp)
	var fr := _fire_radius()
	var s := HudLayoutManagerScript.get_effective_scale("fps_reload")
	var sz := RELOAD_SIZE * s
	var def_c := Vector2(f.x - fr * 0.28, f.y - fr - sz.y * 0.5 - 16.0)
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
	var def_c := Vector2(mr.position.x - 10.0 - sz.x * 0.5, mr.get_center().y)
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
	var a := _ads_default_center(vp)
	var ar := _ads_radius()
	var s := HudLayoutManagerScript.get_effective_scale("fps_jump")
	var sz := JUMP_SIZE * s
	var def_c := Vector2(a.x - ar * 0.25, a.y - ar - sz.y * 0.5 - 14.0)
	return _elem_rect("fps_jump", JUMP_SIZE, def_c, vp)


func _weapon_labels() -> Array[String]:
	if MenuUI.is_english():
		return ["1 SHOTGUN", "2 RIFLE", "3 MANPADS", "4 ZU-23"]
	return ["1 ДРОБОВИК", "2 АВТОМАТ", "3 ПЗРК", "4 ЗУ-23"]


func _pill_base_width(vp: Vector2) -> float:
	var m := _insets(vp)
	var avail: float = vp.x - m.x - m.z - 2.0 * (PAD_RADIUS * 2.0 + 54.0)
	return clampf((avail - PILL_GAP * 3.0) / 4.0, 76.0, 124.0)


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
	# Gap grows with the size so «СІСТИ В ТИГР» never touches the weapon bar
	# at 150 % (the old fixed 10 px collided once both were scaled).
	var gap := maxf(14.0, 14.0 * s)
	var def_c := Vector2(vp.x * 0.5, bar.position.y - gap - sz.y * 0.5)
	if _in_vehicle():
		# Seated: the on-foot weapon bar is hidden, so ВИЙТИ sits on its line.
		def_c.y = vp.y - m.w - sz.y * 0.5 - 6.0
	elif def_c.y < m.y + 80.0:
		def_c.y = vp.y - m.w - sz.y * 0.5 - 48.0
	var r := _elem_rect("fps_vehicle", VEHICLE_SIZE, def_c, vp)
	if not _in_vehicle() and not HudLayoutManagerScript.has_custom_pos("fps_vehicle") \
			and r.end.y > bar.position.y - 6.0:
		r.position.y = bar.position.y - 6.0 - r.size.y
	return r


## Elements that exist while seated in the TIGR; on-foot controls (weapon
## slots, ADS, reload, jump) are neither drawn nor editable there.
const VEHICLE_EDIT_IDS: Array[String] = [
	"fps_move_pad", "fps_fire", "fps_vehicle", "fps_stats", "fps_ammo", "fps_menu", "fps_hud_btn"]


func _edit_ids() -> Array:
	if _in_vehicle():
		return VEHICLE_EDIT_IDS
	return HudLayoutManagerScript.INFANTRY_ELEMENT_IDS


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
		"fps_lean_l": return _lean_rect(vp, -1)
		"fps_lean_r": return _lean_rect(vp, 1)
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
	if event is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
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
	if event is InputEventMouseMotion and not DisplayServer.is_touchscreen_available() and _drag_pointer == MOUSE_ID and not _drag_id.is_empty():
		_move_edit_drag((event as InputEventMouseMotion).position)
		return true
	return false


func _select_edit_item(id: String) -> void:
	_selected_id = id
	if _toolbar != null:
		_toolbar.sync_state(id, id.is_empty())
	if _overlay != null:
		_overlay.queue_redraw()


func _edit_hit_single(id: String, pos: Vector2, vp: Vector2) -> bool:
	if id == "fps_move_pad":
		return pos.distance_to(_pad_home(vp)) <= _pad_radius() * 1.25
	if id == "fps_fire":
		return pos.distance_to(_fire_center(vp)) <= _fire_radius() * 1.15
	if id == "fps_ads":
		return pos.distance_to(_ads_center(vp)) <= _ads_radius() * 1.15
	return _element_rect(id, vp).grow(6.0).has_point(pos)


func _edit_hit_test(pos: Vector2) -> String:
	var vp := _vp_size()
	if not _selected_id.is_empty() and _edit_hit_single(_selected_id, pos, vp):
		return _selected_id
	for id in ["fps_menu", "fps_hud_btn", "fps_fire", "fps_move_pad", "fps_ads",
			"fps_lean_l", "fps_lean_r",
			"fps_ammo", "fps_stats", "fps_vehicle", "fps_jump", "fps_reload", "fps_weapons"]:
		if not (id in _edit_ids()):
			continue
		if _edit_hit_single(id, pos, vp):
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
	elif not _in_vehicle() and _refill_rect(vp).grow(5.0).has_point(pos):
		role = "refill"
		_flash_refill = 0.22
		if player.has_method("refill_ammo"):
			player.call("refill_ammo")
	elif pos.distance_to(_fire_center(vp)) <= _fire_radius() + 12.0 and _fire_id == -1:
		role = "fire"
		_fire_id = id
		player.set("firing", true)
	elif not _in_vehicle() and pos.distance_to(_ads_center(vp)) <= _ads_radius() + 12.0 and _ads_id == -1:
		role = "ads"
		_ads_id = id
		player.set("ads_active", true)
	elif not _in_vehicle() and _lean_id == -1 \
			and pos.distance_to(_lean_center(vp, -1)) <= _lean_radius(vp, -1) + 9.0:
		role = "lean"
		_lean_id = id
		_lean_side = -1
		player.set("lean_input", -1.0)
	elif not _in_vehicle() and _lean_id == -1 \
			and pos.distance_to(_lean_center(vp, 1)) <= _lean_radius(vp, 1) + 9.0:
		role = "lean"
		_lean_id = id
		_lean_side = 1
		player.set("lean_input", 1.0)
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
	elif role == "lean":
		_lean_id = -1
		_lean_side = 0
		player.set("lean_input", 0.0)
	get_viewport().set_input_as_handled()


func _update_pad(pos: Vector2) -> void:
	var pr := maxf(10.0, _pad_radius())
	var d := pos - _pad_center
	var v := d / pr
	if v.length() > 1.0:
		v = v.normalized()
	_pad_vec = v
	# Screen-space stick: dragging UP gives a negative y, which is "forward" in
	# FpsPlayer's convention (W = -1).  It used to be negated here, so pushing
	# the stick forward walked the soldier backwards (and drove the Tigr in
	# reverse).
	player.set("move_input", Vector2(v.x, v.y))


func _release_all() -> void:
	_pointers.clear()
	_pad_id = -1
	_fire_id = -1
	_ads_id = -1
	_lean_id = -1
	_lean_side = 0
	_pad_vec = Vector2.ZERO
	if player != null and is_instance_valid(player):
		player.set("move_input", Vector2.ZERO)
		player.set("firing", false)
		player.set("ads_active", false)
		player.set("lean_input", 0.0)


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
	var r_i := int(radius)
	var bw_i := int(bw)
	var key := "%d:%d:%d:%d" % [bg.to_rgba32(), border.to_rgba32(), r_i, bw_i]
	var sb: StyleBoxFlat = _stylebox_cache.get(key, null) as StyleBoxFlat
	if sb == null:
		if _stylebox_cache.size() >= 64:
			_stylebox_cache.clear()
		sb = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(bw_i)
		sb.set_corner_radius_all(r_i)
		sb.anti_aliasing = true
		_stylebox_cache[key] = sb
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
		_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.031, 0.035, 0.044, 0.985), true)
		var gcol := Color(0.918, 0.906, 0.875, 0.055)
		var gx := 48.0
		while gx < vp.x:
			_overlay.draw_line(Vector2(gx, 0.0), Vector2(gx, vp.y), gcol, 1.0)
			gx += 48.0
		var gy := 48.0
		while gy < vp.y:
			_overlay.draw_line(Vector2(0.0, gy), Vector2(vp.x, gy), gcol, 1.0)
			gy += 48.0
	if not _preview_mode and player != null and is_instance_valid(player):
		_draw_targets(vp)
		_draw_manpads(vp)
	_draw_crosshair(vp)
	_draw_reload_status(vp)
	_draw_stats(vp)
	_draw_controls(vp)
	if _ff_warn_t > 0.0 and not _preview_mode:
		var en := MenuUI.is_english()
		var msg := "FRIENDLY FIRE — CEASE FIRE!" if en else "ОБЕРЕЖНО: СОЮЗНА ТЕХНІКА!"
		var bw := 320.0
		var bh := 38.0
		var rect := Rect2(vp.x * 0.5 - bw * 0.5, vp.y * 0.16, bw, bh)
		_overlay.draw_rect(rect, Color(0.24, 0.04, 0.04, 0.90), true)
		_overlay.draw_rect(rect, VoltTheme.DANGER, false, 2.0)
		_centered_text(VoltTheme.font_ui_bold(), rect.get_center(), msg, 15, Color(1.0, 0.88, 0.25, 1.0))
	if _editing:
		_draw_edit_guides(vp)


func _draw_reload_status(vp: Vector2) -> void:
	if _in_vehicle() or player == null or not is_instance_valid(player):
		return
	var left := float(player.get("_reload_left")) if "_reload_left" in player else 0.0
	var total := float(player.get("_reload_total")) if "_reload_total" in player else 0.0
	if left <= 0.0 or total <= 0.01:
		return
	var prog := clampf(1.0 - left / total, 0.0, 1.0)
	var en := MenuUI.is_english()
	var label := ("RELOADING %d%%" if en else "ПЕРЕЗАРЯДКА %d%%") % int(roundf(prog * 100.0))
	var c := vp * 0.5 + Vector2(0.0, 58.0)
	var fs := 12
	var tw := VoltTheme.font_mono().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, fs).x
	var p := Vector2(c.x - tw * 0.5, c.y)
	_text(VoltTheme.font_mono(), p + Vector2(1, 1), label, fs, Color(0, 0, 0, 0.72))
	_text(VoltTheme.font_mono(), p, label, fs, RING_ACTIVE)
	var bw := 96.0
	var bar := Rect2(c.x - bw * 0.5, c.y + 6.0, bw, 3.0)
	_overlay.draw_rect(bar, Color(1, 1, 1, 0.16), true)
	_overlay.draw_rect(Rect2(bar.position, Vector2(maxf(2.0, bw * prog), bar.size.y)),
			RING_ACTIVE, true)


func _draw_crosshair(vp: Vector2) -> void:
	var c := vp * 0.5
	var g_op := HudLayoutManagerScript.get_global_opacity()
	var ads_hide := false
	if not _in_vehicle() and player != null and is_instance_valid(player):
		ads_hide = bool(player.get("ads_active"))
	if ads_hide and _hit_timer <= 0.0:
		# The weapon's own collimator dot is the aiming reference while aiming;
		# the 2D HUD crosshair would sit on top of it and make ADS feel broken.
		return
	if not ads_hide:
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
			var fhalf := clampf(1500.0 / maxf(fd, 1.0), 16.0, 48.0)
			_draw_friendly_diamond(fsp, fhalf * 0.78)
			var flbl := "%s • %d %s" % ["ALLY TIGR · ENTER" if en else "ВАШ ТИГР · СІСТИ", int(round(fd)), "m" if en else "м"]
			var ftw := font.get_string_size(flbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13).x
			var flp := Vector2(fsp.x - ftw * 0.5, fsp.y - fhalf * 0.82 - 10.0)
			_text(font, flp + Vector2(1, 1), flbl, 13, Color(0, 0, 0, 0.78))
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


func _draw_friendly_diamond(c: Vector2, half: float) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0.0, -half),
		c + Vector2(half, 0.0),
		c + Vector2(0.0, half),
		c + Vector2(-half, 0.0),
	])
	_overlay.draw_colored_polygon(pts, Color(BOX_FRIENDLY.r, BOX_FRIENDLY.g, BOX_FRIENDLY.b, 0.14))
	for i in range(4):
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		_overlay.draw_line(a, b, BOX_FRIENDLY if i < 2 else BOX_FRIENDLY_GOLD, 2.2, true)
	_overlay.draw_circle(c, 3.0, BOX_FRIENDLY_GOLD)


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

	# Top-right MENU button ("fps_menu") - crisp pause/menu icon badge
	var mr := _menu_rect(vp)
	var m_s := HudLayoutManagerScript.get_effective_scale("fps_menu")
	var m_op := HudLayoutManagerScript.get_effective_opacity("fps_menu")
	var mp := _flash_menu > 0.0
	_round_rect(mr, _col_a(BUTTON_BG_PRESSED if mp else BUTTON_BG, m_op),
		_col_a(VoltTheme.DANGER if mp else RING_IDLE, m_op), 10.0 * m_s, 1.5)
	_draw_menu_icon(mr.get_center(), 13.0 * m_s, _col_a(ICON_IDLE, m_op))

	# Top-right HUD quick-edit button ("fps_hud_btn") - sliders layout icon badge
	var hr := _hud_btn_rect(vp)
	var h_s := HudLayoutManagerScript.get_effective_scale("fps_hud_btn")
	var h_op := HudLayoutManagerScript.get_effective_opacity("fps_hud_btn")
	_round_rect(hr, _col_a(BUTTON_BG, h_op), _col_a(RING_ACTIVE if _editing else RING_IDLE, h_op), 10.0 * h_s, 1.5)
	_draw_hud_edit_icon(hr.get_center(), 13.0 * h_s, _col_a(ICON_ACTIVE if _editing else ICON_IDLE, h_op))

	# Top-right ammo / heat / vehicle armor panel ("fps_ammo")
	var ammo_rect := _ammo_rect(vp)
	var a_s := HudLayoutManagerScript.get_effective_scale("fps_ammo")
	var a_op := HudLayoutManagerScript.get_effective_opacity("fps_ammo")
	_round_rect(ammo_rect, _col_a(BUTTON_BG, a_op), _col_a(RING_IDLE, a_op), 10.0 * a_s, 1.4)
	if _in_vehicle():
		var veh := player.get("active_vehicle") as Node
		var vhp := int(round(float(veh.get("health")))) if veh != null and is_instance_valid(veh) else 0
		_text(VoltTheme.font_ui_bold(), ammo_rect.position + Vector2(10.0, 17.0) * a_s,
				"14.5MM RWS" if en else "ТИГР · 14.5ММ", int(roundf(11.0 * a_s)), _col_a(VoltTheme.YELLOW, a_op))
		_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(10.0, 40.0) * a_s,
				("ARMOR %d" if en else "БРОНЯ %d") % vhp, int(roundf(15.0 * a_s)), _col_a(VoltTheme.GOOD, a_op))
	else:
		var slot := _slot if _preview_mode else int(player.get("current_slot"))
		var names: Array[String] = _weapon_labels()
		var wname: String = names[clampi(slot, 0, 3)].substr(2)
		_text(VoltTheme.font_ui_bold(), ammo_rect.position + Vector2(12.0, 17.0) * a_s,
			wname, int(roundf(11.0 * a_s)), _col_a(VoltTheme.STONE, a_op))
		if slot == 3:
			var hb := Rect2(ammo_rect.position + Vector2(12.0, 26.0) * a_s, Vector2(140.0, 8.0) * a_s)
			_round_rect(hb, Color(1, 1, 1, 0.10 * a_op), Color(0, 0, 0, 0), 4.0 * a_s, 0.0)
			var hc: Color = _col_a(VoltTheme.DANGER if _heat > 0.75 else VoltTheme.YELLOW, a_op)
			if _heat > 0.0:
				_round_rect(Rect2(hb.position, Vector2(maxf(8.0 * a_s, hb.size.x * clampf(_heat, 0.0, 1.0)), hb.size.y)), hc, Color(0, 0, 0, 0), 4.0 * a_s, 0.0)
			_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(12.0, 45.0) * a_s,
				("HEAT %d%% · %d" if en else "НАГРІВ %d%% · %d") % [int(_heat * 100.0), _mag],
				int(roundf(11.0 * a_s)), _col_a(VoltTheme.TEXT, a_op))
		else:
			_text(VoltTheme.font_mono(), ammo_rect.position + Vector2(12.0, 41.0) * a_s,
				"%d / %d" % [_mag, _reserve], int(roundf(19.0 * a_s)),
				_col_a(VoltTheme.DANGER if _mag == 0 else VoltTheme.TEXT, a_op))

		# Compact field-resupply control that lives inside the ammo panel.
		var rr := _refill_rect(vp)
		var r_s := HudLayoutManagerScript.get_effective_scale("fps_ammo")
		var r_flash := _flash_refill > 0.0
		var r_col := VoltTheme.GOOD if r_flash else RING_IDLE
		_round_rect(rr, _col_a(BUTTON_BG_PRESSED if r_flash else BUTTON_BG, a_op),
			_col_a(r_col, a_op), 8.0 * r_s, 1.2)
		var rc := rr.get_center()
		var plus := 7.0 * r_s
		var pl_col := _col_a(VoltTheme.GOOD if r_flash else ICON_IDLE, a_op)
		_overlay.draw_line(rc + Vector2(-plus, 0), rc + Vector2(plus, 0), pl_col, 2.4 * r_s, true)
		_overlay.draw_line(rc + Vector2(0, -plus), rc + Vector2(0, plus), pl_col, 2.4 * r_s, true)


func _draw_tactical_disc(center: Vector2, radius: float, active: bool, alpha_mult: float, accent: Color = RING_ACTIVE) -> void:
	_overlay.draw_circle(center, radius + 2.5, Color(0.0, 0.0, 0.0, 0.24 * alpha_mult))
	var bg := _col_a(BUTTON_BG_PRESSED if active else BUTTON_BG, alpha_mult)
	var rim := _col_a(accent if active else RING_IDLE, alpha_mult)
	_overlay.draw_circle(center, radius, bg)
	_overlay.draw_arc(center, radius - 1.0, 0.0, TAU, 48, rim, 2.4 if active else 1.6, true)


func _draw_bullet_icon(center: Vector2, r: float, col: Color) -> void:
	# Diagonal tactical rifle cartridge (top-left tip -> bottom-right rim).
	var dir := Vector2(-0.7071, -0.7071)
	var perp := Vector2(0.7071, -0.7071)
	var pts := PackedVector2Array([
		center + dir * (r * 1.08),
		center + dir * (r * 0.52) + perp * (r * 0.22),
		center + dir * (r * 0.24) + perp * (r * 0.24),
		center - dir * (r * 0.72) + perp * (r * 0.30),
		center - dir * (r * 0.88) + perp * (r * 0.34),
		center - dir * (r * 0.96) + perp * (r * 0.28),
		center - dir * (r * 0.96) - perp * (r * 0.28),
		center - dir * (r * 0.88) - perp * (r * 0.34),
		center - dir * (r * 0.72) - perp * (r * 0.30),
		center + dir * (r * 0.24) - perp * (r * 0.24),
		center + dir * (r * 0.52) - perp * (r * 0.22),
	])
	_overlay.draw_colored_polygon(pts, col)
	# Subtle extractor groove line.
	_overlay.draw_line(
		center - dir * (r * 0.64) - perp * (r * 0.29),
		center - dir * (r * 0.64) + perp * (r * 0.29),
		Color(0.05, 0.06, 0.07, col.a * 0.85), maxf(1.8, r * 0.10), true)


func _draw_scope_icon(center: Vector2, r: float, col: Color) -> void:
	var outer := r * 0.95
	var inner := r * 0.52
	_overlay.draw_arc(center, outer, 0.0, TAU, 36, col, maxf(1.8, r * 0.12), true)
	_overlay.draw_arc(center, inner, 0.0, TAU, 28, col, maxf(1.4, r * 0.08), true)
	var gap := r * 0.22
	var tip := r * 1.16
	var w := maxf(1.8, r * 0.11)
	_overlay.draw_line(center + Vector2(-tip, 0), center + Vector2(-gap, 0), col, w, true)
	_overlay.draw_line(center + Vector2(gap, 0), center + Vector2(tip, 0), col, w, true)
	_overlay.draw_line(center + Vector2(0, -tip), center + Vector2(0, -gap), col, w, true)
	_overlay.draw_line(center + Vector2(0, gap), center + Vector2(0, tip), col, w, true)
	_overlay.draw_circle(center, maxf(2.0, r * 0.10), col)


func _draw_lean_icon(center: Vector2, r: float, col: Color, side: int) -> void:
	# A simple person leaning against a vertical line: torso + head + support arm.
	var dir := float(signi(side)) if side != 0 else 1.0
	var head_c := center + Vector2(dir * r * 0.16, -r * 0.66)
	_overlay.draw_circle(head_c, maxf(1.8, r * 0.20), col)
	var hip := center + Vector2(-dir * r * 0.30, r * 0.62)
	var shoulder := center + Vector2(dir * r * 0.20, -r * 0.30)
	_overlay.draw_line(hip, shoulder, col, maxf(2.0, r * 0.20), true)
	_overlay.draw_line(hip, hip + Vector2(dir * r * 0.46, r * 0.14),
		col, maxf(2.0, r * 0.17), true)
	_overlay.draw_line(shoulder, shoulder + Vector2(dir * r * 0.48, -r * 0.06),
		col, maxf(1.6, r * 0.13), true)
	# Contact surface the soldier is leaning on.
	var wall_x := center.x + dir * r * 0.80
	_overlay.draw_line(Vector2(wall_x, center.y - r * 0.80),
		Vector2(wall_x, center.y + r * 0.80), col, maxf(1.6, r * 0.11), true)


func _draw_reload_icon(center: Vector2, r: float, col: Color) -> void:
	var arc_r := r * 0.78
	var w := maxf(2.0, r * 0.14)
	_overlay.draw_arc(center, arc_r, -2.55, -0.35, 22, col, w, true)
	_overlay.draw_arc(center, arc_r, 0.58, 2.78, 22, col, w, true)
	# Upper-right arrowhead
	var p1 := center + Vector2.from_angle(-0.32) * arc_r
	_overlay.draw_colored_polygon(PackedVector2Array([
		p1 + Vector2(r * 0.12, r * 0.18),
		p1 - Vector2(r * 0.24, r * 0.10),
		p1 + Vector2(r * 0.18, -r * 0.22),
	]), col)
	# Lower-left arrowhead
	var p2 := center + Vector2.from_angle(2.82) * arc_r
	_overlay.draw_colored_polygon(PackedVector2Array([
		p2 - Vector2(r * 0.12, r * 0.18),
		p2 + Vector2(r * 0.24, r * 0.10),
		p2 - Vector2(r * 0.18, -r * 0.22),
	]), col)
	# Small vertical cartridge inside loop
	var bh := r * 0.48
	var bw := r * 0.16
	_overlay.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -bh),
		center + Vector2(bw, -bh * 0.35),
		center + Vector2(bw, bh * 0.75),
		center + Vector2(-bw, bh * 0.75),
		center + Vector2(-bw, -bh * 0.35),
	]), col)


func _draw_jump_icon(center: Vector2, r: float, col: Color) -> void:
	var w := maxf(2.0, r * 0.16)
	# Head
	_overlay.draw_circle(center + Vector2(r * 0.08, -r * 0.58), r * 0.19, col)
	# Torso + raised vaulting limbs
	var hip := center + Vector2(-r * 0.05, r * 0.04)
	var chest := center + Vector2(r * 0.06, -r * 0.34)
	_overlay.draw_line(chest, hip, col, w * 1.25, true)
	# Leading knee up + trailing leg kicking back
	_overlay.draw_line(hip, center + Vector2(r * 0.44, r * 0.06), col, w, true)
	_overlay.draw_line(center + Vector2(r * 0.44, r * 0.06), center + Vector2(r * 0.36, r * 0.54), col, w, true)
	_overlay.draw_line(hip, center + Vector2(-r * 0.38, r * 0.36), col, w, true)
	_overlay.draw_line(center + Vector2(-r * 0.38, r * 0.36), center + Vector2(-r * 0.62, r * 0.62), col, w, true)
	# Arms forward/up
	_overlay.draw_line(chest, center + Vector2(r * 0.52, -r * 0.52), col, w * 0.9, true)
	_overlay.draw_line(chest, center + Vector2(-r * 0.42, -r * 0.12), col, w * 0.9, true)
	# Ground vault line cue
	_overlay.draw_line(center + Vector2(-r * 0.72, r * 0.76), center + Vector2(r * 0.68, r * 0.76), Color(col.r, col.g, col.b, col.a * 0.45), maxf(1.5, w * 0.6), true)


func _draw_sprint_icon(center: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.6, r * 0.18)
	_overlay.draw_circle(center + Vector2(r * 0.25, -r * 0.60), r * 0.20, col)
	var chest := center + Vector2(r * 0.14, -r * 0.32)
	var hip := center + Vector2(-r * 0.08, r * 0.08)
	_overlay.draw_line(chest, hip, col, w * 1.15, true)
	_overlay.draw_line(hip, center + Vector2(r * 0.45, r * 0.20), col, w, true)
	_overlay.draw_line(center + Vector2(r * 0.45, r * 0.20), center + Vector2(r * 0.26, r * 0.65), col, w, true)
	_overlay.draw_line(hip, center + Vector2(-r * 0.48, r * 0.46), col, w, true)
	_overlay.draw_line(chest, center + Vector2(r * 0.56, -r * 0.18), col, w * 0.85, true)
	_overlay.draw_line(chest, center + Vector2(-r * 0.36, -r * 0.28), col, w * 0.85, true)


func _draw_steering_wheel_icon(center: Vector2, r: float, col: Color) -> void:
	_overlay.draw_arc(center, r * 0.88, 0.0, TAU, 28, col, maxf(1.8, r * 0.18), true)
	_overlay.draw_circle(center, r * 0.20, col)
	_overlay.draw_line(center + Vector2(-r * 0.78, 0.0), center + Vector2(r * 0.78, 0.0), col, maxf(1.6, r * 0.16), true)
	_overlay.draw_line(center, center + Vector2(0.0, r * 0.82), col, maxf(1.6, r * 0.16), true)


func _draw_menu_icon(center: Vector2, r: float, col: Color) -> void:
	var hw := r * 0.78
	var h := r * 0.50
	var w := maxf(2.0, r * 0.16)
	_overlay.draw_line(center + Vector2(-hw, -h), center + Vector2(hw, -h), col, w, true)
	_overlay.draw_line(center + Vector2(-hw, 0.0), center + Vector2(hw, 0.0), col, w, true)
	_overlay.draw_line(center + Vector2(-hw, h), center + Vector2(hw, h), col, w, true)


func _draw_hud_edit_icon(center: Vector2, r: float, col: Color) -> void:
	var hw := r * 0.78
	var h := r * 0.52
	var w := maxf(1.6, r * 0.13)
	for row_idx in 3:
		var y := (-1.0 + float(row_idx)) * h
		var kx := -hw * 0.35 if row_idx == 1 else hw * 0.30
		_overlay.draw_line(center + Vector2(-hw, y), center + Vector2(hw, y), col, w, true)
		_overlay.draw_circle(center + Vector2(kx, y), r * 0.19, col)


func _draw_weapon_silhouette(rect: Rect2, slot_idx: int, col: Color) -> void:
	var c := Vector2(rect.position.x + rect.size.x * 0.52, rect.position.y + rect.size.y * 0.44)
	var hw := minf(rect.size.x * 0.34, 34.0)
	var hh := minf(rect.size.y * 0.22, 11.0)
	match slot_idx:
		0: # 12G Tactical Shotgun
			_overlay.draw_line(c + Vector2(-hw * 0.95, hh * 0.2), c + Vector2(hw * 0.95, -hh * 0.25), col, maxf(2.2, hh * 0.28), true)
			_overlay.draw_rect(Rect2(c + Vector2(-hw * 0.35, -hh * 0.25), Vector2(hw * 0.82, hh * 0.48)), col, true)
			_overlay.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-hw * 0.35, -hh * 0.18),
				c + Vector2(-hw * 0.95, hh * 0.10),
				c + Vector2(-hw * 0.95, hh * 0.62),
				c + Vector2(-hw * 0.32, hh * 0.26),
			]), col)
		1: # Assault Rifle
			_overlay.draw_line(c + Vector2(-hw * 0.95, 0.0), c + Vector2(hw * 0.96, -hh * 0.10), col, maxf(2.0, hh * 0.25), true)
			_overlay.draw_rect(Rect2(c + Vector2(-hw * 0.40, -hh * 0.28), Vector2(hw * 0.88, hh * 0.44)), col, true)
			# Curved magazine
			_overlay.draw_line(c + Vector2(hw * 0.10, hh * 0.15), c + Vector2(hw * 0.24, hh * 0.85), col, maxf(2.4, hh * 0.32), true)
			# Optic
			_overlay.draw_rect(Rect2(c + Vector2(-hw * 0.10, -hh * 0.58), Vector2(hw * 0.30, hh * 0.28)), col, true)
		2: # MANPADS Launcher tube
			_overlay.draw_rect(Rect2(c + Vector2(-hw * 0.92, -hh * 0.36), Vector2(hw * 1.84, hh * 0.60)), col, true)
			_overlay.draw_rect(Rect2(c + Vector2(hw * 0.08, hh * 0.20), Vector2(hw * 0.34, hh * 0.56)), col, true)
		_: # ZU-23 Twin Autocannon
			_overlay.draw_line(c + Vector2(-hw * 0.50, -hh * 0.32), c + Vector2(hw * 0.95, -hh * 0.32), col, maxf(1.8, hh * 0.22), true)
			_overlay.draw_line(c + Vector2(-hw * 0.50, hh * 0.12), c + Vector2(hw * 0.95, hh * 0.12), col, maxf(1.8, hh * 0.22), true)
			_overlay.draw_rect(Rect2(c + Vector2(-hw * 0.85, -hh * 0.42), Vector2(hw * 0.68, hh * 0.78)), col, true)


func _draw_controls(vp: Vector2) -> void:
	var en := MenuUI.is_english()
	# Movement pad ("fps_move_pad") with Arena-Breakout style sprint lock track
	var home := _pad_home(vp)
	var pc: Vector2 = _pad_center if _pad_id != -1 else home
	var pr := _pad_radius()
	var kr := _knob_radius()
	var pad_op := HudLayoutManagerScript.get_effective_opacity("fps_move_pad")
	var pad_active := _pad_id != -1
	var sprinting := pad_active and _pad_vec.y < -0.78
	_overlay.draw_circle(pc, pr, Color(0.05, 0.055, 0.065, 0.40 * pad_op))
	_overlay.draw_arc(pc, pr, 0.0, TAU, 56, _col_a(RING_ACTIVE if sprinting else RING_IDLE, pad_op), 1.8, true)
	# Subtle 4-way crosshair ticks
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_overlay.draw_line(pc + dir * (pr - 7.0), pc + dir * pr, _col_a(RING_IDLE, pad_op), 1.6, true)
	# Sprint lock guide track above joystick
	var sprint_pt := pc + Vector2(0.0, -pr * 1.18)
	var sprint_r := clampf(pr * 0.19, 14.0, 24.0)
	_overlay.draw_line(pc + Vector2(0.0, -pr), sprint_pt + Vector2(0.0, sprint_r),
			_col_a(RING_ACTIVE if sprinting else RING_IDLE, pad_op * 0.7), 1.5, true)
	_overlay.draw_circle(sprint_pt, sprint_r, _col_a(BUTTON_BG_PRESSED if sprinting else BUTTON_BG, pad_op))
	_overlay.draw_arc(sprint_pt, sprint_r, 0.0, TAU, 24, _col_a(RING_ACTIVE if sprinting else RING_IDLE, pad_op), 1.6, true)
	_draw_sprint_icon(sprint_pt, sprint_r * 0.65, _col_a(ICON_ACTIVE if sprinting else ICON_IDLE, pad_op))
	var knob := pc + _pad_vec * (pr - kr * 0.42)
	_overlay.draw_circle(knob, kr, Color(0.75, 0.78, 0.82, 0.36 * pad_op))
	_overlay.draw_arc(knob, kr, 0.0, TAU, 32, _col_a(RING_ACTIVE if pad_active else ICON_IDLE, pad_op * 0.85), 2.0, true)

	# Fire button ("fps_fire") - iconic diagonal bullet silhouette
	var f_c := _fire_center(vp)
	var f_r := _fire_radius()
	var f_op := HudLayoutManagerScript.get_effective_opacity("fps_fire")
	var f_on := _fire_id != -1
	_draw_tactical_disc(f_c, f_r, f_on, f_op, VoltTheme.DANGER)
	_draw_bullet_icon(f_c, f_r * 0.56, _col_a(ICON_ACTIVE if f_on else ICON_IDLE, f_op))

	if not _in_vehicle():
		# ADS button ("fps_ads") - optical crosshair scope icon
		var ads_c := _ads_center(vp)
		var ads_r := _ads_radius()
		var ads_op := HudLayoutManagerScript.get_effective_opacity("fps_ads")
		var ads_on := _ads_id != -1
		_draw_tactical_disc(ads_c, ads_r, ads_on, ads_op, RING_ACTIVE)
		_draw_scope_icon(ads_c, ads_r * 0.54, _col_a(ICON_ACTIVE if ads_on else ICON_IDLE, ads_op))

		# Lean buttons ("fps_lean_l" / "fps_lean_r") - hold to peek around cover.
		for side: int in [-1, 1]:
			var lid := "fps_lean_l" if side < 0 else "fps_lean_r"
			var lc := _lean_center(vp, side)
			var lr := _lean_radius(vp, side)
			var l_op := HudLayoutManagerScript.get_effective_opacity(lid)
			var l_on: bool = _lean_id != -1 and _lean_side == side
			_draw_tactical_disc(lc, lr, l_on, l_op, RING_ACTIVE)
			_draw_lean_icon(lc, lr * 0.58,
					_col_a(ICON_ACTIVE if l_on else ICON_IDLE, l_op), side)

		# Reload button ("fps_reload") - circular curved arrows icon + reload progress arc
		var rr := _reload_rect(vp)
		var r_c := rr.get_center()
		var r_rad := minf(rr.size.x, rr.size.y) * 0.5
		var r_op := HudLayoutManagerScript.get_effective_opacity("fps_reload")
		var rp := _flash_reload > 0.0
		_draw_tactical_disc(r_c, r_rad, rp, r_op, RING_ACTIVE)
		var reload_left := float(player.get("_reload_left")) if (player != null and is_instance_valid(player) and "_reload_left" in player) else 0.0
		var reload_tot := float(player.get("_reload_total")) if (player != null and is_instance_valid(player) and "_reload_total" in player) else 1.0
		if reload_left > 0.0 and reload_tot > 0.01:
			var r_prog := clampf(1.0 - reload_left / reload_tot, 0.0, 1.0)
			_overlay.draw_arc(r_c, r_rad - 2.0, -PI * 0.5, -PI * 0.5 + TAU * r_prog, 36, _col_a(RING_ACTIVE, r_op), 3.5, true)
		_draw_reload_icon(r_c, r_rad * 0.56, _col_a(ICON_ACTIVE if rp else ICON_IDLE, r_op))

		# Jump button ("fps_jump") - tactical vaulting/jumping soldier silhouette
		var jr := _jump_rect(vp)
		var j_c := jr.get_center()
		var j_rad := minf(jr.size.x, jr.size.y) * 0.5
		var j_op := HudLayoutManagerScript.get_effective_opacity("fps_jump")
		_draw_tactical_disc(j_c, j_rad, false, j_op, RING_ACTIVE)
		_draw_jump_icon(j_c, j_rad * 0.56, _col_a(ICON_IDLE, j_op))

		# Weapon bar ("fps_weapons") - sleek translucent weapon silhouette cards
		var short_names: Array = ["SHOTGUN", "AK-74", "MANPADS", "ZU-23"] if en else ["ДРОБОВИК", "АВТОМАТ", "ПЗРК", "ЗУ-23"]
		var slot: int = _slot if _preview_mode else int(player.get("current_slot"))
		var w_s := HudLayoutManagerScript.get_effective_scale("fps_weapons")
		var w_op := HudLayoutManagerScript.get_effective_opacity("fps_weapons")
		for i in 4:
			var r := _pill_rect(vp, i)
			var active: bool = i == slot
			var flash_on: bool = i == _flash_slot and _flash_slot_t > 0.0
			var bg: Color = _col_a(Color(0.14, 0.13, 0.08, 0.78) if active else BUTTON_BG, w_op)
			var border: Color = _col_a(RING_ACTIVE if (active or flash_on) else RING_IDLE, w_op)
			_round_rect(r, bg, border, 9.0 * w_s, 1.8 if active else 1.2)
			if active:
				_overlay.draw_line(
					Vector2(r.position.x + 8.0 * w_s, r.end.y - 2.0),
					Vector2(r.end.x - 8.0 * w_s, r.end.y - 2.0),
					_col_a(RING_ACTIVE, w_op), 2.5, true)
			var ico_col: Color = _col_a(ICON_ACTIVE if active else ICON_IDLE, w_op)
			_draw_weapon_silhouette(r, i, ico_col)
			_text(VoltTheme.font_mono(), r.position + Vector2(6.0, 12.0) * w_s, "%d" % [i + 1],
					int(roundf(10.0 * w_s)), _col_a(RING_ACTIVE if active else VoltTheme.STONE_DIM, w_op))
			var lbl_sz: int = int(roundf(9.5 * w_s))
			var wtxt: String = str(short_names[i])
			var t_w: float = VoltTheme.font_ui_bold().get_string_size(wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl_sz).x
			_text(VoltTheme.font_ui_bold(), Vector2(r.get_center().x - t_w * 0.5, r.end.y - 5.0 * w_s),
					wtxt, lbl_sz, ico_col)

	if _in_vehicle() or _nearby_vehicle() != null or _editing:
		var vr := _vehicle_rect(vp)
		var v_s := HudLayoutManagerScript.get_effective_scale("fps_vehicle")
		var v_op := HudLayoutManagerScript.get_effective_opacity("fps_vehicle")
		var driving := _in_vehicle()
		var bg_v := Color(0.16, 0.14, 0.06, 0.80) if not driving else BUTTON_BG
		_round_rect(vr, _col_a(bg_v, v_op), _col_a(RING_ACTIVE, v_op), 12.0 * v_s, 1.8)
		var ico_c := Vector2(vr.position.x + 22.0 * v_s, vr.get_center().y)
		_draw_steering_wheel_icon(ico_c, 11.5 * v_s, _col_a(ICON_ACTIVE, v_op))
		var vtxt := ("EXIT" if en else "ВИЙТИ") if driving else ("DRIVE TIGR" if en else "СІСТИ В ТИГР")
		var fsize := int(roundf(12.0 * v_s))
		var tpos := Vector2(vr.position.x + 40.0 * v_s, vr.get_center().y + VoltTheme.font_display().get_ascent(fsize) * 0.35)
		_text(VoltTheme.font_display(), tpos, vtxt, fsize, _col_a(ICON_ACTIVE if not driving else ICON_IDLE, v_op))


func _draw_edit_guides(vp: Vector2) -> void:
	var font := VoltTheme.font_mono()
	for raw_id in _edit_ids():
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
