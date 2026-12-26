class_name WorkshopPartMeshes
extends RefCounted

## Engineered Procedural Aerospace ArrayMesh & SVG Label Library for DRONE WORKSHOP Stage 5.
## All geometries use smooth lofted airfoils, chamfered plates, slotted outrunner bells,
## revolved optics, and dynamic SVG factory/strap/nameplate graphics — cached for zero-lag swaps
## and optimal LOWSPEC draw counts.

const PaletteScript = preload("res://workshop/resources/workshop_palette.gd")
const TextRenderer = preload("res://workshop/scripts/workshop_text_renderer.gd")

static var _prop_mesh_cache: Dictionary = {}   # int blades -> {hub, blades, tips}
static var _motor_mesh_cache: Dictionary = {}  # style -> {stator, copper, bell, crown, band, nut}
static var _cam_mesh_cache: Dictionary = {}    # style -> {body, bezel, guard, lens}
static var _ant_mesh_cache: Dictionary = {}    # style -> {mount, mast, cap, band}
static var _acc_mesh_cache: Dictionary = {}    # key -> Mesh / Dictionary
static var _svg_tex_cache: Dictionary = {}     # key -> ImageTexture


static func clear_caches() -> void:
	_prop_mesh_cache.clear()
	_motor_mesh_cache.clear()
	_cam_mesh_cache.clear()
	_ant_mesh_cache.clear()
	_acc_mesh_cache.clear()
	_svg_tex_cache.clear()


# ==============================================================================
# 1. LOFTED TWISTED-AIRFOIL PROPELLERS (2, 3, 4, 5 BLADES — unit radius = 0.5 m -> diam = 1.0 m)
# ==============================================================================
static func get_propeller_meshes(blade_count: int, mirrored := false) -> Dictionary:
	var n := clampi(blade_count, 2, 5)
	if mirrored:
		# Keep a positive transform for both shaft directions. A reflected
		# transform flips two-sided lighting on the Mobile renderer.
		if not _prop_mesh_cache.has(-n):
			var source := get_propeller_meshes(n)
			var reverse := {"hub":source.hub}
			for key in ["blades","tips"]:
				var arrays: Array = source[key].surface_get_arrays(0)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices := PackedInt32Array()
				for i in vertices.size():
					vertices[i].x *= -1.0
					normals[i].x *= -1.0
					indices.append(i - i%3 + 2 - i%3)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				arrays[Mesh.ARRAY_NORMAL] = normals
				arrays[Mesh.ARRAY_INDEX] = indices
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
				reverse[key] = mesh
			_prop_mesh_cache[-n] = reverse
		return _prop_mesh_cache[-n]
	if _prop_mesh_cache.has(n):
		return _prop_mesh_cache[n] as Dictionary

	var hub_st := SurfaceTool.new()
	hub_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_lathe(hub_st, [
		Vector2(0.000, -0.022),
		Vector2(0.056, -0.022),
		Vector2(0.068, -0.012),
		Vector2(0.068, 0.014),
		Vector2(0.052, 0.032),
		Vector2(0.028, 0.044),
		Vector2(0.000, 0.046),
	], 18)
	hub_st.generate_normals()
	var hub_mesh := hub_st.commit()

	var blade_st := SurfaceTool.new()
	blade_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip_st := SurfaceTool.new()
	tip_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Airfoil radial stations: [r_norm (0..0.5), chord, thickness, pitch_deg, sweep_z, camber_y]
	var chord_scale := 1.0 if n == 3 else (1.14 if n == 2 else (0.88 if n == 4 else 0.78))
	var stations := [
		[0.052, 0.042 * chord_scale, 0.016, 33.0,  0.000, 0.002],
		[0.120, 0.072 * chord_scale, 0.012, 29.0, -0.006, 0.005],
		[0.210, 0.098 * chord_scale, 0.009, 24.0, -0.011, 0.007],
		[0.310, 0.102 * chord_scale, 0.007, 19.5, -0.008, 0.006],
		[0.395, 0.092 * chord_scale, 0.0055, 16.0, 0.002, 0.005],
		[0.458, 0.072 * chord_scale, 0.0045, 13.5, 0.014, 0.004],
		[0.500, 0.034 * chord_scale, 0.0032, 11.0, 0.022, 0.003],
	]

	for bi in range(n):
		var az := TAU * float(bi) / float(n)
		var rot_y := Basis(Vector3.UP, az)
		# Loft root -> station 4 into `blade_st` (main blade body)
		for si in range(4):
			_add_airfoil_segment(blade_st, stations[si], stations[si + 1], rot_y, float(si) / 6.0, float(si + 1) / 6.0)
		# Loft station 4 -> tip (outer 21% of blade) into `tip_st` for crisp independent tips!
		for si in range(4, stations.size() - 1):
			_add_airfoil_segment(tip_st, stations[si], stations[si + 1], rot_y, float(si) / 6.0, float(si + 1) / 6.0)
		# Close blade tip cleanly
		_add_airfoil_tip_cap(tip_st, stations[stations.size() - 1], rot_y)

	blade_st.generate_normals()
	tip_st.generate_normals()
	var res := {
		"hub": hub_mesh,
		"blades": blade_st.commit(),
		"tips": tip_st.commit(),
	}
	_prop_mesh_cache[n] = res
	return res


static func _airfoil_ring(st_params: Array, rot_y: Basis) -> Array[Vector3]:
	var r: float = float(st_params[0])
	var ch: float = float(st_params[1])
	var th: float = float(st_params[2])
	var pitch_rad: float = deg_to_rad(float(st_params[3]))
	var sweep: float = float(st_params[4])
	var camber: float = float(st_params[5])

	# 6-point sleek cambered airfoil cross-section in local (z_chord, y_thick)
	var profile := [
		Vector2(-0.50 * ch, 0.0),           # Leading edge
		Vector2(-0.15 * ch, 0.55 * th + camber), # Upper peak
		Vector2( 0.25 * ch, 0.34 * th + camber * 0.6),
		Vector2( 0.50 * ch, 0.0),           # Trailing edge
		Vector2( 0.18 * ch, -0.26 * th + camber * 0.25),
		Vector2(-0.20 * ch, -0.34 * th + camber * 0.15),
	]
	var cp := cos(pitch_rad)
	var sp := sin(pitch_rad)
	var pts: Array[Vector3] = []
	for pt: Vector2 in profile:
		var lz: float = pt.x * cp - pt.y * sp + sweep
		var ly: float = pt.x * sp + pt.y * cp
		pts.append(rot_y * Vector3(r, ly, lz))
	return pts


static func _add_airfoil_segment(st: SurfaceTool, s0: Array, s1: Array,
		rot_y: Basis, u0: float, u1: float) -> void:
	var r0 := _airfoil_ring(s0, rot_y)
	var r1 := _airfoil_ring(s1, rot_y)
	var cnt := r0.size()
	for i in range(cnt):
		var ni := (i + 1) % cnt
		var v0 := float(i) / float(cnt)
		var v1 := float(i + 1) / float(cnt)
		st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[i])
		st.set_uv(Vector2(u1, v0)); st.add_vertex(r1[i])
		st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[ni])
		st.set_uv(Vector2(u0, v0)); st.add_vertex(r0[i])
		st.set_uv(Vector2(u1, v1)); st.add_vertex(r1[ni])
		st.set_uv(Vector2(u0, v1)); st.add_vertex(r0[ni])


static func _add_airfoil_tip_cap(st: SurfaceTool, s_end: Array, rot_y: Basis) -> void:
	var r := _airfoil_ring(s_end, rot_y)
	var c := Vector3.ZERO
	for p in r:
		c += p
	c /= float(r.size())
	var cnt := r.size()
	for i in range(cnt):
		var ni := (i + 1) % cnt
		st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(c)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(r[i])
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(r[ni])


# ==============================================================================
# 2. MULTI-PART BRUSHLESS OUTRUNNER MOTORS (radius = 0.5 m normalized -> scaled to real bell_r * 2)
#    Strictly separates: Stator Base (tech), Copper Windings (protected_copper!),
#    Slotted Outer Bell, Top Crown, Accent Trim Band, and Flanged Locknut!
# ==============================================================================
static func get_motor_meshes(style: String) -> Dictionary:
	if _motor_mesh_cache.has(style):
		return _motor_mesh_cache[style] as Dictionary

	var bell_h := 0.72 if style == "2207_open" else (0.64 if style == "2306_aero" else 0.78)
	var bell_r := 0.50 if style != "2807_heavy" else 0.56
	var stator_r := bell_r * 0.74
	var slot_count := 6 if style == "2306_aero" else (8 if style == "2807_heavy" else 5)

	# A. Stationary Stator Base + Center Steel Shaft (protected_tech)
	var base_st := SurfaceTool.new()
	base_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_lathe(base_st, [
		Vector2(0.0, 0.0), Vector2(bell_r * 0.94, 0.0), Vector2(bell_r * 0.94, 0.12),
		Vector2(stator_r * 0.60, 0.14), Vector2(stator_r * 0.60, bell_h * 0.85),
		Vector2(0.11, bell_h * 0.90), Vector2(0.11, bell_h + 0.34), Vector2(0.0, bell_h + 0.36)
	], 20)
	base_st.generate_normals()

	# B. Stationary Internal Copper Stator Windings (12 distinct wound coils -> protected_copper!)
	var cop_st := SurfaceTool.new()
	cop_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coil_y0 := 0.14
	var coil_y1 := bell_h * 0.76
	for ci in range(12):
		var a := TAU * float(ci) / 12.0
		var pos := Vector3(cos(a) * stator_r * 0.76, (coil_y0 + coil_y1) * 0.5, sin(a) * stator_r * 0.76)
		var rot := Basis(Vector3.UP, -a)
		_add_box(cop_st, pos, Vector3(stator_r * 0.42, coil_y1 - coil_y0, stator_r * 0.25), rot)
	cop_st.generate_normals()

	# C. Rotating Outer Slotted Bell (with real open windows showing copper windings!)
	var bell_st := SurfaceTool.new()
	bell_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Lower solid magnet skirt
	_build_hollow_ring(bell_st, bell_r * 0.85, bell_r, 0.12, bell_h * 0.48, 24)
	# Upper solid rim under crown
	_build_hollow_ring(bell_st, bell_r * 0.84, bell_r, bell_h * 0.74, bell_h * 0.94, 24)
	# Pillars between open cooling windows (lets golden copper stator shine through!)
	for si in range(slot_count):
		var a := TAU * float(si) / float(slot_count)
		var p_pos := Vector3(cos(a) * bell_r * 0.92, bell_h * 0.61, sin(a) * bell_r * 0.92)
		var p_rot := Basis(Vector3.UP, -a)
		var pillar_w := bell_r * (0.28 if style == "2306_aero" else 0.34)
		_add_box(bell_st, p_pos, Vector3(bell_r * 0.17, bell_h * 0.30, pillar_w), p_rot)
	# Cooling fins for Heavy 2807
	if style == "2807_heavy":
		for fi in range(12):
			var a := TAU * float(fi) / 12.0
			var f_pos := Vector3(cos(a) * (bell_r + 0.03), bell_h * 0.32, sin(a) * (bell_r + 0.03))
			_add_box(bell_st, f_pos, Vector3(0.05, bell_h * 0.34, 0.05), Basis(Vector3.UP, -a))
	bell_st.generate_normals()

	# D. Rotating Top Spoked Crown (independently colorable!)
	var crown_st := SurfaceTool.new()
	crown_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hollow_ring(crown_st, bell_r * 0.78, bell_r * 0.98, bell_h * 0.90, bell_h * 1.03, 24)
	_build_hollow_ring(crown_st, 0.12, bell_r * 0.34, bell_h * 0.90, bell_h * 1.04, 18)
	var spokes := 5 if style == "2207_open" else (6 if style == "2306_aero" else 4)
	for si in range(spokes):
		var a := TAU * float(si) / float(spokes)
		var s_pos := Vector3(cos(a) * bell_r * 0.54, bell_h * 0.96, sin(a) * bell_r * 0.54)
		_add_box(crown_st, s_pos, Vector3(bell_r * 0.56, bell_h * 0.12, bell_r * 0.16), Basis(Vector3.UP, -a))
	crown_st.generate_normals()

	# E. Decorative Accent Trim Ring (anodized stripe around bell)
	var band_st := SurfaceTool.new()
	band_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hollow_ring(band_st, bell_r * 0.98, bell_r * 1.035, bell_h * 0.22, bell_h * 0.34, 24)
	band_st.generate_normals()

	# F. Flanged Hex Prop Locknut (independently colorable!)
	var nut_st := SurfaceTool.new()
	nut_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_lathe(nut_st, [
		Vector2(0.0, bell_h + 0.16),
		Vector2(0.24, bell_h + 0.16),
		Vector2(0.24, bell_h + 0.21),
		Vector2(0.18, bell_h + 0.23),
		Vector2(0.18, bell_h + 0.36),
		Vector2(0.11, bell_h + 0.42),
		Vector2(0.0, bell_h + 0.42),
	], 6)
	nut_st.generate_normals()

	var res := {
		"stator": base_st.commit(),
		"copper": cop_st.commit(),
		"bell": bell_st.commit(),
		"crown": crown_st.commit(),
		"band": band_st.commit(),
		"nut": nut_st.commit(),
	}
	_motor_mesh_cache[style] = res
	return res


# ==============================================================================
# 3. MODULAR BATTERY PACK + DYNAMIC SVG FACTORY LABEL & CUSTOM STRAP TEXT
# ==============================================================================
static func build_battery_meshes(pack_size: Vector3) -> Dictionary:
	var w := pack_size.x
	var h := pack_size.y
	var l := pack_size.z

	# Chamfered main LiPo shrink-wrap brick
	var pack_st := SurfaceTool.new()
	pack_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_chamfered_box(pack_st, Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, l), minf(w, h) * 0.12)
	pack_st.generate_normals()

	# Top + Side Factory Label Panel (clean UV0 mapping 0..1 for crisp SVG graphics!)
	var lbl_st := SurfaceTool.new()
	lbl_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eps := 0.0006
	var hw := w * 0.42
	var hl := l * 0.40
	var top_y := h + eps
	# Top label quad
	_add_uv_quad(lbl_st,
		Vector3(-hw, top_y, -hl), Vector3(hw, top_y, -hl),
		Vector3(hw, top_y, hl), Vector3(-hw, top_y, hl))
	# Right side label quad
	var sh := h * 0.36
	var sl := l * 0.40
	var sx := w * 0.5 + eps
	_add_uv_quad(lbl_st,
		Vector3(sx, h * 0.5 + sh, -sl), Vector3(sx, h * 0.5 + sh, sl),
		Vector3(sx, h * 0.5 - sh, sl), Vector3(sx, h * 0.5 - sh, -sl))
	# Left side label quad
	_add_uv_quad(lbl_st,
		Vector3(-sx, h * 0.5 + sh, sl), Vector3(-sx, h * 0.5 + sh, -sl),
		Vector3(-sx, h * 0.5 - sh, -sl), Vector3(-sx, h * 0.5 - sh, sl))
	lbl_st.generate_normals()

	# Sleek Chamfered Protective TPU End Caps + Non-Slip Rubber Pad (flush with pack!)
	var cap_st := SurfaceTool.new()
	cap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cap_t := maxf(l * 0.055, 0.003)
	var cap_c := minf(w, h) * 0.14
	_add_chamfered_box(cap_st, Vector3(0.0, h * 0.5, -l * 0.5 - cap_t * 0.28), Vector3(w * 0.94, h * 0.92, cap_t), cap_c)
	_add_chamfered_box(cap_st, Vector3(0.0, h * 0.5,  l * 0.5 + cap_t * 0.28), Vector3(w * 0.94, h * 0.92, cap_t), cap_c)
	_add_box(cap_st, Vector3(0.0, -0.0012, 0.0), Vector3(w * 0.94, 0.0024, l * 0.90))
	cap_st.generate_normals()

	# Twin Woven Fabric Battery Straps wrapping snugly around pack (zero floating!)
	var strap_st := SurfaceTool.new()
	strap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sw := maxf(l * 0.125, 0.0075)
	var st_thick := clampf(minf(w, h) * 0.042, 0.0012, 0.0026)
	for sz_off: float in [-l * 0.26, l * 0.26]:
		# Top strap band flush on top face
		_add_box(strap_st, Vector3(0.0, h + st_thick * 0.55, sz_off), Vector3(w + st_thick * 1.6, st_thick, sw))
		# Left & Right vertical wrap bands hugging sides
		_add_box(strap_st, Vector3(-w * 0.5 - st_thick * 0.45, h * 0.5, sz_off), Vector3(st_thick, h + st_thick * 1.1, sw))
		_add_box(strap_st, Vector3( w * 0.5 + st_thick * 0.45, h * 0.5, sz_off), Vector3(st_thick, h + st_thick * 1.1, sw))
		# Bottom tuck
		_add_box(strap_st, Vector3(0.0, -st_thick * 0.4, sz_off), Vector3(w + st_thick * 1.4, st_thick, sw))
	strap_st.generate_normals()

	# Top strap lettering strip (sits cleanly 0.3mm above woven fabric top!)
	var stext_st := SurfaceTool.new()
	stext_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sz_off: float in [-l * 0.26, l * 0.26]:
		var y_t := h + st_thick * 1.18
		var tw := w * 0.44
		var tl := sw * 0.44
		_add_uv_quad(stext_st,
			Vector3(-tw, y_t, sz_off - tl), Vector3(tw, y_t, sz_off - tl),
			Vector3(tw, y_t, sz_off + tl), Vector3(-tw, y_t, sz_off + tl))
	stext_st.generate_normals()

	# Anodized Aluminum Strap Buckles (low-profile flush on side edge)
	var buck_st := SurfaceTool.new()
	buck_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sz_off: float in [-l * 0.26, l * 0.26]:
		_add_box(buck_st, Vector3(w * 0.44, h + st_thick * 0.85, sz_off), Vector3(st_thick * 3.0, st_thick * 1.4, sw * 1.24))
	buck_st.generate_normals()

	# Protected XT60 Power Connector & Silicone Lead (rear right)
	var xt_st := SurfaceTool.new()
	xt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(xt_st, Vector3(w * 0.46, h * 0.28, l * 0.52), Vector3(w * 0.24, h * 0.24, l * 0.14))
	xt_st.generate_normals()

	return {
		"pack": pack_st.commit(),
		"label": lbl_st.commit(),
		"caps": cap_st.commit(),
		"strap": strap_st.commit(),
		"strap_text": stext_st.commit(),
		"buckle": buck_st.commit(),
		"xt60": xt_st.commit(),
	}


static func get_battery_label_texture(label_style: String, title_line: String,
		spec_line: String, serial_str: String, stripe_hex: String) -> ImageTexture:
	var key := "bl:%s|%s|%s|%s|%s" % [label_style, title_line, spec_line, serial_str, stripe_hex]
	if _svg_tex_cache.has(key):
		return _svg_tex_cache[key] as ImageTexture

	var acc := PaletteScript.normalize_hex(stripe_hex)
	if acc.is_empty():
		acc = "#FFE100"
	var safe_title := _xml_escape(title_line.substr(0, 18))
	var safe_spec := _xml_escape(spec_line.substr(0, 22))
	var safe_ser := _xml_escape(serial_str.substr(0, 14))
	var body := ""

	match label_style:
		"clean_wrap":
			body = '<rect width="256" height="128" fill="none"/>'
		"minimal_spec":
			body = (
				'<rect x="6" y="6" width="244" height="116" rx="8" fill="#14181d" fill-opacity="0.88" stroke="%s" stroke-width="4"/>' +
				'<rect x="18" y="20" width="8" height="88" fill="%s"/>' +
				'<text x="38" y="54" fill="#f5f7f8" font-family="sans-serif" font-weight="bold" font-size="24">%s</text>' +
				'<text x="38" y="82" fill="%s" font-family="monospace" font-weight="bold" font-size="16">%s</text>' +
				'<text x="38" y="106" fill="#929ead" font-family="monospace" font-size="12">SN: %s</text>'
			) % [acc, acc, safe_title, acc, safe_spec, safe_ser]
		"hyper_c":
			body = (
				'<rect x="4" y="4" width="248" height="120" rx="8" fill="#0d1117" stroke="#f5f7f8" stroke-width="3"/>' +
				'<polygon points="4,4 102,4 74,124 4,124" fill="%s"/>' +
				'<polygon points="108,4 122,4 94,124 80,124" fill="#f5f7f8"/>' +
				'<text x="114" y="48" fill="#f5f7f8" font-family="sans-serif" font-weight="bold" font-size="22">%s</text>' +
				'<text x="114" y="78" fill="%s" font-family="monospace" font-weight="bold" font-size="17">%s</text>' +
				'<text x="114" y="108" fill="#929ead" font-family="monospace" font-size="12">%s</text>'
			) % [acc, safe_title, acc, safe_spec, safe_ser]
		"acro_cell":
			body = (
				'<rect x="4" y="4" width="248" height="120" rx="10" fill="#16191d" stroke="%s" stroke-width="4"/>' +
				'<rect x="4" y="16" width="248" height="22" fill="%s"/>' +
				'<text x="18" y="33" fill="#0c1015" font-family="sans-serif" font-weight="bold" font-size="16">%s</text>' +
				'<text x="18" y="76" fill="#f5f7f8" font-family="sans-serif" font-weight="bold" font-size="24">%s</text>' +
				'<rect x="18" y="92" width="140" height="4" fill="%s"/>' +
				'<text x="18" y="112" fill="#b9c2ca" font-family="monospace" font-size="12">%s</text>'
			) % [acc, acc, safe_title, safe_spec, acc, safe_ser]
		_:
			# volt_pro
			body = (
				'<rect x="4" y="4" width="248" height="120" rx="8" fill="#0b0c0e" stroke="%s" stroke-width="4"/>' +
				'<polygon points="18,22 36,22 28,50 42,50 18,98 25,62 12,62" fill="%s"/>' +
				'<text x="54" y="46" fill="%s" font-family="sans-serif" font-weight="bold" font-size="24">%s</text>' +
				'<text x="54" y="78" fill="#f5f7f8" font-family="monospace" font-weight="bold" font-size="18">%s</text>' +
				'<rect x="54" y="90" width="184" height="3" fill="%s" fill-opacity="0.7"/>' +
				'<text x="54" y="110" fill="#929ead" font-family="monospace" font-size="12">ID %s</text>'
			) % [acc, acc, acc, safe_title, safe_spec, acc, safe_ser]

	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="128" viewBox="0 0 256 128">%s</svg>' % body
	var img := Image.new()
	if img.load_svg_from_string(svg) != OK:
		img = Image.create(256, 128, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if label_style != "clean_wrap":
		# Composite real FreeType/HarfBuzz typography over SVG geometry (ThorVG ignores SVG <text>)
		var tx_x := 46 if label_style == "volt_pro" else (104 if label_style == "hyper_c" else 22)
		var tx_w := 256 - tx_x - 10
		var title_col := acc if label_style == "volt_pro" else ("#0C1015" if label_style == "acro_cell" else "#F5F7F8")
		_blit_text_into(img, title_line.substr(0, 16), "unbounded", title_col, "#080A0C",
				Rect2i(tx_x, 14 if label_style != "acro_cell" else 13, tx_w, 34 if label_style != "acro_cell" else 26))
		_blit_text_into(img, spec_line.substr(0, 20), "jetbrains", "#F5F7F8", "#080A0C",
				Rect2i(tx_x, 52, tx_w, 30))
		if not serial_str.strip_edges().is_empty():
			_blit_text_into(img, "SN " + serial_str.strip_edges().substr(0, 14), "jetbrains", acc, "#080A0C",
					Rect2i(tx_x, 88, tx_w, 24))
	img.fix_alpha_edges()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	if _svg_tex_cache.size() > 64:
		_svg_tex_cache.clear()
	_svg_tex_cache[key] = tex
	return tex


static func get_strap_or_plate_texture(text: String, fg_hex: String, bg_hex: String = "",
		transparent_bg: bool = true) -> ImageTexture:
	var key := "st:%s|%s|%s|%s" % [text, fg_hex, bg_hex, str(transparent_bg)]
	if _svg_tex_cache.has(key):
		return _svg_tex_cache[key] as ImageTexture
	var fg := PaletteScript.normalize_hex(fg_hex)
	if fg.is_empty(): fg = "#F5F7F8"
	var bg := PaletteScript.normalize_hex(bg_hex)
	if bg.is_empty(): bg = "#16191D"
	var clean_raw := text.strip_edges().substr(0, 16)
	var bg_svg := "" if transparent_bg else ('<rect x="4" y="4" width="248" height="56" rx="8" fill="%s" stroke="%s" stroke-width="4"/>' % [bg, fg])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="256" height="64" viewBox="0 0 256 64">%s</svg>' % bg_svg
	var img := Image.new()
	if bg_svg.is_empty() or img.load_svg_from_string(svg) != OK:
		img = Image.create(256, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if not clean_raw.is_empty():
		_blit_text_into(img, clean_raw, "unbounded", fg, "#080A0C", Rect2i(14, 10, 228, 44))
	img.fix_alpha_edges()
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	if _svg_tex_cache.size() > 64:
		_svg_tex_cache.clear()
	_svg_tex_cache[key] = tex
	return tex


static func _blit_text_into(dst: Image, txt: String, font_id: String, fg_hex: String,
		out_hex: String, rect: Rect2i) -> void:
	if dst == null or txt.strip_edges().is_empty() or rect.size.x < 8 or rect.size.y < 8:
		return
	var tim := TextRenderer.render_text_image({
		"text": txt,
		"font_id": font_id,
		"color": fg_hex,
		"outline_enabled": true,
		"outline_color": out_hex,
		"outline_width": 3,
		"align": "center",
		"badge_bg": false,
	}, 0)
	if tim == null or tim.is_empty():
		return
	var copy := tim.duplicate() as Image
	if copy.get_format() != Image.FORMAT_RGBA8:
		copy.convert(Image.FORMAT_RGBA8)
	copy.resize(rect.size.x, rect.size.y, Image.INTERPOLATE_BILINEAR)
	dst.blend_rect(copy, Rect2i(Vector2i.ZERO, copy.get_size()), rect.position)


# ==============================================================================
# 4. MODULAR CARBON FRAME KITS (fitted to exact motor coordinates!)
# ==============================================================================
static func build_frame_meshes(style: String, motor_positions: Array[Vector3],
		prop_radius: float, deck_h: float, base_y: float) -> Dictionary:
	var span := 0.16
	for mp in motor_positions:
		span = maxf(span, Vector2(mp.x, mp.z).length() * 2.0)

	var arm_w := clampf(span * (0.095 if style == "reinforced" else (0.056 if style == "racing" else 0.072)), 0.008, 0.042)
	var arm_h := clampf(span * (0.030 if style == "reinforced" else (0.018 if style == "racing" else 0.022)), 0.003, 0.016)
	var plate_w := clampf(span * (0.22 if style == "racing" else (0.28 if style == "long_range" else 0.25)), 0.032, 0.16)
	var plate_l := clampf(span * (0.68 if style == "long_range" else (0.50 if style == "racing" else 0.58)), 0.068, 0.34)
	var plate_t := maxf(arm_h * 0.72, 0.0022)
	var top_y := base_y + maxf(deck_h, span * 0.13)

	# 1. Bottom Plate + Carbon Arms + Motor Mount Pads (zone: frame)
	var arms_st := SurfaceTool.new()
	arms_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_chamfered_box(arms_st, Vector3(0.0, base_y + plate_t * 0.5, 0.0), Vector3(plate_w, plate_t, plate_l), plate_w * 0.12)
	for mp in motor_positions:
		var m2d := Vector3(mp.x, base_y + arm_h * 0.5, mp.z)
		var root_pt := Vector3(clampf(mp.x * 0.18, -plate_w * 0.32, plate_w * 0.32), base_y + arm_h * 0.5, clampf(mp.z * 0.22, -plate_l * 0.32, plate_l * 0.32))
		var v := m2d - root_pt
		var len_a := v.length()
		if len_a > 0.01:
			var yaw := atan2(v.x, v.z)
			_add_box(arms_st, (root_pt + m2d) * 0.5, Vector3(arm_w, arm_h, len_a), Basis(Vector3.UP, yaw))
		# Circular carbon motor mounting pad at arm tip
		_build_cylinder_at(arms_st, Vector3(mp.x, base_y, mp.z), arm_w * 0.88, arm_h * 1.08, 16)
		# Reinforced cross-braces for Reinforced Freestyle
		if style == "reinforced":
			var mid := (root_pt + m2d) * 0.55
			_add_box(arms_st, mid + Vector3(0.0, arm_h * 0.65, 0.0), Vector3(arm_w * 0.60, arm_h * 0.55, len_a * 0.48), Basis(Vector3.UP, atan2(v.x, v.z)))
	arms_st.generate_normals()

	# 2. Top Plate (zone: body_primary — cleanly bevelled freestyle battery deck!)
	var top_st := SurfaceTool.new()
	top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_w := plate_w * (0.86 if style == "racing" else 0.96)
	var top_l := plate_l * (0.88 if style == "racing" else 1.02)
	_add_chamfered_box(top_st, Vector3(0.0, top_y, 0.0), Vector3(top_w, plate_t, top_l), top_w * 0.10)
	# Sleek side camera plates
	var cam_z := -top_l * 0.44
	var cam_h := (top_y - base_y)
	for sx: float in [-1.0, 1.0]:
		_add_box(top_st, Vector3(sx * top_w * 0.44, base_y + cam_h * 0.5, cam_z), Vector3(plate_t * 1.1, cam_h, top_l * 0.16))
	top_st.generate_normals()

	# 3. Machined Aluminum Standoffs (zone: hardware)
	var hw_st := SurfaceTool.new()
	hw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var so_r := clampf(span * 0.015, 0.0022, 0.007)
	var so_h := maxf(top_y - base_y - plate_t, 0.014)
	var so_x := top_w * 0.40
	var so_zs: Array[float] = [-top_l * 0.36, 0.0, top_l * 0.38]
	for sz: float in so_zs:
		for sx: float in [-so_x, so_x]:
			_build_cylinder_at(hw_st, Vector3(sx, base_y + plate_t * 0.5, sz), so_r, so_h, 10)
	hw_st.generate_normals()

	# 4. Integrated Cinewhoop Aerodynamic Ducts (only for frame_cinewhoop)
	var duct_mesh: ArrayMesh = null
	if style == "cinewhoop":
		var duct_st := SurfaceTool.new()
		duct_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var duct_r := prop_radius * 1.045
		var duct_wall := clampf(prop_radius * 0.11, 0.004, 0.014)
		var duct_h := clampf(prop_radius * 0.44, 0.018, 0.048)
		for mp in motor_positions:
			_build_hollow_ring_at(duct_st, Vector3(mp.x, base_y, mp.z), duct_r, duct_r + duct_wall, 0.0, maxf(duct_h, mp.y - base_y + 0.008), 28)
		duct_st.generate_normals()
		duct_mesh = duct_st.commit()

	return {
		"top_y": top_y + plate_t * 0.5,
		"cam_z": cam_z,
		"arms": arms_st.commit(),
		"top_plate": top_st.commit(),
		"standoffs": hw_st.commit(),
		"ducts": duct_mesh,
	}


# ==============================================================================
# 5. MODULAR FPV CAMERAS (with tilt pivot & protected dark optical glass lens!)
# ==============================================================================
static func get_camera_meshes(style: String) -> Dictionary:
	if _cam_mesh_cache.has(style):
		return _cam_mesh_cache[style] as Dictionary

	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bezel_st := SurfaceTool.new()
	bezel_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var guard_st := SurfaceTool.new()
	guard_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lens_st := SurfaceTool.new()
	lens_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Normalized around ~20mm camera size (scaled cleanly to drone size on mount)
	var bw := 0.020 if style == "micro_19mm" else (0.024 if style == "hd_digital" else 0.021)
	var bh := 0.020 if style == "micro_19mm" else (0.022 if style == "hd_digital" else 0.021)
	var bl := 0.019 if style == "micro_19mm" else (0.024 if style == "hd_digital" else 0.022)
	var lens_r := bw * (0.38 if style == "hd_digital" else 0.34)
	var barrel_l := 0.010 if style == "hd_digital" else 0.008

	_add_chamfered_box(body_st, Vector3(0.0, 0.0, 0.0), Vector3(bw, bh, bl), 0.002)
	if style == "hd_digital":
		# Finned aluminum heatsink ribs along top & sides
		for i in range(4):
			var z_f := -bl * 0.28 + float(i) * (bl * 0.19)
			_add_box(body_st, Vector3(0.0, bh * 0.54, z_f), Vector3(bw * 0.88, 0.0022, 0.0018))
	body_st.generate_normals()

	# Anodized barrel & front bezel ring facing -Z
	var rot_fwd := Basis(Vector3.RIGHT, -PI * 0.5)
	_build_hollow_ring_xf(bezel_st, lens_r * 0.82, lens_r * 1.12, 0.0, barrel_l, 20, Transform3D(rot_fwd, Vector3(0.0, 0.0, -bl * 0.48)))
	bezel_st.generate_normals()

	# Protective TPU Camera Hood / Visor / Cage
	var g_pad := 0.0024
	var hood_ext := 0.010 if style == "cine_hood" else 0.005
	_add_box(guard_st, Vector3(0.0, bh * 0.5 + g_pad * 0.5, -hood_ext * 0.35), Vector3(bw + g_pad * 2.0, g_pad, bl + hood_ext))
	_add_box(guard_st, Vector3(-bw * 0.5 - g_pad * 0.5, 0.0, -hood_ext * 0.2), Vector3(g_pad, bh + g_pad * 2.0, bl + hood_ext * 0.6))
	_add_box(guard_st, Vector3( bw * 0.5 + g_pad * 0.5, 0.0, -hood_ext * 0.2), Vector3(g_pad, bh + g_pad * 2.0, bl + hood_ext * 0.6))
	guard_st.generate_normals()

	# Curved optical glass dome facing -Z (STRICTLY protected_lens!)
	_build_lens_dome(lens_st, lens_r * 0.84, barrel_l * 0.36, Vector3(0.0, 0.0, -bl * 0.48 - barrel_l * 0.85))
	lens_st.generate_normals()

	var res := {
		"body": body_st.commit(),
		"bezel": bezel_st.commit(),
		"guard": guard_st.commit(),
		"lens": lens_st.commit(),
	}
	_cam_mesh_cache[style] = res
	return res


# ==============================================================================
# 6. MODULAR ANTENNAS (Stubby Lollipop / Long VTX / Dual Diversity / ELRS Immortal-T)
# ==============================================================================
static func get_antenna_meshes(style: String) -> Dictionary:
	if _ant_mesh_cache.has(style):
		return _ant_mesh_cache[style] as Dictionary

	var mount_st := SurfaceTool.new()
	mount_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mast_st := SurfaceTool.new()
	mast_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cap_st := SurfaceTool.new()
	cap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band_st := SurfaceTool.new()
	band_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Molded TPU rear antenna seat
	_add_chamfered_box(mount_st, Vector3(0.0, 0.005, 0.0), Vector3(0.018, 0.010, 0.018), 0.002)

	match style:
		"long_vtx":
			var tilt := Basis(Vector3.RIGHT, deg_to_rad(24.0))
			_build_cylinder_xf(mast_st, 0.0022, 0.068, 10, Transform3D(tilt, Vector3(0.0, 0.008, 0.002)))
			var top_p := Vector3(0.0, 0.008, 0.002) + tilt * Vector3(0.0, 0.068, 0.0)
			_build_lollipop_cap(cap_st, 0.0072, 0.015, Transform3D(tilt, top_p))
			_build_cylinder_xf(band_st, 0.0078, 0.003, 14, Transform3D(tilt, top_p + tilt * Vector3(0.0, 0.005, 0.0)))
		"dual_vtx":
			for sx: float in [-1.0, 1.0]:
				var v_rot := Basis(Vector3.RIGHT, deg_to_rad(20.0)) * Basis(Vector3.FORWARD, deg_to_rad(sx * 28.0))
				var base_p := Vector3(sx * 0.006, 0.008, 0.002)
				_build_cylinder_xf(mast_st, 0.0020, 0.044, 10, Transform3D(v_rot, base_p))
				var tip_p := base_p + v_rot * Vector3(0.0, 0.044, 0.0)
				_build_lollipop_cap(cap_st, 0.0062, 0.012, Transform3D(v_rot, tip_p))
				_build_cylinder_xf(band_st, 0.0067, 0.0025, 12, Transform3D(v_rot, tip_p + v_rot * Vector3(0.0, 0.004, 0.0)))
		"immortal_t":
			# Horizontal ELRS T-dipole bar + compact stubby VTX cap
			_build_cylinder_xf(mast_st, 0.0018, 0.082, 10, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.041, 0.008, 0.008)))
			_add_box(band_st, Vector3(-0.036, 0.008, 0.008), Vector3(0.009, 0.0048, 0.0048))
			_add_box(band_st, Vector3( 0.036, 0.008, 0.008), Vector3(0.009, 0.0048, 0.0048))
			var st_tilt := Basis(Vector3.RIGHT, deg_to_rad(26.0))
			_build_cylinder_xf(mast_st, 0.0024, 0.022, 10, Transform3D(st_tilt, Vector3(0.0, 0.008, 0.0)))
			var tip_t := Vector3(0.0, 0.008, 0.0) + st_tilt * Vector3(0.0, 0.022, 0.0)
			_build_lollipop_cap(cap_st, 0.0066, 0.012, Transform3D(st_tilt, tip_t))
		_:
			# Stubby Lollipop RHCP
			var tilt := Basis(Vector3.RIGHT, deg_to_rad(28.0))
			_build_cylinder_xf(mast_st, 0.0026, 0.028, 12, Transform3D(tilt, Vector3(0.0, 0.008, 0.002)))
			var top_p := Vector3(0.0, 0.008, 0.002) + tilt * Vector3(0.0, 0.028, 0.0)
			_build_lollipop_cap(cap_st, 0.0074, 0.014, Transform3D(tilt, top_p))
			_build_cylinder_xf(band_st, 0.0080, 0.003, 14, Transform3D(tilt, top_p + tilt * Vector3(0.0, 0.0045, 0.0)))

	mount_st.generate_normals()
	mast_st.generate_normals()
	cap_st.generate_normals()
	band_st.generate_normals()
	var res := {
		"mount": mount_st.commit(),
		"mast": mast_st.commit(),
		"cap": cap_st.commit(),
		"band": band_st.commit(),
	}
	_ant_mesh_cache[style] = res
	return res


# ==============================================================================
# 7. MODULAR FREESTYLE ACCESSORIES (8 engineered add-on kits)
# ==============================================================================
static func build_prop_guards_mesh(motor_positions: Array[Vector3], prop_radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := prop_radius * 1.07
	var r_out := prop_radius * 1.15
	var gh := clampf(prop_radius * 0.24, 0.009, 0.028)
	for mp in motor_positions:
		var base_c := Vector3(mp.x, mp.y + 0.002, mp.z)
		_build_hollow_ring_at(st, base_c, r_in, r_out, 0.0, gh, 26)
		# Two sleek struts linking motor mount to outer guard ring
		for ang_off: float in [-0.65, 0.65]:
			var base_ang: float = atan2(mp.z, mp.x) + ang_off
			var p0 := Vector3(mp.x, mp.y + 0.003, mp.z)
			var p1 := Vector3(mp.x + cos(base_ang) * r_in, mp.y + 0.003, mp.z + sin(base_ang) * r_in)
			var dv := p1 - p0
			_add_box(st, (p0 + p1) * 0.5, Vector3(clampf(prop_radius * 0.06, 0.003, 0.008), clampf(prop_radius * 0.05, 0.0025, 0.006), dv.length()), Basis(Vector3.UP, atan2(dv.x, dv.z)))
	st.generate_normals()
	return st.commit()


static func build_tpu_bumpers_mesh(front_z: float, rear_z: float, belly_y: float, span: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bw := clampf(span * 0.20, 0.028, 0.12)
	var bh := clampf(span * 0.042, 0.008, 0.024)
	var bt := clampf(span * 0.028, 0.0045, 0.015)
	# Sleek low-profile front & rear edge bumpers protecting bottom plate without blocking FPV lens
	_add_chamfered_box(st, Vector3(0.0, belly_y + bh * 0.55, front_z - bt * 0.40), Vector3(bw, bh, bt), bt * 0.30)
	_add_chamfered_box(st, Vector3(0.0, belly_y + bh * 0.50, rear_z + bt * 0.40), Vector3(bw * 0.92, bh * 0.85, bt), bt * 0.28)
	st.generate_normals()
	return st.commit()


static func build_arm_guards_mesh(motor_positions: Array[Vector3], bell_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gr := maxf(bell_r * 1.18, 0.012)
	var gh := maxf(bell_r * 0.55, 0.006)
	for mp in motor_positions:
		var ang := atan2(mp.z, mp.x)
		var outer := Vector3(mp.x + cos(ang) * gr * 0.42, mp.y - gh * 0.35, mp.z + sin(ang) * gr * 0.42)
		_build_hollow_ring_at(st, Vector3(mp.x, mp.y - gh * 0.55, mp.z), gr * 0.72, gr * 1.06, 0.0, gh, 16)
		_add_chamfered_box(st, outer, Vector3(gr * 0.95, gh * 1.15, gr * 0.75), gh * 0.22)
	st.generate_normals()
	return st.commit()


static func build_landing_gear_mesh(motor_positions: Array[Vector3], span: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fh := clampf(span * 0.055, 0.009, 0.036)
	var fr := clampf(span * 0.032, 0.005, 0.020)
	for mp in motor_positions:
		var p := Vector3(mp.x, mp.y - fh * 0.9, mp.z)
		_build_lathe_at(st, p, [
			Vector2(0.0, 0.0), Vector2(fr * 1.15, 0.0), Vector2(fr * 1.10, fh * 0.35),
			Vector2(fr * 0.75, fh), Vector2(0.0, fh),
		], 12)
	st.generate_normals()
	return st.commit()


static func get_action_cam_meshes() -> Dictionary:
	if _acc_mesh_cache.has("action_cam"):
		return _acc_mesh_cache["action_cam"] as Dictionary

	var mount_st := SurfaceTool.new()
	mount_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body_st := SurfaceTool.new()
	body_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lens_st := SurfaceTool.new()
	lens_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Angled TPU freestyle couch mount (25 deg tilt)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(24.0))
	_add_chamfered_box(mount_st, Vector3(0.0, 0.005, 0.0), Vector3(0.034, 0.008, 0.026), 0.002)
	_add_chamfered_box(mount_st, Vector3(0.0, 0.017, 0.005), Vector3(0.042, 0.028, 0.018), 0.003, tilt)
	mount_st.generate_normals()

	# Sleek compact 4K action camera chassis (Hero-Mini style)
	var c_pos := Vector3(0.0, 0.020, 0.001)
	_add_chamfered_box(body_st, c_pos, Vector3(0.036, 0.027, 0.020), 0.003, tilt)
	# Square anodized lens bezel frame
	var bezel_p := c_pos + tilt * Vector3(0.006, 0.002, -0.0115)
	_add_chamfered_box(body_st, bezel_p, Vector3(0.015, 0.015, 0.005), 0.0015, tilt)
	body_st.generate_normals()

	# Dark optical lens glass (strictly protected_lens!)
	var lens_p := c_pos + tilt * Vector3(0.006, 0.002, -0.0142)
	_build_lens_dome_xf(lens_st, 0.0058, 0.0022, Transform3D(tilt, lens_p))
	lens_st.generate_normals()

	var res := {
		"mount": mount_st.commit(),
		"body": body_st.commit(),
		"lens": lens_st.commit(),
	}
	_acc_mesh_cache["action_cam"] = res
	return res


static func build_aero_fin_mesh(span: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fl := clampf(span * 0.24, 0.036, 0.14)
	var fh := clampf(span * 0.13, 0.020, 0.075)
	var ft := clampf(span * 0.022, 0.0036, 0.012)
	# Sculpted swept shark-fin profile extruded cleanly along X
	var pts := [
		Vector2(-fl * 0.50, 0.0),
		Vector2( fl * 0.50, 0.0),
		Vector2( fl * 0.44, fh * 0.85),
		Vector2( fl * 0.15, fh),
		Vector2(-fl * 0.18, fh * 0.55),
	]
	_extrude_polygon_x(st, pts, ft)
	# Base flange
	_add_chamfered_box(st, Vector3(0.0, ft * 0.4, 0.0), Vector3(ft * 3.2, ft * 0.8, fl * 0.92), ft * 0.2)
	st.generate_normals()
	return st.commit()


static func build_cable_clips_mesh(motors: Array, span: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cw := clampf(span * 0.085, 0.011, 0.042)
	var ch := clampf(span * 0.036, 0.0055, 0.018)
	var cl := clampf(span * 0.042, 0.007, 0.022)
	for m in motors:
		var mp: Vector3 = m.active_pos
		var yaw := atan2(mp.x, mp.z)
		for t: float in [0.46, 0.68]:
			var pos: Vector3 = m[t]
			if not pos.is_finite():
				continue
			_add_chamfered_box(st, pos, Vector3(cw, ch, cl), ch * 0.18, Basis(Vector3.UP, yaw))
	st.generate_normals()
	return st.commit()


static func build_nameplate_meshes(span: float) -> Dictionary:
	var pw := clampf(span * 0.18, 0.028, 0.095)
	var pl := pw * 0.30
	var ph := maxf(pw * 0.06, 0.0018)

	var base_st := SurfaceTool.new()
	base_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_chamfered_box(base_st, Vector3(0.0, ph * 0.5, 0.0), Vector3(pw, ph, pl), ph * 0.25)
	base_st.generate_normals()

	var face_st := SurfaceTool.new()
	face_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := ph + 0.0004
	var hw := pw * 0.46
	var hl := pl * 0.44
	_add_uv_quad(face_st,
		Vector3(-hw, y, -hl), Vector3(hw, y, -hl),
		Vector3(hw, y, hl), Vector3(-hw, y, hl))
	face_st.generate_normals()
	return {"base": base_st.commit(), "face": face_st.commit()}


# ==============================================================================
# LOW-LEVEL GEOMETRY PRIMITIVES (clean UVs, normals, chamfers, lathes)
# ==============================================================================
static func _build_lathe(st: SurfaceTool, profile: Array, segs: int) -> void:
	_build_lathe_at(st, Vector3.ZERO, profile, segs)


static func _build_lathe_at(st: SurfaceTool, offset: Vector3, profile: Array, segs: int) -> void:
	for pi in range(profile.size() - 1):
		var p0: Vector2 = profile[pi]
		var p1: Vector2 = profile[pi + 1]
		var v0 := float(pi) / float(maxi(profile.size() - 1, 1))
		var v1 := float(pi + 1) / float(maxi(profile.size() - 1, 1))
		for s in range(segs):
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var q00 := offset + Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var q10 := offset + Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var q11 := offset + Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			var q01 := offset + Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(q00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(q10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(q11)
			st.set_uv(Vector2(u0, v0)); st.add_vertex(q00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(q11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(q01)


static func _build_lollipop_cap(st: SurfaceTool, radius: float, height: float, xf: Transform3D) -> void:
	var profile := [
		Vector2(0.0, 0.0),
		Vector2(radius * 0.55, 0.0),
		Vector2(radius * 0.92, height * 0.25),
		Vector2(radius, height * 0.55),
		Vector2(radius * 0.85, height * 0.82),
		Vector2(radius * 0.45, height * 0.96),
		Vector2(0.0, height),
	]
	for pi in range(profile.size() - 1):
		var p0: Vector2 = profile[pi]
		var p1: Vector2 = profile[pi + 1]
		for s in range(16):
			var a0 := TAU * float(s) / 16.0
			var a1 := TAU * float(s + 1) / 16.0
			var q00 := xf * Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var q10 := xf * Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var q11 := xf * Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			var q01 := xf * Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			st.set_uv(Vector2(float(s) / 16.0, float(pi) / 6.0)); st.add_vertex(q00)
			st.set_uv(Vector2(float(s + 1) / 16.0, float(pi + 1) / 6.0)); st.add_vertex(q11)
			st.set_uv(Vector2(float(s + 1) / 16.0, float(pi) / 6.0)); st.add_vertex(q10)
			st.set_uv(Vector2(float(s) / 16.0, float(pi) / 6.0)); st.add_vertex(q00)
			st.set_uv(Vector2(float(s) / 16.0, float(pi + 1) / 6.0)); st.add_vertex(q01)
			st.set_uv(Vector2(float(s + 1) / 16.0, float(pi + 1) / 6.0)); st.add_vertex(q11)


static func _build_hollow_ring(st: SurfaceTool, r_in: float, r_out: float,
		y0: float, y1: float, segs: int) -> void:
	_build_hollow_ring_xf(st, r_in, r_out, y0, y1, segs, Transform3D.IDENTITY)


static func _build_hollow_ring_at(st: SurfaceTool, pos: Vector3, r_in: float, r_out: float,
		y0: float, y1: float, segs: int) -> void:
	_build_hollow_ring_xf(st, r_in, r_out, y0, y1, segs, Transform3D(Basis.IDENTITY, pos))


static func _build_hollow_ring_xf(st: SurfaceTool, r_in: float, r_out: float,
		y0: float, y1: float, segs: int, xf: Transform3D) -> void:
	for s in range(segs):
		var a0 := TAU * float(s) / float(segs)
		var a1 := TAU * float(s + 1) / float(segs)
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var ob0 := xf * Vector3(c0 * r_out, y0, s0 * r_out)
		var ob1 := xf * Vector3(c1 * r_out, y0, s1 * r_out)
		var ot0 := xf * Vector3(c0 * r_out, y1, s0 * r_out)
		var ot1 := xf * Vector3(c1 * r_out, y1, s1 * r_out)
		var ib0 := xf * Vector3(c0 * r_in, y0, s0 * r_in)
		var ib1 := xf * Vector3(c1 * r_in, y0, s1 * r_in)
		var it0 := xf * Vector3(c0 * r_in, y1, s0 * r_in)
		var it1 := xf * Vector3(c1 * r_in, y1, s1 * r_in)
		# Outer wall
		_add_uv_quad(st, ob0, ob1, ot1, ot0)
		# Inner wall
		_add_uv_quad(st, ib1, ib0, it0, it1)
		# Top cap
		_add_uv_quad(st, it0, ot0, ot1, it1)
		# Bottom cap
		_add_uv_quad(st, ob0, ob1, ib1, ib0)


static func _build_cylinder_at(st: SurfaceTool, pos: Vector3, r: float, h: float, segs: int) -> void:
	_build_cylinder_xf(st, r, h, segs, Transform3D(Basis.IDENTITY, pos))


static func _build_cylinder_xf(st: SurfaceTool, r: float, h: float, segs: int, xf: Transform3D) -> void:
	var bc := xf * Vector3(0.0, 0.0, 0.0)
	var tc := xf * Vector3(0.0, h, 0.0)
	for s in range(segs):
		var a0 := TAU * float(s) / float(segs)
		var a1 := TAU * float(s + 1) / float(segs)
		var b0 := xf * Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var b1 := xf * Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var t0 := xf * Vector3(cos(a0) * r, h, sin(a0) * r)
		var t1 := xf * Vector3(cos(a1) * r, h, sin(a1) * r)
		_add_uv_quad(st, b0, t0, t1, b1)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(tc)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(t0)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(bc)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b1)


static func _build_lens_dome(st: SurfaceTool, radius: float, bulge: float, center: Vector3) -> void:
	_build_lens_dome_xf(st, radius, bulge, Transform3D(Basis.IDENTITY, center))


static func _build_lens_dome_xf(st: SurfaceTool, radius: float, bulge: float, xf: Transform3D) -> void:
	var rings := 5
	var segs := 18
	for ri in range(rings):
		var t0 := float(ri) / float(rings)
		var t1 := float(ri + 1) / float(rings)
		var r0 := radius * t0
		var r1 := radius * t1
		var z0 := -bulge * cos(t0 * PI * 0.5)
		var z1 := -bulge * cos(t1 * PI * 0.5)
		for s in range(segs):
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var p00 := xf * Vector3(cos(a0) * r0, sin(a0) * r0, z0)
			var p10 := xf * Vector3(cos(a1) * r0, sin(a1) * r0, z0)
			var p11 := xf * Vector3(cos(a1) * r1, sin(a1) * r1, z1)
			var p01 := xf * Vector3(cos(a0) * r1, sin(a0) * r1, z1)
			_add_uv_quad(st, p00, p01, p11, p10)


static func _add_box(st: SurfaceTool, center: Vector3, sz: Vector3, rot: Basis = Basis.IDENTITY) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var xf := Transform3D(rot, center)
	var v000 := xf * Vector3(-hx, -hy, -hz)
	var v100 := xf * Vector3( hx, -hy, -hz)
	var v110 := xf * Vector3( hx,  hy, -hz)
	var v010 := xf * Vector3(-hx,  hy, -hz)
	var v001 := xf * Vector3(-hx, -hy,  hz)
	var v101 := xf * Vector3( hx, -hy,  hz)
	var v111 := xf * Vector3( hx,  hy,  hz)
	var v011 := xf * Vector3(-hx,  hy,  hz)
	# +Y top
	_add_uv_quad(st, v010, v110, v111, v011)
	# -Y bottom
	_add_uv_quad(st, v001, v101, v100, v000)
	# -Z front
	_add_uv_quad(st, v000, v100, v110, v010)
	# +Z back
	_add_uv_quad(st, v101, v001, v011, v111)
	# +X right
	_add_uv_quad(st, v100, v101, v111, v110)
	# -X left
	_add_uv_quad(st, v001, v000, v010, v011)


static func _add_chamfered_box(st: SurfaceTool, center: Vector3, sz: Vector3,
		chamfer: float, rot: Basis = Basis.IDENTITY) -> void:
	var c := clampf(chamfer, 0.0, minf(sz.x, minf(sz.y, sz.z)) * 0.34)
	if c < 0.0004:
		_add_box(st, center, sz, rot)
		return
	# Clean 3-tier bevelled octagonal profile extruded along Z
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var xf := Transform3D(rot, center)
	var profile := [
		Vector2(-hx + c, -hy),
		Vector2( hx - c, -hy),
		Vector2( hx, -hy + c),
		Vector2( hx,  hy - c),
		Vector2( hx - c,  hy),
		Vector2(-hx + c,  hy),
		Vector2(-hx,  hy - c),
		Vector2(-hx, -hy + c),
	]
	var cnt := profile.size()
	var fc := xf * Vector3(0.0, 0.0, -hz)
	var bc := xf * Vector3(0.0, 0.0,  hz)
	for i in range(cnt):
		var ni := (i + 1) % cnt
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[ni]
		var f0 := xf * Vector3(p0.x, p0.y, -hz)
		var f1 := xf * Vector3(p1.x, p1.y, -hz)
		var b0 := xf * Vector3(p0.x, p0.y,  hz)
		var b1 := xf * Vector3(p1.x, p1.y,  hz)
		_add_uv_quad(st, f0, b0, b1, f1)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(fc)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(f0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(f1)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(bc)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(b0)


static func _extrude_polygon_x(st: SurfaceTool, pts: Array, thickness_x: float) -> void:
	var hx := thickness_x * 0.5
	var cnt := pts.size()
	var cx := Vector2.ZERO
	for p in pts:
		cx += p as Vector2
	cx /= float(cnt)
	var lc := Vector3(-hx, cx.y, cx.x)
	var rc := Vector3( hx, cx.y, cx.x)
	for i in range(cnt):
		var ni := (i + 1) % cnt
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[ni]
		var l0 := Vector3(-hx, p0.y, p0.x)
		var l1 := Vector3(-hx, p1.y, p1.x)
		var r0 := Vector3( hx, p0.y, p0.x)
		var r1 := Vector3( hx, p1.y, p1.x)
		_add_uv_quad(st, l0, l1, r1, r0)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(lc)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(l0)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(l1)
		st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(rc)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(r1)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(r0)


static func _add_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)


static func _xml_escape(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")

# Build one faceted shell per moving part. Coordinates are in the aligned
# airframe space used for the surface probes, with roots buried below the skin.
static func build_rime(plates: Array, clusters: Array, tier: int) -> ArrayMesh:
	if plates.is_empty() and clusters.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for plate in plates:
		var width: float = plate.width
		var h := width * 0.64
		var origin: Vector3 = plate.point
		_add_chamfered_box(st, origin-Vector3.UP*h*0.16, Vector3(width,h,width*0.82),
				width*0.16, plate.rotation)
		if tier > 0:
			_build_cylinder_at(st, origin+Vector3.UP*h*0.34,width*0.108,width*0.06,6)
	for group in clusters:
		var base: Vector3 = group.point
		var unit: float = group.size
		var down: bool = group.down
		var count := 1 if down else (3 if tier == 0 else 5)
		for i in count:
			var angle := i * 2.4 + float(group.phase)
			var radial := Vector3(cos(angle),0,sin(angle))
			var foot := base + radial*unit*(0.0 if i == 0 else 0.23)
			var direction := Vector3.DOWN if down else (Vector3.UP+radial*(0.26+0.16*i)).normalized()
			var length := unit*(1.0 if i == 0 else 0.93-i*0.135)
			var radius := unit*(0.136 if down else 0.176-i*0.014)
			_add_shard(st,foot,direction,length,radius,4 if tier == 0 else 5+i%2)
	st.generate_normals()
	return st.commit()


static func _add_shard(st: SurfaceTool, origin: Vector3, axis: Vector3, length: float,
		radius: float, sides: int) -> void:
	var basis := Basis(Quaternion(Vector3.UP,axis))
	var root := origin-axis*radius
	var point := origin+axis*length+basis.x*radius*0.45
	for i in sides:
		var a := TAU*float(i)/sides
		var b := TAU*float(i+1)/sides
		var u := (basis.x*cos(a)+basis.z*sin(a))*radius
		var v := (basis.x*cos(b)+basis.z*sin(b))*radius
		var shoulder := origin+axis*length*0.67
		var left := shoulder+u*0.72
		var right := shoulder+v*0.72
		_add_uv_quad(st,root+u,root+v,right,left)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(left)
		st.add_vertex(right)
		st.add_vertex(point)
