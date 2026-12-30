extends RefCounted

## Profile-lofted workshop hardware. Each material is batched into a single
## indexed mesh, including the fasteners, interrupted flanges and cable runs.
const Labels := preload("res://workshop/scripts/workshop_part_meshes.gd")
static var _cache := {}
var _surfaces := {}
static var _last_pack := {}
static var _pack_size := Vector3.ZERO
static var _pack_tier := ""


static func clear_cache() -> void:
	_cache.clear()
	_last_pack = {}


func _surface(key: String) -> SurfaceTool:
	if not _surfaces.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[key] = st
	return _surfaces[key]


func _finish() -> Dictionary:
	var result := {}
	for key in _surfaces:
		var st: SurfaceTool = _surfaces[key]
		st.generate_normals()
		st.index()
		result[key] = st.commit()
	return result


func _join(st: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, close := true) -> void:
	for i in range(a.size() if close else a.size() - 1):
		var j := (i + 1) % a.size()
		if a[i] != a[j]:
			st.add_vertex(a[i])
			st.add_vertex(a[j])
			st.add_vertex(b[j])
		if b[i] != b[j]:
			st.add_vertex(a[i])
			st.add_vertex(b[j])
			st.add_vertex(b[i])


## Each profile pair describes radius and axial distance. Partial turns
## close both end faces to form vent ribs and machined radial webs.
func _turn(key: String, profile: Array, steps: int, xf := Transform3D.IDENTITY,
		start := 0.0, sweep := TAU) -> void:
	if steps > 24:
		steps = 24
	var st := _surface(key)
	var last := PackedVector3Array()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for p in range(0, profile.size(), 2):
		var ring := PackedVector3Array()
		for i in range(steps + 1):
			var a := start + sweep * i / steps
			var r := float(profile[p])
			ring.append(xf * Vector3(r * cos(a), profile[p+1], r * sin(a)))
		if not last.is_empty():
			_join(st, last, ring, false)
		left.append(ring[0])
		right.append(ring[-1])
		last = ring
	if sweep < TAU:
		for i in range(1, left.size() - 2):
			for v in [left[0], left[i+1], left[i], right[0], right[i], right[i+1]]:
				st.add_vertex(v)


## Contoured cross sections around Z, including radiused corners and lips.
func _shell(key: String, center: Vector3, width: float, height: float, radius: float,
		sections: Array, basis := Basis.IDENTITY) -> void:
	var st := _surface(key)
	var last := PackedVector3Array()
	for section: Vector2 in sections:
		var ring := PackedVector3Array()
		for corner in range(4):
			var a := corner * PI * 0.5
			var c := Vector2(signf(cos(a + PI/4)) * (width/2 - radius), signf(sin(a + PI/4)) * (height/2 - radius))
			for i in range(6):
				var xy := (c + Vector2.from_angle(a + i * PI / 10) * radius) * section.y
				ring.append(center + basis * Vector3(xy.x, xy.y, section.x))
		if not last.is_empty():
			_join(st, ring, last)
		last = ring


func _lead(key: String, path: Array, radius: float) -> void:
	var st := _surface(key)
	var last := PackedVector3Array()
	var normal := Vector3.UP
	for i in range(17):
		var t := i / 16.0
		var point := (path[0] as Vector3).bezier_interpolate(path[1], path[2], path[3], t)
		var axis := (path[0] as Vector3).bezier_derivative(path[1], path[2], path[3], t).normalized()
		normal = normal.slide(axis).normalized()
		var ring := PackedVector3Array()
		for k in range(10):
			ring.append(point + normal.rotated(axis, -TAU * k / 10.0) * radius)
		if i > 0:
			_join(st, last, ring)
		last = ring


static func motor(style: String) -> Dictionary:
	if _cache.has(style):
		return _cache[style]
	var m := new()
	var heavy := style == "2807_heavy"
	var aero := style == "2306_aero"
	var r := 0.55 if heavy else (0.49 if aero else 0.47)
	var h := 0.78 if heavy else (0.64 if aero else 0.72)
	var vents := 8 if heavy else (6 if aero else 5)
	m._turn("stator", [0,0, r*.76,0, r*.85,.026, r*.85,.086, r*.77,.113, .18,.113, .18,h*.8, .09,h*.85, .09,h+.35, 0,h+.35], 36)
	# Twelve pole shoes with individually separated enamel windings.
	for pole in range(12):
		var a := pole * TAU / 12
		m._turn("stator", [.17,.12, r*.72,.12, r*.72,h*.77, .17,h*.77, .17,.12], 4, Transform3D.IDENTITY, a, .32)
		for i in range(5):
			var y := .126 + i * (h * .72 - .12) / 5
			var dy := (h * .72 - .12) / 5
			m._turn("copper", [r*.48,y, r*.75,y, r*.805,y+dy*.23, r*.805,y+dy*.75, r*.75,y+dy*.94, r*.48,y+dy*.94, r*.48,y], 4, Transform3D.IDENTITY, a-.053, .425)
	m._turn("bell", [r*.89,.124, r*.95,.124, r,.15, r,.18, r*.97,.193, r*.97,.219, r,.232, r,.261, r*.88,.261, r*.89,.124], 40)
	m._turn("bell", [r*.89,h*.69, r,h*.69, r,h*.81, r*.96,h*.86, r*.96,h*.89, r*.88,h*.89, r*.89,h*.69], 40)
	m._turn("band", [r*.97,.19, r*1.007,.195, r*1.007,.214, r*.97,.222, r*.97,.19], 40)
	for i in range(vents):
		var a := i * TAU / vents
		m._turn("bell", [r*.86,.25, r,.25, r,h*.72, r*.86,h*.72, r*.86,.25], 4, Transform3D.IDENTITY, a, .31 if aero else .19)
		m._turn("crown", [.14,h*.84, r*.91,h*.84, r*.91,h*.94, .2,h, .14,h*.99, .14,h*.84], 3, Transform3D.IDENTITY, a-.05, .3)
		m._turn("band", [r*.81,h*.941, r*.93,h*.941, r*.93,h*.95, r*.81,h*.957, r*.81,h*.941], 3, Transform3D.IDENTITY, a, .16)
	m._turn("crown", [r*.85,h*.86, r*.984,h*.86, r*.985,h*.91, r*.93,h*.955, r*.85,h*.955, r*.85,h*.86], 40)
	m._turn("crown", [.09,h*.78, .192,h*.78, .19,h*.964, .155,h, .09,h, .09,h*.78], 28)
	m._turn("nut", [.08,h+.163, .192,h+.163, .2,h+.178, .2,h+.202, .176,h+.22, .08,h+.22, .08,h+.163], 32)
	m._turn("nut", [.08,h+.20, .168,h+.20, .175,h+.24, .175,h+.325, .145,h+.36, .094,h+.36, .08,h+.34, .08,h+.20], 6)
	_cache[style] = m._finish()
	return _cache[style]


static func battery(size: Vector3, tier: String) -> Dictionary:
	if tier == _pack_tier and size == _pack_size and not _last_pack.is_empty():
		return _last_pack
	var m := new()
	var w := size.x
	var h := size.y
	var l := size.z
	var center := Vector3.UP * h * .5
	var corner := minf(w,h) * .16
	var pack_profile := [Vector2(-l*.5,0), Vector2(-l*.5,.87), Vector2(-l*.48,.98)]
	# Heat-shrink compression at both straps, folded seams and sealed end boots.
	for pair in [[-.44,1],[-.34,1],[-.32,.986],[-.21,.986],[-.19,1],[.19,1],[.21,.986],[.32,.986],[.34,1],[.44,1],[.48,.98],[.5,.87],[.5,0]]:
		pack_profile.append(Vector2(l * pair[0], pair[1]))
	m._shell("pack", center, w, h, corner, pack_profile)
	for sign_z: float in [-1.0, 1.0]:
		var end := center + Vector3.BACK * l * .5 * sign_z
		var rot := Basis(Vector3.UP, PI if sign_z < 0 else 0.0)
		m._shell("caps", end, w, h, corner, [Vector2(-l*.04,0),Vector2(-l*.04,1.005),Vector2(-l*.01,1.01),Vector2(l*.018,.93),Vector2(l*.018,0)],rot)
		var cells := 4 if tier == "lipo_4s_1500" else 6
		if tier == "liion_6s2p_8400":
			for i in range(6):
				var cell := Vector3((i%3-1)*w*.275,(floorf(i/3.0)-.5)*h*.39,l*.018)
				m._turn("buckle", [w*.078,0,w*.11,0,w*.11,.00045,w*.083,.00065,w*.078,0], 18, Transform3D(rot * Basis(Vector3.RIGHT,PI/2),end + rot * cell))
		else:
			for i in range(cells):
				var y := (i - (cells-1)*.5) * h*.76/cells
				m._shell("caps", end+rot*Vector3(0,y,l*.018),w*.78,h*.62/cells,h*.25/cells,[Vector2(-.0002,1),Vector2(.00035,.94),Vector2(.00045,0)],rot)
		var strap := center + Vector3.BACK * l*.268*sign_z
		var sw := l*.12
		m._shell("strap", strap, w+.0026, h+.0026, corner+.0013, [
			Vector2(-sw*.5,.928),Vector2(-sw*.5,.991),Vector2(-sw*.44,1),Vector2(sw*.44,1),Vector2(sw*.5,.991),Vector2(sw*.5,.928),Vector2(-sw*.5,.928)])
		var buckle := strap + Vector3(w*.32,h*.5+.0012,0)
		m._shell("buckle", buckle,.006,sw+.0026,.0011,[Vector2(-.0008,.72),Vector2(-.0008,.95),Vector2(-.0005,1),Vector2(.0005,1),Vector2(.0008,.95),Vector2(.0008,.72),Vector2(-.0008,.72)], Basis(Vector3.RIGHT,PI/2))
		var sy := h+.00143
		var z := strap.z
		Labels._add_uv_quad(m._surface("strap_text"),Vector3(-w*.3,sy,z-sw*.42),Vector3(w*.2,sy,z-sw*.42),Vector3(w*.2,sy,z+sw*.42),Vector3(-w*.3,sy,z+sw*.42))
	# Long edge of the artwork follows the pack, between the straps.
	var x := w*.345
	var z := l*.202
	Labels._add_uv_quad(m._surface("label"),Vector3(-x,h+.00018,z),Vector3(-x,h+.00018,-z),Vector3(x,h+.00018,-z),Vector3(x,h+.00018,z))
	for side: float in [-1.0,1.0]:
		var sx := (w*.5+.00018)*side
		Labels._add_uv_quad(m._surface("label"),Vector3(sx,h*.8,z*side),Vector3(sx,h*.8,-z*side),Vector3(sx,h*.2,-z*side),Vector3(sx,h*.2,z*side))
		var src := Vector3(side*.0025,h*.35,l*.507)
		var dst := Vector3(w*.37+side*.0025,h*.12,l*.59)
		m._lead("positive" if side > 0 else "negative", [src,src+Vector3.BACK*.018,dst+Vector3.UP*.012,dst],.00165)
		m._turn("buckle",[.0008,-.005,.0016,-.005,.0016,-.003,.0008,-.003,.0008,-.005],16,Transform3D(Basis.IDENTITY,dst))
	m._shell("xt60",Vector3(w*.37,h*.12,l*.59),.011,.006,.0014,[Vector2(-.004,.9),Vector2(-.002,1),Vector2(.002,1),Vector2(.0025,1.07),Vector2(.004,1.07),Vector2(.004,0)],Basis(Vector3.RIGHT,-PI/2))
	_pack_tier = tier
	_pack_size = size
	_last_pack = m._finish()
	return _last_pack


## Module recipes below use millimetres in a local mounting frame.
static func link(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var m := new()
	match id:
		"fiber_spool": m._spool()
		"thermal_flir": m._thermal()
		"analog_lr", "digital_o3": m._transmitter(id == "digital_o3")
	_cache[id] = m._finish()
	return _cache[id]


func _screw(xf: Transform3D) -> void:
	_turn("alloy", [.45,0, 1.22,0, 1.28,.5, 1.14,.76, .6,.76, .45,.62, .45,0], 12, xf)
	_turn("graphite", [0,.3, .57,.3, .57,.54, 0,.54], 6, xf)


func _spool() -> void:
	# Flared tail saddle, isolators and open six-spoke retention flanges.
	_shell("graphite",Vector3(0,0,-12),22,8,2.2,[Vector2(-14,0),Vector2(-14,.84),Vector2(-10,1),Vector2(2,1),Vector2(10,.86),Vector2(14,.62),Vector2(14,0)])
	_turn("graphite", [0,0, 12,0, 13,1, 13,3, 16,3.5, 17,4.4, 17,5, 0,5], 48)
	_turn("alloy", [4,4, 5.3,4, 5.3,31, 6,31.5, 6,32, 4.3,32, 4,31.4, 4,4], 36)
	_turn("graphite", [0,4, 4,4, 4,10, 0,10], 24)
	for i in range(6):
		var a := TAU*i/6
		_turn("graphite",[5,29, 16.5,29, 16.5,30.4, 5,31.5, 5,29],4,Transform3D.IDENTITY,a-.13,.26)
		_screw(Transform3D(Basis.IDENTITY,Vector3(9*cos(a),31.15,9*sin(a))))
	for y: float in [4,29]:
		_turn("graphite", [15.3,y, 17.4,y, 18,y+.55, 18,y+1.45, 17.4,y+2, 15.5,y+2, 15.3,y+1.8, 15.3,y], 56)
		_turn("accent", [17.95,y+.7, 18.06,y+.7, 18.06,y+1.12, 17.95,y+1.12, 17.95,y+.7], 56)
	var winding := [5,5, 15.7,5]
	for i in range(24):
		var y := 5.5 + i * .97
		winding.append_array([15.88,y, 16.05,y+.24, 16.05,y+.69])
	winding.append_array([15.7,29, 5,29, 5,5])
	_turn("fiber", winding, 48)
	_lead("accent",[Vector3(-15.4,9,3),Vector3(-19,8,-6),Vector3(-15,3,-18),Vector3(-9,1,-21)],.44)


func _thermal() -> void:
	var front := Basis(Vector3.RIGHT,-PI/2)
	var xf := Transform3D(front,Vector3.ZERO)
	_shell("graphite",Vector3.ZERO,20.8,19.6,3.2,[Vector2(-11,0),Vector2(-11,.89),Vector2(-10,1),Vector2(-6,1),Vector2(-5,.94),Vector2(6,.94),Vector2(8,.82),Vector2(8,0)])
	for i in range(5):
		var z := -4.8+i*2.2
		_shell("alloy",Vector3.ZERO,21,20,3,[Vector2(z,.91),Vector2(z+.16,1),Vector2(z+.76,1),Vector2(z+.92,.91)])
	for x: float in [-7.85,7.85]:
		for y: float in [-7.35,7.35]:
			_screw(Transform3D(front,Vector3(x,y,-11)))
	_turn("graphite", [0,9, 8.95,9, 8.95,12, 8.45,12.6, 8.45,15.4, 7.85,16, 7.85,19, 7.25,19.6, 6,19.6, 5.75,19.2, 5.75,15, 0,15], 48, xf)
	_turn("accent", [7.8,16.4, 8,16.4, 8,17.25, 7.8,17.25, 7.8,16.4],48,xf)
	_turn("alloy",[6.35,19.55, 6.64,19.55, 6.64,19.68, 6.35,19.68, 6.35,19.55],48,xf)
	for i in range(32):
		_turn("graphite",[8.35,12.6,8.78,12.9,8.78,15.1,8.35,15.4,8.35,12.6],2,xf,TAU*i/32,.11)
	_turn("glass", [0,16, 5.9,16, 5.9,18.3, 5,18.63, 4,18.88, 3,19.06, 1.5,19.2, 0,19.25], 48, xf)


func _transmitter(digital: bool) -> void:
	var w := 24.0 if digital else 20.0
	var length := 25.0 if digital else 20.0
	_shell("graphite",Vector3(0,0,-length*.5),w,10,2.5,[Vector2(-length*.5,0),Vector2(-length*.5,.85),Vector2(-length*.45,1),Vector2(length*.44,1),Vector2(length*.5,.91),Vector2(length*.5,0)])
	var fins := 9 if digital else 6
	for i in range(fins):
		var z := -length*.84 + i*length*.65/(fins-1)
		_shell("alloy",Vector3(0,0,z),w+1.5,12,2,[Vector2(-.5,.76),Vector2(-.36,1),Vector2(.36,1),Vector2(.5,.76)])
	var back := Basis(Vector3.RIGHT, PI/2)
	for side: float in [-1,1]:
		_screw(Transform3D(back,Vector3(side*(w*.5-3),-2,0)))
		_lead("graphite",[Vector3(side*6,-1,-13),Vector3(side*11,-7,-12),Vector3(side*8,-7,-23),Vector3(side*6,-3,-26)],.9)
	for side: float in ([-1,1] if digital else [0]):
		var axis := Vector3(.37*side,1,.42).normalized()
		var xf := Transform3D(Basis(Quaternion(Vector3.UP,axis)), Vector3(side*7,1,-2))
		_turn("brass",[0,0, 3.5,0, 3.5,7, 3.15,7.5, 2.3,7.5, 2.3,10, 0,10],6,xf)
		var h := 53 if digital else 70
		_turn("graphite",[0,8, 2.35,8, 2.35,14, 1.5,17, 1.35,h-9, 2.6,h-7, 2.6,h, 0,h],20,xf)
		for i in range(4):
			var y := 9+i*1.35
			_turn("alloy",[2.3,y, 2.55,y+.12, 2.55,y+.52, 2.3,y+.68, 2.3,y],20,xf)
		xf.origin += axis*h
		if digital:
			_turn("graphite",[0,-4, 3,-4, 5,-2, 6,-1, 6,6, 5.7,7, 4.8,7.6, 0,7.6],32,xf)
		else:
			_turn("graphite",[0,-6, 3,-6, 4.7,-4.5, 7,-3.7, 8.5,-2, 8.8,-1, 8.8,2, 8.35,3, 7,4.1, 5,4.9, 3,5.3, 0,5.45],40,xf)
		var r := 6.1 if digital else 8.9
		_turn("accent",[r-.25,-.5, r,-.45, r,.8, r-.25,.85, r-.25,-.5],36,xf)
		_turn("alloy",[r-.22,1.25, r,1.25, r,1.55, r-.22,1.55, r-.22,1.25],36,xf)
