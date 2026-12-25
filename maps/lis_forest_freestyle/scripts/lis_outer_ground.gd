extends RefCounted

## One surface for rendering, physics and scatter. Retain the 3 m playable
## boundary, sample the authored 11 m ridges, then extend to the distant hills.
const Water := preload("res://maps/lis_forest_freestyle/scripts/lis_water_mask.gd")
const HALF := 300.0
const CORE := 25
const RIM := 36
const CENTER := CORE + RIM
const STRIDE := CENTER * 2 + 1
const SOURCE_N := 92
var heights := PackedFloat32Array()
var _border := {}


func _coord(i: int) -> float:
	var d := absi(i - CENTER)
	var outside := maxi(0, d - CORE)
	return signi(i - CENTER) * (mini(d, CORE) * 12.0 + mini(outside, 20) * 12.0 + maxi(outside - 20, 0) * 24.0)


func _index(x: float) -> float:
	var d := absf(x)
	return CENTER + signf(x) * (minf(d, HALF) / 12.0 + clampf(d - HALF, 0, 240) / 12.0 + maxf(d - 540, 0) / 24.0)


func height(x: float, z: float) -> float:
	if absf(x) == HALF and absf(z) <= HALF:
		return _edge_y(z, x, false)
	if absf(z) == HALF and absf(x) <= HALF:
		return _edge_y(x, z, true)
	var u := clampf(_index(x), 0, STRIDE - 1)
	var v := clampf(_index(z), 0, STRIDE - 1)
	var i := mini(int(u), STRIDE - 2)
	var j := mini(int(v), STRIDE - 2)
	var k := j * STRIDE + i
	u -= i
	v -= j
	# Only triangles touching the central square have the extra 3 m vertices.
	if maxf(absf(x), absf(z)) < HALF + 12.0:
		if i >= RIM and i < CENTER + CORE:
			if j == CENTER + CORE and u + v < 1.0:
				return lerpf(_edge_y(_coord(i) + 12.0 * u / (1.0 - v), HALF, true), heights[k + STRIDE], v)
			if j == RIM - 1 and u + v > 1.0:
				return lerpf(heights[k + 1], _edge_y(_coord(i + 1) - 12.0 * (1.0 - u) / v, -HALF, true), v)
		if j >= RIM and j < CENTER + CORE:
			if i == CENTER + CORE and u + v < 1.0:
				return lerpf(_edge_y(_coord(j) + 12.0 * v / (1.0 - u), HALF, false), heights[k + 1], u)
			if i == RIM - 1 and u + v > 1.0:
				return lerpf(heights[k + STRIDE], _edge_y(_coord(j + 1) - 12.0 * (1.0 - v) / u, -HALF, false), u)
	# Match the b-c triangle diagonal, including steep banks.
	if u + v <= 1.0:
		return heights[k] * (1.0 - u - v) + heights[k + 1] * u + heights[k + STRIDE] * v
	return heights[k + STRIDE + 1] * (u + v - 1.0) + heights[k + 1] * (1.0 - v) + heights[k + STRIDE] * (1.0 - u)


func _edge_y(coord: float, edge: float, horizontal: bool) -> float:
	var a := clampf(floorf(coord / 3.0) * 3.0, -HALF, HALF - 3)
	var p := Vector2i(a, edge) if horizontal else Vector2i(edge, a)
	var q := p + (Vector2i.RIGHT if horizontal else Vector2i.DOWN) * 3
	return lerpf(_border[p], _border[q], (coord - a) / 3.0)


# Replace just the triangle facing the playable edge with four triangles.
func _fan(verts: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, tip: int) -> void:
	var prev := a
	for step in range(1, 4):
		var p := verts[a].lerp(verts[b], step * .25)
		p.y = _border[Vector2i(p.x, p.z)]
		indices.append_array([prev, verts.size(), tip])
		prev = verts.size()
		verts.append(p)
	indices.append_array([prev, b, tip])


func _ridge(source: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x + 500.0) / 11.0, 0, SOURCE_N - 1)
	var v := clampf((500.0 - z) / 11.0, 0, SOURCE_N - 1)
	var i := mini(int(u), SOURCE_N - 2)
	var j := mini(int(v), SOURCE_N - 2)
	var a := j * SOURCE_N + i
	var b := a + SOURCE_N
	return lerpf(lerpf(source[a], source[a + 1], u - i), lerpf(source[b], source[b + 1], u - i), v - j)


func _outer(x: float, z: float, source: PackedFloat32Array) -> float:
	var radius := maxf(absf(x), absf(z))
	if radius < 480.0:
		return _ridge(source, x, z)
	var y := 6.5 + 8.5 * sin(x * 0.0045 + z * 0.0038) + 4.2 * cos(z * 0.008 - x * 0.005)
	y += 3.0 * sin(x * 0.017) * cos(z * 0.016)
	y += smoothstep(665.0, 900.0, radius) * (44.0 + 21.0 * sin(x * .016 + z * .012) + 9.0 * cos(z * .035 - x * .022))
	var w := Water.river_half_width(z)
	var bank := smoothstep(w * 0.65, w + 38.0, absf(x - Water.river_center_x(z)))
	return lerpf(_ridge(source, x, z), lerpf(-16.0, y, bank), smoothstep(480, 564, radius))


func build(playable: MeshInstance3D, horizon: MeshInstance3D) -> ArrayMesh:
	var source := PackedFloat32Array()
	source.resize(SOURCE_N * SOURCE_N)
	for p: Vector3 in horizon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var i := roundi((p.x + 500.0) / 11.0)
		var j := roundi((500.0 - p.z) / 11.0)
		source[j * SOURCE_N + i] = p.y
	heights.resize(STRIDE * STRIDE)
	for p: Vector3 in playable.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if maxf(absf(p.x), absf(p.z)) >= HALF - 0.01:
			_border[Vector2i(roundi(p.x), roundi(p.z))] = p.y

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var ids := PackedInt32Array()
	ids.resize(heights.size())
	for j in STRIDE:
		var z := _coord(j)
		for i in STRIDE:
			var x := _coord(i)
			var radius := maxf(absf(x), absf(z))
			if radius < HALF:
				continue
			var k := j * STRIDE + i
			if radius > HALF:
				heights[k] = _outer(x, z, source)
			else:
				heights[k] = _border[Vector2i(x, z)]
			ids[k] = verts.size()
			verts.append(Vector3(x, heights[k], z))
			if i == 0 or j == 0 or (i > RIM and i <= CENTER + CORE and j > RIM and j <= CENTER + CORE):
				continue
			var a := ids[k - STRIDE - 1]
			var b := ids[k - STRIDE]
			var c := ids[k - 1]
			var d := ids[k]
			var across := i > RIM and i <= CENTER + CORE
			var along := j > RIM and j <= CENTER + CORE
			if across and j == CENTER + CORE + 1:
				_fan(verts, indices, a, b, c)
			elif along and i == CENTER + CORE + 1:
				_fan(verts, indices, c, a, b)
			else:
				indices.append_array([a, b, c])
			if across and j == RIM:
				_fan(verts, indices, d, c, b)
			elif along and i == RIM:
				_fan(verts, indices, b, d, c)
			else:
				indices.append_array([b, d, c])
	normals.resize(verts.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var normal := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, playable.get_active_material(0))
	horizon.visible = false
	return mesh
