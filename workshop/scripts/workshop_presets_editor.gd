class_name WorkshopPresetsEditor
extends VBoxContainer

## Unified Right-Panel Inspector for DRONE WORKSHOP Stage 6 (Sections 19, 20 & 21):
##   - Sub-tab 1: DESIGN PRESETS (curated styles with real 3D studio model thumbnails)
##   - Sub-tab 2: RANDOM DESIGN GENERATOR (9 harmony modes, 60/30/10 palette bar, 6 parameter locks)
##   - Sub-tab 3: MY BUILDS (Save, custom name, duplicate, rename, confirmed delete,
##     favorites, real 3D studio thumbnails, load/set active, restore factory)

signal filter_changed(active: bool)
signal preset_selected(preset_id: String)
signal generate_design_requested(mode_id: String, locks: Dictionary)
signal save_build_requested(build_name: String, overwrite_build_id: String)
signal load_build_requested(build_id: String, set_active: bool)
signal duplicate_build_requested(build_id: String)
signal rename_build_requested(build_id: String, new_name: String)
signal delete_build_requested(build_id: String)
signal toggle_favorite_requested(build_id: String)
signal restore_factory_requested()
signal subtab_changed(tab_id: String)
signal design_code_imported(result: Dictionary)
signal preset_favorite_toggled(preset_id: String, is_favorite: bool)

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const ConfigScript = preload("res://workshop/resources/drone_configuration.gd")
const PresetDefScript = preload("res://workshop/resources/drone_preset_definition.gd")
const DesignGenScript = preload("res://workshop/scripts/workshop_design_generator.gd")
const BuildManagerScript = preload("res://workshop/scripts/drone_build_manager.gd")
const ThumbRendererScript = preload("res://workshop/scripts/workshop_thumbnail_renderer.gd")
const FavoritesScript = preload("res://workshop/scripts/workshop_favorites.gd")
const DesignCodeScript = preload("res://workshop/scripts/workshop_design_code.gd")

const SUBTABS := [
	{"id": "presets", "icon_id": "cat_presets", "ua": "СТИЛІ", "en": "PRESETS"},
	{"id": "generator", "icon_id": "dice", "ua": "ГЕНЕРАТОР", "en": "RANDOM"},
	{"id": "builds", "icon_id": "star_filled", "ua": "ЗБІРКИ", "en": "BUILDS"},
]

var _active_subtab: String = "presets"
var _drone_preset_idx: int = 11
var _active_preset_id: String = ""
var _active_build_id: String = ""
var _working_config: ConfigScript = null
var _thumb_renderer: ThumbRendererScript = null

# Generator state
var _gen_mode: String = "dark_premium"
var _gen_locks: Dictionary = DesignGenScript.make_default_locks()
var _last_gen_palette: Dictionary = {"primary": "#16191D", "secondary": "#25282D", "accent": "#C7AA72"}

# My Builds & Presets UI state
var _presets_favs_only: bool = false
var _builds_all_drones: bool = false
var _builds_favs_only: bool = false
var _renaming_build_id: String = ""
var _confirm_delete_id: String = ""
var _last_exported_code: String = ""
var _code_status_msg: String = ""
var _code_status_color: Color = Color("79a58a")

# Bounded static cache of precomputed preset configs & thumbnail cache keys
# keyed by "(preset_idx, quality, renderer, eco, model_ver)" (max 4 airframes).
static var _preset_meta_cache: Dictionary = {}
static var _preset_meta_order: Array[String] = []
const MAX_PRESET_META_CACHED := 4


static func clear_caches() -> void:
	_preset_meta_cache.clear()
	_preset_meta_order.clear()


static func _get_preset_meta_map(drone_preset_idx: int, did: String) -> Dictionary:
	var renderer := str(RenderingServer.get_current_rendering_method())
	var eco := 1 if (Graphics != null and Graphics.is_eco_mode()) else 0
	var mver := BuildManagerScript.get_model_version_tag(drone_preset_idx)
	var mkey := "%d|%d|%s|%d|%s" % [drone_preset_idx, QualityManager.level(), renderer, eco, mver]
	if _preset_meta_cache.has(mkey):
		return _preset_meta_cache[mkey] as Dictionary
	var entries: Dictionary = {}
	for raw_p in PresetDefScript.get_all_presets():
		var pdef := raw_p as PresetDefScript
		var p_cfg := PresetDefScript.build_configuration(pdef.id, drone_preset_idx, did)
		var ck := "preset_%s_%s" % [pdef.id, BuildManagerScript.get_thumbnail_cache_key(drone_preset_idx, p_cfg)]
		entries[pdef.id] = {"cfg": p_cfg, "key": ck}
	_preset_meta_cache[mkey] = entries
	_preset_meta_order.append(mkey)
	while _preset_meta_order.size() > MAX_PRESET_META_CACHED:
		var old_k: String = _preset_meta_order.pop_front()
		_preset_meta_cache.erase(old_k)
	return entries


# Live thumbnail TextureRect registry: cache_key -> Array[TextureRect]
var _thumb_targets: Dictionary = {}
var _preset_cards: Dictionary = {} # preset_id -> {"card": PanelContainer, "btn": Button}
var _gallery_launch_btn: Button = null
var _body_box: VBoxContainer = null
var _subtab_buttons: Dictionary = {}
var _save_name_edit: LineEdit = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))


func set_state(drone_preset_idx: int, working_config: ConfigScript,
		thumb_renderer: ThumbRendererScript, subtab: String = "presets",
		active_preset_id: String = "", active_build_id: String = "",
		gen_mode: String = "dark_premium", gen_locks: Dictionary = {},
		last_gen_palette: Dictionary = {}) -> void:
	_drone_preset_idx = drone_preset_idx
	_working_config = working_config
	if _thumb_renderer != null and is_instance_valid(_thumb_renderer) \
			and _thumb_renderer.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumb_renderer.thumbnail_ready.disconnect(_on_thumbnail_ready)
	_thumb_renderer = thumb_renderer
	if _thumb_renderer != null and is_instance_valid(_thumb_renderer) \
			and not _thumb_renderer.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumb_renderer.thumbnail_ready.connect(_on_thumbnail_ready)

	if subtab in ["presets", "generator", "builds"]:
		_active_subtab = subtab
	_active_preset_id = active_preset_id
	_active_build_id = active_build_id
	if not gen_mode.is_empty():
		_gen_mode = gen_mode
	if not gen_locks.is_empty():
		_gen_locks = gen_locks.duplicate()
	if not last_gen_palette.is_empty():
		_last_gen_palette = last_gen_palette.duplicate()
	elif _working_config != null:
		_last_gen_palette = _working_config.scheme_colors.duplicate()

	_rebuild_ui()


func _exit_tree() -> void:
	if _thumb_renderer != null and is_instance_valid(_thumb_renderer) \
			and _thumb_renderer.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumb_renderer.thumbnail_ready.disconnect(_on_thumbnail_ready)
	_thumb_targets.clear()
	_preset_cards.clear()
	_gallery_launch_btn = null


## Fast in-place selection update on the Presets subtab without destroying cards
## or canceling pending 3D studio thumbnail renders.
func update_selection(active_preset_id: String, working_config: ConfigScript) -> bool:
	if _active_subtab != "presets" or _preset_cards.is_empty():
		return false
	_active_preset_id = active_preset_id
	_working_config = working_config
	if _working_config != null:
		_last_gen_palette = _working_config.scheme_colors.duplicate()
	var is_factory := _working_config != null and _working_config.is_factory()
	if _gallery_launch_btn != null and is_instance_valid(_gallery_launch_btn):
		var finish := _working_config.finish_id if _working_config != null else ""
		_gallery_launch_btn.set_meta("finish_id", finish)
	for pid in _preset_cards.keys():
		var rec: Dictionary = _preset_cards[pid]
		var card := rec.get("card", null) as PanelContainer
		var btn := rec.get("btn", null) as Button
		if card == null or not is_instance_valid(card) or btn == null or not is_instance_valid(btn):
			return false
		var selected := (str(pid) == _active_preset_id) or (str(pid) == "factory" and is_factory)
		card.add_theme_stylebox_override("panel", ThemeTokens.style_card(selected, ThemeTokens.gap(6), ThemeTokens.gap(6)))
		ThemeTokens.apply_button(btn, "selected" if selected else "default", 8, ThemeTokens.gap(7), ThemeTokens.gap(4))
		if not FullVersion.style_allowed(pid == "factory"):
			ThemeTokens.set_button_icon(btn, "lock", 16, false)
		elif selected:
			ThemeTokens.set_button_icon(btn, "check", 16, false)
		else:
			btn.icon = null
	return true


func _rebuild_ui() -> void:
	if is_instance_valid(_thumb_renderer):
		_thumb_renderer.cancel_pending()
	_thumb_targets.clear()
	_preset_cards.clear()
	_gallery_launch_btn = null
	_subtab_buttons.clear()
	_save_name_edit = null
	for ch in get_children():
		ch.queue_free()

	var en := ThemeTokens.is_en()

	# Top 3-way subtab bar
	var tab_row := HBoxContainer.new()
	tab_row.name = "PresetsSubTabRow"
	tab_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	add_child(tab_row)

	var build_cnt := BuildManagerScript.get_build_count(_drone_preset_idx)
	for st in SUBTABS:
		var sid: String = str(st["id"])
		var b := Button.new()
		b.name = "SubTab_" + sid
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		b.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		var txt := str(st["en" if en else "ua"])
		if sid == "presets":
			txt += " (%d)" % PresetDefScript.PRESET_ORDER.size()
		elif sid == "builds" and build_cnt > 0:
			txt += " (%d)" % build_cnt
		b.text = txt
		ThemeTokens.apply_button(b, "selected" if sid == _active_subtab else "ghost", 8, ThemeTokens.gap(7), ThemeTokens.gap(5))
		ThemeTokens.set_button_icon(b, str(st["icon_id"]), 17, false)
		b.pressed.connect(func():
			_active_subtab = sid
			_renaming_build_id = ""
			_confirm_delete_id = ""
			subtab_changed.emit(sid)
			_rebuild_ui()
		)
		tab_row.add_child(b)
		_subtab_buttons[sid] = b

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", ThemeTokens.gap(9))
	add_child(_body_box)

	match _active_subtab:
		"presets":
			_build_presets_tab()
		"generator":
			_build_generator_tab()
		"builds":
			_build_my_builds_tab()


# ==============================================================================
# SUB-TAB 1: CURATED DESIGN PRESETS WITH REAL 3D STUDIO THUMBNAILS
# ==============================================================================
func _build_presets_tab() -> void:
	var en := ThemeTokens.is_en()
	# This viewer works on its own stock GLBs. Never pass the active build.
	if _drone_preset_idx in [10, 11, 12]:
		const Gallery = preload("res://workshop/scripts/freestyle_gallery.gd")
		var finish := _working_config.finish_id if _working_config != null else ""
		var launch := Gallery.launcher(Gallery.SIZES[_drone_preset_idx - 10], en, finish)
		launch.custom_minimum_size.y = ThemeTokens.btn_h(44)
		launch.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(launch, "default", 8)
		_gallery_launch_btn = launch
		_body_box.add_child(launch)
	var info := ThemeTokens.make_label(
		ThemeTokens.tx(
			"%d студійних стилів із підібраними PBR-матеріалами, лівреями, наклейками, деталями та LED.",
			"%d curated studio styles combining PBR finishes, liveries, decals, compatible parts & LEDs."
		) % PresetDefScript.PRESET_ORDER.size(),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(info)

	var p_filter_row := HBoxContainer.new()
	p_filter_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_body_box.add_child(p_filter_row)

	var all_p_btn := Button.new()
	all_p_btn.name = "PresetsFilterAllBtn"
	all_p_btn.text = ThemeTokens.tx("Усі стилі (%d)", "All Presets (%d)") % PresetDefScript.PRESET_ORDER.size()
	all_p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all_p_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	all_p_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(all_p_btn, "selected" if not _presets_favs_only else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	all_p_btn.pressed.connect(func():
		_presets_favs_only = false
		filter_changed.emit(_presets_favs_only)
		_rebuild_ui()
	)
	p_filter_row.add_child(all_p_btn)

	var fav_p_cnt := FavoritesScript.get_favorite_presets().size()
	var fav_p_btn := Button.new()
	fav_p_btn.name = "PresetsFilterFavBtn"
	fav_p_btn.text = ThemeTokens.tx("Улюблені (%d)", "Favorites (%d)") % fav_p_cnt
	fav_p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fav_p_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	fav_p_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(fav_p_btn, "selected" if _presets_favs_only else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(fav_p_btn, "star_filled", 17, false)
	fav_p_btn.pressed.connect(func():
		_presets_favs_only = not _presets_favs_only
		filter_changed.emit(_presets_favs_only)
		_rebuild_ui()
	)
	p_filter_row.add_child(fav_p_btn)

	var grid := GridContainer.new()
	grid.name = "PresetsCardsGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", ThemeTokens.gap(7))
	grid.add_theme_constant_override("v_separation", ThemeTokens.gap(7))
	_body_box.add_child(grid)

	var did := str(DroneCatalog.preset(_drone_preset_idx).get("id", "freestyle_5"))
	var preset_meta := _get_preset_meta_map(_drone_preset_idx, did)
	var shown_presets := 0
	var thumb_h := ThemeTokens.sz(88, 76)
	var pbtn_h := ThemeTokens.btn_h(40)
	for raw_p in PresetDefScript.get_all_presets():
		var pdef := raw_p as PresetDefScript
		var is_fav_p := FavoritesScript.is_preset_favorite(pdef.id)
		if _presets_favs_only and not is_fav_p:
			continue
		shown_presets += 1
		var selected := (pdef.id == _active_preset_id) or (pdef.id == "factory" and _working_config != null and _working_config.is_factory())

		var card := PanelContainer.new()
		card.name = "PresetCard_" + pdef.id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", ThemeTokens.style_card(selected, ThemeTokens.gap(6), ThemeTokens.gap(6)))
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", ThemeTokens.gap(5))
		card.add_child(cv)

		# Real 3D Studio Thumbnail container (single shared offscreen renderer + disk cache!)
		var thumb_frame := PanelContainer.new()
		thumb_frame.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			Color("0c1015"), ThemeTokens.border(), 7, 0, 0, 1
		))
		thumb_frame.clip_contents = true
		thumb_frame.custom_minimum_size = Vector2(0, thumb_h)
		cv.add_child(thumb_frame)

		var tex_rect := TextureRect.new()
		tex_rect.name = "PresetThumb_" + pdef.id
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.custom_minimum_size = Vector2(ThemeTokens.sz(126, 116), thumb_h - 2)
		tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tex_rect.texture = PresetDefScript.get_fallback_thumbnail(pdef.id)
		thumb_frame.add_child(tex_rect)

		# Queue / bind real 3D studio thumbnail (using cached config & cache key)
		var p_entry: Dictionary = preset_meta.get(pdef.id, {})
		var p_cfg: ConfigScript = p_entry.get("cfg", null) as ConfigScript
		var cache_key: String = str(p_entry.get("key", ""))
		if p_cfg == null or cache_key.is_empty():
			p_cfg = PresetDefScript.build_configuration(pdef.id, _drone_preset_idx, did)
			cache_key = "preset_%s_%s" % [pdef.id, BuildManagerScript.get_thumbnail_cache_key(_drone_preset_idx, p_cfg)]
		_bind_thumbnail(tex_rect, cache_key, _drone_preset_idx, p_cfg)

		# 3-swatch color strip (60/30/10 visual signature)
		var sw_row := HBoxContainer.new()
		sw_row.add_theme_constant_override("separation", 3)
		sw_row.custom_minimum_size = Vector2(0, ThemeTokens.sz(7, 6))
		cv.add_child(sw_row)
		var ratios := [6.0, 3.0, 1.4]
		var cols := pdef.get_swatch_colors()
		for i in range(3):
			var cr := ColorRect.new()
			cr.color = cols[i]
			cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cr.size_flags_stretch_ratio = ratios[i]
			cr.custom_minimum_size = Vector2(0, ThemeTokens.sz(7, 6))
			sw_row.add_child(cr)

		# Apply button + Favorite star toggle
		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", ThemeTokens.gap(4))
		cv.add_child(btn_row)

		var apply_b := Button.new()
		apply_b.name = "PresetBtn_" + pdef.id
		apply_b.text = pdef.get_label(en)
		if pdef.category == "mythic":
			# Leave room for the lock/check icon and the adjacent favourite on phones.
			apply_b.text = apply_b.text.replace(" ", "\n")
		apply_b.tooltip_text = pdef.get_description(en)
		apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		apply_b.custom_minimum_size = Vector2(0, pbtn_h)
		apply_b.clip_text = true
		apply_b.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		if pdef.category == "mythic":
			apply_b.add_theme_font_size_override("font_size", ThemeTokens.fs(11))
			apply_b.custom_minimum_size.y = maxi(pbtn_h, ThemeTokens.btn_h(48))
		ThemeTokens.apply_button(apply_b, "selected" if selected else "default", 8, ThemeTokens.gap(7), ThemeTokens.gap(4))
		if not FullVersion.style_allowed(pdef.id == "factory"):
			ThemeTokens.set_button_icon(apply_b, "lock", 16, false)
		elif selected:
			ThemeTokens.set_button_icon(apply_b, "check", 16, false)
		apply_b.pressed.connect(func(): preset_selected.emit(pdef.id))
		btn_row.add_child(apply_b)
		_preset_cards[pdef.id] = {"card": card, "btn": apply_b}
		# The image shares the same action. ScrollContainer cancels button
		# activation on drag, so a swipe over a thumbnail stays a scroll.
		var hit := Button.new()
		hit.name = "PreviewBtn_" + pdef.id
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.mouse_filter = Control.MOUSE_FILTER_PASS
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.tooltip_text = pdef.get_description(en)
		hit.pressed.connect(func(): preset_selected.emit(pdef.id))
		thumb_frame.add_child(hit)

		var fav_pb := Button.new()
		fav_pb.name = "PresetFav_" + pdef.id
		fav_pb.text = ""
		fav_pb.tooltip_text = ThemeTokens.tx("Додати стиль в улюблені", "Bookmark favorite preset")
		fav_pb.custom_minimum_size = Vector2(ThemeTokens.sz(38, 34), pbtn_h)
		ThemeTokens.apply_button(fav_pb, "accent_orange" if is_fav_p else "ghost", 8, 4, 4)
		ThemeTokens.set_button_icon(fav_pb, "star_filled" if is_fav_p else "star_outline", 18, true)
		fav_pb.pressed.connect(func():
			var added := FavoritesScript.toggle_preset(pdef.id)
			preset_favorite_toggled.emit(pdef.id, added)
			_rebuild_ui()
		)
		btn_row.add_child(fav_pb)

	if shown_presets == 0 and _presets_favs_only:
		var emp_p := ThemeTokens.make_label(
			ThemeTokens.tx("Немає улюблених пресетів. Натисніть зірочку на будь-якій картці стилю.", "No favorite presets yet. Tap the star on any style card."),
			ThemeTokens.fs(14), ThemeTokens.text_muted(), "ui"
		)
		emp_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(emp_p)

	# Quick shortcut bar below the presets
	var quick_row := HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_body_box.add_child(quick_row)

	var rand_jump := Button.new()
	rand_jump.text = ThemeTokens.tx("Генератор", "Generator")
	rand_jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rand_jump.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	rand_jump.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(rand_jump, "default", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(rand_jump, "dice", 18, false)
	rand_jump.pressed.connect(func():
		_active_subtab = "generator"
		subtab_changed.emit("generator")
		_rebuild_ui()
	)
	quick_row.add_child(rand_jump)

	var save_jump := Button.new()
	save_jump.text = ThemeTokens.tx("Мої збірки", "My Builds")
	save_jump.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_jump.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	save_jump.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(save_jump, "selected", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(save_jump, "star_filled", 18, false)
	save_jump.pressed.connect(func():
		_active_subtab = "builds"
		subtab_changed.emit("builds")
		_rebuild_ui()
	)
	quick_row.add_child(save_jump)


# ==============================================================================
# SUB-TAB 2: SMART DESIGN GENERATOR (9 HARMONY MODES + 60/30/10 + 6 LOCKS)
# ==============================================================================
func _build_generator_tab() -> void:
	var en := ThemeTokens.is_en()
	var info := ThemeTokens.make_label(
		ThemeTokens.tx(
			"Генерує гармонійні дизайни за правилом 60% / 30% / 10% із реалістичними матеріалами та захистом оптики й міді.",
			"Generates cohesive 60% / 30% / 10% designs with realistic materials while protecting optics & copper."
		),
		ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui"
	)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(info)

	# 1. Mode selector (9 modes)
	_body_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("РЕЖИМ ГАРМОНІЇ (9)", "HARMONY MODE (9)")))
	var mode_flow := HFlowContainer.new()
	mode_flow.name = "GeneratorModeGrid"
	mode_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	mode_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	_body_box.add_child(mode_flow)

	for mid in DesignGenScript.MODE_ORDER:
		var mb := Button.new()
		mb.name = "GenMode_" + mid
		mb.text = DesignGenScript.get_mode_label(mid, en)
		mb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		mb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(mb, "selected" if mid == _gen_mode else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		mb.pressed.connect(func():
			_gen_mode = mid
			_rebuild_ui()
		)
		mode_flow.add_child(mb)

	# 2. Live 60 / 30 / 10 color balance preview bar
	_body_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("БАЛАНС КОЛЬОРІВ 60 / 30 / 10", "60 / 30 / 10 COLOR BALANCE")))
	var p_hex := str(_last_gen_palette.get("primary", "#16191D"))
	var s_hex := str(_last_gen_palette.get("secondary", "#25282D"))
	var a_hex := str(_last_gen_palette.get("accent", "#C7AA72"))

	var bar_panel := PanelContainer.new()
	bar_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(ThemeTokens.bg_secondary(), ThemeTokens.border(), 8, ThemeTokens.gap(8), ThemeTokens.gap(8), 1))
	_body_box.add_child(bar_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", ThemeTokens.gap(6))
	bar_panel.add_child(bv)

	var bar_h := ThemeTokens.sz(22, 18)
	var prop_bar := HBoxContainer.new()
	prop_bar.add_theme_constant_override("separation", 3)
	prop_bar.custom_minimum_size = Vector2(0, bar_h)
	bv.add_child(prop_bar)

	for entry in [
		{"hex": p_hex, "ratio": 6.0},
		{"hex": s_hex, "ratio": 3.0},
		{"hex": a_hex, "ratio": 1.0},
	]:
		var cr := ColorRect.new()
		cr.color = PaletteScript.parse_hex(str(entry["hex"]))
		cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr.size_flags_stretch_ratio = float(entry["ratio"])
		cr.custom_minimum_size = Vector2(0, bar_h)
		prop_bar.add_child(cr)

	var lbl_row := HBoxContainer.new()
	lbl_row.add_theme_constant_override("separation", 4)
	bv.add_child(lbl_row)
	var l1 := ThemeTokens.make_label("60%% %s" % p_hex, ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
	l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l2 := ThemeTokens.make_label("30%% %s" % s_hex, ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var l3 := ThemeTokens.make_label("10%% %s" % a_hex, ThemeTokens.fs(13), ThemeTokens.accent(), "mono")
	l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l3.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_row.add_child(l1)
	lbl_row.add_child(l2)
	lbl_row.add_child(l3)

	# 3. Parameter Locks (keep e.g. carbon frame fixed while rolling colors/props/stickers!)
	_body_box.add_child(ThemeTokens.make_section_header(ThemeTokens.tx("БЛОКУВАННЯ ПАРАМЕТРІВ", "LOCK PARAMETERS")))
	var lock_hint := ThemeTokens.make_label(
		ThemeTokens.tx("Заблоковані елементи залишаться незмінними під час генерації:", "Locked elements stay untouched when rolling a new design:"),
		ThemeTokens.fs(13), ThemeTokens.text_muted(), "ui"
	)
	lock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_box.add_child(lock_hint)

	var lock_grid := GridContainer.new()
	lock_grid.name = "GeneratorLockGrid"
	lock_grid.columns = 2
	lock_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	lock_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	_body_box.add_child(lock_grid)

	for lid in DesignGenScript.LOCK_ORDER:
		var locked := bool(_gen_locks.get(lid, false))
		var lb := Button.new()
		lb.name = "GenLock_" + lid
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
		lb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		lb.text = DesignGenScript.get_lock_label(lid, en)
		ThemeTokens.apply_button(lb, "selected" if locked else "ghost", 8, ThemeTokens.gap(9), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(lb, "lock" if locked else "unlock", 17, false)
		lb.pressed.connect(func():
			_gen_locks[lid] = not bool(_gen_locks.get(lid, false))
			_rebuild_ui()
		)
		lock_grid.add_child(lb)

	# 4. Primary Generate CTA + Save shortcut
	var gen_btn := Button.new()
	gen_btn.name = "GenerateDesignButton"
	gen_btn.text = ThemeTokens.tx("ЗГЕНЕРУВАТИ ДИЗАЙН", "GENERATE DESIGN")
	gen_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(46))
	gen_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.apply_button(gen_btn, "primary", 9, ThemeTokens.gap(14), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(gen_btn, "dice", 20, false)
	gen_btn.pressed.connect(func():
		generate_design_requested.emit(_gen_mode, _gen_locks.duplicate())
	)
	_body_box.add_child(gen_btn)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	_body_box.add_child(sub_row)

	var unlock_all := Button.new()
	unlock_all.text = ThemeTokens.tx("Розблокувати все", "Unlock All")
	unlock_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unlock_all.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	unlock_all.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(unlock_all, "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(unlock_all, "unlock", 17, false)
	unlock_all.pressed.connect(func():
		_gen_locks = DesignGenScript.make_default_locks()
		_rebuild_ui()
	)
	sub_row.add_child(unlock_all)

	var save_gen := Button.new()
	save_gen.text = ThemeTokens.tx("У Мої Збірки", "Save Build")
	save_gen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_gen.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	save_gen.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(save_gen, "selected", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(save_gen, "star_filled", 17, false)
	save_gen.pressed.connect(func():
		_active_subtab = "builds"
		subtab_changed.emit("builds")
		_rebuild_ui()
	)
	sub_row.add_child(save_gen)


# ==============================================================================
# SUB-TAB 3: MY BUILDS (PERSISTENT SAVED CONFIGURATIONS)
# ==============================================================================
func _build_my_builds_tab() -> void:
	var en := ThemeTokens.is_en()

	# Save current design box
	var save_card := PanelContainer.new()
	save_card.add_theme_stylebox_override("panel", ThemeTokens.style_card(false, ThemeTokens.gap(10), ThemeTokens.gap(10)))
	_body_box.add_child(save_card)

	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", ThemeTokens.gap(7))
	save_card.add_child(sv)

	sv.add_child(ThemeTokens.make_label(
		ThemeTokens.tx("ЗБЕРЕГТИ ПОТОЧНУ ЗБІРКУ", "SAVE CURRENT BUILD"),
		ThemeTokens.fs(14), ThemeTokens.accent(), "mono"
	))

	_save_name_edit = LineEdit.new()
	_save_name_edit.name = "BuildNameInput"
	_save_name_edit.max_length = BuildManagerScript.MAX_NAME_LEN
	_save_name_edit.placeholder_text = ThemeTokens.tx("Назва (напр. BLACK PHANTOM)", "Name (e.g. BLACK PHANTOM)")
	var suggested := _working_config.build_name if (_working_config != null and not _working_config.build_name.is_empty() and _working_config.build_name != "Factory") else ""
	_save_name_edit.text = suggested
	_save_name_edit.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	_save_name_edit.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.style_line_edit(_save_name_edit)
	sv.add_child(_save_name_edit)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	sv.add_child(save_row)

	var save_new_btn := Button.new()
	save_new_btn.name = "SaveNewBuildButton"
	save_new_btn.text = ThemeTokens.tx("Зберегти як нову", "Save New Build")
	save_new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_new_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
	save_new_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(save_new_btn, "primary", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
	ThemeTokens.set_button_icon(save_new_btn, "plus", 18, false)
	save_new_btn.pressed.connect(func():
		var raw_n := _save_name_edit.text.strip_edges()
		if raw_n.is_empty():
			raw_n = "%s #%d" % [DroneCatalog.get_drone_name(_drone_preset_idx), BuildManagerScript.get_build_count(_drone_preset_idx) + 1]
		save_build_requested.emit(raw_n, "")
	)
	save_row.add_child(save_new_btn)

	if not _active_build_id.is_empty() and not BuildManagerScript.get_build(_active_build_id).is_empty():
		var upd_btn := Button.new()
		upd_btn.name = "OverwriteBuildButton"
		upd_btn.text = ThemeTokens.tx("Оновити", "Update")
		upd_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
		upd_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(upd_btn, "selected", 8, ThemeTokens.gap(10), ThemeTokens.gap(5))
		ThemeTokens.set_button_icon(upd_btn, "reset", 18, false)
		upd_btn.pressed.connect(func():
			var raw_n := _save_name_edit.text.strip_edges()
			if raw_n.is_empty():
				raw_n = str(BuildManagerScript.get_build(_active_build_id).get("name", "Custom Build"))
			save_build_requested.emit(raw_n, _active_build_id)
		)
		save_row.add_child(upd_btn)

	# Design Code Export / Import card (Stage 8-F)
	_build_design_code_card(en)

	# Filter & Restore Factory row
	var filt_row := HBoxContainer.new()
	filt_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	_body_box.add_child(filt_row)

	var scope_btn := Button.new()
	scope_btn.name = "BuildsScopeToggle"
	scope_btn.text = ThemeTokens.tx("Усі дрони", "All Drones") if _builds_all_drones else ThemeTokens.tx("Цей дрон", "This Drone")
	scope_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	scope_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(scope_btn, "selected" if _builds_all_drones else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	scope_btn.pressed.connect(func():
		_builds_all_drones = not _builds_all_drones
		_rebuild_ui()
	)
	filt_row.add_child(scope_btn)

	var fav_btn := Button.new()
	fav_btn.name = "BuildsFavFilterButton"
	fav_btn.text = ThemeTokens.tx("Улюблені", "Favorites")
	fav_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fav_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	fav_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(fav_btn, "selected" if _builds_favs_only else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(fav_btn, "star_filled", 16, false)
	fav_btn.pressed.connect(func():
		_builds_favs_only = not _builds_favs_only
		_rebuild_ui()
	)
	filt_row.add_child(fav_btn)

	var fact_btn := Button.new()
	fact_btn.name = "RestoreFactoryBuildButton"
	fact_btn.text = ThemeTokens.tx("Завод", "Factory")
	fact_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	fact_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(fact_btn, "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(fact_btn, "reset", 16, false)
	fact_btn.pressed.connect(func(): restore_factory_requested.emit())
	filt_row.add_child(fact_btn)

	# Saved builds list
	var filter_idx := -1 if _builds_all_drones else _drone_preset_idx
	var builds := BuildManagerScript.list_builds(filter_idx, _builds_favs_only)

	if builds.is_empty():
		var empty_lbl := ThemeTokens.make_label(
			ThemeTokens.tx(
				"Збережених збірок ще немає.\nСтворіть власний дизайн, виберіть пресет або згенеруйте стиль і натисніть «Зберегти як нову».",
				"No saved builds yet.\nCustomize your drone, pick a preset, or roll a random design and tap «Save New Build»."
			),
			ThemeTokens.fs(14), ThemeTokens.text_muted(), "ui"
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(empty_lbl)
		return

	for rec in builds:
		_add_build_card(rec, en)


func _add_build_card(rec: Dictionary, en: bool) -> void:
	var bid: String = str(rec["id"])
	var bname: String = str(rec["name"])
	var pidx: int = int(rec.get("drone_preset_index", _drone_preset_idx))
	var is_fav: bool = bool(rec.get("favorite", false))
	var is_active := (bid == _active_build_id)

	var cfg := BuildManagerScript.get_build_config(bid)
	var sc: Dictionary = cfg.scheme_colors if cfg != null else {"primary": "#16191D", "secondary": "#25282D", "accent": "#79A58A"}

	var card := PanelContainer.new()
	card.name = "BuildCard_" + bid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", ThemeTokens.style_card(is_active, ThemeTokens.gap(9), ThemeTokens.gap(9)))
	_body_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", ThemeTokens.gap(7))
	card.add_child(cv)

	# Top row: Real 3D studio thumbnail + title/drone metadata + Favorite star
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", ThemeTokens.gap(9))
	cv.add_child(top)

	var tw := ThemeTokens.sz(102, 88)
	var th := ThemeTokens.sz(66, 56)
	var tframe := PanelContainer.new()
	tframe.custom_minimum_size = Vector2(tw, th)
	tframe.clip_contents = true
	tframe.add_theme_stylebox_override("panel", ThemeTokens.style_panel(Color("0c1015"), ThemeTokens.border(), 6, 0, 0, 1))
	top.add_child(tframe)

	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(tw - 2, th - 2)
	tr.texture = PresetDefScript.build_swatch_card_thumbnail(
		str(sc.get("primary", "#16191D")), str(sc.get("secondary", "#25282D")), str(sc.get("accent", "#79A58A")), 160, 100
	)
	tframe.add_child(tr)

	if cfg != null:
		var ck := BuildManagerScript.get_thumbnail_cache_key(pidx, cfg)
		_bind_thumbnail(tr, ck, pidx, cfg)

	var meta := VBoxContainer.new()
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta.add_theme_constant_override("separation", ThemeTokens.gap(3))
	top.add_child(meta)

	var name_lbl := ThemeTokens.make_label(
		bname,
		ThemeTokens.fs(15), ThemeTokens.accent() if is_active else ThemeTokens.text_primary(), "bold"
	)
	name_lbl.clip_text = true
	meta.add_child(name_lbl)

	var d_lbl := ThemeTokens.make_label(DroneCatalog.get_drone_name(pidx), ThemeTokens.fs(13), ThemeTokens.text_secondary(), "mono")
	meta.add_child(d_lbl)

	# 3-color preview dots
	var dot_row := HBoxContainer.new()
	dot_row.add_theme_constant_override("separation", ThemeTokens.gap(4))
	meta.add_child(dot_row)
	for rk in ["primary", "secondary", "accent"]:
		var dbox := ColorRect.new()
		dbox.color = PaletteScript.parse_hex(str(sc.get(rk, "#16191D")))
		dbox.custom_minimum_size = Vector2(ThemeTokens.sz(22, 18), ThemeTokens.sz(8, 6))
		dot_row.add_child(dbox)

	var fav_sq := ThemeTokens.btn_h(40)
	var fav_b := Button.new()
	fav_b.name = "BuildFav_" + bid
	fav_b.text = ""
	fav_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
	ThemeTokens.apply_button(fav_b, "accent_orange" if is_fav else "ghost", 8, 5, 4)
	ThemeTokens.set_button_icon(fav_b, "star_filled" if is_fav else "star_outline", 19, true)
	fav_b.pressed.connect(func(): toggle_favorite_requested.emit(bid))
	top.add_child(fav_b)

	# Optional inline Rename row
	if _renaming_build_id == bid:
		var ren_row := HBoxContainer.new()
		ren_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
		cv.add_child(ren_row)

		var le := LineEdit.new()
		le.name = "RenameBuildInput_" + bid
		le.text = bname
		le.max_length = BuildManagerScript.MAX_NAME_LEN
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.custom_minimum_size = Vector2(0, fav_sq)
		le.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.style_line_edit(le)
		ren_row.add_child(le)

		var ok_b := Button.new()
		ok_b.text = ""
		ok_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
		ThemeTokens.apply_button(ok_b, "primary", 8, 6, 4)
		ThemeTokens.set_button_icon(ok_b, "check", 18, true)
		ok_b.pressed.connect(func():
			var nn := le.text.strip_edges()
			_renaming_build_id = ""
			if not nn.is_empty():
				rename_build_requested.emit(bid, nn)
			else:
				_rebuild_ui()
		)
		ren_row.add_child(ok_b)

		var esc_b := Button.new()
		esc_b.text = ""
		esc_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
		ThemeTokens.apply_button(esc_b, "ghost", 8, 6, 4)
		ThemeTokens.set_button_icon(esc_b, "close", 18, true)
		esc_b.pressed.connect(func():
			_renaming_build_id = ""
			_rebuild_ui()
		)
		ren_row.add_child(esc_b)
		return

	# Optional 2-step Delete Confirmation row (Section 21: delete with confirmation!)
	if _confirm_delete_id == bid:
		var del_row := HBoxContainer.new()
		del_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
		cv.add_child(del_row)

		var q_lbl := ThemeTokens.make_label(
			ThemeTokens.tx("Видалити збірку?", "Delete build?"),
			ThemeTokens.fs(14), ThemeTokens.error(), "bold"
		)
		q_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		del_row.add_child(q_lbl)

		var yes_b := Button.new()
		yes_b.name = "ConfirmDeleteYes_" + bid
		yes_b.text = ThemeTokens.tx("Так", "Delete")
		yes_b.custom_minimum_size = Vector2(0, fav_sq)
		yes_b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(yes_b, "danger", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(yes_b, "check", 16, false)
		yes_b.pressed.connect(func():
			_confirm_delete_id = ""
			delete_build_requested.emit(bid)
		)
		del_row.add_child(yes_b)

		var no_b := Button.new()
		no_b.text = ThemeTokens.tx("Ні", "Cancel")
		no_b.custom_minimum_size = Vector2(0, fav_sq)
		no_b.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(no_b, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		no_b.pressed.connect(func():
			_confirm_delete_id = ""
			_rebuild_ui()
		)
		del_row.add_child(no_b)
		return

	# Action row: Load / Set Active / Duplicate / Rename / Delete
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	cv.add_child(act_row)

	var load_b := Button.new()
	load_b.name = "BuildLoad_" + bid
	load_b.text = ThemeTokens.tx("Огляд", "Load")
	load_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_b.custom_minimum_size = Vector2(0, fav_sq)
	load_b.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(load_b, "default", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	load_b.pressed.connect(func(): load_build_requested.emit(bid, false))
	act_row.add_child(load_b)

	var act_b := Button.new()
	act_b.name = "BuildActivate_" + bid
	act_b.text = ThemeTokens.tx("Активувати", "Activate")
	act_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_b.custom_minimum_size = Vector2(0, fav_sq)
	act_b.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(act_b, "selected" if not is_active else "primary", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(act_b, "check", 16, false)
	act_b.pressed.connect(func(): load_build_requested.emit(bid, true))
	act_row.add_child(act_b)

	var dup_b := Button.new()
	dup_b.name = "BuildDup_" + bid
	dup_b.text = ""
	dup_b.tooltip_text = ThemeTokens.tx("Дублювати збірку", "Duplicate build")
	dup_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
	ThemeTokens.apply_button(dup_b, "ghost", 8, 5, 4)
	ThemeTokens.set_button_icon(dup_b, "copy", 18, true)
	dup_b.pressed.connect(func(): duplicate_build_requested.emit(bid))
	act_row.add_child(dup_b)

	var ren_b := Button.new()
	ren_b.name = "BuildRen_" + bid
	ren_b.text = ""
	ren_b.tooltip_text = ThemeTokens.tx("Перейменувати", "Rename")
	ren_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
	ThemeTokens.apply_button(ren_b, "ghost", 8, 5, 4)
	ThemeTokens.set_button_icon(ren_b, "edit", 18, true)
	ren_b.pressed.connect(func():
		_confirm_delete_id = ""
		_renaming_build_id = bid
		_rebuild_ui()
	)
	act_row.add_child(ren_b)

	var del_b := Button.new()
	del_b.name = "BuildDel_" + bid
	del_b.text = ""
	del_b.tooltip_text = ThemeTokens.tx("Видалити з підтвердженням", "Delete (with confirmation)")
	del_b.custom_minimum_size = Vector2(fav_sq, fav_sq)
	ThemeTokens.apply_button(del_b, "danger", 8, 5, 4)
	ThemeTokens.set_button_icon(del_b, "close", 18, true)
	del_b.pressed.connect(func():
		_renaming_build_id = ""
		_confirm_delete_id = bid
		_rebuild_ui()
	)
	act_row.add_child(del_b)


# ==============================================================================
# STAGE 8-F: DESIGN CODE EXPORT & VALIDATED IMPORT
# ==============================================================================
func _build_design_code_card(en: bool) -> void:
	var card := PanelContainer.new()
	card.name = "DesignCodeCard"
	card.add_theme_stylebox_override("panel", ThemeTokens.style_card(false, ThemeTokens.gap(10), ThemeTokens.gap(10)))
	_body_box.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", ThemeTokens.gap(7))
	card.add_child(cv)

	cv.add_child(ThemeTokens.make_label(
		ThemeTokens.tx("КОД ДИЗАЙНУ (ЕКСПОРТ / ІМПОРТ)", "DESIGN CODE (EXPORT / IMPORT)"),
		ThemeTokens.fs(14), ThemeTokens.accent(), "mono"
	))

	var code_input := LineEdit.new()
	code_input.name = "DesignCodeInput"
	code_input.placeholder_text = "DW1-..."
	code_input.text = _last_exported_code
	code_input.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(42))
	code_input.add_theme_font_override("font", ThemeTokens.font_mono())
	code_input.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.style_line_edit(code_input)
	cv.add_child(code_input)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	cv.add_child(row)

	var bh := ThemeTokens.btn_h(40)
	var exp_btn := Button.new()
	exp_btn.name = "ExportDesignCodeBtn"
	exp_btn.text = ThemeTokens.tx("Експорт", "Export")
	exp_btn.tooltip_text = ThemeTokens.tx("Згенерувати компактний код і скопіювати в буфер", "Generate compact code and copy to clipboard")
	exp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exp_btn.custom_minimum_size = Vector2(0, bh)
	exp_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(exp_btn, "selected", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(exp_btn, "copy", 17, false)
	exp_btn.pressed.connect(func():
		if _working_config == null:
			return
		if not FullVersion.style_allowed(_working_config.is_factory()):
			FullVersion.show_offer()
			return
		var code := DesignCodeScript.encode(_working_config)
		_last_exported_code = code
		DesignCodeScript.copy_to_clipboard(code)
		code_input.text = code
		_code_status_msg = ThemeTokens.tx("Скопійовано код (%d симв.)", "Copied code (%d chars)") % code.length()
		_code_status_color = ThemeTokens.success()
		_rebuild_ui()
	)
	row.add_child(exp_btn)

	var paste_btn := Button.new()
	paste_btn.name = "PasteDesignCodeBtn"
	paste_btn.text = ThemeTokens.tx("Вставити", "Paste")
	paste_btn.custom_minimum_size = Vector2(0, bh)
	paste_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(paste_btn, "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(paste_btn, "paste", 17, false)
	paste_btn.pressed.connect(func():
		var clip := DesignCodeScript.paste_from_clipboard()
		if not clip.is_empty():
			code_input.text = clip
			_last_exported_code = clip
	)
	row.add_child(paste_btn)

	var imp_btn := Button.new()
	imp_btn.name = "ImportDesignCodeBtn"
	imp_btn.text = ThemeTokens.tx("Імпорт", "Import")
	imp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imp_btn.custom_minimum_size = Vector2(0, bh)
	imp_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(imp_btn, "primary", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(imp_btn, "check", 17, false)
	imp_btn.pressed.connect(func():
		var raw := code_input.text.strip_edges()
		if raw.is_empty():
			raw = DesignCodeScript.paste_from_clipboard()
		var res := DesignCodeScript.decode(raw, _drone_preset_idx, true)
		if bool(res.get("ok", false)):
			_last_exported_code = raw
			var warns: Array = res.get("warnings", [])
			_code_status_msg = (ThemeTokens.tx("Імпортовано (%d заув.)", "Imported (%d warnings)") % warns.size()) if not warns.is_empty() \
					else ThemeTokens.tx("Код дизайну успішно імпортовано!", "Design code imported!")
			_code_status_color = ThemeTokens.warning() if not warns.is_empty() else ThemeTokens.success()
			design_code_imported.emit(res)
		else:
			_code_status_msg = str(res.get("error_en" if en else "error_ua", "Invalid code"))
			_code_status_color = ThemeTokens.error()
			_rebuild_ui()
	)
	row.add_child(imp_btn)

	if not _code_status_msg.is_empty():
		var st_lbl := ThemeTokens.make_label(_code_status_msg, ThemeTokens.fs(13), _code_status_color, "mono")
		st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(st_lbl)


# ==============================================================================
# ASYNC REAL 3D STUDIO THUMBNAIL BINDING
# ==============================================================================
func _bind_thumbnail(rect: TextureRect, cache_key: String, preset_idx: int, cfg: ConfigScript) -> void:
	if _thumb_renderer == null or not is_instance_valid(_thumb_renderer):
		return
	var cached := _thumb_renderer.request_thumbnail(cache_key, preset_idx, cfg)
	if cached != null:
		rect.texture = cached
		return
	if not _thumb_targets.has(cache_key):
		_thumb_targets[cache_key] = []
	(_thumb_targets[cache_key] as Array).append(rect)


func _on_thumbnail_ready(cache_key: String, tex: ImageTexture) -> void:
	if tex == null or not _thumb_targets.has(cache_key):
		return
	for raw_r in (_thumb_targets[cache_key] as Array):
		var tr := raw_r as TextureRect
		if tr != null and is_instance_valid(tr):
			tr.texture = tex
	_thumb_targets.erase(cache_key)
