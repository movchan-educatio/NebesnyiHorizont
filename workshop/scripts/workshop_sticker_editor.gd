class_name WorkshopStickerEditor
extends VBoxContainer

## Full-featured Sticker & Custom Text Editor Widget for DRONE WORKSHOP (Section 9).
## Features:
##   - Ordered Layer Stack (Select, Move Up/Down, Duplicate, Delete, Clear All)
##   - 15 Categories (14 graphic SVG categories + UA/EN Custom Text creator)
##   - 3D Surface click-to-place mode, 6 Surface Face quick focus, Position X/Y with
##     Fine Step + Snap-to-Center, Scale, Rotation, Flip H/V, Mirror-X Symmetry,
##     Color/Tint toggle, Opacity, 4 Vinyl Finishes (Matte/Gloss/Metallic/Reflective),
##     Copy to another compatible drone part, and Undo/Redo shortcuts.

signal sticker_added(params: Dictionary)
signal sticker_live_updated(uid: String, patch: Dictionary)
signal sticker_committed(uid: String, patch: Dictionary)
signal sticker_selected(uid: String)
signal sticker_removed(uid: String)
signal sticker_duplicated(uid: String)
signal sticker_moved(uid: String, delta: int)
signal sticker_copy_to_zone_requested(uid: String, target_zone: String)
signal sticker_face_focus_requested(face_id: int)
signal stickers_cleared()
signal place_3d_mode_toggled(active: bool)
signal undo_requested()
signal redo_requested()

const ThemeTokens = preload("res://workshop/scripts/workshop_theme.gd")
const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const TextRenderer = preload("res://workshop/scripts/workshop_text_renderer.gd")
const StickerManager = preload("res://workshop/scripts/drone_sticker_manager.gd")

const QUICK_COLORS: Array[String] = [
	"#F5F7F8", "#16191D", "#D92332", "#FF671D", "#FFE100",
	"#168AFF", "#36D9FF", "#B7FF21", "#FF2E91", "#C7AA72",
]

var _stickers: Array = []
var _selected_uid: String = ""
var _active_cat: String = "freestyle"
var _compatible_zones: Array[String] = []
var _place_3d_active: bool = false
var _fine_step: bool = false
var _can_undo: bool = false
var _can_redo: bool = false
var _suppress: bool = false

# Persistent draft state for Custom Text creator
var _text_draft: Dictionary = {
	"text": "FREESTYLE",
	"font_id": "unbounded",
	"color": "#F5F7F8",
	"outline_enabled": true,
	"outline_color": "#101318",
	"outline_width": 5,
	"align": "center",
	"badge_bg": false,
	"badge_color": "#16191D",
}

var _text_preview_rect: TextureRect = null


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", ThemeTokens.gap(9))


func set_state(stickers: Array, selected_uid: String, compatible_zones: Array[String],
		place_3d_active: bool, can_undo: bool, can_redo: bool) -> void:
	_stickers = stickers.duplicate(true)
	_selected_uid = selected_uid
	_compatible_zones = compatible_zones.duplicate()
	_place_3d_active = place_3d_active
	_can_undo = can_undo
	_can_redo = can_redo

	# Sync custom text draft when an existing text sticker is selected
	var sel := _get_selected_layer()
	if not sel.is_empty() and str(sel.get("type", "")) == "text":
		for k in ["text", "font_id", "color", "outline_enabled", "outline_color",
				"outline_width", "align", "badge_bg", "badge_color"]:
			if sel.has(k):
				_text_draft[k] = sel[k]

	if is_node_ready():
		_rebuild_all()


func set_place_3d_active(active: bool) -> void:
	_place_3d_active = active
	if is_node_ready():
		_rebuild_all()


func _ready() -> void:
	_rebuild_all()


func _get_selected_layer() -> Dictionary:
	for raw in _stickers:
		if raw is Dictionary and str((raw as Dictionary).get("uid", "")) == _selected_uid:
			return raw as Dictionary
	return {}


func _rebuild_all() -> void:
	for ch in get_children():
		ch.queue_free()
	_text_preview_rect = null
	_build_ui()


func _build_ui() -> void:
	var en := ThemeTokens.is_en()

	# --------------------------------------------------------- Top Action Bar (Count + Undo/Redo + 3D Place)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(top_row)

	var cnt_lbl := ThemeTokens.make_label(
			ThemeTokens.tx("ШАРИ: %d / 32", "LAYERS: %d / 32") % _stickers.size(),
			ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	cnt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(cnt_lbl)

	var ur_h := ThemeTokens.btn_h(40)
	var u_btn := Button.new()
	u_btn.name = "StickerUndoBtn"
	u_btn.text = ""
	u_btn.disabled = not _can_undo
	u_btn.custom_minimum_size = Vector2(ur_h, ur_h)
	ThemeTokens.apply_button(u_btn, "ghost", 8, 6, 4)
	ThemeTokens.set_button_icon(u_btn, "undo", 19, true)
	u_btn.pressed.connect(func(): undo_requested.emit())
	top_row.add_child(u_btn)

	var r_btn := Button.new()
	r_btn.name = "StickerRedoBtn"
	r_btn.text = ""
	r_btn.disabled = not _can_redo
	r_btn.custom_minimum_size = Vector2(ur_h, ur_h)
	ThemeTokens.apply_button(r_btn, "ghost", 8, 6, 4)
	ThemeTokens.set_button_icon(r_btn, "redo", 19, true)
	r_btn.pressed.connect(func(): redo_requested.emit())
	top_row.add_child(r_btn)

	# --------------------------------------------------------- 1. Layer Stack
	if not _stickers.is_empty():
		_build_layer_stack(en)
		add_child(_make_sep())

	# --------------------------------------------------------- 2. Selected Layer Inspector
	var sel := _get_selected_layer()
	if not sel.is_empty():
		_build_selected_layer_controls(sel, en)
		add_child(_make_sep())

	# --------------------------------------------------------- 3. 15-Category Sticker Library + Custom Text
	add_child(ThemeTokens.make_section_header(
			ThemeTokens.tx("ДОДАТИ НАКЛЕЙКУ / ТЕКСТ", "ADD STICKER / TEXT")))

	var cat_flow := HFlowContainer.new()
	cat_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	cat_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(cat_flow)

	for cid in StickerLib.CATEGORY_ORDER:
		var cb := Button.new()
		cb.name = "StkCat_" + cid
		cb.text = StickerLib.get_category_label(cid, en)
		cb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		cb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(cb, "selected" if cid == _active_cat else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		cb.pressed.connect(func():
			_active_cat = cid
			_rebuild_all()
		)
		cat_flow.add_child(cb)

	if _active_cat == "custom_text":
		_build_custom_text_creator(en)
	else:
		_build_graphic_sticker_grid(en)


# ==============================================================================
# 1. LAYER STACK
# ==============================================================================
func _build_layer_stack(en: bool) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", ThemeTokens.gap(5))
	add_child(box)

	var act_sq := ThemeTokens.btn_h(40)
	# Show topmost layer first (Photoshop / Forza ordering)
	for rev_i in range(_stickers.size() - 1, -1, -1):
		var layer := _stickers[rev_i] as Dictionary
		var uid := str(layer.get("uid", ""))
		var is_sel := (uid == _selected_uid)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", ThemeTokens.gap(4))
		box.add_child(row)

		var sel_btn := Button.new()
		sel_btn.name = "LayerSelect_" + uid
		sel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_btn.custom_minimum_size = Vector2(0, act_sq)
		sel_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_btn.clip_text = true
		sel_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		var face_tag := StickerManager.get_face_label(int(layer.get("face", 0)), en, true)
		var sym_tag := " · SYM" if bool(layer.get("symmetry", false)) else ""
		sel_btn.text = "%d. %s [%s%s]" % [rev_i + 1, StickerManager.get_layer_display_name(layer, en), face_tag, sym_tag]
		ThemeTokens.apply_button(sel_btn, "selected" if is_sel else "default", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
		sel_btn.pressed.connect(func(): sticker_selected.emit(uid))
		row.add_child(sel_btn)

		var up_btn := Button.new()
		up_btn.text = ""
		up_btn.disabled = (rev_i == _stickers.size() - 1)
		up_btn.custom_minimum_size = Vector2(ThemeTokens.sz(36, 34), act_sq)
		ThemeTokens.apply_button(up_btn, "ghost", 7, 4, 4)
		ThemeTokens.set_button_icon(up_btn, "up", 17, true)
		up_btn.pressed.connect(func(): sticker_moved.emit(uid, 1))
		row.add_child(up_btn)

		var dn_btn := Button.new()
		dn_btn.text = ""
		dn_btn.disabled = (rev_i == 0)
		dn_btn.custom_minimum_size = Vector2(ThemeTokens.sz(36, 34), act_sq)
		ThemeTokens.apply_button(dn_btn, "ghost", 7, 4, 4)
		ThemeTokens.set_button_icon(dn_btn, "down", 17, true)
		dn_btn.pressed.connect(func(): sticker_moved.emit(uid, -1))
		row.add_child(dn_btn)

		var dup_btn := Button.new()
		dup_btn.text = ""
		dup_btn.tooltip_text = ThemeTokens.tx("Дублювати шар", "Duplicate layer")
		dup_btn.custom_minimum_size = Vector2(ThemeTokens.sz(36, 34), act_sq)
		ThemeTokens.apply_button(dup_btn, "ghost", 7, 4, 4)
		ThemeTokens.set_button_icon(dup_btn, "copy", 17, true)
		dup_btn.pressed.connect(func(): sticker_duplicated.emit(uid))
		row.add_child(dup_btn)

		var del_btn := Button.new()
		del_btn.text = ""
		del_btn.tooltip_text = ThemeTokens.tx("Видалити", "Delete")
		del_btn.custom_minimum_size = Vector2(ThemeTokens.sz(36, 34), act_sq)
		ThemeTokens.apply_button(del_btn, "danger", 7, 4, 4)
		ThemeTokens.set_button_icon(del_btn, "close", 17, true)
		del_btn.pressed.connect(func(): sticker_removed.emit(uid))
		row.add_child(del_btn)

	if _stickers.size() > 1:
		var clr_btn := Button.new()
		clr_btn.text = ThemeTokens.tx("Видалити всі наклейки", "Clear All Stickers")
		clr_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		clr_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(clr_btn, "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(clr_btn, "close", 17, false)
		clr_btn.pressed.connect(func(): stickers_cleared.emit())
		box.add_child(clr_btn)


# ==============================================================================
# 2. SELECTED LAYER TRANSFORM & VINYL FINISH CONTROLS
# ==============================================================================
func _build_selected_layer_controls(layer: Dictionary, en: bool) -> void:
	var uid := str(layer["uid"])
	var is_text := (str(layer.get("type", "decal")) == "text")

	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("НАЛАШТУВАННЯ ШАРУ", "SELECTED LAYER CONTROLS")))

	# Direct 3D placement toggle button
	var place_btn := Button.new()
	place_btn.name = "Sticker3DPlaceBtn"
	place_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
	place_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	place_btn.text = (ThemeTokens.tx("Клікніть по 3D-дрону (АКТИВНО)", "Click 3D Drone Surface (ACTIVE)")
			if _place_3d_active else ThemeTokens.tx("Перемістити кліком по 3D-моделі", "Place by Clicking 3D Model"))
	ThemeTokens.apply_button(place_btn, "primary" if _place_3d_active else "selected", 8, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(place_btn, "crosshair", 19, false)
	place_btn.pressed.connect(func():
		_place_3d_active = not _place_3d_active
		place_3d_mode_toggled.emit(_place_3d_active)
		_rebuild_all()
	)
	add_child(place_btn)

	# 6-Face quick selector (with camera focus)
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ПОВЕРХНЯ ПРОЄКЦІЇ", "PROJECTION SURFACE")))

	var face_flow := HFlowContainer.new()
	face_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	face_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(face_flow)

	var cur_face := int(layer.get("face", 0))
	for fid in StickerManager.FACE_ORDER:
		var fb := Button.new()
		fb.name = "StkFace_%d" % fid
		fb.text = StickerManager.get_face_label(fid, en, true)
		fb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		fb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(fb, "selected" if fid == cur_face else "ghost", 8, ThemeTokens.gap(10), ThemeTokens.gap(4))
		fb.pressed.connect(func():
			sticker_committed.emit(uid, {"face": fid})
			sticker_face_focus_requested.emit(fid)
		)
		face_flow.add_child(fb)

	# Precision & Center Snap row
	var snap_row := HBoxContainer.new()
	snap_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(snap_row)

	var center_btn := Button.new()
	center_btn.name = "StickerSnapCenterBtn"
	center_btn.text = ThemeTokens.tx("По центру", "Snap Center")
	center_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	center_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(center_btn, "default", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(center_btn, "crosshair", 17, false)
	center_btn.pressed.connect(func():
		sticker_committed.emit(uid, {"pos_u": 0.0, "pos_v": 0.0, "rotation_deg": 0.0})
	)
	snap_row.add_child(center_btn)

	var fine_btn := Button.new()
	fine_btn.name = "StickerFineStepBtn"
	fine_btn.text = ThemeTokens.tx("Точний крок", "Fine Step")
	fine_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fine_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	fine_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
	ThemeTokens.apply_button(fine_btn, "selected" if _fine_step else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	fine_btn.pressed.connect(func():
		_fine_step = not _fine_step
		_rebuild_all()
	)
	snap_row.add_child(fine_btn)

	# Transform Sliders (60 FPS live preview on value_changed, baked commit on drag_ended!)
	var pos_step := 0.004 if _fine_step else 0.012
	var scale_step := 0.005 if _fine_step else 0.015
	var rot_step := 1.0 if _fine_step else 5.0

	_add_live_slider(uid, "pos_u", ThemeTokens.tx("Позиція X", "Position X"),
			-0.46, 0.46, pos_step, float(layer.get("pos_u", 0.0)), "%.2f")
	_add_live_slider(uid, "pos_v", ThemeTokens.tx("Позиція Y", "Position Y"),
			-0.46, 0.46, pos_step, float(layer.get("pos_v", 0.0)), "%.2f")
	_add_live_slider(uid, "scale", ThemeTokens.tx("Масштаб", "Scale"),
			0.05, 0.65, scale_step, float(layer.get("scale", 0.22)), "%.2f")
	_add_live_slider(uid, "rotation_deg", ThemeTokens.tx("Поворот", "Rotation"),
			-180.0, 180.0, rot_step, float(layer.get("rotation_deg", 0.0)), "%d°")
	_add_live_slider(uid, "opacity", ThemeTokens.tx("Прозорість", "Opacity"),
			0.10, 1.0, 0.02, float(layer.get("opacity", 1.0)), "%.0f%%", 100.0)

	# Flip H / Flip V / Mirror Symmetry toggles
	var tog_row := HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	add_child(tog_row)

	var fh := bool(layer.get("flip_h", false))
	var fv := bool(layer.get("flip_v", false))
	var sym := bool(layer.get("symmetry", false))

	var b_fh := Button.new()
	b_fh.text = ThemeTokens.tx("Дзерк. H", "Flip H")
	b_fh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_fh.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	b_fh.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(b_fh, "selected" if fh else "ghost", 8, ThemeTokens.gap(6), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(b_fh, "flip_h", 17, false)
	b_fh.pressed.connect(func(): sticker_committed.emit(uid, {"flip_h": not fh}))
	tog_row.add_child(b_fh)

	var b_fv := Button.new()
	b_fv.text = ThemeTokens.tx("Дзерк. V", "Flip V")
	b_fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_fv.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	b_fv.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(b_fv, "selected" if fv else "ghost", 8, ThemeTokens.gap(6), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(b_fv, "flip_v", 17, false)
	b_fv.pressed.connect(func(): sticker_committed.emit(uid, {"flip_v": not fv}))
	tog_row.add_child(b_fv)

	var b_sym := Button.new()
	b_sym.name = "StickerSymmetryBtn"
	b_sym.text = ThemeTokens.tx("Симетрія", "Symmetry")
	b_sym.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sym.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	b_sym.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(b_sym, "selected" if sym else "ghost", 8, ThemeTokens.gap(6), ThemeTokens.gap(4))
	ThemeTokens.set_button_icon(b_sym, "symmetry", 17, false)
	b_sym.pressed.connect(func(): sticker_committed.emit(uid, {"symmetry": not sym}))
	tog_row.add_child(b_sym)

	# Color / Tint selector for graphic decals
	if not is_text:
		var use_tint := bool(layer.get("use_tint", false))
		var t_row := HBoxContainer.new()
		t_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
		add_child(t_row)

		var t_lbl := ThemeTokens.make_label(ThemeTokens.tx("КОЛІР НАКЛЕЙКИ", "STICKER COLOR"), ThemeTokens.fs(13), ThemeTokens.text_muted(), "mono")
		t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_row.add_child(t_lbl)

		var orig_btn := Button.new()
		orig_btn.text = ThemeTokens.tx("Оригінал", "Original")
		orig_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
		orig_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(orig_btn, "selected" if not use_tint else "ghost", 7, ThemeTokens.gap(10), ThemeTokens.gap(3))
		orig_btn.pressed.connect(func(): sticker_committed.emit(uid, {"use_tint": false}))
		t_row.add_child(orig_btn)

		var sw_grid := GridContainer.new()
		sw_grid.columns = 5
		sw_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
		sw_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
		add_child(sw_grid)
		var cur_hex := PaletteScript.normalize_hex(str(layer.get("color", "#F5F7F8")))
		var sw_h := ThemeTokens.sz(36, 32)
		for hx in QUICK_COLORS:
			var sw := Button.new()
			sw.custom_minimum_size = Vector2(sw_h, sw_h)
			sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var c := PaletteScript.parse_hex(hx)
			var is_c := use_tint and hx == cur_hex
			var sb := ThemeTokens.style_panel(c, Color.WHITE if is_c else ThemeTokens.border_strong(), 6, 0, 0, 3 if is_c else 1)
			sw.add_theme_stylebox_override("normal", sb)
			sw.add_theme_stylebox_override("hover", ThemeTokens.style_panel(c, ThemeTokens.accent(), 6, 0, 0, 2))
			sw.add_theme_stylebox_override("pressed", sb)
			sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			sw.pressed.connect(func(): sticker_committed.emit(uid, {"use_tint": true, "color": hx}))
			sw_grid.add_child(sw)

	# 4 Vinyl Coating Finishes
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ПОКРИТТЯ ВІНІЛУ", "VINYL COATING FINISH")))

	var fin_grid := GridContainer.new()
	fin_grid.columns = 2
	fin_grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	fin_grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(fin_grid)

	var cur_fin := str(layer.get("finish", "gloss_vinyl"))
	for fin_id in StickerManager.VINYL_FINISH_ORDER:
		var fb := Button.new()
		fb.name = "VinylFinish_" + fin_id
		fb.text = StickerManager.get_vinyl_finish_label(fin_id, en)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		fb.add_theme_font_size_override("font_size", ThemeTokens.fs(14))
		ThemeTokens.apply_button(fb, "selected" if fin_id == cur_fin else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
		fb.pressed.connect(func(): sticker_committed.emit(uid, {"finish": fin_id}))
		fin_grid.add_child(fb)

	# Copy to another compatible part
	if _compatible_zones.size() > 1:
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОПІЮВАТИ НА ІНШУ ДЕТАЛЬ", "COPY TO COMPATIBLE PART")))

		var cp_flow := HFlowContainer.new()
		cp_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
		cp_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
		add_child(cp_flow)

		var cur_zone := str(layer.get("target_zone", ""))
		for zid in _compatible_zones:
			if zid == cur_zone:
				continue
			var zb := Button.new()
			zb.name = "CopyToZone_" + zid
			zb.text = PartClassifier.get_zone_label(zid, en)
			zb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(38))
			zb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
			ThemeTokens.apply_button(zb, "ghost", 7, ThemeTokens.gap(8), ThemeTokens.gap(4))
			ThemeTokens.set_button_icon(zb, "copy", 16, false)
			zb.pressed.connect(func(): sticker_copy_to_zone_requested.emit(uid, zid))
			cp_flow.add_child(zb)


func _add_live_slider(uid: String, field: String, title: String,
		min_v: float, max_v: float, step_v: float, cur_v: float,
		fmt: String, disp_mult: float = 1.0) -> void:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", ThemeTokens.gap(2))
	add_child(wrap)

	var hdr := HBoxContainer.new()
	wrap.add_child(hdr)
	var lbl := ThemeTokens.make_label(title, ThemeTokens.fs(14), ThemeTokens.text_secondary(), "ui")
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	var v_lbl := ThemeTokens.make_label(fmt % (cur_v * disp_mult), ThemeTokens.fs(14), ThemeTokens.accent(), "mono")
	hdr.add_child(v_lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0, ThemeTokens.sz(30, 28))
	ThemeTokens.style_slider(sl)
	_suppress = true
	sl.set_value_no_signal(cur_v)
	_suppress = false
	sl.value_changed.connect(func(v: float):
		if _suppress: return
		v_lbl.text = fmt % (v * disp_mult)
		sticker_live_updated.emit(uid, {field: v})
	)
	sl.drag_ended.connect(func(_changed: bool):
		sticker_committed.emit(uid, {field: sl.value})
	)
	wrap.add_child(sl)


# ==============================================================================
# 3A. GRAPHIC STICKERS GRID (14 CATEGORIES)
# ==============================================================================
func _build_graphic_sticker_grid(en: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 2 if ThemeTokens.is_volt_style() else 3
	grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(grid)

	var items := StickerLib.get_stickers_by_category(_active_cat)
	var card_h := ThemeTokens.sz(94, 82)
	var icon_h := ThemeTokens.sz(52, 46)
	for item in items:
		var sid := str(item["id"])
		var btn := Button.new()
		btn.name = "StickerPick_" + sid
		btn.custom_minimum_size = Vector2(0, card_h)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.tooltip_text = str(item["en" if en else "ua"])
		ThemeTokens.apply_button(btn, "default", 9, 5, 5)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 6
		vb.offset_right = -6
		vb.offset_top = 5
		vb.offset_bottom = -5
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", ThemeTokens.gap(4))
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vb)

		var tr := TextureRect.new()
		tr.texture = StickerLib.get_sticker_texture(sid, 0)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(icon_h, icon_h)
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(tr)

		var nm := ThemeTokens.make_label(str(item["en" if en else "ua"]), ThemeTokens.fs(13), ThemeTokens.text_secondary(), "ui")
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(nm)

		btn.pressed.connect(func():
			sticker_added.emit({
				"type": "decal",
				"sticker_id": sid,
				"category": str(item["category"]),
				"use_tint": bool(item.get("tintable", false)),
				"color": str(item.get("default_color", "#F5F7F8")),
				"scale": 0.22,
				"finish": "gloss_vinyl",
			})
		)
		grid.add_child(btn)


# ==============================================================================
# 3B. CUSTOM TEXT STICKER CREATOR (UA + EN, 5 FONTS, OUTLINE, ALIGNMENT)
# ==============================================================================
func _build_custom_text_creator(en: bool) -> void:
	var sel := _get_selected_layer()
	var editing_existing_text := (not sel.is_empty() and str(sel.get("type", "")) == "text")

	# Live rendered preview banner
	var prev_panel := PanelContainer.new()
	prev_panel.add_theme_stylebox_override("panel", ThemeTokens.style_panel(
			ThemeTokens.bg_secondary(), ThemeTokens.border_strong(), 9, 8, 8))
	add_child(prev_panel)

	_text_preview_rect = TextureRect.new()
	_text_preview_rect.custom_minimum_size = Vector2(0, ThemeTokens.sz(76, 66))
	_text_preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_text_preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_text_preview_rect.texture = TextRenderer.render_text_texture(_text_draft, 0)
	prev_panel.add_child(_text_preview_rect)

	# Text input (supports full Ukrainian + Latin Unicode)
	var inp := LineEdit.new()
	inp.name = "CustomTextInput"
	inp.placeholder_text = ThemeTokens.tx("Позивний, номер або напис (UA / EN)...", "Callsign, number or text (UA / EN)...")
	inp.text = str(_text_draft["text"])
	inp.max_length = 28
	inp.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(44))
	inp.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	inp.add_theme_font_override("font", ThemeTokens.font_ui_bold())
	ThemeTokens.style_line_edit(inp)
	inp.text_changed.connect(func(new_t: String):
		_text_draft["text"] = new_t
		_refresh_text_preview()
		if editing_existing_text:
			sticker_live_updated.emit(_selected_uid, {"text": new_t})
	)
	inp.text_submitted.connect(func(new_t: String):
		_text_draft["text"] = new_t
		if editing_existing_text:
			sticker_committed.emit(_selected_uid, {"text": new_t})
		else:
			_emit_add_text_sticker()
	)
	add_child(inp)

	# Quick Callsign / Number Presets
	var q_flow := HFlowContainer.new()
	q_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	q_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(q_flow)

	for qc in TextRenderer.QUICK_CALLSIGNS:
		var txt_val := str(qc["en" if en else "ua"])
		var qb := Button.new()
		qb.text = txt_val
		qb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(36))
		qb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(qb, "ghost", 7, ThemeTokens.gap(9), ThemeTokens.gap(3))
		qb.pressed.connect(func():
			_text_draft["text"] = txt_val
			inp.text = txt_val
			_refresh_text_preview()
			if editing_existing_text:
				sticker_committed.emit(_selected_uid, {"text": txt_val})
		)
		q_flow.add_child(qb)

	# Font Selection (5 UA+EN fonts)
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("ШРИФТ (UA + EN)", "FONT (UA + EN)")))

	var f_flow := HFlowContainer.new()
	f_flow.add_theme_constant_override("h_separation", ThemeTokens.gap(5))
	f_flow.add_theme_constant_override("v_separation", ThemeTokens.gap(5))
	add_child(f_flow)

	var cur_font := str(_text_draft["font_id"])
	for fid in TextRenderer.FONT_ORDER:
		var fb := Button.new()
		fb.name = "TextFont_" + fid
		fb.text = TextRenderer.get_font_label(fid, en)
		fb.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(38))
		fb.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(fb, "selected" if fid == cur_font else "ghost", 7, ThemeTokens.gap(9), ThemeTokens.gap(4))
		fb.pressed.connect(func():
			_text_draft["font_id"] = fid
			if editing_existing_text:
				sticker_committed.emit(_selected_uid, {"font_id": fid})
			_rebuild_all()
		)
		f_flow.add_child(fb)

	# Text Color Swatches
	add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОЛІР ТЕКСТУ", "TEXT COLOR")))
	_add_text_color_strip("color", editing_existing_text)

	# Outline Toggle + Width + Outline Color
	var ol_row := HBoxContainer.new()
	ol_row.add_theme_constant_override("separation", ThemeTokens.gap(6))
	add_child(ol_row)

	var ol_on := bool(_text_draft["outline_enabled"])
	var ol_btn := Button.new()
	ol_btn.text = ThemeTokens.tx("Обведення: УВІМК", "Outline: ON") if ol_on else ThemeTokens.tx("Обведення: ВИМК", "Outline: OFF")
	ol_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ol_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	ol_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(ol_btn, "selected" if ol_on else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	ol_btn.pressed.connect(func():
		_text_draft["outline_enabled"] = not ol_on
		if editing_existing_text:
			sticker_committed.emit(_selected_uid, {"outline_enabled": not ol_on})
		_rebuild_all()
	)
	ol_row.add_child(ol_btn)

	var bg_on := bool(_text_draft["badge_bg"])
	var bg_btn := Button.new()
	bg_btn.text = ThemeTokens.tx("Плашка: УВІМК", "Plate: ON") if bg_on else ThemeTokens.tx("Плашка: ВИМК", "Plate: OFF")
	bg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
	bg_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
	ThemeTokens.apply_button(bg_btn, "selected" if bg_on else "ghost", 8, ThemeTokens.gap(8), ThemeTokens.gap(4))
	bg_btn.pressed.connect(func():
		_text_draft["badge_bg"] = not bg_on
		if editing_existing_text:
			sticker_committed.emit(_selected_uid, {"badge_bg": not bg_on})
		_rebuild_all()
	)
	ol_row.add_child(bg_btn)

	if ol_on:
		add_child(ThemeTokens.make_section_header(ThemeTokens.tx("КОЛІР ОБВЕДЕННЯ", "OUTLINE COLOR")))
		_add_text_color_strip("outline_color", editing_existing_text)

	# Alignment row (Left / Center / Right)
	var al_row := HBoxContainer.new()
	al_row.add_theme_constant_override("separation", ThemeTokens.gap(5))
	add_child(al_row)
	var cur_al := str(_text_draft["align"])
	for al in [["left", "Ліво", "Left", "align_left"], ["center", "Центр", "Center", "align_center"], ["right", "Право", "Right", "align_right"]]:
		var aid := str(al[0])
		var ab := Button.new()
		ab.text = str(al[2 if en else 1])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(40))
		ab.add_theme_font_size_override("font_size", ThemeTokens.fs(13))
		ThemeTokens.apply_button(ab, "selected" if aid == cur_al else "ghost", 8, ThemeTokens.gap(7), ThemeTokens.gap(4))
		ThemeTokens.set_button_icon(ab, str(al[3]), 17, false)
		ab.pressed.connect(func():
			_text_draft["align"] = aid
			if editing_existing_text:
				sticker_committed.emit(_selected_uid, {"align": aid})
			_rebuild_all()
		)
		al_row.add_child(ab)

	# Add / Update primary action button
	var add_btn := Button.new()
	add_btn.name = "AddCustomTextStickerBtn"
	add_btn.text = ThemeTokens.tx("Додати напис на дрон", "Add Text Sticker to Drone")
	add_btn.custom_minimum_size = Vector2(0, ThemeTokens.btn_h(46))
	add_btn.add_theme_font_size_override("font_size", ThemeTokens.fs(15))
	ThemeTokens.apply_button(add_btn, "primary", 9, ThemeTokens.gap(12), ThemeTokens.gap(6))
	ThemeTokens.set_button_icon(add_btn, "plus", 19, false)
	add_btn.pressed.connect(_emit_add_text_sticker)
	add_child(add_btn)


func _add_text_color_strip(field: String, update_selected: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", ThemeTokens.gap(6))
	grid.add_theme_constant_override("v_separation", ThemeTokens.gap(6))
	add_child(grid)
	var cur_hex := PaletteScript.normalize_hex(str(_text_draft.get(field, "#F5F7F8")))
	var sw_h := ThemeTokens.sz(36, 32)
	for hx in QUICK_COLORS:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(sw_h, sw_h)
		sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := PaletteScript.parse_hex(hx)
		var is_c := (hx == cur_hex)
		var sb := ThemeTokens.style_panel(c, Color.WHITE if is_c else ThemeTokens.border_strong(), 6, 0, 0, 3 if is_c else 1)
		sw.add_theme_stylebox_override("normal", sb)
		sw.add_theme_stylebox_override("hover", ThemeTokens.style_panel(c, ThemeTokens.accent(), 6, 0, 0, 2))
		sw.add_theme_stylebox_override("pressed", sb)
		sw.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		sw.pressed.connect(func():
			_text_draft[field] = hx
			_refresh_text_preview()
			if update_selected:
				sticker_committed.emit(_selected_uid, {field: hx})
			_rebuild_all()
		)
		grid.add_child(sw)


func _refresh_text_preview() -> void:
	if _text_preview_rect != null and is_instance_valid(_text_preview_rect):
		_text_preview_rect.texture = TextRenderer.render_text_texture(_text_draft, 0)


func _emit_add_text_sticker() -> void:
	var txt := str(_text_draft.get("text", "")).strip_edges()
	if txt.is_empty():
		txt = "FREESTYLE"
	var p := _text_draft.duplicate(true)
	p["type"] = "text"
	p["category"] = "custom_text"
	p["sticker_id"] = "custom_text"
	p["text"] = txt
	p["scale"] = 0.16
	p["finish"] = "gloss_vinyl"
	sticker_added.emit(p)


func _make_sep() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeTokens.border()
	sb.content_margin_top = 1
	sep.add_theme_stylebox_override("separator", sb)
	return sep
