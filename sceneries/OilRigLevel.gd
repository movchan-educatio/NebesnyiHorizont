extends "res://sceneries/BigLevel.gd"
## Нафтова платформа — тільки фрістайл, заміняє Умань у меню.
## Географія з maps/oil_rig (49 гейтів, 5 спавнів, WaterKillZone), усе інше —
## BigLevel. Бойові спавни навмисно заглушені, як в UmanLevel.

const PbrMapGraphicsScript := preload("res://scripts/util/pbr_map_graphics.gd")
const OilRigAaaVisualsScript := preload("res://maps/oil_rig/scripts/oilrig_aaa_visuals.gd")
const MAP_SCENE := "res://maps/oil_rig/oil_rig_map.tscn"
const MapRuntimeScript = preload("res://maps/oil_rig/scripts/map_runtime.gd")
const RIG_SCALE: float = 0.35
const GATE_SHAPE_CLEAR: float = 4.5
const GATE_MESH_CLEAR: float = 3.0
const WATER_SAFETY_Y: float = 0.2
const DEFAULT_SPAWN := Vector3(0.0, 144.0, 0.0) * RIG_SCALE
const ORDERED_GATE_INDICES: Array[int] = [
	44, 13, 14, 18, 15, 16, 11, 20, 45,
	24, 25, 29, 26, 27, 22, 46,
	35, 36, 40, 37, 38, 33, 47,
	2, 3, 7, 4, 5, 0, 48,
]

static var _rig_steel_faces_cache: Array = []
static var _oilrig_sky_mat: PanoramaSkyMaterial = null

const CORVETTE_SCALE := 2.0
const PATROL_SCALE := 2.5

var _map_instance: Node3D = null
var _oilrig_materials_upgraded := false
var _patrol_boat: AnimatableBody3D
var _corvette: AnimatableBody3D
var _vessel_time := 0.0


static func clear_static_caches() -> void:
	_rig_steel_faces_cache.clear()
	_oilrig_sky_mat = null
	OilRigAaaVisualsScript.clear_static_caches()
var _sky_fill_light: DirectionalLight3D = null
var _water_zone: Area3D = null
var _rig_gates_passed: Dictionary = {}
var _rig_lap_start: float = -1.0
var _rig_best_lap: float = 0.0
var _rig_gate_triggers: Array[Area3D] = []
var _rig_ordered_indices: Array[int] = []
var _rig_gate_labels: Dictionary = {}
var _rig_next_order_pos: int = 0
var _rig_active_gate_idx: int = -1
var _rig_markers_root: Node3D = null
var _rig_spawn_xform: Transform3D = Transform3D(Basis.IDENTITY, DEFAULT_SPAWN)
var _rig_has_spawn: bool = false
var _rig_active_torus: MeshInstance3D = null
var _rig_active_mat: StandardMaterial3D = null
var _rig_active_face_mat: StandardMaterial3D = null
var _rig_active_halo: MeshInstance3D = null
var _rig_active_halo_mat: StandardMaterial3D = null
var _rig_next_torus: MeshInstance3D = null
var _rig_pulse: float = 0.0
var _rig_route_refresh_seq: int = 0
var _rig_static_mat_synced: bool = false
var _rig_water_cooldown: float = 0.0


func _map_path() -> String:
	return MAP_SCENE


func _apply_map_materials(_node: Node) -> void:
	pass


func _scatter_legacy_map(_instance: Node3D) -> void:
	pass


func _ready() -> void:
	MAP_GROUND_SAFE = 1050.0
	MAP_FLIGHT_BOUND = 1200.0
	MAP_AIR_SAFE = 1120.0
	_ground_y = 0.0
	set_meta("disable_procedural_grass", true)
	skip_material_upgrade = true
	super._ready()


func _on_map_instance_before_add(instance: Node) -> void:
	if instance == null:
		return
	instance.set_meta("hosted_by_oilrig_level", true)
	for cam in instance.find_children("FPVCamera", "Camera3D", true, false):
		var c := cam as Camera3D
		c.current = false
		c.set_process(false)
		c.set_process_unhandled_input(false)
	for we in instance.find_children("WorldEnvironment", "WorldEnvironment", true, false):
		(we as WorldEnvironment).environment = null
	for light in instance.find_children("Sun", "DirectionalLight3D", true, false):
		(light as DirectionalLight3D).visible = false


func _load_map_async() -> void:
	var en := MenuUI.is_english()
	await super._load_map_async()
	var root := get_node_or_null("MapRoot")
	if root != null:
		for c in root.get_children():
			if c is Node3D and c.name == "OilRigMap":
				_map_instance = c
				break
	if _map_instance != null:
		_map_instance.scale = Vector3.ONE * RIG_SCALE
		_map_instance.position = Vector3.ZERO
		var ocean := _map_instance.find_child("Ocean", true, false) as Node3D
		if ocean != null:
			ocean.scale = Vector3(4.5, 1.0, 4.5) / RIG_SCALE
	_neutralize_map_extras()
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	await _yield_load_frame(56.0,
			"OFFSHORE SATELLITES & VESSELS…" if en else "МОРСЬКІ ПЛАТФОРМИ Й СУДНА…")
	_build_expanded_offshore_ring()
	await _yield_load_frame(63.0,
			"PLATFORM ATLAS MATERIALS…" if en else "МАТЕРІАЛИ ПЛАТФОРМИ…")
	_attach_atlas_materials()
	_nudge_clear_hangar_gates()
	await _yield_load_frame(70.0,
			"STEEL COLLIDERS & LODS…" if en else "СТАЛЕВІ КОЛІЗІЇ Й LOD…")
	await _build_steel_colliders_async()
	_setup_oilrig_lods_and_occluders()
	_connect_water_kill()
	_setup_oilrig_gate_triggers()
	await _yield_load_frame(76.0,
			"DECK PROPS & BUOYS…" if en else "ОБЛАДНАННЯ ПАЛУБИ…")
	get_tree().paused = false
	await get_tree().physics_frame
	await _build_oilrig_cc0_deck_props_async()
	await _yield_load_frame(80.0,
			"NORTH SEA OPTICS & PROBES…" if en else "ОПТИКА МОРЯ Й ВІДБИТТЯ…")
	var sun_async := get_node_or_null("Sun") as DirectionalLight3D
	OilRigAaaVisualsScript.build_oilrig_aaa_pass(
			self,
			_map_instance,
			sun_async,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	OilRigAaaVisualsScript.sync_to_sun_and_quality(
			self,
			_map_instance,
			sun_async,
			_weather,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	await _yield_load_frame(82.0,
			"FINALIZING RIG…" if en else "ФІНАЛІЗАЦІЯ ПЛАТФОРМИ…")


func _load_map() -> void:
	super._load_map()
	var root := get_node_or_null("MapRoot")
	if root != null:
		for c in root.get_children():
			if c is Node3D and c.name == "OilRigMap":
				_map_instance = c
				break
	if _map_instance != null:
		_map_instance.scale = Vector3.ONE * RIG_SCALE
		_map_instance.position = Vector3.ZERO
		var ocean := _map_instance.find_child("Ocean", true, false) as Node3D
		if ocean != null:
			ocean.scale = Vector3(4.5, 1.0, 4.5) / RIG_SCALE
	_neutralize_map_extras()
	# BigLevel's fallback ground plane (3600x3600, brown) is far below a 400 m
	# offshore deck and was rendering over/through the authored ocean shader.
	var fallback_ground := get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
	if fallback_ground != null:
		fallback_ground.visible = false
	_build_expanded_offshore_ring()
	_attach_atlas_materials()
	_nudge_clear_hangar_gates()
	_build_steel_colliders()
	call_deferred("_build_oilrig_cc0_deck_props")
	_setup_oilrig_lods_and_occluders()
	_connect_water_kill()
	_setup_oilrig_gate_triggers()
	var sun_sync := get_node_or_null("Sun") as DirectionalLight3D
	OilRigAaaVisualsScript.build_oilrig_aaa_pass(
			self,
			_map_instance,
			sun_sync,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())
	OilRigAaaVisualsScript.sync_to_sun_and_quality(
			self,
			_map_instance,
			sun_sync,
			_weather,
			QualityManager.get_active_level(),
			QualityManager.is_eco_mode())


func _build_expanded_offshore_ring() -> void:
	if _map_instance == null:
		return
	if _map_instance.get_node_or_null("ExpandedOffshoreRing") != null:
		return
	var ring := Node3D.new()
	ring.name = "ExpandedOffshoreRing"
	_map_instance.add_child(ring)
	# Keep both ships outside the scaled rig, its static collision bake and
	# its atlas overrides, scaled to realistic offshore proportions with solid
	# AnimatableBody3D landing/hull colliders updated in _physics_process.
	_patrol_boat = _add_scenic_ship(preload("res://Assets/vehicles/fleet_patrol.glb"), "OffshorePatrol", 780.0, PATROL_SCALE)
	_corvette = _add_scenic_ship(preload("res://Assets/vehicles/fleet_corvette.glb"), "OffshoreCorvette", 1200.0, CORVETTE_SCALE)
	_update_scenic_ships(0.0)
	var glbs := {
		"core": load("res://maps/oil_rig/assets/platform_core.glb") as PackedScene,
		"helipad": load("res://maps/oil_rig/assets/helipad.glb") as PackedScene,
		"crane": load("res://maps/oil_rig/assets/crane.glb") as PackedScene,
		"derrick": load("res://maps/oil_rig/assets/derrick.glb") as PackedScene,
		"tanker": load("res://maps/oil_rig/assets/tanker.glb") as PackedScene,
	}
	var platforms := [
		[Vector3(760.0, 0.0, -540.0), 0.35, true],
		[Vector3(-820.0, 0.0, -480.0), -0.45, false],
		[Vector3(680.0, 0.0, 720.0), 1.20, false],
		[Vector3(-740.0, 0.0, 680.0), -1.10, true],
	]
	for pi in range(platforms.size()):
		var spec: Array = platforms[pi]
		var world_p: Vector3 = spec[0]
		var yaw := float(spec[1])
		var with_derrick := bool(spec[2])
		var plat := Node3D.new()
		plat.name = "SatelliteRig_%d" % pi
		plat.position = world_p / RIG_SCALE
		plat.rotation.y = yaw
		# Match authored platform_core.glb aspect ratio (Y = 3.2 * XZ) so satellite rigs
		# have authentic monumental offshore proportions & deck heights matching Platform_core_32..37!
		var s_xz := 1.45 if with_derrick else 1.32
		plat.scale = Vector3(s_xz, s_xz * 3.2, s_xz)
		ring.add_child(plat)
		# Authored GLB module local offsets (verified from oil_rig_map.tscn):
		# helipad sits at y=0.0 (deck built into mesh), derrick & crane sit flush on deck y=38.0!
		var sub_specs: Array = [
			["core", Vector3.ZERO, 0.0],
			["helipad", Vector3(82.0, 0.0, 20.0), 0.0],
			["crane", Vector3(38.0, 38.0, -46.0), -0.8],
		]
		if with_derrick:
			sub_specs.append(["derrick", Vector3(-32.0, 38.0, -28.0), 0.0])
		for pair in sub_specs:
			var ps: PackedScene = glbs.get(pair[0])
			if ps == null:
				continue
			var inst := ps.instantiate() as Node3D
			if inst == null:
				continue
			inst.position = pair[1]
			inst.rotation.y = float(pair[2])
			plat.add_child(inst)
			for mi_n in inst.find_children("*", "MeshInstance3D", true, false):
				var mi := mi_n as MeshInstance3D
				if mi != null:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 2600.0
					mi.visibility_range_end_margin = 160.0

	var tankers := [
		[Vector3(0.0, 0.0, -980.0), 0.18],
		[Vector3(1020.0, 0.0, 140.0), 1.42],
		[Vector3(-960.0, 0.0, -180.0), -1.25],
	]
	var tanker_ps: PackedScene = glbs.get("tanker")
	if tanker_ps != null:
		for ti in range(tankers.size()):
			var tp: Array = tankers[ti]
			var ship := tanker_ps.instantiate() as Node3D
			if ship == null:
				continue
			ship.name = "OffshoreTanker_%d" % ti
			ship.position = (tp[0] as Vector3) / RIG_SCALE
			ship.rotation.y = float(tp[1])
			ship.scale = Vector3(1.15, 1.15 * 3.2, 1.15)
			ring.add_child(ship)
			for mi_n in ship.find_children("*", "MeshInstance3D", true, false):
				var mi := mi_n as MeshInstance3D
				if mi != null:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 2600.0
					mi.visibility_range_end_margin = 160.0


func _add_scenic_ship(scene: PackedScene, ship_name: String, distance: float,
		ship_scale: float = 1.0) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = ship_name
	body.sync_to_physics = true
	body.collision_layer = 1
	body.collision_mask = 1
	body.set_meta("no_batch", true)
	add_child(body)

	var visual := scene.instantiate() as Node3D
	visual.name = "Visual"
	visual.scale = Vector3.ONE * ship_scale
	visual.set_meta("no_batch", true)
	body.add_child(visual)

	# Build unit-scale solid mesh collision on the AnimatableBody3D so the drone
	# collides cleanly with hull/superstructure and can land stably on deck/helipad.
	var hull_faces := PackedVector3Array()
	var total_aabb := AABB()
	var has_aabb := false
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		part.set_meta("no_batch", true)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = distance
		part.visibility_range_end_margin = 48.0
		part.lod_bias = 0.55
		if part.mesh == null:
			continue
		var rel_xf := Transform3D.IDENTITY
		var cur: Node = part
		while cur != null and cur != body:
			if cur is Node3D:
				rel_xf = (cur as Node3D).transform * rel_xf
			cur = cur.get_parent()
		var faces := part.mesh.get_faces()
		if faces.size() >= 3:
			var base_idx := hull_faces.size()
			hull_faces.resize(base_idx + faces.size())
			for fi in range(faces.size()):
				hull_faces[base_idx + fi] = rel_xf * faces[fi]
		var pb := rel_xf * part.mesh.get_aabb()
		total_aabb = pb if not has_aabb else total_aabb.merge(pb)
		has_aabb = true

	if hull_faces.size() >= 3:
		var tri := ConcavePolygonShape3D.new()
		tri.backface_collision = true
		tri.set_faces(hull_faces)
		var cs := CollisionShape3D.new()
		cs.name = "HullTrimeshCol"
		cs.shape = tri
		body.add_child(cs)
	# Reinforce the flat main deck / aft helipad with a thick solid BoxShape3D
	# slightly recessed beneath the top deck plates so a resting or hard-landing
	# micro drone never tunnels through thin trimesh triangles on a moving deck.
	if has_aabb:
		var hull_box := BoxShape3D.new()
		var deck_y := total_aabb.position.y + total_aabb.size.y * (0.285 if ship_name == "OffshoreCorvette" else 0.36)
		var hull_h := maxf(2.0, deck_y - total_aabb.position.y)
		hull_box.size = Vector3(total_aabb.size.x * 0.84, hull_h, total_aabb.size.z * 0.86)
		var hcs := CollisionShape3D.new()
		hcs.name = "HullDeckSolidCol"
		hcs.shape = hull_box
		hcs.position = Vector3(
			total_aabb.get_center().x,
			total_aabb.position.y + hull_h * 0.5,
			total_aabb.get_center().z
		)
		body.add_child(hcs)
	return body


func _update_scenic_ships(delta: float) -> void:
	if _corvette == null or _patrol_boat == null:
		return
	_vessel_time += delta
	var t := _vessel_time
	# Corvette (~126 m x 21 m): cruises steadily along the 103 m wide open South
	# channel right under Skybridge_27 (>40 m clear of platform legs on both sides
	# and >30 m clear of Tanker_31) so pilots can fly around and land on its helipad.
	var ca := t * 0.036
	var corv_pos := Vector3(
		6.0 * sin(ca * 0.7),
		0.10 * sin(t * 0.95),
		162.0 + 46.0 * sin(ca)
	)
	var corv_rot := Vector3(
		0.004 * sin(t * 0.85),
		PI + 0.05 * cos(ca * 0.7),
		0.010 * sin(t * 0.72)
	)
	_corvette.transform = Transform3D(Basis.from_euler(corv_rot), corv_pos)

	# Patrol cutter (~40 m x 10.4 m): full 360-degree patrol loop in the 104 m wide
	# East open channel (x in [100..230], z in [-16..+16], >16 m clear of all legs
	# and >60 m clear of Tanker_31 on every degree of its orbit).
	var b := t * 0.095
	var p_pos := Vector3(
		168.0 + 62.0 * sin(b),
		0.08 * sin(t * 1.65),
		15.0 * cos(b)
	)
	var vx := 62.0 * cos(b)
	var vz := -15.0 * sin(b)
	var p_rot := Vector3(
		0.008 * sin(t * 1.45),
		atan2(vx, vz),
		0.018 * sin(t * 1.18)
	)
	_patrol_boat.transform = Transform3D(Basis.from_euler(p_rot), p_pos)


func _nudge_clear_hangar_gates() -> void:
	if _map_instance == null:
		return
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null:
		return
	# At RIG_SCALE = 0.35, the 4 outer hangar gates sit too close to the bay floor/wall
	# (-10m sweep clips the deck); nudge them outward along their exit normal before
	# VisibleGateRings populates so meshes, triggers and sweeps align cleanly.
	for idx in [5, 16, 27, 38]:
		var m := gates_node.get_node_or_null("Gate_%02d" % idx) as Marker3D
		if m != null:
			var nrm := m.transform.basis.y.normalized()
			m.position += nrm * (8.0 / RIG_SCALE)
	# The 4 derrick_dive gates are authored at the exact (X, Z) axis of the
	# green derrick lattice towers (local_y 364.8..1036.8), embedding the ring
	# rim inside steel beams. Offset them laterally toward each platform's open
	# center (+60, -80, +60 in map-local units -> >20 m clear of the mast,
	# >15 m outside the ring rim, world_y = 261 m) before VisibleGateRings and
	# triggers populate.
	for idx in [0, 11, 22, 33]:
		var m := gates_node.get_node_or_null("Gate_%02d" % idx) as Marker3D
		if m != null:
			m.position += Vector3(60.0, -80.0, 60.0)


func _neutralize_map_extras() -> void:
	if _map_instance == null:
		return
	for cam in _map_instance.find_children("FPVCamera", "Camera3D", true, false):
		var camera := cam as Camera3D
		camera.current = false
		camera.set_process(false)
	for we in _map_instance.find_children("WorldEnvironment", "WorldEnvironment", true, false):
		(we as WorldEnvironment).environment = null
	for light in _map_instance.find_children("Sun", "DirectionalLight3D", true, false):
		(light as DirectionalLight3D).visible = false


## Вихідна сцена НЕ активує oil_rig_materials.gd (скрипт є, але не підвішений),
## тому GLB-модулі імпортуються без текстур і виглядають білими. Підвішуємо
## відновлювач атласних матеріалів інакше карта пересвічена й без деталей.
func _attach_atlas_materials() -> void:
	if _map_instance == null:
		return
	var is_low := (QualityManager.get_active_level() == QualityManager.Level.LOW) or QualityManager.is_eco_mode()
	var applied := OilRigAaaVisualsScript.apply_pbr_materials(_map_instance, is_low)
	OilRigAaaVisualsScript.upgrade_ocean(_map_instance, get_node_or_null("Sun") as DirectionalLight3D, _weather, is_low)
	print("[OILRIG] PBR steel & atlas materials applied to %d surfaces" % applied)


## Світло BigLevel розраховане на ліси/цехи — для морської платформи воно
## спалює білі металеві палуби. Мʼякший контраст, AgX і холодне небо Північного моря.
func _tune_map_environment() -> void:
	super._tune_map_environment()
	var qlevel := QualityManager.get_active_level()
	var eco := QualityManager.is_eco_mode()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if we != null and we.environment != null:
		var env := we.environment
		QualityManagerScript.apply_daylight_preset(env, sun)
		if not _oilrig_materials_upgraded:
			_oilrig_materials_upgraded = true
			MaterialUpgrader.upgrade(self, "oilrig")
		preload("res://scripts/util/map_ambience_player.gd").attach(self, "oilrig", -9.5)
		if get_node_or_null("LivingWorld") == null:
			var _lw := LivingWorld.new()
			_lw.name = "LivingWorld"
			add_child(_lw)
			_lw.setup("oilrig", get_node_or_null("Drone") as Node3D, qlevel, 0.0)
		if _oilrig_sky_mat == null:
			var pano := PanoramaSkyMaterial.new()
			var cc0_sky_path := "res://Assets/cc0_textures/kloofendal_48d_partly_cloudy_puresky.jpg"
			var sky_tex := load(cc0_sky_path) as Texture2D if ResourceLoader.exists(cc0_sky_path) \
					else load("res://maps/oil_rig/textures/kloofendal_sky.png") as Texture2D
			pano.panorama = sky_tex
			pano.filter = true
			_oilrig_sky_mat = pano
		if env.sky == null:
			var sky := Sky.new()
			sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			env.sky = sky
		env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky.sky_material = _oilrig_sky_mat
		PbrMapGraphicsScript.apply_ios_pc_grade(env, sun, "oilrig")
		_apply_oilrig_north_sea_grade(env, qlevel, eco)
	if sun != null:
		sun.rotation_degrees = Vector3(-24.5, 128.0, 0.0)
		sun.light_energy = 2.45
		sun.light_color = Color(1.0, 0.92, 0.80)
		sun.light_volumetric_fog_energy = 0.0
		if not OS.has_environment("QA_NO_SHADOW"):
			if qlevel == QualityManager.Level.LOW or eco or QualityManager.is_mobile_renderer():
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 115.0 if (qlevel == QualityManager.Level.LOW or eco) else 145.0
				sun.directional_shadow_split_1 = 0.26
				sun.directional_shadow_fade_start = 0.84
				sun.directional_shadow_blend_splits = false
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 280.0 if qlevel == QualityManager.Level.HIGH else 240.0
				sun.directional_shadow_split_1 = 0.11
				sun.directional_shadow_split_2 = 0.30
				sun.directional_shadow_split_3 = 0.60
				sun.directional_shadow_fade_start = 0.86
				sun.directional_shadow_blend_splits = true
			sun.shadow_bias = 0.11
			sun.shadow_normal_bias = 1.65
			sun.shadow_blur = 0.95
		if we != null and we.environment != null:
			QualityManagerScript.align_sky_to_sun(we.environment, sun)
	var old_fill := get_node_or_null("FillLight") as DirectionalLight3D
	if old_fill != null:
		old_fill.queue_free()

	var fill := get_node_or_null("OilRigSkyFill") as DirectionalLight3D
	if fill == null:
		fill = DirectionalLight3D.new()
		fill.name = "OilRigSkyFill"
		add_child(fill)
	_sky_fill_light = fill
	fill.shadow_enabled = false
	fill.directional_shadow_max_distance = 0.0
	fill.rotation_degrees = Vector3(-42.0, (sun.rotation_degrees.y if sun != null else 128.0) + 180.0, 0.0)
	fill.light_color = Color(0.46, 0.66, 0.90)
	fill.light_energy = 0.42
	fill.light_specular = 0.14
	fill.light_volumetric_fog_energy = 0.0

	if _map_instance != null:
		OilRigAaaVisualsScript.sync_to_sun_and_quality(self, _map_instance, sun, _weather, qlevel, eco)


func _apply_oilrig_north_sea_grade(env: Environment, qlevel: int, eco: bool) -> void:
	if env == null:
		return
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.88
	env.background_color = Color(0.38, 0.54, 0.70, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.68
	env.ambient_light_color = Color(0.44, 0.58, 0.74)
	# Lift shaded cross-braces without brightening the sea or sky.
	env.ambient_light_energy = 0.76 if _weather != 3 else 0.64
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.98
	env.tonemap_white = 6.2
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.11
	env.adjustment_saturation = 1.06
	env.adjustment_color_correction = OilRigAaaVisualsScript.get_north_sea_agx_lut()
	var allow_glow := (qlevel >= QualityManagerScript.Level.MEDIUM) and (not eco) \
			and not OS.has_environment("QA_NO_GLOW")
	QualityManagerScript.apply_selective_glow(env, allow_glow)
	if allow_glow:
		env.glow_hdr_threshold = 1.58
		env.glow_intensity = 0.42
	# Hard Rule 1: keep all Forward+/heavy screen-space passes strictly disabled on iOS Mobile.
	env.fog_height_density = 0.0
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.ssil_enabled = false
	env.ssao_enabled = false
	if _weather != 3:
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 0.00028
		env.fog_light_color = Color(0.46, 0.59, 0.72)
		env.fog_light_energy = 0.95
		env.fog_sun_scatter = 0.30
		env.fog_aerial_perspective = 0.52
		env.fog_sky_affect = 0.16
	if _is_mobile_runtime() and _weather == 0:
		preload("res://scripts/util/mobile_daylight.gd").apply(env, "OilRig")


func _apply_weather() -> void:
	super._apply_weather()
	var qlevel := QualityManager.get_active_level()
	var eco := QualityManager.is_eco_mode()
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if _weather == 0 and we != null and we.environment != null:
		_apply_oilrig_north_sea_grade(we.environment, qlevel, eco)
	if _sky_fill_light != null and is_instance_valid(_sky_fill_light):
		match _weather:
			1:
				_sky_fill_light.light_color = Color(0.50, 0.62, 0.78)
				_sky_fill_light.light_energy = 0.34
			2:
				_sky_fill_light.light_color = Color(0.36, 0.48, 0.68)
				_sky_fill_light.light_energy = 0.24
			3:
				_sky_fill_light.light_color = Color(0.24, 0.38, 0.66)
				_sky_fill_light.light_energy = 0.22
			_:
				_sky_fill_light.light_color = Color(0.46, 0.66, 0.90)
				_sky_fill_light.light_energy = 0.42
	if _map_instance != null:
		OilRigAaaVisualsScript.sync_to_sun_and_quality(self, _map_instance, sun, _weather, qlevel, eco)


func _exit_tree() -> void:
	_sky_fill_light = null
	_map_instance = null
	super._exit_tree()


func _scan_oilrig_deck_row(space: PhysicsDirectSpaceState3D, x: float,
		gates: Array[Vector3], spawn_pt: Vector3, hits: Array[Vector3]) -> void:
	var z := -176.0
	while z <= 176.0:
		var rq := PhysicsRayQueryParameters3D.create(Vector3(x, 260.0, z), Vector3(x, 2.0, z))
		rq.collision_mask = 1
		var hit := space.intersect_ray(rq)
		if not hit.is_empty():
			var nrm := hit["normal"] as Vector3
			var pos := hit["position"] as Vector3
			if nrm.y > 0.94 and pos.y >= 16.0 and pos.distance_to(spawn_pt) > 14.0:
				var gate_ok := true
				for gp in gates:
					if pos.distance_to(gp) <= 16.5:
						gate_ok = false
						break
				if gate_ok:
					# Confirm generous clear flat deck pad (1.6m radius) so props never overhang ledges or clip railings!
					var flat_ok := true
					for off in [Vector2(1.6, 0.0), Vector2(-1.6, 0.0), Vector2(0.0, 1.6), Vector2(0.0, -1.6)]:
						var srq := PhysicsRayQueryParameters3D.create(
							Vector3(pos.x + off.x, pos.y + 1.8, pos.z + off.y),
							Vector3(pos.x + off.x, pos.y - 1.8, pos.z + off.y))
						srq.collision_mask = 1
						var shit := space.intersect_ray(srq)
						if shit.is_empty() or absf((shit["position"] as Vector3).y - pos.y) > 0.05:
							flat_ok = false
							break
					if flat_ok:
						hits.append(pos)
		z += 16.0


func _build_oilrig_cc0_deck_props_async() -> void:
	if _map_instance == null or not is_instance_valid(_map_instance):
		return
	if get_node_or_null("OilRigCC0DeckProps") != null:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		await get_tree().physics_frame
		if not is_instance_valid(self) or not is_instance_valid(_map_instance):
			return
		space = get_world_3d().direct_space_state
	if space == null:
		return
	var to_level := global_transform.affine_inverse()
	var gates := _rig_gate_level_positions(to_level)
	var spawn_pt := _rig_spawn_xform.origin
	var hits: Array[Vector3] = []
	var x := -176.0
	var is_mob := (OS.get_name() in ["iOS", "Android"]) or OS.has_feature("mobile") or OS.has_environment("QA_SIMULATE_IOS")
	var step_x := 24.0 if is_mob else 16.0
	while x <= 176.0:
		_scan_oilrig_deck_row(space, x, gates, spawn_pt, hits)
		await _maybe_yield_load(-1.0, "", 36.0)
		if not is_instance_valid(self) or not is_instance_valid(_map_instance):
			return
		x += step_x
	if hits.is_empty():
		return
	_spawn_oilrig_cc0_deck_batches(hits)


func _build_oilrig_cc0_deck_props(retry: int = 0) -> void:
	if _map_instance == null or not is_instance_valid(_map_instance):
		return
	if get_node_or_null("OilRigCC0DeckProps") != null:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		if retry < 3:
			call_deferred("_build_oilrig_cc0_deck_props", retry + 1)
		return
	var to_level := global_transform.affine_inverse()
	var gates := _rig_gate_level_positions(to_level)
	var spawn_pt := _rig_spawn_xform.origin
	var hits: Array[Vector3] = []
	var x := -176.0
	while x <= 176.0:
		_scan_oilrig_deck_row(space, x, gates, spawn_pt, hits)
		x += 16.0
	if hits.is_empty():
		if retry < 3:
			call_deferred("_build_oilrig_cc0_deck_props", retry + 1)
		return
	_spawn_oilrig_cc0_deck_batches(hits)


func _spawn_oilrig_cc0_deck_batches(hits: Array[Vector3]) -> void:
	if get_node_or_null("OilRigCC0DeckProps") != null:
		return
	var deck_root := Node3D.new()
	deck_root.name = "OilRigCC0DeckProps"
	add_child(deck_root)
	var deck_pool := [
		["barrel_01", 1.15],
		["barrel_02", 1.15],
		["wooden_crate_02", 1.15],
		["portable_generator", 1.15],
		["propane_tank", 1.25],
		["exterior_aircon_unit", 1.15],
		["industrial_storage_cart", 1.05],
		["modular_industrial_pipes_01", 1.05],
		["lifebuoy", 1.25],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 773190
	# Deduplicate and enforce minimum 11.5m deck clearance so props sit neatly in tidy industrial
	# bays without overlapping each other or causing chaotic deck clutter!
	var order: Array[int] = []
	order.resize(hits.size())
	for hi in range(hits.size()):
		order[hi] = hi
	for hi in range(order.size() - 1, 0, -1):
		var swap_i := rng.randi() % (hi + 1)
		var tmp := order[hi]
		order[hi] = order[swap_i]
		order[swap_i] = tmp

	var placed_pts: Array[Vector3] = []
	var batches: Dictionary = {}
	var placed_total := 0
	for oi in order:
		if placed_total >= 38:
			break
		var pos := hits[oi]
		var too_close := false
		for prev in placed_pts:
			if pos.distance_squared_to(prev) < 11.5 * 11.5:
				too_close = true
				break
		if too_close:
			continue
		var spec: Array = deck_pool[placed_total % deck_pool.size()]
		var pid := String(spec[0])
		if not CC0PropLibrary.has_prop(pid):
			continue
		var sc := float(spec[1])
		# Align neatly to 90-degree industrial deck grid with subtle lived-in jitter.
		var yaw := float(rng.randi() % 4) * (PI * 0.5) + rng.randf_range(-0.07, 0.07)
		if not batches.has(pid):
			var arr: Array[Transform3D] = []
			batches[pid] = arr
		var py := pos.y + CC0PropLibrary.get_ground_y_offset(pid, sc) - 0.02
		(batches[pid] as Array[Transform3D]).append(
			Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(pos.x, py, pos.z)))
		placed_pts.append(pos)
		placed_total += 1
	for pid in batches.keys():
		var p_str := String(pid)
		CC0PropLibrary.spawn_multimesh(deck_root, "OilRigDeck_" + p_str, p_str,
				batches[pid], 420.0, false)
		if p_str != "lifebuoy":
			CC0PropLibrary.add_multimesh_colliders(deck_root, "OilRigDeck_" + p_str + "_Col", p_str, batches[pid])

	if CC0PropLibrary.has_prop("ocean_buoy"):
		var buoy_xfs: Array[Transform3D] = []
		for bi in range(16):
			var ang := TAU * float(bi) / 16.0
			var rad := 260.0 + float(bi % 3) * 35.0
			buoy_xfs.append(Transform3D(Basis(Vector3.UP, ang).scaled(Vector3.ONE * 1.4),
					Vector3(cos(ang) * rad, -0.15, sin(ang) * rad)))
		CC0PropLibrary.spawn_multimesh(deck_root, "OilRigOceanBuoys", "ocean_buoy",
				buoy_xfs, 680.0, false)
	print("[OILRIG] CC0 deck props placed: %d hits -> %d batches" % [hits.size(), batches.size()])


func _connect_water_kill() -> void:
	if _map_instance == null:
		return
	_water_zone = _map_instance.find_child("WaterKillZone", true, false) as Area3D
	if _water_zone != null:
		for ch in _water_zone.get_children():
			if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
				var bs := (ch as CollisionShape3D).shape as BoxShape3D
				bs.size = Vector3(16000.0, bs.size.y, 16000.0)
		if not _water_zone.body_entered.is_connected(_on_oilrig_water_body):
			_water_zone.body_entered.connect(_on_oilrig_water_body)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if is_level_ready:
		_update_scenic_ships(delta)
	if is_operator_launch_active():
		return
	# Safety net independent of the scaled WaterKillZone Area3D.
	_rig_water_cooldown = maxf(_rig_water_cooldown - delta, 0.0)
	if _rig_water_cooldown > 0.0:
		return
	var d := get_node_or_null("Drone") as Drone
	if d != null and is_instance_valid(d) and not d.freeze \
			and d.global_position.y <= WATER_SAFETY_Y:
		_rig_water_cooldown = 2.0
		request_respawn()


func _on_oilrig_water_body(body: Node3D) -> void:
	if is_operator_launch_active():
		return
	if body != null and (body == get_node_or_null("Drone") or body.is_in_group("drone")):
		request_respawn()


func _authored_freestyle_waypoints() -> Array:
	var out: Array = []
	if _map_instance != null:
		var gates := _map_instance.find_child("FPVGates", true, false)
		if gates != null:
			var markers := gates.get_children()
			var step: int = maxi(1, markers.size() / 16)
			for i in range(0, markers.size(), step):
				var m = markers[i]
				if m is Node3D:
					out.append((m as Node3D).global_position)
			if out.size() >= 8:
				return out
	return [
		Vector3(-120, 177, -80), Vector3(0, 182, -180), Vector3(180, 177, -60),
		Vector3(240, 182, 120), Vector3(40, 187, 200), Vector3(-160, 182, 140),
		Vector3(-280, 177, 0), Vector3(-80, 179, -200),
	]


func _find_ground_y(_x: float, _z: float) -> float:
	return 0.0


func _map_water_level() -> float:
	return 0.0


func _is_ground_spot_clear(x: float, z: float) -> bool:
	return absf(x) <= MAP_GROUND_SAFE and absf(z) <= MAP_GROUND_SAFE


func _special_ground_point(x: float, z: float) -> Vector3:
	return Vector3(clampf(x, -MAP_GROUND_SAFE, MAP_GROUND_SAFE), 0.0,
			clampf(z, -MAP_GROUND_SAFE, MAP_GROUND_SAFE))


func _find_oilrig_spawn() -> Vector3:
	return _find_oilrig_spawn_transform().origin


func _find_oilrig_spawn_transform() -> Transform3D:
	if _rig_has_spawn:
		return _rig_spawn_xform
	if _map_instance != null:
		var points := _map_instance.find_child("SpawnPoints", true, false)
		if points != null:
			var marker := points.get_node_or_null("Spawn_Tanker") as Node3D
			if marker == null:
				marker = points.get_node_or_null("Spawn_Helipad_P1") as Node3D
			if marker == null and points.get_child_count() > 0:
				marker = points.get_child(0) as Node3D
			if marker != null:
				var basis_xform := marker.global_transform.basis.orthonormalized()
				var gates_node := _map_instance.get_node_or_null("FPVGates")
				if gates_node != null and not ORDERED_GATE_INDICES.is_empty():
					var gate0 := gates_node.get_node_or_null("Gate_%02d" % ORDERED_GATE_INDICES[0]) as Node3D
					if gate0 != null:
						var flat_dir := gate0.global_position - marker.global_position
						flat_dir.y = 0.0
						if flat_dir.length_squared() > 0.25:
							basis_xform = Basis.looking_at(flat_dir.normalized(), Vector3.UP)
				_rig_spawn_xform = Transform3D(basis_xform, marker.global_position)
				_rig_has_spawn = true
				return _rig_spawn_xform
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		return Transform3D(respawn.global_transform.basis.orthonormalized(), respawn.global_position)
	return Transform3D(Basis.IDENTITY, DEFAULT_SPAWN)


func _place_drone_over_ground() -> void:
	var d := get_node_or_null("Drone")
	if d == null:
		return
	var sp := _find_oilrig_spawn_transform()
	var pos := sp.origin + Vector3(0.0, 2.0, 0.0)
	var spawn_xform := Transform3D(sp.basis, pos)
	var respawn := get_node_or_null("Respawn") as Node3D
	if respawn != null:
		respawn.global_transform = spawn_xform
	d.global_transform = spawn_xform
	_drone_prev_pos = d.global_position
	_drone_last_speed = 0.0
	_drone_peak_speed = 0.0
	d.set("linear_velocity", Vector3.ZERO)
	d.set("angular_velocity", Vector3.ZERO)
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
	call_deferred("_refresh_oilrig_route_after_sync")


# --- фрістайл-карта: жодних місій, техніки, піхоти чи руйнованих цілей. ---
## The source map removed all visual neon rings — FPVGates are invisible
## Marker3D only.  BigLevel would otherwise spawn a 24-ring cyan course that
## does not exist in the authored scene, so keep this empty.
func _build_frontline_props() -> void:
	pass


func _spawn_training_rings() -> void:
	pass


func _update_course_route_guide() -> void:
	pass


func _refresh_route_after_physics() -> void:
	pass


func _setup_oilrig_gate_triggers() -> void:
	for old in _rig_gate_triggers:
		if is_instance_valid(old):
			old.queue_free()
	_rig_gate_triggers.clear()
	_rig_gates_passed.clear()
	_rig_ordered_indices.clear()
	_rig_gate_labels.clear()
	_rig_next_order_pos = 0
	_rig_active_gate_idx = -1
	_rig_lap_start = -1.0
	if _rig_markers_root != null and is_instance_valid(_rig_markers_root):
		_rig_markers_root.queue_free()
		_rig_markers_root = null
		_route_guide = null
	_rig_active_torus = null
	_rig_active_mat = null
	_rig_active_face_mat = null
	_rig_active_halo = null
	_rig_active_halo_mat = null
	_rig_next_torus = null
	_rig_static_mat_synced = false
	if _triggers == null or _map_instance == null:
		return
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null:
		return
	_build_ordered_rig_course(gates_node)
	_rig_markers_root = Node3D.new()
	_rig_markers_root.name = "RigGateMarkers"
	add_child(_rig_markers_root)
	var total := _rig_ordered_indices.size()
	for ord_i in range(total):
		var idx: int = _rig_ordered_indices[ord_i]
		var marker := gates_node.get_node_or_null("Gate_%02d" % idx) as Marker3D
		if marker == null:
			continue
		var area := Area3D.new()
		area.name = "RigGateTrigger_%02d" % idx
		area.set_meta("gate_idx", idx)
		_triggers.add_child(area)
		area.global_transform = Transform3D(marker.global_transform.basis.orthonormalized(), marker.global_position)
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		var s := marker.global_transform.basis.x.length()
		sp.radius = maxf(4.2, s * 4.5)
		cs.shape = sp
		area.add_child(cs)
		area.monitoring = (ord_i == 0)
		area.body_entered.connect(_on_oilrig_gate_entered.bind(idx))
		_rig_gate_triggers.append(area)

		var lbl := Label3D.new()
		lbl.name = "RigLabel_%02d" % (ord_i + 1)
		if ord_i == 0:
			lbl.text = "START 1/%d" % total
			lbl.modulate = Color(1.0, 0.90, 0.12, 0.98)
		elif ord_i == total - 1:
			lbl.text = "FINISH %d/%d" % [total, total]
			lbl.modulate = Color(0.28, 0.96, 1.0, 0.98)
		else:
			lbl.text = "%d/%d" % [ord_i + 1, total]
			lbl.modulate = Color(1.0, 0.96, 0.82, 0.94)
		lbl.font_size = 64
		lbl.pixel_size = 0.022
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = false
		lbl.outline_modulate = Color(0.02, 0.04, 0.06, 0.94)
		lbl.outline_size = 10
		_rig_markers_root.add_child(lbl)
		lbl.global_position = marker.global_position + Vector3(0.0, maxf(4.6, s * 4.6) * 1.54 + 0.95, 0.0)
		_rig_gate_labels[idx] = lbl
	_build_rig_active_highlights()
	_sync_oilrig_active_gate()
	print("[OilRigLevel] active gate triggers ready: %d (_rings_total=%d)" % [_rig_gate_triggers.size(), _rings_total])


static func _is_visible_under_map(node: Node3D, map_root: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is Node3D and not (cur as Node3D).visible:
			return false
		if cur == map_root:
			return true
		cur = cur.get_parent()
	return true


func _build_steel_colliders_async() -> void:
	if _map_instance == null:
		return
	var mc := _map_instance.get_node_or_null("MapColliders")
	_harden_rig_colliders(_map_instance)
	var old_steel := _map_instance.get_node_or_null("SteelMeshColliders")
	if old_steel != null:
		_map_instance.remove_child(old_steel)
		old_steel.queue_free()
	var old_world := get_node_or_null("OilRigWorldColliders")
	if old_world != null:
		remove_child(old_world)
		old_world.queue_free()
	var container := Node3D.new()
	container.name = "OilRigWorldColliders"
	container.transform = Transform3D.IDENTITY
	add_child(container)
	var to_level := global_transform.affine_inverse()
	var gates := _rig_gate_level_positions(to_level)
	var added := 0
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := ""
	var cached_entries: Array = []
	if use_cache:
		var stamp := "%d_%d" % [
			FileAccess.get_modified_time(MAP_SCENE),
			FileAccess.get_modified_time("res://sceneries/OilRigLevel.gd"),
		]
		cache_path = "user://terrain_cache/oilrig_steel_v3_%s.bin" % stamp
		if not _is_mobile_runtime() and not _rig_steel_faces_cache.is_empty():
			cached_entries = _rig_steel_faces_cache
		elif FileAccess.file_exists(cache_path):
			var cf := FileAccess.open(cache_path, FileAccess.READ)
			if cf != null:
				var loaded: Variant = cf.get_var(false)
				cf.close()
				if loaded is Array:
					cached_entries = loaded
					if not _is_mobile_runtime():
						_rig_steel_faces_cache = cached_entries
	var slice_us := Time.get_ticks_usec()
	if not cached_entries.is_empty():
		for entry in cached_entries:
			if not (entry is Array) or entry.size() < 2:
				continue
			var world_faces: PackedVector3Array = entry[1]
			if _is_mobile_runtime():
				# The local disk snapshot is single-use. Drop each array before the next shape.
				entry[1] = null
			if world_faces.size() < 3:
				continue
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = true
			tri.set_faces(world_faces)
			var sb := StaticBody3D.new()
			sb.name = "WorldSteel_%s" % str(entry[0])
			sb.collision_layer = 1
			sb.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.shape = tri
			sb.add_child(cs)
			container.add_child(sb)
			added += 1
			if Time.get_ticks_usec() - slice_us > 36000:
				await _maybe_yield_load(72.0, "", 36.0)
				if not is_instance_valid(self) or not is_instance_valid(container):
					return
				slice_us = Time.get_ticks_usec()
	else:
		var built_entries: Array = []
		for mi_node in _map_instance.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_node as MeshInstance3D
			if mi == null or mi.mesh == null or not _is_visible_under_map(mi, _map_instance):
				continue
			if mc != null and mc.is_ancestor_of(mi):
				continue
			if _rig_mesh_is_gate_visual(mi):
				continue
			var lnm := String(mi.name).to_lower()
			var is_deck_handrail := lnm == "ms_platform_core_lights"
			if lnm.contains("flare") or lnm.contains("glow") or (lnm.contains("light") and not is_deck_handrail) \
					or lnm.contains("ocean") or lnm.contains("water") or lnm.contains("sky") \
					or lnm.contains("flame") or lnm.contains("smoke"):
				continue
			var faces := mi.mesh.get_faces()
			if faces.size() < 3:
				continue
			var world_xform := to_level * mi.global_transform
			var world_faces := _rig_world_faces(faces, world_xform, gates, GATE_MESH_CLEAR)
			if world_faces.size() < 3:
				continue
			built_entries.append([String(mi.name), world_faces])
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = true
			tri.set_faces(world_faces)
			var sb := StaticBody3D.new()
			sb.name = "WorldSteel_%s" % mi.name
			sb.collision_layer = 1
			sb.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.shape = tri
			sb.add_child(cs)
			container.add_child(sb)
			added += 1
			if Time.get_ticks_usec() - slice_us > 36000:
				await _maybe_yield_load(72.0, "", 36.0)
				if not is_instance_valid(self) or not is_instance_valid(container):
					return
				slice_us = Time.get_ticks_usec()
		if use_cache and not built_entries.is_empty():
			if not _is_mobile_runtime():
				_rig_steel_faces_cache = built_entries
			DirAccess.make_dir_recursive_absolute("user://terrain_cache")
			var wf := FileAccess.open(cache_path, FileAccess.WRITE)
			if wf != null:
				wf.store_var(built_entries)
				wf.close()
			else:
				push_warning("[OilRigLevel] failed to write cache: " + cache_path)
	var shapes_added := 0
	if mc != null:
		shapes_added = _build_world_map_colliders(mc, container, to_level, gates)
		_disable_scaled_map_colliders(mc)
	var rail_shapes := _build_railing_colliders(container, to_level, gates)
	print("[OilRigLevel] OilRigWorldColliders async ready: %d steel trimeshes, %d map shapes, %d railing shapes (unit scale)" % [
		added, shapes_added, rail_shapes
	])


func _build_steel_colliders() -> void:
	if _map_instance == null:
		return
	var mc := _map_instance.get_node_or_null("MapColliders")
	_harden_rig_colliders(_map_instance)
	var old_steel := _map_instance.get_node_or_null("SteelMeshColliders")
	if old_steel != null:
		_map_instance.remove_child(old_steel)
		old_steel.queue_free()
	var old_world := get_node_or_null("OilRigWorldColliders")
	if old_world != null:
		remove_child(old_world)
		old_world.queue_free()
	# The map root is scaled by RIG_SCALE; scaled colliders tunnel and misbehave
	# in GodotPhysics3D, so all collision is rebuilt at unit scale in level space.
	var container := Node3D.new()
	container.name = "OilRigWorldColliders"
	container.transform = Transform3D.IDENTITY
	add_child(container)
	var to_level := global_transform.affine_inverse()
	var gates := _rig_gate_level_positions(to_level)
	var added := 0
	var use_cache := not OS.has_environment("QA_NO_TERRAIN_CACHE")
	var cache_path := ""
	var cached_entries: Array = []
	if use_cache:
		var stamp := "%d_%d" % [
			FileAccess.get_modified_time(MAP_SCENE),
			FileAccess.get_modified_time("res://sceneries/OilRigLevel.gd"),
		]
		cache_path = "user://terrain_cache/oilrig_steel_v3_%s.bin" % stamp
		if not _is_mobile_runtime() and not _rig_steel_faces_cache.is_empty():
			cached_entries = _rig_steel_faces_cache
		elif FileAccess.file_exists(cache_path):
			var cf := FileAccess.open(cache_path, FileAccess.READ)
			if cf != null:
				var loaded: Variant = cf.get_var(false)
				cf.close()
				if loaded is Array:
					cached_entries = loaded
					if not _is_mobile_runtime():
						_rig_steel_faces_cache = cached_entries
	if not cached_entries.is_empty():
		for entry in cached_entries:
			if not (entry is Array) or entry.size() < 2:
				continue
			var world_faces: PackedVector3Array = entry[1]
			if _is_mobile_runtime():
				# The local disk snapshot is single-use. Drop each array before the next shape.
				entry[1] = null
			if world_faces.size() < 3:
				continue
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = true
			tri.set_faces(world_faces)
			var sb := StaticBody3D.new()
			sb.name = "WorldSteel_%s" % str(entry[0])
			sb.collision_layer = 1
			sb.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.shape = tri
			sb.add_child(cs)
			container.add_child(sb)
			added += 1
	else:
		var built_entries: Array = []
		# Cover the whole authored rig: decks, legs, girders, pipes, helipads,
		# hangars and tanker sub-meshes all need solid collision.
		for mi_node in _map_instance.find_children("*", "MeshInstance3D", true, false):
			var mi := mi_node as MeshInstance3D
			if mi == null or mi.mesh == null or not _is_visible_under_map(mi, _map_instance):
				continue
			if mc != null and mc.is_ancestor_of(mi):
				continue
			if _rig_mesh_is_gate_visual(mi):
				continue
			var lnm := String(mi.name).to_lower()
			var is_deck_handrail := lnm == "ms_platform_core_lights"
			if lnm.contains("flare") or lnm.contains("glow") or (lnm.contains("light") and not is_deck_handrail) \
					or lnm.contains("ocean") or lnm.contains("water") or lnm.contains("sky") \
					or lnm.contains("flame") or lnm.contains("smoke"):
				continue
			var faces := mi.mesh.get_faces()
			if faces.size() < 3:
				continue
			var world_xform := to_level * mi.global_transform
			var world_faces := _rig_world_faces(faces, world_xform, gates, GATE_MESH_CLEAR)
			if world_faces.size() < 3:
				continue
			built_entries.append([String(mi.name), world_faces])
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = true
			tri.set_faces(world_faces)
			var sb := StaticBody3D.new()
			sb.name = "WorldSteel_%s" % mi.name
			sb.collision_layer = 1
			sb.collision_mask = 1
			var cs := CollisionShape3D.new()
			cs.shape = tri
			sb.add_child(cs)
			container.add_child(sb)
			added += 1
		if use_cache and not built_entries.is_empty():
			if not _is_mobile_runtime():
				_rig_steel_faces_cache = built_entries
			DirAccess.make_dir_recursive_absolute("user://terrain_cache")
			var wf := FileAccess.open(cache_path, FileAccess.WRITE)
			if wf != null:
				wf.store_var(built_entries)
				wf.close()
			else:
				push_warning("[OilRigLevel] failed to write cache: " + cache_path)
	var shapes_added := 0
	if mc != null:
		shapes_added = _build_world_map_colliders(mc, container, to_level, gates)
		_disable_scaled_map_colliders(mc)
	var rail_shapes := _build_railing_colliders(container, to_level, gates)
	print("[OilRigLevel] OilRigWorldColliders ready: %d steel trimeshes, %d map shapes, %d railing shapes (unit scale)" % [
		added, shapes_added, rail_shapes
	])


## Solid unit-scale colliders for thin metal railings that drones could
## previously fly through:
##   1. Skybridge_27..30 side vertical-bar fences (solid barrier panels along
##      both walkway edges, keeping walkway interior, open top and under-bridge
##      gate corridors completely unobstructed).
##   2. InstancedDetails/RailPosts MultiMesh (376 posts + collinear deck-edge
##      handrail spans connecting adjacent posts).
func _build_railing_colliders(container: Node3D, to_level: Transform3D,
		gates: Array[Vector3]) -> int:
	if _map_instance == null:
		return 0
	var body := StaticBody3D.new()
	body.name = "WorldRailingColliders"
	body.collision_layer = 1
	body.collision_mask = 1
	container.add_child(body)
	var added := 0

	# 1. Skybridge vertical-bar side railings (Skybridge_27..30)
	var modules := _map_instance.get_node_or_null("Modules")
	if modules != null:
		for ch in modules.get_children():
			if not (ch is Node3D) or not String(ch.name).begins_with("Skybridge_"):
				continue
			var sbs := ch.find_child("MS_skybridge_struct", true, false) as MeshInstance3D
			var sbd := ch.find_child("MS_skybridge_deck", true, false) as MeshInstance3D
			if sbs == null or sbs.mesh == null or sbd == null or sbd.mesh == null:
				continue
			var sb_xf := to_level * sbs.global_transform
			var scl := sb_xf.basis.get_scale().abs()
			var rot := sb_xf.basis.orthonormalized()
			var deck_bb := sbd.mesh.get_aabb()
			var struct_bb := sbs.mesh.get_aabb()
			# Guardrail sits from deck top up to top chord along both +-Z sides.
			var rail_y0 := deck_bb.end.y
			var rail_y1 := struct_bb.end.y
			var rail_h := maxf(1.5, (rail_y1 - rail_y0) * scl.y)
			var rail_len := struct_bb.size.x * scl.x
			var rail_cy := (rail_y0 + rail_y1) * 0.5
			var rail_thick := 0.42
			for side_sign in [-1.0, 1.0]:
				var local_ctr := Vector3(
					struct_bb.get_center().x,
					rail_cy,
					side_sign * (deck_bb.size.z * 0.5 + 0.36)
				)
				var world_ctr := sb_xf * local_ctr
				var shape := BoxShape3D.new()
				shape.size = Vector3(rail_len, rail_h, rail_thick)
				var cs := CollisionShape3D.new()
				cs.name = "%s_SideRail_%s" % [ch.name, "L" if side_sign < 0.0 else "R"]
				cs.shape = shape
				cs.transform = Transform3D(rot, world_ctr)
				body.add_child(cs)
				added += 1

	# 2. Deck RailPosts MultiMesh (376 posts + horizontal handrail spans)
	var posts_mm := _map_instance.find_child("RailPosts", true, false) as MultiMeshInstance3D
	if posts_mm != null:
		var post_pts := _load_rail_post_level_points(posts_mm, to_level)
		var post_shape := BoxShape3D.new()
		post_shape.size = Vector3(0.32, 1.8, 0.32)
		var clear_sq := GATE_SHAPE_CLEAR * GATE_SHAPE_CLEAR
		var valid_pts: Array[Vector3] = []
		for pt in post_pts:
			var near_g := false
			for g in gates:
				if pt.distance_squared_to(g) < clear_sq:
					near_g = true
					break
			if near_g:
				continue
			valid_pts.append(pt)
			var pcs := CollisionShape3D.new()
			pcs.shape = post_shape
			pcs.position = pt + Vector3(0.0, 0.45, 0.0)
			body.add_child(pcs)
			added += 1
		# Connect adjacent collinear railing posts along deck edges with solid
		# handrail bars so micro drones cannot slip straight through the fence.
		var linked := {}
		var count := valid_pts.size()
		for i in range(count):
			var a := valid_pts[i]
			for j in range(i + 1, count):
				var b := valid_pts[j]
				if absf(a.y - b.y) > 0.35:
					continue
				var dx := absf(a.x - b.x)
				var dz := absf(a.z - b.z)
				var aligned_x := dz < 0.35 and dx > 0.5 and dx <= 11.5
				var aligned_z := dx < 0.35 and dz > 0.5 and dz <= 11.5
				if not (aligned_x or aligned_z):
					continue
				var mid := (a + b) * 0.5
				var seg_key := "%d_%d_%d" % [roundi(mid.x * 2.0), roundi(mid.y * 2.0), roundi(mid.z * 2.0)]
				if linked.has(seg_key):
					continue
				var near_g := false
				for g in gates:
					if mid.distance_squared_to(g) < clear_sq:
						near_g = true
						break
				if near_g:
					continue
				linked[seg_key] = true
				var span := BoxShape3D.new()
				if aligned_x:
					span.size = Vector3(dx, 1.65, 0.30)
				else:
					span.size = Vector3(0.30, 1.65, dz)
				var scs := CollisionShape3D.new()
				scs.shape = span
				scs.position = mid + Vector3(0.0, 0.40, 0.0)
				body.add_child(scs)
				added += 1
	return added


func _load_rail_post_level_points(posts_mm: MultiMeshInstance3D, to_level: Transform3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(
			"res://maps/oil_rig/scripts/instancing_data.json"))
	if data == null or not (data is Dictionary) or not (data as Dictionary).has("posts"):
		return out
	var xf := to_level * posts_mm.global_transform
	for p_v in (data as Dictionary)["posts"]:
		if p_v is Array and (p_v as Array).size() >= 3:
			var p: Array = p_v
			out.append(xf * Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out


const LOD_SKIP_NAMES: Array[StringName] = [&"FPVGates", &"VisibleGateRings", &"RigGateMarkers",
		&"SpawnPoints", &"Drone"]
const OCCLUDER_SKIP_WORDS: Array[String] = ["lattice", "rail", "grate", "ladder", "stair",
		"glass", "window", "hangar", "cage", "pipe", "net", "fence", "truss", "derrick",
		"crane", "flare", "flame", "light", "glow", "ocean", "water"]


func _rig_node_is_lod_excluded(n: Node) -> bool:
	var cur: Node = n
	while cur != null and cur != _map_instance:
		if cur.name in LOD_SKIP_NAMES:
			return true
		cur = cur.get_parent()
	return false


func _rig_module_root_name(n: Node) -> String:
	var cur: Node = n
	while cur != null and cur != _map_instance:
		var nm := String(cur.name)
		if nm.begins_with("Tanker_") or nm.begins_with("Platform_core_"):
			return nm
		cur = cur.get_parent()
	return ""


func _rig_mesh_is_opaque(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return false
	for s in range(mi.mesh.get_surface_count()):
		var mat: Material = mi.get_surface_override_material(s)
		if mat == null:
			mat = mi.mesh.surface_get_material(s)
		if mi.material_override != null:
			mat = mi.material_override
		if not (mat is BaseMaterial3D):
			if mat is ShaderMaterial and bool(mat.get_meta("is_opaque_pbr", false)):
				continue
			return false
		var bm := mat as BaseMaterial3D
		if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false
	return true


## Distance culling for minor props and conservative occluders buried inside
## the solid cores of the tanker hulls and platform decks.  Gates, gate
## rings, markers, spawn points and the drone are never touched.
func _setup_oilrig_lods_and_occluders() -> void:
	if _map_instance == null:
		return
	var lod_count := 0
	var occluder_count := 0
	var posts := _map_instance.find_child("RailPosts", true, false) as MultiMeshInstance3D
	if posts != null and not _rig_node_is_lod_excluded(posts):
		posts.visibility_range_end = 420.0
		posts.visibility_range_end_margin = 50.0
		posts.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		lod_count += 1
	var to_level := global_transform.affine_inverse()
	var gates := _rig_gate_level_positions(to_level)
	var spawns: Array[Vector3] = []
	var sp_root := _map_instance.find_child("SpawnPoints", true, false)
	if sp_root != null:
		for sp_ch in sp_root.get_children():
			if sp_ch is Node3D:
				spawns.append(to_level * (sp_ch as Node3D).global_position)
	for node in _map_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null or _rig_node_is_lod_excluded(mi):
			continue
		var lname := String(mi.name).to_lower()
		if lname.contains("ocean") or lname.contains("water") or lname.contains("flare") \
				or lname.contains("flame") or lname.contains("glow") or lname.contains("sky"):
			continue
		var local_box := mi.get_aabb()
		var scl := mi.global_transform.basis.get_scale().abs()
		var world_size := Vector3(local_box.size.x * scl.x, local_box.size.y * scl.y,
				local_box.size.z * scl.z)
		var longest := maxf(world_size.x, maxf(world_size.y, world_size.z))
		if longest < 8.0:
			mi.visibility_range_end = 420.0
			mi.visibility_range_end_margin = 50.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if longest < 4.0:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lod_count += 1
			continue
		var module_name := _rig_module_root_name(mi)
		if module_name.is_empty():
			continue
		# Never place a BoxOccluder3D on tankers (Spawn_Tanker rests directly on
		# Tanker_31) or open-truss *_struct meshes where a camera can sit inside
		# the bounding box and cull the entire platform.
		if module_name.begins_with("Tanker_") or lname.contains("_struct"):
			continue
		var shortest := minf(world_size.x, minf(world_size.y, world_size.z))
		if shortest < 8.0 or not _rig_mesh_is_opaque(mi):
			continue
		var skip := false
		for word in OCCLUDER_SKIP_WORDS:
			if lname.contains(word):
				skip = true
				break
		if skip:
			continue
		# Never bury an occluder near any spawn point or gate bay.
		var level_box: AABB = to_level * mi.global_transform * local_box
		for sp in spawns:
			if level_box.grow(65.0).has_point(sp):
				skip = true
				break
		if skip:
			continue
		for g in gates:
			if level_box.grow(30.0).has_point(g):
				skip = true
				break
		if skip:
			continue
		var occ_size := local_box.size * 0.30
		var occ_center := local_box.get_center()
		var box := BoxOccluder3D.new()
		box.size = occ_size
		var occ := OccluderInstance3D.new()
		occ.name = "SafeOccluder"
		occ.occluder = box
		occ.position = occ_center
		mi.add_child(occ)
		occluder_count += 1
	print("[OilRigLevel] LOD props: %d, safe occluders: %d" % [lod_count, occluder_count])


func _rig_gate_level_positions(to_level: Transform3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null:
		return out
	for idx: int in ORDERED_GATE_INDICES:
		var m := gates_node.get_node_or_null("Gate_%02d" % idx) as Node3D
		if m != null:
			out.append(to_level * m.global_position)
	return out


func _rig_mesh_is_gate_visual(mi: Node) -> bool:
	var n: Node = mi
	while n != null and n != _map_instance:
		if n.name == &"FPVGates" or n.name == &"VisibleGateRings":
			return true
		n = n.get_parent()
	return false


## Transforms mesh faces into level space, dropping triangles whose centroid
## lies within `clear` metres of a gate so gate openings never get blocked.
func _rig_world_faces(faces: PackedVector3Array, xf: Transform3D,
		gates: Array[Vector3], clear: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var near_gate := false
	if not gates.is_empty() and faces.size() >= 3:
		var bounds := AABB(xf * faces[0], Vector3.ZERO)
		for v: Vector3 in faces:
			bounds = bounds.expand(xf * v)
		bounds = bounds.grow(clear)
		for g in gates:
			if bounds.has_point(g):
				near_gate = true
				break
	if not near_gate:
		out.resize(faces.size())
		for i in range(faces.size()):
			out[i] = xf * faces[i]
		return out
	var clear_sq := clear * clear
	for t in range(faces.size() / 3):
		var a: Vector3 = xf * faces[t * 3]
		var b: Vector3 = xf * faces[t * 3 + 1]
		var c: Vector3 = xf * faces[t * 3 + 2]
		var ctr := (a + b + c) / 3.0
		var blocked := false
		for g in gates:
			if ctr.distance_squared_to(g) < clear_sq:
				blocked = true
				break
		if not blocked:
			out.push_back(a)
			out.push_back(b)
			out.push_back(c)
	return out


## Distance (metres, level space) from a gate to the oriented shape bounds.
func _rig_shape_gate_distance(shape: Shape3D, local_gate: Vector3, scl: Vector3) -> float:
	var closest := local_gate
	if shape is BoxShape3D:
		var half := (shape as BoxShape3D).size * 0.5
		closest = Vector3(clampf(local_gate.x, -half.x, half.x),
				clampf(local_gate.y, -half.y, half.y), clampf(local_gate.z, -half.z, half.z))
	elif shape is CylinderShape3D or shape is CapsuleShape3D:
		var r: float
		var h: float
		if shape is CylinderShape3D:
			r = (shape as CylinderShape3D).radius
			h = (shape as CylinderShape3D).height
		else:
			r = (shape as CapsuleShape3D).radius
			h = (shape as CapsuleShape3D).height
		var rad := Vector2(local_gate.x, local_gate.z)
		if rad.length() > r:
			rad = rad.normalized() * r
		closest = Vector3(rad.x, clampf(local_gate.y, -h * 0.5, h * 0.5), rad.y)
	elif shape is SphereShape3D:
		var sr := (shape as SphereShape3D).radius
		closest = local_gate.limit_length(sr)
	return ((local_gate - closest) * scl).length()


func _build_world_map_colliders(mc: Node, container: Node3D, to_level: Transform3D,
		gates: Array[Vector3]) -> int:
	var body := StaticBody3D.new()
	body.name = "WorldMapColliders"
	body.collision_layer = 1
	body.collision_mask = 1
	container.add_child(body)
	var added := 0
	var skipped := 0
	for cs_node in mc.find_children("*", "CollisionShape3D", true, false):
		var cs := cs_node as CollisionShape3D
		if cs == null or cs.shape == null or cs.disabled:
			continue
		var gxf := to_level * cs.global_transform
		var scl := gxf.basis.get_scale().abs()
		var rot := gxf.basis.orthonormalized()
		var inv := gxf.affine_inverse()
		var too_close := false
		for g in gates:
			if _rig_shape_gate_distance(cs.shape, inv * g, scl) < GATE_SHAPE_CLEAR:
				too_close = true
				break
		if too_close:
			skipped += 1
			continue
		var shape: Shape3D = null
		if cs.shape is BoxShape3D:
			var nb := BoxShape3D.new()
			nb.size = (cs.shape as BoxShape3D).size * scl
			shape = nb
		elif cs.shape is CylinderShape3D:
			var src_cyl := cs.shape as CylinderShape3D
			var ncyl := CylinderShape3D.new()
			ncyl.radius = src_cyl.radius * maxf(scl.x, scl.z)
			ncyl.height = src_cyl.height * scl.y
			shape = ncyl
		elif cs.shape is SphereShape3D:
			var nsph := SphereShape3D.new()
			nsph.radius = (cs.shape as SphereShape3D).radius * maxf(scl.x, maxf(scl.y, scl.z))
			shape = nsph
		elif cs.shape is CapsuleShape3D:
			var src_cap := cs.shape as CapsuleShape3D
			var ncap := CapsuleShape3D.new()
			ncap.radius = src_cap.radius * maxf(scl.x, scl.z)
			ncap.height = src_cap.height * scl.y
			shape = ncap
		elif cs.shape is ConcavePolygonShape3D:
			var wf := _rig_world_faces((cs.shape as ConcavePolygonShape3D).get_faces(),
					gxf, gates, GATE_SHAPE_CLEAR)
			if wf.size() < 3:
				continue
			var ncon := ConcavePolygonShape3D.new()
			ncon.set_faces(wf)
			ncon.backface_collision = true
			var ncs_con := CollisionShape3D.new()
			ncs_con.name = "W_%s" % cs.name
			ncs_con.shape = ncon
			body.add_child(ncs_con)
			added += 1
			continue
		if shape == null:
			continue
		var ncs := CollisionShape3D.new()
		ncs.name = "W_%s" % cs.name
		ncs.shape = shape
		ncs.transform = Transform3D(rot, gxf.origin)
		body.add_child(ncs)
		added += 1
	if skipped > 0:
		print("[OilRigLevel] WorldMapColliders skipped %d shapes within %.1f m of gates" % [skipped, GATE_SHAPE_CLEAR])
	return added


func _disable_scaled_map_colliders(mc: Node) -> void:
	# map_runtime re-hardens StaticBodies deferred; this meta makes it skip them.
	mc.set_meta("scaled_colliders_replaced", true)
	if mc is CollisionObject3D:
		(mc as CollisionObject3D).collision_layer = 0
		(mc as CollisionObject3D).collision_mask = 0
	for n in mc.find_children("*", "CollisionObject3D", true, false):
		(n as CollisionObject3D).collision_layer = 0
		(n as CollisionObject3D).collision_mask = 0


## Every rig deck/leg/girder/pipe/helipad collider answers on layer 1, and
## every concave trimesh is double-sided so thin plates cannot be clipped.
func _harden_rig_colliders(node: Node) -> void:
	if node == null:
		return
	if node is StaticBody3D:
		var body := node as StaticBody3D
		body.collision_layer = 1
		body.collision_mask = 1
		for cs_node in body.find_children("*", "CollisionShape3D", true, false):
			var shape: Shape3D = (cs_node as CollisionShape3D).shape
			if shape is ConcavePolygonShape3D:
				(shape as ConcavePolygonShape3D).backface_collision = true
	for child in node.get_children():
		_harden_rig_colliders(child)


func _build_ordered_rig_course(gates_node: Node) -> void:
	var line := FreestyleCourseScript.mobile_line("oilrig")
	if not line.is_empty():
		_rig_ordered_indices.assign(line)
		return
	for raw_idx: int in ORDERED_GATE_INDICES:
		if gates_node.get_node_or_null("Gate_%02d" % raw_idx) != null:
			_rig_ordered_indices.append(raw_idx)
	for raw_idx in MapRuntimeScript.SELECTED_GATE_INDICES:
		var idx := int(raw_idx)
		if not _rig_ordered_indices.has(idx) and gates_node.get_node_or_null("Gate_%02d" % idx) != null:
			_rig_ordered_indices.append(idx)


func _build_rig_active_highlights() -> void:
	if _rig_markers_root == null:
		return
	_rig_active_torus = MeshInstance3D.new()
	_rig_active_torus.name = "ActiveRigGateHighlight"
	_rig_active_torus.mesh = FreestyleCourseScript.build_horizon_gate_mesh(4.6, true)
	_rig_active_face_mat = FreestyleCourseScript.create_horizon_face_material(FreestyleCourseScript.gate_color())
	_rig_active_mat = _rig_active_face_mat
	_rig_active_torus.set_surface_override_material(0, FreestyleCourseScript.create_horizon_bezel_material())
	_rig_active_torus.set_surface_override_material(1, _rig_active_face_mat)
	_rig_active_torus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig_active_torus.visible = false
	_rig_markers_root.add_child(_rig_active_torus)

	_rig_active_halo = MeshInstance3D.new()
	_rig_active_halo.name = "ActiveRigGateHalo"
	_rig_active_halo.mesh = FreestyleCourseScript.build_horizon_halo_mesh(5.1, true)
	_rig_active_halo_mat = StandardMaterial3D.new()
	_rig_active_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rig_active_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rig_active_halo_mat.albedo_color = Color(FreestyleCourseScript.gate_color().lightened(0.4), 0.90)
	_rig_active_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rig_active_halo.material_override = _rig_active_halo_mat
	_rig_active_halo.visible = false
	_rig_active_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig_active_torus.add_child(_rig_active_halo)

	_rig_next_torus = MeshInstance3D.new()
	_rig_next_torus.name = "NextRigGateHighlight"
	_rig_next_torus.mesh = FreestyleCourseScript.build_horizon_halo_mesh(4.6, true)
	var next_mat := StandardMaterial3D.new()
	next_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	next_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	next_mat.albedo_color = Color(FreestyleCourseScript.gate_color(), 0.82)
	next_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rig_next_torus.material_override = next_mat
	_rig_next_torus.visible = false
	_rig_next_torus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig_markers_root.add_child(_rig_next_torus)


func _active_oilrig_gate_marker() -> Marker3D:
	if _map_instance == null or _rig_ordered_indices.is_empty():
		return null
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null:
		return null
	var total := _rig_ordered_indices.size()
	for off in range(total):
		var pos_idx := (_rig_next_order_pos + off) % total
		var gidx := _rig_ordered_indices[pos_idx]
		if not _rig_gates_passed.has(gidx):
			return gates_node.get_node_or_null("Gate_%02d" % gidx) as Marker3D
	return gates_node.get_node_or_null("Gate_%02d" % _rig_ordered_indices[0]) as Marker3D


func _sync_oilrig_active_gate() -> void:
	if _map_instance == null or _rig_ordered_indices.is_empty():
		return
	var gates_node := _map_instance.get_node_or_null("FPVGates")
	if gates_node == null:
		return
	var total := _rig_ordered_indices.size()
	var active_ord := -1
	var next_ord := -1
	for off in range(total):
		var ord_i := (_rig_next_order_pos + off) % total
		var gidx := _rig_ordered_indices[ord_i]
		if not _rig_gates_passed.has(gidx):
			if active_ord < 0:
				active_ord = ord_i
			elif next_ord < 0:
				next_ord = ord_i
				break
	_rig_active_gate_idx = _rig_ordered_indices[active_ord] if active_ord >= 0 else -1
	for trig in _rig_gate_triggers:
		if is_instance_valid(trig):
			var tg := int(trig.get_meta("gate_idx", -1))
			trig.set_deferred("monitoring", tg == _rig_active_gate_idx)
	for ord_i in range(total):
		var gidx := _rig_ordered_indices[ord_i]
		var lbl := _rig_gate_labels.get(gidx) as Label3D
		if lbl != null:
			if ord_i != active_ord:
				lbl.scale = Vector3.ONE
			if _rig_gates_passed.has(gidx):
				lbl.modulate = Color(0.45, 0.95, 0.52, 0.42)
			elif ord_i == active_ord:
				lbl.modulate = Color(1.0, 0.96, 0.35, 1.0)
			elif ord_i == total - 1:
				lbl.modulate = Color(0.28, 0.96, 1.0, 0.96)
			else:
				lbl.modulate = Color(1.0, 0.96, 0.82, 0.88)
	if _rig_active_torus != null:
		var active_marker := gates_node.get_node_or_null("Gate_%02d" % _rig_active_gate_idx) as Marker3D if _rig_active_gate_idx >= 0 else null
		if active_marker != null:
			_rig_active_torus.global_transform = active_marker.global_transform.scaled_local(Vector3(1.006, 1.06, 1.006))
			_rig_active_torus.visible = true
		else:
			_rig_active_torus.visible = false
	if _rig_next_torus != null:
		_rig_next_torus.visible = false


	var d := get_node_or_null("Drone") as Node3D
	if _route_guide == null or not is_instance_valid(_route_guide):
		_route_guide = CourseRouteGuideScript.new()
		_rig_markers_root.add_child(_route_guide)
	_route_guide.visible = true
	var rig_gates: Array[Dictionary] = []
	var rig_exclude: Array[RID] = []
	if d is CollisionObject3D:
		rig_exclude.append((d as CollisionObject3D).get_rid())
	for trig in _rig_gate_triggers:
		if is_instance_valid(trig):
			rig_exclude.append(trig.get_rid())
	var active_chain_idx := maxi(active_ord, 0)
	for ord_i in range(total):
		var m_g := gates_node.get_node_or_null("Gate_%02d" % _rig_ordered_indices[ord_i]) as Marker3D
		if m_g == null:
			continue
		var dir_g := m_g.global_transform.basis.y.normalized()
		if ord_i + 1 < total:
			var m_n := gates_node.get_node_or_null("Gate_%02d" % _rig_ordered_indices[ord_i + 1]) as Marker3D
			if m_n != null and dir_g.dot(m_n.global_position - m_g.global_position) < 0.0:
				dir_g = -dir_g
		elif ord_i > 0:
			var m_p := gates_node.get_node_or_null("Gate_%02d" % _rig_ordered_indices[ord_i - 1]) as Marker3D
			if m_p != null and dir_g.dot(m_g.global_position - m_p.global_position) < 0.0:
				dir_g = -dir_g
		rig_gates.append({
			"pos": m_g.global_position,
			"dir": dir_g,
			"radius": maxf(4.2, m_g.global_transform.basis.x.length() * 4.5),
		})
	var rig_space := get_world_3d().direct_space_state if get_world_3d() != null else null
	var rig_origin: Vector3 = d.global_position if d != null else _find_oilrig_spawn_transform().origin
	if rig_space != null and not rig_gates.is_empty():
		_route_guide.call("update_route",
				rig_gates, mini(active_chain_idx, rig_gates.size() - 1), rig_space, rig_exclude, rig_origin, "oilrig", 0.0)


func _refresh_oilrig_route_after_sync() -> void:
	_rig_route_refresh_seq += 1
	var seq := _rig_route_refresh_seq
	for _i in range(2):
		if not is_inside_tree():
			return
		await get_tree().physics_frame
		if seq != _rig_route_refresh_seq or not is_inside_tree():
			return
	if _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("clear_cache")
	_sync_oilrig_active_gate()


func _process(delta: float) -> void:
	if not is_level_ready:
		return
	super._process(delta)
	_rig_pulse += delta * 7.2
	var blink := 0.5 + 0.5 * sin(_rig_pulse)
	if not _rig_static_mat_synced and _map_instance != null:
		var vr := _map_instance.find_child("VisibleGateRings", true, false)
		if vr != null and vr.has_meta("gate_face_mat"):
			var fmat := vr.get_meta("gate_face_mat") as StandardMaterial3D
			FreestyleCourseScript.apply_gate_blink(fmat, null, 0.0, 2, 0)
		_rig_static_mat_synced = true
	if _rig_active_face_mat != null:
		FreestyleCourseScript.apply_gate_blink(_rig_active_face_mat, null, _rig_pulse, 0, 0)
	if _rig_active_halo_mat != null:
		_rig_active_halo_mat.albedo_color = Color(FreestyleCourseScript.gate_color(), 0.38).lerp(
				Color(FreestyleCourseScript.gate_color().lightened(0.35), 0.80), blink)
	if _rig_active_halo != null and is_instance_valid(_rig_active_halo):
		_rig_active_halo.scale = Vector3.ONE * lerpf(0.97, 1.06, blink)
	if _rig_active_gate_idx >= 0 and _rig_gate_labels.has(_rig_active_gate_idx):
		var act_lbl := _rig_gate_labels[_rig_active_gate_idx] as Label3D
		if act_lbl != null and is_instance_valid(act_lbl):
			act_lbl.scale = Vector3.ONE * lerpf(0.94, 1.18, blink)
			act_lbl.modulate = Color(FreestyleCourseScript.gate_color().lightened(0.35), 0.92).lerp(
					Color(1.0, 0.98, 0.99, 1.0), blink)
	if _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("set_pulse", blink)
	OilRigAaaVisualsScript.tick_flare_lights(self, _rig_pulse * 0.14)


func _hud_training_counts() -> Vector2i:
	return Vector2i(_rig_gates_passed.size(), maxi(_rig_gate_triggers.size(), 1))


func _hud_training_next_pos() -> Vector3:
	var m := _active_oilrig_gate_marker()
	return m.global_position if m != null else Vector3.ZERO


func _reset_custom_training_course() -> void:
	_rig_gates_passed.clear()
	_rig_next_order_pos = 0
	_rig_lap_start = -1.0
	_rig_has_spawn = false
	if _route_guide != null and is_instance_valid(_route_guide):
		_route_guide.call("clear_cache")
	_sync_oilrig_active_gate()
	call_deferred("_refresh_oilrig_route_after_sync")


func _hud_custom_training_target() -> Dictionary:
	var m := _active_oilrig_gate_marker()
	if m == null:
		return {}
	var total := maxi(_rig_ordered_indices.size(), 1)
	var passed := _rig_gates_passed.size()
	var step_num := mini(passed + 1, total)
	var tag := "START" if passed == 0 else ("FINISH" if step_num == total else _txt("ВОРОТА", "GATE"))
	return {
		"pos": m.global_position,
		"label": "%s %d/%d" % [tag, step_num, total],
	}


func _on_oilrig_gate_entered(body: Node3D, gate_idx: int) -> void:
	if body == null:
		return
	if not (body == get_node_or_null("Drone") or body.is_in_group("drone")):
		return
	var now_s := float(Time.get_ticks_msec()) / 1000.0
	if _rig_gates_passed.is_empty():
		_rig_lap_start = now_s
	if _rig_gates_passed.has(gate_idx):
		return
	_rig_gates_passed[gate_idx] = true
	var ord_pos := _rig_ordered_indices.find(gate_idx)
	if ord_pos >= 0:
		_rig_next_order_pos = (ord_pos + 1) % maxi(_rig_ordered_indices.size(), 1)
	var passed := _rig_gates_passed.size()
	var total := maxi(_rig_gate_triggers.size(), 1)
	var elapsed := maxf(0.0, now_s - _rig_lap_start)
	_score += 50
	if Audio != null and Audio.has_method("play_gate_pass"):
		Audio.call("play_gate_pass")
	Haptics.trigger_ui_tap()
	if passed >= total:
		if _rig_best_lap <= 0.0 or elapsed < _rig_best_lap:
			_rig_best_lap = elapsed
		var coin_note := ""
		var mobile := _is_mobile_runtime()
		var result := Global.record_training_result("oilrig", elapsed, passed, total, mobile)
		var gained := int(result.get("coins_awarded", 0))
		if mobile:
			_rig_best_lap = float(result.get("best_time", _rig_best_lap))
			var challenge := Global.get_daily_challenge()
			if challenge.map == "oilrig" and not challenge.completed and elapsed > 0.0 and total == _rig_ordered_indices.size():
				var balance := Progress.coins
				Global.mark_daily_challenge_completed()
				gained += Progress.coins - balance
				_score += int(challenge.bonus_score)
		else:
			# Preserve the existing desktop lap payout.
			gained = Progress.award_activity("training_oilrig", passed, elapsed, false)
		if gained > 0:
			coin_note = " · +%d" % gained
		if mobile and result.has("finishes"):
			coin_note += _txt(" · ФІНІШІ %d", " · FINISHES %d") % int(result.finishes)
		_set_flash(_txt(
			"ВОРОТА %d/%d · КОЛО %.1f с · РЕКОРД %.1f с%s" % [passed, total, elapsed, _rig_best_lap, coin_note],
			"GATES %d/%d · LAP %.1fs · BEST %.1fs%s" % [passed, total, elapsed, _rig_best_lap, coin_note]
		))
		_rig_gates_passed.clear()
		_rig_next_order_pos = 0
		_rig_lap_start = now_s
	else:
		_set_flash(_txt("ВОРОТА %d/%d · %.1f с" % [passed, total, elapsed],
				"GATES %d/%d · %.1fs" % [passed, total, elapsed]))
	_sync_oilrig_active_gate()


func _spawn_vehicles() -> void:
	pass


func _spawn_frontline_bonus_targets() -> void:
	pass


func _spawn_special_or_campaign() -> void:
	pass


func _spawn_combat_mission(_mission_id: int) -> void:
	pass


func _spawn_kamikaze_drones() -> void:
	pass


func _start_reinforcements() -> void:
	pass
