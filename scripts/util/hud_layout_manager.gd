class_name HudLayoutManager
extends RefCounted

## Unified persistence & geometry helper for game-wide HUD customization
## (FPV flight HUD, touch sticks/buttons, CombatHUD, and Infantry/AA/Vehicle HUD).

const MIN_GLOBAL_SCALE := 0.65
const MAX_GLOBAL_SCALE := 1.50
const MIN_ELEM_SCALE := 0.55
const MAX_ELEM_SCALE := 1.80
const MIN_OPACITY := 0.15
const MAX_OPACITY := 1.00

const TOUCH_LEGACY_KEYS := [
	"left", "right", "menu", "drone", "options",
	"arm", "drop", "drop_right", "fire", "drop_cam", "drop_zoom"
]

const FPV_ELEMENT_IDS: Array[String] = [
	"left", "right", "menu", "drone", "options",
	"arm", "drop", "drop_right", "fire", "drop_cam", "drop_zoom",
	"fpv_telem_left", "fpv_mission", "fpv_telem_right",
	"fpv_top_banner", "fpv_wind", "fpv_radio", "fpv_combat_stats"
]

const INFANTRY_ELEMENT_IDS: Array[String] = [
	"fps_move_pad", "fps_fire", "fps_ads", "fps_reload", "fps_jump",
	"fps_lean_l", "fps_lean_r",
	"fps_weapons", "fps_vehicle", "fps_stats", "fps_ammo", "fps_menu", "fps_hud_btn"
]


static func _global() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Global")
	return null


static func ensure_store() -> Dictionary:
	var g := _global()
	if g == null or not (g.get("menu_settings") is Dictionary):
		return {"global_scale": 1.0, "global_opacity": 1.0, "elements": {}}
	var ms: Dictionary = g.get("menu_settings")
	var raw_store: Variant = ms.get("hud_custom_layout", {})
	var store: Dictionary = raw_store if raw_store is Dictionary else {}
	if not store.has("global_scale"):
		var legacy_scale := clampf(float(ms.get("touch_layout_scale", 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
		store["global_scale"] = legacy_scale
	else:
		store["global_scale"] = clampf(float(store["global_scale"]), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	if not store.has("global_opacity"):
		store["global_opacity"] = 1.0
	else:
		store["global_opacity"] = clampf(float(store["global_opacity"]), MIN_OPACITY, MAX_OPACITY)
	if not (store.get("elements", null) is Dictionary):
		store["elements"] = {}
	# Build 119: FPV and infantry HUDs used ONE global size, so 150 % chosen in
	# the infantry editor made the drone sticks gigantic.  Split once: infantry
	# inherits the old value, FPV keeps it only if it was a sane size.
	if not store.has("infantry_global_scale"):
		var old_g := clampf(float(store.get("global_scale", 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
		store["infantry_global_scale"] = old_g
		if old_g > 1.2:
			store["global_scale"] = 1.0
			ms["touch_layout_scale"] = 1.0
	else:
		store["infantry_global_scale"] = clampf(float(store["infantry_global_scale"]),
				MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	var elements: Dictionary = store["elements"]
	# Migrate legacy touch_layout_positions into unified store without overwriting newer edits.
	var legacy_pos: Variant = ms.get("touch_layout_positions", {})
	if legacy_pos is Dictionary:
		for k in (legacy_pos as Dictionary).keys():
			var key := str(k)
			var val: Variant = (legacy_pos as Dictionary)[k]
			if val is Vector2 and not elements.has(key):
				var v2 := val as Vector2
				if is_finite(v2.x) and is_finite(v2.y):
					elements[key] = {
						"pos": Vector2(clampf(v2.x, 0.0, 1.0), clampf(v2.y, 0.0, 1.0)),
						"scale": 1.0,
						"opacity": 1.0,
					}
	ms["hud_custom_layout"] = store
	return store


static func _elem_entry(id: String, create: bool = false) -> Dictionary:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	var raw: Variant = elements.get(id, null)
	if raw is Dictionary:
		return raw as Dictionary
	if not create:
		return {}
	var entry := {"scale": 1.0, "opacity": 1.0}
	elements[id] = entry
	return entry


static func _cleanup_elem_if_default(id: String) -> void:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	if not elements.has(id):
		return
	var entry: Variant = elements[id]
	if not (entry is Dictionary):
		elements.erase(id)
		return
	var d := entry as Dictionary
	var has_pos := d.get("pos", null) is Vector2
	var sc := float(d.get("scale", 1.0))
	var op := float(d.get("opacity", 1.0))
	if not has_pos and absf(sc - 1.0) < 0.005 and absf(op - 1.0) < 0.005:
		elements.erase(id)


static func context_for_id(id: String) -> String:
	return "infantry" if id in INFANTRY_ELEMENT_IDS or id.begins_with("fps_") else "fpv"


static func _scale_key(ctx: String) -> String:
	return "infantry_global_scale" if ctx == "infantry" else "global_scale"


static func get_global_scale(ctx: String = "fpv") -> float:
	var store := ensure_store()
	return clampf(float(store.get(_scale_key(ctx), 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)


static func set_global_scale(val: float, save: bool = true, ctx: String = "fpv") -> void:
	var store := ensure_store()
	var clamped := clampf(val, MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	store[_scale_key(ctx)] = clamped
	var g := _global()
	if ctx != "infantry" and g != null and g.get("menu_settings") is Dictionary:
		(g.get("menu_settings") as Dictionary)["touch_layout_scale"] = clampf(clamped, 0.7, 1.4)
	if save:
		save_and_notify()
	elif g != null and g.has_signal("hud_layout_changed"):
		g.emit_signal("hud_layout_changed")


static func get_global_opacity() -> float:
	var store := ensure_store()
	return clampf(float(store.get("global_opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)


static func set_global_opacity(val: float, save: bool = true) -> void:
	var store := ensure_store()
	store["global_opacity"] = clampf(val, MIN_OPACITY, MAX_OPACITY)
	if save:
		save_and_notify()
	else:
		var g := _global()
		if g != null and g.has_signal("hud_layout_changed"):
			g.emit_signal("hud_layout_changed")


static func has_custom_pos(id: String) -> bool:
	var entry := _elem_entry(id, false)
	var pos: Variant = entry.get("pos", null)
	if pos is Vector2:
		var v := pos as Vector2
		return is_finite(v.x) and is_finite(v.y)
	return false


static func get_pos_norm(id: String) -> Variant:
	var entry := _elem_entry(id, false)
	var pos: Variant = entry.get("pos", null)
	if pos is Vector2:
		var v := pos as Vector2
		if is_finite(v.x) and is_finite(v.y):
			return Vector2(clampf(v.x, 0.0, 1.0), clampf(v.y, 0.0, 1.0))
	return null


static func set_pos_norm(id: String, norm_pos: Vector2, save: bool = false) -> void:
	var clean := Vector2(clampf(norm_pos.x, 0.0, 1.0), clampf(norm_pos.y, 0.0, 1.0))
	var entry := _elem_entry(id, true)
	entry["pos"] = clean
	if id in TOUCH_LEGACY_KEYS:
		var g := _global()
		if g != null and g.get("menu_settings") is Dictionary:
			var ms: Dictionary = g.get("menu_settings")
			var lp: Variant = ms.get("touch_layout_positions", {})
			if not (lp is Dictionary):
				lp = {}
				ms["touch_layout_positions"] = lp
			(lp as Dictionary)[id] = clean
	if save:
		save_and_notify()


static func get_element_scale(id: String) -> float:
	var entry := _elem_entry(id, false)
	return clampf(float(entry.get("scale", 1.0)), MIN_ELEM_SCALE, MAX_ELEM_SCALE)


static func set_element_scale(id: String, val: float, save: bool = false) -> void:
	var clamped := clampf(val, MIN_ELEM_SCALE, MAX_ELEM_SCALE)
	var entry := _elem_entry(id, true)
	entry["scale"] = clamped
	_cleanup_elem_if_default(id)
	if save:
		save_and_notify()
	else:
		var g := _global()
		if g != null and g.has_signal("hud_layout_changed"):
			g.emit_signal("hud_layout_changed")


static func get_effective_scale(id: String) -> float:
	return clampf(get_global_scale(context_for_id(id)) * get_element_scale(id), 0.45, 2.20)


static func get_element_opacity(id: String) -> float:
	var entry := _elem_entry(id, false)
	return clampf(float(entry.get("opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)


static func set_element_opacity(id: String, val: float, save: bool = false) -> void:
	var clamped := clampf(val, MIN_OPACITY, MAX_OPACITY)
	var entry := _elem_entry(id, true)
	entry["opacity"] = clamped
	_cleanup_elem_if_default(id)
	if save:
		save_and_notify()
	else:
		var g := _global()
		if g != null and g.has_signal("hud_layout_changed"):
			g.emit_signal("hud_layout_changed")


static func get_effective_opacity(id: String) -> float:
	return clampf(get_global_opacity() * get_element_opacity(id), 0.12, 1.00)


static func reset_element(id: String, save: bool = true) -> void:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	elements.erase(id)
	if id in TOUCH_LEGACY_KEYS:
		var g := _global()
		if g != null and g.get("menu_settings") is Dictionary:
			var lp: Variant = (g.get("menu_settings") as Dictionary).get("touch_layout_positions", {})
			if lp is Dictionary:
				(lp as Dictionary).erase(id)
	if save:
		save_and_notify()


static func reset_elements(ids: Array, reset_globals: bool = false, save: bool = true,
		ctx: String = "") -> void:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	var g := _global()
	var lp: Variant = (g.get("menu_settings") as Dictionary).get("touch_layout_positions", {}) if g != null and g.get("menu_settings") is Dictionary else null
	for raw_id in ids:
		var id := str(raw_id)
		elements.erase(id)
		if lp is Dictionary:
			(lp as Dictionary).erase(id)
	if reset_globals:
		var scope := ctx
		if scope.is_empty() and not ids.is_empty():
			scope = context_for_id(str(ids[0]))
		store[_scale_key(scope)] = 1.0
		store["global_opacity"] = 1.0
		if scope != "infantry" and g != null and g.get("menu_settings") is Dictionary:
			(g.get("menu_settings") as Dictionary)["touch_layout_scale"] = 1.0
	if save:
		save_and_notify()


## ctx "" resets every HUD (FPV + infantry); "fpv" / "infantry" only that HUD.
static func reset_all(save: bool = true, ctx: String = "") -> void:
	if ctx == "fpv":
		reset_elements(FPV_ELEMENT_IDS, true, save, "fpv")
		return
	if ctx == "infantry":
		reset_elements(INFANTRY_ELEMENT_IDS, true, save, "infantry")
		return
	var store := ensure_store()
	(store["elements"] as Dictionary).clear()
	store["global_scale"] = 1.0
	store["infantry_global_scale"] = 1.0
	store["global_opacity"] = 1.0
	var g := _global()
	if g != null and g.get("menu_settings") is Dictionary:
		var ms: Dictionary = g.get("menu_settings")
		var lp: Variant = ms.get("touch_layout_positions", {})
		if lp is Dictionary:
			(lp as Dictionary).clear()
		ms["touch_layout_scale"] = 1.0
	if save:
		save_and_notify()


static func save_and_notify() -> void:
	var g := _global()
	if g == null:
		return
	if g.has_method("save_menu_settings"):
		g.call("save_menu_settings")
	if g.has_signal("hud_layout_changed"):
		g.emit_signal("hud_layout_changed")


static func clamp_center_in_safe_area(center: Vector2, visual_size: Vector2,
		vp: Vector2, safe: Vector4) -> Vector2:
	var half := visual_size * 0.5
	var min_x := safe.x + half.x + 6.0
	var max_x := vp.x - safe.z - half.x - 6.0
	var min_y := safe.y + half.y + 6.0
	var max_y := vp.y - safe.w - half.y - 6.0
	if max_x < min_x:
		min_x = vp.x * 0.5
		max_x = min_x
	if max_y < min_y:
		min_y = vp.y * 0.5
		max_y = min_y
	return Vector2(clampf(center.x, min_x, max_x), clampf(center.y, min_y, max_y))


static func apply_to_control(ctrl: Control, id: String, default_rect: Rect2,
		vp: Vector2, safe: Vector4, default_pivot: Vector2 = Vector2(0.0, 0.0)) -> Rect2:
	if ctrl == null or not is_instance_valid(ctrl):
		return default_rect
	var eff_scale := get_effective_scale(id)
	var eff_opacity := get_effective_opacity(id)
	ctrl.modulate.a = eff_opacity

	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 0.0
	ctrl.anchor_bottom = 0.0
	ctrl.pivot_offset = Vector2.ZERO
	# Reset size before querying minimum size so autowrapping Labels calculate
	# height against the actual target width instead of a degenerate 0-px box.
	ctrl.size = default_rect.size
	var min_sz := ctrl.get_combined_minimum_size()
	var max_w := maxf(default_rect.size.x, vp.x * 0.72)
	var max_h := minf(vp.y * 0.22, maxf(default_rect.size.y * 2.0, 120.0))
	var base_sz := Vector2(
		clampf(maxf(default_rect.size.x, min_sz.x), default_rect.size.x, max_w),
		clampf(maxf(default_rect.size.y, min_sz.y), default_rect.size.y, max_h)
	)
	var vis_sz := base_sz * eff_scale

	var center: Vector2
	var custom_pos: Variant = get_pos_norm(id)
	if custom_pos is Vector2:
		var norm := custom_pos as Vector2
		center = Vector2(norm.x * vp.x, norm.y * vp.y)
	else:
		var anchor_pt := default_rect.position + default_rect.size * default_pivot
		var top_left := anchor_pt - vis_sz * default_pivot
		center = top_left + vis_sz * 0.5

	var clamped_center := clamp_center_in_safe_area(center, vis_sz, vp, safe)
	ctrl.size = base_sz
	ctrl.scale = Vector2.ONE * eff_scale
	ctrl.position = clamped_center - vis_sz * 0.5
	return Rect2(ctrl.position, vis_sz)


static func get_element_display_name(id: String) -> String:
	var en := MenuUI.is_english()
	match id:
		"left": return "LEFT STICK" if en else "ЛІВИЙ СТІК"
		"right": return "RIGHT STICK" if en else "ПРАВИЙ СТІК"
		"menu": return "MENU BTN" if en else "КНОПКА МЕНЮ"
		"drone": return "CRAFT BTN" if en else "КНОПКА БОРТ"
		"options": return "OPTIONS BTN" if en else "КНОПКА ОПЦІЇ"
		"arm": return "ARM BUTTON" if en else "КНОПКА ARM"
		"drop": return "DROP / WH" if en else "СКИД / БЧ"
		"drop_right": return "WARHEAD BTN" if en else "КНОПКА БЧ"
		"fire": return "FIRE BUTTON" if en else "КНОПКА ВОГОНЬ"
		"drop_cam": return "BOMB CAM" if en else "ПРИЦІЛ СКИДУ"
		"drop_zoom": return "CAM ZOOM 2x" if en else "ЗУМ КАМЕРИ 2x"
		"fpv_telem_left": return "LEFT TELEMETRY" if en else "ЛІВА ТЕЛЕМЕТРІЯ"
		"fpv_mission": return "MISSION BADGE" if en else "СТАТУС МІСІЇ"
		"fpv_telem_right": return "BATTERY / LINK" if en else "БАТАРЕЯ / ЗВ'ЯЗОК"
		"fpv_top_banner": return "TOP BANNERS" if en else "ВЕРХНІ ПІДКАЗКИ"
		"fpv_wind": return "WIND INDICATOR" if en else "ІНДИКАТОР ВІТРУ"
		"fpv_radio": return "RADIO SUBTITLES" if en else "РАДІО-СУБТИТРИ"
		"fpv_combat_stats": return "COMBAT STATS" if en else "БОЙОВИЙ ЛІЧИЛЬНИК"
		"fps_move_pad": return "MOVE STICK" if en else "СТІК РУХУ"
		"fps_fire": return "FIRE BUTTON" if en else "КНОПКА ВОГОНЬ"
		"fps_ads": return "AIM (ADS)" if en else "ПРИЦІЛ"
		"fps_reload": return "RELOAD" if en else "ПЕРЕЗАРЯДКА"
		"fps_jump": return "JUMP" if en else "СТРИБОК"
		"fps_lean_l": return "LEAN LEFT" if en else "НАХИЛ ВЛІВО"
		"fps_lean_r": return "LEAN RIGHT" if en else "НАХИЛ ВПРАВО"
		"fps_weapons": return "WEAPON BAR" if en else "ПАНЕЛЬ ЗБРОЇ"
		"fps_vehicle": return "VEHICLE TIGR" if en else "КНОПКА ТИГРА"
		"fps_stats": return "HP & WAVES" if en else "ЗДОРОВ'Я / ХВИЛІ"
		"fps_ammo": return "AMMO / HEAT" if en else "НАБОЇ / НАГРІВ"
		"fps_menu": return "MENU BUTTON" if en else "КНОПКА МЕНЮ"
		"fps_hud_btn": return "HUD EDIT BTN" if en else "КНОПКА HUD"
	return id.to_upper()
