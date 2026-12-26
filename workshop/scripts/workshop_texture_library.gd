class_name WorkshopTextureLibrary
extends RefCounted

## Procedural seamless neutral PBR texture & normal-map library for DRONE WORKSHOP.
## Generates mipmapped, tileable grayscale packed mask maps + tangent-space normal maps
## lazily on demand and caches them statically:
##   Mask RGBA channels:
##     R = neutral micro-height / detail luminance (centered near 0.5)
##     G = roughness modulation (centered near 0.5)
##     B = micro ambient occlusion (0.35..1.0)
##     A = weave orientation / shard angle / metallic flake sparkle mask
##   Normal RGB: standard OpenGL tangent-space normal map derived via wrapped Sobel filter.
##
## Zero Git LFS bloat, 100% original procedural PBR maps, automatic LOW/MEDIUM/HIGH sizing.

const MaterialDefScript = preload("res://workshop/resources/drone_material_definition.gd")

static var _cache: Dictionary = {} # "kind:size" -> {"mask": ImageTexture, "normal": ImageTexture}
static var _neutral_white: ImageTexture = null
static var _neutral_mask: ImageTexture = null
static var _neutral_normal: ImageTexture = null
static var _swatch_cache: Dictionary = {} # "mat_id:hex" -> ImageTexture
static var _wear_mask_cache: Dictionary = {} # size_px -> ImageTexture


static func get_neutral_white() -> ImageTexture:
	if _neutral_white != null:
		return _neutral_white
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 1.0, 1.0, 1.0))
	_neutral_white = ImageTexture.create_from_image(img)
	return _neutral_white


static func get_neutral_mask() -> ImageTexture:
	if _neutral_mask != null:
		return _neutral_mask
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 1.0, 0.5))
	_neutral_mask = ImageTexture.create_from_image(img)
	return _neutral_mask


static func get_neutral_normal() -> ImageTexture:
	if _neutral_normal != null:
		return _neutral_normal
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 1.0, 1.0))
	_neutral_normal = ImageTexture.create_from_image(img)
	return _neutral_normal


static func _target_resolution(quality_level: int) -> int:
	return 128 if quality_level <= 0 else 256


## Returns {"mask": ImageTexture, "normal": ImageTexture} for the requested PBR detail kind.
static func get_detail_maps(detail_kind: String, quality_level: int = 1) -> Dictionary:
	var kind := detail_kind.strip_edges().to_lower()
	if kind.is_empty() or kind == "none":
		return {"mask": get_neutral_mask(), "normal": get_neutral_normal()}
	var sz := _target_resolution(quality_level)
	var key := "%s:%d" % [kind, sz]
	if _cache.has(key):
		return _cache[key] as Dictionary

	var pair := _generate_detail_pair(kind, sz)
	_cache[key] = pair
	return pair


static func clear_swatch_cache() -> void:
	_swatch_cache.clear()


static func clear_cache() -> void:
	_cache.clear()
	_swatch_cache.clear()
	_wear_mask_cache.clear()
	_finish_mask = null
	_neutral_white = null
	_neutral_mask = null
	_neutral_normal = null


## Procedural tileable Wear, Dirt & Scratches packed mask (Stage 8-D):
##   R = organic dust/dirt blotches (multi-octave fBM)
##   G = edge wear / paint scuff breakup mask
##   B = crisp directional & cross-hatched scratches (propellers, guards, arms)
##   A = fine speckle grit & sticker scuff noise
static func get_wear_mask_texture(quality_level: int = 1) -> ImageTexture:
	var sz := 128 if quality_level <= 0 else 256
	if _wear_mask_cache.has(sz):
		return _wear_mask_cache[sz] as ImageTexture

	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var inv := 1.0 / float(sz)

	# Precompute deterministic scratch line segments in [0..1] wrapped UV space
	var scratch_count := 38 if sz >= 256 else 24
	var scratches: Array[Array] = []
	for s in range(scratch_count):
		var sx := _hash2(s, 11, 901)
		var sy := _hash2(s, 29, 907)
		var ang := _hash2(s, 47, 919) * TAU
		var length := lerpf(0.08, 0.30, _hash2(s, 61, 929))
		var width := lerpf(0.0025, 0.0075, _hash2(s, 83, 937))
		var strength := lerpf(0.55, 1.0, _hash2(s, 97, 941))
		scratches.append([sx, sy, cos(ang), sin(ang), length, width, strength])

	for y in range(sz):
		var v := float(y) * inv
		for x in range(sz):
			var u := float(x) * inv
			# R: organic field dust & grime clouding
			var dirt_n := _fbm_tileable(u, v, 4, 4, 401)
			var dirt_blotch := smoothstep_f(0.26, 0.78, dirt_n)
			# G: edge chip / abrasion breakup
			var edge_n := _fbm_tileable(u, v, 8, 3, 521)
			var edge_mask := smoothstep_f(0.32, 0.72, edge_n)
			# A: fine grit & micro-speckle
			var grit := clampf(_fbm_tileable(u, v, 16, 2, 631) * 0.65 + _hash2(x, y, 719) * 0.35, 0.0, 1.0)
			# B: fine directional scratches (wrapped seamlessly across tile edges)
			var scr := 0.0
			for seg in scratches:
				var dx := wrapf(u - float(seg[0]) + 0.5, 0.0, 1.0) - 0.5
				var dy := wrapf(v - float(seg[1]) + 0.5, 0.0, 1.0) - 0.5
				var along := dx * float(seg[2]) + dy * float(seg[3])
				var half_l := float(seg[4]) * 0.5
				if absf(along) <= half_l:
					var perp := absf(-dx * float(seg[3]) + dy * float(seg[2]))
					var w_seg := float(seg[5])
					if perp < w_seg:
						var end_fade := 1.0 - smoothstep_f(half_l * 0.55, half_l, absf(along))
						var line_val := (1.0 - perp / w_seg) * end_fade * float(seg[6])
						scr = maxf(scr, line_val)
			# Add subtle micro-abrasion streaks into scratch channel
			var fine_streak := smoothstep_f(0.68, 0.92, _fbm_tileable(u * 2.0, v * 0.5, 8, 2, 811)) * 0.35
			scr = clampf(maxf(scr, fine_streak), 0.0, 1.0)

			img.set_pixel(x, y, Color(dirt_blotch, edge_mask, scr, grit))

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_wear_mask_cache[sz] = tex
	return tex


static func _hash2(x: int, y: int, seed_val: int) -> float:
	var n := (x * 374761393 + y * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7FFFFFFF
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0


static func _smooth_value_noise(u: float, v: float, period: int, seed_val: int) -> float:
	var fx := u * float(period)
	var fy := v * float(period)
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var x0 := posmod(ix, period)
	var x1 := posmod(ix + 1, period)
	var y0 := posmod(iy, period)
	var y1 := posmod(iy + 1, period)
	var a := _hash2(x0, y0, seed_val)
	var b := _hash2(x1, y0, seed_val)
	var c := _hash2(x0, y1, seed_val)
	var d := _hash2(x1, y1, seed_val)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


static func _fbm_tileable(u: float, v: float, base_period: int, octaves: int, seed_val: int) -> float:
	var sum := 0.0
	var amp := 0.5
	var norm := 0.0
	var per := base_period
	for o in range(octaves):
		sum += _smooth_value_noise(u, v, per, seed_val + o * 31) * amp
		norm += amp
		amp *= 0.5
		per *= 2
	return sum / maxf(norm, 0.0001)


static func _generate_detail_pair(kind: String, sz: int) -> Dictionary:
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var mask_img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var normal_strength := 2.4

	match kind:
		"carbon_twill":
			normal_strength = 3.2
			_fill_carbon_twill(mask_img, heights, sz)
		"forged_carbon":
			normal_strength = 2.8
			_fill_forged_carbon(mask_img, heights, sz)
		"brushed_metal":
			normal_strength = 2.2
			_fill_brushed_metal(mask_img, heights, sz)
		"abs_grain":
			normal_strength = 1.6
			_fill_abs_grain(mask_img, heights, sz)
		"tpu_rubber":
			normal_strength = 2.6
			_fill_tpu_rubber(mask_img, heights, sz)
		"fabric_weave":
			normal_strength = 3.8
			_fill_fabric_weave(mask_img, heights, sz)
		"metallic_flake":
			normal_strength = 1.5
			_fill_metallic_flake(mask_img, heights, sz)
		_:
			normal_strength = 1.0
			_fill_micro_grain(mask_img, heights, sz)

	var normal_img := _build_normal_from_heights(heights, sz, normal_strength)
	mask_img.generate_mipmaps()
	normal_img.generate_mipmaps()

	return {
		"mask": ImageTexture.create_from_image(mask_img),
		"normal": ImageTexture.create_from_image(normal_img),
	}


## Authentic 2x2 diagonal twill 3K carbon fiber weave.
## Tiles seamlessly at 4x4 twill repeats per texture tile.
static func _fill_carbon_twill(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var cells := 16.0 # 4 full 2x2 twill repeats across the tile
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		var cy_f := v * cells
		var cy := int(floor(cy_f))
		var ly := cy_f - float(cy)
		for x in range(sz):
			var u := float(x) * inv_sz
			var cx_f := u * cells
			var cx := int(floor(cx_f))
			var lx := cx_f - float(cx)

			# Classic 2x2 twill diagonal shift
			var phase := posmod(cx + cy, 4)
			var is_warp := (phase < 2) # warp (horizontal fiber) vs weft (vertical fiber)

			# Across-tow profile (rounded arched ribbon) + along-tow arch over/under crossing
			var across := ly if is_warp else lx
			var along := lx if is_warp else ly
			var arch_across := sin(clampf(across, 0.0, 1.0) * PI)
			# Shift the along-tow arch smoothly across the 2-cell over-span
			var span_pos := (float(phase) + along) * 0.5 if is_warp else (float(phase - 2) + along) * 0.5
			var arch_along := sin(clampf(span_pos, 0.0, 1.0) * PI)

			# Fine micro-filaments running along each carbon tow
			var filament := 0.5 + 0.5 * sin(across * PI * 10.0)
			var crest := pow(arch_across, 0.55) * (0.42 + 0.58 * pow(arch_along, 0.65))
			var gap := smoothstep_f(0.02, 0.14, minf(across, 1.0 - across))
			var h := clampf(0.14 + crest * 0.78 + (filament - 0.5) * 0.06, 0.0, 1.0)

			# Distinct tonal bias between warp and weft tows even under flat light
			var tow_luma := clampf(h * (1.06 if is_warp else 0.86), 0.06, 1.0)
			var rough_v := clampf(0.36 + (1.0 - crest) * 0.38 + (0.05 if is_warp else -0.04), 0.0, 1.0)
			var ao_v := clampf(0.42 + 0.58 * gap * (0.55 + 0.45 * arch_along), 0.0, 1.0)
			# Alpha stores crisp fiber orientation: ~0.90 for warp, ~0.10 for weft
			var dir_a := 0.88 if is_warp else 0.12

			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(tow_luma, rough_v, ao_v, dir_a))


## Irregular chopped-tow Forged Carbon composite (tileable Voronoi-like shards).
static func _fill_forged_carbon(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var grid := 10
	# Precompute deterministic wrapped cell centers & fiber angles
	var pts_x := PackedFloat32Array()
	var pts_y := PackedFloat32Array()
	var cell_ang := PackedFloat32Array()
	var cell_tone := PackedFloat32Array()
	pts_x.resize(grid * grid)
	pts_y.resize(grid * grid)
	cell_ang.resize(grid * grid)
	cell_tone.resize(grid * grid)

	for gy in range(grid):
		for gx in range(grid):
			var idx := gy * grid + gx
			pts_x[idx] = float(gx) + 0.12 + _hash2(gx, gy, 17) * 0.76
			pts_y[idx] = float(gy) + 0.12 + _hash2(gx, gy, 53) * 0.76
			cell_ang[idx] = _hash2(gx, gy, 97) * PI
			cell_tone[idx] = _hash2(gx, gy, 131)

	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		var py := v * float(grid)
		var igy := int(floor(py))
		for x in range(sz):
			var u := float(x) * inv_sz
			var px := u * float(grid)
			var igx := int(floor(px))

			var d1 := 99.0
			var d2 := 99.0
			var best_idx := 0
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var nx := posmod(igx + ox, grid)
					var ny := posmod(igy + oy, grid)
					var idx := ny * grid + nx
					var cx := pts_x[idx] + float(igx + ox - nx)
					var cy := pts_y[idx] + float(igy + oy - ny)
					var dx := px - cx
					var dy := py - cy
					# Anisotropic stretched distance creates authentic flat rectangular carbon chips
					var ang := cell_ang[idx]
					var ca := cos(ang)
					var sa := sin(ang)
					var rx := dx * ca + dy * sa
					var ry := -dx * sa + dy * ca
					var dist := rx * rx * 0.58 + ry * ry * 1.65
					if dist < d1:
						d2 = d1
						d1 = dist
						best_idx = idx
					elif dist < d2:
						d2 = dist

			var edge := clampf((sqrt(d2) - sqrt(d1)) * 5.2, 0.0, 1.0)
			var ang := cell_ang[best_idx]
			var tone := cell_tone[best_idx]
			# Micro fiber striations running along this shard's angle
			var stripe := 0.5 + 0.5 * sin((u * cos(ang) + v * sin(ang)) * TAU * 28.0)
			var h := clampf((0.25 + tone * 0.55 + (stripe - 0.5) * 0.16) * (0.45 + 0.55 * edge), 0.0, 1.0)
			var luma := clampf(0.18 + tone * 0.64 + (stripe - 0.5) * 0.14, 0.08, 0.98)
			var rough_v := clampf(0.32 + (1.0 - tone) * 0.34 + (1.0 - edge) * 0.24, 0.0, 1.0)
			var ao_v := clampf(0.48 + 0.52 * smoothstep_f(0.0, 0.45, edge), 0.0, 1.0)
			var dir_a := clampf(ang / PI, 0.0, 1.0)

			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, ao_v, dir_a))


## Directional linear brushed aluminum / titanium metal grain.
static func _fill_brushed_metal(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		var row_band := _smooth_value_noise(0.13, v, 64, 41)
		var row_fine := _hash2(7, y, 89)
		for x in range(sz):
			var u := float(x) * inv_sz
			var streak_long := _smooth_value_noise(u, v, 6, 19)
			var streak_med := _smooth_value_noise(u, v * 8.0, 8, 67)
			var micro := _hash2(x, y, 103)
			var h := clampf(0.24 * streak_long + 0.34 * streak_med + 0.28 * row_band + 0.10 * row_fine + 0.04 * micro, 0.0, 1.0)
			var luma := clampf(0.38 + (h - 0.5) * 0.45, 0.15, 0.85)
			var rough_v := clampf(0.40 + (1.0 - h) * 0.32, 0.15, 0.88)
			var ao_v := clampf(0.76 + h * 0.24, 0.55, 1.0)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, ao_v, 0.72))


## Fine injection-molded engineering ABS plastic grain.
static func _fill_abs_grain(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		for x in range(sz):
			var u := float(x) * inv_sz
			var fbm := _fbm_tileable(u, v, 16, 3, 211)
			var fine := _hash2(x, y, 223)
			var h := clampf(fbm * 0.68 + fine * 0.32, 0.0, 1.0)
			var luma := clampf(0.45 + (h - 0.5) * 0.18, 0.32, 0.68)
			var rough_v := clampf(0.44 + (h - 0.5) * 0.28, 0.20, 0.80)
			var ao_v := clampf(0.84 + h * 0.16, 0.70, 1.0)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, ao_v, 0.5))


## Matte elastomer TPU rubber pebble micro-texture.
static func _fill_tpu_rubber(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		for x in range(sz):
			var u := float(x) * inv_sz
			var coarse := _fbm_tileable(u, v, 12, 3, 307)
			var pebble := _smooth_value_noise(u, v, 32, 331)
			var micro := _hash2(x, y, 353)
			var h := clampf(coarse * 0.42 + pebble * 0.42 + micro * 0.16, 0.0, 1.0)
			var luma := clampf(0.44 + (h - 0.5) * 0.22, 0.28, 0.72)
			var rough_v := clampf(0.55 + (1.0 - h) * 0.30, 0.30, 0.95)
			var ao_v := clampf(0.72 + h * 0.28, 0.58, 1.0)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, ao_v, 0.5))


## Woven matte ballistic nylon / velcro textile for battery straps.
static func _fill_fabric_weave(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	var threads_x := 24.0
	var threads_y := 24.0
	for y in range(sz):
		var v := float(y) * inv_sz
		var ty_f := v * threads_y
		var ty := int(floor(ty_f))
		var ly := ty_f - float(ty)
		for x in range(sz):
			var u := float(x) * inv_sz
			var tx_f := u * threads_x
			var tx := int(floor(tx_f))
			var lx := tx_f - float(tx)

			var over_x := ((tx + ty) % 2) == 0
			var wx := sin(lx * PI)
			var wy := sin(ly * PI)
			var thread_h := (wx * (0.45 + 0.55 * wy)) if over_x else (wy * (0.45 + 0.55 * wx))
			var fuzz := (_hash2(x, y, 409) - 0.5) * 0.10
			var h := clampf(0.15 + thread_h * 0.78 + fuzz, 0.0, 1.0)
			var luma := clampf(0.32 + thread_h * 0.56 + fuzz * 0.5, 0.18, 0.92)
			var rough_v := clampf(0.65 + (1.0 - thread_h) * 0.30, 0.50, 0.98)
			var ao_v := clampf(0.45 + thread_h * 0.55, 0.35, 1.0)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, ao_v, 0.85 if over_x else 0.15))


## Automotive metallic micro-flake sparkle map.
static func _fill_metallic_flake(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		for x in range(sz):
			var u := float(x) * inv_sz
			var r1 := _hash2(x, y, 503)
			var r2 := _hash2(x, y, 541)
			var base := _smooth_value_noise(u, v, 16, 563)
			# Sparse bright metallic pigment flakes
			var flake := smoothstep_f(0.66, 0.98, r1)
			var h := clampf(0.44 + (base - 0.5) * 0.14 + (r2 - 0.5) * 0.24 * flake, 0.0, 1.0)
			var luma := clampf(0.48 + flake * 0.34, 0.40, 0.92)
			var rough_v := clampf(0.46 - flake * 0.26 + (r2 - 0.5) * 0.10, 0.12, 0.72)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, 0.94, flake))


## Subtle physical micro-grain for Matte / Satin / Gloss paints.
static func _fill_micro_grain(img: Image, heights: PackedFloat32Array, sz: int) -> void:
	var inv_sz := 1.0 / float(sz)
	for y in range(sz):
		var v := float(y) * inv_sz
		for x in range(sz):
			var u := float(x) * inv_sz
			var n := _fbm_tileable(u, v, 10, 3, 613)
			var fine := _hash2(x, y, 641)
			var h := clampf(n * 0.75 + fine * 0.25, 0.0, 1.0)
			var luma := clampf(0.48 + (h - 0.5) * 0.10, 0.42, 0.58)
			var rough_v := clampf(0.48 + (h - 0.5) * 0.16, 0.35, 0.65)
			heights[y * sz + x] = h
			img.set_pixel(x, y, Color(luma, rough_v, 0.96, 0.5))


static func _build_normal_from_heights(heights: PackedFloat32Array, sz: int, strength: float) -> Image:
	var nimg := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ym := posmod(y - 1, sz) * sz
		var y0 := y * sz
		var yp := posmod(y + 1, sz) * sz
		for x in range(sz):
			var xm := posmod(x - 1, sz)
			var xp := posmod(x + 1, sz)
			var tl := heights[ym + xm]
			var tc := heights[ym + x]
			var tr := heights[ym + xp]
			var ml := heights[y0 + xm]
			var mr := heights[y0 + xp]
			var bl := heights[yp + xm]
			var bc := heights[yp + x]
			var br := heights[yp + xp]

			var dx := ((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)) * strength
			var dy := ((bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return nimg


static func smoothstep_f(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Generates a crisp 40x40 2D PBR sphere preview icon for the Material Selector UI.
## Uses a fast analytical Blinn-Phong + IBL approximation matching each finish visually.
static func get_material_swatch_icon(def: MaterialDefScript, base_color: Color,
		pearl_color: Color = Color("00E5FF"), size_px: int = 44) -> ImageTexture:
	var key := "%s:%s:%s:%d" % [def.id, base_color.to_html(false), pearl_color.to_html(false), size_px]
	if _swatch_cache.has(key):
		return _swatch_cache[key] as ImageTexture

	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var half := float(size_px) * 0.5
	var rad := half - 2.0
	var light_dir := Vector3(-0.48, 0.62, 0.62).normalized()
	var rim_dir := Vector3(0.56, -0.25, -0.78).normalized()
	var view_dir := Vector3(0.0, 0.0, 1.0)
	var half_vec := (light_dir + view_dir).normalized()

	for py in range(size_px):
		var dy := (half - float(py) - 0.5) / rad
		for px in range(size_px):
			var dx := (float(px) + 0.5 - half) / rad
			var r2 := dx * dx + dy * dy
			if r2 > 1.05:
				img.set_pixel(px, py, Color(0, 0, 0, 0))
				continue
			var edge_aa := 1.0 - smoothstep_f(0.90, 1.04, sqrt(r2))
			var dz := sqrt(maxf(1.0 - minf(r2, 1.0), 0.0001))
			var n := Vector3(dx, dy, dz).normalized()
			var ndl := maxf(n.dot(light_dir), 0.0)
			var ndv := maxf(n.dot(view_dir), 0.0)
			var fresnel := pow(1.0 - ndv, 3.0)

			var col := base_color
			# Procedural texture pattern on swatch sphere
			if def.detail_kind == "carbon_twill":
				var tx := int(floor((dx + 1.0) * 6.0))
				var ty := int(floor((dy + 1.0) * 6.0))
				var warp := (posmod(tx + ty, 4) < 2)
				col = col.lightened(0.24) if warp else col.darkened(0.32)
			elif def.detail_kind == "forged_carbon":
				var c := _hash2(int(floor((dx + 1.0) * 4.2)), int(floor((dy + 1.0) * 4.2)), 19)
				col = col.lightened(0.26 * c) if c > 0.5 else col.darkened(0.30 * (1.0 - c))
			elif def.detail_kind == "brushed_metal":
				var s := 0.86 + 0.24 * _hash2(2, py, 37)
				col = Color(col.r * s, col.g * s, col.b * s, 1.0)
			elif def.detail_kind == "fabric_weave":
				var checker := ((px / 2 + py / 2) % 2) == 0
				col = col.lightened(0.12) if checker else col.darkened(0.18)
			elif def.detail_kind == "metallic_flake":
				var fl := _hash2(px, py, 71)
				if fl > 0.84:
					col = col.lightened(0.28)

			if def.pearl_strength > 0.1:
				col = col.lerp(pearl_color, clampf(fresnel * def.pearl_strength * 1.15, 0.0, 0.92))

			var spec_exp := lerpf(96.0, 6.0, clampf(def.roughness, 0.05, 0.98))
			var spec := pow(maxf(n.dot(half_vec), 0.0), spec_exp) * lerpf(1.25, 0.12, def.roughness)
			var coat := pow(maxf(n.dot(half_vec), 0.0), 110.0) * def.clearcoat * 0.95
			var rim := pow(maxf(n.dot(rim_dir) * 0.5 + 0.5, 0.0), 3.0) * fresnel * (0.28 + def.metallic * 0.48)

			var diff_k := lerpf(0.26 + 0.74 * ndl, 0.18 + 0.52 * ndl, def.metallic)
			var spec_col := Color.WHITE.lerp(col.lightened(0.30), def.metallic)
			var out_r := col.r * diff_k + spec_col.r * spec + coat + rim * (0.55 + col.r * 0.45)
			var out_g := col.g * diff_k + spec_col.g * spec + coat + rim * (0.55 + col.g * 0.45)
			var out_b := col.b * diff_k + spec_col.b * spec + coat + rim * (0.55 + col.b * 0.45)

			var alpha := edge_aa
			if def.is_translucent:
				# Checkerboard transparency hint inside translucent sphere
				var bg_c := 0.22 if ((px / 5 + py / 5) % 2 == 0) else 0.12
				var op := clampf(def.default_opacity + fresnel * 0.35, 0.25, 0.95)
				out_r = lerpf(bg_c, out_r, op)
				out_g = lerpf(bg_c, out_g, op)
				out_b = lerpf(bg_c, out_b, op)

			img.set_pixel(px, py, Color(clampf(out_r, 0.0, 1.0), clampf(out_g, 0.0, 1.0), clampf(out_b, 0.0, 1.0), alpha))

	var tex := ImageTexture.create_from_image(img)
	if _swatch_cache.size() > 96:
		_swatch_cache.clear()
	_swatch_cache[key] = tex
	return tex

# R: tapered fracture wall, G: subsurface scatter, B: rime, A: basalt plate distance.
# Rasterize only the narrow strokes. Noise fields are generated in native code.
static var _finish_mask: ImageTexture

static func get_finish_mask() -> Texture2D:
	if _finish_mask != null:
		return _finish_mask
	var noise := FastNoiseLite.new()
	noise.seed = 341
	noise.frequency = 0.042
	noise.fractal_octaves = 5
	noise.fractal_gain = 0.66
	var rime := noise.get_seamless_image(256, 256)
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.022
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 7
	noise.domain_warp_frequency = 0.06
	var basalt := noise.get_seamless_image(256, 256)
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			img.set_pixel(x, y, Color(0, 0, rime.get_pixel(x,y).r, basalt.get_pixel(x,y).r))
	var paths := [
		[Vector2(9, 61), Vector2(60, 89), Vector2(82, 121), Vector2(132, 141), Vector2(163, 191), Vector2(210, 228)],
		[Vector2(74, 239), Vector2(99, 195), Vector2(132, 141), Vector2(168, 121), Vector2(189, 86), Vector2(239, 47)],
		[Vector2(132, 141), Vector2(140, 110), Vector2(123, 78), Vector2(127, 22)],
		[Vector2(82, 121), Vector2(57, 149), Vector2(25, 158)],
		[Vector2(163, 191), Vector2(195, 178), Vector2(231, 191)],
		[Vector2(189, 86), Vector2(183, 65), Vector2(154, 36)],
		[Vector2(99, 195), Vector2(73, 192), Vector2(55, 211)],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	for i in paths.size():
		var path: Array = paths[i]
		for j in range(1, path.size()):
			_fracture(img, path[j-1], path[j], 1.0 if i < 2 else 0.58, rng)
	img.generate_mipmaps()
	_finish_mask = ImageTexture.create_from_image(img)
	return _finish_mask


static func _fracture(img: Image, a: Vector2, b: Vector2, weight: float, rng: RandomNumberGenerator) -> void:
	var v := b - a
	if v.length_squared() > 65:
		var mid := (a+b)*0.5 + v.orthogonal()*rng.randf_range(-0.14,0.14)
		_fracture(img, a, mid, weight, rng)
		_fracture(img, mid, b, weight, rng)
		return
	var strength := weight * clampf(1.2 - a.distance_to(Vector2(132,141))/130.0, 0.12, 1.0)
	for y in range(maxi(0, int(minf(a.y,b.y))-9), mini(256, int(maxf(a.y,b.y))+10)):
		for x in range(maxi(0, int(minf(a.x,b.x))-9), mini(256, int(maxf(a.x,b.x))+10)):
			var p := Vector2(x,y)
			var d := p.distance_to(a + v * clampf((p-a).dot(v)/v.length_squared(),0,1))
			var c := img.get_pixel(x,y)
			c.r = maxf(c.r, (1.0-smoothstep(0, 0.9+strength*1.6, d))*strength)
			c.g = maxf(c.g, (1.0-smoothstep(0, 9, d))*strength)
			img.set_pixel(x,y,c)
