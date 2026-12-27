extends RefCounted

## Optional studio fittings, in the same millimetre coordinates as the GLB.
const UP := Vector3.UP
var batches := {}

func build(parent: Node3D, edition: int, finishes: Dictionary) -> Node3D:
	var kit := Node3D.new()
	kit.name = "CrystalInternals" if edition==2 else "AbyssVessels"
	kit.scale = Vector3.ONE*.004
	parent.add_child(kit)
	if edition==2:
		_cells()
	for x in [-78,78]:
		for z in [-67,67]:
			var arm := Vector3(x,0,z).normalized()
			var rot := Basis(UP.cross(arm),UP,arm)
			if edition==3:
				var mid := arm*62.4-UP*17.9
				_box("Vessel",mid,Vector3(18.6,18.6,49.),9.25,rot)
				for side in [-1,1]:
					var center: Vector3 = mid+arm*side*11.
					_cyl("Clamp",center,9.64,3.2,arm)
					_cyl("Steel",center+UP*9.66,.74,.41)
			else:
				for dist in [51.5,73.3]:
					_board(arm*dist-UP*14.5,rot,2)
	for p: Vector3 in [Vector3(1,46,-62),Vector3(47.5,45,-62)]:
		var axis := (p-Vector3(8.6*signf(p.x-22.),-8.86,-55)).normalized()
		_cyl("Black",p,2.2,10,axis)
		for j in range(-2,3):
			_cyl("Copper" if edition==2 else "Teal",p+axis*j*1.38,3.8,.48,axis)
	for role in batches:
		var mesh := MeshInstance3D.new()
		mesh.name = role
		mesh.mesh = batches[role].commit()
		mesh.material_override = finishes[role]
		kit.add_child(mesh)
	return kit

func _cells() -> void:
	for i in 6:
		_box("Nickel",Vector3(0,-3.8+4.02*i,2),Vector3(18.8,3.89,40.5),1.46)
	for x in [-8,8]:
		_box("Brass",Vector3(x,6.5,22.3),Vector3(1.52,23,1.36),.42)
	_box("Rubber",Vector3(0,6.5,22.9),Vector3(13,20,1.45),.71)
	for i in 14:
		var a := i*PI/14.
		var b := (i+1)*PI/14.
		_line("Copper",Vector3(3.+2.*sin(a),9.+6.*cos(a),23.68),
				Vector3(3.+2.*sin(b),9.+6.*cos(b),23.68),.45)
	_board(Vector3(0,18.86,2),Basis.IDENTITY,5)

func _board(p: Vector3, rot: Basis, rows: int) -> void:
	_box("Board",p,Vector3(16,.45,rows*7.6),.17,rot)
	for row in rows:
		for x in [-3.6,3.6]:
			var ctr := p+rot*Vector3(x,.51,(row-(rows-1)*.5)*7.6)
			_box("Inlay",ctr,Vector3(4.4,.86,4.3),.16,rot)
			for pin in range(-1,2):
				for side in [-1,1]:
					_box("Brass",ctr+rot*Vector3(pin*1.23,-.24,side*2.66),Vector3(.5,.33,.94),0.,rot)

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
