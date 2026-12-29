class_name HudLayoutManager
extends RefCounted

## Unified persistence, profiles, iPhone Safe Area & geometry helper for game-wide
## HUD customization (FPV flight HUD, touch sticks/buttons, CombatHUD, stick viz).

const MIN_GLOBAL_SCALE := 0.65
const MAX_GLOBAL_SCALE := 1.50
const MIN_ELEM_SCALE := 0.55
const MAX_ELEM_SCALE := 1.80
const MIN_OPACITY := 0.15
const MAX_OPACITY := 1.00

const SAFE_AREA_KEY := "safe_area_frame"
const PROFILE_IDS: Array[String] = ["profile_1", "profile_2", "profile_3"]

const TOUCH_LEGACY_KEYS := [
	"left", "right", "menu", "drone", "options", "reset",
	"arm", "drop", "drop_right", "fire"
]

const FPV_ELEMENT_IDS: Array[String] = [
	"left", "right", "menu", "drone", "options", "reset",
	"arm", "drop", "drop_right", "fire",
	"fpv_telem_left", "fpv_mission", "fpv_telem_right",
	"fpv_top_banner", "fpv_wind", "fpv_combat_stats",
	"fpv_flight_mode", "fpv_rpm", "fpv_stick_viz", "fpv_desktop_reset"
]


static func _global() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Global")
	return null


static func _emit_hud_changed(save_now: bool) -> void:
	var g := _global()
	if g == null:
		return
	if save_now and g.has_method("save_menu_settings"):
		g.call("save_menu_settings")
	if g.has_signal("hud_layout_changed"):
		g.emit_signal("hud_layout_changed")


static func _clone_elements(src: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (src is Dictionary):
		return out
	for k in (src as Dictionary).keys():
		var raw: Variant = (src as Dictionary)[k]
		if raw is Dictionary:
			var d := (raw as Dictionary).duplicate(true)
			var clean := {
				"scale": clampf(float(d.get("scale", 1.0)), MIN_ELEM_SCALE, MAX_ELEM_SCALE),
				"opacity": clampf(float(d.get("opacity", 1.0)), MIN_OPACITY, MAX_OPACITY),
			}
			var pos: Variant = d.get("pos", null)
			if pos is Vector2i:
				pos = Vector2(pos as Vector2i)
			if pos is Vector2 and is_finite((pos as Vector2).x) and is_finite((pos as Vector2).y):
				var v := pos as Vector2
				clean["pos"] = Vector2(clampf(v.x, 0.0, 1.0), clampf(v.y, 0.0, 1.0))
			out[str(k)] = clean
	return out


static func _sync_active_profile_snapshot() -> void:
	var g := _global()
	if g == null or not (g.get("menu_settings") is Dictionary):
		return
	var ms: Dictionary = g.get("menu_settings")
	var store: Variant = ms.get("hud_custom_layout", null)
	if not (store is Dictionary):
		return
	var sdict := store as Dictionary
	var pid := str(sdict.get("active_profile", PROFILE_IDS[0]))
	if not (pid in PROFILE_IDS):
		pid = PROFILE_IDS[0]
		sdict["active_profile"] = pid
	if not (sdict.get("profiles", null) is Dictionary):
		sdict["profiles"] = {}
	var profiles: Dictionary = sdict["profiles"]
	var gscale := clampf(float(sdict.get("global_scale", 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	var gop := clampf(float(sdict.get("global_opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)
	var elems := _clone_elements(sdict.get("elements", {}))
	profiles[pid] = {
		"global_scale": gscale,
		"global_opacity": gop,
		"elements": elems,
		"touch_scale": clampf(gscale, 0.7, 1.4),
	}
	# Keep legacy TouchControls keys synced with the active profile.
	var lp: Dictionary = {}
	for k in TOUCH_LEGACY_KEYS:
		var raw: Variant = elems.get(k, null)
		if raw is Dictionary and (raw as Dictionary).get("pos", null) is Vector2:
			lp[k] = (raw as Dictionary)["pos"]
	ms["touch_layout_positions"] = lp
	ms["touch_layout_scale"] = clampf(gscale, 0.7, 1.4)


static func ensure_store() -> Dictionary:
	var g := _global()
	if g == null or not (g.get("menu_settings") is Dictionary):
		return {
			"global_scale": 1.0,
			"global_opacity": 1.0,
			"elements": {},
			"active_profile": PROFILE_IDS[0],
			"profiles": {},
		}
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
	if not (str(store.get("active_profile", "")) in PROFILE_IDS):
		store["active_profile"] = PROFILE_IDS[0]
	if not (store.get("profiles", null) is Dictionary):
		store["profiles"] = {}
	var profiles: Dictionary = store["profiles"]
	var active_pid := str(store["active_profile"])
	for pid in PROFILE_IDS:
		if not (profiles.get(pid, null) is Dictionary):
			if pid == active_pid:
				profiles[pid] = {
					"global_scale": float(store["global_scale"]),
					"global_opacity": float(store["global_opacity"]),
					"elements": _clone_elements(elements),
					"touch_scale": clampf(float(store["global_scale"]), 0.7, 1.4),
				}
			else:
				profiles[pid] = {
					"global_scale": 1.0,
					"global_opacity": 1.0,
					"elements": {},
					"touch_scale": 1.0,
				}
	var active_profile_raw: Variant = profiles.get(active_pid, null)
	if active_profile_raw is Dictionary:
		var p_dict := active_profile_raw as Dictionary
		var p_elems_raw: Variant = p_dict.get("elements", null)
		if elements.is_empty() and p_elems_raw is Dictionary and not (p_elems_raw as Dictionary).is_empty():
			store["elements"] = _clone_elements(p_elems_raw)
			elements = store["elements"]
			store["global_scale"] = clampf(float(p_dict.get("global_scale", store["global_scale"])), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
			store["global_opacity"] = clampf(float(p_dict.get("global_opacity", store["global_opacity"])), MIN_OPACITY, MAX_OPACITY)
	ms["hud_custom_layout"] = store
	return store


static func is_safe_area_frame_enabled() -> bool:
	var store := ensure_store()
	var default_val := OS.get_name() == "iOS" or OS.has_feature("mobile") \
			or OS.has_environment("IPHONE_SAFE_AREA") or OS.has_environment("SIMULATE_IOS")
	return bool(store.get(SAFE_AREA_KEY, default_val))


static func set_safe_area_frame_enabled(enabled: bool, save_now: bool = true) -> void:
	var store := ensure_store()
	store[SAFE_AREA_KEY] = enabled
	_sync_active_profile_snapshot()
	_emit_hud_changed(save_now)


static func is_iphone_safe_area_simulated() -> bool:
	return is_safe_area_frame_enabled()


static func get_safe_insets(vp: Vector2) -> Vector4:
	var safe := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	var sx := vp.x / win.x if win.x > 0.0 else 1.0
	var sy := vp.y / win.y if win.y > 0.0 else 1.0
	var real_l := 0.0
	var real_t := 0.0
	var real_r := 0.0
	var real_b := 0.0
	if win.x > 0.0 and win.y > 0.0 and safe.size.x > 0 and safe.size.y > 0:
		real_l = maxf(0.0, float(safe.position.x) * sx)
		real_t = maxf(0.0, float(safe.position.y) * sy)
		real_r = maxf(0.0, float(win.x - safe.end.x) * sx)
		real_b = maxf(0.0, float(win.y - safe.end.y) * sy)
	if not is_iphone_safe_area_simulated():
		return Vector4(real_l, real_t, real_r, real_b)
	if vp.x >= vp.y:
		var left := maxf(real_l, clampf(roundf(vp.x * 0.068), 54.0, 168.0))
		var right := maxf(real_r, clampf(roundf(vp.x * 0.048), 40.0, 118.0))
		var top := maxf(real_t, clampf(roundf(vp.y * 0.020), 10.0, 24.0))
		var bottom := maxf(real_b, clampf(roundf(vp.y * 0.056), 28.0, 64.0))
		return Vector4(left, top, right, bottom)
	var p_top := maxf(real_t, clampf(roundf(vp.y * 0.065), 48.0, 72.0))
	var p_bottom := maxf(real_b, clampf(roundf(vp.y * 0.042), 28.0, 40.0))
	var p_left := maxf(real_l, 14.0)
	var p_right := maxf(real_r, 14.0)
	return Vector4(p_left, p_top, p_right, p_bottom)


static func get_profile_ids() -> Array[String]:
	return PROFILE_IDS.duplicate()


static func get_active_profile() -> String:
	var store := ensure_store()
	var pid := str(store.get("active_profile", PROFILE_IDS[0]))
	return pid if (pid in PROFILE_IDS) else PROFILE_IDS[0]


static func get_profile_label(pid: String) -> String:
	var en := MenuUI.is_english()
	match pid:
		"profile_1": return "P1" if en else "П1"
		"profile_2": return "P2" if en else "П2"
		"profile_3": return "P3" if en else "П3"
	return pid.to_upper()


static func switch_profile(pid: String, save_now: bool = true) -> void:
	if not (pid in PROFILE_IDS):
		return
	var store := ensure_store()
	var current_pid := get_active_profile()
	_sync_active_profile_snapshot()
	if current_pid == pid:
		if save_now:
			save_and_notify()
		return
	store["active_profile"] = pid
	var profiles: Dictionary = store.get("profiles", {})
	var target: Dictionary = profiles.get(pid, {}) if profiles.get(pid, null) is Dictionary else {}
	store["global_scale"] = clampf(float(target.get("global_scale", 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	store["global_opacity"] = clampf(float(target.get("global_opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)
	store["elements"] = _clone_elements(target.get("elements", {}))
	_sync_active_profile_snapshot()
	_emit_hud_changed(save_now)


static func save_active_profile() -> void:
	ensure_store()
	_sync_active_profile_snapshot()
	save_and_notify()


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


static func get_global_scale() -> float:
	var store := ensure_store()
	return clampf(float(store.get("global_scale", 1.0)), MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)


static func set_global_scale(val: float, save: bool = true) -> void:
	var store := ensure_store()
	var clamped := clampf(val, MIN_GLOBAL_SCALE, MAX_GLOBAL_SCALE)
	store["global_scale"] = clamped
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func get_global_opacity() -> float:
	var store := ensure_store()
	return clampf(float(store.get("global_opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)


static func set_global_opacity(val: float, save: bool = true) -> void:
	var store := ensure_store()
	store["global_opacity"] = clampf(val, MIN_OPACITY, MAX_OPACITY)
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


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
	_sync_active_profile_snapshot()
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
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func get_effective_scale(id: String) -> float:
	return clampf(get_global_scale() * get_element_scale(id), 0.45, 2.20)


static func get_element_opacity(id: String) -> float:
	var entry := _elem_entry(id, false)
	return clampf(float(entry.get("opacity", 1.0)), MIN_OPACITY, MAX_OPACITY)


static func set_element_opacity(id: String, val: float, save: bool = false) -> void:
	var clamped := clampf(val, MIN_OPACITY, MAX_OPACITY)
	var entry := _elem_entry(id, true)
	entry["opacity"] = clamped
	_cleanup_elem_if_default(id)
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func get_effective_opacity(id: String) -> float:
	return clampf(get_global_opacity() * get_element_opacity(id), 0.12, 1.00)


static func reset_element(id: String, save: bool = true) -> void:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	elements.erase(id)
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func reset_elements(ids: Array, reset_globals: bool = false, save: bool = true) -> void:
	var store := ensure_store()
	var elements: Dictionary = store["elements"]
	for raw_id in ids:
		elements.erase(str(raw_id))
	if reset_globals:
		store["global_scale"] = 1.0
		store["global_opacity"] = 1.0
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func reset_all(save: bool = true) -> void:
	var store := ensure_store()
	(store["elements"] as Dictionary).clear()
	store["global_scale"] = 1.0
	store["global_opacity"] = 1.0
	_sync_active_profile_snapshot()
	_emit_hud_changed(save)


static func save_and_notify() -> void:
	ensure_store()
	_sync_active_profile_snapshot()
	_emit_hud_changed(true)


static func get_default_osd_spec(id: String, vp: Vector2, safe: Vector4) -> Dictionary:
	var safe_w := maxf(240.0, vp.x - safe.x - safe.z)
	match id:
		"fpv_telem_left":
			return {
				"rect": Rect2(safe.x + 18.0, safe.y + 14.0, 268.0, 82.0),
				"pivot": Vector2(0.0, 0.0),
			}
		"fpv_mission":
			var left_s := get_effective_scale("fpv_telem_left")
			var mission_y := safe.y + 14.0 + 88.0 * left_s + 12.0
			return {
				"rect": Rect2(safe.x + 18.0, mission_y, clampf(safe_w * 0.25, 224.0, 316.0), 82.0),
				"pivot": Vector2(0.0, 0.0),
			}
		"fpv_telem_right":
			return {
				"rect": Rect2(vp.x - safe.z - 284.0, safe.y + 14.0, 266.0, 124.0),
				"pivot": Vector2(1.0, 0.0),
			}
		"fpv_top_banner":
			var bw := clampf(safe_w - 540.0, 220.0, 520.0)
			return {
				"rect": Rect2((vp.x - bw) * 0.5, safe.y + 10.0, bw, 84.0),
				"pivot": Vector2(0.5, 0.0),
			}
		"fpv_combat_stats":
			var right_s := get_effective_scale("fpv_telem_right")
			var stats_y := safe.y + 14.0 + 132.0 * right_s + 12.0
			return {
				"rect": Rect2(vp.x - safe.z - 246.0, stats_y, 228.0, 98.0),
				"pivot": Vector2(1.0, 0.0),
			}
		"fpv_wind":
			return {
				"rect": Rect2(safe.x + 18.0, vp.y - safe.w - 38.0, 240.0, 28.0),
				"pivot": Vector2(0.0, 1.0),
			}
		"fpv_radio":
			var rw := clampf(safe_w - 80.0, 320.0, 540.0)
			return {
				"rect": Rect2((vp.x - rw) * 0.5, safe.y + 104.0, rw, 42.0),
				"pivot": Vector2(0.5, 0.0),
			}
		"fpv_flight_mode":
			var right_fm_s := get_effective_scale("fpv_telem_right")
			var fm_y := safe.y + 14.0 + 132.0 * right_fm_s + 10.0
			return {
				"rect": Rect2(vp.x - safe.z - 154.0, fm_y, 136.0, 28.0),
				"pivot": Vector2(1.0, 0.0),
			}
		"fpv_rpm":
			return {
				"rect": Rect2(vp.x - safe.z - 196.0, vp.y - safe.w - 134.0, 178.0, 82.0),
				"pivot": Vector2(1.0, 1.0),
			}
		"fpv_stick_viz":
			return {
				"rect": Rect2((vp.x - 220.0) * 0.5, vp.y - safe.w - 92.0, 220.0, 78.0),
				"pivot": Vector2(0.5, 1.0),
			}
		"fpv_desktop_reset":
			return {
				"rect": Rect2(vp.x - safe.z - 148.0, vp.y - safe.w - 42.0, 130.0, 28.0),
				"pivot": Vector2(1.0, 1.0),
			}
	return {
		"rect": Rect2(safe.x + 24.0, safe.y + 24.0, 160.0, 44.0),
		"pivot": Vector2(0.0, 0.0),
	}


static func clamp_center_in_safe_area(center: Vector2, visual_size: Vector2,
		vp: Vector2, safe: Vector4) -> Vector2:
	var half := visual_size * 0.5
	var min_x := safe.x + half.x + 4.0
	var max_x := vp.x - safe.z - half.x - 4.0
	var min_y := safe.y + half.y + 4.0
	var max_y := vp.y - safe.w - half.y - 4.0
	if max_x < min_x:
		var safe_mid_x := (safe.x + (vp.x - safe.z)) * 0.5
		min_x = safe_mid_x
		max_x = safe_mid_x
	if max_y < min_y:
		var safe_mid_y := (safe.y + (vp.y - safe.w)) * 0.5
		min_y = safe_mid_y
		max_y = safe_mid_y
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
	var safe_avail_w := maxf(80.0, vp.x - safe.x - safe.z - 8.0)
	var safe_avail_h := maxf(28.0, vp.y - safe.y - safe.w - 8.0)
	var max_w := minf(safe_avail_w / maxf(eff_scale, 0.45), maxf(default_rect.size.x, vp.x * 0.72))
	var max_h := minf(safe_avail_h / maxf(eff_scale, 0.45), minf(vp.y * 0.24, maxf(default_rect.size.y * 2.0, 120.0)))
	var base_sz := Vector2(
		clampf(maxf(default_rect.size.x, min_sz.x), minf(default_rect.size.x, max_w), max_w),
		clampf(maxf(default_rect.size.y, min_sz.y), minf(default_rect.size.y, max_h), max_h)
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
		"reset": return "RESET BTN" if en else "КНОПКА РЕСЕТ"
		"arm": return "ARM BUTTON" if en else "КНОПКА ARM"
		"drop": return "DROP / WH" if en else "СКИД / БЧ"
		"drop_right": return "WARHEAD BTN" if en else "КНОПКА БЧ"
		"fire": return "FIRE BUTTON" if en else "КНОПКА ВОГОНЬ"
		"fpv_telem_left": return "LEFT TELEMETRY" if en else "ЛІВА ТЕЛЕМЕТРІЯ"
		"fpv_mission": return "MISSION BADGE" if en else "СТАТУС МІСІЇ"
		"fpv_telem_right": return "BATTERY / LINK" if en else "БАТАРЕЯ / ЗВ'ЯЗОК"
		"fpv_top_banner": return "TOP BANNERS" if en else "ВЕРХНІ ПІДКАЗКИ"
		"fpv_wind": return "WIND INDICATOR" if en else "ІНДИКАТОР ВІТРУ"
		"fpv_radio": return "RADIO SUBTITLES" if en else "РАДІО-СУБТИТРИ"
		"fpv_combat_stats": return "COMBAT STATS" if en else "БОЙОВИЙ ЛІЧИЛЬНИК"
		"fpv_flight_mode": return "FLIGHT MODE" if en else "РЕЖИМ ПОЛЬОТУ"
		"fpv_rpm": return "MOTOR RPM" if en else "ОБЕРТИ МОТОРІВ"
		"fpv_stick_viz": return "STICK OVERLAY" if en else "ІНДИКАТОР СТІКІВ"
		"fpv_desktop_reset": return "RESET FLIGHT BTN" if en else "СКИНУТИ ПОЛІТ"
	return id.to_upper()
