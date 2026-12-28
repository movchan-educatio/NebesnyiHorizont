extends "res://sceneries/BigLevel.gd"
## Руїни (ruins) — урбанізована промислова локація (фрістайл крізь отвори/вікна/тунелі +
## усі 4 бойові місії, 13 спецоперацій, бойове тренування й туторіал).

const PbrMapGraphicsScript := preload("res://scripts/util/pbr_map_graphics.gd")
const MAP_SCENE := "res://maps/ruins/FPV_Ruins_Map.glb"
const RUINS_HDRI_PATH := "res://maps/ruins/industrial_sunset_puresky.hdr"
const RuinsRingsScript = preload("res://maps/ruins/scripts/ruins_freestyle_rings.gd")
const RuinsAaaVisualsScript := preload("res://maps/ruins/scripts/ruins_aaa_visuals.gd")
const RuinsOverhaulScript := preload("res://maps/ruins/scripts/ruins_geometry_overhaul.gd")
const RUINS_MAP_SCALE := 2.0
const DEFAULT_SPAWN := Vector3(50.0, 0.14, 144.0)

const RUINS_TEX_SLUGS := {
	"brick": "red_bricks_04",
	"concrete": "concrete_slab_wall_02",
	"concrete2": "concrete_block_wall_02",
	"floor": "damaged_concrete_floor",
	"asphalt": "asphalt_02",
	"road": "asphalt_02",
	"pavement": "brick_pavement_02",
	"rust": "rust_coarse_01",
	"rust2": "rust_coarse_01",
	"roof": "rusty_corrugated_iron",
	"grate": "metal_grate_rusty",
	"container": "container_side",
	"dirt": "brown_mud_02",
	"gravel": "gravel_floor_02",
	"grass": "grass_ground",
	"debris": "concrete_debris",
	"wood": "wood_planks_dirt",
}

const BARREL_FIRES_GODOT := [
	Vector3(-126.0, 1.35, 70.0),
	Vector3(16.0, 1.35, 12.0),
	Vector3(236.0, 1.35, -60.0),
	Vector3(-396.0, 1.35, 316.0),
]

## 2D AABBs (x0, z0, x1, z1) of buildings & dense obstacle blocks in Godot world coords
## (scaled proportionally by RUINS_MAP_SCALE = 2.0) so ground units and spawns never appear
## inside walls, buildings, or on rooftops.
const BUILDING_EXCLUSIONS := [
	# Factory halls & warehouses
	[-280.0, 42.0, -140.0, 118.0],    # Hall #1
	[-316.0, -164.0, -204.0, -84.0],  # Hall #2 (rotated 15 deg envelope)
	[-146.0, -42.0, -74.0, 10.0],     # Hall #3
	[-368.0, -8.0, -292.0, 48.0],     # Warehouse #4
	[318.0, 62.0, 402.0, 118.0],      # Warehouse #5
	[-92.0, -260.0, -36.0, -212.0],   # Warehouse #6
	[208.0, 162.0, 264.0, 206.0],     # Warehouse #7
	# Apartments
	[88.0, 72.0, 232.0, 108.0],       # Apt #1
	[226.0, -164.0, 354.0, -96.0],    # Apt #2
	[62.0, -228.0, 178.0, -172.0],    # Apt #3
	# Ruin shells
	[-220.0, 152.0, -148.0, 200.0],   # Ruin52
	[240.0, 92.0, 300.0, 128.0],      # Ruin51
	[188.0, -48.0, 260.0, 0.0],       # Ruin54
	[-332.0, -80.0, -268.0, -32.0],   # Ruin55
	[324.0, -212.0, 388.0, -156.0],   # Ruin56
	[-116.0, -310.0, -64.0, -270.0],  # Ruin57
	# Industrial & freestyle structures
	[-476.0, 304.0, -384.0, 396.0],   # Cooling tower
	[336.0, -312.0, 444.0, -228.0],   # Pipe tunnel
	[-464.0, -330.0, -356.0, -270.0], # Container bridge
	[70.0, 170.0, 124.0, 198.0],      # Scaffold
	[-490.0, 72.0, -432.0, 120.0],    # Horizontal tanks
	[-408.0, -166.0, -332.0, -134.0], # Silos
	[-156.0, 364.0, -84.0, 396.0],    # Vertical tanks
	[-76.0, -112.0, -44.0, -80.0],    # Chimney 1
	[-152.0, -112.0, -128.0, -88.0],  # Chimney 2
	[16.0, -174.0, 44.0, -146.0],     # Water tower
	[-108.0, 140.0, -32.0, 172.0],    # Gantry crane
	[-44.0, 390.0, 124.0, 430.0],     # Slab slalom
	[416.0, 36.0, 444.0, 244.0],      # Pipe rack
	[276.0, 288.0, 324.0, 316.0],     # Billboard
	[-164.0, -16.0, -128.0, 84.0],    # Conveyor
	# Mid-ring perimeter towers (2x)
	[195.0, -522.0, 286.0, -458.0],
	[462.0, -286.0, 538.0, -194.0],
	[468.0, -92.0, 532.0, -28.0],
	[464.0, 128.0, 556.0, 192.0],
	[248.0, 434.0, 352.0, 506.0],
	[-296.0, 448.0, -184.0, 512.0],
	[-554.0, 12.0, -466.0, 68.0],
	[-572.0, -108.0, -508.0, -52.0],
	[-506.0, -282.0, -434.0, -198.0],
	[-216.0, -498.0, -104.0, -442.0],
]

static var _ruins_sky_mat: PanoramaSkyMaterial = null
static var _ruins_tex_cache: Dictionary = {}
static var _ruins_extra_tris_cache: PackedVector3Array = PackedVector3Array()
static var _ruins_outer_shape_cache: Dictionary = {}
static var _ember_pm_cache: ParticleProcessMaterial = null
static var _ember_quad_cache: QuadMesh = null


static func clear_static_caches() -> void:
	_ruins_sky_mat = null
	_ruins_tex_cache.clear()
	_ruins_extra_tris_cache = PackedVector3Array()
	_ruins_outer_shape_cache.clear()
	_ember_pm_cache = null
	_ember_quad_cache = null
	RuinsAaaVisualsScript.clear_static_caches()
	RuinsOverhaulScript.clear_static_caches()

var _map_instance: Node3D = null
var _sky_fill_light: DirectionalLight3D = null
var _fire_lights: Array[OmniLight3D] = []
var _outer_building_exclusions: Array = []
var _paved_road_exclusions: Array = []
var _guard_probe_ms := 0
var _guard_probe_xz := Vector2(1.0e20, 1.0e20)
var _guard_probe_y := 0.0
var _ruins_materials_upgraded := false


func _map_path() -> String:
	return MAP_SCENE


func _apply_map_materials(_node: Node) -> void:
	pass


func _scatter_legacy_map(_instance: Node3D) -> void:
	pass


func _ready() -> void:
	MAP_GROUND_SAFE = 1040.0
	MAP_FLIGHT_BOUND = 1220.0
	MAP_AIR_SAFE = 1140.0
	_ground_y = 0.0
	set_meta("disable_procedural_grass", true)
	skip_material_upgrade = true
	super._ready()


func _load_map_async() -> void:
	var en := MenuUI.is_english()
	var t_r0 := Time.get_ticks_msec()
	await super._load_map_async()
	var t_super := Time.get_ticks_msec() - t_r0
	var t_step := Time.get_ticks_msec()
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var root := get_node_or_null("MapRoot")
	if root != null and root.get_child_count() > 0:
		for c in root.get_children():
			if c is Node3D:
				_map_instance = c as Node3D
				break
	if _map_instance != null:
		await _yield_load_frame(56.0,
				"RUINS COLLIDERS…" if en else "КОЛІЗІЇ РУЇН…")
		var outer_obbs := RuinsOverhaulScript.fix_map_geometry(_map_instance, RUINS_MAP_SCALE)
		_map_instance.scale = Vector3.ONE * RUINS_MAP_SCALE
		await _setup_ruins_collisions_async(_map_instance)
		_ground_y_cache.clear()
		var t_cols := Time.get_ticks_msec() - t_step
		t_step = Time.get_ticks_msec()
		await _yield_load_frame(63.0,
				"RUINS PBR MATERIALS…" if en else "МАТЕРІАЛИ РУЇН…")
		_setup_ruins_animations(_map_instance)
		_apply_ruins_materials(_map_instance)
		var t_mats := Time.get_ticks_msec() - t_step
		t_step = Time.get_ticks_msec()
		await _yield_load_frame(70.0,
				"INDUSTRIAL DISTRICTS…" if en else "ПРОМИСЛОВІ РАЙОНИ…")
		var peri_root := _build_ruins_expanded_perimeter(false, outer_obbs)
		_ground_y_cache.clear()
		var t_peri := Time.get_ticks_msec() - t_step
		t_step = Time.get_ticks_msec()
		get_tree().paused = false
		await get_tree().physics_frame
		await _yield_load_frame(76.0,
				"RUINS PROPS…" if en else "ДЕТАЛІ РУЇН…")
		_build_ruins_cc0_props(peri_root)
		var t_cc0 := Time.get_ticks_msec() - t_step
		t_step = Time.get_ticks_msec()
		await _yield_load_frame(82.0,
				"ATMOSPHERE FX…" if en else "АТМОСФЕРА ТА ДЕТАЛІ…")
		_setup_ruins_atmosphere_fx(self)
		var t_atm := Time.get_ticks_msec() - t_step
		t_step = Time.get_ticks_msec()
		if Global.play_mode != Global.PlayMode.TUTORIAL:
			var fs_root := await FreestylePropsScript.populate_async(self, "ruins", Callable(self, "_terrain_height_at"), _build_freestyle_exclusions(), DEFAULT_SPAWN, 60, 88.0, 880.0, Callable(self, "_maybe_yield_load"))
			RuinsOverhaulScript.upgrade_freestyle_props(fs_root, Callable(self, "_get_ruins_tex_inst"))
		var t_fs := Time.get_ticks_msec() - t_step
		WinterSnowScript.attach(self, Callable(self, "_terrain_height_at"), 1.0)
		print("[LOAD_TIMING] Ruins total=%dms super=%dms cols=%dms mats=%dms peri=%dms cc0=%dms atm=%dms fs=%dms" % [
			Time.get_ticks_msec() - t_r0, t_super, t_cols, t_mats, t_peri, t_cc0, t_atm, t_fs
		])


func _load_map() -> void:
	super._load_map()
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	var root := get_node_or_null("MapRoot")
	if root != null and root.get_child_count() > 0:
		for c in root.get_children():
			if c is Node3D:
				_map_instance = c as Node3D
				break
	if _map_instance != null:
		var outer_obbs := RuinsOverhaulScript.fix_map_geometry(_map_instance, RUINS_MAP_SCALE)
		_map_instance.scale = Vector3.ONE * RUINS_MAP_SCALE
		_setup_ruins_collisions(_map_instance)
		_ground_y_cache.clear()
		_setup_ruins_animations(_map_instance)
		_apply_ruins_materials(_map_instance)
		var peri_root := _build_ruins_expanded_perimeter(true, outer_obbs)
		_ground_y_cache.clear()
		_setup_ruins_atmosphere_fx(self)
		var fs_root := FreestylePropsScript.populate(self, "ruins", Callable(self, "_terrain_height_at"), _build_freestyle_exclusions(), DEFAULT_SPAWN, 60, 88.0, 880.0)
		RuinsOverhaulScript.upgrade_freestyle_props(fs_root, Callable(self, "_get_ruins_tex_inst"))
		WinterSnowScript.attach(self, Callable(self, "_terrain_height_at"), 1.0)


func _build_ruins_expanded_perimeter(defer_cc0: bool = true, outer_obbs: Array[Dictionary] = []) -> Node3D:
	if _map_instance == null:
		return null
	_outer_building_exclusions.clear()
	_paved_road_exclusions.clear()
	var peri_root := Node3D.new()
	peri_root.name = "RuinsExpandedPerimeter"
	add_child(peri_root)

	# 1. Outer dirt ground collar (476..1600 m) — 1 draw call + concave collider.
	var dirt_mat := CC0PropLibrary.make_pbr_material(
			"brown_mud_leaves_01", Color(0.66, 0.63, 0.58), 0.14, 0.96, 0.0, 0.12)
	if dirt_mat == null:
		dirt_mat = StandardMaterial3D.new()
		dirt_mat.albedo_color = Color(0.28, 0.25, 0.21)
		dirt_mat.roughness = 0.96
		dirt_mat.metallic = 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const OUTER_R := 1850.0
	const INNER_R := 524.0
	var ring_quads := [
		[-OUTER_R, -OUTER_R, OUTER_R, -INNER_R],
		[-OUTER_R, INNER_R, OUTER_R, OUTER_R],
		[-OUTER_R, -INNER_R, -INNER_R, INNER_R],
		[INNER_R, -INNER_R, OUTER_R, INNER_R],
	]
	for q in ring_quads:
		var x0 := float(q[0]); var z0 := float(q[1])
		var x1 := float(q[2]); var z1 := float(q[3])
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x0, z0) * 0.16); st.add_vertex(Vector3(x0, -0.01, z0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x1, z0) * 0.16); st.add_vertex(Vector3(x1, -0.01, z0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x1, z1) * 0.16); st.add_vertex(Vector3(x1, -0.01, z1))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x0, z0) * 0.16); st.add_vertex(Vector3(x0, -0.01, z0))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x1, z1) * 0.16); st.add_vertex(Vector3(x1, -0.01, z1))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(x0, z1) * 0.16); st.add_vertex(Vector3(x0, -0.01, z1))
	var ground_mesh := st.commit()
	ground_mesh.surface_set_material(0, dirt_mat)
	var gmi := MeshInstance3D.new()
	gmi.name = "OuterRuinsGround"
	gmi.mesh = ground_mesh
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	peri_root.add_child(gmi)
	var gbody := StaticBody3D.new()
	gbody.collision_layer = 1
	gbody.collision_mask = 1
	var gcs := CollisionShape3D.new()
	var gtri := ConcavePolygonShape3D.new()
	gtri.backface_collision = true
	gtri.set_faces(ground_mesh.get_faces())
	gcs.shape = gtri
	gbody.add_child(gcs)
	peri_root.add_child(gbody)

	# 2. Outer perimeter asphalt ring road + radial connectors (1 merged mesh + SOLID collider!).
	var road_mat := CC0PropLibrary.make_pbr_material(
			"asphalt_04", Color(0.58, 0.58, 0.60), 0.18, 0.93, 0.0, 0.14)
	var road_boxes := [
		Rect2(-1010.0, -996.0, 2020.0, 32.0),  # North ring road (z = -980)
		Rect2(-1010.0, 964.0, 2020.0, 32.0),   # South ring road (z = +980)
		Rect2(-1010.0, -980.0, 32.0, 1960.0),  # West ring road (x = -994)
		Rect2(978.0, -980.0, 32.0, 1960.0),    # East ring road (x = +994)
		Rect2(40.0, -1400.0, 30.0, 880.0),     # North Avenue extension (connects seamlessly to ±520m inner avenue)
		Rect2(40.0, 520.0, 30.0, 880.0),       # South Avenue extension
		Rect2(-1400.0, -76.0, 880.0, 32.0),    # West Cross Street extension
		Rect2(520.0, 124.0, 880.0, 32.0),      # East Service Street extension
	]
	var rst := SurfaceTool.new()
	rst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box_m := BoxMesh.new()
	box_m.size = Vector3.ONE
	for rb in road_boxes:
		var r: Rect2 = rb
		_paved_road_exclusions.append(r.grow(6.0))
		var c := r.get_center()
		# Top at +0.130m / +0.124m world (flush within 5mm of inner asphalt at 0.135m!)
		var ry := -0.010 if r.size.y > r.size.x else -0.016
		var xf := Transform3D(Basis().scaled(Vector3(r.size.x, 0.28, r.size.y)), Vector3(c.x, ry, c.y))
		rst.append_from(box_m, 0, xf)
	var road_mesh := rst.commit()
	road_mesh.surface_set_material(0, road_mat)
	var rmi := MeshInstance3D.new()
	rmi.name = "OuterPerimeterRoads"
	rmi.mesh = road_mesh
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.visibility_range_end = 0.0
	peri_root.add_child(rmi)
	var rbody := StaticBody3D.new()
	rbody.name = "OuterPerimeterRoadsCol"
	rbody.collision_layer = 1
	rbody.collision_mask = 1
	var rcs := CollisionShape3D.new()
	var rtri := ConcavePolygonShape3D.new()
	rtri.backface_collision = true
	rtri.set_faces(road_mesh.get_faces())
	rcs.shape = rtri
	rbody.add_child(rcs)
	peri_root.add_child(rbody)

	# 3. 6 outer industrial ruin districts (scaled 2x, solid concrete slab colliders, open windows)
	# + 2 monumental hollow fly-through civic complexes (scaled 2x).
	var districts := [
		["res://Assets/handcrafted/forge/industrial_07_unfinished_workshop_3f.glb", Vector2(-740.0, -680.0), 0.15, Vector2(56.0, 48.0)],
		["res://Assets/handcrafted/forge/industrial_17_workshop_truss_roof.glb", Vector2(780.0, -680.0), -0.25, Vector2(60.0, 44.0)],
		["res://Assets/handcrafted/forge/industrial_23_hangar_rib_tunnel.glb", Vector2(-760.0, 760.0), 0.40, Vector2(60.0, 44.0)],
		["res://Assets/handcrafted/forge/industrial_04_gantry_crane_portal.glb", Vector2(780.0, 820.0), -0.30, Vector2(56.0, 44.0)],
		["res://Assets/handcrafted/forge/industrial_13_cooling_tower_breached.glb", Vector2(-840.0, -420.0), 0.80, Vector2(48.0, 48.0)],
		["res://Assets/handcrafted/forge/industrial_24_blast_furnace_shell.glb", Vector2(840.0, -260.0), 0.0, Vector2(60.0, 48.0)],
	]
	var slab_mat := CC0PropLibrary.make_pbr_material(
			"hangar_concrete_floor", Color(0.54, 0.53, 0.50), 0.16, 0.94, 0.0, 0.14)
	var use_outer_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var outer_faces_disk: Dictionary = {}
	var outer_faces_dirty := false
	var outer_cache_path := "user://terrain_cache/ruins_outer_tri_v3_%d.bin" % FileAccess.get_modified_time("res://sceneries/RuinsLevel.gd")
	if use_outer_cache and FileAccess.file_exists(outer_cache_path):
		var orf := FileAccess.open(outer_cache_path, FileAccess.READ)
		if orf != null:
			if orf.get_buffer(4).get_string_from_ascii() == "ROT3":
				var cnt := orf.get_32()
				for _oi in range(cnt):
					var ok_key := orf.get_pascal_string()
					var blen := orf.get_32()
					if blen > 0:
						outer_faces_disk[ok_key] = orf.get_buffer(blen).to_vector3_array()
			orf.close()
	var dist_idx := 0
	for d in districts:
		var gpath := String(d[0])
		var pos2: Vector2 = d[1]
		var yaw := float(d[2])
		var half2: Vector2 = d[3]
		var slab := MeshInstance3D.new()
		var sb_mesh := BoxMesh.new()
		sb_mesh.size = Vector3(half2.x * 2.1, 0.28, half2.y * 2.1)
		slab.mesh = sb_mesh
		slab.material_override = slab_mat
		slab.position = Vector3(pos2.x, -0.06, pos2.y)
		slab.rotation.y = yaw
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slab.visibility_range_end = 0.0
		peri_root.add_child(slab)
		# Solid collider on every concrete foundation slab so drones never fall through concrete!
		var slab_body := StaticBody3D.new()
		slab_body.collision_layer = 1
		slab_body.collision_mask = 1
		var slab_cs := CollisionShape3D.new()
		var slab_box := BoxShape3D.new()
		slab_box.size = sb_mesh.size
		slab_cs.shape = slab_box
		slab_body.add_child(slab_cs)
		slab.add_child(slab_body)
		_outer_building_exclusions.append([pos2.x - half2.x - 6.0, pos2.y - half2.y - 6.0, pos2.x + half2.x + 6.0, pos2.y + half2.y + 6.0])
		if not ResourceLoader.exists(gpath):
			continue
		var packed := load(gpath) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		if inst == null:
			continue
		inst.name = "OuterForgeDistrict_%d" % dist_idx
		dist_idx += 1
		inst.position = Vector3(pos2.x, 0.08, pos2.y)
		inst.rotation.y = yaw
		inst.scale = Vector3.ONE * RUINS_MAP_SCALE
		peri_root.add_child(inst)
		# Remove any pre-baked solid box -colonly StaticBody3D (such as factory_hall-colonly)
		# that seals window cutouts; we generate hollow two-sided trimesh colliders below!
		for existing_sb in inst.find_children("*", "StaticBody3D", true, false):
			var esb := existing_sb as StaticBody3D
			if esb != null and is_instance_valid(esb):
				esb.collision_layer = 0
				esb.collision_mask = 0
				esb.queue_free()
		var col_body := StaticBody3D.new()
		col_body.collision_layer = 1
		col_body.collision_mask = 1
		inst.add_child(col_body)
		for mi_n in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_n as MeshInstance3D
			if mi != null and mi.mesh != null:
				# Strip any dark/glass window plug surfaces (e.g. factory_hall.glb glass) so windows are open!
				_strip_glass_surfaces_from_mesh(mi)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 0.0
				var cs := CollisionShape3D.new()
				var skey := "%s|%s" % [gpath, String(mi.name)]
				var tri: Shape3D = _ruins_outer_shape_cache.get(skey, null) as Shape3D
				if tri == null:
					var dfaces: Variant = outer_faces_disk.get(skey, null)
					if dfaces is PackedVector3Array and not (dfaces as PackedVector3Array).is_empty():
						var ctri := ConcavePolygonShape3D.new()
						ctri.backface_collision = true
						ctri.set_faces(dfaces as PackedVector3Array)
						tri = ctri
					else:
						var mfaces := mi.mesh.get_faces()
						if not mfaces.is_empty():
							var ctri := ConcavePolygonShape3D.new()
							ctri.backface_collision = true
							ctri.set_faces(mfaces)
							tri = ctri
							if use_outer_cache:
								outer_faces_disk[skey] = mfaces
								outer_faces_dirty = true
					if tri != null:
						_ruins_outer_shape_cache[skey] = tri
				cs.shape = tri
				cs.transform = mi.transform
				col_body.add_child(cs)
	if use_outer_cache and outer_faces_dirty and not outer_faces_disk.is_empty():
		DirAccess.make_dir_recursive_absolute("user://terrain_cache")
		var owf := FileAccess.open(outer_cache_path, FileAccess.WRITE)
		if owf != null:
			owf.store_buffer("ROT3".to_ascii_buffer())
			owf.store_32(outer_faces_disk.size())
			for ok_v in outer_faces_disk.keys():
				var raw: PackedByteArray = (outer_faces_disk[ok_v] as PackedVector3Array).to_byte_array()
				owf.store_pascal_string(String(ok_v))
				owf.store_32(raw.size())
				owf.store_buffer(raw)
			owf.close()

	# Monumental weathered hollow fly-through civic complexes (2x proportional scale!).
	RuinsOverhaulScript.build_monumental_civic_complex(peri_root, Vector2(-360.0, -820.0), 0.20, "admin", Callable(self, "_get_ruins_tex_inst"), RUINS_MAP_SCALE)
	_outer_building_exclusions.append([-464.0, -884.0, -256.0, -756.0])
	RuinsOverhaulScript.build_monumental_civic_complex(peri_root, Vector2(560.0, 865.0), -0.15, "hospital", Callable(self, "_get_ruins_tex_inst"), RUINS_MAP_SCALE)
	_outer_building_exclusions.append([448.0, 800.0, 672.0, 930.0])

	# Build seamless ground shader, burning barrels, chimney plumes, and ALL 16 hollow open-window
	# outer buildings (registering all 16 footprints into _outer_building_exclusions BEFORE scattering grass!).
	RuinsOverhaulScript.build_ruins_overhaul_visuals(
			_map_instance, peri_root, Callable(self, "_get_ruins_tex_inst"),
			QualityManager.get_active_level(), RUINS_MAP_SCALE, outer_obbs, _outer_building_exclusions)

	# 4. Terrain-only weeds/grass on unpaved outer dirt lots (NEVER on concrete/asphalt/buildings).
	var Veg := load("res://scripts/util/vegetation_assets.gd")
	var tuft_mesh: ArrayMesh = Veg.tuft_mesh() if Veg != null else null
	var gshader := load("res://Assets/grass_wind.gdshader") as Shader
	if tuft_mesh != null and gshader != null:
		var gmat := ShaderMaterial.new()
		gmat.shader = gshader
		gmat.set_shader_parameter("grass_base_color", Vector3(0.22, 0.21, 0.11))
		gmat.set_shader_parameter("grass_tip_color", Vector3(0.46, 0.42, 0.20))
		gmat.set_shader_parameter("wind_strength", 0.16)
		var rng := RandomNumberGenerator.new()
		rng.seed = 90917
		var xfs: Array[Transform3D] = []
		var tries := 0
		while xfs.size() < 2600 and tries < 12000:
			tries += 1
			var gx := rng.randf_range(-1320.0, 1320.0)
			var gz := rng.randf_range(-1320.0, 1320.0)
			if absf(gx) < 490.0 and absf(gz) < 490.0:
				continue
			if _in_building_footprint(gx, gz, 8.0):
				continue
			var on_road := false
			for rb in _paved_road_exclusions:
				if (rb as Rect2).has_point(Vector2(gx, gz)):
					on_road = true
					break
			if on_road:
				continue
			var s := rng.randf_range(0.95, 1.95)
			xfs.push_back(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, rng.randf_range(0.90, 1.55), s)), Vector3(gx, -0.02, gz)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tuft_mesh
		mm.instance_count = xfs.size()
		for i in range(xfs.size()):
			mm.set_instance_transform(i, xfs[i])
		var g_mmi := MultiMeshInstance3D.new()
		g_mmi.name = "RuinsOuterLotGrass"
		g_mmi.multimesh = mm
		g_mmi.set_meta("qa_instance_transforms", xfs)
		g_mmi.material_override = gmat
		g_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g_mmi.visibility_range_end = 360.0
		g_mmi.visibility_range_end_margin = 36.0
		g_mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		peri_root.add_child(g_mmi)
	if defer_cc0:
		call_deferred("_build_ruins_cc0_props", peri_root)
	return peri_root


static func _strip_glass_surfaces_from_mesh(mi: MeshInstance3D) -> void:
	var am := mi.mesh as ArrayMesh
	if am == null:
		return
	var has_glass := false
	for s in range(am.get_surface_count()):
		var mat := mi.get_active_material(s)
		var mlow := String(mat.resource_name).to_lower() if mat != null else ""
		if mlow == "glass" or mlow.contains("glass") or mlow.contains("window_plug"):
			has_glass = true
			break
	if not has_glass:
		return
	var clean_mesh := ArrayMesh.new()
	for s in range(am.get_surface_count()):
		var mat := mi.get_active_material(s)
		var mlow := String(mat.resource_name).to_lower() if mat != null else ""
		if mlow == "glass" or mlow.contains("glass") or mlow.contains("window_plug"):
			continue
		clean_mesh.add_surface_from_arrays(am.surface_get_primitive_type(s), am.surface_get_arrays(s))
		var smat := am.surface_get_material(s)
		if smat != null:
			clean_mesh.surface_set_material(clean_mesh.get_surface_count() - 1, smat)
	if clean_mesh.get_surface_count() > 0:
		mi.mesh = clean_mesh


func _build_ruins_cc0_props(peri_root: Node3D) -> void:
	if not is_instance_valid(peri_root) or peri_root.get_node_or_null("RuinsCC0Props") != null:
		return
	var props_root := Node3D.new()
	props_root.name = "RuinsCC0Props"
	peri_root.add_child(props_root)

	var ring_pts: Array = RuinsRingsScript.waypoints()
	var rng := RandomNumberGenerator.new()
	rng.seed = 610824
	var batches: Dictionary = {}
	var placed_pts: Array[Vector2] = []

	var is_clear_spot := func(px: float, pz: float, min_sep: float) -> bool:
		if Vector2(px, pz).distance_to(Vector2(DEFAULT_SPAWN.x, DEFAULT_SPAWN.z)) < 14.0:
			return false
		if Vector2(px, pz).distance_to(Vector2(15.0, 4.0)) < 14.0:
			return false
		if _in_train_corridor(px, pz, 12.0):
			return false
		if _in_building_footprint(px, pz, 7.0):
			return false
		for wp in ring_pts:
			var wpv: Vector3 = wp
			if Vector2(px, pz).distance_to(Vector2(wpv.x, wpv.z)) < 10.5:
				return false
		for rb in _paved_road_exclusions:
			if (rb as Rect2).grow(2.5).has_point(Vector2(px, pz)):
				return false
		for prev in placed_pts:
			if Vector2(px, pz).distance_to(prev) < min_sep:
				return false
		return true

	var add_prop := func(prop_id: String, px: float, pz: float, yaw: float, sc: float, min_sep: float = 4.5) -> void:
		if not CC0PropLibrary.has_prop(prop_id):
			return
		if not is_clear_spot.call(px, pz, min_sep):
			return
		var gy := _find_ground_y(px, pz)
		if not batches.has(prop_id):
			var arr: Array[Transform3D] = []
			batches[prop_id] = arr
		var py := gy + CC0PropLibrary.get_ground_y_offset(prop_id, sc) - 0.03
		(batches[prop_id] as Array[Transform3D]).append(
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(px, py, pz)))
		placed_pts.append(Vector2(px, pz))

	# 1. Outer & perimeter yard containers + barriers + utility equipment (2x scaled anchors)
	var yard_anchors := [
		Vector2(-640.0, -580.0), Vector2(680.0, -580.0), Vector2(-660.0, 620.0),
		Vector2(690.0, 610.0), Vector2(-890.0, -240.0), Vector2(890.0, 180.0),
		Vector2(-240.0, -760.0), Vector2(300.0, 860.0),
		Vector2(-350.0, -290.0), Vector2(340.0, -310.0), Vector2(-320.0, 350.0), Vector2(350.0, 330.0),
	]
	var small_ids := ["concrete_road_barrier", "barrel_02", "wooden_military_crate", "old_tyre", "compost_bags", "metal_trash_can"]
	for yi in range(yard_anchors.size()):
		var anchor: Vector2 = yard_anchors[yi]
		add_prop.call("shipping_container_cc0", anchor.x, anchor.y, float(yi) * 0.55, 1.35, 9.0)
		add_prop.call("portable_generator" if yi % 2 == 0 else "exterior_aircon_unit",
				anchor.x + rng.randf_range(-12.0, 12.0), anchor.y + rng.randf_range(8.0, 14.0),
				rng.randf_range(0.0, TAU), 1.30, 4.5)
		for k in range(4):
			var sp_id: String = small_ids[(yi + k) % small_ids.size()]
			var ox := anchor.x + rng.randf_range(-18.0, 18.0)
			var oz := anchor.y + rng.randf_range(-16.0, 16.0)
			var sc := 1.40 if sp_id == "old_tyre" else 1.25
			add_prop.call(sp_id, ox, oz, rng.randf_range(0.0, TAU), sc, 3.8)

	# 2. Roadside street lamps & barriers outside 2x ring road shoulders (z=±980, x=±994)
	for rx in range(-880, 881, 176):
		add_prop.call("street_lamp_02", float(rx), -1012.0, 0.0, 2.2, 5.0)
		add_prop.call("street_lamp_02", float(rx), 1012.0, PI, 2.2, 5.0)
		if (rx / 176) % 2 == 0:
			add_prop.call("concrete_road_barrier", float(rx) + 36.0, -952.0, 0.0, 1.40, 4.0)
			add_prop.call("concrete_road_barrier", float(rx) - 36.0, 952.0, PI, 1.40, 4.0)
	for rz in range(-840, 841, 210):
		add_prop.call("street_lamp_02", -1026.0, float(rz), PI * 0.5, 2.2, 5.0)
		add_prop.call("street_lamp_02", 1026.0, float(rz), -PI * 0.5, 2.2, 5.0)

	for prop_id in batches.keys():
		var pid := String(prop_id)
		var xfs: Array[Transform3D] = batches[pid]
		var vis := 920.0 if pid == "shipping_container_cc0" else 640.0
		CC0PropLibrary.spawn_multimesh(props_root, "RuinsCC0_" + pid, pid, xfs, vis, false)
		CC0PropLibrary.add_multimesh_colliders(props_root, "RuinsCC0_" + pid + "_Col", pid, xfs)
	print("[RUINS] CC0 props placed: %d instances across %d batches" % [placed_pts.size(), batches.size()])


func _setup_fpv_camera_for_preset() -> void:
	super._setup_fpv_camera_for_preset()
	var cam := get_node_or_null("Drone/FPVCamera") as Camera3D
	if cam != null:
		cam.near = clampf(cam.near, 0.012, 0.035)
		cam.far = 2600.0


func _flatten_ruins_dirt_spikes(map_root: Node3D) -> void:
	# Flatten sharp low-poly dirt spikes inside the playable city (±280 m)
	# so triangular mounds never block flight paths between piers and buildings.
	for node in map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lname := String(mi.name).to_lower()
		if not lname.begins_with("dirt"):
			continue
		var arr_mesh := mi.mesh as ArrayMesh
		if arr_mesh == null:
			continue
		var changed := false
		var scount := arr_mesh.get_surface_count()
		var surf_arrays: Array = []
		surf_arrays.resize(scount)
		var xf := mi.global_transform
		var xf_inv := xf.affine_inverse()
		for s in range(scount):
			var arrays := arr_mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var surf_changed := false
			for vi in range(verts.size()):
				var wp := xf * verts[vi]
				if absf(wp.x) <= 280.0 and absf(wp.z) <= 280.0 and wp.y > 1.25:
					wp.y = minf(1.25 + (wp.y - 1.25) * 0.10, 1.85)
					verts[vi] = xf_inv * wp
					surf_changed = true
			if surf_changed:
				arrays[Mesh.ARRAY_VERTEX] = verts
				changed = true
			surf_arrays[s] = arrays
		if changed:
			var new_mesh := ArrayMesh.new()
			for s in range(scount):
				var prim := arr_mesh.surface_get_primitive_type(s)
				new_mesh.add_surface_from_arrays(prim, surf_arrays[s])
				var mat := arr_mesh.surface_get_material(s)
				if mat != null:
					new_mesh.surface_set_material(s, mat)
			mi.mesh = new_mesh
			for ch in mi.get_children():
				if ch is StaticBody3D:
					for col in ch.get_children():
						if col is CollisionShape3D and (col as CollisionShape3D).shape is ConcavePolygonShape3D:
							((col as CollisionShape3D).shape as ConcavePolygonShape3D).set_faces(new_mesh.get_faces())


func _setup_ruins_collisions_async(map_root: Node3D) -> void:
	await _maybe_yield_load(57.0, "")
	if not is_instance_valid(self) or not is_instance_valid(map_root):
		return
	for sb in map_root.find_children("*", "StaticBody3D", true, false):
		var body := sb as StaticBody3D
		body.collision_layer = 1
		body.collision_mask = 1
		for ch in body.get_children():
			if ch is CollisionShape3D:
				var cs := ch as CollisionShape3D
				if cs.shape is ConcavePolygonShape3D:
					(cs.shape as ConcavePolygonShape3D).backface_collision = true

	var extra_tris := PackedVector3Array()
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := ""
	if use_cache:
		var stamp := "%d_%d_%d" % [
			FileAccess.get_modified_time(MAP_SCENE),
			FileAccess.get_modified_time("res://sceneries/RuinsLevel.gd"),
			FileAccess.get_modified_time("res://maps/ruins/scripts/ruins_geometry_overhaul.gd"),
		]
		cache_path = "user://terrain_cache/ruins_extra_tris_v5_s2_%s.bin" % stamp
		if not _ruins_extra_tris_cache.is_empty():
			extra_tris = _ruins_extra_tris_cache
		elif FileAccess.file_exists(cache_path):
			var cf := FileAccess.open(cache_path, FileAccess.READ)
			if cf != null:
				if cf.get_buffer(4).get_string_from_ascii() == "RET5":
					var blen := cf.get_32()
					if blen > 0:
						extra_tris = cf.get_buffer(blen).to_vector3_array()
						if not _is_mobile_runtime():
							_ruins_extra_tris_cache = extra_tris
				cf.close()
	if extra_tris.is_empty():
		# Build complete two-sided trimesh collisions for ALL solid architecture,
		# outer/mid-ring buildings, chimneys, roads, asphalt, pavement, road markings,
		# concrete curbs/slabs, and terrain across the entire 2x-scaled Ruins map!
		var skip_mats := {"smoke": true, "fire": true, "water": true, "puddle": true,
			"wild_rooibos_bush": true,
			"fern_02": true, "grass_medium_01": true, "quiver_tree_01_leaf": true,
			"wild_rooibos_bush_twigs": true, "wild_rooibos_bush_leaves": true,
			"street_lamp_01_glass": true, "street_lamp_01_bulb": true,
			"loco_black": true, "loco_red": true, "brass": true, "glass": true, "lamp": true}
		var slice_us := Time.get_ticks_usec()
		for node in map_root.find_children("*", "MeshInstance3D", true, false):
			if not is_instance_valid(node):
				continue
			var mi := node as MeshInstance3D
			if mi.mesh == null or not mi.visible:
				continue
			var mname := String(mi.name)
			if mname.begins_with("Train_") or mname.begins_with("EFFECTS_") or mname == "P_overhead_crane":
				continue
			var xf := mi.global_transform
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				var mat_name := String(mat.resource_name).to_lower() if mat != null else ""
				if skip_mats.has(mat_name):
					continue
				var arrays := mi.mesh.surface_get_arrays(s)
				if arrays.is_empty():
					continue
				var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				if verts.is_empty():
					continue
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var tri_verts: int = indices.size() if not indices.is_empty() else verts.size()
				var i := 0
				while i + 2 < tri_verts:
					var v0 := xf * verts[indices[i] if not indices.is_empty() else i]
					var v1 := xf * verts[indices[i + 1] if not indices.is_empty() else (i + 1)]
					var v2 := xf * verts[indices[i + 2] if not indices.is_empty() else (i + 2)]
					var c := (v0 + v1 + v2) * (1.0 / 3.0)
					if absf(c.x) <= 1050.0 and absf(c.z) <= 1050.0 and c.y >= -0.45:
						extra_tris.append(v0)
						extra_tris.append(v1)
						extra_tris.append(v2)
					i += 3
			if Time.get_ticks_usec() - slice_us > 36000:
				await _maybe_yield_load(58.0, "", 36.0)
				if not is_instance_valid(self) or not is_instance_valid(map_root):
					return
				slice_us = Time.get_ticks_usec()
		if use_cache and not extra_tris.is_empty():
			if not _is_mobile_runtime():
				_ruins_extra_tris_cache = extra_tris
			DirAccess.make_dir_recursive_absolute("user://terrain_cache")
			var wf := FileAccess.open(cache_path, FileAccess.WRITE)
			if wf != null:
				var raw := extra_tris.to_byte_array()
				wf.store_buffer("RET5".to_ascii_buffer())
				wf.store_32(raw.size())
				wf.store_buffer(raw)
				wf.close()
			else:
				push_warning("[RuinsLevel] failed to write cache: " + cache_path)
	_finalize_ruins_collision_nodes(map_root, extra_tris)


func _finalize_ruins_collision_nodes(map_root: Node3D, extra_tris: PackedVector3Array) -> void:
	# Attach world-space RuinsStructuralCollision directly to self (scale=1.0) so it never double-scales!
	var struct_body := get_node_or_null("RuinsStructuralCollision") as StaticBody3D
	if struct_body == null and not extra_tris.is_empty():
		struct_body = StaticBody3D.new()
		struct_body.name = "RuinsStructuralCollision"
		struct_body.collision_layer = 1
		struct_body.collision_mask = 1
		var cs := CollisionShape3D.new()
		cs.name = "ConcaveHull"
		var cshape := ConcavePolygonShape3D.new()
		cshape.backface_collision = true
		cshape.set_faces(extra_tris)
		cs.shape = cshape
		struct_body.add_child(cs)
		var ms := RUINS_MAP_SCALE
		_add_cyl_col(struct_body, "SiloW", Vector3(-194.0, 8.75, -75.0) * ms, 4.25 * ms, 17.5 * ms)
		_add_cyl_col(struct_body, "SiloC", Vector3(-185.0, 8.75, -75.0) * ms, 4.25 * ms, 17.5 * ms)
		_add_cyl_col(struct_body, "SiloE", Vector3(-176.0, 8.75, -75.0) * ms, 4.25 * ms, 17.5 * ms)
		_add_cyl_col(struct_body, "WaterTowerTank", Vector3(15.0, 20.0, -80.0) * ms, 5.25 * ms, 8.5 * ms)
		for hx in [-238.0, -230.0, -222.0]:
			_add_cyl_col(struct_body, "HorizTank_%d" % int(abs(hx)), Vector3(hx, 3.4, 48.0) * ms,
					2.5 * ms, 18.0 * ms, Vector3(PI * 0.5, 0.0, 0.0))
		_add_box_col(struct_body, "PipeRackOverhead", Vector3(215.0, 8.1, 70.0) * ms, Vector3(5.2, 1.8, 100.0) * ms)
		_add_box_col(struct_body, "GantryTopTruss", Vector3(-35.0, 17.1, 78.0) * ms, Vector3(30.4, 2.5, 9.6) * ms)
		add_child(struct_body)

	var loco := map_root.find_child("Train_SteamLoco", true, false) as Node3D
	if loco != null and loco.get_node_or_null("TrainCollider") == null:
		var tbody := AnimatableBody3D.new()
		tbody.name = "TrainCollider"
		tbody.sync_to_physics = false
		tbody.collision_layer = 1
		tbody.collision_mask = 1
		_add_box_col(tbody, "Boiler", Vector3(1.2, 2.55, 0.0), Vector3(8.2, 2.5, 2.3))
		_add_box_col(tbody, "Cab", Vector3(-3.78, 2.65, 0.0), Vector3(2.8, 2.8, 3.1))
		_add_box_col(tbody, "Tender", Vector3(-9.25, 2.1, 0.0), Vector3(6.7, 2.4, 2.8))
		loco.add_child(tbody)

	var crane := map_root.find_child("P_overhead_crane", true, false) as Node3D
	if crane != null and crane.get_node_or_null("CraneCollider") == null:
		var cbody := AnimatableBody3D.new()
		cbody.name = "CraneCollider"
		cbody.sync_to_physics = false
		cbody.collision_layer = 1
		cbody.collision_mask = 1
		_add_box_col(cbody, "BridgeGirder", Vector3(0.0, 0.4, 0.0), Vector3(28.0, 1.4, 2.8))
		crane.add_child(cbody)

	print("[RuinsLevel] structural collision ready: %d mesh tris + tanks/silos/train/crane" % (extra_tris.size() / 3))


func _setup_ruins_collisions(map_root: Node3D) -> void:
	for sb in map_root.find_children("*", "StaticBody3D", true, false):
		var body := sb as StaticBody3D
		body.collision_layer = 1
		body.collision_mask = 1
		for ch in body.get_children():
			if ch is CollisionShape3D:
				var cs := ch as CollisionShape3D
				if cs.shape is ConcavePolygonShape3D:
					var tri := cs.shape as ConcavePolygonShape3D
					tri.backface_collision = true

	var extra_tris := PackedVector3Array()
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := ""
	if use_cache:
		var stamp := "%d_%d_%d" % [
			FileAccess.get_modified_time(MAP_SCENE),
			FileAccess.get_modified_time("res://sceneries/RuinsLevel.gd"),
			FileAccess.get_modified_time("res://maps/ruins/scripts/ruins_geometry_overhaul.gd"),
		]
		cache_path = "user://terrain_cache/ruins_extra_tris_v5_s2_%s.bin" % stamp
		if not _ruins_extra_tris_cache.is_empty():
			extra_tris = _ruins_extra_tris_cache
		elif FileAccess.file_exists(cache_path):
			var cf := FileAccess.open(cache_path, FileAccess.READ)
			if cf != null:
				if cf.get_buffer(4).get_string_from_ascii() == "RET5":
					var blen := cf.get_32()
					if blen > 0:
						extra_tris = cf.get_buffer(blen).to_vector3_array()
						if not _is_mobile_runtime():
							_ruins_extra_tris_cache = extra_tris
				cf.close()
	if extra_tris.is_empty():
		var skip_mats := {"smoke": true, "fire": true, "water": true, "puddle": true,
			"wild_rooibos_bush": true,
			"fern_02": true, "grass_medium_01": true, "quiver_tree_01_leaf": true,
			"wild_rooibos_bush_twigs": true, "wild_rooibos_bush_leaves": true,
			"street_lamp_01_glass": true, "street_lamp_01_bulb": true,
			"loco_black": true, "loco_red": true, "brass": true, "glass": true, "lamp": true}
		for node in map_root.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or not mi.visible:
				continue
			var mname := String(mi.name)
			if mname.begins_with("Train_") or mname.begins_with("EFFECTS_") or mname == "P_overhead_crane":
				continue
			var xf := mi.global_transform
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				var mat_name := String(mat.resource_name).to_lower() if mat != null else ""
				if skip_mats.has(mat_name):
					continue
				var arrays := mi.mesh.surface_get_arrays(s)
				if arrays.is_empty():
					continue
				var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
				if verts.is_empty():
					continue
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var tri_verts: int = indices.size() if not indices.is_empty() else verts.size()
				var i := 0
				while i + 2 < tri_verts:
					var v0 := xf * verts[indices[i] if not indices.is_empty() else i]
					var v1 := xf * verts[indices[i + 1] if not indices.is_empty() else (i + 1)]
					var v2 := xf * verts[indices[i + 2] if not indices.is_empty() else (i + 2)]
					var c := (v0 + v1 + v2) * (1.0 / 3.0)
					if absf(c.x) <= 1050.0 and absf(c.z) <= 1050.0 and c.y >= -0.45:
						extra_tris.append(v0)
						extra_tris.append(v1)
						extra_tris.append(v2)
					i += 3
		if use_cache and not extra_tris.is_empty():
			if not _is_mobile_runtime():
				_ruins_extra_tris_cache = extra_tris
			DirAccess.make_dir_recursive_absolute("user://terrain_cache")
			var wf := FileAccess.open(cache_path, FileAccess.WRITE)
			if wf != null:
				var raw := extra_tris.to_byte_array()
				wf.store_buffer("RET5".to_ascii_buffer())
				wf.store_32(raw.size())
				wf.store_buffer(raw)
				wf.close()
			else:
				push_warning("[RuinsLevel] failed to write cache: " + cache_path)
	_finalize_ruins_collision_nodes(map_root, extra_tris)


static func _is_missing_structural_tri(c: Vector3, mat_name: String) -> bool:
	# Cooling Tower hyperboloid shell & catwalk (open arches + hollow funnel preserved!)
	if c.x >= -238.0 and c.x <= -192.0 and c.z >= 152.0 and c.z <= 198.0 and c.y >= 0.35 and c.y <= 45.5:
		return mat_name == "concrete" or mat_name == "grate"
	# 54 m Corrugated Pipe Tunnel (open bore + skylight preserved!)
	if c.x >= 166.0 and c.x <= 224.0 and c.z >= -156.0 and c.z <= -114.0 and c.y >= 0.5 and c.y <= 13.0:
		return mat_name == "rust2" or mat_name == "rust"
	# Torn Billboard panel & steel frame (all 3 holes preserved!)
	if c.x >= 138.0 and c.x <= 162.0 and c.z >= 142.0 and c.z <= 159.0 and c.y >= 6.4 and c.y <= 16.5:
		return mat_name == "roof" or mat_name == "metal"
	# Hall #1 roofs & gables (y >= 13.0 leaves gates & windows completely open!)
	if c.x >= -140.0 and c.x <= -70.0 and c.z >= 21.0 and c.z <= 59.0 and c.y >= 12.9:
		return mat_name == "roof" or mat_name == "brick"
	# Hall #2 roofs & gables
	if c.x >= -158.0 and c.x <= -102.0 and c.z >= -82.0 and c.z <= -42.0 and c.y >= 10.9:
		return mat_name == "roof" or mat_name == "brick"
	# Hall #3 roofs & gables
	if c.x >= -73.0 and c.x <= -37.0 and c.z >= -21.0 and c.z <= 5.0 and c.y >= 11.9:
		return mat_name == "roof" or mat_name == "brick"
	# Warehouses roofs (Warehouses 4, 5, 6, 7)
	if ((c.x >= -184.0 and c.x <= -146.0 and c.z >= -4.0 and c.z <= 24.0 and c.y >= 6.8)
			or (c.x >= 159.0 and c.x <= 201.0 and c.z >= 31.0 and c.z <= 59.0 and c.y >= 8.8)
			or (c.x >= -46.0 and c.x <= -18.0 and c.z >= -130.0 and c.z <= -106.0 and c.y >= 5.3)
			or (c.x >= 104.0 and c.x <= 132.0 and c.z >= 81.0 and c.z <= 103.0 and c.y >= 4.8)):
		return mat_name == "concrete"
	return false


static func _add_cyl_col(parent: Node3D, col_name: String, pos: Vector3,
		r: float, h: float, rot_euler: Vector3 = Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	cs.name = col_name
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = h
	cs.shape = cyl
	cs.position = pos
	cs.rotation = rot_euler
	parent.add_child(cs)


static func _add_box_col(parent: Node3D, col_name: String, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = col_name
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = pos
	parent.add_child(cs)


func _setup_ruins_animations(map_root: Node3D) -> void:
	var ap := map_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	var anim_train: Animation = null
	var anim_crane: Animation = null
	if ap.has_animation("TrainShuttle"):
		anim_train = ap.get_animation("TrainShuttle").duplicate() as Animation
		anim_train.loop_mode = Animation.LOOP_LINEAR
		for ti in range(anim_train.get_track_count() - 1, -1, -1):
			if not String(anim_train.track_get_path(ti)).contains("Train_SteamLoco"):
				anim_train.remove_track(ti)
	if ap.has_animation("CraneTravel"):
		anim_crane = ap.get_animation("CraneTravel").duplicate() as Animation
		anim_crane.loop_mode = Animation.LOOP_LINEAR
		for ti in range(anim_crane.get_track_count() - 1, -1, -1):
			if not String(anim_crane.track_get_path(ti)).contains("P_overhead_crane"):
				anim_crane.remove_track(ti)

	var lib_train := AnimationLibrary.new()
	if anim_train != null:
		lib_train.add_animation("TrainShuttle", anim_train)
	if ap.has_animation_library(""):
		ap.remove_animation_library("")
	ap.add_animation_library("", lib_train)
	if anim_train != null:
		ap.play("TrainShuttle")
		ap.seek(8.0, true)

	if anim_crane != null:
		var ap_crane := AnimationPlayer.new()
		ap_crane.name = "CraneAnimationPlayer"
		ap_crane.root_node = ap.root_node
		var lib_crane := AnimationLibrary.new()
		lib_crane.add_animation("CraneTravel", anim_crane)
		ap_crane.add_animation_library("", lib_crane)
		ap.get_parent().add_child(ap_crane)
		ap_crane.play("CraneTravel")
		ap_crane.seek(3.0, true)


static func _get_ruins_tex(slug: String, kind: String) -> Texture2D:
	var key := "%s_%s" % [slug, kind]
	if _ruins_tex_cache.has(key):
		return _ruins_tex_cache[key] as Texture2D
	var path := "res://maps/ruins/textures/%s/%s_%s_1k.jpg" % [slug, slug, kind]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_ruins_tex_cache[key] = tex
	return tex


func _get_ruins_tex_inst(slug: String, kind: String) -> Texture2D:
	return _get_ruins_tex(slug, kind)


const NON_SHADOW_MATS := {
	"dirt": true, "grass": true, "gravel": true, "asphalt": true, "road": true,
	"pavement": true, "puddle": true, "water": true, "smoke": true, "fire": true,
	"debris": true, "rubber": true, "wood": true, "rebar": true,
	"fern_02": true, "grass_medium_01": true, "quiver_tree_01_leaf": true,
	"wild_rooibos_bush_twigs": true, "wild_rooibos_bush_leaves": true,
	"wild_rooibos_bush": true, "street_lamp_01_glass": true,
	"covered_car": true, "covered_car.001": true, "barrel_01": true, "barrel_02": true,
}

func _apply_ruins_materials(map_root: Node3D) -> void:
	var qlevel := QualityManager.get_active_level()
	var eco_or_low := (qlevel == QualityManager.Level.LOW) or QualityManager.is_eco_mode()
	var upgraded := {}
	for node in map_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var nname := String(mi.name)
		var is_effect := nname.begins_with("EFFECTS_") or nname == "Train_Smoke"
		var aabb := mi.mesh.get_aabb()
		var ctr := mi.global_transform * (aabb.position + aabb.size * 0.5)
		var dist := Vector2(ctr.x, ctr.z).length()
		var is_clutter := aabb.size.length() < 90.0 and aabb.size.y < 10.0

		var shadow_dist := 180.0 if eco_or_low else 360.0
		var all_non_shadow := is_effect or dist > shadow_dist
		var has_arch_shadow_mat := false
		if not all_non_shadow:
			all_non_shadow = true
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(s)
				var sn := String(sm.resource_name).to_lower() if sm != null else ""
				if not NON_SHADOW_MATS.has(sn):
					all_non_shadow = false
				if sn in ["brick", "concrete", "concrete2", "roof"]:
					has_arch_shadow_mat = true
		if all_non_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif has_arch_shadow_mat:
			# Double-sided shadow casting prevents light leaks through thin ruined walls/arches.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if nname.contains("grass") or nname.contains("fern") or nname.contains("bush"):
			mi.visibility_range_end = 420.0 if eco_or_low else 620.0
			mi.visibility_range_end_margin = 36.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		elif is_clutter and aabb.size.length() < 18.0 and dist > 260.0:
			mi.visibility_range_end = 780.0 if eco_or_low else 1150.0
			mi.visibility_range_end_margin = 55.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

		# Raise puddle surface slightly (+1.2 cm) so shallow blobs never z-fight with asphalt.
		var has_puddle := false
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s) as StandardMaterial3D
			if mat == null:
				continue
			var mname := String(mat.resource_name).to_lower()
			if mname == "puddle":
				has_puddle = true
			if mname.is_empty():
				continue
			if not upgraded.has(mname):
				if mname in ["quiver_tree_01_leaf", "fern_02", "grass_medium_01", "wild_rooibos_bush_twigs", "wild_rooibos_bush_leaves", "wild_rooibos_bush"] and mat.albedo_texture != null:
					# Avoid alpha prepass and auto-generated LOD bridges between separate leaf cards.
					var cutout := ShaderMaterial.new()
					cutout.shader = preload("res://shaders/ruins_foliage.gdshader")
					cutout.resource_name = mname
					cutout.set_shader_parameter("foliage", mat.albedo_texture)
					cutout.set_shader_parameter("tint", mat.albedo_color)
					upgraded[mname] = cutout
				elif mname in ["brick", "concrete", "concrete2", "roof"]:
					var slug := String(RUINS_TEX_SLUGS.get(mname, ""))
					var diff_t: Texture2D = _get_ruins_tex(slug, "diff") if not slug.is_empty() else null
					if diff_t == null:
						diff_t = mat.albedo_texture
					var nor_t: Texture2D = _get_ruins_tex(slug, "nor") if not slug.is_empty() else null
					if nor_t == null:
						nor_t = mat.normal_texture
					var rough_t: Texture2D = _get_ruins_tex(slug, "rough") if (not slug.is_empty() and qlevel > QualityManager.Level.LOW) else null
					if rough_t == null and qlevel > QualityManager.Level.LOW:
						rough_t = mat.roughness_texture
					upgraded[mname] = RuinsAaaVisualsScript.make_wall_weathering_material(mname, diff_t, nor_t, rough_t, qlevel)
				else:
					var clone := mat.duplicate() as StandardMaterial3D
					_upgrade_ruins_material(clone, mname, qlevel)
					upgraded[mname] = clone
			if upgraded[mname] is ShaderMaterial and (upgraded[mname] as ShaderMaterial).shader == preload("res://shaders/ruins_foliage.gdshader"):
				mi.lod_bias = 128.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mi.set_surface_override_material(s, upgraded[mname] as Material)
		if has_puddle and mi.mesh.get_surface_count() == 1:
			mi.position.y += 0.014 / RUINS_MAP_SCALE
	if not OS.has_environment("QA_NO_OCCLUDERS"):
		_build_ruins_occluders(map_root)


func _build_ruins_occluders(_map_root: Node3D) -> void:
	# Disabled: BoxOccluder3D inside open ruined shells caused disappearing walls/objects.
	return

func _upgrade_ruins_material(mat: StandardMaterial3D, mname: String, qlevel: int) -> void:
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mname == "smoke":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.emission_enabled = true
		mat.emission = Color(0.46, 0.42, 0.37)
		mat.emission_energy_multiplier = 0.24
		return
	if mname == "fire":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.46, 0.10)
		mat.emission_energy_multiplier = 4.6
		return
	if mname == "puddle" or mname == "water":
		mat.vertex_color_use_as_albedo = false
		mat.albedo_color = Color(0.036, 0.044, 0.052, 1.0)
		if mat.albedo_texture == null:
			mat.albedo_texture = RuinsAaaVisualsScript.get_white_1x1_tex()
		mat.roughness = 0.14
		mat.metallic = 0.0
		mat.metallic_specular = 0.42
		mat.clearcoat_enabled = false
		var pnor := _get_ruins_tex("asphalt_02", "nor")
		if pnor != null:
			mat.normal_texture = pnor
			mat.normal_enabled = true
			mat.normal_scale = 0.08
		return
	if mname == "lamp":
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.78, 0.40)
		mat.emission_energy_multiplier = 6.5
		return
	if mname == "brass":
		mat.metallic = 0.92
		mat.roughness = 0.24
		return
	if mname == "glass":
		mat.roughness = 0.06
		mat.metallic = 0.15
		return
	if mname == "loco_black":
		mat.metallic = 0.55
		mat.roughness = 0.36
		return
	if mname == "loco_red":
		mat.metallic = 0.28
		mat.roughness = 0.42
		return
	if mname.contains("leaf") or mname.contains("leaves") or mname.contains("fern") \
			or mname.contains("grass_medium") or mname.contains("bush_twigs"):
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.45
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.backlight_enabled = true
		mat.backlight = Color(0.45, 0.38, 0.18)
		return

	# Architectural / terrain / rubble materials: double-sided so broken ruin walls never vanish from inside
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	if RUINS_TEX_SLUGS.has(mname):
		var slug: String = String(RUINS_TEX_SLUGS[mname])
		var diff_t := _get_ruins_tex(slug, "diff")
		if diff_t != null:
			mat.albedo_texture = diff_t
		if mname in ["dirt", "gravel", "grass", "floor", "asphalt", "road", "pavement", "debris"]:
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_triplanar_sharpness = 4.0
			mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if qlevel > QualityManager.Level.LOW or mname in ["brick", "concrete", "concrete2", "asphalt", "rust", "rust2", "roof", "container"]:
			var nor_t := _get_ruins_tex(slug, "nor")
			if nor_t != null:
				mat.normal_texture = nor_t
				mat.normal_enabled = true
				if mname.contains("asphalt") or mname.contains("road") or mname.contains("gravel") or mname.contains("dirt") or mname.contains("pavement"):
					mat.normal_scale = 0.62
				elif mname in ["brick", "concrete2", "rust", "rust2", "roof", "debris"]:
					mat.normal_scale = 1.10
				else:
					mat.normal_scale = 0.90
			var rough_t := _get_ruins_tex(slug, "rough")
			if rough_t != null:
				mat.roughness_texture = rough_t
	var is_metal_mat := mname.contains("rust") or mname.contains("metal") or mname.contains("steel") or mname.contains("container")
	if mname == "rust" or mname == "rust2":
		mat.albedo_color = Color(0.76, 0.75, 0.74, 1.0)
	if not is_metal_mat:
		mat.metallic_specular = minf(mat.metallic_specular, 0.16)
		mat.roughness = maxf(mat.roughness, 0.86)
	else:
		mat.metallic_specular = minf(mat.metallic_specular, 0.24)


func _setup_ruins_atmosphere_fx(fx_root: Node3D) -> void:
	_fire_lights.clear()
	var lowspec := QualityManager.get_active_level() == QualityManager.Level.LOW
	for i in range(BARREL_FIRES_GODOT.size()):
		var pos: Vector3 = BARREL_FIRES_GODOT[i]
		var fl := OmniLight3D.new()
		fl.name = "RuinsFireGlow_%d" % i
		fl.position = pos
		fl.light_color = Color(1.0, 0.48, 0.15)
		fl.light_energy = 3.4
		fl.omni_range = 24.0
		fl.omni_attenuation = 1.55
		fl.shadow_enabled = false
		fl.distance_fade_enabled = true
		fl.distance_fade_begin = 140.0
		fl.distance_fade_length = 35.0
		fx_root.add_child(fl)
		_fire_lights.append(fl)
		if not lowspec:
			_spawn_barrel_embers(fx_root, pos, i)

	var loco := _map_instance.find_child("Train_SteamLoco", true, false) as Node3D if _map_instance != null else null
	if loco != null and loco.get_node_or_null("TrainHeadlampLight") == null:
		var hl := OmniLight3D.new()
		hl.name = "TrainHeadlampLight"
		hl.position = Vector3(5.8, 3.66, 0.0)
		hl.light_color = Color(1.0, 0.80, 0.44)
		hl.light_energy = 2.0
		hl.omni_range = 28.0
		hl.shadow_enabled = false
		loco.add_child(hl)

	RuinsAaaVisualsScript.build_ruins_aaa_pass(
		fx_root,
		get_node_or_null("Sun") as DirectionalLight3D,
		Callable(self, "_find_ground_y"),
		Callable(self, "_is_rubble_spot_clear"),
		QualityManager.get_active_level(),
		QualityManager.is_eco_mode(),
		Callable(self, "_get_ruins_tex_inst"),
		RUINS_MAP_SCALE
	)


func _is_rubble_spot_clear(px: float, pz: float) -> bool:
	var p2 := Vector2(px, pz)
	if p2.distance_to(Vector2(DEFAULT_SPAWN.x, DEFAULT_SPAWN.z)) < 16.0:
		return false
	if p2.distance_to(Vector2(42.0, 144.0)) < 16.0:
		return false
	if p2.distance_to(Vector2(30.0, 8.0)) < 16.0:
		return false
	if _in_train_corridor(px, pz, 14.0):
		return false
	for rb in _paved_road_exclusions:
		if (rb as Rect2).has_point(p2):
			return false
	if _in_building_footprint(px, pz, -0.3):
		return false
	for wp in RuinsRingsScript.waypoints():
		var wpv: Vector3 = wp
		if p2.distance_to(Vector2(wpv.x, wpv.z)) < 8.5:
			return false
	return true


func _spawn_barrel_embers(parent: Node3D, pos: Vector3, idx: int) -> void:
	var gp := GPUParticles3D.new()
	gp.name = "BarrelEmbers_%d" % idx
	gp.position = pos + Vector3(0.0, 0.1, 0.0)
	gp.amount = 18
	gp.lifetime = 2.2
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.visibility_aabb = AABB(Vector3(-4.0, -0.5, -4.0), Vector3(8.0, 10.0, 8.0))
	gp.visibility_range_end = 135.0
	if _ember_pm_cache == null:
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.18, 1.0, -0.10).normalized()
		pm.spread = 22.0
		pm.initial_velocity_min = 1.4
		pm.initial_velocity_max = 3.2
		pm.gravity = Vector3(0.0, 0.35, 0.0)
		pm.scale_min = 0.05
		pm.scale_max = 0.11
		_ember_pm_cache = pm
	if _ember_quad_cache == null:
		var em_mat := StandardMaterial3D.new()
		em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		em_mat.billboard_keep_scale = true
		em_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var eg := Gradient.new()
		eg.offsets = PackedFloat32Array([0.0, 0.45, 0.90, 1.0])
		eg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0)])
		var etex := GradientTexture2D.new()
		etex.width = 24
		etex.height = 24
		etex.fill = GradientTexture2D.FILL_RADIAL
		etex.fill_from = Vector2(0.5, 0.5)
		etex.fill_to = Vector2(0.95, 0.5)
		etex.gradient = eg
		em_mat.albedo_texture = etex
		em_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.92)
		em_mat.emission_enabled = true
		em_mat.emission = Color(1.0, 0.56, 0.14)
		em_mat.emission_energy_multiplier = 4.2
		em_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		em_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var qm := QuadMesh.new()
		qm.size = Vector2(0.08, 0.08)
		qm.material = em_mat
		_ember_quad_cache = qm
	gp.process_material = _ember_pm_cache
	gp.draw_pass_1 = _ember_quad_cache
	parent.add_child(gp)


func _process(delta: float) -> void:
	if not is_level_ready:
		return
	super._process(delta)
	if not _fire_lights.is_empty():
		var t := float(Time.get_ticks_msec()) * 0.001
		for i in range(_fire_lights.size()):
			var fl := _fire_lights[i]
			if is_instance_valid(fl):
				fl.light_energy = 3.1 + 0.65 * sin(t * (7.3 + float(i) * 1.4)) + 0.30 * cos(t * 13.7 + float(i))


func _tune_map_environment() -> void:
	super._tune_map_environment()
	var qlevel := QualityManager.get_active_level()
	var eco := QualityManager.is_eco_mode()
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		var env := we.environment
		if env.sky != null:
			if _ruins_sky_mat == null and ResourceLoader.exists(RUINS_HDRI_PATH):
				var hdr := load(RUINS_HDRI_PATH) as Texture2D
				if hdr != null:
					var pm := PanoramaSkyMaterial.new()
					pm.panorama = hdr
					pm.filter = true
					_ruins_sky_mat = pm
			if _ruins_sky_mat != null:
				env.sky.sky_material = _ruins_sky_mat
				env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				# Peak sun pixel u=0.6006 in industrial_sunset_puresky.hdr -> 323.8 deg azimuth.
				env.sky.set_meta("lowspec_sky_sun_azimuth", 323.8)
		PbrMapGraphicsScript.apply_ios_pc_grade(env, sun, "ruins")
		if not _ruins_materials_upgraded:
			_ruins_materials_upgraded = true
			MaterialUpgrader.upgrade(self, "ruins")
		preload("res://scripts/util/map_ambience_player.gd").attach(self, "ruins", -10.5, Callable(self, "_terrain_height_at"))
		WinterSnowSystem.attach(self, Callable(self, "_terrain_height_at"), 1.35)
		if get_node_or_null("LivingWorld") == null:
			var _lw := LivingWorld.new()
			_lw.name = "LivingWorld"
			add_child(_lw)
			_lw.setup("ruins", get_node_or_null("Drone") as Node3D, qlevel, 0.0)

		# Phase 2.1 Ruins muted cinematic AgX color grade + cool shadow ambient (post-grade override).
		_apply_ruins_agx_grade(env)

	if sun != null:
		sun.rotation_degrees = Vector3(-16.5, 122.0, 0.0)
		sun.light_color = Color(1.0, 0.81, 0.58)
		sun.light_energy = 2.65
		sun.light_volumetric_fog_energy = 0.0
		QualityManagerScript.apply_sun(sun)
		if not OS.has_environment("QA_NO_SHADOW"):
			if qlevel == QualityManager.Level.LOW or eco or QualityManager.is_mobile_renderer():
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 90.0 if (qlevel == QualityManager.Level.LOW or eco) else 125.0
				sun.directional_shadow_split_1 = 0.24
				sun.directional_shadow_fade_start = 0.84
				sun.directional_shadow_blend_splits = false
				sun.shadow_bias = 0.025
				sun.shadow_normal_bias = 1.05
				sun.shadow_blur = 0.90
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 180.0 if qlevel == QualityManager.Level.HIGH else 175.0
				sun.directional_shadow_split_1 = 0.12
				sun.directional_shadow_split_2 = 0.34
				sun.directional_shadow_split_3 = 0.66
				sun.directional_shadow_fade_start = 0.86
				sun.directional_shadow_blend_splits = true
				sun.shadow_bias = 0.020 if qlevel == QualityManager.Level.HIGH else 0.022
				sun.shadow_normal_bias = 0.92 if qlevel == QualityManager.Level.HIGH else 0.98
				sun.shadow_blur = 0.90
		var fpv := get_node_or_null("Drone/FPVCamera") as Camera3D
		if fpv != null:
			if qlevel == QualityManager.Level.LOW:
				fpv.far = clampf(fpv.far, 1650.0, 2200.0)
			elif QualityManager.is_mobile_renderer():
				fpv.far = clampf(fpv.far, 1900.0, 2600.0)
			else:
				fpv.far = maxf(fpv.far, 2600.0)
		if we != null and we.environment != null:
			QualityManagerScript.align_sky_to_sun(we.environment, sun)

	# Cool shadowless sky fill for blue-slate contrast against low warm sunlight.
	var fill := get_node_or_null("RuinsSkyFill") as DirectionalLight3D
	if fill == null:
		fill = DirectionalLight3D.new()
		fill.name = "RuinsSkyFill"
		add_child(fill)
	_sky_fill_light = fill
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-42.0, (sun.rotation_degrees.y if sun != null else 122.0) + 180.0, 0.0)
	fill.light_color = Color(0.56, 0.72, 0.96)
	fill.light_energy = 0.68
	fill.light_specular = 0.16
	fill.light_volumetric_fog_energy = 0.0

	RuinsAaaVisualsScript.sync_to_sun_and_quality(self, sun, qlevel, eco)


func _apply_ruins_agx_grade(env: Environment) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.88
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.46
	env.ambient_light_color = Color(0.46, 0.60, 0.80)
	env.ambient_light_energy = 0.90 if _weather != 3 else 0.82
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.00
	env.tonemap_white = 6.6
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.86
	env.adjustment_color_correction = RuinsAaaVisualsScript.get_cinematic_agx_lut()
	# Hard Rule 1: keep all Forward+/heavy screen-space passes strictly disabled on iOS Mobile.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0
	env.fog_height_density = 0.0
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.ssil_enabled = false
	env.ssao_enabled = false
	if _weather != 3:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.00032
		env.fog_light_color = Color(0.70, 0.68, 0.66)
		env.fog_light_energy = 0.85
		env.fog_sun_scatter = 0.56
		env.fog_aerial_perspective = 0.48
		env.fog_sky_affect = 0.30
	if _is_mobile_runtime() and _weather == 0:
		preload("res://scripts/util/mobile_daylight.gd").apply(env, "Ruins")


func _apply_weather() -> void:
	super._apply_weather()
	# BigLevel._apply_weather() resets tonemap_exposure/saturation on clear day;
	# restore Ruins 2.1 muted cinematic AgX grade without touching BigLevel.gd.
	if _weather == 0:
		var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			_apply_ruins_agx_grade(we.environment)


func _authored_freestyle_waypoints() -> Array:
	return RuinsRingsScript.waypoints()


func _build_freestyle_ring_positions() -> bool:
	var ground_fn := Callable(self, "_find_ground_y")
	var specs := FreestyleCourseScript.select_specs("ruins", RuinsRingsScript.build_specs(ground_fn))
	if specs.is_empty():
		return false
	_freestyle_ring_specs = specs
	for spec in specs:
		_training_ring_positions.append(spec["pos"])
	return true


var _ground_y_cache: Dictionary = {}


func _find_ground_y(x: float, z: float) -> float:
	var cell := Vector2i(int(round(x * 0.5)), int(round(z * 0.5)))
	if _ground_y_cache.has(cell):
		return float(_ground_y_cache[cell])
	var space := get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var exclude: Array[RID] = []
	var drone := get_node_or_null("Drone")
	if drone is CollisionObject3D:
		exclude.append((drone as CollisionObject3D).get_rid())
	if is_level_ready:
		var tree := get_tree()
		if tree != null:
			for grp in ["drone", "combat_target", "enemy_infantry", "enemy_vehicle", "kamikaze_drone"]:
				for n in tree.get_nodes_in_group(grp):
					if n is CollisionObject3D:
						var rid := (n as CollisionObject3D).get_rid()
						if not exclude.has(rid):
							exclude.append(rid)
	# Cast from low street height (2.2 m) downward so ground rays hit roads/pavement/dirt
	# and NEVER mistakenly land on 12-45 m rooftops or overpass decks.
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 2.2, z), Vector3(x, -4.0, z))
	q.collision_mask = 1
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	var y_val := 0.0 if hit.is_empty() else clampf((hit["position"] as Vector3).y, -0.5, 2.0)
	_ground_y_cache[cell] = y_val
	return y_val


func _spawn_ground_height(x: float, z: float) -> float:
	return _find_ground_y(x, z)


static func _in_train_corridor(x: float, z: float, margin: float = 12.0) -> bool:
	return x >= -480.0 and x <= 84.0 and absf(z - 224.0) < margin * RUINS_MAP_SCALE


func _build_freestyle_exclusions() -> Array:
	var excl: Array = []
	# Full railway track corridor & inner paved avenues (2x scaled) so freestyle props never block streets
	excl.append([-508.0, 176.0, 112.0, 272.0])
	excl.append([24.0, -510.0, 76.0, 510.0])
	excl.append([-510.0, -80.0, 510.0, -40.0])
	excl.append([-510.0, 124.0, 510.0, 164.0])
	# Keep combat & escort spawn pads clear of random freestyle props
	excl.append([26.0, -374.0, 74.0, -326.0])
	excl.append([-460.0, -84.0, -412.0, -36.0])
	for box in BUILDING_EXCLUSIONS:
		excl.append(box)
	for box in _outer_building_exclusions:
		excl.append(box)
	for r in _paved_road_exclusions:
		excl.append(r)
	for fire_pos in BARREL_FIRES_GODOT:
		excl.append(fire_pos)
	for wp in RuinsRingsScript.waypoints():
		excl.append(wp)
	return excl


func _in_building_footprint(x: float, z: float, pad: float = 2.5) -> bool:
	for box in BUILDING_EXCLUSIONS:
		if x >= float(box[0]) - pad and x <= float(box[2]) + pad \
				and z >= float(box[1]) - pad and z <= float(box[3]) + pad:
			return true
	for box in _outer_building_exclusions:
		if x >= float(box[0]) - pad and x <= float(box[2]) + pad \
				and z >= float(box[1]) - pad and z <= float(box[3]) + pad:
			return true
	return false


func _is_ground_spot_clear(x: float, z: float) -> bool:
	if absf(x) > MAP_GROUND_SAFE or absf(z) > MAP_GROUND_SAFE:
		return false
	if _in_train_corridor(x, z, 8.0):
		return false
	if _in_building_footprint(x, z, 2.5):
		return false
	return not _spawn_overlaps_geometry(x, z, _find_ground_y(x, z))


func _spawn_is_wet(_x: float, _z: float, _ground: float) -> bool:
	return false


func _find_dry_spot(x: float, z: float) -> Vector2:
	var cx := clampf(x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	var cz := clampf(z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
	if _is_ground_spot_clear(cx, cz):
		return Vector2(cx, cz)
	for r_step in range(1, 16):
		var rad := 4.5 * float(r_step)
		for i in range(16):
			var ang := TAU * float(i) / 16.0
			var px := clampf(cx + cos(ang) * rad, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
			var pz := clampf(cz + sin(ang) * rad, -MAP_GROUND_SAFE, MAP_GROUND_SAFE)
			if _is_ground_spot_clear(px, pz):
				return Vector2(px, pz)
	return Vector2(50.0, 144.0)


func _special_ground_point(x: float, z: float) -> Vector3:
	var dry := _find_dry_spot(x, z)
	return Vector3(dry.x, _find_ground_y(dry.x, dry.y) + 0.05, dry.y)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_guard_drone_above_terrain()


func _guard_drone_above_terrain() -> void:
	if is_operator_launch_active():
		return
	var drone := get_node_or_null("Drone") as RigidBody3D
	if drone == null or not is_instance_valid(drone) or drone.freeze:
		return
	var p := drone.global_position
	if absf(p.x) > MAP_FLIGHT_BOUND or absf(p.z) > MAP_FLIGHT_BOUND:
		return
	if p.y > 2.8:
		return
	# Exact uncached downward probe near ground so the drone NEVER sinks through
	# road markings, concrete curbs, asphalt strips, or concrete slabs.
	var space := get_world_3d().direct_space_state
	var gy := _guard_probe_y
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(
				Vector3(p.x, minf(p.y + 0.45, 2.4), p.z),
				Vector3(p.x, -4.0, p.z))
		q.collision_mask = 1
		q.collide_with_areas = false
		q.exclude = [drone.get_rid()]
		var hit := space.intersect_ray(q)
		gy = 0.0 if hit.is_empty() else clampf((hit["position"] as Vector3).y, -0.5, 2.2)
		_guard_probe_y = gy
	else:
		gy = _find_ground_y(p.x, p.z)
	var bottom_ext := float(drone.call("_body_bottom_extent")) if drone.has_method("_body_bottom_extent") else 0.12
	if p.y < gy + bottom_ext - 0.005:
		drone.global_position = Vector3(p.x, gy + bottom_ext + 0.015, p.z)
		var lv := drone.linear_velocity
		if lv.y < 0.0:
			drone.linear_velocity = Vector3(lv.x, 0.0, lv.z)


func _find_ruins_spawn() -> Dictionary:
	var raw_xz := Vector2(50.0, 144.0)
	var yaw := 0.0
	if Global.play_mode == Global.PlayMode.TUTORIAL or (Global.play_mode == Global.PlayMode.TRAINING and Global.combat_training):
		# Open north Main Avenue straight facing south (+Z) cleanly inside bounds (2x scaled).
		raw_xz = Vector2(53.0, -436.0)
		yaw = PI
	elif Global.play_mode == Global.PlayMode.COMBAT and Global.special_mission in [2, 11]:
		# Behind Convoy A on open west East-West Street facing east toward Avenue.
		raw_xz = Vector2(-436.0, -60.0)
		yaw = -PI * 0.5
	elif Global.play_mode == Global.PlayMode.TRAINING:
		# Freestyle launch on left lane of avenue, centered cleanly in viaduct span toward Gate 1 (42, 8.6, 94).
		raw_xz = Vector2(42.0, 144.0)
		yaw = 0.0
	else:
		# Combat / Special Ops: open north Main Avenue apron facing south toward skyline.
		raw_xz = Vector2(50.0, -350.0)
		yaw = PI

	var resolved := _resolve_spawn_position(raw_xz)
	var pos2: Vector2 = resolved["pos"]
	var gy := _find_ground_y(pos2.x, pos2.y)
	return {"xz": pos2, "ground": gy, "yaw": yaw}


func _place_drone_over_ground() -> void:
	var d := get_node_or_null("Drone") as Drone
	if d == null:
		return
	var sp := _find_ruins_spawn()
	var pos2: Vector2 = sp["xz"]
	var gy := float(sp["ground"])
	var yaw := float(sp["yaw"])
	_ground_y = gy
	var barrel_top := _setup_launch_barrel(Vector3(pos2.x, gy, pos2.y))
	var half_y := 0.15
	var body_col := d.get_node_or_null("BodyCol") as CollisionShape3D
	if body_col != null and body_col.shape is BoxShape3D:
		half_y = (body_col.shape as BoxShape3D).size.y * 0.5
	var spawn_y := maxf(gy + maxf(SPAWN_SAFE_OFFSET, 0.08 + half_y + 0.06),
			gy + barrel_top + half_y + 0.04)
	var pos := Vector3(pos2.x, spawn_y, pos2.y)
	var spawn_xform := Transform3D(Basis(Vector3.UP, yaw), pos)
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		respawn.global_transform = spawn_xform
	_add_spawn_pad(pos2, gy)
	d.global_transform = spawn_xform
	_drone_prev_pos = d.global_position
	_drone_last_speed = 0.0
	_drone_peak_speed = 0.0
	d.linear_velocity = Vector3.ZERO
	d.angular_velocity = Vector3.ZERO
	if d.has_method("reset_motion_history"):
		d.reset_motion_history()
	var fc = d.get("flight_controller")
	if fc != null and fc.has_method("reset"):
		fc.reset()
	d.freeze = true
	var existing_model := d.get_node_or_null("DroneModel")
	if existing_model == null or int(existing_model.get_meta("preset_index", -1)) != Global.drone_preset \
			or int(existing_model.get_meta("workshop_config_rev", -1)) != DroneCatalog.get_workshop_config_revision():
		DroneCatalog.apply_to_drone(d, Global.drone_preset)
	else:
		_sync_fpv_drone_model(false, false, true)
	if fc != null:
		if not fc.armed.is_connected(_on_drone_armed):
			fc.armed.connect(_on_drone_armed)
		if not fc.arm_failed.is_connected(_on_arm_failed):
			fc.arm_failed.connect(_on_arm_failed)
	if not d.respawned.is_connected(_on_respawned):
		d.respawned.connect(_on_respawned)


# ---------------------------------------------------------------------------
#  Vehicles, Campaign Missions 1..4, and Special Ops 1..13 on Ruins Streets
# ---------------------------------------------------------------------------
func _spawn_vehicles() -> void:
	var lowspec := QualityManager.get_active_level() == QualityManager.Level.LOW
	var ew_street := [
		Vector3(-420.0, 0.0, -60.0), Vector3(-200.0, 0.0, -60.0),
		Vector3(50.0, 0.0, -60.0), Vector3(320.0, 0.0, -60.0),
	]
	var south_service := [
		Vector3(-380.0, 0.0, 144.0), Vector3(-120.0, 0.0, 144.0),
		Vector3(50.0, 0.0, 144.0), Vector3(290.0, 0.0, 144.0),
	]
	_add_vehicle(Vehicle.Kind.TRUCK, ew_street, 8.5, false, false, 0.0, false)
	_add_vehicle(Vehicle.Kind.APC, south_service, 9.0, false, false, 0.0, false)
	if not lowspec:
		_add_vehicle(Vehicle.Kind.TANK, [
			Vector3(50.0, 0.0, -280.0), Vector3(50.0, 0.0, -60.0),
			Vector3(50.0, 0.0, 144.0), Vector3(50.0, 0.0, -60.0),
		], 6.4, false, false, 0.0, false)
		_add_vehicle(Vehicle.Kind.HELI,
			_loop_waypoints(0.0, 0.0, 290.0, 8, 0.4), 12.0, false, false, 115.0, false)


func _spawn_combat_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	randomize()
	_offset_targets = false
	_mission_offset = Vector3(randf_range(-14.0, 14.0), 0.0, randf_range(-14.0, 14.0))

	var _arch := MissionCatalog.get_campaign_archetype(mission_id)
	match _arch:
		1:
			# Spread infantry across 4 distinct urban sectors of the 2x Ruins city.
			var sectors := [
				Vector3(-360.0, 0.0, -60.0),
				Vector3(360.0, 0.0, 144.0),
				Vector3(-240.0, 0.0, 144.0),
				Vector3(320.0, 0.0, -60.0),
			]
			sectors.shuffle()
			var sp_xz := _player_spawn_xz()
			var inf_count := 6
			if Global.difficulty == Global.Difficulty.RECRUIT:
				inf_count = 4
			elif Global.difficulty == Global.Difficulty.ACE:
				inf_count = 8
			for i in range(inf_count):
				var sec: Vector3 = (sectors[i % sectors.size()] as Vector3) + _mission_offset
				if Vector2(sec.x, sec.z).distance_to(sp_xz) < 160.0:
					var safe_bc := _ensure_enemy_xz_clearance(
						Vector2(sec.x, sec.z), 160.0, MAP_GROUND_SAFE - 40.0, false)
					sec = Vector3(safe_bc.x, 0.0, safe_bc.y)
				var sub_idx := i / sectors.size()
				var angle := float(sub_idx) * 2.5 + float(i) * 0.9 + randf_range(-0.25, 0.25)
				var dist := randf_range(26.0, 58.0)
				var raw_p := sec + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
				var dry_i := _find_dry_spot(raw_p.x, raw_p.z)
				var pos := Vector3(dry_i.x, 0.0, dry_i.y)
				var patrol_ang := randf() * TAU
				var axis := Vector3(cos(patrol_ang), 0.0, sin(patrol_ang))
				var inf_var: String = ["assault", "heavy", "sniper"][i % 3]
				if Global.difficulty == Global.Difficulty.ACE and i >= 6:
					inf_var = "spetsnaz"  # ACE elites map to the sniper rig
				_add_mission_infantry(pos, axis, randf_range(7.0, 11.0), randf_range(1.05, 1.35), true, inf_var)

		2:
			var tank_route := [
				Vector3(-420.0, 0.0, -60.0), Vector3(50.0, 0.0, -60.0),
				Vector3(50.0, 0.0, 144.0), Vector3(-360.0, 0.0, 144.0),
			]
			var apc_route := [
				Vector3(50.0, 0.0, -60.0), Vector3(360.0, 0.0, -60.0),
				Vector3(360.0, 0.0, 144.0), Vector3(50.0, 0.0, 144.0),
			]
			_add_vehicle(Vehicle.Kind.TANK, tank_route, randf_range(5.4, 6.4), true, true)
			_mission_targets_total += 1
			_add_vehicle(Vehicle.Kind.APC, apc_route, randf_range(9.5, 11.0), true, true)
			_mission_targets_total += 1
			if Global.difficulty == Global.Difficulty.ACE:
				var bmp_route := [
					Vector3(50.0, 0.0, 40.0), Vector3(310.0, 0.0, 40.0),
				]
				_add_vehicle(Vehicle.Kind.BMP, bmp_route, 8.8, true, true)
				_mission_targets_total += 1
			_add_mission_infantry(_special_ground_point(16.0, 30.0), Vector3(1.0, 0.0, 0.0), 10.0, 1.7, false)
			if Global.difficulty != Global.Difficulty.RECRUIT:
				_add_mission_infantry(_special_ground_point(-160.0, 144.0), Vector3(-1.0, 0.0, 0.0), 10.0, 1.7, false)
			_add_aa_gun(_special_ground_point(170.0, -56.0), false)

		3:
			var heli_pts := _loop_waypoints(0.0, 0.0, 260.0, 8, 0.25)
			_add_vehicle(Vehicle.Kind.HELI, heli_pts, randf_range(11.5, 13.5), true, true, randf_range(108.0, 124.0))
			_mission_targets_total += 1
			var sam_route := [
				Vector3(50.0, 0.0, -60.0), Vector3(330.0, 0.0, -60.0),
			]
			_add_vehicle(Vehicle.Kind.SAM, sam_route, 4.4, true, true)
			_mission_targets_total += 1
			if Global.difficulty == Global.Difficulty.ACE:
				var m3_bmp := [
					Vector3(-350.0, 0.0, 144.0), Vector3(240.0, 0.0, 144.0),
				]
				_add_vehicle(Vehicle.Kind.BMP, m3_bmp, 8.6, true, true)
				_mission_targets_total += 1
			_add_aa_gun(_special_ground_point(-230.0, -56.0), false)
			_add_aa_gun(_special_ground_point(230.0, 144.0), false)

		4:
			var p_pts1 := [
				Vector3(-420.0, 0.0, -340.0), Vector3(420.0, 0.0, -240.0),
				Vector3(410.0, 0.0, 320.0), Vector3(-410.0, 0.0, 220.0),
			]
			var p_pts2 := [
				Vector3(420.0, 0.0, -330.0), Vector3(-400.0, 0.0, -260.0),
				Vector3(-420.0, 0.0, 350.0), Vector3(410.0, 0.0, 240.0),
			]
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts1, randf_range(17.5, 21.5), true, false, randf_range(115.0, 132.0))
			_mission_targets_total += 1
			_add_vehicle(Vehicle.Kind.SHAHED, p_pts2, randf_range(17.5, 21.5), true, false, randf_range(120.0, 138.0))
			_mission_targets_total += 1
			var m4_sam := [
				Vector3(-380.0, 0.0, 144.0), Vector3(50.0, 0.0, 144.0),
			]
			_add_vehicle(Vehicle.Kind.SAM, m4_sam, 4.6, true, true)
			_mission_targets_total += 1
			if Global.difficulty != Global.Difficulty.RECRUIT:
				var m4_bmp := [
					Vector3(50.0, 0.0, -60.0), Vector3(350.0, 0.0, -60.0),
				]
				_add_vehicle(Vehicle.Kind.BMP, m4_bmp, 9.0, true, true)
				_mission_targets_total += 1
			if Global.difficulty == Global.Difficulty.ACE:
				var m4_apc := [
					Vector3(-400.0, 0.0, -60.0), Vector3(-100.0, 0.0, -60.0),
				]
				_add_vehicle(Vehicle.Kind.APC, m4_apc, 9.4, true, true, 0.0, true, "btr8")
				_mission_targets_total += 1
			_add_aa_gun(_special_ground_point(-250.0, 144.0), false)
			_add_aa_gun(_special_ground_point(260.0, 40.0), false)

	_offset_targets = false
	if mission_id != 1:
		_spawn_frontline_bonus_targets()
	print("[RuinsLevel] spawned Combat Mission %d/4 with %d required targets" % [mission_id, _mission_targets_total])


	_spawn_extended_mission_reinforcements(mission_id)

func _spawn_frontline_bonus_targets() -> void:
	var spots := [
		[_special_ground_point(20.0, 24.0), Vector3(1.0, 0.0, 0.0), 10.0],
		[_special_ground_point(-200.0, -56.0), Vector3(0.0, 0.0, 1.0), 10.0],
		[_special_ground_point(270.0, 144.0), Vector3(-1.0, 0.0, 0.0), 10.0],
	]
	for spot in spots:
		_add_mission_infantry(spot[0] as Vector3, spot[1] as Vector3, float(spot[2]), 1.65, false)


func _spawn_reinforcement_wave() -> void:
	if _mission_finished or _reinforcement_wave >= 4:
		return
	_reinforcement_wave += 1
	if _reinforcement_wave >= 4:
		var timer := get_node_or_null("ReinforcementTimer") as Timer
		if timer != null:
			timer.stop()
	var anchors := [Vector2(-210.0, -56.0), Vector2(260.0, 40.0), Vector2(-120.0, 144.0), Vector2(250.0, 144.0)]
	var anc: Vector2 = anchors[(_reinforcement_wave - 1) % anchors.size()]
	var dry := _find_dry_spot(anc.x + randf_range(-16.0, 16.0), anc.y + randf_range(-12.0, 12.0))
	_add_mission_infantry(Vector3(dry.x, 0.0, dry.y), Vector3(1.0, 0.0, 0.2), 9.0, 1.75, false)
	_set_flash("ПІДКРІПЛЕННЯ ПРОТИВНИКА · ПІХОТА" if not MenuUI.is_english()
			else "ENEMY REINFORCEMENTS · INFANTRY")


func _spawn_special_mission(mission_id: int) -> void:
	_mission_targets_total = 0
	_mission_targets_destroyed = 0
	_kills.clear()
	_special_index = 0
	_special_hold = 0.0
	_special_zones.clear()
	_special_beacons.clear()
	_special_convoy = null
	_special_convoy_far_timer = 0.0
	_special_convoy_warned = false
	_special_convoy_stall_anchor = Vector3.ZERO
	_special_convoy_stall = 0.0
	_special_convoy_recoveries = 0
	_special_convoy_b = null
	_special_convoy_b_dest = Vector3.ZERO
	_special_convoy_b_start = Vector3.ZERO
	_special_convoy_b_stall_anchor = Vector3.ZERO
	_special_convoy_b_stall = 0.0
	_special_convoy_b_recoveries = 0
	_dawn_defense_pos = Vector3.ZERO
	_dawn_defense_beacon = null
	_reserved_ground_route.clear()
	_special_extract_active = false
	_special_extract_hold = 0.0
	_special_extract_point = _special_ground_point(50.0, -350.0)
	_special_extract_beacon = null
	_special_pickup_prop = null
	_offset_targets = false
	_intercept_wave = 0
	_intercept_timer = 0.0
	_intercept_warned = false
	_intercept_leaks = 0
	_intercept_missiles.clear()

	match mission_id:
		1:
			_add_special_zone(_special_ground_point(-210.0, -56.0), 46.0, 2.0, "РОЗВІДКА 1/3")
			_add_special_zone(_special_ground_point(300.0, -56.0), 46.0, 2.0, "РОЗВІДКА 2/3")
			_add_special_zone(_special_ground_point(250.0, 144.0), 48.0, 2.0, "РОЗВІДКА 3/3")
			_spawn_special_guards([
				_special_ground_point(-160.0, -56.0),
				_special_ground_point(240.0, -56.0),
				_special_ground_point(160.0, 144.0),
			])
		2:
			_setup_special_escort()
		3:
			_add_special_zone(_special_ground_point(260.0, 144.0), 42.0, 2.5, "ЕВАКУАЦІЯ · ПІЛОТ")
			_add_special_zone(_special_ground_point(50.0, -350.0), 50.0, 2.5, "ЕВАКУАЦІЯ · БАЗА")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
			_spawn_special_guards([
				_special_ground_point(190.0, 144.0),
				_special_ground_point(300.0, 144.0),
			])
		4:
			_add_special_zone(_special_ground_point(-290.0, -60.0), 42.0, 2.0, "ВАНТАЖ · ЗАБРАТИ")
			_add_special_zone(_special_ground_point(270.0, 40.0), 44.0, 2.0, "ВАНТАЖ · ДОСТАВИТИ")
			_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], false)
			_spawn_special_guards([
				_special_ground_point(-170.0, -60.0),
				_special_ground_point(160.0, 40.0),
			])
		5:
			_spawn_special_strike(false)
		6:
			_spawn_special_strike(true)
		7:
			_spawn_special_rear_convoy()
		8:
			_spawn_special_oreshnik(false)
		9:
			_spawn_special_oreshnik(true)
		10:
			_spawn_special_missile_intercept()
		11:
			_setup_special_dual_escort()
		12:
			_setup_special_dawn_defense()
		13:
			_setup_special_sar_landing()

	if mission_id >= 5 and mission_id <= 10:
		_special_extract_beacon = _spawn_special_beacon(_special_extract_point,
				_txt("ВИХІД · БАЗА", "EXFIL · BASE"), Color(0.35, 0.95, 0.75))
		_special_extract_beacon.visible = false
	print("[RuinsLevel] spawned Special Operation %d (%s), targets=%d" % [
		mission_id, Global.get_special_mission_name(mission_id), _mission_targets_total
	])


func _build_ruins_street_route(raw_pts: Array) -> Array[Vector3]:
	var route: Array[Vector3] = []
	for p2 in raw_pts:
		var v2: Vector2 = p2 as Vector2
		route.append(_special_ground_point(v2.x, v2.y))
	return route


func _setup_special_escort() -> void:
	# Clean paved street route (2x scaled): West EW Street -> Main Avenue -> South Service Road
	var route := _build_ruins_street_route([
		Vector2(-410.0, -60.0), Vector2(-200.0, -60.0), Vector2(50.0, -60.0),
		Vector2(50.0, 40.0), Vector2(50.0, 144.0), Vector2(290.0, 144.0),
	])
	var vehicle := VEHICLE.new()
	vehicle.kind = Vehicle.Kind.TRUCK
	vehicle.hostile = false
	vehicle.track_drone = false
	vehicle.move_speed = 14.0
	add_child(vehicle)
	vehicle.max_health = 480.0
	vehicle.health = 480.0
	vehicle.global_position = route[0] + Vector3.UP * 0.2
	vehicle.set_waypoints(route)
	vehicle.remove_from_group("combat_target")
	vehicle.add_to_group("escort_convoy")
	vehicle.destroyed.connect(_on_escort_destroyed)
	_special_convoy = vehicle
	_special_convoy_start = route[0]
	_special_convoy_dest = route[route.size() - 1]
	_spawn_special_guards([
		_special_ground_point(-170.0, -36.0),
		_special_ground_point(20.0, 24.0),
		_special_ground_point(190.0, 124.0),
	])
	_add_vehicle(Vehicle.Kind.APC, [
		_special_ground_point(290.0, 144.0),
		_special_ground_point(110.0, 144.0),
	], 6.4, true, false, 0.0, false, "btr8")


func _update_escort_mission(delta: float, drone: Drone) -> void:
	if _special_convoy == null or not is_instance_valid(_special_convoy):
		_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")
		return
	var max_leash := maxf(260.0, MAP_GROUND_SAFE * 0.95)
	var dist := drone.global_position.distance_to(_special_convoy.global_position)
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОНИ!", "STAY WITH THE CONVOY!"))
			_play_radio_callout(_txt("ТРИМАЙТЕСЬ БЛИЖЧЕ ДО КОЛОНИ", "KEEP CLOSER TO THE CONVOY"), true)
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
			return
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
		if _special_convoy_far_timer < 1.0:
			_special_convoy_warned = false
	if _special_convoy.global_position.distance_to(_special_convoy_dest) < 55.0:
		_finish_special_success()
		return
	if _special_convoy_stall_anchor == Vector3.ZERO:
		_special_convoy_stall_anchor = _special_convoy.global_position
	if _special_convoy.global_position.distance_to(_special_convoy_stall_anchor) < 0.35:
		_special_convoy_stall += delta
	else:
		_special_convoy_stall_anchor = _special_convoy.global_position
		_special_convoy_stall = 0.0
	if _special_convoy_stall >= 4.0:
		_special_convoy_stall = 0.0
		_special_convoy.call("escort_emergency_advance")


func _setup_special_dual_escort() -> void:
	_setup_special_escort()
	var route_b := _build_ruins_street_route([
		Vector2(50.0, -370.0), Vector2(50.0, -160.0), Vector2(50.0, -60.0),
		Vector2(50.0, 144.0), Vector2(-290.0, 144.0),
	])
	var vehicle_b := VEHICLE.new()
	vehicle_b.kind = Vehicle.Kind.TRUCK
	vehicle_b.hostile = false
	vehicle_b.track_drone = false
	vehicle_b.move_speed = 13.5
	add_child(vehicle_b)
	vehicle_b.max_health = 480.0
	vehicle_b.health = 480.0
	vehicle_b.global_position = route_b[0] + Vector3.UP * 0.2
	vehicle_b.set_waypoints(route_b)
	vehicle_b.remove_from_group("combat_target")
	vehicle_b.add_to_group("escort_convoy")
	vehicle_b.destroyed.connect(_on_escort_destroyed)
	_special_convoy_b = vehicle_b
	_special_convoy_b_start = route_b[0]
	_special_convoy_b_dest = route_b[route_b.size() - 1]


func _update_dual_escort_mission(delta: float, drone: Drone) -> void:
	if _special_convoy == null or not is_instance_valid(_special_convoy) \
			or _special_convoy_b == null or not is_instance_valid(_special_convoy_b):
		_special_fail("КОЛОНУ ЗНИЩЕНО — СУПРОВІД ПРОВАЛЕНО")
		return
	var max_leash := maxf(270.0, MAP_GROUND_SAFE)
	var dist := minf(drone.global_position.distance_to(_special_convoy.global_position),
			drone.global_position.distance_to(_special_convoy_b.global_position))
	if dist > max_leash:
		_special_convoy_far_timer += delta
		if _special_convoy_far_timer > 4.0 and not _special_convoy_warned:
			_special_convoy_warned = true
			_set_flash(_txt("НЕ ВІДРИВАЙТЕСЯ ВІД КОЛОН!", "STAY WITH THE CONVOYS!"))
		if _special_convoy_far_timer > 12.0:
			_special_fail("КОЛОНУ ВТРАЧЕНО — СУПРОВІД ПРОВАЛЕНО")
			return
	else:
		_special_convoy_far_timer = maxf(_special_convoy_far_timer - delta * 2.0, 0.0)
	var a_arrived := _special_convoy.global_position.distance_to(_special_convoy_dest) < 55.0
	var b_arrived := _special_convoy_b.global_position.distance_to(_special_convoy_b_dest) < 55.0
	if a_arrived and b_arrived:
		_finish_special_success()
		return
	if not a_arrived:
		if _special_convoy_stall_anchor == Vector3.ZERO:
			_special_convoy_stall_anchor = _special_convoy.global_position
		if _special_convoy.global_position.distance_to(_special_convoy_stall_anchor) < 0.35:
			_special_convoy_stall += delta
		else:
			_special_convoy_stall_anchor = _special_convoy.global_position
			_special_convoy_stall = 0.0
		if _special_convoy_stall >= 4.0:
			_special_convoy_stall = 0.0
			_special_convoy.call("escort_emergency_advance")
	if not b_arrived:
		if _special_convoy_b_stall_anchor == Vector3.ZERO:
			_special_convoy_b_stall_anchor = _special_convoy_b.global_position
		if _special_convoy_b.global_position.distance_to(_special_convoy_b_stall_anchor) < 0.35:
			_special_convoy_b_stall += delta
		else:
			_special_convoy_b_stall_anchor = _special_convoy_b.global_position
			_special_convoy_b_stall = 0.0
		if _special_convoy_b_stall >= 4.0:
			_special_convoy_b_stall = 0.0
			_special_convoy_b.call("escort_emergency_advance")


func _spawn_special_strike(ew_breach: bool) -> void:
	_add_vehicle(Vehicle.Kind.SAM, [
		Vector3(50.0, 0.0, -60.0), Vector3(340.0, 0.0, -60.0),
	], 4.8, true, true)
	_mission_targets_total += 1
	_add_vehicle(Vehicle.Kind.BMP, [
		Vector3(-350.0, 0.0, 144.0), Vector3(240.0, 0.0, 144.0),
	], 9.0, true, true)
	_mission_targets_total += 1
	_spawn_special_guards([
		_special_ground_point(160.0, -60.0),
		_special_ground_point(-150.0, 144.0),
	], false, "spetsnaz" if ew_breach else "")
	_add_aa_gun(_special_ground_point(-240.0, -60.0), false)
	if ew_breach:
		_spawn_special_guards([_special_ground_point(230.0, 144.0)], false, "spetsnaz")
		_add_aa_gun(_special_ground_point(250.0, 40.0), false)


func _spawn_special_rear_convoy() -> void:
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(-380.0, 0.0, -60.0), Vector3(50.0, 0.0, -60.0),
	], 9.0, true, true, 0.0, true, "btr8")
	_mission_targets_total += 1
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(50.0, 0.0, 40.0), Vector3(310.0, 0.0, 40.0),
	], 7.2, true, true, 0.0, true, "mtsm")
	_mission_targets_total += 1
	_add_vehicle(Vehicle.Kind.TRUCK, [
		Vector3(-330.0, 0.0, 144.0), Vector3(270.0, 0.0, 144.0),
	], 8.0, true, false, 0.0, true, "ural")
	_mission_targets_total += 1
	_spawn_special_guards([
		_special_ground_point(20.0, 24.0),
		_special_ground_point(-180.0, 144.0),
	], true, "spetsnaz")
	_add_aa_gun(_special_ground_point(190.0, -60.0), false)


func _spawn_special_oreshnik(deep_strike: bool) -> void:
	_add_vehicle(Vehicle.Kind.SAM, [
		Vector3(170.0, 0.0, 144.0), Vector3(330.0, 0.0, 144.0),
	], 3.6 if deep_strike else 3.4, true, true, 0.0, true, "oreshnik")
	_mission_targets_total += 1
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(-380.0, 0.0, -60.0), Vector3(50.0, 0.0, -60.0),
	], 9.0 if deep_strike else 8.4, true, true, 0.0, true, "btr8")
	_mission_targets_total += 1
	_add_aa_gun(_special_ground_point(-90.0, 144.0), false)
	if deep_strike:
		_add_vehicle(Vehicle.Kind.SAM, [
			Vector3(70.0, 0.0, -60.0), Vector3(330.0, 0.0, -60.0),
		], 4.6, true, true)
		_mission_targets_total += 1
		_add_vehicle(Vehicle.Kind.APC, [
			Vector3(50.0, 0.0, 40.0), Vector3(310.0, 0.0, 40.0),
		], 7.2, true, true, 0.0, true, "mtsm")
		_mission_targets_total += 1
		_spawn_special_guards([
			_special_ground_point(50.0, -60.0),
			_special_ground_point(220.0, 144.0),
		], true, "spetsnaz")
		_add_aa_gun(_special_ground_point(-250.0, -60.0), false)
	else:
		_add_vehicle(Vehicle.Kind.TRUCK, [
			Vector3(50.0, 0.0, 40.0), Vector3(310.0, 0.0, 40.0),
		], 7.2, true, false, 0.0, true, "ural")
		_mission_targets_total += 1
		_spawn_special_guards([
			_special_ground_point(130.0, 40.0),
			_special_ground_point(-160.0, -60.0),
		], false, "spetsnaz")


func _spawn_missile_wave() -> void:
	var count: int = MISSILE_WAVE_COUNTS[_intercept_wave]
	var wave_no := _intercept_wave + 1
	var edge_x := 1120.0
	var lane_half := 760.0
	var lane_step := (lane_half * 2.0) / maxf(float(count) - 1.0, 1.0)
	for i in range(count):
		var lane := randf_range(-lane_half, lane_half) if count == 1 \
				else -lane_half + lane_step * float(i) + randf_range(-16.0, 16.0)
		var goal_lane := clampf(lane + randf_range(-24.0, 24.0), -lane_half, lane_half)
		var altitude := randf_range(120.0, 145.0)
		var speed := randf_range(26.0, 35.0) * Global.get_difficulty_missile_speed_scale()
		var start := Vector3(-edge_x, 0.0, lane)
		var goal := Vector3(edge_x, 0.0, goal_lane)
		var missile := _add_vehicle(Vehicle.Kind.SHAHED, [start, goal], speed, false, false, altitude, true, "cruise_missile")
		if missile == null:
			continue
		var beacon := missile.get_node_or_null("FriendlyConvoyBeacon")
		if beacon != null:
			beacon.queue_free()
		missile.set_meta("intercept_target", true)
		_intercept_missiles.append({
			"vehicle": missile, "goal": goal, "start": start,
			"speed": speed, "spawned": _mission_time,
		})
	_intercept_wave += 1
	_set_flash(_txt("ХВИЛЯ %d — РАКЕТИ В ПОВІТРІ!" % wave_no, "WAVE %d — MISSILES AIRBORNE!" % wave_no))
	_play_alert("incoming")


func _setup_special_dawn_defense() -> void:
	_dawn_defense_pos = _special_ground_point(50.0, -290.0)
	_dawn_defense_beacon = _spawn_special_beacon(_dawn_defense_pos, "ОПОРНИЙ ПУНКТ", Color(0.95, 0.76, 0.28))
	_add_vehicle(Vehicle.Kind.BMP, [
		Vector3(50.0, 0.0, 144.0), Vector3(50.0, 0.0, -180.0),
	], 7.6, true, true)
	_mission_targets_total += 1
	_add_vehicle(Vehicle.Kind.APC, [
		Vector3(-340.0, 0.0, -60.0), Vector3(50.0, 0.0, -60.0), Vector3(50.0, 0.0, -190.0),
	], 8.0, true, true, 0.0, true, "btr8")
	_mission_targets_total += 1
	if Global.difficulty == Global.Difficulty.ACE:
		_add_vehicle(Vehicle.Kind.TANK, [
			Vector3(330.0, 0.0, -60.0), Vector3(50.0, 0.0, -60.0), Vector3(50.0, 0.0, -200.0),
		], 5.8, true, true)
		_mission_targets_total += 1
	_spawn_special_guards([
		_special_ground_point(20.0, -140.0),
		_special_ground_point(70.0, -120.0),
	], true, "spetsnaz")
	_add_aa_gun(_special_ground_point(50.0, -30.0), false)


func _setup_special_sar_landing() -> void:
	_add_special_zone(_special_ground_point(270.0, 144.0), 42.0, 2.5, "РЯТУВАЛЬНА ЗОНА · ПОСАДКА")
	_add_special_zone(_special_ground_point(50.0, -350.0), 48.0, 2.5, "БАЗА · ПОСАДКА")
	_special_pickup_prop = _spawn_special_pickup_marker(_special_zones[0]["pos"], true)
	_spawn_special_guards([
		_special_ground_point(180.0, 144.0),
		_special_ground_point(310.0, 144.0),
	], false)


func _spawn_kamikaze_drones() -> void:
	super._spawn_kamikaze_drones()
	for kz in get_tree().get_nodes_in_group("enemy_kamikaze"):
		if kz is Node3D:
			var n := kz as Node3D
			var p := n.global_position
			if p.y < 120.0:
				n.global_position = Vector3(p.x, 120.0, p.z)


func _setup_reb() -> void:
	super._setup_reb()
	if _reb != null:
		_reb.base_range_m = maxf(1600.0, MAP_FLIGHT_BOUND * 2.6)
