class_name DroneStickerManager
extends RefCounted

## Sticker Placement, Compositing, Vinyl Finish & Caching Engine (Section 9).
##
## Architecture:
##   - Interactive editing: selected sticker renders via the shader's live GPU preview
##     slot at 60 FPS with zero atlas rebuild lag while dragging sliders.
##   - Committed / Flight rendering: ALL stickers (1..32+) composite into a single
##     cached 6-face Texture2DArray pair (`albedo_arr` + `props_arr`) evaluated in
##     ONE O(1) shader pass — zero per-sticker passes, zero Z-fighting, zero bleed.
##   - Persistent disk cache (`user://cache/workshop_stickers/`) stores composited
##     PNG strips separately from JSON design config and rebuilds automatically if absent.

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const PartClassifier = preload("res://workshop/scripts/drone_part_classifier.gd")
const StickerLib = preload("res://workshop/scripts/workshop_sticker_library.gd")
const TextRenderer = preload("res://workshop/scripts/workshop_text_renderer.gd")

const DISK_CACHE_DIR := "user://cache/workshop_stickers"
const MAX_DISK_CACHE_PAIRS := 24
const MAX_MEM_CACHE_ENTRIES := 16

const VINYL_FINISH_ORDER: Array[String] = [
	"matte_vinyl", "gloss_vinyl", "metallic_vinyl", "reflective"
]

const VINYL_FINISHES := {
	"matte_vinyl": {"ua": "Матовий вініл", "en": "Matte Vinyl", "code": 0.00},
	"gloss_vinyl": {"ua": "Глянцевий вініл", "en": "Gloss Vinyl", "code": 0.33},
	"metallic_vinyl": {"ua": "Металік вініл", "en": "Metallic Vinyl", "code": 0.66},
	"reflective": {"ua": "Світловідбивний", "en": "Reflective", "code": 1.00},
}

const FACE_ORDER: Array[int] = [0, 1, 2, 3, 4, 5]

const FACE_META := {
	0: {"ua": "Зверху (+Y)", "en": "Top (+Y)", "short_ua": "Верх", "short_en": "Top", "view": "TOP"},
	1: {"ua": "Знизу (-Y)", "en": "Bottom (-Y)", "short_ua": "Низ", "short_en": "Bottom", "view": "BOTTOM"},
	2: {"ua": "Спереду (-Z)", "en": "Front (-Z)", "short_ua": "Перед", "short_en": "Front", "view": "FRONT"},
	3: {"ua": "Ззаду (+Z)", "en": "Rear (+Z)", "short_ua": "Зад", "short_en": "Rear", "view": "BACK"},
	4: {"ua": "Зліва (-X)", "en": "Left (-X)", "short_ua": "Ліво", "short_en": "Left", "view": "LEFT"},
	5: {"ua": "Справа (+X)", "en": "Right (+X)", "short_ua": "Право", "short_en": "Right", "view": "RIGHT"},
}

## Zones explicitly disallowed from accepting stickers (Section 9: optics, electronics,
## LEDs, fast-spinning propeller blades, and spinning motor shafts/bells).
const DISALLOWED_STICKER_ZONES: Array[String] = [
	"protected_lens",
	"protected_copper",
	"protected_tech",
	"leds",
	"propellers_front",
	"propellers_rear",
	"propellers_tips",
	"motors",
]

static var _empty_albedo_arr: Texture2DArray = null
static var _empty_props_arr: Texture2DArray = null
static var _empty_live_tex: ImageTexture = null
static var _mem_atlas_cache: Dictionary = {} # cache_key -> {"albedo": Texture2DArray, "props": Texture2DArray}
static var _mem_cache_order: Array[String] = []


static func is_zone_sticker_eligible(zone_id: String) -> bool:
	if zone_id.is_empty():
		return false
	if zone_id in DISALLOWED_STICKER_ZONES:
		return false
	return PartClassifier.is_paintable_zone(zone_id)


static func get_vinyl_finish_label(finish_id: String, english: bool = false) -> String:
	var m: Dictionary = VINYL_FINISHES.get(finish_id, VINYL_FINISHES["gloss_vinyl"])
	return str(m["en" if english else "ua"])


static func get_vinyl_finish_code(finish_id: String) -> float:
	var m: Dictionary = VINYL_FINISHES.get(finish_id, VINYL_FINISHES["gloss_vinyl"])
	return float(m["code"])


static func get_face_label(face_id: int, english: bool = false, short_name: bool = false) -> String:
	var m: Dictionary = FACE_META.get(clampi(face_id, 0, 5), FACE_META[0])
	if short_name:
		return str(m["short_en" if english else "short_ua"])
	return str(m["en" if english else "ua"])


static func get_camera_view_for_face(face_id: int) -> String:
	var m: Dictionary = FACE_META.get(clampi(face_id, 0, 5), FACE_META[0])
	return str(m["view"])


static func get_empty_albedo_array() -> Texture2DArray:
	if _empty_albedo_arr != null:
		return _empty_albedo_arr
	var layers: Array[Image] = []
	for _i in range(6):
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color(0.0, 0.0, 0.0, 0.0))
		layers.append(im)
	_empty_albedo_arr = Texture2DArray.new()
	_empty_albedo_arr.create_from_images(layers)
	return _empty_albedo_arr


static func get_empty_props_array() -> Texture2DArray:
	if _empty_props_arr != null:
		return _empty_props_arr
	var layers: Array[Image] = []
	for _i in range(6):
		var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		im.fill(Color(0.33, 0.5, 0.25, 0.0))
		layers.append(im)
	_empty_props_arr = Texture2DArray.new()
	_empty_props_arr.create_from_images(layers)
	return _empty_props_arr


static func get_empty_live_texture() -> ImageTexture:
	if _empty_live_tex != null:
		return _empty_live_tex
	var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.0, 0.0, 0.0, 0.0))
	_empty_live_tex = ImageTexture.create_from_image(im)
	return _empty_live_tex


## Converts a 3D hit point & outward surface normal in Unified Normalized Drone Space
## directly into exact sticker placement parameters (matching customizable_surface.gdshader).
static func hit_to_sticker_placement(drone_pos: Vector3, drone_normal: Vector3,
		zone_id: String) -> Dictionary:
	var n := drone_normal.normalized()
	if n.length_squared() < 0.01:
		n = Vector3.UP
	var an := Vector3(absf(n.x), absf(n.y), absf(n.z))
	var face_id := 0
	var pos_u := 0.0
	var pos_v := 0.0
	var depth := 0.5
	var depth_tol := 0.24

	if an.y >= an.x and an.y >= an.z:
		depth_tol = 0.14
		if n.y >= 0.0:
			face_id = 0
			pos_u = -drone_pos.x
			pos_v = -drone_pos.z
			depth = clampf(drone_pos.y + 0.5, 0.0, 1.0)
		else:
			face_id = 1
			pos_u = -drone_pos.x
			pos_v = drone_pos.z
			depth = clampf(-drone_pos.y + 0.5, 0.0, 1.0)
	elif an.z >= an.x:
		depth_tol = 0.28
		if n.z <= 0.0:
			face_id = 2
			pos_u = -drone_pos.x
			pos_v = -drone_pos.y
			depth = clampf(-drone_pos.z + 0.5, 0.0, 1.0)
		else:
			face_id = 3
			pos_u = drone_pos.x
			pos_v = -drone_pos.y
			depth = clampf(drone_pos.z + 0.5, 0.0, 1.0)
	else:
		depth_tol = 0.28
		if n.x <= 0.0:
			face_id = 4
			pos_u = -drone_pos.z
			pos_v = -drone_pos.y
			depth = clampf(-drone_pos.x + 0.5, 0.0, 1.0)
		else:
			face_id = 5
			pos_u = drone_pos.z
			pos_v = -drone_pos.y
			depth = clampf(drone_pos.x + 0.5, 0.0, 1.0)

	return {
		"face": face_id,
		"pos_u": clampf(pos_u, -0.46, 0.46),
		"pos_v": clampf(pos_v, -0.46, 0.46),
		"depth": depth,
		"depth_tol": depth_tol,
		"target_zone": zone_id,
	}


## Computes a clean default anchor (top surface center & depth) for any compatible zone
## on the given drone model — used both for 1-click placement and "Copy to another part".
static func compute_zone_anchor(model: Node3D, classification: Dictionary,
		zone_id: String, preferred_face: int = 0) -> Dictionary:
	if model == null or not is_instance_valid(model):
		return {"face": preferred_face, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.56, "depth_tol": 0.26, "target_zone": zone_id}

	var ds: Dictionary = model.get_meta("workshop_drone_space", {})
	var center: Vector3 = ds.get("center", Vector3.ZERO)
	var inv_span: float = float(ds.get("inv_span", 3.5))
	var model_inv := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY

	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	var meshes: Array = zmap.get(zone_id, [])
	if meshes.is_empty():
		return {"face": preferred_face, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.56, "depth_tol": 0.26, "target_zone": zone_id}

	var box := AABB()
	var first := true
	for raw_mi in meshes:
		var mi := raw_mi as MeshInstance3D
		if mi == null or not is_instance_valid(mi) or mi.mesh == null or not mi.visible:
			continue
		var rel_xf := (model_inv * mi.global_transform) if (model.is_inside_tree() and mi.is_inside_tree()) else mi.transform
		var b := rel_xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false

	if first:
		return {"face": preferred_face, "pos_u": 0.0, "pos_v": 0.0, "depth": 0.56, "depth_tol": 0.26, "target_zone": zone_id}

	var min_n := (box.position - center) * inv_span
	var max_n := (box.end - center) * inv_span
	var mid_n := (box.get_center() - center) * inv_span

	var sample_pos := mid_n
	var sample_nrm := Vector3.UP
	match preferred_face:
		0:
			sample_pos = Vector3(mid_n.x, max_n.y, mid_n.z)
			sample_nrm = Vector3.UP
		1:
			sample_pos = Vector3(mid_n.x, min_n.y, mid_n.z)
			sample_nrm = Vector3.DOWN
		2:
			sample_pos = Vector3(mid_n.x, mid_n.y, min_n.z)
			sample_nrm = Vector3.FORWARD
		3:
			sample_pos = Vector3(mid_n.x, mid_n.y, max_n.z)
			sample_nrm = Vector3.BACK
		4:
			sample_pos = Vector3(min_n.x, mid_n.y, mid_n.z)
			sample_nrm = Vector3.LEFT
		5:
			sample_pos = Vector3(max_n.x, mid_n.y, mid_n.z)
			sample_nrm = Vector3.RIGHT

	var anchor := hit_to_sticker_placement(sample_pos, sample_nrm, zone_id)
	# Tight vertical band prevents top stickers from bleeding onto lower decks
	anchor["depth_tol"] = clampf(maxf(float(anchor["depth_tol"]), (max_n.y - min_n.y) * 0.35 + 0.08), 0.12, 0.28)
	return anchor


## Returns all sticker-eligible zones actually present on the current drone model.
static func get_compatible_zones_for_model(classification: Dictionary) -> Array[String]:
	var zmap: Dictionary = classification.get("zone_to_meshes", {})
	var out: Array[String] = []
	for zid in PartClassifier.PAINTABLE_ZONE_ORDER:
		if is_zone_sticker_eligible(zid) and zmap.has(zid) and not (zmap[zid] as Array).is_empty():
			out.append(zid)
	return out


static func get_sticker_aspect_for_layer(sticker: Dictionary) -> float:
	if str(sticker.get("type", "decal")) == "text":
		return TextRenderer.TEXT_ASPECT
	return StickerLib.get_sticker_aspect(str(sticker.get("sticker_id", "fs_powerloop")))


static func get_sticker_image_for_layer(sticker: Dictionary, quality_level: int = 1) -> Image:
	if str(sticker.get("type", "decal")) == "text":
		return TextRenderer.render_text_image(sticker, quality_level)
	return StickerLib.get_sticker_image(str(sticker.get("sticker_id", "fs_powerloop")), quality_level)


static func get_sticker_texture_for_layer(sticker: Dictionary, quality_level: int = 1) -> Texture2D:
	if str(sticker.get("type", "decal")) == "text":
		return TextRenderer.render_text_texture(sticker, quality_level)
	return StickerLib.get_sticker_texture(str(sticker.get("sticker_id", "fs_powerloop")), quality_level)


static func get_layer_display_name(sticker: Dictionary, english: bool = false) -> String:
	if str(sticker.get("type", "decal")) == "text":
		var t := str(sticker.get("text", "TEXT"))
		return ("Text: \"%s\"" if english else "Текст: «%s»") % t
	var m := StickerLib.get_sticker_meta(str(sticker.get("sticker_id", "")))
	return str(m.get("en" if english else "ua", "Sticker"))


## Builds shader uniform payload for the 60 FPS Live Interactive Preview Slot.
static func build_live_sticker_params(sticker: Dictionary, quality_level: int = 1) -> Dictionary:
	if sticker.is_empty():
		return {"active": false}
	var tex := get_sticker_texture_for_layer(sticker, quality_level)
	var is_text := (str(sticker.get("type", "decal")) == "text")
	var aspect := get_sticker_aspect_for_layer(sticker)
	var rot_rad := deg_to_rad(float(sticker.get("rotation_deg", 0.0)))
	var flip_h_s := -1.0 if bool(sticker.get("flip_h", false)) else 1.0
	var flip_v_s := -1.0 if bool(sticker.get("flip_v", false)) else 1.0
	var use_tint := 0.0 if is_text else (1.0 if bool(sticker.get("use_tint", false)) else 0.0)
	var col := Color.WHITE if is_text else PaletteScript.parse_hex(str(sticker.get("color", "#FFFFFF")), Color.WHITE)
	var f_code := get_vinyl_finish_code(str(sticker.get("finish", "gloss_vinyl")))

	return {
		"active": true,
		"texture": tex if tex != null else get_empty_live_texture(),
		"face": clampi(int(sticker.get("face", 0)), 0, 5),
		"uv_params": Vector4(
			float(sticker.get("pos_u", 0.0)),
			float(sticker.get("pos_v", 0.0)),
			float(sticker.get("scale", 0.22)),
			aspect
		),
		"rot_flip": Vector4(cos(rot_rad), sin(rot_rad), flip_h_s, flip_v_s),
		"depth_params": Vector3(
			float(sticker.get("depth", 0.56)),
			float(sticker.get("depth_tol", 0.24)),
			1.0 if bool(sticker.get("symmetry", false)) else 0.0
		),
		"color": col,
		"style": Vector4(
			use_tint,
			float(sticker.get("opacity", 1.0)),
			f_code,
			1.0 if is_text else 0.0
		),
	}


# ==============================================================================
# PRE-COMPOSITED 6-FACE TEXTURE2DARRAY ATLAS + MEMORY & DISK CACHE
# ==============================================================================
static func _atlas_resolution(quality_level: int) -> int:
	match quality_level:
		0:
			return 128 # LOW: ~0.38 MB VRAM total across all 6 faces
		1:
			return 256 # MEDIUM: ~1.5 MB VRAM total
		_:
			return 512 # HIGH: crisp 512x512 per face


## Composites all stickers (excluding `exclude_uid` if editing live) into a cached
## 6-face Texture2DArray pair: {"albedo": Texture2DArray, "props": Texture2DArray, "has_any": bool}.
static func get_composited_atlas(stickers: Array, quality_level: int = 1,
		exclude_uid: String = "", allow_disk_cache: bool = true) -> Dictionary:
	var filtered: Array = []
	for raw in stickers:
		if not (raw is Dictionary):
			continue
		var sd := raw as Dictionary
		if not exclude_uid.is_empty() and str(sd.get("uid", "")) == exclude_uid:
			continue
		filtered.append(sd)

	if filtered.is_empty():
		return {
			"albedo": get_empty_albedo_array(),
			"props": get_empty_props_array(),
			"has_any": false,
			"cache_hit": "empty",
		}

	var res := _atlas_resolution(quality_level)
	var hash_str := _hash_stickers(filtered, res)

	# 1. Instant RAM cache hit
	if _mem_atlas_cache.has(hash_str):
		var hit: Dictionary = _mem_atlas_cache[hash_str] as Dictionary
		return {
			"albedo": hit["albedo"],
			"props": hit["props"],
			"has_any": true,
			"cache_hit": "ram",
		}

	# 2. Persistent disk cache hit (only for final committed sets without live exclusion)
	var use_disk := allow_disk_cache and exclude_uid.is_empty()
	if use_disk:
		var from_disk := _try_load_disk_cache(hash_str, res)
		if not from_disk.is_empty():
			_store_mem_cache(hash_str, from_disk)
			return {
				"albedo": from_disk["albedo"],
				"props": from_disk["props"],
				"has_any": true,
				"cache_hit": "disk",
			}

	# 3. Fast CPU bounding-box compositing into 6 faces
	var built := _composite_all_faces(filtered, res, quality_level)
	var alb_arr := Texture2DArray.new()
	alb_arr.create_from_images(built["albedo_images"])
	var props_arr := Texture2DArray.new()
	props_arr.create_from_images(built["props_images"])

	var entry := {"albedo": alb_arr, "props": props_arr}
	_store_mem_cache(hash_str, entry)

	if use_disk:
		_save_disk_cache(hash_str, built["albedo_strip_images"], built["props_images"], res)

	return {
		"albedo": alb_arr,
		"props": props_arr,
		"has_any": true,
		"cache_hit": "built",
	}


static func _hash_stickers(filtered: Array, res: int) -> String:
	var canonical := "v3_%d_%s" % [res, JSON.stringify(filtered)]
	return canonical.md5_text()


static func _store_mem_cache(key: String, entry: Dictionary) -> void:
	if not _mem_atlas_cache.has(key):
		_mem_cache_order.append(key)
	_mem_atlas_cache[key] = entry
	while _mem_cache_order.size() > MAX_MEM_CACHE_ENTRIES:
		var oldest: String = str(_mem_cache_order.pop_front())
		_mem_atlas_cache.erase(oldest)


static func _composite_all_faces(filtered: Array, res: int, quality_level: int) -> Dictionary:
	var face_alb: Array[PackedByteArray] = []
	var face_props: Array[PackedByteArray] = []
	var face_dirty: Array[bool] = [false, false, false, false, false, false]
	var buf_len := res * res * 4

	for _f in range(6):
		var ab := PackedByteArray()
		ab.resize(buf_len)
		ab.fill(0)
		face_alb.append(ab)
		var pb := PackedByteArray()
		pb.resize(buf_len)
		pb.fill(0)
		face_props.append(pb)

	for raw in filtered:
		var stk := raw as Dictionary
		var src_img := get_sticker_image_for_layer(stk, quality_level)
		if src_img == null or src_img.is_empty():
			continue
		var src_w := src_img.get_width()
		var src_h := src_img.get_height()
		var src_bytes := src_img.get_data()
		if src_img.get_format() != Image.FORMAT_RGBA8:
			var conv := src_img.duplicate() as Image
			conv.convert(Image.FORMAT_RGBA8)
			src_bytes = conv.get_data()

		var is_text := (str(stk.get("type", "decal")) == "text")
		var face_id := clampi(int(stk.get("face", 0)), 0, 5)
		var pos_u := float(stk.get("pos_u", 0.0))
		var pos_v := float(stk.get("pos_v", 0.0))
		var scale_v := float(stk.get("scale", 0.22))
		var aspect := get_sticker_aspect_for_layer(stk)
		var rot_deg := float(stk.get("rotation_deg", 0.0))
		var flip_h := bool(stk.get("flip_h", false))
		var flip_v := bool(stk.get("flip_v", false))
		var opacity := clampf(float(stk.get("opacity", 1.0)), 0.05, 1.0)
		var use_tint := (not is_text) and bool(stk.get("use_tint", false))
		var tint_col := PaletteScript.parse_hex(str(stk.get("color", "#FFFFFF")), Color.WHITE) if use_tint else Color.WHITE
		var finish_b := int(clampf(get_vinyl_finish_code(str(stk.get("finish", "gloss_vinyl"))) * 255.0, 0.0, 255.0))
		var depth_b := int(clampf(float(stk.get("depth", 0.56)) * 255.0, 0.0, 255.0))
		var tol_b := int(clampf(float(stk.get("depth_tol", 0.24)) * 255.0, 12.0, 255.0))

		_stamp_sticker_into_face(
			face_alb[face_id], face_props[face_id], res,
			src_bytes, src_w, src_h,
			pos_u, pos_v, scale_v, aspect, rot_deg, flip_h, flip_v,
			tint_col, opacity, finish_b, depth_b, tol_b
		)
		face_dirty[face_id] = true

		# Mirror-X Symmetry twin (same math as GPU shader!)
		if bool(stk.get("symmetry", false)):
			var m_face := 5 if face_id == 4 else (4 if face_id == 5 else face_id)
			if m_face != face_id or absf(pos_u) > 0.012:
				var m_flip_h := flip_h if is_text else (not flip_h)
				_stamp_sticker_into_face(
					face_alb[m_face], face_props[m_face], res,
					src_bytes, src_w, src_h,
					-pos_u, pos_v, scale_v, aspect, -rot_deg, m_flip_h, flip_v,
					tint_col, opacity, finish_b, depth_b, tol_b
				)
				face_dirty[m_face] = true

	var alb_images: Array[Image] = []
	var alb_strip_images: Array[Image] = []
	var props_images: Array[Image] = []

	for f in range(6):
		if face_dirty[f]:
			_dilate_props_1px(face_props[f], res)
		var aim := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, face_alb[f])
		if face_dirty[f]:
			aim.fix_alpha_edges()
		alb_strip_images.append(aim.duplicate() as Image)
		aim.generate_mipmaps()
		alb_images.append(aim)

		var pim := Image.create_from_data(res, res, false, Image.FORMAT_RGBA8, face_props[f])
		props_images.append(pim)

	return {
		"albedo_images": alb_images,
		"albedo_strip_images": alb_strip_images,
		"props_images": props_images,
	}


static func _stamp_sticker_into_face(dst_alb: PackedByteArray, dst_props: PackedByteArray, res: int,
		src: PackedByteArray, sw: int, sh: int,
		pos_u: float, pos_v: float, scale_v: float, aspect: float,
		rot_deg: float, flip_h: bool, flip_v: bool,
		tint: Color, opacity: float, finish_b: int, depth_b: int, tol_b: int) -> void:
	var half_w := maxf(scale_v * aspect * 0.5, 0.005)
	var half_h := maxf(scale_v * 0.5, 0.005)
	var rad := deg_to_rad(rot_deg)
	var cs := cos(rad)
	var sn := sin(rad)
	var abs_cs := absf(cs)
	var abs_sn := absf(sn)

	# Tight rotated AABB in face UV [-0.5..+0.5]
	var ext_u := half_w * abs_cs + half_h * abs_sn
	var ext_v := half_w * abs_sn + half_h * abs_cs
	var min_px := clampi(int(floor((pos_u - ext_u + 0.5) * float(res))) - 1, 0, res - 1)
	var max_px := clampi(int(ceil((pos_u + ext_u + 0.5) * float(res))) + 1, 0, res - 1)
	var min_py := clampi(int(floor((pos_v - ext_v + 0.5) * float(res))) - 1, 0, res - 1)
	var max_py := clampi(int(ceil((pos_v + ext_v + 0.5) * float(res))) + 1, 0, res - 1)

	var inv_res := 1.0 / float(res)
	var inv_w := 1.0 / (half_w * 2.0)
	var inv_h := 1.0 / (half_h * 2.0)
	var fhs := -1.0 if flip_h else 1.0
	var fvs := -1.0 if flip_v else 1.0
	var sw_m1 := float(sw - 1)
	var sh_m1 := float(sh - 1)
	var tr := tint.r
	var tg := tint.g
	var tb := tint.b

	for py in range(min_py, max_py + 1):
		var v := (float(py) + 0.5) * inv_res - 0.5
		var dv := v - pos_v
		var row_off := py * res
		for px in range(min_px, max_px + 1):
			var u := (float(px) + 0.5) * inv_res - 0.5
			var du := u - pos_u
			# Inverse rotate into sticker local space (exact match to shader eval_live_sticker_sample)
			var rx := du * cs + dv * sn
			var ry := -du * sn + dv * cs
			var tu := (rx * inv_w) * fhs + 0.5
			if tu < 0.0 or tu > 1.0:
				continue
			var tv := (ry * inv_h) * fvs + 0.5
			if tv < 0.0 or tv > 1.0:
				continue

			# Bilinear sample from source RGBA8 buffer
			var fx := tu * sw_m1
			var fy := tv * sh_m1
			var x0 := int(fx)
			var y0 := int(fy)
			var x1 := mini(x0 + 1, sw - 1)
			var y1 := mini(y0 + 1, sh - 1)
			var tx := fx - float(x0)
			var ty := fy - float(y0)
			var itx := 1.0 - tx
			var ity := 1.0 - ty

			var i00 := (y0 * sw + x0) * 4
			var i10 := (y0 * sw + x1) * 4
			var i01 := (y1 * sw + x0) * 4
			var i11 := (y1 * sw + x1) * 4

			var w00 := itx * ity
			var w10 := tx * ity
			var w01 := itx * ty
			var w11 := tx * ty

			var sa_raw := (float(src[i00 + 3]) * w00 + float(src[i10 + 3]) * w10
					+ float(src[i01 + 3]) * w01 + float(src[i11 + 3]) * w11) / 255.0
			var sa := sa_raw * opacity
			if sa < 0.006:
				continue

			var sr := ((float(src[i00]) * w00 + float(src[i10]) * w10
					+ float(src[i01]) * w01 + float(src[i11]) * w11) / 255.0) * tr
			var sg := ((float(src[i00 + 1]) * w00 + float(src[i10 + 1]) * w10
					+ float(src[i01 + 1]) * w01 + float(src[i11 + 1]) * w11) / 255.0) * tg
			var sb := ((float(src[i00 + 2]) * w00 + float(src[i10 + 2]) * w10
					+ float(src[i01 + 2]) * w01 + float(src[i11 + 2]) * w11) / 255.0) * tb

			var di := (row_off + px) * 4
			var da := float(dst_alb[di + 3]) / 255.0
			var out_a := sa + da * (1.0 - sa)
			if out_a <= 0.0001:
				continue
			var inv_oa := 1.0 / out_a
			var dr := float(dst_alb[di]) / 255.0
			var dg := float(dst_alb[di + 1]) / 255.0
			var db := float(dst_alb[di + 2]) / 255.0

			dst_alb[di] = int(clampf((sr * sa + dr * da * (1.0 - sa)) * inv_oa * 255.0, 0.0, 255.0))
			dst_alb[di + 1] = int(clampf((sg * sa + dg * da * (1.0 - sa)) * inv_oa * 255.0, 0.0, 255.0))
			dst_alb[di + 2] = int(clampf((sb * sa + db * da * (1.0 - sa)) * inv_oa * 255.0, 0.0, 255.0))
			dst_alb[di + 3] = int(clampf(out_a * 255.0, 0.0, 255.0))

			# Topmost visible sticker controls vinyl finish & surface depth band
			if sa >= 0.04:
				dst_props[di] = finish_b
				dst_props[di + 1] = depth_b
				dst_props[di + 2] = tol_b
				dst_props[di + 3] = 255


## Dilates written sticker props 1 pixel outward into empty neighbors so `filter_nearest`
## never reads zero depth right along an anti-aliased sticker boundary.
static func _dilate_props_1px(props: PackedByteArray, res: int) -> void:
	var copy := props.duplicate()
	for y in range(res):
		var row := y * res
		for x in range(res):
			var di := (row + x) * 4
			if copy[di + 3] > 0:
				continue
			# Check 4-connected neighbors
			var found := -1
			if x > 0 and copy[di - 1] > 0:
				found = di - 4
			elif x + 1 < res and copy[di + 7] > 0:
				found = di + 4
			elif y > 0 and copy[(row - res + x) * 4 + 3] > 0:
				found = (row - res + x) * 4
			elif y + 1 < res and copy[(row + res + x) * 4 + 3] > 0:
				found = (row + res + x) * 4
			if found >= 0:
				props[di] = copy[found]
				props[di + 1] = copy[found + 1]
				props[di + 2] = copy[found + 2]
				props[di + 3] = 255


static func _save_disk_cache(hash_str: String, alb_imgs: Array[Image],
		props_imgs: Array[Image], res: int) -> void:
	if not DirAccess.dir_exists_absolute(DISK_CACHE_DIR):
		DirAccess.make_dir_recursive_absolute(DISK_CACHE_DIR)
	var alb_strip := Image.create(res, res * 6, false, Image.FORMAT_RGBA8)
	var props_strip := Image.create(res, res * 6, false, Image.FORMAT_RGBA8)
	var rect := Rect2i(0, 0, res, res)
	for f in range(6):
		alb_strip.blit_rect(alb_imgs[f], rect, Vector2i(0, f * res))
		props_strip.blit_rect(props_imgs[f], rect, Vector2i(0, f * res))
	alb_strip.save_png(DISK_CACHE_DIR.path_join(hash_str + "_alb.png"))
	props_strip.save_png(DISK_CACHE_DIR.path_join(hash_str + "_prp.png"))
	_prune_disk_cache()


static func _try_load_disk_cache(hash_str: String, res: int) -> Dictionary:
	var alb_path := DISK_CACHE_DIR.path_join(hash_str + "_alb.png")
	var prp_path := DISK_CACHE_DIR.path_join(hash_str + "_prp.png")
	if not FileAccess.file_exists(alb_path) or not FileAccess.file_exists(prp_path):
		return {}
	var alb_strip := Image.new()
	if alb_strip.load(alb_path) != OK or alb_strip.get_width() != res or alb_strip.get_height() != res * 6:
		return {}
	var prp_strip := Image.new()
	if prp_strip.load(prp_path) != OK or prp_strip.get_width() != res or prp_strip.get_height() != res * 6:
		return {}
	if alb_strip.get_format() != Image.FORMAT_RGBA8:
		alb_strip.convert(Image.FORMAT_RGBA8)
	if prp_strip.get_format() != Image.FORMAT_RGBA8:
		prp_strip.convert(Image.FORMAT_RGBA8)

	var alb_layers: Array[Image] = []
	var prp_layers: Array[Image] = []
	for f in range(6):
		var sub_a := alb_strip.get_region(Rect2i(0, f * res, res, res))
		sub_a.generate_mipmaps()
		alb_layers.append(sub_a)
		prp_layers.append(prp_strip.get_region(Rect2i(0, f * res, res, res)))

	var alb_arr := Texture2DArray.new()
	if alb_arr.create_from_images(alb_layers) != OK:
		return {}
	var prp_arr := Texture2DArray.new()
	if prp_arr.create_from_images(prp_layers) != OK:
		return {}
	return {"albedo": alb_arr, "props": prp_arr}


static func _prune_disk_cache() -> void:
	var da := DirAccess.open(DISK_CACHE_DIR)
	if da == null:
		return
	var albs: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with("_alb.png"):
			albs.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	if albs.size() <= MAX_DISK_CACHE_PAIRS:
		return
	albs.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(DISK_CACHE_DIR.path_join(a)) < FileAccess.get_modified_time(DISK_CACHE_DIR.path_join(b))
	)
	var to_remove := albs.size() - MAX_DISK_CACHE_PAIRS
	for i in range(to_remove):
		var af := albs[i]
		var pf := af.replace("_alb.png", "_prp.png")
		DirAccess.remove_absolute(DISK_CACHE_DIR.path_join(af))
		DirAccess.remove_absolute(DISK_CACHE_DIR.path_join(pf))


static func trim_memory_cache(max_keep: int = 4) -> void:
	var keep := maxi(max_keep, 0)
	while _mem_cache_order.size() > keep:
		var old_k: String = str(_mem_cache_order.pop_front())
		_mem_atlas_cache.erase(old_k)


static func get_memory_cache_count() -> int:
	return _mem_atlas_cache.size()


static func clear_memory_cache() -> void:
	_mem_atlas_cache.clear()
	_mem_cache_order.clear()
	_empty_albedo_arr = null
	_empty_props_arr = null
	_empty_live_tex = null


static func clear_disk_cache() -> void:
	if not DirAccess.dir_exists_absolute(DISK_CACHE_DIR):
		return
	var da := DirAccess.open(DISK_CACHE_DIR)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not da.current_is_dir() and fn.ends_with(".png"):
			DirAccess.remove_absolute(DISK_CACHE_DIR.path_join(fn))
		fn = da.get_next()
	da.list_dir_end()
