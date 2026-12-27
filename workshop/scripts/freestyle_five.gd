extends RefCounted

## Static presentation parts for the stock 5-inch chassis. Coordinates are
## thousandths of a studio unit, measured from the four motor centres in XZ.
const Enamel = preload("res://workshop/shaders/freestyle_enamel.gdshader")
const Glass = preload("res://workshop/shaders/freestyle_optics.gdshader")
const UP := Vector3.UP
const BACK := Vector3.BACK
const SIDE := Vector3.RIGHT

var batches := {}
var materials := {}
var groups := {}
var origin := Vector3.ZERO
var hubs: Array[Vector3] = []

func build(model: Node3D, meshes: Array[Node], panels: Dictionary) -> void:
	for mi: MeshInstance3D in meshes:
		if mi.name.ends_with("_bell"):
			hubs.append((mi.global_transform * mi.get_aabb()).get_center())
	if hubs.size() != 4:
		return
	for hub in hubs:
		origin += hub * .25
	origin.y = 0.
	panels.clear()
	for mi: MeshInstance3D in meshes:
		var key := String(mi.name)
		if key.ends_with("_lens"):
			var lens_mount := Basis(SIDE,.245)
			var target := origin+Vector3(0,-.060,-.255)+lens_mount*Vector3.FORWARD*.076
			var aligned := lens_mount*mi.global_basis.scaled(Vector3.ONE*1.16)
			mi.global_transform = Transform3D(aligned,target-aligned*mi.get_aabb().get_center())
			mi.material_override.set_shader_parameter("studio_optics",true)
			continue
		if key.begins_with("motor_"):
			# Keep the original vents aligned with the shallower display bells.
			var tr := mi.global_transform
			tr.basis = tr.basis.scaled(Vector3(1,.76,1))
			tr.origin.y = (tr.origin.y+.10)*.76-.10
			mi.global_transform = tr
		if key.ends_with("_carbon"):
			mi.material_override = _material("carbon")
		elif key.ends_with("_bell"):
			mi.material_override = _material("bell")
		elif key.ends_with("_copper"):
			mi.material_override = _material("copper")
		else:
			mi.hide()

	_chassis()
	_pack()
	_camera()
	for hub in hubs:
		_rotor((hub-origin)*1000.)
	for side in [-1,1]:
		_aerial(side)

	var kit := Node3D.new()
	kit.name = "StudioTrim"
	model.add_child(kit)
	kit.top_level = true
	kit.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.001),origin)
	for role: String in batches:
		var part := MeshInstance3D.new()
		part.name = role
		part.mesh = batches[role].commit()
		part.material_override = _material(role)
		if role in ["canopy","blades","windows","bubble","capsule"]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		kit.add_child(part)
		groups[role] = part
	batches.clear()

func apply(index: int, tint: Color) -> void:
	for mat in materials.values():
		if mat is ShaderMaterial:
			mat.set_shader_parameter("edition",index)
			mat.set_shader_parameter("accent",tint)
	for role in ["cells","board","gold","micro","windows","lead","terminal"]:
		groups[role].visible = index == 2
	for role in ["capsule","collars"]:
		groups[role].visible = index == 3
	for role in ["pods","clamps"]:
		groups[role].visible = index != 3
	groups.cover.visible = index not in [2,3]
	groups.textile.visible = index != 2
	groups.bands.visible = index == 2
	groups.pack.visible = index != 2
	groups.canopy.visible = index == 2
	groups.orbs.visible = index in [0,1,4]
	groups.bubble.visible = index in [2,3]

func _material(role: String) -> Material:
	if materials.has(role):
		return materials[role]
	var colors := {
		"lead":["781d15",.38,.21], "rubber":["151921",.54,.12],
		"steel":["959aaa",.32,.81], "socket":["090d14",.52,.24],
		"copper":["bf7041",.31,.84], "gold":["ffc16d",.26,.78],
		"cells":["a8adb4",.34,.62], "board":["172327",.53,.18], "micro":["11151c",.48,.06], "terminal":["181b21",.37,.54],
		"pods":["242631",.31,.58], "clamps":["41444e",.32,.71],
		"collars":["4c5260",.32,.78]
	}
	if colors.has(role):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(colors[role][0])
		m.roughness = colors[role][1]
		m.metallic = colors[role][2]
		materials[role] = m
		return m
	var mat := ShaderMaterial.new()
	var optics := ["blades","canopy","bubble","windows","bands"]
	mat.shader = Glass if role in optics else Enamel
	if role in optics:
		mat.set_shader_parameter("part",optics.find(role))
	else:
		var kinds := {"carbon":2,"textile":3,"trim":5,"pack":1,"orbs":6,"capsule":7,"cover":8,"plate":9,"bell":10}
		mat.set_shader_parameter("surface_kind",kinds[role])
		mat.set_shader_parameter("center",origin+Vector3(0,.075,.007))
		mat.set_shader_parameter("extent",Vector3(.086,.074,.105))
		mat.set_shader_parameter("studio_five",true)
	materials[role] = mat
	return mat

# Merge fittings by finish, retaining flat faces and smooth radiused edges.
func _add(role: String, mesh: Mesh, p: Vector3, rot := Basis.IDENTITY) -> void:
	if not batches.has(role):
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[role] = batch
	batches[role].append_from(mesh,0,Transform3D(rot,p))

func _box(role: String, p: Vector3, size: Vector3, r := 0., rot := Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	if r <= 0.:
		_add(role,box,p,rot)
		return
	box.subdivide_width = 6
	box.subdivide_height = 6
	box.subdivide_depth = 6
	var a := box.get_mesh_arrays()
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var half := size*.5
	var inside := half-Vector3.ONE*minf(r,half[half.min_axis_index()] * .99)
	for i in vertices.size():
		var q := vertices[i]/half
		var base := q.sign()*inside
		var n := (q.abs()*7.-Vector3.ONE).max(Vector3.ZERO)*q.sign()
		n = n.normalized()
		vertices[i] = base+n*(half-inside)
		normals[i] = n
	a[Mesh.ARRAY_VERTEX] = vertices
	a[Mesh.ARRAY_NORMAL] = normals
	# Generate face-local print coordinates after rounding.
	var uv := PackedVector2Array()
	for i in vertices.size():
		var v := vertices[i]/half
		var axis := normals[i].abs().max_axis_index()
		uv.append(Vector2(v.z,v.y) if axis==0 else (Vector2(v.x,v.z) if axis==1 else Vector2(v.x,v.y)))
	a[Mesh.ARRAY_TEX_UV] = uv
	var rounded := ArrayMesh.new()
	rounded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	_add(role,rounded,p,rot)

func _cyl(role: String, p: Vector3, r: float, h: float, axis := UP, steps := 32) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = steps
	mesh.rings = 0
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	_add(role,mesh,p,Basis(Quaternion(UP,axis.normalized())))

func _line(role: String, a: Vector3, b: Vector3, radius: float, steps := 12) -> void:
	_cyl(role,(a+b)*.5,radius,a.distance_to(b),b-a,steps)

func _ball(role: String,p: Vector3,r: float) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r*2.
	sphere.radial_segments = 36
	sphere.rings = 18
	_add(role,sphere,p)

func _bolt(p: Vector3, axis := UP, role := "steel") -> void:
	_cyl(role,p,5.6,3.,axis,16)
	_cyl("socket",p+axis*1.6,2.8,.5,axis,6)

func _chassis() -> void:
	_box("carbon",Vector3(0,-10,-7),Vector3(160,11,417),5.)
	_box("rubber",Vector3(0,-1,12),Vector3(166,8,234),3.)
	for y in [-79,-54,-29]:
		_box("rubber",Vector3(0,y,10),Vector3(144,9,214),4.)
		_box("bell",Vector3(0,y+4,10),Vector3(142,1,208))
		for s in [-1,1]:
			for z in range(-78,95,22):
				_box("rubber",Vector3(s*67,y+7,z),Vector3(11,7,14))
	for s in [-1,1]:
		for z in [-125,120,190]:
			var p := Vector3(s*73,-60,z)
			_cyl("bell",p,8,94)
			for offset in [-39,39]:
				_cyl("steel",p+UP*offset,8.6,3.)
			_bolt(Vector3(p.x,-3,z))
		for k in 3:
			var a := Vector3(65*s,-42-k*10,90)
			var b := Vector3(102*s,-55-k*10,37)
			var c := Vector3(94*s,-70-k*9,-94)
			_line("rubber",a,b,4.)
			_line("rubber",b,c,4.)
			_line("rubber",c,Vector3(60*s,-61,-115),4.)
		_box("trim",Vector3(80*s,-10,0),Vector3(2,2,274))
	_box("plate",Vector3(0,-3,-169),Vector3(82,5,60),2.)
	_box("plate",Vector3(0,-3,178),Vector3(89,5,48),2.)

func _pack() -> void:
	var p := Vector3(0,75,7)
	var size := Vector3(155,147,209)
	_box("pack",p,size,19.)
	_box("canopy",p,size,19.)
	for z in [-65,79]:
		for material in ["textile","bands"]:
			_box(material,p+BACK*(z-7),Vector3(163,155,26),17.)
		_box("bell",Vector3(47,153,z),Vector3(31,6,33),3.)
		_box("rubber",Vector3(47,156,z),Vector3(18,2,26))
		_cyl("steel",Vector3(47,157,z),1.8,31,BACK,10)
	for k in 6:
		_box("cells",Vector3(0,18+k*19,7),Vector3(131,18,174),8.)
	_box("board",Vector3(0,128,7),Vector3(130,5,166),2.)
	for x in [-49,0,49]:
		for z in range(-68,83,36):
			_box("micro",Vector3(x,134,z),Vector3(27,6,23))
			for j in range(-9,11,5):
				_box("gold",Vector3(x+j,133,z-13),Vector3(2,3,5))
	for x in [-59,59]:
		_box("gold",Vector3(x,66,-81),Vector3(10,109,11),3.)
		_box("gold",Vector3(x,128,5),Vector3(4,4,165))
		_line("rubber",Vector3(x,22,105),Vector3(x,-36,147),6.)
		_box("terminal",Vector3(0,71,-83),Vector3(93,111,11),5.)
	_box("micro",Vector3(0,69,-90),Vector3(72,75,5),2.)
	for wire in 2:
		var previous := Vector3(22+wire*8,128,-63)
		for i in 19:
			var t := i*PI/18.
			var next := Vector3(21+wire*8+14*sin(t),91+34*cos(t),-90-4*sin(t))
			_line("lead" if wire==0 else "micro",previous,next,2.9)
			previous = next
		_line("micro",previous,Vector3(22+wire*8,55,-80),3.)
	for j in range(-2,3):
		_box("gold",Vector3(j*9,42,-89),Vector3(4,7,3))
		_box("gold",Vector3(j*9,103,-89),Vector3(4,7,3))

func _camera() -> void:
	# Continuous side rails and milled cheek plates around the FPV pivot.
	# The lens, barrel and retaining rings share the same upward tilt.
	var pivot := Vector3(0,-60,-255)
	var mount := Basis(SIDE,.245)
	var axis := mount*Vector3.FORWARD
	_box("rubber",pivot,Vector3(108,89,87),19.,mount)
	for s in [-1,1]:
		var side: Vector3 = SIDE*s
		var at := pivot+side*64
		_cyl("plate",at,40,12,side,48)
		_cyl("bell",at+side*7,24,5,side,40)
		_cyl("socket",at+side*10,17,3,side,40)
		_cyl("steel",at+side*12,10,2,side)
		_cyl("socket",at+side*13,6,3,side,6)
		# Open triangular braces keep the knurled focus ring exposed.
		for y in [-1,1]:
			var end := Vector3(s*64,-55+y*43,-172)
			var joint := Vector3(s*64,-55+y*40,-249)
			_box("plate",(end+joint)*.5,Vector3(14,17,94),6.)
			_box("plate",(end+at)*.5,Vector3(13,15,92),5.,Basis(SIDE,-y*.51))
			_cyl("plate",joint,13,15,side)
			_bolt(joint+side*8,side)
			_bolt(end+side*8,side)
		_box("carbon",Vector3(s*59,-8,-239),Vector3(29,12,88),5.)
		for z in [-271,-215]:
			_bolt(Vector3(s*59,-1,z))
		_box("bell",Vector3(s*67,-55,-167),Vector3(13,98,22),6.)
	_box("carbon",Vector3(0,-8,-276),Vector3(132,12,18),5.)
	_box("plate",Vector3(0,-8,-237),Vector3(58,11,66),5.)
	for s in [-1,1]:
		_bolt(Vector3(s*21,-1,-251))
		_bolt(Vector3(s*21,-1,-220))
	_box("carbon",Vector3(0,-99,-245),Vector3(136,10,64),4.)
	for data in [
		["bell",46,40,16],["steel",43,49,2],["socket",40,56,14],
		["bell",39,63,3],["trim",38,65,1.4],["rubber",36,67,3],
		["steel",32,69,1.2],["socket",31,70,2],["bell",27,71,1]
	]:
		_cyl(data[0],pivot+axis*data[2],data[1],data[3],axis,64)
	for j in 56:
		var spin := mount*Basis(BACK,j*TAU/56.)
		_box("bell",pivot+axis*56+spin*UP*40,Vector3(1.5,2,10),0.,spin)

func _aerial(side: int) -> void:
	var start := Vector3(51*side,-12,177)
	var dir := Vector3(.31*side,1,.48).normalized()
	_line("bell",start,start+dir*231,5)
	for data in [["copper",14,22,12],["steel",30,11,10],["rubber",56,44,8],["steel",209,11,10],["trim",215,4,12]]:
		_cyl(data[0],start+dir*data[1],data[3],data[2],dir)
	var p := start+dir*244
	_ball("orbs",p,31)
	_ball("bubble",p,31)
	_cyl("bell",p,8,44,dir)
	for j in range(-2,3):
		_cyl("copper",p+dir*j*6.,16,2,dir)
	_cyl("steel",p-dir*28.,15,5,dir)

func _rotor(hub: Vector3) -> void:
	var p := Vector3(hub.x,0,hub.z)
	var arm := p.normalized()
	var cross_arm := UP.cross(arm)
	var basis := Basis(cross_arm,UP,arm)
	# Small instrument modules sit directly on each carbon spar.
	var mid := arm*237-UP*70
	_box("rubber",arm*235-UP*96,Vector3(55,17,150),6.,basis)
	for side in [-1,1]:
		_line("rubber",arm*79-UP*99+cross_arm*side*12,arm*397-UP*99+cross_arm*side*12,4.)
	_box("capsule",mid,Vector3(64,64,158),31.,basis)
	for s in [-1,1]:
		var offset: Vector3 = arm*s
		_cyl("collars",mid+offset*39,34,13,arm)
		_cyl("collars",mid+offset*39+UP*34,4,2)
		_box("pods",mid+offset*40-UP*6,Vector3(72,45,69),9.,basis)
		_box("clamps",mid+offset*40+UP*16,Vector3(74,7,70),4.,basis)
		_box("cover",mid+offset*40+UP*21,Vector3(68,9,64),4.,basis)
		_box("board",mid+offset*40+UP*20,Vector3(66,3,63),1.,basis)
		_box("micro",mid+offset*40+UP*23,Vector3(22,5,21),2.,basis)
		_box("windows",mid+offset*40+UP*27,Vector3(70,18,66),7.,basis)
		for side in [-1,1]:
			for j in range(-2,3):
				_box("gold",mid+offset*40+UP*23+cross_arm*side*16+arm*j*6.,Vector3(9,3,3),0.,basis)
			_box("gold",mid+offset*40+UP*23+arm*side*20,Vector3(9,4,5),0.,basis)
	# Motor cap, exposed stator, spokes, machined shoulder and flanged nut.
	p.y = -21.
	for data in [
		["rubber",-106,14,49],["bell",-78,8,57],["steel",-73,2,56],
		["bell",-65,12,56],["bell",-39,22,56],["trim",-29,2,57],
		["steel",-26,2,57],["socket",-21,8,53],["bell",-11,10,31],
		["trim",-6,2,29],["rubber",0,13,26],["steel",7,3,21],["bell",11,5,18]
	]:
		_cyl(data[0],p+UP*data[1],data[3],data[2],UP,48)
	for y in [-56,-53,-50]:
		_cyl("copper",p+UP*y,55.5,1.8,UP,48)
	for j in 12:
		var spin := Basis(UP,j*TAU/12.)
		for turn in [-1,0,1]:
			_box("copper",p+spin*Vector3(turn*4,-18,39),Vector3(3.6,8,17),1.6,spin)
		_box("bell",p+spin*Vector3(0,-54,55),Vector3(12,11,3),1.,spin)
		if j%2 == 0:
			_box("bell",p+spin*Vector3(0,-13,40),Vector3(6,4,28),1.6,spin)
	_cyl("steel",p+UP*18,14,10,UP,6)
	_cyl("bell",p+UP*24,9,2)
	_cyl("socket",p+UP*25,5,1,UP,6)
	var blade := _blade(signf(p.x*p.z))
	for j in 3:
		var angle := (.15 if p.x<0 else 1.33) if p.z<0 else (.16 if p.x<0 else .30)
		var yaw := j*TAU/3.+angle
		_add("blades",blade,p,Basis(UP,yaw))

# Blade sections follow a swept centreline. The pitch decreases towards the
# outer radius and the tip closes continuously without a separate end mesh.
func _blade(hand: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slices := 40
	var sections := 16
	for i in slices+1:
		# Sample the end ellipse by angle so triangles get shorter near the tip.
		var end_angle := maxf(0.,i-28.)*PI/24.
		var t := .915*minf(i/28.,1.)+.085*sin(end_angle)
		var taper := maxf(.001,cos(end_angle))
		var width := (9.+19.*sin(PI*pow(t,1.18)*.86))*taper
		var pitch := hand*lerpf(.157,.046,t)
		var base := Vector3(hand*(19.*t*t-12.*t),2.+4.*sin(t*PI),16.+208.*t)
		for j in sections:
			var angle := TAU*j/sections
			var x := cos(angle)
			var y := sin(angle)*(.8*taper+width*.049)+width*.094*(1.-x*x)
			st.set_uv(Vector2(t,x))
			st.add_vertex(base+Vector3(width*x,y,0).rotated(BACK,pitch))
			if i>0:
				var k := i*sections+j
				var next := i*sections+(j+1)%sections
				for idx in [k-sections,k,next,next,next-sections,k-sections]:
					st.add_index(idx)
	st.generate_normals()
	return st.commit()
