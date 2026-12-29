## Map #5: Mountain Hydroelectric Dam & Canyon ("Гірська ГЕС / Каньйон").
##
## Ultra-lean procedural + instanced PBR/vertex-colored architecture targeting
## <= 450 MB static RAM across PC and mobile/iOS Metal:
##   - 124 m Arch-Gravity Hydroelectric Dam with crest roadway & Vertical Dam Dive pad
##   - 3 hollow, physically fly-through Spillway Tunnels (accurate box colliders)
##   - Upper alpine reservoir (+114 m) & foaming lower gorge river (0 m)
##   - Hydroelectric powerhouse, steel penstocks, canyon bridge & terraced combat plateaus
##   - 12-gate Dam Dive & Spillway Freestyle circuit + analytic terrain elevation query
class_name MountainDamBuilder
extends RefCounted

const DAM_CREST_Y := 124.0
const RESERVOIR_WATER_Y := 114.0
const TAILRACE_WATER_Y := 0.0
const TERRACE_Y := 6.0
const RIVER_HALF_WIDTH := 44.0

## Spillway tunnels boring through the dam body (Z from +20 to -36).
## Each tunnel has a genuine hollow void inside the concrete pier stack.
const SPILLWAY_TUNNELS: Array[Dictionary] = [
	{"id": "west",   "x": -54.0, "floor_y": 18.0, "height": 11.0, "width": 12.0, "z_min": -36.0, "z_max": 20.0},
	{"id": "center", "x":   0.0, "floor_y": 38.0, "height": 11.0, "width": 12.0, "z_min": -34.0, "z_max": 18.0},
	{"id": "east",   "x":  54.0, "floor_y": 18.0, "height": 11.0, "width": 12.0, "z_min": -36.0, "z_max": 20.0},
]

const DAM_DIVE_GATES: Array[Dictionary] = [
	{"pos": Vector3(0.0, 121.0, -18.0),  "rot_y": 0.0,   "pitch": -55.0, "radius": 8.0, "tag": "CREST DROP"},
	{"pos": Vector3(0.0, 84.0,  -28.0),  "rot_y": 0.0,   "pitch": -70.0, "radius": 8.5, "tag": "DAM DIVE"},
	{"pos": Vector3(0.0, 43.5,  -46.0),  "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "SPILLWAY EXIT"},
	{"pos": Vector3(0.0, 43.5,   22.0),  "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "TUNNEL #2"},
	{"pos": Vector3(-54.0, 23.5, 24.0),  "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "WEST ENTRY"},
	{"pos": Vector3(-54.0, 23.5, -42.0), "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "WEST EXIT"},
	{"pos": Vector3(-18.0, 14.0, -185.0),"rot_y": 0.0,   "pitch": 0.0,   "radius": 8.0, "tag": "BRIDGE UNDER"},
	{"pos": Vector3(48.0,  16.0, -255.0),"rot_y": 1.35,  "pitch": 0.0,   "radius": 8.5, "tag": "GORGE TURN"},
	{"pos": Vector3(54.0,  23.5, -42.0), "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "EAST ENTRY"},
	{"pos": Vector3(54.0,  23.5,  24.0), "rot_y": 0.0,   "pitch": 0.0,   "radius": 6.5, "tag": "EAST EXIT"},
	{"pos": Vector3(82.0,  132.0, 62.0), "rot_y": -0.8,  "pitch": 0.0,   "radius": 9.0, "tag": "RESERVOIR CLIMB"},
	{"pos": Vector3(0.0,   131.0,  0.0), "rot_y": 0.0,   "pitch": 0.0,   "radius": 8.5, "tag": "CREST FINISH"},
]

static var _mat_cache: Dictionary = {}


static func clear_static_caches() -> void:
	_mat_cache.clear()


## Exact analytic height query for Mountain Dam Canyon so vehicles, infantry,
## terrain queries, and wind shear work identically without heavy mesh baking.
static func terrain_height_at(x: float, z: float) -> float:
	# Dam crest roadway
	if z >= -11.0 and z <= 13.0 and absf(x) <= 152.0:
		return DAM_CREST_Y
	# Upper reservoir basin (south, z > 13)
	if z > 13.0:
		var canyon_wall := _canyon_wall_elevation(absf(x), z, true)
		return maxf(RESERVOIR_WATER_Y - 10.0, canyon_wall)
	# Downstream concrete apron transition (-36..-11)
	if z >= -36.0 and z < -11.0 and absf(x) <= 145.0:
		var t := clampf((z - (-36.0)) / 25.0, 0.0, 1.0)
		return lerpf(TERRACE_Y, DAM_CREST_Y, t * t)
	# Downstream canyon gorge & flat combat terraces (z < -36)
	var ax := absf(x)
	var river_bend := sin(z * 0.0085) * 18.0
	var dist_river := absf(x - river_bend)
	if dist_river <= RIVER_HALF_WIDTH:
		return TAILRACE_WATER_Y - 3.0
	if ax <= 245.0 and z >= -460.0:
		# Flat combat terraces on both riverbanks (Y = 6.0 m)
		var bank_t := clampf((dist_river - RIVER_HALF_WIDTH) / 18.0, 0.0, 1.0)
		var base_h := lerpf(TAILRACE_WATER_Y - 2.0, TERRACE_Y, bank_t)
		var gentle := sin(x * 0.025) * cos(z * 0.022) * 0.85
		return base_h + gentle * bank_t
	return _canyon_wall_elevation(ax, z, false)


static func _canyon_wall_elevation(abs_x: float, z: float, upper_basin: bool) -> float:
	var wall_start := 148.0 if upper_basin else 235.0
	var floor_y := RESERVOIR_WATER_Y - 8.0 if upper_basin else TERRACE_Y
	if abs_x <= wall_start:
		return floor_y
	var d := abs_x - wall_start
	var ridge := pow(clampf(d / 280.0, 0.0, 2.2), 1.32) * 195.0
	var crag := (sin(abs_x * 0.031 + z * 0.019) * 14.0 + cos(z * 0.027 - abs_x * 0.018) * 11.0) * clampf(d / 90.0, 0.0, 1.0)
	return floor_y + ridge + crag


static func is_water(x: float, z: float, y: float = -999.0) -> bool:
	if z > 16.0 and absf(x) < 145.0:
		return y <= RESERVOIR_WATER_Y + 0.35 or y < -500.0
	if z < -34.0:
		var river_bend := sin(z * 0.0085) * 18.0
		if absf(x - river_bend) < RIVER_HALF_WIDTH - 2.0:
			return y <= TAILRACE_WATER_Y + 0.35 or y < -500.0
	return false


static func _get_mat(key: String, col: Color, rough: float = 0.85,
		metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0,
		alpha: float = 1.0) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_mat_cache[key] = m
	return m


static func build_world(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "MountainDamWorld"
	parent.add_child(root)

	var concrete := _get_mat("concrete", Color(0.56, 0.57, 0.55), 0.88, 0.05)
	var concrete_dark := _get_mat("concrete_dark", Color(0.36, 0.37, 0.36), 0.92, 0.04)
	var asphalt := _get_mat("asphalt", Color(0.18, 0.19, 0.20), 0.90, 0.02)
	var steel := _get_mat("steel", Color(0.24, 0.28, 0.32), 0.45, 0.72)
	var yellow_hazard := _get_mat("hazard", Color(0.88, 0.68, 0.14), 0.55, 0.15)
	var tunnel_lamp := _get_mat("tunnel_lamp", Color(1.0, 0.68, 0.24), 0.2, 0.0, Color(1.0, 0.62, 0.18), 4.2)
	var water_upper := _get_mat("water_upper", Color(0.06, 0.34, 0.42), 0.14, 0.18, Color.BLACK, 0.0, 0.88)
	var water_lower := _get_mat("water_lower", Color(0.08, 0.30, 0.36), 0.20, 0.12, Color.BLACK, 0.0, 0.86)
	var foam := _get_mat("foam", Color(0.84, 0.92, 0.95), 0.72, 0.0, Color.BLACK, 0.0, 0.70)

	# 1. Segmented Concrete Dam Body with 3 Hollow Spillway Tunnels
	_build_dam_with_spillway_tunnels(root, concrete, concrete_dark, asphalt, steel, yellow_hazard, tunnel_lamp)

	# 2. Hydroelectric Powerhouse, Steel Penstocks & Canyon Tailrace Bridge
	_build_powerhouse_and_bridge(root, concrete, concrete_dark, steel, yellow_hazard)

	# 3. Canyon Terrain Mesh (merged single ArrayMesh + ConcavePolygonShape3D for ultra-low RAM!)
	_build_canyon_terrain(root)

	# 4. Upper Alpine Reservoir & Downstream Gorge River + Whitewater Foam
	_add_plane_mesh(root, "UpperReservoirWater", Vector3(0.0, RESERVOIR_WATER_Y, 415.0), Vector2(360.0, 800.0), water_upper)
	_add_plane_mesh(root, "TailraceRiverWater", Vector3(0.0, TAILRACE_WATER_Y, -420.0), Vector2(130.0, 780.0), water_lower)
	_add_plane_mesh(root, "SpillwayFoamApron", Vector3(0.0, TAILRACE_WATER_Y + 0.15, -52.0), Vector2(126.0, 42.0), foam)

	# 5. Instanced Alpine Pines along Canyon Rim & Terraces (single MultiMesh draw call!)
	_scatter_alpine_pines(root)

	return root


static func _build_dam_with_spillway_tunnels(root: Node3D, concrete: Material,
		concrete_dark: Material, asphalt: Material, steel: Material,
		hazard: Material, lamp: Material) -> void:
	var dam_body := StaticBody3D.new()
	dam_body.name = "HydroDamStructure"
	dam_body.collision_layer = 1
	dam_body.collision_mask = 1
	root.add_child(dam_body)

	# Solid concrete piers between and outside the 3 tunnels:
	# Tunnels sit at X=-54 ([-60..-48]), X=0 ([-6..+6]), X=+54 ([+48..+60])
	var pier_spans := [
		[-160.0, -60.0],
		[-48.0,  -6.0],
		[  6.0,  48.0],
		[ 60.0, 160.0],
	]
	for span in pier_spans:
		var x0 := float(span[0])
		var x1 := float(span[1])
		var w := x1 - x0
		var cx := (x0 + x1) * 0.5
		# Lower wide dam base (Y: 0..64, Z: -32..+18)
		_add_solid_box(dam_body, Vector3(cx, 32.0, -7.0), Vector3(w, 64.0, 50.0), concrete_dark)
		# Mid dam wall (Y: 64..102, Z: -22..+14)
		_add_solid_box(dam_body, Vector3(cx, 83.0, -4.0), Vector3(w, 38.0, 36.0), concrete)
		# Upper dam crest wall (Y: 102..124, Z: -12..+12)
		_add_solid_box(dam_body, Vector3(cx, 113.0, 0.0), Vector3(w, 22.0, 24.0), concrete)

	# Fill above and below each spillway tunnel so the tunnel bore is 100% open & hollow!
	for tun in SPILLWAY_TUNNELS:
		var tx := float(tun["x"])
		var tw := float(tun["width"])
		var fy := float(tun["floor_y"])
		var th := float(tun["height"])
		var cy_top := fy + th
		var z0 := float(tun["z_min"])
		var z1 := float(tun["z_max"])
		var tz := (z0 + z1) * 0.5
		var tlen := z1 - z0

		# Solid concrete below tunnel floor (Y: 0..fy)
		if fy > 0.5:
			_add_solid_box(dam_body, Vector3(tx, fy * 0.5, tz), Vector3(tw, fy, tlen), concrete_dark)
		# Solid concrete above tunnel ceiling (Y: cy_top..DAM_CREST_Y)
		var upper_h := DAM_CREST_Y - cy_top
		if upper_h > 0.5:
			var mid_split := clampf(72.0, cy_top + 4.0, DAM_CREST_Y - 12.0)
			if mid_split > cy_top + 1.0:
				_add_solid_box(dam_body, Vector3(tx, (cy_top + mid_split) * 0.5, -5.0),
						Vector3(tw, mid_split - cy_top, 42.0), concrete_dark)
				_add_solid_box(dam_body, Vector3(tx, (mid_split + DAM_CREST_Y) * 0.5, 0.0),
						Vector3(tw, DAM_CREST_Y - mid_split, 24.0), concrete)
			else:
				_add_solid_box(dam_body, Vector3(tx, (cy_top + DAM_CREST_Y) * 0.5, 0.0),
						Vector3(tw, upper_h, 24.0), concrete)

		# Tunnel interior guide lamps & hazard portal lintels (visual only, clear of bore)
		for lz in [z0 + 3.0, tz, z1 - 3.0]:
			_add_visual_box(root, Vector3(tx, cy_top - 0.35, lz), Vector3(2.8, 0.35, 1.4), lamp)
		_add_visual_box(root, Vector3(tx, cy_top + 0.5, z0 - 0.4), Vector3(tw + 1.2, 0.85, 0.7), hazard)
		_add_visual_box(root, Vector3(tx, cy_top + 0.5, z1 + 0.4), Vector3(tw + 1.2, 0.85, 0.7), hazard)

	# Dam Crest Asphalt Roadway & Parapets (Y = 124.0 m)
	_add_solid_box(dam_body, Vector3(0.0, DAM_CREST_Y - 0.25, 0.0), Vector3(320.0, 0.5, 19.0), asphalt)
	_add_solid_box(dam_body, Vector3(0.0, DAM_CREST_Y + 0.75, 9.2), Vector3(320.0, 1.5, 0.7), concrete)
	# Leave a 16 m dive opening in the North parapet at X ∈ [-8..+8] for clean Dam Dive takeoff!
	_add_solid_box(dam_body, Vector3(-84.0, DAM_CREST_Y + 0.75, -9.2), Vector3(152.0, 1.5, 0.7), concrete)
	_add_solid_box(dam_body, Vector3(84.0, DAM_CREST_Y + 0.75, -9.2), Vector3(152.0, 1.5, 0.7), concrete)
	# Dive Pad yellow markings
	_add_visual_box(root, Vector3(0.0, DAM_CREST_Y + 0.05, -6.5), Vector3(10.0, 0.08, 4.5), hazard)

	# Dam Crest Gantry Crane (iconic silhouette + freestyle gap!)
	_add_solid_box(dam_body, Vector3(34.0, DAM_CREST_Y + 7.5, -5.0), Vector3(1.4, 15.0, 1.4), steel)
	_add_solid_box(dam_body, Vector3(34.0, DAM_CREST_Y + 7.5, 5.0), Vector3(1.4, 15.0, 1.4), steel)
	_add_solid_box(dam_body, Vector3(50.0, DAM_CREST_Y + 7.5, -5.0), Vector3(1.4, 15.0, 1.4), steel)
	_add_solid_box(dam_body, Vector3(50.0, DAM_CREST_Y + 7.5, 5.0), Vector3(1.4, 15.0, 1.4), steel)
	_add_solid_box(dam_body, Vector3(42.0, DAM_CREST_Y + 15.6, 0.0), Vector3(19.0, 2.2, 13.0), hazard)


static func _build_powerhouse_and_bridge(root: Node3D, concrete: Material,
		concrete_dark: Material, steel: Material, hazard: Material) -> void:
	var structures := StaticBody3D.new()
	structures.name = "PowerhouseAndBridge"
	structures.collision_layer = 1
	structures.collision_mask = 1
	root.add_child(structures)

	# Lower Hydro Powerhouse Hall (west side of tailrace)
	_add_solid_box(structures, Vector3(-96.0, 11.0, -76.0), Vector3(54.0, 22.0, 38.0), concrete)
	_add_solid_box(structures, Vector3(-96.0, 22.6, -76.0), Vector3(58.0, 1.4, 42.0), concrete_dark)

	# 4 Sloped Steel Penstock Pipes descending dam face into Powerhouse
	var penstock_mesh := CylinderMesh.new()
	penstock_mesh.top_radius = 2.4
	penstock_mesh.bottom_radius = 2.4
	penstock_mesh.height = 112.0
	penstock_mesh.radial_segments = 12
	for px in [-112.0, -101.0, -90.0, -79.0]:
		var pipe := MeshInstance3D.new()
		pipe.mesh = penstock_mesh
		pipe.material_override = steel
		pipe.position = Vector3(px, 60.0, -40.0)
		pipe.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
		root.add_child(pipe)

	# High-voltage Transformer Switchyard (east side of tailrace)
	_add_solid_box(structures, Vector3(98.0, 7.0, -82.0), Vector3(44.0, 2.0, 36.0), concrete_dark)
	for tx in [82.0, 98.0, 114.0]:
		_add_solid_box(structures, Vector3(tx, 11.0, -82.0), Vector3(6.5, 6.0, 8.5), steel)
		_add_visual_box(root, Vector3(tx, 14.5, -82.0), Vector3(5.0, 0.5, 1.2), hazard)

	# Canyon Arch Bridge at Z = -185 m, Deck Y = 24 m (fly under & over!)
	_add_solid_box(structures, Vector3(0.0, 24.0, -185.0), Vector3(176.0, 2.2, 13.0), concrete)
	_add_solid_box(structures, Vector3(-72.0, 12.0, -185.0), Vector3(8.0, 24.0, 11.0), concrete_dark)
	_add_solid_box(structures, Vector3(72.0, 12.0, -185.0), Vector3(8.0, 24.0, 11.0), concrete_dark)
	_add_visual_box(root, Vector3(0.0, 25.4, -191.0), Vector3(176.0, 0.8, 0.5), hazard)
	_add_visual_box(root, Vector3(0.0, 25.4, -179.0), Vector3(176.0, 0.8, 0.5), hazard)


static func _build_canyon_terrain(root: Node3D) -> void:
	# Single vertex-colored terrain grid (64x64 quads -> ~8192 tris, <1.5 MB RAM!)
	var grid := 64
	var half_x := 620.0
	var z_min := -620.0
	var z_max := 620.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector3] = []
	var cols: Array[Color] = []
	verts.resize((grid + 1) * (grid + 1))
	cols.resize((grid + 1) * (grid + 1))

	for gz in range(grid + 1):
		var vz := lerpf(z_min, z_max, float(gz) / float(grid))
		for gx in range(grid + 1):
			var vx := lerpf(-half_x, half_x, float(gx) / float(grid))
			var vy := _terrain_mesh_height(vx, vz)
			var idx := gz * (grid + 1) + gx
			verts[idx] = Vector3(vx, vy, vz)
			cols[idx] = _canyon_vertex_color(vx, vy, vz)

	var col_tris := PackedVector3Array()
	col_tris.resize(grid * grid * 6)
	var ti := 0
	for gz in range(grid):
		for gx in range(grid):
			var i00 := gz * (grid + 1) + gx
			var i10 := i00 + 1
			var i01 := i00 + (grid + 1)
			var i11 := i01 + 1
			var v00 := verts[i00]
			var v10 := verts[i10]
			var v01 := verts[i01]
			var v11 := verts[i11]
			st.set_color(cols[i00]); st.add_vertex(v00)
			st.set_color(cols[i10]); st.add_vertex(v10)
			st.set_color(cols[i11]); st.add_vertex(v11)
			st.set_color(cols[i00]); st.add_vertex(v00)
			st.set_color(cols[i11]); st.add_vertex(v11)
			st.set_color(cols[i01]); st.add_vertex(v01)
			col_tris[ti] = v00; col_tris[ti + 1] = v10; col_tris[ti + 2] = v11
			col_tris[ti + 3] = v00; col_tris[ti + 4] = v11; col_tris[ti + 5] = v01
			ti += 6

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic = 0.02
	var mi := MeshInstance3D.new()
	mi.name = "CanyonTerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "CanyonTerrainCollider"
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col_tris)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	root.add_child(body)


## Terrain mesh depresses under the dam footprint so the hollow spillway tunnels
## are never intersected by terrain polygons.
static func _terrain_mesh_height(x: float, z: float) -> float:
	if z >= -38.0 and z <= 22.0 and absf(x) <= 146.0:
		return -4.0
	return terrain_height_at(x, z)


static func _canyon_vertex_color(x: float, y: float, z: float) -> Color:
	var rock_low := Color(0.28, 0.27, 0.25)
	var rock_mid := Color(0.38, 0.36, 0.33)
	var grass_terrace := Color(0.24, 0.32, 0.19)
	var snow_peak := Color(0.74, 0.78, 0.82)
	var strata := sin(y * 0.22 + x * 0.015 + z * 0.012) * 0.045
	if y <= 1.5:
		return Color(0.20, 0.22, 0.20)
	if y < 14.0 and absf(x) < 245.0 and z < -34.0:
		return grass_terrace.lightened(strata)
	if y > 185.0:
		var st_t := clampf((y - 185.0) / 55.0, 0.0, 1.0)
		return rock_mid.lerp(snow_peak, st_t)
	var h_t := clampf((y - 12.0) / 140.0, 0.0, 1.0)
	return rock_low.lerp(rock_mid, h_t).lightened(strata)


static func _scatter_alpine_pines(root: Node3D) -> void:
	var positions: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 212026
	for _i in range(260):
		var x := rng.randf_range(-420.0, 420.0)
		var z := rng.randf_range(-460.0, 420.0)
		if z > -46.0 and z < 30.0 and absf(x) < 165.0:
			continue
		if absf(x) < 62.0 and z < -30.0:
			continue
		if z > 22.0 and absf(x) < 155.0:
			continue
		# Leave powerhouse / switchyard clear
		if z > -108.0 and z < -50.0 and absf(x) < 135.0:
			continue
		var y := terrain_height_at(x, z)
		if y < 5.2 or y > 165.0:
			continue
		positions.append(Vector3(x, y, z))

	if positions.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var cone := CylinderMesh.new()
	cone.top_radius = 0.2
	cone.bottom_radius = 2.6
	cone.height = 11.5
	cone.radial_segments = 6
	cone.rings = 1
	mm.mesh = cone
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		var p := positions[i]
		var s := rng.randf_range(0.75, 1.45)
		var xf := Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3.UP * (5.2 * s))
		mm.set_instance_transform(i, xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "AlpinePinesMultiMesh"
	mmi.multimesh = mm
	mmi.material_override = _get_mat("alpine_pine", Color(0.14, 0.26, 0.15), 0.92)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


static func _add_solid_box(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	body.add_child(cs)


static func _add_visual_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


static func _add_plane_mesh(parent: Node3D, node_name: String, pos: Vector3,
		size_xz: Vector2, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var pm := PlaneMesh.new()
	pm.size = size_xz
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
